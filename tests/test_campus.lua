-- Verification suite for Museum Campus layout, bounds, exact symmetries, 2-fold hedge maze
-- BFS reachability, sign fitting & glyphs, NPC/waypoint air/air clearance, lecterns, and
-- campus.lua Luanti hooks.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local CL = require("campus_layout")
local SG = require("signs")
local S = require("symmetry")
local L = require("lessons")
local D = require("decor")
local content = require("content")
local T = require("testlib")

print("campus")

local plan = CL.build_plan()

local function vkey(x, y, z)
	return x .. "," .. y .. "," .. z
end

-- Unified voxel query across campus nodes + post_nodes (defaulting y == 0 to ground, y > 0 to air).
local function node_at(x, y, z)
	local k = vkey(x, y, z)
	local n = plan.post_map[k] or plan.node_map[k]
	if n then return n.name, n.p2 or 0 end
	if y == 0 then return "crystalminer:ground", 0 end
	return "air", 0
end

local NON_SOLID = {
	["air"] = true,
	["crystalminer:water_tile"] = true,
	["crystalminer:crystal_cyan"] = true,
	["crystalminer:crystal_purple"] = true,
	["crystalminer:crystal_pink"] = true,
	["crystalminer:crystal_amber"] = true,
	["crystalminer:crystal_emerald"] = true,
	["crystalminer:flower_white"] = true,
	["crystalminer:flower_blue"] = true,
	["crystalminer:flower_pink"] = true,
	["crystalminer:plant"] = true,
}

local function is_solid_floor(name)
	return not NON_SOLID[name]
end

local function boxes_overlap_xz(a, b)
	local ax0, ax1 = a.min[1], a.min[1] + a.size[1] - 1
	local az0, az1 = a.min[3], a.min[3] + a.size[3] - 1
	local bx0, bx1 = b.min[1], b.min[1] + b.size[1] - 1
	local bz0, bz1 = b.min[3], b.min[3] + b.size[3] - 1
	return ax0 <= bx1 and bx0 <= ax1 and az0 <= bz1 and bz0 <= az1
end

local function mapblocks(box)
	local n = 1
	for i = 1, 3 do
		n = n * (math.floor((box.min[i] + box.size[i] - 1) / 16) - math.floor(box.min[i] / 16) + 1)
	end
	return n
end

---------------------------------------------------------------------------- 1. Bounds & Collision Isolation

T.run("4 campus boxes match blueprint bounds, 579 mapblocks, and are mutually disjoint", function()
	T.eq(#CL.BOXES, 4, "four campus boxes")
	local expected = {
		campus_south = { min = { -62, -1, -122 }, size = { 125, 22, 55 } },
		campus_west  = { min = { -128, -1, -70 }, size = { 66, 22, 161 } },
		campus_east  = { min = { 63, -1, -70 },   size = { 66, 26, 161 } },
		campus_north = { min = { -66, -1, 91 },   size = { 133, 20, 52 } },
	}
	local total_mb = 0
	for _, b in ipairs(CL.BOXES) do
		local e = expected[b.id]
		T.ok(e ~= nil, "expected box " .. b.id)
		for i = 1, 3 do
			T.eq(b.min[i], e.min[i], b.id .. " min[" .. i .. "]")
			T.eq(b.size[i], e.size[i], b.id .. " size[" .. i .. "]")
		end
		total_mb = total_mb + mapblocks(b)
	end
	T.eq(total_mb, 579, "total campus mapblocks")
	for i = 1, #CL.BOXES do
		for j = i + 1, #CL.BOXES do
			T.ok(not boxes_overlap_xz(CL.BOXES[i], CL.BOXES[j]),
				CL.BOXES[i].id .. " must not overlap " .. CL.BOXES[j].id)
		end
	end
end)

T.run("all 4 campus boxes clear museum, forecourt, all 6 exhibit rooms + LEGACY_BOXES, and all 23 symmetry worlds", function()
	local museum_and_forecourt = { id = "museum_forecourt", min = { -60, -1, -67 }, size = { 121, 23, 158 } }
	local exhibit_and_legacy = {
		{ id = "exhibit_1", min = { -280, -1, -20 }, size = { 35, 32, 35 } },
		{ id = "exhibit_2", min = { 230, -1, -20 },  size = { 35, 32, 35 } },
		{ id = "exhibit_3", min = { -230, -1, -20 }, size = { 35, 32, 35 } },
		{ id = "exhibit_4", min = { 180, -1, -20 },  size = { 35, 32, 35 } },
		{ id = "exhibit_5", min = { -330, -1, -20 }, size = { 35, 32, 35 } },
		{ id = "exhibit_6", min = { 280, -1, -20 },  size = { 35, 32, 35 } },
		{ id = "legacy_1",  min = { -230, -1, -20 }, size = { 41, 38, 47 } },
		{ id = "legacy_2",  min = { 180, -1, -20 },  size = { 35, 26, 31 } },
		{ id = "legacy_3",  min = { -230, -1, -20 }, size = { 31, 17, 35 } },
		{ id = "legacy_4",  min = { 180, -1, -20 },  size = { 35, 17, 31 } },
		{ id = "legacy_5",  min = { 180, -1, -20 },  size = { 35, 36, 31 } },
	}
	local world_boxes = {}
	for _, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		local b = D.extent(r)
		local R = D.ISLAND_RADIUS + 6
		local cz = math.floor((b.z0 + b.z1) / 2)
		local z0 = math.min(cz - R, D.plaza(r).z0 - 4)
		world_boxes[#world_boxes + 1] = {
			id = "world_" .. a.id,
			min = { b.cx - R, -1, z0 },
			size = { 2 * R + 1, b.y1 + 12, cz + R - z0 + 1 },
		}
	end
	T.eq(#world_boxes, 23, "23 symmetry worlds checked")

	for _, cb in ipairs(CL.BOXES) do
		T.ok(not boxes_overlap_xz(cb, museum_and_forecourt), cb.id .. " overlaps museum/forecourt")
		for _, ex in ipairs(exhibit_and_legacy) do
			T.ok(not boxes_overlap_xz(cb, ex), cb.id .. " overlaps " .. ex.id)
		end
		for _, wb in ipairs(world_boxes) do
			T.ok(not boxes_overlap_xz(cb, wb), cb.id .. " overlaps " .. wb.id)
		end
	end
end)

T.run("every campus plan.nodes placement stays strictly inside the 4 campus boxes", function()
	T.ok(#plan.nodes > 5000, "rich architectural build has substantial node count (" .. #plan.nodes .. ")")
	for _, n in ipairs(plan.nodes) do
		local bid = CL.in_campus(n.x, n.y, n.z)
		T.ok(bid ~= nil, "out-of-bounds campus node " .. n.name .. " at " .. n.x .. "," .. n.y .. "," .. n.z)
	end
	-- Gallery 1 side doors (closed) keep museum_shell_gaps() == 0 across y = 1..6.
	for _, sd in ipairs(CL.SIDE_DOORS) do
		for z = sd.z0, sd.z1 do
			T.eq(node_at(sd.x, 1, z), "crystalminer:door_bottom", sd.side .. " side door bottom")
			T.eq(node_at(sd.x, 2, z), "crystalminer:door_top", sd.side .. " side door top")
			T.eq(node_at(sd.x, 3, z), "crystalminer:roof_glass", sd.side .. " side door transom")
			T.eq(node_at(sd.x, 4, z), "crystalminer:stone_brick", sd.side .. " side door lintel")
			T.eq(node_at(sd.x, 5, z), "crystalminer:slate", sd.side .. " side door fascia")
			T.eq(node_at(sd.x, 6, z), "crystalminer:slate", sd.side .. " side door fascia top")
		end
	end
end)

---------------------------------------------------------------------------- 2. Exact Mathematical Symmetries

T.run("both South 23x23 parterres obey exact 4mm (D4) symmetry across all y", function()
	for side, spec in pairs(CL.PARTERRES) do
		local cx, cz, half = spec.cx, spec.cz, spec.half
		T.eq(2 * half + 1, 23, side .. " parterre width is 23")
		for y = 0, 8 do
			for dx = -half, half do
				for dz = -half, half do
					local n0, p0 = node_at(cx + dx, y, cz + dz)
					local ops = {
						{ -dx, dz }, { dx, -dz }, { -dx, -dz },
						{ dz, dx }, { -dz, dx }, { dz, -dx }, { -dz, -dx },
					}
					for _, o in ipairs(ops) do
						local n1, p1 = node_at(cx + o[1], y, cz + o[2])
						T.eq(n1, n0, side .. " parterre 4mm mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
						T.eq(p1, p0, side .. " parterre 4mm param2 mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
					end
				end
			end
		end
	end
end)

T.run("Bragg Reflecting Pool has exact mm2 basin and exact 4mm obelisk + radius-6 spouts", function()
	local P = CL.BRAGG_POOL
	local cx, cz, rx, rz, sr = P.cx, P.cz, P.rx, P.rz, P.spout_r
	-- Entire 27x19 basin obeys exact mm2 symmetry across y = 0..10.
	for y = 0, 10 do
		for dx = -rx, rx do
			for dz = -rz, rz do
				local n0 = node_at(cx + dx, y, cz + dz)
				T.eq(node_at(cx - dx, y, cz + dz), n0, "Bragg pool mirror X at " .. dx .. "," .. y .. "," .. dz)
				T.eq(node_at(cx + dx, y, cz - dz), n0, "Bragg pool mirror Z at " .. dx .. "," .. y .. "," .. dz)
				T.eq(node_at(cx - dx, y, cz - dz), n0, "Bragg pool 2-fold at " .. dx .. "," .. y .. "," .. dz)
			end
		end
	end
	-- Central 13x13 obelisk + equal-radius ±6 cardinal spouts obey exact 4mm symmetry across y = 0..10.
	for y = 0, 10 do
		for dx = -sr, sr do
			for dz = -sr, sr do
				local n0 = node_at(cx + dx, y, cz + dz)
				for _, o in ipairs({ { -dx, dz }, { dx, -dz }, { dz, dx }, { -dz, dx }, { dz, -dx }, { -dz, -dx } }) do
					T.eq(node_at(cx + o[1], y, cz + o[2]), n0,
						"Bragg 4mm obelisk/spouts mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
				end
			end
		end
	end
	-- Verify all 4 cardinal spouts exist at exact radius 6 and obelisk reaches y = 10.
	T.eq(node_at(cx, 10, cz), "crystalminer:crystal_amber", "central obelisk apex at y=10")
	for _, d in ipairs({ { sr, 0 }, { -sr, 0 }, { 0, sr }, { 0, -sr } }) do
		T.eq(node_at(cx + d[1], 4, cz + d[2]), "crystalminer:crystal_cyan", "cardinal spout at radius 6")
	end
	-- Verify water_tile always sits over non-ground basin bed (zero ground.png bleed-through).
	for _, n in ipairs(plan.nodes) do
		if n.name == "crystalminer:water_tile" then
			T.eq(n.y, 1, "water_tile placed at y=1")
			local below = node_at(n.x, 0, n.z)
			T.ok(below ~= "crystalminer:ground" and below ~= "air",
				"water_tile at " .. n.x .. "," .. n.z .. " sits over solid basin bed (" .. below .. ")")
		end
	end
end)

T.run("Observatory dome Laue skylight obeys exact 4mm symmetry", function()
	local cx, cz = CL.OBSERVATORY.cx, CL.OBSERVATORY.cz
	local glass_count = 0
	for y = 11, 21 do
		for dx = -16, 16 do
			for dz = -16, 16 do
				local n0 = node_at(cx + dx, y, cz + dz)
				if n0 == "crystalminer:roof_glass" then glass_count = glass_count + 1 end
				for _, o in ipairs({ { -dx, dz }, { dx, -dz }, { dz, dx }, { -dz, dx } }) do
					T.eq(node_at(cx + o[1], y, cz + o[2]), n0,
						"Observatory dome 4mm mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
				end
			end
		end
	end
	T.ok(glass_count >= 24, "Laue skylight has visible glass spots (" .. glass_count .. ")")
end)

---------------------------------------------------------------------------- 3. 2-Fold Hedge Maze Symmetry & BFS

T.run("Hedge Maze has exact 180° rotational symmetry around (-101, 25), is non-4-fold, and BFS-connects all 4 entrances", function()
	local M = CL.MAZE_SPEC
	local cx, cz, R = M.cx, M.cz, M.radius
	local rot90_diffs = 0
	for y = 0, 4 do
		for dx = -R, R do
			for dz = -R, R do
				local n0, p0 = node_at(cx + dx, y, cz + dz)
				local n1, p1 = node_at(cx - dx, y, cz - dz)
				T.eq(n1, n0, "Maze 180° symmetry mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
				T.eq(p1, p0, "Maze 180° param2 mismatch at (" .. dx .. "," .. y .. "," .. dz .. ")")
				if y == 1 then
					local n90 = node_at(cx - dz, y, cz + dx)
					if n90 ~= n0 then rot90_diffs = rot90_diffs + 1 end
				end
			end
		end
	end
	T.ok(rot90_diffs > 0, "Maze breaks 90° symmetry (genuinely 2-fold, diffs=" .. rot90_diffs .. ")")
	T.eq(node_at(cx, 1, cz), "crystalminer:crystal_emerald", "central emerald crystal at (-101,1,25)")
	T.eq(node_at(cx, 0, cz), "crystalminer:mosaic_2", "central mosaic_2 courtyard")

	-- BFS on walkable tiles (air at y=1 and y=2, solid floor at y=0) from all 4 cardinal entrances
	-- to Maze Wanderer Tessa's cell (-99, 1, 25) in the central courtyard.
	local function walkable(x, z)
		if x < cx - R or x > cx + R or z < cz - R or z > cz + R then return false end
		local n0 = node_at(x, 0, z)
		local n1 = node_at(x, 1, z)
		local n2 = node_at(x, 2, z)
		return is_solid_floor(n0) and n1 == "air" and n2 == "air"
	end

	local goal_x, goal_z = -99, 25
	T.ok(walkable(goal_x, goal_z), "Tessa cell (-99, 1, 25) is walkable")
	for _, ent in ipairs(M.entrances) do
		T.ok(walkable(ent.x, ent.z), "Maze entrance " .. ent.id .. " is walkable")
		local q = { { ent.x, ent.z } }
		local head, seen, reached = 1, { [ent.x .. "," .. ent.z] = true }, false
		while head <= #q do
			local cur = q[head]
			head = head + 1
			if cur[1] == goal_x and cur[2] == goal_z then
				reached = true
				break
			end
			for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
				local nx, nz = cur[1] + d[1], cur[2] + d[2]
				local k = nx .. "," .. nz
				if not seen[k] and walkable(nx, nz) then
					seen[k] = true
					q[#q + 1] = { nx, nz }
				end
			end
		end
		T.ok(reached, "BFS reaches central courtyard (-99, 25) from " .. ent.id .. " entrance")
	end
end)

---------------------------------------------------------------------------- 4. NPCs, Waypoints, Café Rugs & Library Stairs

T.run("all 10 campus NPC spots are strictly air/air over solid floor", function()
	T.eq(#CL.NPC_SPOTS, 10, "10 campus NPC spots verified")
	for _, npc in ipairs(CL.NPC_SPOTS) do
		local floor = node_at(npc.x, npc.y - 1, npc.z)
		local feet  = node_at(npc.x, npc.y, npc.z)
		local head  = node_at(npc.x, npc.y + 1, npc.z)
		T.ok(is_solid_floor(floor), npc.name .. " floor at y-1 must be solid, got " .. floor)
		T.eq(feet, "air", npc.name .. " feet cell (" .. npc.x .. "," .. npc.y .. "," .. npc.z .. ") must be air")
		T.eq(head, "air", npc.name .. " head cell (" .. npc.x .. "," .. (npc.y + 1) .. "," .. npc.z .. ") must be air")
	end
	-- Also check customer side of Café Lattice espresso counter (-90, 1, -20) is clear.
	T.eq(node_at(-90, 1, -20), "air", "cafe customer spot air")
	T.eq(node_at(-90, 2, -20), "air", "cafe customer head air")
	-- Verify Café Lattice rugs stay strictly within x = -84..-80 and x = -76..-72.
	for _, n in ipairs(plan.nodes) do
		if (n.name == "crystalminer:rug_amber" or n.name == "crystalminer:rug_teal")
			and n.x >= -94 and n.x <= -70 and n.z >= -32 and n.z <= -8 then
			local ok_x = (n.x >= -84 and n.x <= -80) or (n.x >= -76 and n.x <= -72)
			T.ok(ok_x, "Café Lattice rug at x=" .. n.x .. ",z=" .. n.z .. " outside allowed strips")
		end
	end
end)

T.run("all 6 campus /goto waypoints stand air/air over solid floor", function()
	for _, id in ipairs(CL.WAYPOINT_ORDER) do
		local wp = CL.WAYPOINTS[id]
		T.ok(wp ~= nil, "waypoint " .. id)
		if id ~= "help_desk" then
			local p = wp.pos
			T.ok(is_solid_floor(node_at(p.x, p.y - 1, p.z)), id .. " waypoint floor solid")
			T.eq(node_at(p.x, p.y, p.z), "air", id .. " waypoint feet air")
			T.eq(node_at(p.x, p.y + 1, p.z), "air", id .. " waypoint head air")
		end
	end
end)

T.run("Royal Library grand staircase is walkable from /goto library (76,1,-16) to Owen (80,7,-15)", function()
	local function can_stand(x, y, z)
		if x < 73 or x > 107 or z < -33 or z > 3 or y < 1 or y > 10 then return false end
		return is_solid_floor(node_at(x, y - 1, z))
			and node_at(x, y, z) == "air"
			and node_at(x, y + 1, z) == "air"
	end
	local start = { 76, 1, -16 }
	local goal_k = vkey(80, 7, -15)
	T.ok(can_stand(76, 1, -16), "library entrance walkable")
	T.ok(can_stand(80, 7, -15), "Owen 2F mezzanine cell walkable")
	local q = { start }
	local head, seen, reached = 1, { [vkey(76, 1, -16)] = true }, false
	while head <= #q do
		local c = q[head]
		head = head + 1
		local ck = vkey(c[1], c[2], c[3])
		if ck == goal_k then reached = true; break end
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local nx, nz = c[1] + d[1], c[3] + d[2]
			for dy = -1, 1 do
				local ny = c[2] + dy
				local nk = vkey(nx, ny, nz)
				if not seen[nk] and can_stand(nx, ny, nz) then
					-- Stepping up requires head clearance at current column's y+2.
					if dy <= 0 or node_at(c[1], c[2] + 2, c[3]) == "air" then
						seen[nk] = true
						q[#q + 1] = { nx, ny, nz }
					end
				end
			end
		end
	end
	T.ok(reached, "3D walkable BFS connects Library GF entrance to 2F Mezzanine Owen")
	-- Verify every 2F railing post rests on a solid y = 6 floor block (zero floating railings).
	for _, n in ipairs(plan.nodes) do
		if n.name == "crystalminer:post" and n.x >= 73 and n.x <= 107 and n.z >= -33 and n.z <= 3 and n.y == 7 then
			T.ok(is_solid_floor(node_at(n.x, 6, n.z)),
				"Library 2F railing post at " .. n.x .. "," .. n.z .. " rests on solid floor")
		end
	end
end)

---------------------------------------------------------------------------- 5. Signs, Glyphs, Lowercase & Anti-Leak

T.run("every campus sign fits SG.texture with 0 unknown glyphs, lowercase crystalminer, and zero Mystery Lab leaks", function()
	T.ok(#plan.signs >= 18, "at least 18 campus signs (" .. #plan.signs .. ")")
	local forbidden = { "4/m", "four%-fold horizontal", "CrystalMiner", "Crystalminer" }
	for _, s in ipairs(plan.signs) do
		local tex, fits, w, h = SG.texture(s.format, s.text, s.opts)
		T.ok(fits, s.where .. " does not fit format " .. s.format)
		T.ok(#tex < 60000, s.where .. " texture too long: " .. #tex)
		T.eq(h % SG.STEP, 0, s.where .. " height step")
		T.ok(w > 0 and h > 0, s.where .. " positive dimensions")
		-- Check every non-'?' character decodes to a known sign_metrics.lua glyph (no fallback '?'=63).
		local cleaned = s.text:gsub("%?", ""):gsub("\n", " ")
		for _, cp in ipairs(SG.codepoints(cleaned)) do
			T.ok(cp ~= 63, s.where .. " has unsupported glyph in: " .. s.text:sub(1, 80))
		end
		for _, pat in ipairs(forbidden) do
			T.ok(not s.text:find(pat), s.where .. " matches forbidden pattern " .. pat)
		end
		-- Every on_wall sign has a solid wall node behind it and clear air immediately in front.
		if s.kind == "on_wall" then
			local DIR = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
			local d = DIR[s.dir]
			local wx, wy, wz = math.floor(s.pos.x + 0.5), math.floor(s.pos.y + 0.5), math.floor(s.pos.z + 0.5)
			T.ok(node_at(wx, wy, wz) ~= "air", s.where .. " has solid backing at " .. wx .. "," .. wy .. "," .. wz)
			T.eq(node_at(wx + d[1], wy, wz + d[2]), "air", s.where .. " has clear air in front")
		end
	end
end)

---------------------------------------------------------------------------- 6. Lecterns & Book Catalog

T.run("all campus lecterns match the 14-book catalog and sit at expected landmarks", function()
	T.eq(#plan.lecterns, 9, "9 campus lecterns (4 Library GF + 2 Library 2F + 1 Observatory + 1 Amphitheatre + 1 Promenade)")
	local by_pos = {}
	for _, lec in ipairs(plan.lecterns) do
		T.ok(CL.BOOK_CATALOG[lec.book_id] == true, "unknown book_id " .. tostring(lec.book_id))
		T.ok(type(lec.infotext) == "string" and #lec.infotext > 0, "lectern infotext set")
		T.eq(node_at(lec.pos.x, lec.pos.y, lec.pos.z), "crystalminer:lectern", "lectern placed in plan")
		T.ok(is_solid_floor(node_at(lec.pos.x, lec.pos.y - 1, lec.pos.z)), "lectern rests on solid floor")
		by_pos[vkey(lec.pos.x, lec.pos.y, lec.pos.z)] = lec.book_id
	end
	T.eq(by_pos[vkey(-96, 2, 62)], "field_guide_habits", "Amphitheatre stage lectern")
	T.eq(by_pos[vkey(4, 1, 104)], "field_guide_habits", "North Promenade lectern")
	T.eq(by_pos[vkey(98, 1, 35)], "xray_invisible_atoms", "Observatory lectern")
	T.eq(by_pos[vkey(83, 1, -19)], "space_groups_230", "Library GF space_groups_230")
	T.eq(by_pos[vkey(83, 1, -11)], "pentagon_tile_tragedy", "Library GF pentagon_tile_tragedy")
	T.eq(by_pos[vkey(94, 1, -19)], "bragg_dinner_table", "Library GF bragg_dinner_table")
	T.eq(by_pos[vkey(94, 1, -11)], "mirror_inversion_riddles", "Library GF mirror_inversion_riddles")
	T.eq(by_pos[vkey(77, 7, -20)], "hauy_dropped_calcite", "Library 2F hauy_dropped_calcite")
	T.eq(by_pos[vkey(77, 7, -10)], "shechtman_impossible_spot", "Library 2F shechtman_impossible_spot")
end)

---------------------------------------------------------------------------- 7. campus.lua Hook & /goto Smoke Test

T.run("campus.lua registers extra_boxes, hooks, lecterns, doors, signs, and /goto waypoints cleanly", function()
	local world, metas, placed_doors, placed_signs = {}, {}, {}, {}
	local cm = {
		GROUND_Y = 0,
		extra_boxes = {},
		on_clear = {},
		before_build = {},
		on_build = {},
		on_teleport = {},
		load = function(name) return require(name) end,
		load_region = function() end,
		fill_fast = function(x0, x1, y0, y1, z0, z1, name)
			-- Lightweight marker for clear coverage check.
			world["_clear_" .. x0 .. "_" .. z0 .. "_" .. name] = true
		end,
		place_door = function(pos, along, open, mirror)
			placed_doors[#placed_doors + 1] = { pos = pos, along = along, open = open, mirror = mirror }
			world[vkey(pos.x, pos.y, pos.z)] = { name = "crystalminer:door_bottom" }
			world[vkey(pos.x, pos.y + 1, pos.z)] = { name = "crystalminer:door_top" }
		end,
		SG = {
			on_wall = function(pos, dir, format, text)
				placed_signs[#placed_signs + 1] = { pos = pos, dir = dir, format = format, text = text }
			end,
			place = function(pos, dir, format, text)
				placed_signs[#placed_signs + 1] = { pos = pos, dir = dir, format = format, text = text }
			end,
		},
	}
	local env = setmetatable({
		crystalminer = cm,
		core = {
			get_current_modname = function() return "crystalminer" end,
			get_modpath = function() return "mods/crystalminer" end,
			get_objects_inside_radius = function() return {} end,
			set_node = function(pos, node)
				world[vkey(pos.x, pos.y, pos.z)] = node
			end,
			get_meta = function(pos)
				local k = vkey(pos.x, pos.y, pos.z)
				metas[k] = metas[k] or {}
				return {
					set_string = function(_, key, val) metas[k][key] = val end,
					get_string = function(_, key) return metas[k][key] or "" end,
				}
			end,
		},
	}, { __index = _G })

	setfenv(assert(loadfile("mods/crystalminer/campus.lua")), env)()
	T.eq(#cm.extra_boxes, 4, "registered 4 extra_boxes")
	T.eq(#cm.on_clear, 1, "registered on_clear")
	T.eq(#cm.before_build, 1, "registered before_build")
	T.eq(#cm.on_build, 1, "registered on_build")
	T.eq(#cm.on_teleport, 1, "registered on_teleport")

	cm.on_clear[1]()
	cm.before_build[1]()
	cm.on_build[1]()

	T.eq(#placed_doors, 6, "6 door leaves placed (4 Gallery 1 side doors + 2 Library doors)")
	T.eq(#placed_signs, #plan.signs, "all campus signs placed")
	T.eq(metas[vkey(83, 1, -19)].book_id, "space_groups_230", "Library lectern meta written")
	T.eq(metas[vkey(98, 1, 35)].book_id, "xray_invisible_atoms", "Observatory lectern meta written")
	T.eq(metas[vkey(-96, 2, 62)].book_id, "field_guide_habits", "Amphitheatre lectern meta written")
	T.eq(metas[vkey(4, 1, 104)].book_id, "field_guide_habits", "Promenade lectern meta written")

	-- Verify all 7 /goto waypoints in cm.on_teleport.
	for _, id in ipairs(CL.WAYPOINT_ORDER) do
		local got_pos, got_yaw, got_pitch
		local player = {
			set_pos = function(_, p) got_pos = p end,
			set_look_horizontal = function(_, y) got_yaw = y end,
			set_look_vertical = function(_, v) got_pitch = v end,
		}
		T.eq(cm.on_teleport[1]("tester", id, player), true, "/goto " .. id .. " handled")
		local wp = CL.WAYPOINTS[id]
		T.eq(got_pos.x, wp.pos.x, id .. " x")
		T.eq(got_pos.y, wp.pos.y, id .. " y")
		T.eq(got_pos.z, wp.pos.z, id .. " z")
		T.eq(got_yaw, wp.yaw, id .. " yaw")
		T.eq(got_pitch, 0, id .. " pitch")
	end
	T.eq(cm.on_teleport[1]("tester", "nonexistent_place", {}), false, "unknown /goto returns false")
end)

T.run("campus.lua VoxelManip batch writer writes nodes and param2 accurately", function()
	local vm_writes, cids, next_cid = 0, {}, 1
	local last_data, last_p2
	local cm = {
		GROUND_Y = 0,
		extra_boxes = {},
		on_clear = {},
		before_build = {},
		on_build = {},
		on_teleport = {},
		load = function(name) return require(name) end,
		load_region = function() end,
		fill_fast = function() end,
		place_door = function() end,
		SG = { on_wall = function() end, place = function() end },
	}
	local mock_va = {
		new = function(_, edges)
			local min = edges.MinEdge
			local sx = edges.MaxEdge.x - min.x + 1
			local sy = edges.MaxEdge.y - min.y + 1
			return {
				index = function(_, x, y, z)
					return (z - min.z) * sy * sx + (y - min.y) * sx + (x - min.x) + 1
				end,
			}
		end,
	}
	local env = setmetatable({
		crystalminer = cm,
		VoxelArea = mock_va,
		core = {
			get_current_modname = function() return "crystalminer" end,
			get_modpath = function() return "mods/crystalminer" end,
			get_objects_inside_radius = function() return {} end,
			get_content_id = function(name)
				if not cids[name] then cids[name] = next_cid; next_cid = next_cid + 1 end
				return cids[name]
			end,
			get_voxel_manip = function()
				local d, p2 = {}, {}
				return {
					read_from_map = function(_, p1, p2p) return p1, p2p end,
					get_data = function() return d end,
					get_param2_data = function() return p2 end,
					set_data = function(_, nd) last_data = nd end,
					set_param2_data = function(_, np) last_p2 = np end,
					write_to_map = function(_, calc) T.eq(calc, true, "calc lighting enabled"); vm_writes = vm_writes + 1 end,
				}
			end,
			set_node = function() end,
			get_meta = function() return { set_string = function() end } end,
		},
	}, { __index = _G })
	-- Temporarily expose VoxelArea on _G because campus.lua checks rawget(_G, "VoxelArea").
	local saved_va = rawget(_G, "VoxelArea")
	rawset(_G, "VoxelArea", mock_va)
	local ok, err = pcall(function()
		setfenv(assert(loadfile("mods/crystalminer/campus.lua")), env)()
		cm.before_build[1]()
	end)
	rawset(_G, "VoxelArea", saved_va)
	T.ok(ok, "VoxelManip build succeeded: " .. tostring(err))
	T.eq(vm_writes, 4, "4 VoxelManip batch writes (one per campus box)")
	T.ok(last_data ~= nil and last_p2 ~= nil, "data and param2 buffers written")
	T.ok(cids["crystalminer:water_tile"] ~= nil and cids["crystalminer:copper_roof"] ~= nil, "scenery cids resolved lazily")
end)

T.finish()
