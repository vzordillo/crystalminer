-- Procedural Crystal World terrain, 5 crystallographic biomes, subterranean geode caverns,
-- and 23-World Symmetry Continent road/bridge/junction network.
-- Pure Lua: zero core calls, zero global writes (GSET = 0), deterministic across chunk edges.

local M = {}

local floor, abs, sqrt = math.floor, math.abs, math.sqrt
local min, max = math.min, math.max

---------------------------------------------------------------------------- world & continent layout

local GRID_COORDS = { 400, 560, 720, 880, 1040 }
local WORLD_FLAT_R = 70
local WORLD_ROAD_CLEAR_R = 67 -- road starts at +/-68 so it joins decor.lua (R=68) cleanly & clears R<=66
local BLEND_DIST = 32
local INV_BLEND = 1 / BLEND_DIST

local WORLD_IDS = {
	[1] = { "mirror_plaza", "twofold_yard", "fourfold_tower", "inversion_core", "translation_hall" },
	[2] = { "twin_mirrors", "monoclinic_cube", "square_court", "orthorhombic_cube", "diagonal_cube" },
	[3] = { "rotoinversion_room", "bar_three_room", "kaleidoscope", "impossible_room", "screw_hall" },
	[4] = { "glide_hall", "spiral_tower", "mystery_lab", "free_lab", "mirror_tiles" },
	[5] = { "glide_tiles", "pinwheel_tiles", "weave_tiles" },
}

local WORLD_TIERS = {
	[1] = { 1, 1, 1, 1, 1 },
	[2] = { 2, 2, 2, 2, 3 },
	[3] = { 3, 3, 3, 3, 4 },
	[4] = { 4, 4, 4, 4, 4 },
	[5] = { 4, 4, 4 },
}

local WORLD_CENTRES = {}
local WORLD_GRID = {}
for gz = 1, 5 do
	WORLD_GRID[gz] = {}
	for gx = 1, 5 do
		local id = WORLD_IDS[gz][gx]
		if id then
			local entry = {
				id = id,
				cx = GRID_COORDS[gx],
				cz = GRID_COORDS[gz],
				gx = gx,
				gz = gz,
				tier = WORLD_TIERS[gz][gx],
			}
			WORLD_CENTRES[#WORLD_CENTRES + 1] = entry
			WORLD_GRID[gz][gx] = entry
		end
	end
end
M.WORLD_CENTRES = WORLD_CENTRES

-- All 36 horizontally and vertically adjacent inter-world Crystal Avenue links.
local ROAD_LINKS = {}
for gz = 1, 5 do
	for gx = 1, 5 do
		local a = WORLD_GRID[gz][gx]
		if a then
			local east = WORLD_GRID[gz][gx + 1]
			if east then
				ROAD_LINKS[#ROAD_LINKS + 1] = {
					axis = "ew", from = a.id, to = east.id,
					x0 = a.cx, x1 = east.cx, z = a.cz,
					pave0 = a.cx + WORLD_ROAD_CLEAR_R + 1,
					pave1 = east.cx - WORLD_ROAD_CLEAR_R - 1,
				}
			end
			local north = WORLD_GRID[gz + 1] and WORLD_GRID[gz + 1][gx]
			if north then
				ROAD_LINKS[#ROAD_LINKS + 1] = {
					axis = "ns", from = a.id, to = north.id,
					z0 = a.cz, z1 = north.cz, x = a.cx,
					pave0 = a.cz + WORLD_ROAD_CLEAR_R + 1,
					pave1 = north.cz - WORLD_ROAD_CLEAR_R - 1,
				}
			end
		end
	end
end
M.ROAD_LINKS = ROAD_LINKS

-- 4 Tier Junction Plazas at diagonal centers of the 4-world quads.
-- Waystone sits at (cx, 1, cz + 3) so (cx, 1, cz) remains open walkable air (e.g. Cartographer Vera at 480,1,480).
local JUNCTIONS = {
	{
		id = "junction_sw",
		name = "Southwest Continent Junction (Tiers 1-2)",
		cx = 480, cz = 480, flat_radius = 14, plaza_radius = 12,
		waystone = { x = 480, y = 1, z = 483, param2 = 2 },
		mosaic = "mosaic_2",
		interact = "continent_atlas",
	},
	{
		id = "junction_se",
		name = "Southeast Continent Junction (Tiers 1-2)",
		cx = 800, cz = 480, flat_radius = 14, plaza_radius = 12,
		waystone = { x = 800, y = 1, z = 483, param2 = 2 },
		mosaic = "mosaic_4",
		interact = "continent_atlas",
	},
	{
		id = "junction_nw",
		name = "Northwest Continent Junction (Tiers 3-4)",
		cx = 480, cz = 800, flat_radius = 14, plaza_radius = 12,
		waystone = { x = 480, y = 1, z = 803, param2 = 2 },
		mosaic = "mosaic_3",
		interact = "continent_atlas",
	},
	{
		id = "junction_ne",
		name = "Northeast Continent Junction (Tiers 3-4)",
		cx = 800, cz = 800, flat_radius = 14, plaza_radius = 12,
		waystone = { x = 800, y = 1, z = 803, param2 = 2 },
		mosaic = "mosaic_6",
		interact = "continent_atlas",
	},
}
M.JUNCTIONS = JUNCTIONS

M.BIOMES = { "highlands", "forest", "canyon", "badlands", "geode_caverns" }

M.NODE_NAMES = {
	"air", "ground", "dirt",
	"basalt", "limestone_raw", "granite", "sandstone", "gravel_mineral", "calcite_snow", "moss_stone",
	"water_tile", "bark", "leaves", "pine_bark", "pine_leaves",
	"flower_pink", "flower_blue", "flower_white",
	"crystal_cyan", "crystal_purple", "crystal_pink", "crystal_amber", "crystal_emerald",
	"crystal_block_cyan", "crystal_block_purple", "crystal_block_pink", "crystal_block_amber", "crystal_block_emerald",
	"crystal_ore_cyan", "crystal_ore_purple", "crystal_ore_amber", "crystal_ore_emerald",
	"path", "plaza", "slate", "slate_tile", "stone_brick", "pillar", "lamp", "lantern", "waystone",
	"mosaic_2", "mosaic_3", "mosaic_4", "mosaic_6",
}

--- Helper for live init.lua (or tests) to build the cids table from core.get_content_id.
function M.resolve_cids(get_id)
	local cids = { air = get_id("air") }
	for i = 1, #M.NODE_NAMES do
		local n = M.NODE_NAMES[i]
		if n ~= "air" then
			cids[n] = get_id("crystalminer:" .. n)
		end
	end
	return cids
end

---------------------------------------------------------------------------- deterministic permutation noise

-- Strictly 1-indexed arrays (1..512 and 1..256) so LuaJIT keeps 100% of lookups in the array part.
local PERM = {}
local VAL = {}
do
	local p = {}
	for i = 1, 256 do p[i] = i - 1 end
	local s = 13374219
	for i = 256, 2, -1 do
		s = (s * 1103515245 + 12345) % 2147483648
		local j = (s % i) + 1
		p[i], p[j] = p[j], p[i]
	end
	for i = 1, 256 do
		PERM[i] = p[i]
		PERM[i + 256] = p[i]
		VAL[i] = (i - 1) * (1 / 255)
	end
end

local function hash2(ix, iz, seed)
	return PERM[PERM[((ix + seed) % 256) + 1] + (iz % 256) + 1]
end

local function hash3(ix, iy, iz, seed)
	return PERM[PERM[PERM[((ix + seed) % 256) + 1] + (iy % 256) + 1] + (iz % 256) + 1]
end

local function noise2(x, z, seed)
	local ix = floor(x)
	local iz = floor(z)
	local fx = x - ix
	local fz = z - iz
	local ux = fx * fx * (3 - 2 * fx)
	local uz = fz * fz * (3 - 2 * fz)
	local xi = ((ix + seed) % 256) + 1
	local zi = (iz % 256) + 1
	local p0 = PERM[xi]
	local p1 = PERM[xi + 1]
	local v00 = VAL[PERM[p0 + zi] + 1]
	local v10 = VAL[PERM[p1 + zi] + 1]
	local v01 = VAL[PERM[p0 + zi + 1] + 1]
	local v11 = VAL[PERM[p1 + zi + 1] + 1]
	local a = v00 + (v10 - v00) * ux
	local b = v01 + (v11 - v01) * ux
	return a + (b - a) * uz
end

local function fbm2(x, z, seed)
	return noise2(x, z, seed) * 0.6667 + noise2(x * 2.03 + 17.1, z * 2.03 - 11.7, seed + 37) * 0.3333
end

local function fbm2_3(x, z, seed)
	return noise2(x, z, seed) * 0.5714
		+ noise2(x * 2.05 + 13.7, z * 2.05 - 9.3, seed + 41) * 0.2857
		+ noise2(x * 4.11 - 23.1, z * 4.11 + 19.9, seed + 83) * 0.1429
end

local function ridge2(x, z, seed)
	local n1 = 1 - abs(2 * noise2(x, z, seed) - 1)
	local n2 = 1 - abs(2 * noise2(x * 2.07 + 7.3, z * 2.07 - 15.1, seed + 53) - 1)
	local n3 = 1 - abs(2 * noise2(x * 4.13 - 11.9, z * 4.13 + 5.7, seed + 97) - 1)
	return n1 * n1 * 0.60 + n2 * n2 * 0.28 + n3 * n3 * 0.12
end

local function smoothstep(t)
	if t <= 0 then return 0 end
	if t >= 1 then return 1 end
	return t * t * (3 - 2 * t)
end

---------------------------------------------------------------------------- flat-zone clearance mask (O(1))

local function box_dist(x, z, x0, x1, z0, z1)
	local dx = 0
	if x < x0 then dx = x0 - x elseif x > x1 then dx = x - x1 end
	local dz = 0
	if z < z0 then dz = z0 - z elseif z > z1 then dz = z - z1 end
	if dx == 0 then return dz end
	if dz == 0 then return dx end
	return sqrt(dx * dx + dz * dz)
end

--- Minimum Euclidean distance from (x, z) to any flat-graded build zone, world, avenue, or junction.
local function flat_distance(x, z)
	-- 1. Expanded Symmetry Town Plateau: X = -170..170, Z = -228..236
	local d = box_dist(x, z, -170, 170, -228, 236)
	if d == 0 then return 0 end

	-- 2. Six Exhibit Room Pads (+ LEGACY_BOXES): west and east flanks
	if z >= -70 and z <= 76 then
		if x < 0 then
			local dw = box_dist(x, z, -342, -174, -32, 38)
			if dw < d then d = dw end
		else
			local de = box_dist(x, z, 174, 326, -32, 38)
			if de < d then d = de end
		end
		if d == 0 then return 0 end
	end

	-- 3. Symmetry Continent: 23 worlds (R=70), 36 inter-world avenues (hw=5), 4 junctions (R=14) + 16 spurs (hw=5)
	if x >= 290 and x <= 1150 and z >= 290 and z <= 1150 then
		-- Nearest snapped grid cell in 1..5 x 1..5
		local gx = floor((x - 320) * (1 / 160)) + 1
		if gx < 1 then gx = 1 elseif gx > 5 then gx = 5 end
		local gz = floor((z - 320) * (1 / 160)) + 1
		if gz < 1 then gz = 1 elseif gz > 5 then gz = 5 end

		-- World flat pad(s): R = 70 Chebyshev box
		if gz == 5 and gx >= 4 then
			-- Missing (4,5) and (5,5) corners: check adjacent valid worlds (3,5), (4,4), (5,4)
			local d1 = box_dist(x, z, 720 - WORLD_FLAT_R, 720 + WORLD_FLAT_R, 1040 - WORLD_FLAT_R, 1040 + WORLD_FLAT_R)
			if d1 < d then d = d1 end
			local d2 = box_dist(x, z, 880 - WORLD_FLAT_R, 880 + WORLD_FLAT_R, 880 - WORLD_FLAT_R, 880 + WORLD_FLAT_R)
			if d2 < d then d = d2 end
			local d3 = box_dist(x, z, 1040 - WORLD_FLAT_R, 1040 + WORLD_FLAT_R, 880 - WORLD_FLAT_R, 880 + WORLD_FLAT_R)
			if d3 < d then d = d3 end
		else
			local cx = 400 + (gx - 1) * 160
			local cz = 400 + (gz - 1) * 160
			local dw = box_dist(x, z, cx - WORLD_FLAT_R, cx + WORLD_FLAT_R, cz - WORLD_FLAT_R, cz + WORLD_FLAT_R)
			if dw < d then d = dw end
		end
		if d == 0 then return 0 end

		-- Inter-world Crystal Avenues (flat half-width 5)
		-- N-S avenue along nearest grid column
		local cx = 400 + (gx - 1) * 160
		local ns_zmax = (gx <= 3) and 1040 or 880
		local dns = box_dist(x, z, cx - 5, cx + 5, 400, ns_zmax)
		if dns < d then d = dns end
		if gx == 4 and z > 880 then
			local dns3 = box_dist(x, z, 720 - 5, 720 + 5, 400, 1040)
			if dns3 < d then d = dns3 end
		end

		-- E-W avenue along nearest grid row
		local cz = 400 + (gz - 1) * 160
		local ew_xmax = (gz <= 4) and 1040 or 720
		local dew = box_dist(x, z, 400, ew_xmax, cz - 5, cz + 5)
		if dew < d then d = dew end
		if gz == 5 and x > 720 then
			local dew4 = box_dist(x, z, 400, 1040, 880 - 5, 880 + 5)
			if dew4 < d then d = dew4 end
		end
		if d == 0 then return 0 end

		-- 4 Tier Junction Plazas (radius 14) + 16 Spur Avenues (half-width 5)
		if x >= 360 and x <= 920 and z >= 360 and z <= 920 then
			local jx = (x < 640) and 480 or 800
			local jz = (z < 640) and 480 or 800
			local dxj, dzj = x - jx, z - jz
			local dp = sqrt(dxj * dxj + dzj * dzj) - 14
			if dp <= 0 then return 0 end
			if dp < d then d = dp end
			local dsn = box_dist(x, z, jx - 5, jx + 5, jz - 80, jz + 80)
			if dsn < d then d = dsn end
			local dse = box_dist(x, z, jx - 80, jx + 80, jz - 5, jz + 5)
			if dse < d then d = dse end
		end
	end

	return d
end

--- Clearance weight in [0, 1]: 0 = strictly flat y=0 build zone, cubic smoothstep over 32 blocks to 1 = wild.
function M.flat_weight(x, z)
	local d = flat_distance(x, z)
	if d <= 0 then return 0 end
	if d >= BLEND_DIST then return 1 end
	local t = d * INV_BLEND
	return t * t * (3 - 2 * t)
end

---------------------------------------------------------------------------- road & junction geometry

local function in_any_world_clear(x, z)
	if x < 330 or x > 1110 or z < 330 or z > 1110 then return false end
	local gx = floor((x - 320) * (1 / 160)) + 1
	local gz = floor((z - 320) * (1 / 160)) + 1
	if gx < 1 or gx > 5 or gz < 1 or gz > 5 then return false end
	if gz == 5 and gx >= 4 then return false end
	local cx = 400 + (gx - 1) * 160
	local cz = 400 + (gz - 1) * 160
	return abs(x - cx) <= WORLD_ROAD_CLEAR_R and abs(z - cz) <= WORLD_ROAD_CLEAR_R
end

--- Returns (road_kind, node_name, junction_or_nil) if (x, z) is on a continent road or junction plaza.
-- road_kind: "plaza" | "avenue" | nil
local function road_surface_at(x, z)
	if x < 395 or x > 1045 or z < 395 or z > 1045 then return nil end
	if in_any_world_clear(x, z) then return nil end

	-- Check 4 Tier Junction Plazas first (circular radius 12)
	if x >= 466 and x <= 814 and z >= 466 and z <= 814 then
		local ji
		if x < 640 then
			ji = (z < 640) and 1 or 3
		else
			ji = (z < 640) and 2 or 4
		end
		local j = JUNCTIONS[ji]
		local dx, dz = x - j.cx, z - j.cz
		local r2 = dx * dx + dz * dz
		if r2 <= 144 then
			local adx, adz = abs(dx), abs(dz)
			if adx <= 1 and adz <= 1 then
				return "plaza", j.mosaic, j
			elseif adx <= 2 and adz <= 2 then
				return "plaza", (adx == 0 or adz == 0) and "plaza" or "slate_tile", j
			elseif r2 > 121 then
				if adx <= 1 or adz <= 1 then return "plaza", "plaza", j end
				return "plaza", "slate_tile", j
			elseif adx <= 1 or adz <= 1 then
				return "plaza", "plaza", j
			else
				return "plaza", ((x + z) % 2 == 0) and "plaza" or "path", j
			end
		end
	end

	local best = 99
	-- Inter-world N-S avenues (grid columns x = 400, 560, 720, 880, 1040)
	local gx = floor((x - 320) * (1 / 160)) + 1
	if gx >= 1 and gx <= 5 then
		local cx = 400 + (gx - 1) * 160
		local adx = abs(x - cx)
		if adx <= 2 then
			local zmax = (gx <= 3) and 1040 or 880
			if z >= 400 and z <= zmax and adx < best then best = adx end
		end
	end

	-- Inter-world E-W avenues (grid rows z = 400, 560, 720, 880, 1040)
	local gz = floor((z - 320) * (1 / 160)) + 1
	if gz >= 1 and gz <= 5 then
		local cz = 400 + (gz - 1) * 160
		local adz = abs(z - cz)
		if adz <= 2 then
			local xmax = (gz <= 4) and 1040 or 720
			if x >= 400 and x <= xmax and adz < best then best = adz end
		end
	end

	-- Junction Spur Avenues (x = 480 or 800, z = 480 or 800)
	if x >= 398 and x <= 882 and z >= 398 and z <= 882 then
		local jx = (x < 640) and 480 or 800
		local jz = (z < 640) and 480 or 800
		local adx = abs(x - jx)
		if adx <= 2 and z >= jz - 80 and z <= jz + 80 and adx < best then best = adx end
		local adz = abs(z - jz)
		if adz <= 2 and x >= jx - 80 and x <= jx + 80 and adz < best then best = adz end
	end

	if best <= 2 then
		if best == 0 then return "avenue", "plaza" end
		if best == 1 then return "avenue", "path" end
		return "avenue", "slate_tile"
	end
	return nil
end

--- True if (x, z) lies on a paved Symmetry Continent Inter-World Avenue, Spur, or Tier Junction Plaza.
function M.is_road(x, z)
	return road_surface_at(x, z) ~= nil
end

---------------------------------------------------------------------------- biomes, rivers & terrain height

-- River channel metric in [0, 0.5]; smaller values = deeper center of winding river valley.
local function river_metric(x, z)
	return abs(fbm2(x * 0.0062 + 11.3, z * 0.0062 - 7.9, 17) - 0.5)
end

-- Biome coordinates (u, v) in [-1, 1] scaled so all 4 surface biomes appear within +-400 of Town & Continent.
-- Quadrant map:
--   u >= 0, v >= 0 -> highlands (Amethyst & Quartz Highlands)
--   u <  0, v >= 0 -> forest    (Emerald Pine & Oak Crystal Forest)
--   u <  0, v <  0 -> canyon    (Mineral Canyon & Winding Rivers)
--   u >= 0, v <  0 -> badlands  (Basalt Column Badlands & Ancient Symmetry Monoliths)
local function biome_uv(x, z)
	-- Regional noise centered near (0, 0) with gentle phase offset so Town sits near a 4-biome crossroads
	-- and all 4 biomes frame the +-400 horizon naturally without repeating periodically.
	local u = (fbm2(x * 0.0044 + 4.35, z * 0.0044 - 2.15, 7) - 0.495) * 2.6
	local v = (fbm2(x * 0.0044 - 8.75, z * 0.0044 + 6.45, 29) - 0.495) * 2.6
	return u, v
end

local function surface_biome_from_uv(u, v)
	if v >= 0 then
		return (u >= 0) and "highlands" or "forest"
	else
		return (u < 0) and "canyon" or "badlands"
	end
end

-- Full wild height (before flat_weight multiplication), dominant biome, and river metric.
local function wild_column(x, z)
	local u, v = biome_uv(x, z)
	local su = smoothstep((u + 0.18) * (1 / 0.36))
	local sv = smoothstep((v + 0.18) * (1 / 0.36))
	local w_high = su * sv
	local w_forest = (1 - su) * sv
	local w_canyon = (1 - su) * (1 - sv)
	local w_bad = su * (1 - sv)

	local h = 0
	local rv = 0.5

	if w_high > 0.001 then
		-- Dramatic terraced crystal mountain ridges: y = 14..52
		local r = ridge2(x * 0.0115, z * 0.0115, 61)
		local detail = fbm2(x * 0.028, z * 0.028, 73)
		local raw_h = 13 + r * 36 + detail * 5
		local terraced = floor(raw_h * 0.25) * 4 + (raw_h % 4) * 0.35
		local h_high = raw_h * 0.72 + terraced * 0.28
		h = h + w_high * h_high
	end

	if w_forest > 0.001 then
		-- Rolling crystal forest hills: y = 2..16
		local h_forest = 2 + fbm2_3(x * 0.013, z * 0.013, 89) * 14
		h = h + w_forest * h_forest
	end

	if w_canyon > 0.001 then
		-- Terraced sandstone canyon benches (y = 5..15) carved by winding rivers down to y = -3..-1
		rv = river_metric(x, z)
		local bench_raw = 5 + fbm2(x * 0.016, z * 0.016, 103) * 10
		local bench = floor(bench_raw * 0.3333) * 3 + (bench_raw % 3) * 0.25
		local h_canyon
		if rv < 0.072 then
			local t = smoothstep((rv - 0.024) * (1 / 0.048))
			local bed = -3 + noise2(x * 0.08, z * 0.08, 109) * 1.4
			h_canyon = bed + (bench - bed) * t
		else
			h_canyon = bench
		end
		h = h + w_canyon * h_canyon
	end

	if w_bad > 0.001 then
		-- Stepped hexagonal-feel basalt column mesas: y = 4..22
		local mesa_raw = 3 + fbm2(x * 0.014, z * 0.014, 127) * 19
		local step_h = floor(mesa_raw * 0.25) * 4
		-- Subtle hexagonal column rim quantization
		local hex_a = floor((x + z * 0.5) * 0.3333)
		local hex_b = floor((z - x * 0.5) * 0.3333)
		local col_bump = (hash2(hex_a, hex_b, 131) % 3) * 0.65
		local h_bad = step_h + col_bump
		h = h + w_bad * h_bad
	end

	return h, surface_biome_from_uv(u, v), rv
end

--- Deterministic integer surface height at (x, z). Guaranteed 0 wherever flat_weight(x, z) == 0.
function M.surface_height(x, z)
	local fw = M.flat_weight(x, z)
	if fw <= 0 then return 0 end
	local wh = wild_column(x, z)
	local h = wh * fw
	if h >= 0 then
		return floor(h + 0.5)
	else
		return floor(h)
	end
end

---------------------------------------------------------------------------- subterranean geode caverns

--- Subterranean safety mask: forbids wild caves inside the Mine/Museum/Campus zone
-- (X = -110..175, Z = -140..115) and beneath any flat zone / road or above y = -12.
function M.cave_allowed(x, y, z, fw_opt)
	if y > -12 or y < -48 then return false end
	if x >= -110 and x <= 175 and z >= -140 and z <= 115 then return false end
	local fw = fw_opt
	if fw == nil then fw = M.flat_weight(x, z) end
	if fw <= 0.25 then return false end
	return true
end

-- Fast column-hoisted 3D noise slice: evaluates exact noise3(x, y, z, seed) reusing precomputed X/Z lattice state.
local function noise3_y(px0, px1, zi, ux, uz, y, seed_y_off)
	local sy = y + seed_y_off
	local iy = floor(sy)
	local fy = sy - iy
	local uy = fy * fy * (3 - 2 * fy)
	local yi = (iy % 256) + 1
	local p00 = PERM[px0 + yi]
	local p01 = PERM[px0 + yi + 1]
	local p10 = PERM[px1 + yi]
	local p11 = PERM[px1 + yi + 1]
	local c000 = VAL[PERM[p00 + zi] + 1]
	local c100 = VAL[PERM[p10 + zi] + 1]
	local c010 = VAL[PERM[p01 + zi] + 1]
	local c110 = VAL[PERM[p11 + zi] + 1]
	local c001 = VAL[PERM[p00 + zi + 1] + 1]
	local c101 = VAL[PERM[p10 + zi + 1] + 1]
	local c011 = VAL[PERM[p01 + zi + 1] + 1]
	local c111 = VAL[PERM[p11 + zi + 1] + 1]
	local x00 = c000 + (c100 - c000) * ux
	local x10 = c010 + (c110 - c010) * ux
	local x01 = c001 + (c101 - c001) * ux
	local x11 = c011 + (c111 - c011) * ux
	local y0 = x00 + (x10 - x00) * uy
	local y1 = x01 + (x11 - x01) * uy
	return y0 + (y1 - y0) * uz
end

local function prep_xz3(sx, sz, seed)
	local ix = floor(sx)
	local iz = floor(sz)
	local fx = sx - ix
	local fz = sz - iz
	local xi = ((ix + seed) % 256) + 1
	return PERM[xi], PERM[xi + 1], (iz % 256) + 1, fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
end

-- Returns cave classification for a voxel where cave_allowed is true:
--   0 = solid rock, 1 = geode ore shell, 2 = open cavern air
local function cave_state_fast(y, p10, p11, z1, u1x, u1z, p20, p21, z2, u2x, u2z, pg0, pg1, zg, ugx, ugz)
	-- Taper smoothly at ceiling (y = -12) and floor (y = -48) for vaulted rock roofs.
	local dist_edge = min(y + 48, -12 - y)
	local env = (dist_edge < 5) and (dist_edge * 0.2) or 1.0
	if env <= 0.15 then return 0 end

	local sy = y * 0.085
	local t_air = 0.0115 * env
	local t_shell = 0.0185 * env

	local n1 = noise3_y(p10, p11, z1, u1x, u1z, sy, 0) - 0.5
	local n1sq = n1 * n1
	local tunnel_shell = false
	if n1sq < t_shell then
		local n2 = noise3_y(p20, p21, z2, u2x, u2z, sy, -7.1) - 0.5
		local tunnel = n1sq + n2 * n2
		if tunnel < t_air then return 2 end
		if tunnel < t_shell then tunnel_shell = true end
	end

	-- Bulbous geode cavern chambers
	local geode = noise3_y(pg0, pg1, zg, ugx, ugz, y * 0.068, -3.7)
	local g_air = 0.72 + (1 - env) * 0.14
	if geode > g_air then return 2 end
	if tunnel_shell or geode > g_air - 0.048 then return 1 end
	return 0
end

local function cave_state(x, y, z)
	local sx, sz = x * 0.055, z * 0.055
	local p10, p11, z1, u1x, u1z = prep_xz3(sx, sz, 151)
	local p20, p21, z2, u2x, u2z = prep_xz3(sx + 19.3, sz + 23.7, 179)
	local pg0, pg1, zg, ugx, ugz = prep_xz3(x * 0.042 + 5.1, z * 0.042 + 9.3, 199)
	return cave_state_fast(y, p10, p11, z1, u1x, u1z, p20, p21, z2, u2x, u2z, pg0, pg1, zg, ugx, ugz)
end

local function geode_colour_index(x, z)
	local v = noise2(x * 0.012 + 3.1, z * 0.012 - 5.7, 211)
	local idx = floor(v * 4) + 1
	if idx < 1 then idx = 1 elseif idx > 4 then idx = 4 end
	return idx
end

--- True if (x, y, z) is open cavern air inside a Subterranean Geode Cavern.
function M.is_cave(x, y, z)
	if not M.cave_allowed(x, y, z) then return false end
	return cave_state(x, y, z) == 2
end

--- Dominant crystallographic biome at (x, z), or "geode_caverns" if optional y is inside a wild geode cavern.
function M.biome_at(x, z, y)
	if y ~= nil and M.is_cave(x, y, z) then
		return "geode_caverns"
	end
	local u, v = biome_uv(x, z)
	return surface_biome_from_uv(u, v)
end

---------------------------------------------------------------------------- avenue river-crossing bridges

-- Deterministic river crossings on Inter-World Avenues & Junction Spurs.
-- Always strictly clear of world R=70 pads and road T-intersections.
local function avenue_bridge_for_link(axis, fixed_coord, mid_coord)
	-- Only place a river bridge where a canyon/river channel crosses (or deterministically on ~20% of outer links).
	local mx = (axis == "ew") and mid_coord or fixed_coord
	local mz = (axis == "ew") and fixed_coord or mid_coord
	-- Avoid T-intersections where junction spurs meet avenues at (480|800, 400|560|720|880) or (400|560|720|880, 480|800).
	if (mx == 480 or mx == 800) and (mz == 400 or mz == 560 or mz == 720 or mz == 880) then
		return false
	end
	if (mz == 480 or mz == 800) and (mx == 400 or mx == 560 or mx == 720 or mx == 880) then
		return false
	end
	return river_metric(mx, mz) < 0.085
end

-- Precompute the list of avenue river bridge centers for fast chunk lookup.
local BRIDGES = {}
for i = 1, #ROAD_LINKS do
	local lk = ROAD_LINKS[i]
	if lk.axis == "ew" then
		local mid = floor((lk.x0 + lk.x1) * 0.5)
		if avenue_bridge_for_link("ew", lk.z, mid) then
			BRIDGES[#BRIDGES + 1] = { axis = "ew", cx = mid, cz = lk.z }
		end
	else
		local mid = floor((lk.z0 + lk.z1) * 0.5)
		if avenue_bridge_for_link("ns", lk.x, mid) then
			BRIDGES[#BRIDGES + 1] = { axis = "ns", cx = lk.x, cz = mid }
		end
	end
end
-- Also check Junction Spur midpoints (+/-42 blocks from each junction) for river arches!
for i = 1, #JUNCTIONS do
	local j = JUNCTIONS[i]
	for _, off in ipairs({
		{ "ns", j.cx, j.cz - 42 }, { "ns", j.cx, j.cz + 42 },
		{ "ew", j.cx - 42, j.cz }, { "ew", j.cx + 42, j.cz },
	}) do
		if river_metric(off[2], off[3]) < 0.085 then
			BRIDGES[#BRIDGES + 1] = { axis = off[1], cx = off[2], cz = off[3] }
		end
	end
end
M.BRIDGES = BRIDGES

local function in_bridge_culvert(x, z)
	if x < 390 or x > 1050 or z < 390 or z > 1050 then return false end
	for i = 1, #BRIDGES do
		local br = BRIDGES[i]
		if br.axis == "ew" then
			if abs(x - br.cx) <= 2 and abs(z - br.cz) <= 4 then return true end
		else
			if abs(z - br.cz) <= 2 and abs(x - br.cx) <= 4 then return true end
		end
	end
	return false
end

---------------------------------------------------------------------------- chunk generator

local function stamp_voxel(x, y, z, cid, p2, minp, maxp, area, data, p2data)
	if x < minp.x or x > maxp.x or y < minp.y or y > maxp.y or z < minp.z or z > maxp.z then
		return
	end
	local vi = area:index(x, y, z)
	data[vi] = cid
	if p2data and p2 then p2data[vi] = p2 end
end

local function stamp_lamp_post(x, z, top_cid, minp, maxp, area, data, p2data, c_slate, c_pillar)
	if x < minp.x or x > maxp.x or z < minp.z or z > maxp.z then return end
	if maxp.y < 1 or minp.y > 4 then return end
	stamp_voxel(x, 1, z, c_slate, 0, minp, maxp, area, data, p2data)
	stamp_voxel(x, 2, z, c_pillar, 0, minp, maxp, area, data, p2data)
	stamp_voxel(x, 3, z, c_pillar, 0, minp, maxp, area, data, p2data)
	stamp_voxel(x, 4, z, top_cid, 0, minp, maxp, area, data, p2data)
end

-- Precomputed static tree & monolith offsets so hot chunk loops perform zero table allocations.
local PINE_DX, PINE_DY, PINE_DZ = {}, {}, {}
do
	for dy = 0, 4 do
		if dy == 0 then
			for dx = -2, 2 do
				for dz = -2, 2 do
					if abs(dx) + abs(dz) <= 3 and not (dx == 0 and dz == 0) then
						local n = #PINE_DX + 1
						PINE_DX[n], PINE_DY[n], PINE_DZ[n] = dx, dy, dz
					end
				end
			end
		elseif dy == 1 then
			for dx = -2, 2 do
				for dz = -2, 2 do
					if abs(dx) + abs(dz) <= 2 and not (dx == 0 and dz == 0) then
						local n = #PINE_DX + 1
						PINE_DX[n], PINE_DY[n], PINE_DZ[n] = dx, dy, dz
					end
				end
			end
		elseif dy == 2 then
			for dx = -1, 1 do
				for dz = -1, 1 do
					if abs(dx) + abs(dz) <= 2 and not (dx == 0 and dz == 0) then
						local n = #PINE_DX + 1
						PINE_DX[n], PINE_DY[n], PINE_DZ[n] = dx, dy, dz
					end
				end
			end
		elseif dy == 3 then
			for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
				local n = #PINE_DX + 1
				PINE_DX[n], PINE_DY[n], PINE_DZ[n] = o[1], dy, o[2]
			end
		else
			local n = #PINE_DX + 1
			PINE_DX[n], PINE_DY[n], PINE_DZ[n] = 0, dy, 0
		end
	end
end
local N_PINE_LEAVES = #PINE_DX

local OAK_DX_2, OAK_DY_2, OAK_DZ_2 = {}, {}, {}
local OAK_DX_3, OAK_DY_3, OAK_DZ_3 = {}, {}, {}
do
	local function build_oak(top_dy, ox, oy, oz)
		for dy = 0, top_dy do
			local lim = (dy == top_dy) and 2 or 5
			for dx = -2, 2 do
				for dz = -2, 2 do
					local r2 = dx * dx + dz * dz + (dy - 1) * (dy - 1) * 2
					if r2 <= lim and not (dx == 0 and dz == 0 and dy == 0) then
						local n = #ox + 1
						ox[n], oy[n], oz[n] = dx, dy, dz
					end
				end
			end
		end
	end
	build_oak(2, OAK_DX_2, OAK_DY_2, OAK_DZ_2)
	build_oak(3, OAK_DX_3, OAK_DY_3, OAK_DZ_3)
end
local N_OAK_2, N_OAK_3 = #OAK_DX_2, #OAK_DX_3

local MONO_OFF_0 = { { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } }
local MONO_OFF_1 = { { 0, 3 }, { -3, -2 }, { 3, -2 } }
local MONO_OFF_2 = { { 3, 0 }, { -3, 0 }, { 2, 3 }, { -2, 3 }, { 2, -3 }, { -2, -3 } }
local JUNCTION_CORNERS = { { -7, -7 }, { 7, -7 }, { -7, 7 }, { 7, 7 } }
local SPUR_DISTS = { 20, 34, 48, 62 }
local SIGNS_PM1 = { -1, 1 }
local BRIDGE_PIERS = { -3, 3 }

-- Reusable per-chunk CID lookup buffers (zero per-chunk heap table allocations).
local buf_flowers = { 0, 0, 0 }
local buf_ores = { 0, 0, 0, 0 }
local buf_crystals = { 0, 0, 0, 0 }
local buf_cblocks = { 0, 0, 0, 0 }
local buf_road_cids = {}
local buf_mono_cids = {}

local function stamp_pine(fx, fy, fz, h_trunk, minp, maxp, area, data, p2data, c_bark, c_leaves)
	for dy = 1, h_trunk do
		stamp_voxel(fx, fy + dy, fz, c_bark, 0, minp, maxp, area, data, p2data)
	end
	local base_y = fy + h_trunk - 3
	for i = 1, N_PINE_LEAVES do
		stamp_voxel(fx + PINE_DX[i], base_y + PINE_DY[i], fz + PINE_DZ[i], c_leaves, 0, minp, maxp, area, data, p2data)
	end
end

local function stamp_oak(fx, fy, fz, h_trunk, minp, maxp, area, data, p2data, c_bark, c_leaves)
	for dy = 1, h_trunk do
		stamp_voxel(fx, fy + dy, fz, c_bark, 0, minp, maxp, area, data, p2data)
	end
	local base_y = fy + h_trunk
	if h_trunk >= 5 then
		for i = 1, N_OAK_3 do
			stamp_voxel(fx + OAK_DX_3[i], base_y + OAK_DY_3[i], fz + OAK_DZ_3[i], c_leaves, 0, minp, maxp, area, data, p2data)
		end
	else
		for i = 1, N_OAK_2 do
			stamp_voxel(fx + OAK_DX_2[i], base_y + OAK_DY_2[i], fz + OAK_DZ_2[i], c_leaves, 0, minp, maxp, area, data, p2data)
		end
	end
end

local function stamp_monolith(fx, fy, fz, kind, minp, maxp, area, data, p2data, C)
	-- Grounding plinth under center + pillars so monoliths never float on slopes
	local function pillar(px, pz, height, cap_cid)
		local ph = M.surface_height(px, pz)
		local y0 = min(ph, fy)
		for y = y0, fy + height do
			local mat = (y == fy + height) and C.slate or (((y + px + pz) % 3 == 0) and C.moss_stone or C.basalt)
			stamp_voxel(px, y, pz, mat, 0, minp, maxp, area, data, p2data)
		end
		if cap_cid then
			stamp_voxel(px, fy + height + 1, pz, cap_cid, 0, minp, maxp, area, data, p2data)
		end
	end

	-- Central symmetry altar
	stamp_voxel(fx, fy, fz, (kind == 0) and C.mosaic_4 or ((kind == 1) and C.mosaic_3 or C.mosaic_6),
		0, minp, maxp, area, data, p2data)
	if kind == 0 then
		-- 4-fold Trilithon Shrine (4mm)
		stamp_voxel(fx, fy + 1, fz, C.crystal_block_cyan, 0, minp, maxp, area, data, p2data)
		stamp_voxel(fx, fy + 2, fz, C.crystal_cyan, 0, minp, maxp, area, data, p2data)
		for i = 1, #MONO_OFF_0 do
			local o = MONO_OFF_0[i]
			pillar(fx + o[1], fz + o[2], 5, C.lantern)
		end
		-- Overhead cross-stone lintels on N/S and E/W
		for d = -1, 1 do
			stamp_voxel(fx + 3, fy + 5, fz + d, C.moss_stone, 0, minp, maxp, area, data, p2data)
			stamp_voxel(fx - 3, fy + 5, fz + d, C.moss_stone, 0, minp, maxp, area, data, p2data)
			stamp_voxel(fx + d, fy + 5, fz + 3, C.moss_stone, 0, minp, maxp, area, data, p2data)
			stamp_voxel(fx + d, fy + 5, fz - 3, C.moss_stone, 0, minp, maxp, area, data, p2data)
		end
	elseif kind == 1 then
		-- 3-fold Standing Obelisk Ring (3m, 120-degree vertices)
		stamp_voxel(fx, fy + 1, fz, C.crystal_block_amber, 0, minp, maxp, area, data, p2data)
		stamp_voxel(fx, fy + 2, fz, C.crystal_amber, 0, minp, maxp, area, data, p2data)
		for i = 1, #MONO_OFF_1 do
			local o = MONO_OFF_1[i]
			pillar(fx + o[1], fz + o[2], 6, C.lantern)
		end
	else
		-- 6-fold Hexagonal Crystal Henge (6mm)
		stamp_voxel(fx, fy + 1, fz, C.crystal_block_purple, 0, minp, maxp, area, data, p2data)
		stamp_voxel(fx, fy + 2, fz, C.crystal_purple, 0, minp, maxp, area, data, p2data)
		for i = 1, #MONO_OFF_2 do
			local o = MONO_OFF_2[i]
			pillar(fx + o[1], fz + o[2], 4, C.crystal_purple)
		end
		stamp_voxel(fx + 3, fy + 5, fz, C.lantern, 0, minp, maxp, area, data, p2data)
		stamp_voxel(fx - 3, fy + 5, fz, C.lantern, 0, minp, maxp, area, data, p2data)
	end
end

--- Generates terrain, rivers, biomes, wild geode caverns, roads, bridges, and monoliths into a chunk buffer.
-- Works identically with Luanti VoxelManip and pure LuaJIT unit-test buffers.
function M.generate_chunk(minp, maxp, data, p2data, area, cids)
	local x0, y0, z0 = minp.x, minp.y, minp.z
	local x1, y1, z1 = maxp.x, maxp.y, maxp.z

	local c_air = cids.air or 0
	local c_ground = cids.ground or c_air
	local c_dirt = cids.dirt or c_ground
	local c_basalt = cids.basalt or c_dirt
	local c_limestone = cids.limestone_raw or c_dirt
	local c_granite = cids.granite or c_dirt
	local c_sandstone = cids.sandstone or c_dirt
	local c_gravel = cids.gravel_mineral or c_dirt
	local c_snow = cids.calcite_snow or c_ground
	local c_moss = cids.moss_stone or c_basalt
	local c_water = cids.water_tile or c_air
	local c_bark = cids.bark or c_dirt
	local c_leaves = cids.leaves or c_ground
	local c_pine_bark = cids.pine_bark or c_bark
	local c_pine_leaves = cids.pine_leaves or c_leaves
	local c_path = cids.path or c_ground
	local c_plaza = cids.plaza or c_path
	local c_slate = cids.slate or c_basalt
	local c_slate_tile = cids.slate_tile or c_slate
	local c_stone_brick = cids.stone_brick or c_limestone
	local c_pillar = cids.pillar or c_stone_brick
	local c_lamp = cids.lamp or c_slate
	local c_lantern = cids.lantern or c_lamp
	local c_waystone = cids.waystone or c_lantern

	-- Fast sky early-exit: highest mountain peaks (~52) + crystal spires (~6) stay below y = 64.
	if y0 > 64 then return end

	local ystride = area.ystride or (area:index(x0, y0 + 1, z0) - area:index(x0, y0, z0))

	-- Fast deep-bedrock early-exit below geode caverns (y < -52).
	if y1 < -52 then
		for z = z0, z1 do
			for y = y0, y1 do
				local vi = area:index(x0, y, z)
				for _ = x0, x1 do
					data[vi] = c_granite
					vi = vi + 1
				end
			end
		end
		return
	end

	local c_flowers = buf_flowers
	c_flowers[1] = cids.flower_pink or c_air
	c_flowers[2] = cids.flower_blue or c_air
	c_flowers[3] = cids.flower_white or c_air

	local c_ores = buf_ores
	c_ores[1] = cids.crystal_ore_cyan or c_granite
	c_ores[2] = cids.crystal_ore_purple or c_granite
	c_ores[3] = cids.crystal_ore_amber or c_granite
	c_ores[4] = cids.crystal_ore_emerald or c_granite

	local c_crystals = buf_crystals
	c_crystals[1] = cids.crystal_cyan or c_air
	c_crystals[2] = cids.crystal_purple or c_air
	c_crystals[3] = cids.crystal_amber or c_air
	c_crystals[4] = cids.crystal_emerald or c_air

	local c_cblocks = buf_cblocks
	c_cblocks[1] = cids.crystal_block_cyan or c_limestone
	c_cblocks[2] = cids.crystal_block_purple or c_limestone
	c_cblocks[3] = cids.crystal_block_amber or c_limestone
	c_cblocks[4] = cids.crystal_block_emerald or c_limestone

	local road_cid_map = buf_road_cids
	road_cid_map.path = c_path
	road_cid_map.plaza = c_plaza
	road_cid_map.slate_tile = c_slate_tile
	road_cid_map.mosaic_2 = cids.mosaic_2 or c_plaza
	road_cid_map.mosaic_3 = cids.mosaic_3 or c_plaza
	road_cid_map.mosaic_4 = cids.mosaic_4 or c_plaza
	road_cid_map.mosaic_6 = cids.mosaic_6 or c_plaza

	local has_caves_y = (y0 <= -12 and y1 >= -48)

	-- Pass 1: column terrain, stratigraphy, rivers, roads, and subterranean geode caverns.
	for z = z0, z1 do
		local vi_row = area:index(x0, y0, z)
		for x = x0, x1 do
			local fw = M.flat_weight(x, z)
			local h, biome, rv
			local road_kind, road_mat
			local bridge_culvert = false

			if fw <= 0 then
				h = 0
				road_kind, road_mat = road_surface_at(x, z)
				if road_kind == "avenue" or (x >= 390 and x <= 1050 and z >= 390 and z <= 1050) then
					bridge_culvert = in_bridge_culvert(x, z)
				end
			else
				local wh
				wh, biome, rv = wild_column(x, z)
				local hf = wh * fw
				h = (hf >= 0) and floor(hf + 0.5) or floor(hf)
			end

			local vi = vi_row
			local top_fill = max(h, 0)

			-- Determine column cave eligibility once per (x, z).
			local col_cave = has_caves_y and fw > 0.25
				and not (x >= -110 and x <= 175 and z >= -140 and z <= 115)
			local g_idx = col_cave and geode_colour_index(x, z) or 1
			local c_ore = c_ores[g_idx]
			local c_cry = c_crystals[g_idx]
			local c_cblk = c_cblocks[g_idx]

			local prev_solid = true
			local prev_spire_base = false

			-- Choose surface & subsurface materials once per column.
			local top_cid = c_ground
			local sub_cid = c_dirt
			local rock_cid = c_limestone
			if road_mat then
				top_cid = road_cid_map[road_mat] or c_path
				sub_cid = c_dirt
			elseif fw > 0 then
				if h < 0 then
					top_cid = c_gravel
					sub_cid = c_sandstone
					rock_cid = c_sandstone
				elseif biome == "highlands" then
					if h >= 14 then
						local strata = h + (fbm2(x * 0.045, z * 0.045, 223) - 0.5) * 6.0
						if h >= 32 or strata >= 31.5 then
							top_cid = c_snow
							sub_cid = c_snow
						elseif strata >= 24.5 then
							top_cid = c_limestone
							sub_cid = c_limestone
						elseif strata >= 19.0 then
							top_cid = c_granite
							sub_cid = c_granite
						else
							top_cid = c_basalt
							sub_cid = c_basalt
						end
						rock_cid = c_limestone
					else
						top_cid = c_ground
						sub_cid = c_dirt
						rock_cid = c_limestone
					end
				elseif biome == "canyon" then
					if rv < 0.088 and h <= 1 then
						top_cid = (hash2(x, z, 227) % 3 == 0) and c_gravel or c_sandstone
					elseif h >= 4 then
						top_cid = (h % 4 == 0) and c_limestone or c_sandstone
					else
						top_cid = c_sandstone
					end
					sub_cid = c_sandstone
					rock_cid = c_sandstone
				elseif biome == "badlands" then
					if h <= 4 and hash2(x, z, 229) % 4 == 0 then
						top_cid = c_moss
					elseif h <= 2 and hash2(x, z, 233) % 3 == 0 then
						top_cid = c_gravel
					else
						top_cid = c_basalt
					end
					sub_cid = c_basalt
					rock_cid = c_basalt
				else
					-- forest
					if h >= 6 and hash2(x, z, 239) % 19 == 0 then
						top_cid = c_moss
					else
						top_cid = c_ground
					end
					sub_cid = c_dirt
					rock_cid = c_limestone
				end
			end

			-- Split vertical column into branch-free segments for optimal LuaJIT trace compilation.
			local y = y0
			-- Segment 1: deep bedrock below caves (y <= -49)
			local seg1_end = min(y1, -49)
			while y <= seg1_end do
				data[vi] = c_granite
				vi = vi + ystride
				y = y + 1
			end

			-- Segment 2: cave stratum (-48 .. -12)
			local seg2_end = min(y1, -12)
			if y <= seg2_end then
				if col_cave then
					local sx, sz = x * 0.055, z * 0.055
					local p10, p11, z1, u1x, u1z = prep_xz3(sx, sz, 151)
					local p20, p21, z2, u2x, u2z = prep_xz3(sx + 19.3, sz + 23.7, 179)
					local pg0, pg1, zg, ugx, ugz = prep_xz3(x * 0.042 + 5.1, z * 0.042 + 9.3, 199)
					-- Seed prev_solid / prev_spire_base from y - 1 when chunk starts mid-cavern (e.g. y0 = -32)
					-- so vertical chunk boundaries never create floating crystals or split spires.
					if y > -48 then
						local below = cave_state_fast(y - 1, p10, p11, z1, u1x, u1z, p20, p21, z2, u2x, u2z, pg0, pg1, zg, ugx, ugz)
						prev_solid = (below ~= 2)
						if below == 2 and hash3(x, y - 1, z, 241) < 10 then
							local below2 = (y - 2 >= -48)
								and cave_state_fast(y - 2, p10, p11, z1, u1x, u1z, p20, p21, z2, u2x, u2z, pg0, pg1, zg, ugx, ugz)
								or 0
							prev_spire_base = (below2 ~= 2)
						end
					end
					while y <= seg2_end do
						local cs = cave_state_fast(y, p10, p11, z1, u1x, u1z, p20, p21, z2, u2x, u2z, pg0, pg1, zg, ugx, ugz)
						if cs == 2 then
							if prev_spire_base then
								data[vi] = c_cry
								prev_spire_base = false
							elseif prev_solid then
								local hv = hash3(x, y, z, 241)
								if hv < 10 then
									data[vi] = c_cblk
									prev_spire_base = true
								elseif hv < 34 then
									data[vi] = c_cry
								else
									data[vi] = c_air
								end
							else
								data[vi] = c_air
							end
							prev_solid = false
						elseif cs == 1 then
							local hv = hash3(x, y, z, 251)
							if hv < 104 then
								data[vi] = c_ore
							elseif hv < 118 then
								data[vi] = c_cblk
							else
								data[vi] = c_basalt
							end
							prev_solid = true
							prev_spire_base = false
						else
							data[vi] = c_granite
							prev_solid = true
							prev_spire_base = false
						end
						vi = vi + ystride
						y = y + 1
					end
				else
					while y <= seg2_end do
						data[vi] = c_granite
						vi = vi + ystride
						y = y + 1
					end
				end
			end

			-- Segment 3: upper bedrock, stratigraphy, surface, river water, and bridge culverts (-11 .. top_fill)
			local seg3_end = min(y1, top_fill)
			local sub_rock = (fw <= 0) and c_dirt or rock_cid
			local road_top = road_mat and (road_cid_map[road_mat] or c_path) or nil
			while y <= seg3_end do
				local cid
				if bridge_culvert and y >= -3 and y <= 0 then
					if y == 0 then
						cid = road_top or c_water
					elseif y == -3 then
						cid = c_gravel
					else
						cid = c_water
					end
				elseif y <= h then
					if y == h then
						cid = top_cid
					elseif y >= h - 2 then
						cid = sub_cid
					elseif y >= 0 then
						cid = rock_cid
					elseif y >= -6 then
						cid = sub_rock
					else
						cid = c_granite
					end
				else
					-- h < y <= 0: river water cleanly at sea level y = 0
					cid = c_water
				end
				data[vi] = cid
				vi = vi + ystride
				y = y + 1
			end

			-- Segment 4: open sky air above terrain (top_fill + 1 .. y1)
			while y <= y1 do
				data[vi] = c_air
				vi = vi + ystride
				y = y + 1
			end

			-- Scattered forest wildflowers at y = h + 1 (strictly in wild forest, well clear of flat zones)
			if biome == "forest" and fw > 0.55 and h >= 1 and h + 1 >= y0 and h + 1 <= y1 and top_cid == c_ground then
				local hf = hash2(x, z, 257)
				if hf < 10 then
					data[area:index(x, h + 1, z)] = c_flowers[(hf % 3) + 1]
				end
			end

			vi_row = vi_row + 1
		end
	end

	-- Pass 2A: Continent road lamps, river-crossing stone bridge arches, and Junction Plaza landmarks.
	if maxp.y >= -2 and minp.y <= 6 and x1 >= 390 and x0 <= 1050 and z1 >= 390 and z0 <= 1050 then
		-- Inter-world avenue lamps (2 pairs per 25-block inter-world gap, spaced 14 blocks at mid +/- 7)
		for i = 1, #ROAD_LINKS do
			local lk = ROAD_LINKS[i]
			if lk.axis == "ew" then
				if lk.z + 3 >= z0 and lk.z - 3 <= z1 and lk.pave1 >= x0 and lk.pave0 <= x1 then
					local mx = floor((lk.x0 + lk.x1) * 0.5)
					stamp_lamp_post(mx - 7, lk.z - 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(mx - 7, lk.z + 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(mx + 7, lk.z - 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(mx + 7, lk.z + 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
				end
			else
				if lk.x + 3 >= x0 and lk.x - 3 <= x1 and lk.pave1 >= z0 and lk.pave0 <= z1 then
					local mz = floor((lk.z0 + lk.z1) * 0.5)
					stamp_lamp_post(lk.x - 3, mz - 7, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(lk.x + 3, mz - 7, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(lk.x - 3, mz + 7, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					stamp_lamp_post(lk.x + 3, mz + 7, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
				end
			end
		end

		-- 4 Tier Junction Plazas: central waystone + 4 corner lanterns + spur lamp posts every 14 blocks
		for i = 1, #JUNCTIONS do
			local j = JUNCTIONS[i]
			if j.cx + 80 >= x0 and j.cx - 80 <= x1 and j.cz + 80 >= z0 and j.cz - 80 <= z1 then
				-- Waystone at (cx, 1, cz + 3), leaving (cx, 1, cz) open walkable air!
				local ws = j.waystone
				stamp_voxel(ws.x, ws.y, ws.z, c_waystone, ws.param2, minp, maxp, area, data, p2data)
				-- 4 corner lantern posts on the junction plaza
				for ci = 1, #JUNCTION_CORNERS do
					local c = JUNCTION_CORNERS[ci]
					stamp_lamp_post(j.cx + c[1], j.cz + c[2], c_lantern, minp, maxp, area, data, p2data, c_slate, c_pillar)
				end
				-- Spur avenue lamp posts every 14 blocks (d = 20, 34, 48, 62 from junction center)
				for di = 1, #SPUR_DISTS do
					local d = SPUR_DISTS[di]
					for si = 1, 2 do
						local sd = d * SIGNS_PM1[si]
						-- N/S spurs
						stamp_lamp_post(j.cx - 3, j.cz + sd, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
						stamp_lamp_post(j.cx + 3, j.cz + sd, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
						-- E/W spurs
						stamp_lamp_post(j.cx + sd, j.cz - 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
						stamp_lamp_post(j.cx + sd, j.cz + 3, c_lamp, minp, maxp, area, data, p2data, c_slate, c_pillar)
					end
				end
			end
		end

		-- River-crossing stone arches (clear 5-wide walkway at y=1..4, stone piers at +/-3, arch lintel at y=5)
		for i = 1, #BRIDGES do
			local br = BRIDGES[i]
			if br.cx + 4 >= x0 and br.cx - 4 <= x1 and br.cz + 4 >= z0 and br.cz - 4 <= z1 then
				if br.axis == "ew" then
					for dxi = 1, 2 do
						local dx = BRIDGE_PIERS[dxi]
						for dzi = 1, 2 do
							local dz = BRIDGE_PIERS[dzi]
							for y = -2, 0 do
								stamp_voxel(br.cx + dx, y, br.cz + dz, c_stone_brick, 0, minp, maxp, area, data, p2data)
							end
							stamp_voxel(br.cx + dx, 1, br.cz + dz, c_slate, 0, minp, maxp, area, data, p2data)
							for y = 2, 4 do
								stamp_voxel(br.cx + dx, y, br.cz + dz, c_pillar, 0, minp, maxp, area, data, p2data)
							end
							stamp_voxel(br.cx + dx, 5, br.cz + dz, c_slate, 0, minp, maxp, area, data, p2data)
							stamp_voxel(br.cx + dx, 6, br.cz + dz, c_lantern, 0, minp, maxp, area, data, p2data)
						end
					end
					-- Overhead stone bridge arch spanning across the roadway at br.cx
					for dzi = 1, 2 do
						local dz = BRIDGE_PIERS[dzi]
						stamp_voxel(br.cx, 1, br.cz + dz, c_slate, 0, minp, maxp, area, data, p2data)
						for y = 2, 4 do
							stamp_voxel(br.cx, y, br.cz + dz, c_stone_brick, 0, minp, maxp, area, data, p2data)
						end
					end
					for dz = -3, 3 do
						stamp_voxel(br.cx, 5, br.cz + dz, (abs(dz) == 3) and c_slate or c_stone_brick,
							0, minp, maxp, area, data, p2data)
					end
					-- Low stone bridge parapet along the culvert edges (outside walkway at dz = +/-3)
					for dx = -2, 2 do
						if dx ~= 0 then
							stamp_voxel(br.cx + dx, 1, br.cz - 3, c_stone_brick, 0, minp, maxp, area, data, p2data)
							stamp_voxel(br.cx + dx, 1, br.cz + 3, c_stone_brick, 0, minp, maxp, area, data, p2data)
						end
					end
				else
					for dzi = 1, 2 do
						local dz = BRIDGE_PIERS[dzi]
						for dxi = 1, 2 do
							local dx = BRIDGE_PIERS[dxi]
							for y = -2, 0 do
								stamp_voxel(br.cx + dx, y, br.cz + dz, c_stone_brick, 0, minp, maxp, area, data, p2data)
							end
							stamp_voxel(br.cx + dx, 1, br.cz + dz, c_slate, 0, minp, maxp, area, data, p2data)
							for y = 2, 4 do
								stamp_voxel(br.cx + dx, y, br.cz + dz, c_pillar, 0, minp, maxp, area, data, p2data)
							end
							stamp_voxel(br.cx + dx, 5, br.cz + dz, c_slate, 0, minp, maxp, area, data, p2data)
							stamp_voxel(br.cx + dx, 6, br.cz + dz, c_lantern, 0, minp, maxp, area, data, p2data)
						end
					end
					for dxi = 1, 2 do
						local dx = BRIDGE_PIERS[dxi]
						stamp_voxel(br.cx + dx, 1, br.cz, c_slate, 0, minp, maxp, area, data, p2data)
						for y = 2, 4 do
							stamp_voxel(br.cx + dx, y, br.cz, c_stone_brick, 0, minp, maxp, area, data, p2data)
						end
					end
					for dx = -3, 3 do
						stamp_voxel(br.cx + dx, 5, br.cz, (abs(dx) == 3) and c_slate or c_stone_brick,
							0, minp, maxp, area, data, p2data)
					end
					for dz = -2, 2 do
						if dz ~= 0 then
							stamp_voxel(br.cx - 3, 1, br.cz + dz, c_stone_brick, 0, minp, maxp, area, data, p2data)
							stamp_voxel(br.cx + 3, 1, br.cz + dz, c_stone_brick, 0, minp, maxp, area, data, p2data)
						end
					end
				end
			end
		end
	end

	-- Pass 2B: Wild biome surface features (trees, highland crystal spires, forest crystal clusters).
	-- Cell-jittered (CELL = 8) with 4-block margin so features straddling chunk edges are 100% seamless!
	if y1 >= 0 and y0 <= 62 then
		local CELL = 8
		local cx0 = floor((x0 - 4) / CELL)
		local cx1 = floor((x1 + 4) / CELL)
		local cz0 = floor((z0 - 4) / CELL)
		local cz1 = floor((z1 + 4) / CELL)

		local c_cry_cyan = cids.crystal_cyan or c_air
		local c_cry_purple = cids.crystal_purple or c_air
		local c_cry_amber = cids.crystal_amber or c_air
		local c_cry_emerald = cids.crystal_emerald or c_air
		local c_blk_cyan = cids.crystal_block_cyan or c_limestone
		local c_blk_purple = cids.crystal_block_purple or c_limestone
		local c_blk_amber = cids.crystal_block_amber or c_limestone
		local c_blk_emerald = cids.crystal_block_emerald or c_limestone

		for cell_z = cz0, cz1 do
			for cell_x = cx0, cx1 do
				local h1 = hash2(cell_x, cell_z, 19)
				local h2 = hash2(cell_x, cell_z, 47)
				local fx = cell_x * CELL + 1 + (h1 % 6)
				local fz = cell_z * CELL + 1 + (h2 % 6)
				local fw = M.flat_weight(fx, fz)
				if fw > 0.65 then
					local wh, biome = wild_column(fx, fz)
					local fy = floor(wh * fw + 0.5)
					if fy >= 1 then
						local roll = hash2(cell_x, cell_z, 91)
						if biome == "forest" then
							if roll < 92 then
								-- Pine conifer (tall tapered)
								stamp_pine(fx, fy, fz, 5 + (roll % 4), minp, maxp, area, data, p2data,
									c_pine_bark, c_pine_leaves)
							elseif roll < 164 then
								-- Oak tree
								stamp_oak(fx, fy, fz, 4 + (roll % 3), minp, maxp, area, data, p2data,
									c_bark, c_leaves)
							elseif roll < 194 then
								-- Glowing amber/emerald crystal cluster on mossy stone
								local use_em = (roll % 2 == 0)
								local cb = use_em and c_blk_emerald or c_blk_amber
								local cc = use_em and c_cry_emerald or c_cry_amber
								stamp_voxel(fx, fy, fz, c_moss, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx, fy + 1, fz, cb, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx, fy + 2, fz, cc, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx + 1, fy + 1, fz, cc, 0, minp, maxp, area, data, p2data)
							end
						elseif biome == "highlands" then
							if fy >= 22 and roll < 82 then
								-- Glowing Amethyst & Quartz crest spires visible on the horizon!
								local is_purple = (roll % 2 == 0)
								local cb = is_purple and c_blk_purple or c_blk_cyan
								local cc = is_purple and c_cry_purple or c_cry_cyan
								local spire_h = 2 + (roll % 4)
								for dy = 1, spire_h do
									stamp_voxel(fx, fy + dy, fz, cb, 0, minp, maxp, area, data, p2data)
								end
								stamp_voxel(fx, fy + spire_h + 1, fz, cc, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx + 1, fy + 1, fz, cb, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx + 1, fy + 2, fz, cc, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx, fy + 1, fz + 1, cc, 0, minp, maxp, area, data, p2data)
							elseif fy < 18 and roll < 52 then
								-- Alpine foothills pine
								stamp_pine(fx, fy, fz, 5 + (roll % 3), minp, maxp, area, data, p2data,
									c_pine_bark, c_pine_leaves)
							end
						elseif biome == "canyon" then
							if fy >= 3 and roll < 38 then
								-- Warm amber crystal outcrop on canyon bench
								stamp_voxel(fx, fy + 1, fz, c_blk_amber, 0, minp, maxp, area, data, p2data)
								stamp_voxel(fx, fy + 2, fz, c_cry_amber, 0, minp, maxp, area, data, p2data)
							end
						end
					end
				end
			end
		end

		-- Pass 2C: Badlands Ancient Symmetry Monoliths (3-fold, 4-fold, 6-fold), CELL = 16 with 5-block margin.
		local MCELL = 16
		local mx0 = floor((x0 - 5) / MCELL)
		local mx1 = floor((x1 + 5) / MCELL)
		local mz0 = floor((z0 - 5) / MCELL)
		local mz1 = floor((z1 + 5) / MCELL)
		local mono_cids = buf_mono_cids
		mono_cids.basalt = c_basalt
		mono_cids.moss_stone = c_moss
		mono_cids.slate = c_slate
		mono_cids.lantern = c_lantern
		mono_cids.mosaic_3 = cids.mosaic_3 or c_plaza
		mono_cids.mosaic_4 = cids.mosaic_4 or c_plaza
		mono_cids.mosaic_6 = cids.mosaic_6 or c_plaza
		mono_cids.crystal_cyan = c_cry_cyan
		mono_cids.crystal_block_cyan = c_blk_cyan
		mono_cids.crystal_amber = c_cry_amber
		mono_cids.crystal_block_amber = c_blk_amber
		mono_cids.crystal_purple = c_cry_purple
		mono_cids.crystal_block_purple = c_blk_purple

		for mz = mz0, mz1 do
			for mx = mx0, mx1 do
				local roll = hash2(mx, mz, 163)
				if roll < 56 then
					local fx = mx * MCELL + 4 + (hash2(mx, mz, 173) % 8)
					local fz = mz * MCELL + 4 + (hash2(mx, mz, 181) % 8)
					local fw = M.flat_weight(fx, fz)
					if fw > 0.78 then
						local wh, biome = wild_column(fx, fz)
						if biome == "badlands" then
							local fy = floor(wh * fw + 0.5)
							if fy >= 2 then
								stamp_monolith(fx, fy, fz, roll % 3, minp, maxp, area, data, p2data, mono_cids)
							end
						end
					end
				end
			end
		end
	end
end

return M
