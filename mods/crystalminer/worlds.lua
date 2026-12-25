-- Each symmetry region is a world of its own, reached through the Portal Hall (after MolCraft).
-- Here: the arrival plaza with its information boards and the portal back, and the entrance arch
-- with the world's name. The region, its architecture and its landscape are built elsewhere.

local cm = crystalminer
local content, D, SG, L = cm.content, cm.D, cm.SG, cm.L
local GROUND = cm.GROUND_Y
local W = content.worlds
local WB = (cm.load and cm.load("world_builds"))
	or (core and core.get_modpath and dofile(core.get_modpath("crystalminer") .. "/world_builds.lua"))
	or require("world_builds")

local function full_node_name(n)
	if n:find(":", 1, true) then return n end
	return "crystalminer:" .. (n == "glass" and "roof_glass" or n)
end

local vm_data_buf, vm_p2_buf = {}, {}

--- Writes a list of { x, y, z, name, p2 } nodes through one batched VoxelManip when available,
--- falling back to core.set_node in lightweight unit-test environments.
local function apply_batch(nodes)
	if #nodes == 0 then return end
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local x0, y0, z0 = nodes[1].x, nodes[1].y, nodes[1].z
		local x1, y1, z1 = x0, y0, z0
		for i = 2, #nodes do
			local n = nodes[i]
			if n.x < x0 then x0 = n.x elseif n.x > x1 then x1 = n.x end
			if n.y < y0 then y0 = n.y elseif n.y > y1 then y1 = n.y end
			if n.z < z0 then z0 = n.z elseif n.z > z1 then z1 = n.z end
		end
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 })
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data(vm_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		local p2data = has_p2 and vm:get_param2_data(vm_p2_buf) or nil
		local cid_cache = {}
		for _, n in ipairs(nodes) do
			local cid = cid_cache[n.name]
			if not cid then
				cid = core.get_content_id(n.name)
				cid_cache[n.name] = cid
			end
			local vi = area:index(n.x, n.y, n.z)
			data[vi] = cid
			if p2data then p2data[vi] = n.p2 or 0 end
		end
		vm:set_data(data)
		if p2data then vm:set_param2_data(p2data) end
		vm:write_to_map(true)
	else
		for _, n in ipairs(nodes) do
			core.set_node({ x = n.x, y = n.y, z = n.z }, { name = n.name, param2 = n.p2 or 0 })
		end
	end
end

--- Clears stale landscape/follies strictly inside each world's R = 68 island footprint around
--- its continent grid centre (gcx, gcz) outside the region's build space (preserving player builds
--- inside the region box, all inter-world Crystal Avenues & lamp posts at d >= 69, and terrain slopes).
local function clear_world_surroundings(live)
	if not cm.fill_fast then return end
	local wb = cm.world_box(live)
	local b = D.extent(live.region)
	local g = WB.grid_info(live.area and live.area.id or b)
	local gcx = g and g.gcx or b.cx
	local gcz = g and g.gcz or math.floor((b.z0 + b.z1) / 2)
	local R = D.ISLAND_RADIUS
	local wx0 = math.max(wb.min[1], gcx - R)
	local wx1 = math.min(wb.min[1] + wb.size[1] - 1, gcx + R)
	local wz0 = math.max(wb.min[3], math.min(gcz - R, D.plaza(live.region).z0 - 2))
	local wz1 = math.min(wb.min[3] + wb.size[3] - 1, gcz + R)
	local wy1 = wb.min[2] + wb.size[2] - 1
	local strips = {
		{ wx0, wx1, wz0, b.z0 - 1 },
		{ wx0, wx1, b.z1 + 1, wz1 },
		{ wx0, b.x0 - 1, b.z0, b.z1 },
		{ b.x1 + 1, wx1, b.z0, b.z1 },
	}
	for _, s in ipairs(strips) do
		if s[1] <= s[2] and s[3] <= s[4] then
			if wy1 >= GROUND + 1 then
				cm.fill_fast(s[1], s[2], GROUND + 1, wy1, s[3], s[4], "air")
			end
			cm.fill_fast(s[1], s[2], GROUND, GROUND, s[3], s[4], "crystalminer:ground")
		end
	end
end

--- The words on a world's main board: its name, symmetry, tier and what it teaches.
local function info_text(live)
	local a = live.area
	local g = cm.GUIDES[a.id]
	if g then
		local t = cm.GUIDES.board_text(g)
		if a.tier > 0 then t = t .. "\n\n" .. string.format(W.locked, a.tier) end
		return t
	end
	local lines = { "# " .. a.name, "## Symmetry " .. live.symbol .. " · tier " .. a.tier, "" }
	for _, l in ipairs(L.explanation(a, a.tier)) do lines[#lines + 1] = l end
	if a.tier > 0 then lines[#lines + 1] = "" lines[#lines + 1] = string.format(W.locked, a.tier) end
	return table.concat(lines, "\n")
end
cm.world_info_text = info_text

local function clear_world_signs(live)
	local wb = cm.world_box(live)
	local cx = wb.min[1] + wb.size[1] / 2
	local cy = wb.min[2] + wb.size[2] / 2
	local cz = wb.min[3] + wb.size[3] / 2
	local radius = math.ceil(math.max(wb.size[1], wb.size[2], wb.size[3]) * 0.75)
	for _, obj in ipairs(core.get_objects_inside_radius({ x = cx, y = cy, z = cz }, radius)) do
		local e = obj:get_luaentity()
		if e and (e.name == "crystalminer:sign" or e.name == "crystalminer:label") then
			local pos = obj:get_pos()
			if pos and pos.x >= wb.min[1] and pos.x < wb.min[1] + wb.size[1]
				and pos.z >= wb.min[3] and pos.z < wb.min[3] + wb.size[3] then
				obj:remove()
			end
		end
	end
end

local function build_world(live)
	clear_world_signs(live)
	local r = live.region
	local b = D.extent(r)
	local p = D.plaza(r)
	local batch = {}
	local function set(x, y, z, name, p2)
		batch[#batch + 1] = { x = x, y = y, z = z, name = name, p2 = p2 or 0 }
	end
	-- The plaza, with lamp posts at its corners.
	for x = p.x0, p.x1 do
		for z = p.z0, p.z1 do set(x, GROUND, z, "crystalminer:plaza") end
	end
	for _, c in ipairs({ { p.x0, p.z0 }, { p.x1, p.z0 }, { p.x0, p.z1 }, { p.x1, p.z1 } }) do
		set(c[1], GROUND + 1, c[2], "crystalminer:slate")
		for y = GROUND + 2, GROUND + 3 do set(c[1], y, c[2], "crystalminer:pillar") end
		set(c[1], GROUND + 4, c[2], "crystalminer:lamp")
	end
	-- Two walls carrying the boards, on either side of the plaza, facing in; centred on the plaza
	-- so that the lamp posts at its corners stand clear of them.
	local BZ = math.floor((p.z0 + p.z1) / 2)
	for _, side in ipairs({ { x = p.x0 - 1, face = "e" }, { x = p.x1 + 1, face = "w" } }) do
		for z = BZ - 3, BZ + 3 do
			for y = GROUND + 1, GROUND + 7 do
				local mat = (y == GROUND + 1 or y == GROUND + 7) and "crystalminer:slate" or "crystalminer:stone_brick"
				set(side.x, y, z, mat)
			end
		end
	end
	-- The portal back, in a frame at the south end of the plaza.
	local px, pz = p.portal.x, p.portal.z
	set(px - 2, GROUND + 1, pz, "crystalminer:slate")
	set(px + 2, GROUND + 1, pz, "crystalminer:slate")
	for y = GROUND + 2, GROUND + 4 do
		set(px - 2, y, pz, "crystalminer:pillar")
		set(px + 2, y, pz, "crystalminer:pillar")
	end
	for x = px - 2, px + 2 do
		set(x, GROUND + 5, pz, "crystalminer:stone_brick")
		set(x, GROUND + 6, pz, "crystalminer:slate")
	end
	set(px, GROUND + 1, pz, "crystalminer:teleporter")
	-- The entrance arch, with the world's name.
	set(b.cx - 4, GROUND + 1, p.arch_z, "crystalminer:slate")
	set(b.cx + 4, GROUND + 1, p.arch_z, "crystalminer:slate")
	for y = GROUND + 2, GROUND + 6 do
		set(b.cx - 4, y, p.arch_z, "crystalminer:pillar")
		set(b.cx + 4, y, p.arch_z, "crystalminer:pillar")
	end
	for x = b.cx - 4, b.cx + 4 do
		set(x, GROUND + 7, p.arch_z, "crystalminer:stone_brick")
		set(x, GROUND + 8, p.arch_z, (x == b.cx - 4 or x == b.cx + 4) and "crystalminer:slate" or "crystalminer:stone_brick")
	end
	set(b.cx - 4, GROUND + 9, p.arch_z, "crystalminer:crystal_cyan")
	set(b.cx + 4, GROUND + 9, p.arch_z, "crystalminer:crystal_cyan")
	apply_batch(batch)

	local meta = core.get_meta({ x = px, y = GROUND + 1, z = pz })
	meta:set_string("target", "portal_hall")
	meta:set_string("infotext", "Portal back to the museum (punch it)")
	SG.on_wall({ x = p.x0 - 1, y = GROUND + 4.0, z = BZ }, "e", "board", info_text(live))
	SG.on_wall({ x = p.x1 + 1, y = GROUND + 4.0, z = BZ }, "w", "board", cm.GUIDES.howto)
	SG.on_wall({ x = px, y = GROUND + 5.3, z = pz }, "n", "plaque", "# To the museum\nPunch the portal to go back to the Portal Hall.")
	SG.on_wall({ x = b.cx, y = GROUND + 7.5, z = p.arch_z }, "s", "banner",
		"# " .. live.area.name:upper() .. "\nSymmetry " .. live.symbol .. " · tier " .. live.area.tier,
		nil, { tier = live.area.tier })

	-- Themed world-build signs, lecterns, and all interactive node metadata (waystones,
	-- crystal_ore_* veins, bookshelves, chalkboards, cafe counters, vitrines, Mystery Lab notebook).
	local extras = live._world_extras
	if extras then
		live._world_extras = nil
	else
		extras = D.world_extras(r, live.area.style, live.area.id)
	end
	for _, s in ipairs(extras.signs or {}) do
		if s.wall then
			SG.on_wall({ x = s.wall.x, y = GROUND + s.wall.y, z = s.wall.z }, s.dir, s.format, s.text, s.dy, s.opts)
		elseif s.pos then
			SG.place({ x = s.pos.x, y = GROUND + s.pos.y, z = s.pos.z }, s.dir, s.format, s.text, s.opts)
		end
	end
	for _, l in ipairs(extras.lecterns or {}) do
		local lpos = { x = l.x, y = GROUND + l.y, z = l.z }
		if core.get_node(lpos).name ~= "crystalminer:lectern" or (l.p2 and l.p2 ~= 0) then
			core.set_node(lpos, { name = "crystalminer:lectern", param2 = l.p2 or 0 })
		end
		local lmeta = core.get_meta(lpos)
		lmeta:set_string("book_id", l.book_id)
		if l.infotext then lmeta:set_string("infotext", l.infotext) end
	end
	local meta_list = extras.meta
	if not meta_list then
		local reach = D.REACH[live.area.style or "cube"] or 5
		meta_list = WB.meta(live.area.id, b, reach, p)
	end
	for _, m in ipairs(meta_list) do
		local mpos = { x = m.x, y = GROUND + m.y, z = m.z }
		if m.n then
			local full = full_node_name(m.n)
			local cur = core.get_node(mpos)
			if cur.name ~= full or (m.p2 and cur.param2 ~= m.p2) then
				core.set_node(mpos, { name = full, param2 = m.p2 or 0 })
			end
		end
		local mmeta = core.get_meta(mpos)
		for k, v in pairs(m.fields) do mmeta:set_string(k, v) end
	end
end

table.insert(cm.on_clear, function()
	for _, live in ipairs(cm.regions) do
		cm.load_region(cm.world_box(live))
		clear_world_signs(live)
		clear_world_surroundings(live)
	end
end)

table.insert(cm.on_build, function()
	for _, live in ipairs(cm.regions) do
		cm.load_region(cm.world_box(live))
		build_world(live)
	end
	vm_data_buf, vm_p2_buf = {}, {}
end)
