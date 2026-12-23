-- Pure Lua 27-NPC roster for crystalminer (museum core, AI personas, museum/campus characters,
-- and selected symmetry-world guides). Zero Luanti `core` calls so tests run standalone in LuaJIT.
--
-- Facing convention: for Luanti `visual = "cube"` entities whose front face is `+X` (index 3 of
-- `{ top, bottom, front, back, side_l, side_r }`), `set_yaw(theta)` rotates `+X` to
-- `(cos(theta), sin(theta))` in `(x=east, z=north)` — matching Three.js `mesh.rotation.y = theta`.

local R = {}

R.YAW = {
	e = 0,
	n = math.pi / 2,
	w = math.pi,
	s = 3 * math.pi / 2,
}

R.SKINS = {
	"npc_support",
	"npc_librarian",
	"npc_barista",
	"npc_scout",
	"npc_shop",
	"npc_curator",
	"npc_scientist",
	"npc_gardener",
	"npc_tourist",
	"npc_student",
	"npc_astronomer",
	"npc_scholar",
	"npc_hiker",
	"npc_artist",
	"npc_twin_l",
}

local FACES = { "top", "bottom", "front", "back", "side_l", "side_r" }

--- Returns the 6-element Luanti cube texture list `{ +Y, -Y, +X, -X, +Z, -Z }` for a skin.
function R.textures(skin)
	if skin == "npc_desk" then
		return {
			"crystalminer_npc_desk_top.png", "crystalminer_npc_desk_top.png",
			"crystalminer_npc_desk_side.png", "crystalminer_npc_desk_face.png",
			"crystalminer_npc_desk_side.png", "crystalminer_npc_desk_side.png",
		}
	end
	if skin == "npc_visitor" then
		return {
			"crystalminer_npc_visitor_side.png", "crystalminer_npc_visitor_side.png",
			"crystalminer_npc_visitor_face.png", "crystalminer_npc_visitor_side.png",
			"crystalminer_npc_visitor_side.png", "crystalminer_npc_visitor_side.png",
		}
	end
	local out = {}
	for i, face in ipairs(FACES) do
		out[i] = "crystalminer_" .. skin .. "_" .. face .. ".png"
	end
	return out
end

local Y = R.YAW

local RAW_LIST = {
	-- 1. Backward-compatible Information Desk guide (exact INFO_POS for selftest.lua parity).
	{
		id = "guide_desk",
		entity = "crystalminer:guide_npc",
		kind = "desk",
		role = "guide",
		persona = "prism",
		name = "Information desk",
		skin = "npc_desk",
		x = 28, y = 1, z = -40,
		yaw = 0,
		wander_radius = 0,
		zone = "information",
		infotext = "Information desk: click or punch to ask Prism",
		lines = {
			"I can help you find your way around the museum. Ask Prism, the AI tutor, anything.",
			"Visit Concierge Aura at the Foyer Help Desk or type /support for controls, campus warps, and AI setup.",
			"Press I for your progress board, or /tour for a ten-minute guided walk through crystalminer.",
		},
	},

	-- 2..9. Backward-compatible 8 Museum Visitors (exact slots, coordinates, and [Visitor]: prefix).
	{
		id = "visitor_1", slot = 1,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = -6, y = 1, z = -45,
		yaw = Y.n,
		wander_radius = 3,
		zone = "foyer",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"The Workshop is west of here. Try the Try-it Pad before you visit the galleries.",
			"Have you browsed The Unit Cell Shop? Toby insists a mole of souvenirs is a bulk discount.",
			"Concierge Aura at the east foyer desk can warp you anywhere on campus — or just type /support.",
		},
	},
	{
		id = "visitor_2", slot = 2,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = 10, y = 1, z = -20,
		yaw = Y.s,
		wander_radius = 3,
		zone = "gallery1",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"This is Gallery 1. Work out which operation made each copy, then try the quiz.",
			"I tested a chiral shape against Display A: no amount of spinning makes a left hand match a right hand!",
			"Look out the west and east Gallery 1 doors — they open right onto Bravais Park and the Royal Library.",
		},
	},
	{
		id = "visitor_3", slot = 3,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = -30, y = 1, z = -40,
		yaw = Y.w,
		wander_radius = 3,
		zone = "workshop",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"The Workshop has four levers: slide, turn, mirror and send a shape through its centre.",
			"Fun puzzle: build an achiral shape and pull lever M — its mirror twin matches after all!",
			"Every block in your inventory is free, and right-clicking empty air inside a region places blocks in mid-air.",
		},
	},
	{
		id = "visitor_4", slot = 4,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = 30, y = 1, z = -40,
		yaw = Y.e,
		wander_radius = 3,
		zone = "information",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"The information desk can point you to the galleries, the Workshop and the guided tour.",
			"Even when Prism is offline, the Words to Know wall and /books lecterns are packed with crystal lore.",
			"Try typing /guide to see every command in crystalminer, from /step to /whatsymmetry.",
		},
	},
	{
		id = "visitor_5", slot = 5,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = -30, y = 1, z = -15,
		yaw = Y.e,
		wander_radius = 3,
		zone = "gallery1",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"Look closely at the copies in Gallery 1. Can you name the symmetry operation that made each one?",
			"That regular tetrahedron sculpture nearby has point group -43m — the same site symmetry as carbon in diamond.",
			"Step through the west side doors to grab a Bravais espresso at Cafe Lattice!",
		},
	},
	{
		id = "visitor_6", slot = 6,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = 30, y = 1, z = -15,
		yaw = Y.w,
		wander_radius = 3,
		zone = "gallery1",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"I am collecting examples of translation, rotation, reflection and inversion. Which is your favourite?",
			"The -4 sculpture over here blows my mind: achiral, yet it has neither a mirror plane nor an inversion centre!",
			"Through the east side doors you will find the two-story Royal Crystallographic Library.",
		},
	},
	{
		id = "visitor_7", slot = 7,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = -33, y = 1, z = 10,
		yaw = Y.w,
		wander_radius = 3,
		zone = "gallery2",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"Gallery 2 tells the story of how people discovered crystal symmetry. Read the timeline from south to north.",
			"From Steno's quartz angles in 1669 to Shechtman's quasicrystals in 1982 — three centuries of geometry!",
			"Wait until you see the glowing crystal holograms further north in this gallery.",
		},
	},
	{
		id = "visitor_8", slot = 8,
		entity = "crystalminer:museum_visitor",
		kind = "visitor",
		role = "visitor",
		name = "Visitor",
		skin = "npc_visitor",
		x = 35, y = 1, z = 10,
		yaw = Y.w,
		wander_radius = 3,
		zone = "gallery3",
		infotext = "Museum visitor: click or punch to talk",
		lines = {
			"After Gallery 2, visit Gallery 3 to see crystal models, then continue north to the Portal Hall.",
			"Punch the gold clue crystal in front of each atomic model to test your neighbour counts!",
			"Copper, iron, rock salt and caesium chloride all share point group m-3m, yet their lattices differ.",
		},
	},

	-- 10..13. Four AI-Connected Persona NPCs (live AI when enabled; rich offline fallback when offline).
	{
		id = "concierge_aura",
		entity = "crystalminer:support_npc",
		kind = "support",
		role = "support",
		persona = "support",
		name = "Concierge Aura",
		skin = "npc_support",
		x = 16, y = 1, z = -49,
		yaw = Y.n,
		wander_radius = 0,
		zone = "foyer",
		infotext = "Concierge Aura (Help Desk): click or punch for /support",
		lines = {
			"Welcome to crystalminer! Click me or type /support for controls, campus warps, offline FAQ, and AI setup.",
			"Everything here works 100% offline by default — zero accounts or API keys needed to explore all 23 worlds.",
			"Want to visit the outdoor campus? Use /goto park, /goto cafe, /goto library, /goto observatory, /goto amphitheatre, or /goto promenade!",
			"Instructors can optionally connect Ollama, LM Studio, llama.cpp, hosted APIs, or tools/ai_bridge.py via the Connect AI tab.",
		},
	},
	{
		id = "archivist_clara",
		entity = "crystalminer:ai_persona_npc",
		kind = "ai_persona",
		role = "ai_persona",
		persona = "librarian",
		name = "Archivist Clara",
		skin = "npc_librarian",
		x = 86, y = 1, z = -15,
		yaw = Y.w,
		wander_radius = 0,
		zone = "library",
		infotext = "Archivist Clara (Royal Library): click or punch to chat",
		lines = {
			"Welcome to the Royal Crystallographic Library! Click any lectern or type /books to browse all 14 volumes.",
			"Please do not ask for Shelf 231 — Fedorov and Schoenflies settled that in 1891: there are only 230 space groups.",
			"Head up the east staircase to the mezzanine for our rare monographs on Hauy's calcite and Shechtman's quasicrystals.",
			"Ask me anything about crystal history, point groups, or our catalog — online or offline!",
		},
	},
	{
		id = "barista_matteo",
		entity = "crystalminer:ai_persona_npc",
		kind = "ai_persona",
		role = "ai_persona",
		persona = "barista",
		name = "Barista Matteo",
		skin = "npc_barista",
		x = -92, y = 1, z = -20,
		yaw = Y.e,
		wander_radius = 0,
		zone = "cafe",
		infotext = "Barista Matteo (Cafe Lattice): click or punch to chat",
		lines = {
			"Buongiorno! Cafe Lattice brews 14 Bravais blends fresh — sorry, no 5-fold croissants on a periodic menu!",
			"Every sugar crystal in my espresso jar has a chiral P2_1 screw axis — try stirring your reflection to match it.",
			"Grab a seat on the patio and chat with me about unit cells, chirality, or why snowflakes love 6-fold symmetry.",
			"If PhD Student Sam looks stressed over there, he crystallized the wrong enantiomorph again.",
		},
	},
	{
		id = "scout_nova",
		entity = "crystalminer:ai_persona_npc",
		kind = "ai_persona",
		role = "ai_persona",
		persona = "scout",
		name = "Scout Nova",
		skin = "npc_scout",
		x = -8, y = 1, z = 63,
		yaw = Y.n,
		wander_radius = 0,
		zone = "portal_hall",
		infotext = "Scout Nova (Portal Hall): click or punch for expedition tips",
		lines = {
			"Ready for an expedition? Punch any portal ahead to jump into 23 symmetry worlds or 6 atomic crystal exhibits!",
			"Pro tip: toggle /step on in a new world to watch each symmetry operation place its copy one by one.",
			"Heading into the Mystery Lab? My lips are sealed — build an asymmetric shape and hunt for axes, mirrors, and centres yourself!",
			"Not sure which portal matches your tier? Chat with me or press I to check your progress board.",
		},
	},

	-- 14..16. Museum Interior Deterministic Character NPCs (zero HTTP ever).
	{
		id = "shopkeeper_toby",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Shopkeeper Toby",
		skin = "npc_shop",
		x = -14, y = 1, z = -48,
		yaw = Y.n,
		wander_radius = 0,
		zone = "foyer",
		infotext = "Shopkeeper Toby (The Unit Cell Shop): click or punch to talk",
		lines = {
			"Welcome to The Unit Cell Shop! Order one unit cell, or upgrade to a mole — 6.02 x 10^23 formula units, terms by Avogadro.",
			"Good news for your wallet: every building block in crystalminer is already 100% free.",
			"Customers keep asking for 5-fold periodic tile coasters. I tell them to take it up with the crystallographic restriction!",
			"Check the vitrines beside the counter — amber and emerald crystal clusters, no polishing required.",
		},
	},
	{
		id = "docent_steno",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Docent Dr. Steno",
		skin = "npc_curator",
		x = -46, y = 1, z = 10,
		yaw = Y.e,
		wander_radius = 0,
		zone = "gallery2",
		infotext = "Docent Dr. Steno (Gallery 2): click or punch to talk",
		lines = {
			"Measure two quartz crystals, one giant and one lopsided: the angles between matching faces never budge. That was 1669!",
			"In 1784 Abbe Hauy dropped a friend's prized calcite crystal — and realized every shard broke along identical rhombohedra.",
			"By 1830 Hessel proved there are exactly 32 crystal classes, and 25 of them fit right onto this cubic block grid.",
			"Keep walking north to meet Laue, the Braggs, Rosalind Franklin, Dorothy Hodgkin, and Dan Shechtman's quasicrystals.",
		},
	},
	{
		id = "dr_ada_miller",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Dr. Ada Miller",
		skin = "npc_scientist",
		x = 14, y = 1, z = 55,
		yaw = Y.s,
		wander_radius = 0,
		zone = "gallery3",
		infotext = "Dr. Ada Miller (Gallery 3): click or punch to talk",
		lines = {
			"Spot the trap in caesium chloride: it looks body-centred, but Cs and Cl are different ions, so its lattice is primitive Pm-3m!",
			"Compare copper (Fm-3m, 12 nearest neighbours) with iron (Im-3m, 8) and diamond (Fd-3m, 4 tetrahedral carbon bonds).",
			"Every gold clue crystal in front of these models checks your neighbour counts — punch all six to complete /hunt.",
			"Crystallographers label crystal planes with Miller indices (hkl) — clean integers that come straight from the repeating lattice.",
		},
	},

	-- 17..24. Campus Grounds Deterministic Character NPCs (exact coordinates from #75/#78).
	{
		id = "gardener_flora",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Gardener Flora",
		skin = "npc_gardener",
		x = 16, y = 1, z = -86,
		yaw = Y.w,
		wander_radius = 2,
		zone = "park",
		infotext = "Gardener Flora (South Park): click or punch to talk",
		lines = {
			"I trimmed both 23-by-23 parterre gardens to exact 4mm symmetry — one stray flower petal and the whole committee notices!",
			"Notice the Bragg Reflecting Pool: the rectangular basin has mm2 symmetry, while the central obelisk and its four spouts are 4mm.",
			"Someone asked me to prune a periodic 5-fold hedge border. I handed them a pair of shears and wished them luck!",
			"Every mosaic medallion on campus honours a crystal rotation order: 2, 3, 4, or 6.",
		},
	},
	{
		id = "tourist_barnaby",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Lost Tourist Barnaby",
		skin = "npc_tourist",
		x = -18, y = 1, z = -86,
		yaw = Y.e,
		wander_radius = 2,
		zone = "park",
		infotext = "Lost Tourist Barnaby (South Park): click or punch to talk",
		lines = {
			"Excuse me, have you seen Space Group #231? Archivist Clara laughed when I asked, which seems suspicious...",
			"My guidebook promised a 5-fold periodic crystal pavilion, but every single garden here insists on 2-, 3-, 4-, or 6-fold!",
			"At least the Bragg Reflecting Pool is impossible to miss — and /goto help_desk always rescues me when I wander too far.",
			"Next stop on my itinerary: the 2-fold Hedge Maze west of the museum. Surely I cannot get lost in a symmetric maze!",
		},
	},
	{
		id = "phd_student_sam",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "PhD Student Sam",
		skin = "npc_student",
		x = -78, y = 1, z = -16,
		yaw = Y.w,
		wander_radius = 0,
		zone = "cafe",
		infotext = "PhD Student Sam (Cafe Lattice): click or punch to talk",
		lines = {
			"Three weeks growing single crystals, and I crystallized the wrong enantiomorph! No rotation can flip left into right.",
			"Matteo's espresso keeps me awake while I double-check handed screw axes: 3_1 vs 3_2 in quartz, 4_1 vs 4_3 in Spiral Tower.",
			"If chirality ever confuses you, build a lopsided L-shape on the Try-it Pad and hit lever M.",
			"Fun fact: a shape with -4 symmetry is achiral even though it has no mirror plane and no inversion centre!",
		},
	},
	{
		id = "astronomer_astrid",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Astronomer Astrid",
		skin = "npc_astronomer",
		x = 94, y = 1, z = 34,
		yaw = Y.s,
		wander_radius = 0,
		zone = "observatory",
		infotext = "Astronomer Astrid (Observatory): click or punch to talk",
		lines = {
			"Look straight up! Our dome's skylight mimics a 4-fold Laue diffraction pattern from an X-ray beam.",
			"Visible light is far too wide to resolve atoms — real X-ray diffraction uses wavelengths near 1 angstrom.",
			"Remember Bragg's law: 2d sin(angle) = n wavelengths. Constructive interference turns invisible lattices into bright spots.",
			"In 1912 Max von Laue proved crystals diffract X-rays, and a year later the Braggs solved rock salt and diamond!",
		},
	},
	{
		id = "reader_owen",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Quiet Reader Owen",
		skin = "npc_scholar",
		x = 80, y = 7, z = -15,
		yaw = Y.e,
		wander_radius = 0,
		zone = "library",
		infotext = "Quiet Reader Owen (Library Mezzanine): click or punch to talk",
		lines = {
			"Shh — best view in the library up here! Tap the mezzanine lecterns or type /books to read the rare monographs.",
			"I just finished Dan Shechtman's chapter: 10-fold diffraction spots from 5-fold order, paired by Friedel's law.",
			"Quasicrystals are ordered without being periodic — which is why they dodge the crystallographic restriction.",
			"Hauy's calcite story is my favourite: one clumsy drop in 1784 inspired the whole idea of a repeating unit cell.",
		},
	},
	{
		id = "maze_tessa",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Maze Wanderer Tessa",
		skin = "npc_hiker",
		x = -99, y = 1, z = 25,
		yaw = Y.w,
		wander_radius = 0,
		zone = "maze",
		infotext = "Maze Wanderer Tessa (2-Fold Hedge Maze): click or punch to talk",
		lines = {
			"You made it to the centre! Every corridor in this maze obeys exact 180-degree (2-fold) rotational symmetry.",
			"Notice how a 2-fold turn keeps left turns as left turns — unlike a mirror maze, it never swaps handedness.",
			"Every one of the four cardinal entrances reaches this emerald heart, and its twin path sits half a turn opposite.",
			"If you want a rest after the hedges, Cafe Lattice is just south and the Amphitheatre is just north!",
		},
	},
	{
		id = "prof_symmetry",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Orator Prof. Symmetry",
		skin = "npc_curator",
		x = -96, y = 2, z = 60,
		yaw = Y.n,
		wander_radius = 0,
		zone = "amphitheatre",
		infotext = "Orator Prof. Symmetry (Amphitheatre): click or punch to talk",
		lines = {
			"Friends, students, lattice-builders! 14 Bravais lattices, 32 point groups, 230 space groups — memorize the trinity!",
			"Precision matters in crystallography: dolomite sits in class -3, whereas calcite adds mirrors to reach -3m.",
			"Chalcopyrite belongs to class -42m, which contains a -4 rotoinversion axis — see the sculpture in Gallery 1!",
			"Take the stage, tap the lectern for Field Guide Habits, or test your own sculpture with /whatsymmetry in the Free Lab!",
		},
	},
	{
		id = "sculptor_renee",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Sculptor Renée",
		skin = "npc_artist",
		x = 0, y = 1, z = 108,
		yaw = Y.s,
		wander_radius = 2,
		zone = "promenade",
		infotext = "Sculptor Renée (North Promenade): click or punch to talk",
		lines = {
			"Welcome to the North Promenade! The same m-3m cubic symmetry can grow as a cube, an octahedron, or a dodecahedron.",
			"Did you spot the four new exact sculptures in Gallery 1 and the Portal Hall? Every block satisfies S.detect() strictly.",
			"Carving a chiral 222 sculpture is pure joy: three perpendicular 2-fold axes, zero mirrors, zero inversion!",
			"Steno was right — grow a crystal fast or slow, its habit changes, yet the interfacial angles remain timeless.",
		},
	},

	-- 25..27. Selected Symmetry World Character NPCs (arrival plaza edge; NEVER in Mystery Lab).
	{
		id = "mirror_leo",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Mirror Twin Leo",
		skin = "npc_twin_l",
		x = 396, y = 1, z = 374,
		yaw = Y.e,
		wander_radius = 0,
		world_id = "mirror_plaza",
		zone = "mirror_plaza",
		infotext = "Mirror Twin Leo (Mirror Plaza): click or punch to talk",
		lines = {
			"Welcome to Mirror Plaza! Build on one side of the mirror plane and watch your twin appear on the other.",
			"Place a block right ON the mirror plane and count how many appear — just 1, because it reflects onto itself!",
			"Notice both twin gazebos keep identical colours across the mirror plane: pure reflection m, no colour swap.",
			"Try building a letter like L or R off the plane — reflection reverses handedness, turning a left hand into a right hand.",
		},
	},
	{
		id = "architect_hugo",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Impossible Architect Hugo",
		skin = "npc_artist",
		x = 884, y = 1, z = 694,
		yaw = Y.w,
		wander_radius = 0,
		world_id = "impossible_room",
		zone = "impossible_room",
		infotext = "Impossible Architect Hugo (Impossible Room): click or punch to talk",
		lines = {
			"I tried to draft a 6-fold pavilion on cubes, then a 5-fold floor — mathematics won both arguments!",
			"Periodic lattices allow only 1-, 2-, 3-, 4-, and 6-fold axes. A 3D cubic block grid drops 6-fold too, leaving 25 of 32 point groups.",
			"Want to see how nature sidesteps the periodic rule? Check the Quasicrystal Nook lectern for Dan Shechtman's discovery.",
			"Of the 17 wallpaper plane groups, 12 fit a square block grid; the other 5 require 3-fold or 6-fold rotations.",
		},
	},
	{
		id = "mentor_kai",
		entity = "crystalminer:character_npc",
		kind = "character",
		role = "character",
		name = "Studio Mentor Kai",
		skin = "npc_scientist",
		x = 884, y = 1, z = 856,
		yaw = Y.w,
		wander_radius = 0,
		world_id = "free_lab",
		zone = "free_lab",
		infotext = "Studio Mentor Kai (Free Lab): click or punch to talk",
		lines = {
			"Welcome to the Free Lab! Use /symmetry <symbol> like /symmetry 4mm or /symmetry -4 to change this room's group.",
			"Build freely under /symmetry 1, then run /whatsymmetry to check the exact point group of your creation!",
			"Up for a puzzle? Type /challenge for four curated targets — crafting pure -4 without accidental mirrors is a classic.",
			"Need a clean slate? Type /clearlab anytime, or peek at the Drafting Studio lectern for mirror and inversion riddles.",
		},
	},
}

R.list = {}
local by_id = {}
for i, entry in ipairs(RAW_LIST) do
	local copy = {}
	for k, v in pairs(entry) do copy[k] = v end
	copy.message = entry.lines[1]
	copy.textures = R.textures(entry.skin)
	R.list[i] = copy
	by_id[copy.id] = copy
end

--- Looks up an NPC spec by unique string id.
function R.by_id(id)
	return by_id[id]
end

--- Returns the 24 museum + campus NPCs (excluding symmetry-world NPCs) for cmdump / web export.
function R.museum_campus()
	local out = {}
	for _, entry in ipairs(R.list) do
		if not entry.world_id then out[#out + 1] = entry end
	end
	return out
end

--- Returns the 3 symmetry-world NPCs (world_id ~= nil).
function R.world_npcs()
	local out = {}
	for _, entry in ipairs(R.list) do
		if entry.world_id then out[#out + 1] = entry end
	end
	return out
end

return R
