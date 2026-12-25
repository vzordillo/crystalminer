-- Navigation, Native Live Minimap, Below-Minimap Compass HUD, 3D Waypoint Tracker,
-- and Interactive 3-Tab Visual World Map (/map) for crystalminer.
--
-- Pure-Lua cartography, compass math, landmark catalog, and formspec builders work
-- offline with zero `core` calls and zero global writes (GSET = 0). When loaded inside
-- Luanti (or bound via N.bind), configures the native minimap & radar, right-aligned
-- below-minimap compass HUD (zero overlap with top-left chat), 3D in-world waypoint
-- beacon with auto-arrival, /map, /track, /minimap, /compass, and /home while strictly
-- respecting all 5 protected assessment/quiz/prediction/clue dialogs and keeping
-- Mystery Lab completely spoiler-free.

local UI
do
	local cm_g = rawget(_G, "crystalminer")
	local core_g = rawget(_G, "core")
	if type(cm_g) == "table" and type(cm_g.load) == "function" then
		UI = cm_g.load("ui_theme")
	elseif type(core_g) == "table" and type(core_g.get_modpath) == "function" then
		local mp = core_g.get_modpath("crystalminer")
		if mp then UI = assert(loadfile(mp .. "/ui_theme.lua"))() end
	end
	if not UI then UI = require("ui_theme") end
end

local N = {}

N.MAP_FORM = "crystalminer:world_map"
N.ARRIVAL_RADIUS = 8

-- Right-aligned compass HUD positioned directly below the ~210px circular minimap
-- (shifting up cleanly when /minimap off) so it never overlaps Luanti's top-left chat overlay.
N.COMPASS_POS       = { x = 1, y = 0 }
N.COMPASS_ALIGN     = { x = -1, y = 1 }
N.COMPASS_OFFSET_X  = -16
N.COMPASS_Y_MINIMAP = { 228, 248 }
N.COMPASS_Y_COMPACT = { 16, 36 }

function N.compass_offsets(minimap_mode)
	local ys = (minimap_mode == "off") and N.COMPASS_Y_COMPACT or N.COMPASS_Y_MINIMAP
	return { x = N.COMPASS_OFFSET_X, y = ys[1] }, { x = N.COMPASS_OFFSET_X, y = ys[2] }
end

-- Active assessment, quiz, prediction, and Gallery 3 clue dialogs that must never be overwritten.
N.PROTECTED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

-- Native Luanti minimap modes (set_minimap_modes uses 0-indexed selected_mode in Luanti 5.x).
N.MINIMAP_MODES = {
	{ type = "surface", label = "crystalminer Map (2D)",  size = 180 },
	{ type = "surface", label = "Wide Map (360m)",        size = 360 },
	{ type = "radar",   label = "Underground Mine Radar", size = 96 },
	{ type = "off",     label = "Minimap Off" },
}

N.MINIMAP_INDEX = {
	on = 0,
	surface = 0,
	wide = 1,
	radar = 2,
	off = 3,
}

N.MAP_BOUNDS = {
	[1] = { x0 = -170, x1 = 170,  z0 = -228, z1 = 236,  title = "Symmetry Town & Campus" },
	[2] = { x0 = -68,  x1 = 162,  z0 = -124, z1 = 14,   title = "Underground Crystal Mine" },
	[3] = { x0 = 340,  x1 = 1100, z0 = 340,  z1 = 1100, title = "5x5 Symmetry Continent" },
}

local COMPASS_DIRS = { "N", "NW", "W", "SW", "S", "SE", "E", "NE" }
local TWO_PI = 2 * math.pi
local SECTOR = math.pi / 4

local COLOR_LINE1 = 0xF2F6FF
local COLOR_TRACK = 0xFFD87A
local COLOR_IDLE = 0xB8D0E8

---------------------------------------------------------------------------- pure helpers

local function pure_formspec_escape(s)
	return (tostring(s or ""):gsub("\\", "\\\\"):gsub("%[", "\\["):gsub("%]", "\\]"):gsub(";", "\\;"):gsub(",", "\\,"))
end

function N.formspec_escape(s)
	local c = rawget(_G, "core")
	if c and c.formspec_escape then return c.formspec_escape(tostring(s or "")) end
	return pure_formspec_escape(s)
end

local function ht_escape(s)
	return N.formspec_escape((tostring(s or ""):gsub("\\", "\\\\"):gsub("<", "\\<"):gsub(">", "\\>")))
end

local function trim_lower(s)
	if type(s) ~= "string" then return "" end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

function N.is_protected_form(formname)
	return type(formname) == "string" and N.PROTECTED_FORMS[formname] == true
end

function N.is_protected_dialog(form_or_name, window_open_fn)
	if N.is_protected_form(form_or_name) then return true end
	if type(window_open_fn) == "function" and type(form_or_name) == "string" then
		local active = window_open_fn(form_or_name)
		if N.is_protected_form(active) then return true end
	end
	return false
end

function N.can_open(name, window_open_fn)
	local active = type(window_open_fn) == "function" and window_open_fn(name) or nil
	if N.is_protected_form(active) then
		return false, "Finish your active quiz, test, clue, or prediction first.", active
	end
	return true, nil, active
end

--- Converts Luanti `player:get_look_horizontal()` yaw (radians, counter-clockwise from +Z North:
-- 0 = N, pi/2 = W, pi = S, 3*pi/2 = E) to an 8-point cardinal direction.
function N.compass_dir(yaw_rad)
	local y = tonumber(yaw_rad) or 0
	if y ~= y then y = 0 end
	local norm = y % TWO_PI
	local idx = (math.floor(norm / SECTOR + 0.5) % 8) + 1
	return COMPASS_DIRS[idx]
end

--- Horizontal (XZ) Euclidean distance between two positions.
function N.distance_2d(a, b)
	local dx = (tonumber(b and b.x) or 0) - (tonumber(a and a.x) or 0)
	local dz = (tonumber(b and b.z) or 0) - (tonumber(a and a.z) or 0)
	return math.sqrt(dx * dx + dz * dz)
end

--- Full 3D Euclidean distance between two positions.
function N.distance_3d(a, b)
	local dx = (tonumber(b and b.x) or 0) - (tonumber(a and a.x) or 0)
	local dy = (tonumber(b and b.y) or 0) - (tonumber(a and a.y) or 0)
	local dz = (tonumber(b and b.z) or 0) - (tonumber(a and a.z) or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Formats distance in meters + cardinal/vertical bearing from `from_pos` to `to_pos`.
-- Examples: "142 m N", "38 m SW", "19 m down", "149 m E, 19 m down".
function N.bearing_label(from_pos, to_pos)
	local fx = tonumber(from_pos and from_pos.x) or 0
	local fy = tonumber(from_pos and from_pos.y) or 0
	local fz = tonumber(from_pos and from_pos.z) or 0
	local tx = tonumber(to_pos and to_pos.x) or 0
	local ty = tonumber(to_pos and to_pos.y) or 0
	local tz = tonumber(to_pos and to_pos.z) or 0
	local dx, dy, dz = tx - fx, ty - fy, tz - fz
	local hd = math.sqrt(dx * dx + dz * dz)
	local ady = math.abs(dy)
	local vdir = dy < 0 and "down" or "up"
	if hd < 4 then
		if ady >= 8 then
			return string.format("%d m %s", math.floor(ady + 0.5), vdir)
		end
		local d3 = math.floor(math.sqrt(dx * dx + dy * dy + dz * dz) + 0.5)
		if d3 == 0 then return "0 m" end
		if hd < 0.5 then return string.format("%d m %s", d3, vdir) end
	end
	local dir = N.compass_dir(math.atan2(-dx, dz))
	local hm = math.floor(hd + 0.5)
	if ady >= 8 then
		return string.format("%d m %s, %d m %s", hm, dir, math.floor(ady + 0.5), vdir)
	end
	return string.format("%d m %s", hm, dir)
end

--- Clamps and maps world (x, z) onto 2D formspec map coordinates (North UP, East RIGHT).
-- Higher z (North) maps to smaller formspec y; higher x (East) maps to larger formspec x.
-- Returns px, py, clamped.
function N.map_coords(x, z, bounds, box_x, box_y, box_w, box_h)
	local x0 = bounds.x0 or bounds[1]
	local x1 = bounds.x1 or bounds[2]
	local z0 = bounds.z0 or bounds[3]
	local z1 = bounds.z1 or bounds[4]
	local dx = x1 - x0
	local dz = z1 - z0
	local rx = dx ~= 0 and (((tonumber(x) or 0) - x0) / dx) or 0.5
	local rz = dz ~= 0 and (((tonumber(z) or 0) - z0) / dz) or 0.5
	local clamped = (rx < 0 or rx > 1 or rz < 0 or rz > 1)
	if rx < 0 then rx = 0 elseif rx > 1 then rx = 1 end
	if rz < 0 then rz = 0 elseif rz > 1 then rz = 1 end
	local px = box_x + rx * box_w
	local py = box_y + (1 - rz) * box_h
	return px, py, clamped
end

--- Auto-selects the most relevant /map tab for a player position.
function N.default_tab(pos)
	local px = tonumber(pos and pos.x) or 0
	local py = tonumber(pos and pos.y) or 1
	local pz = tonumber(pos and pos.z) or 0
	if py <= -5 then return 2 end
	if px >= 300 and pz >= 300 then return 3 end
	return 1
end

---------------------------------------------------------------------------- complete landmark catalog

-- Exact coordinates verified against content.lua, lobby.lua, campus_layout.lua,
-- town_layout.lua, mapgen_terrain.lua, and world_builds.lua.
-- Mystery Lab strictly displays "?" with zero symmetry spoilers.
N.LANDMARKS = {
	-- Museum & Campus (Tab 1)
	{ id = "museum",         label = "Museum Foyer",                   short = "Museum Foyer",  category = "museum", tab = 1, teleport = "foyer",
	  pos = { x = 0,    y = 1,   z = -44 }, aliases = { "foyer", "home", "spawn", "museum_foyer" } },
	{ id = "help_desk",      label = "Foyer Help & AI Support Desk",   short = "Help Desk",     category = "museum", tab = 1, teleport = "help_desk",
	  pos = { x = 16,   y = 1,   z = -46 }, aliases = { "support", "concierge" } },
	{ id = "tryit_pad",      label = "Workshop (Try-it Pad)",          short = "Workshop Pad",  category = "museum", tab = 1, teleport = "tryit_pad",
	  pos = { x = -44,  y = 1,   z = -37 }, aliases = { "workshop", "pad" } },
	{ id = "symmetry_gate",  label = "Gallery 1 (Symmetry Gate)",      short = "Gallery 1",     category = "museum", tab = 1, teleport = "symmetry_gate",
	  pos = { x = 0,    y = 1,   z = -12 }, aliases = { "gate", "gallery1" } },
	{ id = "crystal_museum", label = "Gallery 3 (Atomic Models)",      short = "Gallery 3",     category = "museum", tab = 1, teleport = "crystal_museum",
	  pos = { x = 22,   y = 1,   z = -2 },  aliases = { "gallery3", "models" } },
	{ id = "portal_hall",    label = "Portal Hall",                    short = "Portal Hall",   category = "museum", tab = 1, teleport = "portal_hall",
	  pos = { x = 0,    y = 1,   z = 70 },  aliases = { "portals" } },

	{ id = "park",           label = "South Grand Symmetry Park",      short = "South Park",    category = "campus", tab = 1, teleport = "park",
	  pos = { x = 0,    y = 1,   z = -74 }, aliases = { "south_park", "bragg_pool", "pool" } },
	{ id = "cafe",           label = "Cafe Lattice",                   short = "Cafe Lat.",     category = "campus", tab = 1, teleport = "cafe",
	  pos = { x = -74,  y = 1,   z = -20 }, aliases = { "cafe_lattice", "coffee" } },
	{ id = "library",        label = "Royal Crystallographic Library", short = "Library",       category = "campus", tab = 1, teleport = "library",
	  pos = { x = 76,   y = 1,   z = -16 }, aliases = { "royal_library", "books" } },
	{ id = "observatory",    label = "X-Ray Diffraction Observatory",  short = "Observatory",   category = "campus", tab = 1, teleport = "observatory",
	  pos = { x = 94,   y = 1,   z = 28 },  aliases = { "xray", "diffractometer" } },
	{ id = "amphitheatre",   label = "Symmetry Amphitheatre",          short = "Theatre",       category = "campus", tab = 1, teleport = "amphitheatre",
	  pos = { x = -96,  y = 1,   z = 66 },  aliases = { "stage", "theatre" } },
	{ id = "promenade",      label = "North Crystal Promenade",        short = "Promenade",     category = "campus", tab = 1, teleport = "promenade",
	  pos = { x = 0,    y = 1,   z = 100 }, aliases = { "north_promenade" } },

	-- Symmetry Town (Tab 1)
	{ id = "market",         label = "Symmetry Market Square",         short = "Market Sq.",    category = "town",   tab = 1, teleport = "market",
	  pos = { x = 0,    y = 1,   z = -153 }, aliases = { "market_square", "canal" } },
	{ id = "clocktower",     label = "Octahedral Clock Tower",         short = "Clock Tower",   category = "town",   tab = 1, teleport = "clocktower",
	  pos = { x = 0,    y = 1,   z = -159 }, aliases = { "clock", "clock_tower" } },
	{ id = "synchrotron",    label = "Synchrotron Storage Ring Lab",   short = "Synchrotron",   category = "town",   tab = 1, teleport = "synchrotron",
	  pos = { x = 0,    y = 1,   z = 148 },  aliases = { "ring", "beamline" } },
	{ id = "glasshouse",     label = "Botanical Glasshouse",           short = "Glasshouse",    category = "town",   tab = 1, teleport = "glasshouse",
	  pos = { x = -134, y = 1,   z = -78 },  aliases = { "conservatory", "botanical" } },
	{ id = "mine",           label = "Crystal Mine Headframe",         short = "Mine Head",     category = "town",   tab = 1, teleport = "mine",
	  pos = { x = 146,  y = 1,   z = -76 },  aliases = { "headframe", "mine_headframe", "surface_mine" } },
	{ id = "belltower",      label = "Crystal Bell Tower & Park",      short = "Bell Tower",    category = "town",   tab = 1, teleport = "belltower",
	  pos = { x = 135,  y = 1,   z = 76 },   aliases = { "bell_tower" } },
	{ id = "artisans",       label = "Artisans' Lapidary Quarter",     short = "Artisans",      category = "town",   tab = 1, teleport = "artisans",
	  pos = { x = -135, y = 1,   z = 76 },   aliases = { "lookout", "artisans_quarter" } },

	-- Underground Crystal Mine & 4 Giant Geode Caverns (Tab 2)
	{ id = "geodes",             label = "Underground Mine Hub",     short = "Mine Hub",      category = "mine", tab = 2, teleport = "geodes",
	  pos = { x = 146, y = -18, z = -76 }, center = { x = 146, y = -18, z = -76 }, yaw = math.pi / 2,
	  aliases = { "mine_hub", "underground" } },
	{ id = "amethyst_cathedral", label = "Amethyst Cathedral",       short = "Amethyst",      category = "mine", tab = 2, teleport = "amethyst_cathedral",
	  pos = { x = 86,  y = -18, z = -28 }, center = { x = 86,  y = -18, z = -24 }, yaw = 0,
	  aliases = { "amethyst", "geode_amethyst" } },
	{ id = "fluorite_vault",     label = "Fluorite Cube Vault",      short = "Fluorite",      category = "mine", tab = 2, teleport = "fluorite_vault",
	  pos = { x = 86,  y = -18, z = -98 }, center = { x = 86,  y = -18, z = -102 }, yaw = math.pi,
	  aliases = { "fluorite", "geode_fluorite" } },
	{ id = "pyrite_chamber",     label = "Pyrite Striation Chamber", short = "Pyrite",        category = "mine", tab = 2, teleport = "pyrite_chamber",
	  pos = { x = 16,  y = -18, z = -28 }, center = { x = 16,  y = -18, z = -24 }, yaw = 0,
	  aliases = { "pyrite", "geode_pyrite" } },
	{ id = "emerald_grotto",     label = "Emerald Beryl Grotto",     short = "Emerald",       category = "mine", tab = 2, teleport = "emerald_grotto",
	  pos = { x = -36, y = -18, z = -76 }, center = { x = -40, y = -18, z = -76 }, yaw = math.pi / 2,
	  aliases = { "emerald", "geode_emerald" } },

	-- 5x5 Symmetry Continent: All 23 Worlds (Tab 3; Mystery Lab strictly "?")
	{ id = "mirror_plaza",       label = "Mirror Plaza",       short = "Mirror",      symbol = "m",    tier = 1, col = 1, row = 1, category = "world", tab = 3, teleport = "mirror_plaza",       pos = { x = 400,  y = 1, z = 400 } },
	{ id = "twofold_yard",       label = "Twofold Yard",       short = "Twofold",     symbol = "2",    tier = 1, col = 2, row = 1, category = "world", tab = 3, teleport = "twofold_yard",       pos = { x = 560,  y = 1, z = 400 } },
	{ id = "fourfold_tower",     label = "Fourfold Tower",     short = "Fourfold",    symbol = "4",    tier = 1, col = 3, row = 1, category = "world", tab = 3, teleport = "fourfold_tower",     pos = { x = 720,  y = 1, z = 400 } },
	{ id = "inversion_core",     label = "Inversion Core",     short = "Invers.",     symbol = "-1",   tier = 1, col = 4, row = 1, category = "world", tab = 3, teleport = "inversion_core",     pos = { x = 880,  y = 1, z = 400 } },
	{ id = "translation_hall",   label = "Translation Hall",   short = "Transl.",     symbol = "P1",   tier = 1, col = 5, row = 1, category = "world", tab = 3, teleport = "translation_hall",   pos = { x = 1040, y = 1, z = 400 } },

	{ id = "twin_mirrors",       label = "Twin Mirrors",       short = "Twin M.",     symbol = "mm2",  tier = 2, col = 1, row = 2, category = "world", tab = 3, teleport = "twin_mirrors",       pos = { x = 400,  y = 1, z = 560 } },
	{ id = "monoclinic_cube",    label = "Monoclinic Cube",    short = "Monocl.",     symbol = "2/m",  tier = 2, col = 2, row = 2, category = "world", tab = 3, teleport = "monoclinic_cube",    pos = { x = 560,  y = 1, z = 560 } },
	{ id = "square_court",       label = "Square Court",       short = "Square",      symbol = "4mm",  tier = 2, col = 3, row = 2, category = "world", tab = 3, teleport = "square_court",       pos = { x = 720,  y = 1, z = 560 } },
	{ id = "orthorhombic_cube",  label = "Orthorhombic Cube",  short = "Orthorh.",    symbol = "mmm",  tier = 2, col = 4, row = 2, category = "world", tab = 3, teleport = "orthorhombic_cube",  pos = { x = 880,  y = 1, z = 560 } },
	{ id = "diagonal_cube",      label = "Diagonal Cube",      short = "Diagonal",    symbol = "3",    tier = 3, col = 5, row = 2, category = "world", tab = 3, teleport = "diagonal_cube",      pos = { x = 1040, y = 1, z = 560 } },

	{ id = "rotoinversion_room", label = "Rotoinversion Room", short = "Rotoinv.",    symbol = "-4",   tier = 3, col = 1, row = 3, category = "world", tab = 3, teleport = "rotoinversion_room", pos = { x = 400,  y = 1, z = 720 } },
	{ id = "bar_three_room",     label = "Bar-Three Room",     short = "Bar-3",       symbol = "-3",   tier = 3, col = 2, row = 3, category = "world", tab = 3, teleport = "bar_three_room",     pos = { x = 560,  y = 1, z = 720 } },
	{ id = "kaleidoscope",       label = "Kaleidoscope",       short = "Kaleid.",     symbol = "m-3m", tier = 3, col = 3, row = 3, category = "world", tab = 3, teleport = "kaleidoscope",       pos = { x = 720,  y = 1, z = 720 } },
	{ id = "impossible_room",    label = "Impossible Room",    short = "Imposs.",     symbol = "1",    tier = 3, col = 4, row = 3, category = "world", tab = 3, teleport = "impossible_room",    pos = { x = 880,  y = 1, z = 720 } },
	{ id = "screw_hall",         label = "Screw Hall",         short = "Screw",       symbol = "P2_1", tier = 4, col = 5, row = 3, category = "world", tab = 3, teleport = "screw_hall",         pos = { x = 1040, y = 1, z = 720 } },

	{ id = "glide_hall",         label = "Glide Hall",         short = "Glide",       symbol = "Pa",   tier = 4, col = 1, row = 4, category = "world", tab = 3, teleport = "glide_hall",         pos = { x = 400,  y = 1, z = 880 } },
	{ id = "spiral_tower",       label = "Spiral Tower",       short = "Spiral",      symbol = "P4_1", tier = 4, col = 2, row = 4, category = "world", tab = 3, teleport = "spiral_tower",       pos = { x = 560,  y = 1, z = 880 } },
	{ id = "mystery_lab",        label = "Mystery Lab (?)",    short = "Mystery",     symbol = "?",    tier = 4, col = 3, row = 4, category = "world", tab = 3, teleport = "mystery_lab",        pos = { x = 720,  y = 1, z = 880 } },
	{ id = "free_lab",           label = "Free Lab",           short = "Free Lab",    symbol = "1",    tier = 4, col = 4, row = 4, category = "world", tab = 3, teleport = "free_lab",           pos = { x = 880,  y = 1, z = 880 } },
	{ id = "mirror_tiles",       label = "Mirror Tiles",       short = "Mir. T.",     symbol = "pmm",  tier = 4, col = 5, row = 4, category = "world", tab = 3, teleport = "mirror_tiles",       pos = { x = 1040, y = 1, z = 880 } },

	{ id = "glide_tiles",        label = "Glide Tiles",        short = "Glide T.",    symbol = "pgg",  tier = 4, col = 1, row = 5, category = "world", tab = 3, teleport = "glide_tiles",        pos = { x = 400,  y = 1, z = 1040 } },
	{ id = "pinwheel_tiles",     label = "Pinwheel Tiles",     short = "Pinwheel",    symbol = "p4",   tier = 4, col = 2, row = 5, category = "world", tab = 3, teleport = "pinwheel_tiles",     pos = { x = 560,  y = 1, z = 1040 } },
	{ id = "weave_tiles",        label = "Weave Tiles",        short = "Weave T.",    symbol = "p4g",  tier = 4, col = 3, row = 5, category = "world", tab = 3, teleport = "weave_tiles",        pos = { x = 720,  y = 1, z = 1040 } },

	-- 4 Tier Junction Plazas from mapgen_terrain.lua (Tab 3)
	{ id = "junction_sw", label = "SW Continent Junction (T1-2)", short = "SW", category = "junction", tab = 3, teleport = "junction_sw",
	  pos = { x = 480, y = 1, z = 480 }, tp_pos = { x = 480, y = 1, z = 477 }, yaw = 0, aliases = { "sw_junction", "sw_jct" } },
	{ id = "junction_se", label = "SE Continent Junction (T1-2)", short = "SE", category = "junction", tab = 3, teleport = "junction_se",
	  pos = { x = 800, y = 1, z = 480 }, tp_pos = { x = 800, y = 1, z = 477 }, yaw = 0, aliases = { "se_junction", "se_jct" } },
	{ id = "junction_nw", label = "NW Continent Junction (T3-4)", short = "NW", category = "junction", tab = 3, teleport = "junction_nw",
	  pos = { x = 480, y = 1, z = 800 }, tp_pos = { x = 480, y = 1, z = 797 }, yaw = 0, aliases = { "nw_junction", "nw_jct" } },
	{ id = "junction_ne", label = "NE Continent Junction (T3-4)", short = "NE", category = "junction", tab = 3, teleport = "junction_ne",
	  pos = { x = 800, y = 1, z = 800 }, tp_pos = { x = 800, y = 1, z = 797 }, yaw = 0, aliases = { "ne_junction", "ne_jct" } },
}

N.LANDMARK_BY_ID = {}
N.ALIASES = {}
N.BY_TAB = { [1] = {}, [2] = {}, [3] = {} }

for _, lm in ipairs(N.LANDMARKS) do
	N.LANDMARK_BY_ID[lm.id] = lm
	local list = N.BY_TAB[lm.tab]
	if list then list[#list + 1] = lm end
	if lm.aliases then
		for _, al in ipairs(lm.aliases) do
			N.ALIASES[al] = lm.id
		end
	end
end

--- Looks up a landmark by exact ID, alias, normalized token, prefix, or label substring.
function N.find_landmark(query)
	local q = trim_lower(query)
	if q == "" then return nil end
	local norm = q:gsub("[%s%-]+", "_")
	if N.LANDMARK_BY_ID[q] then return N.LANDMARK_BY_ID[q] end
	if N.LANDMARK_BY_ID[norm] then return N.LANDMARK_BY_ID[norm] end
	if N.ALIASES[q] then return N.LANDMARK_BY_ID[N.ALIASES[q]] end
	if N.ALIASES[norm] then return N.LANDMARK_BY_ID[N.ALIASES[norm]] end
	for _, lm in ipairs(N.LANDMARKS) do
		if lm.id:sub(1, #norm) == norm then return lm end
	end
	for _, lm in ipairs(N.LANDMARKS) do
		if lm.label:lower():find(q, 1, true) then return lm end
	end
	return nil
end

--- Finds the nearest named landmark to `pos`, respecting context:
--   - y <= -5: Underground Crystal Mine & 4 Giant Geode Caverns
--   - x >= 300 and z >= 300: 23 Symmetry Worlds & 4 Continent Junction Plazas
--   - otherwise: Surface Museum, Campus, Town (plus Continent if closer in distant wilds)
-- Optional `opts`: { exclude_id = ..., exclude_label = ... }.
function N.nearest_landmark(pos, opts)
	local px = tonumber(pos and pos.x) or 0
	local py = tonumber(pos and pos.y) or 1
	local pz = tonumber(pos and pos.z) or 0
	local ex_id = opts and opts.exclude_id or nil
	local ex_lbl = opts and opts.exclude_label or nil
	local want_mine = (py <= -5)
	local want_continent = (not want_mine) and (px >= 300 and pz >= 300)

	local best, best_d = nil, math.huge
	for _, lm in ipairs(N.LANDMARKS) do
		local ok = false
		if want_mine then
			ok = (lm.category == "mine")
		elseif want_continent then
			ok = (lm.category == "world" or lm.category == "junction")
		else
			ok = (lm.category ~= "mine")
		end
		if ok and lm.id ~= ex_id and lm.label ~= ex_lbl then
			local d = N.distance_3d({ x = px, y = py, z = pz }, lm.pos)
			if d < best_d then
				best, best_d = lm, d
			end
		end
	end
	if not best then best = N.LANDMARK_BY_ID.museum; best_d = N.distance_3d({ x = px, y = py, z = pz }, best.pos) end
	return {
		landmark = best,
		id = best.id,
		label = best.label,
		dist = best_d,
		bearing = N.bearing_label({ x = px, y = py, z = pz }, best.pos),
	}
end

--- Resolves specific room inside the Museum of Crystals and Symmetry (or Forecourt), or nil.
function N.museum_room_at(pos)
	local px = tonumber(pos and pos.x) or 0
	local py = tonumber(pos and pos.y) or 1
	local pz = tonumber(pos and pos.z) or 0
	if py <= -5 then return nil end
	if px >= -60 and px <= 60 and pz >= -50 and pz <= 90 then
		if pz <= -30 then
			if px < -21 then return "Workshop (Try-it Pad)" end
			if px > 21 then return "Visitor Information" end
			return "Museum Foyer"
		elseif pz <= -4 then
			return "Gallery 1 (Symmetry Gate)"
		elseif pz < 60 then
			if px <= -16 then return "Gallery 2 (History)" end
			return "Gallery 3 (Atomic Models)"
		else
			return "Portal Hall"
		end
	end
	if px >= -60 and px <= 60 and pz >= -67 and pz < -50 then
		return "Museum Forecourt"
	end
	return nil
end

--- Pure formatter for the 2-line Top-Center Navigation & Compass HUD.
-- Returns line1, line2, color2.
function N.format_compass_hud(pos, yaw_rad, zone_name, tracked_lm, nearest_info)
	local px = tonumber(pos and pos.x) or 0
	local py = tonumber(pos and pos.y) or 1
	local pz = tonumber(pos and pos.z) or 0
	local dir = N.compass_dir(yaw_rad)
	local place = (type(zone_name) == "string" and zone_name ~= "") and zone_name
		or N.museum_room_at(pos) or "Crystal World Wilds"
	local line1 = string.format("Facing %s  ·  %s  ·  (%d, %d, %d)",
		dir, place, math.floor(px + 0.5), math.floor(py + 0.5), math.floor(pz + 0.5))
	if tracked_lm then
		local b = N.bearing_label(pos, tracked_lm.pos)
		local line2 = string.format("Waypoint: %s — %s  (/track off)", tracked_lm.label, b)
		return line1, line2, COLOR_TRACK
	end
	local near = nearest_info or N.nearest_landmark(pos, { exclude_label = place })
	local line2 = string.format("Nearest: %s (%s)  ·  /map · /spawn · V minimap", near.label, near.bearing)
	return line1, line2, COLOR_IDLE
end

---------------------------------------------------------------------------- visual /map schematic formspec

local MAP_X, MAP_Y, MAP_W, MAP_H = 0.72, 2.98, 9.86, 7.88

local function add_map_rect(fs, bounds, x0, z0, x1, z1, color)
	local lx, by = N.map_coords(x0, z0, bounds, MAP_X, MAP_Y, MAP_W, MAP_H)
	local rx, ty = N.map_coords(x1, z1, bounds, MAP_X, MAP_Y, MAP_W, MAP_H)
	local w = math.max(0.06, rx - lx)
	local h = math.max(0.06, by - ty)
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", lx, ty, w, h, color)
end

local function add_map_pin_btn(fs, bounds, lm, x, z, bw, bh, bg, fg, caption, dx, dy)
	local px, py = N.map_coords(x, z, bounds, MAP_X, MAP_Y, MAP_W, MAP_H)
	px = px + (dx or 0)
	py = py + (dy or 0)
	local bx = math.max(MAP_X, math.min(MAP_X + MAP_W - bw, px - bw / 2))
	local by = math.max(MAP_Y, math.min(MAP_Y + MAP_H - bh, py - bh / 2))
	fs[#fs + 1] = "style[sel_" .. lm.id .. ";bgcolor=" .. bg .. ";textcolor=" .. fg .. "]"
	fs[#fs + 1] = string.format("button[%.2f,%.2f;%.2f,%.2f;sel_%s;%s]",
		bx, by, bw, bh, lm.id, N.formspec_escape(caption or lm.short))
end

local function add_player_and_waypoint_pins(fs, bounds, pos, tab, tracked_lm)
	-- Tracked waypoint glowing gold star if on this tab.
	if tracked_lm and tracked_lm.tab == tab then
		local tpos = tracked_lm.center or tracked_lm.pos
		local wx, wy = N.map_coords(tpos.x, tpos.z, bounds, MAP_X, MAP_Y, MAP_W, MAP_H)
		local sw, sh = 0.42, 0.38
		local sx = math.max(MAP_X, math.min(MAP_X + MAP_W - sw, wx - sw / 2))
		local sy = math.max(MAP_Y, math.min(MAP_Y + MAP_H - sh, wy - sh / 2))
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;#FFD87AFF]", sx - 0.04, sy - 0.04, sw + 0.08, sh + 0.08)
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;#5C3A08FF]", sx, sy, sw, sh)
		fs[#fs + 1] = string.format("hypertext[%.2f,%.2f;0.42,0.38;wp_star;<global size=13 color=#FFF3B0><center><b>★</b></center>]",
			sx, sy + 0.02)
	end
	-- Live player "YOU" marker.
	local px, py, clamped = N.map_coords(pos.x, pos.z, bounds, MAP_X, MAP_Y, MAP_W, MAP_H)
	local same_layer = (tab == 2 and pos.y <= -5) or (tab ~= 2 and pos.y > -5)
	if same_layer and not clamped then
		local pw, ph = 0.88, 0.38
		local bx = math.max(MAP_X, math.min(MAP_X + MAP_W - pw, px - pw / 2))
		local by = math.max(MAP_Y, math.min(MAP_Y + MAP_H - ph, py - ph / 2))
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;#FACC15FF]", bx - 0.05, by - 0.05, pw + 0.10, ph + 0.10)
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;#0F172AFF]", bx, by, pw, ph)
		fs[#fs + 1] = string.format("hypertext[%.2f,%.2f;%.2f,%.2f;you_pin;<global size=12 color=#FEF08A><center><b>YOU</b></center>]",
			bx, by + 0.04, pw, ph)
	else
		local msg = (tab == 2) and "You are on the surface (descend via Elevator or /goto geodes)"
			or (pos.y <= -5 and "You are underground in the Crystal Mine (see Tab 2)"
			or string.format("You are currently at (%d, %d, %d) — off this map",
				math.floor(pos.x + 0.5), math.floor(pos.y + 0.5), math.floor(pos.z + 0.5)))
		fs[#fs + 1] = "box[0.82,10.35;9.66,0.44;#1E293BE8]"
		fs[#fs + 1] = "hypertext[0.92,10.42;9.46,0.34;off_map;<global size=12 color=#FDE68A><center>"
			.. ht_escape(msg) .. "</center>]"
	end
end

-- Tab 1: Symmetry Town & Campus schematic zones (exact layout coordinates).
local TOWN_ZONES_DRAW = {
	-- Outer Town Districts
	{ -134, 143,  134, 228, "#292247FF" }, -- North Synchrotron Parklands
	{ -72,  148,  72,  226, "#4C3470FF" }, -- Synchrotron Storage Ring
	{ -28,  168,  28,  206, "#1E4B45FF" }, -- Synchrotron Courtyard
	{ -166, 40,   -129, 127, "#5E3830FF" }, -- Artisans' Quarter
	{ 129,  40,   166, 127, "#47376BFF" }, -- Crystal Bell Tower & Geode Park
	{ -166, -122, -129, -37, "#1D6655FF" }, -- Botanical Glasshouse
	{ 129,  -122, 166, -37, "#5C452CFF" }, -- Crystal Mine Headframe
	{ -140, -216, 140, -144, "#3B3228FF" }, -- Symmetry Town South Quarter
	{ -48,  -194, 48,  -148, "#6E522CFF" }, -- Symmetry Market Square
	{ -7,   -177, 7,   -163, "#C48E35FF" }, -- Octahedral Clock Tower
	{ -136, -142, 136, -130, "#1A7CA8FF" }, -- Crystal Canal
	{ -68,  -143, -60, -129, "#78859AFF" }, -- West Canal Bridge
	{ -5,   -143, 5,   -129, "#8E9DB5FF" }, -- Central Canal Bridge
	{ 60,   -143, 68,  -129, "#78859AFF" }, -- East Canal Bridge
	-- Four Campus Wings
	{ -66,  91,   66,  142, "#245463FF" }, -- North Crystal Promenade
	{ -128, -70,  -63, 90,  "#1C4A38FF" }, -- West Bravais Park
	{ -94,  -32,  -70, -8,  "#7D4E26FF" }, -- Cafe Lattice
	{ -118, 8,    -84, 42,  "#17633BFF" }, -- 2-Fold Hedge Maze
	{ -120, 54,   -72, 88,  "#344C78FF" }, -- Symmetry Amphitheatre
	{ 63,   -70,  128, 90,  "#1C4A38FF" }, -- East Campus Gardens
	{ 72,   -34,  108, 4,   "#6E4A26FF" }, -- Royal Library
	{ 74,   22,   114, 62,  "#2A6478FF" }, -- X-Ray Observatory
	{ -62,  -122, 62,  -68, "#1E5444FF" }, -- South Grand Symmetry Park
	{ -13,  -99,  13,  -81, "#1D7A99FF" }, -- Bragg Reflecting Pool
	-- Museum of Crystals and Symmetry
	{ -60,  -50,  60,  90,  "#283C66FF" }, -- Museum Outer Shell
	{ -58,  60,   58,  88,  "#375287FF" }, -- Portal Hall
	{ -58,  -48,  58,  -30, "#354A78FF" }, -- Foyer / Workshop / Info
}

local TOWN_MAP_PINS = {
	{ id = "synchrotron",  w = 2.25, h = 0.44, bg = "#5C3D8C" },
	{ id = "promenade",    w = 1.95, h = 0.40, bg = "#2B6A7D" },
	{ id = "portal_hall",  w = 2.25, h = 0.40, bg = "#3B5B99", dx = 1.58 },
	{ id = "museum",       w = 2.40, h = 0.44, bg = "#1F6E5C", dx = 1.68 },
	{ id = "park",         w = 2.10, h = 0.40, bg = "#246B55", dx = -1.55 },
	{ id = "market",       w = 2.10, h = 0.42, bg = "#8A6228", dx = -1.35, dy = -0.10 },
	{ id = "clocktower",   w = 2.25, h = 0.40, bg = "#A67624", dx = 1.40,  dy = 0.28 },
	{ id = "cafe",         w = 1.95, h = 0.40, bg = "#945B26", pin_x = -82,  pin_z = -16 },
	{ id = "amphitheatre", w = 1.65, h = 0.40, bg = "#3E5B94", pin_x = -96,  pin_z = 58 },
	{ id = "library",      w = 1.65, h = 0.40, bg = "#825828" },
	{ id = "observatory",  w = 2.25, h = 0.40, bg = "#2D778F" },
	{ id = "glasshouse",   w = 2.08, h = 0.40, bg = "#1F7A65" },
	{ id = "mine",         w = 1.95, h = 0.40, bg = "#785730" },
	{ id = "artisans",     w = 1.75, h = 0.40, bg = "#78453B", pin_x = -148, pin_z = 102 },
	{ id = "belltower",    w = 2.08, h = 0.40, bg = "#5A448A" },
}

-- Tab 2: Underground Crystal Mine tunnels & geode chambers (exact town_layout.lua coords).
local MINE_DRAW = {
	-- Timber-shored mine_rail drifts
	{ 92,  -78, 132, -74, "#756045FF" }, -- East Main Drift
	{ 22,  -78, 80,  -74, "#756045FF" }, -- Central Main Drift
	{ -26, -78, 10,  -74, "#756045FF" }, -- West Main Drift
	{ 84,  -70, 88,  -38, "#7D569CFF" }, -- Amethyst North Spur
	{ 84,  -90, 88,  -82, "#357B96FF" }, -- Fluorite South Spur
	{ 14,  -70, 18,  -38, "#947632FF" }, -- Pyrite North Spur
	-- Mine Hub & Crossroads
	{ 132, -84, 152, -68, "#3C5480FF" }, -- Underground Mine Hub
	{ 80,  -82, 92,  -70, "#435270FF" }, -- East Geode Crossroads
	{ 10,  -82, 22,  -70, "#435270FF" }, -- West Geode Crossroads
	-- 4 Giant Walk-In Crystal Geode Caverns
	{ 72,  -38, 100, -10, "#6E38A0FF" }, -- Amethyst Cathedral (cx=86, cz=-24)
	{ 72,  -115, 100, -89, "#1E7291FF" }, -- Fluorite Cube Vault (cx=86, cz=-102)
	{ 2,   -38, 30,  -10, "#8F6D1FFF" }, -- Pyrite Striation Chamber (cx=16, cz=-24)
	{ -54, -90, -26, -62, "#1A784FFF" }, -- Emerald Beryl Grotto (cx=-40, cz=-76)
}

local MINE_MAP_PINS = {
	{ id = "geodes",             w = 1.90, h = 0.52, bg = "#3B5B94" },
	{ id = "amethyst_cathedral", w = 2.10, h = 0.52, bg = "#7C3FB8" },
	{ id = "fluorite_vault",     w = 2.00, h = 0.52, bg = "#2181A3" },
	{ id = "pyrite_chamber",     w = 1.95, h = 0.52, bg = "#A67E22" },
	{ id = "emerald_grotto",     w = 1.95, h = 0.52, bg = "#1F8C5D" },
}

local TIER_BG = {
	[1] = "#1E5C6E",
	[2] = "#2B508A",
	[3] = "#5B388A",
	[4] = "#1F694E",
}

local function draw_continent_schematic(fs, bounds, tier, selected_id, is_locked_fn)
	-- Connecting Crystal Avenues along the 5x5 grid (X, Z in {400, 560, 720, 880, 1040}).
	local coords = { 400, 560, 720, 880, 1040 }
	for row = 1, 5 do
		local max_col = (row == 5) and 3 or 5
		if max_col > 1 then
			add_map_rect(fs, bounds, coords[1], coords[row] - 6, coords[max_col], coords[row] + 6, "#334F69FF")
		end
	end
	for col = 1, 5 do
		local max_row = (col <= 3) and 5 or 4
		if max_row > 1 then
			add_map_rect(fs, bounds, coords[col] - 6, coords[1], coords[col] + 6, coords[max_row], "#334F69FF")
		end
	end
	-- 4 Tier Junction Plazas at (480/800, 480/800).
	for _, jid in ipairs({ "junction_sw", "junction_se", "junction_nw", "junction_ne" }) do
		local jm = N.LANDMARK_BY_ID[jid]
		local is_sel = (selected_id == jid)
		local bg = is_sel and "#B57D1E" or "#6B4E1B"
		add_map_pin_btn(fs, bounds, jm, jm.pos.x, jm.pos.z, 0.78, 0.36, bg, "#FFF4CC", jm.short)
		fs[#fs + 1] = "tooltip[sel_" .. jm.id .. ";" .. N.formspec_escape(jm.label) .. "]"
	end
	-- All 23 Symmetry Worlds plotted cleanly by (cx, cz).
	for _, lm in ipairs(N.BY_TAB[3]) do
		if lm.category == "world" then
			local open = not (is_locked_fn and is_locked_fn(lm) or ((lm.tier or 0) > tier))
			local is_sel = (selected_id == lm.id)
			local bg = is_sel and "#9C6919" or (open and (TIER_BG[lm.tier] or "#244862") or "#1E2536")
			local fg = is_sel and "#FFFCE0" or (open and "#F2F8FF" or "#7C8AA3")
			local cap = open and (lm.short .. "\n" .. lm.symbol) or (lm.short .. "\nT" .. lm.tier .. " Lock")
			add_map_pin_btn(fs, bounds, lm, lm.pos.x, lm.pos.z, 1.74, 0.78, bg, fg, cap)
		end
	end
end

--- Pure formspec builder for the 3-tab interactive visual World Map (`crystalminer:world_map`).
-- `state`: { pos = {x,y,z}, yaw = rad, tab = 1|2|3, tier = 0..4, tracked_id = id|nil,
--            selected_id = id|nil, zone = str|nil, notice = str|nil, scroll = num|nil,
--            is_unlocked = fn(lm)|nil }
function N.map_formspec(state)
	local st = type(state) == "table" and state or {}
	local pos = type(st.pos) == "table" and st.pos or { x = 0, y = 1, z = -44 }
	local yaw = tonumber(st.yaw) or 0
	local tab = math.max(1, math.min(3, math.floor(tonumber(st.tab) or N.default_tab(pos))))
	local tier = math.max(0, math.floor(tonumber(st.tier) or 0))
	local bounds = N.MAP_BOUNDS[tab]
	local tracked_lm = st.tracked_id and N.LANDMARK_BY_ID[st.tracked_id] or nil
	local tab_list = N.BY_TAB[tab] or {}
	local function is_world_locked(lm)
		if not lm or lm.category ~= "world" then return false end
		if type(st.is_unlocked) == "function" then return not st.is_unlocked(lm) end
		return (lm.tier or 0) > tier
	end

	-- Resolve focused landmark for the right-hand info card.
	local sel_lm = st.selected_id and N.LANDMARK_BY_ID[st.selected_id] or nil
	if not sel_lm or sel_lm.tab ~= tab then
		if tracked_lm and tracked_lm.tab == tab then
			sel_lm = tracked_lm
		else
			sel_lm = tab_list[1] or N.LANDMARK_BY_ID.museum
		end
	end

	local zone_str = (type(st.zone) == "string" and st.zone ~= "") and st.zone
		or N.museum_room_at(pos) or "Crystal World"
	local dir = N.compass_dir(yaw)
	local track_txt = tracked_lm
		and ("  ·  <style color=#FFD87A><b>★ " .. ht_escape(tracked_lm.label) .. "</b> ("
			.. ht_escape(N.bearing_label(pos, tracked_lm.pos)) .. ")</style>")
		or "  ·  <style color=" .. UI.MUTED .. ">Track any landmark for a 3D gold beacon</style>"

	local sub_ht = string.format("<b>%s</b> · %s (%d,%d,%d)  ·  <b>Tier %d</b>",
		dir, ht_escape(zone_str), math.floor(pos.x + 0.5), math.floor(pos.y + 0.5), math.floor(pos.z + 0.5), tier)
		.. track_txt

	local fs = {
		UI.preamble(18.2, 11.8),
		UI.header(18.2, "crystalminer World Map & Navigator", sub_ht, {
			title_color = UI.TITLE, sub_raw = true, close_name = "close",
			reserve_right = tracked_lm and 3.35 or 0,
		}),
		UI.style_danger("clear_wp"),
		UI.style_primary("top_foyer,go_foyer"),
		UI.style_accent("go_mine,card_track"),
	}
	if tracked_lm then
		fs[#fs + 1] = "button[12.40,0.55;3.20,0.75;clear_wp;Clear Waypoint]"
	end

	-- 3 Map Tab buttons + top Back to Museum Foyer
	local tabs = {
		{ 1, 0.35, 4.40, "1. Town & Campus" },
		{ 2, 4.90, 4.40, "2. Underground Mine" },
		{ 3, 9.45, 4.95, "3. Symmetry Continent (23)" },
	}
	for _, t in ipairs(tabs) do
		if t[1] == tab then
			fs[#fs + 1] = UI.style_primary("tab_" .. t[1])
		end
		fs[#fs + 1] = string.format("button[%.2f,1.65;%.2f,0.66;tab_%d;%s]",
			t[2], t[3], t[1], N.formspec_escape(t[4]))
	end
	fs[#fs + 1] = "button[14.55,1.65;3.30,0.66;top_foyer;Back to Museum]"

	-- Left Visual Schematic Map Canvas
	fs[#fs + 1] = "box[0.35,2.45;10.65,9.00;" .. UI.PANEL .. "]"
	fs[#fs + 1] = "hypertext[0.52,2.53;10.30,0.34;map_hdr;<global size=13 color=" .. UI.MUTED .. ">"
		.. "<style color=" .. UI.TEXT .. "><b>" .. ht_escape(bounds.title) .. "</b></style>"
		.. "   ·   <style color=#FEF08A><b>YOU</b></style> = live position"
		.. "   ·   <style color=#FFD87A><b>★</b></style> = tracked 3D waypoint]"
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", MAP_X, MAP_Y, MAP_W, MAP_H, UI.WELL)
	fs[#fs + 1] = "label[5.54,2.83;N]"
	fs[#fs + 1] = "label[5.54,11.12;S]"
	fs[#fs + 1] = "label[0.44,6.92;W]"
	fs[#fs + 1] = "label[10.70,6.92;E]"

	if tab == 1 then
		for _, r in ipairs(TOWN_ZONES_DRAW) do
			add_map_rect(fs, bounds, r[1], r[2], r[3], r[4], r[5])
		end
		for _, pin in ipairs(TOWN_MAP_PINS) do
			local lm = N.LANDMARK_BY_ID[pin.id]
			if lm then
				local is_sel = (sel_lm and sel_lm.id == lm.id)
				local bg = is_sel and UI.BTN_ACCENT or pin.bg
				add_map_pin_btn(fs, bounds, lm, pin.pin_x or lm.pos.x, pin.pin_z or lm.pos.z, pin.w, pin.h, bg, UI.BTN_TEXT, lm.short, pin.dx, pin.dy)
			end
		end
	elseif tab == 2 then
		for _, r in ipairs(MINE_DRAW) do
			add_map_rect(fs, bounds, r[1], r[2], r[3], r[4], r[5])
		end
		for _, pin in ipairs(MINE_MAP_PINS) do
			local lm = N.LANDMARK_BY_ID[pin.id]
			if lm then
				local p = lm.center or lm.pos
				local is_sel = (sel_lm and sel_lm.id == lm.id)
				local bg = is_sel and UI.BTN_ACCENT or pin.bg
				add_map_pin_btn(fs, bounds, lm, p.x, p.z, pin.w, pin.h, bg, UI.BTN_TEXT, lm.short)
			end
		end
	else
		draw_continent_schematic(fs, bounds, tier, sel_lm and sel_lm.id or nil, is_world_locked)
	end

	add_player_and_waypoint_pins(fs, bounds, pos, tab, tracked_lm)

	-- Right Panel: Quick Jump & Track
	fs[#fs + 1] = "box[11.20,2.45;6.65,9.00;" .. UI.PANEL .. "]"
	if tab == 2 then
		fs[#fs + 1] = "button[11.35,2.58;3.55,0.64;go_mine;Elevator to Surface]"
		fs[#fs + 1] = "button[15.02,2.58;2.70,0.64;go_foyer;Back to Museum]"
	else
		fs[#fs + 1] = "button[11.35,2.58;6.37,0.64;go_foyer;Back to Museum Foyer (/home)]"
	end

	-- Selected landmark summary + notice card
	fs[#fs + 1] = "box[11.35,3.32;6.37,1.62;" .. UI.CARD_DARK .. "]"
	local sel_locked = is_world_locked(sel_lm)
	local sel_extra = sel_lm.symbol
		and ht_escape("  [" .. sel_lm.symbol .. ", Tier " .. tostring(sel_lm.tier or 0)
			.. (sel_locked and ", Locked" or "") .. "]")
		or ""
	local sel_info = "<global size=13 color=" .. UI.TEXT .. ">"
		.. "<style size=14 color=" .. UI.ACCENT.teal .. "><b>" .. ht_escape(sel_lm.label) .. "</b></style>" .. sel_extra .. "\n"
		.. string.format("Coords: (%d, %d, %d)  ·  %s",
			sel_lm.pos.x, sel_lm.pos.y, sel_lm.pos.z, ht_escape(N.bearing_label(pos, sel_lm.pos)))
	if type(st.notice) == "string" and st.notice ~= "" then
		sel_info = sel_info .. "\n<style size=12 color=" .. UI.WARN_TEXT .. ">" .. ht_escape(st.notice) .. "</style>"
	end
	fs[#fs + 1] = "hypertext[11.50,3.40;6.08,0.96;sel_card;" .. sel_info .. "]"
	fs[#fs + 1] = "button[11.50,4.40;3.12,0.46;card_track;★ Track Waypoint]"
	if sel_locked then
		fs[#fs + 1] = UI.style_disabled("card_go")
		fs[#fs + 1] = "button[14.76,4.40;2.80,0.46;card_go;Locked (T" .. tostring(sel_lm.tier) .. ")]"
	else
		fs[#fs + 1] = UI.style_primary("card_go")
		fs[#fs + 1] = "button[14.76,4.40;2.80,0.46;card_go;Go There Now]"
	end

	-- Scrollable Quick Jump & Track list for all landmarks on this tab
	fs[#fs + 1] = "label[11.38,5.12;Quick Jump & Track (" .. #tab_list .. " places):]"
	local view_h = 5.98
	local row_h = 0.78
	local rows_fs = {}
	for i, lm in ipairs(tab_list) do
		local ry = (i - 1) * row_h
		local is_trk = (tracked_lm and tracked_lm.id == lm.id)
		local is_sel = (sel_lm and sel_lm.id == lm.id)
		local is_locked = is_world_locked(lm)
		local rbg = is_trk and UI.CARD_WARN or (is_sel and UI.CARD_USER or UI.CARD_DARK)
		rows_fs[#rows_fs + 1] = string.format("box[0,%.2f;6.04,0.70;%s]", ry, rbg)
		local subtitle
		if lm.category == "world" then
			subtitle = string.format("[%s · T%d%s] · %s",
				lm.symbol or "?", lm.tier or 0, is_locked and " Lock" or "", N.bearing_label(pos, lm.pos))
		else
			subtitle = N.bearing_label(pos, lm.pos)
		end
		local title_col = is_trk and "#FFD87A" or (is_locked and UI.MUTED or UI.TEXT)
		rows_fs[#rows_fs + 1] = string.format(
			"hypertext[0.10,%.2f;3.44,0.62;rl_%d;<global size=12 color=%s><style size=13 color=%s><b>%s</b></style>\n%s]",
			ry + 0.05, i, UI.MUTED, title_col, ht_escape(lm.label), ht_escape(subtitle))
		if is_trk then
			rows_fs[#rows_fs + 1] = UI.style_accent("track_" .. lm.id)
		else
			rows_fs[#rows_fs + 1] = UI.style_secondary("track_" .. lm.id)
		end
		rows_fs[#rows_fs + 1] = string.format("button[3.60,%.2f;1.28,0.52;track_%s;%s]",
			ry + 0.09, lm.id, is_trk and "★ On" or "Track")
		if is_locked then
			rows_fs[#rows_fs + 1] = UI.style_disabled("go_" .. lm.id)
			rows_fs[#rows_fs + 1] = string.format("button[4.94,%.2f;1.00,0.52;go_%s;T%d]",
				ry + 0.09, lm.id, lm.tier or 0)
		else
			rows_fs[#rows_fs + 1] = UI.style_primary("go_" .. lm.id)
			rows_fs[#rows_fs + 1] = string.format("button[4.94,%.2f;1.00,0.52;go_%s;Go]",
				ry + 0.09, lm.id)
		end
	end
	local content_h = #tab_list * row_h
	local scroll_max = math.max(0, math.ceil((content_h - view_h) * 10))
	local scroll_val = math.max(0, math.min(scroll_max, math.floor(tonumber(st.scroll) or 0)))
	fs[#fs + 1] = string.format("scroll_container[11.32,5.32;6.12,%.2f;nav_scroll;vertical;0.1]", view_h)
	fs[#fs + 1] = table.concat(rows_fs)
	fs[#fs + 1] = "scroll_container_end[]"
	fs[#fs + 1] = string.format("scrollbaroptions[min=0;max=%d;smallstep=6;largestep=%d;thumbsize=%d]",
		scroll_max, math.floor(view_h * 10), math.max(10, math.floor(view_h * 10)))
	fs[#fs + 1] = string.format("scrollbar[17.50,5.32;0.28,%.2f;vertical;nav_scroll;%d]", view_h, scroll_val)

	return table.concat(fs)
end

---------------------------------------------------------------------------- Luanti runtime bindings

local bound_targets = setmetatable({}, { __mode = "k" })

--- Attaches native minimap, top-center compass HUD, 3D waypoint tracker, /map, /track,
-- /minimap, /compass, /home, and geode/junction teleports to Luanti `core` + `cm`.
-- Idempotent and safe for both live Luanti 5.18.1 and mocked unit tests.
function N.bind(engine_core, cm_table)
	if not engine_core or not cm_table then return N end
	cm_table.navigation = N
	if bound_targets[cm_table] then return N end
	bound_targets[cm_table] = true

	local nav_state = {} -- name -> state table

	local function player_name_of(p)
		if type(p) == "string" then return p end
		if p and p.is_player and not p:is_player() then return nil end
		if p and p.get_player_name then return p:get_player_name() end
		return nil
	end

	local function resolve_player(p_or_name)
		if type(p_or_name) == "table" or type(p_or_name) == "userdata" then
			return p_or_name, player_name_of(p_or_name)
		end
		if type(p_or_name) == "string" and engine_core.get_player_by_name then
			return engine_core.get_player_by_name(p_or_name), p_or_name
		end
		return nil, nil
	end

	local function say(name, text, colour)
		if cm_table.say then
			cm_table.say(name, text, colour)
		elseif engine_core.chat_send_player then
			engine_core.chat_send_player(name, text)
		end
	end

	local function play_sound(sound_name, name)
		if cm_table.sound then cm_table.sound(sound_name, name) end
	end

	local function is_protected_dialog(form_or_name)
		return N.is_protected_dialog(form_or_name, cm_table.window_open)
	end
	cm_table.is_protected_dialog = cm_table.is_protected_dialog or is_protected_dialog

	local function can_open_map(name)
		if cm_table.is_protected_dialog(name) then
			say(name, "Finish your active quiz, test, clue, or prediction first.", "#FFFF60")
			return false
		end
		return true
	end

	local function get_state(name)
		local st = nav_state[name]
		if not st then
			st = {
				compass_on = true,
				minimap_mode = "on",
				minimap_auto = true,
				minimap_underground = false,
				tracked = nil,
				wp_hud_id = nil,
				hud1 = nil,
				hud2 = nil,
				line1 = nil,
				line2 = nil,
				color2 = nil,
				offset_y1 = nil,
				map_tab = nil,
				map_sel = nil,
				map_notice = nil,
				map_scroll = 0,
				last_rx = nil,
				last_ry = nil,
				last_rz = nil,
				last_dir = nil,
				last_tracked = nil,
				last_minimap = nil,
			}
			nav_state[name] = st
		end
		return st
	end

	local function get_yaw(player)
		if player and player.get_look_horizontal then
			local y = player:get_look_horizontal()
			if type(y) == "number" then return y end
		end
		if player and player.get_look_dir then
			local d = player:get_look_dir()
			if d and type(d.x) == "number" and type(d.z) == "number" then
				return math.atan2(-d.x, d.z)
			end
		end
		return 0
	end

	local function place_label(pos)
		if cm_table.region_near then
			local live = cm_table.region_near(pos)
			if live and live.area and live.area.name then
				return live.area.id == "mystery_lab" and "Mystery Lab (?)" or live.area.name
			end
		end
		local room = N.museum_room_at(pos)
		if room then return room end
		if cm_table.zone_at then
			local z = cm_table.zone_at(pos)
			if z and z.name then return z.name end
		end
		return "Crystal World Wilds"
	end

	local function remove_compass_hud(player, st)
		if not st then return end
		if player and player.hud_remove then
			if st.hud1 then player:hud_remove(st.hud1) end
			if st.hud2 then player:hud_remove(st.hud2) end
		end
		st.hud1, st.hud2, st.line1, st.line2, st.color2, st.offset_y1 = nil, nil, nil, nil, nil, nil
		st.last_rx = nil
	end

	local function update_compass_hud(player)
		local name = player_name_of(player)
		if not name then return end
		local st = get_state(name)
		if not st.compass_on then
			remove_compass_hud(player, st)
			return
		end
		if not player.hud_add or not player.hud_change then return end
		local pos = player:get_pos()
		if not pos then return end
		local yaw = get_yaw(player)
		local rx = math.floor(pos.x + 0.5)
		local ry = math.floor(pos.y + 0.5)
		local rz = math.floor(pos.z + 0.5)
		local dir = N.compass_dir(yaw)
		local tracked_id = st.tracked and st.tracked.id or ""
		if st.hud1 and st.hud2
			and st.last_rx == rx and st.last_ry == ry and st.last_rz == rz
			and st.last_dir == dir and st.last_tracked == tracked_id
			and st.last_minimap == st.minimap_mode then
			return
		end
		st.last_rx, st.last_ry, st.last_rz = rx, ry, rz
		st.last_dir, st.last_tracked, st.last_minimap = dir, tracked_id, st.minimap_mode
		local zone = place_label(pos)
		local line1, line2, color2 = N.format_compass_hud(pos, yaw, zone, st.tracked)
		local off1, off2 = N.compass_offsets(st.minimap_mode)
		if not st.hud1 then
			st.hud1 = player:hud_add({
				hud_elem_type = "text", type = "text",
				position = { x = N.COMPASS_POS.x, y = N.COMPASS_POS.y },
				alignment = { x = N.COMPASS_ALIGN.x, y = N.COMPASS_ALIGN.y },
				offset = off1, number = COLOR_LINE1, z_index = 30,
				text = line1,
			})
			st.line1 = line1
			st.offset_y1 = off1.y
		else
			if st.line1 ~= line1 then
				player:hud_change(st.hud1, "text", line1)
				st.line1 = line1
			end
			if st.offset_y1 ~= off1.y then
				player:hud_change(st.hud1, "offset", off1)
			end
		end
		if not st.hud2 then
			st.hud2 = player:hud_add({
				hud_elem_type = "text", type = "text",
				position = { x = N.COMPASS_POS.x, y = N.COMPASS_POS.y },
				alignment = { x = N.COMPASS_ALIGN.x, y = N.COMPASS_ALIGN.y },
				offset = off2, number = color2, z_index = 30,
				text = line2,
			})
			st.line2 = line2
			st.color2 = color2
			st.offset_y1 = off1.y
		else
			if st.line2 ~= line2 then
				player:hud_change(st.hud2, "text", line2)
				st.line2 = line2
			end
			if st.color2 ~= color2 then
				player:hud_change(st.hud2, "number", color2)
				st.color2 = color2
			end
			if st.offset_y1 ~= off1.y then
				player:hud_change(st.hud2, "offset", off2)
			end
		end
		st.offset_y1 = off1.y
	end

	local function apply_minimap(player, mode_name)
		local name = player_name_of(player)
		if not name then return false, "Player not found." end
		local key = trim_lower(mode_name)
		local idx = N.MINIMAP_INDEX[key]
		if idx == nil then
			return false, "Usage: /minimap [on|wide|radar|off] (or press V to cycle modes)"
		end
		local st = get_state(name)
		st.minimap_mode = (key == "surface") and "on" or key
		st.minimap_auto = (st.minimap_mode == "on")
		st.minimap_underground = (st.minimap_mode == "radar")
		if player.hud_set_flags then
			player:hud_set_flags({ healthbar = false, breathbar = false, minimap = true, minimap_radar = true })
		end
		if player.set_minimap_modes then
			player:set_minimap_modes(N.MINIMAP_MODES, idx)
		end
		update_compass_hud(player)
		local chosen = N.MINIMAP_MODES[idx + 1]
		return true, "Minimap: " .. (chosen and chosen.label or st.minimap_mode) .. " (press V anytime to cycle)."
	end

	local function clear_waypoint(player_or_name, silent)
		local player, name = resolve_player(player_or_name)
		if not name then return false, "Not in game." end
		local st = get_state(name)
		local had = st.tracked ~= nil
		if st.wp_hud_id and player and player.hud_remove then
			player:hud_remove(st.wp_hud_id)
		end
		st.tracked = nil
		st.wp_hud_id = nil
		if player then update_compass_hud(player) end
		if not silent and had then
			return true, "Waypoint cleared."
		end
		return true, had and "Waypoint cleared." or "No active waypoint."
	end

	local function track_waypoint(player_or_name, landmark_id)
		local player, name = resolve_player(player_or_name)
		if not player or not name then return false, "Not in game." end
		local q = trim_lower(landmark_id)
		if q == "" or q == "off" or q == "clear" or q == "none" or q == "stop" then
			return clear_waypoint(player, false)
		end
		local lm = N.find_landmark(q)
		if not lm then
			return false, "I couldn't find a landmark called '" .. tostring(landmark_id) .. "'. Type /map to browse all places."
		end
		local st = get_state(name)
		if st.wp_hud_id and player.hud_remove then
			player:hud_remove(st.wp_hud_id)
			st.wp_hud_id = nil
		end
		st.tracked = lm
		local ground = cm_table.GROUND_Y or 0
		if player.hud_add then
			st.wp_hud_id = player:hud_add({
				hud_elem_type = "waypoint", type = "waypoint",
				name = "★ " .. lm.label,
				text = " m",
				number = COLOR_TRACK,
				precision = 1,
				world_pos = { x = lm.pos.x, y = ground + lm.pos.y + 1.5, z = lm.pos.z },
			})
		end
		update_compass_hud(player)
		local pos = player:get_pos() or { x = 0, y = 1, z = -44 }
		return true, "Tracking " .. lm.label .. " (" .. N.bearing_label(pos, lm.pos)
			.. "). Follow the gold 3D marker or type /track off."
	end

	local function is_world_locked(name, lm)
		if not lm or lm.category ~= "world" then return false end
		if type(cm_table.unlocked) == "function" and type(cm_table.live_by_id) == "function" then
			local live = cm_table.live_by_id(lm.id)
			if live then return not cm_table.unlocked(name, live) end
		end
		local tier = (cm_table.progress and cm_table.progress(name) and cm_table.progress(name).tier) or 0
		return (lm.tier or 0) > tier
	end

	local function step_player(player)
		local name = player_name_of(player)
		if not name then return end
		local st = get_state(name)
		local pos = player:get_pos()
		if not pos then return end
		local ground = cm_table.GROUND_Y or 0
		local rel_y = pos.y - ground

		-- 1. Check 3D waypoint auto-arrival within 8 blocks (or inside the tracked Symmetry World / arrival plaza).
		if st.tracked then
			local target = { x = st.tracked.pos.x, y = ground + st.tracked.pos.y, z = st.tracked.pos.z }
			local arrived = N.distance_3d(pos, target) <= N.ARRIVAL_RADIUS
			if not arrived and st.tracked.category == "world" then
				local near_live = cm_table.region_near and cm_table.region_near(pos) or nil
				if near_live and near_live.area and near_live.area.id == st.tracked.id then
					arrived = true
				elseif cm_table.live_by_id and cm_table.D and cm_table.D.plaza then
					local tlive = cm_table.live_by_id(st.tracked.id)
					local arrive = tlive and tlive.region and cm_table.D.plaza(tlive.region).arrive or nil
					if arrive and N.distance_3d(pos, { x = arrive.x, y = ground + 1, z = arrive.z }) <= N.ARRIVAL_RADIUS then
						arrived = true
					end
				end
			end
			if arrived then
				local arrived_label = st.tracked.label
				clear_waypoint(player, true)
				play_sound("crystalminer_right", name)
				say(name, "Arrived at " .. arrived_label .. "!", "#60FF60")
			end
		end

		-- 2. Smart automatic surface <-> underground radar switch (respects manual /minimap off/wide/radar).
		if st.minimap_auto and player.set_minimap_modes then
			local underground = (rel_y <= -5)
			if underground and not st.minimap_underground then
				st.minimap_underground = true
				player:set_minimap_modes(N.MINIMAP_MODES, N.MINIMAP_INDEX.radar)
			elseif not underground and st.minimap_underground then
				st.minimap_underground = false
				player:set_minimap_modes(N.MINIMAP_MODES, N.MINIMAP_INDEX.on)
			end
		end

		-- 3. Update top-center Navigation & Compass HUD (packet-diffed).
		update_compass_hud(player)
	end

	local function open_map(name, tab, notice)
		local player = engine_core.get_player_by_name and engine_core.get_player_by_name(name) or nil
		if not player then return false, "Not in game." end
		if not can_open_map(name) then return false, "Protected dialog active." end
		local st = get_state(name)
		local pos = player:get_pos() or { x = 0, y = 1, z = -44 }
		if type(tab) == "number" and tab >= 1 and tab <= 3 then
			st.map_tab = tab
		elseif not st.map_tab then
			st.map_tab = N.default_tab(pos)
		end
		if notice ~= nil then st.map_notice = notice end
		local tier = (cm_table.progress and cm_table.progress(name) and cm_table.progress(name).tier) or 0
		local fs = N.map_formspec({
			pos = pos,
			yaw = get_yaw(player),
			tab = st.map_tab,
			tier = tier,
			tracked_id = st.tracked and st.tracked.id or nil,
			selected_id = st.map_sel,
			zone = place_label(pos),
			notice = st.map_notice,
			scroll = st.map_scroll or 0,
			is_unlocked = function(lm) return not is_world_locked(name, lm) end,
		})
		engine_core.show_formspec(name, N.MAP_FORM, fs)
		return true
	end

	-- Expose runtime API on both N and cm_table.
	N.track = track_waypoint
	N.clear_waypoint = clear_waypoint
	N.set_minimap_mode = apply_minimap
	N.step_player = step_player
	N.open_map = open_map
	N.get_state = function(name) return nav_state[name] end

	cm_table.track_waypoint = track_waypoint
	cm_table.clear_waypoint = clear_waypoint
	cm_table.set_minimap_mode = apply_minimap
	cm_table.nav_step_player = step_player
	cm_table.open_map = open_map
	cm_table.set_compass_enabled = function(name, on)
		local player = engine_core.get_player_by_name and engine_core.get_player_by_name(name) or nil
		local st = get_state(name)
		st.compass_on = (on == true)
		if player then update_compass_hud(player) end
		return true
	end

	-- Extra /goto & /map teleport destinations: 4 Giant Geode Caverns, 4 Continent Junctions, and "museum" alias.
	if type(cm_table.on_teleport) == "table" then
		table.insert(cm_table.on_teleport, function(name, id, player)
			if id == "museum" then
				local spawn = cm_table.SPAWN or { x = 0, y = 1, z = -44 }
				player:set_pos({ x = spawn.x, y = spawn.y, z = spawn.z })
				player:set_look_horizontal(0)
				player:set_look_vertical(0)
				return true
			end
			local lm = N.LANDMARK_BY_ID[id]
			if lm and (lm.category == "mine" or lm.category == "junction") and id ~= "geodes" then
				local p = lm.tp_pos or lm.pos
				local ground = cm_table.GROUND_Y or 0
				local target = { x = p.x, y = ground + p.y, z = p.z }
				if engine_core.load_area then
					engine_core.load_area({ x = target.x - 4, y = target.y - 2, z = target.z - 4 },
						{ x = target.x + 4, y = target.y + 4, z = target.z + 4 })
				end
				player:set_pos(target)
				if player.set_look_horizontal then player:set_look_horizontal(lm.yaw or 0) end
				if player.set_look_vertical then player:set_look_vertical(0) end
				return true
			end
			return false
		end)
	end

	-- On join: enable native Luanti minimap & radar, configure 4 modes (Surface 2D active), show Compass HUD.
	if engine_core.register_on_joinplayer then
		engine_core.register_on_joinplayer(function(player)
			local name = player_name_of(player)
			if not name then return end
			local st = get_state(name)
			st.compass_on = true
			st.minimap_mode = "on"
			st.minimap_auto = true
			st.minimap_underground = false
			if player.hud_set_flags then
				player:hud_set_flags({ healthbar = false, breathbar = false, minimap = true, minimap_radar = true })
			end
			if player.set_minimap_modes then
				player:set_minimap_modes(N.MINIMAP_MODES, N.MINIMAP_INDEX.on)
			end
			update_compass_hud(player)
		end)
	end

	-- 0.5s navigation globalstep: waypoint arrival, underground radar auto-switch, and diffed compass HUD.
	if engine_core.register_globalstep then
		local nav_timer = 0
		engine_core.register_globalstep(function(dtime)
			nav_timer = nav_timer + (tonumber(dtime) or 0)
			if nav_timer < 0.5 then return end
			nav_timer = 0
			for _, player in ipairs(engine_core.get_connected_players and engine_core.get_connected_players() or {}) do
				step_player(player)
			end
		end)
	end

	-- Formspec interaction for crystalminer:world_map.
	if engine_core.register_on_player_receive_fields then
		engine_core.register_on_player_receive_fields(function(player, formname, fields)
			if formname ~= N.MAP_FORM then return false end
			local name = player_name_of(player)
			if not name then return true end
			if type(fields) ~= "table" or fields.quit then
				local st = nav_state[name]
				if st then st.map_notice = nil; st.map_tab = nil; st.map_scroll = 0 end
				return true
			end
			if not can_open_map(name) then return true end
			local st = get_state(name)

			if fields.nav_scroll then
				local ev
				if engine_core.explode_scrollbar_event then
					ev = engine_core.explode_scrollbar_event(fields.nav_scroll)
				else
					local etype, eval = tostring(fields.nav_scroll):match("^([^:]+):(%-?%d+)$")
					if etype then ev = { type = etype, value = tonumber(eval) } end
				end
				if ev and type(ev.value) == "number" then
					st.map_scroll = math.max(0, math.floor(ev.value))
				end
			end

			for i = 1, 3 do
				if fields["tab_" .. i] then
					st.map_notice = nil
					st.map_sel = nil
					st.map_scroll = 0
					open_map(name, i)
					return true
				end
			end

			if fields.clear_wp then
				clear_waypoint(player, true)
				open_map(name, st.map_tab, "3D waypoint cleared.")
				return true
			end

			if fields.go_foyer or fields.top_foyer or fields.go_home then
				st.map_notice = nil
				st.map_tab = nil
				st.map_scroll = 0
				if engine_core.close_formspec then engine_core.close_formspec(name, N.MAP_FORM) end
				if cm_table.teleport then cm_table.teleport(name, "foyer") end
				return true
			end

			local function current_sel_landmark()
				local tab = st.map_tab or N.default_tab(player:get_pos() or { x = 0, y = 1, z = -44 })
				local lm = st.map_sel and N.LANDMARK_BY_ID[st.map_sel] or nil
				if lm and lm.tab == tab then return lm end
				if st.tracked and st.tracked.tab == tab then return st.tracked end
				return (N.BY_TAB[tab] and N.BY_TAB[tab][1]) or N.LANDMARK_BY_ID.museum
			end

			if fields.card_track then
				local lm = current_sel_landmark()
				st.map_sel = lm.id
				local _, msg = track_waypoint(player, lm.id)
				play_sound("crystalminer_copy", name)
				open_map(name, st.map_tab, "★ Tracking " .. lm.label .. "!")
				if msg then say(name, msg, "#FFD87A") end
				return true
			end

			if fields.card_go then
				local lm = current_sel_landmark()
				if is_world_locked(name, lm) then
					local tier = (cm_table.progress and cm_table.progress(name) and cm_table.progress(name).tier) or 0
					st.map_sel = lm.id
					open_map(name, st.map_tab, string.format(
						"Locked until Tier %d (you are Tier %d). Answer /quiz to unlock, or click Track!",
						lm.tier, tier))
					return true
				end
				st.map_notice = nil
				st.map_tab = nil
				st.map_scroll = 0
				if engine_core.close_formspec then engine_core.close_formspec(name, N.MAP_FORM) end
				if cm_table.teleport then
					local ok_tp, err_tp = cm_table.teleport(name, lm.teleport or lm.id)
					if not ok_tp and err_tp then say(name, err_tp, "#FFFF60") end
				end
				return true
			end

			for k in pairs(fields) do
				local sel_id = k:match("^sel_(.+)$")
				if sel_id and N.LANDMARK_BY_ID[sel_id] then
					st.map_sel = sel_id
					st.map_notice = nil
					open_map(name, st.map_tab)
					return true
				end
				local trk_id = k:match("^track_(.+)$")
				if trk_id and N.LANDMARK_BY_ID[trk_id] then
					local lm = N.LANDMARK_BY_ID[trk_id]
					st.map_sel = trk_id
					local _, msg = track_waypoint(player, trk_id)
					play_sound("crystalminer_copy", name)
					open_map(name, st.map_tab, "★ Tracking " .. lm.label .. "!")
					if msg then say(name, msg, "#FFD87A") end
					return true
				end
				local go_id = k:match("^go_(.+)$")
				if go_id and N.LANDMARK_BY_ID[go_id] then
					local lm = N.LANDMARK_BY_ID[go_id]
					if is_world_locked(name, lm) then
						local tier = (cm_table.progress and cm_table.progress(name) and cm_table.progress(name).tier) or 0
						st.map_sel = go_id
						open_map(name, st.map_tab, string.format(
							"Locked until Tier %d (you are Tier %d). Answer /quiz to unlock, or click Track!",
							lm.tier, tier))
						return true
					end
					st.map_notice = nil
					st.map_tab = nil
					st.map_scroll = 0
					if engine_core.close_formspec then engine_core.close_formspec(name, N.MAP_FORM) end
					if cm_table.teleport then
						local ok_tp, err_tp = cm_table.teleport(name, lm.teleport or lm.id)
						if not ok_tp and err_tp then say(name, err_tp, "#FFFF60") end
					end
					return true
				end
			end
			return true
		end)
	end

	-- Chat commands: /map, /track, /minimap, /compass, /home.
	if engine_core.register_chatcommand then
		engine_core.register_chatcommand("map", {
			params = "[town|mine|continent]",
			description = "Open the interactive visual World Map (Town & Campus, Underground Mine, 23 Symmetry Worlds)",
			func = function(name, param)
				local p = trim_lower(param)
				local tab = ({
					town = 1, campus = 1, museum = 1, ["1"] = 1,
					mine = 2, geodes = 2, underground = 2, ["2"] = 2,
					continent = 3, worlds = 3, symmetry = 3, ["3"] = 3,
				})[p]
				local st = get_state(name)
				st.map_notice = nil
				if tab == nil then st.map_tab = nil end
				local ok, err = open_map(name, tab)
				if not ok then return false, err end
				return true
			end,
		})

		engine_core.register_chatcommand("track", {
			params = "<place|off>",
			description = "Place or clear a glowing 3D waypoint beacon toward any landmark (e.g. /track market, /track museum, /track off)",
			func = function(name, param)
				local p = trim_lower(param)
				if p == "" then
					local st = get_state(name)
					if st.tracked then
						local pl = engine_core.get_player_by_name and engine_core.get_player_by_name(name)
						local pos = pl and pl:get_pos() or { x = 0, y = 1, z = -44 }
						return true, "Currently tracking " .. st.tracked.label .. " (" .. N.bearing_label(pos, st.tracked.pos)
							.. "). Type /track off to clear, or /map to pick another landmark."
					end
					return true, "Usage: /track <place|off> (e.g. /track museum, /track market, /track geodes, /track mirror_plaza) or /map."
				end
				return track_waypoint(name, p)
			end,
		})

		engine_core.register_chatcommand("minimap", {
			params = "[on|wide|radar|off]",
			description = "Configure the live corner minimap (on = 2D surface, wide = 360m, radar = underground, off)",
			func = function(name, param)
				local pl = engine_core.get_player_by_name and engine_core.get_player_by_name(name)
				if not pl then return false, "Not in game." end
				local p = trim_lower(param)
				if p == "" then
					local st = get_state(name)
					return true, "Minimap mode: " .. st.minimap_mode .. ". Use /minimap on|wide|radar|off or press V to cycle."
				end
				return apply_minimap(pl, p)
			end,
		})

		engine_core.register_chatcommand("compass", {
			params = "[on|off]",
			description = "Show or hide the below-minimap Navigation & Compass HUD bar",
			func = function(name, param)
				local pl = engine_core.get_player_by_name and engine_core.get_player_by_name(name)
				local st = get_state(name)
				local p = trim_lower(param)
				if p == "" then
					st.compass_on = not st.compass_on
				elseif p == "on" then
					st.compass_on = true
				elseif p == "off" then
					st.compass_on = false
				else
					return false, "Usage: /compass [on|off]"
				end
				if pl then update_compass_hud(pl) end
				return true, st.compass_on and "Compass bar shown." or "Compass bar hidden. Type /compass on to show it again."
			end,
		})

		engine_core.register_chatcommand("home", {
			description = "Return straight to the Museum Foyer (alias for /spawn)",
			func = function(name)
				if cm_table.teleport then return cm_table.teleport(name, "foyer") end
				return false, "Teleport unavailable."
			end,
		})
	end

	-- Disconnect cleanup.
	if engine_core.register_on_leaveplayer then
		engine_core.register_on_leaveplayer(function(player)
			local name = player_name_of(player)
			if not name then return end
			local st = nav_state[name]
			if st then
				if st.wp_hud_id and player and player.hud_remove then
					player:hud_remove(st.wp_hud_id)
				end
				remove_compass_hud(player, st)
				nav_state[name] = nil
			end
		end)
	end

	return N
end

if rawget(_G, "core") and rawget(_G, "crystalminer") then
	N.bind(core, crystalminer)
end

return N
