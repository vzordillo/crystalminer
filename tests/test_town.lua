-- Verification suite for Symmetry Town & Underground Crystal Mine layout, pairwise 3D
-- disjointness against Museum/Campus/Exhibits/23 Worlds, valid node allowlist, NPC &
-- waypoint clearances, 3D spiral-stair-to-geode BFS walkability, 3D sign backing &
-- 2-block corridors, book catalog IDs, interactive metadata, anti-leak, and town.lua hooks.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local TL = require("town_layout")
local CL = require("campus_layout")
local SG = require("signs")
local S = require("symmetry")
local L = require("lessons")
local D = require("decor")
local content = require("content")
local T = require("testlib")

print("town")

local plan = TL.build_plan()

local function vkey(x, y, z)
	return x .. "," .. y .. "," .. z
end

-- Unified 3D voxel query across town_layout plan.nodes:
-- y > 0 defaults to "air"; y == 0 defaults to "crystalminer:ground"; y < 0 defaults to "crystalminer:granite".
local function node_at(x, y, z)
	local n = plan.node_map[vkey(x, y, z)]
	if n then return n.name, n.p2 or 0 end
	if y > 0 then return "air", 0 end
	if y == 0 then return "crystalminer:ground", 0 end
	return "crystalminer:granite", 0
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
	["crystalminer:mine_rail"] = true,
	["crystalminer:rug_teal"] = true,
	["crystalminer:rug_amber"] = true,
	["crystalminer:carpet"] = true,
}

local function is_solid_floor(name)
	return not NON_SOLID[name]
end

local function is_walkable_feet(name, allow_rail)
	if name == "air" then return true end
	if name == "crystalminer:rug_teal" or name == "crystalminer:rug_amber" or name == "crystalminer:carpet" then
		return true
	end
	if allow_rail and name == "crystalminer:mine_rail" then return true end
	return false
end

local function boxes_overlap_3d(a, b)
	for i = 1, 3 do
		local a0, a1 = a.min[i], a.min[i] + a.size[i] - 1
		local b0, b1 = b.min[i], b.min[i] + b.size[i] - 1
		if a0 > b1 or b0 > a1 then return false end
	end
	return true
end

local function boxes_overlap_xz(a, b)
	local ax0, ax1 = a.min[1], a.min[1] + a.size[1] - 1
	local az0, az1 = a.min[3], a.min[3] + a.size[3] - 1
	local bx0, bx1 = b.min[1], b.min[1] + b.size[1] - 1
	local bz0, bz1 = b.min[3], b.min[3] + b.size[3] - 1
	return ax0 <= bx1 and bx0 <= ax1 and az0 <= bz1 and bz0 <= az1
end

---------------------------------------------------------------------------- 1. Pairwise Disjointness & Bounds

T.run("all 7 town & mine boxes are pairwise 3D disjoint and clear museum, campus, exhibits, and all 23 worlds", function()
	T.eq(#TL.BOXES, 7, "7 town/mine boxes (6 outer districts + crystal_mine)")

	-- Pairwise 3D disjoint among TL.BOXES (and surface boxes pairwise XZ disjoint).
	for i = 1, #TL.BOXES do
		for j = i + 1, #TL.BOXES do
			local a, b = TL.BOXES[i], TL.BOXES[j]
			T.ok(not boxes_overlap_3d(a, b), a.id .. " overlaps 3D with " .. b.id)
			if a.id ~= "crystal_mine" and b.id ~= "crystal_mine" then
				T.ok(not boxes_overlap_xz(a, b), "surface boxes " .. a.id .. " and " .. b.id .. " overlap XZ")
			end
		end
	end

	-- External collision targets: lobby.lua, campus_layout.lua, exhibits.lua + LEGACY_BOXES, and 23 worlds (both current & R=68).
	local external = {
		{ id = "lobby_shell",     min = { -60, -1, -67 }, size = { 121, 23, 158 } },
		{ id = "lobby_extra_box", min = { -62, -1, -68 }, size = { 125, 25, 161 } },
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
	for _, cb in ipairs(CL.BOXES) do external[#external + 1] = cb end
	local world_count = 0
	for _, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		local b = D.extent(r)
		local R = math.max(D.ISLAND_RADIUS, 68) + 6
		local cz = math.floor((b.z0 + b.z1) / 2)
		local z0 = math.min(cz - R, D.plaza(r).z0 - 4)
		external[#external + 1] = {
			id = "world_" .. a.id,
			min = { b.cx - R, -1, z0 },
			size = { 2 * R + 1, b.y1 + 12, cz + R - z0 + 1 },
		}
		world_count = world_count + 1
	end
	T.eq(world_count, 23, "23 symmetry worlds checked at R >= 68+6")

	for _, tb in ipairs(TL.BOXES) do
		for _, ext in ipairs(external) do
			T.ok(not boxes_overlap_3d(tb, ext), tb.id .. " overlaps 3D with " .. ext.id)
			if tb.id ~= "crystal_mine" then
				T.ok(not boxes_overlap_xz(tb, ext), "surface box " .. tb.id .. " overlaps XZ with " .. ext.id)
			end
		end
		-- Confirm all surface town boxes fit strictly inside mapgen_terrain's flat Town Plateau (-170..170, -228..236).
		if tb.id ~= "crystal_mine" then
			T.ok(tb.min[1] >= -170 and tb.min[1] + tb.size[1] - 1 <= 170, tb.id .. " X inside Town Plateau")
			T.ok(tb.min[3] >= -228 and tb.min[3] + tb.size[3] - 1 <= 236, tb.id .. " Z inside Town Plateau")
		else
			-- Underground mine fits inside mapgen_terrain's subterranean cave-exclusion safety mask.
			T.ok(tb.min[1] >= -110 and tb.min[1] + tb.size[1] - 1 <= 175, "crystal_mine X inside cave safety mask")
			T.ok(tb.min[3] >= -140 and tb.min[3] + tb.size[3] - 1 <= 115, "crystal_mine Z inside cave safety mask")
			T.ok(tb.min[2] + tb.size[2] - 1 <= -5, "crystal_mine strictly below y = -4")
		end
	end
end)

T.run("every placed town/mine node stays strictly inside TL.BOXES and uses only valid registered node names", function()
	local ALLOWED = {
		["air"] = true,
		-- Existing core/scenery/furniture/door nodes
		["crystalminer:ground"] = true, ["crystalminer:dirt"] = true, ["crystalminer:path"] = true,
		["crystalminer:brick"] = true, ["crystalminer:stone_brick"] = true, ["crystalminer:plaza"] = true,
		["crystalminer:pillar"] = true, ["crystalminer:plaster"] = true, ["crystalminer:slate"] = true,
		["crystalminer:slate_tile"] = true, ["crystalminer:slate_grid"] = true, ["crystalminer:slate_pillar"] = true,
		["crystalminer:planks"] = true, ["crystalminer:bark"] = true, ["crystalminer:hedge"] = true,
		["crystalminer:leaves"] = true, ["crystalminer:lamp"] = true, ["crystalminer:roof_glass"] = true,
		["crystalminer:light_strip"] = true, ["crystalminer:fence"] = true, ["crystalminer:marble"] = true,
		["crystalminer:post"] = true, ["crystalminer:bench"] = true, ["crystalminer:carpet"] = true,
		["crystalminer:flower_pink"] = true, ["crystalminer:flower_blue"] = true, ["crystalminer:flower_white"] = true,
		["crystalminer:crystal_cyan"] = true, ["crystalminer:crystal_block_cyan"] = true,
		["crystalminer:crystal_purple"] = true, ["crystalminer:crystal_block_purple"] = true,
		["crystalminer:crystal_pink"] = true, ["crystalminer:crystal_block_pink"] = true,
		["crystalminer:crystal_amber"] = true, ["crystalminer:crystal_block_amber"] = true,
		["crystalminer:crystal_emerald"] = true, ["crystalminer:crystal_block_emerald"] = true,
		["crystalminer:bookshelf"] = true, ["crystalminer:lectern"] = true, ["crystalminer:chalkboard"] = true,
		["crystalminer:water_tile"] = true, ["crystalminer:mosaic_2"] = true, ["crystalminer:mosaic_3"] = true,
		["crystalminer:mosaic_4"] = true, ["crystalminer:mosaic_6"] = true, ["crystalminer:table"] = true,
		["crystalminer:chair_node"] = true, ["crystalminer:lantern"] = true, ["crystalminer:brick_warm"] = true,
		["crystalminer:wood_beam"] = true, ["crystalminer:topiary"] = true, ["crystalminer:rug_teal"] = true,
		["crystalminer:rug_amber"] = true, ["crystalminer:display_case"] = true, ["crystalminer:copper_roof"] = true,
		["crystalminer:cafe_counter"] = true, ["crystalminer:door_bottom"] = true, ["crystalminer:door_top"] = true,
		-- 19 new shared expansion nodes from terrain-nodes-architect
		["crystalminer:basalt"] = true, ["crystalminer:limestone_raw"] = true, ["crystalminer:granite"] = true,
		["crystalminer:sandstone"] = true, ["crystalminer:gravel_mineral"] = true, ["crystalminer:calcite_snow"] = true,
		["crystalminer:moss_stone"] = true, ["crystalminer:pine_bark"] = true, ["crystalminer:pine_leaves"] = true,
		["crystalminer:crystal_ore_cyan"] = true, ["crystalminer:crystal_ore_purple"] = true,
		["crystalminer:crystal_ore_amber"] = true, ["crystalminer:crystal_ore_emerald"] = true,
		["crystalminer:awning_red"] = true, ["crystalminer:awning_teal"] = true,
		["crystalminer:clock_face"] = true, ["crystalminer:mine_rail"] = true,
		["crystalminer:beamline_magnet"] = true, ["crystalminer:waystone"] = true,
	}

	T.ok(#plan.nodes >= 40000, "rich town + underground mine build (" .. #plan.nodes .. " nodes)")
	local counts = {}
	for _, n in ipairs(plan.nodes) do
		T.ok(ALLOWED[n.name] == true, "unknown node name " .. tostring(n.name) .. " at " .. vkey(n.x, n.y, n.z))
		local bid = TL.in_town(n.x, n.y, n.z)
		T.ok(bid ~= nil, "out-of-bounds town node " .. n.name .. " at " .. vkey(n.x, n.y, n.z))
		counts[n.name] = (counts[n.name] or 0) + 1
	end
	-- Verify key architectural features are present across all 7 boxes.
	T.ok((counts["crystalminer:clock_face"] or 0) >= 20, "Octahedral Clock Tower 4 glowing clock_face dials")
	T.ok((counts["crystalminer:awning_red"] or 0) >= 30, "Market red craft stall awnings")
	T.ok((counts["crystalminer:awning_teal"] or 0) >= 30, "Market teal craft stall awnings")
	T.ok((counts["crystalminer:beamline_magnet"] or 0) >= 50, "Synchrotron Storage Ring beamline magnets")
	T.ok((counts["crystalminer:mine_rail"] or 0) >= 150, "Underground mine rails")
	T.ok((counts["crystalminer:waystone"] or 0) >= 4, "Mine elevator & Glasshouse waystones")
	T.ok((counts["crystalminer:crystal_ore_purple"] or 0) >= 50, "Amethyst ore veins")
	T.ok((counts["crystalminer:crystal_ore_cyan"] or 0) >= 50, "Fluorite ore veins")
	T.ok((counts["crystalminer:crystal_ore_amber"] or 0) >= 50, "Pyrite ore veins")
	T.ok((counts["crystalminer:crystal_ore_emerald"] or 0) >= 50, "Emerald ore veins")
	T.ok((counts["crystalminer:pine_bark"] or 0) >= 80, "Pine trees across town")
	T.ok(#plan.doors >= 16, "8 Academic Townhouses with double clickable doors (" .. #plan.doors .. " leaves)")
	-- Verify heights of signature towers (Clock Tower 26 m-3m crown, NW Lookout 22, NE Bell Tower 26).
	T.eq(node_at(0, 26, -170), "crystalminer:crystal_block_amber", "Octahedral Clock Tower m-3m crown apex at y=26")
	T.eq(node_at(-155, 22, 103), "crystalminer:crystal_cyan", "NW Lookout Tower beacon at y=22")
	T.eq(node_at(156, 26, 76), "crystalminer:crystal_emerald", "NE Crystal Bell Tower peak at y=26")
end)

---------------------------------------------------------------------------- 2. NPC Spots & Waypoints

T.run("all 9 Town & Mine NPC spots and all 8 /goto waypoints stand strictly air/air over solid floor", function()
	T.eq(#TL.NPC_SPOTS, 9, "9 new Town & Mine NPC spots")
	for _, npc in ipairs(TL.NPC_SPOTS) do
		local fl = node_at(npc.x, npc.y - 1, npc.z)
		local f1 = node_at(npc.x, npc.y, npc.z)
		local f2 = node_at(npc.x, npc.y + 1, npc.z)
		T.ok(is_solid_floor(fl), npc.name .. " floor solid, got " .. fl)
		T.eq(f1, "air", npc.name .. " feet air at " .. vkey(npc.x, npc.y, npc.z))
		T.eq(f2, "air", npc.name .. " head air at " .. vkey(npc.x, npc.y + 1, npc.z))
		T.ok(TL.zone_at(npc.x, npc.z, npc.y) ~= nil, npc.name .. " resolves a valid zone")
	end

	T.eq(#TL.WAYPOINT_ORDER, 8, "8 town/mine waypoints")
	for _, id in ipairs(TL.WAYPOINT_ORDER) do
		local wp = TL.WAYPOINTS[id]
		T.ok(wp ~= nil, "waypoint " .. id)
		local p = wp.pos
		T.ok(is_solid_floor(node_at(p.x, p.y - 1, p.z)), id .. " waypoint floor solid")
		T.eq(node_at(p.x, p.y, p.z), "air", id .. " waypoint feet air")
		T.eq(node_at(p.x, p.y + 1, p.z), "air", id .. " waypoint head air")
	end
end)

---------------------------------------------------------------------------- 3. 3D Walkable BFS (Mine Shaft -> Hub -> 4 Geodes)

T.run("3D walkable BFS connects Surface Mine Shaft (146,1,-76) -> Underground Mine Hub (146,-18,-76) -> all 4 Giant Geode Caverns", function()
	local function run_bfs(allow_rail)
		local function can_stand(x, y, z)
			if x < -64 or x > 157 or z < -120 or z > 9 or y < -24 or y > 3 then return false end
			local fl = node_at(x, y - 1, z)
			local f1 = node_at(x, y, z)
			local f2 = node_at(x, y + 1, z)
			return is_solid_floor(fl) and is_walkable_feet(f1, allow_rail) and f2 == "air"
		end

		T.ok(can_stand(146, 1, -76), "surface mine headframe arrival (146,1,-76) walkable")
		T.ok(can_stand(146, -18, -76), "underground mine hub (146,-18,-76) walkable")

		local start = { 146, 1, -76 }
		local q = { start }
		local head = 1
		local seen = { [vkey(146, 1, -76)] = true }
		local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

		while head <= #q do
			local c = q[head]
			head = head + 1
			local cx, cy, cz = c[1], c[2], c[3]
			for _, d in ipairs(dirs) do
				local nx, nz = cx + d[1], cz + d[2]
				for dy = -1, 1 do
					local ny = cy + dy
					local nk = vkey(nx, ny, nz)
					if not seen[nk] and can_stand(nx, ny, nz) then
						-- Stepping up requires head clearance at current column's y+2;
						-- stepping down requires head clearance at target column's y+2 (player passes through (nx, cy+1, nz)).
						local ok_step = true
						if dy == 1 and node_at(cx, cy + 2, cz) ~= "air" then ok_step = false end
						if dy == -1 and node_at(nx, ny + 2, nz) ~= "air" then ok_step = false end
						if ok_step then
							seen[nk] = true
							q[#q + 1] = { nx, ny, nz }
						end
					end
				end
			end
		end
		return seen
	end

	-- Verify BOTH rail-walkable BFS AND strict pure-air BFS succeed end-to-end!
	for _, mode in ipairs({ { true, "rail-walkable" }, { false, "strict-air" } }) do
		local seen = run_bfs(mode[1])
		local tag = "[" .. mode[2] .. "] "
		T.ok(seen[vkey(146, -18, -76)], tag .. "reaches Underground Mine Hub (146,-18,-76) via spiral shaft")
		T.ok(seen[vkey(143, -18, -76)], tag .. "reaches Chief Geologist Dr. Mohs (143,-18,-76)")
		T.ok(seen[vkey(86, -18, -76)],  tag .. "reaches Miner Pip at Crossroads (86,-18,-76)")
		T.eq(#TL.GEODE_CAVERNS, 4, "4 giant geode caverns defined")
		for _, g in ipairs(TL.GEODE_CAVERNS) do
			local gp = g.goal
			T.ok(seen[vkey(gp.x, gp.y, gp.z)],
				tag .. "reaches " .. g.name .. " interior goal (" .. vkey(gp.x, gp.y, gp.z) .. ")")
		end
	end
end)

T.run("surface landmarks (Canal Bridge -> Market, Synchrotron -> Courtyard -> Terrace, Glasshouse, Bell Tower, Lookout Tower) are 3D walkable", function()
	local function bfs_box(start, goals, bx0, bx1, by0, by1, bz0, bz1)
		local function can_stand(x, y, z)
			if x < bx0 or x > bx1 or y < by0 or y > by1 or z < bz0 or z > bz1 then return false end
			return is_solid_floor(node_at(x, y - 1, z))
				and is_walkable_feet(node_at(x, y, z), true)
				and node_at(x, y + 1, z) == "air"
		end
		local q = { start }
		local head = 1
		local seen = { [vkey(start[1], start[2], start[3])] = true }
		local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
		while head <= #q do
			local c = q[head]
			head = head + 1
			local cx, cy, cz = c[1], c[2], c[3]
			for _, d in ipairs(dirs) do
				local nx, nz = cx + d[1], cz + d[2]
				for dy = -1, 1 do
					local ny = cy + dy
					local nk = vkey(nx, ny, nz)
					if not seen[nk] and can_stand(nx, ny, nz) then
						local ok_step = true
						if dy == 1 and node_at(cx, cy + 2, cz) ~= "air" then ok_step = false end
						if dy == -1 and node_at(nx, ny + 2, nz) ~= "air" then ok_step = false end
						if ok_step then
							seen[nk] = true
							q[#q + 1] = { nx, ny, nz }
						end
					end
				end
			end
		end
		for _, g in ipairs(goals) do
			T.ok(seen[vkey(g[1], g[2], g[3])], "BFS reaches " .. g[4] .. " (" .. vkey(g[1], g[2], g[3]) .. ")")
		end
	end

	-- 1. town_south: North Canal Quay -> Central Arched Bridge -> Market Square, Clockmaker Horatio, Maya, Emil.
	bfs_box({ 0, 1, -126 }, {
		{ 0, 1, -153, "Market Square" },
		{ 0, 1, -163, "Clockmaker Horatio" },
		{ -19, 1, -169, "Gem Cutter Maya" },
		{ 19, 1, -169, "Baker Emil" },
	}, -30, 30, 1, 6, -180, -123)

	-- 2. town_north: /goto synchrotron -> Dr. Lin -> Interior Ring Courtyard -> North Viewing Terrace.
	bfs_box({ 0, 1, 148 }, {
		{ 0, 1, 156, "Dr. Lin" },
		{ 0, 1, 176, "Ring Courtyard Park" },
		{ 0, 1, 224, "North Viewing Terrace" },
	}, -40, 40, 1, 4, 143, 228)

	-- 3. town_sw: /goto glasshouse -> Botanist Iris inside Conservatory.
	bfs_box({ -134, 1, -78 }, {
		{ -147, 1, -78, "Botanist Iris" },
	}, -165, -130, 1, 4, -115, -45)

	-- 4. town_nw: Artisans' Courtyard -> Climbable 22m West Crystal Lookout Tower top viewing parapet!
	bfs_box({ -146, 1, 76 }, {
		{ -155, 1, 96, "Lookout Tower doorway" },
		{ -154, 17, 108, "Lookout Tower viewing parapet" },
	}, -165, -130, 1, 20, 70, 115)

	-- 5. town_ne: /goto belltower -> Bellkeeper Sol -> Crystal Bell Tower vestibule.
	bfs_box({ 135, 1, 76 }, {
		{ 147, 1, 76, "Bellkeeper Sol" },
		{ 154, 1, 76, "Bell Tower Vestibule" },
	}, 130, 165, 1, 4, 65, 88)
end)

---------------------------------------------------------------------------- 4. Signs, Backing, 2-Block Corridor, Glyphs & Anti-Leak

T.run("every town & mine sign has 3D solid backing, clear 2-block corridor, valid glyphs, floor clearance, and zero 4/m spoilers", function()
	T.ok(#plan.signs >= 18, "substantial town & mine signage (" .. #plan.signs .. ")")
	local forbidden = { "4/m", "four%-fold horizontal", "CrystalMiner", "Crystalminer" }
	local DIR  = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
	local TANG = { n = { 1, 0 }, s = { 1, 0 }, e = { 0, 1 }, w = { 0, 1 } }

	for _, s in ipairs(plan.signs) do
		local tex, fits, w, h = SG.texture(s.format, s.text, s.opts)
		T.ok(fits, s.where .. " does not fit format " .. s.format)
		T.ok(#tex < 60000, s.where .. " texture too long: " .. #tex)
		T.eq(h % SG.STEP, 0, s.where .. " height step")
		T.ok(w > 0 and h > 0, s.where .. " positive dimensions")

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
		-- Local floor level is y = -19 underground, y = 0 on surface.
		local floor_y = (py < -4) and -19 or 0
		T.ok(bot >= floor_y + 0.50, string.format("%s clips floor (bot=%.2f, floor=%.2f)", s.where, bot, floor_y + 0.50))

		if s.kind == "on_wall" then
			local d, t = DIR[s.dir], TANG[s.dir]
			local y0 = math.floor(bot + 0.5 + 1e-6)
			local y1 = math.floor(top + 0.5 - 1e-6)
			local cx_t = (t[1] ~= 0) and px or pz
			local c0 = math.floor(cx_t - wn / 2 + 0.5 + 1e-6)
			local c1 = math.floor(cx_t + wn / 2 + 0.5 - 1e-6)

			for c = c0, c1 do
				local bx = (t[1] ~= 0) and c or math.floor(px + 0.5)
				local bz = (t[2] ~= 0) and c or math.floor(pz + 0.5)
				for yy = y0, y1 do
					local back = node_at(bx, yy, bz)
					T.ok(back ~= "air" and back ~= "crystalminer:roof_glass" and is_solid_floor(back),
						string.format("%s unbacked at (%d,%d,%d)=%s", s.where, bx, yy, bz, back))
					for depth = 1, 2 do
						local fx, fz = bx + d[1] * depth, bz + d[2] * depth
						local front = node_at(fx, yy, fz)
						T.eq(front, "air",
							string.format("%s corridor blocked at depth %d (%d,%d,%d)=%s", s.where, depth, fx, yy, fz, front))
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------------------- 5. Metadata, Interactive Systems & Book Catalog

T.run("all town & mine lecterns, bookshelves, and interactive metadata use valid book_ids and zero 4/m spoilers", function()
	local forbidden = { "4/m", "four%-fold horizontal", "CrystalMiner", "Crystalminer" }
	T.ok(#plan.lecterns >= 8, "at least 8 town & mine lecterns (" .. #plan.lecterns .. ")")
	for _, lec in ipairs(plan.lecterns) do
		T.ok(CL.BOOK_CATALOG[lec.book_id] == true, "lectern unknown book_id: " .. tostring(lec.book_id))
		T.ok(type(lec.infotext) == "string" and #lec.infotext > 0, "lectern infotext set")
		T.eq(node_at(lec.pos.x, lec.pos.y, lec.pos.z), "crystalminer:lectern", "lectern node present")
		T.ok(is_solid_floor(node_at(lec.pos.x, lec.pos.y - 1, lec.pos.z)), "lectern rests on solid floor")
		for _, pat in ipairs(forbidden) do
			T.ok(not lec.infotext:find(pat), "lectern infotext matches forbidden " .. pat)
		end
	end

	T.ok(#plan.meta >= 200, "rich town & mine interactive metadata (" .. #plan.meta .. ")")
	local interacts = {}
	for _, mn in ipairs(plan.meta) do
		local nm = node_at(mn.pos.x, mn.pos.y, mn.pos.z)
		T.ok(nm ~= "air", "meta on air at " .. vkey(mn.pos.x, mn.pos.y, mn.pos.z))
		T.ok(type(mn.fields.infotext) == "string" and #mn.fields.infotext > 0,
			"meta missing infotext at " .. vkey(mn.pos.x, mn.pos.y, mn.pos.z))
		if mn.fields.book_id then
			T.ok(CL.BOOK_CATALOG[mn.fields.book_id] == true,
				"unknown bookshelf book_id: " .. tostring(mn.fields.book_id))
		end
		if mn.fields.interact then
			interacts[mn.fields.interact] = (interacts[mn.fields.interact] or 0) + 1
		end
		for _, v in pairs(mn.fields) do
			if type(v) == "string" then
				for _, pat in ipairs(forbidden) do
					T.ok(not v:find(pat), "meta value matches forbidden " .. pat .. ": " .. v)
				end
			end
		end
	end

	-- Verify every required interactive landmark type is wired!
	for _, req in ipairs({ "synchrotron", "geode_lab", "glasshouse", "mine_elevator", "unit_cell_shop", "cafe_menu", "specimen", "bragg_lab" }) do
		T.ok((interacts[req] or 0) > 0, "interactive metadata present for " .. req .. " (count=" .. tostring(interacts[req] or 0) .. ")")
	end
	-- Verify all 3 mine_elevator waystones specifically.
	T.eq(plan.meta_map[vkey(8, 1, -126)].fields.interact, "mine_elevator", "Canal Mine Express waystone")
	T.eq(plan.meta_map[vkey(148, 1, -76)].fields.interact, "mine_elevator", "Surface Mine Headframe waystone")
	T.eq(plan.meta_map[vkey(149, -18, -76)].fields.interact, "mine_elevator", "Underground Mine Hub waystone")
end)

T.run("Mine Hub has zero sunken pit beside Dr. Mohs, Synchrotron ducts connect with piers, and Mine rail has gravel ballast & buffer stop", function()
	-- 1. Zero sunken pit in Underground Mine Hub around Dr. Mohs (143, -18, -76) and shaft base (143..151, -19, -81..-73).
	for x = 143, 151 do
		for z = -81, -73 do
			local fl = node_at(x, -19, z)
			T.ok(fl ~= "air" and is_solid_floor(fl),
				string.format("Mine Hub floor solid at (%d,-19,%d), got %s", x, z, fl))
		end
	end
	T.eq(node_at(143, -19, -74), "crystalminer:plaza", "flush plaza floor directly north of Dr. Mohs")
	T.eq(node_at(143, -19, -73), "crystalminer:plaza", "flush plaza floor at shaft north edge beside Dr. Mohs")
	T.eq(node_at(150, -19, -76), "crystalminer:plaza", "flush plaza floor east of Mine Hub elevator waystone")

	-- 2. Synchrotron beamline ducts at y = 3 connect continuously from |x| = 27 (ring wall) to |x| = 39 (hutch wall) with piers at |x| = 33, 39.
	for _, z in ipairs({ 165, 207 }) do
		for _, sgn in ipairs({ -1, 1 }) do
			-- Outer ring wall at |x| = 26 and continuous duct across |x| = 27..39 meeting hutch wall at |x| = 40.
			T.ok(node_at(sgn * 26, 3, z) ~= "air", "Synchrotron ring wall present at x=" .. (sgn * 26) .. ",z=" .. z)
			for ax = 27, 39 do
				local dn = node_at(sgn * ax, 3, z)
				T.ok(dn == "crystalminer:beamline_magnet" or dn == "crystalminer:roof_glass",
					string.format("continuous Synchrotron duct at (%d,3,%d), got %s", sgn * ax, z, dn))
			end
			T.ok(node_at(sgn * 40, 3, z) ~= "air", "Beamline hutch wall meets duct at x=" .. (sgn * 40) .. ",z=" .. z)
			for _, px in ipairs({ 33, 39 }) do
				T.eq(node_at(sgn * px, 1, z), "crystalminer:slate", "Synchrotron duct pier base at x=" .. (sgn * px))
				T.eq(node_at(sgn * px, 2, z), "crystalminer:slate_pillar", "Synchrotron duct pier column at x=" .. (sgn * px))
			end
		end
	end

	-- 3. Surface Mine rail sits on gravel_mineral ballast (x = 146..148, y = 0, z = -71..-47) with wood_beam buffer stop & headframe fascia.
	for z = -71, -47 do
		for x = 146, 148 do
			T.eq(node_at(x, 0, z), "crystalminer:gravel_mineral",
				string.format("gravel_mineral rail ballast at (%d,0,%d)", x, z))
		end
	end
	for z = -70, -48 do
		T.eq(node_at(147, 1, z), "crystalminer:mine_rail", "surface mine_rail at z=" .. z)
	end
	T.eq(node_at(147, 1, -47), "crystalminer:wood_beam", "wood_beam rail buffer stop at z=-47")
	for z = -80, -74 do
		for y = 7, 8 do
			T.eq(node_at(141, y, z), "crystalminer:wood_beam",
				string.format("headframe banner fascia uses wood_beam at (141,%d,%d)", y, z))
		end
	end
end)

---------------------------------------------------------------------------- 6. town.lua Hook, VoxelManip & /goto Smoke Test

T.run("town.lua wires 7 extra_boxes, VoxelManip (including negative Y), doors, lecterns, meta, signs, and /goto warps", function()
	local cleared, placed_doors, placed_signs, metas = {}, {}, {}, {}
	local vm_writes, vm_min_y, cids, next_cid = 0, 999, {}, 1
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
			cleared[#cleared + 1] = { x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1, name = name }
		end,
		place_door = function(pos, along, open, mirror)
			placed_doors[#placed_doors + 1] = { pos = pos, along = along, open = open, mirror = mirror }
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
	local mock_va = {
		new = function(_, edges)
			local min = edges.MinEdge
			local sx = edges.MaxEdge.x - min.x + 1
			local sy = edges.MaxEdge.y - min.y + 1
			if min.y < vm_min_y then vm_min_y = min.y end
			return {
				index = function(_, x, y, z)
					assert(x >= min.x and x <= edges.MaxEdge.x, "x out of vm box")
					assert(y >= min.y and y <= edges.MaxEdge.y, "y out of vm box: " .. y .. " not in " .. min.y .. ".." .. edges.MaxEdge.y)
					assert(z >= min.z and z <= edges.MaxEdge.z, "z out of vm box")
					return (z - min.z) * sy * sx + (y - min.y) * sx + (x - min.x) + 1
				end,
			}
		end,
	}
	local loaded_areas = {}
	local env = setmetatable({
		crystalminer = cm,
		VoxelArea = mock_va,
		core = {
			get_current_modname = function() return "crystalminer" end,
			get_modpath = function() return "mods/crystalminer" end,
			get_objects_inside_radius = function() return {} end,
			load_area = function(p1, p2)
				loaded_areas[#loaded_areas + 1] = { p1 = p1, p2 = p2 }
			end,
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
					set_data = function() end,
					set_param2_data = function() end,
					write_to_map = function(_, calc) T.eq(calc, true, "calc lighting"); vm_writes = vm_writes + 1 end,
				}
			end,
			set_node = function() end,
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

	local saved_va = rawget(_G, "VoxelArea")
	rawset(_G, "VoxelArea", mock_va)
	local ok, err = pcall(function()
		TL.clear_cache()
		setfenv(assert(loadfile("mods/crystalminer/town.lua")), env)()
		cm.on_clear[1]()
		cm.before_build[1]()
		cm.on_build[1]()
	end)
	rawset(_G, "VoxelArea", saved_va)
	T.ok(ok, "town.lua build hooks succeeded: " .. tostring(err))

	T.eq(#cm.extra_boxes, 7, "7 town/mine extra_boxes registered")
	T.eq(cm.town_layout, TL, "cm.town_layout set")
	T.eq(cm.town_zones, TL.ZONES, "cm.town_zones set")
	T.eq(cm.town_waypoints, TL.WAYPOINTS, "cm.town_waypoints set")
	T.eq(vm_writes, 7, "7 VoxelManip batch writes (all 7 boxes)")
	T.eq(vm_min_y, -26, "VoxelManip covers full crystal_mine depth down to y=-26")
	T.eq(#placed_doors, #plan.doors, "all townhouse doors placed")
	T.eq(#placed_signs, #plan.signs, "all town & mine signs placed")
	T.eq(metas[vkey(148, 1, -76)].interact, "mine_elevator", "town.lua applies mine elevator meta")
	T.eq(metas[vkey(149, -18, -76)].interact, "mine_elevator", "town.lua applies underground return waystone meta")
	T.eq(metas[vkey(-152, 1, -78)].interact, "glasshouse", "town.lua applies glasshouse waystone meta")

	-- Confirm crystal_mine cleared with granite bedrock.
	local saw_mine_granite = false
	for _, cl in ipairs(cleared) do
		if cl.y0 == -26 and cl.y1 == -5 and cl.name == "crystalminer:granite" then
			saw_mine_granite = true
		end
	end
	T.ok(saw_mine_granite, "on_clear fills crystal_mine with solid granite before carving")

	-- Verify all 8 /goto waypoints in cm.on_teleport (including core.load_area before set_pos).
	for _, id in ipairs(TL.WAYPOINT_ORDER) do
		local got_pos, got_yaw, got_pitch, loaded_before_set
		local before_loads = #loaded_areas
		local player = {
			set_pos = function(_, p)
				loaded_before_set = (#loaded_areas == before_loads + 1)
				got_pos = p
			end,
			set_look_horizontal = function(_, y) got_yaw = y end,
			set_look_vertical = function(_, v) got_pitch = v end,
		}
		T.eq(cm.on_teleport[1]("tester", id, player), true, "/goto " .. id .. " handled")
		T.ok(loaded_before_set, "/goto " .. id .. " calls core.load_area before player:set_pos")
		local la = loaded_areas[#loaded_areas]
		local wp = TL.WAYPOINTS[id]
		T.ok(la.p1.x <= wp.pos.x and la.p2.x >= wp.pos.x and la.p1.y <= wp.pos.y and la.p2.y >= wp.pos.y
			and la.p1.z <= wp.pos.z and la.p2.z >= wp.pos.z, "/goto " .. id .. " load_area encloses target")
		T.eq(got_pos.x, wp.pos.x, id .. " x")
		T.eq(got_pos.y, wp.pos.y, id .. " y")
		T.eq(got_pos.z, wp.pos.z, id .. " z")
		T.eq(got_yaw, wp.yaw, id .. " yaw")
		T.eq(got_pitch, 0, id .. " pitch")
	end
	T.eq(cm.on_teleport[1]("tester", "unknown_town_spot", {}), false, "unknown /goto returns false")
end)

---------------------------------------------------------------------------- 7. 3D Structural Grounding, Clock Tower m-3m Crown, Sightlines & Lighting

T.run("zero floating 3D components, m-3m Clock Tower octahedral crown, clear Synchrotron/Geode sightlines, and interior lighting", function()
	-- 1. Zero floating 3D components across all surface & underground nodes in town_layout.
	local solid_map = {}
	for _, n in ipairs(plan.nodes) do
		if n.name ~= "air" then
			solid_map[vkey(n.x, n.y, n.z)] = n.name
		end
	end
	local visited, floating = {}, 0
	local dirs6 = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
	for k in pairs(solid_map) do
		if not visited[k] then
			local q, head, grounded = { k }, 1, false
			visited[k] = true
			while head <= #q do
				local cur = q[head]
				head = head + 1
				local x, y, z = cur:match("^(-?%d+),(-?%d+),(-?%d+)$")
				x, y, z = tonumber(x), tonumber(y), tonumber(z)
				if y == 0 then grounded = true end
				for _, d in ipairs(dirs6) do
					local nx, ny, nz = x + d[1], y + d[2], z + d[3]
					local nk = vkey(nx, ny, nz)
					if not plan.node_map[nk] and ny <= 0 then
						grounded = true
					end
					if solid_map[nk] and not visited[nk] then
						visited[nk] = true
						q[#q + 1] = nk
					end
				end
			end
			if not grounded then floating = floating + 1 end
		end
	end
	T.eq(floating, 0, "0 floating 3D components across all 7 town & mine boxes")

	-- 2. Clock Tower spire topped by an exact 25-block |dx|+|dy|+|dz| <= 2 octahedral crystal crown (m-3m, order 48).
	local crown_keys, crown_count = {}, 0
	for dx = -3, 3 do
		for dy = -2, 3 do
			for dz = -3, 3 do
				local x, y, z = dx, 24 + dy, -170 + dz
				if node_at(x, y, z) == "crystalminer:crystal_block_amber" then
					crown_count = crown_count + 1
					crown_keys[(2 * x + 1) .. "," .. (2 * y + 1) .. "," .. (2 * z + 1)] = "crystal_block_amber"
				end
			end
		end
	end
	T.eq(crown_count, 25, "Octahedral Clock Tower crown has 25 crystal_block_amber voxels")
	local crown_det = S.detect(crown_keys)
	T.eq(S.identify(crown_det).symbol, "m-3m", "Octahedral Clock Tower crown exact m-3m symmetry")
	T.eq(#crown_det.ops, 48, "Octahedral Clock Tower crown order 48")
	T.eq(node_at(0, 1, -170), "crystalminer:slate_pillar", "Clock Tower central shaft grounded at y=1")

	-- 3. Synchrotron Control Atrium lectern moved out of masonry wall to (3, 1, 154) with clear air above and in front.
	T.eq(node_at(3, 1, 154), "crystalminer:lectern", "Synchrotron lectern at (3,1,154)")
	T.eq(node_at(3, 2, 154), "air", "open air directly above Synchrotron lectern at (3,2,154)")
	T.eq(node_at(2, 1, 154), "air", "reader feet clear in front of Synchrotron lectern at (2,1,154)")
	T.eq(node_at(2, 2, 154), "air", "reader head clear in front of Synchrotron lectern at (2,2,154)")

	-- 4. East Geode Crossroads bollard shifted to x=81 so x=82 sightline to # East Geode Crossroads is unobstructed.
	T.eq(node_at(81, -18, -73), "crystalminer:slate", "East Geode Crossroads bollard base at (81,-18,-73)")
	T.eq(node_at(81, -17, -73), "crystalminer:lantern", "East Geode Crossroads bollard lantern at (81,-17,-73)")
	T.eq(node_at(82, -18, -73), "air", "clear plaque sightline at (82,-18,-73)")
	T.eq(node_at(82, -17, -73), "air", "clear plaque sightline at (82,-17,-73)")

	-- 5. Key structural seals & mounted lighting checks (Bell Tower, Headframe, Lookout, Townhouses, Glasshouse, Guild Hall, Mine Hub).
	T.ok(is_solid_floor(node_at(151, 5, 76)) and is_solid_floor(node_at(156, 5, 71)),
		"Crystal Bell Tower y=5 collar slab sealed")
	T.eq(node_at(144, 18, -77), "crystalminer:wood_beam", "Mine Headframe y=18 spanning girder")
	T.eq(node_at(146, -13, -76), "air", "removed floating mid-shaft lamp at (146,-13,-76)")
	T.eq(node_at(142, -13, -76), "crystalminer:lamp", "Mine Hub portal lintel lamp mounted at (142,-13,-76)")
	T.eq(node_at(-157, 16, 105), "crystalminer:plaza", "West Lookout Tower y=16 deck supports NW pillar")
	T.eq(node_at(-157, 20, 105), "crystalminer:copper_roof", "West Lookout Tower 5x5 y=20 roof covers NW pillar")
	T.eq(node_at(-109, 4, -171), "crystalminer:wood_beam", "Townhouse porch lantern bracket at y=4")
	T.eq(node_at(-108, 8, -162), "crystalminer:lamp", "Townhouse 2F tie-beam interior lamp at y=8")
	T.eq(node_at(-150, 11, -78), "crystalminer:post", "Glasshouse ridge lantern suspension rod")
	T.eq(node_at(133, -17, -81), "crystalminer:lantern", "Mine Hub south perimeter bollard lantern along z=-81")
	T.eq(node_at(137, -13, -81), "crystalminer:lamp", "Mine Hub south ceiling lamp along z=-81")
	local guild_lights = 0
	for _, gx in ipairs({ 140, 148, 156 }) do
		for _, gz in ipairs({ -110, -103, -96 }) do
			local gn = node_at(gx, 7, gz)
			if gn == "crystalminer:lamp" or gn == "crystalminer:lantern" then guild_lights = guild_lights + 1 end
		end
	end
	T.eq(guild_lights, 9, "Mineralogy Guild Hall upgraded 3x3 ceiling light grid")
end)

T.finish()
