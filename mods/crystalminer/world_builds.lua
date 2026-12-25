-- Themed architectural builds for all 23 symmetry worlds.
-- Pure Lua (zero Luanti core calls, zero global writes): decor.lua merges placements and keep-out
-- boxes before scattering trees and crystal formations; worlds.lua mounts signs and lectern books.

local WB = {}

local FACE = { n = 0, e = 1, s = 2, w = 3 }
local MIRROR_X_P2 = { [0] = 0, [1] = 3, [2] = 2, [3] = 1 }
local MIRROR_Z_P2 = { [0] = 2, [1] = 1, [2] = 0, [3] = 3 }
local ROT180_P2 = { [0] = 2, [1] = 3, [2] = 0, [3] = 1 }
local ROT90_P2  = { [0] = 3, [1] = 0, [2] = 1, [3] = 2 }
local ROT270_P2 = { [0] = 1, [1] = 2, [2] = 3, [3] = 0 }

-- Exact (b.cx, cz) world centres and 5x5 continent grid positions (160-block spacing),
-- used by decor.lua for road/belvedere adjacency and when D.island is called without area_id.
local CENTRES = {
	{ id = "mirror_plaza",       cx = 400,  cz = 400,  gx = 0, gz = 0 },
	{ id = "twofold_yard",       cx = 560,  cz = 400,  gx = 1, gz = 0 },
	{ id = "fourfold_tower",     cx = 720,  cz = 400,  gx = 2, gz = 0 },
	{ id = "inversion_core",     cx = 880,  cz = 400,  gx = 3, gz = 0 },
	{ id = "translation_hall",   cx = 1039, cz = 399,  gx = 4, gz = 0 },
	{ id = "twin_mirrors",       cx = 400,  cz = 560,  gx = 0, gz = 1 },
	{ id = "monoclinic_cube",    cx = 560,  cz = 560,  gx = 1, gz = 1 },
	{ id = "square_court",       cx = 720,  cz = 560,  gx = 2, gz = 1 },
	{ id = "orthorhombic_cube",  cx = 880,  cz = 560,  gx = 3, gz = 1 },
	{ id = "diagonal_cube",      cx = 1040, cz = 560,  gx = 4, gz = 1 },
	{ id = "rotoinversion_room", cx = 400,  cz = 720,  gx = 0, gz = 2 },
	{ id = "bar_three_room",     cx = 560,  cz = 720,  gx = 1, gz = 2 },
	{ id = "kaleidoscope",       cx = 720,  cz = 720,  gx = 2, gz = 2 },
	{ id = "impossible_room",    cx = 880,  cz = 720,  gx = 3, gz = 2 },
	{ id = "screw_hall",         cx = 1039, cz = 719,  gx = 4, gz = 2 },
	{ id = "glide_hall",         cx = 399,  cz = 879,  gx = 0, gz = 3 },
	{ id = "spiral_tower",       cx = 559,  cz = 879,  gx = 1, gz = 3 },
	{ id = "mystery_lab",        cx = 720,  cz = 880,  gx = 2, gz = 3 },
	{ id = "free_lab",           cx = 880,  cz = 880,  gx = 3, gz = 3 },
	{ id = "mirror_tiles",       cx = 1039, cz = 879,  gx = 4, gz = 3 },
	{ id = "glide_tiles",        cx = 399,  cz = 1039, gx = 0, gz = 4 },
	{ id = "pinwheel_tiles",     cx = 559,  cz = 1039, gx = 1, gz = 4 },
	{ id = "weave_tiles",        cx = 719,  cz = 1039, gx = 2, gz = 4 },
}

WB.CENTRES = CENTRES
WB.ALL_IDS = {}
local GRID_BY_ID, GRID_BY_CELL = {}, {}
for i, c in ipairs(CENTRES) do
	WB.ALL_IDS[i] = c.id
	c.gcx = 400 + c.gx * 160
	c.gcz = 400 + c.gz * 160
	GRID_BY_ID[c.id] = c
	GRID_BY_CELL[c.gx .. "," .. c.gz] = c.id
end
for _, c in ipairs(CENTRES) do
	c.adj = {
		n = GRID_BY_CELL[c.gx .. "," .. (c.gz + 1)],
		s = GRID_BY_CELL[c.gx .. "," .. (c.gz - 1)],
		e = GRID_BY_CELL[(c.gx + 1) .. "," .. c.gz],
		w = GRID_BY_CELL[(c.gx - 1) .. "," .. c.gz],
	}
end

--- Resolves an area_id from a decor.extent(r) bounding table.
function WB.resolve(b)
	if not b then return nil end
	local cz = math.floor((b.z0 + b.z1) / 2)
	for _, c in ipairs(CENTRES) do
		if math.abs(b.cx - c.cx) <= 4 and math.abs(cz - c.cz) <= 4 then
			return c.id
		end
	end
	return nil
end

--- Returns continent grid metadata { id, cx, cz, gx, gz, gcx, gcz, adj = { n, s, e, w } }.
function WB.grid_info(id_or_b)
	local id = type(id_or_b) == "string" and id_or_b or WB.resolve(id_or_b)
	return id and GRID_BY_ID[id] or nil
end

---------------------------------------------------------------------------- builder context

local function is_crystal(n)
	return type(n) == "string" and n:sub(1, 8) == "crystal_" and n:sub(1, 12) ~= "crystal_ore_"
end

local function is_crystal_ore(n)
	return type(n) == "string" and n:sub(1, 12) == "crystal_ore_"
end

-- Per-world bookshelf book/label defaults (every book_id belongs to the 14-book catalog;
-- mystery_lab uses strictly neutral non-spoiler metadata).
local WORLD_SHELF = {
	mirror_plaza       = { "mirror_inversion_riddles", "Mirror Reflection Notes" },
	twofold_yard       = { "symmetry_cheat_sheet",     "Twofold Bistro Shelf" },
	fourfold_tower     = { "symmetry_cheat_sheet",     "Windmill Keeper's Shelf" },
	inversion_core     = { "mirror_inversion_riddles", "Inversion Archive Shelf" },
	translation_hall   = { "space_groups_230",         "Lattice Translation Shelf" },
	monoclinic_cube    = { "field_guide_habits",       "Gypsum Monograph Shelf" },
	rotoinversion_room = { "symmetry_cheat_sheet",     "Chalcopyrite Study Shelf" },
	bar_three_room     = { "hauy_dropped_calcite",     "Calcite & Dolomite Shelf" },
	impossible_room    = { "pentagon_tile_tragedy",    "Quasicrystal Study Shelf" },
	spiral_tower       = { "chirality_hands",          "Quartz Chirality Shelf" },
	mystery_lab        = { "museum_primer",            "Detective's Reference Shelf" },
	free_lab           = { "mirror_inversion_riddles", "Drafting Studio Shelf" },
	weave_tiles        = { "space_groups_guide",       "Wallpaper Patterns Shelf" },
}

local SPECIMEN_LABEL = {
	fluorite     = "Fluorite",
	pyrite       = "Pyrite",
	halite       = "Halite",
	quartz       = "Quartz",
	calcite      = "Calcite",
	dolomite     = "Dolomite",
	emerald      = "Emerald",
	chalcopyrite = "Chalcopyrite",
	gypsum       = "Gypsum",
	olivine      = "Olivine",
}

local CRYSTAL_DEFAULT_SPECIMEN = {
	crystal_amber   = "pyrite",
	crystal_emerald = "emerald",
	crystal_cyan    = "halite",
	crystal_purple  = "quartz",
	crystal_pink    = "fluorite",
}

local function new_ctx()
	local placements, keep, signs, lecterns = {}, {}, {}, {}
	local index, meta_map = {}, {}
	local ctx = { placements = placements, keep = keep, signs = signs, lecterns = lecterns }

	function ctx:put(x, y, z, n, p2)
		local k = x .. "," .. y .. "," .. z
		local existing = index[k]
		if existing then
			local prev = placements[existing].n
			if (prev == "display_case" and is_crystal(n)) or (is_crystal(prev) and n == "display_case") then
				error("vitrine voxel collision between " .. prev .. " and " .. n .. " at " .. k)
			end
			placements[existing] = { x = x, y = y, z = z, n = n, p2 = p2 }
		else
			local idx = #placements + 1
			placements[idx] = { x = x, y = y, z = z, n = n, p2 = p2 }
			index[k] = idx
		end
	end

	function ctx:clear(x, y, z)
		local k = x .. "," .. y .. "," .. z
		local existing = index[k]
		if existing then
			placements[existing].removed = true
			index[k] = nil
			meta_map[k] = nil
		end
	end

	function ctx:set_meta(x, y, z, fields)
		local k = x .. "," .. y .. "," .. z
		local entry = meta_map[k]
		if not entry then
			entry = { x = x, y = y, z = z, fields = {} }
			meta_map[k] = entry
		end
		for fk, fv in pairs(fields) do entry.fields[fk] = fv end
	end

	function ctx:fill(x0, x1, y0, y1, z0, z1, n, p2)
		for x = x0, x1 do
			for y = y0, y1 do
				for z = z0, z1 do self:put(x, y, z, n, p2) end
			end
		end
	end

	function ctx:reserve(x0, x1, z0, z1, pad)
		pad = pad or 1
		keep[#keep + 1] = { x0 - pad, x1 + pad, z0 - pad, z1 + pad }
	end

	function ctx:sign_wall(wx, wy, wz, dir, format, text, dy, opts)
		signs[#signs + 1] = { wall = { x = wx, y = wy, z = wz }, dir = dir, format = format, text = text, dy = dy, opts = opts }
	end

	function ctx:lectern(x, y, z, face, book_id, infotext)
		local p2 = FACE[face] or 0
		self:put(x, y, z, "lectern", p2)
		lecterns[#lecterns + 1] = { x = x, y = y, z = z, p2 = p2, book_id = book_id, infotext = infotext }
	end

	-- Strict 1-node-per-voxel vitrine: marble plinth at y, display_case at y+1, crystal at y+2.
	function ctx:vitrine(x, y, z, crystal_name, specimen)
		self:put(x, y, z, "marble")
		self:put(x, y + 1, z, "display_case")
		self:put(x, y + 2, z, crystal_name)
		local spec = specimen or CRYSTAL_DEFAULT_SPECIMEN[crystal_name] or "quartz"
		local label = SPECIMEN_LABEL[spec] or spec
		self:set_meta(x, y + 1, z, {
			interact = "specimen",
			specimen = spec,
			infotext = "Specimen Vitrine: " .. label .. " (click for mineral card)",
		})
	end

	function ctx:lantern_post(x, z, h, post)
		self:put(x, 1, z, "slate")
		for y = 2, h do self:put(x, y, z, post or "pillar") end
		self:put(x, h + 1, z, "lantern")
	end

	function ctx:pool(x0, x1, z0, z1, bed)
		for x = x0, x1 do
			for z = z0, z1 do
				local edge = (x == x0 or x == x1 or z == z0 or z == z1)
				self:put(x, 0, z, edge and "slate_tile" or (bed or "slate_tile"))
				self:put(x, 1, z, edge and "marble" or "water_tile")
			end
		end
	end

	-- Compact 3-wide solid plaque wall (y=1..3) facing dir ("n","s","e","w").
	function ctx:plaque_wall(wx, wz, dir, mat, text)
		mat = mat or "stone_brick"
		if dir == "n" or dir == "s" then
			for x = wx - 1, wx + 1 do
				self:put(x, 0, wz, "slate_tile")
				self:put(x, 1, wz, "slate")
				self:put(x, 2, wz, mat)
				self:put(x, 3, wz, "slate")
			end
		else
			for z = wz - 1, wz + 1 do
				self:put(wx, 0, z, "slate_tile")
				self:put(wx, 1, z, "slate")
				self:put(wx, 2, z, mat)
				self:put(wx, 3, z, "slate")
			end
		end
		self:sign_wall(wx, 2.0, wz, dir, "plaque", text)
	end

	function ctx:result(area_id)
		local clean, by_pos = {}, {}
		for _, p in ipairs(placements) do
			if not p.removed then
				clean[#clean + 1] = p
				by_pos[p.x .. "," .. p.y .. "," .. p.z] = p
			end
		end
		local shelf_spec = WORLD_SHELF[area_id] or { "symmetry_cheat_sheet", "Crystallography Shelf" }
		for _, p in ipairs(clean) do
			local k = p.x .. "," .. p.y .. "," .. p.z
			if not meta_map[k] then
				if p.n == "bookshelf" then
					self:set_meta(p.x, p.y, p.z, {
						book_id = shelf_spec[1],
						shelf_name = shelf_spec[2],
						infotext = "Bookshelf: " .. shelf_spec[2] .. " (click to read)",
					})
				elseif p.n == "chalkboard" then
					if area_id == "mystery_lab" then
						self:set_meta(p.x, p.y, p.z, {
							interact = "mystery_notebook",
							infotext = "Detective's Elimination Notebook (click to track clues)",
						})
					else
						self:set_meta(p.x, p.y, p.z, {
							interact = "bragg_lab",
							infotext = "Chalkboard: Bragg's Law Lab (click to open)",
						})
					end
				elseif p.n == "cafe_counter" then
					self:set_meta(p.x, p.y, p.z, {
						interact = "cafe_menu",
						infotext = "Café Bar: 14 Bravais Espresso Menu (click)",
					})
				elseif p.n == "display_case" then
					local above = by_pos[p.x .. "," .. (p.y + 1) .. "," .. p.z]
					local world_spec = (area_id == "monoclinic_cube" and "gypsum")
						or (area_id == "orthorhombic_cube" and "olivine")
						or nil
					local spec = world_spec or CRYSTAL_DEFAULT_SPECIMEN[above and above.n or ""] or "halite"
					local label = SPECIMEN_LABEL[spec] or spec
					self:set_meta(p.x, p.y, p.z, {
						interact = "specimen",
						specimen = spec,
						infotext = "Specimen Vitrine: " .. label .. " (click for mineral card)",
					})
				elseif p.n == "waystone" then
					self:set_meta(p.x, p.y, p.z, {
						interact = "continent_atlas",
						infotext = "Symmetry Continent Atlas (click to view map & travel)",
					})
				elseif is_crystal_ore(p.n) then
					self:set_meta(p.x, p.y, p.z, {
						interact = "geode_lab",
						infotext = "Crystal Ore Vein (click to inspect mineral)",
					})
				end
			end
		end
		local meta = {}
		for k, m in pairs(meta_map) do
			local p = by_pos[k]
			meta[#meta + 1] = {
				x = m.x, y = m.y, z = m.z,
				n = p and p.n or nil,
				p2 = p and p.p2 or nil,
				fields = m.fields,
			}
		end
		table.sort(meta, function(a, b)
			if a.z ~= b.z then return a.z < b.z end
			if a.y ~= b.y then return a.y < b.y end
			return a.x < b.x
		end)
		return { placements = clean, keep = keep, signs = signs, lecterns = lecterns, meta = meta }
	end

	return ctx
end

---------------------------------------------------------------------------- reusable architectural kits

-- Open-sided pavilion with corner piers, optional low parapet, pitched/flat roof and skylight.
local function pavilion(ctx, x0, x1, z0, z1, opts)
	local floor_mat = opts.floor or "plaza"
	local trim_mat = opts.trim or "slate_tile"
	local wall_mat = opts.wall or "stone_brick"
	local col_mat = opts.col or "pillar"
	local roof_mat = opts.roof or "copper_roof"
	local h = opts.h or 4
	local open_dir = opts.open -- side kept fully open ("n","s","e","w")
	local cx = math.floor((x0 + x1) / 2)
	local cz = math.floor((z0 + z1) / 2)

	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			ctx:put(x, 0, z, edge and trim_mat or floor_mat)
		end
	end
	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
			if corner then
				ctx:put(x, 1, z, "slate")
				for y = 2, h do ctx:put(x, y, z, col_mat) end
			elseif edge then
				local on_open = (open_dir == "e" and x == x1)
					or (open_dir == "w" and x == x0)
					or (open_dir == "n" and z == z1)
					or (open_dir == "s" and z == z0)
				local door_gap = (open_dir == "e" or open_dir == "w") and math.abs(z - cz) <= 1
					or (open_dir == "n" or open_dir == "s") and math.abs(x - cx) <= 1
				if opts.walled then
					if not (on_open and door_gap) then
						ctx:put(x, 1, z, "slate")
						for y = 2, h - 1 do
							local win = opts.windows and ((x == x0 or x == x1) and math.abs(z - cz) == 2
								or (z == z0 or z == z1) and math.abs(x - cx) == 2)
							ctx:put(x, y, z, win and "roof_glass" or wall_mat)
						end
						ctx:put(x, h, z, "slate")
					else
						ctx:put(x, h, z, "slate")
					end
				else
					if not on_open and not door_gap then
						ctx:put(x, 1, z, wall_mat)
					end
				end
			end
		end
	end
	-- Roof layer at h+1, optional stepped crown at h+2 (face-connected step ring).
	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			local inner = (x >= x0 + 2 and x <= x1 - 2 and z >= z0 + 2 and z <= z1 - 2)
			if opts.pitched then
				if edge or not inner then
					ctx:put(x, h + 1, z, roof_mat)
				end
				if not edge then
					ctx:put(x, h + 2, z, (opts.skylight and inner) and "roof_glass" or roof_mat)
				end
			else
				ctx:put(x, h + 1, z, (opts.skylight and inner) and "roof_glass" or roof_mat)
			end
		end
	end
	if opts.walled then
		ctx:put(x0 + 1, h, z0 + 1, "lantern")
		ctx:put(x1 - 1, h, z0 + 1, "lantern")
		ctx:put(x0 + 1, h, z1 - 1, "lantern")
		ctx:put(x1 - 1, h, z1 - 1, "lantern")
	end
	if opts.lanterns ~= false then
		ctx:put(x0, h + 2, z0, "lantern")
		ctx:put(x1, h + 2, z0, "lantern")
		ctx:put(x0, h + 2, z1, "lantern")
		ctx:put(x1, h + 2, z1, "lantern")
	end
	ctx:reserve(x0, x1, z0, z1, 1)
end

-- Walkable raised viewing terrace / balcony with stairs climbing cleanly 1 block per step.
-- stair_dir: direction player walks while climbing ("n" = z increases, "s" = z decreases).
local function viewing_balcony(ctx, x0, x1, z0, z1, deck_y, opts)
	local deck_mat = opts.deck or "plaza"
	local trim_mat = opts.trim or "slate_tile"
	local col_mat = opts.col or "pillar"
	local rail_mat = opts.rail or "marble"
	local step_mat = opts.step or "stone_brick"
	local face_dir = opts.face or "w" -- side facing the region (kept open to the view)
	-- Ground paving + corner support pillars.
	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			ctx:put(x, 0, z, edge and trim_mat or deck_mat)
		end
	end
	local corners = { { x0, z0 }, { x1, z0 }, { x0, z1 }, { x1, z1 } }
	for _, c in ipairs(corners) do
		ctx:put(c[1], 1, c[2], "slate")
		for y = 2, deck_y - 1 do ctx:put(c[1], y, c[2], col_mat) end
	end
	-- Deck slab at deck_y + balustrade at deck_y + 1.
	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			ctx:put(x, deck_y, z, edge and trim_mat or deck_mat)
			if edge then
				ctx:put(x, deck_y + 1, z, rail_mat)
			end
		end
	end
	for _, c in ipairs(corners) do
		ctx:put(c[1], deck_y + 2, c[2], "lantern")
	end
	-- Walkable staircase along the back edge (opposite face_dir), climbing north (+z).
	local sx = (face_dir == "w") and (x1 - 1) or (face_dir == "e") and (x0 + 1) or (x1 - 1)
	local stair_len = deck_y - 1
	local sz0 = z0 + 1
	for step = 1, stair_len do
		local sz = sz0 + step - 1
		if sz <= z1 - 1 then
			for y = 1, step do ctx:put(sx, y, sz, step_mat) end
			-- Keep headroom through the deck slab above each stair step!
			for y = step + 1, deck_y + 2 do ctx:clear(sx, y, sz) end
		end
	end
	-- Clear entry onto deck at top of stairs.
	local top_z = sz0 + stair_len
	if top_z <= z1 - 1 then
		ctx:clear(sx, deck_y + 1, top_z)
		ctx:clear(sx, deck_y + 2, top_z)
	end
	-- Bench on the viewing edge.
	local bx = (face_dir == "w") and (x0 + 2) or (face_dir == "e") and (x1 - 2) or math.floor((x0 + x1) / 2)
	local bz = (face_dir == "s") and (z0 + 2) or math.floor((z0 + z1) / 2)
	if face_dir == "w" or face_dir == "e" then
		for z = bz - 1, bz + 1 do ctx:put(bx, deck_y + 1, z, "bench", FACE[face_dir]) end
	else
		for x = bx - 1, bx + 1 do ctx:put(x, deck_y + 1, bz, "bench", FACE[face_dir]) end
	end
	-- Ground floor sheltered bench / lanterns.
	ctx:put(math.floor((x0 + x1) / 2), 1, z0 + 1, "lantern")
	ctx:reserve(x0, x1, z0, z1, 1)
end

-- Copies a list of relative block specs { dx, y, dz, n, p2 } with a transform into ctx.
local function emit_transformed(ctx, list, origin_x, origin_z, mode)
	for _, b in ipairs(list) do
		local dx, y, dz, n, p2 = b[1], b[2], b[3], b[4], b[5]
		if mode == "id" then
			ctx:put(origin_x + dx, y, origin_z + dz, n, p2)
		elseif mode == "mx" then
			ctx:put(origin_x - dx, y, origin_z + dz, n, p2 and MIRROR_X_P2[p2] or p2)
		elseif mode == "mz" then
			ctx:put(origin_x + dx, y, origin_z - dz, n, p2 and MIRROR_Z_P2[p2] or p2)
		elseif mode == "rot180" then
			ctx:put(origin_x - dx, y, origin_z - dz, n, p2 and ROT180_P2[p2] or p2)
		elseif mode == "rot90" then
			ctx:put(origin_x - dz, y, origin_z + dx, n, p2 and ROT90_P2[p2] or p2)
		elseif mode == "rot270" then
			ctx:put(origin_x + dz, y, origin_z - dx, n, p2 and ROT270_P2[p2] or p2)
		end
	end
end

-- Reserves a relative bounding box under any emit_transformed symmetry mode.
local function reserve_transformed(ctx, x0, x1, z0, z1, ox, oz, mode, pad)
	local pts
	if mode == "id" then
		pts = { { ox + x0, oz + z0 }, { ox + x1, oz + z1 } }
	elseif mode == "mx" then
		pts = { { ox - x0, oz + z0 }, { ox - x1, oz + z1 } }
	elseif mode == "mz" then
		pts = { { ox + x0, oz - z0 }, { ox + x1, oz - z1 } }
	elseif mode == "rot180" then
		pts = { { ox - x0, oz - z0 }, { ox - x1, oz - z1 } }
	elseif mode == "rot90" then
		pts = { { ox - z0, oz + x0 }, { ox - z1, oz + x1 } }
	elseif mode == "rot270" then
		pts = { { ox + z0, oz - x0 }, { ox + z1, oz - x1 } }
	end
	ctx:reserve(math.min(pts[1][1], pts[2][1]), math.max(pts[1][1], pts[2][1]),
		math.min(pts[1][2], pts[2][2]), math.max(pts[1][2], pts[2][2]), pad or 1)
end

-- Builds a 9x9 corner pergola / crystal obelisk alcove motif centred at relative (ox, oz).
-- Supports both chiral/asymmetric (for m, 2, 4, p4, pgg, Pa) and symmetric (for mm2, 4mm, mmm, m-3m, pmm, p4g) modes.
local function make_corner_pergola_motif(ox, oz, opts)
	local m = {}
	local function add(dx, y, dz, n, p2) m[#m + 1] = { ox + dx, y, oz + dz, n, p2 } end
	local floor_mat = opts.floor or "plaza"
	local trim_mat  = opts.trim or "slate_tile"
	local center_mat = opts.center or floor_mat
	local base_mat  = opts.base or "slate"
	local col_mat   = opts.col or "pillar"
	local roof_mat  = opts.roof or "copper_roof"
	local beam_mat  = opts.beam or roof_mat
	local h = opts.h or 4
	local col = opts.crystal or "cyan"
	local ore = opts.ore or ("crystal_ore_" .. (col == "pink" and "purple" or col))
	local spire_h = opts.spire_h or 1
	local symmetric = opts.symmetric == true
	for dx = -4, 4 do
		for dz = -4, 4 do
			local edge = (math.abs(dx) == 4 or math.abs(dz) == 4)
			local corner = (math.abs(dx) == 4 and math.abs(dz) == 4)
			local inner = (math.abs(dx) <= 1 and math.abs(dz) <= 1)
			add(dx, 0, dz, edge and trim_mat or (inner and center_mat or floor_mat))
			if corner then
				add(dx, 1, dz, base_mat)
				for y = 2, h do add(dx, y, dz, col_mat) end
				add(dx, h + 1, dz, roof_mat)
				add(dx, h + 2, dz, "lantern")
			elseif edge then
				if opts.parapet and (math.abs(dx) >= 2 and math.abs(dz) == 4 or math.abs(dz) >= 2 and math.abs(dx) == 4) then
					add(dx, 1, dz, opts.parapet)
				end
				add(dx, h + 1, dz, beam_mat)
			else
				local oculus = (not opts.no_spire) and (dx == 0 and dz == 0)
				if not oculus then
					if opts.open_roof then
						if dx == 0 or dz == 0 then add(dx, h + 1, dz, beam_mat) end
					else
						local skylight = (math.abs(dx) <= 1 and math.abs(dz) <= 1)
						add(dx, h + 1, dz, skylight and "roof_glass" or roof_mat)
					end
				end
			end
		end
	end
	if not opts.no_spire then
		-- Central stepped crystal obelisk (max height 2 + spire_h + 1 <= 7, safe even for b.y1 = 1 gardens).
		add(0, 1, 0, opts.plinth or "marble")
		add(0, 2, 0, ore)
		for y = 3, 2 + spire_h do add(0, y, 0, "crystal_block_" .. col) end
		add(0, 3 + spire_h, 0, "crystal_" .. col)
	end
	if symmetric then
		-- Exact D4-symmetric benches & corner planters/vitrines.
		for _, off in ipairs({ { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } }) do
			if opts.vitrines then
				add(off[1], 1, off[2], "marble")
				add(off[1], 2, off[2], "display_case")
				add(off[1], 3, off[2], "crystal_" .. col)
			else
				add(off[1], 1, off[2], opts.accent or "topiary")
			end
		end
		add(-3, 1, 0, "bench", FACE.e)
		add(3, 1, 0, "bench", FACE.w)
		add(0, 1, -3, "bench", FACE.n)
		add(0, 1, 3, "bench", FACE.s)
	else
		-- Deliberately chiral/asymmetric furnishing so m / 2 / 4 / Pa / pgg transforms are unmistakable!
		if opts.vitrine ~= false then
			add(2, 1, -2, "marble")
			add(2, 2, -2, "display_case")
			add(2, 3, -2, "crystal_" .. col)
		end
		if opts.study then
			add(-3, 1, -3, "bookshelf"); add(-3, 2, -3, "bookshelf")
			add(-2, 1, 2, "table")
			add(-3, 1, 2, "chair_node", FACE.e)
			add(-1, 1, 2, "chair_node", FACE.w)
		else
			add(-3, 1, -2, "bench", FACE.e)
			add(-3, 1, -1, "bench", FACE.e)
			add(-2, 1, 3, "bench", FACE.s)
			add(-1, 1, 3, "bench", FACE.s)
		end
		add(3, 1, 2, opts.accent or "topiary")
		add(-2, 1, -3, opts.flower or "flower_blue")
		if opts.chiral_arm then
			add(3, 1, 0, "hedge"); add(3, 1, 1, "hedge"); add(2, 1, 1, opts.flower or "flower_pink")
		end
	end
	return m
end

-- Emits a 9x9 corner pergola across a list of symmetry modes and reserves each image.
local function emit_corner_set(ctx, cx, cz, ox, oz, modes, opts)
	local motif = make_corner_pergola_motif(ox, oz, opts)
	for _, mode in ipairs(modes) do
		emit_transformed(ctx, motif, cx, cz, mode)
		reserve_transformed(ctx, ox - 4, ox + 4, oz - 4, oz + 4, cx, cz, mode, 1)
	end
end

-- Builds a 9x9 flanking study alcove or crystal viewing terrace (e.g. north flanks clear of N road).
local function flanking_alcove(ctx, cx, cz, opts)
	local x0, x1, z0, z1 = cx - 4, cx + 4, cz - 4, cz + 4
	local floor_mat = opts.floor or "plaza"
	local trim_mat  = opts.trim or "slate_tile"
	local col_mat   = opts.col or "pillar"
	local roof_mat  = opts.roof or "copper_roof"
	local h = opts.h or 4
	local face_dir = opts.face or "s"
	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
			local inner = (math.abs(x - cx) <= 1 and math.abs(z - cz) <= 1)
			ctx:put(x, 0, z, edge and trim_mat or (inner and (opts.center or floor_mat) or floor_mat))
			if corner then
				ctx:put(x, 1, z, opts.base or "slate")
				for y = 2, h do ctx:put(x, y, z, col_mat) end
				ctx:put(x, h + 1, z, roof_mat)
				ctx:put(x, h + 2, z, "lantern")
			elseif edge then
				if opts.roof_ring ~= false then ctx:put(x, h + 1, z, roof_mat) end
				local on_back = (face_dir == "s" and z == z1) or (face_dir == "n" and z == z0)
				if on_back and math.abs(x - cx) <= 2 then
					ctx:put(x, 1, z, opts.wall or "stone_brick")
				end
			else
				if opts.roof_ring ~= false then
					ctx:put(x, h + 1, z, inner and "roof_glass" or roof_mat)
				end
			end
		end
	end
	local bz = (face_dir == "s") and (z1 - 1) or (z0 + 1)
	for x = cx - 1, cx + 1 do ctx:put(x, 1, bz, "bench", FACE[face_dir]) end
	if opts.vitrine_col then
		ctx:vitrine(cx - 2, 1, cz, "crystal_" .. opts.vitrine_col, opts.specimen)
	end
	if opts.study then
		ctx:put(cx + 2, 1, cz, "table")
		ctx:put(cx + 1, 1, cz, "chair_node", FACE.e)
		if not opts.no_shelf then
			ctx:put(cx + 3, 1, bz, "bookshelf")
			ctx:put(cx + 3, 2, bz, "bookshelf")
		end
	else
		ctx:put(cx + 2, 1, cz, "topiary")
	end
	ctx:reserve(x0, x1, z0, z1, 1)
end

-- Places one glowing Symmetry Continent Atlas waystone east of each world's arrival plaza,
-- strictly outside plaza+3 (x >= b.cx + 11) and approach sightlines (b.cx - 7..b.cx + 7).
-- Aligned to plaza.z1 - 1 so players walk straight east between the east sign wall and NE lamp.
local function place_world_waystone(ctx, b, plaza)
	if not plaza then return end
	local wx, wz = b.cx + 12, plaza.z1 - 1
	for dx = -1, 1 do
		for dz = -1, 1 do
			ctx:put(wx + dx, 0, wz + dz, (dx == 0 and dz == 0) and "marble" or "slate_tile")
		end
	end
	ctx:put(wx, 1, wz, "waystone", FACE.w)
	ctx:set_meta(wx, 1, wz, {
		interact = "continent_atlas",
		infotext = "Symmetry Continent Atlas (click to view map & travel)",
	})
	ctx:reserve(wx - 1, wx + 1, wz - 1, wz + 1, 1)
end

-- Exact 4-fold CHIRAL L-arm pinwheel bed (point group 4, zero mirrors).
local function chiral_pinwheel_bed(ctx, cx, cz, r, flower, crystal_col)
	for dx = -r, r do
		for dz = -r, r do
			local edge = (math.abs(dx) == r or math.abs(dz) == r)
			ctx:put(cx + dx, 0, cz + dz, edge and "slate_tile" or "path")
		end
	end
	-- Central hub (exact 4-fold).
	ctx:put(cx, 1, cz, "marble")
	ctx:put(cx, 2, cz, "crystal_block_" .. crystal_col)
	ctx:put(cx, 3, cz, "crystal_" .. crystal_col)
	-- One chiral L-arm motif in quadrant (+dx, +dz), rotated 4 times by (dx, dz) -> (-dz, dx).
	local arm = {
		{ 1, 0, "hedge" }, { 2, 0, "hedge" }, { 3, 0, "hedge" },
		{ 3, 1, "hedge" }, { 3, 2, "topiary" },
		{ 1, 1, flower }, { 2, 1, flower }, { 2, 2, flower },
	}
	if r >= 5 then
		arm[#arm + 1] = { 4, 0, "hedge" }
		arm[#arm + 1] = { 4, 1, "hedge" }
		arm[#arm + 1] = { 4, 2, "lantern" }
	end
	for _, m in ipairs(arm) do
		local x, z, n = m[1], m[2], m[3]
		for _ = 1, 4 do
			ctx:put(cx + x, 1, cz + z, n)
			x, z = -z, x
		end
	end
	-- Corner lanterns (4-fold symmetric).
	for _, c in ipairs({ { -r, -r }, { r, -r }, { -r, r }, { r, r } }) do
		ctx:put(cx + c[1], 1, cz + c[2], "slate")
		ctx:put(cx + c[1], 2, cz + c[2], "lantern")
	end
	ctx:reserve(cx - r, cx + r, cz - r, cz + r, 1)
end

---------------------------------------------------------------------------- all 23 world builders

local BUILDERS = {}

-- 1. Mirror Plaza (m): exact-mirror East/West twin gazebos (IDENTICAL colours, swapped handedness)
--    + North mirror reflecting pool.
BUILDERS.mirror_plaza = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- Build West gazebo as offsets relative to (cx, cz), then emit both identity and exact x-mirror!
	-- West gazebo spans dx = -34..-24 (width 11), dz = -5..5 (depth 11).
	local motif = {}
	local function add(dx, y, dz, n, p2) motif[#motif + 1] = { dx, y, dz, n, p2 } end
	for dx = -34, -24 do
		for dz = -5, 5 do
			local edge = (dx == -34 or dx == -24 or dz == -5 or dz == 5)
			local corner = (dx == -34 or dx == -24) and (dz == -5 or dz == 5)
			add(dx, 0, dz, edge and "slate_tile" or "plaza")
			if corner then
				add(dx, 1, dz, "slate")
				for y = 2, 4 do add(dx, y, dz, "pillar") end
				add(dx, 5, dz, "copper_roof")
				add(dx, 6, dz, "lantern")
			elseif edge then
				-- Keep inner side (dx == -24) open toward the mirror plane; solid back wall at dx == -34.
				if dx == -34 then
					add(dx, 1, dz, "slate")
					add(dx, 2, dz, "stone_brick")
					add(dx, 3, dz, "stone_brick")
					add(dx, 4, dz, "slate")
				elseif math.abs(dz) == 5 and dx >= -33 and dx <= -25 then
					if math.abs(dx + 29) >= 2 then add(dx, 1, dz, "stone_brick") end
				end
				add(dx, 5, dz, "copper_roof")
			else
				local inner = (dx >= -32 and dx <= -26 and dz >= -3 and dz <= 3)
				if not inner then add(dx, 5, dz, "copper_roof") end
				add(dx, 6, dz, inner and "roof_glass" or "copper_roof")
			end
		end
	end
	-- Chiral interior furniture (IDENTICAL colours across m: teal rug + cyan crystal vitrine!).
	for dx = -31, -27 do
		for dz = -1, 1 do add(dx, 1, dz, "rug_teal", FACE.e) end
	end
	-- Bookshelves asymmetrically along the SW corner; table+chair on NW; cyan vitrine on SE.
	add(-33, 1, -4, "bookshelf"); add(-33, 2, -4, "bookshelf")
	add(-32, 1, -4, "bookshelf"); add(-32, 2, -4, "bookshelf")
	add(-31, 1, 3, "table")
	add(-30, 1, 3, "chair_node", FACE.w)
	add(-32, 1, 3, "chair_node", FACE.e)
	-- Strict 1-node-per-voxel cyan crystal vitrine on the SE corner.
	add(-26, 1, -3, "marble")
	add(-26, 2, -3, "display_case")
	add(-26, 3, -3, "crystal_cyan")
	-- Topiary on the NE corner + glowing cyan finial on roof centre.
	add(-26, 1, 3, "topiary")
	add(-29, 7, 0, "crystal_block_cyan")
	add(-29, 8, 0, "crystal_cyan")
	-- Emit West (identity) and East (exact x-mirror across x = cx!).
	emit_transformed(ctx, motif, cx, cz, "id")
	emit_transformed(ctx, motif, cx, cz, "mx")
	ctx:reserve(cx - 34, cx - 24, cz - 5, cz + 5, 1)
	ctx:reserve(cx + 24, cx + 34, cz - 5, cz + 5, 1)
	-- Mount plaques on the inner face of each back wall (clear open corridor in front!).
	ctx:sign_wall(cx - 34, 2.5, cz, "e", "plaque",
		"# West Mirror Gazebo\nMirror m swaps handedness while keeping colours identical.")
	ctx:sign_wall(cx + 34, 2.5, cz, "w", "plaque",
		"# East Mirror Gazebo\nCross west to compare: same colours, reversed left & right.")
	-- North mirror reflecting pool (symmetric across x = cx).
	ctx:pool(cx - 5, cx + 5, cz + 26, cz + 32, "slate_tile")
	ctx:put(cx - 6, 1, cz + 29, "topiary")
	ctx:put(cx + 6, 1, cz + 29, "topiary")
	ctx:lantern_post(cx - 6, cz + 26, 3)
	ctx:lantern_post(cx + 6, cz + 26, 3)
	for x = cx - 2, cx + 2 do ctx:put(x, 1, cz + 34, "bench", FACE.s) end
	ctx:reserve(cx - 6, cx + 6, cz + 26, cz + 34, 1)
	-- Enriched outer mirrored corner pergolas & specimen gardens (exact x-mirror across x = cx).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx" }, {
		floor = "plaza", trim = "slate_tile", center = "granite", col = "pillar",
		roof = "copper_roof", beam = "awning_teal", crystal = "cyan", spire_h = 2, study = true,
	})
	emit_corner_set(ctx, cx, cz, -52, -52, { "id", "mx" }, {
		floor = "granite", trim = "slate_tile", center = "plaza", col = "pillar",
		roof = "copper_roof", beam = "copper_roof", crystal = "cyan", spire_h = 1, accent = "moss_stone",
	})
end

-- 2. Twofold Yard (2): West open-air Twofold Bistro + East 180-degree rotated twin shed + mosaic_2 walk.
BUILDERS.twofold_yard = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- Define an asymmetric 11x11 bistro motif around local (0,0), then place at West (id) & East (rot180)!
	local motif = {}
	local function add(dx, y, dz, n, p2) motif[#motif + 1] = { dx, y, dz, n, p2 } end
	for dx = -5, 5 do
		for dz = -5, 5 do
			local edge = (dx == -5 or dx == 5 or dz == -5 or dz == 5)
			local corner = (dx == -5 or dx == 5) and (dz == -5 or dz == 5)
			local floor_n = edge and "slate_tile" or ((dx + dz) % 2 == 0 and "mosaic_2" or "plaza")
			add(dx, 0, dz, floor_n)
			if corner then
				add(dx, 1, dz, "slate")
				for y = 2, 4 do add(dx, y, dz, "wood_beam") end
				add(dx, 5, dz, "copper_roof")
				add(dx, 6, dz, "lantern")
			elseif edge then
				if dx == -5 then
					add(dx, 1, dz, "slate")
					add(dx, 2, dz, "brick_warm")
					add(dx, 3, dz, "brick_warm")
					add(dx, 4, dz, "wood_beam")
				elseif dz == 5 and math.abs(dx) <= 3 then
					add(dx, 1, dz, "brick_warm")
					add(dx, 2, dz, "brick_warm")
				elseif dz == -5 and math.abs(dx) >= 2 then
					add(dx, 1, dz, "brick_warm")
				end
				add(dx, 5, dz, "wood_beam")
			else
				add(dx, 5, dz, ((dx + dz) % 2 == 0) and "roof_glass" or "wood_beam")
			end
		end
	end
	-- Bistro interior: north espresso bar + chalkboard, south-east bistro table on amber rug, topiary.
	for dx = -2, 2 do add(dx, 1, 3, "cafe_counter", FACE.s) end
	add(0, 2, 5, "chalkboard")
	for dx = 0, 2 do
		for dz = -3, -1 do add(dx, 1, dz, "rug_amber", FACE.n) end
	end
	add(1, 1, -2, "table")
	add(1, 1, -3, "chair_node", FACE.n)
	add(1, 1, -1, "chair_node", FACE.s)
	add(-3, 1, -3, "bookshelf")
	add(-3, 2, -3, "bookshelf")
	add(4, 1, 3, "topiary")
	-- Place West Bistro at (cx-29, cz) and East 180-degree rotated twin shed at (cx+29, cz).
	emit_transformed(ctx, motif, cx - 29, cz, "id")
	emit_transformed(ctx, motif, cx + 29, cz, "rot180")
	ctx:reserve(cx - 34, cx - 24, cz - 5, cz + 5, 1)
	ctx:reserve(cx + 24, cx + 34, cz - 5, cz + 5, 1)
	ctx:sign_wall(cx - 34, 2.5, cz, "e", "plaque",
		"# Twofold Bistro (2)\nClick the bar for espresso · East twin is rotated 180°.")
	ctx:sign_wall(cx + 34, 2.5, cz, "w", "plaque",
		"# 180° Rotated Twin Shed\nHalf a turn swaps north and south without mirroring hands.")
	-- North mosaic_2 walk.
	for x = cx - 6, cx + 6 do
		for z = cz + 26, cz + 30 do
			local edge = (x == cx - 6 or x == cx + 6 or z == cz + 26 or z == cz + 30)
			ctx:put(x, 0, z, edge and "slate_tile" or ((x + z) % 2 == 0 and "mosaic_2" or "plaza"))
		end
	end
	ctx:lantern_post(cx - 6, cz + 26, 3, "wood_beam")
	ctx:lantern_post(cx + 6, cz + 26, 3, "wood_beam")
	for x = cx - 2, cx + 2 do ctx:put(x, 1, cz + 30, "bench", FACE.s) end
	ctx:reserve(cx - 6, cx + 6, cz + 26, cz + 30, 1)
	-- Enriched 180-degree rotated outer corner bistro study pergolas & amber crystal groves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "slate_tile", center = "mosaic_2", col = "wood_beam",
		roof = "copper_roof", beam = "awning_red", crystal = "amber", spire_h = 1, study = true,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "sandstone", trim = "slate_tile", center = "mosaic_2", col = "wood_beam",
		roof = "copper_roof", beam = "wood_beam", crystal = "amber", spire_h = 2, accent = "topiary",
	})
end

-- 3. Fourfold Tower (4): West Windmill Keeper's Cottage + East chiral 4-fold pinwheel garden + North gazebo.
BUILDERS.fourfold_tower = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West Windmill Keeper's Cottage (11x11).
	local wx0, wx1, wz0, wz1 = cx - 34, cx - 24, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "planks", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, pitched = true,
	})
	-- Decorative wooden 4-blade windmill vane on the west roof crest (purely chiral 4-fold motif!).
	local vx, vy, vz = wx0 + 5, 9, cz
	ctx:put(vx, 7, vz, "wood_beam")
	ctx:put(vx, 8, vz, "wood_beam")
	ctx:put(vx, vy, vz, "slate")
	local vane = { { 1, 0 }, { 2, 0 }, { 2, 1 } }
	for _, v in ipairs(vane) do
		local dx, dz = v[1], v[2]
		for _ = 1, 4 do
			ctx:put(vx + dx, vy, vz + dz, "planks")
			dx, dz = -dz, dx
		end
	end
	-- Interior cottage furnishings.
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.e) end
	end
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 1, 1, wz0 + 2, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 2, "bookshelf")
	ctx:put(wx0 + 4, 1, wz1 - 2, "table")
	ctx:put(wx0 + 3, 1, wz1 - 2, "chair_node", FACE.e)
	ctx:put(wx0 + 5, 1, wz1 - 2, "chair_node", FACE.w)
	ctx:put(wx0 + 2, 2, wz0, "chalkboard")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Windmill Keeper's Cottage\nOne sail turns into four by 90° · Hides a 2-fold axis inside.")
	-- East chiral 4-fold compass-pinwheel garden (exact point group 4, zero mirrors).
	chiral_pinwheel_bed(ctx, cx + 29, cz, 5, "flower_blue", "cyan")
	ctx:plaque_wall(cx + 22, cz, "w", "stone_brick",
		"# Chiral Pinwheel Garden\nExact 4-fold with zero mirrors: turn 90° to match.")
	ctx:reserve(cx + 21, cx + 23, cz - 2, cz + 2, 1)
	-- North open Wind-Watch Gazebo (no mirrors claimed; neutral travertine/slate floor).
	pavilion(ctx, cx - 4, cx + 4, cz + 25, cz + 33, {
		floor = "plaza", trim = "slate_tile", wall = "stone_brick", col = "pillar",
		roof = "copper_roof", h = 4, open = "s", skylight = true,
	})
	for x = cx - 2, cx + 2 do ctx:put(x, 1, cz + 31, "bench", FACE.s) end
	-- Enriched 4-fold chiral corner pinwheel pergolas (exact point group 4, zero mirrors).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot90", "rot180", "rot270" }, {
		floor = "plaza", trim = "slate_tile", center = "granite", col = "wood_beam",
		roof = "copper_roof", beam = "awning_teal", crystal = "cyan", spire_h = 2, chiral_arm = true,
	})
end

-- 4. Inversion Core (-1): West Study Pavilion + East "Upside-Down" folly + North stargazer deck.
BUILDERS.inversion_core = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West Study Pavilion (dark slate base, light plaster walls, bright marble cornice).
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "plaster", col = "pillar",
		roof = "marble", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_teal", FACE.e) end
	end
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 1, 1, wz1 - 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz1 - 1, "bookshelf")
	ctx:put(wx0 + 5, 1, wz0 + 2, "table")
	ctx:put(wx0 + 4, 1, wz0 + 2, "chair_node", FACE.e)
	ctx:lectern(wx0 + 7, 1, cz, "w", "mirror_inversion_riddles", "Field Book: Mirror & Inversion Riddles (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Inversion Study Pavilion\nInversion (-1) sends (x, y, z) through centre to (-x, -y, -z).")
	-- East "Upside-Down" Folly (bright marble plinth below, dark heavy slate foundation on top!).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 5, cz + 5
	for x = ex0, ex1 do
		for z = ez0, ez1 do
			local edge = (x == ex0 or x == ex1 or z == ez0 or z == ez1)
			local corner = (x == ex0 or x == ex1) and (z == ez0 or z == ez1)
			ctx:put(x, 0, z, edge and "marble" or "plaza")
			if corner then
				ctx:put(x, 1, z, "marble")
				for y = 2, 4 do ctx:put(x, y, z, "pillar") end
				ctx:put(x, 5, z, "slate")
				ctx:put(x, 6, z, "slate")
			elseif edge then
				if x == ex1 then
					ctx:put(x, 1, z, "marble")
					ctx:put(x, 2, z, "plaster")
					ctx:put(x, 3, z, "plaster")
					ctx:put(x, 4, z, "slate")
				elseif x ~= ex0 and math.abs(x - (ex0 + 5)) >= 2 then
					ctx:put(x, 4, z, "slate")
				end
				ctx:put(x, 5, z, "slate")
			else
				ctx:put(x, 5, z, "slate_tile")
				ctx:put(x, 6, z, "slate")
			end
		end
	end
	ctx:put(ex0 + 2, 1, ez0 + 2, "crystal_block_purple")
	ctx:put(ex0 + 2, 1, ez1 - 2, "crystal_block_purple")
	ctx:put(ex0 + 5, 1, ez0 + 2, "bench", FACE.n)
	ctx:put(ex0 + 5, 1, ez1 - 2, "bench", FACE.s)
	ctx:put(ex0 + 5, 7, cz, "lantern")
	ctx:put(ex0 + 1, 7, ez0 + 1, "lantern")
	ctx:put(ex0 + 1, 7, ez1 - 1, "lantern")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# The Upside-Down Folly\nHeavy slate on top, marble below: blueprints inverted by -1.")
	ctx:reserve(ex0, ex1, ez0, ez1, 1)
	-- North Stargazer Deck.
	for x = cx - 4, cx + 4 do
		for z = cz + 26, cz + 32 do
			local edge = (x == cx - 4 or x == cx + 4 or z == cz + 26 or z == cz + 32)
			ctx:put(x, 0, z, "slate_tile")
			ctx:put(x, 1, z, edge and "marble" or "plaza")
			if edge and z ~= cz + 26 then ctx:put(x, 2, z, "marble") end
		end
	end
	ctx:put(cx - 4, 3, cz + 32, "lantern")
	ctx:put(cx + 4, 3, cz + 32, "lantern")
	for x = cx - 2, cx + 2 do ctx:put(x, 2, cz + 30, "bench", FACE.s) end
	ctx:reserve(cx - 4, cx + 4, cz + 26, cz + 32, 1)
	-- Enriched inversion-paired corner pergolas: dark-base/light-crown (NW/SE) vs light-base/dark-crown (NE/SW).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "basalt", trim = "slate_tile", center = "plaza", base = "basalt", col = "pillar",
		roof = "calcite_snow", beam = "marble", crystal = "purple", spire_h = 2,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "marble", center = "calcite_snow", base = "marble", col = "pillar",
		roof = "basalt", beam = "slate", crystal = "purple", spire_h = 1, study = true,
	})
end

-- 5. Translation Hall (P1): East periodic row of 3 identical kiosks (spaced 10 along z)
--    + West Field Library (lectern: space_groups_230).
BUILDERS.translation_hall = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- East periodic row of 3 strictly identical 7x7 kiosks spaced by delta_z = 10.
	local kx = cx + 29
	for _, dz0 in ipairs({ -10, 0, 10 }) do
		local kz = cz + dz0
		for dx = -3, 3 do
			for dz = -3, 3 do
				local edge = (math.abs(dx) == 3 or math.abs(dz) == 3)
				local corner = (math.abs(dx) == 3 and math.abs(dz) == 3)
				ctx:put(kx + dx, 0, kz + dz, edge and "slate_tile" or "plaza")
				if corner then
					ctx:put(kx + dx, 1, kz + dz, "slate")
					for y = 2, 3 do ctx:put(kx + dx, y, kz + dz, "wood_beam") end
					ctx:put(kx + dx, 4, kz + dz, "copper_roof")
					ctx:put(kx + dx, 5, kz + dz, "lantern")
				elseif edge then
					if dx == 3 then
						ctx:put(kx + dx, 1, kz + dz, "slate")
						ctx:put(kx + dx, 2, kz + dz, "brick_warm")
						ctx:put(kx + dx, 3, kz + dz, "slate")
					end
					ctx:put(kx + dx, 4, kz + dz, "copper_roof")
				else
					ctx:put(kx + dx, 4, kz + dz, "roof_glass")
				end
			end
		end
		ctx:put(kx, 1, kz, "table")
		ctx:put(kx - 1, 1, kz, "chair_node", FACE.e)
		ctx:put(kx + 1, 1, kz + 2, "topiary")
		ctx:put(kx + 1, 1, kz - 2, "bookshelf")
		ctx:reserve(kx - 3, kx + 3, kz - 3, kz + 3, 1)
	end
	ctx:sign_wall(kx + 3, 2.0, cz, "w", "plaque",
		"# Periodic Kiosks (a = 10)\nThree identical booths 10 blocks apart · Pure P1 shift.")
	-- West Field Library (11x11) with lectern: space_groups_230.
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, pitched = true, skylight = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 2, cz + 2 do ctx:put(x, 1, z, "rug_teal", FACE.e) end
	end
	for z = wz0 + 1, wz0 + 3 do
		ctx:put(wx0 + 1, 1, z, "bookshelf"); ctx:put(wx0 + 1, 2, z, "bookshelf"); ctx:put(wx0 + 1, 3, z, "bookshelf")
	end
	for z = wz1 - 3, wz1 - 1 do
		ctx:put(wx0 + 1, 1, z, "bookshelf"); ctx:put(wx0 + 1, 2, z, "bookshelf"); ctx:put(wx0 + 1, 3, z, "bookshelf")
	end
	ctx:put(wx0 + 5, 1, wz0 + 2, "table")
	ctx:put(wx0 + 4, 1, wz0 + 2, "chair_node", FACE.e)
	ctx:put(wx0 + 5, 2, wz0, "chalkboard")
	ctx:lectern(wx0 + 7, 1, cz, "w", "space_groups_230", "Field Book: The 230 Space Groups (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Translation Field Library\nA crystal repeats a motif on a lattice · Click shelves to read.")
	-- Enriched pure-translation corner kiosks (4 strictly identical translated copies) + twin north alcoves.
	local k_motif = make_corner_pergola_motif(0, 0, {
		floor = "plaza", trim = "slate_tile", center = "granite", col = "wood_beam",
		roof = "copper_roof", beam = "copper_roof", crystal = "cyan", spire_h = 1, study = true,
	})
	for _, off in ipairs({ { -52, 52 }, { 52, 52 }, { -52, -52 }, { 52, -52 } }) do
		emit_transformed(ctx, k_motif, cx + off[1], cz + off[2], "id")
		ctx:reserve(cx + off[1] - 4, cx + off[1] + 4, cz + off[2] - 4, cz + off[2] + 4, 1)
	end
	flanking_alcove(ctx, cx - 17, cz + 32, {
		floor = "plaza", col = "wood_beam", wall = "brick_warm", face = "s", vitrine_col = "cyan", specimen = "halite", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 32, {
		floor = "plaza", col = "wood_beam", wall = "brick_warm", face = "s", vitrine_col = "cyan", specimen = "halite", study = true,
	})
end

-- 6. Twin Mirrors (mm2): 4 symmetrical corner cloister alcoves (reflecting across N-S & E-W)
--    + North H2O pergola.
BUILDERS.twin_mirrors = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- Define NW corner alcove at dx = -33..-25, dz = 25..33, then emit all 4 mm2 images!
	local motif = {}
	local function add(dx, y, dz, n, p2) motif[#motif + 1] = { dx, y, dz, n, p2 } end
	for dx = -33, -25 do
		for dz = 25, 33 do
			local edge = (dx == -33 or dx == -25 or dz == 25 or dz == 33)
			local corner = (dx == -33 or dx == -25) and (dz == 25 or dz == 33)
			add(dx, 0, dz, edge and "slate_tile" or "plaza")
			if corner then
				add(dx, 1, dz, "slate")
				for y = 2, 4 do add(dx, y, dz, "pillar") end
				add(dx, 5, dz, "copper_roof")
				add(dx, 6, dz, "lantern")
			elseif edge then
				if dx == -33 or dz == 33 then
					add(dx, 1, dz, "slate")
					add(dx, 2, dz, "stone_brick")
					add(dx, 3, dz, "stone_brick")
					add(dx, 4, dz, "slate")
				end
				add(dx, 5, dz, "copper_roof")
			else
				add(dx, 5, dz, "roof_glass")
			end
		end
	end
	for dx = -30, -28 do
		for dz = 28, 30 do add(dx, 1, dz, "rug_teal") end
	end
	add(-31, 1, 31, "topiary")
	add(-29, 1, 31, "bench", FACE.s)
	add(-28, 1, 31, "bench", FACE.s)
	add(-31, 1, 29, "bench", FACE.e)
	add(-31, 1, 28, "bench", FACE.e)
	-- Emit all 4 mm2 images: NW (id), NE (mx), SW (mz), SE (rot180).
	emit_transformed(ctx, motif, cx, cz, "id")
	emit_transformed(ctx, motif, cx, cz, "mx")
	emit_transformed(ctx, motif, cx, cz, "mz")
	emit_transformed(ctx, motif, cx, cz, "rot180")
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local ax0, ax1 = math.min(cx + sx * 33, cx + sx * 25), math.max(cx + sx * 33, cx + sx * 25)
			local az0, az1 = math.min(cz + sz * 33, cz + sz * 25), math.max(cz + sz * 33, cz + sz * 25)
			ctx:reserve(ax0, ax1, az0, az1, 1)
		end
	end
	ctx:sign_wall(cx - 33, 2.5, cz + 29, "e", "plaque",
		"# Cloister of Four Corners\nTwo perpendicular mirrors generate all four mm2 corners.")
	-- North H2O Pergola centered at (cx, cz + 29), symmetric across x = cx.
	local px0, px1, pz0, pz1 = cx - 5, cx + 5, cz + 26, cz + 32
	for x = px0, px1 do
		for z = pz0, pz1 do
			local edge = (x == px0 or x == px1 or z == pz0 or z == pz1)
			local corner = (x == px0 or x == px1) and (z == pz0 or z == pz1)
			ctx:put(x, 0, z, edge and "slate_tile" or "plaza")
			if corner then
				ctx:put(x, 1, z, "slate")
				for y = 2, 4 do ctx:put(x, y, z, "wood_beam") end
				ctx:put(x, 5, z, "lantern")
			end
			if edge then ctx:put(x, 4, z, "wood_beam") end
		end
	end
	for x = px0 + 1, px1 - 1, 2 do
		for z = pz0 + 1, pz1 - 1 do ctx:put(x, 4, z, "wood_beam") end
	end
	ctx:pool(cx - 3, cx + 3, cz + 27, cz + 31, "slate_tile")
	ctx:put(cx - 1, 1, pz1, "slate"); ctx:put(cx, 1, pz1, "slate"); ctx:put(cx + 1, 1, pz1, "slate")
	ctx:put(cx - 1, 2, pz1, "stone_brick"); ctx:put(cx, 2, pz1, "stone_brick"); ctx:put(cx + 1, 2, pz1, "stone_brick")
	ctx:put(cx - 1, 3, pz1, "slate"); ctx:put(cx, 3, pz1, "slate"); ctx:put(cx + 1, 3, pz1, "slate")
	ctx:sign_wall(cx, 2.2, pz1, "s", "plaque",
		"# H₂O Mirror Pergola (mm2)\nTwo mirrors at 90° always create a 2-fold axis where they meet.")
	ctx:reserve(px0, px1, pz0, pz1, 1)
	-- Enriched exact-mm2 outer corner crystal obelisk & specimen pavilions.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "marble", center = "granite", col = "slate_pillar",
		roof = "copper_roof", crystal = "cyan", spire_h = 2, symmetric = true, vitrines = true,
	})
end

-- 7. Monoclinic Cube (2/m): West Gypsum Conservatory (crystal_amber vitrines) + East two-level balcony (y=5).
BUILDERS.monoclinic_cube = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "stone_brick", col = "pillar",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 4, wx0 + 6 do
		for z = cz - 1, cz + 1 do ctx:put(x, 0, z, "mosaic_2") end
	end
	ctx:vitrine(wx0 + 3, 1, wz0 + 2, "crystal_amber", "gypsum")
	ctx:vitrine(wx0 + 3, 1, wz1 - 2, "crystal_amber", "gypsum")
	ctx:put(wx0 + 7, 1, wz0 + 2, "topiary")
	ctx:put(wx0 + 7, 1, wz1 - 2, "topiary")
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 1, 1, wz1 - 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz1 - 1, "bookshelf")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Gypsum Conservatory (2/m)\n2-fold axis plus mirror creates -1 · Click vitrines for cards.")
	-- East two-level viewing balcony (y = 5).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 5, cz + 5
	viewing_balcony(ctx, ex0, ex1, ez0, ez1, 5, { face = "w", deck = "plaza", rail = "marble" })
	ctx:plaque_wall(ex0 - 2, cz, "w", "stone_brick",
		"# Monoclinic Viewing Balcony\nClimb to level 5 to spot the horizontal mirror and 2-fold axis.")
	ctx:reserve(ex0 - 3, ex0 - 1, cz - 2, cz + 2, 1)
	-- Enriched 2-fold outer corner gypsum/amber pergolas + twin north viewing alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "sandstone", trim = "slate_tile", center = "mosaic_2", col = "pillar",
		roof = "copper_roof", crystal = "amber", spire_h = 1, study = true,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "granite", trim = "slate_tile", center = "mosaic_2", col = "pillar",
		roof = "copper_roof", crystal = "amber", spire_h = 2, accent = "moss_stone",
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "sandstone", center = "mosaic_2", face = "s", vitrine_col = "amber", specimen = "gypsum", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "sandstone", center = "mosaic_2", face = "s", vitrine_col = "amber", specimen = "gypsum",
	})
end

-- 8. Square Court (4mm): North/East/West formal mosaic_4 star pavilions + 8-lantern ring.
BUILDERS.square_court = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local function star_pavilion(pcx, pcz, open_dir)
		local x0, x1, z0, z1 = pcx - 4, pcx + 4, pcz - 4, pcz + 4
		for x = x0, x1 do
			for z = z0, z1 do
				local edge = (x == x0 or x == x1 or z == z0 or z == z1)
				local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
				local center3 = math.abs(x - pcx) <= 1 and math.abs(z - pcz) <= 1
				ctx:put(x, 0, z, edge and "slate_tile" or (center3 and "mosaic_4" or "plaza"))
				if corner then
					ctx:put(x, 1, z, "slate")
					for y = 2, 4 do ctx:put(x, y, z, "slate_pillar") end
					ctx:put(x, 5, z, "copper_roof")
					ctx:put(x, 6, z, "lantern")
				elseif edge then
					ctx:put(x, 5, z, "copper_roof")
				else
					local inner = math.abs(x - pcx) <= 1 and math.abs(z - pcz) <= 1
					if not inner then ctx:put(x, 5, z, "copper_roof") end
					ctx:put(x, 6, z, inner and "roof_glass" or "copper_roof")
				end
			end
		end
		ctx:put(pcx, 7, pcz, "crystal_block_cyan")
		ctx:put(pcx, 8, pcz, "crystal_cyan")
		if open_dir == "s" then
			for x = pcx - 1, pcx + 1 do ctx:put(x, 1, z1 - 1, "bench", FACE.s) end
		elseif open_dir == "e" then
			for z = pcz - 1, pcz + 1 do ctx:put(x0 + 1, 1, z, "bench", FACE.e) end
		elseif open_dir == "w" then
			for z = pcz - 1, pcz + 1 do ctx:put(x1 - 1, 1, z, "bench", FACE.w) end
		end
		ctx:reserve(x0, x1, z0, z1, 1)
	end
	star_pavilion(cx, cz + 29, "s")
	star_pavilion(cx - 29, cz, "e")
	star_pavilion(cx + 29, cz, "w")
	-- 8-lantern formal ring around Square Court (single exact 4mm general orbit of order 8).
	local ring_pts = {
		{ cx - 26, cz - 14 }, { cx - 26, cz + 14 }, { cx + 26, cz - 14 }, { cx + 26, cz + 14 },
		{ cx - 14, cz - 26 }, { cx - 14, cz + 26 }, { cx + 14, cz - 26 }, { cx + 14, cz + 26 },
	}
	for _, pt in ipairs(ring_pts) do
		ctx:lantern_post(pt[1], pt[2], 3, "pillar")
		ctx:reserve(pt[1], pt[1], pt[2], pt[2], 1)
	end
	ctx:plaque_wall(cx, cz + 35, "s", "stone_brick",
		"# Formal 4mm Star Pavilions\nA 4-fold axis plus one mirror generates all four mirrors.")
	ctx:reserve(cx - 2, cx + 2, cz + 34, cz + 36, 1)
	ctx:plaque_wall(cx - 35, cz, "e", "stone_brick",
		"# Symmetry of a Square (4mm)\n8 operations: 4 rotations and 4 mirrors in the eight-lamp ring.")
	ctx:reserve(cx - 36, cx - 34, cz - 2, cz + 2, 1)
	-- Enriched formal D4 (4mm) corner star pergolas with cyan crystal obelisks & specimen vitrines.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "slate_tile", center = "mosaic_4", col = "slate_pillar",
		roof = "copper_roof", crystal = "cyan", spire_h = 2, symmetric = true, vitrines = true,
	})
end

-- 9. Orthorhombic Cube (mmm): West Olivine Pavilion (crystal_emerald vitrines) + East viewing terrace (y=4).
BUILDERS.orthorhombic_cube = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "stone_brick", col = "marble",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_teal", FACE.e) end
	end
	ctx:vitrine(wx0 + 3, 1, wz0 + 2, "crystal_emerald", "olivine")
	ctx:vitrine(wx0 + 3, 1, wz1 - 2, "crystal_emerald", "olivine")
	ctx:put(wx0 + 7, 1, wz0 + 2, "topiary")
	ctx:put(wx0 + 7, 1, wz1 - 2, "topiary")
	ctx:lectern(wx0 + 6, 1, cz, "w", "field_guide_habits", "Field Book: Crystal Habits & Minerals (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Olivine Pavilion (mmm)\nThree right-angle mirrors, three 2-fold axes, and -1.")
	-- East viewing terrace (y = 4).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 5, cz + 5
	viewing_balcony(ctx, ex0, ex1, ez0, ez1, 4, { face = "w", deck = "plaza", rail = "marble" })
	ctx:plaque_wall(ex0 - 2, cz, "w", "stone_brick",
		"# Shoebox Viewing Terrace\nClimb to level 4 · Every shoebox shares orthorhombic mmm.")
	ctx:reserve(ex0 - 3, ex0 - 1, cz - 2, cz + 2, 1)
	-- Enriched exact-mmm corner olivine/emerald pergolas + symmetric north study alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "limestone_raw", center = "marble", col = "marble",
		roof = "copper_roof", crystal = "emerald", spire_h = 2, symmetric = true, vitrines = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "plaza", trim = "marble", col = "marble", face = "s", vitrine_col = "emerald", specimen = "olivine", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "plaza", trim = "marble", col = "marble", face = "s", vitrine_col = "emerald", specimen = "olivine", study = true,
	})
end

-- 10. Diagonal Cube (3): NE & SW cube-diagonal lookout towers + West mosaic_3 trigonal garden.
BUILDERS.diagonal_cube = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local function lookout_tower(tcx, tcz, view_dir)
		local x0, x1, z0, z1 = tcx - 4, tcx + 4, tcz - 4, tcz + 4
		viewing_balcony(ctx, x0, x1, z0, z1, 6, {
			face = view_dir, deck = "plaza", trim = "slate_tile", col = "wood_beam",
			rail = "marble", step = "stone_brick",
		})
		-- Diagonal beacon crystal crowning the outer corner along the cube diagonal.
		local bx = (view_dir == "w") and x1 or x0
		local bz = (view_dir == "w") and z1 or z0
		ctx:put(bx, 8, bz, "crystal_block_cyan")
		ctx:put(bx, 9, bz, "crystal_cyan")
	end
	lookout_tower(cx + 26, cz + 26, "w")
	lookout_tower(cx - 26, cz - 26, "e")
	ctx:plaque_wall(cx + 20, cz + 26, "w", "stone_brick",
		"# Northeast Diagonal Tower\nLook southwest: 120° around the diagonal cycles (x, y, z).")
	ctx:reserve(cx + 19, cx + 21, cz + 24, cz + 28, 1)
	-- West mosaic_3 trigonal garden centered at (cx - 29, cz + 8), well clear of SW tower (z <= cz - 22).
	local gx, gz = cx - 29, cz + 8
	for dx = -4, 4 do
		for dz = -4, 4 do
			local edge = (math.abs(dx) == 4 or math.abs(dz) == 4)
			ctx:put(gx + dx, 0, gz + dz, edge and "slate_tile" or ((dx + dz) % 2 == 0 and "mosaic_3" or "path"))
		end
	end
	ctx:vitrine(gx, 1, gz, "crystal_cyan", "fluorite")
	for _, off in ipairs({ { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } }) do
		ctx:put(gx + off[1], 1, gz + off[2], "topiary")
	end
	for _, off in ipairs({ { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 } }) do
		ctx:put(gx + off[1], 1, gz + off[2], "flower_blue")
	end
	for z = gz - 1, gz + 1 do ctx:put(gx - 3, 1, z, "bench", FACE.e) end
	ctx:lantern_post(gx + 4, gz - 4, 2)
	ctx:lantern_post(gx + 4, gz + 4, 2)
	ctx:reserve(gx - 4, gx + 4, gz - 4, gz + 4, 1)
	ctx:plaque_wall(gx - 6, gz, "e", "stone_brick",
		"# Trigonal Mosaic Garden\nFour 3-fold body diagonals define cubic crystal symmetry.")
	ctx:reserve(gx - 7, gx - 5, gz - 2, gz + 2, 1)
	-- Enriched trigonal corner obelisk groves, study pergolas, and diagonal viewing alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "granite", trim = "slate_tile", center = "mosaic_3", col = "pillar",
		roof = "copper_roof", crystal = "cyan", spire_h = 2, accent = "moss_stone",
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "limestone_raw", center = "mosaic_3", col = "wood_beam",
		roof = "copper_roof", crystal = "cyan", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "plaza", center = "mosaic_3", face = "s", vitrine_col = "cyan", specimen = "fluorite",
	})
	flanking_alcove(ctx, cx + 17, cz - 33, {
		floor = "plaza", center = "mosaic_3", face = "n", vitrine_col = "cyan", specimen = "halite",
	})
end

-- 11. Rotoinversion Room (-4): West Chalcopyrite Study (-42m contains -4) + East alternating high-low pergola.
BUILDERS.rotoinversion_room = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "slate_pillar",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.e) end
	end
	ctx:vitrine(wx0 + 3, 1, wz0 + 2, "crystal_amber", "chalcopyrite")
	ctx:vitrine(wx0 + 3, 1, wz1 - 2, "crystal_amber", "chalcopyrite")
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 5, 2, wz0, "chalkboard")
	ctx:lectern(wx0 + 7, 1, cz, "w", "symmetry_cheat_sheet", "Field Book: Symmetry Cheat Sheet (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Chalcopyrite Study (-42m)\nContains a -4 axis: quarter turn plus inversion · Click vitrines.")
	-- East alternating high-low pergola (11x11): tall piers at NE/SW (y=6), low piers at NW/SE (y=3).
	local ex, ez = cx + 30, cz
	for dx = -5, 5 do
		for dz = -5, 5 do
			local edge = (math.abs(dx) == 5 or math.abs(dz) == 5)
			ctx:put(ex + dx, 0, ez + dz, edge and "slate_tile" or "plaza")
		end
	end
	local piers = {
		{ -4, -4, 5, "purple" }, { 4, 4, 5, "purple" }, -- high pair (related by 2-fold = (-4)^2)
		{ -4, 4, 2, "pink" },    { 4, -4, 2, "pink" }, -- low pair (related by 2-fold = (-4)^2)
	}
	for _, pr in ipairs(piers) do
		local px, pz, h, col = ex + pr[1], ez + pr[2], pr[3], pr[4]
		ctx:put(px, 1, pz, "slate")
		for y = 2, h do ctx:put(px, y, pz, "pillar") end
		ctx:put(px, h + 1, pz, "crystal_block_" .. col)
		ctx:put(px, h + 2, pz, "crystal_" .. col)
	end
	-- Central pillar + alternating overhead crossbeams.
	ctx:put(ex, 1, ez, "marble")
	for y = 2, 4 do ctx:put(ex, y, ez, "slate_pillar") end
	ctx:put(ex, 5, ez, "lantern")
	for d = -4, 4 do
		ctx:put(ex + d, 5, ez, "wood_beam")
		ctx:put(ex, 3, ez + d, "wood_beam")
	end
	for z = ez - 1, ez + 1 do ctx:put(ex + 3, 1, z, "bench", FACE.w) end
	ctx:reserve(ex - 5, ex + 5, ez - 5, ez + 5, 1)
	ctx:plaque_wall(ex - 7, ez, "w", "stone_brick",
		"# High-Low Pergola (-4)\nTall & low piers alternate: doing -4 twice gives a 2-fold axis.")
	ctx:reserve(ex - 8, ex - 6, ez - 2, ez + 2, 1)
	-- Enriched alternating high-low corner pergolas (NE/SW tall, NW/SE low) + alternating north alcoves.
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "basalt", trim = "slate_tile", center = "plaza", col = "slate_pillar",
		roof = "copper_roof", h = 5, crystal = "purple", spire_h = 2,
	})
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "granite", trim = "slate_tile", center = "plaza", col = "pillar",
		roof = "copper_roof", h = 3, crystal = "pink", ore = "crystal_ore_amber", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "granite", col = "pillar", h = 3, face = "s", vitrine_col = "pink", specimen = "fluorite",
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "basalt", col = "slate_pillar", h = 5, face = "s", vitrine_col = "amber", specimen = "chalcopyrite", study = true,
	})
end

-- 12. Bar-Three Room (-3): West Dolomite (-3) & Calcite (-3m) marble cloister + East diagonal viewing deck (y=5).
BUILDERS.bar_three_room = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "marble", wall = "marble", col = "pillar",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 4, wx0 + 6 do
		for z = cz - 1, cz + 1 do ctx:put(x, 0, z, "mosaic_3") end
	end
	ctx:vitrine(wx0 + 3, 1, wz0 + 2, "crystal_emerald", "dolomite")
	ctx:vitrine(wx0 + 3, 1, wz1 - 2, "crystal_cyan", "calcite")
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 1, 1, wz1 - 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz1 - 1, "bookshelf")
	ctx:lectern(wx0 + 7, 1, cz, "w", "hauy_dropped_calcite", "Field Book: Haüy's Dropped Calcite (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Dolomite (-3) & Calcite (-3m)\nBoth hold a 3-fold axis and -1 · Click vitrines for cards.")
	-- East diagonal viewing deck (y = 5).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 5, cz + 5
	viewing_balcony(ctx, ex0, ex1, ez0, ez1, 5, { face = "w", deck = "plaza", rail = "marble" })
	for d = -2, 2 do ctx:put(ex0 + 5 + d, 5, cz + d, "slate_tile") end
	ctx:plaque_wall(ex0 - 2, cz, "w", "marble",
		"# Bar-Three Viewing Deck\nClimb to level 5: 120° plus inversion creates 6 copies.")
	ctx:reserve(ex0 - 3, ex0 - 1, cz - 2, cz + 2, 1)
	-- Enriched inversion-paired Dolomite/Calcite corner pergolas + twin north specimen alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "marble", center = "mosaic_3", base = "calcite_snow", col = "pillar",
		roof = "copper_roof", crystal = "emerald", spire_h = 2,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "limestone_raw", trim = "basalt", center = "mosaic_3", base = "basalt", col = "pillar",
		roof = "copper_roof", crystal = "cyan", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "plaza", trim = "marble", center = "mosaic_3", face = "s", vitrine_col = "emerald", specimen = "dolomite",
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "plaza", trim = "marble", center = "mosaic_3", face = "s", vitrine_col = "cyan", specimen = "calcite", study = true,
	})
end

-- 13. Kaleidoscope (m-3m): East/West twin prismatic crystal conservatories + North grand viewing balcony (y=6).
BUILDERS.kaleidoscope = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local function conservatory(x0, x1, z0, z1, open_dir, c1, s1, c2, s2, c3, s3)
		pavilion(ctx, x0, x1, z0, z1, {
			floor = "plaza", trim = "marble", wall = "marble", col = "pillar",
			roof = "copper_roof", h = 4, open = open_dir, walled = true, windows = true, skylight = true,
		})
		local pcx = math.floor((x0 + x1) / 2)
		for x = pcx - 1, pcx + 1 do
			for z = cz - 1, cz + 1 do ctx:put(x, 0, z, "mosaic_4") end
		end
		ctx:vitrine(pcx, 1, z0 + 2, c1, s1)
		ctx:vitrine(pcx, 1, z1 - 2, c2, s2)
		-- Place centre vitrine on the mosaic_4 hub (5 blocks from back wall: clear viewing corridor!).
		ctx:vitrine(pcx, 1, cz, c3, s3)
	end
	conservatory(cx - 35, cx - 25, cz - 5, cz + 5, "e",
		"crystal_cyan", "halite", "crystal_pink", "fluorite", "crystal_purple", "fluorite")
	conservatory(cx + 25, cx + 35, cz - 5, cz + 5, "w",
		"crystal_pink", "fluorite", "crystal_cyan", "halite", "crystal_purple", "fluorite")
	ctx:lectern(cx - 28, 1, cz, "w", "space_groups_guide", "Field Book: Space Groups Guide (click to read)")
	ctx:sign_wall(cx - 35, 2.5, cz, "e", "plaque",
		"# West Prismatic Conservatory\nFull cubic m-3m has 48 operations · Click vitrines for cards.")
	ctx:sign_wall(cx + 35, 2.5, cz, "w", "plaque",
		"# East Prismatic Conservatory\nCopper, iron, salt, and diamond share m-3m point symmetry.")
	-- North grand viewing balcony (y = 6).
	local nx0, nx1, nz0, nz1 = cx - 6, cx + 6, cz + 25, cz + 33
	viewing_balcony(ctx, nx0, nx1, nz0, nz1, 6, { face = "s", deck = "plaza", rail = "marble" })
	ctx:plaque_wall(cx, nz0 - 2, "s", "marble",
		"# Grand Kaleidoscope Balcony\nClimb to level 6 to watch one block bloom into 48 copies.")
	ctx:reserve(cx - 2, cx + 2, nz0 - 3, nz0 - 1, 1)
	-- Enriched grand cubic m-3m corner prismatic pavilions (exact D4 plan symmetry).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "marble", center = "mosaic_4", col = "slate_pillar",
		roof = "copper_roof", crystal = "cyan", spire_h = 2, symmetric = true, vitrines = true,
	})
end

-- 14. Impossible Room (1): West stepped hexagonal folly (mosaic_6) + East Quasicrystal Nook
--     (lectern: pentagon_tile_tragedy) with EXACT periodic-lattice wording!
BUILDERS.impossible_room = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West stepped hexagonal folly (11x11 octagonal/hexagonal stepped footprint).
	local hx, hz = cx - 29, cz
	for dx = -5, 5 do
		for dz = -5, 5 do
			local man = math.abs(dx) + math.abs(dz)
			if man <= 7 then
				local rim = (man == 7 or math.abs(dx) == 5 or math.abs(dz) == 5)
				ctx:put(hx + dx, 0, hz + dz, rim and "slate_tile" or ((dx + dz) % 2 == 0 and "mosaic_6" or "plaza"))
				if rim then
					local pier = (math.abs(dx) == 5 and math.abs(dz) == 2) or (math.abs(dz) == 5 and math.abs(dx) == 2)
					-- Open east doorway into the folly.
					if not (dx == 5 and math.abs(dz) <= 1) then
						ctx:put(hx + dx, 1, hz + dz, "slate")
						if pier then
							for y = 2, 3 do ctx:put(hx + dx, y, hz + dz, "pillar") end
							ctx:put(hx + dx, 5, hz + dz, "lantern")
						else
							ctx:put(hx + dx, 2, hz + dz, "stone_brick")
						end
					end
					ctx:put(hx + dx, 4, hz + dz, "copper_roof")
				else
					local inner = man <= 3
					local corbel = (man == 6 or math.abs(dx) == 4 or math.abs(dz) == 4)
					if corbel then ctx:put(hx + dx, 4, hz + dz, "copper_roof") end
					ctx:put(hx + dx, 5, hz + dz, inner and "roof_glass" or "copper_roof")
				end
			end
		end
	end
	-- Solid 3-wide west back wall for plaque inside the stepped folly.
	for dz = -1, 1 do
		ctx:put(hx - 5, 1, hz + dz, "slate")
		ctx:put(hx - 5, 2, hz + dz, "stone_brick")
		ctx:put(hx - 5, 3, hz + dz, "stone_brick")
	end
	ctx:put(hx, 6, hz, "crystal_block_purple")
	ctx:put(hx, 7, hz, "crystal_purple")
	ctx:sign_wall(hx - 5, 2.5, hz, "e", "plaque",
		"# Stepped Hexagonal Folly\nPeriodic lattices allow only 1-, 2-, 3-, 4-, and 6-fold axes. A 3D cubic block grid drops 6-fold too.")
	ctx:reserve(hx - 5, hx + 5, hz - 5, hz + 5, 1)
	-- East Quasicrystal Nook (11x11) with lectern: pentagon_tile_tragedy.
	local ex0, ex1, ez0, ez1 = cx + 24, cx + 34, cz - 5, cz + 5
	pavilion(ctx, ex0, ex1, ez0, ez1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "w", walled = true, windows = true, skylight = true,
	})
	for x = ex0 + 3, ex0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.w) end
	end
	ctx:put(ex1 - 1, 1, ez0 + 1, "bookshelf"); ctx:put(ex1 - 1, 2, ez0 + 1, "bookshelf")
	ctx:put(ex1 - 1, 1, ez1 - 1, "bookshelf"); ctx:put(ex1 - 1, 2, ez1 - 1, "bookshelf")
	ctx:put(ex0 + 5, 2, ez0, "chalkboard")
	ctx:vitrine(ex0 + 7, 1, ez1 - 2, "crystal_amber", "pyrite")
	ctx:lectern(ex0 + 3, 1, cz, "e", "pentagon_tile_tragedy", "Field Book: The Pentagon Tile Tragedy (click to read)")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# Quasicrystal Nook\nNo periodic 5-fold crystal exists, yet alloys show 10-fold diffraction.")
	-- Enriched hexagonal-mosaic & polyhedral corner pergolas + twin north quasicrystal study alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "basalt", trim = "limestone_raw", center = "mosaic_6", col = "pillar",
		roof = "copper_roof", crystal = "purple", spire_h = 2, accent = "moss_stone",
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "slate_tile", center = "mosaic_6", col = "wood_beam",
		roof = "copper_roof", crystal = "amber", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "plaza", center = "mosaic_6", col = "wood_beam", wall = "brick_warm", face = "s",
		vitrine_col = "purple", specimen = "quartz", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "plaza", center = "mosaic_6", col = "wood_beam", wall = "brick_warm", face = "s",
		vitrine_col = "amber", specimen = "pyrite",
	})
end

-- 15. Screw Hall (P2_1): West stepped screw-folly tower (y=10) + East Sucrose Tea Booth (cafe_counter).
BUILDERS.screw_hall = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West walkable stepped 2_1 screw-folly tower (9x9, y=1..10): alternating south-to-north and north-to-south flights!
	local tx, tz = cx - 30, cz
	local x0, x1, z0, z1 = tx - 4, tx + 4, tz - 4, tz + 4
	for x = x0, x1 do
		for z = z0, z1 do
			ctx:put(x, 0, z, (x == x0 or x == x1 or z == z0 or z == z1) and "slate_tile" or "plaza")
		end
	end
	-- Central 2_1 core column.
	for y = 1, 9 do ctx:put(tx, y, tz, (y % 2 == 0) and "slate_pillar" or "pillar") end
	ctx:put(tx, 10, tz, "crystal_block_amber")
	ctx:put(tx, 11, tz, "crystal_amber")
	-- Corner frame columns up to y=9 + horizontal timber tie-beams at y=4 (W/N/E) and y=8 (perimeter).
	for _, c in ipairs({ { x0, z0 }, { x1, z0 }, { x0, z1 }, { x1, z1 } }) do
		ctx:put(c[1], 1, c[2], "slate")
		for y = 2, 9 do ctx:put(c[1], y, c[2], "wood_beam") end
		ctx:put(c[1], 10, c[2], "lantern")
	end
	for x = x0 + 1, x1 - 1 do
		ctx:put(x, 4, z1, "wood_beam")
		ctx:put(x, 5, z1, "marble")
		ctx:put(x, 8, z0, "wood_beam")
		ctx:put(x, 8, z1, "wood_beam")
	end
	for z = z0 + 1, z1 - 1 do
		ctx:put(x0, 4, z, "wood_beam")
		ctx:put(x1, 4, z, "wood_beam")
		ctx:put(x0, 8, z, "wood_beam")
		ctx:put(x1, 8, z, "wood_beam")
	end
	-- Flight 1 (west lane x = tx-2, z = tz-2..tz+1, y = 1..4) -> North landing at y=4 (tx-3..tx+3, tz+2..tz+3).
	for i = 0, 3 do
		local sy, sz = 1 + i, tz - 2 + i
		ctx:put(tx - 2, sy, sz, "stone_brick")
		if sy > 1 then ctx:put(tx - 2, sy - 1, sz, "slate") end
	end
	for x = tx - 3, tx + 3 do
		for z = tz + 2, tz + 3 do ctx:put(x, 4, z, "plaza") end
	end
	ctx:put(tx, 4, tz + 1, "slate")
	-- Flight 2 (east lane x = tx+2, z = tz+1..tz-2, y = 5..8) -> South top deck at y=8 (tx-3..tx+3, tz-3..tz-2).
	for i = 0, 3 do
		local sy, sz = 5 + i, tz + 1 - i
		ctx:put(tx + 2, sy, sz, "stone_brick")
		ctx:put(tx + 2, sy - 1, sz, "slate")
	end
	for x = tx - 3, tx + 3 do
		for z = tz - 3, tz - 2 do ctx:put(x, 8, z, "plaza") end
	end
	ctx:put(tx, 8, tz - 1, "slate")
	-- Upper safety rail along south deck.
	for x = tx - 3, tx + 3 do ctx:put(x, 9, z0, "marble") end
	ctx:reserve(x0, x1, z0, z1, 1)
	ctx:plaque_wall(x1 + 2, tz, "e", "stone_brick",
		"# Screw-Folly Tower (2₁)\nTurn 180° and climb half a cell: two steps lift one full cell.")
	ctx:reserve(x1 + 1, x1 + 3, tz - 2, tz + 2, 1)
	-- East Sucrose Tea Booth (11x9, cafe_counter).
	local ex0, ex1, ez0, ez1 = cx + 24, cx + 34, cz - 4, cz + 4
	pavilion(ctx, ex0, ex1, ez0, ez1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "w", walled = true, windows = true, pitched = true,
	})
	for z = cz - 2, cz + 2 do ctx:put(ex1 - 2, 1, z, "cafe_counter", FACE.w) end
	ctx:put(ex0 + 5, 2, ez0, "chalkboard")
	for x = ex0 + 2, ex0 + 4 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.w) end
	end
	ctx:put(ex0 + 3, 1, cz - 2, "table")
	ctx:put(ex0 + 2, 1, cz - 2, "chair_node", FACE.e)
	ctx:put(ex0 + 3, 1, cz + 2, "table")
	ctx:put(ex0 + 2, 1, cz + 2, "chair_node", FACE.e)
	ctx:put(ex0 + 1, 1, ez0 + 1, "topiary")
	ctx:put(ex0 + 1, 1, ez1 - 1, "topiary")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# Sucrose Tea Booth (P2₁)\nSugar crystals climb a chiral 2₁ screw · Click bar for menu.")
	-- Enriched 2_1 screw-paired corner amber pergolas + twin north sucrose study alcoves.
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "rot180" }, {
		floor = "sandstone", trim = "slate_tile", center = "plaza", col = "wood_beam",
		roof = "copper_roof", beam = "awning_red", crystal = "amber", spire_h = 2,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id", "rot180" }, {
		floor = "plaza", trim = "slate_tile", center = "granite", col = "wood_beam",
		roof = "copper_roof", beam = "awning_teal", crystal = "amber", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 17, cz + 31, {
		floor = "sandstone", col = "wood_beam", wall = "brick_warm", face = "s",
		vitrine_col = "amber", specimen = "pyrite", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 31, {
		floor = "sandstone", col = "wood_beam", wall = "brick_warm", face = "s",
		vitrine_col = "amber", specimen = "calcite",
	})
end

-- 16. Glide Hall (Pa): East/West staggered footprint pergolas (mosaic_2) + North coastal shelter.
BUILDERS.glide_hall = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- Build West pergola centered at (cx - 29, cz - 3), then emit its exact glide reflection at (cx + 29, cz + 3)!
	local motif = {}
	local function add(dx, y, dz, n, p2) motif[#motif + 1] = { dx, y, dz, n, p2 } end
	for dx = -33, -25 do
		for dz = -9, 3 do
			local edge = (dx == -33 or dx == -25 or dz == -9 or dz == 3)
			local corner = (dx == -33 or dx == -25) and (dz == -9 or dz == 3)
			add(dx, 0, dz, edge and "slate_tile" or ((dx + dz) % 2 == 0 and "mosaic_2" or "plaza"))
			if corner or ((dx == -33 or dx == -25) and dz == -3) then
				add(dx, 1, dz, "slate")
				for y = 2, 4 do add(dx, y, dz, "wood_beam") end
				add(dx, 5, dz, "lantern")
			end
			if edge then add(dx, 4, dz, "wood_beam") end
		end
	end
	for dz = -8, 2, 2 do
		for dx = -32, -26 do add(dx, 4, dz, "wood_beam") end
	end
	-- Staggered footprint stepping-stone rugs inside the pergola (alternating left/right!).
	add(-30, 1, -7, "rug_teal"); add(-28, 1, -4, "rug_teal")
	add(-30, 1, -1, "rug_teal"); add(-28, 1, 1, "rug_teal")
	add(-31, 1, -5, "topiary");  add(-27, 1, 0, "topiary")
	add(-32, 1, -3, "bench", FACE.e); add(-32, 1, -2, "bench", FACE.e)
	-- Emit West (id at cz) and East (x-mirrored + shifted +6 in z: exact glide reflection!).
	emit_transformed(ctx, motif, cx, cz, "id")
	emit_transformed(ctx, motif, cx, cz + 6, "mx")
	ctx:reserve(cx - 33, cx - 25, cz - 9, cz + 3, 1)
	ctx:reserve(cx + 25, cx + 33, cz - 3, cz + 9, 1)
	ctx:plaque_wall(cx - 36, cz, "e", "wood_beam",
		"# Staggered Glide Pergolas\nReflect across the hall and slide 6 blocks north like footprints.")
	ctx:reserve(cx - 37, cx - 35, cz - 2, cz + 2, 1)
	-- North Coastal Shelter.
	local nx0, nx1, nz0, nz1 = cx - 5, cx + 5, cz + 26, cz + 32
	pavilion(ctx, nx0, nx1, nz0, nz1, {
		floor = "planks", trim = "slate_tile", wall = "wood_beam", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "s", walled = true,
	})
	for x = cx - 2, cx + 2 do ctx:put(x, 1, nz1 - 2, "bench", FACE.s) end
	ctx:sign_wall(cx, 2.5, nz1, "s", "plaque",
		"# Coastal Footprint Shelter\nTwo glides cancel reflection into one pure cell shift.")
	-- Enriched exact glide-reflected outer corner pergolas (x-mirror + 4-block shift north).
	local g_north = make_corner_pergola_motif(-52, 50, {
		floor = "sandstone", trim = "slate_tile", center = "mosaic_2", col = "wood_beam",
		roof = "copper_roof", beam = "wood_beam", open_roof = true, crystal = "cyan", spire_h = 1,
	})
	emit_transformed(ctx, g_north, cx, cz, "id")
	emit_transformed(ctx, g_north, cx, cz + 4, "mx")
	ctx:reserve(cx - 56, cx - 48, cz + 46, cz + 54, 1)
	ctx:reserve(cx + 48, cx + 56, cz + 50, cz + 58, 1)
	local g_south = make_corner_pergola_motif(-52, -54, {
		floor = "plaza", trim = "slate_tile", center = "mosaic_2", col = "wood_beam",
		roof = "copper_roof", beam = "awning_teal", crystal = "cyan", spire_h = 1, study = true,
	})
	emit_transformed(ctx, g_south, cx, cz, "id")
	emit_transformed(ctx, g_south, cx, cz + 4, "mx")
	ctx:reserve(cx - 56, cx - 48, cz - 58, cz - 50, 1)
	ctx:reserve(cx + 48, cx + 56, cz - 54, cz - 46, 1)
end

-- 17. Spiral Tower (P4_1): West walkable 4-turn helical viewing tower (y=11)
--     + East Quartz (3_1/3_2 screw analogue) specimen pavilion.
BUILDERS.spiral_tower = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West walkable 4-turn helical viewing tower (9x9, y=1..11):
	-- Every quarter turn climbs 2 blocks around the central core -> 4 quarter turns = 8 blocks!
	local tx, tz = cx - 30, cz
	local x0, x1, z0, z1 = tx - 4, tx + 4, tz - 4, tz + 4
	for x = x0, x1 do
		for z = z0, z1 do
			ctx:put(x, 0, z, (x == x0 or x == x1 or z == z0 or z == z1) and "slate_tile" or "plaza")
		end
	end
	-- Central helical core shaft.
	for y = 1, 10 do ctx:put(tx, y, tz, (y % 2 == 0) and "slate_pillar" or "pillar") end
	ctx:put(tx, 11, tz, "crystal_block_cyan")
	ctx:put(tx, 12, tz, "crystal_cyan")
	-- Outer corner columns up to y=10.
	for _, c in ipairs({ { x0, z0 }, { x1, z0 }, { x0, z1 }, { x1, z1 } }) do
		ctx:put(c[1], 1, c[2], "slate")
		for y = 2, 10 do ctx:put(c[1], y, c[2], "pillar") end
		ctx:put(c[1], 11, c[2], "lantern")
	end
	-- Walkable 16-tread counterclockwise (right-handed 4_1) helical path climbing from y=1 (SW) to y=9 (top deck)!
	local steps = {
		-- Turn 1 (South -> East): y=1, 2
		{ -1, -2, 1 }, { 0, -2, 1 }, { 1, -2, 2 }, { 2, -2, 2 },
		-- Turn 2 (East -> North): y=3, 4
		{ 2, -1, 3 }, { 2, 0, 3 }, { 2, 1, 4 }, { 2, 2, 4 },
		-- Turn 3 (North -> West): y=5, 6
		{ 1, 2, 5 }, { 0, 2, 5 }, { -1, 2, 6 }, { -2, 2, 6 },
		-- Turn 4 (West -> South): y=7, 8 -> connects to y=9 top deck!
		{ -2, 1, 7 }, { -2, 0, 7 }, { -2, -1, 8 }, { -2, -2, 8 },
	}
	for _, st in ipairs(steps) do
		local sx, sz, sy = tx + st[1], tz + st[2], st[3]
		ctx:put(sx, sy, sz, "stone_brick")
		if sy > 1 then ctx:put(sx, sy - 1, sz, "slate") end
	end
	-- Top observation deck at y=9 tying into all 4 outer corner columns (leaving west stair well open for headroom).
	for dx = -4, 4 do
		for dz = -4, 4 do
			local corner = (math.abs(dx) == 4 and math.abs(dz) == 4)
			local on_rim = (math.abs(dx) == 4 or math.abs(dz) == 4)
			local stair_hole = (dx == -2 and dz >= -2 and dz <= 2)
			if not corner and not stair_hole and not (dx == 0 and dz == 0) then
				ctx:put(tx + dx, 9, tz + dz, on_rim and "slate_tile" or "plaza")
			end
			if on_rim and not corner then
				ctx:put(tx + dx, 10, tz + dz, "marble")
			end
		end
	end
	-- Clear headroom on upper stair steps into deck.
	for dz = -2, 2 do
		ctx:clear(tx - 2, 9, tz + dz)
		ctx:clear(tx - 2, 10, tz + dz)
	end
	ctx:reserve(x0, x1, z0, z1, 1)
	ctx:plaque_wall(x1 + 2, tz, "e", "stone_brick",
		"# Helical Viewing Tower (4₁)\nTurn 90° and rise 2 blocks per corner: 4 steps lift one cell.")
	ctx:reserve(x1 + 1, x1 + 3, tz - 2, tz + 2, 1)
	-- East Quartz specimen pavilion (11x11) with lectern: chirality_hands.
	local ex0, ex1, ez0, ez1 = cx + 24, cx + 34, cz - 5, cz + 5
	pavilion(ctx, ex0, ex1, ez0, ez1, {
		floor = "plaza", trim = "marble", wall = "marble", col = "pillar",
		roof = "copper_roof", h = 4, open = "w", walled = true, windows = true, skylight = true,
	})
	for x = ex0 + 3, ex0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_teal", FACE.w) end
	end
	ctx:vitrine(ex1 - 3, 1, ez0 + 2, "crystal_purple", "quartz")
	ctx:vitrine(ex1 - 3, 1, ez1 - 2, "crystal_cyan", "quartz")
	ctx:put(ex1 - 1, 1, ez0 + 1, "bookshelf"); ctx:put(ex1 - 1, 2, ez0 + 1, "bookshelf")
	ctx:lectern(ex0 + 3, 1, cz, "e", "chirality_hands", "Field Book: Chirality & Handedness (click to read)")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# Quartz Specimen Pavilion\nQuartz spirals on 3₁ or 3₂ screws · Click vitrines for cards.")
	-- Enriched 4_1 ascending chiral corner spiral obelisk pergolas (heights 3 -> 4 -> 5 -> 6 around the world!).
	local spiral_steps = {
		{ mode = "id",     h = 3, spire_h = 1 },
		{ mode = "rot90",  h = 4, spire_h = 2 },
		{ mode = "rot180", h = 5, spire_h = 3 },
		{ mode = "rot270", h = 6, spire_h = 4 },
	}
	for _, sp in ipairs(spiral_steps) do
		emit_corner_set(ctx, cx, cz, -52, 52, { sp.mode }, {
			floor = "plaza", trim = "marble", center = "granite", col = "pillar",
			roof = "copper_roof", h = sp.h, crystal = "purple", spire_h = sp.spire_h, chiral_arm = true,
		})
	end
	flanking_alcove(ctx, cx - 17, cz + 31, {
		floor = "plaza", trim = "marble", col = "pillar", face = "s", vitrine_col = "purple", specimen = "quartz", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 31, {
		floor = "plaza", trim = "marble", col = "pillar", face = "s", vitrine_col = "cyan", specimen = "quartz",
	})
end

-- 18. Mystery Lab (?, hidden 4/m): West neutral Detective's Study Manor + East neutral wooden veranda (y=5).
--     STRICT ZERO SYMMETRY LEAK: neutral rectangular geometry, no mosaic_* tiles, zero symmetry clues!
BUILDERS.mystery_lab = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West neutral Detective's Study Manor (11x11).
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "planks", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, pitched = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.e) end
	end
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 1, 1, wz0 + 2, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 2, "bookshelf")
	ctx:put(wx0 + 5, 1, wz1 - 2, "table")
	ctx:set_meta(wx0 + 5, 1, wz1 - 2, {
		interact = "mystery_notebook",
		infotext = "Detective's Elimination Notebook (click to track clues)",
	})
	ctx:put(wx0 + 4, 1, wz1 - 2, "chair_node", FACE.e)
	ctx:put(wx0 + 6, 1, wz1 - 2, "chair_node", FACE.w)
	ctx:put(wx0 + 5, 2, wz0, "chalkboard")
	ctx:set_meta(wx0 + 5, 2, wz0, {
		interact = "mystery_notebook",
		infotext = "Detective's Elimination Notebook (click to track clues)",
	})
	ctx:put(wx0 + 8, 1, wz0 + 2, "topiary")
	ctx:put(wx0 + 8, 1, wz1 - 2, "topiary")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Detective's Study Manor\nClick the chalkboard for your clue notebook, then run /quiz.")
	-- East neutral wooden veranda (11x9, y=5).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 4, cz + 4
	viewing_balcony(ctx, ex0, ex1, ez0, ez1, 5, {
		face = "w", deck = "planks", trim = "wood_beam", col = "wood_beam",
		rail = "wood_beam", step = "planks",
	})
	ctx:plaque_wall(ex0 - 2, cz, "w", "brick_warm",
		"# Observation Veranda\nClimb to level 5 to test one block at a time and track clues.")
	ctx:reserve(ex0 - 3, ex0 - 1, cz - 2, cz + 2, 1)
	-- Enriched strictly neutral rectangular corner field outposts & north alcoves (ZERO symmetry clues/mosaics).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id", "mx", "mz", "rot180" }, {
		floor = "planks", trim = "slate_tile", center = "granite", base = "granite", col = "wood_beam",
		roof = "copper_roof", no_spire = true, symmetric = true, vitrines = false, accent = "topiary",
	})
	flanking_alcove(ctx, cx - 17, cz + 33, {
		floor = "planks", trim = "slate_tile", col = "wood_beam", wall = "brick_warm", face = "s", study = true,
	})
	flanking_alcove(ctx, cx + 17, cz + 33, {
		floor = "planks", trim = "slate_tile", col = "wood_beam", wall = "brick_warm", face = "s", study = true,
	})
end

-- 19. Free Lab (1): West Architect's Drafting Studio (lectern: mirror_inversion_riddles)
--     + East Espresso Critique Terrace + North balcony.
BUILDERS.free_lab = function(ctx, b)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	-- West Architect's Drafting Studio (11x11).
	local wx0, wx1, wz0, wz1 = cx - 35, cx - 25, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "stone_brick", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	for x = wx0 + 3, wx0 + 7 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_teal", FACE.e) end
	end
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 5, 2, wz0, "chalkboard")
	ctx:put(wx0 + 4, 1, wz1 - 2, "table"); ctx:put(wx0 + 5, 1, wz1 - 2, "table")
	ctx:put(wx0 + 4, 1, wz1 - 3, "chair_node", FACE.n)
	ctx:vitrine(wx0 + 7, 1, wz0 + 2, "crystal_emerald", "emerald")
	ctx:lectern(wx0 + 7, 1, cz, "w", "mirror_inversion_riddles", "Field Book: Mirror & Inversion Riddles (click to read)")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Architect's Drafting Studio\nBuild freely, run /whatsymmetry, or try /symmetry 4mm live.")
	-- East Espresso Critique Terrace (11x9).
	local ex0, ex1, ez0, ez1 = cx + 25, cx + 35, cz - 4, cz + 4
	pavilion(ctx, ex0, ex1, ez0, ez1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "w", walled = true, windows = true,
	})
	for z = cz - 2, cz + 2 do ctx:put(ex1 - 2, 1, z, "cafe_counter", FACE.w) end
	for x = ex0 + 2, ex0 + 4 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.w) end
	end
	ctx:put(ex0 + 3, 1, cz - 2, "table"); ctx:put(ex0 + 2, 1, cz - 2, "chair_node", FACE.e)
	ctx:put(ex0 + 3, 1, cz + 2, "table"); ctx:put(ex0 + 2, 1, cz + 2, "chair_node", FACE.e)
	ctx:put(ex0 + 1, 1, ez0 + 1, "topiary"); ctx:put(ex0 + 1, 1, ez1 - 1, "topiary")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# Espresso Critique Terrace\nClick the bar for Bravais espresso or try /challenge in crystalminer.")
	-- North Critique Balcony (y = 4).
	viewing_balcony(ctx, cx - 5, cx + 5, cz + 26, cz + 32, 4, { face = "s", deck = "plaza", rail = "marble" })
	-- Enriched four-mineral palette drafting pergolas at the 4 corners (cyan, purple, amber, emerald).
	emit_corner_set(ctx, cx, cz, -52, 52, { "id" }, {
		floor = "limestone_raw", trim = "slate_tile", center = "plaza", col = "wood_beam",
		roof = "copper_roof", beam = "awning_teal", crystal = "cyan", spire_h = 2, study = true,
	})
	emit_corner_set(ctx, cx, cz, 52, 52, { "id" }, {
		floor = "granite", trim = "slate_tile", center = "plaza", col = "pillar",
		roof = "copper_roof", beam = "awning_teal", crystal = "purple", spire_h = 2,
	})
	emit_corner_set(ctx, cx, cz, -52, -52, { "id" }, {
		floor = "sandstone", trim = "slate_tile", center = "plaza", col = "wood_beam",
		roof = "copper_roof", beam = "awning_red", crystal = "amber", spire_h = 2, study = true,
	})
	emit_corner_set(ctx, cx, cz, 52, -52, { "id" }, {
		floor = "basalt", trim = "slate_tile", center = "plaza", col = "pillar",
		roof = "copper_roof", beam = "awning_red", crystal = "emerald", spire_h = 2,
	})
end

-- 20. Mirror Tiles (pmm, 36x36 garden): East/West compact Alhambra brick cloister loggias (9x13)
--     + North courtyard fountain.
BUILDERS.mirror_tiles = function(ctx, b, reach)
	local cx, cz = b.cx, math.floor((b.z0 + b.z1) / 2)
	local kx0, kx1, kz1 = b.x0 - reach - 3, b.x1 + reach + 3, b.z1 + reach + 3
	local function loggia(x0, x1, open_dir)
		local z0, z1 = cz - 6, cz + 6
		for x = x0, x1 do
			for z = z0, z1 do
				local edge = (x == x0 or x == x1 or z == z0 or z == z1)
				local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
				local on_back = (open_dir == "e" and x == x0) or (open_dir == "w" and x == x1)
				local on_open = (open_dir == "e" and x == x1) or (open_dir == "w" and x == x0)
				ctx:put(x, 0, z, edge and "slate_tile" or ((x + z) % 2 == 0 and "mosaic_2" or "plaza"))
				if corner or (on_open and (z - z0) % 4 == 0) then
					ctx:put(x, 1, z, "marble")
					for y = 2, 4 do ctx:put(x, y, z, "pillar") end
					ctx:put(x, 5, z, "copper_roof")
					if corner then ctx:put(x, 6, z, "lantern") end
				elseif on_back or z == z0 or z == z1 then
					ctx:put(x, 1, z, "slate")
					ctx:put(x, 2, z, "brick_warm")
					ctx:put(x, 3, z, "brick_warm")
					ctx:put(x, 4, z, "marble")
					ctx:put(x, 5, z, "copper_roof")
				elseif edge then
					ctx:put(x, 4, z, "marble")
					ctx:put(x, 5, z, "copper_roof")
				else
					ctx:put(x, 5, z, "copper_roof")
				end
			end
		end
		local bx = (open_dir == "e") and (x0 + 2) or (x1 - 2)
		for z = cz - 4, cz - 2 do ctx:put(bx, 1, z, "bench", FACE[open_dir]) end
		for z = cz + 2, cz + 4 do ctx:put(bx, 1, z, "bench", FACE[open_dir]) end
		local rx = (open_dir == "e") and (x0 + 4) or (x1 - 4)
		for z = cz - 2, cz + 2 do ctx:put(rx, 1, z, "rug_amber", FACE[open_dir]) end
		ctx:put(rx, 4, cz - 4, "lantern")
		ctx:put(rx, 4, cz + 4, "lantern")
		ctx:reserve(x0, x1, z0, z1, 1)
	end
	local wx0, wx1 = kx0 - 11, kx0 - 3
	local ex0, ex1 = kx1 + 3, kx1 + 11
	loggia(wx0, wx1, "e")
	loggia(ex0, ex1, "w")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Alhambra Brick Loggia (pmm)\nPerpendicular mirrors cross at 2-fold rotation points.")
	ctx:sign_wall(ex1, 2.5, cz, "w", "plaque",
		"# Plane Groups on a Grid\n12 of 17 wallpaper groups fit squares; 5 need 3- or 6-fold.")
	-- North courtyard fountain (9x9, z = kz1+3 .. kz1+11).
	local nz0, nz1 = kz1 + 3, kz1 + 11
	local ncz = kz1 + 7
	ctx:pool(cx - 4, cx + 4, nz0, nz1, "slate_tile")
	ctx:put(cx, 1, ncz, "marble")
	ctx:put(cx, 2, ncz, "crystal_block_cyan")
	ctx:put(cx, 3, ncz, "crystal_cyan")
	ctx:put(cx - 5, 1, ncz, "topiary")
	ctx:put(cx + 5, 1, ncz, "topiary")
	ctx:lantern_post(cx - 5, nz0, 2)
	ctx:lantern_post(cx + 5, nz0, 2)
	ctx:reserve(cx - 5, cx + 5, nz0, nz1, 1)
	-- Enriched exact-pmm corner Alhambra pergolas (max y = 5 <= b.y1 + 10 = 11).
	emit_corner_set(ctx, cx, cz, -54, 54, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "marble", center = "mosaic_2", base = "marble", col = "pillar",
		roof = "copper_roof", beam = "awning_red", h = 3, crystal = "cyan", spire_h = 1, symmetric = true, vitrines = true,
	})
end

-- 21. Glide Tiles (pgg, 36x36 garden): West timber herringbone tea-house + East staggered mirror-free trellis walk.
BUILDERS.glide_tiles = function(ctx, b, reach)
	local cz = math.floor((b.z0 + b.z1) / 2)
	local kx0, kx1 = b.x0 - reach - 3, b.x1 + reach + 3
	-- West timber herringbone tea-house (9x13).
	local wx0, wx1, wz0, wz1 = kx0 - 11, kx0 - 3, cz - 6, cz + 6
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "planks", trim = "slate_tile", wall = "wood_beam", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true,
	})
	-- Herringbone-like staggered floor strips inside tea-house.
	for x = wx0 + 1, wx1 - 1 do
		for z = wz0 + 1, wz1 - 1 do
			local stag = ((x + math.floor(z / 2)) % 2 == 0)
			ctx:put(x, 0, z, stag and "planks" or "slate_tile")
		end
	end
	ctx:put(wx0 + 4, 1, cz - 3, "table"); ctx:put(wx0 + 3, 1, cz - 3, "chair_node", FACE.e)
	ctx:put(wx0 + 4, 1, cz + 3, "table"); ctx:put(wx0 + 3, 1, cz + 3, "chair_node", FACE.e)
	for x = wx0 + 3, wx0 + 5 do
		for z = cz - 1, cz + 1 do ctx:put(x, 1, z, "rug_amber", FACE.e) end
	end
	ctx:put(wx0 + 7, 1, wz0 + 2, "topiary"); ctx:put(wx0 + 7, 1, wz1 - 2, "topiary")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Herringbone Tea-House (pgg)\nTwo glide axes and 2-fold points, with zero plain mirrors.")
	-- East staggered mirror-free trellis walk (9x13).
	local ex0, ex1, ez0, ez1 = kx1 + 3, kx1 + 11, cz - 6, cz + 6
	for x = ex0, ex1 do
		for z = ez0, ez1 do
			local edge = (x == ex0 or x == ex1 or z == ez0 or z == ez1)
			ctx:put(x, 0, z, edge and "slate_tile" or "path")
		end
	end
	-- Alternating left/right staggered trellis arches (glide rhythm along z!).
	for i, z in ipairs({ cz - 5, cz - 2, cz + 1, cz + 4 }) do
		local west_bay = (i % 2 == 1)
		local px = west_bay and (ex0 + 1) or (ex1 - 1)
		for y = 1, 3 do ctx:put(px, y, z, "wood_beam") end
		ctx:put(px, 4, z, "leaves")
		local arm_dir = west_bay and 1 or -1
		for d = 1, 4 do
			ctx:put(px + arm_dir * d, 4, z, (d % 2 == 0) and "wood_beam" or "leaves")
		end
		ctx:put(px + arm_dir, 1, z, "hedge")
		ctx:put(px + arm_dir * 2, 1, z, "flower_blue")
	end
	ctx:lantern_post(ex0, ez0, 2, "wood_beam")
	ctx:lantern_post(ex1, ez1, 2, "wood_beam")
	ctx:plaque_wall(ex1, cz, "w", "wood_beam",
		"# Mirror-Free Trellis Walk\nEvery reflection in pgg slides half a cell along the bay.")
	ctx:reserve(ex0, ex1, ez0, ez1, 1)
	-- Enriched mirror-free pgg corner timber pergolas + twin north tea alcoves (max y <= 5 <= 11).
	local cx = b.cx
	emit_corner_set(ctx, cx, cz, -54, 54, { "id", "rot180" }, {
		floor = "sandstone", trim = "slate_tile", center = "planks", col = "wood_beam",
		roof = "wood_beam", beam = "wood_beam", open_roof = true, h = 3, crystal = "emerald", spire_h = 1,
	})
	emit_corner_set(ctx, cx, cz, 54, 54, { "id", "rot180" }, {
		floor = "planks", trim = "slate_tile", center = "sandstone", col = "wood_beam",
		roof = "copper_roof", beam = "wood_beam", h = 3, crystal = "emerald", spire_h = 1, study = true,
	})
	flanking_alcove(ctx, cx - 15, cz + 34, {
		floor = "sandstone", col = "wood_beam", wall = "wood_beam", h = 3, face = "s", vitrine_col = "emerald", specimen = "emerald",
	})
	flanking_alcove(ctx, cx + 15, cz + 34, {
		floor = "sandstone", col = "wood_beam", wall = "wood_beam", h = 3, face = "s", vitrine_col = "emerald", specimen = "emerald", study = true,
	})
end

-- 22. Pinwheel Tiles (p4, 36x36 garden): West Wind-Vane Pavilion + East chiral L-arm pinwheel topiary bed.
BUILDERS.pinwheel_tiles = function(ctx, b, reach)
	local cz = math.floor((b.z0 + b.z1) / 2)
	local kx0, kx1 = b.x0 - reach - 3, b.x1 + reach + 3
	-- West Wind-Vane Pavilion (9x11).
	local wx0, wx1, wz0, wz1 = kx0 - 11, kx0 - 3, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "stone_brick", col = "pillar",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	-- Chiral 4-vane rooftop spinner above the pavilion!
	local vx, vz = wx0 + 4, cz
	ctx:put(vx, 6, vz, "wood_beam")
	ctx:put(vx, 7, vz, "slate")
	local arm = { { 1, 0 }, { 2, 0 }, { 2, 1 } }
	for _, a in ipairs(arm) do
		local dx, dz = a[1], a[2]
		for _ = 1, 4 do
			ctx:put(vx + dx, 7, vz + dz, "wood_beam")
			dx, dz = -dz, dx
		end
	end
	ctx:put(vx, 8, vz, "crystal_purple")
	for z = cz - 1, cz + 1 do ctx:put(wx0 + 2, 1, z, "bench", FACE.e) end
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Wind-Vane Pavilion (p4)\n4-fold centres repeat across the floor with zero mirrors.")
	-- East chiral L-arm pinwheel topiary bed (9x9, exact chiral 4-fold).
	local ecx = kx1 + 7
	chiral_pinwheel_bed(ctx, ecx, cz, 4, "flower_pink", "purple")
	ctx:plaque_wall(ecx + 6, cz, "w", "stone_brick",
		"# Chiral Pinwheel Topiary\nTurn 90° to match; mirror it and every blade spins backwards.")
	ctx:reserve(ecx + 5, ecx + 7, cz - 2, cz + 2, 1)
	-- Enriched chiral p4 corner pinwheel pergolas + twin north viewing alcoves (outside cx+28..cx+36 scan).
	local cx = b.cx
	emit_corner_set(ctx, cx, cz, -54, 54, { "id", "rot90", "rot180", "rot270" }, {
		floor = "plaza", trim = "slate_tile", center = "granite", col = "wood_beam",
		roof = "copper_roof", beam = "awning_teal", h = 3, crystal = "purple", spire_h = 1, chiral_arm = true,
	})
	flanking_alcove(ctx, cx - 15, cz + 34, {
		floor = "plaza", col = "pillar", h = 3, face = "s", vitrine_col = "purple", specimen = "quartz",
	})
	flanking_alcove(ctx, cx + 15, cz + 34, {
		floor = "plaza", col = "pillar", h = 3, face = "s", vitrine_col = "purple", specimen = "quartz",
	})
end

-- 23. Weave Tiles (p4g, 36x36 garden): West Weaver's Studio Pavilion + East interlaced trellis garden.
BUILDERS.weave_tiles = function(ctx, b, reach)
	local cz = math.floor((b.z0 + b.z1) / 2)
	local kx0, kx1 = b.x0 - reach - 3, b.x1 + reach + 3
	-- West Weaver's Studio Pavilion (9x11).
	local wx0, wx1, wz0, wz1 = kx0 - 11, kx0 - 3, cz - 5, cz + 5
	pavilion(ctx, wx0, wx1, wz0, wz1, {
		floor = "plaza", trim = "slate_tile", wall = "brick_warm", col = "wood_beam",
		roof = "copper_roof", h = 4, open = "e", walled = true, windows = true, skylight = true,
	})
	-- Woven checkered rug pattern inside the studio.
	for x = wx0 + 3, wx0 + 6 do
		for z = cz - 2, cz + 2 do
			ctx:put(x, 1, z, ((x + z) % 2 == 0) and "rug_amber" or "rug_teal")
		end
	end
	ctx:put(wx0 + 1, 1, wz0 + 1, "bookshelf"); ctx:put(wx0 + 1, 2, wz0 + 1, "bookshelf")
	ctx:put(wx0 + 4, 1, wz1 - 2, "table"); ctx:put(wx0 + 3, 1, wz1 - 2, "chair_node", FACE.e)
	ctx:put(wx0 + 7, 1, wz0 + 2, "topiary"); ctx:put(wx0 + 7, 1, wz1 - 2, "topiary")
	ctx:sign_wall(wx0, 2.5, cz, "e", "plaque",
		"# Weaver's Studio (p4g)\nDiagonal mirrors & glides double p4 into an 8-copy weave.")
	-- East interlaced trellis garden (9x11).
	local ex0, ex1, ez0, ez1 = kx1 + 3, kx1 + 11, cz - 5, cz + 5
	local ecx = kx1 + 7
	for x = ex0, ex1 do
		for z = ez0, ez1 do
			local edge = (x == ex0 or x == ex1 or z == ez0 or z == ez1)
			local diag = (math.abs(x - ecx) == math.abs(z - cz))
			ctx:put(x, 0, z, edge and "slate_tile" or (diag and "mosaic_4" or "path"))
		end
	end
	-- Four 4-fold topiary hubs off the diagonal mirrors + overhead interlaced wood_beam lattice.
	for _, off in ipairs({ { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 } }) do
		ctx:put(ecx + off[1], 1, cz + off[2], "topiary")
	end
	for _, off in ipairs({ { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } }) do
		ctx:put(ecx + off[1], 1, cz + off[2], "slate")
		for y = 2, 3 do ctx:put(ecx + off[1], y, cz + off[2], "wood_beam") end
		ctx:put(ecx + off[1], 4, cz + off[2], "lantern")
	end
	for d = -3, 3 do
		ctx:put(ecx + d, 3, cz - 3, "wood_beam")
		ctx:put(ecx + d, 3, cz + 3, "wood_beam")
		ctx:put(ecx - 3, 3, cz + d, "wood_beam")
		ctx:put(ecx + 3, 3, cz + d, "wood_beam")
		if d ~= 0 then
			ctx:put(ecx + d, 3, cz, (d % 2 == 0) and "wood_beam" or "leaves")
			ctx:put(ecx, 3, cz + d, (d % 2 == 0) and "wood_beam" or "leaves")
		end
	end
	ctx:put(ecx, 1, cz, "marble")
	ctx:put(ecx, 2, cz, "crystal_amber")
	ctx:plaque_wall(ex0 - 2, cz, "w", "brick_warm",
		"# Interlaced Trellis Garden\nIn p4g, mirrors thread cleanly between the 4-fold centres.")
	ctx:reserve(ex0 - 3, ex1, ez0, ez1, 1)
	-- Enriched interlaced p4g corner weaver's pergolas + twin north woven alcoves (max y <= 5 <= 11).
	local cx = b.cx
	emit_corner_set(ctx, cx, cz, -54, 54, { "id", "mx", "mz", "rot180" }, {
		floor = "plaza", trim = "slate_tile", center = "mosaic_4", col = "wood_beam",
		roof = "copper_roof", beam = "awning_red", h = 3, crystal = "amber", spire_h = 1, symmetric = true, vitrines = true,
	})
	flanking_alcove(ctx, cx - 15, cz + 34, {
		floor = "plaza", center = "mosaic_4", col = "wood_beam", wall = "brick_warm", h = 3, face = "s", vitrine_col = "amber", specimen = "pyrite",
	})
	flanking_alcove(ctx, cx + 15, cz + 34, {
		floor = "plaza", center = "mosaic_4", col = "wood_beam", wall = "brick_warm", h = 3, face = "s", vitrine_col = "amber", specimen = "pyrite", study = true,
	})
end

--- Builds all themed scenery for one symmetry world.
-- Returns { placements = {...}, keep = {...}, signs = {...}, lecterns = {...}, meta = {...} }.
function WB.build(area_id, b, reach, plaza)
	local fn = BUILDERS[area_id]
	if not fn then return { placements = {}, keep = {}, signs = {}, lecterns = {}, meta = {} } end
	local ctx = new_ctx()
	fn(ctx, b, reach, plaza)
	place_world_waystone(ctx, b, plaza)
	return ctx:result(area_id)
end

--- Returns interactive node metadata list `{ { x, y, z, fields = {...} }, ... }` for one world.
function WB.meta(area_id, b, reach, plaza)
	return WB.build(area_id, b, reach, plaza).meta
end

return WB
