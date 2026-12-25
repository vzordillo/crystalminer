-- Symmetry Town & Underground Crystal Mine: six outer architectural districts surrounding
-- the Museum Campus (South Crystal Canal, Symmetry Market Square, Octahedral Clock Tower &
-- Academic Townhouses; North Synchrotron Storage Ring Lab & 4 Beamline Hutches; SW Botanical
-- Glasshouse; SE Mineralogy Guild Hall & Crystal Mine Headframe; NW Artisans' Quarter &
-- Crystal Lookout Tower; NE Crystal Bell Tower & Geode Sculpture Park) plus the Underground
-- Crystal Mine & 4 Giant Walk-In Crystal Geode Caverns.
--
-- Pure layout data lives in town_layout.lua; this module wires Luanti world generation,
-- batched VoxelManip placement, doors, lecterns, interactive metadata, signs, and /goto warps.

local cm = crystalminer
local SG = cm.SG
local GROUND = cm.GROUND_Y or 0

local TL
if cm.load then
	local ok, mod = pcall(cm.load, "town_layout")
	if ok and mod then TL = mod end
end
if not TL then
	TL = dofile(core.get_modpath(core.get_current_modname()) .. "/town_layout.lua")
end

cm.town_layout = TL
cm.town_zones = TL.ZONES
cm.town_waypoints = TL.WAYPOINTS

for _, box in ipairs(TL.BOXES) do
	cm.extra_boxes[#cm.extra_boxes + 1] = {
		min = { box.min[1], box.min[2] + GROUND, box.min[3] },
		size = { box.size[1], box.size[2], box.size[3] },
	}
end

local function world_box_bounds(box)
	local x0, y0, z0 = box.min[1], box.min[2] + GROUND, box.min[3]
	return x0, y0, z0, x0 + box.size[1] - 1, y0 + box.size[2] - 1, z0 + box.size[3] - 1
end

local function clear_box_entities(box)
	local x0, y0, z0, x1, y1, z1 = world_box_bounds(box)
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
		local x0, y0, z0, x1, y1, z1 = world_box_bounds(box)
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
	for _, box in ipairs(TL.BOXES) do
		local x0, y0, z0, x1, y1, z1 = world_box_bounds(box)
		cm.load_region({ min = { x0, y0, z0 }, size = { box.size[1], box.size[2], box.size[3] } })
		if y1 < GROUND then
			-- Strictly underground volume (crystal_mine): start from solid granite bedrock.
			cm.fill_fast(x0, x1, y0, y1, z0, z1, "crystalminer:granite")
		else
			if y0 < GROUND then
				cm.fill_fast(x0, x1, y0, GROUND - 1, z0, z1, "crystalminer:granite")
			end
			cm.fill_fast(x0, x1, GROUND, GROUND, z0, z1, "crystalminer:ground")
			if y1 > GROUND then
				cm.fill_fast(x0, x1, GROUND + 1, y1, z0, z1, "air")
			end
		end
		clear_box_entities(box)
	end
end)

table.insert(cm.before_build, function()
	local plan = TL.build_plan()
	if not plan.nodes then plan = TL.build_plan(true) end
	local by_box = {}
	for i = 1, #TL.BOXES do by_box[i] = {} end
	for _, n in ipairs(plan.nodes) do
		for i, box in ipairs(TL.BOXES) do
			if TL.in_box(box, n.x, n.y, n.z) then
				by_box[i][#by_box[i] + 1] = n
				break
			end
		end
	end
	for i, box in ipairs(TL.BOXES) do
		local x0, y0, z0 = box.min[1], box.min[2] + GROUND, box.min[3]
		cm.load_region({ min = { x0, y0, z0 }, size = { box.size[1], box.size[2], box.size[3] } })
		apply_nodes_to_box(box, by_box[i])
	end
	-- Release bulk voxel table immediately; on_build only needs doors/lecterns/meta/signs.
	plan.nodes = nil
	vm_data_buf, vm_p2_buf = {}, {}
end)

table.insert(cm.on_build, function()
	local plan = TL.build_plan()
	-- Place clickable wooden doors on Academic Townhouses.
	if cm.place_door then
		for _, d in ipairs(plan.doors or {}) do
			cm.place_door({ x = d.pos.x, y = d.pos.y + GROUND, z = d.pos.z }, d.along, d.open, d.mirror)
		end
	end
	-- Populate lectern book_id and infotext metadata across all town & mine landmarks.
	for _, lec in ipairs(plan.lecterns or {}) do
		local pos = { x = lec.pos.x, y = lec.pos.y + GROUND, z = lec.pos.z }
		core.set_node(pos, { name = "crystalminer:lectern", param2 = lec.p2 or 0 })
		local meta = core.get_meta(pos)
		meta:set_string("book_id", lec.book_id)
		meta:set_string("infotext", lec.infotext)
	end
	-- Attach all interactive metadata (waystones, beamline magnets, ore veins, assay desks, stalls, vitrines, shelves, chalkboards).
	for _, mn in ipairs(plan.meta or plan.meta_nodes or {}) do
		local pos = { x = mn.pos.x, y = mn.pos.y + GROUND, z = mn.pos.z }
		local meta = core.get_meta(pos)
		for k, v in pairs(mn.fields) do meta:set_string(k, v) end
	end
	-- Place all town & underground crystal mine plaques and banners.
	for _, s in ipairs(plan.signs or {}) do
		local pos = { x = s.pos.x, y = s.pos.y + GROUND, z = s.pos.z }
		if s.kind == "on_wall" then
			SG.on_wall(pos, s.dir, s.format, s.text, s.dy, s.opts)
		else
			SG.place(pos, s.dir, s.format, s.text, s.opts)
		end
	end
	if TL.clear_cache then TL.clear_cache() end
end)

---------------------------------------------------------------------------- /goto town & mine waypoints

table.insert(cm.on_teleport, function(_, id, player)
	local wp = TL.WAYPOINTS[id]
	if not wp then return false end
	local target = { x = wp.pos.x, y = GROUND + wp.pos.y, z = wp.pos.z }
	if core.load_area then
		core.load_area({ x = target.x - 4, y = target.y - 2, z = target.z - 4 },
			{ x = target.x + 4, y = target.y + 4, z = target.z + 4 })
	end
	player:set_pos(target)
	player:set_look_horizontal(wp.yaw)
	player:set_look_vertical(0)
	return true
end)
