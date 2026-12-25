-- Gallery 2 holograms for the current records in the six exhibit rooms.

local deps = ...
local cm = crystalminer
local modpath = core.get_modpath("crystalminer")
local storage = (type(deps) == "table" and deps.storage) or cm.storage
local function load_shared(file)
	if cm.load then return cm.load(file) end
	return dofile(modpath .. "/" .. file)
end

local layout = cm.gallery2_layout or load_shared("gallery2_layout.lua")
local elements = cm.exhibit_elements or load_shared("exhibit_elements.lua")
cm.exhibit_elements = elements
local logic = loadfile(modpath .. "/hologram_logic.lua")(elements, layout)
local E = cm.E
local records = cm.exhibit_dynamic_records
cm.hologram_logic = logic
cm.hologram_generations = {}

-- A plaque carries the generation it was made in; one from an older generation removes itself when
-- it wakes up (signs.lua). The generations are kept in mod storage across restarts.
local function save_generations()
	if not storage then return end
	storage:set_string("hologram_generations", core.serialize(cm.hologram_generations))
end
do
	local raw = storage and storage:get_string("hologram_generations") or ""
	local ok, saved = false, nil
	if raw ~= "" then ok, saved = pcall(core.deserialize, raw, true) end
	for n = 1, 6 do cm.hologram_generations[n] = ok and type(saved) == "table" and tonumber(saved[n]) or 1 end
end

local CENTRES = layout.pedestals.centres
local OLD_CENTRES = {
	{ x = -45, z = 28 }, { x = -31, z = 28 },
	{ x = -45, z = 40 }, { x = -31, z = 40 },
	{ x = -45, z = 52 }, { x = -31, z = 52 },
}
cm.hologram_centres = CENTRES
cm.gallery2_layout = layout

local function plaque_text(n, record)
	if not record then return "# Exhibit " .. n .. "\nNo structure yet. Visit exhibit room " .. n .. "." end
	local l = type(record.lattice) == "table" and record.lattice or {}
	local a, b, c = tonumber(l.a) or 0, tonumber(l.b) or 0, tonumber(l.c) or 0
	local sites = tonumber(record.sites) or #(record.atoms or {})
	local short_id = tostring(record.id or "unknown"):sub(1, 8)
	return string.format("# Exhibit %d: %s\ncell %.2f / %.2f / %.2f A\n%d atoms\nMaterials Project record %s\n1:%.1f of room model",
		n, record.name or record.formula or "Crystal structure", a, b, c, sites, short_id,
		1 / logic.scale(record))
end
cm.hologram_plaque_text = plaque_text

if cm.sign_validators then
	cm.sign_validators[#cm.sign_validators + 1] = function(_, sdata)
		if type(sdata) == "table" and sdata.opts and sdata.opts.holo_pedestal then
			local generation = cm.hologram_generations and cm.hologram_generations[sdata.opts.holo_pedestal]
			if generation ~= sdata.opts.holo_gen then return false end
		end
		return true
	end
end

local function clear_plaque(n)
	local c = CENTRES[n]
	for _, object in ipairs(core.get_objects_inside_radius({ x = c.x, y = 2, z = c.z - 2 }, 4)) do
		local entity = object:get_luaentity()
		if entity and entity.name == "crystalminer:sign" and entity.data and entity.data.opts
			and entity.data.opts.holo_pedestal == n then object:remove() end
	end
end

local function refresh_plaque(n, record, skip_node)
	local c = CENTRES[n]
	if cm.load_region then cm.load_region({ min = { c.x - 1, 1, c.z - 3 }, size = { 3, 3, 3 } }) end
	clear_plaque(n)
	if not skip_node then
		core.set_node({ x = c.x, y = 2, z = c.z - 2 }, { name = "crystalminer:stone_brick" })
	end
	cm.SG.on_wall({ x = c.x, y = 1.6, z = c.z - 2 }, "s", "plaque", plaque_text(n, record), nil,
		{ holo_pedestal = n, holo_gen = cm.hologram_generations[n] })
end

local function collect_pedestal(n, out)
	local c = CENTRES[n]
	local box = { min = { c.x - 2, 0, c.z - 3 }, size = { 5, 4, 5 } }
	if cm.load_region then cm.load_region(box) end
	for x = c.x - 2, c.x + 2 do
		for z = c.z - 2, c.z + 2 do
			out[#out + 1] = { x = x, y = 1, z = z, name = "crystalminer:slate" }
			out[#out + 1] = { x = x, y = 2, z = z, name = "crystalminer:stone_brick" }
		end
	end
	out[#out + 1] = { x = c.x, y = 2, z = c.z, name = "crystalminer:lamp" }
	-- Remove the old manual controls from worlds built by hologram migration v1.
	out[#out + 1] = { x = c.x - 1, y = 1, z = c.z - 3, name = "air" }
	out[#out + 1] = { x = c.x + 1, y = 1, z = c.z - 3, name = "air" }
end

local function write_pedestal_batch(batch)
	if #batch == 0 then return end
	if cm.write_batch then
		cm.write_batch(batch)
		return
	end
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local x0, y0, z0 = batch[1].x, batch[1].y, batch[1].z
		local x1, y1, z1 = x0, y0, z0
		for i = 2, #batch do
			local p = batch[i]
			if p.x < x0 then x0 = p.x elseif p.x > x1 then x1 = p.x end
			if p.y < y0 then y0 = p.y elseif p.y > y1 then y1 = p.y end
			if p.z < z0 then z0 = p.z elseif p.z > z1 then z1 = p.z end
		end
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data()
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data() or nil
		local cid_cache = {}
		for _, p in ipairs(batch) do
			local cid = cid_cache[p.name]
			if not cid then cid = core.get_content_id(p.name); cid_cache[p.name] = cid end
			local vi = area:index(p.x, p.y, p.z)
			data[vi] = cid
			if p2data then p2data[vi] = 0 end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for _, p in ipairs(batch) do
			core.set_node({ x = p.x, y = p.y, z = p.z }, { name = p.name })
		end
	end
end

local function build_all()
	local batch = {}
	for n = 1, 6 do
		cm.hologram_generations[n] = cm.hologram_generations[n] or 1
		collect_pedestal(n, batch)
	end
	write_pedestal_batch(batch)
	for n = 1, 6 do
		refresh_plaque(n, records[n] and records[n].record, true)
	end
	save_generations()
end

local function clear_old_pedestals()
	for _, c in ipairs(OLD_CENTRES) do
		for x = c.x - 2, c.x + 2 do for z = c.z - 3, c.z + 2 do
			for y = 1, 3 do core.set_node({ x = x, y = y, z = z }, { name = "air" }) end
		end end
		for _, object in ipairs(core.get_objects_inside_radius({ x = c.x, y = 2, z = c.z - 2 }, 5)) do
			local entity, pos = object:get_luaentity(), object:get_pos()
			if entity and entity.name == "crystalminer:sign" and pos
				and pos.x >= c.x - 3 and pos.x <= c.x + 3 and pos.z >= c.z - 4 and pos.z <= c.z + 1 then object:remove() end
		end
	end
end

local points_cache = {} -- slot -> { gen = generation, record = record, tiers = { [tier] = points } }

local function cached_points(n, record, centre, tier)
	local gen = cm.hologram_generations[n]
	local slot_cache = points_cache[n]
	if not slot_cache or slot_cache.gen ~= gen or slot_cache.record ~= record then
		slot_cache = { gen = gen, record = record, tiers = {} }
		points_cache[n] = slot_cache
	end
	local pts = slot_cache.tiers[tier]
	if not pts then
		pts = logic.points(record, centre, tier)
		slot_cache.tiers[tier] = pts
	end
	return pts
end

local function bump_generations()
	for n = 1, 6 do cm.hologram_generations[n] = (cm.hologram_generations[n] or 1) + 1 end
	points_cache = {}
	save_generations()
end

local MAX_TRIES = 150
local function emerge_gallery(done)
	local minp, maxp = { x = -49, y = 0, z = 25 }, { x = -27, y = 4, z = 54 }
	if not core.emerge_area then done(true); return end
	local nx = math.floor(maxp.x / 16) - math.floor(minp.x / 16) + 1
	local ny = math.floor(maxp.y / 16) - math.floor(minp.y / 16) + 1
	local nz = math.floor(maxp.z / 16) - math.floor(minp.z / 16) + 1
	local pending, failed, finished = nx * ny * nz, false, false
	local function request(p1, p2, tries)
		core.emerge_area(p1, p2, function(blockpos, action, calls_remaining)
			if finished then return end
			local bad = action == core.EMERGE_CANCELLED or action == core.EMERGE_ERRORED
			if bad and tries < MAX_TRIES and blockpos then
				local p = { x = blockpos.x * 16, y = blockpos.y * 16, z = blockpos.z * 16 }
				core.after(0.2, function() request(p, p, tries + 1) end)
				return
			end
			if bad then failed = true end
			pending = pending - 1
			if pending == 0 or (pending < 0 and (calls_remaining == nil or calls_remaining == 0)) then
				finished = true
				done(not failed)
			end
		end)
	end
	request(minp, maxp, 1)
end
cm.hologram_emerge_gallery = emerge_gallery

-- Remove any obsolete rotor entities left by the earlier hologram implementation.
core.register_entity("crystalminer:holo_rotor", {
	on_activate = function(self) self.object:remove() end,
})
core.register_alias("crystalminer:holo_left", "air")
core.register_alias("crystalminer:holo_right", "air")

local function changed(n, record)
	cm.hologram_generations[n] = (cm.hologram_generations[n] or 0) + 1
	points_cache[n] = nil
	save_generations()
	refresh_plaque(n, record)
end
cm.exhibit_changed = cm.exhibit_changed or {}
cm.exhibit_changed[#cm.exhibit_changed + 1] = changed

local function marker_def(point, name)
	local spread = point.spread or 0
	local minpos = { x = point.pos.x - spread, y = point.pos.y - spread, z = point.pos.z - spread }
	local maxpos = { x = point.pos.x + spread, y = point.pos.y + spread, z = point.pos.z + spread }
	local velocity = { x = 0, y = point.kind == "atoms" and -logic.ATOM_FALL_SPEED or 0, z = 0 }
	return {
		amount = point.amount, time = 0, minpos = minpos, maxpos = maxpos, minvel = velocity, maxvel = velocity,
		minacc = { x = 0, y = 0, z = 0 }, maxacc = { x = 0, y = 0, z = 0 },
		minexptime = point.exptime, maxexptime = point.exptime,
		minsize = point.size, maxsize = point.size,
		texture = "crystalminer_dot.png^[colorize:" .. point.colour .. ":255", glow = 14, playername = name,
	}
end

local function scanner_def(point, name)
	return marker_def({ pos = point, colour = "#FFFFFF", kind = "atoms", spread = 0, size = 3.2,
		amount = logic.ATOM_AMOUNT, exptime = logic.ATOM_EXPTIME }, name)
end

local viewers = {}
local function delete_state(state, name)
	for _, id in ipairs(state.ids or {}) do cm.marker_api.delete(id, name) end
	if state.scanner then cm.marker_api.delete(state.scanner, name) end
end

local function add_point(point, name)
	local id = cm.marker_api.add(marker_def(point, name))
	return E.spawner_ok(id) and id or nil
end

local function add_all(state, name)
	for _, point in ipairs(state.points) do
		local id = add_point(point, name)
		if id then state.ids[#state.ids + 1] = id end
	end
end

local function start_scan(viewer, n, points, tier)
	viewer[n] = { points = points, index = 0, ids = {}, mode = "scan", tier = tier,
		generation = cm.hologram_generations[n] }
end

local function step_player(player)
	local name = player:get_player_name()
	local player_pos = player:get_pos()
	local states = viewers[name]
	local showing = states ~= nil and next(states) ~= nil
	-- Check Gallery 2 visibility before computing distances and sorting pedestals for players globally.
	if not logic.visible(player_pos, showing) then
		if showing then
			for n, state in pairs(states) do delete_state(state, name); states[n] = nil end
			viewers[name] = nil
		end
		return
	end
	states = states or {}; viewers[name] = states
	local additions, resends = 0, 0
	local order = {}
	for n, c in ipairs(CENTRES) do
		local dx, dz = player_pos.x - c.x, player_pos.z - c.z
		order[#order + 1] = { n = n, distance = math.sqrt(dx * dx + dz * dz) }
	end
	table.sort(order, function(a, b) return a.distance < b.distance end)
	for _, item in ipairs(order) do
		local n, distance = item.n, item.distance
		local entry, c = records[n], CENTRES[n]
		local record, state = entry and entry.record, states[n]
		local visible = record and logic.visible(player_pos, state ~= nil)
		if not visible then
			if state then delete_state(state, name); states[n] = nil end
		else
			local centre = { x = c.x, y = logic.HOVER_BASE, z = c.z }
			local tier = logic.lod(distance, state and state.tier)
			if not state then
				start_scan(states, n, cached_points(n, record, centre, tier), tier)
			elseif state.tier ~= tier then
				if resends < 2 then
					delete_state(state, name)
					states[n] = { points = cached_points(n, record, centre, tier), index = 0, ids = {}, mode = "full",
						tier = tier, generation = cm.hologram_generations[n] }
					add_all(states[n], name); resends = resends + 1
				end
			elseif state.generation ~= cm.hologram_generations[n] then
				if resends < 2 then
					delete_state(state, name); states[n] = nil
					start_scan(states, n, cached_points(n, record, centre, tier), tier); resends = resends + 1
				end
			elseif state.mode == "scan" and additions < 60 then
				local count = logic.reveal_count(#state.points, state.index, 60 - additions)
				for _ = 1, count do
					state.index = state.index + 1
					local id = add_point(state.points[state.index], name)
					if id then state.ids[#state.ids + 1] = id end
				end
				additions = additions + count
				if state.index > 0 then
					if state.scanner then
						cm.marker_api.delete(state.scanner, name)
						state.scanner = nil
					end
					if state.index < #state.points then
						local sid = cm.marker_api.add(scanner_def(state.points[state.index].pos, name))
						state.scanner = E.spawner_ok(sid) and sid or nil
					end
				end
				if state.index >= #state.points then
					if state.scanner then cm.marker_api.delete(state.scanner, name); state.scanner = nil end
					state.mode = "full"
				end
			end
		end
	end
end

local timer = 0
core.register_globalstep(function(dtime)
	timer = timer + dtime
	if timer < 0.2 then return end
	timer = 0
	for _, player in ipairs(core.get_connected_players()) do step_player(player) end
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	for _, state in pairs(viewers[name] or {}) do delete_state(state, name) end
	viewers[name] = nil
end)

cm.hologram_viewers = viewers
cm.hologram_step_player = step_player

table.insert(cm.on_build, function()
	build_all()
	if storage then storage:set_string("hologram_version", "3") end
end)
cm.when_ready(function()
	local stamp = storage and storage:get_string("hologram_version") or ""
	if stamp == "3" then
		for n = 1, 6 do changed(n, records[n] and records[n].record) end
		return
	end
	-- Versions 1 and 2 used the old centres (and version 1 also had manual buttons). Clear only
	-- those footprints, bump plaque generations so sleeping signs reject themselves, then build the
	-- new layout.
	emerge_gallery(function(ok)
		if ok then clear_old_pedestals(); bump_generations(); build_all(); if storage then storage:set_string("hologram_version", "3") end end
	end)
end)
