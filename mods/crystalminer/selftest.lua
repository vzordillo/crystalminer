-- Runs inside a real Luanti server when crystalminer.selftest = true (see tests/run_server_test.sh).
-- Exercises the registered callbacks the way the engine calls them, writes the results to
-- <world>/crystalminer_selftest.txt and shuts the server down.

local deps = ...
local cm = crystalminer
local storage = (type(deps) == "table" and deps.storage) or cm.storage
local http_spy = type(deps) == "table" and deps.http_spy or nil
local S, L, content = cm.S, cm.L, cm.content
local results, failures = {}, 0

local function check(name, cond, detail)
	results[#results + 1] = (cond and "ok    " or "FAIL  ") .. name .. ((not cond and detail) and (" -- " .. detail) or "")
	if not cond then failures = failures + 1 end
end

local function live(id)
	for _, r in ipairs(cm.regions) do
		if r.area.id == id then return r end
	end
end

--- Places a node the way the engine does after a player places it: set it, then run every
-- registered on_placenode callback.
local function place(pos, name)
	local node = { name = name }
	local old = core.get_node(pos)
	core.set_node(pos, node)
	for _, cb in ipairs(core.registered_on_placenodes) do cb(pos, node, nil, old, ItemStack(name), nil) end
end

local function dig(pos)
	local old = core.get_node(pos)
	core.remove_node(pos)
	for _, cb in ipairs(core.registered_on_dignodes) do cb(pos, old, nil) end
end

local function count_in(r, name)
	local n = 0
	for x = r.min[1], r.min[1] + r.size[1] - 1 do
		for y = r.min[2], r.min[2] + r.size[2] - 1 do
			for z = r.min[3], r.min[3] + r.size[3] - 1 do
				if core.get_node({ x = x, y = y, z = z }).name == name then n = n + 1 end
			end
		end
	end
	return n
end

--- Every node of the museum's shell that is missing (air or ignore), per part: the four outer
-- walls, the roof and the floor. A part of the map generated after the build would leave holes.
local function museum_shell_gaps()
	local B = cm.lobby
	local G = cm.GROUND_Y
	core.load_area({ x = B.X0, y = G, z = B.Z0 }, { x = B.X1, y = B.TOP + 1, z = B.Z1 })
	local gaps = { south = 0, north = 0, west = 0, east = 0, roof = 0, floor = 0 }
	local function missing(x, y, z)
		local n = core.get_node({ x = x, y = y, z = z }).name
		return n == "air" or n == "ignore"
	end
	for x = B.X0, B.X1 do
		for z = B.Z0, B.Z1 do
			if missing(x, B.TOP + 1, z) then gaps.roof = gaps.roof + 1 end
			if missing(x, G, z) then gaps.floor = gaps.floor + 1 end
			local side = (z == B.Z0 and "south") or (z == B.Z1 and "north") or (x == B.X0 and "west")
				or (x == B.X1 and "east")
			if side then
				local door = side == "south" and (x == B.ENTRANCE[1] or x == B.ENTRANCE[2])
				for y = door and G + 4 or G + 1, B.TOP do
					if missing(x, y, z) then gaps[side] = gaps[side] + 1 end
				end
			end
		end
	end
	return gaps
end

--- Runs this mod's own globalsteps once. Builtin's must not be called from here: on Minetest 5.4-5.6,
--- core.after removes a job only after its function returns, so stepping it would start run() again.
local function step_mod_globalsteps(dtime)
	local origins = core.callback_origins
	for _, fn in ipairs(core.registered_globalsteps) do
		if origins[fn] and origins[fn].mod == "crystalminer" then pcall(fn, dtime) end
	end
end

local function run()
	-- The initial build: how the engine answered each emerge request, and whether the museum's
	-- shell came out whole.
	local st = cm.emerge_stats or {}
	results[#results + 1] = string.format("info  emerge callbacks: cancelled %d, errored %d, memory %d, disk %d, generated %d, retries %d, blocks %d; chunks generated after the build %d",
		st[core.EMERGE_CANCELLED] or 0, st[core.EMERGE_ERRORED] or 0, st[core.EMERGE_FROM_MEMORY] or 0,
		st[core.EMERGE_FROM_DISK] or 0, st[core.EMERGE_GENERATED] or 0, st.retries or 0, st.total or 0, st.late or 0)
	check("the initial build waited for every map block (none given up, none generated after it)",
		(st.gave_up or 0) == 0 and (st.late or 0) == 0, string.format("given up %d, late chunks %d", st.gave_up or 0, st.late or 0))
	local gaps = museum_shell_gaps()
	local total = 0
	for _, v in pairs(gaps) do total = total + v end
	check("museum shell is complete (outer walls, roof, floor)", total == 0,
		string.format("missing: south %d, north %d, west %d, east %d, roof %d, floor %d",
			gaps.south, gaps.north, gaps.west, gaps.east, gaps.roof, gaps.floor))
	-- Mirror Plaza: a block is mirrored across the plane through column min.x + 12.
	local m = live("mirror_plaza").region
	local p = { x = m.min[1] + 2, y = m.min[2], z = m.min[3] + 5 }
	place(p, "crystalminer:red")
	local mirror = core.get_node({ x = m.min[1] + 22, y = m.min[2], z = m.min[3] + 5 }).name
	check("mirror plaza copies a block across the plane", mirror == "crystalminer:red", mirror)
	dig(p)
	mirror = core.get_node({ x = m.min[1] + 22, y = m.min[2], z = m.min[3] + 5 }).name
	check("digging removes the mirror image", mirror == "air", mirror)

	-- Kaleidoscope: one block in a general position becomes 48.
	local k = live("kaleidoscope").region
	place({ x = k.min[1] + 11, y = k.min[2] + 13, z = k.min[3] + 16 }, "crystalminer:yellow")
	local n = count_in(k, "crystalminer:yellow")
	check("kaleidoscope makes 48 copies", n == 48, tostring(n))

	-- Translation Hall: one block in each of the 27 unit cells.
	local t = live("translation_hall").region
	place({ x = t.min[1] + 1, y = t.min[2] + 1, z = t.min[3] + 2 }, "crystalminer:blue")
	n = count_in(t, "crystalminer:blue")
	check("translation hall repeats a block in 27 cells", n == 27, tostring(n))

	-- Square Court (4mm): /whatsymmetry's analysis recovers 4mm from what was built.
	local sq = live("square_court")
	local r = sq.region
	place({ x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 5 }, "crystalminer:green")
	place({ x = r.min[1] + 3, y = r.min[2] + 1, z = r.min[3] + 5 }, "crystalminer:green")
	local _, entry = cm.analyse(sq)
	check("analysis of a build in Square Court finds 4mm", entry and entry.symbol == "4mm", entry and entry.symbol)

	-- Locked regions: a new player cannot build in a tier-1 region; a tier-4 player can.
	check("new player is locked out of tier 1", core.is_protected(p, "newbie") == true)
	cm.progress("teacher_test").tier = 4
	check("tier-4 player may build", core.is_protected(p, "teacher_test") == false)

	-- Gate quiz: correct answers unlock tier 1, a wrong one does not count.
	local qs = L.questions(content.gate, 0)
	cm.answer("student", qs[1].id, (qs[1].answer + 1) % #qs[1].options)
	check("wrong answer does not count", not cm.progress("student").answered[qs[1].id])
	for _, q in ipairs(qs) do cm.answer("student", q.id, q.answer) end
	check("gate quiz unlocks tier 1", cm.progress("student").tier == 1, tostring(cm.progress("student").tier))
	local saved = core.deserialize(storage:get_string("progress:student"), true)
	check("progress is saved to mod storage", saved and saved.tier == 1)

	-- Gate displays: every display has its original and its copy in place.
	local ok = true
	for _, d in ipairs(cm.G.displays(content.gate.at)) do
		for _, p2 in ipairs(d.original) do if core.get_node(p2).name ~= "crystalminer:" .. d.colour then ok = false end end
		for _, p2 in ipairs(d.copy) do if core.get_node(p2).name ~= "crystalminer:" .. d.colour then ok = false end end
	end
	check("gate displays show each motif and its copy", ok)

	-- Try-it Pad: an L-shaped build is chiral, so its mirror image cannot be moved to match it,
	-- while a rotation always matches.
	local b = cm.PAD_BUILD
	-- Regression: punching a lever with an empty build box must not error (it once called an undefined `say`).
	for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
		core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
	end end end
	local fake_puncher = { is_player = function() return true end, get_player_name = function() return "selftest_fake" end }
	local lever_def = core.registered_nodes["crystalminer:lever_" .. cm.LEVERS[1].letter]
	local punch_ok, punch_err = pcall(lever_def.on_punch, { x = 0, y = 0, z = 0 }, { name = lever_def.name }, fake_puncher)
	check("pad: punching a lever with an empty build box does not error", punch_ok, tostring(punch_err))
	for _, o in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 2, 0, 1 }, { 0, 1, 0 }, { 0, 2, 0 } }) do
		core.set_node({ x = b.x + 1 + o[1], y = b.y + o[2], z = b.z + 1 + o[3] }, { name = "crystalminer:red" })
	end
	local mirror_lever, rotate_lever
	for _, l in ipairs(cm.LEVERS) do
		if l.letter == "M" then mirror_lever = l elseif l.letter == "R" then rotate_lever = l end
	end
	local empty, matches = cm.apply_lever(mirror_lever)
	check("pad: a chiral build does not match its mirror image", empty == false and matches == false)
	local reds = 0
	local rr = cm.PAD_RESULT
	for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
		if core.get_node({ x = rr.x + dx, y = rr.y + dy, z = rr.z + dz }).name == "crystalminer:red" then reds = reds + 1 end
	end end end
	check("pad: the result box shows all 6 blocks", reds == 6, tostring(reds))
	empty, matches = cm.apply_lever(rotate_lever)
	check("pad: a rotated build always matches", matches == true)

	-- Plane-group floor: one block becomes 8 per cell in 16 cells.
	local w = live("weave_tiles").region
	place({ x = w.min[1] + 1, y = w.min[2], z = w.min[3] + 2 }, "crystalminer:purple")
	n = count_in(w, "crystalminer:purple")
	check("weave tiles (p4g) make 8 copies in each of 36 cells", n == 288, tostring(n))

	-- -3 room: 6 copies.
	local t3 = live("bar_three_room").region
	place({ x = t3.min[1] + 2, y = t3.min[2] + 4, z = t3.min[3] + 9 }, "crystalminer:cyan")
	n = count_in(t3, "crystalminer:cyan")
	check("bar-three room makes 6 copies", n == 6, tostring(n))

	-- Architecture: the Fourfold Tower has brick corner towers, and nothing was built inside regions.
	local ft = live("fourfold_tower").region
	local corner = { x = ft.min[1] - 3, y = 5, z = ft.min[3] - 3 }
	core.load_area(corner)
	check("fourfold tower has a limestone corner spire", core.get_node(corner).name == "crystalminer:pillar", core.get_node(corner).name)
	check("Mirror Plaza is paved", core.get_node({ x = m.min[1] - 3, y = 0, z = m.min[3] + 3 }).name == "crystalminer:plaza")

	-- Lattice floors alternate their tint cell by cell.
	local mt = live("mirror_tiles").region
	core.load_area({ x = mt.min[1], y = 0, z = mt.min[3] }, { x = mt.min[1] + 6, y = 0, z = mt.min[3] })
	local mt0 = core.get_node({ x = mt.min[1], y = 0, z = mt.min[3] }).name
	local mt1 = core.get_node({ x = mt.min[1] + 6, y = 0, z = mt.min[3] }).name
	check("lattice floor alternates by unit cell",
		mt0 == "crystalminer:floor" and mt1 == "crystalminer:floor_alt",
		mt0 .. "/" .. mt1)

	-- Nothing stands in the strip in front of the gate where players view the displays.
	local clear = true
	for _, d in ipairs(cm.G.displays(content.gate.at)) do
		for dz = 4, 14 do
			for y = 1, 4 do
				if core.get_node({ x = d.look_at.x, y = y, z = d.look_at.z + dz }).name ~= "air" then clear = false end
			end
		end
	end
	check("the view of every gate display is clear", clear)

	check("the engine can load distant map blocks for /showcase", type(core.load_area) == "function")

	-- Showcase: the Twin Mirrors seat (6 blocks) appears 4 times; clear empties the region again.
	local tm = live("twin_mirrors").region
	cm.showcase("twin_mirrors")
	n = count_in(tm, "crystalminer:green")
	check("showcase builds the Twin Mirrors seat four times", n == 24, tostring(n))
	cm.showcase("clear")
	n = count_in(tm, "crystalminer:green")
	check("showcase clear empties the region", n == 0, tostring(n))
	check("showcase clear forgets that an example was built", storage:get_string("showcase:twin_mirrors") == "")

	-- Learning: a full pre-test is recorded and exported without the player's name.
	for _, it in ipairs(content.assessment.items) do
		cm.A.answer(cm.record("student"), "pre", content.assessment.items, it.id, it.answer, 1)
	end
	cm.A.record_prediction(cm.record("student"), "mirror_plaza", 2, 2, 2, 1)
	local summary = cm.export(core.get_worldpath())
	local f = io.open(core.get_worldpath() .. "/crystalminer_tests.csv")
	local text = f and f:read("*a") or ""
	if f then f:close() end
	check("export writes the pre-test without names", summary.n_pre >= 1 and text:find("pre,order4", 1, true) ~= nil
		and not text:find("student", 1, true))
	-- Predictions use the engine's count for the exact spot: 2 off the mirror, 1 on it.
	local mp = live("mirror_plaza")
	local off = cm.counts(mp, { x = mp.region.min[1] + 2, y = mp.region.min[2], z = mp.region.min[3] + 3 })
	local on = cm.counts(mp, { x = mp.region.min[1] + 12, y = mp.region.min[2], z = mp.region.min[3] + 3 })
	check("prediction counts: 2 off the mirror, 1 on it", off == 2 and on == 1, off .. "," .. on)

	-- Step mode names each copy: the Screw Hall's copies include a screw and lattice translations.
	local sh = live("screw_hall")
	local texts = {}
	for _, im in ipairs(cm.described_images(sh, { x = sh.region.min[1] + 1, y = sh.region.min[2], z = sh.region.min[3] + 1 })) do
		texts[#texts + 1] = im.text
	end
	local joined = table.concat(texts, "|")
	check("step mode names screw copies", joined:find("a screw: a half turn about the vertical axis", 1, true) ~= nil
		and joined:find("lattice translation", 1, true) ~= nil, joined)
	-- Spiral Tower: 4 copies per cell in 3 cells.
	local st = live("spiral_tower").region
	place({ x = st.min[1] + 1, y = st.min[2], z = st.min[3] + 2 }, "crystalminer:lime")
	n = count_in(st, "crystalminer:lime")
	check("spiral tower (4_1) makes 4 copies in each of 12 cells", n == 48, tostring(n))

	-- Crystal Museum: the copper model is built (343 atoms for n = 6, one block per atom), each
	-- exhibit has its clue crystal, a right answer is a discovery, and visitors cannot dig exhibits.
	local copper = cm.museum_layout[1]
	local atoms = 0
	for dx = 0, copper.size - 1 do for dy = 0, copper.size - 1 do for dz = 0, copper.size - 1 do
		if core.get_node({ x = copper.x0 + dx, y = copper.y0 + dy, z = copper.z0 + dz }).name == "crystalminer:orange" then atoms = atoms + 1 end
	end end end
	local expect = #dofile(core.get_modpath("crystalminer") .. "/structures.lua").model("fcc", 6)
	check("museum: the copper model has one block per atom", atoms == expect, atoms .. " of " .. expect)
	local clues = 0
	for _, e in ipairs(cm.museum_layout) do
		if core.get_node(e.clue).name == "crystalminer:clue" and core.get_meta(e.clue):get_string("exhibit") == e.ex.id then clues = clues + 1 end
	end
	check("museum: every exhibit has its clue crystal", clues == #cm.museum_layout, tostring(clues))
	check("museum: a wrong clue answer is not a discovery", not cm.answer_clue("student", "copper", 0))
	check("museum: the right answer is a discovery", cm.answer_clue("student", "copper", 2) and cm.discoveries("student") == 1)
	check("museum: visitors cannot change an exhibit", core.is_protected({ x = copper.x0, y = copper.y0, z = copper.z0 }, "student"))

	-- Portal Hall: one portal per region, each with its destination; every world has a portal back,
	-- an entrance arch and its boards.
	local portals, backs, banners, missing_backs = 0, 0, 0, {}
	for _, pt in ipairs(cm.lobby.portals()) do
		local pp = { x = pt.x, y = 1, z = cm.lobby.PORTAL_Z }
		if core.get_node(pp).name == "crystalminer:teleporter" and core.get_meta(pp):get_string("target") == pt.live.area.id then portals = portals + 1 end
		local pl = cm.D.plaza(pt.live.region)
		local back = { x = pl.portal.x, y = 1, z = pl.portal.z }
		-- Load the block first: one unloaded since the build reads as "ignore".
		core.load_area(back)
		local bn = core.get_node(back).name
		if bn == "crystalminer:teleporter" and core.get_meta(back):get_string("target") == "portal_hall" then
			backs = backs + 1
		else
			missing_backs[#missing_backs + 1] = pt.live.area.id .. "=" .. bn
		end
		for _, obj in ipairs(core.get_objects_inside_radius({ x = pl.arrive.x, y = 8, z = pl.arch_z + 0.5 }, 2)) do
			local e = obj:get_luaentity()
			if e and e.name == "crystalminer:sign" then banners = banners + 1 end
		end
	end
	check("portal hall: one portal per world, each with its destination", portals == #cm.regions, tostring(portals))
	local exhibit_portals = 0
	for _, p in ipairs(cm.exhibit_portals or {}) do
		local node = core.get_node(p.pos)
		if node.name == "crystalminer:teleporter" and core.get_meta(p.pos):get_string("target") == p.target then exhibit_portals = exhibit_portals + 1 end
	end
	check("portal hall: six random exhibit portals exist", exhibit_portals == 6, tostring(exhibit_portals))
	local exhibit_command = core.registered_chatcommands.exhibit
	check("random exhibits expose entry flow and list-only command", cm.exhibit_enter and exhibit_command
		and exhibit_command.params == "list")
	check("exhibit migration stamp is current", storage:get_string("exhibit_version") == cm.exhibit_version,
		storage:get_string("exhibit_version"))
	check("world version is 30", cm.WORLD_VERSION == "30" and storage:get_string("world_version") == "30",
		cm.WORLD_VERSION .. "/" .. storage:get_string("world_version"))

	-- All 42 scenery nodes (23 original + 19 terrain/town/mine nodes) registered with valid sounds.
	do
		local scenery42 = {
			"bookshelf", "lectern", "chalkboard", "water_tile",
			"mosaic_2", "mosaic_3", "mosaic_4", "mosaic_6",
			"table", "chair_node", "lantern", "brick_warm", "wood_beam",
			"topiary", "rug_teal", "rug_amber", "display_case",
			"crystal_amber", "crystal_emerald", "crystal_block_amber", "crystal_block_emerald",
			"copper_roof", "cafe_counter",
			"basalt", "limestone_raw", "granite", "sandstone",
			"gravel_mineral", "calcite_snow", "moss_stone",
			"pine_bark", "pine_leaves",
			"crystal_ore_cyan", "crystal_ore_purple", "crystal_ore_amber", "crystal_ore_emerald",
			"awning_red", "awning_teal", "clock_face", "mine_rail", "beamline_magnet", "waystone",
		}
		local missing_scenery = {}
		for _, id in ipairs(scenery42) do
			local def = core.registered_nodes["crystalminer:" .. id]
			if not def or type(def.sounds) ~= "table" then
				missing_scenery[#missing_scenery + 1] = id
			end
		end
		check("scenery_nodes: all 42 scenery, terrain, town & mine nodes registered with sounds",
			#missing_scenery == 0, table.concat(missing_scenery, ", "))
	end
	for _, room in ipairs(cm.exhibit_rooms or {}) do
		local entry = cm.exhibit_dynamic_records and cm.exhibit_dynamic_records[room.number]
		core.load_area({ x = room.min[1] + 1, y = 0, z = room.min[3] + 1 },
			{ x = room.min[1] + 1, y = room.min[2] + room.size[2] - 1, z = room.min[3] + 1 })
		local floor = core.get_node({ x = room.min[1] + 1, y = 0, z = room.min[3] + 1 }).name
		local roof = core.get_node({ x = room.min[1] + 1, y = room.min[2] + room.size[2] - 1, z = room.min[3] + 1 }).name
		check("random exhibit " .. room.id .. " shell", floor == "crystalminer:slate_tile" and roof == "crystalminer:roof_glass",
			floor .. "/" .. roof)
		check("random exhibit " .. room.id .. " live lookup", entry and cm.exhibit_live_at({ x = room.min[1] + 1, y = 1, z = room.min[3] + 1 }) == entry.room_data.live)
	end
	-- The live loader's status is two reusable text HUD elements, and disconnect cleanup removes both.
	if cm.exhibit_notice then
		local hud_added, hud_removed, hud_changed = 0, 0, 0
		local fake_notice_player = {
			get_player_name = function() return "notice_selftest" end,
			get_hp = function() return 20 end,
			hud_add = function(_, def)
				if def and def.size ~= nil and (type(def.size.x) ~= "number" or type(def.size.y) ~= "number") then
					error("Invalid vector coordinate y (value is nil).")
				end
				hud_added = hud_added + 1; return hud_added
			end,
			hud_change = function() hud_changed = hud_changed + 1 end,
			hud_remove = function() hud_removed = hud_removed + 1 end,
		}
		local old_player = core.get_player_by_name
		core.get_player_by_name = function(name)
			return name == "notice_selftest" and fake_notice_player or old_player(name)
		end
		cm.exhibit_notice.begin("notice_selftest", 3)
		cm.exhibit_notice.update("notice_selftest", "checking", "Checking a record")
		check("exhibit loading notice has reusable title and status HUDs", hud_added == 2 and hud_changed >= 2,
			hud_added .. "/" .. hud_changed)
		cm.exhibit_notice.remove("notice_selftest")
		check("exhibit loading notice cleanup removes both HUDs", hud_removed == 2, tostring(hud_removed))
		core.get_player_by_name = old_player
	end
	check("structure exhibit live lookup leaves rooms", not cm.exhibit_live_at({ x = 0, y = 0, z = 0 }))
	check("every world has a portal back to the museum", backs == #cm.regions,
		tostring(backs) .. " " .. table.concat(missing_backs, ", "))
	check("every world's entrance arch carries its name", banners == #cm.regions, tostring(banners))

	-- Signs and doors in the museum: the welcome board, a plaque above each display, the front door.
	local signs = 0
	for _, obj in ipairs(core.get_objects_inside_radius({ x = 0, y = 5, z = -30 }, 12)) do
		local e = obj:get_luaentity()
		if e and e.name == "crystalminer:sign" then signs = signs + 1 end
	end
	check("the foyer has its signs", signs >= 2, tostring(signs))
	local plaques, panel_plaques = 0, 0
	for _, d in ipairs(cm.G.displays(content.gate.at)) do
		for _, obj in ipairs(core.get_objects_inside_radius({ x = d.look_at.x, y = 4.5, z = -29.5 }, 1)) do
			local e = obj:get_luaentity()
			if e and e.name == "crystalminer:sign" then
				plaques = plaques + 1
				if e.data and e.data.format == "panel" then panel_plaques = panel_plaques + 1 end
			end
		end
	end
	check("every display has its panel sign", plaques == 4 and panel_plaques == 4, plaques .. "/" .. panel_plaques)
	local tier_banners = 0
	for _, bx in ipairs({ -45, -25, 0, 35 }) do
		for _, obj in ipairs(core.get_objects_inside_radius({ x = bx, y = 10.0, z = cm.lobby.Z1 - 0.52 }, 1)) do
			local e = obj:get_luaentity()
			if e and e.name == "crystalminer:sign" and e.data and e.data.format == "banner" then
				tier_banners = tier_banners + 1
			end
		end
	end
	check("portal hall tier 1..4 banners stand at y=10.0", tier_banners == 4, tostring(tier_banners))
	local door = core.get_node({ x = cm.lobby.Z0 and -1 or 0, y = 1, z = cm.lobby.Z0 }).name
	check("the museum has a front door", door == "crystalminer:door_bottom", door)
	cm.toggle_door({ x = -1, y = 1, z = cm.lobby.Z0 })
	-- Open doors stand against the jambs: the leaves of a double door are turned opposite ways,
	-- and a doorway in a wall at fixed z runs along x (facedir 0/2), at fixed x along z (1/3).
	local function p2(x, z) local n = core.get_node({ x = x, y = 1, z = z }) return n.name .. "/" .. n.param2 end
	check("inner doors in an east-west wall open against its jambs",
		p2(-1, -30) == "crystalminer:door_bottom_open/0" and p2(0, -30) == "crystalminer:door_bottom_open/2",
		p2(-1, -30) .. " " .. p2(0, -30))
	check("inner doors in a north-south wall open against its jambs",
		p2(-21, -41) == "crystalminer:door_bottom_open/1" and p2(-21, -40) == "crystalminer:door_bottom_open/3",
		p2(-21, -41) .. " " .. p2(-21, -40))
	local function nm(x, y, z) return core.get_node({ x = x, y = y, z = z }).name end
	check("doorways are 3 high inside and front door has a glass transom",
		nm(-1, 3, -30) == "air" and nm(0, 3, -30) == "air" and nm(-1, 3, cm.lobby.Z0) == "crystalminer:roof_glass"
		and nm(-1, 4, -30) == "crystalminer:stone_brick", nm(-1, 3, -30) .. " " .. nm(-1, 3, cm.lobby.Z0) .. " " .. nm(-1, 4, -30))
	-- Gallery 1 closed campus side doors (x = +/-60, z = -17..-16) preserve museum_shell_gaps() == 0.
	check("Gallery 1 closed double side doors have glass transoms and stone headers",
		nm(-60, 1, -17) == "crystalminer:door_bottom" and nm(-60, 2, -17) == "crystalminer:door_top"
		and nm(-60, 3, -17) == "crystalminer:roof_glass" and nm(-60, 4, -17) == "crystalminer:stone_brick"
		and nm(60, 1, -16) == "crystalminer:door_bottom" and nm(60, 2, -16) == "crystalminer:door_top"
		and nm(60, 3, -16) == "crystalminer:roof_glass" and nm(60, 4, -16) == "crystalminer:stone_brick",
		nm(-60, 1, -17) .. "/" .. nm(60, 1, -16))
	local stale = core.add_entity({ x = 0, y = 6, z = -20 }, "crystalminer:sign",
		core.serialize({ format = "label", text = "old", v = "an earlier build" }))
	check("a sign from an earlier build of the world removes itself", stale == nil or stale:get_pos() == nil)
	-- NPCs: all 27 roster entries added once each, never twice, and one saved by an earlier version removes itself.
	local function npc_counts()
		local counts = { guide = 0, visitor = 0, support = 0, persona = 0, character = 0, total = 0 }
		for _, e in pairs(core.luaentities) do
			if e.object and e.object:get_pos() then
				if e.name == "crystalminer:guide_npc" then counts.guide = counts.guide + 1; counts.total = counts.total + 1
				elseif e.name == "crystalminer:museum_visitor" then counts.visitor = counts.visitor + 1; counts.total = counts.total + 1
				elseif e.name == "crystalminer:support_npc" then counts.support = counts.support + 1; counts.total = counts.total + 1
				elseif e.name == "crystalminer:ai_persona_npc" then counts.persona = counts.persona + 1; counts.total = counts.total + 1
				elseif e.name == "crystalminer:character_npc" then counts.character = counts.character + 1; counts.total = counts.total + 1
				end
			end
		end
		return counts
	end
	for _, p in ipairs(cm.npc_places) do
		core.load_area({ x = p.x - 1, y = p.y - 1, z = p.z - 1 }, { x = p.x + 1, y = p.y + 2, z = p.z + 1 })
	end
	cm.npc_refresh(true)
	cm.npc_refresh(true)
	local nc = npc_counts()
	check("NPCs: one information-desk NPC and eight visitors, no duplicates", nc.guide == 1 and nc.visitor == 8,
		nc.guide .. " " .. nc.visitor)
	check("NPCs: all 37 roster NPCs spawned with no duplicates (1 guide + 8 visitors + 1 support + 3 persona + 24 character)",
		#cm.npc_places == 37 and nc.total == 37 and nc.support == 1 and nc.persona == 3 and nc.character == 24,
		string.format("places=%d total=%d support=%d persona=%d char=%d", #cm.npc_places, nc.total, nc.support, nc.persona, nc.character))
	local old_npc = core.add_entity({ x = 0, y = 1, z = -20 }, "crystalminer:museum_visitor",
		core.serialize({ slot = 1, home = { x = 0, y = 1, z = -20 } }))
	check("NPCs: one saved in the map by an earlier version removes itself", old_npc == nil or old_npc:get_pos() == nil)
	local blocked = {}
	for _, p in ipairs(cm.npc_places) do
		core.load_area({ x = p.x, y = p.y, z = p.z }, { x = p.x, y = p.y + 1, z = p.z })
		local here, above = core.get_node(p).name, core.get_node({ x = p.x, y = p.y + 1, z = p.z }).name
		if here ~= "air" or above ~= "air" then blocked[#blocked + 1] = core.pos_to_string(p) .. " " .. here .. "/" .. above end
	end
	check("NPCs: every NPC stands in free space, not inside furniture", #blocked == 0, table.concat(blocked, ", "))
	-- The desk NPC opens Prism's chat, the one window for questions; /ask does too, and /ask <question> asks there.
	do
		local saved_open, opened = cm.open_tutor, {}
		cm.open_tutor = function(n, q) opened[#opened + 1] = { n, q } end
		local desk_npc
		for _, e in pairs(core.luaentities) do
			if e.name == "crystalminer:guide_npc" and e.object:get_pos() then desk_npc = e end
		end
		local fake = { is_player = function() return true end, get_player_name = function() return "desker" end }
		if desk_npc then desk_npc:on_rightclick(fake) end
		check("NPCs: the desk NPC opens Prism's chat", #opened == 1 and opened[1][1] == "desker" and opened[1][2] == nil,
			tostring(#opened))
		local ask = core.registered_chatcommands.ask
		local ok1 = ask.func("asker", "")
		local ok2 = ask.func("asker", "  What is a mirror?  ")
		check("/ask opens Prism's chat; /ask <question> asks there", ok1 and ok2 and #opened == 3
			and opened[2][2] == "" and opened[3][2] == "What is a mirror?", tostring(#opened))
		cm.open_tutor = saved_open
	end
	-- Guides: a first arrival marks the place as guided (the window opens a moment later), and the
	-- window carries the steps; the Try-it Pad has its labels.
	for _, f in ipairs(cm.on_area) do f("guidetester", "fourfold_tower", live("fourfold_tower")) end
	check("a first arrival shows the place's guide", (cm.progress("guidetester").guided or {}).fourfold_tower == true)
	local gfs = cm.guide_formspec("fourfold_tower")
	check("the guide window has the steps", gfs:find("What to do", 1, true) ~= nil and gfs:find("windmill", 1, true) ~= nil)
	local padsigns = 0
	for _, obj in ipairs(core.get_objects_inside_radius({ x = cm.PAD_BUILD.x - 2, y = 4, z = cm.PAD_BUILD.z }, 9)) do
		local e = obj:get_luaentity()
		if e and e.name == "crystalminer:sign" then padsigns = padsigns + 1 end
	end
	check("the Try-it Pad has its box signs and lever labels", padsigns >= 6, tostring(padsigns))
	-- Furniture: the foyer carpet, a bench, and every sculpture on its plinth.
	check("the foyer has its carpet", core.get_node({ x = 0, y = 1, z = -40 }).name == "crystalminer:carpet")
	check("Gallery 1 has benches facing the displays", core.get_node({ x = 0, y = 1, z = -9 }).name == "crystalminer:bench")
	local sculpted, seen_new = 0, {}
	for _, sc in ipairs(cm.SCULPTURES.list) do
		local b = sc.blocks[1]
		if core.get_node({ x = sc.at[1] + b[1], y = 2 + b[2], z = sc.at[2] + b[3] }).name == "crystalminer:" .. b[4]
			and core.get_node({ x = sc.at[1], y = 1, z = sc.at[2] }).name == "crystalminer:marble" then
			sculpted = sculpted + 1
			seen_new[sc.id] = true
		end
	end
	check("every sculpture stands on its plinth (all 9, incl. roto_bar4, tetra_bar43m, monoclinic_2m, chiral_222)",
		#cm.SCULPTURES.list == 9 and sculpted == #cm.SCULPTURES.list
		and seen_new.roto_bar4 and seen_new.tetra_bar43m and seen_new.monoclinic_2m and seen_new.chiral_222,
		tostring(sculpted) .. "/" .. tostring(#cm.SCULPTURES.list))
	check("the front door opens", core.get_node({ x = -1, y = 2, z = cm.lobby.Z0 }).name == "crystalminer:door_top_open")

	-- Campus builds across all 4 wings (Bragg Pool, Cafe Lattice, Hedge Maze, Royal Library, Observatory, Promenade).
	do
		local campus_probes = {
			{ "Bragg Pool water", { x = 4, y = 1, z = -90 }, "crystalminer:water_tile" },
			{ "Cafe Lattice counter", { x = -91, y = 1, z = -20 }, "crystalminer:cafe_counter" },
			{ "Hedge Maze centre crystal", { x = -101, y = 1, z = 25 }, "crystalminer:crystal_emerald" },
			{ "Observatory copper dome", { x = 109, y = 11, z = 42 }, "crystalminer:copper_roof" },
			{ "Observatory dome finial", { x = 94, y = 22, z = 42 }, "crystalminer:crystal_block_amber" },
			{ "North Promenade monument", { x = 0, y = 1, z = 118 }, "crystalminer:marble" },
		}
		local bad_probes = {}
		for _, pr in ipairs(campus_probes) do
			core.load_area(pr[2], pr[2])
			local got = core.get_node(pr[2]).name
			if got ~= pr[3] then bad_probes[#bad_probes + 1] = pr[1] .. "=" .. got end
		end
		-- Check at least one Royal Library lectern has valid book_id metadata.
		local plan = cm.campus_layout and cm.campus_layout.build_plan() or { lecterns = {} }
		local campus_lecterns_ok = #(plan.lecterns or {}) > 0
		for _, lec in ipairs(plan.lecterns or {}) do
			local lpos = { x = lec.pos.x, y = cm.GROUND_Y + lec.pos.y, z = lec.pos.z }
			core.load_area(lpos, lpos)
			if core.get_node(lpos).name ~= "crystalminer:lectern"
				or core.get_meta(lpos):get_string("book_id") ~= lec.book_id then
				campus_lecterns_ok = false
				bad_probes[#bad_probes + 1] = "lectern:" .. lec.book_id
			end
		end
		check("campus builds: all 4 wings and campus lecterns with book_id metadata are built live",
			#bad_probes == 0 and campus_lecterns_ok, table.concat(bad_probes, ", "))
	end

	-- Prism, the AI tutor: on the information desk, and a chat that keeps the conversation. The HTTP call is swapped for one that answers at once; the self-test server has no tutor configured.
	local desk = cm.TUTOR_DESK
	check("tutor: the screen stands on the information desk",
		core.get_node({ x = desk.x, y = 3, z = desk.z }).name == "crystalminer:tutor_screen"
		and core.get_node({ x = desk.x, y = 2, z = desk.z }).name == "crystalminer:marble")
	check("tutor: Prism floats behind it", core.get_node({ x = desk.x, y = 5, z = desk.z - 2 }).name == "crystalminer:tutor_prism")
	local tu, Tm = cm.tutor, cm.tutor.T
	local saved_on, saved_send, sent = tu.on, Tm.send, nil
	local saved_bcast = core.settings:get_bool("crystalminer.billboard_broadcast", false)
	check("tutor: disabled by default for offline play", saved_on == false
		and core.settings:get_bool("crystalminer.tutor_enabled", false) == false, tostring(saved_on))
	check("billboard: public broadcast is off by default", saved_bcast == false, tostring(saved_bcast))
	tu.on = true
	Tm.send = function(_, _, body, _, _, cb) sent = body cb("A **mirror** reflects.", nil) end
	cm.tutor_ask("chatter_private", "Is my question private?")
	check("billboard: with broadcast off, student /ask is not posted to the public wall",
		cm.billboard_state().mode == "idle" and cm.billboard_state().q == nil, cm.billboard_state().mode)
	core.settings:set_bool("crystalminer.billboard_broadcast", true)
	cm.billboard_asked(nil)
	check("billboard: raw free-text prompt is withheld while thinking",
		cm.billboard_state().mode == "thinking" and cm.billboard_state().q == nil)
	sent = nil
	cm.tutor_ask("chatter", "What is a mirror?")
	local c = cm.tutor_chats["chatter"]
	check("tutor: a question and its answer are kept", c and #c.msgs == 2 and c.msgs[1].role == "user"
		and c.msgs[2].role == "assistant" and not c.waiting, c and tostring(#c.msgs))
	check("tutor: the question went out with the chat prompt", sent ~= nil, "nothing sent")
	local bst = cm.billboard_state()
	check("billboard: when broadcast is enabled, shows the latest question and answer",
		bst.mode == "answer" and bst.q == "What is a mirror?" and bst.a == "A **mirror** reflects.", bst.mode)
	local btex = cm.BILLBOARD.texture(cm.BILLBOARD.rows(bst, content.tutor.board), content.tutor.board)
	check("billboard: renders in a single 768x448 texture update",
		cm.BILLBOARD.TEX_W == 768 and cm.BILLBOARD.TEX_H == 448 and btex:find("%^%[resize:768x448$") ~= nil)
	local boards, facing = 0, true
	for _, obj in ipairs(core.get_objects_inside_radius({ x = 40, y = 9.5, z = -49.48 }, 1.5)) do
		local e = obj:get_luaentity()
		if e and e.name == "crystalminer:billboard" then
			boards = boards + 1
			facing = facing and math.abs(obj:get_yaw() - cm.SG.YAW.n) < 0.01
		end
	end
	check("billboard: hangs above Prism's desk, facing the room", boards == 1 and facing,
		boards .. " " .. tostring(facing))
	check("billboard: its mount in the wall puts it back if it is lost",
		core.get_node(cm.BILLBOARD.AT.wall).name == "crystalminer:billboard_mount" and cm.BILLBOARD.present())
	local fs = cm.tutor_formspec("chatter")
	check("tutor: the window shows the welcome, the answer in bold and the question box",
		fs:find("Prism", 1, true) and fs:find("<b>mirror</b>", 1, true) and fs:find("field[5.35,9.25;9.9,0.85;msg;;]", 1, true)
		and fs:find("scroll_container_end[]", 1, true), fs:sub(1, 200))
	cm.tutor_ask("chatter", "Again?")
	check("tutor: too soon again shows a friendly wait", c.notice and c.notice:find("ask again"), tostring(c.notice))
	local clear_bb = core.registered_chatcommands.clearbillboard
	local ok_cbb = clear_bb and clear_bb.privs and clear_bb.privs.teacher == true and clear_bb.func("teacher_test", "")
	check("billboard: teacher /clearbillboard resets the wall and clears saved state",
		ok_cbb == true and cm.billboard_state().mode == "idle" and storage:get_string("billboard") == "")
	core.settings:set_bool("crystalminer.billboard_broadcast", saved_bcast)
	tu.on = false
	sent = nil
	cm.tutor_ask("sleepy", "Hello?")
	local sc = cm.tutor_chats["sleepy"]
	local sfs = cm.tutor_formspec("sleepy")
	check("tutor: switched off, delivers 2-message offline reply pair with 0 outbound HTTP",
		sent == nil and (not http_spy or http_spy.count() == 0)
		and sc and #sc.msgs == 2 and sc.msgs[1].role == "user"
		and sc.msgs[2].role == "assistant" and type(sc.msgs[2].text) == "string" and #sc.msgs[2].text > 0
		and sfs:find(core.formspec_escape(content.tutor.off), 1, true) ~= nil,
		sc and string.format("sent=%s msgs=%d", tostring(sent), #sc.msgs) or "no chat")
	tu.on, Tm.send = saved_on, saved_send

	-- Tour: a visitor on the tour may build only at their active tour stop, and leaving ends the tour.
	cm.tour_state["visitor"] = { i = 4 }
	local kal = live("kaleidoscope").region
	check("tour: a visitor at stop 4 may build in the Kaleidoscope",
		core.is_protected({ x = kal.min[1] + 1, y = kal.min[2] + 1, z = kal.min[3] + 1 }, "visitor") == false)
	check("tour: stop 4 does not unlock another tour stop (Mirror Plaza, stop 3)",
		core.is_protected({ x = m.min[1] + 1, y = m.min[2] + 1, z = m.min[3] + 1 }, "visitor") == true)
	local sh = live("screw_hall").region
	check("tour: and does not unlock regions the tour does not visit",
		core.is_protected({ x = sh.min[1] + 1, y = sh.min[2] + 1, z = sh.min[3] + 1 }, "visitor") == true)
	for _, f in ipairs(cm.on_area) do f("visitor", "mirror_plaza", live("mirror_plaza")) end
	check("tour: leaving the active tour stop ends the tour", cm.tour_state["visitor"] == nil)

	-- Teacher view lists the student who answered questions.
	local listed = false
	for _, r in ipairs(cm.class_rows()) do if r.name == "student" and r.tier == 1 then listed = true end end
	check("teacher class view lists students with their tier", listed)

	-- Progress board: lists the gate for a tier-0 player and has a button to go there.
	local fs = cm.board_formspec("newbie")
	check("progress board offers a button to the Symmetry Gate", fs:find("go_symmetry_gate", 1, true) ~= nil)

	-- Quiz window: a wrong option is greyed out and the hint shown.
	local q1 = L.questions(content.gate, 0)[1]
	local qfs = cm.quiz_formspec(q1, { wrong = { [0] = true }, feedback = "Not quite. " .. q1.hint })
	check("quiz window greys out a wrong option and shows the hint",
		qfs:find("not this one", 1, true) ~= nil and qfs:find("opt_0", 1, true) == nil and qfs:find("mirror image", 1, true) ~= nil)

	-- Review questions: /quiz in a place with nothing open at the player's tier asks one of its
	-- questions from that tier or below, and answering it changes nothing that is stored.
	do
		local pending = cm.pending_question
		local function submit(who, fields)
			local fake = { get_player_name = function() return who end }
			for _, f in ipairs(core.registered_on_player_receive_fields) do
				local ok, handled = pcall(f, fake, "crystalminer:quiz", fields)
				if not ok then return false, handled end
				if handled then return true end
			end
			return true
		end
		local who = "reviewer"
		local rp = cm.progress(who)
		rp.tier = 4
		cm.save_progress(who)
		cm.current_area[who] = content.gate.id
		local stored = storage:get_string("progress:" .. who)
		local rec = core.serialize(cm.record(who))
		cm.show_quiz(who)
		local st = pending[who]
		check("review: a tier-4 player in Gallery 1 gets a Gate question as a review",
			st and st.review == true and st.id:find("^symmetry_gate%.0%.") ~= nil, st and st.id)
		local q = st and L.question(content, st.id)
		check("review: the quiz window says it does not change the tier",
			q and cm.quiz_formspec(q, st):find(content.quiz_review.label, 1, true) ~= nil)
		local first = st and st.id
		pending[who] = nil
		cm.show_quiz(who, true)
		check("review: not offered right after a correct answer (the player is told where to go instead)",
			pending[who] == nil)
		pending[who] = st
		cm.show_quiz(who)
		check("review: /quiz again shows a different question", pending[who] and pending[who].id ~= first,
			pending[who] and pending[who].id)
		st = pending[who]
		q = st and L.question(content, st.id)
		local wrong = q and (q.answer + 1) % #q.options
		local ok1, err1 = submit(who, { ["opt_" .. tostring(wrong)] = "x" })
		check("review: a wrong answer greys out the option and shows the hint", ok1 and pending[who] == st
			and st.review == true and st.wrong[wrong] == true and (st.feedback or ""):find(q.hint, 1, true) ~= nil, tostring(err1))
		local ok2, err2 = submit(who, { ["opt_" .. tostring(q and q.answer)] = "x" })
		check("review: a right answer closes the question", ok2 and pending[who] == nil, tostring(err2))
		check("review: answering leaves the tier and the answered questions unchanged",
			rp.tier == 4 and next(rp.answered) == nil and cm.progress(who).tier == 4, tostring(rp.tier))
		check("review: nothing stored changes (progress, learning record)",
			storage:get_string("progress:" .. who) == stored and core.serialize(cm.record(who)) == rec)
		check("review: answer() still refuses a question below the tier", cm.answer(who, first, L.question(content, first).answer) == false
			and next(rp.answered) == nil and rp.tier == 4)

		-- No spoilers: a tier-2 player in Mirror Plaza (questions at tiers 1 and 3) reviews only tier 1.
		local w2 = "reviewer2"
		cm.progress(w2).tier = 2
		cm.current_area[w2] = "mirror_plaza"
		local tiers_ok, n = true, #L.questions(L.area(content, "mirror_plaza"), 1)
		for _ = 1, 2 * n + 1 do
			cm.show_quiz(w2)
			local s = pending[w2]
			if not (s and s.review and s.id:find("^mirror_plaza%.1%.")) then tiers_ok = false end
		end
		check("review: never a question above the player's tier", tiers_ok)
		cm.current_area[w2] = ""
		pending[w2] = nil
		cm.show_quiz(w2)
		check("review: outside any place, /quiz still only lists where questions wait", pending[w2] == nil)

		-- A tier-0 player in Gallery 1 still gets the normal first Gate question.
		local w0 = "gate_newbie"
		cm.current_area[w0] = content.gate.id
		cm.show_quiz(w0)
		check("review: a tier-0 player still gets the normal Gate question", pending[w0] and not pending[w0].review
			and pending[w0].id == L.questions(content.gate, 0)[1].id, pending[w0] and pending[w0].id)
		for _, w in ipairs({ who, w2, w0 }) do pending[w] = nil; cm.current_area[w] = nil end
	end

	-- Free Lab: a hexagonal group is refused, 4mm is applied.
	local lab = live("free_lab")
	cm.apply_symmetry("teacher_test", lab, "6mm")
	check("free lab refuses 6mm", lab.symbol == "1", lab.symbol)
	cm.apply_symmetry("teacher_test", lab, "4mm")
	check("free lab accepts 4mm", lab.symbol == "4mm" and #lab.region.group.ops == 8, lab.symbol)

	-- Symmetry markers: one endless particle spawner per dot, added and deleted only on change.
	-- The engine call is real here once; for the rest the spawner functions are swapped for counters. For a player who is not here, 5.4 and 5.6 fail with -1 (seen as 4294967295), while 5.17 hands out an id and sends nothing. Either way spawner_ok must tell the two apart (see test_elements.lua).
	local kl = live("kaleidoscope")
	local probe = cm.E.marker_def(kl.dots[1], nil)
	local real = core.add_particlespawner(probe)
	check("markers: the engine accepts the spawner definition", cm.E.spawner_ok(real), tostring(real))
	if cm.E.spawner_ok(real) then core.delete_particlespawner(real) end
	local absent = core.add_particlespawner(cm.E.marker_def(kl.dots[1], "nobody_here"))
	check("markers: a spawner for a player who is not here is a failure or a new id",
		absent == 4294967295 or absent == -1 or (cm.E.spawner_ok(absent) and absent ~= real), tostring(absent))
	if cm.E.spawner_ok(absent) then core.delete_particlespawner(absent) end
	local api, shown, adds, defs_ok = cm.marker_api, {}, 0, true
	local saved_add, saved_delete = api.add, api.delete
	local function count() local n = 0 for _ in pairs(shown) do n = n + 1 end return n end
	api.add = function(def)
		adds = adds + 1
		defs_ok = defs_ok and def.playername == "markers" and def.time == 0 and def.minpos == def.maxpos
		shown[adds] = def
		return adds
	end
	api.delete = function(id, name)
		defs_ok = defs_ok and name == "markers" and shown[id] ~= nil
		shown[id] = nil
	end
	local elements = core.registered_chatcommands["elements"].func
	cm.progress("markers").tier = #content.tiers + 1
	cm.sync_markers("markers", kl)
	check("markers: entering the Kaleidoscope shows one spawner per dot", count() == #kl.dots and #kl.dots > 1000,
		count() .. " of " .. #kl.dots)
	for _ = 1, 10 do cm.sync_markers("markers", kl) end
	check("markers: staying sends nothing more", adds == #kl.dots, tostring(adds))
	local axes = 0
	for _, d in ipairs(kl.dots) do if d.kind == "axes" then axes = axes + 1 end end
	elements("markers", "axes")
	cm.sync_markers("markers", kl)
	check("markers: /elements axes keeps only the axes", count() == axes and adds == #kl.dots, count() .. " of " .. axes)
	elements("markers", "none")
	cm.sync_markers("markers", kl)
	check("markers: /elements none removes them all", count() == 0 and cm.markers.markers == nil, tostring(count()))
	elements("markers", "all")
	cm.sync_markers("markers", kl)
	check("markers: /elements all brings them back", count() == #kl.dots, tostring(count()))
	cm.sync_markers("markers", live("translation_hall"))
	check("markers: another region replaces them", count() == #live("translation_hall").dots, tostring(count()))
	cm.sync_markers("markers", nil)
	check("markers: leaving removes them all", count() == 0 and cm.markers.markers == nil, tostring(count()))
	local exhibit_live = cm.exhibit_live_at({x=-220, y=3, z=-7})
	cm.sync_markers("markers", exhibit_live)
	check("markers: entering an exhibit shows every exhibit dot", exhibit_live
		and count() == #exhibit_live.dots,
		tostring(count()) .. " of " .. tostring(exhibit_live and #exhibit_live.dots or 0))
	cm.sync_markers("markers", nil)
	check("markers: leaving an exhibit removes its dots", count() == 0 and cm.markers.markers == nil, tostring(count()))
	cm.sync_markers("newbie", kl)
	check("markers: a locked region shows none", count() == 0 and cm.markers.newbie == nil, tostring(count()))
	check("markers: every spawner was for the player, endless, at one point", defs_ok)
	api.add, api.delete = saved_add, saved_delete

	-- Gallery 2 holograms: the six projectors are static museum furniture; the marker API is
	-- swapped here so scan, cloud timing and generation refresh can be checked without a real client.
	local holo_centres = cm.hologram_centres or {}
	local gallery2 = cm.gallery2_layout
	local old_holo_centres = {
		{ x = -45, z = 28 }, { x = -31, z = 28 }, { x = -45, z = 40 },
		{ x = -31, z = 40 }, { x = -45, z = 52 }, { x = -31, z = 52 },
	}
	for n, c in ipairs(holo_centres) do
		local lamp = core.get_node({ x = c.x, y = 2, z = c.z }).name
		local left = { x = c.x - 1, y = 1, z = c.z - 3 }
		local right = { x = c.x + 1, y = 1, z = c.z - 3 }
		check("hologram pedestal " .. n .. " lamp and no manual controls", lamp == "crystalminer:lamp"
			and core.get_node(left).name == "air" and core.get_node(right).name == "air")
		local plaques = 0
		for _, object in ipairs(core.get_objects_inside_radius({ x = c.x, y = 2, z = c.z - 2 }, 3)) do
			local entity = object:get_luaentity()
			if entity and entity.name == "crystalminer:sign" and entity.data and entity.data.opts
				and entity.data.opts.holo_pedestal == n then plaques = plaques + 1 end
		end
		check("hologram pedestal " .. n .. " has one plaque", plaques == 1, tostring(plaques))
	end
	if gallery2 then
		local carpet_ok = true
		for x = -39, -35 do
			for z = -3, 59 do
				local occupied = x >= gallery2.haeuy.base.x0 and x <= gallery2.haeuy.base.x1
					and z >= gallery2.haeuy.base.z0 and z <= gallery2.haeuy.base.z1
				if not occupied then carpet_ok = carpet_ok and core.get_node({ x = x, y = 1, z = z }).name == "crystalminer:carpet" end
			end
		end
		check("Gallery 2 has the widened carpet", carpet_ok)
		for _, b in ipairs(gallery2.benches) do
			check("Gallery 2 new bench at " .. b.x0 .. "," .. b.z0,
				core.get_node({ x = b.x0, y = 1, z = b.z0 }).name == "crystalminer:bench")
		end
		for _, x in ipairs({ -50, -26 }) do for _, z0 in ipairs({ 7, 39 }) do
			check("Gallery 2 old bench removed at " .. x .. "," .. z0,
				core.get_node({ x = x, y = 1, z = z0 }).name == "air")
		end end
	end
	-- Every old centre lies inside a new pedestal (they moved by 2 to 3 blocks), so check the old cells that
	-- are NOT covered by a new pedestal: pedestal blocks, lamp, plaque holder and button spots must be gone.
	for _, c in ipairs(old_holo_centres) do
		local leftover, checked = {}, 0
		for dx = -2, 2 do for dz = -3, 2 do
			local x, z, covered = c.x + dx, c.z + dz, false
			for _, n in ipairs(holo_centres) do if math.abs(x - n.x) <= 2 and math.abs(z - n.z) <= 2 then covered = true end end
			if not covered then
				for y = 1, 3 do
					checked = checked + 1
					local name = core.get_node({ x = x, y = y, z = z }).name
					if name ~= "air" then leftover[#leftover + 1] = x .. "," .. y .. "," .. z .. "=" .. name end
				end
			end
		end end
		check("old hologram pedestal at " .. c.x .. "," .. c.z .. " leaves nothing behind", #leftover == 0 and checked > 0, table.concat(leftover, " "))
	end
	if cm.hologram_step_player and holo_centres[3] then
		-- The self-test world has no web access, so lend every empty room a baked fallback for the
		-- Gallery-wide entrance check. Restore the records after the isolated marker test.
		local saved_records = {}
		for n = 1, 6 do
			local entry = cm.exhibit_dynamic_records[n]
			saved_records[n] = entry.record
			if not entry.record then entry.record = cm.exhibit_data[(n - 1) % #cm.exhibit_data + 1] end
		end
		local old_marker_api = cm.marker_api
		local shown, removed, defs = 0, 0, {}
		cm.marker_api = { add = function(def) shown = shown + 1; defs[#defs + 1] = def; return shown end, delete = function() removed = removed + 1 end }
		local position = { x = -38, y = 1, z = -3 }
		local fake_holo_player = {
			get_player_name = function() return "hologram_selftest" end,
			get_pos = function() return position end,
			is_player = function() return true end,
		}
		cm.hologram_step_player(fake_holo_player)
		for _ = 1, 50 do cm.hologram_step_player(fake_holo_player) end
		local states = cm.hologram_viewers.hologram_selftest or {}
		local all_full = true
		for n = 1, 6 do all_full = all_full and states[n] and states[n].mode == "full" end
		check("holograms scan at the Gallery entrance", all_full, tostring(shown))
		local entrance_defs = #defs
		local alive = 0
		for i = 1, entrance_defs do if defs[i].minsize ~= 3.2 then alive = alive + defs[i].amount * defs[i].minexptime end end
		check("Gallery entrance holograms stay under the particle budget", alive < 14000, tostring(alive))
		local before_ids = states[1] and #states[1].ids or 0
		position = { x = holo_centres[1].x, y = 1, z = holo_centres[1].z }
		cm.hologram_step_player(fake_holo_player)
		states = cm.hologram_viewers.hologram_selftest or {}
		check("near pedestal resends a denser tier-1 hologram", states[1] and states[1].mode == "full"
			and states[1].tier == 1 and #states[1].ids > before_ids)
		local record = cm.exhibit_dynamic_records and cm.exhibit_dynamic_records[3] and cm.exhibit_dynamic_records[3].record
		check("hologram scan reveals points", record ~= nil and shown > 0, tostring(shown))
		if record then
			local attached, correct_timing = false, true
			for _, def in ipairs(defs) do
				attached = attached or def.attached ~= nil
				local valid = def.minexptime == 2.0 and def.maxexptime == 2.0
					and (def.amount == 18 or def.amount == 9 or def.amount == 8 or def.amount == 5 or def.amount == 4 or def.amount == 3 or def.amount == 2)
				correct_timing = correct_timing and valid
			end
			check("hologram particles use static tier timings", not attached and correct_timing, tostring(#defs))
			local before_generation = cm.hologram_generations[3]
			local before_rescan = shown
			cm.exhibit_changed[#cm.exhibit_changed](3, record)
			cm.hologram_step_player(fake_holo_player)
			cm.hologram_step_player(fake_holo_player)
			check("hologram exhibit change bumps generation and rescans", cm.hologram_generations[3] == before_generation + 1
				and shown > before_rescan)
		end
		position = { x = 0, y = 1, z = 0 }; cm.hologram_step_player(fake_holo_player)
		check("hologram leaving removes points", record ~= nil and removed > 0, tostring(removed))
		cm.marker_api = old_marker_api
		for n = 1, 6 do cm.exhibit_dynamic_records[n].record = saved_records[n] end
	end
	for _, p in ipairs(cm.exhibit_portals or {}) do
		local total, tagged = 0, 0
		for _, object in ipairs(core.get_objects_inside_radius({ x = p.pos.x > 0 and 57.48 or -57.48, y = 3, z = p.pos.z }, 3)) do
			local entity = object:get_luaentity()
			if entity and entity.name == "crystalminer:sign" then
				total = total + 1
				if entity.data and entity.data.opts and entity.data.opts.exhibit_portal_gen then tagged = tagged + 1 end
			end
		end
		check("exhibit portal at z " .. p.pos.z .. " has exactly one current plaque", total == 1 and tagged == 1, total .. "/" .. tagged)
	end

	-- One window at a time: a guide waits for the pre-test, then shows for where the player is.
	do
		local who, shown = "queuetester", {}
		local function show(n, id) shown[#shown + 1] = id end
		local saved_due = cm.pretest_due
		local qp = cm.progress(who)
		qp.guided = {}
		cm.guide_enqueue(who, "symmetry_gate", 100)
		cm.guide_enqueue(who, "tryit_pad", 100)
		check("guide queue: nothing before the delay", select(2, cm.guide_flush(who, "tryit_pad", 100.5, show)) == "wait")
		cm.pretest_due = function() return true end
		check("guide queue: waits while the pre-test is due", select(2, cm.guide_flush(who, "tryit_pad", 102, show)) == "busy")
		cm.pretest_due = function() return false end
		cm.note_window(who, "crystalminer:test", "formspec_version[4]size[1,1]")
		check("guide queue: waits while a crystalminer window is open", cm.window_open(who) == "crystalminer:test"
			and select(2, cm.guide_flush(who, "tryit_pad", 102, show)) == "busy")
		cm.note_window_closed(who, "crystalminer:test")
		qp.guided = { symmetry_gate = true, tryit_pad = true }
		local id = cm.guide_flush(who, "tryit_pad", 102, show)
		check("guide queue: after the window closes, the guide for where the player is", id == "tryit_pad"
			and #shown == 1 and shown[1] == "tryit_pad", tostring(id))
		check("guide queue: the skipped place shows on the next arrival", qp.guided.symmetry_gate == nil
			and qp.guided.tryit_pad == true)
		check("guide queue: empty afterwards", select(2, cm.guide_flush(who, "tryit_pad", 103, show)) == "empty")
		cm.note_window(who, "crystalminer:quiz", "x")
		cm.note_window(who, "crystalminer:quiz", "")
		check("window tracking: show_formspec with \"\" closes", cm.window_open(who) == nil)
		cm.note_window(who, "other_mod:thing", "x")
		check("window tracking: other mods' windows are not tracked", cm.window_open(who) == nil)
		-- The quit the engine sends reaches the tracker even though other handlers return true.
		cm.note_window(who, "crystalminer:guide", "x")
		local fake = { get_player_name = function() return who end }
		for _, f in ipairs(core.registered_on_player_receive_fields) do
			local ok, handled = pcall(f, fake, "crystalminer:guide", { quit = "true" })
			if not ok or handled then break end
		end
		check("window tracking: a quit closes the window", cm.window_open(who) == nil)
		cm.pretest_due = saved_due
	end

	-- The "Next:" line, from fake progress tables.
	do
		local H = cm.next_hint
		local function prog(tier)
			local p = { tier = tier, answered = {}, visited = { tryit_pad = true } }
			for t = 0, tier - 1 do
				for _, q in ipairs(L.questions_for_tier(content, t)) do p.answered[q.id] = true end
			end
			return p
		end
		check("next hint: new player", H.text(content, L, prog(0), "") == "Next: inspect Displays A–D in Gallery 1, then /quiz")
		local t1 = H.text(content, L, prog(1), "")
		check("next hint: tier 1 goes to a world", t1 == "Next: go to the Portal Hall and open Mirror Plaza", t1)
		check("next hint: in a world with open questions", H.text(content, L, prog(1), "mirror_plaza") == "Next: build here, then type /quiz")
		local done = prog(L.max_tier(content))
		for _, q in ipairs(L.questions_for_tier(content, done.tier)) do done.answered[q.id] = true end
		check("next hint: all done", H.text(content, L, done, "") == "You have finished every tier. Try the Free Lab or /tour.")
		local np = prog(1)
		np.visited = nil
		check("next hint: suggests the Try-it Pad until visited", (H.text(content, L, np, "") or ""):find("Try-it Pad", 1, true) ~= nil)
	end

	-- Sounds (on by default): every node of the game has footstep, dig, dug and place sounds, and
	-- each named sound has a file (name.ogg or one of the variants name.1.ogg ...). With
	-- crystalminer.sounds = false (CM_EXTRA_CONF='crystalminer.sounds = false'): none at all.
	if not core.settings:get_bool("crystalminer.sounds", true) then
		local with = {}
		for name, def in pairs(core.registered_nodes) do
			if name:find("^crystalminer:") and def.sounds and next(def.sounds) then with[#with + 1] = name end
		end
		check("sounds off: no crystalminer node has sounds", #with == 0, table.concat(with, ", ", 1, math.min(#with, 8)))
		check("sounds off: the jump sound was not added", cm.jump_sound.added == false, tostring(cm.jump_sound.added))
	else
		local dir = core.get_modpath("crystalminer") .. "/sounds/"
		local function has_file(sname)
			for _, suffix in ipairs({ "", ".1", ".2", ".3" }) do
				local f = io.open(dir .. sname .. suffix .. ".ogg", "rb")
				if f then f:close(); return true end
			end
			return false
		end
		local missing, nodes = {}, 0
		for name, def in pairs(core.registered_nodes) do
			if name:find("^crystalminer:") then
				nodes = nodes + 1
				local s = def.sounds or {}
				for _, key in ipairs({ "footstep", "dig", "dug", "place", "place_failed" }) do
					local spec = s[key]
					if type(spec) ~= "table" or not spec.name or spec.name == "" then
						missing[#missing + 1] = name .. " " .. key
					elseif not has_file(spec.name) then
						missing[#missing + 1] = name .. " " .. key .. " file " .. spec.name
					end
				end
			end
		end
		table.sort(missing)
		check("sounds: every crystalminer node (" .. nodes .. ") has footstep, dig, dug, place sounds with files",
			nodes > 30 and #missing == 0, table.concat(missing, ", ", 1, math.min(#missing, 8)))
		-- Checked from Luanti 5.5 on; with older engines (untested) a missing jump sound is only noted.
		results[#results + 1] = "info  jump sound added: " .. tostring(cm.jump_sound.added)
		if core.features.dynamic_add_media_table then
			check("sounds: the jump sound was added", cm.jump_sound.added ~= false, tostring(cm.jump_sound.added))
		end
		core.settings:set_bool("crystalminer.sounds", false)
		local off = cm.node_sounds("hard")
		core.settings:set_bool("crystalminer.sounds", true)
		check("sounds: switched off, a node gets no sounds", next(off) == nil)
	end

	-- JOSE / ASTRA Phase 3 runtime acceptance, security, classroom concurrency, and persistence checks.
	do
		local function ensure_auth(who, privs)
			local auth = core.get_auth_handler()
			if not core.player_exists(who) then
				auth.create_auth(who, core.get_password_hash(who, ""))
			end
			if privs then core.set_player_privs(who, privs) end
		end

		local function make_mock_player(who, pos, look_dir)
			local st_p = {
				pos = { x = pos.x, y = pos.y, z = pos.z },
				look_dir = look_dir or { x = 0, y = 0, z = 1 },
				huds = {},
				next_hud = 0,
				inv_items = {},
				inv_lists = { main = {} },
				armor = {},
				physics = { speed = 1.0, jump = 1.0 },
				eye_offset = { x = 0, y = 0, z = 0 },
				control = {},
				hud_flags = { hotbar = true, healthbar = true, crosshair = true, wielditem = true, breathbar = true, minimap = false },
			}
			local inv_obj = {
				set_size = function(_, list, sz) st_p.inv_size = { list, sz } end,
				set_list = function(_, list, items)
					local copy = {}
					for idx, it in ipairs(items or {}) do copy[idx] = it end
					st_p.inv_lists[list] = copy
				end,
				get_list = function(_, list) return st_p.inv_lists[list] or {} end,
				contains_item = function(_, _, item)
					local base = tostring(item):match("^%S+")
					return st_p.inv_items[base] == true
				end,
				add_item = function(_, _, item)
					local base = tostring(item):match("^%S+")
					if base then st_p.inv_items[base] = true end
				end,
			}
			return {
				state = st_p,
				is_player = function() return true end,
				get_player_name = function() return who end,
				get_pos = function() return { x = st_p.pos.x, y = st_p.pos.y, z = st_p.pos.z } end,
				set_pos = function(_, np) st_p.pos = { x = np.x, y = np.y, z = np.z } end,
				get_properties = function() return { eye_height = 1.625, hp_max = 20, breath_max = 10 } end,
				get_look_dir = function() return st_p.look_dir end,
				get_look_horizontal = function() return st_p.look_h or 0 end,
				set_look_horizontal = function(_, h) st_p.look_h = h end,
				set_look_vertical = function(_, v) st_p.look_v = v end,
				set_minimap_modes = function(_, modes, selected)
					st_p.minimap_modes = modes
					st_p.minimap_selected = selected
				end,
				set_physics_override = function(_, ov)
					for k, v in pairs(ov or {}) do st_p.physics[k] = v end
				end,
				get_physics_override = function() return st_p.physics end,
				set_eye_offset = function(_, off)
					if type(off) == "table" then
						st_p.eye_offset = { x = off.x or 0, y = off.y or 0, z = off.z or 0 }
					end
				end,
				get_player_control = function() return st_p.control end,
				get_hp = function() return 20 end,
				get_breath = function() return 10 end,
				get_armor_groups = function() return st_p.armor end,
				set_armor_groups = function(_, g) st_p.armor = g or {} end,
				hud_get_flags = function() return st_p.hud_flags end,
				hud_set_flags = function(_, fl)
					for k, v in pairs(fl or {}) do st_p.hud_flags[k] = v end
				end,
				get_inventory = function() return inv_obj end,
				set_inventory_formspec = function(_, ifs) st_p.inv_fs = ifs end,
				hud_add = function(_, def)
					if def and def.size ~= nil and (type(def.size.x) ~= "number" or type(def.size.y) ~= "number") then
						error("Invalid vector coordinate y (value is nil).")
					end
					st_p.next_hud = st_p.next_hud + 1
					st_p.huds[st_p.next_hud] = def
					return st_p.next_hud
				end,
				hud_change = function(_, id, k, v)
					if st_p.huds[id] then st_p.huds[id][k] = v end
				end,
				hud_remove = function(_, id) st_p.huds[id] = nil end,
			}
		end

		local function with_players(pmap, fn)
			local old_get = core.get_player_by_name
			local old_conn = core.get_connected_players
			local old_info = core.get_player_information
			local old_chat = core.chat_send_player
			local old_show = core.show_formspec
			local old_close = core.close_formspec
			local ctx = { chats = {}, forms = {}, shows = 0, closes = 0 }
			core.get_player_by_name = function(who) return pmap[who] or old_get(who) end
			core.get_player_information = function(who)
				if pmap[who] then return { protocol_version = 45, formspec_version = 4 } end
				return old_info and old_info(who) or nil
			end
			core.get_connected_players = function()
				local list = old_conn()
				local out = {}
				for i, pl in ipairs(list) do out[i] = pl end
				for _, pl in pairs(pmap) do out[#out + 1] = pl end
				return out
			end
			core.chat_send_player = function(who, msg)
				ctx.chats[who] = ctx.chats[who] or {}
				ctx.chats[who][#ctx.chats[who] + 1] = core.strip_colors and core.strip_colors(msg) or msg
				return old_chat(who, msg)
			end
			core.show_formspec = function(who, formname, fs_str)
				ctx.shows = ctx.shows + 1
				ctx.forms[who] = { name = formname, fs = fs_str }
				return old_show(who, formname, fs_str)
			end
			core.close_formspec = function(who, formname)
				ctx.closes = ctx.closes + 1
				if ctx.forms[who] and (formname == "" or ctx.forms[who].name == formname) then
					ctx.forms[who] = nil
				end
				return old_close(who, formname)
			end
			local ok_run, err_run = pcall(fn, ctx)
			core.get_player_by_name = old_get
			core.get_connected_players = old_conn
			core.get_player_information = old_info
			core.chat_send_player = old_chat
			core.show_formspec = old_show
			core.close_formspec = old_close
			if not ok_run then error(err_run) end
		end

		local function submit_form(player_obj, formname, fields)
			for _, f in ipairs(core.registered_on_player_receive_fields) do
				local ok_cb, handled = pcall(f, player_obj, formname, fields)
				if not ok_cb then return false, handled end
				if handled then return true end
			end
			return true
		end

		local function place_as(placer, pos, nodename)
			local node = { name = nodename }
			local old = core.get_node(pos)
			core.set_node(pos, node)
			for _, cb in ipairs(core.registered_on_placenodes) do
				cb(pos, node, placer, old, ItemStack(nodename), nil)
			end
		end

		local function dig_as(digger, pos)
			local old = core.get_node(pos)
			core.remove_node(pos)
			for _, cb in ipairs(core.registered_on_dignodes) do
				cb(pos, old, digger)
			end
		end

		local function clear_region_box(reg)
			cm.load_region(reg)
			cm.fill_fast(reg.min[1], reg.min[1] + reg.size[1] - 1,
				reg.min[2], reg.min[2] + reg.size[2] - 1,
				reg.min[3], reg.min[3] + reg.size[3] - 1, "air")
		end

		-- [P1-1] Security isolation & F04 full 9-step offline introductory workflow HTTP spy verification.
		check("[P1-1] private http and storage are not exposed on _G.crystalminer",
			cm.http == nil and cm.http_spy == nil and cm.storage == nil and cm.tutor.http == nil
			and cm.exhibit_http == nil and storage ~= nil
			and type(deps) == "table" and deps.http == nil and type(http_spy) == "table")
		check("[P1-1] tutor_cfg and api_key are not exposed on _G.crystalminer.tutor",
			(cm.tutor.cfg == nil or cm.tutor.cfg.api_key == nil)
			and cm.tutor.cfg == nil and cm.tutor.api_key == nil
			and (type(deps) ~= "table" or deps.tutor_cfg == nil))
		check("[P1-1] cm.load enforces pure-module allowlist",
			not pcall(cm.load, "init") and not pcall(cm.load, "selftest") and not pcall(cm.load, "tutor_window"))

		do
			local function format_http_log(spy)
				if not spy then return "missing http_spy" end
				local entries = {}
				for _, e in ipairs(spy.log()) do
					entries[#entries + 1] = tostring(e.fn) .. ":" .. tostring(e.url)
				end
				return "count=" .. tostring(spy.count())
					.. (#entries > 0 and (" [" .. table.concat(entries, ", ") .. "]") or "")
			end

			ensure_auth("offline_pilot", { interact = true, shout = true })
			ensure_auth("offline_f04_teacher", { interact = true, shout = true, teacher = true })
			local saved_scope = core.settings:get("crystalminer.assessment_scope")
			core.settings:set("crystalminer.assessment_scope", "intro")
			local e1 = cm.exhibit_dynamic_records[1]
			local saved_e1_rec, saved_e1_state = e1.record, e1.state
			local ic = live("inversion_core").region
			local old_after = core.after
			local f04_timers = {}
			core.after = function(_, fn, ...)
				local args, nargs = { ... }, select("#", ...)
				f04_timers[#f04_timers + 1] = function() fn(unpack(args, 1, nargs)) end
			end
			local function flush_f04_timers()
				local batch = f04_timers
				f04_timers = {}
				for _, job in ipairs(batch) do job() end
			end

			local pilot_obj = make_mock_player("offline_pilot", { x = 0, y = 1, z = -44 })
			local teacher_obj = make_mock_player("offline_f04_teacher", { x = 0, y = 1, z = -44 })
			local ok_wf, err_wf = pcall(function()
				with_players({ offline_pilot = pilot_obj, offline_f04_teacher = teacher_obj }, function(ctx)
					local items = content.assessment.items
					local intro_items = cm.A.items_for(items, "intro")

					-- Step 1: Initial world generation (emerge_area + museum + 23 worlds + Gallery 2/3 builds).
					local em_st = cm.emerge_stats or {}
					local step1_ok = (em_st.gave_up or 0) == 0 and (em_st.late or 0) == 0
						and storage:get_string("world_version") == cm.WORLD_VERSION
						and #cm.regions == 23 and #(cm.museum_layout or {}) == 6 and #(cm.exhibit_rooms or {}) == 6
						and http_spy ~= nil and http_spy.count() == 0

					-- Step 2: Player arrival (on_newplayer, on_joinplayer, welcome, pre-test due check).
					local due_before_join = cm.pretest_due("offline_pilot") == true
					for _, cb in ipairs(core.registered_on_newplayers) do cb(pilot_obj) end
					for _, cb in ipairs(core.registered_on_joinplayers) do cb(pilot_obj) end
					flush_f04_timers() -- 1s welcome + cm.on_join
					flush_f04_timers() -- 2s automatic pre_intro offer
					local join_chat = table.concat(ctx.chats["offline_pilot"] or {}, " ")
					local step2_ok = due_before_join
						and pilot_obj.state.pos.z == cm.SPAWN.z
						and join_chat:find("crystalminer", 1, true) ~= nil
						and ctx.forms["offline_pilot"] ~= nil and ctx.forms["offline_pilot"].name == "crystalminer:test"
						and cm.pretest_due("offline_pilot") == false
					-- Answer 5-item pre_intro on arrival (1/5).
					submit_form(pilot_obj, "crystalminer:test", { start = "Start" })
					for idx, it in ipairs(intro_items) do
						local ch = idx == 1 and it.answer or (#it.options - 1)
						submit_form(pilot_obj, "crystalminer:test", { ["opt_" .. ch] = "x" })
					end

					-- Step 3: Exhibits (Portal Hall exhibit room entry/loading + Gallery 2 hologram inspection).
					local ep1 = cm.exhibit_portals[1].pos
					core.registered_nodes["crystalminer:teleporter"].on_punch(
						ep1, { name = "crystalminer:teleporter" }, pilot_obj)
					local holo_c1 = cm.hologram_centres[1]
					pilot_obj:set_pos({ x = holo_c1.x, y = 1, z = holo_c1.z })
					cm.hologram_step_player(pilot_obj)
					local holo_seen = cm.hologram_viewers["offline_pilot"]
						and cm.hologram_viewers["offline_pilot"][1] ~= nil
					pilot_obj:set_pos({ x = 0, y = 1, z = -44 })
					cm.hologram_step_player(pilot_obj)
					local step3_ok = e1.state == "ready" and e1.record ~= nil
						and cm.exhibit_in_flight() == 0 and holo_seen == true

					-- Step 4: Museum navigation (Foyer -> Gallery 1 -> Gallery 3 clue crystal).
					local nav_foyer = core.registered_chatcommands.spawn.func("offline_pilot", "")
					local nav_g1 = cm.teleport("offline_pilot", "symmetry_gate")
					local nav_g3 = cm.teleport("offline_pilot", "crystal_museum")
					local cpos = cm.museum_layout[1].clue
					core.registered_nodes["crystalminer:clue"].on_punch(
						cpos, { name = "crystalminer:clue" }, pilot_obj)
					local clue_opened = ctx.forms["offline_pilot"]
						and ctx.forms["offline_pilot"].name == "crystalminer:clue"
					submit_form(pilot_obj, "crystalminer:clue",
						{ ["c_" .. cm.museum_layout[1].ex.clue.answer] = "x" })
					local step4_ok = nav_foyer and nav_g1 and nav_g3 and clue_opened
						and cm.discoveries("offline_pilot") == 1

					-- Step 5: Quiz completion (Symmetry Gate Q1-Q5 -> Tier 1 unlock).
					cm.teleport("offline_pilot", "symmetry_gate")
					local gate_area_sync = cm.current_area["offline_pilot"] == content.gate.id
					core.registered_chatcommands.quiz.func("offline_pilot", "")
					for _, q in ipairs(L.questions(content.gate, 0)) do
						submit_form(pilot_obj, "crystalminer:quiz", { ["opt_" .. q.answer] = "x" })
					end
					local step5_ok = gate_area_sync and cm.progress("offline_pilot").tier == 1

					-- Step 6 & Step 7: Building & Predictions (Try-it Pad lever prediction + Mirror Plaza,
					-- Fourfold Tower, and floating Inversion Core multiplicity predictions, placements & removals).
					cm.teleport("offline_pilot", "tryit_pad")
					for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
						core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
						core.set_node({ x = rr.x + dx, y = rr.y + dy, z = rr.z + dz }, { name = "air" })
					end end end
					for _, o in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 2, 0, 1 }, { 0, 1, 0 }, { 0, 2, 0 } }) do
						core.set_node({ x = b.x + 1 + o[1], y = b.y + o[2], z = b.z + 1 + o[3] }, { name = "crystalminer:red" })
					end
					ctx.chats["offline_pilot"] = {}
					core.registered_nodes["crystalminer:lever_M"].on_punch(
						{ x = 0, y = 0, z = 0 }, { name = "crystalminer:lever_M" }, pilot_obj)
					local pad_form_ok = ctx.forms["offline_pilot"]
						and ctx.forms["offline_pilot"].name == "crystalminer:predict"
					submit_form(pilot_obj, "crystalminer:predict", { no = "x" })
					local pad_reds = 0
					for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
						if core.get_node({ x = rr.x + dx, y = rr.y + dy, z = rr.z + dz }).name == "crystalminer:red" then
							pad_reds = pad_reds + 1
						end
						core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
						core.set_node({ x = rr.x + dx, y = rr.y + dy, z = rr.z + dz }, { name = "air" })
					end end end
					local pad_ok = pad_form_ok and pad_reds == 6
						and table.concat(ctx.chats["offline_pilot"] or {}, " "):find("Your guess was right.", 1, true) ~= nil

					-- Mirror Plaza (m): off-mirror placement -> prediction (2) -> copy -> dig removal.
					cm.teleport("offline_pilot", "mirror_plaza")
					clear_region_box(m)
					local mp_pos = { x = m.min[1] + 3, y = m.min[2], z = m.min[3] + 5 }
					place_as(pilot_obj, mp_pos, "crystalminer:red")
					local mp_held = count_in(m, "crystalminer:red") == 1
						and ctx.forms["offline_pilot"] and ctx.forms["offline_pilot"].name == "crystalminer:predict_count"
					submit_form(pilot_obj, "crystalminer:predict_count", { n_2 = "2" })
					local mp_copied = count_in(m, "crystalminer:red") == 2
					dig_as(pilot_obj, mp_pos)
					local mp_cleared = count_in(m, "crystalminer:red") == 0

					-- Fourfold Tower (4): off-axis placement -> prediction (4) -> 4 copies -> dig removal.
					cm.teleport("offline_pilot", "fourfold_tower")
					clear_region_box(ft)
					local ft_pos = { x = ft.min[1] + 3, y = ft.min[2], z = ft.min[3] + 5 }
					place_as(pilot_obj, ft_pos, "crystalminer:yellow")
					local ft_held = count_in(ft, "crystalminer:yellow") == 1
						and ctx.forms["offline_pilot"] and ctx.forms["offline_pilot"].name == "crystalminer:predict_count"
					submit_form(pilot_obj, "crystalminer:predict_count", { n_4 = "4" })
					local ft_copied = count_in(ft, "crystalminer:yellow") == 4
					dig_as(pilot_obj, ft_pos)
					local ft_cleared = count_in(ft, "crystalminer:yellow") == 0

					-- Inversion Core (-1, floating 3D world): place_in_air -> prediction (2) -> pair -> dig removal.
					cm.teleport("offline_pilot", "inversion_core")
					clear_region_box(ic)
					local ic_pos = { x = ic.min[1] + 3, y = ic.min[2] + 4, z = ic.min[3] + 5 }
					pilot_obj:set_pos({ x = ic_pos.x, y = ic_pos.y - 1.625, z = ic_pos.z - 3 })
					pilot_obj.state.look_dir = { x = 0, y = 0, z = 1 }
					cm.place_in_air(ItemStack("crystalminer:cyan"), pilot_obj)
					local ic_held = count_in(ic, "crystalminer:cyan") == 1
						and ctx.forms["offline_pilot"] and ctx.forms["offline_pilot"].name == "crystalminer:predict_count"
					submit_form(pilot_obj, "crystalminer:predict_count", { n_2 = "2" })
					local ic_copied = count_in(ic, "crystalminer:cyan") == 2
					dig_as(pilot_obj, ic_pos)
					local ic_cleared = count_in(ic, "crystalminer:cyan") == 0

					local step6_ok = pad_ok and mp_copied and mp_cleared and ft_copied and ft_cleared
						and ic_copied and ic_cleared
					local step7_ok = mp_held and ft_held and ic_held
						and #(cm.record("offline_pilot").predictions or {}) == 3

					-- Step 8: Assessment completion (pre_intro 1/5 -> post_intro 5/5).
					local ok_post = core.registered_chatcommands.posttest.func("offline_pilot", "intro")
					submit_form(pilot_obj, "crystalminer:test", { start = "Start" })
					for _, it in ipairs(intro_items) do
						submit_form(pilot_obj, "crystalminer:test", { ["opt_" .. it.answer] = "x" })
					end
					local p_rec = cm.record("offline_pilot")
					local step8_ok = ok_post == true
						and cm.A.complete(p_rec, "pre_intro", intro_items) == true
						and cm.A.score(p_rec, "pre_intro", intro_items) == 1
						and cm.A.complete(p_rec, "post_intro", intro_items) == true
						and cm.A.score(p_rec, "post_intro", intro_items) == 5

					-- Step 9: CSV export (/exportdata) with zero player-name leaks.
					local ok_exp = core.registered_chatcommands.exportdata.func("offline_f04_teacher", "offline_f04")
					local csv_texts = {}
					for _, kind in ipairs({ "tests", "predictions", "discoveries" }) do
						local pth = core.get_worldpath() .. "/crystalminer_" .. kind .. "_offline_f04.csv"
						local fh = io.open(pth, "r")
						csv_texts[kind] = fh and fh:read("*a") or ""
						if fh then fh:close() end
						os.remove(pth)
					end
					local pid = p_rec.id
					local joined_csv = csv_texts.tests .. csv_texts.predictions .. csv_texts.discoveries
					local step9_ok = ok_exp == true
						and csv_texts.tests:find(pid .. ",pre_intro,", 1, true) ~= nil
						and csv_texts.tests:find(pid .. ",post_intro,", 1, true) ~= nil
						and csv_texts.predictions:find(pid .. ",mirror_plaza,2,2,", 1, true) ~= nil
						and csv_texts.predictions:find(pid .. ",fourfold_tower,4,4,", 1, true) ~= nil
						and csv_texts.predictions:find(pid .. ",inversion_core,2,2,", 1, true) ~= nil
						and csv_texts.discoveries:find(pid .. ",copper", 1, true) ~= nil
						and not joined_csv:find("offline_pilot", 1, true)

					local all_steps_ok = step1_ok and step2_ok and step3_ok and step4_ok and step5_ok
						and step6_ok and step7_ok and step8_ok and step9_ok
					check("F04 offline workflow: all 9 introductory steps complete with zero outbound HTTP attempts",
						all_steps_ok and http_spy ~= nil and http_spy.count() == 0
						and core.settings:get_bool("crystalminer.live_exhibits", false) == false
						and cm.tutor.on == false and cm.exhibit_in_flight() == 0,
						string.format("steps=%s,%s,%s,%s,%s,%s,%s,%s,%s %s",
							tostring(step1_ok), tostring(step2_ok), tostring(step3_ok),
							tostring(step4_ok), tostring(step5_ok), tostring(step6_ok),
							tostring(step7_ok), tostring(step8_ok), tostring(step9_ok),
							format_http_log(http_spy)))

					-- Negative sanity check: confirm http_spy is live and catches attempted outbound calls.
					local saved_live = core.settings:get_bool("crystalminer.live_exhibits", false)
					local saved_mp_key = core.settings:get("crystalminer.mp_api_key")
					core.settings:set_bool("crystalminer.live_exhibits", true)
					core.settings:set("crystalminer.mp_api_key", "selftest_spy_probe")
					pcall(cm.exhibit_reload, "offline_f04_teacher", 1)
					local caught_n = http_spy and http_spy.count() or 0
					local caught_log = http_spy and http_spy.log() or {}
					core.settings:set_bool("crystalminer.live_exhibits", saved_live)
					core.settings:set("crystalminer.mp_api_key", saved_mp_key or "")
					if http_spy then http_spy.reset() end
					check("F04 HTTP spy sanity: live spy intercepts attempted outbound fetch and resets cleanly",
						caught_n > 0 and caught_log[1] ~= nil and caught_log[1].fn == "fetch"
						and tostring(caught_log[1].url):find("https://contribs-api.materialsproject.org/structures/", 1, true) == 1
						and http_spy.count() == 0,
						"caught=" .. tostring(caught_n))

					-- Clean up offline_pilot record and session state so downstream /class & summary counts stay exact.
					core.registered_chatcommands.cleardata.func("offline_f04_teacher", "offline_pilot confirm")
					for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, pilot_obj) end
					cm.current_area["offline_pilot"] = nil
				end)
			end)
			core.after = old_after
			e1.record, e1.state = saved_e1_rec, saved_e1_state
			core.settings:set("crystalminer.assessment_scope", saved_scope or "full")
			clear_region_box(m)
			clear_region_box(ft)
			clear_region_box(ic)
			if not ok_wf then error(err_wf) end
		end

		-- [P1-3] Single allowlist core.is_protected and teacher privilege gates.
		ensure_auth("allowlist_student", { interact = true, shout = true })
		ensure_auth("priv_teacher", { interact = true, shout = true, teacher = true })
		cm.progress("allowlist_student").tier = 1
		local mp_plaza = cm.D.plaza(m)
		local ex_room1 = cm.exhibit_rooms[1]
		check("[P1-3] allowlist blocks non-teacher edits in PAD_RESULT",
			core.is_protected({ x = cm.PAD_RESULT.x + 1, y = cm.PAD_RESULT.y + 1, z = cm.PAD_RESULT.z + 1 }, "allowlist_student") == true)
		check("[P1-3] allowlist blocks non-teacher edits on world arrival plazas",
			core.is_protected({ x = mp_plaza.arrive.x, y = 1, z = mp_plaza.arrive.z }, "allowlist_student") == true)
		check("[P1-3] allowlist blocks non-teacher edits on museum walls and roof (y >= 21)",
			core.is_protected({ x = cm.lobby.X0, y = 5, z = 0 }, "allowlist_student") == true
			and core.is_protected({ x = 0, y = 21, z = 0 }, "allowlist_student") == true)
		check("[P1-3] allowlist blocks non-teacher edits outside the museum (z < -50)",
			core.is_protected({ x = 0, y = 1, z = -55 }, "allowlist_student") == true)
		check("[P1-3] allowlist blocks non-teacher edits in Gallery 2 and Gallery 3 exhibit rooms",
			core.is_protected({ x = copper.x0, y = copper.y0, z = copper.z0 }, "allowlist_student") == true
			and core.is_protected({ x = ex_room1.min[1] + 2, y = 2, z = ex_room1.min[3] + 2 }, "allowlist_student") == true)
		check("[P1-3] allowlist blocks non-teacher edits in locked higher-tier worlds",
			core.is_protected({ x = kal.min[1] + 1, y = kal.min[2] + 1, z = kal.min[3] + 1 }, "allowlist_student") == true)
		check("[P1-3] allowlist permits non-teacher edits in PAD_BUILD and unlocked region interiors",
			core.is_protected({ x = cm.PAD_BUILD.x + 1, y = cm.PAD_BUILD.y + 1, z = cm.PAD_BUILD.z + 1 }, "allowlist_student") == false
			and core.is_protected({ x = m.min[1] + 2, y = m.min[2], z = m.min[3] + 5 }, "allowlist_student") == false)
		check("[P1-3] teacher privilege bypasses protection cleanly",
			core.is_protected({ x = cm.PAD_RESULT.x + 1, y = cm.PAD_RESULT.y + 1, z = cm.PAD_RESULT.z + 1 }, "priv_teacher") == false
			and core.is_protected({ x = 0, y = 21, z = 0 }, "priv_teacher") == false
			and core.is_protected({ x = 0, y = 1, z = -55 }, "priv_teacher") == false
			and core.is_protected({ x = kal.min[1] + 1, y = kal.min[2] + 1, z = kal.min[3] + 1 }, "priv_teacher") == false)

		local teacher_cmds = { "settier", "showcase", "class", "exportdata", "cleardata", "clearbillboard", "exhibit" }
		local privs_gated = true
		for _, cname in ipairs(teacher_cmds) do
			local cdef = core.registered_chatcommands[cname]
			if not (cdef and cdef.privs and cdef.privs.teacher == true
				and not core.check_player_privs("allowlist_student", cdef.privs)
				and core.check_player_privs("priv_teacher", cdef.privs)) then
				privs_gated = false
			end
		end
		check("teacher permissions: all 7 teacher commands require the teacher privilege", privs_gated)

		-- [P2-7] In-place quiz transition & [P4-23] face_display per-player camera offsets.
		with_players({
			cam_alice = make_mock_player("cam_alice", { x = 0, y = 1, z = -20 }),
			cam_bob = make_mock_player("cam_bob", { x = 0, y = 1, z = -20 }),
		}, function(ctx)
			cm.current_area["cam_alice"] = content.gate.id
			cm.current_area["cam_bob"] = content.gate.id
			cm.show_quiz("cam_alice")
			cm.show_quiz("cam_bob")
			local pa, pb = core.get_player_by_name("cam_alice").state.pos, core.get_player_by_name("cam_bob").state.pos
			check("[P4-23] face_display offsets concurrent Tier-0 students horizontally",
				pa.z == pb.z and pa.x ~= pb.x and math.abs(pa.x - pb.x) <= 4, pa.x .. " vs " .. pb.x)

			ctx.closes = 0
			local gate_qs = L.questions(content.gate, 0)
			local inplace_ok = true
			local alice_obj = core.get_player_by_name("cam_alice")
			for qi = 1, #gate_qs - 1 do
				submit_form(alice_obj, "crystalminer:quiz", { ["opt_" .. gate_qs[qi].answer] = "x" })
				if ctx.closes ~= 0 or not cm.pending_question["cam_alice"]
					or cm.pending_question["cam_alice"].id ~= gate_qs[qi + 1].id then
					inplace_ok = false
				end
			end
			check("[P2-7] answering multi-question quiz replaces formspec in-place with zero close_formspec calls",
				inplace_ok and ctx.closes == 0, "closes=" .. tostring(ctx.closes))
			submit_form(alice_obj, "crystalminer:quiz", { ["opt_" .. gate_qs[#gate_qs].answer] = "x" })
			check("[P2-7] answering the final quiz question closes the formspec and unlocks tier 1",
				ctx.closes == 1 and cm.pending_question["cam_alice"] == nil and cm.progress("cam_alice").tier == 1)
			cm.pending_question["cam_bob"] = nil
			cm.current_area["cam_alice"], cm.current_area["cam_bob"] = nil, nil
		end)

		-- [P3-1] /symmetry -2 -> m (NOT 2), alias normalization, invalid symbol rejection, and offline hint.
		local lab_pos = { x = lab.region.min[1] + 2, y = lab.region.min[2] + 1, z = lab.region.min[3] + 2 }
		with_players({ sym_p = make_mock_player("sym_p", lab_pos) }, function(ctx)
			cm.progress("sym_p").tier = 4
			local sym_cmd = core.registered_chatcommands.symmetry.func
			sym_cmd("sym_p", "-2")
			local has_mirror = false
			for _, op in ipairs(lab.region.group.ops) do if S.det(op) < 0 then has_mirror = true end end
			check("[P3-1] /symmetry -2 resolves to mirror group m (det < 0), not 2-fold rotation",
				lab.symbol == "m" and #lab.region.group.ops == 2 and has_mirror, tostring(lab.symbol))
			local rejected = true
			for _, bad in ipairs({ "-32", "-422", "-622" }) do
				sym_cmd("sym_p", bad)
				if lab.symbol ~= "m" then rejected = false end
			end
			check("[P3-1] /symmetry rejects invalid Hermann-Mauguin symbols (-32, -422, -622)", rejected, tostring(lab.symbol))
			sym_cmd("sym_p", "4/m -3 2/m")
			check("[P3-1] /symmetry accepts full ITVolA Hermann-Mauguin alias '4/m -3 2/m' -> m-3m",
				lab.symbol == "m-3m" and #lab.region.group.ops == 48, tostring(lab.symbol))
			ctx.chats["sym_p"] = {}
			sym_cmd("sym_p", "a fourfold windmill")
			local offline_msg = table.concat(ctx.chats["sym_p"] or {}, " ")
			check("offline-by-default: natural-language /symmetry gives a local Hermann-Mauguin hint when tutor is off",
				offline_msg:find("AI tutor is off", 1, true) ~= nil and offline_msg:find("Hermann-Mauguin", 1, true) ~= nil)
			sym_cmd("sym_p", "1")
		end)

		-- [P3-5] Try-it Pad -4-only achiral verdict & [P3-7] /whatsymmetry periodic/flat-tile clarification.
		with_players({
			pad_p35 = make_mock_player("pad_p35", { x = cm.PAD_BUILD.x, y = 1, z = cm.LEVER_Z + 1 }),
			ws_p37 = make_mock_player("ws_p37", { x = t.min[1] + 2, y = t.min[2], z = t.min[3] + 2 }),
		}, function(ctx)
			for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
				core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
			end end end
			-- 8-block shape with exact -4 symmetry (achiral with neither mirror plane nor inversion centre).
			local function add_bar4_orbit(ox, oy, oz)
				for _ = 1, 4 do
					core.set_node({ x = b.x + 2 + ox, y = b.y + 2 + oy, z = b.z + 2 + oz }, { name = "crystalminer:cyan" })
					ox, oy, oz = oy, -ox, -oz
				end
			end
			add_bar4_orbit(1, 2, 1)
			add_bar4_orbit(1, 1, 2)
			local m_def = core.registered_nodes["crystalminer:lever_M"]
			local pad_obj = core.get_player_by_name("pad_p35")
			m_def.on_punch({ x = 0, y = 0, z = 0 }, { name = "crystalminer:lever_M" }, pad_obj)
			submit_form(pad_obj, "crystalminer:predict", { yes = "x" })
			local verdict = table.concat(ctx.chats["pad_p35"] or {}, " ")
			check("[P3-5] Try-it Pad matches -4-only achiral shape and mentions improper symmetry / rotoinversion -4",
				verdict:find("Your guess was right.", 1, true) ~= nil
				and verdict:find("improper symmetry", 1, true) ~= nil
				and verdict:find("rotoinversion", 1, true) ~= nil
				and verdict:find("-4", 1, true) ~= nil, verdict)

			local ws_cmd = core.registered_chatcommands.whatsymmetry.func
			place({ x = t.min[1] + 1, y = t.min[2] + 1, z = t.min[3] + 2 }, "crystalminer:blue")
			ctx.chats["ws_p37"] = {}
			ws_cmd("ws_p37", "")
			local ws_3d = table.concat(ctx.chats["ws_p37"] or {}, " ")
			check("[P3-7] /whatsymmetry in 3D periodic world clarifies finite-cluster 3D point group",
				ws_3d:find("3D point group of the finite block cluster", 1, true) ~= nil
				and ws_3d:find("ignoring periodic lattice translations", 1, true) ~= nil
				and ws_3d:find("1-block-flat", 1, true) == nil, ws_3d)

			place({ x = w.min[1] + 1, y = w.min[2], z = w.min[3] + 2 }, "crystalminer:purple")
			core.get_player_by_name("ws_p37"):set_pos({ x = w.min[1] + 2, y = 1, z = w.min[3] + 2 })
			ctx.chats["ws_p37"] = {}
			ws_cmd("ws_p37", "")
			local ws_2d = table.concat(ctx.chats["ws_p37"] or {}, " ")
			check("[P3-7] /whatsymmetry in 1-block-flat plane-group world adds flat-layer symmetry note",
				ws_2d:find("3D point group of the finite block cluster", 1, true) ~= nil
				and ws_2d:find("1-block-flat tile layer as horizontally symmetric", 1, true) ~= nil, ws_2d)
		end)

		-- [P4-2] /byhand cross-region dig isolation + multi-player dig safety & [P4-13] /step relocation & cleanup.
		with_players({
			bh_a = make_mock_player("bh_a", { x = ft.min[1] + 2, y = ft.min[2], z = ft.min[3] + 2 }),
			bh_b = make_mock_player("bh_b", { x = ft.min[1] + 4, y = ft.min[2], z = ft.min[3] + 2 }),
			step_p = make_mock_player("step_p", { x = m.min[1] + 2, y = m.min[2], z = m.min[3] + 7 }),
			trapped_p = make_mock_player("trapped_p", { x = m.min[1] + 22, y = m.min[2], z = m.min[3] + 7 }),
		}, function()
			clear_region_box(ft)
			clear_region_box(m)
			for _, who in ipairs({ "bh_a", "bh_b", "step_p" }) do
				cm.progress(who).tier = 4
				core.registered_chatcommands.predict.func(who, "off")
			end
			local bh_a_obj = core.get_player_by_name("bh_a")
			local bh_b_obj = core.get_player_by_name("bh_b")
			core.registered_chatcommands.byhand.func("bh_a", "")
			local ft_seed = { x = ft.min[1] + 2, y = ft.min[2], z = ft.min[3] + 5 }
			place_as(bh_a_obj, ft_seed, "crystalminer:yellow")
			check("[P4-2] /byhand places seed without automatic copies",
				cm.byhand["bh_a"] and cm.byhand["bh_a"].total == 3 and count_in(ft, "crystalminer:yellow") == 1)

			local mp_seed = { x = m.min[1] + 3, y = m.min[2], z = m.min[3] + 6 }
			place(mp_seed, "crystalminer:red")
			dig_as(bh_a_obj, mp_seed)
			check("[P4-2] /byhand player digging in another region still erases symmetric copies there",
				count_in(m, "crystalminer:red") == 0 and cm.byhand["bh_a"] ~= nil and cm.byhand["bh_a"].seed ~= nil)

			local first_copy
			for _, exp in pairs(cm.byhand["bh_a"].expected) do
				first_copy = exp.pos
				break
			end
			place_as(bh_a_obj, first_copy, "crystalminer:yellow")
			local found_after_place = cm.byhand["bh_a"] and cm.byhand["bh_a"].found
			dig_as(bh_b_obj, first_copy)
			check("[P4-2] another player digging a /byhand orbit cleanly updates/ends the affected session",
				found_after_place == 1 and cm.byhand["bh_a"] == nil and count_in(ft, "crystalminer:yellow") == 0)

			local step_obj = core.get_player_by_name("step_p")
			local trapped_obj = core.get_player_by_name("trapped_p")
			core.registered_chatcommands.step.func("step_p", "on")
			local step_seed = { x = m.min[1] + 2, y = m.min[2], z = m.min[3] + 7 }
			local step_copy = { x = m.min[1] + 22, y = m.min[2], z = m.min[3] + 7 }
			place_as(step_obj, step_seed, "crystalminer:cyan")
			local before_flush = core.get_node(step_copy).name
			for _, f in ipairs(cm.on_area) do f("step_p", "", nil) end
			check("[P4-13] leaving region flushes pending /step copies and relocates trapped players upward",
				before_flush == "air" and core.get_node(step_copy).name == "crystalminer:cyan"
				and trapped_obj.state.pos.y > m.min[2],
				before_flush .. " -> " .. core.get_node(step_copy).name .. " y=" .. tostring(trapped_obj.state.pos.y))
			core.registered_chatcommands.step.func("step_p", "off")
			clear_region_box(ft)
			clear_region_box(m)
		end)

		-- [P4-4] /settier typo guard, lowering soft-lock prevention, and on_levelled hook.
		do
			local settier_fn = core.registered_chatcommands.settier.func
			local ok_typo = settier_fn("priv_teacher", "2 nonexistent_ghost_typo")
			local ghost_listed = false
			for _, row in ipairs(cm.class_rows()) do
				if row.name == "nonexistent_ghost_typo" then ghost_listed = true end
			end
			check("[P4-4] /settier rejects nonexistent player typos without creating phantom /class rows",
				ok_typo == false and not ghost_listed)

			ensure_auth("tier_learner", { interact = true, shout = true })
			for _, q in ipairs(L.questions_for_tier(content, 0)) do cm.answer("tier_learner", q.id, q.answer) end
			for _, q in ipairs(L.questions_for_tier(content, 1)) do cm.answer("tier_learner", q.id, q.answer) end
			local reached_t2 = cm.progress("tier_learner").tier == 2
			local ok_low = settier_fn("priv_teacher", "1 tier_learner")
			local p_low = cm.progress("tier_learner")
			local t1_qs = L.questions_for_tier(content, 1)
			local t0_kept = p_low.answered[L.questions_for_tier(content, 0)[1].id] == true
			local rem_after_low = L.remaining(content, p_low)
			for _, q in ipairs(t1_qs) do cm.answer("tier_learner", q.id, q.answer) end
			check("[P4-4] /settier lowering clears answered IDs >= new tier so student can progress again (no soft-lock)",
				reached_t2 and ok_low == true and t0_kept and rem_after_low == #t1_qs
				and cm.progress("tier_learner").tier == 2, tostring(rem_after_low) .. "/" .. tostring(#t1_qs))

			local levelled_who = nil
			local spy = function(who) levelled_who = who end
			table.insert(cm.on_levelled, spy)
			local ok_high = settier_fn("priv_teacher", "3 tier_learner")
			for i = #cm.on_levelled, 1, -1 do
				if cm.on_levelled[i] == spy then table.remove(cm.on_levelled, i) end
			end
			check("[P4-4] /settier raising tier fires cm.on_levelled",
				ok_high == true and levelled_who == "tier_learner" and cm.progress("tier_learner").tier == 3)
		end

		-- [P4-8] Classroom concurrency: Try-it Pad snapshot, Free Lab proximity, and /challenge ownership.
		with_players({
			snap_s1 = make_mock_player("snap_s1", { x = b.x, y = 1, z = cm.LEVER_Z + 1 }),
			far_s = make_mock_player("far_s", { x = 0, y = 1, z = 0 }),
			priv_teacher = make_mock_player("priv_teacher", { x = 0, y = 1, z = 0 }),
			ch_owner = make_mock_player("ch_owner", lab_pos),
			ch_bystander = make_mock_player("ch_bystander", lab_pos),
		}, function(ctx)
			-- 1. Try-it Pad build snapshot isolation.
			for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
				core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
			end end end
			for _, o in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 2, 0, 1 }, { 0, 1, 0 }, { 0, 2, 0 } }) do
				core.set_node({ x = b.x + 1 + o[1], y = b.y + o[2], z = b.z + 1 + o[3] }, { name = "crystalminer:red" })
			end
			local s1_obj = core.get_player_by_name("snap_s1")
			core.registered_nodes["crystalminer:lever_M"].on_punch({ x = 0, y = 0, z = 0 }, { name = "crystalminer:lever_M" }, s1_obj)
			-- Concurrent classmate wipes PAD_BUILD and places 1 symmetric center block before s1 answers.
			for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
				core.set_node({ x = b.x + dx, y = b.y + dy, z = b.z + dz }, { name = "air" })
			end end end
			core.set_node({ x = b.x + 2, y = b.y + 2, z = b.z + 2 }, { name = "crystalminer:blue" })
			submit_form(s1_obj, "crystalminer:predict", { no = "x" })
			local snap_msg = table.concat(ctx.chats["snap_s1"] or {}, " ")
			local snap_reds = 0
			for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
				if core.get_node({ x = rr.x + dx, y = rr.y + dy, z = rr.z + dz }).name == "crystalminer:red" then
					snap_reds = snap_reds + 1
				end
			end end end
			check("[P4-8] Try-it Pad snapshots build on lever click so classmate edits cannot skew prediction",
				snap_msg:find("Your guess was right.", 1, true) ~= nil and snap_reds == 6, tostring(snap_reds))

			-- 2. Free Lab proximity check for non-teachers vs teacher exemption.
			cm.progress("far_s").tier = 4
			cm.progress("priv_teacher").tier = 4
			local sym_fn = core.registered_chatcommands.symmetry.func
			local clr_fn = core.registered_chatcommands.clearlab.func
			local far_sym_ok = sym_fn("far_s", "4mm")
			local far_clr_ok = clr_fn("far_s", "")
			local t_sym_ok = sym_fn("priv_teacher", "2/m")
			local t_clr_ok = clr_fn("priv_teacher", "")
			core.get_player_by_name("far_s"):set_pos(lab_pos)
			local near_sym_ok = sym_fn("far_s", "2/m")
			local near_clr_ok = clr_fn("far_s", "")
			check("[P4-8] Free Lab /symmetry and /clearlab require proximity for students while teachers can run remotely",
				far_sym_ok == false and far_clr_ok == false and t_sym_ok == true and t_clr_ok == true
				and near_sym_ok == true and near_clr_ok == true)

			-- 3. /challenge block-placer ownership.
			for _, who in ipairs({ "ch_owner", "ch_bystander" }) do
				cm.progress(who).tier = 4
				cm.progress(who).challenge = 1
				core.registered_chatcommands.predict.func(who, "off")
			end
			sym_fn("ch_owner", "2/m")
			clr_fn("ch_owner", "")
			local owner_obj = core.get_player_by_name("ch_owner")
			place_as(owner_obj, { x = lab.region.min[1] + 1, y = lab.region.min[2] + 2, z = lab.region.min[3] + 3 }, "crystalminer:orange")
			place_as(owner_obj, { x = lab.region.min[1] + 2, y = lab.region.min[2] + 4, z = lab.region.min[3] + 3 }, "crystalminer:orange")
			ctx.chats["ch_bystander"] = {}
			core.registered_chatcommands.whatsymmetry.func("ch_bystander", "")
			local by_msg = table.concat(ctx.chats["ch_bystander"] or {}, " ")
			ctx.chats["ch_owner"] = {}
			core.registered_chatcommands.whatsymmetry.func("ch_owner", "")
			local own_msg = table.concat(ctx.chats["ch_owner"] or {}, " ")
			check("[P4-8] /challenge grants credit only to the builder, preventing bystander credit theft",
				by_msg:find("Another player placed the blocks here", 1, true) ~= nil
				and cm.progress("ch_bystander").challenge == 1
				and own_msg:find("Challenge complete", 1, true) ~= nil
				and cm.progress("ch_owner").challenge == 2, by_msg .. " | " .. own_msg)
			clr_fn("ch_owner", "")
			sym_fn("ch_owner", "1")
		end)

		-- [P4-9] & ASTRA 5A/5B/5C: Assessment validation, pretest setting, intro/full scopes, /exportdata, /cleardata.
		with_players({
			pred_s = make_mock_player("pred_s", { x = m.min[1] + 4, y = m.min[2], z = m.min[3] + 8 }),
			intro_learner = make_mock_player("intro_learner", { x = 0, y = 1, z = -20 }),
		}, function(ctx)
			local items = content.assessment.items
			local b_rec = cm.record("bounds_s")
			check("[P4-9] A.answer rejects negative, out-of-range, and fractional choice indices",
				cm.A.answer(b_rec, "pre", items, items[1].id, -1, 1) == false
				and cm.A.answer(b_rec, "pre", items, items[1].id, #items[1].options, 1) == false
				and cm.A.answer(b_rec, "pre", items, items[1].id, 0.5, 1) == false)

			-- Prediction-before-observation gameplay + spoof rejection.
			clear_region_box(m)
			cm.progress("pred_s").tier = 1
			local pred_obj = core.get_player_by_name("pred_s")
			local pred_seed = { x = m.min[1] + 4, y = m.min[2], z = m.min[3] + 8 }
			local pred_mirror = { x = m.min[1] + 20, y = m.min[2], z = m.min[3] + 8 }
			place_as(pred_obj, pred_seed, "crystalminer:red")
			local held_back = core.get_node(pred_mirror).name == "air"
				and ctx.forms["pred_s"] and ctx.forms["pred_s"].name == "crystalminer:predict_count"
			submit_form(pred_obj, "crystalminer:predict_count", { n_9999 = "9999" })
			local spoof_blocked = core.get_node(pred_mirror).name == "air" and #(cm.record("pred_s").predictions) == 0
			submit_form(pred_obj, "crystalminer:predict_count", { n_2 = "2" })
			local pred_rec = cm.record("pred_s").predictions[1]
			check("[P4-9] predict_count holds copies until answered, rejects spoofed options, and records valid guess",
				held_back and spoof_blocked and core.get_node(pred_mirror).name == "crystalminer:red"
				and pred_rec and pred_rec.guess == 2 and pred_rec.actual == 2)
			clear_region_box(m)

			-- ASTRA 5A: crystalminer.pretest = false suppresses both pre-test and automatic post-test;
			-- missing baseline pre-test also suppresses automatic post-test.
			local saved_pre_setting = core.settings:get_bool("crystalminer.pretest", true)
			local top_rec = cm.record("astra5a_top")
			for _, it in ipairs(items) do cm.A.answer(top_rec, "pre", items, it.id, it.answer, 1) end
			core.settings:set_bool("crystalminer.pretest", false)
			local due_when_off = cm.pretest_due("astra5a_new")
			local post_when_off = cm.learning.should_offer_posttest(
				top_rec, items, L.max_tier(content), L.max_tier(content), false,
				core.settings:get_bool("crystalminer.pretest", true), "full")
			core.settings:set_bool("crystalminer.pretest", saved_pre_setting)
			local post_without_pre = cm.learning.should_offer_posttest(
				cm.record("astra5a_nopre"), items, L.max_tier(content), L.max_tier(content), false, true, "full")
			check("ASTRA 5A: crystalminer.pretest=false and missing baseline pre-test suppress automatic post-test",
				due_when_off == false and post_when_off == false and post_without_pre == false)

			-- ASTRA 5B: 5-item intro assessment workflow (/pretest intro -> Gate -> /posttest intro at tier 1).
			local intro_obj = core.get_player_by_name("intro_learner")
			local pre_cmd = core.registered_chatcommands.pretest.func
			local post_cmd = core.registered_chatcommands.posttest.func
			local intro_items = cm.A.items_for(items, "intro")
			local ok_pre_intro = pre_cmd("intro_learner", "intro")
			submit_form(intro_obj, "crystalminer:test", { start = "Start" })
			for idx, it in ipairs(intro_items) do
				local ch = idx == 1 and it.answer or (#it.options - 1) -- 1/5 on pre_intro
				submit_form(intro_obj, "crystalminer:test", { ["opt_" .. ch] = "x" })
			end
			local blocked_post_t0 = post_cmd("intro_learner", "intro") == false
			for _, q in ipairs(L.questions(content.gate, 0)) do cm.answer("intro_learner", q.id, q.answer) end
			local blocked_pre_t1 = pre_cmd("intro_learner", "full") == false
			local blocked_full_post_t1 = post_cmd("intro_learner", "full") == false
			local ok_post_intro = post_cmd("intro_learner", "intro")
			submit_form(intro_obj, "crystalminer:test", { start = "Start" })
			for _, it in ipairs(intro_items) do
				submit_form(intro_obj, "crystalminer:test", { ["opt_" .. it.answer] = "x" }) -- 5/5 on post_intro
			end
			local s_intro = cm.A.summary(cm.all_records(), items, "intro")
			check("ASTRA 5B: 5-item intro pre/post workflow completes at tier 1 with Hake <g> = 1.0 and guards full scope",
				#intro_items == 5 and ok_pre_intro == true and blocked_post_t0 and blocked_pre_t1
				and blocked_full_post_t1 and ok_post_intro == true
				and s_intro.items == 5 and s_intro.n_paired == 1 and s_intro.hake_gain == 1)

			-- ASTRA 5C, [P2-5], [P4-22]: /exportdata [tag], unwritable dir handling, CSV safety, and /cleardata.
			local exp_cmd = core.registered_chatcommands.exportdata.func
			local bad_tag_ok = exp_cmd("priv_teacher", "../escape")
			local unwritable_res, unwritable_err = cm.export(core.get_worldpath() .. "/nonexistent_subdir_xyz", "t1")
			local ok_tag = exp_cmd("priv_teacher", "pilot_a")
			local tf = io.open(core.get_worldpath() .. "/crystalminer_tests_pilot_a.csv")
			local tcsv = tf and tf:read("*a") or ""
			if tf then tf:close() end
			local pf = io.open(core.get_worldpath() .. "/crystalminer_predictions_pilot_a.csv")
			local pcsv = pf and pf:read("*a") or ""
			if pf then pf:close() end
			local df = io.open(core.get_worldpath() .. "/crystalminer_discoveries_pilot_a.csv")
			local dcsv = df and df:read("*a") or ""
			if df then df:close() end
			local all_csv = tcsv .. pcsv .. dcsv
			local no_names = not all_csv:find("intro_learner", 1, true)
				and not all_csv:find("pred_s", 1, true) and not all_csv:find("student", 1, true)
			check("ASTRA 5C & [P2-5]: /exportdata [tag] validates tags, handles unwritable dirs safely, and writes name-free CSVs",
				bad_tag_ok == false and unwritable_res == nil and tostring(unwritable_err):find("Could not write", 1, true) ~= nil
				and ok_tag == true and no_names
				and tcsv:find("participant,phase,item,tag,choice,correct,time,scope\n", 1, true) ~= nil
				and tcsv:find(",pre_intro,", 1, true) ~= nil and tcsv:find(",intro\n", 1, true) ~= nil
				and tcsv:find(",pre,", 1, true) ~= nil and tcsv:find(",full\n", 1, true) ~= nil
				and cm.A.csv_field("=1+1") == "'=1+1" and cm.A.csv_field("@cmd") == "'@cmd")

			local clr_data_cmd = core.registered_chatcommands.cleardata.func
			local no_confirm_ok = clr_data_cmd("priv_teacher", "intro_learner")
			local confirm_ok = clr_data_cmd("priv_teacher", "intro_learner confirm")
			check("ASTRA 5C: /cleardata requires confirm and deletes only the targeted pseudonymous record",
				no_confirm_ok == false and confirm_ok == true
				and storage:get_string("assess:intro_learner") == ""
				and storage:get_string("assess:pred_s") ~= "")

			-- F05: Automatic post-test scheduling defers while a window/assessment is open and presents once when free.
			do
				local saved_f05_scope = core.settings:get("crystalminer.assessment_scope")
				core.settings:set("crystalminer.assessment_scope", "intro")
				local old_after_f05 = core.after
				local f05_timers = {}
				core.after = function(_, fn, ...)
					local args, nargs = { ... }, select("#", ...)
					f05_timers[#f05_timers + 1] = function() fn(unpack(args, 1, nargs)) end
				end
				local function run_f05_timers()
					local batch = f05_timers
					f05_timers = {}
					for _, job in ipairs(batch) do job() end
				end
				local f05_p1 = make_mock_player("f05_learner", { x = 0, y = 1, z = -20 })
				local f05_p2 = make_mock_player("f05_testing_learner", { x = 0, y = 1, z = -20 })
				local ok_f05, err_f05 = pcall(function()
					with_players({ f05_learner = f05_p1, f05_testing_learner = f05_p2 }, function(ctx2)
						for _, it in ipairs(intro_items) do
							cm.A.answer(cm.record("f05_learner"), "pre_intro", intro_items, it.id, it.answer, 1)
						end
						cm.note_window("f05_learner", "crystalminer:guide", "formspec_version[4]size[1,1]")
						for _, q in ipairs(L.questions_for_tier(content, 0)) do cm.answer("f05_learner", q.id, q.answer) end
						f05_timers = {}
						for _, q in ipairs(L.questions_for_tier(content, 1)) do cm.answer("f05_learner", q.id, q.answer) end
						ctx2.shows = 0
						ctx2.forms["f05_learner"] = nil
						run_f05_timers() -- 4s post-test callback fires while crystalminer:guide is open
						local deferred_while_busy = ctx2.shows == 0 and ctx2.forms["f05_learner"] == nil
							and #f05_timers >= 1
						local pending_before_dup = #f05_timers
						for _, fn in ipairs(cm.on_levelled) do fn("f05_learner") end
						local no_dup_schedule = #f05_timers == pending_before_dup
						cm.note_window_closed("f05_learner", "crystalminer:guide")
						run_f05_timers() -- 2s retry callback fires now that window is closed
						local shown_once = ctx2.shows == 1 and ctx2.forms["f05_learner"] ~= nil
							and ctx2.forms["f05_learner"].name == "crystalminer:test"
						submit_form(f05_p1, "crystalminer:test", { later = "x" })
						ctx2.shows = 0
						for _, fn in ipairs(cm.on_levelled) do fn("f05_learner") end
						run_f05_timers()
						local never_shown_twice = ctx2.shows == 0

						-- Also verify active testing[name] deferral when F05 learning.lua update is merged.
						local testing_defer_ok = true
						if cm.A.intro_baseline_phase ~= nil or cm.learning.format_dashboard_cells ~= nil then
							for _, it in ipairs(intro_items) do
								cm.A.answer(cm.record("f05_testing_learner"), "pre_intro", intro_items, it.id, it.answer, 1)
							end
							for _, q in ipairs(L.questions_for_tier(content, 0)) do cm.answer("f05_testing_learner", q.id, q.answer) end
							f05_timers = {}
							for _, q in ipairs(L.questions_for_tier(content, 1)) do cm.answer("f05_testing_learner", q.id, q.answer) end
							cm.offer_test("f05_testing_learner", "pre", "full")
							cm.note_window_closed("f05_testing_learner", "crystalminer:test")
							ctx2.shows = 0
							ctx2.forms["f05_testing_learner"] = nil
							run_f05_timers() -- fires while testing["f05_testing_learner"] is active
							local held_by_testing = ctx2.shows == 0 and #f05_timers >= 1
							submit_form(f05_p2, "crystalminer:test", { later = "x" })
							ctx2.shows = 0
							run_f05_timers()
							local shown_after_testing = ctx2.shows == 1
								and ctx2.forms["f05_testing_learner"] ~= nil
								and ctx2.forms["f05_testing_learner"].name == "crystalminer:test"
							submit_form(f05_p2, "crystalminer:test", { later = "x" })
							testing_defer_ok = held_by_testing and shown_after_testing
						end

						check("F05 lifecycle: automatic post-test defers while busy and presents exactly once when free",
							deferred_while_busy and no_dup_schedule and shown_once
							and never_shown_twice and testing_defer_ok,
							string.format("defer=%s dup=%s once=%s no2=%s test=%s",
								tostring(deferred_while_busy), tostring(no_dup_schedule),
								tostring(shown_once), tostring(never_shown_twice), tostring(testing_defer_ok)))

						clr_data_cmd("priv_teacher", "f05_learner confirm")
						clr_data_cmd("priv_teacher", "f05_testing_learner confirm")
						for _, cb in ipairs(core.registered_on_leaveplayers) do
							pcall(cb, f05_p1)
							pcall(cb, f05_p2)
						end
					end)
				end)
				core.after = old_after_f05
				core.settings:set("crystalminer.assessment_scope", saved_f05_scope or "full")
				if not ok_f05 then error(err_f05) end
			end
		end)

		-- [P4-10] NPC immortality (all 27 NPCs) + on_punch & [P4-19] core.item_drop preserves stack.
		with_players({ npc_puncher = make_mock_player("npc_puncher", { x = -6, y = 1, z = -44 }) }, function(ctx)
			local managed = {
				["crystalminer:guide_npc"] = true,
				["crystalminer:museum_visitor"] = true,
				["crystalminer:support_npc"] = true,
				["crystalminer:ai_persona_npc"] = true,
				["crystalminer:character_npc"] = true,
			}
			local all_immortal, immortal_count, sample_visitor = true, 0, nil
			for _, ent in pairs(core.luaentities) do
				if managed[ent.name] and ent.object:get_pos() then
					immortal_count = immortal_count + 1
					local ag = ent.object:get_armor_groups() or {}
					if ag.immortal ~= 1 then all_immortal = false end
					if ent.name == "crystalminer:museum_visitor" and not sample_visitor then sample_visitor = ent end
				end
			end
			local puncher_obj = core.get_player_by_name("npc_puncher")
			local punched_res = sample_visitor and sample_visitor:on_punch(puncher_obj)
			local v_chat = table.concat(ctx.chats["npc_puncher"] or {}, " ")
			check("[P4-10] all 37 NPCs have immortal=1 armor and visitor on_punch speaks without removing the NPC",
				all_immortal and immortal_count == 37 and sample_visitor ~= nil and punched_res == true
				and sample_visitor.object:get_pos() ~= nil and v_chat:find("[Visitor]:", 1, true) ~= nil,
				"immortal=" .. tostring(immortal_count) .. " " .. v_chat)

			local drop_pos = { x = 0, y = 1, z = -40 }
			local kept = core.item_drop(ItemStack("crystalminer:red 99"), puncher_obj, drop_pos)
			local dropped_items = 0
			for _, obj in ipairs(core.get_objects_inside_radius(drop_pos, 2)) do
				local ent = obj:get_luaentity()
				if ent and ent.name == "__builtin:item" then dropped_items = dropped_items + 1 end
			end
			check("[P4-19] core.item_drop returns player itemstack unchanged with zero dropped floor items",
				kept:get_name() == "crystalminer:red" and kept:get_count() == 99 and dropped_items == 0,
				kept:to_string() .. " dropped=" .. tostring(dropped_items))
		end)

		-- Campus /goto waypoints, /support concierge, and /books reader (with non-interference guards & zero HTTP).
		with_players({ campus_guest = make_mock_player("campus_guest", { x = 0, y = 1, z = -44 }) }, function(ctx)
			local guest = core.get_player_by_name("campus_guest")
			local goto_cmd = core.registered_chatcommands["goto"]
			local wp_ids = { "park", "cafe", "library", "observatory", "amphitheatre", "promenade", "help_desk" }
			local wp_failures = {}
			for _, wp_id in ipairs(wp_ids) do
				local wp = cm.campus_waypoints and cm.campus_waypoints[wp_id]
				local ok_go = goto_cmd and goto_cmd.func("campus_guest", wp_id)
				local p = guest:get_pos()
				if not (ok_go and wp and p.x == wp.pos.x and p.y == cm.GROUND_Y + wp.pos.y and p.z == wp.pos.z) then
					wp_failures[#wp_failures + 1] = wp_id
				end
			end
			check("campus /goto: all 7 campus waypoints teleport accurately", #wp_failures == 0, table.concat(wp_failures, ", "))

			-- /support: opens 4-tab window, switches tabs, replies offline with zero HTTP, and respects protected dialogs.
			local sup_cmd = core.registered_chatcommands.support
			local sup_ok = sup_cmd and sup_cmd.func("campus_guest", "")
			local sup_open = ctx.forms["campus_guest"] and ctx.forms["campus_guest"].name == "crystalminer:support"
			submit_form(guest, "crystalminer:support", { tab_4 = "x" })
			submit_form(guest, "crystalminer:support", { sup_send = "x", sup_msg = "How do I connect AI?" })
			local sup_fs = ctx.forms["campus_guest"] and ctx.forms["campus_guest"].fs or ""
			local sup_replied = sup_fs:find("ai_bridge.py", 1, true) ~= nil
			submit_form(guest, "crystalminer:support", { quit = "true" })
			cm.note_window_closed("campus_guest", "crystalminer:support")

			-- /books: catalog, book reader, lectern click, and non-interference guard on all 5 protected dialogs.
			local books_cmd = core.registered_chatcommands.books
			local books_ok = books_cmd and books_cmd.func("campus_guest", "")
			local books_cat = ctx.forms["campus_guest"] and ctx.forms["campus_guest"].name == "crystalminer:book"
				and ctx.forms["campus_guest"].fs:find("Library of crystalminer", 1, true) ~= nil
			local lec_pos = { x = -5, y = cm.GROUND_Y + 1, z = -34 }
			core.registered_nodes["crystalminer:lectern"].on_rightclick(lec_pos, { name = "crystalminer:lectern" }, guest)
			local lec_opened = ctx.forms["campus_guest"] and ctx.forms["campus_guest"].name == "crystalminer:book"
				and ctx.forms["campus_guest"].fs:find("Field Primer", 1, true) ~= nil
			submit_form(guest, "crystalminer:book", { quit = "true" })
			cm.note_window_closed("campus_guest", "crystalminer:book")

			local guard_ok = true
			for _, protected_form in ipairs({
				"crystalminer:quiz", "crystalminer:test", "crystalminer:predict",
				"crystalminer:predict_count", "crystalminer:clue",
			}) do
				cm.note_window("campus_guest", protected_form, "x")
				ctx.forms["campus_guest"] = { name = protected_form, fs = "x" }
				local b_ok = cm.open_book("campus_guest", "museum_primer")
				cm.open_support("campus_guest", 1)
				if b_ok ~= false or ctx.forms["campus_guest"].name ~= protected_form then
					guard_ok = false
				end
				cm.note_window_closed("campus_guest", protected_form)
			end
			check("/support and /books: interactive UI, lectern click, non-interference guard, and zero HTTP",
				sup_ok and sup_open and sup_replied and books_ok and books_cat and lec_opened
				and guard_ok and (not http_spy or http_spy.count() == 0),
				string.format("sup=%s/%s/%s books=%s/%s/%s guard=%s http=%d",
					tostring(sup_ok), tostring(sup_open), tostring(sup_replied),
					tostring(books_ok), tostring(books_cat), tostring(lec_opened),
					tostring(guard_ok), http_spy and http_spy.count() or 0))
		end)

		-- Adaptive Day/Night signage: /signtheme & SG.set_theme_override("day"|"night"|"auto") + timeofday.
		do
			local text_sign
			for _, ent in pairs(core.luaentities) do
				if ent.name == "crystalminer:sign" and ent.object and ent.object:get_pos()
					and type(ent.data) == "table" and not ent.data.picture then
					text_sign = ent
					break
				end
			end
			local saved_tod = core.get_timeofday and core.get_timeofday() or 0.5
			local ok_day, _, active_day = cm.SG.set_theme_override("day")
			local p_day = text_sign and text_sign.object:get_properties() or {}
			local tex_day = (p_day.textures and p_day.textures[1]) or ""
			local day_ok = ok_day and active_day == "day" and p_day.glow == 5
				and tex_day:sub(1, 9) == "[combine:" and tex_day:find("crystalminer_nsign_", 1, true) == nil

			local ok_night, _, active_night = cm.SG.set_theme_override("night")
			local p_night = text_sign and text_sign.object:get_properties() or {}
			local tex_night = (p_night.textures and p_night.textures[1]) or ""
			local night_ok = ok_night and active_night == "night" and p_night.glow == 9
				and tex_night:find("crystalminer_nsign_", 1, true) ~= nil
				and tex_night:find("^[colorize:#F5F0E4:255", 1, true) ~= nil

			core.set_timeofday(0.5)
			local ok_auto_day = cm.SG.set_theme_override("auto")
			local auto_day_theme = cm.SG.current_theme()
			local auto_day_glow = text_sign and (text_sign.object:get_properties() or {}).glow
			core.set_timeofday(0.0)
			local _, auto_night_theme = cm.SG.refresh_all_signs(false)
			local auto_night_glow = text_sign and (text_sign.object:get_properties() or {}).glow
			core.set_timeofday(saved_tod)
			cm.SG.set_theme_override("auto")
			local signtheme_cmd = core.registered_chatcommands.signtheme
			local st_stud_ok, st_stud_msg = signtheme_cmd.func("student_nopriv", "night")
			local st_multi_ok, st_multi_msg = signtheme_cmd.func("priv_teacher", "day extra")

			check("adaptive day/night signage: day glow=5 [combine:, night glow=9 nsign+colorize, auto timeofday switch, /signtheme teacher gate & multi-word reject",
				text_sign ~= nil and day_ok and night_ok and ok_auto_day
				and auto_day_theme == "day" and auto_day_glow == 5
				and auto_night_theme == "night" and auto_night_glow == 9
				and st_stud_ok == false and type(st_stud_msg) == "string" and st_stud_msg:find("teachers", 1, true) ~= nil
				and st_multi_ok == false and type(st_multi_msg) == "string" and st_multi_msg:find("Usage:", 1, true) ~= nil,
				string.format("sign=%s day=%s(g=%s) night=%s(g=%s) auto=%s/%s(%s/%s) stud=%s",
					tostring(text_sign ~= nil), tostring(day_ok), tostring(p_day.glow),
					tostring(night_ok), tostring(p_night.glow),
					tostring(auto_day_theme), tostring(auto_night_theme),
					tostring(auto_day_glow), tostring(auto_night_glow),
					tostring(st_stud_ok)))
		end

		-- All 37 NPCs have floating nametags; clicking Gardener Flora, a visitor, and new Town/Mine/Continent NPCs opens npc_dialog.
		with_players({ npc_talker = make_mock_player("npc_talker", { x = 15, y = 1, z = -86 }) }, function(ctx)
			local talker = core.get_player_by_name("npc_talker")
			local managed = {
				["crystalminer:guide_npc"] = true,
				["crystalminer:museum_visitor"] = true,
				["crystalminer:support_npc"] = true,
				["crystalminer:ai_persona_npc"] = true,
				["crystalminer:character_npc"] = true,
			}
			local tagged, total_npcs, flora_ent, visitor_ent = 0, 0, nil, nil
			local by_spec = {}
			for _, ent in pairs(core.luaentities) do
				if managed[ent.name] and ent.object and ent.object:get_pos() then
					total_npcs = total_npcs + 1
					local props = ent.object:get_properties() or {}
					if type(props.nametag) == "string" and props.nametag ~= "" then
						tagged = tagged + 1
					end
					if ent.spec_id then by_spec[ent.spec_id] = ent end
					if ent.spec_id == "gardener_flora" then flora_ent = ent end
					if ent.name == "crystalminer:museum_visitor" and not visitor_ent then visitor_ent = ent end
				end
			end
			ctx.chats["npc_talker"] = {}
			if flora_ent then flora_ent:on_rightclick(talker) end
			local flora_chat = table.concat(ctx.chats["npc_talker"] or {}, " ")
			local flora_form = ctx.forms["npc_talker"]
			local flora_fs = flora_form and flora_form.fs or ""
			local flora_ok = flora_ent ~= nil
				and flora_form ~= nil and flora_form.name == "crystalminer:npc_dialog"
				and flora_fs:find("image[", 1, true) ~= nil
				and flora_fs:find("npc_next", 1, true) ~= nil
				and flora_fs:find("npc_action", 1, true) ~= nil
				and flora_chat:find("[Gardener Flora]:", 1, true) ~= nil
			submit_form(talker, "crystalminer:npc_dialog", { npc_next = "x" })
			local flora_next_ok = ctx.forms["npc_talker"] and ctx.forms["npc_talker"].fs:find("Tip 2 /", 1, true) ~= nil
			submit_form(talker, "crystalminer:npc_dialog", { npc_action = "x" })
			local flora_action_ok = ctx.forms["npc_talker"] and ctx.forms["npc_talker"].name == "crystalminer:bragg_lab"
			submit_form(talker, "crystalminer:bragg_lab", { quit = "true" })
			cm.note_window_closed("npc_talker", "crystalminer:bragg_lab")

			ctx.chats["npc_talker"] = {}
			ctx.forms["npc_talker"] = nil
			if visitor_ent then visitor_ent:on_rightclick(talker) end
			local vis_chat = table.concat(ctx.chats["npc_talker"] or {}, " ")
			local vis_form = ctx.forms["npc_talker"]
			local vis_fs = vis_form and vis_form.fs or ""
			local vis_ok = visitor_ent ~= nil
				and vis_form ~= nil and vis_form.name == "crystalminer:npc_dialog"
				and vis_fs:find("image[", 1, true) ~= nil
				and vis_fs:find("npc_next", 1, true) ~= nil
				and vis_chat:find("[Visitor]:", 1, true) ~= nil
			submit_form(talker, "crystalminer:npc_dialog", { quit = "true" })
			cm.note_window_closed("npc_talker", "crystalminer:npc_dialog")

			local new_npc_ok = true
			local new_npc_bad = {}
			for _, sid in ipairs({ "dr_mohs", "dr_lin", "botanist_iris", "cartographer_vera" }) do
				local ent = by_spec[sid]
				ctx.forms["npc_talker"] = nil
				if ent then ent:on_rightclick(talker) end
				local fm = ctx.forms["npc_talker"]
				if not (ent and fm and fm.name == "crystalminer:npc_dialog"
					and fm.fs:find("image[", 1, true) ~= nil and fm.fs:find("npc_action", 1, true) ~= nil) then
					new_npc_ok = false
					new_npc_bad[#new_npc_bad + 1] = sid
				end
				submit_form(talker, "crystalminer:npc_dialog", { quit = "true" })
				cm.note_window_closed("npc_talker", "crystalminer:npc_dialog")
			end

			check("NPCs: all 37 have floating nametags; Flora, visitor, and new Town/Mine/Continent NPCs open npc_dialog",
				total_npcs == 37 and tagged == 37 and flora_ok and flora_next_ok and flora_action_ok and vis_ok and new_npc_ok,
				string.format("tagged=%d/%d flora=%s/%s/%s vis=%s new=%s(%s)",
					tagged, total_npcs, tostring(flora_ok), tostring(flora_next_ok),
					tostring(flora_action_ok), tostring(vis_ok), tostring(new_npc_ok), table.concat(new_npc_bad, ",")))
		end)

		-- Live world object interactions across all 9 interactive systems on actual built nodes.
		with_players({ interactor = make_mock_player("interactor", { x = 76, y = 1, z = -29 }) }, function(ctx)
			local pl = core.get_player_by_name("interactor")
			local function click_node(pos)
				core.load_area(pos, pos)
				local nd = core.get_node(pos)
				local def = core.registered_nodes[nd.name]
				if def and def.on_rightclick then
					def.on_rightclick(pos, nd, pl, ItemStack(""), { type = "node", under = pos })
				end
				return nd.name
			end

			-- 1. Royal Library bookshelf -> opens shelf book & increments Reader's Passport.
			local bs_pos = { x = 76, y = cm.GROUND_Y + 1, z = -30 }
			local bs_node = click_node(bs_pos)
			local bs_ok = bs_node == "crystalminer:bookshelf"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:book"
				and cm.books_read_count("interactor") >= 1
				and storage:get_string("books_read:interactor") ~= ""
			check("interactions [1]: Royal Library bookshelf opens book & increments Reader's Passport",
				bs_ok, bs_node .. " read=" .. tostring(cm.books_read_count("interactor")))

			-- 2. Chalkboard -> Bragg's Law Lab & exact Bragg peak snap.
			local cb_pos = { x = 100, y = cm.GROUND_Y + 2, z = -33 }
			local cb_node = click_node(cb_pos)
			local cb_open = cb_node == "crystalminer:chalkboard"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:bragg_lab"
			submit_form(pl, "crystalminer:bragg_lab", { snap = "x" })
			local bragg_fs = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			local ev = cm.INTERACTIONS.bragg_eval(2.5, 17.94, 1.54, 1)
			check("interactions [2]: chalkboard opens bragg_lab & computes exact Bragg peak",
				cb_open and bragg_fs:find("Snapped to exact Bragg peak", 1, true) ~= nil and ev.match == true,
				cb_node .. " snap=" .. tostring(bragg_fs:find("Snapped to exact Bragg peak", 1, true) ~= nil))

			-- 3. Observatory Diffractometer (94, 3, 42) -> 4-fold NaCl / 6-fold Quartz / 10-fold Quasicrystal.
			local diff_pos = { x = 94, y = cm.GROUND_Y + 3, z = 42 }
			local diff_node = click_node(diff_pos)
			local diff_open = diff_node == "crystalminer:crystal_block_amber"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:diffractometer"
			submit_form(pl, "crystalminer:diffractometer", { sample_nacl = "x" })
			local fs_nacl = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			submit_form(pl, "crystalminer:diffractometer", { sample_quartz = "x" })
			local fs_quartz = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			submit_form(pl, "crystalminer:diffractometer", { sample_quasicrystal = "x" })
			local fs_quasi = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			check("interactions [3]: Observatory diffractometer (94,3,42) renders 4-fold NaCl, 6-fold Quartz, 10-fold Quasicrystal",
				diff_open
				and fs_nacl:find("4-fold", 1, true) ~= nil and fs_nacl:find("NaCl", 1, true) ~= nil
				and fs_quartz:find("6-fold", 1, true) ~= nil and fs_quartz:find("Quartz", 1, true) ~= nil
				and fs_quasi:find("10-fold", 1, true) ~= nil and fs_quasi:find("Quasicrystal", 1, true) ~= nil,
				diff_node)

			-- 4. Cafe Lattice counter -> opens cafe_menu, orders drink -> live speed == 1.45, cleans up on disconnect.
			local cafe_pos = { x = -91, y = cm.GROUND_Y + 1, z = -20 }
			local cafe_node = click_node(cafe_pos)
			local cafe_open = cafe_node == "crystalminer:cafe_counter"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:cafe_menu"
			submit_form(pl, "crystalminer:cafe_menu", { order_triclinic_cortado = "x" })
			local boosted_speed = pl.state.physics.speed
			for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, pl) end
			local restored_speed = pl.state.physics.speed
			check("interactions [4]: Cafe Lattice counter orders drink, sets live speed=1.45, and resets on disconnect",
				cafe_open and math.abs(boosted_speed - 1.45) < 1e-6 and math.abs(restored_speed - 1.0) < 1e-6,
				string.format("node=%s boost=%.2f after=%.2f", cafe_node, boosted_speed, restored_speed))

			-- 5. Unit Cell Shop counter & vitrine -> opens specimen card & swaps hotbar palette kit.
			local vit_pos = { x = -19, y = cm.GROUND_Y + 2, z = -48 }
			local vit_node = click_node(vit_pos)
			local vit_ok = vit_node == "crystalminer:display_case"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:specimen_card"
				and ctx.forms["interactor"].fs:find("Pyrite", 1, true) ~= nil
			local shop_pos = { x = -16, y = cm.GROUND_Y + 1, z = -49 }
			local shop_node = click_node(shop_pos)
			local shop_open = shop_node == "crystalminer:cafe_counter"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:unit_cell_shop"
			submit_form(pl, "crystalminer:unit_cell_shop", { pal_gemstone_vault = "x" })
			local hotbar = pl:get_inventory():get_list("main")
			check("interactions [5]: vitrine opens specimen card & Unit Cell Shop swaps hotbar palette kit",
				vit_ok and shop_open and hotbar[1] == "crystalminer:purple 99" and hotbar[8] == "crystalminer:glass 99",
				string.format("vit=%s shop=%s slot1=%s slot8=%s",
					tostring(vit_ok), tostring(shop_open), tostring(hotbar[1]), tostring(hotbar[8])))

			-- 6. Hedge Maze start beacon (-99, 2, 42) + centre emerald (-101, 1, 25) -> timed run & personal best.
			local ms_pos = { x = -99, y = cm.GROUND_Y + 2, z = 42 }
			local mf_pos = { x = -101, y = cm.GROUND_Y + 1, z = 25 }
			local ms_node = click_node(ms_pos)
			local mf_node = click_node(mf_pos)
			local maze_best = cm.maze_best_time("interactor")
			check("interactions [6]: Hedge Maze start beacon (-99,2,42) + centre emerald (-101,1,25) records personal best",
				ms_node == "crystalminer:crystal_block_amber" and mf_node == "crystalminer:crystal_emerald"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:maze_finish"
				and type(maze_best) == "number" and maze_best > 0
				and storage:get_string("maze_best:interactor") ~= "",
				string.format("%s/%s best=%s", ms_node, mf_node, tostring(maze_best)))

			-- 7. Amphitheatre console (-93, 3, 60) -> live 3D stage demo clear of Prof. Symmetry (-96, 2, 60) & clears cleanly.
			core.load_area({ x = -100, y = cm.GROUND_Y + 1, z = 56 }, { x = -91, y = cm.GROUND_Y + 9, z = 63 })
			local con_pos = { x = -93, y = cm.GROUND_Y + 3, z = 60 }
			local con_node = click_node(con_pos)
			local con_open = con_node == "crystalminer:crystal_block_cyan"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:stage_demo"
			local stage_closes_before = ctx.closes
			submit_form(pl, "crystalminer:stage_demo", { demo_rotation4 = "x" })
			local demo_closed = ctx.closes > stage_closes_before
			local demo_seed = core.get_node({ x = -96 + 2, y = cm.GROUND_Y + 6, z = 59 }).name
			local prof_feet = core.get_node({ x = -96, y = cm.GROUND_Y + 2, z = 60 }).name
			local prof_head = core.get_node({ x = -96, y = cm.GROUND_Y + 3, z = 60 }).name
			submit_form(pl, "crystalminer:stage_demo", { clear_stage = "x" })
			local cleared_seed = core.get_node({ x = -96 + 2, y = cm.GROUND_Y + 6, z = 59 }).name
			check("interactions [7]: Amphitheatre console (-93,3,60) closes modal, runs 3D stage demo clear of Prof. Symmetry & clears cleanly",
				con_open and demo_closed and demo_seed ~= "air" and prof_feet == "air" and prof_head == "air" and cleared_seed == "air",
				string.format("con=%s closed=%s seed=%s prof=%s/%s cleared=%s",
					con_node, tostring(demo_closed), demo_seed, prof_feet, prof_head, cleared_seed))

			-- 8. Sittable chair_node & bench -> 4.0m reach check, seated physics (speed == 0) & clean restore on stand/disconnect.
			local ch_pos = { x = -57, y = cm.GROUND_Y + 1, z = -39 }
			pl:set_pos({ x = -57, y = cm.GROUND_Y + 1, z = -33 }) -- 6.0m away > 4.0m reach limit
			click_node(ch_pos)
			local ch_too_far = not cm.is_seated("interactor")
			pl:set_pos({ x = -57, y = cm.GROUND_Y + 1, z = -38 })
			local ch_node = click_node(ch_pos)
			local ch_sat = cm.is_seated("interactor") and pl.state.physics.speed == 0 and pl.state.eye_offset.y < 0
			click_node(ch_pos) -- stand back up
			local ch_stood = (not cm.is_seated("interactor")) and pl.state.physics.speed == 1.0 and pl.state.eye_offset.y == 0
			local bn_pos = { x = 0, y = cm.GROUND_Y + 1, z = -9 }
			pl:set_pos({ x = 0, y = cm.GROUND_Y + 1, z = -8 })
			local bn_node = click_node(bn_pos)
			local bn_sat = cm.is_seated("interactor") and pl.state.physics.speed == 0
			for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, pl) end
			local bn_disc = (not cm.is_seated("interactor")) and pl.state.physics.speed == 1.0 and pl.state.eye_offset.y == 0
			check("interactions [8]: chair_node & bench enforce 4.0m reach, set speed=0 and restore cleanly on stand/disconnect",
				ch_too_far and ch_node == "crystalminer:chair_node" and ch_sat and ch_stood
				and bn_node == "crystalminer:bench" and bn_sat and bn_disc,
				string.format("far=%s ch=%s/%s/%s bn=%s/%s/%s",
					tostring(ch_too_far), ch_node, tostring(ch_sat), tostring(ch_stood), bn_node, tostring(bn_sat), tostring(bn_disc)))

			-- 9. Mystery Lab Detective chalkboard & study desk -> opens mystery_notebook with ZERO 4/m leaks.
			local ml_ext = cm.D.extent(live("mystery_lab").region)
			local ml_cz = math.floor((ml_ext.z0 + ml_ext.z1) / 2)
			local ml_cb = { x = ml_ext.cx - 30, y = cm.GROUND_Y + 2, z = ml_cz - 5 }
			local ml_node = click_node(ml_cb)
			local ml_form = ctx.forms["interactor"]
			local ml_fs = ml_form and ml_form.fs or ""
			submit_form(pl, "crystalminer:mystery_notebook", { chk_r4 = "x" })
			local ml_saved = storage:get_string("mystery_notes:interactor")
			ctx.forms["interactor"] = nil
			local ml_desk = { x = ml_ext.cx - 30, y = cm.GROUND_Y + 1, z = ml_cz + 3 }
			local ml_desk_node = click_node(ml_desk)
			local ml_desk_form = ctx.forms["interactor"]
			local ml_desk_fs = ml_desk_form and ml_desk_form.fs or ""
			check("interactions [9]: Mystery Lab chalkboard & desk open mystery_notebook, persist clues, and leak zero 4/m",
				ml_node == "crystalminer:chalkboard"
				and ml_form ~= nil and ml_form.name == "crystalminer:mystery_notebook"
				and ml_fs:lower():find("4/m", 1, true) == nil
				and ml_desk_node == "crystalminer:table"
				and ml_desk_form ~= nil and ml_desk_form.name == "crystalminer:mystery_notebook"
				and ml_desk_fs:lower():find("4/m", 1, true) == nil
				and ml_saved:find("r4=yes", 1, true) ~= nil
				and ml_saved:lower():find("4/m", 1, true) == nil
				and cm.storage == nil
				and (not http_spy or http_spy.count() == 0),
				string.format("cb=%s desk=%s saved=%s storage=%s http=%d",
					ml_node, ml_desk_node, ml_saved, tostring(cm.storage), http_spy and http_spy.count() or 0))

			-- 10..13. Four new offline crystallography systems & Mine Elevator on live built WORLD_VERSION 30 nodes.
			local function check_protected_guard(open_fn)
				local ok_g = true
				for _, pf in ipairs({ "crystalminer:quiz", "crystalminer:test", "crystalminer:predict",
					"crystalminer:predict_count", "crystalminer:clue" }) do
					cm.note_window("interactor", pf, "x")
					ctx.forms["interactor"] = { name = pf, fs = "x" }
					open_fn()
					if ctx.forms["interactor"].name ~= pf then ok_g = false end
					cm.note_window_closed("interactor", pf)
				end
				return ok_g
			end

			-- [10] Synchrotron beamline magnet (-5, 1, 156) -> crystalminer:synchrotron_lab
			local sync_pos = { x = -5, y = cm.GROUND_Y + 1, z = 156 }
			local sync_node = click_node(sync_pos)
			local sync_open = sync_node == "crystalminer:beamline_magnet"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:synchrotron_lab"
			submit_form(pl, "crystalminer:synchrotron_lab", { e_4 = "x" })
			local sync_fs = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			submit_form(pl, "crystalminer:synchrotron_lab", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:synchrotron_lab")
			local sync_guard = check_protected_guard(function() click_node(sync_pos) end)
			check("interactions [10]: Synchrotron beamline magnet (-5,1,156) opens synchrotron_lab (CODATA 2018, Max Bragg Angle) & respects protected dialogs",
				sync_open and sync_fs:find("0.9999 A", 1, true) ~= nil and sync_fs:find("CODATA 2018", 1, true) ~= nil
				and sync_fs:find("Max Bragg Angle", 1, true) ~= nil and sync_guard,
				string.format("node=%s open=%s guard=%s", sync_node, tostring(sync_open), tostring(sync_guard)))

			-- [11] Underground Mine ore (84, -15, -115) & Assay Office counter (145, 1, -107) -> crystalminer:geode_lab
			local ore_pos = { x = 84, y = cm.GROUND_Y - 15, z = -115 }
			local ore_node = click_node(ore_pos)
			local ore_open = ore_node == "crystalminer:crystal_ore_cyan"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:geode_lab"
			submit_form(pl, "crystalminer:geode_lab", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:geode_lab")
			local assay_pos = { x = 145, y = cm.GROUND_Y + 1, z = -107 }
			local assay_node = click_node(assay_pos)
			local assay_open = assay_node == "crystalminer:cafe_counter"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:geode_lab"
			submit_form(pl, "crystalminer:geode_lab", { tab_challenge = "x" })
			submit_form(pl, "crystalminer:geode_lab", { test_hardness = "x" })
			local geode_fs = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			submit_form(pl, "crystalminer:geode_lab", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:geode_lab")
			local geode_guard = check_protected_guard(function() click_node(ore_pos) end)
			check("interactions [11]: Mine ore & Assay counter open geode_lab, run Field ID Challenge & respect protected dialogs",
				ore_open and assay_open and geode_fs:find("Step 1 complete", 1, true) ~= nil and geode_guard,
				string.format("ore=%s assay=%s guard=%s", ore_node, assay_node, tostring(geode_guard)))

			-- [12] Botanical Glasshouse waystone (-152, 1, -78) & counter (-152, 1, -74) -> crystalminer:glasshouse_guide
			local gh_ws = { x = -152, y = cm.GROUND_Y + 1, z = -78 }
			local gh_node = click_node(gh_ws)
			local gh_open = gh_node == "crystalminer:waystone"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:glasshouse_guide"
			local gh_fs = ctx.forms["interactor"] and ctx.forms["interactor"].fs or ""
			submit_form(pl, "crystalminer:glasshouse_guide", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:glasshouse_guide")
			local gh_guard = check_protected_guard(function() click_node(gh_ws) end)
			check("interactions [12]: Botanical Glasshouse waystone (-152,1,-78) opens glasshouse_guide (137.508 deg) & respects protected dialogs",
				gh_open and gh_fs:find("137.508", 1, true) ~= nil and gh_guard,
				string.format("node=%s open=%s guard=%s", gh_node, tostring(gh_open), tostring(gh_guard)))

			-- [13] Portal Hall Directory Desk (0,1,66) & SW Continent Junction waystone (480,1,483) -> crystalminer:continent_atlas
			local ph_desk = { x = 0, y = cm.GROUND_Y + 1, z = 66 }
			local ph_node = click_node(ph_desk)
			local ph_open = ph_node == "crystalminer:cafe_counter"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:continent_atlas"
			submit_form(pl, "crystalminer:continent_atlas", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:continent_atlas")
			local jw_pos = { x = 480, y = cm.GROUND_Y + 1, z = 483 }
			local jw_node = click_node(jw_pos)
			local jw_meta = core.get_meta(jw_pos):get_string("interact")
			local jw_open = jw_node == "crystalminer:waystone" and jw_meta == "continent_atlas"
				and ctx.forms["interactor"] and ctx.forms["interactor"].name == "crystalminer:continent_atlas"
			submit_form(pl, "crystalminer:continent_atlas", { quit = "true" })
			cm.note_window_closed("interactor", "crystalminer:continent_atlas")
			local atlas_guard = check_protected_guard(function() click_node(jw_pos) end)
			check("interactions [13]: Portal Hall Desk (0,1,66) & Junction waystone (480,1,483) open continent_atlas & respect protected dialogs",
				ph_open and jw_open and atlas_guard,
				string.format("desk=%s jw=%s/%s guard=%s", ph_node, jw_node, jw_meta, tostring(atlas_guard)))

			-- Mine Elevator waystone round-trip: (146,1,-76) <-> (146,-18,-76)
			pl:set_pos({ x = 146, y = cm.GROUND_Y + 1, z = -76 })
			local el_top = click_node({ x = 148, y = cm.GROUND_Y + 1, z = -76 })
			local p_down = pl:get_pos()
			local el_bot = click_node({ x = 149, y = cm.GROUND_Y - 18, z = -76 })
			local p_up = pl:get_pos()
			check("Mine Elevator waystone round-trip teleports (146,1,-76) <-> (146,-18,-76) cleanly",
				el_top == "crystalminer:waystone" and el_bot == "crystalminer:waystone"
				and p_down.x == 146 and p_down.y == cm.GROUND_Y - 18 and p_down.z == -76
				and p_up.x == 146 and p_up.y == cm.GROUND_Y + 1 and p_up.z == -76,
				string.format("down=(%d,%d,%d) up=(%d,%d,%d)", p_down.x, p_down.y, p_down.z, p_up.x, p_up.y, p_up.z))

			-- Landmark hook coverage: Calcite Cleavage Fountain (calcite_snow), Bragg Obelisk & Geode plinths (marble),
			-- Pyrite cluster (slate), Fluorite wall (limestone_raw), and Emerald wall (moss_stone) all open live dialogs.
			local lm_probes = {
				{ "Calcite Fountain", { x = 98, y = cm.GROUND_Y + 4, z = -52 }, "crystalminer:calcite_snow", "crystalminer:specimen_card" },
				{ "Bragg Obelisk base", { x = 0, y = cm.GROUND_Y + 3, z = -90 }, "crystalminer:marble", "crystalminer:specimen_card" },
				{ "Amethyst plinth", { x = 86, y = cm.GROUND_Y - 18, z = -24 }, "crystalminer:marble", "crystalminer:geode_lab" },
				{ "Pyrite cluster", { x = 25, y = cm.GROUND_Y - 18, z = -28 }, "crystalminer:slate", "crystalminer:geode_lab" },
				{ "Fluorite wall", { x = 89, y = cm.GROUND_Y - 18, z = -89 }, "crystalminer:limestone_raw", "crystalminer:geode_lab" },
				{ "Emerald wall", { x = -26, y = cm.GROUND_Y - 16, z = -79 }, "crystalminer:moss_stone", "crystalminer:geode_lab" },
			}
			local bad_lm = {}
			for _, lp in ipairs(lm_probes) do
				ctx.forms["interactor"] = nil
				local got_n = click_node(lp[2])
				local got_f = ctx.forms["interactor"] and ctx.forms["interactor"].name or "nil"
				if got_n ~= lp[3] or got_f ~= lp[4] then
					bad_lm[#bad_lm + 1] = lp[1] .. ":" .. got_n .. "->" .. got_f
				end
				if ctx.forms["interactor"] then
					submit_form(pl, got_f, { quit = "true" })
					cm.note_window_closed("interactor", got_f)
				end
			end
			check("landmark hooks: Calcite Fountain, Bragg Obelisk, and Mine Geode marble/slate/limestone/moss blocks open dialogs",
				#bad_lm == 0, table.concat(bad_lm, ", "))
		end)

		-- Live mapgen_terrain (wild mountains + SW Continent Junction Plaza) + Symmetry Town + Underground Mine + R=68 world waystones/roads + protection.
		with_players({ explorer = make_mock_player("explorer", { x = 0, y = 1, z = -44 }) }, function()
			local exp = core.get_player_by_name("explorer")
			-- 1. Live procedural wild terrain around (220,-280) & (240,-260) rises well above flat ground.
			core.load_area({ x = 218, y = 0, z = -282 }, { x = 242, y = 50, z = -258 })
			local top_high, top_forest = 0, 0
			for y = 50, 1, -1 do
				if top_high == 0 and core.get_node({ x = 220, y = y, z = -280 }).name ~= "air" then top_high = y end
				if top_forest == 0 and core.get_node({ x = 240, y = y, z = -260 }).name ~= "air" then top_forest = y end
			end
			-- SW Junction Plaza (480,1,480) open for Cartographer Vera & (480,1,483) continent_atlas waystone.
			core.load_area({ x = 478, y = 0, z = 478 }, { x = 484, y = 4, z = 485 })
			local j_floor = core.get_node({ x = 480, y = 0, z = 480 }).name
			local j_feet = core.get_node({ x = 480, y = 1, z = 480 }).name
			local j_head = core.get_node({ x = 480, y = 2, z = 480 }).name
			local j_ws_node = core.get_node({ x = 480, y = 1, z = 483 })
			local j_ws = j_ws_node.name
			local j_ws_p2 = j_ws_node.param2
			local j_ws_meta = core.get_meta({ x = 480, y = 1, z = 483 }):get_string("interact")
			check("live mapgen_terrain: wild Highlands/Forest elevate outside Town AND SW Junction (480,1,480) is clear with continent_atlas waystone",
				top_high >= 30 and top_forest >= 18
				and j_floor == "crystalminer:mosaic_2" and j_feet == "air" and j_head == "air"
				and j_ws == "crystalminer:waystone" and j_ws_p2 == 2 and j_ws_meta == "continent_atlas",
				string.format("high=%d forest=%d junc=%s/%s/%s ws=%s(p2=%s,%s)",
					top_high, top_forest, j_floor, j_feet, j_head, j_ws, tostring(j_ws_p2), j_ws_meta))
			collectgarbage("collect")
			local heap_mb = collectgarbage("count") / 1024
			check(string.format("Lua heap stays well below LuaJIT 2 GB ceiling (%.1f MB)", heap_mb),
				heap_mb < 256, string.format("%.1f MB", heap_mb))

			-- 2. Live Symmetry Town landmarks, Underground Mine Hub, 4 Giant Geodes, all 8 town /goto waypoints, and cm.zone_at.
			local town_probes = {
				{ "Clock Tower dial", { x = 0, y = 17, z = -167 }, "crystalminer:clock_face" },
				{ "Synchrotron magnet", { x = -5, y = 1, z = 156 }, "crystalminer:beamline_magnet" },
				{ "Glasshouse waystone", { x = -152, y = 1, z = -78 }, "crystalminer:waystone" },
				{ "Mine Headframe waystone", { x = 148, y = 1, z = -76 }, "crystalminer:waystone" },
				{ "Underground Mine Hub waystone", { x = 149, y = -18, z = -76 }, "crystalminer:waystone" },
				{ "Amethyst Cathedral goal air", { x = 86, y = -18, z = -28 }, "air" },
				{ "Fluorite Cube Vault goal air", { x = 86, y = -18, z = -98 }, "air" },
				{ "Pyrite Striation Chamber goal air", { x = 16, y = -18, z = -28 }, "air" },
				{ "Emerald Beryl Grotto goal air", { x = -36, y = -18, z = -76 }, "air" },
			}
			local bad_town = {}
			for _, pr in ipairs(town_probes) do
				core.load_area(pr[2], pr[2])
				local got = core.get_node(pr[2]).name
				if got ~= pr[3] then bad_town[#bad_town + 1] = pr[1] .. "=" .. got end
			end
			local goto_cmd = core.registered_chatcommands["goto"]
			local town_wps = { "market", "clocktower", "synchrotron", "glasshouse", "mine", "geodes", "belltower", "artisans" }
			for _, id in ipairs(town_wps) do
				local wp = cm.town_waypoints and cm.town_waypoints[id]
				local ok_go = goto_cmd and goto_cmd.func("explorer", id)
				local p = exp:get_pos()
				if not (ok_go and wp and p.x == wp.pos.x and p.y == cm.GROUND_Y + wp.pos.y and p.z == wp.pos.z) then
					bad_town[#bad_town + 1] = "goto:" .. id
				end
				if not (cm.zone_at and cm.zone_at(p) ~= nil) then
					bad_town[#bad_town + 1] = "zone:" .. id
				end
			end
			local z_amethyst = cm.zone_at and cm.zone_at({ x = 86, y = cm.GROUND_Y - 18, z = -28 })
			if not (z_amethyst and z_amethyst.id == "geode_amethyst") then
				bad_town[#bad_town + 1] = "zone:amethyst"
			end
			check("live Symmetry Town & Underground Crystal Mine: landmarks, 4 Giant Geodes, all 8 /goto warps, and cm.zone_at",
				#bad_town == 0, table.concat(bad_town, ", "))

			-- 3. Expanded R=68 symmetry worlds: all 23 world waystones + cardinal road connectors + protection outside regions.
			local ws_ok, bad_ws = 0, {}
			for _, lv in ipairs(cm.regions) do
				local ext = cm.D.extent(lv.region)
				local pl = cm.D.plaza(lv.region)
				local wp = { x = ext.cx + 12, y = cm.GROUND_Y + 1, z = pl.z1 - 1 }
				core.load_area(wp, wp)
				local wn = core.get_node(wp).name
				local wi = core.get_meta(wp):get_string("interact")
				if wn == "crystalminer:waystone" and wi == "continent_atlas" then
					ws_ok = ws_ok + 1
				else
					bad_ws[#bad_ws + 1] = lv.area.id .. ":" .. wn .. "/" .. wi
				end
			end
			-- Verify full Mirror Plaza <-> Twofold Yard Crystal Avenue continuity (x = 468..492, z = 400, 0 ground gaps)
			-- AND verify inter-world avenue lamp post at (473, 4, 397) survived on_clear intact!
			core.load_area({ x = 466, y = 0, z = 396 }, { x = 494, y = 5, z = 404 })
			local road_gaps = {}
			for rx = 468, 492 do
				local rn = core.get_node({ x = rx, y = 0, z = 400 }).name
				if rn ~= "crystalminer:path" and rn ~= "crystalminer:plaza" then
					road_gaps[#road_gaps + 1] = rx .. "=" .. rn
				end
			end
			local ave_lamp = core.get_node({ x = 473, y = 4, z = 397 }).name
			local road_ok = (#road_gaps == 0) and (ave_lamp == "crystalminer:lamp")
			-- Non-teacher protection holds across Town, Underground Mine, Continent Junction, and Wild Highlands.
			local prot_ok = core.is_protected({ x = 0, y = 1, z = -153 }, "explorer")
				and core.is_protected({ x = 0, y = 1, z = 156 }, "explorer")
				and core.is_protected({ x = 146, y = -18, z = -76 }, "explorer")
				and core.is_protected({ x = 480, y = 1, z = 480 }, "explorer")
				and core.is_protected({ x = 220, y = 39, z = -280 }, "explorer")
			check("expanded R=68 worlds: all 23 continent_atlas waystones, full avenue continuity + lamp (473,4,397), protection, and 0 HTTP",
				ws_ok == 23 and road_ok and prot_ok and (not http_spy or http_spy.count() == 0),
				string.format("ws=%d/23 gaps=%s lamp=%s prot=%s http=%d bad=%s",
					ws_ok, table.concat(road_gaps, ","), ave_lamp, tostring(prot_ok),
					http_spy and http_spy.count() or 0, table.concat(bad_ws, ",")))
		end)

		-- Live Navigation, Native Minimap, Top-Center Compass HUD, 3D Waypoint Tracker & 3-Tab /map checks.
		with_players({ navigator = make_mock_player("navigator", { x = 0, y = 1, z = -44 }) }, function(ctx)
			local nav_p = core.get_player_by_name("navigator")
			ensure_auth("navigator", { interact = true, shout = true })
			for _, cb in ipairs(core.registered_on_joinplayers) do cb(nav_p) end

			-- 1. Join enables minimap & minimap_radar flags, configures 4 modes (0-indexed surface 2D),
			--    and shows right-aligned below-minimap compass HUD (zero top-left/top-center chat overlap).
			local fl = nav_p:hud_get_flags()
			local compass_cnt, top_center_cnt, below_minimap_ok = 0, 0, true
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "text" and h.position and h.position.x == 1 and h.position.y == 0 then
					compass_cnt = compass_cnt + 1
					if not (h.alignment and h.alignment.x == -1 and h.offset and h.offset.y >= 220) then
						below_minimap_ok = false
					end
				elseif h.type == "text" and h.position and h.position.x == 0.5 and h.position.y == 0 then
					top_center_cnt = top_center_cnt + 1
				end
			end
			check("navigation join: minimap & radar flags enabled, 4 modes configured (index 0 surface), right-aligned below-minimap compass HUD active, zero top-center chat overlap",
				fl.minimap == true and fl.minimap_radar == true
				and type(nav_p.state.minimap_modes) == "table" and #nav_p.state.minimap_modes == 4
				and nav_p.state.minimap_selected == 0
				and compass_cnt == 2 and below_minimap_ok and top_center_cnt == 0,
				string.format("minimap=%s radar=%s modes=%d sel=%s compass=%d below=%s top_center=%d",
					tostring(fl.minimap), tostring(fl.minimap_radar),
					type(nav_p.state.minimap_modes) == "table" and #nav_p.state.minimap_modes or 0,
					tostring(nav_p.state.minimap_selected), compass_cnt, tostring(below_minimap_ok), top_center_cnt))

			-- 2. /map opens crystalminer:world_map across all 3 tabs with zero 4/m leaks and respects all 5 protected dialogs.
			local map_cmd = core.registered_chatcommands.map
			local ok_map = map_cmd and map_cmd.func("navigator", "")
			local tab1_ok = ctx.forms["navigator"] and ctx.forms["navigator"].name == "crystalminer:world_map"
				and ctx.forms["navigator"].fs:find("Symmetry Town", 1, true) ~= nil
			submit_form(nav_p, "crystalminer:world_map", { tab_2 = "1" })
			local tab2_fs = ctx.forms["navigator"] and ctx.forms["navigator"].fs or ""
			local tab2_ok = tab2_fs:find("Amethyst Cathedral", 1, true) ~= nil and tab2_fs:find("Elevator to Surface", 1, true) ~= nil
			submit_form(nav_p, "crystalminer:world_map", { tab_3 = "1" })
			local tab3_fs = ctx.forms["navigator"] and ctx.forms["navigator"].fs or ""
			local tab3_ok = tab3_fs:find("Mystery Lab (?)", 1, true) ~= nil
				and tab3_fs:lower():find("4" .. "/m", 1, true) == nil
			submit_form(nav_p, "crystalminer:world_map", { quit = "true" })
			cm.note_window_closed("navigator", "crystalminer:world_map")
			local map_guard = true
			for _, pform in ipairs({ "crystalminer:quiz", "crystalminer:test", "crystalminer:predict",
				"crystalminer:predict_count", "crystalminer:clue" }) do
				cm.note_window("navigator", pform, "protected")
				local before_shows = ctx.shows
				map_cmd.func("navigator", "")
				if ctx.shows ~= before_shows then map_guard = false end
				cm.note_window_closed("navigator", pform)
			end
			check("navigation /map: opens all 3 tabs cleanly (Town, Mine, 23-World Continent), zero 4/m leaks, respects all 5 protected dialogs",
				ok_map == true and tab1_ok and tab2_ok and tab3_ok and map_guard,
				string.format("t1=%s t2=%s t3=%s guard=%s", tostring(tab1_ok), tostring(tab2_ok), tostring(tab3_ok), tostring(map_guard)))

			-- 3. /track market adds live 3D waypoint HUD and arriving at market auto-clears it.
			local track_cmd = core.registered_chatcommands.track
			local ok_trk = track_cmd and track_cmd.func("navigator", "market")
			local wp_found = false
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "waypoint" and h.precision == 1 and h.number == 0xFFD87A
					and tostring(h.name):find("Symmetry Market Square", 1, true) ~= nil then
					wp_found = true
				end
			end
			nav_p:set_pos({ x = 0, y = cm.GROUND_Y + 1, z = -153 })
			cm.nav_step_player(nav_p)
			local wp_cleared = true
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "waypoint" then wp_cleared = false end
			end
			local nav_chat = table.concat(ctx.chats["navigator"] or {}, "\n")
			check("navigation /track: adds live 3D waypoint HUD for market and auto-clears upon arrival",
				ok_trk == true and wp_found and wp_cleared and nav_chat:find("Arrived at Symmetry Market Square!", 1, true) ~= nil,
				string.format("ok=%s found=%s cleared=%s", tostring(ok_trk), tostring(wp_found), tostring(wp_cleared)))

			-- 4. /minimap (radar/wide/off/on + underground auto-radar), /compass (off/on), /home, and I board + /support map buttons.
			local mm_cmd = core.registered_chatcommands.minimap
			local cmp_cmd = core.registered_chatcommands.compass
			local home_cmd = core.registered_chatcommands.home
			local ok_mm_r = mm_cmd.func("navigator", "radar") and nav_p.state.minimap_selected == 2
			local ok_mm_w = mm_cmd.func("navigator", "wide") and nav_p.state.minimap_selected == 1
			local ok_mm_o = mm_cmd.func("navigator", "off") and nav_p.state.minimap_selected == 3
			local compact_y_ok = true
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "text" and h.position and h.position.x == 1 and h.position.y == 0 then
					if not (h.offset and h.offset.y <= 36) then compact_y_ok = false end
				end
			end
			local ok_mm_on = mm_cmd.func("navigator", "on") and nav_p.state.minimap_selected == 0
			-- Auto-radar when descending underground, auto-surface on return
			nav_p:set_pos({ x = 146, y = cm.GROUND_Y - 18, z = -76 })
			cm.nav_step_player(nav_p)
			local auto_radar_ok = nav_p.state.minimap_selected == 2
			local ok_home = home_cmd and home_cmd.func("navigator", "")
			local hp = nav_p:get_pos()
			cm.nav_step_player(nav_p)
			local home_ok = ok_home == true and hp.x == cm.SPAWN.x and hp.z == cm.SPAWN.z and nav_p.state.minimap_selected == 0
			cmp_cmd.func("navigator", "off")
			local off_cnt = 0
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "text" and h.position and h.position.x == 1 and h.position.y == 0 then off_cnt = off_cnt + 1 end
			end
			cmp_cmd.func("navigator", "on")
			local on_cnt = 0
			for _, h in pairs(nav_p.state.huds) do
				if h.type == "text" and h.position and h.position.x == 1 and h.position.y == 0 then on_cnt = on_cnt + 1 end
			end
			local board_fs = cm.board_formspec("navigator")
			local sup_fs = cm.support_formspec("navigator")
			local ui_btns_ok = board_fs:find("open_map", 1, true) ~= nil and board_fs:find("Return to Museum", 1, true) ~= nil
				and sup_fs:find("open_map", 1, true) ~= nil and sup_fs:find("Return to Museum", 1, true) ~= nil
			check("navigation commands & UI: /minimap modes + compact compass shift + underground auto-radar, /compass toggle, /home, and I-board & /support map buttons",
				ok_mm_r and ok_mm_w and ok_mm_o and compact_y_ok and ok_mm_on and auto_radar_ok and home_ok and off_cnt == 0 and on_cnt == 2 and ui_btns_ok,
				string.format("mm=%s/%s/%s/%s compact=%s auto=%s home=%s cmp=%d->%d ui=%s",
					tostring(ok_mm_r), tostring(ok_mm_w), tostring(ok_mm_o), tostring(ok_mm_on),
					tostring(compact_y_ok), tostring(auto_radar_ok), tostring(home_ok), off_cnt, on_cnt, tostring(ui_btns_ok)))
			for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, nav_p) end
		end)

		-- World buildability across all 23 symmetry worlds (incl. place_in_air across all 13 floating worlds)
		-- and disconnect/reload persistence round-trip through mod_storage.
		with_players({
			air_builder = make_mock_player("air_builder", { x = 0, y = 1, z = 0 }, { x = 0, y = 0, z = 1 }),
			persist_learner = make_mock_player("persist_learner", { x = 0, y = 1, z = -20 }),
		}, function()
			cm.progress("air_builder").tier = 4
			core.registered_chatcommands.predict.func("air_builder", "off")
			local air_obj = core.get_player_by_name("air_builder")
			local build_failures = {}
			local floating_checked = 0
			for _, lv in ipairs(cm.regions) do
				if lv.area.free then cm.apply_symmetry("air_builder", lv, "1") end
				local reg = lv.region
				clear_region_box(reg)
				local bp = {
					x = reg.min[1] + math.min(1, reg.size[1] - 1),
					y = reg.min[2] + math.min(2, reg.size[2] - 1),
					z = reg.min[3] + math.min(3, reg.size[3] - 1),
				}
				local expect_n = #S.images(reg, bp.x, bp.y, bp.z)
				place(bp, "crystalminer:pink")
				local placed_n = count_in(reg, "crystalminer:pink")
				dig(bp)
				local dug_n = count_in(reg, "crystalminer:pink")
				if placed_n ~= expect_n or dug_n ~= 0 then
					build_failures[#build_failures + 1] = lv.area.id .. ":" .. placed_n .. "/" .. expect_n .. ",dug=" .. dug_n
				end
				if reg.min[2] >= 2 then
					floating_checked = floating_checked + 1
					air_obj:set_pos({ x = bp.x, y = bp.y - 1.625, z = bp.z - 3 })
					cm.place_in_air(ItemStack("crystalminer:light_blue"), air_obj)
					local air_n = count_in(reg, "crystalminer:light_blue")
					dig(bp)
					local air_dug = count_in(reg, "crystalminer:light_blue")
					if air_n ~= expect_n or air_dug ~= 0 then
						build_failures[#build_failures + 1] = lv.area.id .. "(air):" .. air_n .. "/" .. expect_n
					end
				end
			end
			check("world buildability: all 23 worlds place/remove exact orbits and all 13 floating worlds support place_in_air",
				#cm.regions == 23 and floating_checked == 13 and #build_failures == 0,
				table.concat(build_failures, "; "))

			-- Persistence round-trip across simulated player disconnect / cache eviction.
			local pl_obj = core.get_player_by_name("persist_learner")
			local intro_items = cm.A.items_for(content.assessment.items, "intro")
			core.registered_chatcommands.pretest.func("persist_learner", "intro")
			submit_form(pl_obj, "crystalminer:test", { start = "Start" })
			for _, it in ipairs(intro_items) do
				submit_form(pl_obj, "crystalminer:test", { ["opt_" .. it.answer] = "x" })
			end
			for _, q in ipairs(L.questions(content.gate, 0)) do cm.answer("persist_learner", q.id, q.answer) end
			cm.answer_clue("persist_learner", "copper", 2)
			local orig_pid = cm.record("persist_learner").id
			for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, pl_obj) end
			local reloaded_prog = cm.progress("persist_learner")
			local reloaded_rec = cm.record("persist_learner")
			check("persistence: progress, discoveries, and pseudonymous assessment records survive disconnect/reload",
				storage:get_string("progress:persist_learner") ~= ""
				and storage:get_string("assess:persist_learner") ~= ""
				and reloaded_prog.tier == 1
				and cm.discoveries("persist_learner") == 1
				and reloaded_rec.id == orig_pid
				and cm.A.complete(reloaded_rec, "pre_intro", intro_items) == true
				and cm.A.score(reloaded_rec, "pre_intro", intro_items) == 5)

			-- Core bugfix regressions (BUG-01, BUG-02, BUG-05, BUG-06, BUG-07, BUG-08, BUG-09, BUG-22, BUG-23, BUG-24, BUG-27).
			ensure_auth("bf_teacher", { interact = true, shout = true, teacher = true })
			ensure_auth("bf_qstud", { interact = true, shout = true })
			with_players({
				bf_miner = make_mock_player("bf_miner", { x = 16, y = -18, z = -28 }),
				bf_pad = make_mock_player("bf_pad", { x = 0, y = 1, z = -44 }),
				bf_tour = make_mock_player("bf_tour", { x = 0, y = 1, z = -44 }),
				bf_qstud = make_mock_player("bf_qstud", { x = 0, y = 1, z = -12 }),
				bf_victim = make_mock_player("bf_victim", { x = cm.PAD_RESULT.x + 2, y = cm.PAD_RESULT.y, z = cm.PAD_RESULT.z + 2 }),
				bf_lab = make_mock_player("bf_lab", { x = lab.region.min[1] + 5, y = lab.region.min[2], z = lab.region.min[3] + 5 }),
				bf_bob = make_mock_player("bf_bob", { x = 22, y = 1, z = 0 }),
				bf_alice = make_mock_player("bf_alice", { x = 0, y = 1, z = -44 }),
				bf_exv = make_mock_player("bf_exv", { x = 0, y = 1, z = 70 }),
				bf_cd = make_mock_player("bf_cd", { x = 0, y = 1, z = -44 }),
			}, function(bf_ctx)
				-- BUG-02: underground Pyrite chamber excluded from near_gate and region_near.
				local m_obj = core.get_player_by_name("bf_miner")
				cm.progress("bf_miner").tier = 1
				cm.save_progress("bf_miner")
				step_mod_globalsteps(0.6)
				local bpos = m_obj:get_pos()
				cm.show_quiz("bf_miner")
				local apos = m_obj:get_pos()
				local mp_l = live("mirror_plaza")
				check("BUG-02: underground Pyrite chamber avoids symmetry_gate HUD/teleport and underground region_near is nil",
					cm.current_area["bf_miner"] == "" and apos.x == bpos.x and apos.y == bpos.y and apos.z == bpos.z
					and cm.region_near({ x = mp_l.region.min[1] + 5, y = -18, z = mp_l.region.min[3] + 5 }) == nil,
					tostring(cm.current_area["bf_miner"]) .. " y=" .. tostring(apos.y))

				-- BUG-07: teleport to tryit_pad fires cm.on_area.
				core.registered_chatcommands.tour.func("bf_pad", "")
				cm.teleport("bf_pad", "tryit_pad")
				check("BUG-07: teleport(name, 'tryit_pad') fires cm.on_area (visited, guided, tour exit)",
					(cm.progress("bf_pad").visited or {}).tryit_pad == true
					and (cm.progress("bf_pad").guided or {}).tryit_pad == true
					and cm.tour_state["bf_pad"] == nil)

				-- BUG-09: /tour Stop 3 (mirror_plaza) unlocked for Tier-0 visitor in cm.unlocked and explain().
				cm.progress("bf_tour").tier = 0
				core.registered_chatcommands.tour.func("bf_tour", "")
				core.registered_chatcommands.tour.func("bf_tour", "next")
				bf_ctx.chats["bf_tour"] = {}
				core.registered_chatcommands.tour.func("bf_tour", "next")
				local t_obj = core.get_player_by_name("bf_tour")
				local t_title = ""
				for _, h in pairs(t_obj.state.huds) do
					if h.text and h.text:find("Mirror Plaza", 1, true) then t_title = h.text end
				end
				local t_chat = table.concat(bf_ctx.chats["bf_tour"] or {}, " ")
				check("BUG-09: Tier-0 /tour Stop 3 unlocked via cm.unlocked (live & area) with no locked text",
					cm.unlocked("bf_tour", mp_l) == true and cm.unlocked("bf_tour", mp_l.area) == true
					and t_title:find("locked", 1, true) == nil and t_chat:find("unlocks at tier", 1, true) == nil,
					t_title)
				core.registered_chatcommands.tour.func("bf_tour", "end")

				-- BUG-22: /settier clears pending_question and closes crystalminer:quiz.
				cm.progress("bf_qstud").tier = 0
				cm.save_progress("bf_qstud")
				cm.show_quiz("bf_qstud")
				local q_before = cm.pending_question["bf_qstud"] ~= nil
				local q_form_before = cm.window_open("bf_qstud")
				local closes_before = bf_ctx.closes
				core.registered_chatcommands.settier.func("bf_teacher", "1 bf_qstud")
				local closed_quiz = bf_ctx.closes > closes_before
					and (bf_ctx.forms["bf_qstud"] == nil or bf_ctx.forms["bf_qstud"].fs == "")
					and cm.window_open("bf_qstud") == nil
				check("BUG-22: /settier clears pending_question and closes crystalminer:quiz",
					q_before and q_form_before == "crystalminer:quiz"
					and cm.pending_question["bf_qstud"] == nil and closed_quiz,
					string.format("before=%s/%s pending=%s closes=%d/%d win=%s",
						tostring(q_before), tostring(q_form_before), tostring(cm.pending_question["bf_qstud"]),
						closes_before, bf_ctx.closes, tostring(cm.window_open("bf_qstud"))))

				-- BUG-24: apply_lever lifts trapped player out of PAD_RESULT.
				local pb, pr = cm.PAD_BUILD, cm.PAD_RESULT
				for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
					core.set_node({ x = pb.x + dx, y = pb.y + dy, z = pb.z + dz }, { name = "air" })
				end end end
				core.set_node({ x = pb.x + 2, y = pb.y, z = pb.z + 2 }, { name = "crystalminer:red" })
				core.set_node({ x = pb.x + 2, y = pb.y + 1, z = pb.z + 2 }, { name = "crystalminer:red" })
				cm.apply_lever(cm.LEVERS[1])
				local vp = core.get_player_by_name("bf_victim"):get_pos()
				check("BUG-24: apply_lever calls free_trapped_players to lift player clear of PAD_RESULT",
					vp.y >= pr.y + 1.5 and core.get_node(vp).name == "air"
					and core.get_node({ x = vp.x, y = vp.y + 1, z = vp.z }).name == "air", "y=" .. tostring(vp.y))

				-- BUG-08: /clearlab and /symmetry reset /byhand and cancel in-flight /step jobs.
				local lab_obj = core.get_player_by_name("bf_lab")
				cm.progress("bf_lab").tier = 4
				cm.apply_symmetry("bf_lab", lab, "4mm")
				core.registered_chatcommands.byhand.func("bf_lab", "")
				local lsp = { x = lab.region.min[1] + 1, y = lab.region.min[2] + 1, z = lab.region.min[3] + 1 }
				place_as(lab_obj, lsp, "crystalminer:red")
				core.registered_chatcommands.clearlab.func("bf_lab", "")
				local bh_cleared = cm.byhand["bf_lab"] == nil
				cm.apply_symmetry("bf_lab", lab, "m-3m")
				core.registered_chatcommands.clearlab.func("bf_lab", "")
				core.registered_chatcommands.step.func("bf_lab", "on")
				local lp0 = { x = lab.region.min[1] + 1, y = lab.region.min[2] + 2, z = lab.region.min[3] + 4 }
				place_as(lab_obj, lp0, "crystalminer:blue")
				cm.apply_symmetry("bf_lab", lab, "2")
				core.registered_chatcommands.step.func("bf_lab", "off")
				local _, _, lcoords = cm.analyse(lab)
				check("BUG-08: /clearlab clears /byhand and /symmetry cancels in-flight /step jobs",
					bh_cleared and (lcoords and #lcoords or 0) == 1, tostring(lcoords and #lcoords or 0))
				core.registered_chatcommands.clearlab.func("bf_lab", "")
				cm.apply_symmetry("bf_lab", lab, "1")

				-- BUG-06: live exhibit dots align with integer atom centers (min_dot_y >= 2.0, zero dots <= 1.5).
				cm.exhibit_enter("bf_exv", "exhibit_1", core.get_player_by_name("bf_exv"))
				local er1 = cm.exhibit_dynamic_records[1]
				local ex_min_y, ex_plinth = 999, 0
				for _, d in ipairs(er1.room_data.live.dots) do
					if d.pos.y < ex_min_y then ex_min_y = d.pos.y end
					if d.pos.y <= 1.5 then ex_plinth = ex_plinth + 1 end
				end
				check("BUG-06: exhibit_live.M.dots aligns with atom node centers (min_y >= 2, zero buried in plinth)",
					ex_min_y >= 2 and ex_plinth == 0, string.format("min_y=%.1f buried=%d", ex_min_y, ex_plinth))

				-- BUG-23 & R2-01: build_all clears exhibit_4 at z=13, EXHIBIT_VERSION is 11, and plaque/podium generations stay deduplicated.
				cm.load_region(cm.exhibit_rooms[4])
				core.set_node({ x = 195, y = 5, z = 13 }, { name = "crystalminer:red" })
				local ran_exhibits_build = false
				for _, fn in ipairs(cm.on_build) do
					local info = debug and debug.getinfo and debug.getinfo(fn, "S")
					if info and type(info.source) == "string" and info.source:find("exhibits.lua", 1, true) then
						fn()
						ran_exhibits_build = true
						break
					end
				end
				check("BUG-23 & R2-01: exhibits build_all clears exhibit_4 z=13 and EXHIBIT_VERSION/exhibit_plaque_version are 11",
					ran_exhibits_build and cm.exhibit_version == "11"
					and storage:get_string("exhibit_plaque_version") == "11"
					and core.get_node({ x = 195, y = 5, z = 13 }).name == "air",
					tostring(ran_exhibits_build) .. " " .. tostring(cm.exhibit_version) .. " " .. core.get_node({ x = 195, y = 5, z = 13 }).name)

				-- BUG-01 & BUG-05: offline discovery-only player exports stably, offline pretest-only player appears in /class.
				local bob_obj = core.get_player_by_name("bf_bob")
				cm.answer_clue("bf_bob", "copper", 2)
				cm.answer_clue("bf_bob", "iron", 1)
				local bob_pid = cm.record("bf_bob").id
				for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, bob_obj) end

				local alice_obj = core.get_player_by_name("bf_alice")
				local all_items = content.assessment.items
				cm.offer_test("bf_alice", "pre", "full")
				submit_form(alice_obj, "crystalminer:test", { start = "Start" })
				for _, it in ipairs(all_items) do
					submit_form(alice_obj, "crystalminer:test", { ["opt_" .. it.answer] = "x" })
				end
				for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, alice_obj) end

				local bf_rows = cm.class_rows()
				local bf_recs = cm.all_records()
				local bf_fs = cm.class_formspec(bf_rows, bf_recs, "all")
				local _, bf_fnames = cm.export(core.get_worldpath(), "bf_selftest")
				local bf_df = io.open(core.get_worldpath() .. "/" .. bf_fnames.discoveries, "r")
				local bf_dcsv = bf_df and bf_df:read("*a") or ""
				if bf_df then bf_df:close() end
				check("BUG-01: offline discovery-only player exports discoveries with stable participant ID",
					bf_dcsv:find(bob_pid .. ",copper\n", 1, true) ~= nil
					and bf_dcsv:find(bob_pid .. ",iron\n", 1, true) ~= nil
					and bf_dcsv:find("bf_bob", 1, true) == nil
					and cm.record("bf_bob").id == bob_pid)
				-- R2-02: /cleardata bf_bob confirm persists tombstone so /exportdata does not resurrect bf_bob.
				for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, bob_obj) end
				local r202_clr = core.registered_chatcommands.cleardata.func("bf_teacher", "bf_bob confirm")
				local _, r202_fnames = cm.export(core.get_worldpath(), "r2_02_selftest")
				local r202_df = io.open(core.get_worldpath() .. "/" .. r202_fnames.discoveries, "r")
				local r202_dcsv = r202_df and r202_df:read("*a") or ""
				if r202_df then r202_df:close() end
				check("R2-02: /exportdata does not resurrect /cleardata-deleted discovery student",
					r202_clr == true and storage:get_string("assess:bf_bob") == ""
					and cm.all_records()["bf_bob"] == nil
					and r202_dcsv:find(bob_pid, 1, true) == nil)
				check("BUG-05: offline pretest-only learner appears in /class student table",
					bf_fs:find(",bf_alice,", 1, true) ~= nil)

				-- BUG-27: on_leaveplayer preserves unexpired AI tutor cooldown across reconnect.
				local cd_obj = core.get_player_by_name("bf_cd")
				local cd_ok1 = cm.tutor.T.try_start(cm.tutor.limits, "bf_cd", cm.tutor.now())
				cm.tutor.T.finish(cm.tutor.limits, "bf_cd")
				for _, cb in ipairs(core.registered_on_leaveplayers) do pcall(cb, cd_obj) end
				local cd_ok2 = cm.tutor.T.try_start(cm.tutor.limits, "bf_cd", cm.tutor.now())
				check("BUG-27: on_leaveplayer preserves unexpired AI tutor cooldown across reconnect",
					cd_ok1 == true and cd_ok2 == false)

				-- R2-03: double placement before crystalminer:predict_count reverts extra block and keeps symmetry.
				local sc_l = live("square_court")
				local sc_r = sc_l.region
				clear_region_box(sc_r)
				cm.progress("bf_miner").tier = 2
				cm.progress("bf_miner").predicted = {}
				local r203_p1 = { x = sc_r.min[1] + 2, y = sc_r.min[2], z = sc_r.min[3] + 4 }
				local r203_p2 = { x = sc_r.min[1] + 3, y = sc_r.min[2], z = sc_r.min[3] + 6 }
				place_as(m_obj, r203_p1, "crystalminer:red")
				place_as(m_obj, r203_p2, "crystalminer:blue")
				local r203_reverted = core.get_node(r203_p2).name == "air"
				submit_form(m_obj, "crystalminer:predict_count", { n_8 = "8" })
				local _, r203_det = cm.analyse(sc_l)
				check("R2-03: extra placement during pending predict_count reverts to air and preserves symmetry",
					r203_reverted and count_in(sc_r, "crystalminer:red") == 8
					and count_in(sc_r, "crystalminer:blue") == 0 and r203_det and r203_det.symbol == "4/mmm")
				clear_region_box(sc_r)

				-- R2-04: /cleardata closes active crystalminer:test and unblocks protected-form commands.
				cm.progress("bf_miner").tier = 0
				core.registered_chatcommands.pretest.func("bf_miner", "")
				submit_form(m_obj, "crystalminer:test", { start = "Start" })
				local r204_open_before = cm.window_open("bf_miner") == "crystalminer:test"
				local r204_closes_before = bf_ctx.closes
				local r204_clr = core.registered_chatcommands.cleardata.func("bf_teacher", "bf_miner confirm")
				local r204_closed_by_clr = bf_ctx.closes > r204_closes_before and cm.window_open("bf_miner") == nil
				local r204_map_ok = core.registered_chatcommands.map.func("bf_miner", "")
				core.close_formspec("bf_miner", "")
				check("R2-04: /cleardata closes active crystalminer:test and clears window_open",
					r204_open_before and r204_clr == true
					and r204_closed_by_clr and r204_map_ok == true
					and cm.window_open("bf_miner") == nil)

				-- R2-05: /showcase clears pre-existing region blocks and resets /byhand before stamping.
				local r205_r = mp_l.region
				clear_region_box(r205_r)
				local r205_stray = { x = r205_r.min[1] + 1, y = r205_r.min[2] + 4, z = r205_r.min[3] + 1 }
				cm.progress("bf_miner").tier = 1
				core.registered_chatcommands.predict.func("bf_miner", "off")
				core.registered_chatcommands.byhand.func("bf_miner", "")
				place_as(m_obj, r205_stray, "crystalminer:cyan")
				local r205_bh_before = cm.byhand["bf_miner"] ~= nil
				core.registered_chatcommands.showcase.func("bf_teacher", "mirror_plaza")
				local _, r205_det = cm.analyse(mp_l)
				check("R2-05: /showcase clears stray blocks, resets /byhand, and produces exact region symmetry",
					r205_bh_before and core.get_node(r205_stray).name == "air"
					and cm.byhand["bf_miner"] == nil and r205_det and r205_det.symbol == "m")
				clear_region_box(r205_r)

				-- R2-08: guided tour Stop 6 (crystal_museum) stays active inside Gallery 3 and ends when leaving it.
				core.registered_chatcommands.tour.func("bf_tour", "")
				for _ = 1, 5 do core.registered_chatcommands.tour.func("bf_tour", "next") end
				step_mod_globalsteps(0.6)
				local r208_inside = cm.tour_state["bf_tour"] ~= nil and cm.tour_state["bf_tour"].i == 6
				t_obj:set_pos({ x = 0, y = 1, z = 70 }) -- walk into Portal Hall
				step_mod_globalsteps(0.6)
				local r208_left_walk = cm.tour_state["bf_tour"] == nil
				core.registered_chatcommands.tour.func("bf_tour", "")
				for _ = 1, 5 do core.registered_chatcommands.tour.func("bf_tour", "next") end
				cm.teleport("bf_tour", "foyer")
				local r208_left_tp = cm.tour_state["bf_tour"] == nil
				check("R2-08: guided tour Stop 6 stays active inside Gallery 3 and ends on walk/teleport out",
					r208_inside and r208_left_walk and r208_left_tp)

				-- R2-10: teleport(name, "symmetry_gate") synchronously sets current_area and fires on_area.
				cm.teleport("bf_pad", "foyer")
				cm.progress("bf_pad").guided = {}
				cm.teleport("bf_pad", "symmetry_gate")
				check("R2-10: teleport(name, 'symmetry_gate') synchronously updates current_area and fires on_area",
					cm.current_area["bf_pad"] == content.gate.id
					and (cm.progress("bf_pad").guided or {}).symmetry_gate == true)

				-- R2-16: offline /settier evicts progress_cache and on_levelled leaves no records entry.
				ensure_auth("bf_off_tier", { interact = true, shout = true })
				local r216_ok = core.registered_chatcommands.settier.func("bf_teacher", "4 bf_off_tier")
				local r216_no_rec = cm.all_records()["bf_off_tier"] == nil
				storage:set_string("progress:bf_off_tier", core.serialize({ tier = 2, answered = {}, challenge = 1 }))
				local r216_evicted = cm.progress("bf_off_tier").tier == 2
				check("R2-16: offline /settier evicts progress_cache and leaves no offline records entry",
					r216_ok == true and r216_no_rec and r216_evicted)

				-- Stage 2: 6-room offline exhibit balance (MgMn4O8-0, SrTiO3, CaTiO3 each x2, 0 HTTP).
				do
					local s2_players = {}
					for n = 1, 6 do
						local e = cm.exhibit_dynamic_records[n]
						e.record, e.fingerprint, e.previous_fingerprint, e.state = nil, nil, nil, "empty"
						s2_players["s2_ex" .. n] = make_mock_player("s2_ex" .. n, { x = 0, y = 1, z = 70 })
					end
					with_players(s2_players, function()
						for n = 1, 6 do
							cm.exhibit_enter("s2_ex" .. n, "exhibit_" .. n, s2_players["s2_ex" .. n])
						end
					end)
					local counts = {}
					for n = 1, 6 do
						local rec = cm.exhibit_dynamic_records[n].record
						local nm = rec and rec.name or "nil"
						counts[nm] = (counts[nm] or 0) + 1
					end
					check("Stage2 [exhibit balance]: 6 offline rooms load MgMn4O8-0, SrTiO3, CaTiO3 each x2 with 0 HTTP",
						counts["MgMn4O8-0"] == 2 and counts["SrTiO3"] == 2 and counts["CaTiO3"] == 2
						and (not http_spy or http_spy.count() == 0),
						string.format("MgMn4O8-0=%d SrTiO3=%d CaTiO3=%d http=%d",
							counts["MgMn4O8-0"] or 0, counts["SrTiO3"] or 0, counts["CaTiO3"] or 0,
							http_spy and http_spy.count() or 0))
				end

				-- Stage 2: Mystery Lab /whatsymmetry pre-solve withholding (zero 4/m leak) & post-solve unlock.
				do
					local ml_l = live("mystery_lab")
					local ml_r = ml_l.region
					clear_region_box(ml_r)
					local ml_p = make_mock_player("s2_mystery", { x = ml_r.min[1] + 2, y = ml_r.min[2], z = ml_r.min[3] + 2 })
					with_players({ s2_mystery = ml_p }, function(mctx)
						local mp = cm.progress("s2_mystery")
						mp.tier = 4
						mp.answered = {}
						cm.save_progress("s2_mystery")
						core.registered_chatcommands.predict.func("s2_mystery", "off")
						place_as(ml_p, { x = ml_r.min[1] + 3, y = ml_r.min[2] + 2, z = ml_r.min[3] + 5 }, "crystalminer:cyan")
						place_as(ml_p, { x = ml_r.min[1] + 3, y = ml_r.min[2] + 2, z = ml_r.min[3] + 6 }, "crystalminer:red")
						mctx.chats["s2_mystery"] = {}
						core.registered_chatcommands.whatsymmetry.func("s2_mystery", "")
						local pre_txt = table.concat(mctx.chats["s2_mystery"] or {}, " ")
						local secret = ml_l.area.hidden
						local pre_no_leak = pre_txt:lower():find(secret, 1, true) == nil and pre_txt:find("/quiz", 1, true) ~= nil
						mp.answered["mystery_lab.4.0"] = true
						cm.save_progress("s2_mystery")
						mctx.chats["s2_mystery"] = {}
						core.registered_chatcommands.whatsymmetry.func("s2_mystery", "")
						local post_txt = table.concat(mctx.chats["s2_mystery"] or {}, " ")
						local post_unlock = post_txt:find(secret, 1, true) ~= nil
						check("Stage2 [mystery_lab /whatsymmetry]: withholds hidden symbol before mystery_lab.4.0 and unlocks after",
							pre_no_leak and post_unlock,
							string.format("pre=%s | post=%s", pre_txt:sub(1, 90), post_txt:sub(1, 90)))
					end)
					clear_region_box(ml_r)
				end

				-- Stage 2: Hedge Maze anti-cheat courtyard relocation to alternating South/North outer gates.
				do
					local mz_p = make_mock_player("s2_mazer", { x = -101, y = cm.GROUND_Y + 1, z = 25 })
					with_players({ s2_mazer = mz_p }, function()
						local ok1, _, g1 = cm.start_maze_run("s2_mazer")
						local p1 = mz_p:get_pos()
						local out1 = p1.x == -101 and p1.y == cm.GROUND_Y + 1 and (p1.z == 7 or p1.z == 43)
						mz_p:set_pos({ x = -101, y = cm.GROUND_Y + 1, z = 25 })
						local ok2, _, g2 = cm.start_maze_run("s2_mazer")
						local p2 = mz_p:get_pos()
						local out2 = p2.x == -101 and p2.y == cm.GROUND_Y + 1 and (p2.z == 7 or p2.z == 43) and p2.z ~= p1.z
						check("Stage2 [maze anti-cheat]: courtyard start teleports to alternating South/North outer gates",
							ok1 == true and ok2 == true and out1 and out2 and g1 ~= nil and g2 ~= nil,
							string.format("p1=(%d,%d,%d) p2=(%d,%d,%d)", p1.x, p1.y, p1.z, p2.x, p2.y, p2.z))
					end)
				end

				-- Stage 2: Mine Hub pit closure (x=143..151, y=-19, z=-81..-73) & live 3D BFS walkability.
				do
					core.load_area({ x = 131, y = -20, z = -85 }, { x = 153, y = -12, z = -67 })
					local pit_holes = {}
					for x = 143, 151 do
						for z = -81, -73 do
							local fn = core.get_node({ x = x, y = -19, z = z }).name
							if fn == "air" or fn == "ignore" then
								pit_holes[#pit_holes + 1] = x .. "," .. z .. "=" .. fn
							end
						end
					end
					local function walkable(x, y, z)
						local fl = core.get_node({ x = x, y = y - 1, z = z }).name
						local f1 = core.get_node({ x = x, y = y, z = z }).name
						local f2 = core.get_node({ x = x, y = y + 1, z = z }).name
						return fl ~= "air" and fl ~= "ignore" and f1 == "air" and f2 == "air"
					end
					local seen, q, qh = {}, {}, 1
					local function key3(x, y, z) return x .. "," .. y .. "," .. z end
					if walkable(143, -18, -76) then
						seen[key3(143, -18, -76)] = true
						q[1] = { 143, -18, -76 }
					end
					local reached_elev, reached_west, reached_stair = false, false, false
					while qh <= #q do
						local cur = q[qh]; qh = qh + 1
						local cx, cy, cz = cur[1], cur[2], cur[3]
						if cx == 146 and cy == -18 and cz == -76 then reached_elev = true end
						if cx == 132 and cy == -18 and cz >= -78 and cz <= -74 then reached_west = true end
						if cy >= -16 then reached_stair = true end
						for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
							local nx, nz = cx + d[1], cz + d[2]
							if nx >= 132 and nx <= 152 and nz >= -84 and nz <= -68 then
								for dy = -1, 1 do
									local ny = cy + dy
									if ny >= -18 and ny <= -14 then
										local k = key3(nx, ny, nz)
										if not seen[k] and walkable(nx, ny, nz) then
											-- Step-up clearance: head room at cy + 2 above current cell when climbing.
											local step_ok = (dy <= 0) or (core.get_node({ x = cx, y = cy + 2, z = cz }).name == "air")
											if step_ok then
												seen[k] = true
												q[#q + 1] = { nx, ny, nz }
											end
										end
									end
								end
							end
						end
					end
					check("Stage2 [mine hub pit]: floor x=143..151,y=-19,z=-81..-73 closed and 3D BFS walkable (Mohs -> elevator, west exit, stairs)",
						#pit_holes == 0 and reached_elev and reached_west and reached_stair,
						string.format("holes=%s elev=%s west=%s stair=%s visited=%d",
							table.concat(pit_holes, ";"), tostring(reached_elev), tostring(reached_west),
							tostring(reached_stair), #q))
				end
			end)
		end)
	end

	-- Round 2 regressions (WORLD_VERSION 30): periodic symmetry markers, specimen vitrine wiring
	-- (gypsum / olivine / amber), Synchrotron lectern clearance, door broad-face & transformFX
	-- alignment, Bragg impossible-peak guard, and compact_header Close button.
	do
		-- 1. All 7 non-P1 periodic worlds emit non-cell symmetry markers (axes/mirrors) alongside cells.
		local periodic_worlds = {
			"screw_hall", "glide_hall", "spiral_tower",
			"mirror_tiles", "glide_tiles", "pinwheel_tiles", "weave_tiles",
		}
		local bad_periodic = {}
		for _, wid in ipairs(periodic_worlds) do
			local reg = live(wid) and live(wid).region
			local cells, axes, mirrors = 0, 0, 0
			if reg then
				for _, d in ipairs(cm.E.dots(reg)) do
					if d.kind == "cells" then cells = cells + 1
					elseif d.kind == "axes" then axes = axes + 1
					elseif d.kind == "mirrors" then mirrors = mirrors + 1
					end
				end
			end
			if cells == 0 or (axes + mirrors) == 0 then
				bad_periodic[#bad_periodic + 1] = string.format("%s(c=%d,a=%d,m=%d)", wid, cells, axes, mirrors)
			end
		end
		check("R2 [periodic markers]: all 7 non-P1 periodic worlds emit axes/mirrors alongside cells",
			#bad_periodic == 0, table.concat(bad_periodic, ", "))

		-- 2. Specimen resolution (gypsum 2/m, olivine mmm, amber amorphous) + live vitrine/monument wiring.
		local I = cm.INTERACTIONS
		local sp_gyp = I.resolve_specimen("gypsum")
		local sp_oli = I.resolve_specimen("olivine")
		local sp_amb = I.resolve_specimen("amber")
		local spec_ok = sp_gyp and sp_gyp.id == "gypsum" and sp_gyp.point_group == "2/m"
			and sp_oli and sp_oli.id == "olivine" and sp_oli.point_group == "mmm"
			and sp_amb and sp_amb.id == "amber" and sp_amb.system == "Amorphous (mineraloid)"
		check("R2 [specimens]: gypsum (2/m), olivine (mmm), and amber (Amorphous mineraloid) resolve directly",
			spec_ok == true,
			string.format("gyp=%s/%s oli=%s/%s amb=%s/%s",
				tostring(sp_gyp and sp_gyp.id), tostring(sp_gyp and sp_gyp.point_group),
				tostring(sp_oli and sp_oli.id), tostring(sp_oli and sp_oli.point_group),
				tostring(sp_amb and sp_amb.id), tostring(sp_amb and sp_amb.system)))

		local function check_live_specimen(pos, expected_id)
			core.load_area({ x = pos.x - 1, y = pos.y - 1, z = pos.z - 1 },
				{ x = pos.x + 1, y = pos.y + 1, z = pos.z + 1 })
			local m = core.get_meta(pos)
			return m:get_string("interact") == "specimen" and m:get_string("specimen") == expected_id,
				core.get_node(pos).name .. ":" .. m:get_string("interact") .. "/" .. m:get_string("specimen")
		end
		local gyp_ok, gyp_d = check_live_specimen({ x = 506, y = cm.GROUND_Y + 2, z = 510 }, "gypsum")
		local oli_ok, oli_d = check_live_specimen({ x = 826, y = cm.GROUND_Y + 2, z = 506 }, "olivine")
		local amb_ok, amb_d = check_live_specimen({ x = 0, y = cm.GROUND_Y + 3, z = 118 }, "amber")
		check("R2 [vitrines]: monoclinic_cube (gypsum), orthorhombic_cube (olivine), North Promenade (0,118) (amber) wired live",
			gyp_ok and oli_ok and amb_ok,
			string.format("gyp=%s oli=%s amb=%s", gyp_d, oli_d, amb_d))

		-- 3. Synchrotron lectern at (3, 1, 154) has clear air above & in front (facing west -> x=2).
		core.load_area({ x = 1, y = cm.GROUND_Y, z = 152 }, { x = 5, y = cm.GROUND_Y + 4, z = 156 })
		local lec_n = core.get_node({ x = 3, y = cm.GROUND_Y + 1, z = 154 }).name
		local lec_above = core.get_node({ x = 3, y = cm.GROUND_Y + 2, z = 154 }).name
		local lec_front1 = core.get_node({ x = 2, y = cm.GROUND_Y + 1, z = 154 }).name
		local lec_front2 = core.get_node({ x = 2, y = cm.GROUND_Y + 2, z = 154 }).name
		check("R2 [synchrotron lectern]: (3,1,154) is lectern with clear air above and in front",
			lec_n == "crystalminer:lectern" and lec_above == "air" and lec_front1 == "air" and lec_front2 == "air",
			string.format("node=%s above=%s front=%s/%s", lec_n, lec_above, lec_front1, lec_front2))

		-- 4. doors.lua OPEN broad face uses door_top/bottom.png and CLOSED uses ^[transformFX.
		local door_bad = {}
		for _, half in ipairs({ "bottom", "top" }) do
			local tile = "crystalminer_door_" .. half .. ".png"
			local tile_fx = tile .. "^[transformFX"
			local closed = core.registered_nodes["crystalminer:door_" .. half]
			local opened = core.registered_nodes["crystalminer:door_" .. half .. "_open"]
			if not (closed and closed.tiles and closed.tiles[5] == tile_fx and closed.tiles[6] == tile) then
				door_bad[#door_bad + 1] = half .. "_closed"
			end
			if not (opened and opened.tiles and opened.tiles[3] == tile and opened.tiles[4] == tile_fx) then
				door_bad[#door_bad + 1] = half .. "_open"
			end
		end
		check("R2 [doors]: OPEN broad faces use door_top/bottom.png and CLOSED uses ^[transformFX",
			#door_bad == 0, table.concat(door_bad, ", "))

		-- 5. Bragg impossible reflection (n*lambda > 2*d) never reports match = true, and UI.compact_header exposes Close.
		local imp_ev = I.bragg_eval(0.5, 45.0, 1.54, 1)
		local UI_mod = cm.load("ui_theme")
		local hdr_fs = UI_mod.compact_header(10, "Quick Check", "Sub")
		check("R2 [bragg & ui]: impossible Bragg peak has possible=false/match=false and compact_header has Close button_exit",
			imp_ev.possible == false and imp_ev.match == false and hdr_fs:find("button_exit[", 1, true) ~= nil,
			string.format("possible=%s match=%s close=%s", tostring(imp_ev.possible), tostring(imp_ev.match),
				tostring(hdr_fs:find("button_exit[", 1, true) ~= nil)))
	end

	local out = io.open(core.get_worldpath() .. "/crystalminer_selftest.txt", "w")
	out:write(table.concat(results, "\n") .. "\n" .. (failures == 0 and "PASS" or ("FAILURES " .. failures)) .. "\n")
	out:close()
	core.request_shutdown()
end

-- A visitor who joins while the world is being built: the engine emerges the map around them in
-- requests of its own, at the same time as the build's. With several emerge threads (Luanti picks
-- up to 4 for a singlenode map) such a request could still be generating part of the museum when
-- the build ran, and then overwrote it.
-- Like a client, it asks for one block at a time, nearest first, while the build's requests are
-- still queued.
local visitor_blocks = {}
for bx = -7, 7 do
	for bz = -7, 7 do
		for _, by in ipairs({ -2, 2 }) do visitor_blocks[#visitor_blocks + 1] = { x = bx, y = by, z = bz } end
	end
end
table.sort(visitor_blocks, function(a, b) return a.x * a.x + a.y * a.y + a.z * a.z < b.x * b.x + b.y * b.y + b.z * b.z end)
local visitor_next = 1
-- The visitor arrives once this share of the build's blocks has come back: then its requests can
-- start a chunk of the museum that the build is still waiting for (with 4 emerge threads and no
-- retries, this cut the museum's north-east chunk in 2 of 12 runs).
local VISITOR_AFTER = tonumber(core.settings:get("crystalminer.selftest_visitor_after") or "") or 0.8
core.register_globalstep(function()
	local st = cm.emerge_stats
	if not st or not st.total then return end
	local done = 0
	for k, v in pairs(st) do if type(k) == "number" then done = done + v end end
	if done < VISITOR_AFTER * st.total then return end
	for _ = 1, 400 do
		local b = visitor_blocks[visitor_next]
		if not b then return end
		visitor_next = visitor_next + 1
		local p = { x = b.x * 16, y = b.y * 16, z = b.z * 16 - 44 }
		core.emerge_area(p, p)
	end
end)

cm.when_exhibits_ready(function()
	-- Signs placed while the world was built are stored in the map until a player comes near.
	-- Keep the places the checks look at loaded, so their signs wake up as they would for a player.
	local spots = { { x = 0, y = 5, z = -30 } }
	for _, bx in ipairs({ -45, -25, 0, 35 }) do spots[#spots + 1] = { x = bx, y = 10, z = cm.lobby.Z1 } end
	for _, d in ipairs(cm.G.displays(content.gate.at)) do spots[#spots + 1] = { x = d.look_at.x, y = 7, z = -30 } end
	spots[#spots + 1] = { x = cm.PAD_BUILD.x - 2, y = 4, z = cm.PAD_BUILD.z }
	spots[#spots + 1] = { x = 40, y = 9, z = -49 }   -- Prism's billboard
	-- So are the plaques over the six exhibit portals in the Portal Hall.
	for _, p in ipairs(cm.exhibit_portals or {}) do spots[#spots + 1] = { x = p.pos.x > 0 and 57 or -57, y = 3, z = p.pos.z } end
	-- The hologram plaques in Gallery 2 are signs too.
	for _, c in ipairs(cm.hologram_centres or {}) do spots[#spots + 1] = { x = c.x, y = 2, z = c.z - 2 } end
	for _, live in ipairs(cm.regions) do
		local pl = cm.D.plaza(live.region)
		spots[#spots + 1] = { x = pl.arrive.x, y = 8, z = pl.arch_z }
	end
	for _, p in ipairs(cm.npc_places or {}) do
		spots[#spots + 1] = { x = p.x, y = p.y, z = p.z }
	end
	for _, p in ipairs(spots) do core.forceload_block(p, true) end
	-- Explicitly emerge wild Highlands/Forest terrain, SW Continent Junction Plaza (Cartographer Vera + waystone),
	-- and the Mirror Plaza <-> Twofold Yard Crystal Avenue span (x=468..492, z=400 + lamp at 473,4,397)
	-- before running checks so live mapgen_terrain assertions never race with async emerge threads.
	local emerge_boxes = {
		{ { x = 216, y = 0, z = -288 }, { x = 248, y = 56, z = -256 } },
		{ { x = 472, y = -2, z = 472 }, { x = 488, y = 8, z = 488 } },
		{ { x = 464, y = -2, z = 392 }, { x = 496, y = 8, z = 408 } },
	}
	local pending_emerges = #emerge_boxes
	local started_run = false
	local function start_after_emerge()
		if started_run then return end
		started_run = true
		core.after(4, function()
			local ok, err = pcall(run)
			if not ok then
				local out = io.open(core.get_worldpath() .. "/crystalminer_selftest.txt", "w")
				out:write("ERROR " .. tostring(err) .. "\n")
				out:close()
				core.request_shutdown()
			end
		end)
	end
	for _, eb in ipairs(emerge_boxes) do
		local done_box = false
		core.emerge_area(eb[1], eb[2], function(_, _, calls_remaining)
			if calls_remaining == 0 and not done_box then
				done_box = true
				pending_emerges = pending_emerges - 1
				if pending_emerges == 0 then start_after_emerge() end
			end
		end)
	end
end)
