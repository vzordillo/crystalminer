package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local D = require("decor")
local WB = require("world_builds")
local SG = require("signs")
local T = require("testlib")

print("decor")

local regions = {}
for _, a in ipairs(content.regions) do
	regions[#regions + 1] = { id = a.id, r = S.region(L.region_spec(a)), style = a.style }
end

local placements = {}
for _, e in ipairs(regions) do
	for _, p in ipairs(D.region(e.r, e.style)) do p.from = e.id .. " architecture"; placements[#placements + 1] = p end
	for _, p in ipairs(D.island(e.r, e.style)) do p.from = e.id .. " landscape"; placements[#placements + 1] = p end
end

T.run("every region has a known style", function()
	for _, e in ipairs(regions) do T.ok(D.STYLES[e.style], e.id .. " style " .. tostring(e.style)) end
end)

T.run("no decoration enters a build space or its border, below the roofs", function()
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		for _, p in ipairs(placements) do
			local inside = p.x >= b.x0 - 1 and p.x <= b.x1 + 1 and p.z >= b.z0 - 1 and p.z <= b.z1 + 1
			T.ok(not (inside and p.y <= b.y1 + 1), p.n .. " from " .. p.from .. " at " .. p.x .. "," .. p.y .. "," .. p.z .. " is inside " .. e.id)
		end
	end
end)

T.run("the arrival plaza, the arch and the path to each region are clear", function()
	local solid = {}
	for _, p in ipairs(placements) do if p.y >= 1 then solid[p.x .. "," .. p.y .. "," .. p.z] = p.from end end
	for _, e in ipairs(regions) do
		local b, pl = D.extent(e.r), D.plaza(e.r)
		for x = pl.x0, pl.x1 do
			for z = pl.z0, pl.z1 do
				for y = 1, 6 do T.ok(not solid[x .. "," .. y .. "," .. z], e.id .. " plaza blocked by " .. tostring(solid[x .. "," .. y .. "," .. z])) end
			end
		end
		for z = pl.z1, b.z0 - 2 do
			for x = b.cx - 2, b.cx + 2 do
				for y = 1, 3 do T.ok(not solid[x .. "," .. y .. "," .. z], e.id .. " approach blocked at " .. x .. "," .. y .. "," .. z) end
			end
		end
	end
end)

T.run("worlds do not touch each other or the museum", function()
	local boxes = {}
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local cz = math.floor((b.z0 + b.z1) / 2)
		boxes[#boxes + 1] = { e.id, b.cx - D.ISLAND_RADIUS - 3, b.cx + D.ISLAND_RADIUS + 3, math.min(cz - D.ISLAND_RADIUS, D.plaza(e.r).z0) - 3, cz + D.ISLAND_RADIUS + 3 }
	end
	boxes[#boxes + 1] = { "museum_campus", -128, 128, -122, 142 }
	for i = 1, #boxes do
		for j = i + 1, #boxes do
			local a, c = boxes[i], boxes[j]
			T.ok(a[3] < c[2] or c[3] < a[2] or a[5] < c[4] or c[5] < a[4], a[1] .. " overlaps " .. c[1])
		end
	end
end)

T.run("decorations of different worlds do not collide", function()
	local owner = {}
	for _, p in ipairs(placements) do
		local k = p.x .. "," .. p.y .. "," .. p.z
		local world = p.from:match("^(%S+)")
		if owner[k] and owner[k] ~= world and p.y >= 1 then error(k .. ": " .. owner[k] .. " and " .. world) end
		owner[k] = owner[k] or world
	end
end)

T.run("every world has expanded R=68 landscape: multi-species forests, 5-colour crystal ore outcrops, pond, boulders, lamps, flowers", function()
	T.eq(D.ISLAND_RADIUS, 68, "D.ISLAND_RADIUS expanded to 68 (within R_flat = 70)")
	for _, e in ipairs(regions) do
		local list, counts = D.island(e.r, e.style, e.id)
		local list2 = D.island(e.r, e.style, e.id)
		T.eq(#list, #list2, e.id .. " deterministic placement count")
		T.ok(counts.trees >= 30 and counts.trees <= 38, e.id .. " trees " .. counts.trees)
		T.ok(counts.oaks >= 12 and counts.pines >= 12, e.id .. " multi-species trees oaks=" .. counts.oaks .. " pines=" .. counts.pines)
		T.ok(counts.formations >= 30 and counts.formations <= 40, e.id .. " formations " .. counts.formations)
		T.ok(counts.flowers >= 50 and counts.flowers <= 75, e.id .. " flowers " .. counts.flowers)
		T.ok(counts.boulders >= 10, e.id .. " moss_stone boulders " .. counts.boulders)
		T.ok(counts.lamps >= 5, e.id .. " garden lamp posts " .. counts.lamps)
		T.eq(counts.ponds, 1, e.id .. " has 1 scenic mineral pond")
		local b = D.extent(e.r)
		local g = WB.grid_info(e.id)
		local seen, has_node = {}, {}
		for _, p in ipairs(list) do
			local k = p.x .. "," .. p.y .. "," .. p.z
			T.ok(not seen[k], e.id .. " D.island duplicate voxel at " .. k)
			seen[k] = p.n
			has_node[p.n] = true
			T.ok(math.abs(p.x - g.gcx) <= D.ISLAND_RADIUS and math.abs(p.z - g.gcz) <= D.ISLAND_RADIUS,
				e.id .. " D.island node out of R=68 flat clearing at " .. p.x .. "," .. p.z)
			T.ok(p.y >= 0 and p.y <= b.y1 + 10, e.id .. " D.island y out of world_box: " .. p.y)
		end
		-- Verify both tree species, all 5 crystal colors, crystal ores, pond materials, and moss_stone appear.
		for _, req in ipairs({
			"bark", "leaves", "pine_bark", "pine_leaves",
			"crystal_cyan", "crystal_purple", "crystal_pink", "crystal_amber", "crystal_emerald",
			"crystal_ore_cyan", "crystal_ore_purple", "crystal_ore_amber", "crystal_ore_emerald",
			"water_tile", "gravel_mineral", "sandstone", "moss_stone", "waystone",
		}) do
			T.ok(has_node[req], e.id .. " D.island missing expected node " .. req)
		end
		-- Verify every pond water_tile sits over a solid non-ground bed (zero ground bleed-through).
		for _, p in ipairs(list) do
			if p.n == "water_tile" then
				T.eq(p.y, 1, e.id .. " water_tile at y=1")
				local bed = seen[p.x .. ",0," .. p.z]
				T.ok(bed == "gravel_mineral" or bed == "slate_tile",
					e.id .. " water_tile at " .. p.x .. "," .. p.z .. " sits over solid bed (" .. tostring(bed) .. ")")
			end
		end
	end
end)

local VALID_NODES = {}
for _, n in ipairs({
	-- Existing scenery & furniture nodes (init.lua, furniture.lua)
	"stone_brick", "slate", "slate_tile", "slate_grid", "slate_pillar", "plaza", "pillar",
	"plaster", "brick", "path", "marble", "planks", "bark", "leaves", "hedge", "fence",
	"lamp", "light_strip", "roof_glass", "glass", "carpet", "bench", "pot", "plant", "post",
	"flower_pink", "flower_blue", "flower_white",
	"crystal_cyan", "crystal_purple", "crystal_pink",
	"crystal_block_cyan", "crystal_block_purple", "crystal_block_pink",
	"tier_lamp_1", "tier_lamp_2", "tier_lamp_3", "tier_lamp_4",
	-- New scenery nodes (scenery_nodes.lua)
	"bookshelf", "lectern", "chalkboard", "water_tile",
	"mosaic_2", "mosaic_3", "mosaic_4", "mosaic_6",
	"table", "chair_node", "lantern", "brick_warm", "wood_beam", "topiary",
	"rug_teal", "rug_amber", "display_case",
	"crystal_amber", "crystal_emerald", "crystal_block_amber", "crystal_block_emerald",
	"copper_roof", "cafe_counter",
	-- Expanded Continent & World Scale nodes (scenery_nodes.lua)
	"basalt", "limestone_raw", "granite", "sandstone", "gravel_mineral", "calcite_snow", "moss_stone",
	"pine_bark", "pine_leaves",
	"crystal_ore_cyan", "crystal_ore_purple", "crystal_ore_amber", "crystal_ore_emerald",
	"awning_red", "awning_teal", "clock_face", "mine_rail", "beamline_magnet", "waystone",
}) do VALID_NODES[n] = true end

T.run("every placement in D.region and D.island uses a valid registered crystalminer node", function()
	for _, p in ipairs(placements) do
		T.ok(VALID_NODES[p.n], p.from .. " uses unknown node " .. tostring(p.n))
	end
end)

T.run("cardinal continent road connectors align on all adjacent world pairs and outer edges get Crystal Overlook Belvederes", function()
	local maps, grids = {}, {}
	local total_roads, total_belvederes = 0, 0
	for _, e in ipairs(regions) do
		local list, st = D.island(e.r, e.style, e.id)
		total_roads = total_roads + st.roads
		total_belvederes = total_belvederes + st.belvederes
		local m = {}
		for _, p in ipairs(list) do m[p.x .. "," .. p.y .. "," .. p.z] = p end
		maps[e.id] = m
		grids[e.id] = WB.grid_info(e.id)
	end
	T.eq(total_roads, 72, "72 directed cardinal road connectors across 23 worlds")
	T.eq(total_belvederes, 20, "20 dead-end outer continent Crystal Overlook Belvederes")
	local DIRS = {
		{ key = "n", opp = "s", dx = 0,  dz = 1,  tx = 1, tz = 0 },
		{ key = "s", opp = "n", dx = 0,  dz = -1, tx = 1, tz = 0 },
		{ key = "e", opp = "w", dx = 1,  dz = 0,  tx = 0, tz = 1 },
		{ key = "w", opp = "e", dx = -1, dz = 0,  tx = 0, tz = 1 },
	}
	local EXPECT_ROAD = { [-2] = "slate_tile", [-1] = "path", [0] = "plaza", [1] = "path", [2] = "slate_tile" }
	for _, e in ipairs(regions) do
		local g = grids[e.id]
		local m = maps[e.id]
		for _, dir in ipairs(DIRS) do
			local function at(gcx, gcz, d, t)
				return gcx + dir.dx * d + dir.tx * t, gcz + dir.dz * d + dir.tz * t
			end
			local nbr_id = g.adj[dir.key]
			if nbr_id then
				local ng = grids[nbr_id]
				T.eq(ng.adj[dir.opp], e.id, e.id .. " symmetric adjacency with " .. nbr_id)
				-- Axis alignment: E-W neighbors share exact gcz; N-S neighbors share exact gcx.
				if dir.dx ~= 0 then
					T.eq(g.gcz, ng.gcz, e.id .. "<->" .. nbr_id .. " share exact gcz")
					T.eq(math.abs(g.gcx - ng.gcx), 160, e.id .. "<->" .. nbr_id .. " 160-block E-W pitch")
				else
					T.eq(g.gcx, ng.gcx, e.id .. "<->" .. nbr_id .. " share exact gcx")
					T.eq(math.abs(g.gcz - ng.gcz), 160, e.id .. "<->" .. nbr_id .. " 160-block N-S pitch")
				end
				-- Verify 5-wide paved road right out to +-68 with clear carriageway (y = 1..4).
				for d = 48, 68 do
					for t = -2, 2 do
						local x, z = at(g.gcx, g.gcz, d, t)
						local floor_p = m[x .. ",0," .. z]
						T.ok(floor_p and floor_p.n == EXPECT_ROAD[t],
							string.format("%s %s road tile at d=%d t=%d (%d,%d) got %s",
								e.id, dir.key, d, t, x, z, floor_p and floor_p.n or "nil"))
						for y = 1, 4 do
							T.ok(m[x .. "," .. y .. "," .. z] == nil,
								string.format("%s %s road blocked at %d,%d,%d", e.id, dir.key, x, y, z))
						end
					end
				end
				-- Verify lantern pairs spaced 14 blocks apart (d = 52 and d = 66, offset +-3).
				for _, ld in ipairs({ 52, 66 }) do
					for _, lt in ipairs({ -3, 3 }) do
						local lx, lz = at(g.gcx, g.gcz, ld, lt)
						T.ok(m[lx .. ",4," .. lz] and m[lx .. ",4," .. lz].n == "lantern",
							string.format("%s %s road lantern missing at d=%d t=%d", e.id, dir.key, ld, lt))
					end
				end
			else
				-- Dead-end outer continent edge: no road stub at +-68, scenic Crystal Overlook Belvedere at d=56..66.
				local ex, ez = at(g.gcx, g.gcz, 68, 0)
				T.ok(m[ex .. ",0," .. ez] == nil, e.id .. " " .. dir.key .. " dead-end must not pave road at +-68")
				for _, side in ipairs({ -5, 5 }) do
					local bx, bz = at(g.gcx, g.gcz, 65, side)
					local ore = m[bx .. ",4," .. bz]
					T.ok(ore and ore.n:find("^crystal_ore_"), e.id .. " " .. dir.key .. " belvedere beacon crystal_ore")
					local lx, lz = at(g.gcx, g.gcz, 57, side)
					T.ok(m[lx .. ",4," .. lz] and m[lx .. ",4," .. lz].n == "lantern",
						e.id .. " " .. dir.key .. " belvedere lantern")
				end
				local bench_x, bench_z = at(g.gcx, g.gcz, 61, 3)
				T.ok(m[bench_x .. ",1," .. bench_z] and m[bench_x .. ",1," .. bench_z].n == "bench",
					e.id .. " " .. dir.key .. " belvedere viewing bench")
			end
		end
	end
end)

local VALID_BOOKS = {}
for _, id in ipairs({
	"museum_primer", "chirality_hands", "symmetry_cheat_sheet", "timeline_footnotes",
	"space_groups_guide", "portal_field_guide", "space_groups_230", "pentagon_tile_tragedy",
	"bragg_dinner_table", "mirror_inversion_riddles", "hauy_dropped_calcite",
	"shechtman_impossible_spot", "xray_invisible_atoms", "field_guide_habits",
}) do VALID_BOOKS[id] = true end

T.run("all 23 worlds generate non-empty, spatially valid world_builds", function()
	T.eq(#regions, 23, "23 symmetry worlds")
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local pl = D.plaza(e.r)
		local reach = D.REACH[e.style or "cube"] or 5
		local cz = math.floor((b.z0 + b.z1) / 2)
		T.eq(WB.resolve(b), e.id, "WB.resolve resolves " .. e.id)
		local wb = WB.build(e.id, b, reach, pl)
		T.ok(#wb.placements >= 1400, e.id .. " has richly expanded world_builds placements (" .. #wb.placements .. ")")
		T.ok(#wb.keep >= 1, e.id .. " reserves keep-out boxes")
		T.ok(#wb.signs >= 1, e.id .. " has themed signs")
		local seen, waystones = {}, 0
		for _, p in ipairs(wb.placements) do
			T.ok(VALID_NODES[p.n], e.id .. " uses valid node " .. tostring(p.n))
			-- Stay inside [b.cx-59..b.cx+59] x [cz-59..cz+59] (well inside R=68) and vertical world_box limits.
			T.ok(p.x >= b.cx - 59 and p.x <= b.cx + 59, e.id .. " x out of safe island: " .. p.x)
			T.ok(p.z >= cz - 59 and p.z <= cz + 59, e.id .. " z out of safe island: " .. p.z)
			T.ok(p.y >= 0 and p.y <= b.y1 + 10, e.id .. " y out of world_box: " .. p.y)
			if p.n == "waystone" then
				waystones = waystones + 1
				T.ok(p.x > b.cx + 7 or p.x < b.cx - 7, e.id .. " waystone strictly outside arrival sightline")
			end
			-- Clear of build box + border + reach + 3.
			local in_reg = p.x >= b.x0 - reach - 3 and p.x <= b.x1 + reach + 3
				and p.z >= b.z0 - reach - 3 and p.z <= b.z1 + reach + 3
			T.ok(not in_reg, e.id .. " placement enters region+reach+3 at " .. p.x .. "," .. p.z)
			-- Clear of arrival plaza + 3 (also keeps world NPC plaza edges unobstructed).
			local in_plaza = p.x >= pl.x0 - 3 and p.x <= pl.x1 + 3
				and p.z >= pl.z0 - 3 and p.z <= pl.z1 + 3
			T.ok(not in_plaza, e.id .. " placement enters plaza+3 at " .. p.x .. "," .. p.z)
			-- Clear of approach corridor.
			local in_approach = p.x >= b.cx - 7 and p.x <= b.cx + 7 and p.z >= pl.z0 and p.z <= b.z0
			T.ok(not in_approach, e.id .. " placement enters approach at " .. p.x .. "," .. p.z)
			-- Strict 1-node-per-voxel uniqueness.
			local k = p.x .. "," .. p.y .. "," .. p.z
			T.ok(not seen[k], e.id .. " duplicate voxel at " .. k)
			seen[k] = p.n
		end
		T.eq(waystones, 1, e.id .. " places exactly 1 Continent Atlas waystone")
		-- Every lectern has a valid book_id and matching lectern placement.
		for _, l in ipairs(wb.lecterns) do
			T.ok(VALID_BOOKS[l.book_id], e.id .. " unknown book_id " .. tostring(l.book_id))
			T.eq(seen[l.x .. "," .. l.y .. "," .. l.z], "lectern", e.id .. " lectern placement missing")
			T.ok(not (l.infotext or ""):find("CrystalMiner"), e.id .. " lectern infotext casing")
			T.ok(not (l.infotext or ""):find("Crystalminer"), e.id .. " lectern infotext casing")
		end
		-- Every wall sign has full 3D solid backing (width x height), clear 2-block corridor, and bottom >= 0.50.
		local TANG = { n = { 1, 0 }, s = { 1, 0 }, e = { 0, 1 }, w = { 0, 1 } }
		for _, s in ipairs(wb.signs) do
			if s.wall then
				local _, fits, sw, sh = SG.texture(s.format, s.text, s.opts)
				T.ok(fits, e.id .. " wall sign fits")
				local wn, hn = sw / SG.PX, sh / SG.PX
				local d, t = SG.DIR[s.dir], TANG[s.dir]
				T.ok(d ~= nil, e.id .. " invalid sign dir " .. tostring(s.dir))
				local px, py, pz = s.wall.x, s.wall.y + (s.dy or 0), s.wall.z
				local bot, top = py - hn / 2, py + hn / 2
				T.ok(bot >= 0.50, string.format("%s wall sign clips floor (bot=%.2f)", e.id, bot))
				local y0 = math.floor(bot + 0.5 + 1e-6)
				local y1 = math.floor(top + 0.5 - 1e-6)
				local cx_t = (t[1] ~= 0) and px or pz
				local c0 = math.floor(cx_t - wn / 2 + 0.5 + 1e-6)
				local c1 = math.floor(cx_t + wn / 2 + 0.5 - 1e-6)
				for c = c0, c1 do
					local bx = (t[1] ~= 0) and c or math.floor(px + 0.5)
					local bz = (t[2] ~= 0) and c or math.floor(pz + 0.5)
					for yy = y0, y1 do
						local back = seen[bx .. "," .. yy .. "," .. bz]
						T.ok(back ~= nil and back ~= "roof_glass",
							string.format("%s wall sign unbacked at %d,%d,%d (%s)", e.id, bx, yy, bz, tostring(back)))
						for depth = 1, 2 do
							local fx, fz = bx + d.x * depth, bz + d.z * depth
							local front = seen[fx .. "," .. yy .. "," .. fz]
							T.ok(front == nil,
								string.format("%s wall sign blocked at depth %d (%d,%d,%d)=%s", e.id, depth, fx, yy, fz, tostring(front)))
						end
					end
				end
			end
		end
	end
end)

T.run("WB.meta attaches interactive metadata across all 23 worlds with zero Mystery Lab spoilers", function()
	local total_meta, books_tagged, chalk_tagged, cafe_tagged, vitrines_tagged = 0, 0, 0, 0, 0
	local waystones_tagged, ores_tagged, mystery_notebook_tagged = 0, 0, 0
	local mystery_forbidden = {
		"4/m", "four%-fold", "fourfold", "4%-fold", "tetragonal",
		"horizontal mirror", "mirror plane", "mirror", "inversion",
		"quarter turn", "90°", "90 deg", "order 8", "8 copies", "eight",
	}
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local reach = D.REACH[e.style or "cube"] or 5
		local pl = D.plaza(e.r)
		local wb = WB.build(e.id, b, reach, pl)
		local meta_list = WB.meta(e.id, b, reach, pl)
		T.eq(#meta_list, #wb.meta, e.id .. " WB.meta matches wb.meta")
		local by_pos, meta_by_pos = {}, {}
		for _, p in ipairs(wb.placements) do by_pos[p.x .. "," .. p.y .. "," .. p.z] = p.n end
		for _, m in ipairs(meta_list) do
			total_meta = total_meta + 1
			local k = m.x .. "," .. m.y .. "," .. m.z
			local node_name = by_pos[k]
			T.ok(node_name ~= nil, e.id .. " meta entry has placement at " .. k)
			T.ok(type(m.fields.infotext) == "string" and #m.fields.infotext > 0, e.id .. " meta infotext at " .. k)
			meta_by_pos[k] = m.fields
			if e.id == "mystery_lab" then
				for mk, mv in pairs(m.fields) do
					local low = tostring(mv):lower()
					for _, pat in ipairs(mystery_forbidden) do
						T.ok(not low:find(pat), "mystery_lab meta " .. mk .. " leaked '" .. pat .. "': " .. tostring(mv))
					end
				end
			end
		end
		for _, p in ipairs(wb.placements) do
			local k = p.x .. "," .. p.y .. "," .. p.z
			local fm = meta_by_pos[k]
			if p.n == "bookshelf" then
				T.ok(fm and VALID_BOOKS[fm.book_id] and type(fm.shelf_name) == "string" and #fm.shelf_name > 0,
					e.id .. " bookshelf meta at " .. k)
				books_tagged = books_tagged + 1
			elseif p.n == "chalkboard" then
				if e.id == "mystery_lab" then
					T.ok(fm and fm.interact == "mystery_notebook", "mystery_lab chalkboard opens mystery_notebook")
					mystery_notebook_tagged = mystery_notebook_tagged + 1
				else
					T.ok(fm and fm.interact == "bragg_lab", e.id .. " chalkboard opens bragg_lab")
					chalk_tagged = chalk_tagged + 1
				end
			elseif p.n == "cafe_counter" then
				T.ok(fm and fm.interact == "cafe_menu", e.id .. " cafe_counter opens cafe_menu")
				cafe_tagged = cafe_tagged + 1
			elseif p.n == "display_case" then
				T.ok(fm and fm.interact == "specimen" and type(fm.specimen) == "string" and #fm.specimen > 0,
					e.id .. " display_case vitrine specimen at " .. k)
				vitrines_tagged = vitrines_tagged + 1
			elseif p.n == "waystone" then
				T.ok(fm and fm.interact == "continent_atlas"
					and fm.infotext == "Symmetry Continent Atlas (click to view map & travel)",
					e.id .. " waystone continent_atlas meta at " .. k)
				waystones_tagged = waystones_tagged + 1
			elseif p.n:find("^crystal_ore_") then
				T.ok(fm and fm.interact == "geode_lab", e.id .. " crystal_ore geode_lab meta at " .. k)
				ores_tagged = ores_tagged + 1
			end
		end
	end
	T.ok(total_meta >= 300, "tagged " .. total_meta .. " world_builds interactive nodes")
	T.ok(books_tagged >= 50, "bookshelves tagged (" .. books_tagged .. ")")
	T.ok(chalk_tagged >= 6, "chalkboards tagged (" .. chalk_tagged .. ")")
	T.ok(cafe_tagged >= 15, "cafe counters tagged (" .. cafe_tagged .. ")")
	T.ok(vitrines_tagged >= 80, "display cases tagged (" .. vitrines_tagged .. ")")
	T.eq(waystones_tagged, 23, "all 23 worlds have continent_atlas waystone metadata")
	T.ok(ores_tagged >= 80, "world_builds crystal_ore veins tagged (" .. ores_tagged .. ")")
	T.eq(mystery_notebook_tagged, 1, "mystery_lab chalkboard tagged for detective notebook")
end)

local SIGN_LIMIT = { plaque = { 384, 192 }, panel = { 576, 384 }, board = { 768, 576 }, banner = { 768, 192 }, label = { 192, 96 } }

T.run("every world_builds sign fits SG.texture() with 0 missing glyphs and lowercase crystalminer", function()
	local total = 0
	for _, e in ipairs(regions) do
		local extras = D.world_extras(e.r, e.style)
		T.ok(#extras.signs >= 1, e.id .. " extras has signs")
		for idx, s in ipairs(extras.signs) do
			total = total + 1
			local label = e.id .. " sign #" .. idx
			local tex, fits, w, h = SG.texture(s.format, s.text, s.opts)
			T.ok(fits, label .. " does not fit " .. tostring(s.format) .. ": " .. s.text)
			T.ok(w <= SIGN_LIMIT[s.format][1] and h <= SIGN_LIMIT[s.format][2], label .. " exceeds format bounds")
			T.ok(#tex < 60000, label .. " texture size " .. #tex)
			local stripped = s.text:gsub("%?", ""):gsub("\n", " ")
			for _, cp in ipairs(SG.codepoints(stripped)) do
				T.ok(cp ~= 63, label .. " has missing glyph in: " .. s.text)
			end
			T.ok(not s.text:find("CrystalMiner"), label .. " must spell crystalminer lowercase")
			T.ok(not s.text:find("Crystalminer"), label .. " must spell crystalminer lowercase")
		end
	end
	T.ok(total >= 40, "verified " .. total .. " world_builds signs")
end)

T.run("mystery_lab world_builds signs and placements contain zero symmetry leaks", function()
	local ml
	for _, e in ipairs(regions) do if e.id == "mystery_lab" then ml = e; break end end
	T.ok(ml ~= nil, "mystery_lab region exists")
	local b = D.extent(ml.r)
	local wb = WB.build(ml.id, b, D.REACH[ml.style], D.plaza(ml.r))
	local forbidden = {
		"4/m", "four%-fold", "fourfold", "4%-fold", "tetragonal",
		"horizontal mirror", "mirror plane", "mirror", "inversion",
		"quarter turn", "90°", "90 deg", "order 8", "8 copies", "eight",
	}
	for idx, s in ipairs(wb.signs) do
		local low = s.text:lower()
		for _, pat in ipairs(forbidden) do
			T.ok(not low:find(pat), "mystery_lab sign #" .. idx .. " leaked '" .. pat .. "': " .. s.text)
		end
	end
	T.eq(#wb.lecterns, 0, "mystery_lab has no spoiler lecterns")
	for _, p in ipairs(wb.placements) do
		T.ok(not p.n:find("^mosaic_"), "mystery_lab uses neutral geometry without " .. p.n)
	end
	-- Also check ALL D.world_extras metadata on mystery_lab (waystone, crystal_ore veins, shelves, desk/chalkboard).
	local ml_ex = D.world_extras(ml.r, ml.style, ml.id)
	T.ok(#ml_ex.meta >= 20, "mystery_lab D.world_extras carries metadata")
	for _, m in ipairs(ml_ex.meta) do
		for mk, mv in pairs(m.fields) do
			local low = tostring(mv):lower()
			for _, pat in ipairs(forbidden) do
				T.ok(not low:find(pat), "mystery_lab extras meta " .. mk .. " leaked '" .. pat .. "': " .. tostring(mv))
			end
		end
	end
end)

T.run("key crystallographic and mathematical symmetries in world_builds", function()
	local by_id = {}
	for _, e in ipairs(regions) do by_id[e.id] = e end
	-- 1. mirror_plaza East & West twin gazebos have exact x-mirror symmetry with identical colours.
	local mp = by_id.mirror_plaza
	local mpb = D.extent(mp.r)
	local mp_wb = WB.build("mirror_plaza", mpb, D.REACH[mp.style], D.plaza(mp.r))
	local mp_map = {}
	for _, p in ipairs(mp_wb.placements) do mp_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local checked_mirror = 0
	for _, p in ipairs(mp_wb.placements) do
		if p.x < mpb.cx - 20 then
			local mx = 2 * mpb.cx - p.x
			local twin = mp_map[mx .. "," .. p.y .. "," .. p.z]
			T.ok(twin ~= nil, "mirror_plaza missing mirror twin at " .. mx .. "," .. p.y .. "," .. p.z)
			T.eq(twin.n, p.n, "mirror_plaza colour/node preserved across m at " .. mx .. "," .. p.y .. "," .. p.z)
			checked_mirror = checked_mirror + 1
		end
	end
	T.ok(checked_mirror >= 200, "mirror_plaza checked " .. checked_mirror .. " mirrored blocks")
	-- 2. translation_hall East kiosks repeat identically every +10 in z.
	local th = by_id.translation_hall
	local thb = D.extent(th.r)
	local th_wb = WB.build("translation_hall", thb, D.REACH[th.style], D.plaza(th.r))
	local th_map = {}
	for _, p in ipairs(th_wb.placements) do th_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local th_cz = math.floor((thb.z0 + thb.z1) / 2)
	local checked_trans = 0
	for _, p in ipairs(th_wb.placements) do
		if p.x > thb.cx + 20 and p.z >= th_cz - 13 and p.z <= th_cz - 7 then
			for _, shift in ipairs({ 10, 20 }) do
				local img = th_map[p.x .. "," .. p.y .. "," .. (p.z + shift)]
				T.ok(img ~= nil and img.n == p.n, "translation_hall kiosk shift +" .. shift .. " mismatch for " .. p.n)
			end
			checked_trans = checked_trans + 1
		end
	end
	T.ok(checked_trans >= 80, "translation_hall checked " .. checked_trans .. " translated blocks")
	-- 3. impossible_room carries exact periodic-lattice wording and pentagon_tile_tragedy lectern.
	local ir = by_id.impossible_room
	local ir_ex = D.world_extras(ir.r, ir.style, ir.id)
	local found_exact = false
	for _, s in ipairs(ir_ex.signs) do
		if s.text:find("Periodic lattices allow only 1-, 2-, 3-, 4-, and 6-fold axes. A 3D cubic block grid drops 6-fold too.", 1, true) then
			found_exact = true
		end
	end
	T.ok(found_exact, "impossible_room has exact periodic-lattice wording")
	T.eq(ir_ex.lecterns[1].book_id, "pentagon_tile_tragedy", "impossible_room lectern book")
	-- 4. twin_mirrors 4 corner cloister alcoves have exact mm2 symmetry across x = cx and z = cz.
	local tm = by_id.twin_mirrors
	local tmb = D.extent(tm.r)
	local tm_cz = math.floor((tmb.z0 + tmb.z1) / 2)
	local tm_wb = WB.build("twin_mirrors", tmb, D.REACH[tm.style], D.plaza(tm.r))
	local tm_map = {}
	for _, p in ipairs(tm_wb.placements) do tm_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local checked_mm2 = 0
	for _, p in ipairs(tm_wb.placements) do
		if p.x <= tmb.cx - 25 and p.z >= tm_cz + 25 then
			local mx, mz = 2 * tmb.cx - p.x, 2 * tm_cz - p.z
			T.eq(tm_map[mx .. "," .. p.y .. "," .. p.z].n, p.n, "twin_mirrors NE mirror match")
			T.eq(tm_map[p.x .. "," .. p.y .. "," .. mz].n, p.n, "twin_mirrors SW mirror match")
			T.eq(tm_map[mx .. "," .. p.y .. "," .. mz].n, p.n, "twin_mirrors SE 2-fold match")
			checked_mm2 = checked_mm2 + 1
		end
	end
	T.ok(checked_mm2 >= 150, "twin_mirrors checked " .. checked_mm2 .. " mm2 blocks")
	-- 5. fourfold_tower & pinwheel_tiles chiral pinwheel beds AND outer corner pergolas detect as exact point group 4.
	for _, pid in ipairs({ "fourfold_tower", "pinwheel_tiles" }) do
		local pe = by_id[pid]
		local pb = D.extent(pe.r)
		local pwb = WB.build(pid, pb, D.REACH[pe.style], D.plaza(pe.r))
		local keys = {}
		local xlo = (pid == "fourfold_tower") and (pb.cx + 24) or (pb.x1 + D.REACH[pe.style] + 6)
		local xhi = (pid == "fourfold_tower") and (pb.cx + 34) or (pb.x1 + D.REACH[pe.style] + 14)
		for _, p in ipairs(pwb.placements) do
			if p.x >= xlo and p.x <= xhi and p.y >= 1 then
				keys[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = p.n
			end
		end
		local det = S.detect(keys)
		T.eq(S.identify(det).symbol, "4", pid .. " chiral pinwheel exact point group 4")
		T.eq(#det.ops, 4, pid .. " chiral pinwheel order 4")
		-- Outer 4 corner pergolas (|dx| >= 45, |dz| >= 45) also obey exact chiral point group 4!
		local pcz = math.floor((pb.z0 + pb.z1) / 2)
		local ckeys = {}
		for _, p in ipairs(pwb.placements) do
			if math.abs(p.x - pb.cx) >= 45 and math.abs(p.z - pcz) >= 45 and p.y >= 1 then
				ckeys[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = p.n
			end
		end
		local cdet = S.detect(ckeys)
		T.eq(S.identify(cdet).symbol, "4", pid .. " outer corner pergolas exact chiral point group 4")
		T.eq(#cdet.ops, 4, pid .. " outer corner pergolas order 4")
	end
	-- 6. glide_hall outer corner pergolas obey exact glide reflection (x-mirror + 4-block shift north).
	local gh = by_id.glide_hall
	local ghb = D.extent(gh.r)
	local gh_cz = math.floor((ghb.z0 + ghb.z1) / 2)
	local gh_wb = WB.build("glide_hall", ghb, D.REACH[gh.style], D.plaza(gh.r))
	local gh_map = {}
	for _, p in ipairs(gh_wb.placements) do gh_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local checked_glide = 0
	for _, p in ipairs(gh_wb.placements) do
		if p.x <= ghb.cx - 45 and math.abs(p.z - gh_cz) >= 45 then
			local mx = 2 * ghb.cx - p.x
			local twin = gh_map[mx .. "," .. p.y .. "," .. (p.z + 4)]
			T.ok(twin ~= nil and twin.n == p.n, "glide_hall outer corner glide match at " .. mx .. "," .. p.y .. "," .. (p.z + 4))
			checked_glide = checked_glide + 1
		end
	end
	T.ok(checked_glide >= 300, "glide_hall checked " .. checked_glide .. " glide-reflected corner blocks")
	-- 7. translation_hall 4 outer corner kiosks are strictly identical pure translations.
	local checked_corners = 0
	for _, p in ipairs(th_wb.placements) do
		if p.x <= thb.cx - 48 and p.z >= th_cz + 48 then
			for _, shift in ipairs({ { 104, 0 }, { 0, -104 }, { 104, -104 } }) do
				local img = th_map[(p.x + shift[1]) .. "," .. p.y .. "," .. (p.z + shift[2])]
				T.ok(img ~= nil and img.n == p.n and img.p2 == p.p2, "translation_hall corner kiosk shift mismatch")
			end
			checked_corners = checked_corners + 1
		end
	end
	T.ok(checked_corners >= 150, "translation_hall checked " .. checked_corners .. " translated corner blocks")
end)

T.run("D.region and D.island never collide and all 3 world NPC spots stay strictly air/air", function()
	for _, e in ipairs(regions) do
		local reg_map = {}
		for _, p in ipairs(D.region(e.r, e.style)) do
			reg_map[p.x .. "," .. p.y .. "," .. p.z] = p.n
		end
		for _, p in ipairs(D.island(e.r, e.style, e.id)) do
			local k = p.x .. "," .. p.y .. "," .. p.z
			T.ok(reg_map[k] == nil, e.id .. " D.island collides with D.region at " .. k .. " (" .. tostring(reg_map[k]) .. " vs " .. p.n .. ")")
		end
	end
	local solid = {}
	for _, p in ipairs(placements) do
		if p.y >= 1 then solid[p.x .. "," .. p.y .. "," .. p.z] = p.n end
	end
	for _, npc in ipairs({
		{ id = "mirror_leo",     x = 396, y = 1, z = 374 },
		{ id = "architect_hugo", x = 884, y = 1, z = 694 },
		{ id = "mentor_kai",     x = 884, y = 1, z = 856 },
	}) do
		T.ok(solid[npc.x .. "," .. npc.y .. "," .. npc.z] == nil, npc.id .. " feet blocked")
		T.ok(solid[npc.x .. "," .. (npc.y + 1) .. "," .. npc.z] == nil, npc.id .. " head blocked")
	end
end)

T.run("worlds.lua places signs/lecterns/waystones/crystal_ore meta, clears R=68 surroundings, and batches via VoxelManip", function()
	local nodes, metas, entities, fill_calls = {}, {}, {}, {}
	local function pkey(p) return p.x .. "," .. p.y .. "," .. p.z end
	local placed_signs, cleared_stale = 0, false
	local stale_obj = {
		removed = false,
		get_luaentity = function() return { name = "crystalminer:sign" } end,
		get_pos = function() return { x = 880, y = 2, z = 720 } end,
		remove = function(self) self.removed = true; cleared_stale = true end,
	}
	entities[1] = stale_obj
	local ir
	for _, a in ipairs(content.regions) do if a.id == "impossible_room" then ir = a; break end end
	local live = { area = ir, region = S.region(L.region_spec(ir)), symbol = ir.symbol }
	local b_ir = D.extent(live.region)
	local cm = {
		content = content, D = D, L = L, GROUND_Y = 0,
		GUIDES = require("guides"),
		regions = { live },
		on_build = {}, on_clear = {},
		load_region = function() end,
		fill_fast = function(x0, x1, y0, y1, z0, z1, name)
			fill_calls[#fill_calls + 1] = { x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1, name = name }
		end,
		world_box = function(lv)
			local b = D.extent(lv.region)
			local R = D.ISLAND_RADIUS + 6
			local cz = math.floor((b.z0 + b.z1) / 2)
			return { min = { b.cx - R, -1, cz - R }, size = { 2 * R + 1, b.y1 + 12, 2 * R + 1 } }
		end,
		SG = {
			on_wall = function() placed_signs = placed_signs + 1 end,
			place = function() placed_signs = placed_signs + 1 end,
		},
	}
	local env = setmetatable({
		crystalminer = cm,
		core = {
			set_node = function(pos, node) nodes[pkey(pos)] = node end,
			get_node = function(pos) return nodes[pkey(pos)] or { name = "air", param2 = 0 } end,
			get_meta = function(pos)
				local k = pkey(pos)
				metas[k] = metas[k] or { kv = {}, set_string = function(self, mk, mv) self.kv[mk] = mv end }
				return metas[k]
			end,
			get_objects_inside_radius = function() return entities end,
		},
	}, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/worlds.lua")), env)()
	T.eq(#cm.on_clear, 1, "worlds.lua registers on_clear")
	T.eq(#cm.on_build, 1, "worlds.lua registers on_build")
	cm.on_clear[1]()
	T.ok(cleared_stale, "on_clear removes stale world signs")
	T.eq(#fill_calls, 8, "on_clear clears 4 outer strips (air + ground) around region build box")
	local g_ir = WB.grid_info(ir.id)
	for _, fc in ipairs(fill_calls) do
		-- Ensure clear strips never intrude into the region build box [b.x0..b.x1, b.z0..b.z1]
		-- AND never erase inter-world Crystal Avenues / lamps outside gcx +/- ISLAND_RADIUS (68).
		local overlaps_build = not (fc.x1 < b_ir.x0 or fc.x0 > b_ir.x1 or fc.z1 < b_ir.z0 or fc.z0 > b_ir.z1)
		T.ok(not overlaps_build, "on_clear strip must never wipe region build box")
		T.ok(fc.x0 >= g_ir.gcx - D.ISLAND_RADIUS and fc.x1 <= g_ir.gcx + D.ISLAND_RADIUS
			and fc.z0 >= g_ir.gcz - D.ISLAND_RADIUS and fc.z1 <= g_ir.gcz + D.ISLAND_RADIUS,
			"on_clear strip must stay strictly inside gcx/gcz +/- ISLAND_RADIUS (68)")
	end
	cm.on_build[1]()
	local ex = D.world_extras(live.region, live.area.style, live.area.id)
	-- 4 standard plaza/arch/portal signs + all world_builds signs.
	T.eq(placed_signs, 4 + #ex.signs, "places all world_builds signs alongside standard signs")
	T.eq(#ex.lecterns, 1, "impossible_room has 1 lectern")
	local l = ex.lecterns[1]
	local lm = metas[l.x .. "," .. l.y .. "," .. l.z]
	T.ok(lm ~= nil, "lectern metadata attached")
	T.eq(lm.kv.book_id, "pentagon_tile_tragedy", "lectern book_id metadata")
	T.ok(type(lm.kv.infotext) == "string" and #lm.kv.infotext > 0, "lectern infotext metadata")
	-- Verify worlds.lua sets waystone & crystal_ore_* nodes and applies ALL extras.meta (including WB.meta).
	local waystone_ok, ore_ok = 0, 0
	for _, m in ipairs(ex.meta) do
		local k = m.x .. "," .. m.y .. "," .. m.z
		local got = metas[k]
		T.ok(got ~= nil, "worlds.lua applied meta at " .. k)
		for fk, fv in pairs(m.fields) do
			T.eq(got.kv[fk], fv, "worlds.lua meta field " .. fk)
		end
		if m.n == "waystone" then
			T.eq(nodes[k] and nodes[k].name, "crystalminer:waystone", "worlds.lua ensures waystone node placed")
			waystone_ok = waystone_ok + 1
		elseif m.n and m.n:find("^crystal_ore_") then
			T.eq(nodes[k] and nodes[k].name, "crystalminer:" .. m.n, "worlds.lua ensures crystal_ore node placed")
			ore_ok = ore_ok + 1
		end
	end
	T.eq(waystone_ok, 1, "worlds.lua placed and tagged waystone")
	T.ok(ore_ok >= 30, "worlds.lua placed and tagged crystal_ore veins (" .. ore_ok .. ")")

	-- Also exercise the batched VoxelManip path in worlds.lua.
	local vm_writes, vm_nodes = 0, {}
	local cids, next_cid = {}, 1
	local function mock_voxel_area(min_e, max_e)
		local sx = max_e.x - min_e.x + 1
		local sy = max_e.y - min_e.y + 1
		return {
			index = function(_, x, y, z)
				return (z - min_e.z) * sy * sx + (y - min_e.y) * sx + (x - min_e.x) + 1
			end,
		}
	end
	local cm2 = {
		content = content, D = D, L = L, GROUND_Y = 0,
		GUIDES = require("guides"),
		regions = { live },
		on_build = {}, on_clear = {},
		load_region = function() end,
		world_box = cm.world_box,
		SG = { on_wall = function() end, place = function() end },
	}
	local env2 = setmetatable({
		crystalminer = cm2,
		core = {
			get_content_id = function(name)
				if not cids[name] then cids[name] = next_cid; next_cid = next_cid + 1 end
				return cids[name]
			end,
			get_voxel_manip = function()
				local emin, emax, buf, p2buf
				return {
					read_from_map = function(_, p1, p2) emin, emax = p1, p2; buf, p2buf = {}, {}; return emin, emax end,
					get_data = function() return buf end,
					get_param2_data = function() return p2buf end,
					set_data = function(_, d) buf = d end,
					set_param2_data = function(_, d) p2buf = d end,
					write_to_map = function()
						vm_writes = vm_writes + 1
						local area = mock_voxel_area(emin, emax)
						for x = emin.x, emax.x do
							for y = emin.y, emax.y do
								for z = emin.z, emax.z do
									local cid = buf[area:index(x, y, z)]
									if cid then vm_nodes[x .. "," .. y .. "," .. z] = cid end
								end
							end
						end
					end,
				}
			end,
			set_node = function() end,
			get_node = function() return { name = "air", param2 = 0 } end,
			get_meta = function() return { set_string = function() end } end,
			get_objects_inside_radius = function() return {} end,
		},
	}, { __index = _G })
	rawset(_G, "VoxelArea", { new = function(_, o) return mock_voxel_area(o.MinEdge, o.MaxEdge) end })
	local ok_vm, err_vm = pcall(function()
		setfenv(assert(loadfile("mods/crystalminer/worlds.lua")), env2)()
		cm2.on_build[1]()
	end)
	rawset(_G, "VoxelArea", nil)
	T.ok(ok_vm, "worlds.lua VoxelManip batch build succeeded: " .. tostring(err_vm))
	T.eq(vm_writes, 1, "worlds.lua wrote plaza/walls/portal/arch in 1 batched VoxelManip call")
	local pl_ir = D.plaza(live.region)
	T.eq(vm_nodes[pl_ir.portal.x .. ",1," .. pl_ir.portal.z], cids["crystalminer:teleporter"], "VM wrote teleporter")
	T.eq(vm_nodes[pl_ir.x0 .. ",0," .. pl_ir.z0], cids["crystalminer:plaza"], "VM wrote plaza floor")
end)

T.run("decor.lua and world_builds.lua perform zero global writes (GSET = 0)", function()
	local function check_no_globals(path)
		local writes = {}
		local guard = setmetatable({}, {
			__index = _G,
			__newindex = function(_, k) writes[#writes + 1] = tostring(k) end,
		})
		local fn = assert(loadfile(path))
		setfenv(fn, guard)
		local mod = fn()
		T.ok(type(mod) == "table", path .. " returned module table")
		T.eq(#writes, 0, path .. " global writes: " .. table.concat(writes, ", "))
	end
	check_no_globals("mods/crystalminer/world_builds.lua")
	check_no_globals("mods/crystalminer/decor.lua")
end)

T.run("world_builds 0 floating components, right-handed 4_1 spiral_tower, 4mm square_court lamps, accurate vitrines, clear steles, and _world_extras consumption", function()
	local by_id = {}
	local dirs6 = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
	for _, e in ipairs(regions) do
		by_id[e.id] = e
		local b = D.extent(e.r)
		local wb = WB.build(e.id, b, D.REACH[e.style], D.plaza(e.r))
		local wmap = {}
		for _, p in ipairs(wb.placements) do
			if p.n ~= "air" then wmap[p.x .. "," .. p.y .. "," .. p.z] = p.n end
		end
		local visited, floating = {}, 0
		for k in pairs(wmap) do
			if not visited[k] then
				local q, head, grounded = { k }, 1, false
				visited[k] = true
				while head <= #q do
					local cur = q[head]
					head = head + 1
					local x, y, z = cur:match("^(-?%d+),(-?%d+),(-?%d+)$")
					x, y, z = tonumber(x), tonumber(y), tonumber(z)
					if y <= 1 then grounded = true end
					for _, d in ipairs(dirs6) do
						local nk = (x + d[1]) .. "," .. (y + d[2]) .. "," .. (z + d[3])
						if wmap[nk] and not visited[nk] then
							visited[nk] = true
							q[#q + 1] = nk
						end
					end
				end
				if not grounded then floating = floating + 1 end
			end
		end
		T.eq(floating, 0, e.id .. " has 0 floating 3D components")
	end

	-- 1. spiral_tower (# Helical Viewing Tower (4₁)) climbs counterclockwise (South -> East -> North -> West = right-handed 4_1)
	-- and ties its y=9 deck cleanly to outer (±4, ±4) columns.
	local st = by_id.spiral_tower
	local stb = D.extent(st.r)
	local st_wb = WB.build("spiral_tower", stb, D.REACH[st.style], D.plaza(st.r))
	local st_map = {}
	for _, p in ipairs(st_wb.placements) do st_map[p.x .. "," .. p.y .. "," .. p.z] = p.n end
	local tcx = stb.cx - 30
	local tcz = math.floor((stb.z0 + stb.z1) / 2)
	T.eq(st_map[(tcx - 1) .. ",1," .. (tcz - 2)], "stone_brick", "spiral_tower step y=1 on South (-Z)")
	T.eq(st_map[(tcx + 1) .. ",2," .. (tcz - 2)], "stone_brick", "spiral_tower step y=2 on South (-Z, +X)")
	T.eq(st_map[(tcx + 2) .. ",3," .. (tcz - 1)], "stone_brick", "spiral_tower step y=3 on East (+X)")
	T.eq(st_map[(tcx + 2) .. ",4," .. (tcz + 1)], "stone_brick", "spiral_tower step y=4 on East (+X, +Z)")
	T.eq(st_map[(tcx + 1) .. ",5," .. (tcz + 2)], "stone_brick", "spiral_tower step y=5 on North (+Z)")
	T.eq(st_map[(tcx - 1) .. ",6," .. (tcz + 2)], "stone_brick", "spiral_tower step y=6 on North (+Z, -X)")
	T.eq(st_map[(tcx - 2) .. ",7," .. (tcz + 1)], "stone_brick", "spiral_tower step y=7 on West (-X)")
	T.eq(st_map[(tcx - 2) .. ",8," .. (tcz - 1)], "stone_brick", "spiral_tower step y=8 on West (-X, -Z)")
	T.eq(st_map[(tcx - 2) .. ",9," .. (tcz - 1)], nil, "spiral_tower y=9 stairwell opening on West")
	for _, sx in ipairs({ -4, 4 }) do
		for _, sz in ipairs({ -4, 4 }) do
			T.eq(st_map[(tcx + sx) .. ",9," .. (tcz + sz)], "pillar", "spiral_tower outer corner column at y=9")
			T.eq(st_map[(tcx + sx) .. ",9," .. (tcz + (sz > 0 and 3 or -3))], "slate_tile",
				"spiral_tower y=9 deck rim ties face-flush into outer corner column")
		end
	end

	-- 2. square_court 8-lamp ring_pts form a genuine 4mm orbit (order 8).
	local sq = by_id.square_court
	local sqb = D.extent(sq.r)
	local sq_cz = math.floor((sqb.z0 + sqb.z1) / 2)
	local sq_wb = WB.build("square_court", sqb, D.REACH[sq.style], D.plaza(sq.r))
	local ring_keys, ring_lamps = {}, 0
	for _, p in ipairs(sq_wb.placements) do
		local adx, adz = math.abs(p.x - sqb.cx), math.abs(p.z - sq_cz)
		if ((adx == 26 and adz == 14) or (adx == 14 and adz == 26)) and p.y >= 1 then
			ring_keys[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = p.n
			if p.n == "lantern" then ring_lamps = ring_lamps + 1 end
		end
	end
	T.eq(ring_lamps, 8, "square_court has 8 ring lanterns at (±26, ±14) and (±14, ±26)")
	local ring_det = S.detect(ring_keys)
	T.eq(S.identify(ring_det).symbol, "4mm", "square_court 8-lamp ring exact 4mm symmetry")
	T.eq(#ring_det.ops, 8, "square_court 8-lamp ring order 8")

	-- 3. Accurate crystallographic specimens in monoclinic_cube (gypsum), orthorhombic_cube (olivine), and kaleidoscope (halite/fluorite).
	local function vitrine_specimens(wid)
		local we = by_id[wid]
		local wb = WB.build(wid, D.extent(we.r), D.REACH[we.style], D.plaza(we.r))
		local specs = {}
		for _, m in ipairs(wb.meta) do
			if m.fields.interact == "specimen" then specs[m.fields.specimen] = (specs[m.fields.specimen] or 0) + 1 end
		end
		return specs
	end
	local mc_sp = vitrine_specimens("monoclinic_cube")
	T.ok((mc_sp.gypsum or 0) >= 6 and not mc_sp.pyrite and not mc_sp.quartz and not mc_sp.calcite,
		"monoclinic_cube vitrines all display gypsum (2/m)")
	local oc_sp = vitrine_specimens("orthorhombic_cube")
	T.ok((oc_sp.olivine or 0) >= 6 and not oc_sp.emerald and not oc_sp.pyrite,
		"orthorhombic_cube vitrines all display olivine (mmm)")
	local kal_sp = vitrine_specimens("kaleidoscope")
	T.ok((kal_sp.halite or 0) >= 1 and (kal_sp.fluorite or 0) >= 1 and not kal_sp.pyrite and not kal_sp.quartz and not kal_sp.emerald,
		"kaleidoscope vitrines display m-3m halite and fluorite")

	-- 4. Clear sightlines on glide_hall (# Staggered Glide Pergolas at z=cz) and weave_tiles (# Interlaced Trellis Garden at x=745, dir="w"),
	-- plus interior ceiling lanterns inside walled pavilions.
	local gh = by_id.glide_hall
	local ghb = D.extent(gh.r)
	local gh_cz = math.floor((ghb.z0 + ghb.z1) / 2)
	local gh_wb = WB.build("glide_hall", ghb, D.REACH[gh.style], D.plaza(gh.r))
	local gh_stele_z
	for _, s in ipairs(gh_wb.signs) do
		if s.text:find("^# Staggered Glide Pergolas\n") then gh_stele_z = s.wall.z end
	end
	T.eq(gh_stele_z, gh_cz, "glide_hall stele centered at cz clear of pergola columns")

	local wt = by_id.weave_tiles
	local wtb = D.extent(wt.r)
	local wt_wb = WB.build("weave_tiles", wtb, D.REACH[wt.style], D.plaza(wt.r))
	local wt_map = {}
	for _, p in ipairs(wt_wb.placements) do wt_map[p.x .. "," .. p.y .. "," .. p.z] = p.n end
	local wt_stele
	for _, s in ipairs(wt_wb.signs) do
		if s.text:find("^# Interlaced Trellis Garden\n") then wt_stele = s end
	end
	T.ok(wt_stele and wt_stele.dir == "w" and wt_stele.wall.x == wtb.x1 + D.REACH[wt.style] + 4,
		"weave_tiles stele placed on region-facing promenade side (x=745) facing west")
	for dx = 1, 4 do
		T.eq(wt_map[(wt_stele.wall.x - dx) .. ",2," .. wt_stele.wall.z], nil,
			"weave_tiles stele has unobstructed 4-block promenade sightline")
	end

	-- Walled pavilion interior lanterns (e.g., monoclinic_cube Gypsum Conservatory has 4 y=h interior lanterns).
	local mc = by_id.monoclinic_cube
	local mcb = D.extent(mc.r)
	local mc_wb = WB.build("monoclinic_cube", mcb, D.REACH[mc.style], D.plaza(mc.r))
	local mc_cz = math.floor((mcb.z0 + mcb.z1) / 2)
	local mc_pcx = mcb.cx - 30
	local interior_lanterns = 0
	for _, p in ipairs(mc_wb.placements) do
		if p.n == "lantern" and p.y == 4 and math.abs(p.x - mc_pcx) <= 4 and math.abs(p.z - mc_cz) <= 4 then
			interior_lanterns = interior_lanterns + 1
		end
	end
	T.ok(interior_lanterns >= 4, "walled pavilion has interior ceiling lanterns (" .. interior_lanterns .. ")")

	-- 5. worlds.lua consumes pre-cached live._world_extras and clears it without calling D.world_extras again.
	local extra_calls = 0
	local cached_ex = D.world_extras(mc.r, mc.style, mc.id)
	local live_mc = { area = content.regions[8], region = mc.r, symbol = "2/m", _world_extras = cached_ex }
	local mock_D = setmetatable({
		world_extras = function(...)
			extra_calls = extra_calls + 1
			return D.world_extras(...)
		end,
	}, { __index = D })
	local wcm = {
		content = content, D = mock_D, L = L, GROUND_Y = 0, GUIDES = require("guides"),
		regions = { live_mc }, on_build = {}, on_clear = {}, load_region = function() end,
		world_box = function() return { min = { 0, 0, 0 }, size = { 10, 10, 10 } } end,
		SG = { on_wall = function() end, place = function() end },
	}
	local wenv = setmetatable({ crystalminer = wcm, core = {
		set_node = function() end,
		get_node = function() return { name = "air", param2 = 0 } end,
		get_meta = function() return { set_string = function() end } end,
		get_objects_inside_radius = function() return {} end,
	} }, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/worlds.lua")), wenv)()
	wcm.on_build[1]()
	T.eq(extra_calls, 0, "worlds.lua reuses live._world_extras without redundant D.world_extras call")
	T.eq(live_mc._world_extras, nil, "worlds.lua clears live._world_extras after consumption to free memory")
end)

T.finish()
