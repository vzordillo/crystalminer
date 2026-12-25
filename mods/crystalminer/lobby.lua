-- The Museum of Crystals and Symmetry: the building everyone starts in, after the central hall of
-- MolCraft (University of Hull). Purely exhibits to walk through, read and explore:
--
--   Foyer (spawn)      | Workshop (Try-it Pad, west) | Visitor information (east)
--   Gallery 1: Four kinds of symmetry (the Gate's Displays A-D)
--   Gallery 2: A history of crystallography (west) | Gallery 3: Crystals at the atomic scale (museum.lua)
--   Portal Hall: one portal to every symmetry world
--
-- Positions are here; every word on the signs is in content.lua (content.lobby).

local cm = crystalminer
local content, G = cm.content, cm.G
local SG = cm.SG
local LB = content.lobby
local GROUND = cm.GROUND_Y

local X0, X1, Z0, Z1 = -60, 60, -50, 90       -- outer walls
local TOP = 19                                 -- top of the outer walls; the roof is at TOP + 1
local INNER = 9                                -- height of the walls between rooms
local L = { X0 = X0, X1 = X1, Z0 = Z0, Z1 = Z1, TOP = TOP }
cm.lobby = L

-- Walls between rooms: { fixed coordinate axis, value, from, to, doorways = { first of 2 } }.
L.WALLS = {
	{ "z", -30, X0 + 1, X1 - 1, { -1, -41, 39 } },   -- foyer, workshop, information | Gallery 1
	{ "x", -21, Z0 + 1, -31, { -41 } },              -- workshop | foyer
	{ "x", 21, Z0 + 1, -31, { -41 } },               -- foyer | information
	{ "z", -4, X0 + 1, X1 - 1, { -41, 21 } },        -- Gallery 1 | Galleries 2 and 3
	{ "x", -16, -3, 59, { 20 } },                    -- Gallery 2 | Gallery 3
	{ "z", 60, X0 + 1, X1 - 1, { -41, 21 } },        -- Galleries 2 and 3 | Portal Hall
}
L.ENTRANCE = { -1, 0 }                             -- x of the double front door in the south wall
L.PORTAL_Z = 87

cm.extra_boxes[#cm.extra_boxes + 1] = { min = { X0 - 2, GROUND - 1, Z0 - 18 }, size = { X1 - X0 + 5, TOP + 6, Z1 - Z0 + 21 } }

local vm_data_buf, vm_p2_buf = {}, {}
local vm_area, vm_data, vm_p2, vm_cids, vm_c_floor, pending_doors

local function set(x, y, z, name)
	if vm_data then
		local cid = vm_cids[name]
		if not cid then
			cid = core.get_content_id(name)
			vm_cids[name] = cid
		end
		local vi = vm_area:index(x, y, z)
		vm_data[vi] = cid
		if vm_p2 then vm_p2[vi] = 0 end
	else
		core.set_node({ x = x, y = y, z = z }, { name = name })
	end
end

local function place_lobby_door(pos, along, open, mirror)
	if pending_doors then
		pending_doors[#pending_doors + 1] = { pos, along, open, mirror }
	else
		cm.place_door(pos, along, open, mirror)
	end
end

local function is_doorway(w, t)
	for _, d in ipairs(w[5]) do
		if t == d then return "first" end
		if t == d + 1 then return "second" end
	end
	return false
end

---------------------------------------------------------------------------- the building

local function is_doorway_jamb(w, t)
	for _, d in ipairs(w[5]) do
		if t == d - 1 or t == d + 2 then return true end
	end
	return false
end

local function is_doorway_banner_header(w, t)
	if w[1] == "x" and w[2] == -16 then return false end
	for _, d in ipairs(w[5]) do
		if t >= d - 2 and t <= d + 3 then return true end
	end
	return false
end

local function is_gallery3_wall(axis, v, t)
	return (axis == "z" and v == -4 and t >= -16)
		or (axis == "x" and v == -16)
		or (axis == "z" and v == 60 and t >= -16)
end

local function set_floor_if_not_display(x, z, name)
	if vm_data then
		if vm_data[vm_area:index(x, GROUND, z)] ~= vm_c_floor then
			set(x, GROUND, z, name)
		end
	elseif core.get_node({ x = x, y = GROUND, z = z }).name ~= "crystalminer:floor" then
		set(x, GROUND, z, name)
	end
end

local function floor_and_roof()
	for x = X0, X1 do
		for z = Z0, Z1 do
			-- Keep the floors of the displays and the Try-it Pad, which were built first.
			set_floor_if_not_display(x, z, "crystalminer:plaza")
			local bx = (x - X0) % 6 == 0
			local bz = (z - Z0) % 6 == 0
			local roof_node = "crystalminer:roof_glass"
			if bx or bz then
				local on_edge = x == X0 or x == X1 or z == Z0 or z == Z1
				if not on_edge and (x - X0) % 12 == 0 and (z - Z0) % 12 == 0 then
					roof_node = "crystalminer:lamp"
				else
					roof_node = "crystalminer:slate"
				end
			end
			set(x, TOP + 1, z, roof_node)
		end
	end
	-- Calm charcoal-slate floor inlays framing walkways, carpets, and sculptures.
	for z = -49, -31 do
		set_floor_if_not_display(-2, z, "crystalminer:slate_tile")
		set_floor_if_not_display(1, z, "crystalminer:slate_tile")
	end
	for _, sc in ipairs({ { -12, -40 }, { 12, -40 } }) do
		for dx = -3, 3 do
			set_floor_if_not_display(sc[1] + dx, sc[2] - 3, "crystalminer:slate_tile")
			set_floor_if_not_display(sc[1] + dx, sc[2] + 3, "crystalminer:slate_tile")
		end
		for dz = -3, 3 do
			set_floor_if_not_display(sc[1] - 3, sc[2] + dz, "crystalminer:slate_tile")
			set_floor_if_not_display(sc[1] + 3, sc[2] + dz, "crystalminer:slate_tile")
		end
	end
	for x = -58, 58 do
		set_floor_if_not_display(x, -28, "crystalminer:slate_tile")
		set_floor_if_not_display(x, -6, "crystalminer:slate_tile")
	end
	for z = -28, -6 do
		set_floor_if_not_display(-58, z, "crystalminer:slate_tile")
		set_floor_if_not_display(58, z, "crystalminer:slate_tile")
	end
	for z = -3, 59 do
		set_floor_if_not_display(-42, z, "crystalminer:slate_tile")
		set_floor_if_not_display(-34, z, "crystalminer:slate_tile")
	end
	-- Portal Hall concourse walking lanes and tier-coded wayfinding inlays.
	for x = -58, 58 do
		set_floor_if_not_display(x, 65, "crystalminer:slate_tile")
		set_floor_if_not_display(x, 80, "crystalminer:slate_tile")
	end
	for _, bx in ipairs({ -33, -13, 12 }) do
		for z = 65, 84 do set_floor_if_not_display(bx, z, "crystalminer:slate_tile") end
	end
	for x = -57, 57 do
		local tier = x <= -34 and 1 or x <= -14 and 2 or x <= 11 and 3 or 4
		if x ~= -33 and x ~= -13 and x ~= 12 then
			set_floor_if_not_display(x, 84, "crystalminer:border_" .. tier)
		end
	end
end

local function solid_lower_bay(x, z)
	if z == Z0 then
		return (x >= -8 and x <= 10) or (x >= -19 and x <= -14) or (x >= 13 and x <= 18)
			or (x >= -52 and x <= -36) or (x >= 33 and x <= 47)
	end
	if x == X0 then
		return z >= 0 and z <= 58
	end
	return false
end

local function outer_walls()
	for x = X0, X1 do
		for z = Z0, Z1 do
			if x == X0 or x == X1 or z == Z0 or z == Z1 then
				local along = (z == Z0 or z == Z1) and x or z
				local corner = (x == X0 or x == X1) and (z == Z0 or z == Z1)
				local open_bay = not corner and along % 10 ~= 0 and along % 5 ~= 0
				for y = GROUND + 1, TOP do
					local name = "crystalminer:stone_brick"
					if z == Z0 and x >= 33 and x <= 47 and y >= GROUND + 2 and y <= 17 then
						name = "crystalminer:stone_brick"
					elseif z == Z1 and x == 0 and y >= 9 and y <= 17 then
						name = "crystalminer:stone_brick"
					elseif corner or along % 10 == 0 then
						name = "crystalminer:slate_pillar"
					elseif y == 1 or y == 10 or y == 18 then
						name = "crystalminer:slate"
					elseif open_bay and z == Z1 and y >= 6 and y <= 8 then
						name = "crystalminer:roof_glass"
					elseif open_bay and z ~= Z1 and y >= 3 and y <= 8 and not solid_lower_bay(x, z) then
						name = "crystalminer:roof_glass"
					elseif open_bay and z ~= Z1 and y >= 12 and y <= 16 then
						name = "crystalminer:roof_glass"
					end
					set(x, y, z, name)
				end
			end
		end
	end
	-- The front door: a closed double door under a framed glass transom (no open gap above).
	for _, x in ipairs(L.ENTRANCE) do
		set(x, GROUND + 1, Z0, "air")
		set(x, GROUND + 2, Z0, "air")
		set(x, GROUND + 3, Z0, "crystalminer:roof_glass")
		place_lobby_door({ x = x, y = GROUND + 1, z = Z0 }, "x", false, x == L.ENTRANCE[2])
	end
	for y = GROUND + 1, GROUND + 4 do
		set(L.ENTRANCE[1] - 1, y, Z0, "crystalminer:slate_pillar")
		set(L.ENTRANCE[2] + 1, y, Z0, "crystalminer:slate_pillar")
	end
end

local function plant_forecourt_tree(tx, tz, h)
	for y = 1, h do set(tx, GROUND + y, tz, "crystalminer:bark") end
	local top_dy = h >= 5 and 3 or 2
	for dx = -2, 2 do
		for dz = -2, 2 do
			for dy = 0, top_dy do
				local r2 = dx * dx + dz * dz + (dy - 1) * (dy - 1) * 2
				if r2 <= (dy == 3 and 2 or 5) and not (dx == 0 and dz == 0 and dy == 0) then
					set(tx + dx, GROUND + h + dy, tz + dz, "crystalminer:leaves")
				end
			end
		end
	end
end

local function build_crystal_sculpture(cx, cz, colour)
	for dx = -1, 1 do
		for dz = -1, 1 do set(cx + dx, GROUND + 1, cz + dz, "crystalminer:marble") end
	end
	local cols = {
		{ 0, 0, 3 }, { -1, 0, 2 }, { 1, 0, 2 }, { 0, -1, 1 }, { 0, 1, 2 },
	}
	for _, c in ipairs(cols) do
		for y = 2, 1 + c[3] do
			set(cx + c[1], GROUND + y, cz + c[2], "crystalminer:crystal_block_" .. colour)
		end
		set(cx + c[1], GROUND + 2 + c[3], cz + c[2], "crystalminer:crystal_" .. colour)
	end
end

local function build_forecourt()
	-- Projecting central entrance portico with solid stone fascia for the front banner.
	for x = -5, 4 do
		for z = Z0 - 4, Z0 - 1 do
			local pier = x <= -4 or x >= 3
			local front = z == Z0 - 4
			for y = 1, 10 do
				if pier then
					local name = (y == 1 or y == 7 or y == 10) and "crystalminer:slate" or "crystalminer:stone_brick"
					set(x, GROUND + y, z, name)
				elseif y >= 6 then
					if front then
						local name = (y == 7 or y == 10) and "crystalminer:slate" or "crystalminer:stone_brick"
						set(x, GROUND + y, z, name)
					elseif y == 6 or y == 10 then
						set(x, GROUND + y, z, y == 10 and "crystalminer:slate" or "crystalminer:stone_brick")
					end
				end
			end
		end
	end
	set(-2, GROUND + 6, Z0 - 2, "crystalminer:lamp")
	set(1, GROUND + 6, Z0 - 2, "crystalminer:lamp")
	-- Wide travertine walkway and charcoal-slate curbs.
	for z = Z0 - 16, Z0 - 1 do
		for x = -4, 3 do set(x, GROUND, z, "crystalminer:plaza") end
		if z <= Z0 - 5 then
			set(-5, GROUND, z, "crystalminer:slate_tile")
			set(4, GROUND, z, "crystalminer:slate_tile")
		end
	end
	-- Trimmed hedges, wildflowers, lantern bollards, crystal sculptures, and flanking trees.
	for _, span in ipairs({ { -26, -6 }, { 5, 25 } }) do
		for x = span[1], span[2] do
			set(x, GROUND + 1, Z0 - 1, "crystalminer:hedge")
			set(x, GROUND + 1, Z0 - 15, "crystalminer:hedge")
			if x % 4 == 0 then
				set(x, GROUND + 1, Z0 - 14, (x % 8 == 0) and "crystalminer:flower_white" or "crystalminer:flower_blue")
			end
		end
	end
	for _, span in ipairs({ { -24, -12 }, { 11, 23 } }) do
		for x = span[1], span[2] do set(x, GROUND + 1, Z0 - 10, "crystalminer:hedge") end
	end
	for _, bz in ipairs({ Z0 - 8, Z0 - 14 }) do
		for _, bx in ipairs({ -5, 4 }) do
			set(bx, GROUND + 1, bz, "crystalminer:slate")
			set(bx, GROUND + 2, bz, "crystalminer:lamp")
		end
	end
	build_crystal_sculpture(-9, Z0 - 6, "purple")
	build_crystal_sculpture(8, Z0 - 6, "cyan")
	plant_forecourt_tree(-16, Z0 - 7, 3)
	plant_forecourt_tree(-24, Z0 - 8, 5)
	plant_forecourt_tree(15, Z0 - 7, 3)
	plant_forecourt_tree(23, Z0 - 8, 5)
end

local function inner_walls()
	for _, w in ipairs(L.WALLS) do
		local axis, v, a, b = w[1], w[2], w[3], w[4]
		for t = a, b do
			local x, z = axis == "z" and t or v, axis == "z" and v or t
			local door = is_doorway(w, t)
			local jamb = is_doorway_jamb(w, t)
			local header = is_doorway_banner_header(w, t)
			local top_y = is_gallery3_wall(axis, v, t) and TOP or (GROUND + INNER)
			for y = GROUND + 1, top_y do
				local name = "crystalminer:plaster"
				if y == GROUND + 1 or y == GROUND + INNER or y == TOP then
					name = "crystalminer:slate"
				end
				if jamb and y <= GROUND + 4 then name = "crystalminer:slate" end
				if header and (y == GROUND + 5 or y == GROUND + 6) then name = "crystalminer:slate" end
				-- Doorways are 3 high (the door leaves 2): room overhead for a visitor who is flying.
				if door and y <= GROUND + 3 then name = "air" end
				if door and y == GROUND + 4 then name = "crystalminer:stone_brick" end
				set(x, y, z, name)
			end
			-- A wall at fixed z runs along x, and so does its doorway.
			if door then
				place_lobby_door({ x = x, y = GROUND + 1, z = z }, axis == "z" and "x" or "z", true, door == "second")
			end
		end
	end
end

-- Haüy's idea, in blocks: identical cubes stacked so that they make an octahedron with stepped
-- faces (|x| + |y| + |z| <= 4).
local function hauy_model(cx, cz)
	for x = -4, 4 do
		for y = -4, 4 do
			for z = -4, 4 do
				if math.abs(x) + math.abs(y) + math.abs(z) <= 4 then set(cx + x, GROUND + 6 + y, cz + z, "crystalminer:light_grey") end
			end
		end
	end
	for y = GROUND + 1, GROUND + 1 do
		for x = cx - 1, cx + 1 do
			for z = cz - 1, cz + 1 do set(x, y, z, "crystalminer:marble") end
		end
	end
	-- Carved 3-wide marble frontispiece backing the south plinth plaque (zero overhang above y = 1).
	for x = cx - 1, cx + 1 do set(x, GROUND + 2, cz - 1, "crystalminer:marble") end
end
L.HAUY = { x = -38, z = 20 }

---------------------------------------------------------------------------- portals

--- Regions in the order the Portal Hall shows them: by tier, then as listed in content.lua.
local function portal_order()
	local list = {}
	for i, live in ipairs(cm.regions) do list[#list + 1] = { live = live, i = i } end
	table.sort(list, function(a, b)
		if a.live.area.tier ~= b.live.area.tier then return a.live.area.tier < b.live.area.tier end
		return a.i < b.i
	end)
	return list
end

--- One portal per region along the north wall: { x, live }.
local function portals()
	local out = {}
	for k, e in ipairs(portal_order()) do out[#out + 1] = { x = X0 + 5 + (k - 1) * 5, live = e.live } end
	return out
end
L.portals = portals

local function short_idea(area)
	local lines = (area.explain or {})[area.tier] or {}
	return lines[1] or ""
end

function L.portal_text(live)
	local a = live.area
	return "# " .. a.name .. "\n## Symmetry " .. live.symbol .. " · tier " .. a.tier .. "\n" .. short_idea(a)
end

local function build_portals()
	local plist = portals()
	local function write_portal_nodes()
		for _, p in ipairs(plist) do
			local x, z = p.x, L.PORTAL_Z
			local tier = math.max(1, math.min(p.live.area.tier, 4))
			-- An alcove: two pillars with slate bases, a glowing tier lintel, slate cap and portal pad.
			set(x - 2, GROUND + 1, z + 1, "crystalminer:slate")
			set(x + 2, GROUND + 1, z + 1, "crystalminer:slate")
			for y = GROUND + 2, GROUND + 4 do
				set(x - 2, y, z + 1, "crystalminer:pillar")
				set(x + 2, y, z + 1, "crystalminer:pillar")
			end
			for xx = x - 2, x + 2 do
				set(xx, GROUND + 5, z + 1, "crystalminer:tier_lamp_" .. tier)
				set(xx, GROUND + 6, z + 1, "crystalminer:slate")
			end
			set(x, GROUND, z, "crystalminer:border_" .. tier)
			set(x, GROUND + 1, z, "crystalminer:teleporter")
		end
		-- Projecting limestone pier dividers separating Tiers 1, 2, 3, and 4 along the north wall.
		for _, bx in ipairs({ -33, -13, 12 }) do
			for y = GROUND + 1, TOP do
				local name = (y == 1 or y == 6 or y == 9 or y == 18) and "crystalminer:slate" or "crystalminer:stone_brick"
				set(bx, y, L.PORTAL_Z + 1, name)
				set(bx, y, L.PORTAL_Z + 2, name)
			end
		end
	end

	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map(
			{ x = X0, y = GROUND, z = L.PORTAL_Z },
			{ x = X1, y = TOP, z = L.PORTAL_Z + 2 }
		)
		vm_area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		vm_data = vm:get_data(vm_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		vm_p2 = has_p2 and vm:get_param2_data(vm_p2_buf) or nil
		vm_cids = {}

		write_portal_nodes()

		vm:set_data(vm_data)
		if vm_p2 then vm:set_param2_data(vm_p2) end
		vm:write_to_map(true)
		vm_area, vm_data, vm_p2, vm_cids = nil, nil, nil, nil
		vm_data_buf, vm_p2_buf = {}, {}
	else
		write_portal_nodes()
	end

	for _, p in ipairs(plist) do
		local x, z = p.x, L.PORTAL_Z
		local meta = core.get_meta({ x = x, y = GROUND + 1, z = z })
		meta:set_string("target", p.live.area.id)
		meta:set_string("infotext", "Portal to " .. p.live.area.name .. " (punch it)")
		-- The plaque hangs between the alcove's pillars, flush with their front, so that the
		-- pillars frame it instead of hiding its edges.
		SG.on_wall({ x = x, y = GROUND + 3, z = z + 1 }, "s", "plaque", L.portal_text(p.live), nil,
			{ tier = p.live.area.tier })
	end
end

---------------------------------------------------------------------------- signs

local function build_signs()
	-- Outside, on the solid portico fascia above the front door.
	SG.on_wall({ x = -0.5, y = GROUND + 8.5, z = Z0 - 4 }, "s", "banner", "# MUSEUM OF CRYSTALS AND SYMMETRY\nWelcome. The doors open with a click.")
	-- Foyer.
	SG.on_wall({ x = -8, y = GROUND + 4.5, z = -30 }, "s", "board", LB.welcome)
	SG.on_wall({ x = -0.5, y = GROUND + 5.5, z = -30 }, "s", "banner", "# GALLERY 1\nFour kinds of symmetry")
	SG.on_wall({ x = -21, y = GROUND + 5.5, z = -40.5 }, "e", "banner", "# WORKSHOP\nThe Try-it Pad")
	SG.on_wall({ x = 21, y = GROUND + 5.5, z = -40.5 }, "w", "banner", "# VISITOR INFORMATION\nHow to explore · Ask Prism, the AI tutor")
	-- Workshop and information room.
	local GD = cm.GUIDES
	SG.on_wall({ x = -50, y = GROUND + 4.5, z = -30 }, "s", "board", GD.board_text(GD.tryit_pad))
	-- At the Try-it Pad itself: a board beside the boxes, facing a player at the levers, a sign above
	-- each box and a label above each lever.
	-- A board on its own wall beside the pad, to the left of a player at the levers.
	for x = -34, -28 do
		for y = GROUND + 1, GROUND + 7 do
			core.set_node({ x = x, y = y, z = -44 }, { name = (y == GROUND + 1 or y == GROUND + 7) and "crystalminer:slate" or "crystalminer:plaster" })
		end
	end
	SG.on_wall({ x = -31, y = GROUND + 4.0, z = -44 }, "n", "board", GD.board_text(GD.tryit_pad))
	local B, R = cm.PAD_BUILD, cm.PAD_RESULT
	SG.place({ x = B.x + 2, y = GROUND + 6.0, z = B.z + 5.52 }, "n", "plaque", "# YOUR SHAPE\nBuild your shape in this box.")
	SG.place({ x = R.x + 2, y = GROUND + 6.0, z = R.z + 5.52 }, "n", "plaque", "# COPY\nThe lever's copy appears here.")
	for _, lever in ipairs(cm.LEVERS) do
		local word = lever.text:match("^%a: (.*)$")
		SG.place({ x = lever.x, y = GROUND + 1.9, z = cm.LEVER_Z }, "n", "label", "# " .. lever.letter .. "\n" .. word)
	end
	SG.on_wall({ x = 30, y = GROUND + 4.5, z = -30 }, "s", "board", LB.information)
	local words = { "# Words to know" }
	for i = 1, 9 do words[#words + 1] = content.glossary[i] end
	SG.on_wall({ x = 50, y = GROUND + 4.5, z = -30 }, "s", "board", table.concat(words, "\n"))
	-- Gallery 1: the introduction on the north wall, a panel above each display, doorway banners.
	SG.on_wall({ x = 0, y = GROUND + 4.5, z = -4 }, "s", "board", GD.board_text(GD.symmetry_gate))
	for _, d in ipairs(G.displays(content.gate.at)) do
		SG.on_wall({ x = d.look_at.x, y = GROUND + 4.5, z = -30 }, "n", "panel", string.format(LB.display, d.letter))
	end
	SG.on_wall({ x = -40.5, y = GROUND + 5.5, z = -4 }, "s", "banner", "# GALLERY 2\nA history of crystallography")
	SG.on_wall({ x = 21.5, y = GROUND + 5.5, z = -4 }, "s", "banner", "# GALLERY 3\nCrystals at the atomic scale")
	SG.on_wall({ x = -40.5, y = GROUND + 5.5, z = -30 }, "n", "banner", "# WORKSHOP\nThe Try-it Pad")
	SG.on_wall({ x = -0.5, y = GROUND + 5.5, z = -30 }, "n", "banner", "# FOYER\nWay out, welcome and map")
	SG.on_wall({ x = 39.5, y = GROUND + 5.5, z = -30 }, "n", "banner", "# VISITOR INFORMATION\nHow to explore · Ask Prism, the AI tutor")
	-- Gallery 2: the introduction at the far end, then the timeline, alternating west and east.
	SG.on_wall({ x = -32, y = GROUND + 4.5, z = 60 }, "s", "board", LB.gallery2)
	local slots = { 5, 15, 25, 35, 45, 55 }
	for i, h in ipairs(LB.history) do
		local k = math.floor((i - 1) / 2) + 1
		local west = i % 2 == 1
		SG.on_wall({ x = west and X0 or -16, y = GROUND + 3.2, z = slots[k] }, west and "e" or "w", "panel",
			"# " .. h.year .. "  " .. h.who .. "\n" .. h.text)
		-- Above each panel, a diagram of the idea.
		local d = west and 1 or -1
		SG.place_picture({ x = (west and X0 or -16) + d * 0.52, y = GROUND + 6.5, z = slots[k] }, west and "e" or "w",
			"crystalminer_hist_" .. h.year .. ".png", 3.6, 2.7)
	end
	SG.on_wall({ x = L.HAUY.x, y = GROUND + 1.32, z = L.HAUY.z - 1 }, "s", "plaque",
		"# Haüy's idea, in blocks\nIdentical cubes, stacked, make an octahedron with stepped faces. From far away the steps vanish and the faces look flat.")
	-- Gallery 3 and the Portal Hall.
	SG.on_wall({ x = 40, y = GROUND + 4.5, z = -4 }, "n", "board", LB.gallery3)
	SG.on_wall({ x = -10, y = GROUND + 4.5, z = 60 }, "n", "board", LB.portals)
	SG.on_wall({ x = -40.5, y = GROUND + 5.5, z = 60 }, "s", "banner", "# PORTAL HALL\nTo the symmetry worlds")
	SG.on_wall({ x = 21.5, y = GROUND + 5.5, z = 60 }, "s", "banner", "# PORTAL HALL\nTo the symmetry worlds")
	-- Overhead Tier wing banners in the Portal Hall.
	SG.on_wall({ x = -45, y = GROUND + 10.0, z = Z1 }, "s", "banner", "# TIER 1\nFirst symmetries", nil, { tier = 1 })
	SG.on_wall({ x = -25, y = GROUND + 10.0, z = Z1 }, "s", "banner", "# TIER 2\nCombining symmetries", nil, { tier = 2 })
	SG.on_wall({ x = 0, y = GROUND + 10.0, z = Z1 }, "s", "banner", "# TIER 3\nCubic and rotoinversion", nil, { tier = 3 })
	SG.on_wall({ x = 35, y = GROUND + 10.0, z = Z1 }, "s", "banner", "# TIER 4\nLattices, tiles and Free Lab", nil, { tier = 4 })
end

-- Clear the whole volume first: in a world made by an earlier version, regions stood here.
table.insert(cm.on_clear, function()
	cm.fill_fast(X0, X1, GROUND + 1, TOP + 2, Z0 - 17, Z1, "air")
	cm.fill_fast(X0, X1, GROUND, GROUND, Z0 - 17, Z0 - 1, "crystalminer:ground")
	for _, obj in ipairs(core.get_objects_inside_radius({ x = 0, y = 10, z = 12 }, 125)) do
		local e = obj:get_luaentity()
		if e and (e.name == "crystalminer:sign" or e.name == "crystalminer:label") then obj:remove() end
	end
end)

table.insert(cm.before_build, function()
	cm.load_region({ min = { X0, GROUND - 1, Z0 - 17 }, size = { X1 - X0 + 1, TOP + 3, Z1 - Z0 + 18 } })
	if core.get_voxel_manip and core.get_content_id and rawget(_G, "VoxelArea") then
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map({ x = X0, y = GROUND, z = Z0 - 17 }, { x = X1, y = TOP + 1, z = Z1 })
		vm_area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		vm_data = vm:get_data(vm_data_buf)
		local has_p2 = vm.get_param2_data and vm.set_param2_data
		vm_p2 = has_p2 and vm:get_param2_data(vm_p2_buf) or nil
		vm_cids = {}
		vm_c_floor = core.get_content_id("crystalminer:floor")
		pending_doors = {}

		floor_and_roof()
		outer_walls()
		build_forecourt()
		inner_walls()
		hauy_model(L.HAUY.x, L.HAUY.z)

		vm:set_data(vm_data)
		if vm_p2 then vm:set_param2_data(vm_p2) end
		vm:write_to_map(true)

		local doors = pending_doors
		vm_area, vm_data, vm_p2, vm_cids, vm_c_floor, pending_doors = nil, nil, nil, nil, nil, nil
		vm_data_buf, vm_p2_buf = {}, {}
		for _, d in ipairs(doors) do
			cm.place_door(d[1], d[2], d[3], d[4])
		end
	else
		floor_and_roof()
		outer_walls()
		build_forecourt()
		inner_walls()
		hauy_model(L.HAUY.x, L.HAUY.z)
	end
end)

table.insert(cm.on_build, function()
	build_portals()
	build_signs()
end)

-- Museum protection is enforced by the central allowlist in init.lua (using cm.PAD_BUILD / cm.region_at).

table.insert(cm.on_teleport, function(name, id, player)
	if id == "portal_hall" then
		player:set_pos({ x = 0, y = GROUND + 1, z = 70 })
		player:set_look_horizontal(0)
		player:set_look_vertical(0)
		return true
	end
	if id == "foyer" then
		player:set_pos(LB.spawn)
		player:set_look_horizontal(0)
		return true
	end
end)
