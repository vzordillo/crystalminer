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

T.run("every campus sign has full 3D solid backing, clear 2-block corridor (3-block in Library), bottom >= 0.50, and valid glyphs", function()
	T.ok(#plan.signs >= 30, "at least 30 campus signs (" .. #plan.signs .. ")")
	local forbidden = { "4/m", "four%-fold horizontal", "CrystalMiner", "Crystalminer" }
	local DIR = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
	local TANG = { n = { 1, 0 }, s = { 1, 0 }, e = { 0, 1 }, w = { 0, 1 } }
	local library_shelf_count, monument_plaque_count = 0, 0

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

		local wn, hn = w / SG.PX, h / SG.PX
		local px, py, pz = s.pos.x, s.pos.y + (s.dy or 0), s.pos.z
		local bot, top = py - hn / 2, py + hn / 2
		-- Zero floor clipping across all campus signs (floor top is y = 0.50).
		T.ok(bot >= 0.50, string.format("%s clips floor (bot=%.2f)", s.where, bot))
		if s.where:find("^north monument") then
			monument_plaque_count = monument_plaque_count + 1
			T.ok(bot >= 0.57, string.format("%s plinth plaque bot=%.2f < 0.57", s.where, bot))
		end

		-- Full 3D backing (width x height) and viewing corridor check for every on_wall sign.
		if s.kind == "on_wall" then
			local d, t = DIR[s.dir], TANG[s.dir]
			local y0 = math.floor(bot + 0.5 + 1e-6)
			local y1 = math.floor(top + 0.5 - 1e-6)
			local cx_t = (t[1] ~= 0) and px or pz
			local c0 = math.floor(cx_t - wn / 2 + 0.5 + 1e-6)
			local c1 = math.floor(cx_t + wn / 2 + 0.5 - 1e-6)
			local is_lib_shelf = s.where:find("^library shelf") or s.where == "library mezzanine plaque"
			if is_lib_shelf then library_shelf_count = library_shelf_count + 1 end
			local corridor_depth = is_lib_shelf and 3 or 2

			for c = c0, c1 do
				local bx = (t[1] ~= 0) and c or math.floor(px + 0.5)
				local bz = (t[2] ~= 0) and c or math.floor(pz + 0.5)
				for yy = y0, y1 do
					local back = node_at(bx, yy, bz)
					T.ok(back ~= "air" and back ~= "crystalminer:roof_glass" and is_solid_floor(back),
						string.format("%s unbacked at (%d,%d,%d)=%s", s.where, bx, yy, bz, back))
					if is_lib_shelf then
						T.eq(back, "crystalminer:wood_beam",
							string.format("%s must mount on wood_beam frieze, not %s at (%d,%d,%d)", s.where, back, bx, yy, bz))
					end
					for depth = 1, corridor_depth do
						local fx, fz = bx + d[1] * depth, bz + d[2] * depth
						local front = node_at(fx, yy, fz)
						T.eq(front, "air",
							string.format("%s corridor blocked at depth %d (%d,%d,%d)=%s", s.where, depth, fx, yy, fz, front))
					end
				end
			end
		end
	end
	T.eq(library_shelf_count, 7, "all 6 GF library shelf plaques + 2F mezzanine plaque verified on wood_beam friezes")
	T.eq(monument_plaque_count, 3, "all 3 North Promenade monument plaques verified above floor")

	-- Verify all 8 freestanding steles are 3-wide architectural steles (slate/stone_brick/marble).
	local steles = {
		{ 0, -78, "n" }, { 0, -102, "s" }, { -33, -77, "n" }, { 33, -77, "n" },
		{ -83, 21, "e" }, { -75, 16, "s" }, { -84, 63, "e" }, { 90, 35, "s" },
	}
	for _, st in ipairs(steles) do
		local perp = (st[3] == "n" or st[3] == "s") and { 1, 0 } or { 0, 1 }
		for d = -1, 1 do
			local sx, sz = st[1] + perp[1] * d, st[2] + perp[2] * d
			T.eq(node_at(sx, 1, sz), "crystalminer:slate", "3-wide stele base at " .. sx .. "," .. sz)
			T.eq(node_at(sx, 2, sz), "crystalminer:stone_brick", "3-wide stele body at " .. sx .. "," .. sz)
			T.eq(node_at(sx, 3, sz), "crystalminer:marble", "3-wide stele cap at " .. sx .. "," .. sz)
		end
	end
end)

T.run("interactive campus metadata covers library shelves, chalkboards, diffractometer, cafe, maze, stage, and monuments", function()
	T.ok(#plan.meta_nodes >= 300, "rich campus interactive metadata (" .. #plan.meta_nodes .. ")")
	local function meta_at(x, y, z)
		local entry = plan.meta_map[vkey(x, y, z)]
		return entry and entry.fields or nil
	end
	-- Every meta_node must sit on a real non-air node.
	for _, mn in ipairs(plan.meta_nodes) do
		local nm = node_at(mn.pos.x, mn.pos.y, mn.pos.z)
		T.ok(nm ~= "air", "meta_node on air at " .. vkey(mn.pos.x, mn.pos.y, mn.pos.z))
		T.ok(type(mn.fields.infotext) == "string" and #mn.fields.infotext > 0,
			"meta_node missing infotext at " .. vkey(mn.pos.x, mn.pos.y, mn.pos.z))
	end
	-- Every Royal Library bookshelf block (GF + 2F) has valid book_id and shelf_name.
	local lib_shelves = 0
	for _, n in ipairs(plan.nodes) do
		if n.name == "crystalminer:bookshelf" and n.x >= 72 and n.x <= 108 and n.z >= -34 and n.z <= 4 then
			local m = meta_at(n.x, n.y, n.z)
			T.ok(m ~= nil, "library bookshelf missing meta at " .. vkey(n.x, n.y, n.z))
			T.ok(CL.BOOK_CATALOG[m.book_id] == true, "library bookshelf unknown book_id " .. tostring(m.book_id))
			T.ok(type(m.shelf_name) == "string" and #m.shelf_name > 0, "library bookshelf shelf_name")
			lib_shelves = lib_shelves + 1
		end
	end
	T.ok(lib_shelves >= 200, "all GF and 2F library bookshelves tagged (" .. lib_shelves .. ")")
	-- Every chalkboard on campus opens Bragg's Law Lab.
	local chalk_count = 0
	for _, n in ipairs(plan.nodes) do
		if n.name == "crystalminer:chalkboard" then
			local m = meta_at(n.x, n.y, n.z)
			T.ok(m and m.interact == "bragg_lab", "campus chalkboard bragg_lab at " .. vkey(n.x, n.y, n.z))
			chalk_count = chalk_count + 1
		end
	end
	T.ok(chalk_count >= 40, "all campus chalkboards tagged (" .. chalk_count .. ")")
	-- Observatory central Diffractometer.
	T.eq(meta_at(94, 3, 42).interact, "diffractometer", "diffractometer crystal block")
	T.eq(meta_at(94, 4, 42).interact, "diffractometer", "diffractometer crystal cluster")
	-- R2-19: All 3 Observatory diffractometer nodes & README.md use ZOLZ labels (no stale "Laue scan" or "Virtual Laue").
	for _, dp in ipairs({ { 94, 3, 42 }, { 94, 4, 42 }, { 90, 3, 42 } }) do
		local dm = meta_at(dp[1], dp[2], dp[3])
		T.eq(dm and dm.interact, "diffractometer", "diffractometer interact at " .. vkey(dp[1], dp[2], dp[3]))
		T.eq(dm and dm.infotext, "X-Ray Diffractometer (click to open ZOLZ diffraction viewer)",
			"diffractometer ZOLZ tooltip at " .. vkey(dp[1], dp[2], dp[3]))
		T.ok(dm and dm.infotext:find("Laue scan", 1, true) == nil, "no stale 'Laue scan' tooltip")
	end
	local readme_f = assert(io.open("README.md", "rb"))
	local readme = readme_f:read("*a"); readme_f:close()
	T.ok(readme:find("Virtual Laue Diffractometer", 1, true) == nil,
		"README.md does not use stale 'Virtual Laue Diffractometer' label")
	T.ok(readme:find("Reciprocal-Space (ZOLZ) Diffractometer", 1, true) ~= nil,
		"README.md uses accurate 'Reciprocal-Space (ZOLZ) Diffractometer' label")
	-- Café Lattice espresso counter.
	for z = -23, -17 do
		T.eq(meta_at(-91, 1, z).interact, "cafe_menu", "cafe counter at z=" .. z)
	end
	-- 2-Fold Hedge Maze 4 cardinal start beacons & central emerald finish.
	for _, bpos in ipairs({ { -99, 2, 42 }, { -103, 2, 8 }, { -84, 2, 23 }, { -118, 2, 27 } }) do
		T.eq(node_at(bpos[1], bpos[2], bpos[3]), "crystalminer:crystal_block_amber", "maze start beacon block")
		T.eq(meta_at(bpos[1], bpos[2], bpos[3]).interact, "maze_start", "maze start beacon meta")
	end
	T.eq(meta_at(-101, 1, 25).interact, "maze_finish", "maze finish emerald")
	-- Symmetry Amphitheatre stage console (keeping Prof. Symmetry and lectern clear).
	T.eq(node_at(-93, 2, 60), "crystalminer:slate", "stage console pedestal")
	T.eq(node_at(-93, 3, 60), "crystalminer:crystal_block_cyan", "stage console crystal")
	T.eq(meta_at(-93, 3, 60).interact, "stage_demo", "stage console meta")
	-- Bragg Pool obelisk & North Promenade crystal monuments.
	T.eq(meta_at(0, 3, -90).interact, "specimen", "Bragg obelisk specimen interact")
	T.eq(meta_at(0, 4, -90).specimen, "fluorite", "Bragg obelisk specimen")
	T.eq(meta_at(-32, 3, 114).specimen, "emerald", "North emerald monument specimen")
	T.eq(meta_at(0, 3, 118).specimen, "amber", "North amber monument specimen")
	T.eq(meta_at(32, 3, 114).specimen, "quartz", "North amethyst monument specimen")
end)

T.run("furniture.lua wires sittable benches, raised plinth plaques (y=1.32), and interior interactive metadata", function()
	local registered, nodes, metas, signs = {}, {}, {}, {}
	local cm = {
		GROUND_Y = 0,
		content = content,
		lobby = { Z0 = -50 },
		on_build = {},
		when_ready = function() end,
		node_sounds = function() return {} end,
		load = function(name) return require(name) end,
		sit_toggle = function(pos, n, player) registered._sat = { pos = pos, node = n, player = player } end,
		SG = {
			on_wall = function(wall, dir, format, text)
				signs[#signs + 1] = { wall = wall, dir = dir, format = format, text = text }
			end,
			place = function() end,
			place_picture = function() end,
		},
	}
	local env = setmetatable({
		crystalminer = cm,
		core = {
			get_current_modname = function() return "crystalminer" end,
			get_modpath = function() return "mods/crystalminer" end,
			register_node = function(name, def) registered[name] = def end,
			set_node = function(pos, node) nodes[vkey(pos.x, pos.y, pos.z)] = node end,
			get_node = function(pos) return nodes[vkey(pos.x, pos.y, pos.z)] or { name = "air" } end,
			get_meta = function(pos)
				local k = vkey(pos.x, pos.y, pos.z)
				metas[k] = metas[k] or {}
				return {
					set_string = function(_, mk, mv) metas[k][mk] = mv end,
					get_string = function(_, mk) return metas[k][mk] or "" end,
				}
			end,
		},
	}, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/furniture.lua")), env)({})
	cm.furnish()

	-- Bench right-click delegates to cm.sit_toggle.
	local bench_def = registered["crystalminer:bench"]
	T.ok(bench_def and type(bench_def.on_rightclick) == "function", "bench has on_rightclick")
	bench_def.on_rightclick({ x = 0, y = 1, z = -9 }, { name = "crystalminer:bench" }, "tester")
	T.ok(registered._sat and registered._sat.player == "tester", "bench delegates to cm.sit_toggle")

	-- All 9 museum sculpture plaques raised to y = 1.32 (bottom edge >= 0.57, zero floor clipping),
	-- Help Desk plaque sits at y = 4.0 clear of Concierge Aura, and all 7 r >= 2 sculptures place
	-- 3-wide y = 2 marble frontispieces so zero plaque top overhangs into open air.
	local sc_plaques, help_y = 0, nil
	for _, sg in ipairs(signs) do
		local _, fits, _, h = SG.texture(sg.format, sg.text)
		T.ok(fits, "furniture sign fits")
		local bot = sg.wall.y - (h / SG.PX) / 2
		T.ok(bot >= 0.57, string.format("furniture sign bottom %.2f >= 0.57", bot))
		if math.abs(sg.wall.y - 1.32) < 1e-6 then sc_plaques = sc_plaques + 1 end
		if sg.text:find("^# Help & AI Support Desk\n") then help_y = sg.wall.y end
	end
	T.eq(sc_plaques, 9, "all 9 sculpture plinth plaques at y = 1.32")
	T.eq(help_y, 4.0, "Help & AI Support Desk plaque raised to y = 4.0 above Concierge Aura")
	for _, sc in ipairs(require("sculptures").list) do
		local scx, scz = sc.at[1], sc.at[2]
		local r = 1
		for _, b in ipairs(sc.blocks) do r = math.max(r, math.abs(b[1]), math.abs(b[3])) end
		r = math.min(r, 3)
		for dx = -1, 1 do
			local fn = nodes[vkey(scx + dx, 2, scz - r)]
			T.ok(fn ~= nil and fn.name ~= "air",
				"sculpture " .. sc.id .. " plaque top is backed at y=2, dx=" .. dx)
		end
	end

	-- Verify furniture.lua VoxelManip batching matches fallback 100% in 1 VM write with 0 set_node/get_node calls.
	local vm_nodes, vm_metas, vm_writes, vm_sets, vm_gets = {}, {}, 0, 0, 0
	local cids, cid_to_name, next_cid = { ["air"] = 1 }, { [1] = "air" }, 2
	local function cid_of(nm)
		if not cids[nm] then cids[nm] = next_cid; cid_to_name[next_cid] = nm; next_cid = next_cid + 1 end
		return cids[nm]
	end
	local mock_va = {
		new = function(_, o)
			local min_e, max_e = o.MinEdge, o.MaxEdge
			local sx, sy = max_e.x - min_e.x + 1, max_e.y - min_e.y + 1
			return { index = function(_, x, y, z) return (z - min_e.z) * sy * sx + (y - min_e.y) * sx + (x - min_e.x) + 1 end }
		end,
	}
	local cm_vm = {
		GROUND_Y = 0, content = content, lobby = { Z0 = -50 }, on_build = {},
		when_ready = function() end, node_sounds = function() return {} end,
		load = function(name) return require(name) end, sit_toggle = function() end,
		SG = { on_wall = function() end, place = function() end, place_picture = function() end },
	}
	local saved_va = rawget(_G, "VoxelArea")
	rawset(_G, "VoxelArea", mock_va)
	local ok_fvm, err_fvm = pcall(function()
		local env_vm = setmetatable({
			crystalminer = cm_vm,
			core = {
				get_current_modname = function() return "crystalminer" end,
				get_modpath = function() return "mods/crystalminer" end,
				register_node = function() end,
				get_content_id = cid_of,
				set_node = function() vm_sets = vm_sets + 1 end,
				get_node = function() vm_gets = vm_gets + 1; return { name = "air" } end,
				get_voxel_manip = function()
					local emin, emax, area, buf, p2buf
					return {
						read_from_map = function(_, p1, p2)
							emin, emax = p1, p2
							area = mock_va:new({ MinEdge = emin, MaxEdge = emax })
							buf, p2buf = {}, {}
							for z = emin.z, emax.z do
								for y = emin.y, emax.y do
									for x = emin.x, emax.x do
										local vi = area:index(x, y, z)
										buf[vi] = 1
										p2buf[vi] = 0
									end
								end
							end
							return emin, emax
						end,
						get_data = function() return buf end,
						get_param2_data = function() return p2buf end,
						set_data = function(_, d) buf = d end,
						set_param2_data = function(_, p) p2buf = p end,
						write_to_map = function(_, light)
							T.eq(light, true, "furniture VoxelManip calculates lighting")
							vm_writes = vm_writes + 1
							for z = emin.z, emax.z do
								for y = emin.y, emax.y do
									for x = emin.x, emax.x do
										local vi = area:index(x, y, z)
										local nm = cid_to_name[buf[vi]] or "air"
										if nm ~= "air" then
											vm_nodes[vkey(x, y, z)] = { name = nm, param2 = p2buf[vi] or 0 }
										end
									end
								end
							end
						end,
					}
				end,
				get_meta = function(pos)
					local k = vkey(pos.x, pos.y, pos.z)
					vm_metas[k] = vm_metas[k] or {}
					return {
						set_string = function(_, mk, mv) vm_metas[k][mk] = mv end,
						get_string = function(_, mk) return vm_metas[k][mk] or "" end,
					}
				end,
			},
		}, { __index = _G })
		setfenv(assert(loadfile("mods/crystalminer/furniture.lua")), env_vm)({})
		cm_vm.furnish()
	end)
	rawset(_G, "VoxelArea", saved_va)
	T.ok(ok_fvm, "furniture.lua VoxelManip furnish() succeeded: " .. tostring(err_fvm))
	T.eq(vm_writes, 1, "furniture.lua batches furnish() in 1 VoxelManip write")
	T.eq(vm_sets, 0, "furniture.lua VoxelManip makes 0 core.set_node calls")
	T.eq(vm_gets, 0, "furniture.lua VoxelManip makes 0 core.get_node calls")
	local fchecked = 0
	for k, n in pairs(nodes) do
		if n.name ~= "air" then
			local vn = vm_nodes[k]
			T.ok(vn ~= nil and vn.name == n.name and (vn.param2 or 0) == (n.param2 or 0),
				"furniture VoxelManip parity mismatch at " .. k)
			fchecked = fchecked + 1
		end
	end
	T.ok(fchecked >= 500, "verified " .. fchecked .. " furniture nodes match 100% between VoxelManip and fallback")
	T.eq(vm_metas[vkey(14, 1, -48)].interact, "support", "furniture VoxelManip flushes deferred Help Desk metadata")
	T.eq(vm_metas[vkey(-19, 2, -48)].specimen, "pyrite", "furniture VoxelManip flushes deferred vitrine metadata")

	-- Interactive interior metadata: Help Desk, Unit Cell Shop, vitrines, bookshelves, Workshop chalkboards.
	for x = 14, 17 do
		T.eq(metas[vkey(x, 1, -48)].interact, "support", "Help Desk counter meta at x=" .. x)
	end
	for x = -18, -15 do
		T.eq(metas[vkey(x, 1, -49)].interact, "unit_cell_shop", "Unit Cell Shop counter meta at x=" .. x)
	end
	for _, vp in ipairs({ { -19, -48, "pyrite" }, { -19, -47, "emerald" }, { -6, 55, "chalcopyrite" }, { 52, 55, "emerald" } }) do
		local vm = metas[vkey(vp[1], 2, vp[2])]
		T.eq(vm.interact, "specimen", "vitrine interact at " .. vp[1] .. "," .. vp[2])
		T.eq(vm.specimen, vp[3], "vitrine specimen at " .. vp[1] .. "," .. vp[2])
	end
	for _, z in ipairs({ -41, -40 }) do
		T.eq(metas[vkey(-59, 2, z)].interact, "bragg_lab", "Workshop chalkboard bragg_lab at z=" .. z)
	end
	for k, n in pairs(nodes) do
		if n.name == "crystalminer:bookshelf" then
			local bm = metas[k]
			T.ok(bm and CL.BOOK_CATALOG[bm.book_id] == true, "museum bookshelf valid book_id at " .. k)
			T.ok(type(bm.shelf_name) == "string" and #bm.shelf_name > 0, "museum bookshelf shelf_name at " .. k)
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

	CL.clear_cache()
	cm.on_clear[1]()
	cm.before_build[1]()
	cm.on_build[1]()

	T.eq(#placed_doors, 6, "6 door leaves placed (4 Gallery 1 side doors + 2 Library doors)")
	T.eq(#placed_signs, #plan.signs, "all campus signs placed")
	T.eq(metas[vkey(83, 1, -19)].book_id, "space_groups_230", "Library lectern meta written")
	T.eq(metas[vkey(98, 1, 35)].book_id, "xray_invisible_atoms", "Observatory lectern meta written")
	T.eq(metas[vkey(-96, 2, 62)].book_id, "field_guide_habits", "Amphitheatre lectern meta written")
	T.eq(metas[vkey(4, 1, 104)].book_id, "field_guide_habits", "Promenade lectern meta written")
	-- Verify campus.lua on_build also applies interactive meta_nodes.
	T.eq(metas[vkey(94, 3, 42)].interact, "diffractometer", "campus.lua writes diffractometer meta")
	T.eq(metas[vkey(-91, 1, -20)].interact, "cafe_menu", "campus.lua writes cafe counter meta")
	T.eq(metas[vkey(-101, 1, 25)].interact, "maze_finish", "campus.lua writes maze finish meta")
	T.eq(metas[vkey(-99, 2, 42)].interact, "maze_start", "campus.lua writes maze start meta")
	T.eq(metas[vkey(-93, 3, 60)].interact, "stage_demo", "campus.lua writes stage demo meta")
	T.eq(metas[vkey(77, 2, -30)].book_id, "symmetry_cheat_sheet", "campus.lua writes library shelf meta")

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
		CL.clear_cache()
		setfenv(assert(loadfile("mods/crystalminer/campus.lua")), env)()
		cm.before_build[1]()
		CL.clear_cache()
	end)
	rawset(_G, "VoxelArea", saved_va)
	T.ok(ok, "VoxelManip build succeeded: " .. tostring(err))
	T.eq(vm_writes, 4, "4 VoxelManip batch writes (one per campus box)")
	T.ok(last_data ~= nil and last_p2 ~= nil, "data and param2 buffers written")
	T.ok(cids["crystalminer:water_tile"] ~= nil and cids["crystalminer:copper_roof"] ~= nil, "scenery cids resolved lazily")
end)

T.run("filled campus corner lawns (SW Bravais Orchard & p4m Chess, SE Haüy Courtyard, NE Sundial, South Forecourt walks) pass invariants", function()
	-- 1. SW Bravais Orchard & exact 2D p4m Symmetry Chess Pavilion centered at (-93, -51).
	local cx, cz = -93, -51
	for dx = -7, 7 do
		for dz = -7, 7 do
			local n0 = node_at(cx + dx, 0, cz + dz)
			for _, o in ipairs({ { -dx, dz }, { dx, -dz }, { dz, dx }, { -dz, dx }, { dz, -dx }, { -dz, -dx } }) do
				T.eq(node_at(cx + o[1], 0, cz + o[2]), n0,
					"SW Chess patio 2D p4m mismatch at (" .. dx .. "," .. dz .. ")")
			end
		end
	end
	T.eq(node_at(-93, 2, -38), "crystalminer:chalkboard", "SW Chess pergola interactive chalkboard")
	T.eq(plan.meta_map[vkey(-93, 2, -38)].fields.interact, "bragg_lab", "SW Chess chalkboard meta")
	T.eq(node_at(-123, 1, -64), "crystalminer:pine_bark", "SW Bravais Orchard pine tree")
	T.eq(node_at(-128, 0, -51), "crystalminer:plaza", "SW west connector to town_sw")

	-- 2. SE Haüy Cleavage Courtyard & Calcite Fountain centered at (98, -52):
	-- [111]-oriented -3m rhombohedral crystal centerpiece (order 12) inside a 4mm stepped basin.
	T.eq(node_at(98, 5, -52), "crystalminer:calcite_snow", "Haüy Calcite Fountain rhombohedron calcite_snow core")
	T.eq(node_at(99, 7, -51), "crystalminer:crystal_block_cyan", "Haüy Calcite Fountain [111] rhombohedron apex")
	local rhomb_keys, rhomb_count = {}, 0
	for dx = -4, 4 do
		for dy = -3, 3 do
			for dz = -4, 4 do
				local x, y, z = 98 + dx, 5 + dy, -52 + dz
				local nm = node_at(x, y, z)
				if nm == "crystalminer:crystal_block_cyan" or nm == "crystalminer:calcite_snow" then
					rhomb_count = rhomb_count + 1
					rhomb_keys[(2 * x + 1) .. "," .. (2 * y + 1) .. "," .. (2 * z + 1)] = nm
				end
			end
		end
	end
	T.eq(rhomb_count, 39, "Calcite Fountain [111] rhombohedron has 39 crystal/calcite voxels")
	local rhomb_det = S.detect(rhomb_keys)
	T.eq(S.identify(rhomb_det).symbol, "-3m", "Calcite Fountain centerpiece exact -3m rhombohedral symmetry")
	T.eq(#rhomb_det.ops, 12, "Calcite Fountain centerpiece order 12")
	for y = 0, 2 do
		for dx = -6, 6 do
			for dz = -6, 6 do
				local n0 = node_at(98 + dx, y, -52 + dz)
				for _, o in ipairs({ { -dx, dz }, { dx, -dz }, { dz, dx }, { -dz, dx }, { dz, -dx }, { -dz, -dx } }) do
					T.eq(node_at(98 + o[1], y, -52 + o[2]), n0, "Calcite Fountain stepped basin 4mm symmetry")
				end
			end
		end
	end
	T.eq(plan.meta_map[vkey(98, 4, -52)].fields.specimen, "calcite", "Haüy Calcite Fountain specimen meta")
	for _, vp in ipairs({ { 84, -45, "calcite" }, { 112, -45, "dolomite" }, { 84, -59, "fluorite" }, { 112, -59, "halite" } }) do
		T.eq(node_at(vp[1], 2, vp[2]), "crystalminer:display_case", "Haüy vitrine case")
		T.eq(plan.meta_map[vkey(vp[1], 2, vp[2])].fields.specimen, vp[3], "Haüy vitrine specimen " .. vp[3])
	end
	T.eq(node_at(128, 0, -52), "crystalminer:plaza", "SE east connector to town_se")

	-- 3. NE Astronomer's Sundial Terrace centered at (100, 76).
	T.eq(node_at(100, 0, 76), "crystalminer:mosaic_6", "Sundial center mosaic_6")
	T.eq(node_at(100, 9, 76), "crystalminer:crystal_amber", "Sundial gnomon apex")
	T.eq(node_at(128, 0, 76), "crystalminer:plaza", "NE east connector to town_ne")

	-- 4. South Forecourt diagonal walkways & North Promenade exit gate.
	T.eq(node_at(0, 0, -122), "crystalminer:plaza", "South Promenade connects to town_south at Z=-122")
	T.eq(node_at(-60, 0, -122), "crystalminer:plaza", "SW diagonal walkway reaches Z=-122")
	T.eq(node_at(60, 0, -122), "crystalminer:plaza", "SE diagonal walkway reaches Z=-122")
	T.eq(node_at(0, 1, 136), "air", "North Promenade exit gate open at Z=136")
	T.eq(node_at(0, 0, 142), "crystalminer:plaza", "North Promenade connects to town_north at Z=142")

	-- 5. New zones resolve accurately.
	T.eq(CL.zone_at(-93, -51).id, "bravais_orchard", "SW Bravais Orchard zone")
	T.eq(CL.zone_at(98, -52).id, "hauy_courtyard", "SE Haüy Courtyard zone")
	T.eq(CL.zone_at(100, 76).id, "sundial_terrace", "NE Sundial Terrace zone")

	-- 6. Bravais Orchard Chess plaque distinguishes infinite p4m grid from finite 4mm board,
	-- and North Promenade banner sits below Portal Hall clerestory occlusion height (top <= 6.00).
	local found_chess, found_prom = false, false
	for _, s in ipairs(plan.signs) do
		if s.where == "bravais orchard chess plaque" then
			found_chess = true
			T.ok(s.text:find("p4m", 1, true) and s.text:find("4mm", 1, true) and s.text:find("mm2", 1, true),
				"Bravais Chess plaque distinguishes infinite p4m grid from finite 4mm / mm2 board")
		elseif s.where == "north promenade banner" then
			found_prom = true
			local _, fits, _, h = SG.texture(s.format, s.text, s.opts)
			T.ok(fits, "North Promenade banner fits")
			local top = s.pos.y + (s.dy or 0) + (h / SG.PX) / 2
			T.ok(top <= 6.00 + 1e-6, "North Promenade banner top <= 6.00 (below Portal Hall clerestory sightline)")
			for x = -3, 3 do
				for y = 1, 4 do
					T.eq(node_at(x, y, 102), "air", "North Promenade pergola 4-block doorway headroom")
				end
			end
		end
	end
	T.ok(found_chess and found_prom, "verified Bravais Chess plaque and North Promenade banner")

	-- 7. Zero floating 3D components across campus_layout (Observatory dome seal, goniometer arch, Amphitheatre lanterns),
	-- Royal Library 1F/2F interior lanterns, and Amber Monument (Mineraloid) plaque.
	local c_map = {}
	for _, n in ipairs(plan.nodes) do if n.name ~= "air" then c_map[vkey(n.x, n.y, n.z)] = n.name end end
	for _, n in ipairs(plan.post_nodes or {}) do
		if n.name == "air" then c_map[vkey(n.x, n.y, n.z)] = nil else c_map[vkey(n.x, n.y, n.z)] = n.name end
	end
	local visited, floating = {}, 0
	local dirs6 = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
	for k in pairs(c_map) do
		if not visited[k] then
			local q, head, grounded = { k }, 1, false
			visited[k] = true
			while head <= #q do
				local cur = q[head]
				head = head + 1
				local x, y, z = cur:match("^(-?%d+),(-?%d+),(-?%d+)$")
				x, y, z = tonumber(x), tonumber(y), tonumber(z)
				if y == 0 or (y == 1 and node_at(x, 0, z) ~= "air") then grounded = true end
				for _, d in ipairs(dirs6) do
					local nk = vkey(x + d[1], y + d[2], z + d[3])
					if c_map[nk] and not visited[nk] then
						visited[nk] = true
						q[#q + 1] = nk
					end
				end
			end
			if not grounded then floating = floating + 1 end
		end
	end
	T.eq(floating, 0, "0 floating 3D components across all 4 campus boxes (Observatory dome sealed, goniometer arch connected)")
	T.eq(node_at(-103, 7, 87), "crystalminer:lantern", "Amphitheatre west lantern rests on z=87 parapet")
	T.eq(node_at(-89, 7, 87), "crystalminer:lantern", "Amphitheatre east lantern rests on z=87 parapet")
	T.eq(node_at(-103, 7, 86), "air", "no floating Amphitheatre lantern at z=86")

	-- Royal Library 1F dark-corner lanterns (y=5) and 2F ceiling lanterns (y=13).
	for _, lp in ipairs({ { 74, -32 }, { 74, 2 }, { 103, -31 }, { 103, 1 }, { 106, -29 }, { 106, -1 } }) do
		T.eq(node_at(lp[1], 5, lp[2]), "crystalminer:lantern", "Royal Library 1F corner lantern at " .. lp[1] .. ",5," .. lp[2])
	end
	local lib_2f_lamps = 0
	for lx = 73, 106 do
		for lz = -32, 2 do
			if node_at(lx, 13, lz) == "crystalminer:lantern" then lib_2f_lamps = lib_2f_lamps + 1 end
		end
	end
	T.eq(lib_2f_lamps, 16, "Royal Library 2F has 16 y=13 ceiling lanterns")

	-- North Promenade (0, 118) amber monument plaque contrasts amorphous mineraloid against crystalline minerals.
	local found_amber_plaque = false
	for _, s in ipairs(plan.signs) do
		if s.text:find("^# Amber Monument %(Mineraloid%)\n") then
			found_amber_plaque = true
			T.ok(s.text:lower():find("amorphous", 1, true), "Amber monument plaque explains amorphous resin structure")
		end
	end
	T.ok(found_amber_plaque, "North Promenade Amber Monument (Mineraloid) plaque present")
end)

T.finish()
