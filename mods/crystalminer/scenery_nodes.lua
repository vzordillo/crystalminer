-- Scenery, architectural, furniture, mosaic, and crystal nodes for the crystalminer museum,
-- campus grounds, and symmetry worlds. Every node uses web-compatible drawtypes (normal,
-- glasslike, plantlike, or fixed nodebox), valid cm.node_sounds, and zero global writes.

local cm = crystalminer

local function register_scenery(name, def)
	def.groups = def.groups or { not_in_creative_inventory = 1 }
	if def.is_ground_content == nil then def.is_ground_content = false end
	if def.sounds == nil then def.sounds = cm.node_sounds("hard") end
	core.register_node("crystalminer:" .. name, def)
end

local function register_nodebox(name, desc, tiles, fixed, extra)
	local def = {
		description = desc,
		drawtype = "nodebox",
		paramtype = "light",
		sunlight_propagates = true,
		tiles = tiles,
		node_box = { type = "fixed", fixed = fixed },
		groups = { not_in_creative_inventory = 1 },
		is_ground_content = false,
		sounds = cm.node_sounds("hard"),
	}
	for k, v in pairs(extra or {}) do def[k] = v end
	register_scenery(name, def)
end

local function open_lectern(pos, _, player)
	if cm.open_book and player and player:is_player() then
		cm.open_book(player:get_player_name(), core.get_meta(pos):get_string("book_id"))
	end
end

-- 1. Bookshelf
register_scenery("bookshelf", {
	description = "Bookshelf",
	drawtype = "normal",
	tiles = { "crystalminer_wood_beam.png", "crystalminer_wood_beam.png", "crystalminer_bookshelf.png" },
	sounds = cm.node_sounds("wood"),
})

-- 2. Lectern (interactive reading stand)
register_nodebox("lectern", "Reading lectern",
	{ "crystalminer_lectern_top.png", "crystalminer_wood_beam.png", "crystalminer_wood_beam.png" },
	{
		{ -0.375, -0.5, -0.375, 0.375, -0.375, 0.375 },       -- base plinth
		{ -0.15, -0.375, -0.15, 0.15, 0.125, 0.15 },          -- central pedestal post
		{ -0.25, 0.0625, -0.25, 0.25, 0.1875, 0.25 },         -- support corbel
		{ -0.4375, 0.1875, 0.125, 0.4375, 0.28125, 0.375 },   -- desk front tier (+Z)
		{ -0.4375, 0.21875, -0.125, 0.4375, 0.34375, 0.125 }, -- desk middle tier
		{ -0.4375, 0.25, -0.375, 0.4375, 0.40625, -0.125 },   -- desk rear tier (-Z)
		{ -0.3125, 0.34375, -0.25, 0.3125, 0.46875, 0.25 },   -- open book
	},
	{
		paramtype2 = "facedir",
		light_source = 2,
		sounds = cm.node_sounds("wood"),
		on_rightclick = open_lectern,
		on_punch = open_lectern,
	})

-- 3. Chalkboard
register_scenery("chalkboard", {
	description = "Chalkboard",
	drawtype = "normal",
	tiles = { "crystalminer_wood_beam.png", "crystalminer_wood_beam.png", "crystalminer_chalkboard.png" },
	sounds = cm.node_sounds("hard"),
})

-- 4. Water tile (reflecting pool surface; wadeable glasslike block)
register_scenery("water_tile", {
	description = "Reflecting water",
	drawtype = "glasslike",
	tiles = { "crystalminer_water_tile.png" },
	use_texture_alpha = "blend",
	paramtype = "light",
	sunlight_propagates = true,
	walkable = false,
	light_source = 2,
	sounds = cm.node_sounds("soft"),
})

-- 5-8. Travertine symmetry mosaic floor inlays
for _, m in ipairs({
	{ "mosaic_2", "2-fold mosaic tile" },
	{ "mosaic_3", "3-fold mosaic tile" },
	{ "mosaic_4", "4-fold mosaic tile" },
	{ "mosaic_6", "6-fold mosaic tile" },
}) do
	register_scenery(m[1], {
		description = m[2],
		drawtype = "normal",
		tiles = { "crystalminer_" .. m[1] .. ".png" },
		sounds = cm.node_sounds("hard"),
	})
end

-- 9. Table
register_nodebox("table", "Table",
	{ "crystalminer_table_top.png", "crystalminer_wood_beam.png", "crystalminer_wood_beam.png" },
	{
		{ -0.5, 0.375, -0.5, 0.5, 0.5, 0.5 },                  -- tabletop
		{ -0.4375, -0.5, -0.4375, -0.3125, 0.375, -0.3125 },   -- SW leg
		{ 0.3125, -0.5, -0.4375, 0.4375, 0.375, -0.3125 },     -- SE leg
		{ -0.4375, -0.5, 0.3125, -0.3125, 0.375, 0.4375 },     -- NW leg
		{ 0.3125, -0.5, 0.3125, 0.4375, 0.375, 0.4375 },       -- NE leg
	},
	{ paramtype2 = "facedir", sounds = cm.node_sounds("wood") })

-- 10. Chair (sitter faces +Z at param2 = 0, backrest at -Z, matching bench FACE)
register_nodebox("chair_node", "Chair",
	{ "crystalminer_chair_cushion.png", "crystalminer_wood_beam.png", "crystalminer_wood_beam.png" },
	{
		{ -0.375, -0.0625, -0.375, 0.375, 0.0625, 0.375 },     -- seat
		{ -0.375, -0.5, -0.375, -0.25, -0.0625, -0.25 },       -- SW leg
		{ 0.25, -0.5, -0.375, 0.375, -0.0625, -0.25 },         -- SE leg
		{ -0.375, -0.5, 0.25, -0.25, -0.0625, 0.375 },         -- NW leg
		{ 0.25, -0.5, 0.25, 0.375, -0.0625, 0.375 },           -- NE leg
		{ -0.375, 0.0625, -0.375, -0.25, 0.5, -0.25 },         -- backrest west stile (-Z)
		{ 0.25, 0.0625, -0.375, 0.375, 0.5, -0.25 },           -- backrest east stile (-Z)
		{ -0.25, 0.25, -0.375, 0.25, 0.4375, -0.25 },          -- backrest rail (-Z)
	},
	{ paramtype2 = "facedir", sounds = cm.node_sounds("wood") })

-- 11. Lantern
register_nodebox("lantern", "Lantern",
	{ "crystalminer_lantern_cap.png", "crystalminer_lantern_cap.png", "crystalminer_lantern_side.png" },
	{
		{ -0.25, -0.5, -0.25, 0.25, -0.375, 0.25 },            -- iron base
		{ -0.21875, -0.375, -0.21875, 0.21875, 0.1875, 0.21875 }, -- warm amber glass core
		{ -0.28125, 0.1875, -0.28125, 0.28125, 0.3125, 0.28125 }, -- overhanging iron cap
		{ -0.125, 0.3125, -0.125, 0.125, 0.4375, 0.125 },      -- finial
	},
	{ paramtype2 = "facedir", light_source = 14, sounds = cm.node_sounds("glass") })

-- 12. Warm brick
register_scenery("brick_warm", {
	description = "Warm brick",
	drawtype = "normal",
	tiles = { "crystalminer_brick_warm.png" },
	sounds = cm.node_sounds("hard"),
})

-- 13. Structural dark oak beam
register_scenery("wood_beam", {
	description = "Wood beam",
	drawtype = "normal",
	tiles = { "crystalminer_wood_beam.png" },
	sounds = cm.node_sounds("wood"),
})

-- 14. Trimmed boxwood topiary in terracotta planter
register_nodebox("topiary", "Topiary",
	{ "crystalminer_topiary_top.png", "crystalminer_pot.png", "crystalminer_topiary.png" },
	{
		{ -0.25, -0.5, -0.25, 0.25, -0.1875, 0.25 },           -- terracotta pot body
		{ -0.3125, -0.1875, -0.3125, 0.3125, -0.0625, 0.3125 }, -- terracotta rim
		{ -0.09375, -0.0625, -0.09375, 0.09375, 0.0625, 0.09375 }, -- woody stem
		{ -0.375, 0.0625, -0.375, 0.375, 0.5, 0.375 },         -- cubic trimmed boxwood crown
	},
	{ sounds = cm.node_sounds("soft") })

-- 15-16. Woven rugs (exact carpet height -0.4375 for bump-free walking in Luanti & web)
local RUG_BOX = { -0.5, -0.5, -0.5, 0.5, -0.4375, 0.5 }
register_nodebox("rug_teal", "Teal rug", { "crystalminer_rug_teal.png" }, RUG_BOX,
	{ paramtype2 = "facedir", sounds = cm.node_sounds("soft") })
register_nodebox("rug_amber", "Amber rug", { "crystalminer_rug_amber.png" }, RUG_BOX,
	{ paramtype2 = "facedir", sounds = cm.node_sounds("soft") })

-- 17. Glass & brass display vitrine
register_scenery("display_case", {
	description = "Display case",
	drawtype = "glasslike",
	tiles = { "crystalminer_display_case.png" },
	use_texture_alpha = "blend",
	paramtype = "light",
	sunlight_propagates = true,
	light_source = 2,
	sounds = cm.node_sounds("glass"),
})

-- 18-21. Amber and emerald crystals (clusters + blocks)
for _, c in ipairs({ { "amber", "Amber" }, { "emerald", "Emerald" } }) do
	register_scenery("crystal_" .. c[1], {
		description = c[2] .. " crystal cluster",
		drawtype = "plantlike",
		tiles = { "crystalminer_crystal_" .. c[1] .. ".png" },
		use_texture_alpha = "blend",
		paramtype = "light",
		sunlight_propagates = true,
		walkable = false,
		light_source = 6,
		sounds = cm.node_sounds("glass"),
	})
	register_scenery("crystal_block_" .. c[1], {
		description = c[2] .. " crystal",
		drawtype = "glasslike",
		tiles = { "crystalminer_crystal_block_" .. c[1] .. ".png" },
		use_texture_alpha = "blend",
		paramtype = "light",
		sunlight_propagates = true,
		light_source = 5,
		sounds = cm.node_sounds("glass"),
	})
end

-- 22. Patinated verdigris standing-seam copper roof
register_scenery("copper_roof", {
	description = "Copper roof",
	drawtype = "normal",
	tiles = { "crystalminer_copper_roof.png" },
	sounds = cm.node_sounds("hard"),
})

-- 23. Cafe / help-desk counter (oak wainscoting + marble top + brass trim)
register_nodebox("cafe_counter", "Cafe counter",
	{ "crystalminer_marble.png", "crystalminer_wood_beam.png", "crystalminer_cafe_front.png" },
	{
		{ -0.5, -0.5, -0.46875, 0.5, -0.375, 0.46875 },        -- brass kickplate
		{ -0.5, -0.375, -0.4375, 0.5, 0.3125, 0.4375 },        -- oak cabinet body
		{ -0.5, 0.3125, -0.5, 0.5, 0.5, 0.5 },                 -- overhanging marble counter
	},
	{ paramtype2 = "facedir", light_source = 3, sounds = cm.node_sounds("wood") })
