-- Pure Lua layout, architectural plan, zone metadata, waypoints, and 180°-symmetric
-- hedge maze generator for the four Museum Campus wings.
--
-- Contains zero Luanti (`core`) calls so tests/test_campus.lua can verify every box,
-- symmetry invariant, maze BFS path, NPC clearance, lectern book_id, and sign offline.

local CL = {}

local FACE = { n = 0, e = 1, s = 2, w = 3 }
CL.FACE = FACE

-- Exact emerged/cleared bounding boxes for the four campus wings (579 mapblocks total).
-- Zero overlap with lobby.lua Forecourt (Z = -67..90, X = -60..60), all 6 exhibit rooms
-- + LEGACY_BOXES, and all 23 symmetry worlds.
CL.BOXES = {
	{ id = "campus_south", min = { -62, -1, -122 }, size = { 125, 22, 55 } },  -- X=-62..62, Y=-1..20, Z=-122..-68
	{ id = "campus_west",  min = { -128, -1, -70 }, size = { 66, 22, 161 } },  -- X=-128..-63, Y=-1..20, Z=-70..90
	{ id = "campus_east",  min = { 63, -1, -70 },   size = { 66, 26, 161 } },  -- X=63..128, Y=-1..24, Z=-70..90
	{ id = "campus_north", min = { -66, -1, 91 },   size = { 133, 20, 52 } },  -- X=-66..66, Y=-1..18, Z=91..142
}

-- Outdoor HUD zone metadata (specific landmarks listed before encompassing wing lawns).
CL.ZONES = {
	{ id = "bragg_pool",      name = "Bragg Reflecting Pool",           min = { -24, -106 }, max = { 24, -74 } },
	{ id = "south_park",      name = "South Grand Symmetry Park",       min = { -62, -122 }, max = { 62, -68 } },
	{ id = "cafe_lattice",    name = "Café Lattice",                    min = { -94, -32 },  max = { -70, -8 } },
	{ id = "hedge_maze",      name = "Two-Fold Hedge Maze",             min = { -118, 8 },   max = { -84, 42 } },
	{ id = "crystal_gazebo",  name = "Hexagonal Crystal Gazebo",        min = { -82, 16 },   max = { -68, 30 } },
	{ id = "amphitheatre",    name = "Symmetry Amphitheatre",           min = { -120, 54 },  max = { -72, 88 } },
	{ id = "bravais_orchard", name = "Bravais Orchard & Chess Pavilion", min = { -126, -68 }, max = { -70, -35 } },
	{ id = "bravais_park",    name = "West Bravais Park",               min = { -128, -70 }, max = { -63, 90 } },
	{ id = "hauy_courtyard",  name = "Haüy Cleavage Courtyard",         min = { 70, -68 },   max = { 126, -36 } },
	{ id = "royal_library",   name = "Royal Crystallographic Library",  min = { 72, -34 },   max = { 108, 4 } },
	{ id = "observatory",     name = "X-Ray Diffraction Observatory",   min = { 74, 22 },    max = { 114, 62 } },
	{ id = "sundial_terrace", name = "Astronomer's Sundial Terrace",    min = { 74, 64 },    max = { 126, 88 } },
	{ id = "east_campus",     name = "East Campus Gardens",             min = { 63, -70 },   max = { 128, 90 } },
	{ id = "north_promenade", name = "North Crystal Promenade",         min = { -66, 91 },   max = { 66, 142 } },
}

-- Campus and Foyer Help Desk /goto waypoints (Luanti look_horizontal radians).
CL.WAYPOINTS = {
	park         = { id = "park",         label = "South Grand Symmetry Park",      pos = { x = 0,   y = 1, z = -74 }, yaw = math.pi },
	cafe         = { id = "cafe",         label = "Café Lattice",                   pos = { x = -74, y = 1, z = -20 }, yaw = math.pi / 2 },
	library      = { id = "library",      label = "Royal Crystallographic Library", pos = { x = 76,  y = 1, z = -16 }, yaw = 3 * math.pi / 2 },
	observatory  = { id = "observatory",  label = "X-Ray Diffraction Observatory",  pos = { x = 94,  y = 1, z = 28 },  yaw = 0 },
	amphitheatre = { id = "amphitheatre", label = "Symmetry Amphitheatre",          pos = { x = -96, y = 1, z = 66 },  yaw = math.pi },
	promenade    = { id = "promenade",    label = "North Crystal Promenade",        pos = { x = 0,   y = 1, z = 100 }, yaw = 0 },
	help_desk    = { id = "help_desk",    label = "Foyer Help & AI Support Desk",   pos = { x = 16,  y = 1, z = -46 }, yaw = math.pi },
}

CL.WAYPOINT_ORDER = { "park", "cafe", "library", "observatory", "amphitheatre", "promenade", "help_desk" }

-- Canonical 14-book catalog IDs (must stay in sync with library_books.lua).
CL.BOOK_CATALOG = {
	museum_primer = true,
	chirality_hands = true,
	symmetry_cheat_sheet = true,
	timeline_footnotes = true,
	space_groups_guide = true,
	portal_field_guide = true,
	space_groups_230 = true,
	pentagon_tile_tragedy = true,
	bragg_dinner_table = true,
	mirror_inversion_riddles = true,
	hauy_dropped_calcite = true,
	shechtman_impossible_spot = true,
	xray_invisible_atoms = true,
	field_guide_habits = true,
}

-- All 10 campus NPC spawn coordinates that must stay strictly unobstructed (air at y & y+1, solid at y-1).
CL.NPC_SPOTS = {
	{ id = "flora",         name = "Gardener Flora",           x = 16,  y = 1, z = -86 },
	{ id = "barnaby",       name = "Lost Tourist Barnaby",     x = -18, y = 1, z = -86 },
	{ id = "matteo",        name = "Barista Matteo",           x = -92, y = 1, z = -20 },
	{ id = "sam",           name = "PhD Student Sam",          x = -78, y = 1, z = -16 },
	{ id = "clara",         name = "Archivist Clara",          x = 86,  y = 1, z = -15 },
	{ id = "owen",          name = "Quiet Reader Owen",        x = 80,  y = 7, z = -15 },
	{ id = "astrid",        name = "Astronomer Astrid",        x = 94,  y = 1, z = 34 },
	{ id = "tessa",         name = "Maze Wanderer Tessa",      x = -99, y = 1, z = 25 },
	{ id = "prof_symmetry", name = "Orator Prof. Symmetry",    x = -96, y = 2, z = 60 },
	{ id = "renee",         name = "Sculptor Renée",           x = 0,   y = 1, z = 108 },
}

-- Geometric reference constants used by both builders and tests.
CL.PARTERRES = {
	west = { cx = -37, cz = -90, half = 11 },
	east = { cx = 37,  cz = -90, half = 11 },
}

CL.BRAGG_POOL = {
	cx = 0, cz = -90, rx = 13, rz = 9, spout_r = 6,
}

CL.MAZE_SPEC = {
	cx = -101,
	cz = 25,
	radius = 17,
	entrances = {
		{ id = "north", x = -101, z = 42 },
		{ id = "south", x = -101, z = 8 },
		{ id = "east",  x = -84,  z = 25 },
		{ id = "west",  x = -118, z = 25 },
	},
}

CL.SIDE_DOORS = {
	{ side = "west", x = -60, z0 = -17, z1 = -16 },
	{ side = "east", x = 60,  z0 = -17, z1 = -16 },
}

CL.OBSERVATORY = {
	cx = 94, cz = 42, radius = 16,
}

---------------------------------------------------------------------------- helpers

local function vkey(x, y, z)
	return x .. "," .. y .. "," .. z
end

local function in_box(box, x, y, z)
	return x >= box.min[1] and x < box.min[1] + box.size[1]
		and y >= box.min[2] and y < box.min[2] + box.size[2]
		and z >= box.min[3] and z < box.min[3] + box.size[3]
end
CL.in_box = in_box

function CL.in_campus(x, y, z)
	for _, b in ipairs(CL.BOXES) do
		if in_box(b, x, y, z) then return b.id end
	end
	return nil
end

function CL.zone_at(x, z)
	for _, zone in ipairs(CL.ZONES) do
		if x >= zone.min[1] and x <= zone.max[1] and z >= zone.min[2] and z <= zone.max[2] then
			return zone
		end
	end
	return nil
end

---------------------------------------------------------------------------- 180°-symmetric hedge maze

-- Logical 11x11 cell grid (gx, gz in -5..5) mapped onto dx, dz in -17..17:
--   cell 0 spans {-1, 0, 1} (width 3); cell k > 0 spans {3k, 3k + 1} (width 2);
--   cell -k spans {-3k - 1, -3k} (exact negation!).
--   Walls sit at {-17, -14, -11, -8, -5, -2, 2, 5, 8, 11, 14, 17}.
local function cell_span(g)
	if g == 0 then return -1, 1 end
	if g > 0 then return 3 * g, 3 * g + 1 end
	return 3 * g - 1, 3 * g
end

local function wall_coord(a, b)
	local lo, hi = math.min(a, b), math.max(a, b)
	if hi >= 1 then return 3 * hi - 1 end -- between 0&1 -> 2; 1&2 -> 5; ...
	return 3 * lo + 1                      -- between -1&0 -> -2; -2&-1 -> -5; ...
end

-- Deterministic LCG for reproducible maze generation across LuaJIT builds.
local function make_rng(seed)
	local s = seed % 2147483647
	if s <= 0 then s = 1 end
	return function(n)
		s = (s * 48271) % 2147483647
		return (s % n) + 1
	end
end

local function edge_key(x1, z1, x2, z2)
	if x1 > x2 or (x1 == x2 and z1 > z2) then
		x1, z1, x2, z2 = x2, z2, x1, z1
	end
	return x1 .. "," .. z1 .. ":" .. x2 .. "," .. z2
end

--- Generates the 35x35 (dx, dz in -17..17) 2-fold (180° rotational) Hedge Maze grid.
-- Returns { walls = table[dx][dz] -> bool, courtyard = function(dx, dz) -> bool, spec = CL.MAZE_SPEC }.
function CL.generate_maze()
	local R = CL.MAZE_SPEC.radius
	local grid = {}
	for dx = -R, R do
		grid[dx] = {}
		for dz = -R, R do
			grid[dx][dz] = true
		end
	end

	-- Carve every logical cell interior.
	for gx = -5, 5 do
		local x0, x1 = cell_span(gx)
		for gz = -5, 5 do
			local z0, z1 = cell_span(gz)
			for dx = x0, x1 do
				for dz = z0, z1 do
					grid[dx][dz] = false
				end
			end
		end
	end

	-- Open central 9x9 courtyard (|gx| <= 1 and |gz| <= 1 -> dx, dz in -4..4).
	for dx = -4, 4 do
		for dz = -4, 4 do
			grid[dx][dz] = false
		end
	end

	local opened = {}
	local function open_passage(x1, z1, x2, z2)
		opened[edge_key(x1, z1, x2, z2)] = true
		opened[edge_key(-x1, -z1, -x2, -z2)] = true
		if x1 == x2 then
			local x0, xhi = cell_span(x1)
			local wz = wall_coord(z1, z2)
			for dx = x0, xhi do
				grid[dx][wz] = false
				grid[-dx][-wz] = false
			end
		else
			local z0, zhi = cell_span(z1)
			local wx = wall_coord(x1, x2)
			for dz = z0, zhi do
				grid[wx][dz] = false
				grid[-wx][-dz] = false
			end
		end
	end

	-- Mark central courtyard visited; seed paired DFS from (1, 2) <-> (1, 1) and its 180° twin (-1, -2) <-> (-1, -1).
	-- Using an off-axis portal breaks 4-fold and mirror symmetry while preserving exact 180° rotation.
	local visited = {}
	local outer_vis = {}
	local function is_vis(gx, gz) return visited[gx .. "," .. gz] == true end
	local function mark(gx, gz, is_outer)
		visited[gx .. "," .. gz] = true
		if is_outer then outer_vis[#outer_vis + 1] = { gx, gz } end
	end

	for gx = -1, 1 do
		for gz = -1, 1 do mark(gx, gz, false) end
	end

	open_passage(1, 1, 1, 2)
	mark(1, 2, true)
	mark(-1, -2, true)

	local rng = make_rng(20260417)
	local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	local stack = { { 1, 2 } }

	local function unvisited_nbrs(cx, cz)
		local nbrs = {}
		for _, d in ipairs(dirs) do
			local nx, nz = cx + d[1], cz + d[2]
			if nx >= -5 and nx <= 5 and nz >= -5 and nz <= 5 and not is_vis(nx, nz) then
				nbrs[#nbrs + 1] = { nx, nz }
			end
		end
		return nbrs
	end

	while true do
		if #stack == 0 then
			-- Resume from any visited outer cell (either twin branch) that borders an unvisited cell,
			-- guaranteeing a 100% connected 180°-symmetric spanning tree over all outer cells.
			local resumed = false
			for _, cell in ipairs(outer_vis) do
				local nbrs = unvisited_nbrs(cell[1], cell[2])
				if #nbrs > 0 then
					local pick = nbrs[rng(#nbrs)]
					open_passage(cell[1], cell[2], pick[1], pick[2])
					mark(pick[1], pick[2], true)
					mark(-pick[1], -pick[2], true)
					stack[#stack + 1] = pick
					resumed = true
					break
				end
			end
			if not resumed then break end
		else
			local cur = stack[#stack]
			local nbrs = unvisited_nbrs(cur[1], cur[2])
			if #nbrs > 0 then
				local pick = nbrs[rng(#nbrs)]
				open_passage(cur[1], cur[2], pick[1], pick[2])
				mark(pick[1], pick[2], true)
				mark(-pick[1], -pick[2], true)
				stack[#stack + 1] = pick
			else
				stack[#stack] = nil
			end
		end
	end

	-- Add a few symmetric paired cross-passages so visitors enjoy alternative routes without losing C2 character.
	local extras = {
		{ { 3, 2 }, { 3, 3 } },
		{ { -4, 1 }, { -3, 1 } },
		{ { 2, -4 }, { 3, -4 } },
	}
	for _, pair in ipairs(extras) do
		open_passage(pair[1][1], pair[1][2], pair[2][1], pair[2][2])
	end

	-- Open the 4 cardinal 3-wide outer entrances at dx in -1..1 / dz in -1..1.
	for t = -1, 1 do
		grid[t][R] = false
		grid[t][-R] = false
		grid[R][t] = false
		grid[-R][t] = false
	end

	return {
		walls = grid,
		radius = R,
		spec = CL.MAZE_SPEC,
		opened = opened,
	}
end

---------------------------------------------------------------------------- architectural builders

local function make_writer()
	local map = {}
	local post_map = {}
	local meta_map = {}
	local doors = {}
	local lecterns = {}
	local signs = {}

	local function full_name(name)
		if name == "air" or name:find(":", 1, true) then return name end
		return "crystalminer:" .. name
	end

	local function put(target, x, y, z, name, p2)
		local k = vkey(x, y, z)
		if name == "air" then
			target[k] = nil
		else
			target[k] = { x = x, y = y, z = z, name = full_name(name), p2 = p2 or 0 }
		end
	end

	local W = {}
	function W.set(x, y, z, name, p2) put(map, x, y, z, name, p2) end
	function W.get(x, y, z) return map[vkey(x, y, z)] end
	function W.post(x, y, z, name, p2) put(post_map, x, y, z, name, p2) end

	function W.meta(x, y, z, fields)
		local k = vkey(x, y, z)
		local entry = meta_map[k]
		if not entry then
			entry = { pos = { x = x, y = y, z = z }, fields = {} }
			meta_map[k] = entry
		end
		for fk, fv in pairs(fields) do entry.fields[fk] = fv end
	end

	function W.fill(x0, x1, y0, y1, z0, z1, name, p2)
		for x = x0, x1 do
			for y = y0, y1 do
				for z = z0, z1 do
					put(map, x, y, z, name, p2)
				end
			end
		end
	end

	function W.clear(x0, x1, y0, y1, z0, z1)
		for x = x0, x1 do
			for y = y0, y1 do
				for z = z0, z1 do
					map[vkey(x, y, z)] = nil
				end
			end
		end
	end

	function W.door(x, y, z, along, mirror, where)
		-- Record both the closed door placement and placeholder nodes in the layout grid
		-- so tests inspecting the grid see solid closed doors (never air).
		local p2 = (along == "z" and 1 or 0) + (mirror and 2 or 0)
		doors[#doors + 1] = {
			pos = { x = x, y = y, z = z },
			along = along,
			open = false,
			mirror = mirror == true,
			where = where or "campus",
		}
		local target = where == "museum_side" and post_map or map
		put(target, x, y, z, "door_bottom", p2)
		put(target, x, y + 1, z, "door_top", p2)
	end

	function W.lectern(x, y, z, face, book_id, title)
		local p2 = FACE[face] or 0
		put(map, x, y, z, "lectern", p2)
		lecterns[#lecterns + 1] = {
			pos = { x = x, y = y, z = z },
			p2 = p2,
			book_id = book_id,
			title = title,
			infotext = "Read book: " .. title .. " (right-click or punch)",
		}
	end

	function W.sign_wall(x, y, z, dir, format, text, where, dy, opts)
		signs[#signs + 1] = {
			kind = "on_wall",
			pos = { x = x, y = y, z = z },
			dir = dir,
			format = format,
			text = text,
			dy = dy,
			opts = opts,
			where = where,
		}
	end

	function W.sign_place(x, y, z, dir, format, text, where, opts)
		signs[#signs + 1] = {
			kind = "place",
			pos = { x = x, y = y, z = z },
			dir = dir,
			format = format,
			text = text,
			opts = opts,
			where = where,
		}
	end

	-- Compact campus oak tree (canopy dx, dz in -2..2, height h + 3).
	function W.tree(tx, tz, h)
		h = h or 4
		for y = 1, h do put(map, tx, y, tz, "bark") end
		local top_dy = h >= 5 and 3 or 2
		for dx = -2, 2 do
			for dz = -2, 2 do
				for dy = 0, top_dy do
					local r2 = dx * dx + dz * dz + (dy - 1) * (dy - 1) * 2
					if r2 <= (dy == 3 and 2 or 5) and not (dx == 0 and dz == 0 and dy == 0) then
						put(map, tx + dx, h + dy, tz + dz, "leaves")
					end
				end
			end
		end
	end

	-- Tapered conifer pine tree (canopy dx, dz in -2..2, height h + 4).
	function W.pine_tree(tx, tz, h)
		h = h or 4
		for y = 1, h + 1 do put(map, tx, y, tz, "pine_bark") end
		for dx = -2, 2 do
			for dz = -2, 2 do
				local m = math.abs(dx) + math.abs(dz)
				if m <= 3 and not (dx == 0 and dz == 0) then
					put(map, tx + dx, h - 1, tz + dz, "pine_leaves")
				end
				if m <= 2 and not (dx == 0 and dz == 0) then
					put(map, tx + dx, h, tz + dz, "pine_leaves")
				end
				if m <= 2 and not (dx == 0 and dz == 0) then
					put(map, tx + dx, h + 1, tz + dz, "pine_leaves")
				end
				if m <= 1 then
					put(map, tx + dx, h + 2, tz + dz, "pine_leaves")
				end
			end
		end
		put(map, tx, h + 3, tz, "pine_leaves")
	end

	-- Outdoor specimen vitrine (marble plinth + glass display case + glowing crystal cluster).
	function W.vitrine(x, z, crystal_kind, specimen, label)
		put(map, x, 1, z, "marble")
		put(map, x, 2, z, "display_case")
		put(map, x, 3, z, "crystal_" .. crystal_kind)
		W.meta(x, 2, z, {
			interact = "specimen",
			specimen = specimen,
			infotext = "Specimen Vitrine: " .. label .. " (click for mineral card)",
		})
	end

	-- Freestanding 3-wide architectural plaque stele (100% solid backing left-to-right).
	function W.stele(x, z, dir, text, where)
		local perp = (dir == "n" or dir == "s") and { 1, 0 } or { 0, 1 }
		for d = -1, 1 do
			local sx, sz = x + perp[1] * d, z + perp[2] * d
			put(map, sx, 1, sz, "slate")
			put(map, sx, 2, sz, "stone_brick")
			put(map, sx, 3, sz, "marble")
		end
		W.sign_wall(x, 1.9, z, dir, "plaque", text, where)
	end

	-- Lantern bollard (slate pedestal + warm lantern).
	function W.bollard(x, z)
		put(map, x, 1, z, "slate")
		put(map, x, 2, z, "lantern")
	end

	-- Bistro table + 4 chairs centered at (cx, y, cz) over a rug box x0..x1, z0..z1.
	function W.bistro_set(cx, y, cz, rug_name, x0, x1, z0, z1)
		for x = x0, x1 do
			for z = z0, z1 do
				put(map, x, y, z, rug_name)
			end
		end
		put(map, cx, y, cz, "table")
		put(map, cx - 1, y, cz, "chair_node", FACE.e)
		put(map, cx + 1, y, cz, "chair_node", FACE.w)
		put(map, cx, y, cz - 1, "chair_node", FACE.n)
		put(map, cx, y, cz + 1, "chair_node", FACE.s)
	end

	-- Study desk (table + 2 flanking chairs on a 5x3 rug).
	function W.study_desk(cx, y, cz, rug_name)
		for x = cx - 2, cx + 2 do
			for z = cz - 1, cz + 1 do
				put(map, x, y, z, rug_name)
			end
		end
		put(map, cx, y, cz, "table")
		put(map, cx - 1, y, cz, "chair_node", FACE.e)
		put(map, cx + 1, y, cz, "chair_node", FACE.w)
	end

	function W.finalize()
		local nodes, post_nodes, meta_nodes = {}, {}, {}
		for _, v in pairs(map) do nodes[#nodes + 1] = v end
		for _, v in pairs(post_map) do post_nodes[#post_nodes + 1] = v end
		for _, v in pairs(meta_map) do meta_nodes[#meta_nodes + 1] = v end
		local function cmp(a, b)
			if a.z ~= b.z then return a.z < b.z end
			if a.y ~= b.y then return a.y < b.y end
			return a.x < b.x
		end
		local function cmp_meta(a, b)
			if a.pos.z ~= b.pos.z then return a.pos.z < b.pos.z end
			if a.pos.y ~= b.pos.y then return a.pos.y < b.pos.y end
			return a.pos.x < b.pos.x
		end
		table.sort(nodes, cmp)
		table.sort(post_nodes, cmp)
		table.sort(meta_nodes, cmp_meta)
		return {
			nodes = nodes,
			post_nodes = post_nodes,
			node_map = map,
			post_map = post_map,
			meta_nodes = meta_nodes,
			meta_map = meta_map,
			doors = doors,
			lecterns = lecterns,
			signs = signs,
		}
	end

	return W
end

---------------------------------------------------------------------------- 0. Perimeter Boulevard & Museum Side Doors

local function build_perimeter_and_side_doors(W)
	-- West Boulevard: X = -66..-63, Z = -69..96 (100% inside campus_west + campus_north).
	for z = -69, 96 do
		W.set(-66, 0, z, "slate_tile")
		W.set(-65, 0, z, "plaza")
		W.set(-64, 0, z, "plaza")
		W.set(-63, 0, z, "slate_tile")
	end
	-- East Boulevard: X = 63..66, Z = -69..96 (100% inside campus_east + campus_north).
	for z = -69, 96 do
		W.set(63, 0, z, "slate_tile")
		W.set(64, 0, z, "plaza")
		W.set(65, 0, z, "plaza")
		W.set(66, 0, z, "slate_tile")
	end
	-- South Cross-Boulevard linking Forecourt/South Park to West & East Boulevards: Z = -70..-68.
	for x = -65, 65 do
		W.set(x, 0, -70, "slate_tile")
		W.set(x, 0, -69, "plaza")
		W.set(x, 0, -68, "plaza")
	end
	-- North Cross-Boulevard linking North Promenade to West & East Boulevards: Z = 93..96.
	for x = -65, 65 do
		W.set(x, 0, 93, "slate_tile")
		W.set(x, 0, 94, "plaza")
		W.set(x, 0, 95, "plaza")
		W.set(x, 0, 96, "slate_tile")
	end
	-- Boulevard lantern bollards along outer curbs (kept clear of wing approach paths).
	for _, z in ipairs({ -58, -42, -26, -8, 10, 34, 52, 72, 88 }) do
		W.bollard(-66, z)
		W.bollard(66, z)
	end
	-- Forecourt seam bridge (Z = -67, X = -5..4) connecting lobby Forecourt (Z=-66) to South Park (Z=-68).
	W.post(-5, 0, -67, "slate_tile")
	for x = -4, 3 do W.post(x, 0, -67, "plaza") end
	W.post(4, 0, -67, "slate_tile")

	-- Gallery 1 closed double side doors (x = -60 and x = 60, z = -17..-16).
	-- Closed door_bottom/door_top + roof_glass transom (y=3) + stone_brick (y=4) + slate header (y=5..6)
	-- keeps selftest.lua museum_shell_gaps() == 0!
	for _, sd in ipairs(CL.SIDE_DOORS) do
		local wx = sd.x
		local out_dir = sd.side == "west" and -1 or 1
		W.door(wx, 1, sd.z0, "z", false, "museum_side")
		W.door(wx, 1, sd.z1, "z", true, "museum_side")
		for z = sd.z0, sd.z1 do
			W.post(wx, 3, z, "roof_glass")
			W.post(wx, 4, z, "stone_brick")
		end
		for y = 1, 4 do
			W.post(wx, y, sd.z0 - 1, "slate_pillar")
			W.post(wx, y, sd.z1 + 1, "slate_pillar")
		end
		for z = sd.z0 - 2, sd.z1 + 2 do
			W.post(wx, 5, z, "slate")
			W.post(wx, 6, z, "slate")
		end
		-- Paved threshold apron connecting outer wall (x = ±60) across x = ±61..±62 into the boulevard (x = ±63).
		for step = 1, 2 do
			local ax = wx + out_dir * step
			W.post(ax, 0, sd.z0 - 1, "slate_tile")
			W.post(ax, 0, sd.z0, "plaza")
			W.post(ax, 0, sd.z1, "plaza")
			W.post(ax, 0, sd.z1 + 1, "slate_tile")
		end
		W.set(wx + out_dir * 3, 0, sd.z0, "plaza")
		W.set(wx + out_dir * 3, 0, sd.z1, "plaza")
	end

	W.sign_wall(-60, 5.5, -16.5, "w", "banner", "# MUSEUM WEST DOOR\nGallery 1 · Four kinds of symmetry", "west side door exterior")
	W.sign_wall(-60, 5.5, -16.5, "e", "banner", "# WEST CAMPUS\nBravais Park · Café Lattice · Hedge Maze", "west side door interior")
	W.sign_wall(60, 5.5, -16.5, "e", "banner", "# MUSEUM EAST DOOR\nGallery 1 · Four kinds of symmetry", "east side door exterior")
	W.sign_wall(60, 5.5, -16.5, "w", "banner", "# EAST CAMPUS\nRoyal Library · X-Ray Observatory", "east side door interior")
end

---------------------------------------------------------------------------- 1. South Grand Symmetry Park & Bragg Pool

-- Exact 23x23 4mm (D4) square parterre garden centered at (cx, cz), half = 11.
-- Every placement depends ONLY on (a = max(|dx|,|dz|), b = min(|dx|,|dz|)), guaranteeing
-- exact 8-fold 4mm symmetry for all nodes and param2 values.
local function build_parterre_4mm(W, cx, cz, half, crystal_colour)
	for dx = -half, half do
		for dz = -half, half do
			local a = math.max(math.abs(dx), math.abs(dz))
			local b = math.min(math.abs(dx), math.abs(dz))
			local x, z = cx + dx, cz + dz

			-- Ground (y = 0)
			if a == half then
				W.set(x, 0, z, b <= 1 and "plaza" or "slate_tile")
			elseif a <= 1 then
				W.set(x, 0, z, "mosaic_4")
			elseif a == 2 or b == 0 then
				W.set(x, 0, z, "plaza")
			elseif b == 1 or a == 5 then
				W.set(x, 0, z, "path")
			end

			-- Above-ground plantings & symmetry ornaments (y >= 1)
			if a == 0 and b == 0 then
				W.set(x, 1, z, "marble")
				W.set(x, 2, z, "crystal_block_" .. crystal_colour)
				W.set(x, 3, z, "crystal_" .. crystal_colour)
			elseif a == half and b == 2 then
				W.set(x, 1, z, "slate")
				W.set(x, 2, z, "lantern")
			elseif a == half - 1 and b >= 2 then
				W.set(x, 1, z, "hedge")
			elseif (a == 9 and b == 9) or (a == 3 and b == 3) then
				W.set(x, 1, z, "topiary")
			elseif (a == 8 and b >= 3 and b <= 5) or (a == 7 and b == 3) then
				W.set(x, 1, z, "hedge")
			elseif a == 7 and b == 7 then
				W.set(x, 1, z, "flower_blue")
			elseif a == 8 and b == 6 then
				W.set(x, 1, z, "flower_white")
			elseif a == 6 and b == 4 then
				W.set(x, 1, z, "flower_pink")
			end
		end
	end
end

local function build_south_park(W)
	-- Central Forecourt-to-Grand-Plaza walk (Z = -73..-68).
	for z = -73, -68 do
		W.set(-5, 0, z, "slate_tile")
		for x = -4, 3 do W.set(x, 0, z, "plaza") end
		W.set(4, 0, z, "slate_tile")
	end

	-- Grand Plaza (X = -24..24, Z = -106..-74), mm2 symmetric around (0, -90).
	for x = -24, 24 do
		for z = -106, -74 do
			local edge = x == -24 or x == 24 or z == -106 or z == -74
			W.set(x, 0, z, edge and "slate_tile" or "plaza")
		end
	end
	-- Open plaza thresholds into the cardinal walks.
	for x = -3, 3 do
		W.set(x, 0, -74, "plaza")
		W.set(x, 0, -106, "plaza")
	end
	for z = -91, -89 do
		W.set(-24, 0, z, "plaza")
		W.set(24, 0, z, "plaza")
		W.set(-25, 0, z, "plaza")
		W.set(25, 0, z, "plaza")
	end

	-- Bragg Reflecting Pool: X = -13..13, Z = -99..-81 (27x19 mm2 basin, center (0, -90)).
	local P = CL.BRAGG_POOL
	local pcx, pcz, rx, rz, sr = P.cx, P.cz, P.rx, P.rz, P.spout_r
	for dx = -rx, rx do
		for dz = -rz, rz do
			local x, z = pcx + dx, pcz + dz
			local adx, adz = math.abs(dx), math.abs(dz)
			local on_rim = adx == rx or adz == rz
			-- Basin bed at y = 0: slate_tile with exact 4mm mosaic_4 cross/diamond in central square
			-- and mm2 mosaic_4 lines along cardinal axes.
			local is_mosaic = (dx == 0 or dz == 0)
				or (adx <= sr and adz <= sr and (adx + adz == sr or adx == adz))
			W.set(x, 0, z, (not on_rim and is_mosaic) and "mosaic_4" or "slate_tile")
			if on_rim then
				W.set(x, 1, z, "marble")
				if adx == rx and adz == rz then
					W.set(x, 2, z, "lantern")
				end
			else
				W.set(x, 1, z, "water_tile")
			end
		end
	end

	-- Central 4mm crystal obelisk at (0, -90), rising to y = 10.
	local obelisk_meta = {
		interact = "specimen",
		specimen = "fluorite",
		infotext = "Crystal Monument: Bragg Obelisk (click for mineral card)",
	}
	for dx = -1, 1 do
		for dz = -1, 1 do
			local x, z = pcx + dx, pcz + dz
			W.set(x, 1, z, "marble")
			if math.abs(dx) + math.abs(dz) <= 1 then
				W.set(x, 2, z, "marble")
			else
				W.set(x, 2, z, "crystal_block_amber")
				W.meta(x, 2, z, obelisk_meta)
			end
		end
	end
	W.set(pcx, 3, pcz, "marble")
	W.meta(pcx, 3, pcz, obelisk_meta)
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		W.set(pcx + d[1], 3, pcz + d[2], "crystal_block_cyan")
		W.meta(pcx + d[1], 3, pcz + d[2], obelisk_meta)
		W.set(pcx + d[1], 4, pcz + d[2], "crystal_amber")
		W.meta(pcx + d[1], 4, pcz + d[2], obelisk_meta)
	end
	for y = 4, 6 do
		W.set(pcx, y, pcz, "crystal_block_cyan")
		W.meta(pcx, y, pcz, obelisk_meta)
	end
	W.set(pcx, 7, pcz, "crystal_block_amber")
	W.set(pcx, 8, pcz, "crystal_block_amber")
	W.set(pcx, 9, pcz, "marble")
	W.set(pcx, 10, pcz, "crystal_amber")

	-- 4 cardinal spout pillars at exact equal radius 6 from (0, -90) -> exact 4mm symmetry.
	for _, d in ipairs({ { sr, 0 }, { -sr, 0 }, { 0, sr }, { 0, -sr } }) do
		local sx, sz = pcx + d[1], pcz + d[2]
		W.set(sx, 1, sz, "marble")
		W.set(sx, 2, sz, "pillar")
		W.set(sx, 3, sz, "crystal_block_cyan")
		W.set(sx, 4, sz, "crystal_cyan")
	end

	-- Grand Plaza benches (placed well clear of Flora (16,1,-86) and Barnaby (-18,1,-86)).
	for _, z in ipairs({ -96, -95, -94 }) do
		W.set(-22, 1, z, "bench", FACE.e)
		W.set(22, 1, z, "bench", FACE.w)
	end
	for _, x in ipairs({ -9, -8, -7, 7, 8, 9 }) do
		W.set(x, 1, -76, "bench", FACE.s)
		W.set(x, 1, -104, "bench", FACE.n)
	end
	-- Plaza corner topiaries and lanterns.
	for _, sx in ipairs({ -23, 23 }) do
		for _, sz in ipairs({ -105, -75 }) do
			W.set(sx, 1, sz, "topiary")
		end
	end
	for _, sx in ipairs({ -16, 16 }) do
		for _, sz in ipairs({ -105, -75 }) do
			W.bollard(sx, sz)
		end
	end

	-- Exact 23x23 4mm West and East Parterre Gardens (X=-48..-26 & 26..48, Z=-101..-79).
	build_parterre_4mm(W, CL.PARTERRES.west.cx, CL.PARTERRES.west.cz, CL.PARTERRES.west.half, "emerald")
	build_parterre_4mm(W, CL.PARTERRES.east.cx, CL.PARTERRES.east.cz, CL.PARTERRES.east.half, "amber")

	-- Paths connecting parterre north/south entries to the South Cross-Boulevard and lawn walks.
	for _, cx in ipairs({ CL.PARTERRES.west.cx, CL.PARTERRES.east.cx }) do
		for z = -78, -71 do
			for dx = -1, 1 do W.set(cx + dx, 0, z, "path") end
		end
		for z = -108, -102 do
			for dx = -1, 1 do W.set(cx + dx, 0, z, "path") end
		end
	end

	-- South Promenade walk through the South Gateway Arch all the way to Z = -122 (connecting to town_south).
	for z = -122, -107 do
		W.set(-4, 0, z, "slate_tile")
		for x = -3, 3 do W.set(x, 0, z, "plaza") end
		W.set(4, 0, z, "slate_tile")
	end

	-- Diagonal stone walkways linking the parterre south walks smoothly into town_south's
	-- west/east canal bridges (X = ±64, Z = -123) and outward toward town_sw / town_se.
	for _, sign in ipairs({ -1, 1 }) do
		for t = 0, 14 do
			local z = -108 - t
			local cx = sign * math.floor(37 + t * 23 / 14 + 0.5)
			for dx = -2, 2 do
				local x = cx + dx
				if x >= -62 and x <= 62 then
					W.set(x, 0, z, (math.abs(dx) == 2) and "slate_tile" or "plaza")
				end
			end
		end
		-- East/West side walks outside the 23x23 parterres heading toward town_sw & town_se.
		for x_abs = 49, 62 do
			local x = sign * x_abs
			W.set(x, 0, -92, "slate_tile")
			for z = -91, -89 do W.set(x, 0, z, "plaza") end
			W.set(x, 0, -88, "slate_tile")
		end
		-- Formal lantern & topiary avenues flanking the South Promenade and Forecourt lawns.
		for _, lz in ipairs({ -119, -110 }) do
			W.bollard(sign * 7, lz)
			W.set(sign * 9, 1, lz, "topiary")
		end
		for _, fx in ipairs({ 10, 18 }) do
			W.set(sign * fx, 1, -72, "topiary")
			W.bollard(sign * (fx + 4), -72)
		end
		-- Formal wildflower borders along the south forecourt lawns (strictly outside 4mm parterres).
		local fls = { "flower_white", "flower_blue", "flower_pink" }
		for i, x_abs in ipairs({ 12, 14, 16, 18, 20, 22 }) do
			W.set(sign * x_abs, 1, -111, fls[(i % 3) + 1])
			W.set(sign * x_abs, 1, -119, fls[((i + 1) % 3) + 1])
		end
		for i, z in ipairs({ -105, -101, -97, -83, -79, -75 }) do
			W.set(sign * 52, 1, z, fls[(i % 3) + 1])
			if z == -101 or z == -79 then W.set(sign * 54, 1, z, "topiary") end
		end
	end

	-- South Gateway Arch at Z = -115..-113, X = -6..6 (open 7-wide portal X = -3..3, y = 1..5).
	for x = -6, 6 do
		for z = -115, -113 do
			local pier = x <= -4 or x >= 4
			for y = 1, 9 do
				if pier then
					local mat = (y == 1 or y == 6 or y == 9) and "slate" or "stone_brick"
					W.set(x, y, z, mat)
				elseif y >= 6 then
					local mat = (y == 6 or y == 9) and "slate" or "stone_brick"
					W.set(x, y, z, mat)
				end
			end
			W.set(x, 10, z, "copper_roof")
		end
	end
	for _, px in ipairs({ -6, 6 }) do
		W.set(px, 1, -116, "slate")
		W.set(px, 2, -116, "lantern")
		W.set(px, 1, -112, "slate")
		W.set(px, 2, -112, "lantern")
	end
	W.sign_wall(0, 7.5, -115, "s", "banner", "# MUSEUM CAMPUS SOUTH PARK\nBragg Reflecting Pool · 4mm Parterres", "south gateway outer")
	W.sign_wall(0, 7.5, -113, "n", "banner", "# GRAND SYMMETRY PARK\nSouth Gateway · Return north to the Museum", "south gateway inner")

	-- Plaques (outside the 23x23 parterres and clear of Flora, Barnaby, and /goto park).
	W.stele(0, -78, "n",
		"# Bragg Reflecting Pool\n2d sin(angle) = n wavelengths · Ask Flora nearby",
		"bragg pool plaque")
	W.stele(0, -102, "s",
		"# Grand Symmetry Park\nTwin 4mm parterres · Eight symmetries keep them whole",
		"south park symmetry plaque")
	W.stele(-33, -77, "n",
		"# Emerald Parterre (4mm)\n23x23 square · Four mirrors and a 90° turn",
		"west parterre plaque")
	W.stele(33, -77, "n",
		"# Amber Parterre (4mm)\n23x23 square · Eight symmetries around one spire",
		"east parterre plaque")

	-- Perimeter shade trees & lawns (strictly inside X=-60..60, Z=-120..-70 and clear of diagonal walks).
	for _, t in ipairs({
		{ -30, -117, 4 }, { -16, -116, 5 }, { 16, -116, 5 }, { 30, -117, 4 },
		{ -56, -104, 4 }, { -56, -77, 4 },  { 56, -104, 4 }, { 56, -77, 4 },
	}) do
		W.tree(t[1], t[2], t[3])
	end
	for _, p in ipairs({
		{ -44, -106, 4 }, { 44, -106, 4 }, { -56, -96, 4 }, { 56, -96, 4 },
		{ -56, -84, 4 },  { 56, -84, 4 },  { -26, -73, 4 }, { 26, -73, 4 },
	}) do
		W.pine_tree(p[1], p[2], p[3])
	end
end

---------------------------------------------------------------------------- 2. West Bravais Park

local function build_cafe_lattice(W)
	-- Walkable open-air pergola pavilion: X = -94..-70, Z = -32..-8.
	for x = -94, -70 do
		for z = -32, -8 do
			local edge = x == -94 or x == -70 or z == -32 or z == -8
			W.set(x, 0, z, edge and "slate_tile" or "mosaic_2")
		end
	end
	-- Open paved entrance thresholds on east, north, and south.
	for z = -22, -18 do W.set(-70, 0, z, "plaza") end
	for x = -80, -76 do
		W.set(x, 0, -8, "plaza")
		W.set(x, 0, -32, "plaza")
	end
	-- Approach walk from West Boulevard (X = -69..-66, Z = -22..-18).
	for x = -69, -66 do
		W.set(x, 0, -22, "slate_tile")
		for z = -21, -19 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -18, "slate_tile")
	end

	-- Perimeter brick_warm + wood_beam piers and west espresso back wall.
	local pier_x = { -94, -88, -82, -76, -70 }
	local pier_z = { -32, -26, -23, -17, -14, -8 }
	for _, px in ipairs(pier_x) do
		for _, pz in ipairs({ -32, -8 }) do
			for y = 1, 5 do W.set(px, y, pz, y == 1 and "stone_brick" or "brick_warm") end
		end
	end
	for _, pz in ipairs(pier_z) do
		for _, px in ipairs({ -94, -70 }) do
			for y = 1, 5 do W.set(px, y, pz, y == 1 and "stone_brick" or "brick_warm") end
		end
	end
	-- Solid west espresso back wall (x = -94, z = -26..-14) with recessed chalkboards.
	for z = -26, -14 do
		for y = 1, 5 do W.set(-94, y, z, y == 1 and "stone_brick" or "brick_warm") end
	end
	for z = -22, -18 do
		W.set(-94, 2, z, "chalkboard")
		W.set(-94, 3, z, "chalkboard")
		W.meta(-94, 2, z, { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" })
		W.meta(-94, 3, z, { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" })
	end
	-- Low decorative brick waist wall along outer west wing segments.
	for z = -31, -27 do
		W.set(-94, 1, z, "brick_warm")
		W.set(-94, 2, z, "wood_beam")
	end
	for z = -13, -9 do
		W.set(-94, 1, z, "brick_warm")
		W.set(-94, 2, z, "wood_beam")
	end
	-- Coffee & crystallography side shelves along the west wings (clear of Matteo at (-92,1,-20)).
	local cafe_shelf_meta = {
		book_id = "portal_field_guide",
		shelf_name = "Café Reading Shelf",
		infotext = "Bookshelf: Café Reading Shelf (click to read)",
	}
	for _, z in ipairs({ -28, -27, -13, -12 }) do
		W.set(-93, 1, z, "bookshelf")
		W.set(-93, 2, z, "bookshelf")
		W.meta(-93, 1, z, cafe_shelf_meta)
		W.meta(-93, 2, z, cafe_shelf_meta)
	end

	-- Open-air timber & roof_glass pergola roof at y = 6, with fascia lintel at y = 5 on east entrance.
	for z = -23, -17 do W.set(-70, 5, z, "wood_beam") end
	for x = -94, -70 do
		for z = -32, -8 do
			local beam = x == -94 or x == -70 or z == -32 or z == -8
				or (x - (-94)) % 4 == 0 or (z - (-32)) % 4 == 0
			W.set(x, 6, z, beam and "wood_beam" or "roof_glass")
		end
	end
	-- Hanging pergola lanterns (y = 5, safely overhead).
	for _, lx in ipairs({ -88, -82, -76 }) do
		for _, lz in ipairs({ -28, -20, -12 }) do
			W.set(lx, 5, lz, "lantern")
		end
	end

	-- Espresso bar counter at x = -91, z = -23..-17 facing east (Matteo stands behind at (-92, 1, -20)).
	local cafe_bar_meta = {
		interact = "cafe_menu",
		infotext = "Café Lattice Bar: 14 Bravais Espresso Menu (click)",
	}
	for z = -23, -17 do
		W.set(-91, 1, z, "cafe_counter", FACE.e)
		W.meta(-91, 1, z, cafe_bar_meta)
	end

	-- 4 Bistro table+chair sets on rugs STRICTLY within x = -84..-80 and x = -76..-72,
	-- leaving Barista Matteo (-92,1,-20), PhD Student Sam (-78,1,-16), and /goto cafe (-74,1,-20) air/air!
	W.bistro_set(-82, 1, -12, "rug_amber", -84, -80, -14, -10)
	W.bistro_set(-82, 1, -28, "rug_teal",  -84, -80, -30, -26)
	W.bistro_set(-74, 1, -12, "rug_teal",  -76, -72, -14, -10)
	W.bistro_set(-74, 1, -28, "rug_amber", -76, -72, -30, -26)

	-- Entrance topiaries.
	W.set(-69, 1, -23, "topiary")
	W.set(-69, 1, -17, "topiary")

	-- Signs (banner + concise menu plaque on brick fascia above the chalkboards).
	W.sign_wall(-70, 5.5, -20, "e", "banner", "# Café Lattice\n14 Bravais espresso blends · Click counter to order", "cafe lattice banner")
	W.sign_wall(-94, 4.5, -20, "e", "plaque",
		"# Café Lattice Menu\nNo 5-fold pastries · Click the counter to order",
		"cafe lattice menu")
end

local function build_hedge_maze(W)
	local maze = CL.generate_maze()
	local cx, cz, R = maze.spec.cx, maze.spec.cz, maze.radius
	local walls = maze.walls

	for dx = -R, R do
		for dz = -R, R do
			local x, z = cx + dx, cz + dz
			local in_court = math.abs(dx) <= 3 and math.abs(dz) <= 3
			if in_court then
				W.set(x, 0, z, "mosaic_2")
			elseif not walls[dx][dz] then
				W.set(x, 0, z, "path")
			else
				W.set(x, 1, z, "hedge")
				W.set(x, 2, z, "hedge")
			end
		end
	end

	-- Exact 180°-symmetric corner lantern posts on the outer corners and courtyard corners.
	for _, s in ipairs({ { R, R }, { -R, -R }, { R, -R }, { -R, R } }) do
		W.set(cx + s[1], 1, cz + s[2], "slate")
		W.set(cx + s[1], 2, cz + s[2], "slate")
		W.set(cx + s[1], 3, cz + s[2], "lantern")
	end
	for _, s in ipairs({ { 3, 3 }, { -3, -3 }, { 3, -3 }, { -3, 3 } }) do
		W.set(cx + s[1], 1, cz + s[2], "slate")
		W.set(cx + s[1], 2, cz + s[2], "lantern")
	end

	-- 4 cardinal entrance timer-start beacons preserving exact 180° rotational symmetry around (-101, 25):
	-- North (-99, 42) <-> South (-103, 8); East (-84, 23) <-> West (-118, 27).
	local maze_start_meta = {
		interact = "maze_start",
		infotext = "2-Fold Maze Timer Start (click to race!)",
	}
	for _, bpos in ipairs({
		{ cx + 2, cz + R }, { cx - 2, cz - R },
		{ cx + R, cz - 2 }, { cx - R, cz + 2 },
	}) do
		W.set(bpos[1], 1, bpos[2], "slate")
		W.set(bpos[1], 2, bpos[2], "crystal_block_amber")
		W.set(bpos[1], 3, bpos[2], "crystal_amber")
		W.meta(bpos[1], 2, bpos[2], maze_start_meta)
		W.meta(bpos[1], 3, bpos[2], maze_start_meta)
	end

	-- Central emerald crystal at exact symmetry center (-101, 1, 25);
	-- Maze Wanderer Tessa stands 2 blocks east at (-99, 1, 25) (strictly air/air).
	W.set(cx, 1, cz, "crystal_emerald")
	W.meta(cx, 1, cz, {
		interact = "maze_finish",
		infotext = "Maze Centre Emerald (click to finish timed run!)",
	})

	-- Paved perimeter path connecting all 4 cardinal maze entrances.
	for x = cx - R - 2, cx + R + 1 do
		W.set(x, 0, cz - R - 2, "path")
		W.set(x, 0, cz + R + 2, "path")
	end
	for z = cz - R - 2, cz + R + 2 do
		W.set(cx - R - 2, 0, z, "path")
	end
	for t = -1, 1 do
		W.set(cx + t, 0, cz - R - 1, "path")
		W.set(cx + t, 0, cz + R + 1, "path")
		W.set(cx - R - 1, 0, cz + t, "path")
		W.set(cx + R + 1, 0, cz + t, "path")
	end

	-- Maze plaque JUST OUTSIDE the east entrance so the 35x35 maze keeps exact 180° symmetry.
	W.stele(-83, 21, "e",
		"# Two-Fold Hedge Maze\nExact 180° symmetry · Click a beacon to race",
		"hedge maze plaque")
end

local function build_crystal_gazebo(W)
	-- Hexagonal Crystal Gazebo centered at (-75, 23), X = -82..-68, Z = 16..30.
	local cx, cz = -75, 23
	for dx = -6, 6 do
		for dz = -5, 5 do
			local adx, adz = math.abs(dx), math.abs(dz)
			if adx + 2 * adz <= 12 then
				local rim = adx == 6 or adz == 5 or adx + 2 * adz >= 11
				W.set(cx + dx, 0, cz + dz, rim and "slate_tile" or "mosaic_6")
			end
		end
	end
	-- Open approach paths East (to West Boulevard) and West (to Hedge Maze east gate).
	for x = -68, -66 do
		for z = 22, 24 do W.set(x, 0, z, "plaza") end
	end
	for x = -83, -81 do
		for z = 24, 26 do W.set(x, 0, z, "plaza") end
	end

	-- 6 pillar columns at hexagonal vertices around (-75, 23).
	local cols = { { 6, 0 }, { -6, 0 }, { 3, 5 }, { -3, 5 }, { 3, -5 }, { -3, -5 } }
	for _, c in ipairs(cols) do
		W.set(cx + c[1], 1, cz + c[2], "slate")
		for y = 2, 5 do W.set(cx + c[1], y, cz + c[2], "pillar") end
	end
	-- Hanging lanterns at y = 5 under eaves.
	for _, c in ipairs({ { 3, 4 }, { -3, 4 }, { 3, -4 }, { -3, -4 } }) do
		W.set(cx + c[1], 5, cz + c[2], "lantern")
	end

	-- Stepped conical copper_roof dome (y = 6..10) + cyan crystal finial.
	local tiers = {
		{ y = 6,  mx = 6, mz = 5, lim = 12 },
		{ y = 7,  mx = 5, mz = 4, lim = 10 },
		{ y = 8,  mx = 4, mz = 3, lim = 8 },
		{ y = 9,  mx = 2, mz = 2, lim = 5 },
		{ y = 10, mx = 1, mz = 1, lim = 2 },
	}
	for _, t in ipairs(tiers) do
		for dx = -t.mx, t.mx do
			for dz = -t.mz, t.mz do
				if math.abs(dx) + 2 * math.abs(dz) <= t.lim then
					W.set(cx + dx, t.y, cz + dz, "copper_roof")
				end
			end
		end
	end
	W.set(cx, 11, cz, "crystal_block_cyan")
	W.set(cx, 12, cz, "crystal_cyan")

	-- Interior benches along north and south edges (clear of east-west stroll path).
	for dx = -1, 1 do
		W.set(cx + dx, 1, cz + 4, "bench", FACE.s)
		W.set(cx + dx, 1, cz - 4, "bench", FACE.n)
	end

	W.stele(cx, cz - 7, "s",
		"# Hexagonal Gazebo\nPeriodic lattices allow 6-fold; cube grids stair-step",
		"crystal gazebo plaque")
end

local function build_amphitheatre(W)
	-- Symmetry Amphitheatre: X = -120..-72, Z = 54..88, stage center (-96, 60), orchestra (-96, 66).
	local cx = -96

	-- Raised stage deck (X = -104..-88, Z = 56..63, y = 1), with flanking stairs up from y = 0.
	for x = -104, -88 do
		for z = 56, 63 do
			W.set(x, 0, z, "stone_brick")
			local trim = x == -104 or x == -88 or z == 56 or z == 63
			W.set(x, 1, z, trim and "slate_tile" or "marble")
		end
	end
	-- Stage mosaic centerpiece under Prof. Symmetry (-96, 2, 60).
	for dx = -1, 1 do
		for dz = -1, 1 do W.set(cx + dx, 1, 60 + dz, "mosaic_4") end
	end
	-- Stage back colonnade & chalkboard backdrop along Z = 56.
	for _, px in ipairs({ -104, -100, -92, -88 }) do
		for y = 2, 7 do W.set(px, y, 56, "pillar") end
	end
	for x = -98, -94 do
		W.set(x, 2, 56, "wood_beam")
		W.set(x, 3, 56, "chalkboard")
		W.set(x, 4, 56, "chalkboard")
		W.set(x, 5, 56, "wood_beam")
		W.meta(x, 3, 56, { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" })
		W.meta(x, 4, 56, { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" })
	end
	for x = -104, -88 do
		W.set(x, 7, 56, "stone_brick")
		W.set(x, 8, 56, "stone_brick")
		W.set(x, 9, 56, "copper_roof")
	end
	W.set(-104, 2, 63, "lantern")
	W.set(-88, 2, 63, "lantern")

	-- Stage lectern at (-96, 2, 62) (2 blocks north of Prof. Symmetry at (-96, 2, 60)).
	W.lectern(-96, 2, 62, "n", "field_guide_habits", "Field Guide to Crystal Habits")

	-- Stage console (slate pedestal at (-93, 2, 60) + cyan crystal console at (-93, 3..4, 60)),
	-- well clear of Prof. Symmetry (-96, 2, 60) and stage lectern (-96, 2, 62).
	local stage_meta = {
		interact = "stage_demo",
		infotext = "Amphitheatre Stage Console (click for live 3D symmetry demo)",
	}
	W.set(-93, 2, 60, "slate")
	W.set(-93, 3, 60, "crystal_block_cyan")
	W.set(-93, 4, 60, "crystal_cyan")
	W.meta(-93, 3, 60, stage_meta)
	W.meta(-93, 4, 60, stage_meta)

	-- Orchestra floor (X = -106..-86, Z = 64..73) — /goto amphitheatre sits at (-96, 1, 66).
	for x = -106, -86 do
		for z = 64, 73 do
			local dx, dz = x - cx, z - 66
			local r = math.sqrt(dx * dx + dz * dz)
			if r <= 9.5 then
				W.set(x, 0, z, r <= 3.5 and "mosaic_2" or "plaza")
			end
		end
	end

	-- Semi-circular stepped marble/stone_brick seating tiers (dz >= 0, r = 9..22, y = 1..5).
	for x = -119, -73 do
		for z = 66, 88 do
			local dx, dz = x - cx, z - 66
			local r = math.sqrt(dx * dx + dz * dz)
			local is_aisle = (math.abs(dx) <= 1) or (dz <= 2)
			if r >= 9 and r <= 22.5 then
				W.set(x, 0, z, "stone_brick")
				local tier = 0
				if r < 11.5 then tier = 1
				elseif r < 14.0 then tier = 2
				elseif r < 16.5 then tier = 3
				elseif r < 19.0 then tier = 4
				elseif r <= 21.5 then tier = 5
				else tier = 6
				end
				if dz <= 2 and r <= 22.5 then
					-- Open east and west orchestra entrances at ground level.
					W.set(x, 0, z, "plaza")
				elseif tier == 6 then
					-- Outer back parapet wall (except central north walkway aisle).
					if math.abs(dx) > 1 then
						for y = 1, 6 do W.set(x, y, z, y == 6 and "marble" or "stone_brick") end
					else
						for y = 1, 5 do W.set(x, y, z, "stone_brick") end
					end
				else
					for y = 1, tier do
						local top = y == tier
						W.set(x, y, z, top and (is_aisle and "plaza" or "marble") or "stone_brick")
					end
				end
			end
		end
	end
	-- Rim lanterns along the upper parapet (all resting solidly on y = 6 tier-6 marble parapet).
	for _, pos in ipairs({ { -117, 73 }, { -112, 81 }, { -103, 87 }, { -89, 87 }, { -80, 81 }, { -75, 73 } }) do
		W.set(pos[1], 7, pos[2], "lantern")
	end
	-- Approach path from East (West Park Spine) into Amphitheatre orchestra.
	for x = -86, -66 do
		W.set(x, 0, 65, "slate_tile")
		W.set(x, 0, 66, "plaza")
		W.set(x, 0, 67, "plaza")
		W.set(x, 0, 68, "slate_tile")
	end

	W.sign_wall(-96, 8, 56, "n", "banner", "# SYMMETRY AMPHITHEATRE\nLive 3D crystal demos · Open-air lectures", "amphitheatre banner")
	W.stele(-84, 63, "e",
		"# Symmetry Amphitheatre\nClick the stage console for live 3D symmetry demos",
		"amphitheatre plaque")
end

local function build_bravais_orchard_chess(W)
	-- SW Corner Lawn (X = -126..-70, Z = -68..-35): Bravais Orchard & Outdoor Symmetry Chess Pavilion.
	local cx, cz = -93, -51

	-- Outer slate-bordered Chess Pavilion terrace (X = -104..-82, Z = -62..-40).
	for x = -104, -82 do
		for z = -62, -40 do
			local edge = x == -104 or x == -82 or z == -62 or z == -40
			W.set(x, 0, z, edge and "slate_tile" or "plaza")
		end
	end
	-- Exact 2D p4m (D4) checkered travertine-and-slate patio (15x15 centered at (-93, -51)).
	for dx = -7, 7 do
		for dz = -7, 7 do
			local x, z = cx + dx, cz + dz
			local mat
			if math.abs(dx) <= 1 and math.abs(dz) <= 1 then
				mat = "mosaic_4"
			elseif (math.abs(dx) + math.abs(dz)) % 2 == 0 then
				mat = "plaza"
			else
				mat = "slate_tile"
			end
			W.set(x, 0, z, mat)
		end
	end
	-- Open cardinal patio thresholds.
	for z = -53, -49 do
		W.set(-104, 0, z, "plaza")
		W.set(-82, 0, z, "plaza")
	end
	for x = -95, -91 do
		W.set(x, 0, -62, "plaza")
		W.set(x, 0, -40, "plaza")
	end

	-- North Timber Pergola & interactive Bragg/2D Symmetry Chalkboard bay (X = -101..-85, Z = -43..-37).
	for x = -101, -85 do
		for z = -43, -37 do
			W.set(x, 0, z, (x == -101 or x == -85 or z == -37) and "slate_tile" or "plaza")
		end
	end
	for _, px in ipairs({ -101, -93, -85 }) do
		for _, pz in ipairs({ -43, -37 }) do
			W.set(px, 1, pz, "slate")
			for y = 2, 4 do W.set(px, y, pz, "wood_beam") end
		end
	end
	for x = -101, -85 do
		for z = -43, -37 do
			local beam = x == -101 or x == -93 or x == -85 or z == -43 or z == -37 or (x + 101) % 4 == 0
			W.set(x, 5, z, beam and "wood_beam" or "roof_glass")
		end
	end
	W.set(-97, 4, -40, "lantern")
	W.set(-89, 4, -40, "lantern")
	-- Solid stone backing wall (Z = -37) + interactive chalkboard (Z = -38, X = -95..-91, y = 2..3).
	local chess_bragg_meta = {
		interact = "bragg_lab",
		infotext = "Chalkboard: Infinite p4m Grid vs Finite 4mm Board & Bragg's Law Lab (click)",
	}
	for x = -96, -90 do
		for y = 1, 4 do W.set(x, y, -37, y == 1 and "slate" or "stone_brick") end
	end
	for x = -95, -91 do
		W.set(x, 1, -38, "slate")
		W.set(x, 2, -38, "chalkboard")
		W.set(x, 3, -38, "chalkboard")
		W.meta(x, 2, -38, chess_bragg_meta)
		W.meta(x, 3, -38, chess_bragg_meta)
	end

	-- Patio benches, corner lanterns, and ornamental crystal chess-rook markers.
	for z = -54, -48 do
		if z ~= -51 then
			W.set(-103, 1, z, "bench", FACE.e)
			W.set(-83, 1, z, "bench", FACE.w)
		end
	end
	for _, x in ipairs({ -99, -98, -97, -89, -88, -87 }) do
		W.set(x, 1, -61, "bench", FACE.n)
	end
	for _, cp in ipairs({ { -104, -62 }, { -82, -62 }, { -104, -40 }, { -82, -40 } }) do
		W.bollard(cp[1], cp[2])
	end
	for _, rp in ipairs({ { -102, -60, "cyan" }, { -84, -60, "amber" }, { -102, -42, "amber" }, { -84, -42, "cyan" } }) do
		W.set(rp[1], 1, rp[2], "marble")
		W.set(rp[1], 2, rp[2], "crystal_" .. rp[3])
	end

	-- Connecting walks: west to town_sw Botanical Glasshouse (X = -128), east to West Boulevard, south to Z = -70.
	for x = -128, -105 do
		W.set(x, 0, -53, "slate_tile")
		for z = -52, -50 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -49, "slate_tile")
	end
	for x = -81, -66 do
		W.set(x, 0, -53, "slate_tile")
		for z = -52, -50 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -49, "slate_tile")
	end
	for z = -70, -63 do
		W.set(-95, 0, z, "slate_tile")
		for x = -94, -92 do W.set(x, 0, z, "plaza") end
		W.set(-91, 0, z, "slate_tile")
	end

	-- Bravais Orchard (X = -126..-106, Z = -67..-36): rectangular 2x4 lattice of alternating pine & oak trees.
	for z = -66, -37 do
		if z < -53 or z > -49 then W.set(-117, 0, z, "path") end
	end
	local orchard = {
		{ -123, -64, "pine" }, { -111, -64, "oak" },
		{ -123, -57, "oak" },  { -111, -57, "pine" },
		{ -123, -44, "pine" }, { -111, -44, "oak" },
		{ -123, -37, "oak" },  { -111, -37, "pine" },
	}
	for _, ot in ipairs(orchard) do
		if ot[3] == "pine" then W.pine_tree(ot[1], ot[2], 4) else W.tree(ot[1], ot[2], 4) end
		W.set(ot[1] + 2, 1, ot[2], ot[3] == "pine" and "flower_blue" or "flower_white")
		W.set(ot[1] - 2, 1, ot[2], "flower_pink")
	end
	W.bollard(-117, -64)
	W.bollard(-117, -40)
	W.set(-119, 1, -54, "topiary")
	W.set(-115, 1, -48, "topiary")

	-- East pocket flower garden between West Park Spine and West Boulevard (X = -74..-68, Z = -64..-38).
	for _, gz in ipairs({ -62, -57, -45, -40 }) do
		W.set(-72, 1, gz, "topiary")
		W.set(-70, 1, gz, gz < -50 and "flower_white" or "flower_pink")
		W.set(-74, 1, gz, "flower_blue")
	end
	W.set(-72, 1, -60, "bench", FACE.w)
	W.set(-72, 1, -42, "bench", FACE.w)
	W.bollard(-74, -64)
	W.bollard(-74, -38)

	W.stele(-87, -64, "s",
		"# Bravais Orchard & Chess Patio\nInfinite grid: p4m · Finite board: 4mm (mm2 with corner rooks)",
		"bravais orchard chess plaque")
end

local function build_west_park(W)
	-- North-south West Park Spine path linking Café Lattice, Gazebo, Maze, and Amphitheatre.
	for z = -66, 66 do
		if z < -32 or (z > -8 and z < 16) or (z > 30 and z < 65) then
			W.set(-79, 0, z, "slate_tile")
			W.set(-78, 0, z, "plaza")
			W.set(-77, 0, z, "plaza")
			W.set(-76, 0, z, "slate_tile")
		end
	end
	-- South lawn cross-walk to Café Lattice.
	for z = -67, -33 do
		for x = -78, -77 do W.set(x, 0, z, "plaza") end
	end
	-- West connector from Amphitheatre out to town_nw Artisans' Quarter (X = -128..-120, Z = 65..68).
	for x = -128, -120 do
		W.set(x, 0, 65, "slate_tile")
		W.set(x, 0, 66, "plaza")
		W.set(x, 0, 67, "plaza")
		W.set(x, 0, 68, "slate_tile")
	end

	build_bravais_orchard_chess(W)
	build_cafe_lattice(W)
	build_hedge_maze(W)
	build_crystal_gazebo(W)
	build_amphitheatre(W)

	-- Bravais Park landscaping north of Z = -34 (strictly inside X=-126..-68, Z=-34..88).
	for _, t in ipairs({
		{ -116, -30, 4 }, { -108, -18, 5 }, { -118, -4, 4 },
		{ -96, -2, 4 },   { -84, 0, 4 },    { -70, 4, 4 },
		{ -114, 49, 4 },  { -86, 48, 5 },   { -70, 46, 4 },
		{ -122, 58, 4 },  { -122, 82, 5 },
	}) do
		W.tree(t[1], t[2], t[3])
	end
	for _, fl in ipairs({
		{ -106, -6, "flower_blue" },   { -90, 2, "flower_white" },  { -72, 10, "flower_pink" },
		{ -92, 50, "flower_white" },   { -72, 56, "flower_blue" },
	}) do
		W.set(fl[1], 1, fl[2], fl[3])
	end
end

---------------------------------------------------------------------------- 3. East Royal Library & X-Ray Observatory

local function build_royal_library(W)
	-- Two-story Royal Crystallographic Library: X = 72..108, Z = -34..4, y = 0..23.
	local x0, x1, z0, z1 = 72, 108, -34, 4
	local rcx, rcz = 90, -15

	-- Entrance plaza from East Boulevard (X = 67..71, Z = -19..-12).
	for x = 67, 71 do
		for z = -19, -12 do
			local curb = z == -19 or z == -12
			W.set(x, 0, z, curb and "slate_tile" or "plaza")
		end
	end
	W.set(70, 1, -18, "topiary")
	W.set(70, 1, -13, "topiary")
	W.bollard(68, -19)
	W.bollard(68, -12)

	-- Ground floor slab (y = 0): plaza with central mosaic_4 rotunda at (90, -15).
	for x = x0, x1 do
		for z = z0, z1 do
			local in_rot = math.abs(x - rcx) <= 3 and math.abs(z - rcz) <= 3
			local on_rim = math.abs(x - rcx) == 4 and math.abs(z - rcz) <= 4
				or math.abs(z - rcz) == 4 and math.abs(x - rcx) <= 4
			W.set(x, 0, z, in_rot and "mosaic_4" or (on_rim and "slate_tile" or "plaza"))
		end
	end

	-- Outer masonry walls (y = 1..13): brick_warm + stone_brick pilasters + slate stringcourses + glass windows.
	for x = x0, x1 do
		for z = z0, z1 do
			if x == x0 or x == x1 or z == z0 or z == z1 then
				local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
				local along = (z == z0 or z == z1) and (x - x0) or (z - z0)
				local pilaster = corner or (along % 6 == 0)
				-- Keep chalkboard wall backs solid on north/south east bays (x = 99..105).
				local solid_back = (z == z0 or z == z1) and x >= 99 and x <= 105
				-- Keep rare-book mezzanine wall backs solid on west/north/south stacks.
				local rare_back = (x == x0 and ((z >= -29 and z <= -21) or (z >= -9 and z <= -1)))
					or ((z == z0 or z == z1) and ((x >= 75 and x <= 85) or (x >= 93 and x <= 103)))
				for y = 1, 13 do
					local mat = "brick_warm"
					if y == 1 then
						mat = "stone_brick"
					elseif y == 6 or y == 13 then
						mat = "slate"
					elseif pilaster then
						mat = "stone_brick"
					elseif not solid_back and y >= 2 and y <= 4 and along % 6 >= 2 and along % 6 <= 4 then
						mat = "roof_glass"
					elseif not rare_back and y >= 8 and y <= 11 and along % 6 >= 2 and along % 6 <= 4 then
						mat = "roof_glass"
					end
					W.set(x, y, z, mat)
				end
			end
		end
	end

	-- West Double Doors at x = 72, z = -16..-15 (with roof_glass transom & stone fascia).
	W.door(72, 1, -16, "z", false, "library")
	W.door(72, 1, -15, "z", true, "library")
	for z = -16, -15 do
		W.set(72, 3, z, "roof_glass")
		W.set(72, 4, z, "stone_brick")
	end
	for y = 1, 4 do
		W.set(72, y, -17, "slate_pillar")
		W.set(72, y, -14, "slate_pillar")
	end
	for z = -18, -13 do
		W.set(72, 5, z, "slate")
		W.set(72, 6, z, "slate")
	end

	-- Stepped copper_roof hip roof (y = 14..16) + skylight cupola over the open atrium (y = 16..23).
	for x = x0, x1 do
		for z = z0, z1 do
			local in_cupola = x >= 85 and x <= 95 and z >= -20 and z <= -10
			if not in_cupola then
				W.set(x, 14, z, "copper_roof")
				if x >= x0 + 3 and x <= x1 - 3 and z >= z0 + 3 and z <= z1 - 3 then
					W.set(x, 15, z, "copper_roof")
				end
				if x >= x0 + 6 and x <= x1 - 6 and z >= z0 + 6 and z <= z1 - 6 then
					W.set(x, 16, z, "copper_roof")
				end
			end
		end
	end
	-- Open atrium skylight cupola drum (X = 85..95, Z = -20..-10, y = 16..19) + copper dome (y = 20..22).
	for x = 85, 95 do
		for z = -20, -10 do
			local edge = x == 85 or x == 95 or z == -20 or z == -10
			local corner = (x == 85 or x == 95) and (z == -20 or z == -10)
			if edge then
				for y = 16, 19 do
					local mat = (y == 16 or y == 19) and "slate" or (corner and "pillar" or "roof_glass")
					W.set(x, y, z, mat)
				end
			end
			if x >= 86 and x <= 94 and z >= -19 and z <= -11 then
				W.set(x, 20, z, (x == 86 or x == 94 or z == -19 or z == -11) and "copper_roof" or "roof_glass")
			end
			if x >= 88 and x <= 92 and z >= -17 and z <= -13 then
				W.set(x, 21, z, (x == 88 or x == 92 or z == -17 or z == -13) and "copper_roof" or "roof_glass")
			end
		end
	end
	for dx = -1, 1 do
		for dz = -1, 1 do W.set(rcx + dx, 22, rcz + dz, "copper_roof") end
	end
	W.set(rcx, 23, rcz, "crystal_amber")
	-- Cupola corner lamps lighting the atrium.
	for _, c in ipairs({ { 86, -19 }, { 94, -19 }, { 86, -11 }, { 94, -11 } }) do
		W.set(c[1], 19, c[2], "lamp")
	end

	-- Ground Floor: 6 oak-framed bookshelf stacks (bookshelf y = 1..3, solid wood_beam header frieze
	-- at y = 4..5 carrying crisp plaques — never pasted over book spines and well clear of the
	-- x = 81 & x = 99 atrium columns!).
	local gf_stacks = {
		{ x0 = 75, x1 = 79, z = -30, dir = "n",
			book_id = "symmetry_cheat_sheet", shelf_name = "Shelf 1-32: Point Groups",
			plaque = "# Shelf 1-32: Point Groups\nAll 32 crystal classes · Click any shelf to read",
			where = "library shelf 1-32" },
		{ x0 = 89, x1 = 95, z = -30, dir = "n",
			book_id = "space_groups_230", shelf_name = "Shelf 231: Strictly Empty",
			plaque = "# Shelf 231: Strictly Empty\nSpace groups stop at 230 · Click shelf for why",
			where = "library shelf 231" },
		{ x0 = 75, x1 = 79, z = -25, dir = "n",
			book_id = "chirality_hands", shelf_name = "Shelf 4₁ vs 4₃: Spirals",
			plaque = "# Shelf 4₁ vs 4₃: Spirals\nLeft and right screw axes · Click shelf to read",
			where = "library shelf 41 43" },
		{ x0 = 75, x1 = 79, z = -5, dir = "s",
			book_id = "shechtman_impossible_spot", shelf_name = "Shelf Quasi: Non-Periodic",
			plaque = "# Shelf Quasi: Non-Periodic\n5-fold diffraction welcome · Click shelf to read",
			where = "library shelf quasi" },
		{ x0 = 89, x1 = 95, z = -5, dir = "s",
			book_id = "space_groups_guide", shelf_name = "Shelf Bravais: 14 Lattices",
			plaque = "# Shelf Bravais: 14 Lattices\n7 crystal systems, 14 grids · Click shelf to read",
			where = "library shelf bravais" },
		{ x0 = 75, x1 = 79, z = 0, dir = "s",
			book_id = "field_guide_habits", shelf_name = "Shelf Habits: Cleavage",
			plaque = "# Shelf Habits: Cleavage\nCalcite (-3m), dolomite (-3) · Click shelf to read",
			where = "library shelf habits" },
	}
	for _, st in ipairs(gf_stacks) do
		local smeta = {
			book_id = st.book_id,
			shelf_name = st.shelf_name,
			infotext = "Bookshelf: " .. st.shelf_name .. " (click to read)",
		}
		for y = 1, 3 do
			W.set(st.x0 - 1, y, st.z, "wood_beam")
			W.set(st.x1 + 1, y, st.z, "wood_beam")
			for x = st.x0, st.x1 do
				W.set(x, y, st.z, "bookshelf")
				W.meta(x, y, st.z, smeta)
			end
		end
		for y = 4, 5 do
			for x = st.x0 - 1, st.x1 + 1 do W.set(x, y, st.z, "wood_beam") end
		end
		W.sign_wall((st.x0 + st.x1) / 2, 4.5, st.z, st.dir, "plaque", st.plaque, st.where)
	end
	-- Warm ground-floor aisle & corner ceiling lanterns (strictly outside every 3-block plaque corridor,
	-- atrium X=82..98 Z=-23..-7, and stairwell X=102..105 Z=-22..-17).
	for _, lp in ipairs({
		{ 84, -30 }, { 84, -25 }, { 84, -5 }, { 84, 0 },
		{ 98, -30 }, { 98, -5 }, { 74, -19 }, { 74, -11 },
		{ 74, -32 }, { 74, -27 }, { 74, -3 }, { 74, 2 },
		{ 80, -32 }, { 80, 2 }, { 92, -32 }, { 92, 2 },
		{ 100, -15 }, { 103, -31 }, { 103, -25 }, { 103, -5 }, { 103, 1 },
		{ 106, -29 }, { 106, -15 }, { 106, -1 },
	}) do
		W.set(lp[1], 5, lp[2], "lantern")
	end

	-- Ground Floor: 4 study tables with chairs on rugs (clear aisles, clear of /goto library (76,1,-16),
	-- Clara (86,1,-15), and every 3-block shelf plaque viewing corridor).
	W.study_desk(92, 1, -25, "rug_teal")
	W.study_desk(92, 1, 0,   "rug_amber")
	W.study_desk(102, 1, -29, "rug_amber")
	W.study_desk(102, 1, -1,  "rug_teal")

	-- Ground Floor: 2 wall chalkboards (south & north east bays) -> interactive Bragg's Law Lab.
	local bragg_meta = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" }
	for x = 100, 104 do
		for y = 2, 3 do
			W.set(x, y, -33, "chalkboard")
			W.set(x, y, 3, "chalkboard")
			W.meta(x, y, -33, bragg_meta)
			W.meta(x, y, 3, bragg_meta)
		end
	end

	-- Ground Floor: 4 interactive lecterns framing the rotunda (clear of Clara at (86,1,-15)).
	W.lectern(83, 1, -19, "n", "space_groups_230",         "Why 230 Space Groups?")
	W.lectern(83, 1, -11, "s", "pentagon_tile_tragedy",    "The Pentagon Tile Tragedy")
	W.lectern(94, 1, -19, "n", "bragg_dinner_table",       "The Braggs at Dinner")
	W.lectern(94, 1, -11, "s", "mirror_inversion_riddles", "Mirror & Inversion Riddles")

	-- 2F Mezzanine floor slab at y = 6, with open central atrium (X=82..98, Z=-23..-7)
	-- and exact stair-width stairwell opening (X=102..105, Z=-22..-17).
	for x = x0 + 1, x1 - 1 do
		for z = z0 + 1, z1 - 1 do
			local in_atrium = x >= 82 and x <= 98 and z >= -23 and z <= -7
			local in_stair  = x >= 102 and x <= 105 and z >= -22 and z <= -17
			if not in_atrium and not in_stair then
				local atrium_rim = (x == 81 or x == 99) and z >= -24 and z <= -6
					or (z == -24 or z == -6) and x >= 81 and x <= 99
				W.set(x, 6, z, atrium_rim and "wood_beam" or "planks")
			end
		end
	end
	-- Ground-floor supporting columns around the atrium corners (y = 1..5).
	for _, col in ipairs({ { 81, -24 }, { 99, -24 }, { 81, -6 }, { 99, -6 } }) do
		for y = 1, 5 do W.set(col[1], y, col[2], "pillar") end
	end

	-- Walkable grand staircase (x = 102..105, z = -21..-16, y = 1..6):
	-- Approach at z = -22 (y = 0) -> step 1 at z = -21 (y = 1) -> ... -> step 6 at z = -16 (y = 6, 2F floor!).
	for step = 1, 6 do
		local sz = -22 + step
		for x = 102, 105 do
			for y = 1, step do
				W.set(x, y, sz, y == step and "marble" or "stone_brick")
			end
		end
	end
	-- Stairwell safety railings on 2F (y = 7), resting solidly on the y = 6 floor rim.
	for z = -22, -17 do
		W.set(101, 7, z, "post")
		W.set(106, 7, z, "post")
	end
	for x = 101, 106 do W.set(x, 7, -23, "post") end

	-- 2F Atrium balcony balustrade (y = 7) with corner lanterns (Owen stands clear at (80, 7, -15)).
	for z = -24, -6 do
		W.set(81, 7, z, "post")
		W.set(99, 7, z, "post")
	end
	for x = 81, 99 do
		W.set(x, 7, -24, "post")
		W.set(x, 7, -6, "post")
	end
	for _, c in ipairs({ { 81, -24 }, { 99, -24 }, { 81, -6 }, { 99, -6 } }) do
		W.set(c[1], 7, c[2], "slate")
		W.set(c[1], 8, c[2], "lantern")
	end

	-- 2F Mezzanine: Rare-book stacks (y = 7..9 bookshelf + y = 10..11 solid wood_beam header frieze,
	-- clear of Owen at (80, 7, -15), every shelf tagged with its featured monograph).
	local rare_west_specs = {
		{ -28, -22, "hauy_dropped_calcite",      "Rare Folio: Calcite & Cleavage" },
		{ -8,  -2,  "shechtman_impossible_spot", "Rare Folio: Quasicrystals" },
	}
	for _, seg in ipairs(rare_west_specs) do
		local smeta = {
			book_id = seg[3],
			shelf_name = seg[4],
			infotext = "Bookshelf: " .. seg[4] .. " (click to read)",
		}
		for z = seg[1], seg[2] do
			for y = 7, 9 do
				W.set(73, y, z, "bookshelf")
				W.meta(73, y, z, smeta)
			end
			W.set(73, 10, z, "wood_beam")
			W.set(73, 11, z, "wood_beam")
		end
	end
	local rare_ns_specs = {
		{ 76, 84,  "timeline_footnotes", "Rare Folio: Crystal History" },
		{ 94, 102, "bragg_dinner_table", "Rare Folio: X-Ray Pioneers" },
	}
	for _, seg in ipairs(rare_ns_specs) do
		local smeta = {
			book_id = seg[3],
			shelf_name = seg[4],
			infotext = "Bookshelf: " .. seg[4] .. " (click to read)",
		}
		for x = seg[1], seg[2] do
			for y = 7, 9 do
				W.set(x, y, 2, "bookshelf")
				W.set(x, y, -32, "bookshelf")
				W.meta(x, y, 2, smeta)
				W.meta(x, y, -32, smeta)
			end
			for y = 10, 11 do
				W.set(x, y, 2, "wood_beam")
				W.set(x, y, -32, "wood_beam")
			end
		end
	end

	-- 2F Mezzanine: 2 study nooks (north & south galleries).
	W.study_desk(90, 7, -1,  "rug_teal")
	W.study_desk(90, 7, -29, "rug_amber")

	-- 2F Mezzanine: 2 interactive lecterns (clear of Owen at (80, 7, -15)).
	W.lectern(77, 7, -20, "e", "hauy_dropped_calcite",      "Haüy's Dropped Calcite")
	W.lectern(77, 7, -10, "e", "shechtman_impossible_spot", "Shechtman's Impossible Spot")

	-- 2F Mezzanine ceiling lamps/lanterns at y = 13 (attached directly under y = 14 copper_roof, outside cupola).
	for _, lp in ipairs({
		{ 76, -30 }, { 84, -30 }, { 92, -30 }, { 100, -30 }, { 105, -28 },
		{ 76, -24 }, { 76, -15 }, { 76, -6 },
		{ 103, -24 }, { 103, -15 }, { 103, -6 },
		{ 76, 0 }, { 84, 0 }, { 92, 0 }, { 100, 0 }, { 105, -2 },
	}) do
		W.set(lp[1], 13, lp[2], "lantern")
	end

	-- Library signs (exterior entrance banner + rare folio frieze plaque).
	W.sign_wall(72, 5.5, -15.5, "w", "banner", "# ROYAL CRYSTALLOGRAPHIC LIBRARY\nTwo floors · Six stacks · Click shelves to read", "library entrance banner")
	W.sign_wall(80, 10.5, 2, "s", "plaque",
		"# Rare Folio Mezzanine\nFirst editions & atlases · Click any shelf to read",
		"library mezzanine plaque")
end

-- Exact 4-fold (4mm) Laue diffraction skylight mask for the Observatory dome.
local function laue_skylight_node(dx, dz)
	local adx, adz = math.abs(dx), math.abs(dz)
	local a, b = math.max(adx, adz), math.min(adx, adz)
	-- Zero-order direct beam spot at zenith (0, 0)
	if a == 0 and b == 0 then return "crystal_block_amber" end
	if a == 1 and b <= 1 then return "roof_glass" end
	-- First-order Bragg spots at (±4, 0), (0, ±4)
	if a == 4 and b == 0 then return "crystal_block_cyan" end
	if (a == 4 and b == 1) or (a == 3 and b == 0) or (a == 5 and b == 0) then return "roof_glass" end
	-- Second-order diagonal Bragg spots at (±4, ±4)
	if a == 4 and b == 4 then return "crystal_block_amber" end
	if (a == 5 and b == 4) or (a == 4 and b == 3) then return "roof_glass" end
	-- Third-order cardinal spots at (±8, 0), (0, ±8)
	if a == 8 and b == 0 then return "crystal_block_cyan" end
	if (a == 8 and b == 1) or (a == 7 and b == 0) then return "roof_glass" end
	-- Fourth-order general 4-fold Laue spots at (±7, ±4), (±4, ±7)
	if a == 7 and b == 4 then return "roof_glass" end
	return nil
end

local function build_observatory(W)
	-- X-Ray Diffraction Observatory: center (94, 42), rotunda radius 16, X = 74..114, Z = 22..62.
	local cx, cz, R = CL.OBSERVATORY.cx, CL.OBSERVATORY.cz, CL.OBSERVATORY.radius

	-- Concentric mosaic_4 / mosaic_6 / plaza floor rings (y = 0).
	for dx = -17, 17 do
		for dz = -17, 17 do
			local r = math.sqrt(dx * dx + dz * dz)
			if r <= 17.2 then
				local mat = "slate_tile"
				if r <= 4.2 then mat = "mosaic_4"
				elseif r <= 7.2 then mat = "slate_tile"
				elseif r <= 11.2 then mat = "mosaic_6"
				elseif r <= 15.2 then mat = "plaza"
				end
				W.set(cx + dx, 0, cz + dz, mat)
			end
		end
	end

	-- Circular stone rotunda drum walls (y = 1..10).
	for dx = -17, 17 do
		for dz = -17, 17 do
			local r = math.sqrt(dx * dx + dz * dz)
			if r >= 15.2 and r <= 16.5 then
				local x, z = cx + dx, cz + dz
				local south_door = dz < -13 and math.abs(dx) <= 2
				local jamb = dz < -13 and math.abs(dx) == 3
				local buttress = (math.abs(dx) <= 1 or math.abs(dz) <= 1 or math.abs(math.abs(dx) - math.abs(dz)) <= 1)
				for y = 1, 10 do
					if south_door and y <= 5 then
						-- Wide open grand entrance portal (X = 92..96, y = 1..5).
					elseif south_door and y >= 6 and y <= 9 then
						W.set(x, y, z, y == 6 and "slate" or "stone_brick")
					elseif jamb and y <= 9 then
						W.set(x, y, z, "slate_pillar")
					elseif y == 1 or y == 10 then
						W.set(x, y, z, "slate")
					elseif buttress then
						W.set(x, y, z, "slate_pillar")
					elseif y >= 4 and y <= 7 and not (dz > 12 and math.abs(dx) <= 4) then
						W.set(x, y, z, "roof_glass")
					else
						W.set(x, y, z, "stone_brick")
					end
				end
			end
		end
	end

	-- Stepped patinated copper_roof dome (y = 11..21) pierced by exact 4-fold Laue skylight
	-- (annular inner radius overlaps rd_next + 0.45 at y + 1 so zero sky gaps or floating crowns occur).
	for y = 11, 21 do
		local frac = (y - 10) / 11
		local rd = R * math.sqrt(math.max(0, 1 - frac * frac * 0.90))
		local next_frac = (y - 9) / 11
		local rd_next = (y < 21) and (R * math.sqrt(math.max(0, 1 - next_frac * next_frac * 0.90))) or 0
		local inner = (y == 21) and 0 or math.max(0, math.min(rd - 1.55, rd_next + 0.15))
		for dx = -16, 16 do
			for dz = -16, 16 do
				local r = math.sqrt(dx * dx + dz * dz)
				if r >= inner and r <= rd + 0.45 then
					local sky = laue_skylight_node(dx, dz)
					W.set(cx + dx, y, cz + dz, sky or "copper_roof")
				end
			end
		end
	end
	W.set(cx, 22, cz, "crystal_block_amber")
	W.set(cx, 23, cz, "crystal_amber")

	-- Interior ambient lanterns around the rotunda drum (y = 4, r ~ 14).
	for _, o in ipairs({ { 10, 10 }, { -10, 10 }, { 10, -10 }, { -10, -10 }, { 14, 0 }, { -14, 0 } }) do
		W.set(cx + o[1], 1, cz + o[2], "slate")
		W.set(cx + o[1], 2, cz + o[2], "lantern")
	end

	-- Central brass-and-crystal diffractometer sculpture at (94, 42) (r <= 4, clear of Astrid at (94,1,34)).
	for dx = -2, 2 do
		for dz = -2, 2 do
			if not (math.abs(dx) == 2 and math.abs(dz) == 2) then
				W.set(cx + dx, 1, cz + dz, (dx == 0 and dz == 0) and "slate" or "marble")
			end
		end
	end
	local diff_meta = {
		interact = "diffractometer",
		infotext = "X-Ray Diffractometer (click to open ZOLZ diffraction viewer)",
	}
	W.set(cx, 2, cz, "marble")
	W.set(cx, 3, cz, "crystal_block_amber")
	W.set(cx, 4, cz, "crystal_amber")
	W.meta(cx, 3, cz, diff_meta)
	W.meta(cx, 4, cz, diff_meta)
	-- Vertical goniometer cradle arc along E-W plane (100% face-connected).
	for _, sx in ipairs({ -3, 3 }) do
		W.set(cx + sx, 1, cz, "slate")
		for y = 2, 6 do W.set(cx + sx, y, cz, "wood_beam") end
	end
	for _, sx in ipairs({ -2, 2 }) do
		W.set(cx + sx, 6, cz, "wood_beam")
		W.set(cx + sx, 7, cz, "slate")
	end
	for dx = -1, 1 do W.set(cx + dx, 7, cz, "slate") end
	W.set(cx, 6, cz, "lantern")
	-- Collimator source arm (-X) & detector arm (+X).
	W.set(cx - 4, 1, cz, "slate")
	W.set(cx - 4, 2, cz, "pillar")
	W.set(cx - 4, 3, cz, "crystal_block_cyan")
	W.meta(cx - 4, 3, cz, diff_meta)
	W.set(cx + 4, 1, cz, "slate")
	W.set(cx + 4, 2, cz, "pillar")
	W.set(cx + 4, 3, cz, "lamp")

	-- North chalkboard alcove inside the rotunda (z = 54, x = 92..96).
	local obs_bragg_meta = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" }
	for x = 92, 96 do
		W.set(x, 1, 55, "stone_brick")
		W.set(x, 2, 55, "stone_brick")
		W.set(x, 3, 55, "stone_brick")
		W.set(x, 4, 55, "slate")
		W.set(x, 2, 54, "chalkboard")
		W.set(x, 3, 54, "chalkboard")
		W.meta(x, 2, 54, obs_bragg_meta)
		W.meta(x, 3, 54, obs_bragg_meta)
	end
	W.bollard(91, 54)
	W.bollard(97, 54)

	-- Observatory lectern (east of Astrid at (94,1,34)) and plaque stele (west of Astrid).
	W.lectern(98, 1, 35, "s", "xray_invisible_atoms", "Seeing Invisible Atoms with X-Rays")
	W.stele(90, 35, "s",
		"# X-Ray Observatory\nClick the diffractometer to fire virtual X-rays",
		"observatory plaque")
	W.sign_wall(94, 7.5, 26, "s", "banner", "# X-RAY DIFFRACTION OBSERVATORY\n4-fold Laue skylight · Reciprocal space dome", "observatory entrance banner")
end

local function build_hauy_courtyard(W)
	-- SE Corner Lawn (X = 70..126, Z = -68..-36): Haüy Cleavage Courtyard & Calcite Fountain.
	local cx, cz = 98, -52

	-- Paved stone courtyard floor (X = 76..120, Z = -64..-40) with trigonal mosaic_3 diamond inlay.
	for x = 76, 120 do
		for z = -64, -40 do
			local edge = x == 76 or x == 120 or z == -64 or z == -40
			local d = math.abs(x - cx) + math.abs(z - cz)
			local mat = edge and "slate_tile" or ((d <= 9 and d >= 7) and "mosaic_3" or "plaza")
			W.set(x, 0, z, mat)
		end
	end
	-- Open cardinal approaches: west to East Boulevard, east to town_se Guild Hall/Mine, north & south.
	for x = 67, 76 do
		W.set(x, 0, -54, "slate_tile")
		for z = -53, -51 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -50, "slate_tile")
	end
	for x = 120, 128 do
		W.set(x, 0, -54, "slate_tile")
		for z = -53, -51 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -50, "slate_tile")
	end
	for z = -70, -64 do
		W.set(96, 0, z, "slate_tile")
		for x = 97, 99 do W.set(x, 0, z, "plaza") end
		W.set(100, 0, z, "slate_tile")
	end
	for z = -40, -35 do
		W.set(96, 0, z, "slate_tile")
		for x = 97, 99 do W.set(x, 0, z, "plaza") end
		W.set(100, 0, z, "slate_tile")
	end

	-- Stone colonnade framing the courtyard perimeter (with wide 5-block portals on all 4 sides).
	for x = 76, 120 do
		for _, z in ipairs({ -64, -40 }) do
			local in_gate = math.abs(x - cx) <= 2
			W.set(x, 5, z, "stone_brick")
			W.set(x, 6, z, "copper_roof")
			if not in_gate and (x == 76 or x == 120 or math.abs(x - cx) == 3 or (x - 76) % 6 == 0) then
				W.set(x, 1, z, "slate")
				for y = 2, 4 do W.set(x, y, z, "pillar") end
			elseif not in_gate and (x - 76) % 6 == 3 then
				W.set(x, 4, z, "lantern")
			end
		end
	end
	for z = -63, -41 do
		for _, x in ipairs({ 76, 120 }) do
			local in_gate = math.abs(z - cz) <= 2
			W.set(x, 5, z, "stone_brick")
			W.set(x, 6, z, "copper_roof")
			if not in_gate and (math.abs(z - cz) == 3 or (z + 64) % 6 == 0) then
				W.set(x, 1, z, "slate")
				for y = 2, 4 do W.set(x, y, z, "pillar") end
			elseif not in_gate and (z + 64) % 6 == 3 then
				W.set(x, 4, z, "lantern")
			end
		end
	end

	-- Stepped 4mm marble fountain basin centered at (98, -52) crowning a true [111] -3m
	-- rhombohedral Calcite crystal centerpiece (exact point group -3m, order 12!).
	for dx = -5, 5 do
		for dz = -5, 5 do
			local x, z = cx + dx, cz + dz
			local adx, adz = math.abs(dx), math.abs(dz)
			local rim = adx == 5 or adz == 5
			W.set(x, 0, z, (not rim and (dx == 0 or dz == 0)) and "mosaic_3" or "slate_tile")
			if rim then
				W.set(x, 1, z, "marble")
				if adx == 5 and adz == 5 then W.set(x, 2, z, "lantern") end
			else
				W.set(x, 1, z, "water_tile")
			end
		end
	end
	for dx = -1, 1 do
		for dz = -1, 1 do
			if math.abs(dx) + math.abs(dz) <= 1 then
				W.set(cx + dx, 1, cz + dz, "marble")
			end
		end
	end
	W.set(cx, 2, cz, "marble")
	W.set(cx, 3, cz, "marble")
	local calcite_meta = {
		interact = "specimen",
		specimen = "calcite",
		infotext = "Calcite Cleavage Rhombohedron (-3m along [111]) in 4mm Basin (click for mineral card)",
	}
	-- Exact 39-block, 6-face-connected [111] -3m rhombohedron centered at (cx, 5, cz):
	-- |2x - y - z| <= 3, |-x + 2y - z| <= 3, |-x - y + 2z| <= 3, |x + y + z| <= 4.
	for dx = -2, 2 do
		for dy = -2, 2 do
			for dz = -2, 2 do
				if math.abs(2 * dx - dy - dz) <= 3
					and math.abs(-dx + 2 * dy - dz) <= 3
					and math.abs(-dx - dy + 2 * dz) <= 3
					and math.abs(dx + dy + dz) <= 4 then
					local polar = math.abs(dx + dy + dz) >= 3
					local mat = polar and "crystal_block_cyan" or "calcite_snow"
					W.set(cx + dx, 5 + dy, cz + dz, mat)
					W.meta(cx + dx, 5 + dy, cz + dz, calcite_meta)
				end
			end
		end
	end

	-- 4 Specimen Vitrines in the diagonal bays + wooden benches + perimeter greenery.
	W.vitrine(84, -45, "cyan",    "calcite",  "Calcite (-3m)")
	W.vitrine(112, -45, "amber",  "dolomite", "Dolomite (-3)")
	W.vitrine(84, -59, "purple",  "fluorite", "Fluorite (m-3m)")
	W.vitrine(112, -59, "emerald","halite",   "Halite (m-3m)")

	for _, x in ipairs({ 89, 90, 91, 105, 106, 107 }) do
		W.set(x, 1, -62, "bench", FACE.n)
		W.set(x, 1, -42, "bench", FACE.s)
	end
	for _, z in ipairs({ -57, -56, -48, -47 }) do
		W.set(78, 1, z, "bench", FACE.e)
		W.set(118, 1, z, "bench", FACE.w)
	end

	-- Corner pine/oak trees and flower accents strictly inside campus_east (X = 63..128, Z = -70..90).
	W.pine_tree(71, -65, 4)
	W.tree(124, -65, 4)
	W.tree(71, -39, 4)
	W.pine_tree(124, -39, 4)
	for _, fl in ipairs({
		{ 71, -58, "flower_blue" }, { 71, -46, "flower_white" },
		{ 124, -58, "flower_pink" }, { 124, -46, "flower_white" },
		{ 84, -37, "flower_blue" }, { 112, -37, "flower_pink" },
	}) do
		W.set(fl[1], 1, fl[2], fl[3])
	end

	W.stele(88, -52, "w",
		"# Calcite Cleavage Fountain\n[111] -3m rhombohedron in a 4mm basin · Click crystal",
		"hauy cleavage courtyard plaque")
end

local function build_sundial_terrace(W)
	-- NE Corner Lawn (X = 74..126, Z = 64..88): Astronomer's Sundial Terrace.
	local cx, cz, R = 100, 76, 11

	-- Circular stone sundial dial face (r <= 11.2) with central mosaic_6 rose.
	for dx = -R, R do
		for dz = -R, R do
			local r = math.sqrt(dx * dx + dz * dz)
			if r <= R + 0.2 then
				local mat = "plaza"
				if r <= 3.2 then mat = "mosaic_6"
				elseif r > R - 1.1 then mat = "slate_tile"
				end
				W.set(cx + dx, 0, cz + dz, mat)
			end
		end
	end
	-- 12 Radial hour-sector rays inlaid in slate_tile (every 30 degrees).
	for k = 0, 11 do
		local ang = k * math.pi / 6
		local ca, sa = math.cos(ang), math.sin(ang)
		for step = 7, 19 do
			local t = step * 0.5
			local rx = math.floor(cx + t * ca + 0.5)
			local rz = math.floor(cz + t * sa + 0.5)
			W.set(rx, 0, rz, "slate_tile")
		end
		-- Perimeter hour-marker plinths (keep W/E approach gates at Z = 75..77 clear).
		local mx = math.floor(cx + 10.4 * ca + 0.5)
		local mz = math.floor(cz + 10.4 * sa + 0.5)
		if not (math.abs(mz - cz) <= 1 and math.abs(mx - cx) >= 9) then
			if k == 3 or k == 9 then
				W.set(mx, 1, mz, "marble")
				W.set(mx, 2, mz, "crystal_amber")
			elseif k % 2 == 0 then
				W.bollard(mx, mz)
			else
				W.set(mx, 1, mz, "topiary")
			end
		end
	end
	-- Twin gate lantern bollards flanking the open West & East sundial entrances.
	for _, gp in ipairs({ { 89, 74 }, { 89, 78 }, { 111, 74 }, { 111, 78 } }) do
		W.bollard(gp[1], gp[2])
	end

	-- Vertical Gnomon Pillar & north shadow-fin at (100, 76).
	for dx = -1, 1 do
		for dz = -1, 1 do
			if math.abs(dx) + math.abs(dz) <= 1 then W.set(cx + dx, 1, cz + dz, "slate") end
		end
	end
	W.set(cx, 2, cz, "marble")
	for y = 3, 7 do W.set(cx, y, cz, "slate_pillar") end
	W.set(cx, 3, cz + 1, "marble")
	W.set(cx, 4, cz + 1, "wood_beam")
	W.set(cx, 5, cz + 1, "wood_beam")
	W.set(cx, 8, cz, "crystal_block_amber")
	W.set(cx, 9, cz, "crystal_amber")

	-- Paved West Avenue (East Boulevard -> Sundial), East Avenue (Sundial -> town_ne Bell Tower),
	-- and South Connector down toward Observatory East lawn.
	for x = 67, 89 do
		W.set(x, 0, 74, "slate_tile")
		for z = 75, 77 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, 78, "slate_tile")
	end
	for x = 111, 128 do
		W.set(x, 0, 74, "slate_tile")
		for z = 75, 77 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, 78, "slate_tile")
	end
	for z = 58, 74 do
		W.set(116, 0, z, "slate_tile")
		W.set(117, 0, z, "plaza")
		W.set(118, 0, z, "slate_tile")
	end

	-- Perimeter viewing benches, pine/oak groves, and flowers (all canopies strictly inside campus_east).
	for x = 98, 102 do
		W.set(x, 1, 64, "bench", FACE.n)
		W.set(x, 1, 88, "bench", FACE.s)
	end
	W.pine_tree(74, 67, 4)
	W.tree(74, 85, 4)
	W.tree(82, 85, 4)
	W.tree(123, 67, 4)
	W.pine_tree(123, 85, 4)
	for _, fl in ipairs({
		{ 79, 71, "flower_white" }, { 79, 81, "flower_blue" },
		{ 118, 70, "flower_pink" }, { 118, 82, "flower_white" },
		{ 114, 66, "flower_blue" }, { 114, 86, "flower_pink" },
	}) do
		W.set(fl[1], 1, fl[2], fl[3])
	end

	W.stele(86, 70, "w",
		"# Astronomer's Sundial\n12-sector solar dial · Twelve 30° symmetry hours",
		"sundial terrace plaque")
end

local function build_east_campus(W)
	-- East Campus Promenade connecting Library north lawn (Z = 5) to Observatory south entrance (Z = 25).
	for z = 5, 26 do
		W.set(92, 0, z, "slate_tile")
		for x = 93, 95 do W.set(x, 0, z, "plaza") end
		W.set(96, 0, z, "slate_tile")
	end
	-- Direct branch path from East Boulevard (x = 66) to the East Promenade (z = 13..15).
	for x = 67, 92 do
		W.set(x, 0, 12, "slate_tile")
		for z = 13, 15 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, 16, "slate_tile")
	end
	-- North path from East Boulevard to Observatory lawn (z = 41..43, x = 67..76).
	for x = 67, 77 do
		W.set(x, 0, 41, "slate_tile")
		W.set(x, 0, 42, "plaza")
		W.set(x, 0, 43, "slate_tile")
	end

	build_hauy_courtyard(W)
	build_royal_library(W)
	build_observatory(W)
	build_sundial_terrace(W)

	-- Scholar's garden benches & landscaping in East Campus mid-lawns (strictly inside X=68..126, Z=-34..62).
	for _, z in ipairs({ 9, 19 }) do
		W.bollard(91, z)
		W.bollard(97, z)
	end
	for _, x in ipairs({ 80, 81, 82 }) do
		W.set(x, 1, 11, "bench", FACE.n)
	end
	for _, t in ipairs({
		{ 118, -26, 4 }, { 118, -6, 5 }, { 118, 12, 4 }, { 122, 34, 4 },
	}) do
		W.tree(t[1], t[2], t[3])
	end
	for _, fl in ipairs({
		{ 114, -16, "flower_pink" }, { 82, 20, "flower_white" }, { 106, 18, "flower_blue" },
	}) do
		W.set(fl[1], 1, fl[2], fl[3])
	end
end

---------------------------------------------------------------------------- 4. North Crystal Promenade & Statue Terrace

local function build_monument(W, cx, cz, colour, tall, specimen, title)
	local r = tall and 3 or 2
	for dx = -r, r do
		for dz = -r, r do
			local edge = math.abs(dx) == r or math.abs(dz) == r
			W.set(cx + dx, 1, cz + dz, edge and "slate" or "marble")
		end
	end
	for dx = -(r - 1), r - 1 do
		for dz = -(r - 1), r - 1 do
			W.set(cx + dx, 2, cz + dz, "marble")
		end
	end
	-- Carved 3-wide marble frontispiece backing the south plinth plaque (zero overhang at y = 1..2).
	for dx = -1, 1 do
		W.set(cx + dx, 2, cz - r, "marble")
	end
	-- Corner brass posts framing the monument.
	for _, s in ipairs({ { r + 1, r + 1 }, { -r - 1, r + 1 }, { r + 1, -r - 1 }, { -r - 1, -r - 1 } }) do
		W.set(cx + s[1], 1, cz + s[2], "post")
	end
	local blk = "crystal_block_" .. colour
	local tip = "crystal_" .. colour
	local smeta = specimen and {
		interact = "specimen",
		specimen = specimen,
		infotext = (title or "Crystal Monument") .. " (click for mineral card)",
	} or nil
	if tall then
		-- Grand 4mm amber crystal monument rising to y = 12.
		for dx = -1, 1 do
			for dz = -1, 1 do
				if math.abs(dx) + math.abs(dz) <= 1 then
					W.set(cx + dx, 3, cz + dz, blk)
					W.set(cx + dx, 4, cz + dz, blk)
					if smeta then
						W.meta(cx + dx, 3, cz + dz, smeta)
						W.meta(cx + dx, 4, cz + dz, smeta)
					end
					if dx ~= 0 or dz ~= 0 then
						W.set(cx + dx, 5, cz + dz, tip)
						if smeta then W.meta(cx + dx, 5, cz + dz, smeta) end
					end
				else
					W.set(cx + dx, 3, cz + dz, "marble")
					W.set(cx + dx, 4, cz + dz, tip)
					if smeta then W.meta(cx + dx, 4, cz + dz, smeta) end
				end
			end
		end
		for y = 5, 10 do W.set(cx, y, cz, y == 8 and "marble" or blk) end
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			W.set(cx + d[1], 7, cz + d[2], blk)
			W.set(cx + d[1], 8, cz + d[2], tip)
		end
		W.set(cx, 11, cz, blk)
		W.set(cx, 12, cz, tip)
	else
		-- Emerald or amethyst flanking crystal spire rising to y = 10.
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			W.set(cx + d[1], 3, cz + d[2], blk)
			W.set(cx + d[1], 4, cz + d[2], blk)
			W.set(cx + d[1], 5, cz + d[2], tip)
			if smeta then
				W.meta(cx + d[1], 3, cz + d[2], smeta)
				W.meta(cx + d[1], 4, cz + d[2], smeta)
				W.meta(cx + d[1], 5, cz + d[2], smeta)
			end
		end
		for y = 3, 9 do W.set(cx, y, cz, blk) end
		if smeta then
			W.meta(cx, 3, cz, smeta)
			W.meta(cx, 4, cz, smeta)
		end
		W.set(cx, 10, cz, tip)
	end
end

local function build_north_promenade(W)
	-- Paved Statue Terrace: X = -54..54, Z = 97..135.
	for x = -54, 54 do
		for z = 97, 135 do
			local border = x == -54 or x == 54 or z == 97 or z == 135
			local grid = (x % 12 == 0) or (z == 114)
			W.set(x, 0, z, (border or grid) and "slate_tile" or "plaza")
		end
	end
	-- Open central approach from North Cross-Boulevard (Z = 96) onto the terrace.
	for x = -4, 4 do W.set(x, 0, 97, "plaza") end

	-- Marble balustrade along north overlook (z = 136, x = -54..54) with a 7-wide central North Gate
	-- (x = -3..3) & stone avenue (z = 136..142) connecting cleanly into town_north's Synchrotron Lab.
	for x = -54, 54 do
		W.set(x, 0, 136, math.abs(x) <= 3 and "plaza" or "slate_tile")
		if math.abs(x) > 3 then
			W.set(x, 1, 136, "marble")
			if x % 12 == 0 or math.abs(x) == 4 then
				W.set(x, 2, 136, "pillar")
				W.set(x, 3, 136, "lantern")
			elseif x % 2 == 0 then
				W.set(x, 2, 136, "post")
			end
		end
	end
	for z = 137, 142 do
		W.set(-4, 0, z, "slate_tile")
		for x = -3, 3 do W.set(x, 0, z, "plaza") end
		W.set(4, 0, z, "slate_tile")
	end
	for _, bx in ipairs({ -54, 54 }) do
		for z = 104, 135 do
			W.set(bx, 1, z, "marble")
			if z % 8 == 0 then
				W.set(bx, 2, z, "pillar")
				W.set(bx, 3, z, "lantern")
			elseif z % 2 == 0 then
				W.set(bx, 2, z, "post")
			end
		end
	end

	-- Central Promenade Pergola: X = -8..8, Z = 102..110.
	-- Keep /goto promenade (0,1,100) and Sculptor Renée (0,1,108) (+ 5x5 wander zone) strictly air/air!
	for x = -8, 8 do
		for z = 102, 110 do
			local in_center = math.abs(x) <= 5 and z >= 104 and z <= 108
			local rim = math.abs(x) == 8 or z == 102 or z == 110
			W.set(x, 0, z, in_center and "mosaic_4" or (rim and "slate_tile" or "plaza"))
		end
	end
	for x = -3, 3 do
		W.set(x, 0, 102, "plaza")
		W.set(x, 0, 110, "plaza")
	end
	local pergola_cols = {
		{ -8, 102 }, { -4, 102 }, { 4, 102 }, { 8, 102 },
		{ -8, 106 }, { 8, 106 },
		{ -8, 110 }, { -4, 110 }, { 4, 110 }, { 8, 110 },
	}
	for _, c in ipairs(pergola_cols) do
		W.set(c[1], 1, c[2], "marble")
		for y = 2, 5 do W.set(c[1], y, c[2], "pillar") end
	end
	for x = -8, 8 do
		for z = 102, 110 do
			local beam = x == -8 or x == 8 or z == 102 or z == 110 or x % 4 == 0 or (z - 102) % 4 == 0
			W.set(x, 6, z, beam and "wood_beam" or "roof_glass")
		end
	end
	for _, lx in ipairs({ -6, 6 }) do
		for _, lz in ipairs({ 104, 108 }) do W.set(lx, 5, lz, "lantern") end
	end

	-- Dark-oak arch header fascia over the south pergola entrance (y = 5..6) so the banner sits
	-- cleanly below Portal Hall's north clerestory sightline while preserving 4-block doorway headroom.
	for x = -4, 4 do
		W.set(x, 5, 102, "wood_beam")
		W.set(x, 6, 102, "wood_beam")
	end

	-- Promenade lectern at (4, 1, 104) (clear of Renée at (0, 1, 108)).
	W.lectern(4, 1, 104, "w", "field_guide_habits", "Field Guide to Crystal Habits")
	W.sign_wall(0, 5.25, 102, "s", "banner", "# NORTH CRYSTAL PROMENADE\nStatue Terrace · Twin Reflecting Pools", "north promenade banner")

	-- Twin raised reflecting pools: X = -20..-10 and X = 10..20, Z = 108..116.
	for _, span in ipairs({ { -20, -10 }, { 10, 20 } }) do
		local px0, px1 = span[1], span[2]
		local pmx = (px0 + px1) / 2
		for x = px0, px1 do
			for z = 108, 116 do
				local rim = x == px0 or x == px1 or z == 108 or z == 116
				local corner = (x == px0 or x == px1) and (z == 108 or z == 116)
				W.set(x, 0, z, (not rim and (x == pmx or z == 112)) and "mosaic_4" or "slate_tile")
				if rim then
					W.set(x, 1, z, "marble")
					if corner then W.set(x, 2, z, "lantern") end
				else
					W.set(x, 1, z, "water_tile")
				end
			end
		end
		W.set(pmx, 1, 112, "marble")
		W.set(pmx, 2, 112, "crystal_block_cyan")
		W.set(pmx, 3, 112, "crystal_cyan")
	end

	-- 3 Outdoor Monuments: (-32, 114) emerald, (0, 118) amorphous amber mineraloid, (32, 114) amethyst quartz.
	build_monument(W, -32, 114, "emerald", false, "emerald", "Crystal Monument: Emerald")
	build_monument(W, 0,   118, "amber",   true,  "amber",   "Amber Monument (Amorphous Mineraloid)")
	build_monument(W, 32,  114, "purple",  false, "quartz",  "Crystal Monument: Amethyst Quartz")

	W.sign_wall(-32, 1.32, 112, "s", "plaque",
		"# Emerald Monument (6/mmm)\nHexagonal beryl prism · Click crystal for card",
		"north monument emerald")
	W.sign_wall(0, 1.32, 115, "s", "plaque",
		"# Amber Monument (Mineraloid)\nAmorphous resin: no lattice · Contrast quartz & emerald",
		"north monument amber")
	W.sign_wall(32, 1.32, 112, "s", "plaque",
		"# Amethyst Quartz (3₁ / 3₂)\nChiral crystal helices · Click crystal for card",
		"north monument purple")

	-- Overlook benches, terrace topiaries, and flanking trees (inside X=-66..66, Z=91..142).
	for _, x0 in ipairs({ -34, -16, 14, 32 }) do
		for x = x0, x0 + 2 do W.set(x, 1, 133, "bench", FACE.s) end
	end
	for _, tx in ipairs({ -44, -22, -10, 10, 22, 44 }) do
		W.set(tx, 1, 98, "topiary")
	end
	for _, t in ipairs({
		{ -60, 104, 4 }, { -60, 118, 5 }, { -60, 132, 4 },
		{ 60, 104, 4 },  { 60, 118, 5 },  { 60, 132, 4 },
	}) do
		W.tree(t[1], t[2], t[3])
	end
end

---------------------------------------------------------------------------- public plan builder

local cached_plan

--- Builds (and memoizes) the complete deterministic Museum Campus plan.
function CL.build_plan(force)
	if cached_plan and not force then return cached_plan end
	local W = make_writer()
	build_perimeter_and_side_doors(W)
	build_south_park(W)
	build_west_park(W)
	build_east_campus(W)
	build_north_promenade(W)
	local plan = W.finalize()
	cached_plan = plan
	return plan
end

--- Releases the memoized build plan after world construction completes.
function CL.clear_cache()
	cached_plan = nil
end

return CL
