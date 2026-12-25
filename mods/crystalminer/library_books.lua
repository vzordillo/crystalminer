-- Interactive crystallography books for crystalminer: 14 short, cheeky, scientifically accurate
-- field guides and stories placed on lecterns throughout the museum, campus, and symmetry worlds.
--
-- Pure Lua data + layout helpers when required outside Luanti (tests/test_books.lua); attaches
-- cm.BOOKS, cm.open_book, the paginated "crystalminer:book" formspec, and /books when running
-- inside Luanti. Strictly refuses to overwrite active quiz, assessment, prediction, or clue
-- dialogs.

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

local B = {}

B.FORM = "crystalminer:book"

-- Dialogs that must never be interrupted or overwritten by a lectern click or /books.
B.BLOCKED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

B.list = {
	{
		id = "museum_primer",
		title = "A Field Primer to crystalminer",
		subtitle = "How to read a museum built out of symmetry",
		author = "Museum Curatorial Staff",
		location = "Foyer",
		pages = {
			"## Welcome to the Building\n\n"
				.. "Inside crystalminer, symmetry is not a poster on a wall — it is a live rule of physics. "
				.. "Step through any portal in the north hall and every block you place is instantly echoed "
				.. "by the mathematical symmetry of that world.\n\n"
				.. "Before you charge straight into a kaleidoscope, start in the Foyer. West is the Workshop "
				.. "with the hands-on Try-it Pad; east is Visitor Information with Prism the AI tutor; north "
				.. "lies Gallery 1, where four displays test your eye on translation, rotation, reflection, "
				.. "and inversion.",
			"## House Rules & Etiquette\n\n"
				.. "1. Walk with W A S D, press K to fly, J to go fast, V for the corner minimap, and I for your progress board.\n"
				.. "2. Every block in your hotbar is free, and none of the museum walls can be pocketed as souvenirs.\n"
				.. "3. Please do not lick the halite sculpture in Visitor Information. Yes, rock salt is NaCl, "
				.. "and no, it is not a condiment.\n"
				.. "4. Need a visual map, quick warps, or AI setup? Type /map, type /support, or chat with "
				.. "Concierge Aura at the Foyer Help Desk.",
			"## Beyond the Front Doors\n\n"
				.. "Slip through Gallery 1's side doors to explore the Campus: South Symmetry Park and the Bragg "
				.. "Reflecting Pool, Café Lattice and the 2-fold Hedge Maze to the west, the Royal Library and "
				.. "X-Ray Observatory to the east, and the North Crystal Promenade.\n\n"
				.. "Keep walking (or use /map) to reach **Symmetry Town** — Market Square, the Clock Tower, "
				.. "Botanical Glasshouse, Synchrotron Ring Lab, Artisans' Quarter, and Crystal Bell Tower — plus "
				.. "the **Underground Crystal Mine** and its 4 giant Geode Caverns! Type /books anywhere to read.",
		},
	},
	{
		id = "chirality_hands",
		title = "Left Hand, Right Hand, Mirror Twin",
		subtitle = "A Workshop guide to chirality and handedness",
		author = "Workshop Bench Notes",
		location = "Workshop",
		pages = {
			"## Why Gloves Do Not Swap\n\n"
				.. "Hold your left hand in front of your face and rotate it any way you like. Spin it, flip it, "
				.. "carry it across the room — it stubbornly remains a left hand. Translations and rotations are "
				.. "**proper** operations: they preserve handedness.\n\n"
				.. "Now hold your left hand up to a mirror. A right hand waves back. Reflections, inversions (-1), "
				.. "and rotoinversions (-4, -3, -6) are **improper** operations: they reverse handedness.",
			"## Testing Chirality at the Try-it Pad\n\n"
				.. "An object is **chiral** if no rotation or translation can ever make it match its own mirror "
				.. "image. Try building a non-planar 3D corner with three unequal arms — forward, sideways, and UP — "
				.. "in the YOUR SHAPE box, then punch lever M (mirror) or I (inversion): the COPY box shows an "
				.. "opposite-handed twin.\n\n"
				.. "Now replace it with a plain straight row of three blocks and punch M again. Because the row "
				.. "already has an improper symmetry of its own, it is **achiral** — the copy matches the original.",
			"## The -4 Plot Twist\n\n"
				.. "Many textbooks tempt beginners into thinking 'achiral means it has a mirror plane or an "
				.. "inversion centre.' Close, but not quite! A shape with exact rotoinversion symmetry **-4** "
				.. "(like the sculpture in Gallery 1) has NO mirror plane and NO inversion centre, yet it is "
				.. "still achiral because -4 itself is an improper operation.\n\n"
				.. "In real minerals, quartz grows in genuinely chiral left- and right-handed forms built around "
				.. "3_1 and 3_2 screw axes, so Nature herself keeps separate left and right drawers.",
		},
	},
	{
		id = "symmetry_cheat_sheet",
		title = "Hermann-Mauguin Without Tears",
		subtitle = "Pocket decoder for crystal symmetry symbols",
		author = "Visitor Information Desk",
		location = "Visitor Information",
		pages = {
			"## Reading the Code\n\n"
				.. "Crystallographers use **Hermann-Mauguin** notation so they do not have to write a paragraph "
				.. "every time they name a crystal:\n"
				.. "- **1, 2, 3, 4, 6**: n-fold rotation axes (turn by 360/n degrees).\n"
				.. "- **m**: a mirror plane.\n"
				.. "- **-1**: an inversion centre, sending (x, y, z) to (-x, -y, -z).\n"
				.. "- **-3, -4, -6**: rotoinversion (rotate by 360/n degrees, then invert). Note that -2 is the same as m.\n"
				.. "- **/**: 'with a mirror perpendicular to', as in **2/m**.",
			"## Counting the Families\n\n"
				.. "In three dimensions, exactly **32 crystallographic point groups** (crystal classes) can "
				.. "coexist with a periodic lattice. On the cubic block grid of crystalminer, **25** of those "
				.. "32 point groups can be built exactly; the 7 hexagonal classes need a 6-fold or -6 axis, "
				.. "which rotates a square grid off its own lattice points.\n\n"
				.. "For repeating 2D patterns like tiled floors, there are **17 plane groups** in total — and "
				.. "**12** of them fit a square block grid.",
			"## Handy Commands in crystalminer\n\n"
				.. "- **/step** watches each symmetry copy appear one operation at a time, labelled by name.\n"
				.. "- **/byhand** turns off automatic copying so you can place every image yourself.\n"
				.. "- **/whatsymmetry** computes the exact 3D point group of whatever cluster you built.\n"
				.. "- **/elements** toggles glowing symmetry markers (lenses for 2-fold, triangles for 3-fold, "
				.. "squares for 4-fold, purple square-with-lens for -4, blue sheets for mirrors, white discs for -1).\n"
				.. "- **/explain** reopens the guide for your current room or world.",
		},
	},
	{
		id = "timeline_footnotes",
		title = "Footnotes to Three Centuries of Crystals",
		subtitle = "The cheeky margin notes behind Gallery 2",
		author = "Dr. Steno's Archive",
		location = "Gallery 2",
		pages = {
			"## 1669 to 1891: Angles Before Atoms\n\n"
				.. "Long before anyone saw an atom, crystal detectives cracked the math from flat faces alone:\n"
				.. "- **1669, Steno**: fat quartz or skinny quartz, matching face angles never budge.\n"
				.. "- **1784, Haüy**: dropped a friend's prized calcite (~1781), blamed tiny stacked blocks, and invented the unit cell!\n"
				.. "- **1830, Hessel**: proved only **32** point groups exist (then waited decades to be noticed).\n"
				.. "- **1848, Bravais**: counted all **14** 3D lattices.\n"
				.. "- **1891, Fedorov & Schoenflies**: capped space groups at **230** — leaving Shelf 231 empty.",
			"## 1912 to 1964: X-Rays Turn the Lights On\n\n"
				.. "- **1912, Max von Laue** (with Friedrich & Knipping) aimed X-rays through a crystal and caught sharp spots — proving X-rays are waves and crystals are atomic grids.\n"
				.. "- **1913, W. H. & W. L. Bragg**: 22-year-old Lawrence solved table salt (no 'NaCl molecules'!) and diamond with his father.\n"
				.. "- **1935**: the first International Tables unified Hermann-Mauguin symbols.\n"
				.. "- **1953**: DNA diffraction (including Photo 51 by Rosalind Franklin & Raymond Gosling) revealed the double helix.\n"
				.. "- **1964, Dorothy Hodgkin**: Nobel Prize for penicillin and vitamin B12.",
			"## 1982 to 2014: Breaking the Oldest Rule\n\n"
				.. "- **1982, Dan Shechtman** caught sharp 10-fold spots from an alloy with 5-fold order — an **ordered** yet **non-periodic** **quasicrystal**. Critics scoffed ('only quasi-scientists!'), until experiments proved him right (2011 Nobel Prize).\n"
				.. "- **2014**: UNESCO marked the International Year of Crystallography, a century after Laue and the Braggs opened the atomic world.\n\n"
				.. "Stroll north along Gallery 2 to see every milestone paired with its own diagram.",
		},
	},
	{
		id = "space_groups_guide",
		title = "Same Cube, Different Crystal",
		subtitle = "How space groups tell atomic structures apart",
		author = "Dr. Ada Miller, Gallery 3",
		location = "Gallery 3",
		pages = {
			"## Why Point Group m-3m Is Not Enough\n\n"
				.. "Look around Gallery 3. Copper, Iron, Rock salt (NaCl), Caesium chloride (CsCl), Perovskite "
				.. "(SrTiO3), and Diamond all share the full cubic point group **m-3m** (48 operations). Yet "
				.. "copper conducts electricity, salt dissolves in soup, and diamond scratches steel.\n\n"
				.. "What separates them is their **space group**: the full recipe combining a Bravais lattice "
				.. "(primitive **P**, body-centred **I**, or face-centred **F**) with point operations, screw "
				.. "axes, and glide planes.",
			"## The Caesium Chloride Trap\n\n"
				.. "Every first-year student falls for this once — let us save you the trip. Iron has iron atoms "
				.. "at the cube corners AND an identical iron atom at the cube centre, so its lattice is genuinely "
				.. "body-centred (**Im-3m**, 8 nearest neighbours).\n\n"
				.. "Caesium chloride has chloride ions at the corners and a caesium ion at the centre. Because "
				.. "the centre holds a DIFFERENT species, sliding from corner to centre is NOT a lattice "
				.. "translation. CsCl has a **primitive** cubic lattice (**Pm-3m**), with a two-ion motif!",
			"## Diamond and the -43m Carbon Site\n\n"
				.. "Copper (**Fm-3m**, 12 neighbours) and Rock salt (**Fm-3m**, 6 Cl around each Na) share a "
				.. "face-centred cubic lattice, while Perovskite (**Pm-3m**) nests each Ti inside an octahedron "
				.. "of 6 oxygens.\n\n"
				.. "Diamond lives in space group **Fd-3m**: its 'd' denotes diamond glide planes, and every "
				.. "carbon atom sits at a tetrahedral site of local symmetry **-43m**, bonded tightly to 4 "
				.. "neighbours. Punch the gold clue crystals in Gallery 3 to test your neighbour counts!",
		},
	},
	{
		id = "portal_field_guide",
		title = "Portal Hall Traveler's Field Guide",
		subtitle = "Packing list for all 23 symmetry worlds",
		author = "Scout Nova, Portal Hall",
		location = "Portal Hall",
		pages = {
			"## Tiers 1 & 2: Building Your Intuition\n\n"
				.. "The Portal Hall arranges all 23 worlds from west to east in four tiers:\n"
				.. "- **Tier 1 (Single Operations)**: Mirror Plaza (m), Twofold Yard (2), Fourfold Tower (4), "
				.. "Inversion Core (-1), and Translation Hall (P1). One symmetry rule at a time.\n"
				.. "- **Tier 2 (Combining Operations)**: Twin Mirrors (mm2 — two perpendicular mirrors create "
				.. "a 2-fold axis!), Monoclinic Cube (2/m — axis plus mirror creates -1!), Square Court (4mm), "
				.. "and Orthorhombic Cube (mmm).",
			"## Tier 3: Three Dimensions & Forbidden Turns\n\n"
				.. "- **Diagonal Cube (3)**: a 3-fold axis running straight along the cube body diagonal.\n"
				.. "- **Rotoinversion Room (-4)**: turn 90 degrees, then invert. Real mineral chalcopyrite "
				.. "(class -42m) contains this exact -4 symmetry!\n"
				.. "- **Bar-Three Room (-3)**: 3-fold plus inversion, seen in dolomite (-3; calcite adds mirrors "
				.. "to reach -3m).\n"
				.. "- **Kaleidoscope (m-3m)**: all 48 operations of the cube.\n"
				.. "- **Impossible Room (1)**: why periodic lattices forbid 5-fold turns and cubic grids drop 6-fold.",
			"## Tier 4: Lattices, Tiles, Free Lab & One Mystery\n\n"
				.. "- **Screws & Glides**: Screw Hall (P2_1), Glide Hall (Pa), and Spiral Tower (P4_1 — a handed "
				.. "4-step helix akin to quartz's 3_1/3_2 screws and protein lysozyme).\n"
				.. "- **Tile Gardens**: Mirror Tiles (pmm), Glide Tiles (pgg), Pinwheel Tiles (p4), and Weave Tiles (p4g).\n"
				.. "- **Free Lab (1)**: dial any grid-compatible group with /symmetry <symbol>.\n"
				.. "- **Mystery Lab (?)**: strictly classified! Build a lopsided shape off-centre, count copies, "
				.. "spot axes and mirrors, and check via /quiz (use /whatsymmetry afterward to verify builds!).",
		},
	},
	{
		id = "space_groups_230",
		title = "Why 230 — and Why Shelf 231 Is Empty",
		subtitle = "A complete census of three-dimensional crystal symmetries",
		author = "Archivist Clara",
		location = "Royal Library (1F) & Translation Hall",
		pages = {
			"## The Pyramid of Crystal Counts\n\n"
				.. "Tourists in the South Park occasionally ask where to find Space Group #231. Save them the "
				.. "hike: it does not exist. In three-dimensional Euclidean space, every periodic crystal obeys "
				.. "a remarkably tight ladder of exact numbers:\n"
				.. "- **7** crystal systems (triclinic, monoclinic, orthorhombic, tetragonal, trigonal, "
				.. "hexagonal, cubic).\n"
				.. "- **14** Bravais lattices (Auguste Bravais, 1848).\n"
				.. "- **32** crystallographic point groups (Johann Hessel, 1830).\n"
				.. "- **230** crystallographic space groups (Fedorov & Schoenflies, 1891; Barlow, 1894).",
			"## Adding Screws and Glides\n\n"
				.. "If you simply plug each of the 32 point groups onto compatible Bravais lattices, you get "
				.. "only **73 symmorphic** space groups — those built purely from lattice translations, "
				.. "rotations, mirrors, inversions, and rotoinversions.\n\n"
				.. "Allowing **screw axes** (rotate + fractional shift) and **glide planes** (reflect + "
				.. "fractional shift) unlocks the remaining **157 nonsymmorphic** space groups: 73 + 157 = 230!",
			"## 219 vs 230: Mind Your Handedness\n\n"
				.. "Of the 230 space groups, **65** contain only proper operations (no mirrors, glides, or "
				.. "inversions) — the **Sohncke groups**, where chiral molecules like proteins and sugars can "
				.. "crystallize.\n\n"
				.. "Within those 65 sit **11 enantiomorphic pairs** of opposite-handed screw groups, such as "
				.. "P4_1 with P4_3 and quartz's P3_1 2 1 with P3_2 2 1. If mirror twins count as one family, "
				.. "there are **219 affine types**; keeping left- and right-handed crystals distinct gives the famous **230**.",
		},
	},
	{
		id = "pentagon_tile_tragedy",
		title = "The Tragedy of the Regular Pentagon",
		subtitle = "Why periodic crystals ban 5-fold symmetry",
		author = "Royal Library Geometry Desk",
		location = "Royal Library (1F) & Impossible Room",
		pages = {
			"## The Tile Layer's Lament\n\n"
				.. "Try paving your kitchen floor with identical regular pentagons without leaving gaps or "
				.. "crushing corners. Each interior angle of a regular pentagon is 108 degrees. Three meet at "
				.. "324 degrees (leaving a 36-degree wedge of crumbs); four demand 432 degrees (overlapping "
				.. "into an architectural lawsuit).\n\n"
				.. "Equilateral triangles (60 deg), squares (90 deg), and regular hexagons (120 deg) divide "
				.. "360 degrees cleanly. Pentagons do not — and Café Lattice strictly refuses to bake 5-fold croissants.",
			"## The 3-Line Proof\n\n"
				.. "Let **a** be the shortest nonzero translation vector of a periodic lattice, and suppose the "
				.. "lattice stays unchanged under a rotation by angle theta = 360/n degrees.\n\n"
				.. "Rotating **a** by +theta and -theta gives two more lattice vectors of length |a|. Their "
				.. "sum points along **a** with length **|2 cos(theta)| * |a|**, so **2 cos(theta)** MUST be "
				.. "an integer! The only integers between -2 and +2 are -2, -1, 0, 1, 2, which allow ONLY:\n"
				.. "**n = 1, 2, 3, 4, or 6**. Never 5, never 7, never 8!",
			"## Why crystalminer Drops 6-Fold Too\n\n"
				.. "Our world is built on a 3D **cubic grid of square blocks**. You can turn a cubic grid by "
				.. "90 degrees (4-fold), 180 degrees (2-fold), or 120 degrees about a cube diagonal (3-fold) "
				.. "and every corner lands cleanly on another block.\n\n"
				.. "A 60-degree turn (6-fold) needs a hexagonal lattice — on a square grid it sends corners to "
				.. "irrational coordinates involving sqrt(3)/2. That is why 25 of the 32 point groups and 12 of "
				.. "the 17 plane groups fit a cubic block world exactly.",
		},
	},
	{
		id = "bragg_dinner_table",
		title = "Bragg's Law at the Dinner Table",
		subtitle = "How a father and his 22-year-old son read atoms",
		author = "Bragg Pool & Library Archive",
		location = "Royal Library (1F)",
		pages = {
			"## The Simplest Formula in X-Ray Science\n\n"
				.. "In 1912, Max von Laue's diffraction photographs electrified physics, yet interpreting the "
				.. "constellation of spots looked daunting. Then 22-year-old William Lawrence Bragg pictured "
				.. "crystal layers acting like partly silvered parallel mirrors spaced a distance **d** apart.\n\n"
				.. "Waves bouncing off neighbouring planes reinforce only when the extra path length equals a "
				.. "whole number of wavelengths:\n"
				.. "**2 d sin(theta) = n * lambda**\n"
				.. "where theta is the grazing angle, lambda the X-ray wavelength, and n = 1, 2, 3, ...",
			"## Solving Rock Salt and Diamond\n\n"
				.. "Together with his father, William Henry Bragg — who built the X-ray spectrometer — the "
				.. "younger Bragg turned diffraction angles into exact atomic coordinates. In 1913 they solved "
				.. "rock salt (NaCl), startling chemists who expected isolated 'NaCl molecules' inside the salt "
				.. "crystal: instead, every Na ion sat surrounded symmetrically by 6 Cl ions!\n\n"
				.. "Soon after, they solved diamond's tetrahedral carbon network. In 1915 father and son shared "
				.. "the Nobel Prize in Physics — Lawrence (at age 25) remains the youngest science laureate in history.",
			"## Standing by the Reflecting Pool\n\n"
				.. "Out in South Park, the Bragg Reflecting Pool honours their equation in marble and water. "
				.. "Visible light ripples nicely on its surface, though its wavelength (4,000 to 7,000 Å) is "
				.. "thousands of times too wide to satisfy Bragg's law for atomic planes ~2 Å apart.\n\n"
				.. "Try the interactive **Bragg's Law Lab** chalkboard beside the pool to tune diffraction peaks "
				.. "yourself, or visit the east X-Ray Observatory to run the **Observatory Diffractometer** "
				.. "beneath its Laue-spot skylight!",
		},
	},
	{
		id = "mirror_inversion_riddles",
		title = "Five Symmetry Riddles to Argue Over Coffee",
		subtitle = "Brain-teasers for Free Lab builders",
		author = "Café Lattice Napkin Collection",
		location = "Royal Library (1F) & Free Lab",
		pages = {
			"## Riddle 1: The Sneaky Bathroom Mirror\n\n"
				.. "**Q:** Why does a flat mirror seem to swap left and right, yet leave your head at the top and "
				.. "your feet at the bottom?\n\n"
				.. "**A:** It does NOT swap left and right! A mirror strictly reverses **front and back** along the "
				.. "direction perpendicular to the glass. Your east hand stays east and your head stays up; it "
				.. "is our habit of mentally spinning ourselves around to stand inside the mirror that makes "
				.. "left and right appear traded.",
			"## Riddle 2 & 3: Hidden Freebies\n\n"
				.. "**Q2:** Stand between two mirror walls meeting at 90 degrees (like Twin Mirrors, mm2). What "
				.. "third symmetry operation sneaks in for free?\n"
				.. "**A2:** A **2-fold rotation** (180 degrees) around the line where the two mirrors meet! Two "
				.. "reflections compose into a rotation by twice the angle between the planes.\n\n"
				.. "**Q3:** Combine a 2-fold axis with a mirror perpendicular to it (2/m). What arrives uninvited?\n"
				.. "**A3:** An **inversion centre (-1)** right where the axis pierces the mirror!",
			"## Riddle 4 & 5: Achiral Without Mirrors, Chiral With Three Axes\n\n"
				.. "**Q4:** Can a 3D sculpture have NO mirror plane and NO inversion centre, yet still be achiral?\n"
				.. "**A4:** YES! Rotoinversion **-4** (see our sculpture in Gallery 1) maps the sculpture onto its "
				.. "own mirror image in a single combined turn-and-invert move.\n\n"
				.. "**Q5:** Does **222** (three perpendicular 2-fold axes, Portal Hall) create an inversion centre?\n"
				.. "**A5:** NO! Combining proper rotations ONLY ever produces proper rotations, so 222 is purely "
				.. "chiral. Test all five riddles in the Free Lab with /whatsymmetry!",
		},
	},
	{
		id = "hauy_dropped_calcite",
		title = "The Day Haüy Dropped the Calcite",
		subtitle = "How one clumsy moment invented the unit cell",
		author = "Rare Book Mezzanine",
		location = "Royal Library (2F Mezzanine)",
		pages = {
			"## The Most Productive Accident in Mineralogy\n\n"
				.. "Around 1781, Abbé René-Just Haüy was admiring a friend's prized six-sided prism of calcite "
				.. "(CaCO3) when it slipped from his fingers and shattered on the floor. Mortified, Haüy knelt "
				.. "to gather the pieces — and froze.\n\n"
				.. "Every broken shard was bounded by smooth, tilted rhombohedral faces matching the exact "
				.. "cleavage angles of classic Iceland spar. Haüy deliberately broke more crystals (of his own "
				.. "this time) and found the same rhombohedral nucleus hiding inside every calcite habit.",
			"## Little Blocks, Smooth Faces\n\n"
				.. "In 1784 Haüy proposed that every crystal is built by stacking identical microscopic blocks "
				.. "— *molécules intégrantes* — in neat rows. Drop one row per layer as you stack cubes, and "
				.. "a stepped pyramid forms an octahedron, just like the large light-grey model in Gallery 2.\n\n"
				.. "Because real atoms are only a few angstroms wide, billions of tiny steps vanish to the "
				.. "human eye, producing razor-sharp flat faces at fixed rational angles.",
			"## Calcite (-3m) vs Dolomite (-3)\n\n"
				.. "Modern science replaced Haüy's bricks with a **periodic lattice plus an atomic motif**.\n\n"
				.. "**Calcite** (CaCO3) crystallizes in space group **R-3c** (macroscopic point group **-3m**). "
				.. "At the atomic scale it has no pure vertical mirrors — only **c-glide planes** (reflect plus "
				.. "half-cell shift) that project into macroscopic mirrors.\n\n"
				.. "Replace every second calcium layer with ordered magnesium to form **dolomite** "
				.. "(CaMg(CO3)2, **R-3**): alternating Ca/Mg layers break those c-glide planes (and rotated "
				.. "carbonates remove the sideways 2-fold axes), lowering dolomite to **-3**!",
		},
	},
	{
		id = "shechtman_impossible_spot",
		title = "Shechtman's Impossible Spot",
		subtitle = "Ordered, sharp, fivefold, and completely non-periodic",
		author = "Rare Book Mezzanine",
		location = "Royal Library (2F Mezzanine)",
		pages = {
			"## April 8, 1982: '10 Fold???'\n\n"
				.. "Working with a rapidly quenched aluminium-manganese alloy under an electron microscope, "
				.. "materials scientist Dan Shechtman saw a crystal-sharp diffraction pattern arranged in "
				.. "concentric rings of **ten** bright spots. In his lab notebook he scribbled: *10 Fold???*\n\n"
				.. "Because normal diffraction automatically adds inversion symmetry (Friedel's law), a 5-fold "
				.. "rotational symmetry produces a 10-fold diffraction pattern — something a century of "
				.. "crystallography textbooks declared mathematically impossible.",
			"## Ordered Without Repeating\n\n"
				.. "For years skeptics insisted the alloy must be twinned ordinary crystals; Linus Pauling "
				.. "famously quipped there were 'no quasi-crystals, only quasi-scientists.' Yet sharper "
				.. "experiments proved Shechtman right.\n\n"
				.. "The escape hatch was hiding in the definition itself: the crystallographic restriction bans "
				.. "5-fold symmetry ONLY in **periodic** lattices. **Quasicrystals** have strict long-range "
				.. "order — like Penrose tilings of fat and thin rhombi spaced by the golden ratio — yet they "
				.. "never repeat by any fixed translation!",
			"## Redefining 'Crystal'\n\n"
				.. "In 1992 the International Union of Crystallography quietly rewrote the official definition "
				.. "of a crystal to mean any solid yielding an essentially discrete diffraction diagram — "
				.. "making room for periodic crystals AND quasicrystals alike.\n\n"
				.. "In 2011 Dan Shechtman received the Nobel Prize in Chemistry. Next time someone tells you "
				.. "fivefold order cannot exist in Nature, send them to the Impossible Room — and remind them "
				.. "to read the fine print on periodicity.",
		},
	},
	{
		id = "xray_invisible_atoms",
		title = "Seeing Invisible Atoms with X-Rays",
		subtitle = "Why your eyes cannot spot a unit cell",
		author = "Astronomer Astrid",
		location = "X-Ray Diffraction Observatory",
		pages = {
			"## Picking the Right Ruler\n\n"
				.. "Trying to see individual atoms with visible light is like trying to read Braille while "
				.. "wearing boxing gloves. Atoms in crystals sit about **1 to 3 angstroms (Å)** apart "
				.. "(1 Å = 10^-10 m), whereas visible light has wavelengths from 4,000 to 7,000 Å — thousands "
				.. "of times too clumsy to notice atomic rows.\n\n"
				.. "**X-rays** have wavelengths right around **1 Å**. Shine a narrow X-ray beam onto a crystal, "
				.. "and the electrons around its atoms scatter waves that interfere into sharp bright beams.",
			"## Reading the Sky of Spots\n\n"
				.. "When Max von Laue's team directed white X-rays through copper sulfate and zinc blende in "
				.. "1912, the photographic plate caught a symmetric constellation of dots — a **Laue pattern**.\n\n"
				.. "The geometry of the spot positions reveals the size, shape, and symmetry of the repeating "
				.. "unit cell — a reciprocal-space fingerprint where wider atom spacing makes tighter spots — "
				.. "while each spot's **brightness** encodes where the atoms sit inside the cell.",
			"## From Spots to Molecules of Life\n\n"
				.. "To turn diffraction intensities back into a 3D map of electron density, crystallographers "
				.. "use a mathematical lens called a **Fourier transform** — after solving the subtle 'phase "
				.. "problem' because detectors measure wave brightness, not wave crest timing.\n\n"
				.. "That single method unlocked rock salt, diamond, penicillin, vitamin B12, DNA, ribosomes, "
				.. "and over two hundred thousand biological proteins. Not bad for shadows cast by invisible waves.",
		},
	},
	{
		id = "field_guide_habits",
		title = "A Field Guide to Real Crystal Habits",
		subtitle = "From fool's gold cubes to handed quartz spirals",
		author = "Promenade Naturalist Notes",
		location = "North Promenade & Amphitheatre",
		pages = {
			"## Habit vs Symmetry\n\n"
				.. "Why does fluorite (CaF2, space group Fm-3m) grow as crisp cubes in one mine and glowing "
				.. "purple octahedra in another? Temperature and chemistry change which crystal faces grow "
				.. "fastest (the fastest-growing faces vanish, leaving the slow-growing faces broad), altering "
				.. "the outward **habit** without ever changing the internal atomic symmetry.\n\n"
				.. "Even pyrite ('fool's gold', FeS2) looks like a plain cube until you spot fine grooves "
				.. "running at right angles on adjacent faces: those striations reveal its true point group is "
				.. "**m-3** (space group Pa-3), NOT full cubic m-3m!",
			"## Symmetry Cousins in Stone\n\n"
				.. "Real minerals bring almost every gallery in crystalminer to life:\n"
				.. "- **Halite (NaCl)** & **Copper (Cu)**: cubic Fm-3m (m-3m).\n"
				.. "- **Diamond (C)**: cubic Fd-3m, with tetrahedral **-43m** carbon sites.\n"
				.. "- **Gypsum (CaSO4·2H2O)**: classic monoclinic **2/m** blades.\n"
				.. "- **Olivine ((Mg,Fe)2SiO4)**: orthorhombic **mmm** gems.\n"
				.. "- **Chalcopyrite (CuFeS2)**: tetragonal class **-42m**, which contains a **-4** axis.\n"
				.. "- **Calcite (R-3c, -3m)** vs **Dolomite (R-3, -3)**: ordered alternating Ca/Mg layers break calcite's c-glide planes (removing macroscopic -3m mirrors).",
			"## Spirals Carved in Silica and Protein\n\n"
				.. "Some crystals wear their screw axes right on their sleeves. Common **alpha-quartz** (SiO2) "
				.. "crystallizes in one of two mirror-image space groups — **P3_1 2 1** (right-handed 3_1 "
				.. "spiral) or **P3_2 2 1** (left-handed 3_2 spiral) — twisting polarized light in opposite "
				.. "directions.\n\n"
				.. "Those 3_1/3_2 helices are the trigonal cousins of the 4_1/4_3 staircases you climb in our "
				.. "Spiral Tower — and real hen egg-white lysozyme crystals build their own fourfold screw "
				.. "staircases in space group **P4_3 2_1 2**.",
		},
	},
}

B.by_id = {}
for _, book in ipairs(B.list) do
	B.by_id[book.id] = book
end

B.PASSPORT_PREFIX = "books_read:"

-- Maps shelf keywords (lowercase) to curated featured book IDs for catalog highlighting.
B.SHELF_KEYWORDS = {
	{ pattern = "1%-32",        ids = { "symmetry_cheat_sheet", "museum_primer" } },
	{ pattern = "point group",  ids = { "symmetry_cheat_sheet", "mirror_inversion_riddles" } },
	{ pattern = "231",          ids = { "space_groups_230", "space_groups_guide" } },
	{ pattern = "230",          ids = { "space_groups_230", "space_groups_guide" } },
	{ pattern = "space group",  ids = { "space_groups_230", "space_groups_guide" } },
	{ pattern = "spiral",       ids = { "portal_field_guide", "space_groups_230" } },
	{ pattern = "screw",        ids = { "portal_field_guide", "space_groups_230" } },
	{ pattern = "quasi",        ids = { "shechtman_impossible_spot", "pentagon_tile_tragedy" } },
	{ pattern = "pentagon",     ids = { "pentagon_tile_tragedy", "shechtman_impossible_spot" } },
	{ pattern = "bravais",      ids = { "space_groups_230", "space_groups_guide" } },
	{ pattern = "lattice",      ids = { "space_groups_230", "bragg_dinner_table" } },
	{ pattern = "habit",        ids = { "field_guide_habits", "hauy_dropped_calcite" } },
	{ pattern = "cleavage",     ids = { "field_guide_habits", "hauy_dropped_calcite" } },
	{ pattern = "rare",         ids = { "hauy_dropped_calcite", "shechtman_impossible_spot" } },
	{ pattern = "mezzanine",    ids = { "hauy_dropped_calcite", "shechtman_impossible_spot" } },
	{ pattern = "calcite",      ids = { "hauy_dropped_calcite", "field_guide_habits" } },
	{ pattern = "bragg",        ids = { "bragg_dinner_table", "xray_invisible_atoms" } },
	{ pattern = "x%-ray",       ids = { "xray_invisible_atoms", "bragg_dinner_table" } },
	{ pattern = "diffract",     ids = { "xray_invisible_atoms", "shechtman_impossible_spot" } },
	{ pattern = "chiral",       ids = { "chirality_hands", "field_guide_habits" } },
	{ pattern = "workshop",     ids = { "chirality_hands", "museum_primer" } },
	{ pattern = "timeline",     ids = { "timeline_footnotes" } },
	{ pattern = "history",      ids = { "timeline_footnotes", "hauy_dropped_calcite" } },
	{ pattern = "riddle",       ids = { "mirror_inversion_riddles" } },
	{ pattern = "cafe",         ids = { "mirror_inversion_riddles", "pentagon_tile_tragedy" } },
	{ pattern = "café",         ids = { "mirror_inversion_riddles", "pentagon_tile_tragedy" } },
	{ pattern = "foyer",        ids = { "museum_primer", "symmetry_cheat_sheet" } },
	{ pattern = "portal",       ids = { "portal_field_guide" } },
}

function B.get(book_id)
	if type(book_id) ~= "string" then return nil end
	return B.by_id[book_id]
end

function B.ids()
	local out = {}
	for i, book in ipairs(B.list) do out[i] = book.id end
	return out
end

--- Counts distinct valid book IDs marked as read.
function B.count_read(read_map)
	if type(read_map) ~= "table" then return 0 end
	local n = 0
	for _, book in ipairs(B.list) do
		if read_map[book.id] then n = n + 1 end
	end
	return n
end

--- Serializes a player's read map into a bounded, sorted comma-separated string of valid book IDs.
function B.serialize_read(read_map)
	if type(read_map) ~= "table" then return "" end
	local ids = {}
	for _, book in ipairs(B.list) do
		if read_map[book.id] then ids[#ids + 1] = book.id end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

--- Parses a serialized read string (or table) into a bounded `{ [book_id] = true }` map and count.
function B.parse_read(raw)
	local map = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if v and B.by_id[k] then map[k] = true end
		end
	elseif type(raw) == "string" and raw ~= "" then
		for token in raw:gmatch("[^,%s;]+") do
			if B.by_id[token] then map[token] = true end
		end
	end
	return map, B.count_read(map)
end

--- Formats the canonical Reader's Passport status string.
function B.passport_label(count)
	local total = #B.list
	local n = math.max(0, math.min(total, math.floor(tonumber(count) or 0)))
	local base = "Reader's Passport: " .. n .. " / " .. total .. " books read"
	if n >= total then return base .. " (Complete!)" end
	return base
end

--- Resolves shelf metadata to a highlight set of matching book IDs.
function B.resolve_shelf_highlights(shelf_name, book_id)
	local hi = {}
	local clean_id = type(book_id) == "string" and book_id:match("^%s*(.-)%s*$") or ""
	if clean_id ~= "" and B.by_id[clean_id] then
		hi[clean_id] = true
	end
	local clean_shelf = type(shelf_name) == "string" and shelf_name:match("^%s*(.-)%s*$") or ""
	if clean_shelf ~= "" then
		local lower = clean_shelf:lower()
		for _, rule in ipairs(B.SHELF_KEYWORDS) do
			if lower:find(rule.pattern) then
				for _, id in ipairs(rule.ids) do
					if B.by_id[id] then hi[id] = true end
				end
			end
		end
		for _, book in ipairs(B.list) do
			if book.location:lower():find(lower, 1, true)
				or book.title:lower():find(lower, 1, true) then
				hi[book.id] = true
			end
		end
	end
	return hi
end

function B.is_blocked_window(formname)
	return type(formname) == "string" and B.BLOCKED_FORMS[formname] == true
end

--- Non-interference guard: refuses to open a book whenever an active quiz, assessment test,
-- Try-it Pad prediction, multiplicity prediction, or Gallery 3 clue dialog is open.
function B.can_open(name, window_open_fn)
	local active = type(window_open_fn) == "function" and window_open_fn(name) or nil
	if B.is_blocked_window(active) then
		return false, "Finish your active quiz, test, clue, or prediction before opening a book.", active
	end
	return true, nil, active
end

local function pure_formspec_escape(s)
	return (tostring(s or ""):gsub("\\", "\\\\"):gsub("%[", "\\["):gsub("%]", "\\]"):gsub(";", "\\;"):gsub(",", "\\,"))
end

function B.formspec_escape(s)
	local c = rawget(_G, "core")
	if c and c.formspec_escape then return c.formspec_escape(tostring(s or "")) end
	return pure_formspec_escape(s)
end

local function utf8_len(s)
	local n = 0
	for _ in tostring(s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
	return n
end

local function wrap_button_label(text, max_chars)
	if utf8_len(text) <= max_chars then return text end
	local words = {}
	for w in text:gmatch("%S+") do words[#words + 1] = w end
	local n = #words
	if n < 2 then return text end
	local best_s1, best_s2, best_score
	for k = 1, n - 1 do
		local s1 = table.concat(words, " ", 1, k)
		local s2 = table.concat(words, " ", k + 1, n)
		local l1, l2 = utf8_len(s1), utf8_len(s2)
		local fits = (l1 <= max_chars and l2 <= max_chars) and 0 or 1
		local orphan = (n >= 3 and (n - k == 1 or k == 1)) and 1 or 0
		local score = fits * 100000 + orphan * 10000 + math.abs(l1 - l2) * 100 + math.max(l1, l2)
		if not best_score or score < best_score then
			best_score, best_s1, best_s2 = score, s1, s2
		end
	end
	return best_s1 .. "\n" .. best_s2
end

local function ht_escape(text)
	return B.formspec_escape((tostring(text or ""):gsub("\\", "\\\\"):gsub("<", "\\<"):gsub(">", "\\>")))
end

local function format_page_hypertext(page_text)
	local out = { "<global size=15 color=" .. UI.TEXT .. ">" }
	local first = true
	for line in (tostring(page_text or "") .. "\n"):gmatch("(.-)\n") do
		if not first then out[#out + 1] = "\n" end
		first = false
		local h2 = line:match("^##%s+(.+)$")
		local h1 = not h2 and line:match("^#%s+(.+)$")
		if h2 or h1 then
			out[#out + 1] = "<style size=19 color=" .. UI.INFO_TEXT .. "><b>" .. ht_escape(h2 or h1) .. "</b></style>"
		else
			local bullet = line:match("^%-%s+(.+)$")
			local body = bullet and ("• " .. bullet) or line
			local rich = ht_escape(body):gsub("%*%*(.-)%*%*", "<b>%1</b>"):gsub("%*(%S[^%*]-%S)%*", "<i>%1</i>")
			out[#out + 1] = rich
		end
	end
	return table.concat(out)
end

--- Builds the catalog index formspec listing all 14 books, with Reader's Passport progress
-- and optional shelf highlight banner (`opts = { read_map, read_count, shelf_name, highlight }`).
function B.catalog_formspec(opts)
	local read_map = type(opts) == "table" and type(opts.read_map) == "table" and opts.read_map or {}
	local read_count = type(opts) == "table" and tonumber(opts.read_count) or B.count_read(read_map)
	local shelf_name = type(opts) == "table" and type(opts.shelf_name) == "string"
		and opts.shelf_name:match("^%s*(.-)%s*$") or ""
	local highlight = type(opts) == "table" and type(opts.highlight) == "table" and opts.highlight or {}
	local passport = B.passport_label(read_count)
	local sub = shelf_name ~= ""
		and ("Shelf: " .. ht_escape(shelf_name) .. "   |   <style color=" .. UI.OK_TEXT .. "><b>" .. ht_escape(passport) .. "</b></style>")
		or ("14 crystallography field guides and stories.   |   <style color=" .. UI.OK_TEXT .. "><b>" .. ht_escape(passport) .. "</b></style>")

	local fs = {
		UI.preamble(16.6, 10.8),
		UI.header(16.6, "Library of crystalminer", sub, {
			title_color = UI.ACCENT.library, sub_raw = true, close_name = "close",
		}),
		"box[0.35,1.68;15.90,8.14;" .. UI.PANEL .. "]",
	}
	for i, book in ipairs(B.list) do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local x = 0.52 + col * 7.86
		local y = 1.84 + row * 1.12
		local is_read = read_map[book.id] == true
		local is_hi = highlight[book.id] == true
		local btn_name = "open_" .. book.id
		if is_hi and is_read then
			fs[#fs + 1] = UI.style_primary(btn_name)
		elseif is_hi then
			fs[#fs + 1] = UI.style_accent(btn_name)
		elseif is_read then
			fs[#fs + 1] = "style[" .. btn_name .. ";bgcolor=" .. UI.CARD_OK .. ";textcolor=" .. UI.TEXT .. "]"
		end
		local label = wrap_button_label((is_hi and "* " or "") .. i .. ". " .. book.title .. (is_read and " (Read)" or ""), 42)
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.70,0.96;%s;%s]",
			x, y, btn_name, B.formspec_escape(label))
	end
	fs[#fs + 1] = "box[0.35,9.98;15.90,0.52;" .. UI.PANEL .. "]"
	fs[#fs + 1] = "hypertext[0.55,10.10;15.50,0.34;cat_foot;<global size=13 color=" .. UI.MUTED .. ">"
		.. ht_escape(passport .. "  —  Find books on lecterns and bookshelves across crystalminer.") .. "]"
	return table.concat(fs)
end

--- Builds the paginated book reader formspec for a given book_id and 1-based page number,
-- displaying the player's Reader's Passport progress (`opts = { read_map, read_count, shelf_name }`).
function B.book_formspec(book_id, page, opts)
	local book = B.get(book_id)
	if not book then return B.catalog_formspec(opts) end
	local total = #book.pages
	local p = math.max(1, math.min(total, math.floor(tonumber(page) or 1)))
	local read_map = type(opts) == "table" and type(opts.read_map) == "table" and opts.read_map or nil
	local read_count = type(opts) == "table" and tonumber(opts.read_count) or (read_map and B.count_read(read_map) or 0)
	local shelf_name = type(opts) == "table" and type(opts.shelf_name) == "string"
		and opts.shelf_name:match("^%s*(.-)%s*$") or ""
	local passport = B.passport_label(read_count)
	local shelf_tag = shelf_name ~= "" and ("  ·  Shelf: " .. shelf_name) or ""
	local meta_left = "<b>" .. ht_escape(book.author) .. "</b>  ·  " .. ht_escape(book.location .. shelf_tag)
	local fs = {
		UI.preamble(15.6, 10.4),
		UI.header(15.6, book.title, "<i>" .. ht_escape(book.subtitle) .. "</i>", {
			title_color = UI.ACCENT.library, title_size = 19, sub_size = 13, sub_raw = true,
			close_name = "close", hdr_id = "book_hdr",
		}),
		"box[0.35,1.65;14.90,0.74;" .. UI.PANEL .. "]",
		"hypertext[0.55,1.72;10.25,0.62;book_meta;<global size=12 color=" .. UI.SUB .. ">" .. meta_left .. "]",
		"hypertext[10.95,1.74;4.10,0.44;book_pass;<global halign=right size=12 color=" .. UI.OK_TEXT .. "><b>"
			.. ht_escape(passport) .. "</b>]",
		"box[0.35,2.50;14.90,6.44;" .. UI.WELL .. "]",
		"hypertext[0.65,2.66;14.30,6.12;book_body;" .. format_page_hypertext(book.pages[p]) .. "]",
		"hypertext[5.05,9.38;5.50,0.48;page_num;<global halign=center size=14 color=" .. UI.SUB .. "><b>"
			.. ht_escape("Page " .. p .. " of " .. total) .. "</b>]",
	}
	if p > 1 then
		fs[#fs + 1] = "button[0.35,9.16;2.80,0.80;prev;< Previous]"
	end
	fs[#fs + 1] = "button[3.35,9.16;3.10,0.80;catalog;All 14 Books]"
	if p < total then
		fs[#fs + 1] = UI.style_primary("next")
		fs[#fs + 1] = "button[12.45,9.16;2.80,0.80;next;Next >]"
	else
		fs[#fs + 1] = UI.style_primary("done")
		fs[#fs + 1] = "button_exit[12.45,9.16;2.80,0.80;done;Done Reading]"
	end
	return table.concat(fs)
end

--- Pure state transition for fields submitted from "crystalminer:book".
function B.step_fields(state, fields)
	if type(fields) ~= "table" then return { action = "ignore" } end
	if fields.quit or fields.done then return { action = "close" } end
	if fields.catalog then return { action = "catalog" } end
	for k in pairs(fields) do
		local id = type(k) == "string" and k:match("^open_([%w_]+)$")
		if id and B.by_id[id] then
			return { action = "page", id = id, page = 1 }
		end
	end
	if state and state.id and B.by_id[state.id] then
		local book = B.by_id[state.id]
		local p = math.max(1, math.min(#book.pages, math.floor(tonumber(state.page) or 1)))
		if fields.prev then return { action = "page", id = state.id, page = math.max(1, p - 1) } end
		if fields.next then return { action = "page", id = state.id, page = math.min(#book.pages, p + 1) } end
	end
	return { action = "ignore" }
end

---------------------------------------------------------------------------- Luanti UI hook

local bound_targets = setmetatable({}, { __mode = "k" })

--- Attaches cm.BOOKS, cm.open_book, cm.open_shelf, cm.books_read_count, /books, and formspec
-- callbacks to a Luanti core + cm table. Safe to call more than once (idempotent); a later call
-- may supply mod_storage to upgrade persistence without duplicating callbacks.
function B.bind(engine_core, cm_table, mod_storage)
	if not engine_core or not cm_table then return B end
	cm_table.BOOKS = B
	local existing = bound_targets[cm_table]
	if existing then
		if mod_storage and not existing.storage then existing.storage = mod_storage end
		return B
	end
	local state_box = { storage = mod_storage }
	bound_targets[cm_table] = state_box

	local reading = {}
	local mem_read = {}

	local function resolve_storage()
		return state_box.storage or cm_table.storage
	end

	local function load_read(name)
		if type(name) ~= "string" or name == "" then return {}, 0 end
		local st = resolve_storage()
		if st and type(st.get_string) == "function" then
			local map, count = B.parse_read(st:get_string(B.PASSPORT_PREFIX .. name))
			mem_read[name] = map
			return map, count
		end
		if type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			if type(p) == "table" and p.books_read ~= nil then
				local map, count = B.parse_read(p.books_read)
				mem_read[name] = map
				return map, count
			end
		end
		local map, count = B.parse_read(mem_read[name])
		mem_read[name] = map
		return map, count
	end

	local function mark_read(name, book_id)
		local map, count = load_read(name)
		if type(book_id) ~= "string" or not B.by_id[book_id] then
			return map, count
		end
		if not map[book_id] then
			map[book_id] = true
			count = B.count_read(map)
			mem_read[name] = map
			local encoded = B.serialize_read(map)
			local st = resolve_storage()
			if st and type(st.set_string) == "function" then
				st:set_string(B.PASSPORT_PREFIX .. name, encoded)
			elseif type(cm_table.progress) == "function" then
				local p = cm_table.progress(name)
				if type(p) == "table" then
					p.books_read = encoded
					if type(cm_table.save_progress) == "function" then
						cm_table.save_progress(name)
					end
				end
			end
		end
		return map, count
	end

	local function books_read_count(name)
		local _, count = load_read(name)
		return count
	end
	cm_table.books_read_count = books_read_count

	local function open_book(name, book_id, page, shelf_name)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		if engine_core.get_player_by_name and not engine_core.get_player_by_name(name) then
			return false, "Player is not online."
		end
		local ok, reason = B.can_open(name, cm_table.window_open)
		if not ok then
			if cm_table.say then cm_table.say(name, reason, "#FFFF60") end
			return false, reason
		end
		local id = type(book_id) == "string" and book_id:match("^%s*(.-)%s*$") or ""
		local clean_shelf = type(shelf_name) == "string" and shelf_name:match("^%s*(.-)%s*$") or ""
		if id == "" or id == "list" or id == "index" then
			local map, count = load_read(name)
			local hi = clean_shelf ~= "" and B.resolve_shelf_highlights(clean_shelf, "") or nil
			reading[name] = { mode = "catalog", shelf_name = clean_shelf, highlight = hi }
			engine_core.show_formspec(name, B.FORM, B.catalog_formspec({
				read_map = map,
				read_count = count,
				shelf_name = clean_shelf,
				highlight = hi,
			}))
			return true
		end
		local book = B.get(id)
		if not book then
			local msg = "Unknown book '" .. id .. "'. Type /books to browse all 14 books."
			if cm_table.say then cm_table.say(name, msg, "#FFFF60") end
			return false, msg
		end
		local map, count = mark_read(name, id)
		local p = math.max(1, math.min(#book.pages, math.floor(tonumber(page) or 1)))
		reading[name] = { mode = "book", id = id, page = p, shelf_name = clean_shelf }
		engine_core.show_formspec(name, B.FORM, B.book_formspec(id, p, {
			read_map = map,
			read_count = count,
			shelf_name = clean_shelf,
		}))
		return true
	end
	cm_table.open_book = open_book

	--- Opens a bookshelf's featured book (if valid), or opens the 14-book catalog highlighted to
	-- that shelf while strictly respecting all 5 protected assessment/quiz/prediction/clue dialogs.
	local function open_shelf(name, shelf_name, book_id)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		if engine_core.get_player_by_name and not engine_core.get_player_by_name(name) then
			return false, "Player is not online."
		end
		local ok, reason = B.can_open(name, cm_table.window_open)
		if not ok then
			if cm_table.say then cm_table.say(name, reason, "#FFFF60") end
			return false, reason
		end
		local clean_id = type(book_id) == "string" and book_id:match("^%s*(.-)%s*$") or ""
		local clean_shelf = type(shelf_name) == "string" and shelf_name:match("^%s*(.-)%s*$") or ""
		if clean_id ~= "" and B.get(clean_id) then
			return open_book(name, clean_id, 1, clean_shelf)
		end
		local map, count = load_read(name)
		local hi = B.resolve_shelf_highlights(clean_shelf, "")
		reading[name] = { mode = "catalog", shelf_name = clean_shelf, highlight = hi }
		engine_core.show_formspec(name, B.FORM, B.catalog_formspec({
			read_map = map,
			read_count = count,
			shelf_name = clean_shelf,
			highlight = hi,
		}))
		return true
	end
	cm_table.open_shelf = open_shelf

	if engine_core.register_chatcommand then
		engine_core.register_chatcommand("books", {
			params = "[book_id]",
			description = "Browse or read the 14 crystallography books of crystalminer",
			func = function(name, param)
				local ok, err = open_book(name, param)
				if not ok then return false, err end
				return true
			end,
		})
	end

	if engine_core.register_on_player_receive_fields then
		engine_core.register_on_player_receive_fields(function(player, formname, fields)
			if formname ~= B.FORM then return false end
			local name = player and player:get_player_name()
			if not name then return true end
			local res = B.step_fields(reading[name], fields)
			if res.action == "close" then
				reading[name] = nil
				return true
			end
			if res.action == "ignore" then return true end
			local ok = B.can_open(name, cm_table.window_open)
			if not ok then
				reading[name] = nil
				return true
			end
			if res.action == "catalog" then
				local map, count = load_read(name)
				reading[name] = { mode = "catalog" }
				engine_core.show_formspec(name, B.FORM, B.catalog_formspec({
					read_map = map,
					read_count = count,
				}))
			elseif res.action == "page" then
				local map, count = mark_read(name, res.id)
				local shelf = reading[name] and reading[name].shelf_name or ""
				reading[name] = { mode = "book", id = res.id, page = res.page, shelf_name = shelf }
				engine_core.show_formspec(name, B.FORM, B.book_formspec(res.id, res.page, {
					read_map = map,
					read_count = count,
					shelf_name = shelf,
				}))
			end
			return true
		end)
	end

	if engine_core.register_on_leaveplayer then
		engine_core.register_on_leaveplayer(function(player)
			if player then
				local name = player:get_player_name()
				reading[name] = nil
				if resolve_storage() then mem_read[name] = nil end
			end
		end)
	end

	return B
end

if rawget(_G, "core") and rawget(_G, "crystalminer") then
	B.bind(core, crystalminer)
end

return B
