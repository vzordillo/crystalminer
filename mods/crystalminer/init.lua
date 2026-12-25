-- crystalminer: learn symmetry by building in regions that copy everything you place.

local modpath = core.get_modpath("crystalminer")

-- Memoized loader for pure domain modules (never receives private http/storage handles).
-- Accepts module names with or without a trailing ".lua" suffix so all callers share one cache key.
local PURE_MODULES = {
	assess = true, campus_layout = true, content = true, decor = true,
	elements = true, exhibit_colours = true, exhibit_data = true,
	exhibit_elements = true, exhibit_live = true, exhibit_structures = true,
	gallery2_layout = true, gate = true, guides = true, hologram_logic = true,
	interactions = true, lessons = true, library_books = true, mapgen_terrain = true,
	navigation = true, npc_roster = true, pixel_font = true, sculptures = true, sign_metrics = true,
	stereo = true, structures = true, symmetry = true, town_layout = true,
	tutor = true, ui_theme = true, world_builds = true,
}
local module_cache = {}
local function load_pure(name, ...)
	assert(type(name) == "string", "invalid module name: " .. tostring(name))
	local key = name:gsub("%.lua$", "")
	assert(key:match("^[%w_%-]+$") and PURE_MODULES[key], "invalid module name: " .. tostring(name))
	if module_cache[key] == nil then
		local chunk = assert(loadfile(modpath .. "/" .. key .. ".lua"))
		module_cache[key] = chunk(...)
	end
	return module_cache[key]
end

local S = load_pure("symmetry")
local L = load_pure("lessons")
local content = load_pure("content")
local E = load_pure("elements", S)
local G = load_pure("gate", S)
local D = load_pure("decor")
local WB = load_pure("world_builds")
local guides = load_pure("guides")
local sculptures = load_pure("sculptures")
local UI = load_pure("ui_theme")
local Tutor = load_pure("tutor", S, content, guides, sculptures)

-- Must be requested at load time; only granted if the server lists crystalminer in secure.http_mods.
-- Kept strictly local here (never exposed on _G.crystalminer) and passed only to internal feature files.
local raw_http = core.request_http_api and core.request_http_api()
local selftest_enabled = core.settings:get_bool("crystalminer.selftest", false)
local http = raw_http
local http_spy
if selftest_enabled then
	local http_attempts = {}
	local function spy_now()
		return core.get_us_time and (core.get_us_time() / 1e6) or os.time()
	end
	local function record_http(fn_name, req)
		local url = type(req) == "table" and type(req.url) == "string" and req.url or ""
		http_attempts[#http_attempts + 1] = { fn = fn_name, url = url, time = spy_now() }
	end
	http = {
		fetch = function(req, cb)
			record_http("fetch", req)
			if type(cb) == "function" then
				cb({ succeeded = false, timeout = false, code = 0, data = "" })
			end
		end,
		fetch_async = function(req)
			record_http("fetch_async", req)
			return 0
		end,
		fetch_async_get = function(req)
			record_http("fetch_async_get", req)
			return { completed = true, succeeded = false, timeout = false, code = 0, data = "" }
		end,
	}
	http_spy = {
		count = function() return #http_attempts end,
		log = function()
			local out = {}
			for i, e in ipairs(http_attempts) do
				out[i] = { fn = e.fn, url = e.url, time = e.time }
			end
			return out
		end,
		reset = function()
			http_attempts = {}
		end,
	}
end
local storage = core.get_mod_storage()
local private_deps = { http = http, storage = storage }
local function load_mod(file)
	return assert(loadfile(modpath .. "/" .. file))(private_deps)
end

-- Raise this when the built world changes; existing worlds are then rebuilt on start.
local WORLD_VERSION = "29"
local GROUND_Y = 0
local SPAWN = content.lobby.spawn
local LABEL_RANGE = 30

crystalminer = { S = S, L = L, G = G, content = content, load = load_pure }
local cm = crystalminer
load_mod("sounds.lua") -- before the nodes: they take their sounds from cm.node_sounds

-- Hooks the feature modules (learning.lua, museum.lua, modes.lua) fill in. Each is optional.
--   cm.on_place(name, pos, node) -> true when the module handles the copies itself
--   cm.on_dig(name, pos) ; cm.on_join(name) ; cm.on_levelled(name) ; cm.on_area(name, id, live)
--   cm.unlock_override(name, live) -> true lets a player build in a region above their tier
--   cm.on_build() runs after the world is built; cm.on_teleport(name, id, player) -> true when the
--   module knows the destination id. cm.extra_boxes: areas a module builds on, { min, size }; they
--   are generated with the map and kept clear of scenery. cm.labels: nearby labels, { key, text, pos }.
local hook_prios = {}
local function add_hook(list_name, fn, priority)
	local list = cm[list_name]
	assert(list, "unknown hook " .. tostring(list_name))
	local prio = tonumber(priority) or 0
	hook_prios[fn] = prio
	local idx = #list + 1
	for i, existing in ipairs(list) do
		if prio > (hook_prios[existing] or 0) then
			idx = i
			break
		end
	end
	table.insert(list, idx, fn)
end
local function hook(list_name, ...)
	for _, f in ipairs(cm[list_name] or {}) do
		local r = f(...)
		if r then return r end
	end
end
cm.hook = hook
cm.add_hook = add_hook
for _, h in ipairs({ "on_place", "on_dig", "on_join", "on_levelled", "on_tier_changed", "on_area", "unlock_override", "on_build",
	"on_teleport", "before_build", "on_clear" }) do cm[h] = {} end
cm.extra_boxes = {}

-- Set below, once regions exist; used by the block callbacks.
local region_at, place_in_air, free_trapped_players

---------------------------------------------------------------------------- nodes

local COLOURS = {
	"white", "light_grey", "grey", "black", "brown", "red", "orange", "yellow",
	"lime", "green", "cyan", "light_blue", "blue", "purple", "magenta", "pink",
}
-- Order in the inventory: bright colours first, so the first block stands out on the pale floor.
local INVENTORY_ORDER = {
	"red", "orange", "yellow", "lime", "green", "cyan", "blue", "purple",
	"magenta", "pink", "light_blue", "brown", "black", "grey", "light_grey", "white",
}

local function title_case(s)
	return (s:gsub("_", " "):gsub("^%l", string.upper))
end

local function plural(n, one, many)
	return n .. " " .. (n == 1 and one or (many or (one .. "s")))
end

local function air_place(itemstack, user)
	if place_in_air then place_in_air(itemstack, user) end
end

local buildable = {}
for _, c in ipairs(COLOURS) do
	core.register_node("crystalminer:" .. c, {
		description = title_case(c) .. " block",
		tiles = { "crystalminer_" .. c .. ".png" },
		groups = { dig_immediate = 3, crystalminer_block = 1 },
		is_ground_content = false,
		sounds = cm.node_sounds("hard"),
		on_secondary_use = air_place,
	})
end
for _, c in ipairs(INVENTORY_ORDER) do buildable[#buildable + 1] = "crystalminer:" .. c end
core.register_node("crystalminer:glass", {
	description = "Glass",
	drawtype = "glasslike",
	tiles = { "crystalminer_glass.png" },
	use_texture_alpha = "blend",
	paramtype = "light",
	sunlight_propagates = true,
	groups = { dig_immediate = 3, crystalminer_block = 1 },
	is_ground_content = false,
	sounds = cm.node_sounds("glass"),
	on_secondary_use = air_place,
})
buildable[#buildable + 1] = "crystalminer:glass"

-- Scenery players cannot dig (no dig groups). Sounds of hard stone unless extra.sounds says otherwise.
local function scenery(name, desc, tile, extra)
	local def = { description = desc, tiles = { tile }, groups = { not_in_creative_inventory = 1 }, is_ground_content = false,
		sounds = cm.node_sounds("hard") }
	for k, v in pairs(extra or {}) do def[k] = v end
	core.register_node("crystalminer:" .. name, def)
end
scenery("ground", "Ground", "crystalminer_ground.png", { sounds = cm.node_sounds("soft") })
scenery("dirt", "Dirt", "crystalminer_dirt.png", { sounds = cm.node_sounds("soft") })
scenery("floor", "Region floor", "crystalminer_floor.png")
scenery("floor_alt", "Region floor", "crystalminer_floor_alt.png")
for i = 0, 4 do scenery("border_" .. i, "Tier " .. i .. " border", "crystalminer_border_" .. i .. ".png") end
scenery("frame", "Region frame", "crystalminer_frame.png", {
	sounds = cm.node_sounds("glass"), drawtype = "glasslike", use_texture_alpha = "blend", paramtype = "light", sunlight_propagates = true,
})

-- Architecture and scenery (see decor.lua). None of it can be dug.
for _, n in ipairs({ "path", "brick", "stone_brick", "plaza", "pillar", "plaster", "slate", "slate_tile", "slate_grid", "slate_pillar" }) do
	scenery(n, title_case(n), "crystalminer_" .. n .. ".png")
end
scenery("light_strip", "Light strip", "crystalminer_light_strip.png", { paramtype = "light", light_source = 13 })
for i = 1, 4 do
	scenery("tier_lamp_" .. i, "Tier " .. i .. " lamp", "crystalminer_tier_lamp_" .. i .. ".png", { paramtype = "light", light_source = 12 })
end
for _, n in ipairs({ "planks", "bark" }) do
	scenery(n, title_case(n), "crystalminer_" .. n .. ".png", { sounds = cm.node_sounds("wood") })
end
scenery("hedge", "Hedge", "crystalminer_hedge.png", { drawtype = "allfaces_optional", paramtype = "light",
	sounds = cm.node_sounds("soft") })
scenery("leaves", "Leaves", "crystalminer_leaves.png", { drawtype = "allfaces_optional", paramtype = "light",
	sounds = cm.node_sounds("soft") })
scenery("lamp", "Lamp", "crystalminer_lamp.png", { paramtype = "light", light_source = 13 })
scenery("roof_glass", "Roof glass", "crystalminer_glass.png", {
	sounds = cm.node_sounds("glass"), drawtype = "glasslike", use_texture_alpha = "blend", paramtype = "light", sunlight_propagates = true,
})
scenery("fence", "Fence", "crystalminer_planks.png", {
	sounds = cm.node_sounds("wood"), drawtype = "nodebox", paramtype = "light", sunlight_propagates = true,
	node_box = {
		type = "connected",
		fixed = { -0.125, -0.5, -0.125, 0.125, 0.5, 0.125 },
		connect_front = { { -0.0625, 0.125, -0.5, 0.0625, 0.3125, -0.125 }, { -0.0625, -0.3125, -0.5, 0.0625, -0.125, -0.125 } },
		connect_back = { { -0.0625, 0.125, 0.125, 0.0625, 0.3125, 0.5 }, { -0.0625, -0.3125, 0.125, 0.0625, -0.125, 0.5 } },
		connect_left = { { -0.5, 0.125, -0.0625, -0.125, 0.3125, 0.0625 }, { -0.5, -0.3125, -0.0625, -0.125, -0.125, 0.0625 } },
		connect_right = { { 0.125, 0.125, -0.0625, 0.5, 0.3125, 0.0625 }, { 0.125, -0.3125, -0.0625, 0.5, -0.125, 0.0625 } },
	},
	connects_to = { "crystalminer:fence", "crystalminer:planks" },
})
for _, f in ipairs({ "flower_pink", "flower_blue", "flower_white" }) do
	scenery(f, "Flower", "crystalminer_" .. f .. ".png", {
		sounds = cm.node_sounds("soft"), drawtype = "plantlike", paramtype = "light", sunlight_propagates = true, walkable = false,
		selection_box = { type = "fixed", fixed = { -0.25, -0.5, -0.25, 0.25, 0.2, 0.25 } },
	})
end
for _, c in ipairs({ "cyan", "purple", "pink" }) do
	scenery("crystal_" .. c, "Crystal cluster", "crystalminer_crystal_" .. c .. ".png", {
		sounds = cm.node_sounds("glass"), drawtype = "plantlike", paramtype = "light", sunlight_propagates = true, walkable = false,
		use_texture_alpha = "blend", light_source = 6,
	})
	scenery("crystal_block_" .. c, "Crystal", "crystalminer_crystal_block_" .. c .. ".png", {
		sounds = cm.node_sounds("glass"), drawtype = "glasslike", paramtype = "light", sunlight_propagates = true, use_texture_alpha = "blend",
		light_source = 5,
	})
end

core.register_item(":", {
	type = "none",
	wield_image = "crystalminer_hand.png",
	wield_scale = { x = 1, y = 1, z = 2.5 },
	range = 12,
	tool_capabilities = {
		full_punch_interval = 0.3,
		max_drop_level = 0,
		groupcaps = { dig_immediate = { times = { [3] = 0 }, uses = 0, maxlevel = 1 } },
	},
})

core.register_alias("mapgen_stone", "crystalminer:dirt")
core.register_alias("mapgen_water_source", "crystalminer:glass")
core.register_alias("mapgen_river_water_source", "crystalminer:glass")

---------------------------------------------------------------------------- procedural crystal world

core.set_mapgen_setting("mg_name", "singlenode", true)

local c_air = core.get_content_id("air")
local c_ignore = core.get_content_id("ignore")

local MT = load_pure("mapgen_terrain")
cm.mapgen_terrain = MT
local mt_cids
local function get_mt_cids()
	if not mt_cids then mt_cids = MT.resolve_cids(core.get_content_id) end
	return mt_cids
end

do
	-- Reuse one VoxelManip content-ID buffer across every generated chunk so
	-- non-GC64 LuaJIT 2.1 (e.g. Minetest 5.4.1 on Ubuntu 22.04, 2 GB heap cap)
	-- does not allocate 32 MB/chunk during initial emerge bursts. Singlenode
	-- leaves param2 = 0 everywhere except the four junction waystones, which
	-- are oriented below via core.swap_node without copying a 16 MB p2 table.
	local mg_data_buf = {}

	core.register_on_generated(function(minp, maxp)
		if minp.y > 64 then return end
		local vm, emin, emax = core.get_mapgen_object("voxelmanip")
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(mg_data_buf)
		MT.generate_chunk(minp, maxp, data, nil, area, get_mt_cids())
		vm:set_data(data)
		vm:calc_lighting()
		vm:write_to_map()
		if maxp.y >= 1 and minp.y <= 1 then
			for _, j in ipairs(MT.JUNCTIONS) do
				local ws = j.waystone
				local wx, wy, wz = ws.x or ws[1], ws.y or ws[2], ws.z or ws[3]
				if wx >= minp.x and wx <= maxp.x and wy >= minp.y and wy <= maxp.y
					and wz >= minp.z and wz <= maxp.z then
					local pos = { x = wx, y = wy, z = wz }
					if ws.param2 and ws.param2 ~= 0 then
						core.swap_node(pos, { name = "crystalminer:waystone", param2 = ws.param2 })
					end
					local meta = core.get_meta(pos)
					meta:set_string("interact", j.interact or "continent_atlas")
					meta:set_string("infotext", "Symmetry Continent Atlas — " .. (j.name or j.label or j.id) .. " (click to open)")
				end
			end
		end
		collectgarbage("step", 200)
	end)
end

---------------------------------------------------------------------------- regions

-- Live regions: area (from content), engine region, dots to draw, symbol shown.
local regions = {}

--- HUD texture of the stereogram of a region's point group (its crystal class for a lattice):
-- poles of one general direction under every operation, seen from above with north up.
-- Drawn as in International Tables (stereo.lua): copies of a general point as dots (above) and
-- rings (below), axis symbols, and mirror planes as lines.
local P = load_pure("stereo")
local function stereogram_texture(region)
	return P.texture(P.marks(S, S.crystal_ops(region.group)), 128)
end
crystalminer.stereogram_texture = stereogram_texture

local function set_symmetry(live, symbol, generators)
	live.region = S.region(L.region_spec(live.area, generators))
	live.symbol = symbol
	live.dots = live.area.hidden and {} or E.dots(live.region)
	live.stereogram = (not live.area.hidden) and stereogram_texture(live.region) or nil
end

for _, a in ipairs(content.regions) do
	local live = { area = a }
	set_symmetry(live, a.symbol, a.generators)
	regions[#regions + 1] = live
end
crystalminer.regions = regions
function crystalminer.live_by_id(id)
	for _, live in ipairs(regions) do if live.area.id == id then return live end end
	return nil
end

region_at = function(pos)
	for _, live in ipairs(regions) do
		if S.contains_pos(live.region, pos.x, pos.y, pos.z) then return live end
	end
end

--- The region a player is in or standing next to. Without a margin: the region whose world
-- (the region, its plaza, gate and landscape) the player is in.
local world_box_of
local function region_near(pos, margin)
	if not margin and world_box_of then
		for _, live in ipairs(regions) do
			local b = world_box_of(live)
			if pos.x >= b.min[1] and pos.x < b.min[1] + b.size[1]
				and pos.y >= b.min[2] - 2 and pos.y <= b.min[2] + b.size[2] + 40
				and pos.z >= b.min[3] and pos.z < b.min[3] + b.size[3] then
				return live
			end
		end
		return nil
	end
	margin = margin or 2
	for _, live in ipairs(regions) do
		local r = live.region
		if pos.x >= r.min[1] - margin - 0.5 and pos.x <= r.min[1] + r.size[1] + margin - 0.5
			and pos.y >= r.min[2] - margin - 2 and pos.y <= r.min[2] + r.size[2] + margin
			and pos.z >= r.min[3] - margin - 0.5 and pos.z <= r.min[3] + r.size[3] + margin - 0.5 then
			return live
		end
	end
end

local function near_gate(pos)
	local b = G.box(content.gate.at)
	-- The displays and the floor in front of them, where visitors stand to look (to Gallery 1's north wall).
	return pos.x >= b.min[1] and pos.x <= b.min[1] + b.size[1]
		and pos.y >= GROUND_Y - 1 and pos.y <= GROUND_Y + 20
		and pos.z >= b.min[3] - 1 and pos.z <= b.min[3] + b.size[3] + 15
end

---------------------------------------------------------------------------- the Try-it Pad

-- A glass-edged box to build in (east, on the player's left), a result box (west) and four levers.
local PAD = content.tryit
local PAD_BUILD = { x = PAD.at[1] + 8, y = PAD.at[2], z = PAD.at[3] }
local PAD_RESULT = { x = PAD.at[1], y = PAD.at[2], z = PAD.at[3] }
local PAD_SIZE = 5
local LEVERS = {
	{ letter = "T", op = "translation", text = "T: slide", does = "slides your shape along, without turning it",
		w = { 1, 1, 1 }, x = PAD.at[1] + 9 },
	{ letter = "R", op = "rotation", text = "R: turn half a turn", does = "turns your shape half a turn",
		w = { -1, 1, -1 }, x = PAD.at[1] + 7 },
	{ letter = "M", op = "reflection", text = "M: mirror", does = "makes the mirror image of your shape",
		w = { -1, 1, 1 }, x = PAD.at[1] + 5 },
	{ letter = "I", op = "inversion", text = "I: through the centre",
		does = "sends every block of your shape through its centre point to the opposite side",
		w = { -1, -1, -1 }, x = PAD.at[1] + 3 },
}
local LEVER_Z = PAD.at[3] + 7

local function in_box(pos, corner)
	return pos.x >= corner.x and pos.x < corner.x + PAD_SIZE and pos.y >= corner.y and pos.y < corner.y + PAD_SIZE
		and pos.z >= corner.z and pos.z < corner.z + PAD_SIZE
end

local function near_pad(pos)
	return pos.x >= PAD.at[1] - 3 and pos.x <= PAD.at[1] + 16
		and pos.y >= GROUND_Y - 1 and pos.y <= GROUND_Y + 20
		and pos.z >= PAD.at[3] - 3 and pos.z <= PAD.at[3] + 11
end

--- Nodes built in the pad's build box, as doubled-coordinate keys for S.detect, and as a list.
local function pad_build()
	local keys, list = {}, {}
	for dx = 0, PAD_SIZE - 1 do
		for dy = 0, PAD_SIZE - 1 do
			for dz = 0, PAD_SIZE - 1 do
				local p = { x = PAD_BUILD.x + dx, y = PAD_BUILD.y + dy, z = PAD_BUILD.z + dz }
				local n = core.get_node(p).name
				if n ~= "air" and n ~= "ignore" then
					keys[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = n
					list[#list + 1] = { d = { dx - 2, dy - 2, dz - 2 }, name = n }
				end
			end
		end
	end
	return keys, list
end

--- Applies a lever to the build: clears the result box and draws the image. Returns whether the
-- build was empty and whether the result can be matched to the build by a proper motion.
-- snapshot (optional): { keys = ..., list = ... } captured when the lever was punched.
local function apply_lever(lever, snapshot)
	local keys, list
	if snapshot then
		keys, list = snapshot.keys, snapshot.list
	else
		keys, list = pad_build()
	end
	for dx = 0, PAD_SIZE - 1 do
		for dy = 0, PAD_SIZE - 1 do
			for dz = 0, PAD_SIZE - 1 do
				core.set_node({ x = PAD_RESULT.x + dx, y = PAD_RESULT.y + dy, z = PAD_RESULT.z + dz }, { name = "air" })
			end
		end
	end
	if #list == 0 then return true end
	local changed = {}
	for _, e in ipairs(list) do
		local p = {
			x = PAD_RESULT.x + 2 + lever.w[1] * e.d[1],
			y = PAD_RESULT.y + 2 + lever.w[2] * e.d[2],
			z = PAD_RESULT.z + 2 + lever.w[3] * e.d[3],
		}
		core.set_node(p, { name = e.name })
		changed[p.x .. "," .. p.y .. "," .. p.z] = true
	end
	free_trapped_players(changed)
	local improper = lever.w[1] * lever.w[2] * lever.w[3] < 0
	if not improper then return false, true end
	-- A mirror image matches the original only if the build has an improper symmetry of its own.
	local g = S.detect(keys)
	for _, o in ipairs(g.ops) do
		if S.det(o) < 0 then return false, true end
	end
	return false, false
end
crystalminer.apply_lever = apply_lever
crystalminer.LEVERS = LEVERS
crystalminer.PAD_BUILD, crystalminer.PAD_RESULT = PAD_BUILD, PAD_RESULT
crystalminer.LEVER_Z = LEVER_Z

local pending_lever = {}

local function predict_lever_formspec(lever)
	local body = "Lever " .. lever.letter .. " " .. lever.does
		.. ". The copy will appear in the box on the right, marked COPY.\n\n"
		.. "Guess first: if you could pick the copy up and turn it any way you like, "
		.. "could you make it look exactly like your shape?"
	return table.concat({
		UI.preamble(12.4, 5.35, { compact = true }),
		UI.compact_header(12.4, "Try-it Pad · Lever " .. lever.letter .. " Prediction", lever.text),
		"box[0.35,1.35;11.70,2.05;" .. UI.WELL .. "]",
		"hypertext[0.55,1.50;11.30,1.78;prompt;<global size=15 color=" .. UI.TEXT .. ">" .. UI.ht_esc(body) .. "]",
		UI.style_primary("yes"),
		"button[0.35,3.60;5.70,0.84;yes;Yes, I could turn it to match]",
		"button[6.35,3.60;5.70,0.84;no;No, it could never match]",
		"hypertext[0.45,4.62;11.50,0.50;foot;<global size=13 color=" .. UI.MUTED .. ">Then look at the COPY box to check.]",
	})
end
crystalminer.predict_lever_formspec = predict_lever_formspec

local function show_prediction(name, lever)
	-- Ask only once there is something to apply the lever to; snapshot the build so concurrent
	-- classmates editing PAD_BUILD cannot skew this student's prediction check.
	local keys, list = pad_build()
	if #list == 0 then
		crystalminer.say(name, "First build a shape in the glass box on the left, marked YOUR SHAPE: pick a block with keys 1 to 8 "
			.. "and right-click inside the box. Then hit a lever again.", "#FFFF60")
		return
	end
	pending_lever[name] = { lever = lever, keys = keys, list = list }
	core.show_formspec(name, "crystalminer:predict", predict_lever_formspec(lever))
end

for _, lever in ipairs(LEVERS) do
	scenery("lever_" .. lever.letter, lever.text, "crystalminer_lever_" .. lever.letter .. ".png", {
		paramtype = "light", light_source = 4,
		on_punch = function(_, _, puncher)
			if puncher and puncher:is_player() then show_prediction(puncher:get_player_name(), lever) end
		end,
		on_rightclick = function(_, _, clicker)
			if clicker and clicker:is_player() then show_prediction(clicker:get_player_name(), lever) end
		end,
	})
end

---------------------------------------------------------------------------- progress

local player_index

local function ensure_player_index()
	if player_index then return player_index end
	local raw = storage:get_string("progress_index")
	local parsed = raw ~= "" and core.deserialize(raw, true) or nil
	if type(parsed) == "table" then
		player_index = parsed
		return player_index
	end
	-- One-time migration for worlds saved before progress_index existed.
	player_index = {}
	for key in pairs(storage:to_table().fields) do
		local who = key:match("^progress:(.+)$")
		if who then player_index[who] = true end
	end
	storage:set_string("progress_index", core.serialize(player_index))
	return player_index
end

local function load_progress(name)
	local s = storage:get_string("progress:" .. name)
	local p = s ~= "" and core.deserialize(s, true) or nil
	if type(p) ~= "table" then return L.new_progress() end
	p.tier = tonumber(p.tier) or 0
	if type(p.answered) ~= "table" then p.answered = {} end
	p.challenge = tonumber(p.challenge) or 1
	return p
end

local progress_cache = {}

local function progress(name)
	if not progress_cache[name] then progress_cache[name] = load_progress(name) end
	return progress_cache[name]
end

local function peek_progress(name)
	if progress_cache[name] then return progress_cache[name] end
	return load_progress(name)
end

local function save_progress(name)
	storage:set_string("progress:" .. name, core.serialize(progress(name)))
	local idx = ensure_player_index()
	if not idx[name] then
		idx[name] = true
		storage:set_string("progress_index", core.serialize(idx))
	end
end

crystalminer.progress = progress
crystalminer.peek_progress = peek_progress

---------------------------------------------------------------------------- building

local function is_teacher(name)
	return core.check_player_privs(name, { teacher = true })
		or core.check_player_privs(name, { protection_bypass = true })
end
cm.is_teacher = is_teacher

local function unlocked(name, target)
	if type(target) ~= "table" then return false end
	local live = target.area and target
		or (target.id and crystalminer.live_by_id(target.id))
		or { area = target }
	local a = live.area
	if not a or a.tier == nil then return false end
	return progress(name).tier >= a.tier or hook("unlock_override", name, live) == true
end

-- Single allowlist: non-teachers may edit ONLY inside an unlocked symmetry region or PAD_BUILD.
-- Explicitly protects PAD_RESULT, world arrival plazas/signs/portals, museum walls/roof/exterior,
-- exhibit rooms, and surrounding flat terrain.
local old_is_protected = core.is_protected
function core.is_protected(pos, name)
	if not name or name == "" then return old_is_protected(pos, name) end
	if is_teacher(name) then return old_is_protected(pos, name) end
	if in_box(pos, PAD_BUILD) then return old_is_protected(pos, name) end
	local live = region_at(pos)
	if live and unlocked(name, live) then return old_is_protected(pos, name) end
	return true
end

local last_build_hint = {}

local function say_build_hint(name, msg, colour)
	local t = core.get_us_time() / 1e6
	if last_build_hint[name] and t - last_build_hint[name] < 3 then return end
	last_build_hint[name] = t
	core.chat_send_player(name, core.colorize(colour or "#FFFF60", msg))
end

core.register_on_protection_violation(function(pos, name)
	local live = region_at(pos)
	if live then
		say_build_hint(name, "This world is still locked — reach Tier " .. live.area.tier
			.. " to build in " .. live.area.name .. ". Try /quiz in your unlocked worlds!", "#FF6060")
	elseif in_box(pos, PAD_RESULT) then
		say_build_hint(name, "Build in the box on the left marked YOUR SHAPE; COPY shows the lever's result.")
	else
		local near = region_near(pos, 2)
		if near then
			if unlocked(name, near) then
				say_build_hint(name, "That's the border of " .. near.area.name .. " — place blocks inside the pale floor or glass frame!")
			else
				say_build_hint(name, "You can look around " .. near.area.name .. " now; building inside opens at Tier " .. near.area.tier .. " (/quiz).")
			end
		elseif near_pad(pos) then
			say_build_hint(name, "Build inside the glass box marked YOUR SHAPE on the left, then punch a lever.")
		else
			say_build_hint(name, "Museum halls and grounds are protected. Step into an unlocked symmetry world (or the Try-it Pad) to build!")
		end
	end
end)

local function is_solid_node(name)
	if name == "air" or name == "ignore" then return false end
	local def = core.registered_nodes[name]
	return not def or def.walkable ~= false
end

--- Moves any player whose hitbox [pos.x±0.3, pos.y..pos.y+1.7, pos.z±0.3] overlaps newly placed
--- blocks (or solid world geometry) up to the first free space, placing feet flush at y - 0.5
--- so heads never jam into ceilings, falling back to SPAWN if the column is solid.
free_trapped_players = function(changed)
	local eps = 1e-4
	for _, player in ipairs(core.get_connected_players()) do
		local pos = player:get_pos()
		if pos then
			local x0 = math.floor(pos.x - 0.3 + eps + 0.5)
			local x1 = math.floor(pos.x + 0.3 - eps + 0.5)
			local y0 = math.floor(pos.y + eps + 0.5)
			local y1 = math.floor(pos.y + 1.7 - eps + 0.5)
			local z0 = math.floor(pos.z - 0.3 + eps + 0.5)
			local z1 = math.floor(pos.z + 0.3 - eps + 0.5)
			local hit = false
			for x = x0, x1 do
				for y = y0, y1 do
					for z = z0, z1 do
						if changed then
							if changed[x .. "," .. y .. "," .. z] then hit = true; break end
						elseif is_solid_node(core.get_node({ x = x, y = y, z = z }).name) then
							hit = true; break
						end
					end
					if hit then break end
				end
				if hit then break end
			end
			if hit then
				local moved = false
				for y = y0, y0 + 40 do
					local clear = true
					for x = x0, x1 do
						for z = z0, z1 do
							if is_solid_node(core.get_node({ x = x, y = y, z = z }).name)
								or is_solid_node(core.get_node({ x = x, y = y + 1, z = z }).name) then
								clear = false; break
							end
						end
						if not clear then break end
					end
					if clear then
						player:set_pos({ x = pos.x, y = y - 0.5, z = pos.z })
						moved = true
						break
					end
				end
				if not moved then player:set_pos(SPAWN) end
			end
		end
	end
end
cm.free_trapped_players = free_trapped_players

-- Recent block placer ownership per region (for /challenge credit in shared classrooms).
local block_owners = {}
local function note_block_owner(live, pos, placer_name)
	if not live then return end
	local id = live.area.id
	local map = block_owners[id]
	if not map then
		if not placer_name then return end
		map = {}
		block_owners[id] = map
	end
	map[pos.x .. "," .. pos.y .. "," .. pos.z] = placer_name
end

local function copy_to_images(pos, node, placer_name)
	local live = region_at(pos)
	if not live then return end
	local owner = node.name ~= "air" and placer_name or nil
	note_block_owner(live, pos, owner)
	local changed = {}
	for _, im in ipairs(S.images(live.region, pos.x, pos.y, pos.z)) do
		if im.x ~= pos.x or im.y ~= pos.y or im.z ~= pos.z then
			core.set_node({ x = im.x, y = im.y, z = im.z }, node)
			note_block_owner(live, im, owner)
			changed[im.x .. "," .. im.y .. "," .. im.z] = true
		end
	end
	if node.name ~= "air" then free_trapped_players(changed) end
end
crystalminer.copy_to_images = copy_to_images

core.register_on_placenode(function(pos, newnode, placer)
	local name = placer and placer:is_player() and placer:get_player_name()
	if name then note_block_owner(region_at(pos), pos, name) end
	if name and hook("on_place", name, pos, { name = newnode.name }) then return true end
	copy_to_images(pos, { name = newnode.name }, name)
	if name and crystalminer.sound then crystalminer.sound("crystalminer_copy", name) end
	-- Blocks are free: do not take the item from the stack.
	return true
end)

core.register_on_dignode(function(pos, _, digger)
	local name = digger and digger:is_player() and digger:get_player_name()
	note_block_owner(region_at(pos), pos, nil)
	if name and hook("on_dig", name, pos) then return end
	copy_to_images(pos, { name = "air" })
end)

--- Right-click with a block while pointing at nothing: place it 3 nodes in front of the eyes, if
-- that is inside a region (or the Try-it Pad's build box). Floating regions need this.
place_in_air = function(itemstack, user)
	if not user or not user:is_player() then return end
	local name = user:get_player_name()
	local upos = user:get_pos()
	local eye = vector.add(upos, { x = 0, y = user:get_properties().eye_height or 1.625, z = 0 })
	local p = vector.round(vector.add(eye, vector.multiply(user:get_look_dir(), 3)))
	if not region_at(p) and not in_box(p, PAD_BUILD) then
		if region_near(upos) or near_pad(upos) then
			say_build_hint(name, "Aim into the open space inside the glass frame to place a floating block in mid-air.")
		end
		return
	end
	if core.get_node(p).name ~= "air" then return end
	if core.is_protected(p, name) then
		core.record_protection_violation(p, name)
		return
	end
	local node = { name = itemstack:get_name() }
	core.set_node(p, node)
	free_trapped_players({ [p.x .. "," .. p.y .. "," .. p.z] = true })
	note_block_owner(region_at(p), p, name)
	if hook("on_place", name, p, node) then return end
	copy_to_images(p, node, name)
	if crystalminer.sound then crystalminer.sound("crystalminer_copy", name) end
end
crystalminer.place_in_air = place_in_air

-- Blocks are free, so digging does not put them into the inventory, and pressing Q cannot drop
-- infinite blocks onto museum or world floors.
local old_handle_node_drops = core.handle_node_drops
function core.handle_node_drops(pos, drops, digger)
	if digger and digger:is_player() then return end
	return old_handle_node_drops(pos, drops, digger)
end

local old_item_drop = core.item_drop
function core.item_drop(itemstack, dropper, pos)
	if dropper and dropper:is_player() then return itemstack end
	return old_item_drop(itemstack, dropper, pos)
end

---------------------------------------------------------------------------- world construction

-- Earlier versions labelled regions with floating entities, which could be read from anywhere and
-- piled up on top of each other. Labels are now per-player HUD waypoints shown only nearby; any old
-- label entity removes itself when it loads.
core.register_entity("crystalminer:label", {
	initial_properties = { visual = "sprite", textures = { "crystalminer_blank.png" }, static_save = false, pointable = false },
	on_activate = function(self) self.object:remove() end,
})

local function fill(x0, x1, y0, y1, z0, z1, name)
	for x = x0, x1 do
		for y = y0, y1 do
			for z = z0, z1 do core.set_node({ x = x, y = y, z = z }, { name = name }) end
		end
	end
end

--- Edges of the box between two corners (inclusive), in frame nodes.
local function frame_edges(x0, x1, y0, y1, z0, z1)
	for x = x0, x1 do
		for y = y0, y1 do
			for z = z0, z1 do
				local n = ((x == x0 or x == x1) and 1 or 0) + ((y == y0 or y == y1) and 1 or 0) + ((z == z0 or z == z1) and 1 or 0)
				if n >= 2 then core.set_node({ x = x, y = y, z = z }, { name = "crystalminer:frame" }) end
			end
		end
	end
end

--- Loads a region's map blocks, so set_node works there even when no player is nearby.
local function load_region(r)
	core.load_area({ x = r.min[1], y = r.min[2], z = r.min[3] },
		{ x = r.min[1] + r.size[1] - 1, y = r.min[2] + r.size[2] - 1, z = r.min[3] + r.size[3] - 1 })
end

local fill_data_buf, fill_p2_buf = {}, {}

--- Fills a box with one node quickly, through a VoxelManip (with set_node fallback when mocked).
local function fill_fast(x0, x1, y0, y1, z0, z1, name)
	if not (core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea")) then
		fill(x0, x1, y0, y1, z0, z1, name)
		return
	end
	local vm = core.get_voxel_manip()
	local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
	local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
	local data = vm:get_data(fill_data_buf)
	local has_p2 = vm.get_param2_data and vm.set_param2_data
	local p2data = has_p2 and vm:get_param2_data(fill_p2_buf) or nil
	local id = core.get_content_id(name)
	for z = z0, z1 do
		for y = y0, y1 do
			local vi = area:index(x0, y, z)
			for _ = x0, x1 do
				data[vi] = id
				if p2data then p2data[vi] = 0 end
				vi = vi + 1
			end
		end
	end
	vm:set_data(data)
	if p2data then vm:set_param2_data(p2data) end
	vm:write_to_map(true)
end
cm.fill_fast = fill_fast

--- Writes a batch of { x, y, z, name, p2? } node placements through a single VoxelManip pass,
--- reusing scratch buffers fill_data_buf / fill_p2_buf (with set_node fallback when mocked).
local function write_batch(list)
	if #list == 0 then return end
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local x0, y0, z0 = list[1].x, list[1].y, list[1].z
		local x1, y1, z1 = x0, y0, z0
		for i = 2, #list do
			local p = list[i]
			if p.x < x0 then x0 = p.x elseif p.x > x1 then x1 = p.x end
			if p.y < y0 then y0 = p.y elseif p.y > y1 then y1 = p.y end
			if p.z < z0 then z0 = p.z elseif p.z > z1 then z1 = p.z end
		end
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(fill_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data(fill_p2_buf) or nil
		local cid_cache = {}
		for _, p in ipairs(list) do
			local nname = p.name
			local cid = cid_cache[nname]
			if not cid then
				cid = core.get_content_id(nname)
				cid_cache[nname] = cid
			end
			local vi = area:index(p.x, p.y, p.z)
			data[vi] = cid
			if p2data then p2data[vi] = p.p2 or 0 end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for _, p in ipairs(list) do
			core.set_node({ x = p.x, y = p.y, z = p.z }, { name = p.name, param2 = p.p2 or 0 })
		end
	end
end
cm.write_batch = write_batch

local function collect_frame_edges(out, x0, x1, y0, y1, z0, z1)
	for x = x0, x1 do
		for y = y0, y1 do
			for z = z0, z1 do
				local n = ((x == x0 or x == x1) and 1 or 0) + ((y == y0 or y == y1) and 1 or 0) + ((z == z0 or z == z1) and 1 or 0)
				if n >= 2 then out[#out + 1] = { x = x, y = y, z = z, name = "crystalminer:frame" } end
			end
		end
	end
end

local function build_region(live)
	local r = live.region
	local x0, x1 = r.min[1] - 1, r.min[1] + r.size[1]
	local z0, z1 = r.min[3] - 1, r.min[3] + r.size[3]
	local has_frame = r.min[2] > GROUND_Y + 1
	local y1 = has_frame and (r.min[2] + r.size[2]) or GROUND_Y
	load_region({
		min = { x0, GROUND_Y, z0 },
		size = { r.size[1] + 2, math.max(1, r.min[2] + r.size[2] - GROUND_Y + 1), r.size[3] + 2 },
	})
	local border = "crystalminer:border_" .. math.min(live.area.tier, 4)
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = GROUND_Y, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(fill_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data(fill_p2_buf) or nil
		local cid_border = core.get_content_id(border)
		local cid_floor = core.get_content_id("crystalminer:floor")
		local cid_alt = r.cell and core.get_content_id("crystalminer:floor_alt") or cid_floor
		for z = z0, z1 do
			local z_edge = (z == z0 or z == z1)
			local cz = r.cell and math.floor((z - r.min[3]) / r.cell[3]) or 0
			local vi = area:index(x0, GROUND_Y, z)
			for x = x0, x1 do
				local cid
				if z_edge or x == x0 or x == x1 then
					cid = cid_border
				elseif r.cell and (math.floor((x - r.min[1]) / r.cell[1]) + cz) % 2 == 1 then
					cid = cid_alt
				else
					cid = cid_floor
				end
				data[vi] = cid
				if p2data then p2data[vi] = 0 end
				vi = vi + 1
			end
		end
		if has_frame then
			local fy0, fy1 = r.min[2] - 1, r.min[2] + r.size[2]
			local cid_frame = core.get_content_id("crystalminer:frame")
			for z = z0, z1 do
				local on_z = (z == z0 or z == z1) and 1 or 0
				for y = fy0, fy1 do
					local on_yz = on_z + ((y == fy0 or y == fy1) and 1 or 0)
					if on_yz >= 1 then
						for x = x0, x1 do
							if on_yz + ((x == x0 or x == x1) and 1 or 0) >= 2 then
								local vi = area:index(x, y, z)
								data[vi] = cid_frame
								if p2data then p2data[vi] = 0 end
							end
						end
					end
				end
			end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for x = x0, x1 do
			for z = z0, z1 do
				local edge = x == x0 or x == x1 or z == z0 or z == z1
				local floor = "crystalminer:floor"
				-- In lattice regions, alternate the floor tint cell by cell so the unit cells show.
				if r.cell and (math.floor((x - r.min[1]) / r.cell[1]) + math.floor((z - r.min[3]) / r.cell[3])) % 2 == 1 then
					floor = "crystalminer:floor_alt"
				end
				core.set_node({ x = x, y = GROUND_Y, z = z }, { name = edge and border or floor })
			end
		end
		if has_frame then
			frame_edges(x0, x1, r.min[2] - 1, r.min[2] + r.size[2], z0, z1)
		end
	end
end

local function build_gate()
	local at = content.gate.at
	local b = G.box(at)
	-- Clear first: the layout changed between versions. The gate stands inside the museum, so its
	-- floor is the museum's.
	fill_fast(b.min[1], b.min[1] + b.size[1] - 1, b.min[2], b.min[2] + b.size[2] - 1, b.min[3], b.min[3] + b.size[3] - 1, "air")
	fill_fast(b.min[1], b.min[1] + b.size[1] - 1, GROUND_Y, GROUND_Y, b.min[3], b.min[3] + b.size[3] - 1, "crystalminer:plaza")
	local batch = {}
	for _, d in ipairs(G.displays(at)) do
		fill_fast(d.floor[1], d.floor[2], GROUND_Y, GROUND_Y, d.floor[3], d.floor[4], "crystalminer:floor")
		local nname = "crystalminer:" .. d.colour
		for _, p in ipairs(d.original) do batch[#batch + 1] = { x = p.x, y = p.y, z = p.z, name = nname } end
		for _, p in ipairs(d.copy) do batch[#batch + 1] = { x = p.x, y = p.y, z = p.z, name = nname } end
	end
	write_batch(batch)
end

local function build_pad()
	local at = PAD.at
	fill_fast(at[1] - 2, at[1] + 14, GROUND_Y, GROUND_Y, at[3] - 2, at[3] + 9, "crystalminer:floor")
	fill_fast(at[1] - 2, at[1] + 14, GROUND_Y + 1, GROUND_Y + 7, at[3] - 2, at[3] + 9, "air")
	local batch = {}
	for _, c in ipairs({ PAD_BUILD, PAD_RESULT }) do
		collect_frame_edges(batch, c.x - 1, c.x + PAD_SIZE, c.y - 1, c.y + PAD_SIZE, c.z - 1, c.z + PAD_SIZE)
	end
	for _, lever in ipairs(LEVERS) do
		batch[#batch + 1] = { x = lever.x, y = GROUND_Y + 1, z = LEVER_Z, name = "crystalminer:lever_" .. lever.letter }
	end
	write_batch(batch)
end

--- The part of the map one region's world uses (region, architecture, plaza and landscape).
-- Centred on the continent grid centre (gcx, gcz) with R = ISLAND_RADIUS + 1 = 69 (<= WORLD_FLAT_R = 70)
-- so every decor.lua placement (<= +/-68) is emerged while inter-world avenues (d >= 69),
-- avenue lamp posts (d = 73), and surrounding terrain slopes (d >= 71) stay untouched.
local function world_box(live)
	local b = D.extent(live.region)
	local g = WB.grid_info(live.area and live.area.id or b)
	local cx = g and g.gcx or b.cx
	local cz = g and g.gcz or math.floor((b.z0 + b.z1) / 2)
	local R = D.ISLAND_RADIUS + 1
	local z0 = math.min(cz - R, D.plaza(live.region).z0 - 4)
	return { min = { cx - R, GROUND_Y - 1, z0 }, size = { 2 * R + 1, b.y1 + 12, cz + R - z0 + 1 } }
end
cm.world_box = world_box
world_box_of = function(live)
	live.world_box = live.world_box or world_box(live)
	return live.world_box
end

--- Writes one world's decor placements through a single VoxelManip pass, reusing scratch buffers.
local function write_decor_batch(list)
	if #list == 0 then return end
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local x0, y0, z0 = list[1].x, list[1].y, list[1].z
		local x1, y1, z1 = x0, y0, z0
		for i = 2, #list do
			local p = list[i]
			if p.x < x0 then x0 = p.x elseif p.x > x1 then x1 = p.x end
			if p.y < y0 then y0 = p.y elseif p.y > y1 then y1 = p.y end
			if p.z < z0 then z0 = p.z elseif p.z > z1 then z1 = p.z end
		end
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(fill_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data(fill_p2_buf) or nil
		local cid_cache = {}
		for _, p in ipairs(list) do
			local nname = "crystalminer:" .. (p.n == "glass" and "roof_glass" or p.n)
			local cid = cid_cache[nname]
			if not cid then
				cid = core.get_content_id(nname)
				cid_cache[nname] = cid
			end
			local vi = area:index(p.x, p.y, p.z)
			data[vi] = cid
			if p2data then p2data[vi] = p.p2 or 0 end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for _, p in ipairs(list) do
			core.set_node({ x = p.x, y = p.y, z = p.z }, {
				name = "crystalminer:" .. (p.n == "glass" and "roof_glass" or p.n),
				param2 = p.p2 or 0,
			})
		end
	end
end

local function build_decor()
	for _, live in ipairs(regions) do
		local list = D.region(live.region, live.area.style)
		local island_nodes, stats = D.island(live.region, live.area.style, live.area.id)
		-- Cache lightweight signs/lecterns/meta so worlds.lua skips a redundant second D.island() run.
		live._world_extras = stats and {
			signs = stats.signs,
			lecterns = stats.lecterns,
			meta = stats.meta,
		} or nil
		for _, p in ipairs(island_nodes) do
			list[#list + 1] = p
		end
		write_decor_batch(list)
		collectgarbage("step", 200)
	end
end

local world_ready = false
local on_world_ready = {}
local building_hud = {}

local function clear_building_hud(name)
	local id = building_hud[name]
	if not id then return end
	building_hud[name] = nil
	local player = core.get_player_by_name(name)
	if player then player:hud_remove(id) end
end

local function flush_world_ready()
	local cbs = on_world_ready
	on_world_ready = {}
	for _, f in ipairs(cbs) do f() end
end

local function build_world()
	-- First clear what must be empty (the museum's volume), then build.
	for _, f in ipairs(cm.on_clear) do f() end
	fill_data_buf, fill_p2_buf = {}, {}
	collectgarbage("collect")
	build_decor()
	-- The gate and the Try-it Pad first: the museum's walls are then built around them.
	build_gate()
	build_pad()
	for _, f in ipairs(cm.before_build) do f() end
	collectgarbage("collect")
	for _, live in ipairs(regions) do build_region(live) end
	for _, f in ipairs(cm.on_build) do f() end
	for _, live in ipairs(regions) do live._world_extras = nil end
	fill_data_buf, fill_p2_buf = {}, {}
	collectgarbage("collect")
	storage:set_string("world_version", WORLD_VERSION)
	world_ready = true
	free_trapped_players()
	for _, player in ipairs(core.get_connected_players()) do
		clear_building_hud(player:get_player_name())
	end
	flush_world_ready()
end

-- Evidence for the self-test: a map chunk inside the built area that is generated after the build
-- started overwrites what the build put there (cm.emerge_stats.late counts them).
local built_boxes
core.register_on_generated(function(minp, maxp)
	if not built_boxes then return end
	for _, b in ipairs(built_boxes) do
		if maxp.x >= b.min[1] and minp.x < b.min[1] + b.size[1] and maxp.y >= b.min[2] and minp.y < b.min[2] + b.size[2]
			and maxp.z >= b.min[3] and minp.z < b.min[3] + b.size[3] then
			cm.emerge_stats.late = (cm.emerge_stats.late or 0) + 1
			core.log("warning", "[crystalminer] map chunk at " .. core.pos_to_string(minp) .. " generated after the build")
			return
		end
	end
end)

core.after(0, function()
	if storage:get_string("world_version") == WORLD_VERSION then
		world_ready = true
		flush_world_ready()
		return
	end
	-- Generate the parts of the map the world uses (the museum and each region's world, which lie
	-- far apart), then build on them.
	local boxes = {}
	for _, live in ipairs(regions) do boxes[#boxes + 1] = world_box(live) end
	for _, b in ipairs(cm.extra_boxes) do boxes[#boxes + 1] = b end
	-- Every block of every box must really exist before the build. A block comes back CANCELLED
	-- when another emerge thread is still generating its map chunk (Luanti runs up to 4 of them for a
	-- singlenode map), for instance for a player who has just joined; that chunk would then be
	-- written over the build when it is finished, cutting away part of the museum or a world. So
	-- such blocks are asked for again, a moment later, until each one is there.
	local st = { retries = 0, gave_up = 0 }
	cm.emerge_stats = st
	local MAX_TRIES = 150
	local outstanding = 0
	for _, b in ipairs(boxes) do
		local n = 1
		for i = 1, 3 do
			n = n * (math.floor((b.min[i] + b.size[i] - 1) / 16) - math.floor(b.min[i] / 16) + 1)
		end
		outstanding = outstanding + n
	end
	st.total = outstanding
	local function request(pos1, pos2, tries)
		core.emerge_area(pos1, pos2, function(blockpos, action)
			st[action] = (st[action] or 0) + 1
			local failed = action == core.EMERGE_CANCELLED or action == core.EMERGE_ERRORED
			if failed and tries < MAX_TRIES then
				st.retries = st.retries + 1
				local p = { x = blockpos.x * 16, y = blockpos.y * 16, z = blockpos.z * 16 }
				core.after(0.2, function() request(p, p, tries + 1) end)
				return
			end
			if failed then
				st.gave_up = st.gave_up + 1
				core.log("error", "[crystalminer] map block " .. core.pos_to_string(blockpos) .. " could not be generated")
			end
			outstanding = outstanding - 1
			if outstanding == 0 then
				built_boxes = boxes
				build_world()
			end
		end)
	end
	for _, b in ipairs(boxes) do
		request({ x = b.min[1], y = b.min[2], z = b.min[3] },
			{ x = b.min[1] + b.size[1] - 1, y = b.min[2] + b.size[2] - 1, z = b.min[3] + b.size[3] - 1 }, 1)
	end
end)

crystalminer.when_ready = function(f)
	if world_ready then f() else on_world_ready[#on_world_ready + 1] = f end
end

---------------------------------------------------------------------------- labels (HUD waypoints)

--- Everything that gets a floating label: key, text, world position.
local function label_targets()
	local out = {}
	local at = content.gate.at
	out[#out + 1] = { key = "gate", text = "Symmetry Gate: type /quiz", pos = { x = at[1] + 22, y = at[2] + 10, z = at[3] } }
	for _, d in ipairs(G.displays(at)) do
		out[#out + 1] = { key = "display_" .. d.letter, text = "Display " .. d.letter, pos = d.label }
	end
	out[#out + 1] = { key = "pad", text = "Try-it Pad: build, then punch a lever",
		pos = { x = PAD.at[1] + 6, y = PAD.at[2] + 7, z = PAD.at[3] + 2 } }
	out[#out + 1] = { key = "pad_build", text = "Your shape", pos = { x = PAD_BUILD.x + 2, y = PAD_BUILD.y + 5.5, z = PAD_BUILD.z + 2 } }
	out[#out + 1] = { key = "pad_result", text = "Result", pos = { x = PAD_RESULT.x + 2, y = PAD_RESULT.y + 5.5, z = PAD_RESULT.z + 2 } }
	for _, live in ipairs(regions) do
		local r = live.region
		out[#out + 1] = {
			key = "region_" .. live.area.id, region = live,
			pos = { x = r.min[1] + r.size[1] / 2 - 0.5, y = r.min[2] + r.size[2] + 1.5, z = r.min[3] + r.size[3] / 2 - 0.5 },
		}
	end
	return out
end
-- Floating labels gave way to real signs (signs.lua); modules may still add a label with
-- cm.add_label for places that have no wall to hang a sign on.
local LABELS = {}
local _ = label_targets
cm.labels = LABELS
--- Adds a floating label: { key, text, pos }, shown to players within LABEL_RANGE.
function cm.add_label(t) LABELS[#LABELS + 1] = t end

local function label_text(name, t)
	if not t.region then return t.text end
	local a = t.region.area
	local locked = not unlocked(name, t.region)
	return a.name .. " (" .. t.region.symbol .. "), tier " .. a.tier .. (locked and ", locked" or "")
end

local shown_labels = {}

local function update_labels(player)
	local name = player:get_player_name()
	local pos = player:get_pos()
	local shown = shown_labels[name] or {}
	shown_labels[name] = shown
	for _, t in ipairs(LABELS) do
		local dx, dz = t.pos.x - pos.x, t.pos.z - pos.z
		local near = dx * dx + dz * dz <= LABEL_RANGE * LABEL_RANGE
		local text = near and label_text(name, t) or nil
		local cur = shown[t.key]
		if cur and cur.text ~= text then
			player:hud_remove(cur.id)
			shown[t.key] = nil
		end
		if text and not shown[t.key] then
			local id = player:hud_add({
				hud_elem_type = "waypoint", type = "waypoint",
				name = text, text = "", precision = 0, number = 0xFFD700, world_pos = t.pos,
			})
			shown[t.key] = { id = id, text = text }
		end
	end
end

local function refresh_labels(name)
	local player = core.get_player_by_name(name)
	if player then update_labels(player) end
end

---------------------------------------------------------------------------- messages

local function say(name, text, colour)
	core.chat_send_player(name, colour and core.colorize(colour, text) or text)
end

local title_hud = {}     -- name -> { id = HUD id, seq = monotonic seq }
local next_title_seq = 0

local function show_title(player, text, subtitle)
	local pname = player:get_player_name()
	local prev = title_hud[pname]
	if prev then
		player:hud_remove(prev.id)
		title_hud[pname] = nil
	end
	local def = {
		hud_elem_type = "text", type = "text",
		position = { x = 0.5, y = 0.25 }, alignment = { x = 0, y = 0 },
		text = text .. (subtitle and ("\n" .. subtitle) or ""),
		number = 0xFFD700, size = { x = 2, y = 0 }, z_index = 100,
	}
	next_title_seq = next_title_seq + 1
	local seq = next_title_seq
	local id = player:hud_add(def)
	title_hud[pname] = { id = id, seq = seq }
	core.after(3.5, function()
		local cur = title_hud[pname]
		if cur and cur.seq == seq then
			title_hud[pname] = nil
			local p = core.get_player_by_name(pname)
			if p then p:hud_remove(cur.id) end
		end
	end)
end

local function welcome(name)
	say(name, "crystalminer", "#40C0FF")
	for _, l in ipairs(content.intro) do say(name, l) end
	say(name, "Lost? Type /map for the visual world map, /track <place> for a 3D beacon, /home (/spawn) for the foyer, or press V for the minimap. /explain & /guide help anytime.", "#A0A0A0")
end

-- Element kinds, their legend entries and the colours that mark them.
local LEGEND = {
	{ "axis2", "2-fold axis (lens)" }, { "axis3", "3-fold axis (triangle; with a ring if it is also a -3 axis)" },
	{ "axis4", "4-fold axis (square)" }, { "rotoinversion", "-4 axis (square with a lens)" },
	{ "mirror", "mirror plane (dots across a sheet)" },
	{ "inversion", "inversion centre (white disc)" }, { "lattice", "unit-cell edges" },
}

local function legend(live)
	local present = {}
	for _, d in ipairs(live.dots) do present[d.colour] = true end
	local parts = {}
	for _, l in ipairs(LEGEND) do
		if present[E.COLOURS[l[1]]] then parts[#parts + 1] = core.colorize(E.COLOURS[l[1]], l[2]) end
	end
	return parts
end

local function explain(name, live, with_title)
	local player = core.get_player_by_name(name)
	local p = progress(name)
	local a = live.area
	local is_unlocked = unlocked(name, live)
	if with_title and player then
		show_title(player, a.name, "Symmetry " .. live.symbol .. (not is_unlocked and ("  (locked: tier " .. a.tier .. ")") or ""))
	end
	say(name, "-- " .. a.name .. " (" .. live.symbol .. ") --", "#FFD700")
	if not is_unlocked then
		say(name, "You can look around, but building here unlocks at tier " .. a.tier
			.. ". Finish the quizzes of tier " .. p.tier .. " first (/quiz).", "#A0A0A0")
		return
	end
	-- The steps are in the guide window (first visit, or /explain) and on the boards by the plaza.
	if a.tier == 0 or not crystalminer.GUIDES[a.id] then
		for _, l in ipairs(L.explanation(a, math.max(p.tier, a.tier))) do say(name, l) end
	else
		say(name, (crystalminer.GUIDES[a.id].steps[1] or "") .. "  " .. core.colorize("#A0A0A0", "(/explain shows all the steps)"))
	end
	if a.showcase and storage:get_string("showcase:" .. a.id) == "1" then
		say(name, "Example build: " .. a.showcase.text, "#80E0FF")
	end
	local parts = legend(live)
	if #parts > 0 then
		say(name, "Marked: " .. table.concat(parts, ", ") .. ". " .. core.colorize("#A0A0A0", "/elements chooses which to show."))
	end
	for _, q in ipairs(L.questions(a, p.tier)) do
		if not p.answered[q.id] then
			say(name, "Type /quiz for questions about this region.", "#40C0FF")
			break
		end
	end
end

-- Per player: HUD ids of the stereogram, and whether it is switched off.
local stereo_hud, stereo_off = {}, {}

local function update_stereogram(player, live)
	local name = player:get_player_name()
	local cur = stereo_hud[name]
	if cur then
		if cur.bg then player:hud_remove(cur.bg) end
		player:hud_remove(cur.image)
		player:hud_remove(cur.text)
		stereo_hud[name] = nil
	end
	if not live or not live.stereogram or stereo_off[name] or not unlocked(name, live) then return end
	local n = #S.linear_parts(live.region.group).ops
	stereo_hud[name] = {
		bg = player:hud_add({
			hud_elem_type = "image", type = "image", position = { x = 1, y = 1 }, alignment = { x = -1, y = -1 },
			offset = { x = -10, y = -34 }, scale = { x = 29, y = 3 }, text = "crystalminer_hud_bg.png", z_index = 49,
		}),
		image = player:hud_add({
			hud_elem_type = "image", type = "image", position = { x = 1, y = 1 }, alignment = { x = -1, y = -1 },
			offset = { x = -16, y = -86 }, scale = { x = 1.6, y = 1.6 }, text = live.stereogram, z_index = 50,
		}),
		text = player:hud_add({
			hud_elem_type = "text", type = "text", position = { x = 1, y = 1 }, alignment = { x = -1, y = -1 },
			offset = { x = -16, y = -40 }, number = 0xE0E0E0, z_index = 50,
			text = "Stereogram of " .. (live.region.cell and ("the crystal class of " .. live.symbol) or live.symbol)
				.. ": " .. n .. " copies of one direction\ndots above, rings below; symbols mark axes, lines mirrors; north up",
		}),
	}
end
crystalminer.update_stereogram = update_stereogram

local function explain_pad(name, with_title)
	local player = core.get_player_by_name(name)
	if with_title and player then show_title(player, PAD.name, "Build, predict, then see") end
	say(name, "-- " .. PAD.name .. " --", "#FFD700")
	say(name, "Build a shape in the box marked YOUR SHAPE, then hit a lever.  "
		.. core.colorize("#A0A0A0", "(/explain shows all the steps)"))
end

---------------------------------------------------------------------------- daylight

-- Night makes the colours and symbols hard to see, so by default it stays day. The clock is reset
-- from time to time instead of changing time_speed, which would also change other games.
if core.settings:get_bool("crystalminer.always_day", true) then
	local day_timer = 9
	core.register_globalstep(function(dtime)
		day_timer = day_timer + dtime
		if day_timer < 10 then return end
		day_timer = 0
		local t = core.get_timeofday()
		if t < 0.3 or t > 0.7 then core.set_timeofday(0.5) end
	end)
end

---------------------------------------------------------------------------- tracking and visuals

local current_area = {}
-- Which kinds of symmetry element each player sees; nil means all.
local element_filter = {}
local timer = 0

-- Symmetry markers: one endless particle spawner per dot and player (see E.sync_markers).
-- markers[name] is that player's state; marker_api is swappable so the self-test can count calls.
local markers = {}
local marker_api = { add = core.add_particlespawner, delete = core.delete_particlespawner }
crystalminer.markers, crystalminer.marker_api = markers, marker_api

--- Shows player name the markers of region live (nil: none), honouring /elements and locks.
local function sync_markers(name, live)
	local filter = element_filter[name]
	local dots = live and filter ~= "none" and unlocked(name, live) and live.dots or nil
	markers[name] = E.sync_markers(markers[name], dots, filter,
		function(d) return marker_api.add(E.marker_def(d, name)) end,
		function(id) marker_api.delete(id, name) end)
end
crystalminer.sync_markers = sync_markers

local BIOME_LABELS = {
	highlands = "Crystal Highlands",
	forest = "Symmetry Pine Forest",
	canyon = "Stratified Crystal Canyon",
	badlands = "Basalt Symmetry Badlands",
	geode_caverns = "Subterranean Geode Caverns",
}

local function zone_at(pos)
	local ry = pos.y - GROUND_Y
	if cm.town_layout and cm.town_layout.zone_at then
		local tz = cm.town_layout.zone_at(pos.x, pos.z, ry)
		if tz then return tz end
	end
	if ry > -5 and cm.campus_layout and cm.campus_layout.zone_at then
		local cz = cm.campus_layout.zone_at(pos.x, pos.z)
		if cz then return cz end
	end
	if ry > -5 then
		for _, j in ipairs(MT.JUNCTIONS) do
			local dx, dz = pos.x - j.cx, pos.z - j.cz
			local r = j.plaza_radius or 12
			if dx * dx + dz * dz <= r * r then
				return { id = j.id, name = j.name or j.label or j.id }
			end
		end
		if MT.flat_weight(pos.x, pos.z) > 0.5 then
			local b = MT.biome_at(pos.x, pos.z)
			return { id = "biome_" .. b, name = BIOME_LABELS[b] or b }
		end
	elseif MT.is_cave and MT.is_cave(pos.x, ry, pos.z) then
		return { id = "biome_geode_caverns", name = BIOME_LABELS.geode_caverns }
	end
	return nil
end
cm.zone_at = zone_at

local function area_id_at(pos)
	local live = region_near(pos)
	if live then return live.area.id, live end
	if near_gate(pos) then return content.gate.id end
	if near_pad(pos) then return PAD.id end
	return ""
end

core.register_globalstep(function(dtime)
	timer = timer + dtime
	if timer >= 0.5 then
		timer = 0
		for _, player in ipairs(core.get_connected_players()) do
			local name = player:get_player_name()
			local pos = player:get_pos()
			local id, live = area_id_at(pos)
			if id ~= current_area[name] then
				current_area[name] = id
				update_stereogram(player, live)
				hook("on_area", name, id, live)
				if live then
					explain(name, live, true)
				elseif id == content.gate.id then
					show_title(player, "Symmetry Gate", "Type /quiz to test yourself")
				elseif id == PAD.id then
					explain_pad(name, true)
				end
			end
			update_labels(player)
			-- Sends packets only when what the player should see changed.
			sync_markers(name, live or (crystalminer.exhibit_live_at and crystalminer.exhibit_live_at(pos)))
		end
	end
end)

---------------------------------------------------------------------------- progress board (inventory screen)

local function area_status(p, a)
	local qs = L.questions(a, p.tier)
	local done = 0
	for _, q in ipairs(qs) do if p.answered[q.id] then done = done + 1 end end
	return done, #qs
end

local function board_formspec(name)
	local p = progress(name)
	local rows = {}
	for _, a in ipairs(L.areas(content)) do
		local done, total = area_status(p, a)
		if total > 0 then rows[#rows + 1] = { a = a, done = done, total = total } end
	end
	local row_count = math.max(#rows, 1)
	local panel_y = 1.68
	local row_h = 0.66
	local panel_h = 0.24 + row_count * row_h
	local act_y = panel_y + panel_h + 0.20
	local inv_y = act_y + 0.90
	local inv_h = 5.55
	local h = inv_y + inv_h + 0.35
	local w = 12.6

	local rem = L.remaining(content, p)
	local sub = (content.tiers[p.tier] or "") .. "  ·  " .. (rem == 0 and "All questions complete!" or (plural(rem, "question") .. " left"))
	local fs = {
		UI.preamble(w, h),
		UI.header(w, "Progress Board · Tier " .. p.tier, sub, { close_name = "close" }),
		"box[0.35," .. string.format("%.2f", panel_y) .. ";11.90," .. string.format("%.2f", panel_h) .. ";" .. UI.PANEL .. "]",
	}
	local y = panel_y + 0.12
	if #rows == 0 then
		fs[#fs + 1] = "box[0.50," .. string.format("%.2f", y) .. ";11.60,0.56;" .. UI.CARD_DARK .. "]"
		fs[#fs + 1] = "hypertext[0.70," .. string.format("%.2f", y + 0.14)
			.. ";11.20,0.36;empty_row;<global size=14 color=" .. UI.SUB
			.. ">You've finished every question here! Head to the Free Lab for <b>/challenge</b> or explore with <b>/map</b>.]"
	else
		for i, r in ipairs(rows) do
			local done_all = (r.done == r.total)
			local row_bg = done_all and UI.CARD_OK or UI.CARD_DARK
			local st_col = done_all and UI.OK_TEXT or UI.WARN_TEXT
			local st_txt = done_all and "Done" or (r.done .. " of " .. r.total)
			fs[#fs + 1] = string.format("box[0.50,%.2f;11.60,0.56;%s]", y, row_bg)
			fs[#fs + 1] = string.format("hypertext[0.70,%.2f;5.40,0.40;rn_%d;<global size=14 color=%s><b>%s</b>]",
				y + 0.12, i, UI.TEXT, UI.ht_esc(r.a.name))
			fs[#fs + 1] = string.format("hypertext[6.20,%.2f;3.25,0.40;rs_%d;<global size=14 color=%s><b>%s</b>]",
				y + 0.12, i, st_col, UI.ht_esc(st_txt))
			fs[#fs + 1] = string.format("button[9.65,%.2f;2.30,0.48;go_%s;Go there]", y + 0.04, r.a.id)
			y = y + row_h
		end
	end
	fs[#fs + 1] = UI.style_primary("open_map")
	fs[#fs + 1] = UI.style_accent("go_foyer")
	fs[#fs + 1] = string.format("button[0.35,%.2f;3.80,0.72;open_map;World Map (/map)]", act_y)
	fs[#fs + 1] = string.format("button[4.35,%.2f;3.90,0.72;go_foyer;Return to Museum]", act_y)
	fs[#fs + 1] = string.format("button[8.45,%.2f;3.80,0.72;ask_tutor;Ask Prism (/ask)]", act_y)
	fs[#fs + 1] = string.format("box[0.35,%.2f;11.90,%.2f;%s]", inv_y, inv_h, UI.WELL)
	fs[#fs + 1] = UI.list_colors()
	fs[#fs + 1] = string.format("hypertext[0.55,%.2f;11.50,0.40;inv_hdr;<global size=13 color=%s>Blocks are free: you never run out.  (Press <b>V</b> for minimap)]",
		inv_y + 0.16, UI.SUB)
	fs[#fs + 1] = string.format("list[current_player;main;1.42,%.2f;8,4;]", inv_y + 0.62)
	return table.concat(fs)
end

local function refresh_board(name)
	local player = core.get_player_by_name(name)
	if player then player:set_inventory_formspec(board_formspec(name)) end
end
crystalminer.board_formspec = board_formspec

---------------------------------------------------------------------------- players

core.register_privilege("teacher", { description = "Can change players' tiers and see the class", give_to_singleplayer = true })

core.register_on_newplayer(function(player)
	player:set_pos(SPAWN)
end)

core.register_on_respawnplayer(function(player)
	player:set_pos(SPAWN)
	return true
end)

local join_seq = {}      -- name -> monotonic session token (cleared on leave)
local next_join_seq = 0
cm.join_seq = function(name) return join_seq[name] end

core.register_on_joinplayer(function(player)
	local name = player:get_player_name()
	next_join_seq = next_join_seq + 1
	local seq = next_join_seq
	join_seq[name] = seq
	local privs = core.get_player_privs(name)
	privs.interact, privs.shout, privs.fly, privs.fast = true, true, true, true
	core.set_player_privs(name, privs)
	-- Nothing in this world should hurt: no health bar, no fall damage.
	player:set_armor_groups({ immortal = 1 })
	player:hud_set_flags({ healthbar = false, breathbar = false, minimap = true, minimap_radar = true })
	local inv = player:get_inventory()
	inv:set_size("main", 32)
	for _, item in ipairs(buildable) do
		if not inv:contains_item("main", item) then inv:add_item("main", item .. " 99") end
	end
	refresh_board(name)
	player:set_look_horizontal(0)
	if not world_ready then
		building_hud[name] = player:hud_add({
			hud_elem_type = "text", type = "text",
			position = { x = 0.5, y = 0.35 }, alignment = { x = 0, y = 0 },
			text = "Building the Museum of Crystals and Symmetry... ready in just a moment!",
			number = 0xFFD700, size = { x = 2, y = 0 }, z_index = 120,
		})
	end
	cm.when_ready(function()
		if join_seq[name] ~= seq then return end
		clear_building_hud(name)
		core.after(1, function()
			if join_seq[name] ~= seq or not core.get_player_by_name(name) then return end
			welcome(name)
			hook("on_join", name)
		end)
	end)
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	-- The player still exists during on_leaveplayer, so the server forgets these spawners too.
	sync_markers(name, nil)
	join_seq[name], title_hud[name] = nil, nil
	shown_labels[name], current_area[name], element_filter[name] = nil, nil, nil
	stereo_hud[name], stereo_off[name] = nil, nil
	pending_lever[name], building_hud[name], last_build_hint[name] = nil, nil, nil
end)

---------------------------------------------------------------------------- quiz

-- Per player: { id = question id, wrong = { [choice] = true }, feedback = text, review = true for a
-- review question (answered with review_answer, which changes no progress) }.
local pending_question = {}
crystalminer.pending_question = pending_question   -- read by the self-test

local function quiz_formspec(q, state)
	local n = #q.options
	local fb = state and state.feedback
	local is_review = (state and state.review) == true
	local w = 12.4
	local hdr_h = is_review and 0.96 or 0.78
	local q_y = 0.30 + hdr_h + 0.14
	local q_h = 1.48
	local y = q_y + q_h + 0.18
	local fb_h = fb and 1.04 or 0
	if fb then y = y + fb_h + 0.16 end
	local h = y + 0.92 * n + 0.24

	local sub = is_review and ("<style color=" .. UI.ACCENT.scout .. ">" .. UI.ht_esc(content.quiz_review.label) .. "</style>") or nil
	local fs = {
		UI.preamble(w, h, { compact = true }),
		UI.compact_header(w, is_review and "Symmetry Quiz (Review)" or "Symmetry Quiz", sub, {
			h = hdr_h, sub_raw = true,
		}),
		string.format("box[0.35,%.2f;11.70,%.2f;%s]", q_y, q_h, UI.WELL),
		string.format("hypertext[0.55,%.2f;11.30,%.2f;qtext;<global size=15 color=%s>%s]",
			q_y + 0.12, q_h - 0.20, UI.TEXT, UI.ht_esc(q.q)),
	}
	local cy = q_y + q_h + 0.18
	if fb then
		fs[#fs + 1] = string.format("box[0.35,%.2f;11.70,%.2f;%s]", cy, fb_h, UI.CARD_ERR)
		fs[#fs + 1] = string.format("hypertext[0.55,%.2f;11.30,%.2f;qfb;<global size=14 color=%s>%s]",
			cy + 0.12, fb_h - 0.18, UI.ERR_TEXT, UI.ht_esc(fb))
		cy = cy + fb_h + 0.16
	end
	for i, opt in ipairs(q.options) do
		local raw_txt = string.char(64 + i) .. ") " .. opt
		if state and state.wrong[i - 1] then
			fs[#fs + 1] = string.format("box[0.35,%.2f;11.70,0.78;%s]", cy, UI.BTN_DISABLED)
			fs[#fs + 1] = string.format("hypertext[0.60,%.2f;11.20,0.52;w_%d;<global size=14 color=%s>%s   (not this one)]",
				cy + 0.18, i, UI.BTN_DISABLED_TEXT, UI.ht_esc(raw_txt))
		else
			fs[#fs + 1] = string.format("button[0.35,%.2f;11.70,0.78;opt_%d;%s]",
				cy, i - 1, core.formspec_escape(raw_txt))
		end
		cy = cy + 0.92
	end
	return table.concat(fs)
end
crystalminer.quiz_formspec = quiz_formspec

local function player_offset_x(name)
	local h = 0
	for i = 1, #name do h = (h * 31 + name:byte(i)) % 5 end
	return h - 2   -- deterministic offset in {-2, -1, 0, 1, 2}
end

--- For questions about a Gate display, stand the player in front of it, facing it.
local function face_display(name, letter)
	local player = core.get_player_by_name(name)
	if not player then return end
	for _, d in ipairs(G.displays(content.gate.at)) do
		if d.letter == letter then
			-- Far enough back, and looking slightly down, that the display sits in the upper half of
			-- the screen, above the quiz window. Per-player horizontal offset avoids camera stacking.
			local stand = { x = d.look_at.x + player_offset_x(name), y = GROUND_Y + 1, z = d.look_at.z + 14 }
			player:set_pos(stand)
			local dx, dy, dz = d.look_at.x - stand.x, GROUND_Y - 2 - (stand.y + 1.6), d.look_at.z - stand.z
			player:set_look_horizontal(math.atan2(-dx, dz))
			player:set_look_vertical(math.atan2(-dy, math.sqrt(dx * dx + dz * dz)))
		end
	end
end

local function ask_question(name, q, state)
	state = state or { id = q.id, wrong = {} }
	pending_question[name] = state
	if q.display and not state.faced then
		face_display(name, q.display)
		state.faced = true
	end
	core.show_formspec(name, "crystalminer:quiz", quiz_formspec(q, state))
end

-- Which review question each player gets next, per area: name -> { [area id] = k }. In memory
-- only; it just makes repeated /quiz show different questions.
local review_turn = {}

--- /quiz. no_review: only questions that count (used right after a correct answer, so the player
--- is then told where the remaining questions are rather than handed a review).
--- Returns true if a quiz formspec was opened, false otherwise.
local function show_quiz(name, no_review)
	local p = progress(name)
	local here = current_area[name] or ""
	local area = p.tier == 0 and content.gate or L.area(content, here)
	if area then
		for _, q in ipairs(L.questions(area, p.tier)) do
			if not p.answered[q.id] then
				ask_question(name, q)
				return true
			end
		end
	end
	-- Nothing open here at the player's tier: review a question of this place from the player's
	-- tier or below (never above it), if it has any. Reviews change no progress.
	local here_area = not no_review and L.area(content, here)
	if here_area then
		local turns = review_turn[name] or {}
		review_turn[name] = turns
		local k = turns[here_area.id] or 1
		local q = L.review_pick(here_area, p.tier, k)
		if q then
			turns[here_area.id] = k + 1
			ask_question(name, q, { id = q.id, wrong = {}, review = true })
			return true
		end
	end
	local open = {}
	for _, a in ipairs(content.regions) do
		for _, q in ipairs(L.questions(a, p.tier)) do
			if not p.answered[q.id] then
				open[#open + 1] = a
				break
			end
		end
	end
	if #open == 0 then
		say(name, "You've answered every question for your current tier — nicely done!", "#60FF60")
		return false
	end
	say(name, "You still have Tier " .. p.tier .. " questions waiting here (or press I to jump right in):", "#FFFF60")
	for _, a in ipairs(open) do say(name, "  " .. a.name .. "   (/goto " .. a.id .. ")") end
	return false
end
crystalminer.show_quiz = show_quiz

--- Checks an answer. Returns true if correct.
local function answer(name, id, choice)
	local q = L.question(content, id)
	local p = progress(name)
	if not q or p.answered[id] then return false end
	local in_tier = false
	for _, t in ipairs(L.questions_for_tier(content, p.tier)) do
		if t.id == id then in_tier = true end
	end
	if not in_tier then return false end
	if choice ~= q.answer then return false end
	say(name, core.colorize("#60FF60", "Correct! ") .. q.why)
	local before = p.tier
	local levelled = L.record_correct(content, p, id)
	save_progress(name)
	refresh_board(name)
	if levelled then
		local player = core.get_player_by_name(name)
		if player then show_title(player, "Tier " .. p.tier .. " unlocked", content.tiers[p.tier]) end
		say(name, "You finished Tier " .. before .. "! New symmetry worlds are now open — press I or open /map to visit them.", "#60FF60")
		hook("on_levelled", name)
	else
		say(name, plural(L.remaining(content, p), "question") .. " left in Tier " .. p.tier .. ".", "#A0A0A0")
	end
	return true
end
crystalminer.answer = answer

--- Checks the answer to a review question: the same "Correct!" feedback, but it changes nothing
--- that is stored (answered questions, tier, learning records). Returns true if correct.
local function review_answer(name, id, choice)
	local q, tier = L.question(content, id)
	local p = progress(name)
	-- Only questions at or below the player's tier can be reviewed.
	if not q or tier > p.tier then return false end
	if choice ~= q.answer then return false end
	say(name, core.colorize("#60FF60", "Correct! ") .. q.why)
	say(name, content.quiz_review.correct, "#A0A0A0")
	if L.remaining(content, p) > 0 then say(name, content.quiz_review.elsewhere, "#A0A0A0") end
	return true
end
crystalminer.review_answer = review_answer

local function teleport(name, id) end -- defined below; used by the board buttons

core.register_on_player_receive_fields(function(player, formname, fields)
	local name = player:get_player_name()
	if formname == "" then
		if fields.open_map then
			if cm.open_map then cm.open_map(name) end
			return true
		end
		if fields.ask_tutor then
			cm.open_tutor(name)
			return true
		end
		for k in pairs(fields) do
			local id = k:match("^go_(.+)$")
			if id then
				if cm.is_protected_form and cm.is_protected_form(cm.window_open and cm.window_open(name)) then
					return true
				end
				core.close_formspec(name, "")
				crystalminer.teleport(name, id)
				return true
			end
		end
		return false
	end
	if formname == "crystalminer:predict" then
		local entry = pending_lever[name]
		pending_lever[name] = nil
		if not entry or not (fields.yes or fields.no) then return true end
		local lever = entry.lever
		core.close_formspec(name, formname)
		local empty, matches = apply_lever(lever, entry)
		if empty then
			say(name, "First build a shape in the box marked YOUR SHAPE.", "#FFFF60")
			return true
		end
		local predicted = fields.yes ~= nil
		if crystalminer.sound then
			crystalminer.sound((predicted == matches) and "crystalminer_right" or "crystalminer_wrong", name)
		end
		say(name, (predicted == matches) and core.colorize("#60FF60", "Your guess was right. ")
			or core.colorize("#FF9060", "Good try — not quite what happened this time! "))
		if lever.op == "translation" or lever.op == "rotation" then
			say(name, "The copy could be turned back to match: " .. (lever.op == "translation" and "sliding" or "turning")
				.. " only moves a shape, it never changes it.")
		elseif matches then
			say(name, "The copy matches this time, because your shape is symmetric itself: it has an improper "
				.. "symmetry operation (a mirror plane, an inversion centre, or a rotoinversion such as -4), "
				.. "so its mirror twin is the same shape. Now try a lopsided shape with lever "
				.. lever.letter .. ".")
		else
			say(name, "The copy is your shape's mirror twin, like your left hand and your right hand: no turning can "
				.. "make them match. Shapes like this are called chiral, from the Greek word for hand.")
		end
		return true
	end
	if formname ~= "crystalminer:quiz" then return false end
	local state = pending_question[name]
	if not state then return true end
	for k in pairs(fields) do
		local choice = k:match("^opt_(%d+)$")
		if choice then
			choice = tonumber(choice)
			local q, qtier = L.question(content, state.id)
			local p = progress(name)
			if not q or (state.review and qtier > p.tier) or (not state.review and (qtier ~= p.tier or p.answered[state.id])) then
				pending_question[name] = nil
				core.close_formspec(name, "crystalminer:quiz")
				return true
			end
			local correct
			if state.review then
				correct = review_answer(name, state.id, choice)
			else
				correct = answer(name, state.id, choice)
			end
			if correct then
				crystalminer.sound("crystalminer_right", name)
				pending_question[name] = nil
				-- Replace "crystalminer:quiz" in-place when another question is open so no delayed
				-- close_formspec quit packet races with the next question; close only if finished.
				if state.review or not show_quiz(name, true) then
					core.close_formspec(name, "crystalminer:quiz")
				end
			elseif q then
				crystalminer.sound("crystalminer_wrong", name)
				state.wrong[choice] = true
				state.feedback = "Almost! " .. (q.hint or "Take another look at the copies and try a different option.")
				ask_question(name, q, state)
			end
			return true
		end
	end
	pending_question[name] = nil
	return true
end)

---------------------------------------------------------------------------- commands

local function cmd(name, def)
	core.register_chatcommand(name, def)
end

cmd("guide", {
	description = "List what you can do",
	func = function(name)
		say(name, "-- Quick Guide --  (open /support for full help or /map for visual travel)", "#FFD700")
		say(name, core.colorize("#40C0FF", "Explore & Travel: ") .. "/map (visual map), /track <place|off>, /home (/spawn), /regions, /goto <place>, /tour, V (minimap)")
		say(name, core.colorize("#40C0FF", "Learn & Quiz: ") .. "I (progress board), /quiz, /explain, /hint on|off, /progress, /books, /hunt, /ask (Prism)")
		say(name, core.colorize("#40C0FF", "Build & Inspect: ") .. "/step, /byhand, /predict, /elements <kind>, /stereogram on|off, /whatsymmetry")
		say(name, core.colorize("#40C0FF", "Free Lab (Tier 4): ") .. "/symmetry <desc|symbol>, /challenge, /clearlab")
		say(name, "Controls: K to fly (J for fast), left-click portals/crystals, right-click in mid-air inside a frame to place floating blocks. Every block is free!", "#A0A0A0")
		return true
	end,
})

cmd("quiz", {
	description = "Answer questions to unlock the next tier",
	func = function(name)
		if not world_ready then return false, "The museum is still building. Please wait a moment." end
		show_quiz(name)
		return true
	end,
})

cmd("explain", {
	description = "Repeat the explanation for this region",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return true end
		local id, live = area_id_at(player:get_pos())
		if crystalminer.show_guide and crystalminer.show_guide(name, id) then return true end
		if live then explain(name, live, false)
		elseif id == PAD.id then explain_pad(name, false)
		else welcome(name) end
		return true
	end,
})

cmd("regions", {
	description = "List all regions",
	func = function(name)
		local tier = progress(name).tier
		say(name, "-- Worlds & Landmarks (Tier " .. tier .. ") --  Use /goto <id> or click any spot on /map:", "#FFD700")
		say(name, core.colorize("#40C0FF", "Tier 0: ") .. "symmetry_gate, tryit_pad, crystal_museum")
		for t = 1, L.max_tier(content) do
			local items = {}
			for _, live in ipairs(regions) do
				if live.area.tier == t then
					items[#items + 1] = live.area.id .. " (" .. live.symbol .. ")"
				end
			end
			if #items > 0 then
				local tag = "Tier " .. t .. (tier >= t and ": " or " (locked): ")
				say(name, (tier >= t and core.colorize("#40C0FF", tag) or tag) .. table.concat(items, ", "),
					tier >= t and nil or "#707070")
			end
		end
		say(name, core.colorize("#40C0FF", "Campus & Town: ") .. "park, cafe, library, observatory, amphitheatre, promenade, market, clocktower, synchrotron, glasshouse, mine, geodes, belltower, artisans, help_desk", "#80E0FF")
		return true
	end,
})

teleport = function(name, id)
	if not world_ready then return false, "The museum is still building. Please wait a moment." end
	local player = core.get_player_by_name(name)
	if not player then return false, "Not in game." end
	if id == content.gate.id then
		-- In Gallery 1, in front of the displays, facing them (south).
		update_stereogram(player, nil)
		player:set_pos({ x = 0, y = GROUND_Y + 1, z = content.gate.at[3] + 13 })
		player:set_look_horizontal(math.pi)
		player:set_look_vertical(0.15)
		current_area[name] = content.gate.id
		show_title(player, "Symmetry Gate", "Type /quiz to test yourself")
		hook("on_area", name, content.gate.id)
		return true
	end
	if id == PAD.id then
		update_stereogram(player, nil)
		player:set_pos({ x = PAD.at[1] + 6, y = GROUND_Y + 1, z = LEVER_Z + 2 })
		player:set_look_horizontal(math.pi)
		current_area[name] = PAD.id
		explain_pad(name, true)
		hook("on_area", name, PAD.id)
		return true
	end
	for _, live in ipairs(regions) do
		if live.area.id == id then
			local r = live.region
			-- Arrive on the region's plaza, looking north through the gate at the region.
			local arrive = D.plaza(r).arrive
			player:set_pos({ x = arrive.x, y = GROUND_Y + 1, z = arrive.z })
			player:set_look_horizontal(0)
			player:set_look_vertical(0)
			current_area[name] = id
			explain(name, live, true)
			hook("on_area", name, id, live)
			update_stereogram(player, live)
			return true
		end
	end
	local hooked = hook("on_teleport", name, id, player)
	if hooked then
		local new_id, new_live = area_id_at(player:get_pos())
		current_area[name] = new_id
		hook("on_area", name, new_id, new_live)
		update_stereogram(player, new_live)
		return true, nil, hooked == "handled"
	end
	return false, "I couldn't find a place called '" .. id .. "'. Type /regions to see world ids, or open /map for clickable travel!"
end
do -- shimmer for the player who travelled (portal punch, /goto, /spawn, board buttons), only on success
	local teleport_silent = teleport
	teleport = function(name, id)
		local ok, msg, silent = teleport_silent(name, id)
		if ok and not silent and crystalminer.sound then crystalminer.sound("crystalminer_portal", name) end
		return ok, msg
	end
end
crystalminer.teleport = teleport

cmd("goto", {
	params = "<region|park|cafe|library|observatory|amphitheatre|promenade|market|clocktower|synchrotron|glasshouse|mine|geodes|belltower|artisans|help_desk>",
	description = "Teleport to a region, campus, or town landmark",
	func = function(name, param) return teleport(name, param:trim()) end,
})
cmd("spawn", { description = "Go back to the start, in the foyer", func = function(name) return teleport(name, "foyer") end })

cmd("progress", {
	description = "Show your tier",
	func = function(name)
		local p = progress(name)
		local rem = L.remaining(content, p)
		local left_txt = rem == 0 and "All questions in this tier are complete!" or (plural(rem, "question") .. " left in this tier.")
		return true, "Tier " .. p.tier .. ": " .. (content.tiers[p.tier] or "") .. ". "
			.. left_txt .. " Press I for your progress board."
	end,
})

cmd("stereogram", {
	params = "<on|off>",
	description = "Show or hide the stereogram of the region you are in",
	func = function(name, param)
		param = param:trim():lower()
		if param ~= "on" and param ~= "off" then return false, "Usage: /stereogram on or /stereogram off" end
		stereo_off[name] = param == "off" or nil
		local player = core.get_player_by_name(name)
		if player then update_stereogram(player, select(2, area_id_at(player:get_pos()))) end
		return true, "Stereogram " .. param .. "."
	end,
})

local FILTERS = { all = true, axes = true, mirrors = true, centres = true, cells = true, none = true }
cmd("elements", {
	params = "<all|axes|mirrors|centres|cells|none>",
	description = "Choose which symmetry elements to show",
	func = function(name, param)
		param = param:trim():lower()
		if param == "centers" then param = "centres" end
		if not FILTERS[param] then return false, "Usage: /elements all, axes, mirrors, centres, cells or none" end
		element_filter[name] = param ~= "all" and param or nil
		return true, "Showing " .. (param == "all" and "all symmetry elements" or param == "none" and "no symmetry elements" or param) .. "."
	end,
})

cmd("settier", {
	params = "<tier> [player]",
	description = "Set a player's tier (teachers)",
	privs = { teacher = true },
	func = function(name, param)
		local t, who = param:trim():match("^(%d+)%s*(%S*)$")
		t = tonumber(t)
		if not t or t > L.max_tier(content) then return false, "Usage: /settier <0-" .. L.max_tier(content) .. "> [player]" end
		who = (who and who ~= "") and who or name
		local online = core.get_player_by_name(who)
		if not online and not (core.player_exists and core.player_exists(who)) then
			return false, "No player named '" .. who .. "' exists on this server."
		end
		local p = progress(who)
		local old_tier = p.tier or 0
		if L.set_tier then
			local ok, prev = L.set_tier(content, p, t)
			if not ok then return false, "Usage: /settier <0-" .. L.max_tier(content) .. "> [player]" end
			old_tier = prev
		else
			if t < old_tier then
				for tier_i = t, L.max_tier(content) do
					for _, q in ipairs(L.questions_for_tier(content, tier_i)) do
						p.answered[q.id] = nil
					end
				end
			end
			p.tier = t
		end
		save_progress(who)
		if pending_question[who] then
			pending_question[who] = nil
			if online then core.close_formspec(who, "crystalminer:quiz") end
		end
		refresh_board(who)
		refresh_labels(who)
		if t > old_tier then
			hook("on_levelled", who)
		end
		hook("on_tier_changed", who, t, old_tier)
		if online then
			local pos = online:get_pos()
			local _, live = area_id_at(pos)
			update_stereogram(online, live)
			sync_markers(who, live or (crystalminer.exhibit_live_at and crystalminer.exhibit_live_at(pos)))
			if cm.update_hint then cm.update_hint(who) end
		else
			progress_cache[who] = nil
		end
		return true, who .. " is now tier " .. t .. "."
	end,
})

---------------------------------------------------------------------------- showcase (example builds for demonstrations)

--- Places a region's showcase seed; the region's symmetry makes every copy. Returns blocks placed.
local function place_showcase(live)
	local r = live.region
	load_region(r)
	fill_fast(r.min[1], r.min[1] + r.size[1] - 1, r.min[2], r.min[2] + r.size[2] - 1, r.min[3], r.min[3] + r.size[3] - 1, "air")
	if cm.reset_region_modes then
		cm.reset_region_modes(live, "A showcase build was placed in " .. live.area.name .. ", so by-hand mode has ended.")
	end
	local n, changed = 0, {}
	for _, b in ipairs(L.showcase_blocks(live.area)) do
		local pos = { x = r.min[1] + b[1], y = r.min[2] + b[2], z = r.min[3] + b[3] }
		local node = { name = "crystalminer:" .. b[4] }
		core.set_node(pos, node)
		changed[pos.x .. "," .. pos.y .. "," .. pos.z] = true
		copy_to_images(pos, node)
		n = n + 1
	end
	free_trapped_players(changed)
	block_owners[live.area.id] = nil
	storage:set_string("showcase:" .. live.area.id, "1")
	return n
end

local function clear_region(live)
	local r = live.region
	load_region(r)
	fill_fast(r.min[1], r.min[1] + r.size[1] - 1, r.min[2], r.min[2] + r.size[2] - 1, r.min[3], r.min[3] + r.size[3] - 1, "air")
	block_owners[live.area.id] = nil
	if cm.reset_region_modes then
		cm.reset_region_modes(live, live.area.name .. " was cleared, so by-hand mode has ended.")
	end
	storage:set_string("showcase:" .. live.area.id, "")
end

local function showcase(param)
	param = (param or ""):trim()
	local done = 0
	for _, live in ipairs(regions) do
		local a = live.area
		if a.showcase and (param == "" or param == "clear" or param == a.id) then
			if param == "clear" then clear_region(live) else place_showcase(live) end
			done = done + 1
		end
	end
	return done
end
crystalminer.showcase = showcase

cmd("showcase", {
	params = "[region | clear]",
	description = "Fill regions with example builds for a demonstration, or empty them again; removes anything already built there, including student work (teachers)",
	privs = { teacher = true },
	func = function(name, param)
		param = param:trim()
		local n = showcase(param)
		if n == 0 then return false, "No showcase called " .. param .. ". Type /regions for the ids." end
		if param == "clear" then return true, "Emptied " .. plural(n, "showcase region") .. ", including anything students built there." end
		return true, "Example builds placed in " .. plural(n, "region") .. "; anything built there before was removed. Each was "
			.. "seeded with one piece; the symmetry made the copies. Walk into a region to see what was built."
	end,
})

--- Every player with saved progress: name, tier, questions answered, online.
local function class_rows()
	local rows, seen = {}, {}
	local function add(who, p)
		if seen[who] then return end
		seen[who] = true
		local n = 0
		for _ in pairs(p.answered or {}) do n = n + 1 end
		rows[#rows + 1] = { name = who, tier = p.tier or 0, answered = n, left = L.remaining(content, p),
			online = core.get_player_by_name(who) ~= nil }
	end
	for who in pairs(ensure_player_index()) do
		add(who, peek_progress(who))
	end
	for who, p in pairs(progress_cache) do add(who, p) end
	if cm.all_records then
		for who in pairs(cm.all_records()) do
			if not seen[who] then add(who, peek_progress(who)) end
		end
	end
	table.sort(rows, function(a, b) return a.name < b.name end)
	return rows
end
crystalminer.class_rows = class_rows

cmd("class", {
	description = "See every student's tier and progress (teachers)",
	privs = { teacher = true },
	func = function(name)
		local rows = class_rows()
		local fs = {
			UI.preamble(12.6, 9.4),
			UI.header(12.6, "Class Progress", plural(#rows, "player"), { close_name = "close" }),
			"box[0.35,1.68;11.90,7.36;" .. UI.WELL .. "]",
			UI.table_options(),
			"tablecolumns[text;text,align=center;text,align=center;text,align=center;text]",
			"table[0.50,1.82;11.60,7.08;class;Name,Tier,Answered,Left in tier,Online",
		}
		for _, r in ipairs(rows) do
			fs[#fs + 1] = "," .. core.formspec_escape(r.name) .. "," .. r.tier .. "," .. r.answered .. "," .. r.left .. "," .. (r.online and "yes" or "")
		end
		fs[#fs + 1] = ";1]"
		core.show_formspec(name, "crystalminer:class", table.concat(fs))
		return true
	end,
})

---------------------------------------------------------------------------- symmetry analysis and the Free Lab

--- Exact point symmetry of everything built in a region: group, catalog entry, and active coords (nil if empty).
local function analyse(live)
	local r = live.region
	local x0, y0, z0 = r.min[1], r.min[2], r.min[3]
	local x1, y1, z1 = x0 + r.size[1] - 1, y0 + r.size[2] - 1, z0 + r.size[3] - 1
	local vm = core.get_voxel_manip()
	local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
	local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
	local data = vm:get_data(fill_data_buf)
	local id_name = {}
	local nodes, coords, any = {}, {}, false
	for z = z0, z1 do
		local kz = 2 * z + 1
		for y = y0, y1 do
			local ky = 2 * y + 1
			local vi = area:index(x0, y, z)
			for x = x0, x1 do
				local cid = data[vi]
				if cid ~= c_air and cid ~= c_ignore then
					local n = id_name[cid]
					if not n then
						n = core.get_name_from_content_id(cid)
						id_name[cid] = n
					end
					if n ~= "air" and n ~= "ignore" then
						nodes[(2 * x + 1) .. "," .. ky .. "," .. kz] = n
						coords[#coords + 1] = x .. "," .. y .. "," .. z
						any = true
					end
				end
				vi = vi + 1
			end
		end
	end
	if not any then return nil end
	local g, entry = S.detect(nodes)
	return g, entry, coords
end
crystalminer.analyse = analyse

local function build_owned_by(live, name, coords)
	if is_teacher(name) then return true end
	local owners = block_owners[live.area.id]
	if not owners then return true end
	local owns_any, has_other = false, false
	for _, k in ipairs(coords or {}) do
		local owner = owners[k]
		if owner == name then
			owns_any = true
		elseif owner ~= nil then
			has_other = true
		end
	end
	return owns_any or not has_other
end

local function is_hidden_unsolved(name, live)
	if not live or not live.area or not live.area.hidden then return false end
	local p = progress(name)
	local qid = live.area.id .. "." .. tostring(live.area.tier or 4) .. ".0"
	return not (p and p.answered and p.answered[qid])
end
cm.is_hidden_unsolved = is_hidden_unsolved

local function whatsymmetry(name)
	local player = core.get_player_by_name(name)
	local live = player and region_near(player:get_pos())
	if not live then return false, "Step into or next to a symmetry region first, then run /whatsymmetry." end
	if is_hidden_unsolved(name, live) then
		say(name, "The Mystery Lab's symmetry is hidden — /whatsymmetry stays locked here until you deduce it yourself!", "#FFFF60")
		say(name, "Build off-centre blocks, watch how the copies move, and check your answer with /quiz. Once you solve it, /whatsymmetry unlocks here too.", "#A0A0A0")
		return true
	end
	local g, entry, coords = analyse(live)
	if not g then return true, "There are no blocks here yet — place a few and run /whatsymmetry again!" end
	local symbol = entry and entry.symbol or "?"
	say(name, "Your build has point symmetry " .. symbol .. " (" .. plural(#g.ops, "operation") .. ").", "#FFD700")
	say(name, S.describe(g))
	if live.region.cell then
		local flat = live.region.cell[2] == 1
		say(name, "Note: /whatsymmetry reports the 3D point group of the finite block cluster (ignoring periodic "
			.. "lattice translations, screws, and glides"
			.. (flat and ", and treating a 1-block-flat tile layer as horizontally symmetric" or "")
			.. ").", "#A0A0A0")
	end
	local cs = live.area.challenges
	local p = progress(name)
	if cs and cs[p.challenge] then
		local c = cs[p.challenge]
		if c.target == symbol then
			if not build_owned_by(live, name, coords) then
				say(name, "Another player placed the blocks here. Build your own shape in the Free Lab to claim /challenge credit.", "#FFFF60")
			else
				say(name, "Challenge complete: " .. c.text .. " — great work!", "#60FF60")
				p.challenge = p.challenge + 1
				save_progress(name)
				say(name, "Type /challenge for the next one.", "#A0A0A0")
			end
		else
			say(name, "Not a match yet — your current challenge is looking for " .. c.target .. ". Keep experimenting!", "#FFFF60")
		end
	end
	return true
end

cmd("whatsymmetry", { description = "Work out the exact symmetry of your build", func = whatsymmetry })

local function free_lab(name)
	for _, live in ipairs(regions) do
		if live.area.free then
			if progress(name).tier < live.area.tier then
				return nil, "The Free Lab unlocks at tier " .. live.area.tier .. "."
			end
			return live
		end
	end
	return nil, "There is no Free Lab in this world."
end

local function require_near_free_lab(name, live)
	if is_teacher(name) then return true end
	local player = core.get_player_by_name(name)
	if not player or region_near(player:get_pos()) ~= live then
		return false, "Go to the Free Lab first (/goto free_lab) before changing or clearing it."
	end
	return true
end

local function apply_symmetry(name, live, symbol, reason)
	if symbol:lower() == "none" then
		say(name, "That does not match any of the 32 crystallographic point groups. "
			.. "Crystals can only have 1-, 2-, 3-, 4- and 6-fold rotation axes.", "#FFFF60")
		return
	end
	local e = S.point_group(symbol)
	if not e then
		say(name, "'" .. symbol .. "' is not a crystallographic point group.", "#FF6060")
		return
	end
	-- The model's own words may be wrong; the engine's statements below are what describe the group.
	if reason then say(name, core.colorize("#D080FF", "Tutor's note (may be wrong): ") .. reason) end
	if not S.fits_grid(e.group) then
		local sig = S.signature(e.group)
		say(name, e.symbol .. " is a real crystal symmetry, but it cannot be built here: it needs a "
			.. (sig["6"] and "6-fold" or "-6") .. " axis, and turning a square grid by 60 degrees moves grid "
			.. "points off the grid. Hexagonal crystals need a hexagonal lattice.", "#FFFF60")
		return
	end
	set_symmetry(live, e.symbol, e.generators)
	if cm.reset_region_modes then
		cm.reset_region_modes(live, "The Free Lab symmetry changed to " .. e.symbol .. ", so by-hand mode has ended.")
	end
	for _, pl in ipairs(core.get_connected_players()) do
		if current_area[pl:get_player_name()] == live.area.id then update_stereogram(pl, live) end
	end
	say(name, "The Free Lab now has symmetry " .. e.symbol .. " (" .. #e.group.ops .. " operations, " .. e.system .. ").", "#60FF60")
	say(name, S.describe(e.group))
	say(name, "Blocks already in the lab were not changed. /clearlab empties it.", "#A0A0A0")
end
crystalminer.apply_symmetry = apply_symmetry

-- Provider, URL, model and key settings are read in tutor.lua (Tutor.config) only when enabled.
-- Offline by default: zero outbound HTTP requests and zero API key reads unless crystalminer.tutor_enabled = true.
local tutor_enabled = core.settings:get_bool("crystalminer.tutor_enabled", false)
local tutor_cfg, tutor_off = nil, "disabled by default (set crystalminer.tutor_enabled = true to enable)"
if tutor_enabled then
	tutor_cfg, tutor_off = Tutor.config(function(k) return core.settings:get(k) end, os.getenv)
end
local tutor_on = tutor_enabled and http ~= nil and tutor_off == nil
local max_in_flight = tonumber(core.settings:get("crystalminer.tutor_max_in_flight"))
	or (tutor_cfg and tutor_cfg.max_in_flight) or Tutor.MAX_IN_FLIGHT
-- Claude is paid per request, so it keeps the longer wait between questions; a conversation with a cheap hosted or a local model can go faster.
local tutor_limits = Tutor.new_limiter(tutor_cfg and tutor_cfg.provider == "openai_compatible" and 5 or nil, max_in_flight)
local function now_s() return core.get_us_time() / 1e6 end
-- Pass tutor_cfg privately via private_deps (never expose cfg or api_key on _G.crystalminer.tutor).
private_deps.tutor_cfg = tutor_cfg
-- Public non-secret metadata and helpers for the chat window (tutor_window.lua). http and tutor_cfg stay private.
cm.tutor = {
	T = Tutor,
	on = tutor_on,
	provider = tutor_cfg and tutor_cfg.provider or nil,
	service = tutor_cfg and tutor_cfg.service or nil,
	model = tutor_cfg and tutor_cfg.model or nil,
	limits = tutor_limits,
	now = now_s,
}

if tutor_enabled and tutor_cfg then core.log("action", "[crystalminer] Tutor: " .. Tutor.describe(tutor_cfg)) end
if not tutor_on then
	core.log("action", "[crystalminer] Tutor off: " .. ((not tutor_enabled or http) and tutor_off or "add crystalminer to secure.http_mods"))
end

cmd("symmetry", {
	params = "<symbol or description>",
	description = "Give the Free Lab a symmetry, e.g. /symmetry 4mm, -4, or m-3m (plain-English descriptions work too with AI enabled)",
	func = function(name, param)
		local live, err = free_lab(name)
		if not live then return false, err end
		local near_ok, near_err = require_near_free_lab(name, live)
		if not near_ok then return false, near_err end
		param = param:trim()
		if param == "" then return false, "Usage: /symmetry <description or symbol>" end
		-- A symbol works offline without the tutor.
		if S.point_group(param) or param:lower() == "none" then
			apply_symmetry(name, live, param, nil)
			return true
		end
		if not tutor_on then
			say(name, "'" .. param .. "' is not a point-group symbol (and the AI tutor is off). "
				.. "Try a Hermann-Mauguin symbol directly, like /symmetry 4mm, /symmetry m-3m, or /symmetry -4.", "#FFFF60")
			return true
		end
		local too_long = Tutor.check_length(param)
		if too_long then return false, too_long end
		local ok, busy = Tutor.try_start(tutor_limits, name, now_s())
		if not ok then return false, busy end
		say(name, "Working out which symmetry you mean...", "#A0A0A0")
		Tutor.send_symmetry(http, tutor_cfg, param, core.write_json, core.parse_json, function(text, err2)
			Tutor.finish(tutor_limits, name)
			if not core.get_player_by_name(name) then return end
			if not text then
				say(name, err2 or "The tutor could not read that. Try a point-group symbol, like /symmetry 4mm.", "#FF6060")
				return
			end
			-- Only a symbol the engine knows gets through; the engine then checks and describes it.
			local symbol, note = Tutor.choose_symbol(text, core.parse_json)
			if not symbol then
				say(name, note, "#FF6060")
				return
			end
			-- Re-verify Free Lab tier and proximity after the async reply returns.
			local cur_live, fl_err = free_lab(name)
			if not cur_live then
				say(name, fl_err, "#FFFF60")
				return
			end
			local cur_near, cur_near_err = require_near_free_lab(name, cur_live)
			if not cur_near then
				say(name, cur_near_err, "#FFFF60")
				return
			end
			apply_symmetry(name, cur_live, symbol, note)
		end)
		return true
	end,
})

-- /ask opens the chat with Prism (tutor_window.lua); /ask <question> asks it straight away there.
cmd("ask", {
	params = "[question]",
	description = "Chat with Prism, the AI tutor",
	func = function(name, param)
		cm.open_tutor(name, param:trim())
		return true
	end,
})

cmd("challenge", {
	description = "Get a build challenge for the Free Lab",
	func = function(name)
		local live, err = free_lab(name)
		if not live then return false, err end
		local cs, i = live.area.challenges or {}, progress(name).challenge
		if not cs[i] then return true, "You have completed every challenge!" end
		say(name, "Challenge " .. i .. "/" .. #cs .. ": " .. cs[i].text, "#FFFF60")
		say(name, "Build it in the Free Lab (/symmetry 1 lets you build without copies), then type /whatsymmetry.", "#A0A0A0")
		return true
	end,
})

cmd("clearlab", {
	description = "Empty the Free Lab",
	func = function(name)
		local live, err = free_lab(name)
		if not live then return false, err end
		local near_ok, near_err = require_near_free_lab(name, live)
		if not near_ok then return false, near_err end
		local r = live.region
		load_region(r)
		fill_fast(r.min[1], r.min[1] + r.size[1] - 1, r.min[2], r.min[2] + r.size[2] - 1, r.min[3], r.min[3] + r.size[3] - 1, "air")
		block_owners[live.area.id] = nil
		if cm.reset_region_modes then
			cm.reset_region_modes(live, "The Free Lab was cleared, so by-hand mode has ended.")
		end
		return true, "The Free Lab is empty."
	end,
})

-- Final per-player state cleanup registered after all mods load (so guide_window/learning finish
-- saving progress before progress_cache is evicted).
core.register_on_mods_loaded(function()
	core.register_on_leaveplayer(function(player)
		local name = player:get_player_name()
		pending_question[name] = nil
		review_turn[name] = nil
		Tutor.prune_limiter(tutor_limits, now_s())
		progress_cache[name] = nil
	end)
end)

---------------------------------------------------------------------------- feature modules

cm.say, cm.show_title, cm.save_progress, cm.refresh_board = say, show_title, save_progress, refresh_board
cm.region_at, cm.region_near, cm.unlocked, cm.explain = region_at, region_near, unlocked, explain
cm.current_area, cm.GROUND_Y, cm.SPAWN, cm.E, cm.D = current_area, GROUND_Y, SPAWN, E, D
cm.fill, cm.scenery, cm.load_region = fill, scenery, load_region

cm.teleport, cm.update_labels = teleport, update_labels
cm.in_pad = function(pos) return in_box(pos, PAD_BUILD) end
cm.WORLD_VERSION = WORLD_VERSION
cm.GUIDES = guides
cm.SG = load_mod("signs.lua")
load_mod("scenery_nodes.lua") -- before furniture.lua, lobby.lua, campus.lua, town.lua
get_mt_cids()
do
	local books = load_pure("library_books")
	if type(books) == "table" and books.bind then books.bind(core, cm, storage) end
end
module_cache.interactions = load_mod("interactions.lua") -- receives private_deps; storage stays private [P1-1]
load_mod("doors.lua")
load_mod("lobby.lua")
load_mod("campus.lua")
load_mod("town.lua")
load_mod("worlds.lua")
load_mod("guide_window.lua")
load_mod("next_hint.lua")
load_mod("learning.lua")
load_mod("modes.lua")
load_mod("museum.lua")
load_mod("exhibits.lua")
load_mod("exhibit_notice.lua")
load_mod("exhibit_dynamic.lua")
load_mod("hologram.lua")
load_mod("tour.lua")
load_mod("furniture.lua")
load_mod("tutor_window.lua") -- after furniture.lua: Prism sits on its information desk
load_mod("support.lua")      -- receives private_deps; http and tutor_cfg stay private [P1-1]
module_cache.navigation = load_mod("navigation.lua") -- after town.lua, guide_window.lua & support.lua
load_mod("billboard.lua")
load_mod("npc.lua")          -- after campus.lua & furniture.lua

---------------------------------------------------------------------------- self-test (used by tests/run_server_test.sh)

if selftest_enabled then
	local selftest_deps = { storage = storage, http_spy = http_spy }
	assert(loadfile(modpath .. "/selftest.lua"))(selftest_deps)
end
