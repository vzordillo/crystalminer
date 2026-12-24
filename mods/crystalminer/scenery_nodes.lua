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

local function interact_bookshelf(pos, node, player)
	if not (player and player:is_player()) then return end
	if cm.interact_bookshelf then
		cm.interact_bookshelf(pos, node, player)
	elseif cm.open_book then
		cm.open_book(player:get_player_name(), "")
	end
end

local function interact_chalkboard(pos, node, player)
	if cm.interact_chalkboard and player and player:is_player() then
		cm.interact_chalkboard(pos, node, player)
	end
end

local function interact_counter(pos, node, player)
	if cm.interact_counter and player and player:is_player() then
		cm.interact_counter(pos, node, player)
	end
end

local function interact_vitrine(pos, node, player)
	if cm.interact_vitrine and player and player:is_player() then
		cm.interact_vitrine(pos, node, player)
	end
end

local function sit_chair(pos, node, player)
	if cm.sit_toggle and player and player:is_player() then
		cm.sit_toggle(pos, node, player)
	end
end

local function interact_landmark_punch(pos, node, player)
	if not (player and player:is_player() and cm.interact_landmark) then return end
	if core.get_meta(pos):get_string("interact") ~= "" then
		cm.interact_landmark(pos, node, player)
	end
end

local function interact_landmark_rightclick(pos, node, player, itemstack, pointed_thing)
	if player and player:is_player() and cm.interact_landmark
		and core.get_meta(pos):get_string("interact") ~= "" then
		cm.interact_landmark(pos, node, player)
		return itemstack
	end
	if itemstack and pointed_thing and core.item_place_node
		and itemstack.is_empty and not itemstack:is_empty()
		and core.registered_nodes and core.registered_nodes[itemstack:get_name()] then
		return core.item_place_node(itemstack, player, pointed_thing)
	end
	return itemstack
end

-- 1. Bookshelf
register_scenery("bookshelf", {
	description = "Bookshelf",
	drawtype = "normal",
	tiles = { "crystalminer_wood_beam.png", "crystalminer_wood_beam.png", "crystalminer_bookshelf.png" },
	sounds = cm.node_sounds("wood"),
	on_rightclick = interact_bookshelf,
	on_punch = interact_bookshelf,
})

-- 2. Lectern (interactive reading stand)
-- Column (+Y at 0.22, x/z in -0.26..0.26) sits strictly beneath the overhanging desk
-- (x in -0.44..0.44, z in -0.40..0.40), so the only exposed +Y faces are the oak desk top
-- and the open book (x in -0.30..0.30, z in -0.24..0.24).
register_nodebox("lectern", "Reading lectern",
	{ "crystalminer_lectern_top.png", "crystalminer_wood_beam.png", "crystalminer_wood_beam.png" },
	{
		{ -0.26, -0.5, -0.26, 0.26, 0.22, 0.26 }, -- solid architectural oak reading column
		{ -0.44, 0.22, -0.40, 0.44, 0.34, 0.40 }, -- overhanging beveled oak desk
		{ -0.30, 0.34, -0.24, 0.30, 0.44, 0.24 }, -- open leather-bound book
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
	on_rightclick = interact_chalkboard,
	on_punch = interact_chalkboard,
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
	{
		paramtype2 = "facedir",
		sounds = cm.node_sounds("wood"),
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
	})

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
	{ paramtype2 = "facedir", sounds = cm.node_sounds("wood"), on_rightclick = sit_chair })

-- 11. Lantern
register_nodebox("lantern", "Lantern",
	{ "crystalminer_lantern_cap.png", "crystalminer_lantern_cap.png", "crystalminer_lantern_side.png" },
	{
		{ -0.25, -0.5, -0.25, 0.25, -0.375, 0.25 },            -- iron base
		{ -0.21875, -0.375, -0.21875, 0.21875, 0.1875, 0.21875 }, -- warm amber glass core
		{ -0.28125, 0.1875, -0.28125, 0.28125, 0.3125, 0.28125 }, -- overhanging iron cap
		{ -0.125, 0.3125, -0.125, 0.125, 0.4375, 0.125 },      -- finial
	},
	{
		paramtype2 = "facedir",
		light_source = 14,
		sounds = cm.node_sounds("glass"),
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
	})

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
	on_rightclick = interact_vitrine,
	on_punch = interact_vitrine,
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
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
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
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
	})
end

-- Attach metadata-guarded landmark interaction hooks to crystal and slate nodes registered in init.lua
-- (Amphitheatre stage console, Bragg Pool obelisk, North Promenade monuments, Mine pyrite clusters).
if core.override_item then
	for _, cname in ipairs({
		"crystal_cyan", "crystal_block_cyan",
		"crystal_purple", "crystal_block_purple",
		"crystal_pink", "crystal_block_pink",
		"slate",
	}) do
		local full = "crystalminer:" .. cname
		if not core.registered_nodes or core.registered_nodes[full] then
			core.override_item(full, {
				on_rightclick = interact_landmark_rightclick,
				on_punch = interact_landmark_punch,
			})
		end
	end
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
	{
		paramtype2 = "facedir",
		light_source = 3,
		sounds = cm.node_sounds("wood"),
		on_rightclick = interact_counter,
		on_punch = interact_counter,
	})

-- 24-30. Natural geological terrain nodes (metadata-guarded landmark hooks on interactive sculpture/cavern rocks)
for _, rock in ipairs({
	{ "basalt", "Basalt", "hard", false },
	{ "limestone_raw", "Raw limestone", "hard", true },
	{ "granite", "Granite", "hard", false },
	{ "sandstone", "Sandstone", "hard", false },
	{ "gravel_mineral", "Mineral gravel", "soft", false },
	{ "calcite_snow", "Calcite snow", "soft", true },
	{ "moss_stone", "Moss stone", "hard", true },
}) do
	local rdef = {
		description = rock[2],
		drawtype = "normal",
		tiles = { "crystalminer_" .. rock[1] .. ".png" },
		sounds = cm.node_sounds(rock[3]),
	}
	if rock[4] then
		rdef.on_rightclick = interact_landmark_rightclick
		rdef.on_punch = interact_landmark_punch
	end
	register_scenery(rock[1], rdef)
end

-- 31-32. Conifer pine wood and foliage
register_scenery("pine_bark", {
	description = "Pine bark",
	drawtype = "normal",
	tiles = { "crystalminer_pine_bark.png" },
	sounds = cm.node_sounds("wood"),
})

register_scenery("pine_leaves", {
	description = "Pine leaves",
	drawtype = "allfaces_optional",
	paramtype = "light",
	tiles = { "crystalminer_pine_leaves.png" },
	sounds = cm.node_sounds("soft"),
})

-- 33-36. Glowing crystal ore veins (metadata-guarded landmark hooks for mine geode assaying)
for _, ore in ipairs({
	{ "cyan", "Cyan crystal ore" },
	{ "purple", "Purple crystal ore" },
	{ "amber", "Amber crystal ore" },
	{ "emerald", "Emerald crystal ore" },
}) do
	register_scenery("crystal_ore_" .. ore[1], {
		description = ore[2],
		drawtype = "normal",
		paramtype = "light",
		light_source = 5,
		tiles = { "crystalminer_crystal_ore_" .. ore[1] .. ".png" },
		sounds = cm.node_sounds("hard"),
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
	})
end

-- 37-38. Market stall awnings
for _, aw in ipairs({
	{ "awning_red", "Red market awning" },
	{ "awning_teal", "Teal market awning" },
}) do
	register_scenery(aw[1], {
		description = aw[2],
		drawtype = "normal",
		tiles = { "crystalminer_" .. aw[1] .. ".png" },
		sounds = cm.node_sounds("soft"),
	})
end

-- 39. Clock tower dial face
register_scenery("clock_face", {
	description = "Clock face",
	drawtype = "normal",
	paramtype = "light",
	paramtype2 = "facedir",
	light_source = 8,
	tiles = { "crystalminer_clock_face.png" },
	sounds = cm.node_sounds("hard"),
})

-- 40. Walkable bump-free mine rail track (exact carpet thickness -0.4375)
register_nodebox("mine_rail", "Mine rail",
	{ "crystalminer_mine_rail.png" },
	{ -0.5, -0.5, -0.5, 0.5, -0.4375, 0.5 },
	{
		paramtype2 = "facedir",
		use_texture_alpha = "clip",
		sounds = cm.node_sounds("hard"),
	})

-- 41. Synchrotron beamline magnet (metadata-guarded landmark hook)
register_scenery("beamline_magnet", {
	description = "Synchrotron beamline magnet",
	drawtype = "normal",
	paramtype = "light",
	paramtype2 = "facedir",
	light_source = 6,
	tiles = { "crystalminer_beamline_magnet.png" },
	sounds = cm.node_sounds("hard"),
	on_rightclick = interact_landmark_rightclick,
	on_punch = interact_landmark_punch,
})

-- 42. Carved octagonal/stepped waystone pillar (metadata-guarded landmark hook)
register_nodebox("waystone", "Crystal waystone",
	{ "crystalminer_waystone_top.png", "crystalminer_waystone_top.png", "crystalminer_waystone_side.png" },
	{
		{ -0.4375, -0.5, -0.4375, 0.4375, -0.25, 0.4375 },      -- stepped slate base plinth
		{ -0.3125, -0.25, -0.1875, 0.3125, 0.3125, 0.1875 },    -- octagonal carved shaft (X slab)
		{ -0.1875, -0.25, -0.3125, 0.1875, 0.3125, 0.3125 },    -- octagonal carved shaft (Z slab)
		{ -0.375, 0.3125, -0.375, 0.375, 0.4375, 0.375 },       -- gilded limestone capital
		{ -0.21875, 0.4375, -0.21875, 0.21875, 0.5, 0.21875 },  -- glowing crystal crown
	},
	{
		paramtype2 = "facedir",
		light_source = 9,
		sounds = cm.node_sounds("hard"),
		on_rightclick = interact_landmark_rightclick,
		on_punch = interact_landmark_punch,
	})
