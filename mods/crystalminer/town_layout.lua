-- Pure Lua layout, architectural plan, zone metadata, waypoints, NPC spots, and
-- underground Crystal Mine + 4 Giant Walk-In Crystal Geode Caverns for Symmetry Town.
--
-- Contains zero Luanti (`core`) calls and zero global writes so tests/test_town.lua can
-- verify pairwise box disjointness, NPC/waypoint clearances, 3D spiral-shaft-to-geode
-- BFS walkability, 3D sign backing & corridors, glyphs, book IDs, and zero Mystery Lab spoilers.

local TL = {}

local FACE = { n = 0, e = 1, s = 2, w = 3 }
TL.FACE = FACE

-- Exact pairwise-disjoint bounding boxes for the 6 outer Symmetry Town districts + the
-- Underground Crystal Mine & Geode Caverns.
-- Zero overlap with campus_layout.lua (X=-128..128, Z=-122..142), lobby.lua, all 6 exhibit
-- rooms + LEGACY_BOXES, and all 23 symmetry worlds.
-- town_se extends down to Y = -4 so its spiral descent shaft meets crystal_mine (Y = -26..-5)
-- seamlessly with zero vertical gap and zero 3D box overlap.
TL.BOXES = {
	{ id = "town_south",   min = { -140, -1, -216 }, size = { 281, 30, 94 } },  -- X=-140..140, Y=-1..28,  Z=-216..-123
	{ id = "town_north",   min = { -134, -1, 143 },  size = { 269, 24, 86 } },  -- X=-134..134, Y=-1..22,  Z=143..228
	{ id = "town_sw",      min = { -166, -1, -122 }, size = { 38, 22, 86 } },   -- X=-166..-129, Y=-1..20, Z=-122..-37
	{ id = "town_se",      min = { 129, -4, -122 },  size = { 38, 29, 86 } },   -- X=129..166,  Y=-4..24,  Z=-122..-37
	{ id = "town_nw",      min = { -166, -1, 40 },   size = { 38, 26, 88 } },   -- X=-166..-129, Y=-1..24, Z=40..127
	{ id = "town_ne",      min = { 129, -1, 40 },    size = { 38, 28, 88 } },   -- X=129..166,  Y=-1..26,  Z=40..127
	{ id = "crystal_mine", min = { -64, -26, -120 }, size = { 222, 22, 130 } }, -- X=-64..157,  Y=-26..-5, Z=-120..9
}

-- HUD zone metadata (specific landmarks listed before encompassing district boxes).
TL.ZONES = {
	{ id = "clock_tower",      name = "Octahedral Clock Tower",          min = { -8, -178 },   max = { 8, -162 } },
	{ id = "market_square",    name = "Symmetry Market Square",          min = { -48, -194 },  max = { 48, -148 } },
	{ id = "crystal_canal",    name = "Crystal Canal & Bridges",         min = { -140, -144 }, max = { 140, -123 } },
	{ id = "town_south",       name = "Symmetry Town South Quarter",     min = { -140, -216 }, max = { 140, -123 } },
	{ id = "synchrotron",      name = "Synchrotron Storage Ring Lab",    min = { -72, 148 },   max = { 72, 226 } },
	{ id = "town_north",       name = "North Synchrotron Parklands",     min = { -134, 143 },  max = { 134, 228 } },
	{ id = "glasshouse",       name = "Botanical Glasshouse",            min = { -166, -122 }, max = { -129, -37 } },
	{ id = "mine_headframe",   name = "Crystal Mine Headframe & Guild",  min = { 129, -122 },  max = { 166, -37 } },
	{ id = "artisans_quarter", name = "Artisans' Lapidary Quarter",      min = { -166, 40 },   max = { -129, 127 } },
	{ id = "bell_tower",       name = "Crystal Bell Tower & Geode Park", min = { 129, 40 },    max = { 166, 127 } },
	{ id = "mine_hub",         name = "Underground Mine Hub",            min = { 130, -86 },   max = { 154, -66 }, y_max = -5 },
	{ id = "mine_crossroads",  name = "Mine Geode Crossroads",           min = { 78, -84 },    max = { 94, -68 },  y_max = -5 },
	{ id = "geode_amethyst",   name = "Amethyst Cathedral",              min = { 68, -42 },    max = { 104, -6 },  y_max = -5 },
	{ id = "geode_fluorite",   name = "Fluorite Cube Vault",             min = { 68, -118 },   max = { 104, -86 }, y_max = -5 },
	{ id = "geode_pyrite",     name = "Pyrite Striation Chamber",        min = { -2, -42 },    max = { 34, -6 },   y_max = -5 },
	{ id = "geode_emerald",    name = "Emerald Beryl Grotto",            min = { -58, -94 },   max = { -22, -58 }, y_max = -5 },
	{ id = "crystal_mine",     name = "Underground Crystal Mine",        min = { -64, -120 },  max = { 157, 9 },   y_max = -5 },
}

-- /goto town & mine waypoints (Luanti look_horizontal radians: 0=N, pi/2=W, pi=S, 3pi/2=E).
TL.WAYPOINTS = {
	market      = { id = "market",      label = "Symmetry Market Square",         pos = { x = 0,    y = 1,   z = -153 }, yaw = math.pi },
	clocktower  = { id = "clocktower",  label = "Octahedral Clock Tower",         pos = { x = 0,    y = 1,   z = -159 }, yaw = math.pi },
	synchrotron = { id = "synchrotron", label = "Synchrotron Storage Ring Lab",   pos = { x = 0,    y = 1,   z = 148 },  yaw = 0 },
	glasshouse  = { id = "glasshouse",  label = "Botanical Glasshouse",           pos = { x = -134, y = 1,   z = -78 },  yaw = math.pi / 2 },
	mine        = { id = "mine",        label = "Crystal Mine Headframe",         pos = { x = 146,  y = 1,   z = -76 },  yaw = 0 },
	geodes      = { id = "geodes",      label = "Underground Mine & Geodes",      pos = { x = 146,  y = -18, z = -76 },  yaw = math.pi / 2 },
	belltower   = { id = "belltower",   label = "Crystal Bell Tower & Park",      pos = { x = 135,  y = 1,   z = 76 },   yaw = 3 * math.pi / 2 },
	artisans    = { id = "artisans",    label = "Artisans' Lapidary Quarter",     pos = { x = -135, y = 1,   z = 76 },   yaw = math.pi / 2 },
}

TL.WAYPOINT_ORDER = {
	"market", "clocktower", "synchrotron", "glasshouse",
	"mine", "geodes", "belltower", "artisans",
}

-- Canonical 14-book catalog IDs (matching library_books.lua & campus_layout.lua).
TL.BOOK_CATALOG = {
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

-- Exact verified spawn coordinates for the 9 new Town & Mine NPCs (solid floor at y-1, air at y & y+1).
TL.NPC_SPOTS = {
	{ id = "dr_mohs",            name = "Chief Geologist Dr. Mohs", x = 143,  y = -18, z = -76,  facing = "e", zone = "mine_hub" },
	{ id = "miner_pip",          name = "Miner Pip",                x = 86,   y = -18, z = -76,  facing = "e", zone = "mine_crossroads" },
	{ id = "dr_lin",             name = "Dr. Lin",                  x = 0,    y = 1,   z = 156,  facing = "s", zone = "synchrotron" },
	{ id = "botanist_iris",      name = "Botanist Iris",            x = -147, y = 1,   z = -78,  facing = "e", zone = "glasshouse" },
	{ id = "clockmaker_horatio", name = "Clockmaker Horatio",       x = 0,    y = 1,   z = -163, facing = "n", zone = "clock_tower" },
	{ id = "gem_cutter_maya",    name = "Gem Cutter Maya",          x = -19,  y = 1,   z = -169, facing = "e", zone = "market_square" },
	{ id = "baker_emil",         name = "Baker Emil",               x = 19,   y = 1,   z = -169, facing = "w", zone = "market_square" },
	{ id = "master_kaito",       name = "Lapidary Master Kaito",    x = -146, y = 1,   z = 76,   facing = "e", zone = "artisans_quarter" },
	{ id = "bellkeeper_sol",     name = "Bellkeeper Sol",           x = 147,  y = 1,   z = 76,   facing = "w", zone = "bell_tower" },
}

-- Reference specifications for the 4 Giant Walk-In Crystal Geode Caverns (used by builders & BFS tests).
TL.GEODE_CAVERNS = {
	{
		id = "amethyst_cathedral",
		name = "Amethyst Cathedral",
		specimen = "quartz",
		cx = 86, cy = -19, cz = -24, rx = 14, ry = 12, rz = 14,
		entry = "s",
		goal = { x = 86, y = -18, z = -28 },
	},
	{
		id = "fluorite_vault",
		name = "Fluorite Cube Vault",
		specimen = "fluorite",
		cx = 86, cy = -19, cz = -102, rx = 14, ry = 12, rz = 13,
		entry = "n",
		goal = { x = 86, y = -18, z = -98 },
	},
	{
		id = "pyrite_chamber",
		name = "Pyrite Striation Chamber",
		specimen = "pyrite",
		cx = 16, cy = -19, cz = -24, rx = 14, ry = 12, rz = 14,
		entry = "s",
		goal = { x = 16, y = -18, z = -28 },
	},
	{
		id = "emerald_grotto",
		name = "Emerald Beryl Grotto",
		specimen = "emerald",
		cx = -40, cy = -19, cz = -76, rx = 14, ry = 12, rz = 14,
		entry = "e",
		goal = { x = -36, y = -18, z = -76 },
	},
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
TL.in_box = in_box

function TL.in_town(x, y, z)
	for _, b in ipairs(TL.BOXES) do
		if in_box(b, x, y, z) then return b.id end
	end
	return nil
end

function TL.zone_at(x, z, y)
	local py = y or 1
	for _, zone in ipairs(TL.ZONES) do
		local y_ok = (zone.y_max == nil and py > -5) or (zone.y_max ~= nil and py <= zone.y_max)
		if y_ok and x >= zone.min[1] and x <= zone.max[1] and z >= zone.min[2] and z <= zone.max[2] then
			return zone
		end
	end
	return nil
end

---------------------------------------------------------------------------- architectural writer

local function make_writer()
	local map = {}
	local meta_map = {}
	local doors = {}
	local lecterns = {}
	local signs = {}

	local function full_name(name)
		if name == "air" or name:find(":", 1, true) then return name end
		return "crystalminer:" .. name
	end

	-- Above ground (y > 0), background is air so writing "air" deletes from map.
	-- At or below ground (y <= 0), background is ground (y == 0) or granite (y < 0),
	-- so writing "air" explicitly stores an "air" node to carve shafts, canals, tunnels & geodes.
	local function put(x, y, z, name, p2)
		local k = vkey(x, y, z)
		if name == "air" then
			meta_map[k] = nil
			if y > 0 then
				map[k] = nil
			else
				map[k] = { x = x, y = y, z = z, name = "air", p2 = 0 }
			end
		else
			map[k] = { x = x, y = y, z = z, name = full_name(name), p2 = p2 or 0 }
		end
	end

	local W = {}
	function W.set(x, y, z, name, p2) put(x, y, z, name, p2) end
	function W.get(x, y, z) return map[vkey(x, y, z)] end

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
					put(x, y, z, name, p2)
				end
			end
		end
	end

	function W.clear(x0, x1, y0, y1, z0, z1)
		for x = x0, x1 do
			for y = y0, y1 do
				for z = z0, z1 do
					put(x, y, z, "air", 0)
				end
			end
		end
	end

	function W.door(x, y, z, along, mirror, where)
		local p2 = (along == "z" and 1 or 0) + (mirror and 2 or 0)
		doors[#doors + 1] = {
			pos = { x = x, y = y, z = z },
			along = along,
			open = false,
			mirror = mirror == true,
			where = where or "town",
		}
		put(x, y, z, "door_bottom", p2)
		put(x, y + 1, z, "door_top", p2)
	end

	function W.lectern(x, y, z, face, book_id, title)
		local p2 = FACE[face] or 0
		put(x, y, z, "lectern", p2)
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

	-- Compact oak tree (canopy dx, dz in -2..2).
	function W.tree(tx, tz, h)
		h = h or 4
		for y = 1, h do put(tx, y, tz, "bark") end
		local top_dy = h >= 5 and 3 or 2
		for dx = -2, 2 do
			for dz = -2, 2 do
				for dy = 0, top_dy do
					local r2 = dx * dx + dz * dz + (dy - 1) * (dy - 1) * 2
					if r2 <= (dy == 3 and 2 or 5) and not (dx == 0 and dz == 0 and dy == 0) then
						put(tx + dx, h + dy, tz + dz, "leaves")
					end
				end
			end
		end
	end

	-- Tapered pine conifer (canopy dx, dz in -2..2).
	function W.pine_tree(tx, tz, h)
		h = h or 4
		for y = 1, h + 1 do put(tx, y, tz, "pine_bark") end
		for dx = -2, 2 do
			for dz = -2, 2 do
				local m = math.abs(dx) + math.abs(dz)
				if m <= 3 and not (dx == 0 and dz == 0) then put(tx + dx, h - 1, tz + dz, "pine_leaves") end
				if m <= 2 and not (dx == 0 and dz == 0) then put(tx + dx, h, tz + dz, "pine_leaves") end
				if m <= 2 and not (dx == 0 and dz == 0) then put(tx + dx, h + 1, tz + dz, "pine_leaves") end
				if m <= 1 then put(tx + dx, h + 2, tz + dz, "pine_leaves") end
			end
		end
		put(tx, h + 3, tz, "pine_leaves")
	end

	-- Freestanding 3-wide stone stele with 100% solid backing (base at base_y, default 0).
	function W.stele(x, z, dir, text, where, base_y)
		local by = base_y or 0
		local perp = (dir == "n" or dir == "s") and { 1, 0 } or { 0, 1 }
		for d = -1, 1 do
			local sx, sz = x + perp[1] * d, z + perp[2] * d
			put(sx, by + 1, sz, "slate")
			put(sx, by + 2, sz, "stone_brick")
			put(sx, by + 3, sz, "marble")
		end
		W.sign_wall(x, by + 1.9, z, dir, "plaque", text, where)
	end

	-- Slate bollard + warm lantern (at ground y=0 or custom base_y).
	function W.bollard(x, z, base_y)
		local by = base_y or 0
		put(x, by + 1, z, "slate")
		put(x, by + 2, z, "lantern")
	end

	-- Specimen vitrine: marble plinth + display_case + crystal cluster.
	function W.vitrine(x, z, crystal_kind, specimen, label, base_y)
		local by = base_y or 0
		put(x, by + 1, z, "marble")
		put(x, by + 2, z, "display_case")
		put(x, by + 3, z, "crystal_" .. crystal_kind)
		W.meta(x, by + 2, z, {
			interact = "specimen",
			specimen = specimen,
			infotext = "Specimen Vitrine: " .. label .. " (click for mineral card)",
		})
	end

	-- Bookshelf stack tagged with canonical book_id and shelf_name.
	function W.shelf(x, y0, y1, z, book_id, shelf_name)
		local sm = {
			book_id = book_id,
			shelf_name = shelf_name,
			infotext = "Bookshelf: " .. shelf_name .. " (click to read)",
		}
		for y = y0, y1 do
			put(x, y, z, "bookshelf")
			W.meta(x, y, z, sm)
		end
	end

	function W.finalize()
		local nodes, meta_nodes = {}, {}
		for _, v in pairs(map) do nodes[#nodes + 1] = v end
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
		table.sort(meta_nodes, cmp_meta)
		return {
			nodes = nodes,
			node_map = map,
			meta = meta_nodes,
			meta_nodes = meta_nodes,
			meta_map = meta_map,
			doors = doors,
			lecterns = lecterns,
			signs = signs,
		}
	end

	return W
end

---------------------------------------------------------------------------- 1. town_south
-- Crystal Canal + 3 Arched Bridges + Symmetry Market Square + 24m Octahedral Clock Tower
-- + 6 Craft Stalls + 8 Furnished Academic Townhouses + Canal Mine Express Kiosk.

local function build_canal_bridge(W, x0, x1)
	-- Arched stone symmetry bridge spanning Crystal Canal (Z = -143..-129),
	-- stepping smoothly y = 0 -> 1 -> 2 -> 1 -> 0 with open water channel below crown.
	local mx = math.floor((x0 + x1) / 2)
	local deck_y = {
		[-129] = 0, [-130] = 0, [-131] = 1, [-132] = 1,
		[-133] = 2, [-134] = 2, [-135] = 2, [-136] = 2, [-137] = 2, [-138] = 2, [-139] = 2,
		[-140] = 1, [-141] = 1, [-142] = 0, [-143] = 0,
	}
	for z = -143, -129 do
		local dy = deck_y[z]
		for x = x0, x1 do
			local parapet = (x == x0 or x == x1)
			local under_arch = (z >= -138 and z <= -134)
			if not under_arch then
				for y = 0, dy do
					W.set(x, y, z, (y == dy) and (parapet and "stone_brick" or "plaza") or "stone_brick")
				end
			else
				-- Open arch channel over water at y = 0..1; arched deck slab at y = 2.
				W.set(x, 2, z, parapet and "stone_brick" or ((x == mx and z == -136) and "mosaic_4" or "plaza"))
				if z == -138 or z == -134 then
					if parapet then W.set(x, 1, z, "stone_brick") end
				end
			end
			if parapet then
				W.set(x, dy + 1, z, (z == -136 or z == -130 or z == -142) and "marble" or "stone_brick")
				if z == -136 then
					W.set(x, dy + 2, z, "pillar")
					W.set(x, dy + 3, z, "lantern")
				elseif z == -130 or z == -142 then
					W.set(x, dy + 2, z, "lantern")
				end
			end
		end
	end
end

local function build_clock_tower(W)
	-- 24-block Octahedral Clock Tower centered at (0, -170), footprint X = -4..4, Z = -174..-166.
	local cx, cz = 0, -170

	-- Ground plinth (y = 1..4), solid masonry backing north & south plaques cleanly.
	for dx = -4, 4 do
		for dz = -4, 4 do
			local x, z = cx + dx, cz + dz
			local adx, adz = math.abs(dx), math.abs(dz)
			local corner = (adx == 4 and adz == 4)
			if adx == 4 or adz == 4 then
				for y = 1, 4 do
					local mat = "stone_brick"
					if corner then mat = "slate_pillar"
					elseif y == 1 or y == 4 then mat = "slate"
					elseif ((adx == 4 and adz == 0) or (adz == 4 and adx == 0)) and y >= 2 and y <= 3 then mat = "limestone_raw"
					end
					W.set(x, y, z, mat)
				end
			else
				W.set(x, 0, z, "slate_tile")
				W.set(x, 4, z, "stone_brick")
			end
		end
	end
	-- Continuous grounded central shaft column (y = 1..18) integrating internal lancet & dial lamps.
	for y = 1, 18 do
		if y ~= 4 then
			local is_lamp = (y == 8 or y == 12 or y == 16 or y == 17)
			W.set(cx, y, cz, is_lamp and "lamp" or "slate_pillar")
		end
	end

	-- Mid tower shaft (y = 5..14), chamfered octagonal stone & limestone shaft with lit lancets.
	for y = 5, 14 do
		for dx = -3, 3 do
			for dz = -3, 3 do
				local adx, adz = math.abs(dx), math.abs(dz)
				if adx + adz <= 5 then
					local on_shell = (adx == 3 or adz == 3 or adx + adz == 5)
					if on_shell then
						local mat = "limestone_raw"
						if adx + adz == 5 then
							mat = "slate_pillar"
						elseif y == 5 or y == 10 or y == 14 then
							mat = "slate"
						elseif (adx == 0 or adz == 0) and (y >= 7 and y <= 9 or y >= 11 and y <= 13) then
							mat = "roof_glass"
						elseif (adx == 3 and adz == 1) or (adz == 3 and adx == 1) then
							mat = "stone_brick"
						end
						W.set(cx + dx, y, cz + dz, mat)
					end
				end
			end
		end
	end

	-- Clock Belfry (y = 15..18) with 4 glowing clock_face dials on all 4 cardinal facades!
	for y = 15, 18 do
		for dx = -3, 3 do
			for dz = -3, 3 do
				local adx, adz = math.abs(dx), math.abs(dz)
				if adx + adz <= 5 then
					local on_shell = (adx == 3 or adz == 3 or adx + adz == 5)
					if on_shell then
						local mat, p2 = "marble", 0
						if adx + adz == 5 then
							mat = "slate_pillar"
						elseif y == 15 or y == 18 then
							mat = "slate"
						elseif adx <= 1 and dz == 3 then
							mat, p2 = "clock_face", FACE.n
						elseif adx <= 1 and dz == -3 then
							mat, p2 = "clock_face", FACE.s
						elseif adz <= 1 and dx == 3 then
							mat, p2 = "clock_face", FACE.e
						elseif adz <= 1 and dx == -3 then
							mat, p2 = "clock_face", FACE.w
						else
							mat = "stone_brick"
						end
						W.set(cx + dx, y, cz + dz, mat, p2)
					end
				end
			end
		end
	end

	-- Stepped Verdigris Copper Spire (y = 19..21) topped by an exact |dx|+|dy|+|dz| <= 2
	-- octahedral m-3m amber crystal crown finial centered at (cx, 24, cz) (y = 22..26)!
	local spire = {
		{ y = 19, r = 3, lim = 5 },
		{ y = 20, r = 2, lim = 3 },
		{ y = 21, r = 2, lim = 2 },
	}
	for _, s in ipairs(spire) do
		for dx = -s.r, s.r do
			for dz = -s.r, s.r do
				if math.abs(dx) + math.abs(dz) <= s.lim then
					W.set(cx + dx, s.y, cz + dz, "copper_roof")
				end
			end
		end
	end
	for dx = -2, 2 do
		for dy = -2, 2 do
			for dz = -2, 2 do
				if math.abs(dx) + math.abs(dy) + math.abs(dz) <= 2 then
					W.set(cx + dx, 24 + dy, cz + dz, "crystal_block_amber")
				end
			end
		end
	end

	-- North & South base plaques (solid backing at Z = -166 and Z = -174, 2+ blocks clear air in front;
	-- Horatio stands clear at (0, 1, -163)).
	W.sign_wall(0, 2.5, -166, "n", "plaque",
		"# Octahedral Clock Tower\nOctahedral m-3m crown · 4-fold dials · Ask Horatio",
		"clock tower north plaque")
	W.sign_wall(0, 2.5, -174, "s", "plaque",
		"# Symmetry Market Square\nSix craft stalls · Crystal Canal to the north",
		"clock tower south plaque")
end

local function build_market_stall(W, x0, x1, z0, z1, face, awning, counter_meta, extras)
	local front_x = (face == "e") and x1 or x0
	local back_x  = (face == "e") and x0 or x1
	local p2 = FACE[face]
	for x = x0, x1 do
		for z = z0, z1 do
			W.set(x, 0, z, "plaza")
		end
	end
	-- Timber frame & solid back wall (y = 1..3) + colorful striped awning roof (y = 4).
	for z = z0, z1 do
		for y = 1, 3 do
			W.set(back_x, y, z, y == 1 and "stone_brick" or "planks")
		end
	end
	for _, pz in ipairs({ z0, z1 }) do
		for y = 1, 3 do W.set(front_x, y, pz, "wood_beam") end
	end
	for x = x0, x1 do
		for z = z0, z1 do
			local stripe = ((z - z0) % 2 == 0) and awning or "plaster"
			W.set(x, 4, z, stripe)
		end
	end
	-- Front interactive counter (z0+1..z1-1).
	for z = z0 + 1, z1 - 1 do
		W.set(front_x, 1, z, "cafe_counter", p2)
		if counter_meta then W.meta(front_x, 1, z, counter_meta) end
	end
	W.set(front_x, 3, z0 + 1, "lantern")
	W.set(front_x, 3, z1 - 1, "lantern")
	if extras then extras(back_x, front_x, z0, z1) end
end

local function build_townhouse(W, x0, x1, z0, z1, door_side, style)
	-- Two-story furnished Academic Townhouse / Cottage with pitched roof, chimney, flower boxes & doors.
	local wall_mat = style.wall or "brick_warm"
	local trim_mat = style.trim or "limestone_raw"
	local roof_mat = style.roof or "copper_roof"
	local rug_mat  = style.rug or "rug_teal"
	local book_id  = style.book_id or "museum_primer"
	local shelf_lbl = style.shelf_name or "Scholar's Home Library"

	local mx = math.floor((x0 + x1) / 2)
	local mz = math.floor((z0 + z1) / 2)

	-- Ground floor slab & upper floor (y = 5).
	for x = x0, x1 do
		for z = z0, z1 do
			W.set(x, 0, z, (x == x0 or x == x1 or z == z0 or z == z1) and "slate_tile" or "planks")
			if x > x0 and x < x1 and z > z0 and z < z1 then
				W.set(x, 5, z, "planks")
			end
		end
	end

	-- Outer walls (y = 1..8) with timber/stone corners, stringcourse, and lit windows.
	for x = x0, x1 do
		for z = z0, z1 do
			if x == x0 or x == x1 or z == z0 or z == z1 then
				local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
				local along = (z == z0 or z == z1) and (x - x0) or (z - z0)
				local win = (not corner) and (along % 4 == 2 or along % 4 == 3)
				for y = 1, 8 do
					local mat = wall_mat
					if y == 1 then mat = "stone_brick"
					elseif corner then mat = trim_mat
					elseif y == 5 or y == 8 then mat = "wood_beam"
					elseif win and (y == 2 or y == 3 or y == 6 or y == 7) then mat = "roof_glass"
					end
					W.set(x, y, z, mat)
				end
			end
		end
	end

	-- Pitched gable roof along X (y = 9..13).
	local half_z = math.floor((z1 - z0) / 2)
	for step = 0, math.min(5, half_z) do
		local ry = 9 + step
		for x = x0, x1 do
			for z = z0 + step, z1 - step do
				local on_eave = (z == z0 + step or z == z1 - step or step == math.min(5, half_z))
				local gable = (x == x0 or x == x1)
				if on_eave then
					W.set(x, ry, z, roof_mat)
				elseif gable then
					W.set(x, ry, z, trim_mat)
				end
			end
		end
	end

	-- Brick chimney rising 3 blocks above roof ridge.
	local chx, chz = x0 + 3, z0 + 3
	for y = 9, 15 do
		W.set(chx, y, chz, y == 15 and "slate" or "brick_warm")
		W.set(chx + 1, y, chz, y == 15 and "slate" or "brick_warm")
	end

	-- Clickable double entry door + threshold + bracketed entrance lantern on door_side.
	if door_side == "e" then
		W.door(x1, 1, mz, "z", false, "townhouse")
		W.door(x1, 1, mz + 1, "z", true, "townhouse")
		W.set(x1, 3, mz, "roof_glass")
		W.set(x1, 3, mz + 1, "roof_glass")
		W.set(x1 + 1, 0, mz, "plaza")
		W.set(x1 + 1, 0, mz + 1, "plaza")
		W.set(x1 + 1, 4, mz - 1, "wood_beam")
		W.set(x1 + 1, 3, mz - 1, "lantern")
		W.set(x1 + 1, 1, mz - 3, "flower_pink")
		W.set(x1 + 1, 1, mz + 4, "flower_blue")
	elseif door_side == "w" then
		W.door(x0, 1, mz, "z", false, "townhouse")
		W.door(x0, 1, mz + 1, "z", true, "townhouse")
		W.set(x0, 3, mz, "roof_glass")
		W.set(x0, 3, mz + 1, "roof_glass")
		W.set(x0 - 1, 0, mz, "plaza")
		W.set(x0 - 1, 0, mz + 1, "plaza")
		W.set(x0 - 1, 4, mz - 1, "wood_beam")
		W.set(x0 - 1, 3, mz - 1, "lantern")
		W.set(x0 - 1, 1, mz - 3, "flower_white")
		W.set(x0 - 1, 1, mz + 4, "flower_pink")
	elseif door_side == "n" then
		W.door(mx, 1, z1, "x", false, "townhouse")
		W.door(mx + 1, 1, z1, "x", true, "townhouse")
		W.set(mx, 3, z1, "roof_glass")
		W.set(mx + 1, 3, z1, "roof_glass")
		W.set(mx, 0, z1 + 1, "plaza")
		W.set(mx + 1, 0, z1 + 1, "plaza")
		W.set(mx - 1, 4, z1 + 1, "wood_beam")
		W.set(mx - 1, 3, z1 + 1, "lantern")
		W.set(mx - 3, 1, z1 + 1, "flower_blue")
		W.set(mx + 4, 1, z1 + 1, "flower_white")
	else
		W.door(mx, 1, z0, "x", false, "townhouse")
		W.door(mx + 1, 1, z0, "x", true, "townhouse")
		W.set(mx, 3, z0, "roof_glass")
		W.set(mx + 1, 3, z0, "roof_glass")
		W.set(mx, 0, z0 - 1, "plaza")
		W.set(mx + 1, 0, z0 - 1, "plaza")
		W.set(mx - 1, 4, z0 - 1, "wood_beam")
		W.set(mx - 1, 3, z0 - 1, "lantern")
		W.set(mx - 3, 1, z0 - 1, "flower_pink")
		W.set(mx + 4, 1, z0 - 1, "flower_white")
	end

	-- Furnished Ground Floor & 2F warm lighting: woven rug, study table + 2 chairs, bookshelves, lamps.
	for x = mx - 2, mx + 2 do
		for z = mz - 1, mz + 1 do
			W.set(x, 1, z, rug_mat)
		end
	end
	W.set(mx, 1, mz, "table")
	W.set(mx - 1, 1, mz, "chair_node", FACE.e)
	W.set(mx + 1, 1, mz, "chair_node", FACE.w)
	W.set(mx, 4, mz, "lamp")
	W.set(mx - 3, 4, mz, "lantern")
	W.set(mx + 3, 4, mz, "lantern")
	-- 2F warm interior lighting behind y = 6..7 windows (ceiling tie-beam + floor lanterns).
	for z = z0 + 1, z1 - 1 do
		W.set(mx, 8, z, (z == mz) and "lamp" or "wood_beam")
	end
	W.set(mx - 4, 6, mz, "lantern")
	W.set(mx + 4, 6, mz, "lantern")
	W.set(mx - 4, 6, mz - 3, "lantern")
	W.set(mx + 4, 6, mz + 3, "lantern")
	-- Bookshelves along a wall opposite the door.
	if door_side == "e" then
		for z = mz - 2, mz + 2 do W.shelf(x0 + 1, 1, 3, z, book_id, shelf_lbl) end
	elseif door_side == "w" then
		for z = mz - 2, mz + 2 do W.shelf(x1 - 1, 1, 3, z, book_id, shelf_lbl) end
	elseif door_side == "n" then
		for x = mx - 2, mx + 2 do W.shelf(x, 1, 3, z0 + 1, book_id, shelf_lbl) end
	else
		for x = mx - 2, mx + 2 do W.shelf(x, 1, 3, z1 - 1, book_id, shelf_lbl) end
	end
end

local function build_town_south(W)
	-- 1. North & South Canal Quays (Z = -129..-126 and Z = -147..-143, X = -136..136).
	for x = -136, 136 do
		for z = -129, -126 do
			W.set(x, 0, z, (z == -129 or z == -126) and "slate_tile" or "plaza")
		end
		for z = -147, -143 do
			W.set(x, 0, z, (z == -143 or z == -147) and "slate_tile" or "plaza")
		end
	end
	-- Connector approaches from campus_south (Z = -125..-123) at Central, West, and East bridges.
	for z = -125, -123 do
		W.set(-4, 0, z, "slate_tile")
		for x = -3, 3 do W.set(x, 0, z, "plaza") end
		W.set(4, 0, z, "slate_tile")
		for _, cx in ipairs({ -64, 64 }) do
			W.set(cx - 3, 0, z, "slate_tile")
			for x = cx - 2, cx + 2 do W.set(x, 0, z, "plaza") end
			W.set(cx + 3, 0, z, "slate_tile")
		end
	end

	-- 2. Crystal Canal basin (Z = -142..-130, X = -136..136): recessed water_tile at y = 0 over y = -1 bed.
	for x = -136, 136 do
		W.set(x, 0, -130, "marble")
		W.set(x, 0, -142, "marble")
		for z = -141, -131 do
			W.set(x, -1, z, (z == -136 and x % 8 == 0) and "crystal_block_cyan" or "gravel_mineral")
			W.set(x, 0, z, "water_tile")
		end
	end
	-- Canal quay lanterns & benches (strictly outside bridge footprints and Canal Express Kiosk).
	for x = -128, 128, 16 do
		if math.abs(x) > 16 and math.abs(math.abs(x) - 64) > 8 then
			W.bollard(x, -129)
			W.bollard(x, -143)
			for bx = x + 3, x + 5 do
				W.set(bx, 1, -127, "bench", FACE.s)
				W.set(bx, 1, -145, "bench", FACE.n)
			end
		end
	end

	-- 3. Three Arched Stone Symmetry Bridges spanning the Crystal Canal.
	build_canal_bridge(W, -5, 5)
	build_canal_bridge(W, -68, -60)
	build_canal_bridge(W, 60, 68)

	-- 4. Canal Mine Express Kiosk near (0, 1, -126): open pavilion at X = 6..12, Z = -128..-124.
	for x = 6, 12 do
		for z = -128, -124 do
			W.set(x, 0, z, (x == 6 or x == 12 or z == -128 or z == -124) and "slate_tile" or "mosaic_4")
		end
	end
	for _, px in ipairs({ 6, 12 }) do
		for _, pz in ipairs({ -128, -124 }) do
			W.set(px, 1, pz, "slate")
			for y = 2, 4 do W.set(px, y, pz, "wood_beam") end
		end
	end
	for x = 6, 12 do
		for z = -128, -124 do
			W.set(x, 5, z, "copper_roof")
		end
	end
	W.set(9, 6, -126, "crystal_block_cyan")
	W.set(9, 7, -126, "crystal_cyan")
	-- Glowing Waystone at (8, 1, -126) for instant express descent to Underground Mine Hub!
	W.set(8, 1, -126, "waystone", FACE.w)
	W.meta(8, 1, -126, {
		interact = "mine_elevator",
		target = "mine_hub",
		infotext = "Canal Mine Express Waystone (click to ride to Underground Mine Hub)",
	})
	W.set(7, 4, -126, "lantern")
	-- Solid stone east back wall (X = 12, Z = -127..-125) carrying Express Kiosk plaque facing west.
	for z = -127, -125 do
		for y = 1, 3 do W.set(12, y, z, y == 1 and "slate" or "stone_brick") end
	end
	W.sign_wall(12, 2.0, -126, "w", "plaque",
		"# Canal Mine Express\nClick waystone to descend to the Crystal Mine",
		"canal mine express plaque")

	-- 5. Symmetry Market Square (X = -48..48, Z = -194..-148).
	for x = -48, 48 do
		for z = -194, -148 do
			local edge = (x == -48 or x == 48 or z == -194 or z == -148)
			local dx, dz = math.abs(x), math.abs(z + 170)
			local mat = "plaza"
			if edge then
				mat = "slate_tile"
			elseif (dx == 12 and dz <= 12) or (dz == 12 and dx <= 12) then
				mat = "mosaic_4"
			elseif dx == 0 or dz == 0 then
				mat = "slate_tile"
			end
			W.set(x, 0, z, mat)
		end
	end
	-- Open square entrances on N, W, E, S.
	for x = -5, 5 do
		W.set(x, 0, -148, "plaza")
		W.set(x, 0, -194, "plaza")
	end
	for z = -179, -175 do
		W.set(-48, 0, z, "plaza")
		W.set(48, 0, z, "plaza")
	end

	-- 24-block Octahedral Clock Tower at (0, -170) (Horatio stands clear at (0, 1, -163)).
	build_clock_tower(W)

	-- 6 Colorful Timber-and-Awning Craft Stalls (3 West, 3 East; clear of Maya (-19,1,-169) & Emil (19,1,-169)).
	build_market_stall(W, -27, -22, -161, -155, "e", "awning_red", {
		interact = "unit_cell_shop",
		infotext = "Unit Cell Palette Stall: Free Block Kits (click)",
	}, function(bx, _, z0, _)
		W.vitrine(bx + 2, z0 + 1, "cyan", "fluorite", "Fluorite")
		W.set(bx + 2, 1, z0 + 5, "topiary")
	end)

	build_market_stall(W, -27, -22, -173, -167, "e", "awning_teal", {
		interact = "unit_cell_shop",
		infotext = "Gem Cutter Maya's Lapidary Stall (click)",
	}, function(bx, _, z0, _)
		W.vitrine(bx + 2, z0 + 1, "purple", "quartz", "Amethyst Quartz")
		W.vitrine(bx + 2, z0 + 5, "emerald", "emerald", "Emerald Beryl")
	end)

	build_market_stall(W, -27, -22, -185, -179, "e", "awning_red", {
		interact = "specimen",
		specimen = "pyrite",
		infotext = "Crystal Curios Stall: Mineral Specimens (click)",
	}, function(bx, _, z0, _)
		W.vitrine(bx + 2, z0 + 1, "amber", "pyrite", "Pyrite")
		W.vitrine(bx + 2, z0 + 5, "cyan", "calcite", "Calcite")
	end)

	build_market_stall(W, 22, 27, -161, -155, "w", "awning_teal", {
		interact = "cafe_menu",
		infotext = "Market Espresso Stall: 14 Bravais Blends (click)",
	}, function(bx, _, z0, _)
		W.set(bx - 2, 1, z0 + 1, "topiary")
		W.set(bx - 2, 1, z0 + 5, "topiary")
	end)

	build_market_stall(W, 22, 27, -173, -167, "w", "awning_red", {
		interact = "cafe_menu",
		infotext = "Baker Emil's Polyhedra Bakery (click)",
	}, function(bx, _, z0, _)
		W.shelf(bx - 1, 1, 2, z0 + 2, "symmetry_cheat_sheet", "Baker Emil's Symmetry Recipes")
		W.shelf(bx - 1, 1, 2, z0 + 4, "symmetry_cheat_sheet", "Baker Emil's Symmetry Recipes")
	end)

	build_market_stall(W, 22, 27, -185, -179, "w", "awning_teal", {
		interact = "specimen",
		specimen = "dolomite",
		infotext = "Market Field Guide & Mineral Stall (click)",
	}, function(bx, _, z0, _)
		W.shelf(bx - 1, 1, 2, z0 + 1, "field_guide_habits", "Market Field Guides")
		W.vitrine(bx - 2, z0 + 5, "amber", "dolomite", "Dolomite")
		W.lectern(bx - 3, 1, z0 + 3, "w", "field_guide_habits", "Field Guide to Crystal Habits")
	end)

	-- Market Square benches, lanterns, corner topiaries, and South Market stele.
	for _, bx in ipairs({ -36, -35, -34, 34, 35, 36 }) do
		W.set(bx, 1, -152, "bench", FACE.s)
		W.set(bx, 1, -190, "bench", FACE.n)
	end
	for _, cp in ipairs({
		{ -44, -152 }, { 44, -152 }, { -44, -190 }, { 44, -190 },
		{ -12, -152 }, { 12, -152 }, { -12, -188 }, { 12, -188 },
	}) do
		W.bollard(cp[1], cp[2])
	end
	for _, tp in ipairs({ { -46, -150 }, { 46, -150 }, { -46, -192 }, { 46, -192 } }) do
		W.set(tp[1], 1, tp[2], "topiary")
	end
	W.stele(0, -191, "n",
		"# Symmetry Market Square\nTalk to Maya, Emil & Horatio · Stalls open daily",
		"market square south stele")

	-- 6. Cobbled West & East Townhouse Streets (Z = -208..-144, X = ±61..±67) + Cross Lanes (Z = -179..-175).
	for _, sx in ipairs({ -64, 64 }) do
		for z = -208, -144 do
			W.set(sx - 3, 0, z, "slate_tile")
			for x = sx - 2, sx + 2 do W.set(x, 0, z, "path") end
			W.set(sx + 3, 0, z, "slate_tile")
		end
	end
	for z = -179, -175 do
		local curb = (z == -179 or z == -175)
		for x = -128, -49 do W.set(x, 0, z, curb and "slate_tile" or "path") end
		for x = 49, 128 do W.set(x, 0, z, curb and "slate_tile" or "path") end
	end
	for _, lz in ipairs({ -152, -166, -186, -200 }) do
		W.bollard(-68, lz)
		W.bollard(-60, lz)
		W.bollard(60, lz)
		W.bollard(68, lz)
	end

	-- 7. Eight Academic Townhouses / Cottages (4 West, 4 East), each furnished inside!
	build_townhouse(W, -118, -98, -170, -154, "s", {
		wall = "brick_warm", trim = "limestone_raw", roof = "copper_roof", rug = "rug_amber",
		book_id = "bragg_dinner_table", shelf_name = "Bragg Cottage Study",
	})
	build_townhouse(W, -92, -72, -170, -154, "e", {
		wall = "limestone_raw", trim = "stone_brick", roof = "wood_beam", rug = "rug_teal",
		book_id = "space_groups_guide", shelf_name = "Fedorov Townhouse Books",
	})
	build_townhouse(W, -118, -98, -204, -186, "n", {
		wall = "sandstone", trim = "stone_brick", roof = "copper_roof", rug = "rug_teal",
		book_id = "hauy_dropped_calcite", shelf_name = "Haüy Cottage Library",
	})
	build_townhouse(W, -92, -72, -204, -186, "e", {
		wall = "brick_warm", trim = "sandstone", roof = "copper_roof", rug = "rug_amber",
		book_id = "chirality_hands", shelf_name = "Pasteur Townhouse Study",
	})

	build_townhouse(W, 72, 92, -170, -154, "w", {
		wall = "limestone_raw", trim = "stone_brick", roof = "copper_roof", rug = "rug_amber",
		book_id = "xray_invisible_atoms", shelf_name = "Laue Townhouse Study",
	})
	build_townhouse(W, 98, 118, -170, -154, "s", {
		wall = "brick_warm", trim = "limestone_raw", roof = "wood_beam", rug = "rug_teal",
		book_id = "pentagon_tile_tragedy", shelf_name = "Penrose Cottage Books",
	})
	build_townhouse(W, 72, 92, -204, -186, "w", {
		wall = "sandstone", trim = "limestone_raw", roof = "copper_roof", rug = "rug_teal",
		book_id = "mirror_inversion_riddles", shelf_name = "Curie Townhouse Library",
	})
	build_townhouse(W, 98, 118, -204, -186, "n", {
		wall = "brick_warm", trim = "stone_brick", roof = "copper_roof", rug = "rug_amber",
		book_id = "shechtman_impossible_spot", shelf_name = "Shechtman Cottage Study",
	})

	-- Town street trees (oak + pine), garden flowers & residential street plaques (inside X=-136..136, Z=-212..-148).
	for _, t in ipairs({
		{ -130, -158, "pine" }, { -130, -196, "oak" }, { -110, -211, "pine" }, { -80, -211, "oak" },
		{ -36, -205, "oak" },   { -18, -205, "pine" }, { 18, -205, "pine" },   { 36, -205, "oak" },
		{ 80, -211, "oak" },    { 110, -211, "pine" }, { 130, -196, "oak" },   { 130, -158, "pine" },
		{ -55, -156, "pine" },  { -55, -196, "oak" },  { 55, -156, "pine" },   { 55, -196, "oak" },
	}) do
		if t[3] == "pine" then W.pine_tree(t[1], t[2], 4) else W.tree(t[1], t[2], 4) end
	end
	W.stele(-56, -173, "s",
		"# West Scholars' Row\nFour academic cottages · Canal Bridge north",
		"west townhouse quarter stele")
	W.stele(56, -173, "s",
		"# East Scholars' Row\nFour academic cottages · Canal Bridge north",
		"east townhouse quarter stele")
end

---------------------------------------------------------------------------- 2. town_north
-- Synchrotron Storage Ring Lab (center (0, 0, 186), R_out = 34, R_in = 24),
-- Ring Courtyard Park, 4 Tangential Experimental Beamline Hutches, Visitor Viewing Terrace.

local function build_beamline_hutch(W, x0, x1, z0, z1, door_dir, info)
	local mx = math.floor((x0 + x1) / 2)
	local mz = math.floor((z0 + z1) / 2)

	for x = x0, x1 do
		for z = z0, z1 do
			local edge = (x == x0 or x == x1 or z == z0 or z == z1)
			W.set(x, 0, z, edge and "slate_tile" or "plaza")
			W.set(x, 8, z, edge and "slate" or ((x == mx or z == mz) and "roof_glass" or "copper_roof"))
		end
	end

	-- Solid slate/stone_brick hutch walls (y = 1..7) with wide open visitor portal.
	for x = x0, x1 do
		for z = z0, z1 do
			if x == x0 or x == x1 or z == z0 or z == z1 then
				local corner = (x == x0 or x == x1) and (z == z0 or z == z1)
				local in_door = (door_dir == "s" and z == z0 and math.abs(x - mx) <= 2)
					or (door_dir == "n" and z == z1 and math.abs(x - mx) <= 2)
					or (door_dir == "e" and x == x1 and math.abs(z - mz) <= 2)
					or (door_dir == "w" and x == x0 and math.abs(z - mz) <= 2)
				for y = 1, 7 do
					if in_door and y <= 4 then
						-- Open beamline hutch portal.
					else
						local mat = "stone_brick"
						if corner then mat = "slate_pillar"
						elseif y == 1 or y == 7 then mat = "slate"
						elseif not in_door and y >= 3 and y <= 5 and (x == mx or z == mz) then mat = "roof_glass"
						end
						W.set(x, y, z, mat)
					end
				end
			end
		end
	end

	-- Interior beamline_magnet console (clickable synchrotron lab), chalkboard (bragg_lab), lectern, vitrine, desk.
	local synch_meta = {
		interact = "synchrotron",
		infotext = "Beamline " .. info.code .. " Console: Open Synchrotron Lab (click)",
	}
	for dx = -2, 2 do
		W.set(mx + dx, 1, mz, "beamline_magnet", FACE.s)
		W.meta(mx + dx, 1, mz, synch_meta)
		if dx == 0 then
			W.set(mx, 2, mz, "crystal_block_cyan")
			W.meta(mx, 2, mz, synch_meta)
		end
	end
	-- Chalkboard on solid interior wall opposite door.
	local bragg_meta = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click to open)" }
	local cb_z = (door_dir == "s") and (z1 - 1) or (z0 + 1)
	for x = mx - 2, mx + 2 do
		W.set(x, 1, cb_z, "slate")
		W.set(x, 2, cb_z, "chalkboard")
		W.set(x, 3, cb_z, "chalkboard")
		W.meta(x, 2, cb_z, bragg_meta)
		W.meta(x, 3, cb_z, bragg_meta)
	end
	W.lectern(mx - 6, 1, mz, "e", info.book_id, info.book_title)
	W.vitrine(mx + 6, mz, info.crystal, info.specimen, info.specimen_label)
	W.set(mx - 6, 1, mz + 3, "table")
	W.set(mx - 5, 1, mz + 3, "chair_node", FACE.w)
	W.set(mx - 7, 1, mz + 3, "chair_node", FACE.e)
	W.set(mx, 7, mz, "lamp")
	W.set(mx - 5, 7, mz, "lantern")
	W.set(mx + 5, 7, mz, "lantern")

	-- Exterior hutch banner mounted on solid fascia above portal (y = 6.0, 2+ blocks clear air).
	if door_dir == "s" then
		W.sign_wall(mx, 6.0, z0, "s", "banner", "# " .. info.title .. "\n" .. info.sub, "synchrotron hutch " .. info.code)
	else
		W.sign_wall(mx, 6.0, z1, "n", "banner", "# " .. info.title .. "\n" .. info.sub, "synchrotron hutch " .. info.code)
	end
end

local function build_town_north(W)
	local cx, cz = 0, 186
	local r_in, r_out = 24, 34

	-- 1. Grand Approach Boulevard from North Promenade Gate (Z = 143..153, X = -5..5).
	-- /goto synchrotron stands at (0, 1, 148).
	for z = 143, 154 do
		W.set(-5, 0, z, "slate_tile")
		for x = -4, 4 do W.set(x, 0, z, "plaza") end
		W.set(5, 0, z, "slate_tile")
	end
	W.bollard(-5, 145)
	W.bollard(5, 145)
	W.bollard(-5, 150)
	W.bollard(5, 150)

	-- 2. Main Circular Synchrotron Storage Ring (24 <= r <= 34, centered at (0, 0, 186)).
	local synch_ring_meta = {
		interact = "synchrotron",
		infotext = "Synchrotron Dipole Magnet: Open X-Ray Beamline Console (click)",
	}
	for dx = -r_out - 1, r_out + 1 do
		for dz = -r_out - 1, r_out + 1 do
			local r = math.sqrt(dx * dx + dz * dz)
			local x, z = cx + dx, cz + dz
			if r >= r_in - 0.5 and r <= r_out + 0.5 then
				local on_outer = (r >= r_out - 0.9)
				local on_inner = (r <= r_in + 0.9)
				local on_beam  = (math.abs(r - 29.0) <= 0.65)
				-- Wide cardinal walk-through portals along N/S/E/W axes (width 7).
				local cardinal_portal = (math.abs(dx) <= 3 or math.abs(dz) <= 3)

				-- Accelerator tunnel floor (y = 0) & ribbed glass/copper vault roof (y = 9..10).
				W.set(x, 0, z, (on_outer or on_inner) and "slate_tile" or (on_beam and "slate_grid" or "plaza"))
				local rib = (math.abs(dx) <= 1 or math.abs(dz) <= 1 or math.abs(math.abs(dx) - math.abs(dz)) <= 1)
				W.set(x, 9, z, (on_outer or on_inner or rib) and "slate" or "roof_glass")
				if on_outer or on_inner or rib then W.set(x, 10, z, "copper_roof") end

				-- Outer & inner accelerator tunnel walls (y = 1..8) with panoramic glass & cardinal portals.
				if on_outer or on_inner then
					local solid_banner_wall = (on_outer and dz < -28 and math.abs(dx) <= 4)
					for y = 1, 8 do
						if cardinal_portal and y <= 5 then
							-- Walk-through entry/courtyard/terrace/hutch portal.
						elseif solid_banner_wall and y >= 6 and y <= 8 then
							W.set(x, y, z, y == 6 and "slate" or "stone_brick")
						elseif y == 1 or y == 8 then
							W.set(x, y, z, "slate")
						elseif rib then
							W.set(x, y, z, "slate_pillar")
						elseif y >= 3 and y <= 6 then
							W.set(x, y, z, "roof_glass")
						else
							W.set(x, y, z, "stone_brick")
						end
					end
				elseif on_beam and not cardinal_portal then
					-- Glowing beamline_magnet ring track (y = 1) + cyan vacuum beam pipe (y = 2).
					local face_p2 = (math.abs(dx) >= math.abs(dz)) and FACE.n or FACE.e
					if (math.abs(dx) + math.abs(dz)) % 3 == 0 then
						W.set(x, 1, z, "beamline_magnet", face_p2)
						W.meta(x, 1, z, synch_ring_meta)
						W.set(x, 2, z, "beamline_magnet", face_p2)
						W.meta(x, 2, z, synch_ring_meta)
					else
						W.set(x, 1, z, "slate")
						W.set(x, 2, z, "crystal_block_cyan")
						W.meta(x, 2, z, synch_ring_meta)
					end
				end
			end
		end
	end
	-- Tunnel overhead lamps every 30 degrees around r = 29.
	for k = 0, 11 do
		local ang = k * math.pi / 6
		local lx = math.floor(cx + 29 * math.cos(ang) + 0.5)
		local lz = math.floor(cz + 29 * math.sin(ang) + 0.5)
		W.set(lx, 8, lz, "lamp")
	end

	-- 3. South Control Atrium inside South Portal (Dr. Lin stands cleanly at (0, 1, 156)).
	for x = -6, 6 do
		for z = 152, 160 do
			local ctr = math.abs(x) <= 2 and z >= 154 and z <= 158
			W.set(x, 0, z, ctr and "mosaic_4" or "plaza")
		end
	end
	-- Flanking interactive Synchrotron Control Consoles at (-5, 1, 156) & (5, 1, 156) (clear of Dr. Lin!).
	for _, sx in ipairs({ -5, 5 }) do
		W.set(sx, 1, 156, "beamline_magnet", sx < 0 and FACE.e or FACE.w)
		W.meta(sx, 1, 156, {
			interact = "synchrotron",
			infotext = "Synchrotron Main Control Console (click to tune X-ray keV)",
		})
		W.set(sx, 2, 156, "lantern")
	end
	W.lectern(3, 1, 154, "w", "xray_invisible_atoms", "Seeing Invisible Atoms with X-Rays")
	-- Flat solid 9-wide portico gable fascia at Z = 152, y = 6..8 for crisp entrance banner.
	for x = -5, 5 do
		for y = 6, 8 do W.set(x, y, 152, y == 6 and "slate" or "stone_brick") end
		W.set(x, 9, 152, "copper_roof")
	end
	W.sign_wall(0, 7.0, 152, "s", "banner", "# SYNCHROTRON STORAGE RING\nTune X-ray keV · Meet Dr. Lin inside", "synchrotron entrance banner")

	-- 4. Interior Walk-In Ring Courtyard Park (r < 24, centered at (0, 0, 186)).
	for dx = -23, 23 do
		for dz = -23, 23 do
			local r = math.sqrt(dx * dx + dz * dz)
			if r < 23.5 then
				local x, z = cx + dx, cz + dz
				if math.abs(dx) <= 2 or math.abs(dz) <= 2 or (r >= 9.5 and r <= 12.0) then
					W.set(x, 0, z, (math.abs(dx) == 2 or math.abs(dz) == 2) and "slate_tile" or "plaza")
				end
			end
		end
	end
	-- Central Synchrotron Light Fountain (r <= 5).
	for dx = -5, 5 do
		for dz = -5, 5 do
			local r = math.sqrt(dx * dx + dz * dz)
			if r <= 5.2 then
				local x, z = cx + dx, cz + dz
				local rim = r >= 4.2
				W.set(x, 0, z, (not rim and (dx == 0 or dz == 0)) and "mosaic_4" or "slate_tile")
				W.set(x, 1, z, rim and "marble" or "water_tile")
			end
		end
	end
	W.set(cx, 1, cz, "marble")
	W.set(cx, 2, cz, "marble")
	W.set(cx, 3, cz, "crystal_block_cyan")
	W.set(cx, 4, cz, "crystal_block_cyan")
	W.set(cx, 5, cz, "crystal_cyan")
	-- Courtyard trees, benches, lanterns & flowers (r ~ 16 in 4 quadrants).
	for _, qp in ipairs({ { -13, -13, "oak" }, { 13, -13, "pine" }, { -13, 13, "pine" }, { 13, 13, "oak" } }) do
		if qp[3] == "pine" then W.pine_tree(cx + qp[1], cz + qp[2], 4) else W.tree(cx + qp[1], cz + qp[2], 4) end
		W.bollard(cx + (qp[1] > 0 and 8 or -8), cz + (qp[2] > 0 and 8 or -8))
	end
	for _, bx in ipairs({ -7, -6, -5, 5, 6, 7 }) do
		W.set(cx + bx, 1, cz - 10, "bench", FACE.n)
		W.set(cx + bx, 1, cz + 10, "bench", FACE.s)
	end
	W.stele(cx - 7, cz - 5, "s",
		"# Ring Courtyard Park\nElectrons race around the 34m storage ring",
		"synchrotron courtyard plaque")

	-- 5. Four Tangential Experimental Beamline Hutches + connecting glass beamline ducts & walks.
	build_beamline_hutch(W, -68, -40, 156, 174, "s", {
		code = "BL-1", title = "BEAMLINE BL-1 · PROTEINS", sub = "High-brilliance macromolecular diffraction",
		book_id = "bragg_dinner_table", book_title = "The Braggs at Dinner",
		crystal = "purple", specimen = "quartz", specimen_label = "Quartz Monochromator",
	})
	build_beamline_hutch(W, -68, -40, 198, 216, "n", {
		code = "BL-2", title = "BEAMLINE BL-2 · POWDER", sub = "High-energy 25 keV powder diffractometry",
		book_id = "shechtman_impossible_spot", book_title = "Shechtman's Impossible Spot",
		crystal = "amber", specimen = "pyrite", specimen_label = "Pyrite Standard",
	})
	build_beamline_hutch(W, 40, 68, 156, 174, "s", {
		code = "BL-3", title = "BEAMLINE BL-3 · LAUE", sub = "Polychromatic single-crystal Laue station",
		book_id = "xray_invisible_atoms", book_title = "Seeing Invisible Atoms with X-Rays",
		crystal = "cyan", specimen = "fluorite", specimen_label = "Fluorite Laue Standard",
	})
	build_beamline_hutch(W, 40, 68, 198, 216, "n", {
		code = "BL-4", title = "BEAMLINE BL-4 · NANO", sub = "Sub-micron crystal tomography beamline",
		book_id = "space_groups_230", book_title = "Why 230 Space Groups?",
		crystal = "emerald", specimen = "emerald", specimen_label = "Emerald Prism",
	})
	-- Walkways & elevated glass beamline vacuum ducts linking Ring to the 4 Hutches.
	for _, z in ipairs({ 185, 186, 187 }) do
		for x = -72, -35 do W.set(x, 0, z, "plaza") end
		for x = 35, 72 do W.set(x, 0, z, "plaza") end
	end
	for _, sx in ipairs({ -54, 54 }) do
		for z = 152, 220 do
			if z < 156 or (z > 174 and z < 198) or z > 216 then
				for dx = -2, 2 do W.set(sx + dx, 0, z, math.abs(dx) == 2 and "slate_tile" or "plaza") end
			end
		end
	end
	for _, z in ipairs({ 165, 207 }) do
		for x = -39, -27 do W.set(x, 3, z, (x % 3 == 0) and "beamline_magnet" or "roof_glass", FACE.e) end
		for x = 27, 39 do W.set(x, 3, z, (x % 3 == 0) and "beamline_magnet" or "roof_glass", FACE.w) end
		for _, px in ipairs({ -39, -33, 33, 39 }) do
			W.set(px, 0, z, "slate_tile")
			W.set(px, 1, z, "slate")
			W.set(px, 2, z, "slate_pillar")
		end
	end

	-- 6. North Visitor Viewing Terrace (X = -24..24, Z = 221..227) overlooking the wild Highlands!
	for x = -24, 24 do
		for z = 221, 227 do
			local rim = (x == -24 or x == 24 or z == 227)
			W.set(x, 0, z, rim and "slate_tile" or "plaza")
			if rim then
				W.set(x, 1, z, "marble")
				if x % 8 == 0 or z == 221 then
					W.set(x, 2, z, "pillar")
					W.set(x, 3, z, "lantern")
				elseif (x + z) % 2 == 0 then
					W.set(x, 2, z, "post")
				end
			end
		end
	end
	for _, bx in ipairs({ -14, -13, -12, 12, 13, 14 }) do
		W.set(bx, 1, 225, "bench", FACE.n)
	end
	W.stele(0, 225, "s",
		"# North Crystal Highlands\nQuartz ridges & emerald forests stretch beyond",
		"synchrotron north overlook stele")

	-- 7. Outer Synchrotron Parkland Groves (X = -128..-76 and X = 76..128, strictly inside town_north).
	for _, sx in ipairs({ -1, 1 }) do
		for _, t in ipairs({
			{ 84, 156, "pine" }, { 104, 162, "oak" },  { 122, 154, "pine" },
			{ 82, 184, "oak" },  { 102, 188, "pine" }, { 122, 186, "oak" },
			{ 86, 214, "pine" }, { 108, 218, "oak" },  { 124, 214, "pine" },
		}) do
			local tx = sx * t[1]
			if t[3] == "pine" then W.pine_tree(tx, t[2], 4) else W.tree(tx, t[2], 4) end
		end
		-- Natural granite & crystal outcrop accents.
		for _, oc in ipairs({ { 94, 174, "cyan" }, { 114, 200, "purple" } }) do
			local ox = sx * oc[1]
			W.set(ox, 1, oc[2], "granite")
			W.set(ox + sx, 1, oc[2], "moss_stone")
			W.set(ox, 2, oc[2], "crystal_" .. oc[3])
		end
	end
end

---------------------------------------------------------------------------- 3. town_sw
-- Botanical Glasshouse & Phyllotaxis Conservatory (X = -166..-129, Z = -122..-37).

local function build_town_sw(W)
	-- Approach path from campus_west Bravais Orchard (Z = -52..-50 at X = -129) down to East Entrance.
	for x = -137, -129 do
		W.set(x, 0, -53, "slate_tile")
		for z = -52, -50 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -49, "slate_tile")
	end
	for z = -114, -50 do
		W.set(-137, 0, z, "slate_tile")
		for x = -136, -133 do W.set(x, 0, z, "plaza") end
		W.set(-132, 0, z, "slate_tile")
	end
	for _, lz in ipairs({ -108, -94, -84, -72, -58 }) do
		W.bollard(-132, lz)
	end

	-- Arched Glass-and-Iron Conservatory: X = -162..-138, Z = -110..-46, height Y = 1..15.
	local x0, x1, z0, z1 = -162, -138, -110, -46
	local cx, cz = -150, -78

	-- Floor: hexagonal honeycomb mosaic_6 nave + plaza walkways + slate_tile borders.
	for x = x0, x1 do
		for z = z0, z1 do
			local rim = (x == x0 or x == x1 or z == z0 or z == z1)
			local nave = (math.abs(x - cx) <= 3 or math.abs(z - cz) <= 3)
			local hex_cell = ((x + z) % 3 == 0)
			W.set(x, 0, z, rim and "slate_tile" or (nave and "mosaic_6" or (hex_cell and "mosaic_6" or "plaza")))
		end
	end

	-- Perimeter walls & arched barrel-vault glass roof (y = 1..14).
	for z = z0, z1 do
		local rib = (z == z0 or z == z1 or (z - z0) % 8 == 0)
		local east_door = (math.abs(z - cz) <= 2)
		for y = 1, 8 do
			for _, x in ipairs({ x0, x1 }) do
				if x == x1 and east_door and y <= 5 then
					-- Wide open East Conservatory Portal (Z = -80..-76).
				elseif x == x1 and math.abs(z - cz) <= 3 and y >= 6 and y <= 8 then
					W.set(x, y, z, y == 6 and "slate" or "stone_brick")
				elseif y == 1 then
					W.set(x, y, z, "stone_brick")
				elseif y == 2 then
					W.set(x, y, z, "slate")
				elseif rib then
					W.set(x, y, z, "slate_pillar")
				else
					W.set(x, y, z, "roof_glass")
				end
			end
		end
		-- Curved barrel-vault roof spanning X = -162..-138 (half-width 12, rising y = 9..14).
		for dx = -12, 12 do
			local adx = math.abs(dx)
			local ry = 14 - math.floor(adx * adx / 26)
			local mat = (adx == 0) and "copper_roof" or (rib and "slate" or "roof_glass")
			W.set(cx + dx, ry, z, mat)
		end
	end
	-- North & South glass gable end walls (Z = -46 and Z = -110) with open South Portal (X = -152..-148).
	for dx = -12, 12 do
		local x = cx + dx
		local top_y = 14 - math.floor(dx * dx / 26)
		local south_door = (math.abs(dx) <= 2)
		for y = 1, top_y - 1 do
			W.set(x, y, z1, y == 1 and "stone_brick" or (y == 2 and "slate" or (dx % 4 == 0 and "slate_pillar" or "roof_glass")))
			if not (south_door and y <= 5) then
				W.set(x, y, z0, y == 1 and "stone_brick" or (y == 2 and "slate" or (dx % 4 == 0 and "slate_pillar" or "roof_glass")))
			end
		end
	end
	W.set(cx, 15, cz, "crystal_block_emerald")
	W.set(cx, 16, cz, "crystal_emerald")

	-- Central Phyllotaxis Clearing (Botanist Iris stands cleanly at (-147, 1, -78)!).
	-- Interactive Botanical Conservatory consoles & reading lectern.
	local gh_meta = {
		interact = "glasshouse",
		infotext = "Botanical Conservatory Guide: Phyllotaxis & Honeycomb (click)",
	}
	W.set(-152, 1, -78, "waystone", FACE.e)
	W.meta(-152, 1, -78, gh_meta)
	for z = -74, -72 do
		W.set(-152, 1, z, "cafe_counter", FACE.e)
		W.meta(-152, 1, z, gh_meta)
	end
	W.lectern(-144, 1, -73, "s", "field_guide_habits", "Field Guide to Crystal Habits")

	-- North & South Fibonacci Spiral Flower Beds + Lush Indoor Trees + Glowing Crystal Orchids!
	local golden_angle = 2.3999632297 -- 137.508 degrees in radians
	local fl_cycle = { "flower_pink", "flower_white", "flower_blue", "crystal_pink", "crystal_emerald" }
	for _, bay_z in ipairs({ -96, -60 }) do
		-- Raised circular phyllotaxis planter (radius 7).
		for dx = -7, 7 do
			for dz = -7, 7 do
				local r = math.sqrt(dx * dx + dz * dz)
				if r <= 7.2 then
					if r >= 6.2 then
						W.set(cx + dx, 1, bay_z + dz, "stone_brick")
					else
						W.set(cx + dx, 0, bay_z + dz, "moss_stone")
					end
				end
			end
		end
		-- Fibonacci golden-angle phyllotaxis flower & crystal orchid spiral!
		for n = 1, 24 do
			local r = 1.15 * math.sqrt(n)
			if r <= 5.6 then
				local fx = math.floor(cx + r * math.cos(n * golden_angle) + 0.5)
				local fz = math.floor(bay_z + r * math.sin(n * golden_angle) + 0.5)
				W.set(fx, 1, fz, fl_cycle[(n % #fl_cycle) + 1])
			end
		end
		W.set(cx, 1, bay_z, "marble")
		W.set(cx, 2, bay_z, bay_z < -78 and "crystal_purple" or "crystal_cyan")
	end

	-- Lush indoor conservatory trees & topiaries in the 4 inner corners (strictly inside conservatory).
	W.tree(-157, -104, 4)
	W.pine_tree(-143, -104, 4)
	W.pine_tree(-157, -52, 4)
	W.tree(-143, -52, 4)
	for _, z in ipairs({ -84, -72 }) do
		W.set(-158, 1, z, "bench", FACE.e)
		W.set(-158, 1, z + 1, "bench", FACE.e)
		W.bollard(-142, z)
	end
	for _, lz in ipairs({ -96, -78, -60 }) do
		for y = 11, 13 do W.set(cx, y, lz, "post") end
		W.set(cx, 10, lz, "lantern")
	end

	-- Outdoor herb & pine border gardens (Z = -120..-113 & Z = -44..-38, strictly inside town_sw).
	W.pine_tree(-158, -116, 4)
	W.tree(-142, -116, 4)
	W.tree(-158, -41, 4)
	W.pine_tree(-142, -41, 4)

	-- Entrance banner & phyllotaxis plaque stele (strictly clear corridors!).
	W.sign_wall(-138, 7.0, -78, "e", "banner", "# BOTANICAL GLASSHOUSE\nPhyllotaxis 137.5° · Honeycomb p6m", "glasshouse entrance banner")
	W.stele(-135, -85, "e",
		"# Natural Symmetry\nClick Iris or the conservatory waystone inside",
		"glasshouse courtyard stele")
end

---------------------------------------------------------------------------- 4. town_se
-- Mineralogy Guild Hall & Crystal Mine Headframe + Upper Spiral Shaft (Y = -4..24).

local function build_mine_shaft_segment(W, y_lo, y_hi)
	-- Shared exact spiral descent staircase geometry inside X = 142..152, Z = -82..-72,
	-- carved seamlessly from Y = 0 down to Y = -19 across town_se (Y = -4..0) and
	-- crystal_mine (Y = -19..-5).
	-- Every step is 2 tiles wide with >= 4 blocks headroom and connects (146, 1, -76) to (146, -18, -76)!
	local steps = {
		-- North wall going East (Z = -73..-74): y = -1..-5
		{ 145, -74, -1 }, { 145, -73, -1 },
		{ 146, -74, -2 }, { 146, -73, -2 },
		{ 147, -74, -3 }, { 147, -73, -3 },
		{ 148, -74, -4 }, { 148, -73, -4 },
		{ 149, -74, -5 }, { 149, -73, -5 },
		-- NE corner landing (X = 150..151, Z = -73..-74): y = -6
		{ 150, -74, -6 }, { 150, -73, -6 }, { 151, -74, -6 }, { 151, -73, -6 },
		-- East wall going South (X = 150..151): y = -7..-11
		{ 150, -75, -7 },  { 151, -75, -7 },
		{ 150, -76, -8 },  { 151, -76, -8 },
		{ 150, -77, -9 },  { 151, -77, -9 },
		{ 150, -78, -10 }, { 151, -78, -10 },
		{ 150, -79, -11 }, { 151, -79, -11 },
		-- SE corner landing (X = 150..151, Z = -80..-81): y = -12
		{ 150, -80, -12 }, { 150, -81, -12 }, { 151, -80, -12 }, { 151, -81, -12 },
		-- South wall going West (Z = -80..-81): y = -13..-17
		{ 149, -80, -13 }, { 149, -81, -13 },
		{ 148, -80, -14 }, { 148, -81, -14 },
		{ 147, -80, -15 }, { 147, -81, -15 },
		{ 146, -80, -16 }, { 146, -81, -16 },
		{ 145, -80, -17 }, { 145, -81, -17 },
		-- SW corner landing (X = 143..144, Z = -80..-81): y = -18
		{ 144, -80, -18 }, { 144, -81, -18 }, { 143, -80, -18 }, { 143, -81, -18 },
		-- Final descent step onto Underground Mine Hub floor at y = -19
		{ 144, -79, -19 }, { 143, -79, -19 },
	}

	-- Carve entire shaft interior X = 143..151, Z = -81..-73 to air for y in [y_lo, y_hi],
	-- lined by solid granite / stone_brick timber-braced walls on X = 142, 152 and Z = -82, -72.
	for y = y_lo, y_hi do
		for x = 142, 152 do
			for z = -82, -72 do
				local wall = (x == 142 or x == 152 or z == -82 or z == -72)
				local west_bottom_portal = (x == 142 and z >= -78 and z <= -74 and y >= -18 and y <= -14)
				local west_top_portal = (x == 142 and z >= -78 and z <= -74 and y == 0)
				if wall and not west_bottom_portal and not west_top_portal then
					local beam = (y % 4 == 0) and (x == 142 or x == 152) and (z == -82 or z == -72)
					W.set(x, y, z, beam and "wood_beam" or ((y % 3 == 0) and "stone_brick" or "granite"))
				elseif not wall then
					W.set(x, y, z, "air")
				elseif west_top_portal then
					W.set(x, y, z, "plaza")
				else
					W.set(x, y, z, "air")
				end
			end
		end
	end

	-- Place spiral stair treads (solid stone_brick block at step y, marble tread on top where in range).
	for _, st in ipairs(steps) do
		local sx, sz, sy = st[1], st[2], st[3]
		if sy >= y_lo and sy <= y_hi then
			W.set(sx, sy, sz, "planks")
		end
		if sy - 1 >= y_lo and sy - 1 <= y_hi and sy - 1 >= -19 then
			W.set(sx, sy - 1, sz, "stone_brick")
		end
	end

	-- Warm shaft wall lanterns mounted on the outer lining walls so every flight glows safely.
	for _, lp in ipairs({
		{ 147, -2, -72 }, { 152, -7, -77 }, { 147, -12, -82 }, { 142, -16, -80 },
	}) do
		if lp[2] >= y_lo and lp[2] <= y_hi then
			W.set(lp[1], lp[2], lp[3], "lamp")
		end
	end
end

local function build_town_se(W)
	-- Approach path from campus_east Haüy Courtyard (Z = -53..-51 at X = 129) down Mine Yard Avenue.
	for x = 129, 139 do
		W.set(x, 0, -54, "slate_tile")
		for z = -53, -51 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, -50, "slate_tile")
	end
	for z = -114, -50 do
		W.set(133, 0, z, "slate_tile")
		for x = 134, 138 do W.set(x, 0, z, "plaza") end
		W.set(139, 0, z, "slate_tile")
	end
	-- Paved spur right into the Mine Headframe West entrance (X = 139..142, Z = -78..-74).
	for x = 139, 142 do
		for z = -79, -73 do
			W.set(x, 0, z, (z == -79 or z == -73) and "slate_tile" or "plaza")
		end
	end

	-- Upper Spiral Shaft (Y = -4..0), meeting crystal_mine's Y = -19..-5 seamlessly!
	build_mine_shaft_segment(W, -4, 0)

	-- Surface Arrival & Mine Cage Elevator Deck at Y = 0 (X = 143..149, Z = -78..-75 + NW stair head X = 143..144, Z = -74..-73).
	-- Arrival pad (146, 1, -76) (/goto mine & elevator return) is strictly air/air over solid mosaic_4!
	for x = 143, 149 do
		for z = -78, -75 do
			W.set(x, 0, z, (x == 146 and z == -76) and "mosaic_4" or "plaza")
		end
	end
	for x = 143, 144 do
		W.set(x, 0, -74, "plaza")
		W.set(x, 0, -73, "plaza")
	end
	-- Safety railings guarding the open spiral shaft edges (leaving stair entry X = 143..144, Z = -74 open!).
	for x = 145, 149 do W.set(x, 1, -75, "post") end
	for x = 143, 149 do W.set(x, 1, -78, "post") end
	for z = -77, -76 do W.set(149, 1, z, "post") end

	-- Instant Click-to-Ride Mine Cage Elevator Waystone at (148, 1, -76) (adjacent to (146, 1, -76)!).
	W.set(148, 1, -76, "waystone", FACE.w)
	W.meta(148, 1, -76, {
		interact = "mine_elevator",
		target = "mine_hub",
		infotext = "Mine Cage Elevator Waystone (click to ride to Underground Mine Hub)",
	})

	-- Towering Timber-and-Slate Mine Headframe (X = 141..153, Z = -83..-71, Y = 1..22).
	for _, cx in ipairs({ 141, 153 }) do
		for _, cz in ipairs({ -83, -71 }) do
			W.set(cx, 0, cz, "slate")
			for y = 1, 18 do W.set(cx, y, cz, (y <= 2 or y % 6 == 0) and "slate" or "wood_beam") end
		end
	end
	-- Cross-beams & headframe braces at y = 6, 12, 18 + spanning y = 18 pulley-house support girders.
	for _, by in ipairs({ 6, 12, 18 }) do
		for x = 141, 153 do
			W.set(x, by, -83, "wood_beam")
			W.set(x, by, -71, "wood_beam")
		end
		for z = -83, -71 do
			W.set(141, by, z, "wood_beam")
			W.set(153, by, z, "wood_beam")
		end
	end
	for _, gz in ipairs({ -81, -77, -73 }) do
		for x = 141, 153 do W.set(x, 18, gz, "wood_beam") end
	end
	for _, gx in ipairs({ 143, 147, 151 }) do
		for z = -83, -71 do W.set(gx, 18, z, "wood_beam") end
	end
	-- Winding-wheel Pulley House (y = 19..22) + glowing amber beacon.
	for x = 143, 151 do
		for z = -81, -73 do
			local edge = (x == 143 or x == 151 or z == -81 or z == -73)
			W.set(x, 19, z, edge and "slate" or "planks")
			if edge then W.set(x, 20, z, "stone_brick") end
			W.set(x, 21, z, "copper_roof")
		end
	end
	W.set(147, 20, -77, "lamp")
	W.set(147, 22, -77, "crystal_block_amber")
	W.set(147, 23, -77, "crystal_amber")
	-- Solid West Headframe Banner Fascia at X = 141, Z = -80..-74, y = 6..8.
	for z = -80, -74 do
		for y = 6, 8 do W.set(141, y, z, y == 6 and "slate" or "wood_beam") end
	end
	W.sign_wall(141, 7.0, -77, "w", "banner", "# CRYSTAL MINE HEADFRAME\nSpiral stairs or click Elevator Waystone", "mine headframe banner")
	W.bollard(140, -79)
	W.bollard(140, -73)

	-- Mineralogy Guild Hall & Assay Office (X = 136..160, Z = -114..-92).
	local gx0, gx1, gz0, gz1 = 136, 160, -114, -92
	local gmx, gmz = 148, -103
	for x = gx0, gx1 do
		for z = gz0, gz1 do
			local rim = (x == gx0 or x == gx1 or z == gz0 or z == gz1)
			W.set(x, 0, z, rim and "slate_tile" or "plaza")
		end
	end
	for x = gx0, gx1 do
		for z = gz0, gz1 do
			if x == gx0 or x == gx1 or z == gz0 or z == gz1 then
				local corner = (x == gx0 or x == gx1) and (z == gz0 or z == gz1)
				local north_door = (z == gz1 and math.abs(x - gmx) <= 2)
				local banner_wall = (z == gz1 and math.abs(x - gmx) <= 4)
				for y = 1, 7 do
					if north_door and y <= 4 then
						-- Wide open Guild Hall North Entrance facing Headframe.
					elseif banner_wall and y >= 5 and y <= 7 then
						W.set(x, y, z, y == 5 and "slate" or "stone_brick")
					elseif corner then
						W.set(x, y, z, "slate_pillar")
					elseif y == 1 or y == 7 then
						W.set(x, y, z, "slate")
					elseif not north_door and y >= 2 and y <= 4 and ((x - gx0) % 6 == 3 or (z - gz0) % 6 == 3) then
						W.set(x, y, z, "roof_glass")
					else
						W.set(x, y, z, "limestone_raw")
					end
				end
			end
		end
	end
	-- Stepped copper hip roof (y = 8..10).
	for step = 0, 2 do
		for x = gx0 + step * 2, gx1 - step * 2 do
			for z = gz0 + step * 2, gz1 - step * 2 do
				W.set(x, 8 + step, z, "copper_roof")
			end
		end
	end
	-- Furnished Assay Office interior (clickable geode_lab counter, vitrines, lectern, chalkboard, bookshelves).
	local assay_meta = {
		interact = "geode_lab",
		infotext = "Mineralogy Guild Assay Desk: Mineral Identifier (click)",
	}
	for x = gmx - 3, gmx + 3 do
		W.set(x, 1, gmz - 4, "cafe_counter", FACE.n)
		W.meta(x, 1, gmz - 4, assay_meta)
	end
	for x = gmx - 3, gmx + 3 do
		for z = gmz - 2, gmz + 2 do W.set(x, 1, z, "rug_amber") end
	end
	W.set(gmx, 1, gmz, "table")
	W.set(gmx - 1, 1, gmz, "chair_node", FACE.e)
	W.set(gmx + 1, 1, gmz, "chair_node", FACE.w)
	W.vitrine(gx0 + 3, gmz - 3, "amber",   "pyrite",   "Pyrite")
	W.vitrine(gx0 + 3, gmz + 3, "cyan",    "fluorite", "Fluorite")
	W.vitrine(gx1 - 3, gmz - 3, "purple",  "quartz",   "Amethyst Quartz")
	W.vitrine(gx1 - 3, gmz + 3, "emerald", "emerald",  "Emerald Beryl")
	W.lectern(gmx - 5, 1, gz1 - 4, "e", "hauy_dropped_calcite", "Haüy's Dropped Calcite")
	for z = gmz - 2, gmz + 2 do
		W.shelf(gx0 + 1, 1, 3, z, "field_guide_habits", "Guild Mineralogy Archive")
	end
	local guild_bragg = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click)" }
	for z = gmz - 2, gmz + 2 do
		W.set(gx1 - 1, 1, z, "slate")
		W.set(gx1 - 1, 2, z, "chalkboard")
		W.set(gx1 - 1, 3, z, "chalkboard")
		W.meta(gx1 - 1, 2, z, guild_bragg)
		W.meta(gx1 - 1, 3, z, guild_bragg)
	end
	for _, dx in ipairs({ -8, 0, 8 }) do
		for _, dz in ipairs({ -7, 0, 7 }) do
			W.set(gmx + dx, 7, gmz + dz, (dx == 0 and dz == 0) and "lamp" or "lantern")
		end
	end
	W.sign_wall(gmx, 6.0, gz1, "n", "banner", "# MINERALOGY GUILD HALL\nAssay Office · Click counter to test ores", "mineralogy guild banner")

	-- Surface Ore Cart Spur & Ore Sample Yard (X = 143..160, Z = -71..-42).
	W.fill(146, 148, 0, 0, -71, -47, "gravel_mineral")
	for z = -70, -48 do W.set(147, 1, z, "mine_rail", FACE.n) end
	for x = 146, 148 do W.set(x, 1, -47, "wood_beam") end
	local ore_piles = {
		{ 151, -60, "crystal_ore_cyan",    "Fluorite Ore Sample (click for Mineral ID)" },
		{ 155, -60, "crystal_ore_purple",  "Amethyst Ore Sample (click for Mineral ID)" },
		{ 151, -52, "crystal_ore_amber",   "Pyrite Ore Sample (click for Mineral ID)" },
		{ 155, -52, "crystal_ore_emerald", "Emerald Ore Sample (click for Mineral ID)" },
	}
	for _, op in ipairs(ore_piles) do
		W.set(op[1], 1, op[2], op[3])
		W.set(op[1] + 1, 1, op[2], "granite")
		W.set(op[1], 2, op[2], op[3])
		W.meta(op[1], 1, op[2], { interact = "geode_lab", infotext = op[4] })
		W.meta(op[1], 2, op[2], { interact = "geode_lab", infotext = op[4] })
	end
	W.pine_tree(161, -43, 4)
	W.tree(142, -43, 4)
	W.pine_tree(161, -118, 4)
	W.tree(134, -118, 4)
	W.stele(136, -86, "w",
		"# Crystal Mine & Guild\nDescend the headframe to 4 giant geode caverns",
		"town se mine stele")
end

---------------------------------------------------------------------------- 5. town_nw
-- Artisans' Lapidary Workshop Quarter & West Crystal Lookout Tower (X = -166..-129, Z = 40..127).

local function build_town_nw(W)
	-- Approach path from campus_west (Z = 65..68 at X = -129) into Artisans' Courtyard (X = -156..-132, Z = 64..92).
	for x = -156, -129 do
		for z = 65, 68 do
			W.set(x, 0, z, (z == 65 or z == 68) and "slate_tile" or "plaza")
		end
	end
	for x = -156, -132 do
		for z = 64, 92 do
			local rim = (x == -156 or x == -132 or z == 64 or z == 92)
			local center = (math.abs(x + 146) <= 3 and math.abs(z - 76) <= 3)
			W.set(x, 0, z, rim and "slate_tile" or (center and "mosaic_6" or "plaza"))
		end
	end
	-- Keep /goto artisans (-135, 1, 76) and Lapidary Master Kaito (-146, 1, 76) 100% air/air!
	for _, cp in ipairs({ { -154, 66 }, { -134, 66 }, { -154, 90 }, { -134, 90 } }) do
		W.bollard(cp[1], cp[2])
	end
	for _, z in ipairs({ 72, 73, 79, 80 }) do
		W.set(-154, 1, z, "bench", FACE.e)
	end

	-- 22-block Climbable West Crystal Lookout Tower (X = -162..-148, Z = 96..110, centered at (-155, 103)).
	local tx0, tx1, tz0, tz1 = -162, -148, 96, 110
	local tcx, tcz = -155, 103
	for x = tx0, tx1 do
		for z = tz0, tz1 do
			W.set(x, 0, z, (x == tx0 or x == tx1 or z == tz0 or z == tz1) and "slate_tile" or "plaza")
		end
	end
	-- Tower stone walls (y = 1..15) with open south entrance (X = -156..-154, Z = 96, y = 1..4).
	for y = 1, 15 do
		for x = tx0, tx1 do
			for z = tz0, tz1 do
				if x == tx0 or x == tx1 or z == tz0 or z == tz1 then
					local corner = (x == tx0 or x == tx1) and (z == tz0 or z == tz1)
					local door = (z == tz0 and math.abs(x - tcx) <= 1 and y <= 4)
					if not door then
						local mat = "stone_brick"
						if corner then mat = "slate_pillar"
						elseif y == 1 or y == 8 or y == 15 then mat = "slate"
						elseif (x == tcx or z == tcz) and (y % 4 == 2 or y % 4 == 3) then mat = "roof_glass"
						elseif (x + z) % 3 == 0 then mat = "limestone_raw"
						end
						W.set(x, y, z, mat)
					end
				end
			end
		end
	end
	-- Interior climbable spiral staircase around central lantern pillar (tcx, tcz) from y = 1 to y = 16!
	for y = 1, 15 do W.set(tcx, y, tcz, (y % 4 == 0) and "lamp" or "slate_pillar") end
	-- Viewing parapet deck at y = 16 (X = tx0..tx1, Z = tz0..tz1) with L-shaped stairwell hatch
	-- strictly over the upper stairs (keeping NW canopy pillar (-157, 17..19, 105) solidly supported!).
	for x = tx0, tx1 do
		for z = tz0, tz1 do
			local hatch = (x >= -161 and x <= -160 and z >= 105 and z <= 109)
				or (x >= -159 and x <= -157 and z >= 107 and z <= 109)
			if not hatch then W.set(x, 16, z, "plaza") end
		end
	end
	-- 16-step perimeter interior staircase spiraling from y = 1 up to y = 16 (2-wide bottom entry at (-157, 98)).
	local tower_stairs = {
		{ -157, 98, 1 }, { -158, 98, 2 }, { -159, 98, 3 }, { -160, 98, 4 },
		{ -160, 99, 5 }, { -160, 100, 6 }, { -160, 101, 7 }, { -160, 102, 8 },
		{ -160, 103, 9 }, { -160, 104, 10 }, { -160, 105, 11 }, { -160, 106, 12 },
		{ -160, 107, 13 }, { -160, 108, 14 }, { -159, 108, 14 },
		{ -158, 108, 15 }, { -157, 108, 15 }, { -156, 108, 16 },
	}
	for _, s in ipairs(tower_stairs) do
		W.set(s[1], s[3], s[2], "planks")
		if s[3] > 1 then W.set(s[1], s[3] - 1, s[2], "stone_brick") end
	end
	-- Ensure stairwell exit landing at (-156, 16, 108) -> (-155, 16, 108) is clear onto the viewing deck.
	W.set(-156, 17, 108, "air")
	W.set(-156, 18, 108, "air")
	-- Open-air Lookout Parapet Battlements (y = 17) + Crystal Beacon Spire (y = 17..22).
	for x = tx0, tx1 do
		for z = tz0, tz1 do
			if x == tx0 or x == tx1 or z == tz0 or z == tz1 then
				local corner = (x == tx0 or x == tx1) and (z == tz0 or z == tz1)
				if corner then
					W.set(x, 17, z, "marble")
					W.set(x, 18, z, "lantern")
				elseif (x + z) % 2 == 0 then
					W.set(x, 17, z, "marble")
				end
			end
		end
	end
	for _, c in ipairs({ { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } }) do
		for y = 17, 19 do W.set(tcx + c[1], y, tcz + c[2], "pillar") end
	end
	for dx = -2, 2 do
		for dz = -2, 2 do
			W.set(tcx + dx, 20, tcz + dz, "copper_roof")
		end
	end
	for dx = -1, 1 do
		for dz = -1, 1 do
			if math.abs(dx) + math.abs(dz) <= 1 and not (dx == 0 and dz == 0) then
				W.set(tcx + dx, 21, tcz + dz, "copper_roof")
			end
		end
	end
	W.set(tcx, 21, tcz, "crystal_block_cyan")
	W.set(tcx, 22, tcz, "crystal_cyan")

	-- Artisans' Lapidary Studio (X = -162..-140, Z = 44..60), open north portal facing courtyard!
	local sx0, sx1, sz0, sz1 = -162, -140, 44, 60
	local smx, smz = -151, 52
	for x = sx0, sx1 do
		for z = sz0, sz1 do
			local rim = (x == sx0 or x == sx1 or z == sz0 or z == sz1)
			W.set(x, 0, z, rim and "slate_tile" or "planks")
		end
	end
	for x = sx0, sx1 do
		for z = sz0, sz1 do
			if x == sx0 or x == sx1 or z == sz0 or z == sz1 then
				local corner = (x == sx0 or x == sx1) and (z == sz0 or z == sz1)
				local north_door = (z == sz1 and math.abs(x - smx) <= 2)
				local banner_wall = (z == sz1 and math.abs(x - smx) <= 4)
				for y = 1, 7 do
					if north_door and y <= 4 then
						-- Open Lapidary Studio portal.
					elseif banner_wall and y >= 5 and y <= 7 then
						W.set(x, y, z, y == 5 and "slate" or "stone_brick")
					elseif corner then
						W.set(x, y, z, "wood_beam")
					elseif y == 1 or y == 7 then
						W.set(x, y, z, "slate")
					elseif not north_door and y >= 2 and y <= 4 and ((x - sx0) % 5 == 2 or (z - sz0) % 5 == 2) then
						W.set(x, y, z, "roof_glass")
					else
						W.set(x, y, z, "brick_warm")
					end
				end
			end
		end
	end
	for step = 0, 2 do
		for x = sx0 + step * 2, sx1 - step * 2 do
			for z = sz0 + step * 2, sz1 - step * 2 do
				W.set(x, 8 + step, z, "copper_roof")
			end
		end
	end
	-- Studio interior: lapidary bench (geode_lab), vitrines, worktable, bookshelves, lectern, chalkboard.
	local lap_meta = { interact = "geode_lab", infotext = "Lapidary Grinding Bench: Mineral Identifier (click)" }
	for x = smx - 3, smx + 3 do
		W.set(x, 1, sz0 + 3, "cafe_counter", FACE.n)
		W.meta(x, 1, sz0 + 3, lap_meta)
	end
	for x = smx - 2, smx + 2 do
		for z = smz - 1, smz + 1 do W.set(x, 1, z, "rug_teal") end
	end
	W.set(smx, 1, smz, "table")
	W.set(smx - 1, 1, smz, "chair_node", FACE.e)
	W.set(smx + 1, 1, smz, "chair_node", FACE.w)
	W.vitrine(sx0 + 3, smz - 2, "purple",  "quartz",   "Amethyst Quartz")
	W.vitrine(sx0 + 3, smz + 2, "emerald", "emerald",  "Emerald Beryl")
	W.vitrine(sx1 - 3, smz - 2, "cyan",    "fluorite", "Fluorite")
	W.vitrine(sx1 - 3, smz + 2, "amber",   "calcite",  "Calcite")
	W.lectern(smx + 5, 1, sz1 - 3, "w", "chirality_hands", "Left Hand, Right Hand, Mirror Twin")
	for z = smz - 2, smz + 2 do W.shelf(sx0 + 1, 1, 3, z, "field_guide_habits", "Lapidary Craft Library") end
	local nw_bragg = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click)" }
	for z = smz - 2, smz + 2 do
		W.set(sx1 - 1, 1, z, "slate")
		W.set(sx1 - 1, 2, z, "chalkboard")
		W.set(sx1 - 1, 3, z, "chalkboard")
		W.meta(sx1 - 1, 2, z, nw_bragg)
		W.meta(sx1 - 1, 3, z, nw_bragg)
	end
	for _, dx in ipairs({ -6, 0, 6 }) do
		for _, dz in ipairs({ -5, 0, 5 }) do
			W.set(smx + dx, 7, smz + dz, (dx == 0 and dz == 0) and "lamp" or "lantern")
		end
	end
	W.sign_wall(smx, 6.0, sz1, "n", "banner", "# ARTISANS' LAPIDARY STUDIO\nFaceted crystal habits · Meet Master Kaito", "artisans studio banner")

	-- Garden pine/oak trees, flowers & lookout stele (strictly inside town_nw).
	W.pine_tree(-136, 102, 4)
	W.tree(-136, 118, 4)
	W.pine_tree(-158, 120, 4)
	W.tree(-134, 48, 4)
	W.stele(-143, 89, "s",
		"# West Crystal Lookout\n22m climbable tower · Scenic Highlands view",
		"west lookout tower stele")
end

---------------------------------------------------------------------------- 6. town_ne
-- Crystal Bell Tower & Geode Sculpture Park (X = 129..166, Z = 40..127).

local function build_split_geode_sculpture(W, cx, cz, ore, blk, tip, specimen, label)
	-- Sculpted outdoor split-geode monument on marble plinth (clickable specimen card).
	for dx = -2, 2 do
		for dz = -2, 2 do
			W.set(cx + dx, 1, cz + dz, (math.abs(dx) == 2 or math.abs(dz) == 2) and "slate" or "marble")
		end
	end
	local smeta = {
		interact = "specimen",
		specimen = specimen,
		infotext = "Geode Sculpture: " .. label .. " (click for mineral card)",
	}
	-- Curved dark basalt outer shell on east half, glowing crystal cavity facing west.
	for dy = 2, 5 do
		for dz = -2, 2 do
			if not (dy == 5 and math.abs(dz) == 2) then
				W.set(cx + 1, dy, cz + dz, "basalt")
				W.set(cx, dy, cz + dz, (math.abs(dz) == 2 or dy == 5) and "basalt" or ore)
				if not (math.abs(dz) == 2 or dy == 5) then W.meta(cx, dy, cz + dz, smeta) end
			end
		end
	end
	W.set(cx - 1, 2, cz, blk)
	W.set(cx - 1, 3, cz, tip)
	W.set(cx, 3, cz, blk)
	W.set(cx, 4, cz, tip)
	W.meta(cx - 1, 2, cz, smeta)
	W.meta(cx - 1, 3, cz, smeta)
	W.meta(cx, 3, cz, smeta)
	W.meta(cx, 4, cz, smeta)
end

local function build_town_ne(W)
	-- Approach path from campus_east Sundial Terrace (Z = 75..77 at X = 129) onto Bell Tower Plaza!
	-- /goto belltower stands at (135, 1, 76); Bellkeeper Sol stands at (147, 1, 76)!
	for x = 129, 149 do
		W.set(x, 0, 74, "slate_tile")
		for z = 75, 77 do W.set(x, 0, z, "plaza") end
		W.set(x, 0, 78, "slate_tile")
	end
	for x = 133, 162 do
		for z = 66, 86 do
			local rim = (x == 133 or x == 162 or z == 66 or z == 86)
			local center = (math.abs(x - 144) <= 2 and math.abs(z - 76) <= 2)
			W.set(x, 0, z, rim and "slate_tile" or (center and "mosaic_4" or "plaza"))
		end
	end

	-- 26-Block Soaring Crystal Bell Tower (X = 150..162, Z = 70..82, centered at (156, 76)).
	local cx, cz = 156, 76
	-- Base Vestibule (y = 1..5, X = 150..162, Z = 70..82) with open West Archway facing Bellkeeper Sol.
	for x = 150, 162 do
		for z = 70, 82 do
			local rim = (x == 150 or x == 162 or z == 70 or z == 82)
			W.set(x, 0, z, rim and "slate_tile" or "mosaic_4")
			if rim then
				local corner = (x == 150 or x == 162) and (z == 70 or z == 82)
				local west_arch = (x == 150 and math.abs(z - cz) <= 2)
				for y = 1, 5 do
					if west_arch and y <= 4 then
						-- Open Bell Tower West Archway.
					elseif corner then
						W.set(x, y, z, "slate_pillar")
					elseif y == 1 or y == 5 then
						W.set(x, y, z, "slate")
					else
						W.set(x, y, z, "limestone_raw")
					end
				end
			end
		end
	end
	-- Seal y = 5 masonry collar bridging vestibule walls (150..162, 70..82) to campanile shaft (152..160, 72..80),
	-- with 4 flush ceiling collar lamps illuminating the vestibule lectern from above.
	for x = 150, 162 do
		for z = 70, 82 do
			local in_collar = (x >= 151 and x <= 161 and z >= 71 and z <= 81)
				and (x <= 152 or x >= 160 or z <= 72 or z >= 80)
			if in_collar then
				local collar_lamp = ((x == 152 or x == 160) and z == cz) or ((z == 72 or z == 80) and x == cx)
				W.set(x, 5, z, collar_lamp and "lamp" or "slate")
			end
		end
	end
	-- Solid West Fascia above archway (y = 5..7, Z = 72..80) for Bell Tower Banner.
	for z = 72, 80 do
		for y = 5, 7 do W.set(150, y, z, y == 5 and "slate" or "stone_brick") end
	end
	W.lectern(cx, 1, cz, "w", "space_groups_230", "Why 230 Space Groups?")
	W.sign_wall(150, 6.0, cz, "w", "banner", "# CRYSTAL BELL TOWER\n26m campanile · Meet Bellkeeper Sol", "bell tower entrance banner")

	-- Slender Campanile Shaft (y = 6..17, X = 152..160, Z = 72..80) with corner-mounted interior lamps.
	for y = 6, 17 do
		for x = 152, 160 do
			for z = 72, 80 do
				if x == 152 or x == 160 or z == 72 or z == 80 then
					local corner = (x == 152 or x == 160) and (z == 72 or z == 80)
					local slit = (x == cx or z == cz) and (y >= 8 and y <= 15)
					local mat = "limestone_raw"
					if corner then mat = "slate_pillar"
					elseif y == 6 or y == 12 or y == 17 then mat = "slate"
					elseif slit then mat = "roof_glass"
					elseif (x + z) % 2 == 0 then mat = "stone_brick"
					end
					W.set(x, y, z, mat)
				end
			end
		end
		if y == 10 then
			W.set(153, y, 73, "lamp")
			W.set(159, y, 79, "lamp")
		elseif y == 14 then
			W.set(153, y, 79, "lamp")
			W.set(159, y, 73, "lamp")
		end
	end

	-- Open Crystal Belfry (y = 18..21) housing suspended Glowing Crystal Carillon Bell!
	for x = 152, 160 do
		for z = 72, 80 do
			W.set(x, 18, z, "marble")
			W.set(x, 22, z, "copper_roof")
		end
	end
	for _, c in ipairs({ { 152, 72 }, { 160, 72 }, { 152, 80 }, { 160, 80 }, { 156, 72 }, { 156, 80 }, { 152, 76 }, { 160, 76 } }) do
		for y = 19, 21 do W.set(c[1], y, c[2], "pillar") end
	end
	-- Suspended crystal carillon bell at center (156, 19..21, 76).
	for dx = -1, 1 do
		for dz = -1, 1 do
			if math.abs(dx) + math.abs(dz) <= 1 then
				W.set(cx + dx, 19, cz + dz, "crystal_block_amber")
			end
		end
	end
	W.set(cx, 20, cz, "crystal_block_cyan")
	W.set(cx, 21, cz, "slate")

	-- Verdigris Copper Spire (y = 22..26) + emerald crystal peak!
	for dx = -3, 3 do
		for dz = -3, 3 do
			if math.abs(dx) + math.abs(dz) <= 4 then W.set(cx + dx, 23, cz + dz, "copper_roof") end
		end
	end
	for dx = -1, 1 do
		for dz = -1, 1 do
			if math.abs(dx) + math.abs(dz) <= 1 then W.set(cx + dx, 24, cz + dz, "copper_roof") end
		end
	end
	W.set(cx, 25, cz, "crystal_block_emerald")
	W.set(cx, 26, cz, "crystal_emerald")

	-- Geode Sculpture Park (South lawn Z = 44..64 & North lawn Z = 90..122).
	for z = 46, 118 do
		if z < 66 or z > 86 then
			W.set(145, 0, z, "slate_tile")
			for x = 146, 148 do W.set(x, 0, z, "plaza") end
			W.set(149, 0, z, "slate_tile")
		end
	end
	build_split_geode_sculpture(W, 139, 54, "crystal_ore_purple",  "crystal_block_purple",  "crystal_purple",  "quartz",   "Amethyst Geode")
	build_split_geode_sculpture(W, 156, 54, "crystal_ore_cyan",    "crystal_block_cyan",    "crystal_cyan",    "fluorite", "Fluorite Geode")
	build_split_geode_sculpture(W, 139, 114, "crystal_ore_amber",  "crystal_block_amber",   "crystal_amber",   "pyrite",   "Pyrite Geode")
	build_split_geode_sculpture(W, 156, 114, "crystal_ore_emerald","crystal_block_emerald", "crystal_emerald", "emerald",  "Emerald Geode")

	-- North Seating Pergola (X = 140..154, Z = 93..105).
	for x = 140, 154 do
		for z = 93, 105 do
			local rim = (x == 140 or x == 154 or z == 93 or z == 105)
			W.set(x, 0, z, rim and "slate_tile" or "mosaic_3")
		end
	end
	for _, px in ipairs({ 140, 147, 154 }) do
		for _, pz in ipairs({ 93, 105 }) do
			W.set(px, 1, pz, "slate")
			for y = 2, 4 do W.set(px, y, pz, "pillar") end
		end
	end
	for x = 140, 154 do
		for z = 93, 105 do
			local beam = (x == 140 or x == 147 or x == 154 or z == 93 or z == 105 or (z - 93) % 4 == 0)
			W.set(x, 5, z, beam and "wood_beam" or "roof_glass")
		end
	end
	W.set(144, 4, 99, "lantern")
	W.set(150, 4, 99, "lantern")
	for z = 97, 101 do
		W.set(142, 1, z, "bench", FACE.e)
		W.set(152, 1, z, "bench", FACE.w)
	end

	-- Park trees, lanterns & Geode Sculpture Park stele (strictly inside town_ne).
	W.pine_tree(134, 44, 4)
	W.tree(161, 44, 4)
	W.tree(134, 122, 4)
	W.pine_tree(161, 122, 4)
	W.bollard(135, 68)
	W.bollard(135, 84)
	W.stele(141, 63, "n",
		"# Geode Sculpture Park\nFour split crystal geodes · Click any to inspect",
		"geode sculpture park stele")
end

---------------------------------------------------------------------------- 7. crystal_mine
-- Underground Crystal Mine & 4 Giant Walk-In Crystal Geode Caverns
-- Box: X = -64..157, Y = -26..-5, Z = -120..9 (solid granite surround; floor at Y = -19,
-- feet at Y = -18, 5-wide 5-tall timber-shored rail tunnels, vaulted 28x14x28 crystal geodes).

local function carve_mine_tunnel_x(W, x0, x1, cz, ore_name)
	-- 5-wide (cz-2..cz+2), 5-tall (y = -18..-14) timber-shored mine tunnel along X.
	local ore_meta = { interact = "geode_lab", infotext = "Glowing Crystal Ore Vein (click for Mineral ID)" }
	for x = x0, x1 do
		local timber = (x % 6 == 0)
		for dz = -3, 3 do
			local z = cz + dz
			local side = (math.abs(dz) == 3)
			W.set(x, -19, z, side and "basalt" or ((math.abs(dz) == 2) and "slate_tile" or "gravel_mineral"))
			W.set(x, -13, z, timber and "wood_beam" or "granite")
			for y = -18, -14 do
				if side then
					local is_ore = (not timber) and ((x + y * 3 + dz) % 7 == 0)
					W.set(x, y, z, is_ore and ore_name or (timber and "wood_beam" or "granite"))
					if is_ore then W.meta(x, y, z, ore_meta) end
				else
					W.set(x, y, z, "air")
				end
			end
		end
		if timber then
			-- Timber arch legs flush against inner wall corners (dz = ±2) + overhead beam at y = -14.
			for y = -18, -14 do
				W.set(x, y, cz - 2, "wood_beam")
				W.set(x, y, cz + 2, "wood_beam")
			end
			for dz = -2, 2 do W.set(x, -14, cz + dz, "wood_beam") end
			W.set(x, -15, cz, "lantern")
		end
		-- Continuous flat walkable mine_rail along center line (cz), leaving 2 full air lanes on both sides!
		W.set(x, -18, cz, "mine_rail", FACE.e)
	end
end

local function carve_mine_tunnel_z(W, z0, z1, cx, ore_name)
	-- 5-wide (cx-2..cx+2), 5-tall (y = -18..-14) timber-shored mine tunnel along Z.
	local ore_meta = { interact = "geode_lab", infotext = "Glowing Crystal Ore Vein (click for Mineral ID)" }
	for z = z0, z1 do
		local timber = (z % 6 == 0)
		for dx = -3, 3 do
			local x = cx + dx
			local side = (math.abs(dx) == 3)
			W.set(x, -19, z, side and "basalt" or ((math.abs(dx) == 2) and "slate_tile" or "gravel_mineral"))
			W.set(x, -13, z, timber and "wood_beam" or "granite")
			for y = -18, -14 do
				if side then
					local is_ore = (not timber) and ((z + y * 3 + dx) % 7 == 0)
					W.set(x, y, z, is_ore and ore_name or (timber and "wood_beam" or "granite"))
					if is_ore then W.meta(x, y, z, ore_meta) end
				else
					W.set(x, y, z, "air")
				end
			end
		end
		if timber then
			for y = -18, -14 do
				W.set(cx - 2, y, z, "wood_beam")
				W.set(cx + 2, y, z, "wood_beam")
			end
			for dx = -2, 2 do W.set(cx + dx, -14, z, "wood_beam") end
			W.set(cx, -15, z, "lantern")
		end
		W.set(cx, -18, z, "mine_rail", FACE.n)
	end
end

local function build_geode_cavern(W, spec, cfg)
	local cx, cy, cz = spec.cx, spec.cy, spec.cz
	local rx, ry, rz = spec.rx, spec.ry, spec.rz
	local ore_meta = { interact = "geode_lab", infotext = spec.name .. " Crystal Ore Vein (click for Mineral ID)" }

	-- 1. Hollow out giant vaulted ellipsoid cavern (floor y = cy = -19, vaulted ceiling up to y = -7,
	-- keeping y = -6..-5 solid roof rock!).
	for dx = -rx - 1, rx + 1 do
		for dz = -rz - 1, rz + 1 do
			local r_horiz = (dx * dx) / (rx * rx) + (dz * dz) / (rz * rz)
			if r_horiz <= 1.15 then
				local x, z = cx + dx, cz + dz
				local shell_h = (r_horiz > 0.92)
				-- Floor & mineral pool depression (y = -20..-19).
				local in_pool = (r_horiz <= 0.48) and (math.abs(dx) > 2) and (math.abs(dz) > 2)
				if in_pool then
					W.set(x, cy - 1, z, ((dx + dz) % 4 == 0) and cfg.blk or "slate_tile")
					W.set(x, cy, z, "water_tile")
				else
					W.set(x, cy - 1, z, "granite")
					W.set(x, cy, z, shell_h and cfg.shell or ((math.abs(dx) <= 2 or math.abs(dz) <= 2) and "plaza" or cfg.floor))
				end
				for dy = 1, ry do
					local y = cy + dy
					if y <= -6 then
						local e3 = r_horiz + (dy * dy) / (ry * ry)
						if e3 < 0.88 then
							W.set(x, y, z, "air")
						elseif e3 <= 1.14 then
							local is_ore = ((x * 5 + y * 7 + z * 3) % 5 == 0)
							local is_blk = (not is_ore) and ((x * 3 + y * 5 + z * 7) % 6 == 0)
							W.set(x, y, z, is_ore and cfg.ore or (is_blk and cfg.blk or cfg.shell))
							if is_ore then W.meta(x, y, z, ore_meta) end
						end
					end
				end
			end
		end
	end

	-- 2. Open clean 5-wide, 5-tall entry archway connecting directly to the approach tunnel!
	if spec.entry == "s" then
		for x = cx - 2, cx + 2 do
			for z = cz - rz - 4, cz - rz + 4 do
				W.set(x, cy, z, (math.abs(x - cx) == 2) and "slate_tile" or "plaza")
				for y = cy + 1, cy + 5 do W.set(x, y, z, "air") end
			end
		end
	elseif spec.entry == "n" then
		for x = cx - 2, cx + 2 do
			for z = cz + rz - 4, cz + rz + 4 do
				W.set(x, cy, z, (math.abs(x - cx) == 2) and "slate_tile" or "plaza")
				for y = cy + 1, cy + 5 do W.set(x, y, z, "air") end
			end
		end
	elseif spec.entry == "e" then
		for z = cz - 2, cz + 2 do
			for x = cx + rx - 4, cx + rx + 4 do
				W.set(x, cy, z, (math.abs(z - cz) == 2) and "slate_tile" or "plaza")
				for y = cy + 1, cy + 5 do W.set(x, y, z, "air") end
			end
		end
	end

	-- 3. Stone Viewing Bridges across the mineral pool + Central Crystal Formation Altar!
	for dx = -rx + 2, rx - 2 do
		for dz = -2, 2 do
			W.set(cx + dx, cy, cz + dz, (math.abs(dz) == 2) and "slate_tile" or "plaza")
		end
	end
	for dz = -rz + 2, rz - 2 do
		for dx = -2, 2 do
			W.set(cx + dx, cy, cz + dz, (math.abs(dx) == 2) and "slate_tile" or "plaza")
		end
	end
	-- Central Crystal Spire Altar at (cx, cy, cz) (keeps spec.goal 4 blocks toward entry 100% air/air!).
	local spec_meta = {
		interact = "geode_lab",
		specimen = spec.specimen,
		infotext = spec.name .. " Master Cluster (click for Mineral ID)",
	}
	for dx = -1, 1 do
		for dz = -1, 1 do
			W.set(cx + dx, cy, cz + dz, "marble")
			W.set(cx + dx, cy + 1, cz + dz, (dx == 0 and dz == 0) and "marble" or cfg.blk)
			W.meta(cx + dx, cy + 1, cz + dz, spec_meta)
		end
	end
	for y = cy + 2, cy + 6 do
		W.set(cx, y, cz, (y == cy + 6) and cfg.tip or cfg.blk)
		W.meta(cx, y, cz, spec_meta)
	end
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		W.set(cx + d[1], cy + 2, cz + d[2], cfg.blk2 or cfg.blk)
		W.set(cx + d[1], cy + 3, cz + d[2], cfg.tip2 or cfg.tip)
	end

	-- Determine stele anchor first so perimeter crystal clusters never crowd its viewing corridor.
	local stx, stz, stdir
	if spec.entry == "s" then
		stx, stz, stdir = cx - 4, cz - 6, "s"
	elseif spec.entry == "n" then
		stx, stz, stdir = cx - 4, cz + 6, "n"
	else
		stx, stz, stdir = cx + 6, cz - 4, "e"
	end

	-- 4. Towering Perimeter Crystal Clusters rising around the cavern floor (dramatic spires, clear of stele).
	for k = 0, 7 do
		local ang = k * math.pi / 4 + math.pi / 8
		local px = math.floor(cx + (rx - 4.5) * math.cos(ang) + 0.5)
		local pz = math.floor(cz + (rz - 4.5) * math.sin(ang) + 0.5)
		local near_stele = math.abs(px - stx) <= 4 and math.abs(pz - stz) <= 4
		if math.abs(px - cx) > 3 and math.abs(pz - cz) > 3 and not near_stele then
			local h = 3 + (k % 3)
			W.set(px, cy, pz, cfg.shell)
			for dy = 1, h do
				local mat = (dy == h) and cfg.tip or ((k % 2 == 1 and cfg.blk2) or cfg.blk)
				W.set(px, cy + dy, pz, mat)
				if dy == 1 then W.meta(px, cy + dy, pz, spec_meta) end
			end
			-- Flanking crystal accents.
			W.set(px + 1, cy + 1, pz, cfg.tip2 or cfg.tip)
			W.set(px, cy + 1, pz + 1, cfg.ore)
			W.meta(px, cy + 1, pz + 1, ore_meta)
		end
	end

	-- 5. Interactive Geode Assay Desk + Specimen Vitrine + Lanterns + 3-Wide Plaque Stele!
	local assay_meta = { interact = "geode_lab", infotext = spec.name .. " Assay Desk: Mineral Identifier (click)" }
	if spec.entry == "s" then
		for x = cx - 1, cx + 1 do
			W.set(x, cy + 1, cz + 6, "cafe_counter", FACE.s)
			W.meta(x, cy + 1, cz + 6, assay_meta)
		end
		W.vitrine(cx + 3, cz + 6, cfg.vitrine_c, spec.specimen, spec.name, cy)
		W.bollard(cx - 2, cz - 10, cy)
		W.bollard(cx + 2, cz - 10, cy)
		W.stele(stx, stz, stdir, cfg.plaque, spec.id .. " plaque", cy)
	elseif spec.entry == "n" then
		for x = cx - 1, cx + 1 do
			W.set(x, cy + 1, cz - 6, "cafe_counter", FACE.n)
			W.meta(x, cy + 1, cz - 6, assay_meta)
		end
		W.vitrine(cx + 3, cz - 6, cfg.vitrine_c, spec.specimen, spec.name, cy)
		W.bollard(cx - 2, cz + 9, cy)
		W.bollard(cx + 2, cz + 9, cy)
		W.stele(stx, stz, stdir, cfg.plaque, spec.id .. " plaque", cy)
	else
		for z = cz - 1, cz + 1 do
			W.set(cx - 6, cy + 1, z, "cafe_counter", FACE.e)
			W.meta(cx - 6, cy + 1, z, assay_meta)
		end
		W.vitrine(cx - 6, cz + 3, cfg.vitrine_c, spec.specimen, spec.name, cy)
		W.bollard(cx + 10, cz - 2, cy)
		W.bollard(cx + 10, cz + 2, cy)
		W.stele(stx, stz, stdir, cfg.plaque, spec.id .. " plaque", cy)
	end
	-- Perimeter & bridge-curb floor bollards illuminating all 4 walkable geode quadrants (clear of lanes & steles).
	for _, sx in ipairs({ -8, 8 }) do
		for _, sz in ipairs({ -8, 8 }) do
			W.bollard(cx + sx, cz + sz, cy)
		end
	end
	if spec.entry == "s" then
		W.bollard(cx - 9, cz + 2, cy); W.bollard(cx + 9, cz + 2, cy)
		W.bollard(cx + 9, cz - 2, cy); W.bollard(cx - 2, cz + 10, cy); W.bollard(cx + 2, cz + 10, cy)
	elseif spec.entry == "n" then
		W.bollard(cx - 9, cz - 2, cy); W.bollard(cx + 9, cz - 2, cy)
		W.bollard(cx + 9, cz + 2, cy); W.bollard(cx - 2, cz - 9, cy); W.bollard(cx + 2, cz - 9, cy)
	else
		W.bollard(cx - 10, cz - 2, cy); W.bollard(cx - 10, cz + 2, cy)
		W.bollard(cx - 2, cz + 9, cy); W.bollard(cx + 2, cz + 9, cy); W.bollard(cx - 2, cz - 9, cy)
	end
	-- Overhead warm cavern glow lamps & post-suspended chandeliers anchored directly into solid vault rock.
	local function hang_vault_light(lx, lz, drop)
		local ceil_y = -6
		for y = -6, cy + 5, -1 do
			local cur = W.get(lx, y, lz)
			if cur and cur.name == "air" then break end
			ceil_y = y
		end
		if drop == 0 then
			W.set(lx, ceil_y - 1, lz, "lamp")
		else
			for py = ceil_y - 1, ceil_y - drop + 1, -1 do W.set(lx, py, lz, "post") end
			W.set(lx, ceil_y - drop, lz, "lantern")
		end
	end
	hang_vault_light(cx, cz, 0)
	hang_vault_light(cx - 5, cz, 3)
	hang_vault_light(cx + 5, cz, 3)
	hang_vault_light(cx, cz - 5, 3)
	hang_vault_light(cx, cz + 5, 3)
end

local function build_crystal_mine(W)
	-- 1. Lower Spiral Descent Shaft (Y = -19..-5) connecting seamlessly to town_se (Y = -4..0)!
	build_mine_shaft_segment(W, -19, -5)

	-- 2. Underground Mine Hub Chamber (X = 132..152, Z = -84..-68, floor Y = -19, vaulted ceiling Y = -12).
	-- Keeps (146, -18, -76) (/goto geodes & elevator target) and (143, -18, -76) (Dr. Mohs) 100% air/air!
	for x = 132, 142 do
		for z = -84, -68 do
			local wall = (x == 132 or z == -84 or z == -68)
			local west_exit = (x == 132 and z >= -78 and z <= -74)
			W.set(x, -19, z, wall and "basalt" or ((math.abs(x - 137) <= 2 and math.abs(z + 76) <= 2) and "mosaic_4" or "plaza"))
			W.set(x, -12, z, "granite")
			for y = -18, -13 do
				if wall and not (west_exit and y <= -14) then
					W.set(x, y, z, (y == -18 or y == -13) and "slate" or "stone_brick")
				else
					W.set(x, y, z, "air")
				end
			end
		end
	end
	-- Open arrival floor at base of shaft X = 143..151, Z = -81..-73 (preserving stair landing/steps!).
	for x = 143, 149 do
		for z = -79, -75 do
			W.set(x, -19, z, (x == 146 and z == -76) and "mosaic_4" or "plaza")
			for y = -18, -14 do W.set(x, y, z, "air") end
		end
	end
	for x = 143, 151 do
		for z = -81, -73 do
			local cur = W.get(x, -19, z)
			if not cur or cur.name == "air" then
				W.set(x, -19, z, "plaza")
			end
		end
	end
	-- Return Mine Cage Elevator Waystone at (149, -18, -76) (adjacent to (146, -18, -76)!).
	W.set(149, -18, -76, "waystone", FACE.w)
	W.meta(149, -18, -76, {
		interact = "mine_elevator",
		target = "mine_surface",
		infotext = "Mine Cage Elevator Waystone (click to return to surface Headframe)",
	})
	-- Underground Mine Hub Assay Desk, Lectern, Vitrine, Ore Veins & Hub Banner!
	local hub_assay = { interact = "geode_lab", infotext = "Mine Hub Assay Desk: Mineral Identifier (click)" }
	for x = 135, 139 do
		W.set(x, -18, -82, "cafe_counter", FACE.n)
		W.meta(x, -18, -82, hub_assay)
	end
	W.lectern(141, -18, -82, "n", "hauy_dropped_calcite", "Haüy's Dropped Calcite")
	W.vitrine(134, -82, "purple", "quartz", "Amethyst Quartz", -19)
	W.set(137, -13, -76, "lamp")
	W.set(137, -13, -81, "lamp")
	W.set(142, -13, -76, "lamp")
	W.bollard(134, -71, -19)
	W.bollard(141, -71, -19)
	W.bollard(133, -81, -19)
	W.bollard(140, -82, -19)
	W.sign_wall(137, -15.5, -68, "s", "banner", "# UNDERGROUND CRYSTAL MINE\nFour Giant Geodes · Talk to Dr. Mohs", "mine hub north banner")

	-- 3. Illuminated Timber-Shored Mine Rail Tunnels connecting Hub -> Crossroads -> All 4 Geodes!
	-- East Main Drift: X = 93..131, Z = -76 (Amethyst/Fluorite ore veins).
	carve_mine_tunnel_x(W, 93, 131, -76, "crystal_ore_purple")
	-- Central Main Drift: X = 23..79, Z = -76 (Pyrite/Fluorite ore veins).
	carve_mine_tunnel_x(W, 23, 79, -76, "crystal_ore_amber")
	-- West Main Drift into Emerald Beryl Grotto: X = -26..9, Z = -76 (Emerald ore veins).
	carve_mine_tunnel_x(W, -26, 9, -76, "crystal_ore_emerald")
	-- East Crossroads North Spur -> Amethyst Cathedral: Z = -69..-38, X = 86.
	carve_mine_tunnel_z(W, -69, -38, 86, "crystal_ore_purple")
	-- East Crossroads South Spur -> Fluorite Cube Vault: Z = -90..-83, X = 86.
	carve_mine_tunnel_z(W, -90, -83, 86, "crystal_ore_cyan")
	-- West Crossroads North Spur -> Pyrite Striation Chamber: Z = -69..-38, X = 16.
	carve_mine_tunnel_z(W, -69, -38, 16, "crystal_ore_amber")

	-- 4. East Geode Crossroads Plaza (X = 80..92, Z = -82..-70, floor Y = -19, Miner Pip at (86, -18, -76)!).
	for x = 80, 92 do
		for z = -82, -70 do
			local wall = (x == 80 or x == 92 or z == -82 or z == -70)
			local portal = (math.abs(x - 86) <= 2 or math.abs(z + 76) <= 2)
			W.set(x, -19, z, (math.abs(x - 86) <= 2 and math.abs(z + 76) <= 2) and "mosaic_6" or "plaza")
			W.set(x, -12, z, "granite")
			for y = -18, -13 do
				if wall and not (portal and y <= -14) then
					W.set(x, y, z, (y == -18 or y == -13) and "slate" or "stone_brick")
				else
					W.set(x, y, z, "air")
				end
			end
		end
	end
	W.set(86, -13, -76, "lamp")
	W.bollard(82, -80, -19)
	W.bollard(90, -80, -19)
	W.bollard(81, -73, -19)
	W.bollard(90, -73, -19)
	-- Corner plaque on solid NW wall at (82, -16.0, -70) facing south (strictly clear 2-block corridor Z=-71..-72!).
	W.sign_wall(82, -16.0, -70, "s", "plaque",
		"# East Geode Crossroads\nNorth: Amethyst · South: Fluorite · West: Pyrite",
		"east mine crossroads plaque")

	-- 5. West Geode Crossroads Plaza (X = 10..22, Z = -82..-70, floor Y = -19).
	for x = 10, 22 do
		for z = -82, -70 do
			local wall = (x == 10 or x == 22 or z == -82 or z == -70)
			local portal = ((z == -70 and math.abs(x - 16) <= 2) or ((x == 10 or x == 22) and math.abs(z + 76) <= 2))
			W.set(x, -19, z, (math.abs(x - 16) <= 2 and math.abs(z + 76) <= 2) and "mosaic_4" or "plaza")
			W.set(x, -12, z, "granite")
			for y = -18, -13 do
				if wall and not (portal and y <= -14) then
					W.set(x, y, z, (y == -18 or y == -13) and "slate" or "stone_brick")
				else
					W.set(x, y, z, "air")
				end
			end
		end
	end
	W.set(16, -13, -76, "lamp")
	W.bollard(12, -80, -19)
	W.bollard(20, -80, -19)
	W.bollard(12, -72, -19)
	W.bollard(20, -72, -19)
	W.sign_wall(16, -16.5, -82, "n", "plaque",
		"# West Geode Crossroads\nNorth: Pyrite Chamber · West: Emerald Grotto",
		"west mine crossroads plaque")

	-- 6. Build the 4 Giant Walk-In Crystal Geode Caverns!
	build_geode_cavern(W, TL.GEODE_CAVERNS[1], {
		shell = "basalt", floor = "granite", ore = "crystal_ore_purple",
		blk = "crystal_block_purple", blk2 = "crystal_block_pink",
		tip = "crystal_purple", tip2 = "crystal_pink", vitrine_c = "purple",
		plaque = "# Amethyst Cathedral\nQuartz SiO₂ · Trigonal P3₁21 hexagonal prisms",
	})
	build_geode_cavern(W, TL.GEODE_CAVERNS[2], {
		shell = "limestone_raw", floor = "granite", ore = "crystal_ore_cyan",
		blk = "crystal_block_cyan", blk2 = "crystal_block_pink",
		tip = "crystal_cyan", tip2 = "crystal_pink", vitrine_c = "cyan",
		plaque = "# Fluorite Cube Vault\nCaF₂ · Cubic Fm-3m stepped cube clusters",
	})
	build_geode_cavern(W, TL.GEODE_CAVERNS[3], {
		shell = "basalt", floor = "slate_tile", ore = "crystal_ore_amber",
		blk = "crystal_block_amber", blk2 = "slate",
		tip = "crystal_amber", tip2 = "crystal_amber", vitrine_c = "amber",
		plaque = "# Pyrite Striation Chamber\nFeS₂ · Cubic Pa-3 striated brass cubes",
	})
	build_geode_cavern(W, TL.GEODE_CAVERNS[4], {
		shell = "moss_stone", floor = "granite", ore = "crystal_ore_emerald",
		blk = "crystal_block_emerald", blk2 = "crystal_block_cyan",
		tip = "crystal_emerald", tip2 = "crystal_cyan", vitrine_c = "emerald",
		plaque = "# Emerald Beryl Grotto\nBe3Al2Si6O18 · Hexagonal P6/mcc prisms",
	})
end

---------------------------------------------------------------------------- public plan builder

local cached_plan

--- Builds (and memoizes) the complete deterministic Symmetry Town & Underground Mine plan.
function TL.build_plan(force)
	if cached_plan and not force then return cached_plan end
	local W = make_writer()
	build_town_south(W)
	build_town_north(W)
	build_town_sw(W)
	build_town_se(W)
	build_town_nw(W)
	build_town_ne(W)
	build_crystal_mine(W)
	local plan = W.finalize()
	cached_plan = plan
	return plan
end

--- Releases the memoized build plan after world construction completes.
function TL.clear_cache()
	cached_plan = nil
end

return TL
