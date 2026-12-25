-- Support Concierge (/support, Concierge Aura at the Foyer Help Desk) and AI/Offline Persona
-- Chat windows for Archivist Clara (librarian), Barista Matteo (barista), and Scout Nova (scout).
--
-- Receives private_deps ({ http, tutor_cfg }) from init.lua so secrets and HTTP handles stay
-- isolated from _G.crystalminer. Works 100% offline with zero HTTP calls when tutor_enabled=false;
-- upgrades seamlessly to live AI via T.send_persona_chat when enabled.
-- Pure helpers (offline Q&A, persona metadata, waypoint catalog) are returned when `core == nil`
-- so standalone LuaJIT unit tests can audit every reply for accuracy and Mystery Lab anti-leak.

local deps = ...
local http = type(deps) == "table" and deps.http or nil
local tutor_cfg = type(deps) == "table" and deps.tutor_cfg or nil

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

local SP = {}

SP.SUPPORT_FORM = "crystalminer:support"
SP.PERSONA_FORM = "crystalminer:persona_chat"

-- Active assessment, prediction, quiz, and clue dialogs that must never be overwritten.
SP.PROTECTED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

SP.MUSEUM_WAYPOINTS = {
	{ id = "foyer", label = "Foyer (/spawn)" },
	{ id = "help_desk", label = "Help Desk" },
	{ id = "tryit_pad", label = "Workshop Pad" },
	{ id = "symmetry_gate", label = "Gallery 1 (Gate)" },
	{ id = "crystal_museum", label = "Gallery 3 (Models)" },
	{ id = "portal_hall", label = "Portal Hall" },
}

SP.CAMPUS_WAYPOINTS = {
	{ id = "park", label = "South Park & Pool" },
	{ id = "cafe", label = "Café Lattice" },
	{ id = "library", label = "Royal Library" },
	{ id = "observatory", label = "X-Ray Observatory" },
	{ id = "amphitheatre", label = "Amphitheatre" },
	{ id = "promenade", label = "North Promenade" },
}

SP.TOWN_WAYPOINTS = {
	{ id = "market", label = "Market & Clock Tower" },
	{ id = "synchrotron", label = "Synchrotron Ring Lab" },
	{ id = "glasshouse", label = "Botanical Glasshouse" },
	{ id = "mine", label = "Mine Headframe" },
	{ id = "geodes", label = "Underground Geodes" },
	{ id = "belltower", label = "Crystal Bell Tower" },
}

SP.PERSONA_META = {
	support = {
		name = "Concierge Aura",
		title = "Museum Help Desk & AI Setup Guide",
		accent = UI.ACCENT.support,
		portrait = "crystalminer_npc_support_front.png",
		suggestions = {
			"How do I unlock tiers?",
			"Where is the campus?",
			"How do I connect AI?",
		},
		welcome = "Hi %s! I'm **Concierge Aura** at the Foyer Help Desk. Need controls, a quick /goto "
			.. "warp, a crystal term explained, or optional AI setup? Ask away or tap a prompt below!",
	},
	librarian = {
		name = "Archivist Clara",
		title = "Royal Crystallographic Library (East Campus)",
		accent = UI.ACCENT.library,
		portrait = "crystalminer_npc_librarian_front.png",
		action = { label = "Open 14-Book Library", fn = "open_book", arg = "" },
		suggestions = {
			"Tell me about Shelf 231",
			"How did Hauy drop calcite?",
			"Give me a crystal riddle!",
		},
		welcome = "Welcome to the quiet stacks, %s! I'm **Archivist Clara**. Ask me about crystal "
			.. "history, our 14 illustrated books (/books), why Shelf 231 stays empty, or a library riddle!",
	},
	barista = {
		name = "Barista Matteo",
		title = "Café Lattice (West Bravais Park)",
		accent = UI.ACCENT.cafe,
		portrait = "crystalminer_npc_barista_front.png",
		action = { label = "Open 14 Bravais Espresso Menu", fn = "open_cafe_menu" },
		suggestions = {
			"Why no 5-fold pastries?",
			"What is chirality?",
			"Serve a symmetry riddle!",
		},
		welcome = "Ciao, %s! Pull up a chair — I'm **Barista Matteo**, brewing 14 Bravais blends fresh. "
			.. "Ask me about lattices, chirality, screw axes, or today's espresso riddle!",
	},
	scout = {
		name = "Scout Nova",
		title = "Portal Hall Expedition Guide",
		accent = UI.ACCENT.scout,
		portrait = "crystalminer_npc_scout_front.png",
		action = { label = "Open Bragg's Law Lab", fn = "open_bragg_lab" },
		suggestions = {
			"Which world should I try?",
			"Mystery Lab hint please!",
			"How do /step & /byhand work?",
		},
		welcome = "Hey %s, ready for an expedition? I'm **Scout Nova**. Ask which symmetry world to "
			.. "explore next, how /step and /whatsymmetry work, or ask for a spoiler-free hint!",
	},
}

-- Deterministic keyword-matched offline knowledge base per persona (ZERO Mystery Lab spoilers!).
SP.OFFLINE_RULES = {
	support = {
		{
			keys = { "mystery", "hidden", "secret" },
			reply = "No spoilers from the Help Desk! In the Mystery Lab, place a lopsided shape off-centre and "
				.. "count copies, check for rotation axes, mirror planes, and an inversion centre, then run /quiz.",
		},
		{
			keys = { "ollama", "llama", "lm studio", "bridge", "claude", "antigravity", "codex", "gemini", "tutor", "prism" },
			words = { "ai", "api", "agy" },
			reply = "crystalminer runs 100% offline by default (crystalminer.tutor_enabled = false). To enable AI, "
				.. "open the Connect AI tab above for Ollama, LM Studio, llama.cpp, hosted APIs, or tools/ai_bridge.py. "
				.. "Never paste API keys or tokens into game chat.",
		},
		{
			keys = { "tier", "unlock", "locked", "quiz", "progress" },
			reply = "Walk into Gallery 1 (Symmetry Gate) and type /quiz to unlock Tier 1. Press I anytime to open "
				.. "your progress board, see which worlds have open questions, and teleport straight there.",
		},
		{
			keys = { "map", "minimap", "compass", "lost", "waypoint", "track", "home", "radar" },
			reply = "Never get lost! Type /map for the 3-tab interactive World Map (Town & Campus, Underground Mine, "
				.. "and 23 Symmetry Worlds), press V or type /minimap [on|wide|radar|off] for the live corner minimap, "
				.. "use /track <place> for a glowing 3D waypoint beacon, or type /home (/spawn) to return to the Foyer.",
		},
		{
			keys = { "campus", "town", "park", "cafe", "library", "observatory", "amphitheatre", "promenade", "maze",
				"market", "synchrotron", "glasshouse", "geode", "belltower", "goto", "warp", "teleport" },
			words = { "mine" },
			reply = "Use the Controls & Landmarks tab above or type /goto park, /goto cafe, /goto library, "
				.. "/goto observatory, /goto amphitheatre, /goto promenade, /goto market, /goto synchrotron, "
				.. "/goto glasshouse, /goto mine, /goto geodes, /goto belltower, or /goto help_desk. "
				.. "You can also walk through the west and east doors of Gallery 1!",
		},
		{
			keys = { "fly", "fast", "control", "move", "key", "float", "place" },
			words = { "air" },
			reply = "Walk with W A S D, look with the mouse, press K to fly (J for fast), I for progress, and T or / "
				.. "to type commands. Inside a floating 3D cube, right-click empty air to place a block 3 steps ahead.",
		},
		{
			keys = { "book", "lectern", "read" },
			reply = "There are 14 illustrated crystallography books scattered across museum and campus lecterns. "
				.. "Right-click any lectern or type /books anywhere to read the full collection offline.",
		},
		{
			keys = { "5-fold", "five", "6-fold", "six", "hexagonal", "impossible" },
			reply = "Periodic lattices allow only 1-, 2-, 3-, 4-, and 6-fold rotations. Because crystalminer uses a "
				.. "cubic block grid, 25 of the 32 point groups and 12 of the 17 plane groups fit directly on the grid.",
		},
		{
			keys = { "exhibit", "crystal", "clue", "hunt", "mpcontribs" },
			reply = "Gallery 3 holds 6 atomic crystal models (punch each gold clue crystal for /hunt), and the Portal "
				.. "Hall sides open 6 Crystal Exhibit rooms that show built-in offline structures by default.",
		},
		{
			keys = { "mirror", "reflect" },
			reply = "A **mirror plane (m)** reflects everything across a flat sheet and flips left and right handedness! "
				.. "Try lever M at the Workshop Try-it Pad or visit Mirror Plaza in Tier 1.",
		},
		{
			keys = { "inversion", "invert" },
			reply = "An **inversion centre (-1)** sends every point (x, y, z) straight through the centre to (-x, -y, -z) — "
				.. "flipping up/down, east/west, and north/south! Fly into Inversion Core or test lever I in the Workshop.",
		},
		{
			keys = { "rotation", "rotoinversion", "lattice", "point group", "space group", "chiral" },
			reply = "Crystals combine proper moves (translations and 1-, 2-, 3-, 4-, or 6-fold rotations) with improper "
				.. "moves (mirrors, inversion, and rotoinversions) to form 32 point groups and 230 space groups. "
				.. "Ask Prism (/ask) or open /books for a deeper dive!",
		},
		{
			keys = { "free lab", "whatsymmetry", "symmetry", "clearlab", "challenge" },
			reply = "At Tier 4, visit /goto free_lab: set a point group offline with /symmetry 4mm (or -4, 2/m, m-3m), "
				.. "inspect your build with /whatsymmetry, try /challenge, and reset with /clearlab.",
		},
		{
			words = { "hi", "hello", "hey", "ciao", "greetings", "howdy" },
			reply = "Hi there! Welcome to the Museum Help Desk — ask me about controls, /goto landmarks, unlocking tiers, "
				.. "crystals, or connecting optional AI, or click Controls & Landmarks above to warp right away!",
		},
		{
			words = { "thanks", "thank", "thx", "cheers" },
			reply = "You're very welcome! Enjoy exploring crystalminer — type /support anytime you need a hand.",
		},
	},
	librarian = {
		{
			keys = { "mystery", "hidden", "secret" },
			reply = "The Mystery Lab file is sealed in the vault! Build an asymmetric motif inside the lab, look for "
				.. "vertical and horizontal symmetries, and test your deduction with /quiz.",
		},
		{
			keys = { "231", "230", "space group", "shelf", "fedorov", "schoenflies" },
			reply = "Shelf 231 is strictly empty! In 1891 Evgraf Fedorov and Arthur Schoenflies independently proved "
				.. "there are exactly 230 crystallographic space groups in three dimensions — not one more.",
		},
		{
			keys = { "hauy", "calcite", "drop", "unit cell", "dolomite" },
			reply = "Around 1781 Rene-Just Hauy dropped a calcite crystal and noticed every fragment kept the same "
				.. "rhombohedral angles — inspiring the unit cell. Note: calcite is class -3m, while dolomite is -3!",
		},
		{
			keys = { "steno", "1669", "quartz", "angle" },
			reply = "In 1669 Nicolas Steno discovered that no matter how distorted a quartz crystal grows, the angles "
				.. "between matching faces never change — the first law of crystallography.",
		},
		{
			keys = { "bragg", "laue", "x-ray", "xray", "diffraction", "franklin", "dna", "hodgkin" },
			reply = "Laue proved X-rays diffract off crystals in 1912; William Henry and William Lawrence Bragg solved "
				.. "rock salt and diamond in 1913 using 2d sin(angle) = n wavelengths. Later, Photo 51 aided DNA's helix "
				.. "and Dorothy Hodgkin solved penicillin and vitamin B12!",
		},
		{
			keys = { "shechtman", "quasi", "5-fold", "five", "10-fold", "friedel" },
			reply = "In 1982 Dan Shechtman recorded 10-fold diffraction spots from 5-fold symmetry (paired by Friedel's "
				.. "law). Quasicrystals are ordered but not periodic — earning the 2011 Nobel Prize in Chemistry.",
		},
		{
			keys = { "book", "read", "catalog", "lectern" },
			reply = "All 14 library and museum volumes are waiting on our lecterns and in /books — from Steno and "
				.. "Hauy to Bragg's dinner-table analogies and the Pentagon Tile Tragedy!",
		},
		{
			keys = { "riddle", "puzzle", "quiz" },
			reply = "Library riddle: I am achiral, so I match my own mirror twin, yet I contain NO mirror plane and NO "
				.. "inversion centre. Which 4-operation crystal point group am I? (Hint: inspect the sculpture in Gallery 1 — it is -4!)",
		},
		{
			keys = { "mirror", "inversion", "rotation", "rotoinversion", "point group", "chiral" },
			reply = "Every crystal class blends proper moves (rotations) and improper moves (mirrors m, inversion -1, "
				.. "or rotoinversions -3, -4, -6) — Johann Hessel proved in 1830 there are exactly 32 crystallographic "
				.. "point groups! Browse Hermann-Mauguin Without Tears in /books for a pocket decoder.",
		},
		{
			keys = { "lattice", "bravais", "crystal", "mine", "geode" },
			reply = "In 1848 Auguste Bravais counted all 14 three-dimensional lattices! You can inspect real atomic "
				.. "lattices in Gallery 3 or ride the Mine Elevator (/goto geodes) to walk inside four giant crystal caverns.",
		},
		{
			keys = { "map", "lost", "goto", "help" },
			reply = "Looking for a landmark? Type /map for the 3-tab World Map, /support for quick /goto buttons, "
				.. "or /books to read all 14 Royal Library volumes from anywhere!",
		},
		{
			words = { "hi", "hello", "hey", "ciao", "greetings", "howdy" },
			reply = "Hello, fellow reader! Welcome to the Royal Crystallographic Library — ask me about Steno, Hauy, "
				.. "Shelf 231, quasicrystals, or click Open 14-Book Library above!",
		},
		{
			words = { "thanks", "thank", "thx", "cheers" },
			reply = "My pleasure! The stacks are always open — happy reading, and remember: Shelf 231 is still empty!",
		},
	},
	barista = {
		{
			keys = { "mystery", "hidden", "secret" },
			reply = "My espresso steam fogged up the Mystery Lab notes! Brew an asymmetric shape in the lab, check "
				.. "where every copy lands, and let /quiz confirm your roast.",
		},
		{
			keys = { "5-fold", "five", "pastry", "croissant", "pentagon", "6-fold", "hexagonal", "restriction" },
			reply = "No periodic 5-fold pastries on our menu! Regular pentagons leave gaps when you try to tile a "
				.. "periodic lattice. Crystals allow only 1-, 2-, 3-, 4-, and 6-fold rotation axes.",
		},
		{
			keys = { "chiral", "hand", "enantiomorph", "mirror", "left", "right" },
			reply = "A chiral shape cannot be rotated to match its mirror twin — like your left and right hands, or "
				.. "the two enantiomorphs Sam keeps mixing up! Reflections and inversions flip handedness; rotations never do.",
		},
		{
			keys = { "screw", "quartz", "sugar", "sucrose", "spiral", "glide" },
			reply = "Sugar crystals (sucrose) pack with a P2_1 screw axis, and quartz crystals spiral along 3_1 or "
				.. "3_2 screw axes — mirror images turn opposite ways, just like 4_1 and 4_3 in Spiral Tower!",
		},
		{
			keys = { "bravais", "14", "lattice", "unit cell", "blend", "coffee", "espresso" },
			reply = "In 1848 Auguste Bravais proved there are exactly 14 three-dimensional lattices — one for each of "
				.. "Café Lattice's house blends! Stack identical unit cells cleanly in 3D and you have a crystal.",
		},
		{
			keys = { "salt", "nacl", "diamond", "cscl", "copper", "iron" },
			reply = "Table salt (NaCl, Fm-3m) alternates Na and Cl with 6 neighbours each, while diamond (Fd-3m) bonds "
				.. "every carbon tetrahedrally (-43m) to 4 neighbours. Try punching the gold clues in Gallery 3!",
		},
		{
			keys = { "riddle", "puzzle", "joke" },
			reply = "Espresso riddle: Two mirror walls meet at 90 degrees like the corner of Café Lattice. Without "
				.. "pouring anything extra, what third symmetry appears right along the corner? (A 2-fold half-turn — mm2!)",
		},
		{
			keys = { "inversion", "rotation", "rotoinversion", "point group", "space group", "crystal", "symmetry" },
			reply = "Think of a crystal like my pastry tray: rotations and translations keep left and right intact, "
				.. "while mirrors, inversion (-1), and rotoinversions flip handedness — combining into 32 point groups "
				.. "and 230 space groups! Click the Espresso Menu above to see our 14 Bravais blends.",
		},
		{
			keys = { "mine", "geode", "map", "lost", "goto" },
			reply = "Exploring beyond the patio? Type /map to spot every landmark — from the 2-Fold Hedge Maze right "
				.. "outside to the Underground Crystal Mine (/goto geodes) — or /support for instant warps!",
		},
		{
			words = { "hi", "hello", "hey", "ciao", "greetings", "howdy", "buongiorno" },
			reply = "Ciao! Welcome to Café Lattice — pull up a stool! Ask me about our 14 Bravais blends, chirality, "
				.. "why we never bake 5-fold croissants, or ask for a symmetry riddle!",
		},
		{
			words = { "thanks", "thank", "thx", "cheers" },
			reply = "Prego — anytime! Come back whenever you need a fresh Bravais roast or another symmetry riddle.",
		},
	},
	scout = {
		{
			keys = { "mystery", "hidden", "secret" },
			reply = "Scout's honour — zero spoilers for the Mystery Lab! Place a lopsided 3-block shape near the "
				.. "centre, then further out, and inspect it for rotation axes, mirror planes, and any inversion "
				.. "centre before running /quiz.",
		},
		{
			keys = { "step", "byhand", "elements", "stereogram", "command" },
			reply = "Use /step on to watch each copy arrive with its operation named, /byhand to place copies yourself, "
				.. "/elements to filter axes/mirrors/centres, and /stereogram on for the textbook projection!",
		},
		{
			keys = { "world", "portal", "tier", "next", "visit", "recommend" },
			words = { "try" },
			reply = "Start with Tier 1 (Mirror Plaza, Twofold Yard, Fourfold Tower, Inversion Core, Translation Hall), "
				.. "combine operations in Tier 2 (Twin Mirrors, Square Court), go 3D in Tier 3 (Kaleidoscope, -4, -3), "
				.. "then tackle screws, glides, and tile gardens in Tier 4!",
		},
		{
			keys = { "exhibit", "room", "atomic", "mpcontribs" },
			reply = "The six side portals in the Portal Hall open Crystal Exhibit rooms with real crystal structures "
				.. "(built-in CaTiO3, SrTiO3, and MgMn4O8 offline) and matching Gallery 2 holograms!",
		},
		{
			keys = { "tile", "garden", "wallpaper", "plane group", "pmm", "pgg", "p4" },
			reply = "Tier 4's four Tile Gardens showcase pmm (mirrors), pgg (glides only, no mirrors), p4 (chiral "
				.. "pinwheels), and p4g (interlaced mirrors and glides) — 12 of the 17 plane groups fit our square grid!",
		},
		{
			keys = { "mirror", "reflect" },
			reply = "A **mirror plane (m)** reflects every block across a flat sheet and flips left and right handedness! "
				.. "Head through the Tier 1 portal to Mirror Plaza (or Twin Mirrors in Tier 2) and toggle /step on to watch each copy arrive.",
		},
		{
			keys = { "inversion", "invert" },
			reply = "An **inversion centre (-1)** sends every block straight through the middle from (x, y, z) to (-x, -y, -z) — "
				.. "flipping up/down, east/west, and north/south! Fly into Tier 1's Inversion Core to test it.",
		},
		{
			keys = { "rotation", "rotoinversion", "screw", "glide", "chiral", "lattice", "crystal", "point group", "space group" },
			reply = "Best way to learn any symmetry is to build inside it! Try Tier 1 for single moves (m, 2, 4, -1, P1), "
				.. "Tier 2 to combine mirrors and axes, Tier 3 for 3D rotoinversions (-4, -3) and m-3m, and Tier 4 for "
				.. "screws, glides, and tile gardens — toggle /step on to watch each copy arrive!",
		},
		{
			keys = { "free lab", "whatsymmetry", "challenge", "symmetry" },
			reply = "In the Free Lab (/goto free_lab), set any cubic-grid point group with /symmetry <symbol>, test "
				.. "your build with /whatsymmetry, and run /challenge to chase exact point-group targets.",
		},
		{
			keys = { "map", "geode", "bragg", "lost", "goto", "compass" },
			words = { "mine" },
			reply = "Never lose the trail! Type /map to inspect all 23 worlds, Town & Campus, and the Underground "
				.. "Crystal Mine (/goto geodes), use /track <place> for a glowing beacon, or open Bragg's Law Lab above!",
		},
		{
			words = { "hi", "hello", "hey", "ciao", "greetings", "howdy" },
			reply = "Hey explorer! Ready to dive through a Portal Hall gate? Ask me which world to try next, how "
				.. "/step and /byhand work, or ask for an expedition tip!",
		},
		{
			words = { "thanks", "thank", "thx", "cheers" },
			reply = "Anytime, explorer! Safe travels across the 23 worlds — check back whenever you want a fresh route!",
		},
	},
}

SP.OFFLINE_FALLBACK = {
	support = "I'm happy to help! Check the Controls & Landmarks tab above for /goto warps, browse Offline FAQ "
		.. "for quick answers, or open Connect AI to hook up Ollama, LM Studio, llama.cpp, hosted APIs, or "
		.. "tools/ai_bridge.py. You can also ask me about mirrors, inversion, crystals, or commands!",
	librarian = "Hmm, let me check the stacks! Ask me about Steno (1669), Hauy's calcite, Hessel's 32 point groups, "
		.. "Bravais's 14 lattices, Shelf 231 (230 space groups), Bragg's law, or Shechtman's quasicrystals — "
		.. "or type /books to browse all 14 volumes!",
	barista = "Let's chat crystal symmetry over a fresh roast! Ask me about the 14 Bravais blends, why periodic "
		.. "5-fold pastries are impossible, chirality and handedness, screw axes in sugar and quartz, or ask "
		.. "for a symmetry riddle!",
	scout = "Great question, explorer! Ask me which Tier 1–4 world to visit next, how /step, /byhand, /elements, "
		.. "and /whatsymmetry work, about the 6 crystal exhibit rooms, or ask for an expedition tip!",
}

--- Deterministic offline reply for a persona ("support", "librarian", "barista", "scout").
function SP.offline_reply(persona_id, text)
	local id = type(persona_id) == "string" and persona_id:lower() or "support"
	local rules = SP.OFFLINE_RULES[id] or SP.OFFLINE_RULES.support
	local q = type(text) == "string" and text:lower() or ""
	for _, rule in ipairs(rules) do
		if rule.keys then
			for _, kw in ipairs(rule.keys) do
				if q:find(kw, 1, true) then
					return rule.reply
				end
			end
		end
		if rule.words then
			for _, w in ipairs(rule.words) do
				if q:find("%f[%a]" .. w .. "%f[%A]") then
					return rule.reply
				end
			end
		end
	end
	return SP.OFFLINE_FALLBACK[id] or SP.OFFLINE_FALLBACK.support
end

if not core then return SP end

---------------------------------------------------------------------------- Luanti runtime

local cm = crystalminer
local tutor = cm.tutor
local T = tutor and tutor.T or nil
local MAX_KEPT = 30

local support_state = {}   -- player_name -> { tab = 1..4, msgs = {}, waiting = bool, notice = str }
local persona_chats = {}   -- player_name -> { [persona_id] = { persona = id, npc_name = str, msgs = {}, waiting = bool, notice = str } }
local active_persona = {}  -- player_name -> active persona_id in SP.PERSONA_FORM

local function esc(t)
	return core.formspec_escape((tostring(t or ""):gsub("\\", "\\\\"):gsub("<", "\\<")))
end

local function rich(text)
	text = ("\n" .. tostring(text or ""):gsub("\r", ""))
		:gsub("\n[ \t]*#+[ \t]*", "\n")
		:gsub("\n[ \t]*[%*%-][ \t]+", "\n• ")
		:gsub("`", ""):sub(2)
	return (esc(text):gsub("%*%*(.-)%*%*", "<b>%1</b>"))
end

local function is_protected_window(name)
	local cur = cm.window_open and cm.window_open(name) or nil
	if not cur then return false end
	if cm.is_protected_form then return cm.is_protected_form(cur) end
	return SP.PROTECTED_FORMS[cur] == true
end

local function can_open_window(name)
	if is_protected_window(name) then
		core.chat_send_player(name, core.colorize("#FFFF60",
			"Finish or close your active quiz, prediction, or assessment window before opening help chat."))
		return false
	end
	return true
end

local function ai_status_text()
	if tutor and tutor.on and tutor.model and tutor.model ~= "" then
		local svc = tutor.provider == "anthropic" and "Claude" or (tutor.service or "OpenAI-compatible")
		return true, "Online · " .. svc .. " (" .. tutor.model .. ")"
	end
	return false, "Offline mode · ready to play — all lessons, books, and NPCs work offline"
end

local function place_of(name)
	local player = core.get_player_by_name(name)
	if not player then return "the museum" end
	local pos = player:get_pos()
	local live = cm.region_near and cm.region_near(pos) or nil
	if live then return live.area.name end
	local L = cm.lobby
	if L and pos.x >= L.X0 and pos.x <= L.X1 and pos.z >= L.Z0 and pos.z <= L.Z1 then
		return "the Museum of Crystals and Symmetry"
	end
	return "the crystalminer Campus"
end

local function push_msg(list, role, text)
	list[#list + 1] = { role = role, text = text }
	while #list > MAX_KEPT do table.remove(list, 1) end
end

local function get_support(name)
	support_state[name] = support_state[name] or { tab = 1, msgs = {} }
	return support_state[name]
end

local function normalize_persona_id(persona_id)
	local id = type(persona_id) == "string" and persona_id:lower() or nil
	if id and id ~= "support" and SP.PERSONA_META[id] then return id end
	return nil
end

local function get_persona(name, persona_id, npc_name)
	local id = normalize_persona_id(persona_id) or active_persona[name] or "librarian"
	local by_persona = persona_chats[name]
	if not by_persona then
		by_persona = {}
		persona_chats[name] = by_persona
	end
	local cur = by_persona[id]
	if not cur then
		local meta = SP.PERSONA_META[id] or SP.PERSONA_META.librarian
		cur = {
			persona = id,
			npc_name = (npc_name and npc_name ~= "") and npc_name or meta.name,
			msgs = {},
		}
		by_persona[id] = cur
	elseif npc_name and npc_name ~= "" then
		cur.npc_name = npc_name
	end
	return cur
end

local function utf8_chars(s)
	local _, n = tostring(s or ""):gsub("[^\128-\191]", "")
	return n
end

-- Renders a scrollable, bottom-aligned chat conversation inside a scroll_container + scrollbar
-- initialized to `max` so every redraw shows the newest reply without resetting to scroll-top.
local CHAT_CHARS_PER_UNIT, CHAT_LINE_H, CHAT_PAD = 6.2, 0.37, 0.16
local function render_chat_scroll(prefix, vx, vy, vw, vh, scroll_name, msgs, welcome, speaker_name, accent, waiting, notice)
	local entries = { { role = "assistant", text = welcome } }
	for _, m in ipairs(msgs) do entries[#entries + 1] = m end
	if waiting then
		entries[#entries + 1] = { role = "note", text = speaker_name .. " is thinking...", italic = true }
	end
	if notice then
		entries[#entries + 1] = { role = "error", text = notice }
	end

	local max_card_w = vw - 0.90
	local per_line = math.max(20, math.floor((max_card_w - 2 * CHAT_PAD) * CHAT_CHARS_PER_UNIT))
	local view, y = {}, 0.12
	for i, m in ipairs(entries) do
		local label_plain, label_ht, bg, body_ht
		if m.role == "user" then
			label_plain = "You: "
			label_ht = "<style color=#93C5FD><b>You:</b></style> "
			bg = UI.CARD_USER
			body_ht = esc(m.text)
		elseif m.role == "error" then
			label_plain = "Notice: "
			label_ht = "<style color=" .. UI.ERR_TEXT .. "><b>Notice:</b></style> "
			bg = UI.CARD_ERR
			body_ht = esc(m.text)
		elseif m.italic then
			label_plain = ""
			label_ht = ""
			bg = UI.CARD_DARK
			body_ht = "<i><style color=" .. UI.SUB .. ">" .. esc(m.text) .. "</style></i>"
		else
			label_plain = speaker_name .. ": "
			label_ht = "<style color=" .. accent .. "><b>" .. esc(speaker_name) .. ":</b></style> "
			bg = UI.CARD_DARK
			body_ht = rich(m.text)
		end

		local plain_text = tostring(m.text or ""):gsub("%*%*(.-)%*%*", "%1")
		local lines, longest, first = 0, 0, true
		for para in (plain_text .. "\n"):gmatch("(.-)\n") do
			local n = utf8_chars(para) + (first and utf8_chars(label_plain) or 0)
			first = false
			if n > longest then longest = n end
			lines = lines + math.max(1, math.ceil(n / per_line))
		end
		local w = math.min(max_card_w, math.max(4.0, longest / CHAT_CHARS_PER_UNIT + 2 * CHAT_PAD + 0.45))
		local h = lines * CHAT_LINE_H + 2 * CHAT_PAD + 0.08
		local x = m.role == "user" and (vw - 0.15 - w) or 0.12
		view[#view + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", x, y, w, h, bg)
		view[#view + 1] = string.format(
			"hypertext[%.2f,%.2f;%.2f,%.2f;%s_%d;<global size=15 color=%s valign=top>%s%s]",
			x + CHAT_PAD, y + CHAT_PAD * 0.7, w - 2 * CHAT_PAD, h + 0.42,
			prefix, i, UI.TEXT, label_ht, body_ht
		)
		y = y + h + 0.18
	end

	local max = math.max(0, math.ceil((y - vh) * 10))
	local step_big = math.floor(vh * 10)
	return table.concat({
		string.format("scroll_container[%.2f,%.2f;%.2f,%.2f;%s;vertical;0.1]", vx, vy, vw, vh, scroll_name),
		table.concat(view),
		"scroll_container_end[]",
		string.format("scrollbaroptions[min=0;max=%d;smallstep=6;largestep=%d;thumbsize=%d]", max, step_big, step_big),
		string.format("scrollbar[%.2f,%.2f;0.30,%.2f;vertical;%s;%d]", vx + vw + 0.10, vy, vh, scroll_name, max),
	})
end

---------------------------------------------------------------------------- /support formspec (4 tabs)

local TAB_NAMES = {
	"1. Controls & Landmarks",
	"2. Offline FAQ",
	"3. Connect AI",
	"4. Ask Support",
}

function cm.support_formspec(name)
	local st = get_support(name)
	local tab = math.max(1, math.min(4, st.tab or 1))
	local online, badge = ai_status_text()
	local badge_ht = "<style color=" .. (online and UI.OK_TEXT or UI.WARN_TEXT) .. ">" .. esc(badge) .. "</style>"
	local fs = {
		UI.preamble(18.0, 11.2),
		UI.header(18.0, "Concierge Aura · crystalminer Support", badge_ht, {
			title_color = UI.ACCENT.support, sub_raw = true, close_name = "close", left_pad = 1.62,
		}),
		"box[0.55,0.41;1.04,1.04;" .. UI.WELL .. "]",
		"image[0.82,0.42;0.50,1.00;" .. core.formspec_escape(SP.PERSONA_META.support.portrait) .. "]",
	}
	-- 4 navigation tab buttons
	for i, label in ipairs(TAB_NAMES) do
		local x = 0.35 + (i - 1) * 4.37
		if i == tab then
			fs[#fs + 1] = UI.style_primary("tab_" .. i)
		end
		fs[#fs + 1] = string.format("button[%.2f,1.65;4.18,0.70;tab_%d;%s]",
			x, i, core.formspec_escape(label))
	end
	fs[#fs + 1] = "box[0.35,2.50;17.30,8.35;" .. UI.PANEL .. "]"

	if tab == 1 then
		local controls = "<global size=15 color=" .. UI.TEXT .. ">"
			.. "<style size=18 color=" .. UI.ACCENT.support .. "><b>Essential Controls</b></style>\n"
			.. "• <b>W A S D</b> walk · <b>Mouse</b> look · <b>Space</b> jump\n"
			.. "• <b>K</b> fly · <b>J</b> fast move · <b>V</b> minimap · <b>I</b> progress board\n"
			.. "• <b>T</b> or <b>/</b> type a command · <b>1–8</b> select free blocks\n"
			.. "• <b>Left-click (punch)</b> portals, levers, gold clue crystals, NPCs\n"
			.. "• <b>Right-click</b> desks, lecterns, NPCs, or empty air in a floating cube\n\n"
			.. "<style size=18 color=" .. UI.ACCENT.support .. "><b>Navigation & Helpful Commands</b></style>\n"
			.. "• <b>/map</b> visual World Map · <b>/track " .. UI.ht_esc("<place>") .. "</b> 3D beacon · <b>/home</b> foyer\n"
			.. "• <b>/minimap " .. UI.ht_esc("[on|wide|radar|off]") .. "</b> · <b>/compass " .. UI.ht_esc("[on|off]") .. "</b>\n"
			.. "• <b>/support</b> this desk · <b>/ask</b> Prism AI tutor · <b>/books</b> 14 books\n"
			.. "• <b>/quiz</b> unlock tiers · <b>/explain</b> place guide · <b>/tour</b> guided tour\n"
			.. "• <b>/step</b> & <b>/byhand</b> active modes · <b>/whatsymmetry</b> analyse build\n"
			.. "• <b>/symmetry " .. UI.ht_esc("<group>") .. "</b>, <b>/challenge</b>, <b>/clearlab</b> (Free Lab)"
		fs[#fs + 1] = "box[0.55,2.68;8.65,6.90;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.75,2.84;8.25,6.58;ctrl;" .. controls .. "]"
		fs[#fs + 1] = UI.style_primary("open_map")
		fs[#fs + 1] = UI.style_accent("btn_home")
		fs[#fs + 1] = "button[0.55,9.75;4.20,0.82;open_map;World Map (/map)]"
		fs[#fs + 1] = "button[4.95,9.75;4.25,0.82;btn_home;Return to Museum]"
		fs[#fs + 1] = "hypertext[9.45,2.62;8.00,0.45;mh;<global size=15 color=" .. UI.INFO_TEXT .. "><b>Museum Waypoints (/goto)</b>]"
		for i, wp in ipairs(SP.MUSEUM_WAYPOINTS) do
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			local x = 9.45 + col * 4.05
			local y = 3.08 + row * 0.70
			fs[#fs + 1] = string.format("button[%.2f,%.2f;3.90,0.62;warp_%s;%s]",
				x, y, wp.id, core.formspec_escape(wp.label))
		end
		fs[#fs + 1] = "hypertext[9.45,5.24;8.00,0.45;ch;<global size=15 color=" .. UI.OK_TEXT .. "><b>Campus Waypoints (/goto)</b>]"
		for i, wp in ipairs(SP.CAMPUS_WAYPOINTS) do
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			local x = 9.45 + col * 4.05
			local y = 5.70 + row * 0.70
			fs[#fs + 1] = string.format("button[%.2f,%.2f;3.90,0.62;warp_%s;%s]",
				x, y, wp.id, core.formspec_escape(wp.label))
		end
		fs[#fs + 1] = "hypertext[9.45,7.86;8.00,0.45;th;<global size=15 color=" .. UI.TITLE .. "><b>Town & Mine Landmarks (/goto)</b>]"
		for i, wp in ipairs(SP.TOWN_WAYPOINTS) do
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			local x = 9.45 + col * 4.05
			local y = 8.32 + row * 0.70
			fs[#fs + 1] = string.format("button[%.2f,%.2f;3.90,0.62;warp_%s;%s]",
				x, y, wp.id, core.formspec_escape(wp.label))
		end
		fs[#fs + 1] = "hypertext[9.45,10.38;8.00,0.40;wn;<global size=12 color=" .. UI.MUTED .. ">"
			.. "Tip: Click the Portal Hall Atlas Desk or any Mine Elevator waystone for fast travel.]"
	elseif tab == 2 then
		local faq = "<global size=15 color=" .. UI.TEXT .. ">"
			.. "<style size=18 color=" .. UI.ACCENT.support .. "><b>Offline FAQ & Troubleshooting</b></style>\n\n"
			.. "<b>Why can't I build in a symmetry world yet?</b>\n"
			.. "Worlds unlock by tier (0 to 4). Visit Gallery 1 (/goto symmetry_gate) and run /quiz to unlock Tier 1, "
			.. "then press I to see which worlds have open questions for your tier.\n\n"
			.. "<b>How do I place blocks in floating 3D cubes?</b>\n"
			.. "Press K to fly inside the glass wireframe, select any block, and right-click while pointing at empty air "
			.. "to place a block 3 nodes in front of your eyes.\n\n"
			.. "<b>Why can't I build 5-fold or 6-fold crystals here?</b>\n"
			.. "Periodic crystals allow only 1-, 2-, 3-, 4-, and 6-fold axes (crystallographic restriction). On a 3D cubic "
			.. "block grid, 25 of the 32 point groups and 12 of the 17 plane groups fit exactly.\n\n"
			.. "<b>Does crystalminer need internet or an API key?</b>\n"
			.. "No! crystalminer runs 100% offline by default with zero outbound HTTP requests. All 23 worlds, quizzes, "
			.. "assessments, 6 atomic crystal exhibits, 14 books, /symmetry " .. UI.ht_esc("<symbol>") .. ", and 37 NPCs work offline.\n\n"
			.. "<b>How do I solve the Mystery Lab?</b>\n"
			.. "No spoilers! Place an asymmetric shape off-centre, fly around to inspect rotation axes, mirror planes, "
			.. "and inversion, then test your answer with /quiz.\n\n"
			.. "<b>Stuck or lost?</b>\n"
			.. "Type /spawn to return to the Foyer, /support for clickable warps, or /guide for every command."
		fs[#fs + 1] = "box[0.55,2.68;16.90,7.98;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.80,2.88;16.40,7.58;faq;" .. faq .. "]"
	elseif tab == 3 then
		local guide = "<global size=15 color=" .. UI.TEXT .. ">"
			.. "<style size=18 color=" .. UI.ACCENT.support .. "><b>Connect Optional AI (Prism, Aura, Clara, Matteo, Nova)</b></style>\n"
			.. "<style color=" .. (online and UI.OK_TEXT or UI.WARN_TEXT) .. "><b>" .. esc(badge) .. "</b></style>\n\n"
			.. "Just here to play? You can skip this tab — crystalminer works 100% offline with zero outbound HTTP requests! "
			.. "By default <b>crystalminer.tutor_enabled = false</b>. Server admins who want live "
			.. "AI chat can add <b>secure.http_mods = crystalminer</b> and <b>crystalminer.tutor_enabled = true</b> in "
			.. "minetest.conf, then choose one backend below (never paste API keys or tokens into game chat):\n\n"
			.. "<style color=" .. UI.INFO_TEXT .. "><b>1. Free Local AI Servers (no API key)</b></style>\n"
			.. "• <b>Ollama</b> (http://localhost:11434/v1): crystalminer.tutor_model = ollama/llama3.2\n"
			.. "• <b>LM Studio</b> (http://localhost:1234/v1): crystalminer.tutor_model = lm_studio/" .. UI.ht_esc("<model>") .. "\n"
			.. "• <b>llama.cpp</b> (http://127.0.0.1:8080/v1): crystalminer.tutor_model = llamacpp/local\n\n"
			.. "<style color=" .. UI.OK_TEXT .. "><b>2. Non-API Subscription CLI Bridge (tools/ai_bridge.py)</b></style>\n"
			.. "Use an existing signed-in Claude, Antigravity (agy), Codex, Gemini, or Ollama CLI over a hardened "
			.. "loopback-only bridge (Python 3 stdlib only, tool-disabled/sandboxed subprocesses in isolated temp dirs):\n"
			.. "• Start locally: <b>python3 tools/ai_bridge.py</b> (listens on http://127.0.0.1:8787/v1)\n"
			.. "• Claude CLI: <b>crystalminer.tutor_model = local_bridge/claude:sonnet</b> (or claude:opus)\n"
			.. "• AGY CLI: <b>crystalminer.tutor_model = local_bridge/agy:gemini-4-hydrogen-low</b> "
			.. "(or agy:gemini-4-carbon-low, agy:claude-sonnet-5-5-low\\; also codex, gemini, ollama:llama3.2)\n"
			.. "• Check detected CLIs at <b>http://127.0.0.1:8787/health</b>\\; optional token via CRYSTALMINER_BRIDGE_TOKEN.\n\n"
			.. "<style color=" .. UI.TITLE .. "><b>3. Hosted API Providers</b></style>\n"
			.. "• Set crystalminer.tutor_model = deepseek/deepseek-flash, anthropic/claude-opus-5-5, openai/" .. UI.ht_esc("<model>") .. ", "
			.. "gemini/" .. UI.ht_esc("<model>") .. ", groq/" .. UI.ht_esc("<model>") .. ", mistral/" .. UI.ht_esc("<model>") .. ", or openrouter/" .. UI.ht_esc("<org>/<model>") .. " and "
			.. "provide the matching environment key (DEEPSEEK_API_KEY, ANTHROPIC_API_KEY, etc.).\n"
			.. "• See <b>docs/how-to/ai-and-live-exhibits.md</b> and <b>docs/how-to/installation.md</b> for complete step-by-step instructions."
		fs[#fs + 1] = "box[0.55,2.68;16.90,7.98;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.80,2.88;16.40,7.58;aiguide;" .. guide .. "]"
	else
		local meta = SP.PERSONA_META.support
		fs[#fs + 1] = "box[0.55,2.68;16.90,5.55;" .. UI.WELL .. "]"
		fs[#fs + 1] = render_chat_scroll("sup_m", 0.68, 2.78, 16.25, 5.35, "sup_scroll",
			st.msgs, string.format(meta.welcome, name), meta.name, meta.accent, st.waiting, st.notice)
		for i, q in ipairs(meta.suggestions) do
			local x = 0.55 + (i - 1) * 5.72
			fs[#fs + 1] = string.format("button[%.2f,8.38;5.45,0.68;sq_%d;%s]",
				x, i, core.formspec_escape(q))
		end
		fs[#fs + 1] = "box[0.55,9.20;12.25,0.82;" .. UI.WELL .. "]"
		fs[#fs + 1] = "style[sup_msg;border=false;bgcolor=" .. UI.WELL .. ";textcolor=" .. UI.TEXT .. "]"
		fs[#fs + 1] = "set_focus[sup_msg;true]"
		fs[#fs + 1] = "field[0.70,9.20;11.95,0.82;sup_msg;;]"
		fs[#fs + 1] = "field_close_on_enter[sup_msg;false]"
		fs[#fs + 1] = UI.style_primary("sup_send")
		fs[#fs + 1] = "button[13.00,9.20;2.20,0.82;sup_send;Send]"
		fs[#fs + 1] = "button[15.38,9.20;2.07,0.82;sup_clear;New chat]"
		fs[#fs + 1] = "hypertext[0.55,10.16;16.90,0.52;sup_foot;<global size=12 color=" .. UI.MUTED .. ">"
			.. esc(online and "Live AI chat active — grounded in crystalminer docs (Mystery Lab spoilers blocked)."
				or "Chatting offline with instant replies — tap a suggestion above or ask a question!") .. "]"
	end

	return table.concat(fs)
end

local function show_support(name)
	if is_protected_window(name) then return false end
	if core.get_player_by_name(name) then
		core.show_formspec(name, SP.SUPPORT_FORM, cm.support_formspec(name))
		return true
	end
	return false
end

function cm.open_support(name, tab)
	if not can_open_window(name) then return false end
	local st = get_support(name)
	if type(tab) == "number" and tab >= 1 and tab <= 4 then st.tab = tab end
	return show_support(name)
end

---------------------------------------------------------------------------- persona chat formspec

function cm.persona_formspec(name)
	local st = get_persona(name)
	local meta = SP.PERSONA_META[st.persona] or SP.PERSONA_META.librarian
	local online = ai_status_text()
	local has_act = meta.action and meta.action.label ~= nil
	local act_w = has_act and math.max(3.90, math.min(5.35, #meta.action.label * 0.165 + 0.56)) or 0
	local short_loc = meta.title:gsub("%s*%b()", "")
	local short_badge = online
		and ("Online · " .. (tutor and tutor.model or "AI"))
		or "Offline · Instant"
	local sub_ht = esc(short_loc) .. " · <style color=" .. (online and UI.OK_TEXT or UI.WARN_TEXT) .. ">" .. esc(short_badge) .. "</style>"
	local fs = {
		UI.preamble(17.0, 10.8),
		UI.header(17.0, st.npc_name, sub_ht, {
			title_color = meta.accent, sub_size = 12, sub_raw = true, close_name = "p_close",
			reserve_right = has_act and (act_w + 0.20) or 0, left_pad = 1.24,
		}),
		"box[0.55,0.41;1.04,1.04;" .. UI.WELL .. "]",
		"image[0.82,0.42;0.50,1.00;" .. core.formspec_escape(meta.portrait or "crystalminer_npc_librarian_front.png") .. "]",
		UI.style_primary("p_send"),
		UI.style_accent("p_action"),
	}
	if has_act then
		fs[#fs + 1] = string.format("button[%.2f,0.55;%.2f,0.75;p_action;%s]",
			14.40 - act_w, act_w, core.formspec_escape(meta.action.label))
	end
	fs[#fs + 1] = "box[0.35,1.65;16.30,6.45;" .. UI.WELL .. "]"
	fs[#fs + 1] = render_chat_scroll("p_m", 0.48, 1.75, 15.65, 6.25, "p_scroll",
		st.msgs, string.format(meta.welcome, name), st.npc_name, meta.accent, st.waiting, st.notice)
	for i, q in ipairs(meta.suggestions) do
		local x = 0.35 + (i - 1) * 5.50
		fs[#fs + 1] = string.format("button[%.2f,8.28;5.30,0.68;pq_%d;%s]",
			x, i, core.formspec_escape(q))
	end
	fs[#fs + 1] = "box[0.35,9.12;11.65,0.82;" .. UI.WELL .. "]"
	fs[#fs + 1] = "style[p_msg;border=false;bgcolor=" .. UI.WELL .. ";textcolor=" .. UI.TEXT .. "]"
	fs[#fs + 1] = "set_focus[p_msg;true]"
	fs[#fs + 1] = "field[0.50,9.12;11.35,0.82;p_msg;;]"
	fs[#fs + 1] = "field_close_on_enter[p_msg;false]"
	fs[#fs + 1] = "button[12.18,9.12;2.15,0.82;p_send;Send]"
	fs[#fs + 1] = "button[14.50,9.12;2.15,0.82;p_new;New chat]"
	fs[#fs + 1] = "hypertext[0.35,10.08;16.30,0.52;p_foot;<global size=12 color=" .. UI.MUTED .. ">"
		.. esc(online and "Live AI chat active — grounded in museum lessons (quiz answers & Mystery Lab spoilers blocked)."
			or "Chatting offline with instant replies — tap a suggestion above or ask a question!") .. "]"
	return table.concat(fs)
end

local function show_persona(name)
	if is_protected_window(name) then return false end
	if core.get_player_by_name(name) then
		core.show_formspec(name, SP.PERSONA_FORM, cm.persona_formspec(name))
		return true
	end
	return false
end

--- Opens interactive chat for Archivist Clara ("librarian"), Barista Matteo ("barista"),
-- Scout Nova ("scout"), Concierge Aura ("support"), or Prism ("prism").
function cm.open_persona_chat(name, persona_id, npc_name)
	local id = type(persona_id) == "string" and persona_id:lower() or "librarian"
	if id == "prism" then
		if not can_open_window(name) then return false end
		if cm.open_tutor then return cm.open_tutor(name) end
		return false
	end
	if id == "support" then
		return cm.open_support(name, 4)
	end
	if not can_open_window(name) then return false end
	local resolved = normalize_persona_id(id) or "librarian"
	active_persona[name] = resolved
	get_persona(name, resolved, npc_name)
	return show_persona(name)
end

---------------------------------------------------------------------------- shared send pipeline

local MAX_CHAT_CHARS = 300

local function check_chat_length(text)
	if T and type(T.check_length) == "function" then
		return T.check_length(text)
	end
	if utf8_chars(text) > MAX_CHAT_CHARS then
		return "That is too long for the chat. Please keep it under " .. MAX_CHAT_CHARS .. " characters."
	end
	return nil
end

local function dispatch_chat(name, st, persona_id, speaker_name, form_id, redraw, text)
	text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then return redraw(name) end
	st.notice = nil
	local too_long = check_chat_length(text)
	if too_long then
		st.notice = too_long
		return redraw(name)
	end
	-- Offline mode: zero HTTP requests, instant deterministic reply.
	if not (tutor and tutor.on and T and http and tutor_cfg) then
		push_msg(st.msgs, "user", text)
		push_msg(st.msgs, "assistant", SP.offline_reply(persona_id, text))
		return redraw(name)
	end
	local ok, busy = T.try_start(tutor.limits, name, tutor.now())
	if not ok then
		st.notice = busy
		return redraw(name)
	end
	local history = {}
	for i, m in ipairs(st.msgs) do history[i] = m end
	push_msg(st.msgs, "user", text)
	st.waiting = true
	redraw(name)
	local tier = cm.progress and cm.progress(name).tier or 0
	local place = place_of(name)
	T.send_persona_chat(persona_id, http, tutor_cfg, history, text, tier, place,
		core.write_json, core.parse_json, function(answer, err)
			T.finish(tutor.limits, name)
			local cleaned = answer and T.strip_persona_label(answer, speaker_name) or nil
			local target_state
			if form_id == SP.SUPPORT_FORM then
				target_state = support_state[name]
				if not target_state and core.get_player_by_name(name) then
					target_state = get_support(name)
					push_msg(target_state.msgs, "user", text)
				end
			else
				local by_persona = persona_chats[name]
				target_state = by_persona and by_persona[persona_id] or nil
				if not target_state and core.get_player_by_name(name) then
					target_state = get_persona(name, persona_id, speaker_name)
					push_msg(target_state.msgs, "user", text)
				end
			end
			if target_state then
				target_state.waiting = false
				if cleaned then
					push_msg(target_state.msgs, "assistant", cleaned)
				else
					push_msg(target_state.msgs, "error", err or "Could not reach the AI backend.")
				end
			end
			if not core.get_player_by_name(name) then return end
			local same_open = cm.window_open and cm.window_open(name) == form_id
				and (form_id ~= SP.PERSONA_FORM or active_persona[name] == persona_id)
				and (form_id ~= SP.SUPPORT_FORM or (target_state and target_state.tab == 4))
			if same_open then
				redraw(name)
			else
				local chat_text = cleaned and (cleaned:gsub("%*%*(.-)%*%*", "%1"))
					or err or "Could not reach the AI backend."
				core.chat_send_player(name, core.colorize("#5EEAD4", speaker_name .. ": ") .. chat_text)
			end
		end)
end

---------------------------------------------------------------------------- callbacks & commands

core.register_chatcommand("support", {
	params = "[controls|faq|ai|ask]",
	description = "Open the Support Concierge (controls, campus warps, offline FAQ, AI setup, help chat)",
	func = function(name, param)
		local p = (param or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
		local tab = ({ controls = 1, waypoints = 1, faq = 2, ai = 3, setup = 3, ask = 4, chat = 4 })[p]
		cm.open_support(name, tab)
		return true
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= SP.SUPPORT_FORM and formname ~= SP.PERSONA_FORM then return false end
	if fields.quit then return true end
	local name = player:get_player_name()
	if not can_open_window(name) then return true end
	if formname == SP.SUPPORT_FORM then
		local st = get_support(name)
		for i = 1, 4 do
			if fields["tab_" .. i] then
				st.tab = i
				show_support(name)
				return true
			end
		end
		if fields.open_map then
			if cm.open_map then
				cm.open_map(name)
			else
				core.close_formspec(name, SP.SUPPORT_FORM)
			end
			return true
		end
		if fields.btn_home then
			core.close_formspec(name, SP.SUPPORT_FORM)
			if cm.teleport then
				local ok, msg = cm.teleport(name, "foyer")
				if not ok and msg then core.chat_send_player(name, core.colorize("#FFFF60", msg)) end
			end
			return true
		end
		for k in pairs(fields) do
			local dest = k:match("^warp_(.+)$")
			if dest then
				core.close_formspec(name, SP.SUPPORT_FORM)
				if cm.teleport then
					local ok, msg = cm.teleport(name, dest)
					if not ok and msg then
						core.chat_send_player(name, core.colorize("#FFFF60", msg))
					end
				end
				return true
			end
		end
		if fields.sup_clear then
			if not st.waiting then st.msgs, st.notice = {}, nil end
			show_support(name)
			return true
		end
		for i, q in ipairs(SP.PERSONA_META.support.suggestions) do
			if fields["sq_" .. i] then
				dispatch_chat(name, st, "support", SP.PERSONA_META.support.name, SP.SUPPORT_FORM, show_support, q)
				return true
			end
		end
		if fields.sup_send or fields.key_enter_field == "sup_msg" then
			dispatch_chat(name, st, "support", SP.PERSONA_META.support.name, SP.SUPPORT_FORM, show_support, fields.sup_msg)
			return true
		end
		return true
	end

	-- SP.PERSONA_FORM
	local st = get_persona(name)
	local meta = SP.PERSONA_META[st.persona] or SP.PERSONA_META.librarian
	if fields.p_action and meta.action then
		local act = meta.action
		local fn = act.fn and cm[act.fn] or nil
		if type(fn) == "function" then
			if act.arg ~= nil then
				fn(name, act.arg)
			else
				fn(name)
			end
		else
			core.close_formspec(name, SP.PERSONA_FORM)
			core.chat_send_player(name, "[" .. st.npc_name .. "]: That landmark activity is nearby — explore the room!")
		end
		return true
	end
	if fields.p_new then
		if not st.waiting then st.msgs, st.notice = {}, nil end
		show_persona(name)
		return true
	end
	for i, q in ipairs(meta.suggestions) do
		if fields["pq_" .. i] then
			dispatch_chat(name, st, st.persona, st.npc_name, SP.PERSONA_FORM, show_persona, q)
			return true
		end
	end
	if fields.p_send or fields.key_enter_field == "p_msg" then
		dispatch_chat(name, st, st.persona, st.npc_name, SP.PERSONA_FORM, show_persona, fields.p_msg)
		return true
	end
	return true
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	support_state[name] = nil
	persona_chats[name] = nil
	active_persona[name] = nil
end)

cm.support_offline_reply = SP.offline_reply
return SP
