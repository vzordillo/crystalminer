-- Static shells and portals for the six random crystal exhibits.

local deps = ...
local cm = crystalminer
local modpath = core.get_modpath("crystalminer")
local storage = (type(deps) == "table" and deps.storage) or cm.storage
local function load_shared(file)
	if cm.load then return cm.load(file) end
	return dofile(modpath .. "/" .. file)
end

local data = cm.exhibit_data or load_shared("exhibit_data.lua")
local elements = cm.exhibit_elements or load_shared("exhibit_elements.lua")
local structures = load_shared("exhibit_structures.lua")
cm.exhibit_data = data
cm.exhibit_elements = elements

local EXHIBIT_VERSION = "11"
cm.exhibit_version = EXHIBIT_VERSION
cm.exhibit_rebuilt = false
local exhibit_ready, callbacks = false, {}

local function mark_ready()
	if exhibit_ready then return end
	exhibit_ready = true
	for _, f in ipairs(callbacks) do f() end
	callbacks = {}
end

cm.when_exhibits_ready = function(f)
	if exhibit_ready then f() else callbacks[#callbacks + 1] = f end
end

cm.exhibit_atom_node = function(element) return structures.atom_node(element, elements) end

for _, colour in ipairs({ "red", "purple", "lime", "orange", "light_blue", "grey" }) do
	cm.scenery("atom_" .. colour, "Rounded exhibit atom", "crystalminer_" .. colour .. ".png", {
		drawtype = "mesh", mesh = "crystalminer_atom.obj", paramtype = "light", sunlight_propagates = true,
		selection_box = { type = "fixed", fixed = { -0.5, -0.5, -0.5, 0.5, 0.5, 0.5 } },
		collision_box = { type = "fixed", fixed = { -0.5, -0.5, -0.5, 0.5, 0.5, 0.5 } },
	})
end
for element in pairs(elements) do
	cm.scenery("atom_" .. element, "Rounded exhibit atom", "crystalminer_atom_" .. element .. ".png", {
		drawtype = "mesh", mesh = "crystalminer_atom.obj", paramtype = "light", sunlight_propagates = true,
		selection_box = { type = "fixed", fixed = { -0.5, -0.5, -0.5, 0.5, 0.5, 0.5 } },
		collision_box = { type = "fixed", fixed = { -0.5, -0.5, -0.5, 0.5, 0.5, 0.5 } },
	})
end

local function use_exhibit_refresh(pos, _, user)
	if not user or not user:is_player() then return end
	local slot = core.get_meta(pos):get_int("slot")
	if slot >= 1 and cm.exhibit_reload then
		local pname = user:get_player_name()
		local ok, msg = cm.exhibit_reload(pname, slot)
		if not ok and msg and cm.say then cm.say(pname, msg, "#FFFF60") end
	end
end

cm.scenery("exhibit_refresh", "Load another crystal structure", "crystalminer_border_4.png", {
	light_source = 8,
	on_punch = use_exhibit_refresh,
	on_rightclick = use_exhibit_refresh,
})

local ROOMS = {
	{ id = "exhibit_1", number = 1, portal = { x = -59, z = 65 }, wall_x = -58, face = "e", min = { -280, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_2", number = 2, portal = { x = 59, z = 65 }, wall_x = 58, face = "w", min = { 230, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_3", number = 3, portal = { x = -59, z = 75 }, wall_x = -58, face = "e", min = { -230, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_4", number = 4, portal = { x = 59, z = 75 }, wall_x = 58, face = "w", min = { 180, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_5", number = 5, portal = { x = -59, z = 85 }, wall_x = -58, face = "e", min = { -330, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_6", number = 6, portal = { x = 59, z = 85 }, wall_x = 58, face = "w", min = { 280, -1, -20 }, size = { 35, 32, 35 } },
}
cm.exhibit_rooms = ROOMS

local function room_max(room)
	return { room.min[1] + room.size[1] - 1, room.min[2] + room.size[2] - 1, room.min[3] + room.size[3] - 1 }
end

local function clear_box(box)
	local maxp = { box.min[1] + box.size[1] - 1, box.min[2] + box.size[2] - 1, box.min[3] + box.size[3] - 1 }
	cm.load_region(box)
	local centre = { x = (box.min[1] + maxp[1]) / 2, y = (box.min[2] + maxp[2]) / 2, z = (box.min[3] + maxp[3]) / 2 }
	for _, object in ipairs(core.get_objects_inside_radius(centre, 60)) do
		local entity, pos = object:get_luaentity(), object:get_pos()
		if entity and entity.name == "crystalminer:sign" and pos.x >= box.min[1] and pos.x <= maxp[1]
			and pos.y >= box.min[2] and pos.y <= maxp[2] and pos.z >= box.min[3] and pos.z <= maxp[3] then object:remove() end
	end
	if cm.fill_fast then
		cm.fill_fast(box.min[1], maxp[1], box.min[2], maxp[2], box.min[3], maxp[3], "air")
	else
		cm.fill(box.min[1], maxp[1], box.min[2], maxp[2], box.min[3], maxp[3], "air")
	end
end

-- The plaque over each hall portal carries a generation tag tied to EXHIBIT_VERSION. Signs from
-- earlier versions sleep in unloaded blocks, where no code can find them when a new plaque is placed,
-- and would show through behind it. Any sign at a plaque spot without the current tag removes itself
-- when it wakes up (see sign validator below).
local PLAQUE_GEN = EXHIBIT_VERSION
local function plaque_pos(room)
	return { x = room.wall_x + (room.face == "e" and 0.52 or -0.52), y = 3, z = room.portal.z }
end

local function place_portal_plaque(room)
	for _, object in ipairs(core.get_objects_inside_radius(plaque_pos(room), 3)) do
		local entity = object:get_luaentity()
		if entity and entity.name == "crystalminer:sign" then object:remove() end
	end
	cm.SG.on_wall({ x = room.wall_x, y = 3, z = room.portal.z }, room.face, "plaque",
		"# Crystal Structures\n## Exhibit " .. room.number .. "\nReal crystal structure\nMPContribs (CC BY 4.0)", nil,
		{ exhibit_portal = room.number, exhibit_portal_gen = PLAQUE_GEN })
end

local function build_side_portal(room)
	local z, x, wall = room.portal.z, room.portal.x, room.wall_x
	if cm.load_region then
		local x0 = math.min(x, wall) - 1
		local x1 = math.max(x, wall) + 1
		cm.load_region({ min = { x0, 0, z - 2 }, size = { x1 - x0 + 1, 7, 5 } })
	end
	core.set_node({ x = wall, y = 1, z = z - 2 }, { name = "crystalminer:slate" })
	core.set_node({ x = wall, y = 1, z = z + 2 }, { name = "crystalminer:slate" })
	for y = 2, 4 do
		core.set_node({ x = wall, y = y, z = z - 2 }, { name = "crystalminer:pillar" })
		core.set_node({ x = wall, y = y, z = z + 2 }, { name = "crystalminer:pillar" })
	end
	for zz = z - 2, z + 2 do
		core.set_node({ x = wall, y = 5, z = zz }, { name = "crystalminer:tier_lamp_4" })
		core.set_node({ x = wall, y = 6, z = zz }, { name = "crystalminer:slate" })
	end
	core.set_node({ x = x, y = 0, z = z }, { name = "crystalminer:border_4" })
	core.set_node({ x = x, y = 1, z = z }, { name = "crystalminer:teleporter" })
	local meta = core.get_meta({ x = x, y = 1, z = z })
	meta:set_string("target", room.id)
	meta:set_string("infotext", "Crystal exhibit " .. room.number .. " (punch it)")
	place_portal_plaque(room)
end

local shell_vm_buf = {}

local function build_shell(room, podium_gen)
	local maxp = room_max(room)
	local x0, x1, z0, z1 = room.min[1], maxp[1], room.min[3], maxp[3]
	local px, pz = math.floor((x0 + x1) / 2), z0 + 1
	local rx = px + 3
	cm.load_region(room)
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = 0, z = z0 }, { x = x1, y = maxp[2], z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local vdata = vm:get_data(shell_vm_buf)
		local c_slate = core.get_content_id("crystalminer:slate")
		local c_tile = core.get_content_id("crystalminer:slate_tile")
		local c_grid = core.get_content_id("crystalminer:slate_grid")
		local c_strip = core.get_content_id("crystalminer:light_strip")
		local c_glass = core.get_content_id("crystalminer:roof_glass")
		local c_lamp = core.get_content_id("crystalminer:lamp")
		local c_border = core.get_content_id("crystalminer:border_4")
		local c_portal = core.get_content_id("crystalminer:teleporter")
		local c_refresh = core.get_content_id("crystalminer:exhibit_refresh")
		for z = z0, z1 do
			local vi_floor = area:index(x0, 0, z)
			local vi_roof = area:index(x0, maxp[2], z)
			local in_grid_z = z >= z0 + 9 and z <= z1 - 9
			for x = x0, x1 do
				local in_grid = in_grid_z and x >= x0 + 8 and x <= x1 - 8
				vdata[vi_floor] = in_grid and c_grid or c_tile
				vdata[vi_roof] = c_glass
				vi_floor = vi_floor + 1
				vi_roof = vi_roof + 1
			end
		end
		for y = 1, maxp[2] - 1 do
			local wall_c = (y == 1 or y == 10) and c_tile or c_slate
			local vi_s = area:index(x0, y, z0)
			local vi_n = area:index(x0, y, z1)
			for _ = x0, x1 do
				vdata[vi_s] = wall_c
				vdata[vi_n] = wall_c
				vi_s = vi_s + 1
				vi_n = vi_n + 1
			end
			for z = z0, z1 do
				vdata[area:index(x0, y, z)] = wall_c
				vdata[area:index(x1, y, z)] = wall_c
			end
		end
		for _, c in ipairs({ { x0 + 1, z0 + 1 }, { x1 - 1, z0 + 1 }, { x0 + 1, z1 - 1 }, { x1 - 1, z1 - 1 } }) do
			for y = 1, maxp[2] - 2 do vdata[area:index(c[1], y, c[2])] = c_strip end
		end
		for _, p in ipairs({ { x = x0 + 2, z = z0 + 2 }, { x = x1 - 2, z = z0 + 2 }, { x = x0 + 2, z = z1 - 2 }, { x = x1 - 2, z = z1 - 2 } }) do
			vdata[area:index(p.x, maxp[2] - 1, p.z)] = c_lamp
		end
		for x = x0 + 21, x0 + 23 do
			vdata[area:index(x, 1, z0 + 5)] = c_tile
			vdata[area:index(x, 2, z0 + 5)] = c_slate
		end
		vdata[area:index(px, 0, pz)] = c_border
		vdata[area:index(px, 1, pz)] = c_portal
		vdata[area:index(rx, 0, pz)] = c_border
		vdata[area:index(rx, 1, pz)] = c_refresh
		vm:set_data(vdata)
		vm:write_to_map(true)
	else
		cm.fill(x0, x1, 0, 0, z0, z1, "crystalminer:slate_tile")
		cm.fill(x0 + 8, x1 - 8, 0, 0, z0 + 9, z1 - 9, "crystalminer:slate_grid")
		cm.fill(x0, x1, maxp[2], maxp[2], z0, z1, "crystalminer:roof_glass")
		for x = x0, x1 do for y = 1, maxp[2] - 1 do
			local wn = (y == 1 or y == 10) and "crystalminer:slate_tile" or "crystalminer:slate"
			core.set_node({ x = x, y = y, z = z0 }, { name = wn })
			core.set_node({ x = x, y = y, z = z1 }, { name = wn })
		end end
		for z = z0, z1 do for y = 1, maxp[2] - 1 do
			local wn = (y == 1 or y == 10) and "crystalminer:slate_tile" or "crystalminer:slate"
			core.set_node({ x = x0, y = y, z = z }, { name = wn })
			core.set_node({ x = x1, y = y, z = z }, { name = wn })
		end end
		for _, c in ipairs({ { x0 + 1, z0 + 1 }, { x1 - 1, z0 + 1 }, { x0 + 1, z1 - 1 }, { x1 - 1, z1 - 1 } }) do
			for y = 1, maxp[2] - 2 do core.set_node({ x = c[1], y = y, z = c[2] }, { name = "crystalminer:light_strip" }) end
		end
		for _, p in ipairs({ { x = x0 + 2, z = z0 + 2 }, { x = x1 - 2, z = z0 + 2 }, { x = x0 + 2, z = z1 - 2 }, { x = x1 - 2, z = z1 - 2 } }) do
			core.set_node({ x = p.x, y = maxp[2] - 1, z = p.z }, { name = "crystalminer:lamp" })
		end
		for x = x0 + 21, x0 + 23 do
			core.set_node({ x = x, y = 1, z = z0 + 5 }, { name = "crystalminer:slate_tile" })
			core.set_node({ x = x, y = 2, z = z0 + 5 }, { name = "crystalminer:slate" })
		end
		core.set_node({ x = px, y = 0, z = pz }, { name = "crystalminer:border_4" })
		core.set_node({ x = px, y = 1, z = pz }, { name = "crystalminer:teleporter" })
		core.set_node({ x = rx, y = 0, z = pz }, { name = "crystalminer:border_4" })
		core.set_node({ x = rx, y = 1, z = pz }, { name = "crystalminer:exhibit_refresh" })
	end
	if cm.SG and cm.SG.on_wall then
		local pod_pos = { x = x0 + 22, y = 1.65, z = z0 + 5 }
		for _, obj in ipairs(core.get_objects_inside_radius(pod_pos, 2)) do
			local e = obj:get_luaentity()
			if e and e.name == "crystalminer:sign" and e.data and e.data.opts and e.data.opts.exhibit_podium then
				obj:remove()
			end
		end
		cm.SG.on_wall(pod_pos, "s", "plaque",
			"# Crystal Exhibit\nAtoms: Jmol colours\nWhite dots: bonds\nOrange frame: unit cell\nBack wall: full details",
			nil, { exhibit_podium = room.number or 0, exhibit_podium_gen = podium_gen or (EXHIBIT_VERSION .. ":0") })
	end
	local meta = core.get_meta({ x = px, y = 1, z = pz })
	meta:set_string("target", "portal_hall")
	meta:set_string("infotext", "Return to the Portal Hall (punch it)")
	local rmeta = core.get_meta({ x = rx, y = 1, z = pz })
	rmeta:set_int("slot", room.number or 0)
	rmeta:set_string("infotext", "Load another crystal structure (punch it)")
end

cm.exhibit_build_side_portal = function(x, wall_x, face, target, text, z)
	build_side_portal({ id = target, number = 0, portal = { x = x, z = z or 75 }, wall_x = wall_x, face = face })
end
cm.exhibit_build_shell, cm.exhibit_room_max = build_shell, room_max

-- All boxes used by versions 1-6, plus every new fixed room. They are deliberately
-- emerged and cleared before the v7 shells are built.
local LEGACY_BOXES = {
	{ min = { -230, -1, -20 }, size = { 41, 38, 47 } }, { min = { 180, -1, -20 }, size = { 35, 26, 31 } },
	{ min = { -230, -1, -20 }, size = { 31, 17, 35 } }, { min = { 180, -1, -20 }, size = { 35, 17, 31 } },
	{ min = { 180, -1, -20 }, size = { 35, 36, 35 } },
	{ min = { -280, -1, -20 }, size = { 35, 32, 35 } }, { min = { 230, -1, -20 }, size = { 35, 32, 35 } },
	{ min = { -330, -1, -20 }, size = { 35, 32, 35 } }, { min = { 280, -1, -20 }, size = { 35, 32, 35 } },
}
for _, room in ipairs(ROOMS) do cm.extra_boxes[#cm.extra_boxes + 1] = { min = room.min, size = room.size } end
for _, box in ipairs(LEGACY_BOXES) do cm.extra_boxes[#cm.extra_boxes + 1] = { min = box.min, size = box.size } end

-- The emerge callback runs once per map block, so count blocks, not boxes. A block comes back
-- CANCELLED when the emerge queue is full or another thread is generating its chunk; ask for it
-- again a moment later, as init.lua does for the first build.
local MAX_TRIES = 150
local function emerge_all(done)
	local pending, failed = 0, false
	for _, box in ipairs(LEGACY_BOXES) do
		local maxp, n = room_max(box), 1
		for i = 1, 3 do n = n * (math.floor(maxp[i] / 16) - math.floor(box.min[i] / 16) + 1) end
		pending = pending + n
	end
	local function request(pos1, pos2, tries)
		core.emerge_area(pos1, pos2, function(blockpos, action)
			local bad = action == core.EMERGE_CANCELLED or action == core.EMERGE_ERRORED
			if bad and tries < MAX_TRIES then
				local p = { x = blockpos.x * 16, y = blockpos.y * 16, z = blockpos.z * 16 }
				core.after(0.2, function() request(p, p, tries + 1) end)
				return
			end
			if bad then failed = true end
			pending = pending - 1
			if pending == 0 then done(not failed) end
		end)
	end
	for _, box in ipairs(LEGACY_BOXES) do
		local maxp = room_max(box)
		request({ x = box.min[1], y = box.min[2], z = box.min[3] }, { x = maxp[1], y = maxp[2], z = maxp[3] }, 1)
	end
end

local function build_all()
	cm.exhibit_rebuilt = true
	for _, box in ipairs(LEGACY_BOXES) do clear_box(box) end
	for _, room in ipairs(ROOMS) do build_shell(room); build_side_portal(room) end
	storage:set_string("exhibit_plaque_version", PLAQUE_GEN)
end

cm.exhibit_portals = {}
for _, room in ipairs(ROOMS) do cm.exhibit_portals[#cm.exhibit_portals + 1] = { pos = { x = room.portal.x, y = 1, z = room.portal.z }, target = room.id } end

local function validate_portal_plaque(self, sdata)
	local pos = self.object and self.object:get_pos()
	if type(sdata) ~= "table" or not pos then return true end
	for _, room in ipairs(ROOMS) do
		local p = plaque_pos(room)
		if math.abs(pos.x - p.x) < 1 and math.abs(pos.y - p.y) < 2 and math.abs(pos.z - p.z) < 3
			and not (sdata.opts and sdata.opts.exhibit_portal_gen == PLAQUE_GEN) then
			return false
		end
	end
	return true
end

if cm.sign_validators then
	cm.sign_validators[#cm.sign_validators + 1] = validate_portal_plaque
else
	local def = core.registered_entities["crystalminer:sign"]
	local original = def and def.on_activate
	if original then
		def.on_activate = function(self, staticdata, ...)
			local ok, sdata = pcall(core.deserialize, staticdata or "", true)
			if ok and type(sdata) == "table" and not validate_portal_plaque(self, sdata) then
				self.object:remove()
				return
			end
			return original(self, staticdata, ...)
		end
	end
end

table.insert(cm.on_build, function()
	build_all()
	shell_vm_buf = {}
	storage:set_string("exhibit_version", EXHIBIT_VERSION)
	mark_ready()
end)

cm.when_ready(function()
	if storage:get_string("exhibit_version") == EXHIBIT_VERSION then mark_ready(); return end
	emerge_all(function(ok)
		if ok then build_all(); storage:set_string("exhibit_version", EXHIBIT_VERSION)
		else core.log("error", "[crystalminer] exhibit rooms could not be generated; they are built at the next start") end
		mark_ready()
	end)
end)

-- Worlds already at this exhibit version only need their six portal plaques placed once, with the tag.
cm.when_ready(function()
	if storage:get_string("exhibit_version") ~= EXHIBIT_VERSION then return end -- the migration above builds them
	if storage:get_string("exhibit_plaque_version") == PLAQUE_GEN then return end
	for _, room in ipairs(ROOMS) do
		cm.load_region({ min = { room.wall_x - 1, 1, room.portal.z - 3 }, size = { 3, 5, 7 } })
		place_portal_plaque(room)
	end
	storage:set_string("exhibit_plaque_version", PLAQUE_GEN)
end)
