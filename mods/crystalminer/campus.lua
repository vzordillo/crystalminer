-- Museum Campus grounds: four walkable architectural wings surrounding the Museum of
-- Crystals and Symmetry (South Grand Symmetry Park & Bragg Reflecting Pool, West Bravais
-- Park with Café Lattice, 2-Fold Hedge Maze, Hexagonal Gazebo & Amphitheatre, East Royal
-- Crystallographic Library & X-Ray Diffraction Observatory, and North Crystal Promenade).
--
-- Pure layout data lives in campus_layout.lua; this module wires Luanti world generation,
-- side doors, lectern metadata, signs, and /goto campus waypoints.

local cm = crystalminer
local SG = cm.SG
local GROUND = cm.GROUND_Y
local CL = (cm.load and cm.load("campus_layout"))
	or dofile(core.get_modpath(core.get_current_modname()) .. "/campus_layout.lua")

cm.campus_layout = CL
cm.campus_zones = CL.ZONES
cm.campus_waypoints = CL.WAYPOINTS

for _, box in ipairs(CL.BOXES) do
	cm.extra_boxes[#cm.extra_boxes + 1] = {
		min = { box.min[1], box.min[2], box.min[3] },
		size = { box.size[1], box.size[2], box.size[3] },
	}
end

local function box_max(box)
	return box.min[1] + box.size[1] - 1,
		box.min[2] + box.size[2] - 1,
		box.min[3] + box.size[3] - 1
end

local function clear_box_entities(box)
	local x0, y0, z0 = box.min[1], box.min[2], box.min[3]
	local x1, y1, z1 = box_max(box)
	local cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
	local dx, dy, dz = x1 - x0 + 1, y1 - y0 + 1, z1 - z0 + 1
	local radius = math.ceil(math.sqrt(dx * dx + dy * dy + dz * dz) / 2) + 2
	for _, obj in ipairs(core.get_objects_inside_radius({ x = cx, y = cy, z = cz }, radius)) do
		local e = obj:get_luaentity()
		if e and (e.name == "crystalminer:sign" or e.name == "crystalminer:label") then
			local p = obj:get_pos()
			if p and p.x >= x0 - 1 and p.x <= x1 + 1 and p.y >= y0 - 1 and p.y <= y1 + 1
				and p.z >= z0 - 1 and p.z <= z1 + 1 then
				obj:remove()
			end
		end
	end
end

local vm_data_buf, vm_p2_buf = {}, {}

local function apply_nodes_to_box(box, list)
	if #list == 0 then return end
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local x0, y0, z0 = box.min[1], math.max(GROUND, box.min[2]), box.min[3]
		local x1, y1, z1 = box_max(box)
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(vm_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data(vm_p2_buf) or nil
		local cid_cache = {}
		for _, n in ipairs(list) do
			local cid = cid_cache[n.name]
			if not cid then
				cid = core.get_content_id(n.name)
				cid_cache[n.name] = cid
			end
			local vi = area:index(n.x, n.y + GROUND, n.z)
			data[vi] = cid
			if p2data then p2data[vi] = n.p2 or 0 end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for _, n in ipairs(list) do
			core.set_node({ x = n.x, y = n.y + GROUND, z = n.z }, { name = n.name, param2 = n.p2 or 0 })
		end
	end
end

---------------------------------------------------------------------------- build hooks

table.insert(cm.on_clear, function()
	for _, box in ipairs(CL.BOXES) do
		local x0, _, z0 = box.min[1], box.min[2], box.min[3]
		local x1, y1, z1 = box_max(box)
		cm.load_region(box)
		cm.fill_fast(x0, x1, GROUND + 1, y1, z0, z1, "air")
		cm.fill_fast(x0, x1, GROUND, GROUND, z0, z1, "crystalminer:ground")
		clear_box_entities(box)
	end
	-- Clear the narrow outer aprons (X = -62..-61 and 61..62, Z = -67..90) between museum
	-- outer walls (X = ±60) and the west/east campus wings, without touching lobby.lua.
	for _, span in ipairs({ { -62, -61 }, { 61, 62 } }) do
		cm.fill_fast(span[1], span[2], GROUND + 1, GROUND + 20, -67, 90, "air")
		cm.fill_fast(span[1], span[2], GROUND, GROUND, -67, 90, "crystalminer:ground")
	end
end)

table.insert(cm.before_build, function()
	local plan = CL.build_plan()
	if not plan.nodes then plan = CL.build_plan(true) end
	local by_box = {}
	for i = 1, #CL.BOXES do by_box[i] = {} end
	for _, n in ipairs(plan.nodes) do
		for i, box in ipairs(CL.BOXES) do
			if CL.in_box(box, n.x, n.y + GROUND, n.z) then
				by_box[i][#by_box[i] + 1] = n
				break
			end
		end
	end
	for i, box in ipairs(CL.BOXES) do
		cm.load_region(box)
		apply_nodes_to_box(box, by_box[i])
	end
	-- Release bulk voxel table immediately; on_build only needs post_nodes/doors/lecterns/meta/signs.
	plan.nodes = nil
	vm_data_buf, vm_p2_buf = {}, {}
end)

table.insert(cm.on_build, function()
	local plan = CL.build_plan()
	-- Post-lobby architectural elements: Gallery 1 closed double side doors (x = ±60, z = -17..-16),
	-- their thresholds (x = ±61..±62), and the Forecourt-to-South-Park threshold row (z = -67).
	for _, n in ipairs(plan.post_nodes) do
		core.set_node({ x = n.x, y = n.y + GROUND, z = n.z }, { name = n.name, param2 = n.p2 or 0 })
	end
	-- Place closed double doors via doors.lua (Gallery 1 side doors + Royal Library west doors).
	for _, d in ipairs(plan.doors) do
		cm.place_door({ x = d.pos.x, y = d.pos.y + GROUND, z = d.pos.z }, d.along, d.open, d.mirror)
	end
	-- Populate lectern book_id and infotext metadata across all campus wings.
	for _, lec in ipairs(plan.lecterns) do
		local pos = { x = lec.pos.x, y = lec.pos.y + GROUND, z = lec.pos.z }
		core.set_node(pos, { name = "crystalminer:lectern", param2 = lec.p2 or 0 })
		local meta = core.get_meta(pos)
		meta:set_string("book_id", lec.book_id)
		meta:set_string("infotext", lec.infotext)
	end
	-- Attach interactive metadata (bookshelves, chalkboards, diffractometer, cafe bar, maze beacons, stage console, monuments).
	for _, mn in ipairs(plan.meta_nodes or {}) do
		local pos = { x = mn.pos.x, y = mn.pos.y + GROUND, z = mn.pos.z }
		local meta = core.get_meta(pos)
		for k, v in pairs(mn.fields) do meta:set_string(k, v) end
	end
	-- Place all campus plaques and banners.
	for _, s in ipairs(plan.signs) do
		local pos = { x = s.pos.x, y = s.pos.y + GROUND, z = s.pos.z }
		if s.kind == "on_wall" then
			SG.on_wall(pos, s.dir, s.format, s.text, s.dy, s.opts)
		else
			SG.place(pos, s.dir, s.format, s.text, s.opts)
		end
	end
	if CL.clear_cache then CL.clear_cache() end
end)

---------------------------------------------------------------------------- /goto campus waypoints

table.insert(cm.on_teleport, function(name, id, player)
	local wp = CL.WAYPOINTS[id]
	if not wp then return false end
	player:set_pos({ x = wp.pos.x, y = GROUND + wp.pos.y, z = wp.pos.z })
	player:set_look_horizontal(wp.yaw)
	player:set_look_vertical(0)
	return true
end)
