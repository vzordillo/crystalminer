-- Verification suite for procedural Crystal World terrain (mapgen_terrain.lua),
-- 19 new scenery/terrain/town/mine/beamline nodes (scenery_nodes.lua), and 20 new 16x16 PNGs.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local M = require("mapgen_terrain")
local content = require("content")
local S = require("symmetry")
local L = require("lessons")
local D = require("decor")
local T = require("testlib")

print("terrain")

-- Pure-Lua mock VoxelArea matching Luanti's exact (x + y*ystride + z*zstride + 1) layout.
local function make_area(minp, maxp)
	local sx = maxp.x - minp.x + 1
	local sy = maxp.y - minp.y + 1
	local ystride = sx
	local zstride = sx * sy
	return {
		ystride = ystride,
		zstride = zstride,
		index = function(_, x, y, z)
			return (z - minp.z) * zstride + (y - minp.y) * ystride + (x - minp.x) + 1
		end,
	}
end

local CIDS = M.resolve_cids(function(full)
	if full == "air" then return 1 end
	for i, n in ipairs(M.NODE_NAMES) do
		if "crystalminer:" .. n == full then return i end
	end
	error("unexpected node requested by resolve_cids: " .. tostring(full))
end)

local CID_TO_NAME = {}
for name, id in pairs(CIDS) do CID_TO_NAME[id] = name end

local function gen_box(x0, y0, z0, x1, y1, z1)
	local minp = { x = x0, y = y0, z = z0 }
	local maxp = { x = x1, y = y1, z = z1 }
	local area = make_area(minp, maxp)
	local total = (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1)
	local data, p2data = {}, {}
	for i = 1, total do data[i] = CIDS.air; p2data[i] = 0 end
	M.generate_chunk(minp, maxp, data, p2data, area, CIDS)
	return data, p2data, area
end

---------------------------------------------------------------------------- 1. Flat-Zone Clearance Mask

T.run("flat_weight == 0 and surface_height == 0 across Town, Exhibit Rooms, all 23 Worlds (R<=70), Avenues, and Junctions", function()
	-- Expanded Symmetry Town Plateau: X = -170..170, Z = -228..236
	for x = -170, 170, 10 do
		for z = -228, 236, 12 do
			T.eq(M.flat_weight(x, z), 0, "Town flat_weight at " .. x .. "," .. z)
			T.eq(M.surface_height(x, z), 0, "Town surface_height at " .. x .. "," .. z)
		end
	end
	-- Exact corners of Town Plateau
	for _, pt in ipairs({ { -170, -228 }, { 170, -228 }, { -170, 236 }, { 170, 236 }, { 0, 0 } }) do
		T.eq(M.flat_weight(pt[1], pt[2]), 0, "Town corner " .. pt[1] .. "," .. pt[2])
		T.eq(M.surface_height(pt[1], pt[2]), 0, "Town corner h " .. pt[1] .. "," .. pt[2])
	end

	-- 6 Exhibit Room Pads: X = -342..-174 and X = 174..326, Z = -32..38
	for _, box in ipairs({ { -342, -174, -32, 38 }, { 174, 326, -32, 38 } }) do
		for x = box[1], box[2], 14 do
			for z = box[3], box[4], 10 do
				T.eq(M.flat_weight(x, z), 0, "Exhibit pad flat_weight at " .. x .. "," .. z)
				T.eq(M.surface_height(x, z), 0, "Exhibit pad height at " .. x .. "," .. z)
			end
		end
		for _, cx in ipairs({ box[1], box[2] }) do
			for _, cz in ipairs({ box[3], box[4] }) do
				T.eq(M.flat_weight(cx, cz), 0, "Exhibit corner " .. cx .. "," .. cz)
			end
		end
	end

	-- All 23 Symmetry Worlds (exact canonical grid centers, Chebyshev R <= 70)
	T.eq(#M.WORLD_CENTRES, 23, "23 symmetry worlds exported")
	for _, w in ipairs(M.WORLD_CENTRES) do
		for dx = -70, 70, 14 do
			for dz = -70, 70, 14 do
				local x, z = w.cx + dx, w.cz + dz
				T.eq(M.flat_weight(x, z), 0, w.id .. " flat_weight at " .. x .. "," .. z)
				T.eq(M.surface_height(x, z), 0, w.id .. " height at " .. x .. "," .. z)
			end
		end
		-- Exact Chebyshev R = 70 corners
		for _, sx in ipairs({ -70, 70 }) do
			for _, sz in ipairs({ -70, 70 }) do
				T.eq(M.flat_weight(w.cx + sx, w.cz + sz), 0, w.id .. " R=70 corner")
			end
		end
	end

	-- Also verify actual content.lua world centers stay inside flat zone up to R = 68 (decor.lua radius)
	T.eq(#content.regions, 23, "23 content regions")
	for _, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		local b = D.extent(r)
		local cz = math.floor((b.z0 + b.z1) / 2)
		for _, sx in ipairs({ -68, 0, 68 }) do
			for _, sz in ipairs({ -68, 0, 68 }) do
				T.eq(M.flat_weight(b.cx + sx, cz + sz), 0, "content world " .. a.id .. " R=68 flat")
				T.eq(M.surface_height(b.cx + sx, cz + sz), 0, "content world " .. a.id .. " R=68 h=0")
			end
		end
	end

	-- All 36 Inter-World Crystal Avenues (flat half-width 5)
	T.eq(#M.ROAD_LINKS, 36, "36 inter-world avenue links")
	for _, lk in ipairs(M.ROAD_LINKS) do
		if lk.axis == "ew" then
			for x = lk.x0, lk.x1, 4 do
				for dz = -5, 5, 5 do
					T.eq(M.flat_weight(x, lk.z + dz), 0, "EW avenue flat at " .. x .. "," .. (lk.z + dz))
					T.eq(M.surface_height(x, lk.z + dz), 0, "EW avenue h=0 at " .. x .. "," .. (lk.z + dz))
				end
			end
		else
			for z = lk.z0, lk.z1, 4 do
				for dx = -5, 5, 5 do
					T.eq(M.flat_weight(lk.x + dx, z), 0, "NS avenue flat at " .. (lk.x + dx) .. "," .. z)
					T.eq(M.surface_height(lk.x + dx, z), 0, "NS avenue h=0 at " .. (lk.x + dx) .. "," .. z)
				end
			end
		end
	end

	-- All 4 Tier Junction Plazas (radius 14) + spurs
	T.eq(#M.JUNCTIONS, 4, "4 tier junctions exported")
	for _, j in ipairs(M.JUNCTIONS) do
		for dx = -14, 14, 2 do
			for dz = -14, 14, 2 do
				if dx * dx + dz * dz <= 196 then
					T.eq(M.flat_weight(j.cx + dx, j.cz + dz), 0, j.id .. " flat")
					T.eq(M.surface_height(j.cx + dx, j.cz + dz), 0, j.id .. " h=0")
				end
			end
		end
	end

	-- Missing worlds (880, 1040) and (1040, 1040) are genuinely wild (flat_weight == 1)
	T.eq(M.flat_weight(880, 1040), 1, "(880, 1040) absent world is full wild")
	T.eq(M.flat_weight(1040, 1040), 1, "(1040, 1040) absent world is full wild")
end)

T.run("O(1) flat_weight matches brute-force Euclidean distance reference and blends smoothly over 32 blocks", function()
	local function bdist(x, z, x0, x1, z0, z1)
		local dx = (x < x0) and (x0 - x) or ((x > x1) and (x - x1) or 0)
		local dz = (z < z0) and (z0 - z) or ((z > z1) and (z - z1) or 0)
		return math.sqrt(dx * dx + dz * dz)
	end
	local function brute_fw(x, z)
		local d = bdist(x, z, -170, 170, -228, 236)
		d = math.min(d, bdist(x, z, -342, -174, -32, 38))
		d = math.min(d, bdist(x, z, 174, 326, -32, 38))
		for _, w in ipairs(M.WORLD_CENTRES) do
			d = math.min(d, bdist(x, z, w.cx - 70, w.cx + 70, w.cz - 70, w.cz + 70))
		end
		for _, lk in ipairs(M.ROAD_LINKS) do
			if lk.axis == "ew" then
				d = math.min(d, bdist(x, z, lk.x0, lk.x1, lk.z - 5, lk.z + 5))
			else
				d = math.min(d, bdist(x, z, lk.x - 5, lk.x + 5, lk.z0, lk.z1))
			end
		end
		for _, j in ipairs(M.JUNCTIONS) do
			d = math.min(d, math.max(0, math.sqrt((x - j.cx) ^ 2 + (z - j.cz) ^ 2) - 14))
			d = math.min(d, bdist(x, z, j.cx - 5, j.cx + 5, j.cz - 80, j.cz + 80))
			d = math.min(d, bdist(x, z, j.cx - 80, j.cx + 80, j.cz - 5, j.cz + 5))
		end
		if d <= 0 then return 0 end
		if d >= 32 then return 1 end
		local t = d / 32
		return t * t * (3 - 2 * t)
	end

	-- Sweep across Town, Exhibits, and Continent including the (4,5)/(5,5) missing corner & junction seams
	for x = -380, 1180, 37 do
		for z = -280, 1180, 41 do
			local got = M.flat_weight(x, z)
			local exp = brute_fw(x, z)
			T.ok(math.abs(got - exp) < 1e-9,
				string.format("flat_weight mismatch at (%d,%d): got %.6f expected %.6f", x, z, got, exp))
		end
	end
	-- Monotonic cubic smoothstep transition across Town north boundary z = 236..268
	local prev = 0
	for z = 236, 268 do
		local fw = M.flat_weight(0, z)
		T.ok(fw >= prev, "monotonic smoothstep at z=" .. z)
		prev = fw
	end
	T.eq(M.flat_weight(0, 236), 0, "inner edge 0")
	T.ok(math.abs(M.flat_weight(0, 252) - 0.5) < 1e-9, "midpoint smoothstep is 0.5")
	T.eq(M.flat_weight(0, 268), 1, "outer edge 1")
end)

---------------------------------------------------------------------------- 2. Biomes, Peaks, Rivers, Monoliths & Caves

T.run("all 5 crystallographic biomes appear within +-400 of Town/Continent and peaks rise >= 26 on the horizon", function()
	local counts = { highlands = 0, forest = 0, canyon = 0, badlands = 0, geode_caverns = 0 }
	local max_h = -999
	local river_cols = 0

	for x = -400, 400, 6 do
		for z = -400, 400, 6 do
			local fw = M.flat_weight(x, z)
			if fw >= 0.7 then
				local b = M.biome_at(x, z)
				counts[b] = (counts[b] or 0) + 1
				local h = M.surface_height(x, z)
				if h > max_h then max_h = h end
				if h < 0 then river_cols = river_cols + 1 end
			end
		end
	end
	for x = -400, 400, 12 do
		for z = -400, 400, 12 do
			for y = -46, -14, 4 do
				if M.biome_at(x, z, y) == "geode_caverns" then
					counts.geode_caverns = counts.geode_caverns + 1
				end
			end
		end
	end

	for _, b in ipairs(M.BIOMES) do
		T.ok((counts[b] or 0) >= 50, "biome " .. b .. " present within +-400 (count=" .. tostring(counts[b]) .. ")")
	end
	T.ok(max_h >= 26, "horizon mountain peaks rise >= 26 blocks (max_h=" .. max_h .. ")")
	T.ok(river_cols >= 20, "canyon rivers carved below sea level y=0 (river_cols=" .. river_cols .. ")")
end)

T.run("generated chunks produce snow peaks, pine/oak trees, river water at y=0, monoliths, and glowing geode ore/crystals", function()
	local seen = {}
	local function scan_chunk(x0, y0, z0, x1, y1, z1)
		local data = gen_box(x0, y0, z0, x1, y1, z1)
		for i = 1, #data do
			local name = CID_TO_NAME[data[i]]
			seen[name] = (seen[name] or 0) + 1
		end
	end
	-- Sample wild chunks spanning Highlands, Forest, Canyon + Rivers, Badlands (+ 3/4/6-fold Monoliths), and Geode Caverns
	scan_chunk(-340, -48, -140, -261, 55, -61)  -- West Highlands + Geode Caverns
	scan_chunk(260, -48, 220, 339, 47, 299)     -- NE Forest + Geode Caverns
	scan_chunk(-200, -24, 280, -121, 40, 359)   -- NW Canyon + Winding Rivers (water_tile + gravel_mineral + sandstone)
	scan_chunk(-40, -24, 280, 119, 40, 359)     -- North Badlands + 3/4/6-fold Ancient Symmetry Monoliths

	for _, req in ipairs({
		"calcite_snow", "limestone_raw", "basalt", "granite", "sandstone", "gravel_mineral", "moss_stone",
		"water_tile", "pine_bark", "pine_leaves", "bark", "leaves",
		"crystal_block_purple", "crystal_purple", "crystal_block_cyan", "crystal_cyan",
		"mosaic_3", "mosaic_4", "mosaic_6", "lantern",
	}) do
		T.ok((seen[req] or 0) > 0, "wild terrain produces " .. req .. " (count=" .. tostring(seen[req] or 0) .. ")")
	end
	local total_ore = (seen.crystal_ore_cyan or 0) + (seen.crystal_ore_purple or 0)
		+ (seen.crystal_ore_amber or 0) + (seen.crystal_ore_emerald or 0)
	T.ok(total_ore >= 100, "geode caverns lined with glowing crystal_ore_* veins (total=" .. total_ore .. ")")
end)

T.run("Highlands mountain strata vary smoothly via fbm2 without QR-code single-voxel speckle", function()
	local x0, z0, x1, z1 = -360, -210, -281, -131
	local data, _, area = gen_box(x0, 0, z0, x1, 55, z1)
	local top_grid = {}
	local strata_counts = { basalt = 0, granite = 0, limestone_raw = 0, calcite_snow = 0 }
	for x = x0, x1 do
		top_grid[x] = {}
		for z = z0, z1 do
			local h = M.surface_height(x, z)
			if M.biome_at(x, z) == "highlands" and h >= 14 and h <= 54 then
				-- Walk down past any surface crystal spire to the geological surface block at y = h.
				local nm = CID_TO_NAME[data[area:index(x, h, z)]]
				top_grid[x][z] = nm
				if strata_counts[nm] ~= nil then
					strata_counts[nm] = strata_counts[nm] + 1
				end
			end
		end
	end
	T.ok(strata_counts.basalt > 0 and strata_counts.granite > 0 and strata_counts.limestone_raw > 0,
		"Highlands slopes exhibit cohesive basalt -> granite -> limestone_raw elevation strata")
	local mountain_cols, isolated = 0, 0
	for x = x0 + 1, x1 - 1 do
		for z = z0 + 1, z1 - 1 do
			local c = top_grid[x][z]
			if c and strata_counts[c] ~= nil then
				local n1, n2, n3, n4 = top_grid[x + 1][z], top_grid[x - 1][z], top_grid[x][z + 1], top_grid[x][z - 1]
				if n1 and n2 and n3 and n4 then
					mountain_cols = mountain_cols + 1
					if n1 ~= c and n2 ~= c and n3 ~= c and n4 ~= c then
						isolated = isolated + 1
					end
				end
			end
		end
	end
	T.ok(mountain_cols >= 200, "sampled >= 200 interior Highlands mountain columns (" .. mountain_cols .. ")")
	T.ok(isolated <= mountain_cols * 0.03,
		string.format("Highlands strata are smooth (isolated single-voxel islands=%d / %d)", isolated, mountain_cols))
end)

T.run("ZERO wild caves intrude into the Underground Mine safety zone or within 8 blocks of flat ground", function()
	-- Underground Mine / Museum / Campus safety box: X = -110..175, Z = -140..115 (ALL y)
	for x = -110, 175, 5 do
		for z = -140, 115, 5 do
			for y = -48, 0, 2 do
				T.ok(not M.cave_allowed(x, y, z), "cave_allowed false in Mine box at " .. x .. "," .. y .. "," .. z)
				T.ok(not M.is_cave(x, y, z), "is_cave false in Mine box at " .. x .. "," .. y .. "," .. z)
			end
		end
	end

	-- Verify actual generated chunk covering the Underground Mine (X=80..159, Y=-32..15, Z=-120..-41) has ZERO cave air below y=0
	local data, _, area = gen_box(80, -32, -120, 159, 15, -41)
	for z = -120, -41 do
		for x = 80, 159 do
			for y = -32, 0 do
				local id = data[area:index(x, y, z)]
				T.ok(id ~= CIDS.air, "Mine zone solid rock at " .. x .. "," .. y .. "," .. z .. " got " .. tostring(CID_TO_NAME[id]))
			end
		end
	end

	-- Zero caves above y = -8 anywhere (in fact above y = -12), and zero caves beneath any flat zone or road
	for _, pt in ipairs({
		{ 0, 0 }, { -160, -200 }, { 0, 210 }, { -280, 0 }, { 250, 0 },
		{ 400, 400 }, { 560, 400 }, { 480, 400 }, { 480, 480 }, { 800, 800 },
		{ 720, 1040 }, { 1040, 880 },
	}) do
		for y = -48, 0 do
			T.ok(not M.is_cave(pt[1], y, pt[2]), "no cave beneath flat/road at " .. pt[1] .. "," .. y .. "," .. pt[2])
		end
	end
	for x = -400, 400, 20 do
		for z = -400, 400, 20 do
			for y = -11, 0 do
				T.ok(not M.is_cave(x, y, z), "no wild cave above y=-12 at " .. x .. "," .. y .. "," .. z)
			end
		end
	end
end)

---------------------------------------------------------------------------- 3. Roads, Bridges, Junctions & World Isolation

T.run("road continuity across all 36 adjacent world pairs, junctions, and ZERO intrusion into any world R<=66", function()
	-- Verify every adjacent world pair link is continuous, flat, and clear to walk
	for _, lk in ipairs(M.ROAD_LINKS) do
		if lk.axis == "ew" then
			for x = lk.pave0, lk.pave1 do
				T.ok(M.is_road(x, lk.z), "EW road continuous " .. lk.from .. "<->" .. lk.to .. " at x=" .. x)
				T.ok(M.is_road(x, lk.z - 2) and M.is_road(x, lk.z + 2), "EW curbs at x=" .. x)
			end
		else
			for z = lk.pave0, lk.pave1 do
				T.ok(M.is_road(lk.x, z), "NS road continuous " .. lk.from .. "<->" .. lk.to .. " at z=" .. z)
				T.ok(M.is_road(lk.x - 2, z) and M.is_road(lk.x + 2, z), "NS curbs at z=" .. z)
			end
		end
	end

	-- Verify actual generated chunks for key links: mirror_plaza <-> twofold_yard and mirror_plaza <-> twin_mirrors
	local d_ew, _, a_ew = gen_box(464, -4, 394, 496, 8, 406)
	for x = 468, 492 do
		T.eq(CID_TO_NAME[d_ew[a_ew:index(x, 0, 400)]], "plaza", "mirror_plaza<->twofold_yard centerline at x=" .. x)
		for dz = -2, 2 do
			for y = 1, 4 do
				T.eq(CID_TO_NAME[d_ew[a_ew:index(x, y, 400 + dz)]], "air",
					"EW walkway clear at " .. x .. "," .. y .. "," .. (400 + dz))
			end
		end
	end
	local d_ns, _, a_ns = gen_box(394, -4, 464, 406, 8, 496)
	for z = 468, 492 do
		T.eq(CID_TO_NAME[d_ns[a_ns:index(400, 0, z)]], "plaza", "mirror_plaza<->twin_mirrors centerline at z=" .. z)
		for dx = -2, 2 do
			for y = 1, 4 do
				T.eq(CID_TO_NAME[d_ns[a_ns:index(400 + dx, y, z)]], "air",
					"NS walkway clear at " .. (400 + dx) .. "," .. y .. "," .. z)
			end
		end
	end

	-- Verify all 4 Tier Junction Plazas: mosaic center, open air at (cx,1..2,cz) for Cartographer Vera, waystone, lanterns
	for _, j in ipairs(M.JUNCTIONS) do
		local dj, p2j, aj = gen_box(j.cx - 14, -2, j.cz - 14, j.cx + 14, 8, j.cz + 14)
		T.eq(CID_TO_NAME[dj[aj:index(j.cx, 0, j.cz)]], j.mosaic, j.id .. " center mosaic")
		T.eq(CID_TO_NAME[dj[aj:index(j.cx, 1, j.cz)]], "air", j.id .. " center y=1 open air")
		T.eq(CID_TO_NAME[dj[aj:index(j.cx, 2, j.cz)]], "air", j.id .. " center y=2 open air")
		local ws = j.waystone
		T.eq(CID_TO_NAME[dj[aj:index(ws.x, ws.y, ws.z)]], "waystone", j.id .. " waystone placed")
		T.eq(p2j[aj:index(ws.x, ws.y, ws.z)], ws.param2, j.id .. " waystone param2")
		for _, c in ipairs({ { -7, -7 }, { 7, -7 }, { -7, 7 }, { 7, 7 } }) do
			T.eq(CID_TO_NAME[dj[aj:index(j.cx + c[1], 4, j.cz + c[2])]], "lantern", j.id .. " corner lantern")
		end
	end

	-- Verify at least one river-crossing stone arch bridge exists and keeps walkway clear
	T.ok(#M.BRIDGES >= 1, "at least one avenue river bridge generated (" .. #M.BRIDGES .. ")")
	local br = M.BRIDGES[1]
	local db, _, ab = gen_box(br.cx - 5, -4, br.cz - 5, br.cx + 5, 8, br.cz + 5)
	T.eq(CID_TO_NAME[db[ab:index(br.cx, -1, br.cz)]], "water_tile", "bridge has water culvert beneath deck")
	T.eq(CID_TO_NAME[db[ab:index(br.cx, 5, br.cz)]], "stone_brick", "bridge has overhead stone arch lintel at y=5")
	for y = 1, 4 do
		T.eq(CID_TO_NAME[db[ab:index(br.cx, y, br.cz)]], "air", "bridge walkway clear at y=" .. y)
	end

	-- ZERO road/tree/crystal/hill intrusion into ANY world's R <= 66 area (check both canonical & content centers)
	for _, w in ipairs(M.WORLD_CENTRES) do
		for dx = -66, 66, 6 do
			for dz = -66, 66, 6 do
				T.ok(not M.is_road(w.cx + dx, w.cz + dz), "no road in " .. w.id .. " R<=66")
			end
		end
	end
	-- Full voxel scan across mirror_plaza (400,400) and glide_tiles (399,1039) R <= 66: strictly flat ground y=0, air y=1..20
	for _, wc in ipairs({ { "mirror_plaza", 400, 400 }, { "glide_tiles", 399, 1039 }, { "weave_tiles", 719, 1039 } }) do
		local dw, _, aw = gen_box(wc[2] - 66, 0, wc[3] - 66, wc[2] + 66, 16, wc[3] + 66)
		for z = wc[3] - 66, wc[3] + 66, 3 do
			for x = wc[2] - 66, wc[2] + 66, 3 do
				T.eq(CID_TO_NAME[dw[aw:index(x, 0, z)]], "ground", wc[1] .. " flat ground at " .. x .. "," .. z)
				for y = 1, 16 do
					T.eq(CID_TO_NAME[dw[aw:index(x, y, z)]], "air", wc[1] .. " clear air at " .. x .. "," .. y .. "," .. z)
				end
			end
		end
	end
end)

T.run("chunk generation is 100% deterministic and seamless across horizontal and vertical chunk boundaries", function()
	-- Full 48x48x48 volume spanning wild forest/highlands + geode caverns (including y=-32 Luanti split!)
	local full, full_p2, fa = gen_box(240, -40, 240, 287, 23, 287)
	-- Split across X = 263|264 and Y = -33|-32 (exact Luanti chunk seam!)
	local slices = {
		{ 240, -40, 240, 263, -33, 287 },
		{ 264, -40, 240, 287, -33, 287 },
		{ 240, -32, 240, 263, 23,  287 },
		{ 264, -32, 240, 287, 23,  287 },
	}
	for _, s in ipairs(slices) do
		local sub, sub_p2, sa = gen_box(s[1], s[2], s[3], s[4], s[5], s[6])
		for z = s[3], s[6] do
			for y = s[2], s[5] do
				for x = s[1], s[4] do
					local fi = fa:index(x, y, z)
					local si = sa:index(x, y, z)
					T.eq(sub[si], full[fi], "chunk boundary voxel mismatch at " .. x .. "," .. y .. "," .. z)
					T.eq(sub_p2[si], full_p2[fi], "chunk boundary param2 mismatch at " .. x .. "," .. y .. "," .. z)
				end
			end
		end
	end
end)

---------------------------------------------------------------------------- 4. Performance Benchmark

T.run("80x80x80 chunk generation averages < 50 ms (target < 15 ms) in LuaJIT", function()
	local jit_on = jit and jit.status and jit.status()
	local max_chunk_ms = jit_on and 50 or 2500
	local max_avg_ms = jit_on and 50 or 1500
	local cases = {
		{ "wild+caves",       { x = 220, y = -32, z = 220 },  { x = 299, y = 47, z = 299 } },
		{ "highlands+caves",  { x = -340, y = -32, z = -140 }, { x = -261, y = 47, z = -61 } },
		{ "town_flat",        { x = -40, y = -32, z = -40 },  { x = 39, y = 47, z = 39 } },
		{ "continent_roads",  { x = 440, y = -32, z = 440 },  { x = 519, y = 47, z = 519 } },
	}
	local data, p2data = {}, {}
	for i = 1, 80 * 80 * 80 do data[i] = CIDS.air; p2data[i] = 0 end

	local total_ms = 0
	for _, tc in ipairs(cases) do
		local area = make_area(tc[2], tc[3])
		for _ = 1, 2 do M.generate_chunk(tc[2], tc[3], data, p2data, area, CIDS) end
		local t0 = os.clock()
		local runs = 10
		for _ = 1, runs do M.generate_chunk(tc[2], tc[3], data, p2data, area, CIDS) end
		local ms = (os.clock() - t0) * 1000 / runs
		total_ms = total_ms + ms
		print(string.format("        bench %-16s = %.2f ms/chunk (jit=%s)", tc[1], ms, tostring(not not jit_on)))
		T.ok(ms < max_chunk_ms,
			tc[1] .. " exceeded " .. max_chunk_ms .. " ms budget: " .. string.format("%.2f ms", ms))
	end
	local avg_ms = total_ms / #cases
	print(string.format("        bench average (80^3)   = %.2f ms/chunk (budget < %d ms)", avg_ms, max_avg_ms))
	T.ok(avg_ms < max_avg_ms,
		"average 80x80x80 chunk exceeded " .. max_avg_ms .. " ms: " .. string.format("%.2f ms", avg_ms))
end)

---------------------------------------------------------------------------- 5. Scenery Nodes, Textures & GSET=0

T.run("all 19 new nodes register cleanly in scenery_nodes.lua with web-compatible drawtypes and landmark hooks", function()
	local nodes, meta_map, calls = {}, {}, {}
	local function mkey(p) return p.x .. "," .. p.y .. "," .. p.z end
	local cm = {
		node_sounds = function(kind)
			T.ok(kind == "hard" or kind == "soft" or kind == "wood" or kind == "glass", "valid sound " .. tostring(kind))
			return { kind = kind }
		end,
		interact_landmark = function(pos, node) calls[#calls + 1] = { mkey(pos), node.name } end,
	}
	for _, base in ipairs({ "crystal_cyan", "crystal_block_cyan", "crystal_purple", "crystal_block_purple",
		"crystal_pink", "crystal_block_pink", "red" }) do
		nodes["crystalminer:" .. base] = { description = base }
	end
	local placed = 0
	local env = setmetatable({
		crystalminer = cm,
		core = {
			registered_nodes = nodes,
			register_node = function(name, def) nodes[name] = def end,
			override_item = function(name, patch)
				for k, v in pairs(patch) do nodes[name][k] = v end
			end,
			get_meta = function(pos)
				local kv = meta_map[mkey(pos)] or {}
				return { get_string = function(_, k) return kv[k] or "" end }
			end,
			item_place_node = function(stack) placed = placed + 1; return stack end,
		},
	}, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/scenery_nodes.lua")), env)()

	local EXPECTED = {
		basalt = { drawtype = "normal", sound = "hard" },
		limestone_raw = { drawtype = "normal", sound = "hard" },
		granite = { drawtype = "normal", sound = "hard" },
		sandstone = { drawtype = "normal", sound = "hard" },
		gravel_mineral = { drawtype = "normal", sound = "soft" },
		calcite_snow = { drawtype = "normal", sound = "soft" },
		moss_stone = { drawtype = "normal", sound = "hard" },
		pine_bark = { drawtype = "normal", sound = "wood" },
		pine_leaves = { drawtype = "allfaces_optional", sound = "soft", paramtype = "light" },
		crystal_ore_cyan = { drawtype = "normal", sound = "hard", light = 5, landmark = true },
		crystal_ore_purple = { drawtype = "normal", sound = "hard", light = 5, landmark = true },
		crystal_ore_amber = { drawtype = "normal", sound = "hard", light = 5, landmark = true },
		crystal_ore_emerald = { drawtype = "normal", sound = "hard", light = 5, landmark = true },
		awning_red = { drawtype = "normal", sound = "soft" },
		awning_teal = { drawtype = "normal", sound = "soft" },
		clock_face = { drawtype = "normal", sound = "hard", light = 8, paramtype2 = "facedir" },
		mine_rail = { drawtype = "nodebox", sound = "hard", paramtype2 = "facedir" },
		beamline_magnet = { drawtype = "normal", sound = "hard", light = 6, paramtype2 = "facedir", landmark = true },
		waystone = { drawtype = "nodebox", sound = "hard", light = 9, paramtype2 = "facedir", landmark = true },
	}

	local player = { is_player = function() return true end, get_player_name = function() return "tester" end }
	local stack = { is_empty = function() return false end, get_name = function() return "crystalminer:red" end }
	local pos = { x = 10, y = 1, z = 20 }
	local pt = { type = "node", under = pos, above = { x = 10, y = 2, z = 20 } }

	local count = 0
	for short, spec in pairs(EXPECTED) do
		count = count + 1
		local full = "crystalminer:" .. short
		local def = nodes[full]
		T.ok(def ~= nil, full .. " registered")
		T.eq(def.drawtype, spec.drawtype, full .. " drawtype")
		T.eq(def.sounds.kind, spec.sound, full .. " sounds")
		T.eq(def.is_ground_content, false, full .. " is_ground_content=false")
		T.eq(def.groups.not_in_creative_inventory, 1, full .. " not_in_creative_inventory=1")
		if spec.light then T.eq(def.light_source, spec.light, full .. " light_source") end
		if spec.paramtype then T.eq(def.paramtype, spec.paramtype, full .. " paramtype") end
		if spec.paramtype2 then T.eq(def.paramtype2, spec.paramtype2, full .. " paramtype2") end
		if spec.drawtype == "nodebox" then
			T.eq(def.node_box.type, "fixed", full .. " fixed nodebox")
		end
		if spec.landmark then
			T.ok(type(def.on_rightclick) == "function" and type(def.on_punch) == "function", full .. " landmark hooks")
			-- Without interact metadata: does NOT fire interact_landmark, falls through to item placement
			meta_map[mkey(pos)] = nil
			local c0, p0 = #calls, placed
			def.on_rightclick(pos, { name = full }, player, stack, pt)
			T.eq(#calls, c0, full .. " unlabelled rightclick does not trigger landmark")
			T.eq(placed, p0 + 1, full .. " unlabelled rightclick falls through to placement")
			-- With interact metadata: triggers cm.interact_landmark on rightclick & punch
			meta_map[mkey(pos)] = { interact = "geode_lab" }
			def.on_rightclick(pos, { name = full }, player, stack, pt)
			def.on_punch(pos, { name = full }, player)
			T.eq(#calls, c0 + 2, full .. " labelled rightclick + punch fire interact_landmark")
		end
	end
	T.eq(count, 19, "exactly 19 new nodes verified")

	-- Verify exact bump-free mine_rail box height
	local rb = nodes["crystalminer:mine_rail"].node_box.fixed
	T.eq(rb[2], -0.5, "mine_rail bottom -0.5")
	T.eq(rb[5], -0.4375, "mine_rail top -0.4375")
	T.ok(nodes["crystalminer:mine_rail"].walkable ~= false, "mine_rail walkable")
end)

T.run("all 20 new texture PNGs exist as valid 16x16 PNGs and GSET == 0 on mapgen_terrain.lua & scenery_nodes.lua", function()
	local TEXTURES = {
		"basalt", "limestone_raw", "granite", "sandstone", "gravel_mineral", "calcite_snow", "moss_stone",
		"pine_bark", "pine_leaves",
		"crystal_ore_cyan", "crystal_ore_purple", "crystal_ore_amber", "crystal_ore_emerald",
		"awning_red", "awning_teal",
		"clock_face", "mine_rail", "beamline_magnet", "waystone_top", "waystone_side",
	}
	T.eq(#TEXTURES, 20, "20 new texture PNGs checked")
	local function u32be(s, off)
		local b1, b2, b3, b4 = s:byte(off, off + 3)
		return ((b1 * 256 + b2) * 256 + b3) * 256 + b4
	end
	for _, name in ipairs(TEXTURES) do
		local path = "mods/crystalminer/textures/crystalminer_" .. name .. ".png"
		local f = assert(io.open(path, "rb"), "missing texture " .. path)
		local raw = f:read("*a")
		f:close()
		T.ok(#raw >= 33, path .. " non-empty")
		T.eq(raw:sub(1, 8), "\137PNG\r\n\26\n", path .. " PNG signature")
		T.eq(raw:sub(13, 16), "IHDR", path .. " IHDR chunk")
		T.eq(u32be(raw, 17), 16, path .. " width == 16")
		T.eq(u32be(raw, 21), 16, path .. " height == 16")
	end

	-- Verify GSET == 0 on mapgen_terrain.lua and scenery_nodes.lua via in-process jit.bc.dump
	local function count_gsets(path)
		local ok, bc = pcall(require, "jit.bc")
		if ok and bc and bc.dump then
			local n = 0
			bc.dump(assert(loadfile(path)), {
				write = function(_, s) for _ in s:gmatch("%sGSET%s") do n = n + 1 end end,
				flush = function() end,
			}, true)
			return n
		end
		local p = assert(io.popen("luajit -bl " .. path, "r"))
		local out = p:read("*a") or ""
		p:close()
		local n = 0
		for _ in out:gmatch("%sGSET%s") do n = n + 1 end
		return n
	end
	for _, file in ipairs({ "mods/crystalminer/mapgen_terrain.lua", "mods/crystalminer/scenery_nodes.lua" }) do
		T.eq(count_gsets(file), 0, file .. " has GSET == 0")
	end

	-- Also verify upgraded st_bg (128x128), chalkboard (32x32), and 5 legacy shaded NPC PNG dimensions.
	for _, spec in ipairs({
		{ "crystalminer_st_bg.png", 128, 128 },
		{ "crystalminer_chalkboard.png", 32, 32 },
		{ "crystalminer_npc_visitor_face.png", 32, 64 },
		{ "crystalminer_npc_visitor_side.png", 32, 64 },
		{ "crystalminer_npc_desk_face.png", 32, 64 },
		{ "crystalminer_npc_desk_side.png", 32, 64 },
		{ "crystalminer_npc_desk_top.png", 32, 32 },
	}) do
		local path = "mods/crystalminer/textures/" .. spec[1]
		local f = assert(io.open(path, "rb"), "missing " .. path)
		local raw = f:read("*a")
		f:close()
		T.eq(raw:sub(1, 8), "\137PNG\r\n\26\n", path .. " PNG signature")
		T.eq(u32be(raw, 17), spec[2], path .. " width == " .. spec[2])
		T.eq(u32be(raw, 21), spec[3], path .. " height == " .. spec[3])
	end
end)

T.finish()
