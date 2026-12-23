-- Furniture and sculptures for the museum: carpets, benches, plants, plinths, an information desk,
-- a plan of the building, and the sculptures of sculptures.lua.

local deps = ...
local cm = crystalminer
local storage = type(deps) == "table" and deps.storage or cm.storage
local SG = cm.SG
local GROUND = cm.GROUND_Y
local SC = cm.load and cm.load("sculptures") or dofile(core.get_modpath(core.get_current_modname()) .. "/sculptures.lua")
local LAYOUT = cm.load and cm.load("gallery2_layout") or dofile(core.get_modpath(core.get_current_modname()) .. "/gallery2_layout.lua")
cm.SCULPTURES = SC
cm.gallery2_layout = LAYOUT

local function node(name, desc, tiles, box, extra)
	local def = { description = desc, drawtype = "nodebox", paramtype = "light", paramtype2 = "facedir",
		tiles = tiles, node_box = { type = "fixed", fixed = box }, groups = { not_in_creative_inventory = 1 },
		is_ground_content = false, sunlight_propagates = true, sounds = cm.node_sounds("hard") }
	for k, v in pairs(extra or {}) do def[k] = v end
	core.register_node("crystalminer:" .. name, def)
end

node("carpet", "Carpet", { "crystalminer_carpet.png" }, { -0.5, -0.5, -0.5, 0.5, -0.4375, 0.5 },
	{ sounds = cm.node_sounds("soft") })
node("bench", "Bench", { "crystalminer_planks.png" }, {
	{ -0.5, -0.06, -0.3, 0.5, 0.06, 0.3 },
	{ -0.45, -0.5, -0.25, -0.33, -0.06, 0.25 }, { 0.33, -0.5, -0.25, 0.45, -0.06, 0.25 },
}, {
	sounds = cm.node_sounds("wood"),
	on_rightclick = function(pos, n, player)
		if cm.sit_toggle then cm.sit_toggle(pos, n, player) end
	end,
})
node("pot", "Plant pot", { "crystalminer_soil.png", "crystalminer_pot.png", "crystalminer_pot.png" },
	{ -0.3, -0.5, -0.3, 0.3, 0.2, 0.3 })
core.register_node("crystalminer:plant", {
	description = "Plant", drawtype = "plantlike", tiles = { "crystalminer_plant.png" }, visual_scale = 1.4,
	paramtype = "light", sunlight_propagates = true, walkable = false, use_texture_alpha = "clip",
	groups = { not_in_creative_inventory = 1 }, is_ground_content = false, sounds = cm.node_sounds("soft"),
})
core.register_node("crystalminer:marble", {
	description = "Marble", tiles = { "crystalminer_marble.png" }, groups = { not_in_creative_inventory = 1 },
	is_ground_content = false, sounds = cm.node_sounds("hard"),
})
node("post", "Brass post", { "crystalminer_brass.png" }, {
	{ -0.08, -0.5, -0.08, 0.08, 0.35, 0.08 }, { -0.14, 0.35, -0.14, 0.14, 0.5, 0.14 }, { -0.2, -0.5, -0.2, 0.2, -0.4, 0.2 },
})

local function set(x, y, z, name, p2) core.set_node({ x = x, y = y, z = z }, { name = name, param2 = p2 or 0 }) end

local function set_meta(x, y, z, fields)
	local meta = core.get_meta({ x = x, y = y, z = z })
	for k, v in pairs(fields) do meta:set_string(k, v) end
end

-- facedir for a bench whose sitter faces north (0), east (1), south (2) or west (3).
local FACE = { n = 0, e = 1, s = 2, w = 3 }

local function bench(x0, x1, z0, z1, face)
	for x = x0, x1 do for z = z0, z1 do set(x, GROUND + 1, z, "crystalminer:bench", FACE[face]) end end
end

local function plant(x, z)
	set(x, GROUND + 1, z, "crystalminer:pot")
	set(x, GROUND + 2, z, "crystalminer:plant")
end

local function carpet(x0, x1, z0, z1)
	for x = x0, x1 do
		for z = z0, z1 do
			if core.get_node({ x = x, y = GROUND + 1, z = z }).name == "air" then set(x, GROUND + 1, z, "crystalminer:carpet") end
		end
	end
end

local function rug(x0, x1, z0, z1, kind)
	local node_name = "crystalminer:rug_" .. kind
	for x = x0, x1 do
		for z = z0, z1 do
			if core.get_node({ x = x, y = GROUND + 1, z = z }).name == "air" then set(x, GROUND + 1, z, node_name) end
		end
	end
end

local function lantern_post(x, z)
	set(x, GROUND + 1, z, "crystalminer:slate")
	set(x, GROUND + 2, z, "crystalminer:lantern")
end

-- 1-node-per-voxel vitrine: marble plinth (y=1), brass-framed glass display_case (y=2), crystal cluster (y=3).
local function vitrine(x, z, crystal_kind, specimen, label)
	set(x, GROUND + 1, z, "crystalminer:marble")
	set(x, GROUND + 2, z, "crystalminer:display_case")
	set(x, GROUND + 3, z, "crystalminer:crystal_" .. crystal_kind)
	local spec = specimen or (crystal_kind == "emerald" and "emerald" or "pyrite")
	local title = label or (spec:sub(1, 1):upper() .. spec:sub(2))
	set_meta(x, GROUND + 2, z, {
		interact = "specimen",
		specimen = spec,
		infotext = "Specimen Vitrine: " .. title .. " (click for mineral card)",
	})
end

local function bookshelf_stack(x, z, height, book_id, shelf_name)
	local label = shelf_name or "Museum Reference Shelf"
	local meta = {
		book_id = book_id or "museum_primer",
		shelf_name = label,
		infotext = "Bookshelf: " .. label .. " (click to read)",
	}
	for dy = 1, height do
		set(x, GROUND + dy, z, "crystalminer:bookshelf")
		set_meta(x, GROUND + dy, z, meta)
	end
end

local function lectern(x, z, face, book_id, fallback_title)
	local pos = { x = x, y = GROUND + 1, z = z }
	set(x, GROUND + 1, z, "crystalminer:lectern", FACE[face])
	local meta = core.get_meta(pos)
	meta:set_string("book_id", book_id)
	local book = cm.BOOKS and cm.BOOKS.get and cm.BOOKS.get(book_id)
	local title = (book and book.title) or fallback_title or book_id
	meta:set_string("infotext", "Book: " .. title .. " (right-click to read)")
end

local INTERIOR_PLAQUES = {
	{
		id = "help_desk",
		wall = { x = 15.5, y = GROUND + 3.6, z = -50 },
		dir = "n",
		format = "plaque",
		text = "# Help & AI Support Desk\nClick the counter or type /support for warps & AI.",
	},
	{
		id = "unit_cell_shop",
		wall = { x = -16.5, y = GROUND + 3.2, z = -50 },
		dir = "n",
		format = "plaque",
		text = "# The Unit Cell Shop\nFree mineral palettes & cards · Click the counter!",
	},
}
cm.interior_plaques = INTERIOR_PLAQUES

--- A sculpture on a 3 x 3 marble plinth (or 5 x 5 for a wide one), with its plaque in front (south).
local function sculpture(s)
	local cx, cz = s.at[1], s.at[2]
	local r = 1
	for _, b in ipairs(s.blocks) do r = math.max(r, math.abs(b[1]), math.abs(b[3])) end
	r = math.min(r, 3)
	for x = cx - r, cx + r do for z = cz - r, cz + r do set(x, GROUND + 1, z, "crystalminer:marble") end end
	for _, b in ipairs(s.blocks) do set(cx + b[1], GROUND + 2 + b[2], cz + b[3], "crystalminer:" .. b[4]) end
	SG.on_wall({ x = cx, y = GROUND + 1.32, z = cz - r }, "s", "plaque", s.plaque)
	-- Brass posts at the corners keep visitors at a respectful distance.
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		set(cx + c[1] * (r + 1), GROUND + 1, cz + c[2] * (r + 1), "crystalminer:post")
	end
end

local function furnish()
	-- Foyer: red carpet from the front door to Gallery 1, plants, relocated north-end benches,
	-- Help & AI Support Desk (east-south), The Unit Cell Shop (west-south), floor mosaics, lanterns, and primer lectern.
	carpet(-1, 0, -49, -31)
	for _, p in ipairs({ { -3, -49 }, { 2, -49 }, { -3, -31 }, { 2, -31 }, { -20, -49 }, { 20, -49 } }) do plant(p[1], p[2]) end
	bench(-19, -17, -33, -33, "s")
	bench(17, 19, -33, -33, "s")
	-- Help & AI Support Desk (leaves Aura at (16,1,-49) and /goto help_desk at (16,1,-46) strictly air/air).
	local support_meta = {
		interact = "support",
		infotext = "Help & AI Support Desk (click for /support)",
	}
	for x = 14, 17 do
		set(x, GROUND + 1, -48, "crystalminer:cafe_counter", FACE.n)
		set_meta(x, GROUND + 1, -48, support_meta)
	end
	set(14, GROUND + 2, -48, "crystalminer:lantern")
	set(17, GROUND + 2, -48, "crystalminer:lantern")
	rug(14, 17, -47, -47, "teal")
	-- The Unit Cell Shop (leaves Shopkeeper Toby at (-14,1,-48) strictly air/air).
	local shop_meta = {
		interact = "unit_cell_shop",
		infotext = "The Unit Cell Shop: Mineral Palettes & Specimens (click)",
	}
	for x = -18, -15 do
		set(x, GROUND + 1, -49, "crystalminer:cafe_counter", FACE.n)
		set_meta(x, GROUND + 1, -49, shop_meta)
	end
	set(-18, GROUND + 2, -49, "crystalminer:lantern")
	vitrine(-19, -48, "amber", "pyrite", "Pyrite")
	vitrine(-19, -47, "emerald", "emerald", "Emerald")
	for z = -47, -45 do bookshelf_stack(-20, z, 2, "museum_primer", "Foyer Field Guides") end
	rug(-18, -15, -48, -47, "amber")
	for _, pq in ipairs(INTERIOR_PLAQUES) do SG.on_wall(pq.wall, pq.dir, pq.format, pq.text) end
	set(-6, GROUND, -40, "crystalminer:mosaic_4")
	set(6, GROUND, -40, "crystalminer:mosaic_4")
	lantern_post(-4, -32)
	lantern_post(3, -32)
	lectern(-5, -34, "s", "museum_primer", "A Field Primer to crystalminer")

	-- Workshop: plants in the corners, benches behind the levers, west-margin craft nook (clear of Try-it Pad & padsigns).
	for _, p in ipairs({ { -59, -49 }, { -22, -49 }, { -59, -31 }, { -22, -31 } }) do plant(p[1], p[2]) end
	bench(-33, -31, -33, -33, "s")
	bench(-57, -55, -33, -33, "s")
	bookshelf_stack(-59, -44, 2, "chirality_hands", "Workshop Handedness Shelf")
	bookshelf_stack(-59, -43, 2, "chirality_hands", "Workshop Handedness Shelf")
	local ws_bragg_meta = { interact = "bragg_lab", infotext = "Chalkboard: Bragg's Law Lab (click)" }
	for z = -41, -40 do
		set(-59, GROUND + 1, z, "crystalminer:slate")
		set(-59, GROUND + 2, z, "crystalminer:chalkboard")
		set_meta(-59, GROUND + 2, z, ws_bragg_meta)
	end
	set(-57, GROUND + 1, -40, "crystalminer:table")
	set(-57, GROUND + 1, -39, "crystalminer:chair_node", FACE.s)
	set(-57, GROUND + 1, -41, "crystalminer:chair_node", FACE.n)
	rug(-58, -56, -42, -38, "amber")
	lectern(-56, -35, "e", "chirality_hands", "Left Hand, Right Hand, Mirror Twin")
	lantern_post(-58, -33)
	lantern_post(-24, -33)

	-- Visitor information: Prism's desk, plants, east reading corner, mosaic strip, and cheat-sheet lectern.
	for x = 36, 44 do
		set(x, GROUND + 1, -45, "crystalminer:slate")
		set(x, GROUND + 2, -45, "crystalminer:marble")
	end
	SG.place({ x = 40, y = GROUND + 1.5, z = -45 + 0.52 }, "n", "banner", cm.content.tutor.desk)
	for _, p in ipairs({ { 22, -49 }, { 59, -49 }, { 59, -31 } }) do plant(p[1], p[2]) end
	bench(26, 28, -36, -36, "n")
	for z = -42, -38 do bookshelf_stack(59, z, 2, "symmetry_cheat_sheet", "Symmetry Reference Shelf") end
	set(57, GROUND + 1, -37, "crystalminer:table")
	set(57, GROUND + 1, -36, "crystalminer:chair_node", FACE.s)
	set(57, GROUND + 1, -38, "crystalminer:chair_node", FACE.n)
	lantern_post(58, -34)
	rug(56, 58, -41, -35, "teal")
	lectern(47, -34, "s", "symmetry_cheat_sheet", "Hermann-Mauguin Without Tears")
	for x = 37, 43 do set(x, GROUND, -41, "crystalminer:mosaic_2") end

	-- Gallery 1: benches facing the displays, corner plants & topiaries, and side-door lanterns
	-- (strictly clear of Display A-D sightlines from x = -21, -7, 7, 21 and side doors at x = +/-60, z = -17..-16).
	bench(-16, -12, -9, -9, "s")
	bench(-2, 2, -9, -9, "s")
	bench(12, 16, -9, -9, "s")
	for _, p in ipairs({ { -59, -29 }, { 59, -29 }, { -59, -5 }, { 59, -5 } }) do plant(p[1], p[2]) end
	for _, p in ipairs({ { -58, -28 }, { 58, -28 }, { -58, -6 }, { 58, -6 } }) do
		set(p[1], GROUND + 1, p[2], "crystalminer:topiary")
	end
	for _, p in ipairs({ { -58, -19 }, { -58, -14 }, { 58, -19 }, { 58, -14 } }) do lantern_post(p[1], p[2]) end

	-- Gallery 2: widened carpet, benches, corner plants, safe corner bookshelves, entry/exit lanterns,
	-- and history lectern (preserves carpet, old bench air cells, old hologram air cells, pedestals, and Dr. Steno).
	carpet(LAYOUT.carpet.x0, LAYOUT.carpet.x1, LAYOUT.carpet.z0, LAYOUT.carpet.z1)
	for _, b in ipairs(LAYOUT.benches) do bench(b.x0, b.x1, b.z0, b.z1, b.face) end
	for _, p in ipairs({ { -59, -3 }, { -17, -3 }, { -59, 59 }, { -17, 59 } }) do plant(p[1], p[2]) end
	bookshelf_stack(-58, 0, 2, "timeline_footnotes", "Gallery 2 History Archive")
	bookshelf_stack(-18, 58, 2, "timeline_footnotes", "Gallery 2 History Archive")
	for _, p in ipairs({ { -42, -2 }, { -34, -2 }, { -42, 58 }, { -34, 58 } }) do lantern_post(p[1], p[2]) end
	lectern(-53, 19, "e", "timeline_footnotes", "Footnotes to Three Centuries of Crystals")

	-- Gallery 3: corner plants and north study promenade (z = 54..58, well north of models ending at z = 48;
	-- split study rugs leave Dr. Ada Miller at (14,1,55) strictly air/air and lectern off door centerline x=21..22).
	for _, p in ipairs({ { -15, -3 }, { -15, 59 } }) do plant(p[1], p[2]) end
	set(4, GROUND + 1, 55, "crystalminer:table")
	set(3, GROUND + 1, 55, "crystalminer:chair_node", FACE.e)
	set(5, GROUND + 1, 55, "crystalminer:chair_node", FACE.w)
	rug(1, 7, 54, 56, "teal")
	set(40, GROUND + 1, 55, "crystalminer:table")
	set(39, GROUND + 1, 55, "crystalminer:chair_node", FACE.e)
	set(41, GROUND + 1, 55, "crystalminer:chair_node", FACE.w)
	rug(37, 43, 54, 56, "teal")
	vitrine(-6, 55, "amber", "chalcopyrite", "Chalcopyrite")
	vitrine(52, 55, "emerald", "emerald", "Emerald")
	for _, p in ipairs({ { -10, 55 }, { 19, 58 }, { 24, 58 }, { 56, 55 } }) do lantern_post(p[1], p[2]) end
	lectern(18, 54, "s", "space_groups_guide", "Same Cube, Different Crystal")

	-- Portal Hall: three seating and crystal-prism islands, floor mosaics, doorway lanterns & topiaries,
	-- corner plants, and field-guide lectern (leaves Scout Nova at (-8,1,63) strictly air/air).
	for _, isl in ipairs({ { -35, "cyan" }, { 0, "purple" }, { 35, "pink" } }) do
		local cx, col = isl[1], isl[2]
		for x = cx - 1, cx + 1 do
			for z = 72, 74 do set(x, GROUND + 1, z, "crystalminer:marble") end
		end
		set(cx, GROUND + 2, 73, "crystalminer:crystal_block_" .. col)
		set(cx, GROUND + 3, 73, "crystalminer:crystal_" .. col)
		for _, sx in ipairs({ cx - 4, cx + 2 }) do
			for x = sx, sx + 2 do
				for z = 72, 74 do set(x, GROUND + 1, z, "crystalminer:slate") end
				set(x, GROUND + 2, 73, "crystalminer:hedge")
			end
		end
		bench(cx - 2, cx + 2, 75, 75, "n")
		bench(cx - 2, cx + 2, 71, 71, "s")
	end
	for _, p in ipairs({ { -59, 61 }, { 59, 61 } }) do plant(p[1], p[2]) end
	set(-45, GROUND, 68, "crystalminer:mosaic_2")
	set(-23, GROUND, 68, "crystalminer:mosaic_3")
	set(-1, GROUND, 68, "crystalminer:mosaic_4")
	set(35, GROUND, 68, "crystalminer:mosaic_6")
	for _, p in ipairs({ { -44, 61 }, { -37, 61 }, { 18, 61 }, { 25, 61 } }) do
		set(p[1], GROUND + 1, p[2], "crystalminer:topiary")
	end
	for _, p in ipairs({ { -43, 62 }, { -38, 62 }, { 19, 62 }, { 24, 62 } }) do lantern_post(p[1], p[2]) end
	lectern(5, 63, "n", "portal_field_guide", "Portal Hall Traveler's Field Guide")

	for _, s in ipairs(SC.list) do sculpture(s) end
	-- The plan of the museum, at eye level in the foyer just east of the front door, where its small lettering can be read (tools/make_figures.py marks "you are here" there).
	SG.place_picture({ x = 5.5, y = GROUND + 3.4, z = cm.lobby.Z0 + 0.52 }, "n", "crystalminer_art_plan.png", 4, 3)
	-- Framed pictures: the four kinds of symmetry, in the foyer opposite the welcome board.
	SG.place_picture({ x = 8, y = GROUND + 4.5, z = -30 - 0.52 }, "s", "crystalminer_art_four.png", 4.4, 4.4)
end
cm.furnish = furnish

local function migrate_gallery2()
	cm.load_region({ min = { -61, 0, -5 }, size = { 47, 5, 67 } })
	for _, x in ipairs({ -50, -26 }) do
		for _, z0 in ipairs({ 7, 39 }) do
			for z = z0, z0 + 2 do set(x, GROUND + 1, z, "air") end
		end
	end
	carpet(LAYOUT.carpet.x0, LAYOUT.carpet.x1, LAYOUT.carpet.z0, LAYOUT.carpet.z1)
	for _, b in ipairs(LAYOUT.benches) do bench(b.x0, b.x1, b.z0, b.z1, b.face) end
	if storage then storage:set_string("gallery2_layout", "1") end
end

table.insert(cm.on_build, function()
	furnish()
	if storage then storage:set_string("gallery2_layout", "1") end
end)
cm.when_ready(function()
	if storage and storage:get_string("gallery2_layout") ~= "1" then migrate_gallery2() end
end)
