-- Random and built-in structure loading for the six permanent crystal exhibit portals.

local deps = ...
local cm = crystalminer
local modpath = core.get_modpath("crystalminer")
local http = (type(deps) == "table" and deps.http) or cm.http
local storage = (type(deps) == "table" and deps.storage) or cm.storage
local function load_shared(file)
	if cm.load then return cm.load(file) end
	return dofile(modpath .. "/" .. file)
end

local elements = cm.exhibit_elements or load_shared("exhibit_elements.lua")
local decor = cm.decor or cm.D or load_shared("decor.lua")
local baked = cm.exhibit_data or load_shared("exhibit_data.lua")
cm.exhibit_elements = elements
cm.decor = decor
cm.exhibit_data = baked

local pipeline = cm.exhibit_live_pipeline or loadfile(modpath .. "/exhibit_live.lua")(elements)
local rooms = cm.exhibit_rooms
local notice = cm.exhibit_notice
cm.exhibit_live_pipeline = pipeline
cm.exhibit_changed = cm.exhibit_changed or {}

local baked_by_md5 = {}
for _, item in ipairs(baked) do
	if item.md5 then baked_by_md5[item.md5] = true end
end

local function room_for_id(id)
	for _, room in ipairs(rooms) do if room.id == id then return room end end
end

local function room_for_slot(slot)
	for _, room in ipairs(rooms) do if room.number == slot then return room end end
end

local function copy_room(room)
	return { min = { room.min[1], room.min[2], room.min[3] }, size = { room.size[1], room.size[2], room.size[3] } }
end

local function load_records()
	local encoded = storage and storage:get_string("dynamic_exhibits") or ""
	if encoded == "" then return {} end
	local ok, value = pcall(core.deserialize, encoded, true)
	return ok and type(value) == "table" and value or {}
end

local old_records = load_records()
local records = {}
for _, room in ipairs(rooms) do
	local old
	for _, entry in ipairs(old_records) do if type(entry) == "table" and entry.slot == room.number then old = entry end end
	records[room.number] = old or { slot = room.number, state = "empty" }
	records[room.number].room = copy_room(room)
	records[room.number].state = records[room.number].state == "ready" and records[room.number].record and "ready" or "empty"
end
cm.exhibit_dynamic_records = records

local function save_records()
	if not storage then return end
	local saved = {}
	for _, entry in ipairs(records) do
		saved[#saved + 1] = {
			slot = entry.slot, state = entry.state, room = entry.room, record = entry.record,
			fingerprint = entry.fingerprint, previous_fingerprint = entry.previous_fingerprint,
			fallback_index = entry.fallback_index, gen = entry.gen, built_version = entry.built_version,
		}
	end
	storage:set_string("dynamic_exhibits", core.serialize(saved))
end
cm.exhibit_live_save = save_records

local function say(name, message)
	if cm.say then cm.say(name, message, "#FFD700") else core.chat_send_player(name, message) end
end

local function display_name(record)
	if type(record) == "table" and type(record.name) == "string" and #record.name <= 24 and not record.name:find("%s") then
		return record.name
	end
	return type(record) == "table" and record.formula or "Crystal structure"
end

local function room_max(room)
	return cm.exhibit_room_max(room)
end

local function inside(room, pos)
	if not pos then return false end
	return pos.x >= room.min[1] and pos.x < room.min[1] + room.size[1]
		and pos.y >= room.min[2] and pos.y < room.min[2] + room.size[2]
		and pos.z >= room.min[3] and pos.z < room.min[3] + room.size[3]
end

local function occupied(room, except)
	for _, player in ipairs(core.get_connected_players and core.get_connected_players() or {}) do
		if player:get_player_name() ~= except and inside(room, player:get_pos()) then return true end
	end
	return false
end
cm.exhibit_room_occupied = occupied

local function clear_signs(room)
	local maxp = room_max(room)
	local centre = { x = (room.min[1] + maxp[1]) / 2, y = (room.min[2] + maxp[2]) / 2, z = (room.min[3] + maxp[3]) / 2 }
	for _, object in ipairs(core.get_objects_inside_radius(centre, 35)) do
		local entity, pos = object:get_luaentity(), object:get_pos()
		if entity and entity.name == "crystalminer:sign" and inside(room, pos) then object:remove() end
	end
end

local function clear_contents(room)
	local maxp = room_max(room)
	if cm.load_region then cm.load_region(room) end
	clear_signs(room)
	if cm.fill_fast then
		cm.fill_fast(room.min[1] + 1, maxp[1] - 1, room.min[2] + 1, maxp[2] - 1, room.min[3] + 1, maxp[3] - 1, "air")
	else
		cm.fill(room.min[1] + 1, maxp[1] - 1, room.min[2] + 1, maxp[2] - 1, room.min[3] + 1, maxp[3] - 1, "air")
	end
end

local function is_baked_record(record)
	return type(record) == "table" and record.md5 ~= nil and baked_by_md5[record.md5] == true
end

local function plaque_text(record, offline)
	local l = type(record) == "table" and type(record.lattice) == "table" and record.lattice or {}
	local a, b, c = tonumber(l.a) or 0, tonumber(l.b) or 0, tonumber(l.c) or 0
	local alpha, beta, gamma = tonumber(l.alpha) or 90, tonumber(l.beta) or 90, tonumber(l.gamma) or 90
	local sites = tonumber(record.sites) or #(record.atoms or {})
	local short_id = tostring(record.id or "unknown"):sub(1, 8)
	local source = (offline or is_baked_record(record))
		and "Source: MPContribs (CC BY 4.0, offline sample)"
		or "Source: MPContribs (CC BY 4.0)"
	return string.format("# %s\n## %s\ncell a %.2f b %.2f c %.2f A\nangles %.2f %.2f %.2f deg\n%d atoms\nMaterials Project record %s\n%s\nAtoms: Jmol colours. White lines: bonds. Orange: unit cell.",
		display_name(record), record.formula or "", a, b, c, alpha, beta, gamma, sites, short_id, source)
end
cm.exhibit_plaque_text = plaque_text

local function ready_data(entry, record)
	local room = room_for_id("exhibit_" .. entry.slot)
	local model = { x = room.min[1] + 9, y = 2, z = room.min[3] + 10 }
	return { room = room, model = model, record = record,
		live = { area = { id = room.id, tier = 0 }, dots = pipeline.dots(record, model) } }
end

local function empty_data(entry)
	local room = room_for_id("exhibit_" .. entry.slot)
	return { room = room, live = { area = { id = room.id, tier = 0 }, dots = {} } }
end

local ready_vm_buf = {}

local function expected_podium_gen(entry)
	return (cm.exhibit_version or "") .. ":" .. tostring(entry.gen or 0)
end

local function build_ready(entry, record, offline)
	local room = room_for_id("exhibit_" .. entry.slot)
	local model = { x = room.min[1] + 9, y = 2, z = room.min[3] + 10 }
	local fp = pipeline.footprint(record)
	local maxp = room_max(room)
	local plaque_x = model.x + math.floor((fp[1] - 1) / 2)
	local ex_ver = cm.exhibit_version or ""
	clear_contents(room)
	-- Advance generation before placing shell/panel signs so synchronous on_activate validation accepts them.
	entry.gen = (entry.gen or 0) + 1
	entry.built_version = ex_ver
	cm.exhibit_build_shell(room, expected_podium_gen(entry))
	local decoration = {}
	local cx0, cx1 = model.x - 2, model.x + fp[1] + 1
	local cz0, cz1 = model.z - 2, model.z + fp[2] + 1
	local top_y = room.min[2] + room.size[2] - 3
	for i, c in ipairs({ { cx0, cz0 }, { cx1, cz0 }, { cx0, cz1 }, { cx1, cz1 } }) do
		for y = 1, top_y do decoration[#decoration + 1] = { x = c[1], y = y, z = c[2], n = "slate_pillar" } end
		decoration[#decoration + 1] = { x = c[1], y = top_y + 1, z = c[2], n = ({ "crystal_cyan", "crystal_purple", "crystal_pink", "crystal_cyan" })[i] }
	end
	local changed = {}
	local function note_changed(x, y, z) changed[x .. "," .. y .. "," .. z] = true end
	for z = model.z - 1, model.z + fp[2] do
		for x = model.x - 1, model.x + fp[1] do note_changed(x, model.y - 1, z) end
	end
	for _, p in ipairs(decoration) do note_changed(p.x, p.y, p.z) end
	for _, atom in ipairs(record.atoms) do
		note_changed(model.x + atom[1] - record.lo[1], model.y + atom[3] - record.lo[3], model.z + atom[2] - record.lo[2])
	end
	note_changed(plaque_x, 5, maxp[3])
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map(
			{ x = room.min[1], y = room.min[2], z = room.min[3] },
			{ x = maxp[1], y = maxp[2], z = maxp[3] }
		)
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local vdata = vm:get_data(ready_vm_buf)
		local cid_cache = {}
		local function cid(name)
			local id = cid_cache[name]
			if not id then id = core.get_content_id(name); cid_cache[name] = id end
			return id
		end
		local c_grid = cid("crystalminer:slate_grid")
		local c_slate = cid("crystalminer:slate")
		for z = model.z - 1, model.z + fp[2] do
			local vi = area:index(model.x - 1, model.y - 1, z)
			for _ = model.x - 1, model.x + fp[1] do
				vdata[vi] = c_grid
				vi = vi + 1
			end
		end
		for _, p in ipairs(decoration) do
			if area:contains(p.x, p.y, p.z) then
				vdata[area:index(p.x, p.y, p.z)] = cid("crystalminer:" .. p.n)
			end
		end
		for _, atom in ipairs(record.atoms) do
			local ax = model.x + atom[1] - record.lo[1]
			local ay = model.y + atom[3] - record.lo[3]
			local az = model.z + atom[2] - record.lo[2]
			if area:contains(ax, ay, az) then
				vdata[area:index(ax, ay, az)] = cid("crystalminer:atom_" .. (elements[atom[4]] and atom[4] or "grey"))
			end
		end
		if area:contains(plaque_x, 5, maxp[3]) then
			vdata[area:index(plaque_x, 5, maxp[3])] = c_slate
		end
		vm:set_data(vdata)
		vm:write_to_map(true)
	else
		cm.fill(model.x - 1, model.x + fp[1], model.y - 1, model.y - 1, model.z - 1, model.z + fp[2], "crystalminer:slate_grid")
		for _, p in ipairs(decoration) do core.set_node({ x = p.x, y = p.y, z = p.z }, { name = "crystalminer:" .. p.n }) end
		for _, atom in ipairs(record.atoms) do
			core.set_node({ x = model.x + atom[1] - record.lo[1], y = model.y + atom[3] - record.lo[3], z = model.z + atom[2] - record.lo[2] },
				{ name = "crystalminer:atom_" .. (elements[atom[4]] and atom[4] or "grey") })
		end
		core.set_node({ x = plaque_x, y = 5, z = maxp[3] }, { name = "crystalminer:slate" })
	end
	-- The only sign on the far wall; none stands in or beside the model. Each build gets a new
	-- generation and exhibit version, and signs of an older one remove themselves when they wake up.
	cm.SG.on_wall({ x = plaque_x, y = 5, z = maxp[3] }, "s", "panel", plaque_text(record, offline), nil,
		{ exhibit_room = room.id, exhibit_gen = entry.gen, exhibit_version = ex_ver })
	return ready_data(entry, record), changed
end

-- Signs stored in a room that nobody is near are asleep, so clear_signs cannot find them. When one
-- wakes up inside an exhibit room it removes itself unless it belongs to the room's current build.
local function validate_room_sign(self, sdata)
	local pos = self.object and self.object:get_pos()
	if type(sdata) ~= "table" or not pos then return true end
	for _, entry in ipairs(records) do
		local room = entry.room
		if room and inside(room, pos) then
			local opts = sdata.opts
			if opts and opts.exhibit_podium == entry.slot then
				return opts.exhibit_podium_gen == expected_podium_gen(entry)
			end
			if not (opts and opts.exhibit_room == "exhibit_" .. entry.slot
				and opts.exhibit_gen == entry.gen
				and opts.exhibit_version == (cm.exhibit_version or "")) then
				return false
			end
		end
	end
	return true
end

if cm.sign_validators then
	cm.sign_validators[#cm.sign_validators + 1] = validate_room_sign
else
	local def = core.registered_entities["crystalminer:sign"]
	local original = def and def.on_activate
	if original then
		def.on_activate = function(self, staticdata, ...)
			local ok, sdata = pcall(core.deserialize, staticdata or "", true)
			if ok and type(sdata) == "table" and not validate_room_sign(self, sdata) then
				self.object:remove()
				return
			end
			return original(self, staticdata, ...)
		end
	end
end

local function fingerprints_for(entry)
	return pipeline.exclusion_fingerprints(records, entry.previous_fingerprint, entry)
end
cm.exhibit_fingerprints_for = fingerprints_for

-- Live outbound MPContribs requests are OFF by default so offline / classroom installs make zero
-- external network calls unless an administrator explicitly enables crystalminer.live_exhibits = true.
local function live_exhibits_enabled()
	return core.settings and core.settings:get_bool("crystalminer.live_exhibits", false) or false
end

-- The key may sit in the game folder's .env file (git-ignored), as MP_API, MP_API_KEY, or
-- CRYSTALMINER_MP_API_KEY. Mod security (on by default) does not let a mod read the game folder, so
-- this works only with secure.enable_security = false; otherwise io.open fails inside pcall and the
-- setting or an environment variable is needed. The file is read once and its contents are never logged.
local env_key
do
	local ok, file = pcall(io.open, modpath .. "/../../.env", "r")
	if ok and file then
		for line in file:lines() do
			local name, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
			if name == "MP_API" or name == "MP_API_KEY" or name == "CRYSTALMINER_MP_API_KEY" then
				value = value:gsub("^[\"']", ""):gsub("[\"']$", "")
				if value ~= "" then env_key = value; break end
			end
		end
		file:close()
	end
end

local function trim(s)
	return type(s) == "string" and (s:match("^%s*(.-)%s*$")) or ""
end

-- Order: minetest.conf setting, CRYSTALMINER_MP_API_KEY, MP_API_KEY, MP_API, then .env file.
-- settings:get returns nil, not "", for a setting that was never set. Rejects control chars.
local function api_key()
	local candidates = {
		core.settings and core.settings:get("crystalminer.mp_api_key"),
		os.getenv("CRYSTALMINER_MP_API_KEY"),
		os.getenv("MP_API_KEY"),
		os.getenv("MP_API"),
		env_key,
	}
	for i = 1, 5 do
		local k = trim(candidates[i])
		if k ~= "" then
			if k:find("%c") then return nil end
			return k
		end
	end
	return nil
end

-- Keep the privileged HTTP API strictly local to this module; never expose it on _G.crystalminer.
local function http_available()
	return type(http) == "table" and type(http.fetch) == "function"
end

local DEFAULT_API_BASE = "https://contribs-api.materialsproject.org"

local function api_base()
	local raw = core.settings and core.settings:get("crystalminer.mp_api_url")
	local base = trim(raw)
	if base == "" then return DEFAULT_API_BASE end
	if base:find("%c") or not base:match("^https?://[^%s]+$") then return nil end
	return base:gsub("/+$", "")
end

local function fetch_json(url, key, callback)
	if not http_available() then callback(nil, "request failed"); return end
	http.fetch({ url = url, method = "GET", timeout = 20, extra_headers = { "X-API-KEY: " .. key } }, function(response)
		if not response or not response.succeeded or (response.code and response.code >= 400) then
			callback(nil, response and (response.timeout and "timeout" or "http error") or "request failed"); return
		end
		local ok, parsed = pcall(core.parse_json, response.data or "", nil, true)
		if not ok or type(parsed) ~= "table" then callback(nil, "bad JSON"); return end
		callback(parsed)
	end)
end

local function rejection_reason(err)
	if not err then return "rejected" end
	if err == "request failed" or err == "http error" then return "http error" end
	if err == "bad JSON" then return "bad JSON" end
	if err == "bad id" then return "bad id" end
	if err == "timeout" then return "timeout" end
	if err:find("bulk") then return "slab" end
	if err:find("atom count") then return "too many atoms" end
	if err:find("grid cell") then return "grid collision" end
	if err:find("disordered") then return "disorder" end
	if err:find("unknown element") then return "unknown element" end
	if err:find("footprint") then return "footprint" end
	if err:find("tall") then return "too tall" end
	if err:find("no bonds") then return "no bonds" end
	if err:find("dots") then return "too many dots" end
	return "rejected"
end

local function failure_message(stats)
	local reasons = {}
	for reason, count in pairs(stats.rejections) do reasons[#reasons + 1] = { reason, count } end
	table.sort(reasons, function(a, b) return a[1] < b[1] end)
	local text = {}
	for _, item in ipairs(reasons) do text[#text + 1] = item[2] .. " " .. item[1] end
	return "No suitable structure found" .. (#text > 0 and " (rejected: " .. table.concat(text, ", ") .. ")" or "")
end

local in_flight, last_entry, next_load_token = 0, {}, 0

local function add_waiter(entry, name, no_teleport)
	entry.waiters = entry.waiters or {}
	entry.waiter_no_teleport = entry.waiter_no_teleport or {}
	local found = false
	for _, existing in ipairs(entry.waiters) do
		if existing == name then found = true; break end
	end
	if not found then
		entry.waiters[#entry.waiters + 1] = name
		if no_teleport then entry.waiter_no_teleport[name] = true end
	elseif not no_teleport then
		-- Explicitly punching the portal upgrades a remote waiter to teleport on completion.
		entry.waiter_no_teleport[name] = nil
	end
end

local function update_notice(entry, stage, detail)
	entry.notice_stage, entry.notice_detail = stage, detail
	for _, waiter_name in ipairs(entry.waiters or {}) do notice.update(waiter_name, stage, detail) end
end

local function teleport_player(name, room, silent)
	local player = core.get_player_by_name(name)
	if not player then return end
	player:set_pos({ x = room.min[1] + 17, y = 1, z = room.min[3] + 2 })
	player:set_look_horizontal(0); player:set_look_vertical(0)
	if not silent and cm.sound then cm.sound("crystalminer_portal", name) end
end

local function in_museum_area(pos)
	if not pos then return false end
	local ground = cm.GROUND_Y or 0
	if pos.x >= -62 and pos.x <= 62 and pos.z >= -68 and pos.z <= 92
		and pos.y >= ground - 1 and pos.y <= ground + 25 then
		return true
	end
	for _, r in ipairs(rooms) do
		if inside(r, pos) then return true end
	end
	return false
end

local function is_solid_node(nname)
	if nname == "air" or nname == "ignore" then return false end
	local reg = core.registered_nodes
	local def = reg and reg[nname]
	return not def or def.walkable ~= false
end

local function relocate_overlapping_players(room, skip_names, changed)
	if cm.free_trapped_players and changed then
		cm.free_trapped_players(changed)
		return
	end
	local eps = 1e-4
	for _, player in ipairs(core.get_connected_players and core.get_connected_players() or {}) do
		local pname = player:get_player_name()
		local pos = player:get_pos()
		if not (skip_names and skip_names[pname]) and inside(room, pos) then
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
						if (changed and changed[x .. "," .. y .. "," .. z])
							or is_solid_node(core.get_node({ x = x, y = y, z = z }).name) then
							hit = true; break
						end
					end
					if hit then break end
				end
				if hit then break end
			end
			if hit then
				teleport_player(pname, room, true)
			end
		end
	end
end

local function should_auto_teleport(waiter_name, no_teleport_map)
	if no_teleport_map and no_teleport_map[waiter_name] then return false end
	local player = core.get_player_by_name(waiter_name)
	if not player then return false end
	if cm.is_protected_form and cm.window_open and cm.is_protected_form(cm.window_open(waiter_name)) then
		return false
	end
	local pos = player:get_pos()
	if pos and not in_museum_area(pos) then return false end
	return true
end

local function finish_load(entry, record, reason, offline)
	if not entry.loading_active then return end
	entry.loading_active = false
	entry.load_token = nil
	local waiters = entry.waiters or {}
	local no_teleport_map = entry.waiter_no_teleport or {}
	entry.waiters = {}
	entry.waiter_no_teleport = nil
	local was_live = entry.loading_live
	entry.loading_live = false
	if was_live then in_flight = math.max(0, in_flight - 1) end

	local built_record = nil
	local built_changed = nil
	local build_err = nil
	if record then
		local ok, err = pcall(function()
			local room_data, changed = build_ready(entry, record, offline)
			entry.record = record
			entry.fingerprint = pipeline.fingerprint(record)
			entry.room_data = room_data
			built_record = record
			built_changed = changed
			for _, callback in ipairs(cm.exhibit_changed) do
				local cb_ok, cb_err = pcall(callback, entry.slot, record)
				if not cb_ok and core.log then
					core.log("warning", "[crystalminer] exhibit_changed callback error: " .. tostring(cb_err))
				end
			end
		end)
		if not ok then
			build_err = err
			if core.log then
				core.log("warning", "[crystalminer] exhibit build error in slot " .. tostring(entry.slot) .. ": " .. tostring(err))
			end
		end
	end

	entry.state = entry.record and "ready" or "empty"
	if not entry.record then entry.room_data = empty_data(entry) end
	pcall(save_records)

	local effective_reason = reason
	if build_err and not effective_reason then
		effective_reason = "Could not build the structure"
	end

	local teleport_set = {}
	if entry.record and entry.room_data and entry.room_data.room then
		for _, waiter_name in ipairs(waiters) do
			if should_auto_teleport(waiter_name, no_teleport_map) then
				teleport_set[waiter_name] = true
			end
		end
	end
	if built_record and entry.room_data and entry.room_data.room then
		pcall(relocate_overlapping_players, entry.room_data.room, teleport_set, built_changed)
	end

	local network = effective_reason == nil or effective_reason:find("^No suitable") ~= nil
	for _, waiter_name in ipairs(waiters) do
		if effective_reason then
			local why = network and "Could not load a new structure" or effective_reason
			if built_record then say(waiter_name, why .. "; showing " .. display_name(built_record) .. ".")
			else say(waiter_name, why .. "; keeping the current structure.") end
			notice.finish(waiter_name, false, nil, entry.slot,
				built_record and (why .. "; showing " .. display_name(built_record)) or (why .. "; keeping the current structure"))
		else
			if offline then
				say(waiter_name, "Offline mode: showing built-in crystal " .. display_name(built_record) .. " (MPContribs, CC BY 4.0).")
			end
			notice.finish(waiter_name, true, display_name(built_record), entry.slot)
		end
		if entry.record and entry.room_data and entry.room_data.room then
			if teleport_set[waiter_name] then
				teleport_player(waiter_name, entry.room_data.room)
			elseif core.get_player_by_name(waiter_name) then
				say(waiter_name, "Exhibit " .. entry.slot .. " is ready (" .. display_name(entry.record)
					.. "). Punch its portal or use /goto exhibit_" .. entry.slot .. " when you're ready.")
			end
		end
	end
end

--- Offline choice among the baked records: first one not similar to what the other rooms show.
local function fallback(entry)
	local excluded = fingerprints_for(entry)
	local start = entry.fallback_index or (((entry.slot or 1) - 1) % #baked)
	for offset = 0, #baked - 1 do
		local index = (start + offset) % #baked + 1
		local record = baked[index]
		if not pipeline.similar(record, excluded) then
			if offset == 0 then entry.fallback_index = index end
			return record
		end
	end
	-- Six rooms but only three baked records (two of them perovskites): the pool runs out. A room must
	-- never stay empty, so choose the least-shown baked structure across rooms that this room is not
	-- already showing, breaking ties by cursor / slot offset.
	local counts = {}
	for _, other in ipairs(records) do
		local md5 = other.record and other.record.md5
		if md5 then counts[md5] = (counts[md5] or 0) + 1 end
	end
	local best_record, best_index, best_offset, best_count = nil, nil, nil, math.huge
	for offset = 0, #baked - 1 do
		local index = (start + offset) % #baked + 1
		local record = baked[index]
		if not (entry.record and entry.record.md5 == record.md5) then
			local c = counts[record.md5] or 0
			if c < best_count then
				best_record, best_index, best_offset, best_count = record, index, offset, c
			end
		end
	end
	if best_record then
		if best_offset == 0 then entry.fallback_index = best_index end
		return best_record
	end
	return baked[1]
end

local function request_structure(entry, token)
	local function active()
		return entry.loading_active and entry.load_token == token
	end
	if not live_exhibits_enabled() then
		finish_load(entry, fallback(entry), nil, true)
		return
	end
	local base = api_base()
	if not base then
		finish_load(entry, fallback(entry), "Live structures are off: invalid crystalminer.mp_api_url setting", true); return
	end
	local key = api_key()
	if not http_available() then
		finish_load(entry, fallback(entry), "Live structures are off: add crystalminer to secure.http_mods in minetest.conf and restart", true); return
	end
	if not key then
		finish_load(entry, fallback(entry), "Live structures are off: no valid Materials Project key (set crystalminer.mp_api_key in minetest.conf)", true); return
	end
	local stats = { lists = 0, details = 0, tried_ids = {}, tried_elements = {}, rejections = {}, started = os.time(),
		network_errors = 0 }
	local names = {}
	for element in pairs(elements) do names[#names + 1] = element end
	local function reject(err) local reason = rejection_reason(err); stats.rejections[reason] = (stats.rejections[reason] or 0) + 1 end
	local function failed()
		if not active() then return end
		finish_load(entry, fallback(entry), failure_message(stats), true)
	end
	-- With no network, a wrong key or the API down, every request fails the same way: stop after
	-- three failures in a row instead of sending up to 90 requests for each room load.
	local function network_down(err)
		if err ~= "request failed" and err ~= "http error" and err ~= "timeout" then return false end
		stats.network_errors = stats.network_errors + 1
		if stats.network_errors >= 3 then failed(); return true end
		return false
	end
	local function safe_step(fn)
		if not active() then return end
		local ok, err = pcall(fn)
		if not ok then
			if core.log then
				core.log("warning", "[crystalminer] live exhibit loader error: " .. tostring(err))
			end
			if active() then finish_load(entry, fallback(entry), "Could not load a new structure", true) end
		end
	end
	local function next_list()
		if not active() then return end
		if stats.lists >= 30 or stats.details >= 60 or os.time() - stats.started >= 60 then failed(); return end
		local choices = {}
		for _, element in ipairs(names) do if not stats.tried_elements[element] then choices[#choices + 1] = element end end
		if #choices == 0 then failed(); return end
		local element = choices[math.random(#choices)]; stats.tried_elements[element] = true; stats.lists = stats.lists + 1
		update_notice(entry, "searching", "Searching list " .. stats.lists .. " of up to 30")
		fetch_json(base .. "/structures/?name__icontains=" .. element .. "&_limit=100&_fields=id,name", key, function(list, err)
			safe_step(function()
				if not active() then return end
				if not list then reject(err); if network_down(err) then return end next_list(); return end
				stats.network_errors = 0
				list = list.data or list
				if type(list) ~= "table" then reject("bad JSON"); next_list(); return end
				for i = #list, 2, -1 do local j = math.random(i); list[i], list[j] = list[j], list[i] end
				local ok_filter, candidates, similar = pcall(pipeline.filter_name_candidates, list, fingerprints_for(entry), stats.tried_ids)
				if not ok_filter or type(candidates) ~= "table" then reject("bad JSON"); next_list(); return end
				for _, item in ipairs(list) do if type(item) == "table" and item.id then stats.tried_ids[item.id] = true end end
				for _ = 1, (similar or 0) do reject("similar") end
				local function next_detail(index)
					if not active() then return end
					if index > math.min(3, #candidates) then next_list(); return end
					if stats.details >= 60 or os.time() - stats.started >= 60 then failed(); return end
					local candidate = candidates[index]
					local cid = type(candidate) == "table" and candidate.id or nil
					if type(cid) ~= "string" or not cid:match("^[%w_%-]+$") then
						reject("bad id"); next_detail(index + 1); return
					end
					stats.details = stats.details + 1
					update_notice(entry, "checking", "Checking record " .. stats.details .. " of up to 60")
					fetch_json(base .. "/structures/" .. cid .. "/?_fields=id,name,md5,lattice,sites", key, function(raw, detail_err)
						safe_step(function()
							if not active() then return end
							if not raw then reject(detail_err); if network_down(detail_err) then return end next_detail(index + 1); return end
							stats.network_errors = 0
							local ok_prep, prepared, prepare_err = pcall(pipeline.prepare, raw)
							if not ok_prep then reject("bad JSON"); next_detail(index + 1); return end
							if not prepared then reject(prepare_err); next_detail(index + 1); return end
							local duplicate = false
							for _, old in ipairs(records) do if old.record and old.record.md5 == raw.md5 then duplicate = true end end
							for _, old in ipairs(baked) do if old.md5 == raw.md5 then duplicate = true end end
							if duplicate then reject("duplicate"); next_detail(index + 1); return end
							local ok_sim, is_sim = pcall(pipeline.similar, raw, fingerprints_for(entry))
							if not ok_sim then reject("bad JSON"); next_detail(index + 1); return end
							if is_sim then reject("similar"); next_detail(index + 1); return end
							update_notice(entry, "building", "Building the exhibit room...")
							finish_load(entry, prepared, nil, false); return
						end)
					end)
				end
				next_detail(1)
			end)
		end)
	end
	safe_step(next_list)
end

local function start_load(entry, player_name, no_teleport)
	entry.state, entry.last_player = "loading", player_name
	add_waiter(entry, player_name, no_teleport)
	if not entry.loading_active then
		next_load_token = next_load_token + 1
		local token = next_load_token
		entry.load_token = token
		entry.loading_active = true
		entry.loading_live = live_exhibits_enabled()
		if entry.loading_live then in_flight = in_flight + 1 end
		notice.begin(player_name, entry.slot)
		entry.previous_fingerprint = entry.record and (entry.fingerprint or pipeline.fingerprint(entry.record)) or entry.previous_fingerprint
		request_structure(entry, token)
		if entry.loading_active and entry.load_token == token and core.after then
			core.after(70, function()
				if entry.loading_active and entry.load_token == token then
					finish_load(entry, fallback(entry), "The request timed out", true)
				end
			end)
		end
	else
		notice.join(player_name, entry.slot, { stage = entry.notice_stage or "searching", detail = entry.notice_detail })
		say(player_name, no_teleport
			and "This exhibit is already loading; you will be notified when it is ready."
			or "This exhibit is already loading; you will enter when it is ready.")
	end
	if entry.loading_active then save_records() end
end

local function now_seconds()
	if core.get_us_time then return core.get_us_time() / 1000000 end
	return os.time()
end

local function enter(name, id, player)
	local room = room_for_id(id)
	if not room then return false end
	local entry = records[room.number]
	local now = now_seconds()
	if last_entry[name] and now - last_entry[name] < 2 then say(name, "Please try again in a moment."); return true end
	last_entry[name] = now
	local current_player = core.get_player_by_name(name) or player
	local ppos = current_player and current_player.get_pos and current_player:get_pos()
	-- Already-ready rooms are entered directly without discarding what Gallery 2's hologram shows,
	-- and remain viewable even while two live HTTP fetches are running elsewhere.
	if entry.state == "ready" and entry.record then
		if ppos and inside(room, ppos) then
			say(name, "You are already in Exhibit " .. room.number .. " (" .. display_name(entry.record) .. "). Punch the refresh pedestal or use /nextexhibit for another crystal.")
			return true
		end
		say(name, "This room is showing " .. display_name(entry.record) .. ". Punch the refresh pedestal or use /nextexhibit for another crystal.")
		teleport_player(name, room)
		return true
	end
	if entry.state == "loading" then
		if in_flight >= 2 and not entry.loading_active then say(name, "Please try again in a moment."); return true end
		add_waiter(entry, name)
		notice.join(name, entry.slot, { stage = entry.notice_stage or "searching", detail = entry.notice_detail })
		say(name, "This exhibit is loading; you will enter when it is ready."); return true
	end
	if live_exhibits_enabled() and in_flight >= 2 then say(name, "Please try again in a moment."); return true end
	say(name, live_exhibits_enabled() and "Loading a random crystal structure..." or "Preparing a built-in crystal structure...")
	start_load(entry, name)
	return true
end
cm.exhibit_enter = enter
cm.exhibit_live_enter = enter

local function reload_room(name, slot)
	local player = core.get_player_by_name(name)
	local ppos = player and player:get_pos()
	local room
	if slot then
		room = room_for_slot(slot)
	elseif ppos then
		for _, r in ipairs(rooms) do
			if inside(r, ppos) then room = r; break end
		end
	end
	if not room then
		return false, "Stand inside an exhibit room (or pass a room number 1-6 as a teacher)."
	end
	local remote = (slot ~= nil) and not (ppos and inside(room, ppos))
	local entry = records[room.number]
	if entry.state == "loading" then
		add_waiter(entry, name, remote)
		notice.join(name, entry.slot, { stage = entry.notice_stage or "searching", detail = entry.notice_detail })
		return true, "This exhibit is already loading."
	end
	local now = now_seconds()
	if last_entry[name] and now - last_entry[name] < 2 then
		return false, "Please try again in a moment."
	end
	if occupied(room, name) then
		return false, "Another visitor is exploring Exhibit " .. room.number .. "; wait until they leave before loading another crystal."
	end
	if live_exhibits_enabled() and in_flight >= 2 then
		return false, "Please try again in a moment."
	end
	last_entry[name] = now
	say(name, live_exhibits_enabled() and "Loading another crystal structure..." or "Preparing the next built-in crystal structure...")
	start_load(entry, name, remote)
	return true
end
cm.exhibit_reload = reload_room

local function install(entry)
	if entry.record then entry.room_data = ready_data(entry, entry.record) else entry.room_data = empty_data(entry) end
end
for _, entry in ipairs(records) do install(entry) end
cm.when_exhibits_ready(function()
	local rebuilt = false
	for _, entry in ipairs(records) do
		if entry.record and (cm.exhibit_rebuilt or entry.built_version ~= cm.exhibit_version or not entry.gen) then
			entry.room_data = build_ready(entry, entry.record, is_baked_record(entry.record))
			rebuilt = true
		end
	end
	if rebuilt then save_records() end
end)

local old_live_at = cm.exhibit_live_at
cm.exhibit_live_at = function(pos)
	for _, entry in ipairs(records) do
		local room = entry.room_data and entry.room_data.room
		if room and pos.x >= room.min[1] - 1 and pos.x < room.min[1] + room.size[1] + 1
			and pos.y >= room.min[2] - 1 and pos.y < room.min[2] + room.size[2] + 1
			and pos.z >= room.min[3] - 1 and pos.z < room.min[3] + room.size[3] + 1 then return entry.room_data.live end
	end
	return old_live_at and old_live_at(pos)
end

local function list(name)
	for _, room in ipairs(rooms) do
		local entry = records[room.number]
		say(name, "Exhibit " .. room.number .. ": " .. (entry.record and (display_name(entry.record) .. " (" .. (entry.record.formula or "") .. ")") or entry.state))
	end
end

core.register_chatcommand("exhibit", {
	params = "list", description = "List the current crystal exhibits (teachers; also accepts 'next [1-6]')", privs = { teacher = true },
	func = function(name, param)
		local trimmed = param:trim()
		if trimmed == "list" then list(name); return true end
		local next_arg = trimmed:match("^next%s*(.*)$")
		if next_arg then
			local slot = next_arg ~= "" and tonumber(next_arg) or nil
			if next_arg ~= "" and (not slot or slot < 1 or slot > #rooms or math.floor(slot) ~= slot) then
				return false, "Usage: /exhibit next [1-" .. #rooms .. "]"
			end
			return reload_room(name, slot)
		end
		return false, "Usage: /exhibit list"
	end,
})

core.register_chatcommand("nextexhibit", {
	params = "", description = "Load another crystal structure in the exhibit room you are visiting",
	func = function(name)
		return reload_room(name, nil)
	end,
})

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	last_entry[name] = nil
	for _, entry in ipairs(records) do
		if entry.waiters then
			for i = #entry.waiters, 1, -1 do
				if entry.waiters[i] == name then table.remove(entry.waiters, i) end
			end
		end
		if entry.waiter_no_teleport then
			entry.waiter_no_teleport[name] = nil
		end
	end
end)

table.insert(cm.on_teleport, function(name, id, player)
	if id:match("^exhibit_%d+$") then return enter(name, id, player) and "handled" or false end
end)

cm.exhibit_in_flight = function() return in_flight end
