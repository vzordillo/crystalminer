-- Architecture and scenery: what makes each region look like its name (a plaza, a tower, a hall)
-- and the world around them (paths, trees, crystal formations). Pure Lua: returns lists of
-- placements { x, y, z, n } with n a short node name; init.lua turns them into nodes.
--
-- Nothing here is ever placed inside a region's build space or its border ring (tests check
-- this), so decoration never interferes with symmetry copies. Each region keeps a clear
-- entrance on its south side, where /goto puts players.

local D = {}

local WB
local function get_wb()
	if WB then return WB end
	if core then
		if crystalminer and crystalminer.load then
			local ok, mod = pcall(crystalminer.load, "world_builds")
			if ok and mod then WB = mod; return WB end
		end
		WB = dofile(core.get_modpath("crystalminer") .. "/world_builds.lua")
	else
		WB = require("world_builds")
	end
	return WB
end

local function put(out, x, y, z, n, p2) out[#out + 1] = { x = x, y = y, z = z, n = n, p2 = p2 } end

--- Extent of a region's build space: x0..x1, y0..y1, z0..z1 (inclusive) and centre column.
local function extent(r)
	local b = { x0 = r.min[1], x1 = r.min[1] + r.size[1] - 1, y0 = r.min[2], y1 = r.min[2] + r.size[2] - 1,
		z0 = r.min[3], z1 = r.min[3] + r.size[3] - 1 }
	b.cx = math.floor((b.x0 + b.x1) / 2)
	return b
end
D.extent = extent

--- Calls f(x, z, side) for every column of the ring at distance d around the build space.
local function ring(b, d, f)
	for x = b.x0 - d, b.x1 + d do
		f(x, b.z0 - d, "south")
		f(x, b.z1 + d, "north")
	end
	for z = b.z0 - d + 1, b.z1 + d - 1 do
		f(b.x0 - d, z, "west")
		f(b.x1 + d, z, "east")
	end
end

local function in_entrance(b, x, side, half)
	return side == "south" and math.abs(x - b.cx) <= half
end

local function paving(out, b, d0, d1, n)
	for d = d0, d1 do ring(b, d, function(x, z) put(out, x, 0, z, n) end) end
end

local function corners(b, d)
	return { { b.x0 - d, b.z0 - d }, { b.x1 + d, b.z0 - d }, { b.x0 - d, b.z1 + d }, { b.x1 + d, b.z1 + d } }
end

local function lamp_post(out, x, z, h, post)
	put(out, x, 1, z, "slate")
	for y = 2, h do put(out, x, y, z, post or "pillar") end
	put(out, x, h + 1, z, "lamp")
end

local STYLES = {}

-- An open square paved in chequered tiles, a low stone wall and four lamp obelisks.
STYLES.plaza = function(out, b)
	paving(out, b, 2, 4, "plaza")
	ring(b, 5, function(x, z, side)
		if not in_entrance(b, x, side, 3) then put(out, x, 1, z, "stone_brick") end
	end)
	for _, c in ipairs(corners(b, 5)) do lamp_post(out, c[1], c[2], 4) end
end

-- A gravel yard inside a wooden fence, with lamp posts at the corners.
STYLES.yard = function(out, b)
	paving(out, b, 2, 3, "path")
	ring(b, 4, function(x, z, side)
		if not in_entrance(b, x, side, 2) then put(out, x, 1, z, "fence") end
	end)
	for _, c in ipairs(corners(b, 4)) do lamp_post(out, c[1], c[2], 2, "planks") end
end

-- Four slim stepped limestone-and-slate corner spires joined by an airy open stone-and-glass crown.
STYLES.tower = function(out, b)
	paving(out, b, 2, 3, "path")
	ring(b, 4, function(x, z, side)
		if not in_entrance(b, x, side, 2) then put(out, x, 0, z, "slate_tile") end
	end)
	local top = b.y1 + 3
	local corner_defs = {
		{ b.x0 - 3, b.z0 - 3, -1, -1 }, { b.x1 + 3, b.z0 - 3, 1, -1 },
		{ b.x0 - 3, b.z1 + 3, -1, 1 }, { b.x1 + 3, b.z1 + 3, 1, 1 },
	}
	for _, c in ipairs(corner_defs) do
		local cx, cz, sx, sz = c[1], c[2], c[3], c[4]
		-- Outward 2x2 stepped spire footprint (distance 3..4 from build box, well clear of border).
		for _, off in ipairs({ { 0, 0, true }, { sx, 0, false }, { 0, sz, false }, { sx, sz, false } }) do
			local px, pz, inner = cx + off[1], cz + off[2], off[3]
			put(out, px, 1, pz, "slate")
			put(out, px, 2, pz, "slate")
			for y = 3, top do put(out, px, y, pz, inner and "pillar" or "stone_brick") end
			put(out, px, top + 1, pz, "slate")
		end
		-- Tapered 1x1 pinnacle crowned with a glowing cyan crystal finial.
		put(out, cx + sx, top + 2, cz + sz, "stone_brick")
		put(out, cx + sx, top + 3, cz + sz, "stone_brick")
		put(out, cx + sx, top + 4, cz + sz, "crystal_block_cyan")
		put(out, cx + sx, top + 5, cz + sz, "crystal_cyan")
	end
	ring(b, 3, function(x, z)
		local is_corner = (x <= b.x0 - 3 or x >= b.x1 + 3) and (z <= b.z0 - 3 or z >= b.z1 + 3)
		if not is_corner then
			local accent = (x + z) % 4 == 0
			put(out, x, top, z, accent and "slate" or ((x + z) % 2 == 0 and "stone_brick" or "glass"))
			put(out, x, top + 1, z, (x + z) % 2 == 0 and "stone_brick" or "glass")
		end
	end)
end

-- A display case: a stone walk with slate trim around the floating cube and crystal-capped pillars.
STYLES.cube = function(out, b)
	paving(out, b, 2, 2, "stone_brick")
	paving(out, b, 3, 3, "slate_tile")
	for i, c in ipairs(corners(b, 2)) do
		put(out, c[1], 1, c[2], "slate")
		for y = 2, b.y1 do put(out, c[1], y, c[2], "pillar") end
		put(out, c[1], b.y1 + 1, c[2], "slate")
		put(out, c[1], b.y1 + 2, c[2], ({ "crystal_cyan", "crystal_purple", "crystal_pink", "crystal_cyan" })[i])
	end
end

-- An open arcade colonnade with a glass roof: slender piers at wide intervals (every 8 nodes + corners).
STYLES.hall = function(out, b)
	paving(out, b, 2, 2, "plaza")
	ring(b, 3, function(x, z, side)
		put(out, x, 0, z, in_entrance(b, x, side, 2) and "plaza" or "slate_tile")
	end)
	local roof = b.y1 + 2
	ring(b, 2, function(x, z, side)
		local is_corner = (x == b.x0 - 2 or x == b.x1 + 2) and (z == b.z0 - 2 or z == b.z1 + 2)
		local along = (side == "south" or side == "north") and (x - b.x0) or (z - b.z0)
		local span = (side == "south" or side == "north") and (b.x1 - b.x0) or (b.z1 - b.z0)
		local place_pier = is_corner or (along % 8 == 0 and along >= 4 and along <= span - 4)
		if place_pier and not in_entrance(b, x, side, 2) then
			put(out, x, 1, z, "slate")
			for y = 2, roof - 2 do put(out, x, y, z, "pillar") end
			if roof - 1 >= 2 then put(out, x, roof - 1, z, "slate") end
		end
	end)
	for x = b.x0 - 2, b.x1 + 2 do
		for z = b.z0 - 2, b.z1 + 2 do
			local edge = x == b.x0 - 2 or x == b.x1 + 2 or z == b.z0 - 2 or z == b.z1 + 2
			local is_corner = (x == b.x0 - 2 or x == b.x1 + 2) and (z == b.z0 - 2 or z == b.z1 + 2)
			put(out, x, roof, z, is_corner and "slate" or (edge and "stone_brick" or "glass"))
		end
	end
end

-- A limestone-and-slate pavilion wall paired with full-height crystal-capped corner pillars.
STYLES.room = function(out, b)
	paving(out, b, 2, 3, "path")
	ring(b, 4, function(x, z, side)
		if in_entrance(b, x, side, 4) then return end
		local is_corner = (x == b.x0 - 4 or x == b.x1 + 4) and (z == b.z0 - 4 or z == b.z1 + 4)
		if is_corner then return end
		local along = (side == "north" or side == "south") and x or z
		put(out, x, 1, z, "slate")
		for y = 2, 3 do
			local window = along % 4 == 0 or along % 4 == 1
			if not window then put(out, x, y, z, "stone_brick") end
		end
		put(out, x, 4, z, "slate")
	end)
	local top = math.max(b.y1 + 1, 6)
	for i, c in ipairs(corners(b, 4)) do
		put(out, c[1], 1, c[2], "slate")
		for y = 2, top - 1 do put(out, c[1], y, c[2], "pillar") end
		put(out, c[1], top, c[2], "slate")
		put(out, c[1], top + 1, c[2], ({ "crystal_purple", "crystal_cyan", "crystal_purple", "crystal_cyan" })[i])
	end
end

-- A hedge-lined garden with flower beds.
STYLES.garden = function(out, b)
	paving(out, b, 2, 2, "path")
	ring(b, 3, function(x, z, side)
		if not in_entrance(b, x, side, 2) then put(out, x, 1, z, "hedge") end
	end)
	local flowers = { "flower_pink", "flower_blue", "flower_white" }
	for d = 4, 4 do
		ring(b, d, function(x, z, side)
			if (x * 3 + z * 5) % 3 == 0 and not in_entrance(b, x, side, 2) then
				put(out, x, 1, z, flowers[(x * 7 + z * 3) % 3 + 1])
			end
		end)
	end
	for _, c in ipairs(corners(b, 3)) do lamp_post(out, c[1], c[2], 2) end
end

D.STYLES = STYLES

--- Placements for one region from symmetry.region() and its style name.
function D.region(r, style)
	local out = {}
	local f = STYLES[style or "cube"]
	if f then f(out, extent(r)) end
	return out
end

--- How far a style's decoration reaches beyond the build space (for spacing checks).
D.REACH = { plaza = 5, yard = 4, tower = 4, cube = 3, hall = 3, room = 4, garden = 4 }

---------------------------------------------------------------------------- the world around each region

-- Each region is a world of its own, reached by portal (after MolCraft). In front of it, to the
-- south, is the arrival plaza (built by worlds.lua with its signs and portal back), then a gate
-- arch, then a path to the region's entrance. Around it: trees and crystal formations.

D.ISLAND_RADIUS = 68

--- The arrival plaza in front of a region: x0, x1, z0, z1 (inclusive), and where players arrive.
function D.plaza(r)
	local b = extent(r)
	local p = { x0 = b.cx - 7, x1 = b.cx + 7, z0 = b.z0 - 22, z1 = b.z0 - 12 }
	p.arrive = { x = b.cx, z = b.z0 - 15 }
	p.portal = { x = b.cx, z = b.z0 - 20 }
	p.arch_z = b.z0 - 9
	return p
end

local CRYSTAL_COLOURS = { "cyan", "purple", "pink", "amber", "emerald" }
local ORE_COLOURS = { "cyan", "purple", "amber", "emerald" }
local ORE_FOR = {
	cyan = "crystal_ore_cyan",
	purple = "crystal_ore_purple",
	pink = "crystal_ore_purple",
	amber = "crystal_ore_amber",
	emerald = "crystal_ore_emerald",
}
local CARDINAL_DIRS = {
	{ key = "n", dx = 0,  dz = 1,  tx = 1, tz = 0, face = 0 },
	{ key = "s", dx = 0,  dz = -1, tx = 1, tz = 0, face = 2 },
	{ key = "e", dx = 1,  dz = 0,  tx = 0, tz = 1, face = 1 },
	{ key = "w", dx = -1, dz = 0,  tx = 0, tz = 1, face = 3 },
}
local POND_SLOTS = {
	{ -24, 56 }, { 24, 56 }, { -24, -56 }, { 24, -56 },
	{ -56, 24 }, { 56, 24 }, { -56, -24 }, { 56, -24 },
}

--- Landscape for one region: approach path, world perimeter ring, cardinal continent roads /
--- overlook belvederes, themed world builds, mineral pond, multi-species trees, crystals, boulders,
--- garden lamps, and wildflowers. Pure Lua & 100% deterministic.
function D.island(r, style, area_id)
	local out = {}
	local placed = {}
	local island_meta, meta_seen = {}, {}
	local function set_node(x, y, z, n, p2, overwrite)
		local k = x .. "," .. y .. "," .. z
		local existing = placed[k]
		if existing then
			if overwrite then
				out[existing] = { x = x, y = y, z = z, n = n, p2 = p2 }
			end
			return
		end
		local idx = #out + 1
		out[idx] = { x = x, y = y, z = z, n = n, p2 = p2 }
		placed[k] = idx
	end
	local function add_meta(x, y, z, n, p2, fields)
		local k = x .. "," .. y .. "," .. z
		if meta_seen[k] then return end
		meta_seen[k] = true
		island_meta[#island_meta + 1] = { x = x, y = y, z = z, n = n, p2 = p2, fields = fields }
	end
	local function put_ore(x, y, z, ore_name)
		set_node(x, y, z, ore_name)
		add_meta(x, y, z, ore_name, 0, {
			interact = "geode_lab",
			infotext = "Crystal Ore Vein (click to inspect mineral)",
		})
	end

	local b = extent(r)
	local reach = D.REACH[style or "cube"] or 5
	local plaza = D.plaza(r)
	local cz = math.floor((b.z0 + b.z1) / 2)
	local wb_mod = get_wb()
	local id = area_id or wb_mod.resolve(b)
	local wb = id and wb_mod.build(id, b, reach, plaza) or nil
	local grid = id and wb_mod.grid_info(id) or nil
	local gcx = grid and grid.gcx or b.cx
	local gcz = grid and grid.gcz or cz
	local adj = grid and grid.adj or {}
	local R = D.ISLAND_RADIUS
	local r_ring = ((b.x1 - b.x0) >= 30) and 45 or 41

	-- Keep-out areas: region+architecture, arrival plaza, approach corridor, and themed builds.
	local keep = {
		{ b.x0 - reach - 3, b.x1 + reach + 3, b.z0 - reach - 3, b.z1 + reach + 3 },
		{ plaza.x0 - 3, plaza.x1 + 3, plaza.z0 - 3, plaza.z1 + 3 },
		{ b.cx - 7, b.cx + 7, plaza.z0, b.z0 },
	}
	if wb then
		for _, k in ipairs(wb.keep or {}) do keep[#keep + 1] = k end
		for _, p in ipairs(wb.placements or {}) do set_node(p.x, p.y, p.z, p.n, p.p2) end
		for _, m in ipairs(wb.meta or {}) do add_meta(m.x, m.y, m.z, m.n, m.p2, m.fields) end
	end

	local function blocked(x, z, r2)
		for _, k in ipairs(keep) do
			if x >= k[1] - r2 and x <= k[2] + r2 and z >= k[3] - r2 and z <= k[4] + r2 then return true end
		end
		return false
	end

	-- The path from the arrival plaza to the paving around the region.
	for z = plaza.z1 + 1, b.z0 - reach - 1 do
		for x = b.cx - 1, b.cx + 1 do set_node(x, 0, z, "path") end
	end
	-- Short east y=0 stepping path linking arrival plaza (between sign wall & NE lamp) to waystone plinth.
	for x = plaza.x1 + 1, b.cx + 10 do set_node(x, 0, plaza.z1 - 1, "path") end
	-- South y=0 connector linking arrival plaza south edge to the perimeter ring path.
	for z = gcz - r_ring, plaza.z0 - 1 do
		for x = gcx - 2, gcx + 2 do
			local n = (math.abs(x - gcx) == 2) and "slate_tile" or (x == gcx and "plaza" or "path")
			set_node(x, 0, z, n)
		end
	end
	keep[#keep + 1] = { gcx - 3, gcx + 3, gcz - r_ring - 1, plaza.z0 }

	-- Continuous 3-wide World Perimeter Ring Path around (gcx, gcz) at radius r_ring (y = 0 only).
	for d = r_ring - 1, r_ring + 1 do
		local n = (d == r_ring) and "path" or "slate_tile"
		for x = gcx - d, gcx + d do
			if not blocked(x, gcz - d, 0) then set_node(x, 0, gcz - d, n) end
			if not blocked(x, gcz + d, 0) then set_node(x, 0, gcz + d, n) end
		end
		for z = gcz - d + 1, gcz + d - 1 do
			if not blocked(gcx - d, z, 0) then set_node(gcx - d, 0, z, n) end
			if not blocked(gcx + d, z, 0) then set_node(gcx + d, 0, z, n) end
		end
	end

	-- Deterministic PRNG per region so every world builds identically every time.
	local seed = (b.cx * 73856093 + b.z0 * 19349663) % 2147483648
	local function rnd(n)
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed % n
	end

	-- Cardinal Continent Road Connectors (where an adjacent world exists in the 5x5 grid)
	-- and scenic Crystal Overlook Belvederes (on dead-end outer continent edges).
	local roads, belvederes = 0, 0
	for dir_idx, dir in ipairs(CARDINAL_DIRS) do
		local function at(d, t)
			return gcx + dir.dx * d + dir.tx * t, gcz + dir.dz * d + dir.tz * t
		end
		local function reserve_band(d0, d1, t0, t1)
			local x0, z0 = at(d0, t0)
			local x1, z1 = at(d1, t1)
			keep[#keep + 1] = { math.min(x0, x1), math.max(x0, x1), math.min(z0, z1), math.max(z0, z1) }
		end
		if adj[dir.key] then
			roads = roads + 1
			-- Width 5: 3-wide plaza/path center + slate_tile curbs straight from r_ring to +-68.
			for d = r_ring, R do
				for t = -2, 2 do
					local x, z = at(d, t)
					local n = (math.abs(t) == 2) and "slate_tile" or (t == 0 and "plaza" or "path")
					set_node(x, 0, z, n, nil, true)
				end
			end
			-- Clean y=0 walkway spur inward from r_ring on sides without a blocking pavilion.
			for d = r_ring - 1, 18, -1 do
				local cx0, cz0 = at(d, 0)
				if blocked(cx0, cz0, 0) then break end
				for t = -1, 1 do
					local x, z = at(d, t)
					if not blocked(x, z, 0) then set_node(x, 0, z, t == 0 and "plaza" or "path") end
				end
			end
			-- Lantern pairs every 14 blocks (at d = 66 and d = 52; aligns with mapgen avenues).
			for _, ld in ipairs({ R - 2, R - 16 }) do
				if ld >= r_ring + 2 then
					for _, lt in ipairs({ -3, 3 }) do
						local lx, lz = at(ld, lt)
						if not blocked(lx, lz, 0) then
							set_node(lx, 1, lz, "slate")
							set_node(lx, 2, lz, "pillar")
							set_node(lx, 3, lz, "pillar")
							set_node(lx, 4, lz, "lantern")
						end
					end
				end
			end
			reserve_band(r_ring - 1, R, -4, 4)
		else
			belvederes = belvederes + 1
			local bcol = ORE_COLOURS[(dir_idx + rnd(4)) % 4 + 1]
			-- Short 5-wide promenade from r_ring to the belvedere deck.
			for d = r_ring, 55 do
				for t = -2, 2 do
					local x, z = at(d, t)
					local n = (math.abs(t) == 2) and "slate_tile" or (t == 0 and "plaza" or "path")
					set_node(x, 0, z, n, nil, true)
				end
			end
			-- Grand 13x11 Crystal Overlook Belvedere Terrace (d = 56..66, t = -6..6).
			for d = 56, 66 do
				for t = -6, 6 do
					local x, z = at(d, t)
					local outer = (d == 56 or d == 66 or math.abs(t) == 6)
					local border = (d == 57 or d == 65 or math.abs(t) == 5)
					local floor_n = outer and "slate_tile"
						or (border and "granite" or ((d + t) % 2 == 0 and "plaza" or "sandstone"))
					set_node(x, 0, z, floor_n, nil, true)
					if d == 66 and math.abs(t) >= 2 then
						set_node(x, 1, z, math.abs(t) == 6 and "marble" or "limestone_raw")
					elseif d >= 61 and d <= 65 and math.abs(t) == 6 then
						set_node(x, 1, z, "limestone_raw")
					end
				end
			end
			-- Open center viewing embrasure granite threshold at d = 66, t = -1..1.
			for t = -1, 1 do
				local x, z = at(66, t)
				set_node(x, 0, z, "granite", nil, true)
			end
			-- Twin stepped Crystal Beacon Pillars (height 6 <= b.y1 + 10 = 11).
			for _, side in ipairs({ -5, 5 }) do
				local px, pz = at(65, side)
				set_node(px, 1, pz, "basalt")
				set_node(px, 2, pz, "pillar")
				set_node(px, 3, pz, "pillar")
				put_ore(px, 4, pz, "crystal_ore_" .. bcol)
				set_node(px, 5, pz, "crystal_block_" .. bcol)
				set_node(px, 6, pz, "crystal_" .. bcol)
				local lx, lz = at(57, side)
				set_node(lx, 1, lz, "slate")
				set_node(lx, 2, lz, "pillar")
				set_node(lx, 3, lz, "pillar")
				set_node(lx, 4, lz, "lantern")
			end
			-- Viewing benches facing outward toward the wild continent vista + garden accents.
			for _, bt in ipairs({ -4, -3, 3, 4 }) do
				local bx, bz = at(61, bt)
				set_node(bx, 1, bz, "bench", dir.face)
			end
			for _, at_t in ipairs({ -4, 4 }) do
				local ax, az = at(58, at_t)
				set_node(ax, 1, az, "topiary")
			end
			for _, ft in ipairs({ -3, 3 }) do
				local fx, fz = at(58, ft)
				set_node(fx, 1, fz, ft < 0 and "flower_blue" or "flower_pink")
			end
			reserve_band(r_ring - 1, R, -7, 7)
		end
	end

	local function on_ring(x, z, r2)
		local adx, adz = math.abs(x - gcx), math.abs(z - gcz)
		return (math.abs(adx - r_ring) <= 1 + r2 and adz <= r_ring + 1 + r2)
			or (math.abs(adz - r_ring) <= 1 + r2 and adx <= r_ring + 1 + r2)
	end

	local taken = {}
	local function free(x, z, r2)
		if blocked(x, z, r2 + 1) or on_ring(x, z, r2) then return false end
		for dx = -r2 - 1, r2 + 1 do
			for dz = -r2 - 1, r2 + 1 do
				if taken[(x + dx) .. "," .. (z + dz)] then return false end
			end
		end
		return true
	end
	local function claim(x, z, r2)
		for dx = -r2, r2 do
			for dz = -r2, r2 do taken[(x + dx) .. "," .. (z + dz)] = true end
		end
	end

	-- Deterministic scenic mineral pond (water_tile over gravel_mineral bed, rimmed with sandstone & flowers).
	local ponds = 0
	local flower_kinds = { "flower_pink", "flower_blue", "flower_white" }
	local slot_start = rnd(#POND_SLOTS) + 1
	for i = 0, #POND_SLOTS - 1 do
		local slot = POND_SLOTS[(slot_start + i - 1) % #POND_SLOTS + 1]
		local px, pz = gcx + slot[1], gcz + slot[2]
		if free(px, pz, 5) then
			claim(px, pz, 5)
			ponds = 1
			for dx = -4, 4 do
				for dz = -3, 3 do
					local d2 = (dx * dx) / 10 + (dz * dz) / 5
					local x, z = px + dx, pz + dz
					if d2 <= 1.0 then
						set_node(x, 0, z, "gravel_mineral", nil, true)
						set_node(x, 1, z, "water_tile")
					elseif d2 <= 1.9 then
						set_node(x, 0, z, "sandstone", nil, true)
						if (dx == -3 and dz == -2) or (dx == 3 and dz == 2) then
							set_node(x, 1, z, "moss_stone")
						elseif dx == 4 and dz == 0 then
							set_node(x, 1, z, "slate")
							set_node(x, 2, z, "pillar")
							set_node(x, 3, z, "lantern")
						else
							set_node(x, 1, z, "sandstone")
						end
					elseif d2 <= 2.6 and (dx + dz) % 2 == 0 then
						set_node(x, 1, z, flower_kinds[(math.abs(dx * 3 + dz * 5) % 3) + 1])
					end
				end
			end
			break
		end
	end

	-- Multi-species forests (oak + tall tapered conifers, up to 38) and richer crystal outcrops
	-- (all 5 colors with crystal_ore_* bases, up to 40) inside R = 68 (foliage <= gcx/gcz +- 67).
	local span = R - 3 -- 65 -> canopy r2=2 stays strictly inside +-67 (within R=68 and R_flat=70).
	local trees, oaks, pines, formations = 0, 0, 0, 0
	for _ = 1, 4500 do
		if trees >= 38 and formations >= 40 then break end
		local x, z = gcx - span + rnd(2 * span + 1), gcz - span + rnd(2 * span + 1)
		local kind = rnd(3)
		if kind == 0 and trees < 38 and free(x, z, 2) then
			claim(x, z, 2)
			trees = trees + 1
			if trees % 2 == 1 then
				-- Classic rounded oak tree (bark + leaves).
				oaks = oaks + 1
				local h = 2 + rnd(5)
				for y = 1, h do set_node(x, y, z, "bark") end
				local top_dy = h >= 5 and 3 or 2
				for dx = -2, 2 do
					for dz = -2, 2 do
						for dy = 0, top_dy do
							local r2 = dx * dx + dz * dz + (dy - 1) * (dy - 1) * 2
							local lim = dy == 3 and 2 or 5
							if r2 <= lim and not (dx == 0 and dz == 0 and dy == 0) then
								set_node(x + dx, h + dy, z + dz, "leaves")
							end
						end
					end
				end
			else
				-- Tall tapered conifer (pine_bark + pine_leaves, total height 7..9 <= b.y1 + 10 = 11).
				pines = pines + 1
				local h = 5 + rnd(3)
				for y = 1, h do set_node(x, y, z, "pine_bark") end
				local tiers = {
					{ dy = -3, lim = 4 },
					{ dy = -2, lim = 2 },
					{ dy = -1, lim = 1 },
					{ dy = 0,  lim = 1 },
				}
				for _, t in ipairs(tiers) do
					local ty = h + t.dy
					if ty >= 2 then
						for dx = -2, 2 do
							for dz = -2, 2 do
								if dx * dx + dz * dz <= t.lim and not (dx == 0 and dz == 0) then
									set_node(x + dx, ty, z + dz, "pine_leaves")
								end
							end
						end
					end
				end
				set_node(x, h + 1, z, "pine_leaves")
				set_node(x, h + 2, z, "pine_leaves")
			end
		elseif kind > 0 and formations < 40 and free(x, z, 1) then
			claim(x, z, 1)
			formations = formations + 1
			-- Ensure first 5 outcrops cover all 5 crystal colors deterministically.
			local colour = formations <= 5 and CRYSTAL_COLOURS[formations] or CRYSTAL_COLOURS[rnd(5) + 1]
			local ore = ORE_FOR[colour]
			if rnd(2) == 0 then
				local h = 2 + rnd(3)
				put_ore(x, 1, z, ore)
				for y = 2, h do set_node(x, y, z, "crystal_block_" .. colour) end
				set_node(x, h + 1, z, "crystal_" .. colour)
				if rnd(2) == 0 then
					set_node(x + 1, 1, z, "crystal_block_" .. colour)
					set_node(x + 1, 2, z, "crystal_" .. colour)
				else
					set_node(x + 1, 1, z, "crystal_" .. colour)
				end
				if rnd(2) == 0 then set_node(x, 1, z + 1, "crystal_" .. colour) end
			else
				put_ore(x, 1, z, ore)
				set_node(x, 2, z, "crystal_" .. colour)
				if rnd(2) == 0 then set_node(x + 1, 1, z, "crystal_" .. colour) end
				if rnd(3) == 0 then set_node(x - 1, 1, z, "crystal_" .. colour) end
			end
		end
	end

	-- Scattered moss_stone boulders (up to 16) and garden lamp posts (up to 10).
	local boulders, lamps = 0, 0
	for _ = 1, 450 do
		if boulders >= 16 and lamps >= 10 then break end
		local x, z = gcx - span + rnd(2 * span + 1), gcz - span + rnd(2 * span + 1)
		if lamps < 10 and rnd(3) == 0 and free(x, z, 3) then
			claim(x, z, 2)
			lamps = lamps + 1
			set_node(x, 1, z, "slate")
			set_node(x, 2, z, "pillar")
			set_node(x, 3, z, "lantern")
		elseif boulders < 16 and free(x, z, 1) then
			claim(x, z, 1)
			boulders = boulders + 1
			set_node(x, 1, z, "moss_stone")
			if rnd(2) == 0 then set_node(x + 1, 1, z, rnd(2) == 0 and "granite" or "moss_stone") end
			if rnd(3) == 0 then set_node(x, 2, z, "moss_stone") end
		end
	end

	-- Wildflowers (up to 75).
	local flowers = 0
	for _ = 1, 900 do
		if flowers >= 75 then break end
		local x, z = gcx - span + rnd(2 * span + 1), gcz - span + rnd(2 * span + 1)
		if free(x, z, 0) then
			claim(x, z, 0)
			flowers = flowers + 1
			set_node(x, 1, z, flower_kinds[rnd(3) + 1])
		end
	end

	return out, {
		trees = trees,
		oaks = oaks,
		pines = pines,
		formations = formations,
		flowers = flowers,
		boulders = boulders,
		lamps = lamps,
		ponds = ponds,
		roads = roads,
		belvederes = belvederes,
		signs = wb and wb.signs or {},
		lecterns = wb and wb.lecterns or {},
		meta = island_meta,
	}
end

--- Signs, lecterns, and interactive node metadata (including waystones & crystal_ore_* veins)
--- for a region's themed world builds and landscape (applied by worlds.lua).
function D.world_extras(r, style, area_id)
	local _, stats = D.island(r, style, area_id)
	return {
		signs = stats.signs,
		lecterns = stats.lecterns,
		meta = stats.meta,
	}
end

return D
