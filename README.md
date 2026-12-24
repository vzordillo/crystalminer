<p align="center">
  <img src="menu/header.png" alt="crystalminer: Symmetry and crystals, block by block, in a colourful pixel font" width="800">
</p>

# crystalminer

**crystalminer** is an open-source 3D voxel learning environment on [Luanti](https://www.luanti.org) (formerly Minetest) for teaching crystallographic symmetry through construction, prediction, and observation. Learners manipulate discrete 3D structures inside 23 symmetry worlds where every placed or removed block is transformed in real time by the active point group, plane group, or space-group operation: build half a butterfly in Mirror Plaza (`m`) and the mirror plane completes it; place one block in a general position of the Kaleidoscope (`m-3m`) and 48 symmetry-equivalent copies appear.

The primary research and educational release is the **offline-first Luanti game**. Out of the box, crystalminer runs completely offline with zero outbound network requests, zero API keys, and zero software cost: an instructor can install the game, disconnect from the internet, run a 45-minute introductory lesson or the five-tier curriculum, administer paired pre- and post-assessments, and export name-free CSV records locally. Networked integrations—the **Prism AI tutor** (`crystalminer.tutor_enabled = false`), public billboard Q&A display (`crystalminer.billboard_broadcast = false`), and **live Materials Project MPContribs exhibits** (`crystalminer.live_exhibits = false`)—are strictly optional and disabled by default. An experimental Three.js/PHP browser companion lives separately under [`experimental/web/`](experimental/web/README.md) outside the scope of the primary Luanti educational release.

[![tests](https://github.com/vzordillo/crystalminer/actions/workflows/tests.yml/badge.svg)](https://github.com/vzordillo/crystalminer/actions/workflows/tests.yml)
[![Code licence: LGPL-2.1-or-later](https://img.shields.io/badge/code-LGPL--2.1--or--later-blue.svg)](LICENSE)
[![Media licence: CC BY-SA 4.0](https://img.shields.io/badge/media-CC%20BY--SA%204.0-lightgrey.svg)](LICENSE.media)

<table>
  <tr>
    <td width="50%"><img src="docs/images/mirror_plaza.jpg" alt="Mirror Plaza: an orange-and-black butterfly bisected by the vertical blue mirror plane, with a symmetric pavilion and reflecting pool beyond"></td>
    <td width="50%"><img src="docs/images/kaleidoscope.jpg" alt="The Kaleidoscope world: a 48-fold star built from one seed piece, framed inside the open glass cube with 3D symmetry markers"></td>
  </tr>
  <tr>
    <td>Mirror Plaza (<code>m</code>): build half a butterfly and the mirror plane generates the other half.</td>
    <td>The Kaleidoscope (<code>m-3m</code>): one asymmetric seed generates a 48-fold star.</td>
  </tr>
</table>

## Documentation

| Guide | Audience | Summary |
|---|---|---|
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | Instructors, learners, developers | Offline installation on Windows, macOS, and Linux, offline acceptance check, and developer test setup |
| [docs/LEARNERS.md](docs/LEARNERS.md) | Learners & self-guided visitors | Controls, museum tour, prediction workflow, `/step`, `/byhand`, `/whatsymmetry`, and Tiers 0–4 |
| [docs/TEACHERS.md](docs/TEACHERS.md) | Instructors & TAs | 45-minute Tier-1 lesson plan, full curriculum, verified teacher commands, multiplayer security, and classroom pilot protocol |
| [docs/SCIENCE.md](docs/SCIENCE.md) | Crystallographers & instructors | Doubled-integer affine engine, cubic-grid constraints, Hermann–Mauguin notation, structure provenance, and scientific caveats |
| [docs/ASSESSMENT.md](docs/ASSESSMENT.md) | Instructors & education researchers | 5-item `intro` and 11-item `full` assessments, Hake `<g>` and Marx–Cummings `c` scoring, CSV schemas, and data governance |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Contributors & reviewers | Reporting bugs or scientific issues, running verification tests, and architecture conventions |
| [CITATION.cff](CITATION.cff) | Researchers & instructors | Citation metadata (CFF 1.2.0) |

## Contents

- [Educational contribution](#educational-contribution)
- [Release scope and components](#release-scope-and-components)
- [Quick start](#quick-start)
- [Museum and curriculum](#museum-and-curriculum)
- [Commands](#commands)
- [Optional networked features](#optional-networked-features)
- [Experimental browser companion](#experimental-browser-companion)
- [Testing and development](#testing-and-development)
- [Project layout](#project-layout)
- [Credits and acknowledgements](#credits-and-acknowledgements)
- [Licence](#licence)

## Educational contribution

Spatial symmetry operations—especially operations that combine point transformations with lattice translations, such as screw axes and glide planes, or improper rotoinversions such as `-4`—are difficult to reconstruct from two-dimensional textbook projections alone ([Graw & Stalke, 2022](https://doi.org/10.1107/S1600576721012218)). crystalminer addresses this teaching problem through five design mechanisms:

- **Constructive symmetry.** Learners build discrete 3D motifs inside bounded regions and observe symmetry operations act directly on their own blocks rather than viewing static pre-rendered shapes.
- **Prediction before observation.** On the Try-it Pad, learners predict whether a translated, rotated, reflected, or inverted shape can be rigidly rotated to match the original before seeing the copy. On the first placement in each symmetry world, learners predict the orbit multiplicity—including sites lying directly on a mirror plane, rotation axis, or inversion centre—before copies materialize.
- **Active decomposition modes.** `/step` reveals symmetry-generated copies one operation at a time with plain-language operation names, and `/byhand` disables automatic copying so learners place each symmetric image manually against immediate coordinate verification.
- **Progressive 3D-to-2D linking.** Five curriculum tiers progress from single operations (Tier 0–1) and operation products (Tier 2) to 3D cubic point groups and the crystallographic restriction (Tier 3), then periodic space-group operations, plane groups, and symmetry identification (Tier 4), paired continuously with *International Tables* 3D markers and corner stereographic projections.
- **Instructor and assessment tooling.** Built-in teacher commands (`/class`, `/settier`, `/showcase`, `/exportdata`, `/cleardata`) and two paired assessment scopes (`intro` 5-item lesson check and `full` 11-item curriculum check) support structured classroom instruction without external accounts or cloud services.

## Release scope and components

| Component | Status | Network & credentials |
|---|---|---|
| Luanti game (`mods/crystalminer/`) | Primary release | Fully offline; zero credentials |
| Pure-Lua crystallographic engine (`symmetry.lua`, `elements.lua`, `stereo.lua`) | Primary release | Pure Lua; independently unit-tested |
| Built-in museum, 4-wing campus, Symmetry Town & Underground Mine, procedural Crystal World terrain, 14 books, 6 atomic models, and 3 baked MPContribs exhibits | Primary release | Bundled locally; CC BY-SA 4.0 / CC BY 4.0 |
| 5-tier curriculum, 23 connected `R = 68` symmetry worlds, 13 interactive labs, guides, `/step`, `/byhand`, `/tour`, `/support`, `/books`, 37 NPCs, and assessments | Primary release | Stored locally in Luanti `mod_storage` |
| Prism & persona AI chat (`crystalminer.tutor_enabled`) | Optional (disabled by default) | Requires `secure.http_mods` + local Ollama/LM Studio/`llama.cpp`, hosted API key, or loopback `tools/ai_bridge.py` |
| Live MPContribs exhibit fetcher (`crystalminer.live_exhibits`) | Optional (disabled by default) | Requires `secure.http_mods` + Materials Project API key |
| Browser Three.js/PHP companion ([`experimental/web/`](experimental/web/README.md)) | Experimental companion | Separate from primary JOSE Luanti release |

## Quick start

1. Install **Luanti** (version 5.4 or newer; 5.10+ / 5.18+ recommended) from [luanti.org/downloads](https://www.luanti.org/downloads/) (Windows, macOS, Linux, Android).
2. Download or clone this repository and place the folder—named `crystalminer`—inside the `games/` directory of your Luanti user data folder (accessible via **About → Open User Data Folder** in Luanti's main menu).
3. Launch Luanti, select the **crystalminer** icon at the bottom of the **Start Game** tab, click **New** to create a world, and click **Play Game** (or tick **Host Server** for a local classroom LAN session).

No additional mods, texture packs, internet connection, or API keys are required. Creating a new world builds the Museum of Crystals and Symmetry, 4-wing Campus, Symmetry Town & Underground Crystal Mine, 6 offline crystal exhibit rooms, and 23 connected symmetry worlds in under a minute. See [docs/INSTALLATION.md](docs/INSTALLATION.md) for platform-specific paths and the offline verification checklist.

### Controls summary

| Input | Action |
|---|---|
| **W A S D** + mouse | Walk and look around |
| **K** | Toggle fly mode (**Space** to rise, **Shift** to descend) |
| **J** | Toggle fast movement |
| **Right-click** | Place selected block (when pointing at empty air inside a region or Try-it Pad, places 3 nodes ahead of eye position); interact with signs or NPCs |
| **Left-click** (punch) | Dig/remove blocks in buildable regions; trigger portals, Try-it Pad levers, clue crystals, and NPC dialogue |
| **1 – 8** / mouse wheel | Select coloured building block (blocks are infinite; **Q** item-dropping is disabled to keep floors clear) |
| **I** | Open progress board (tier status, remaining quizzes, **World Map**, **Return to Museum**, teleport buttons, and full 16-colour block inventory) |
| **V** | Cycle the live corner minimap (`crystalminer Map (2D)`, `Wide Map (360m)`, `Underground Mine Radar`, `Off`) |
| **T** or **/** | Open chat to enter commands (e.g. `/map`, `/track`, `/home`, `/quiz`, `/step`, `/tour`, `/guide`) |

## Museum and curriculum

Players spawn in the foyer of the **Museum of Crystals and Symmetry**:

<table>
  <tr>
    <td width="50%"><img src="docs/images/foyer.jpg" alt="The museum foyer: red carpet framed by an inlaid Symmetry Compass Rose, four crystal vitrines, welcome board, and four-symmetries diagram"></td>
    <td width="50%"><img src="docs/images/gallery1.jpg" alt="Gallery 1: the Symmetry Gate displays, each with a plaque"></td>
  </tr>
  <tr>
    <td>The foyer: inlaid Symmetry Compass Rose, crystal vitrines, and welcome board.</td>
    <td>Gallery 1: the four displays of the Symmetry Gate.</td>
  </tr>
  <tr>
    <td><img src="docs/images/gallery3.jpg" alt="Gallery 3: crystal-structure models built one block per atom beneath hanging skylight lanterns"></td>
    <td><img src="docs/images/portal_hall.jpg" alt="The Portal Hall: Symmetry Continent Directory Desk, seating gardens, sculptures, and framed portals to all 23 symmetry worlds"></td>
  </tr>
  <tr>
    <td>Gallery 3: crystal structures built one block per atom beneath skylight lanterns.</td>
    <td>The Portal Hall: Continent Directory Desk, seating gardens, and portals to all 23 symmetry worlds and 6 exhibit rooms.</td>
  </tr>
</table>

- **Foyer, Workshop, and Visitor Information**: Orientation boards, floor plan, inlaid **Symmetry Compass Rose** mosaic island and four slate-plinth crystal vitrines, the **Help & AI Support Desk** (`Concierge Aura`, `/support`), **The Unit Cell Shop** (`Shopkeeper Toby`, crystal vitrines), the **Try-it Pad** to the west (levers **T**, **R**, **M**, **I** testing chirality—where a mirror or inversion copy can be rotated to match the original if and only if the shape possesses an improper symmetry operation: a mirror plane, an inversion centre, or a rotoinversion such as `-4`—plus a craft reading nook), and **Visitor Information** to the east (glossary, reading corner, Prism desk, and south-wall pixel billboard).
- **Gallery 1 — Four kinds of symmetry**: Displays A–D introducing translation, rotation, reflection, and inversion (the Tier-0 Symmetry Gate quiz), Curator's Bench & Planter Promenade, exact crystallographic sculptures (including `-4` rotoinversion and `-43m` tetrahedral sculptures), and west/east double side doors opening onto the outdoor campus.
- **Gallery 2 — A history of crystallography & holograms**: Twelve illustrated history panels from Steno (1669) to the International Year of Crystallography (2014), woven aisle runners, study seating alcoves, six specimen vitrines, Haüy's stepped octahedron, `Docent Dr. Steno`, and six static particle-hologram pedestals previewing the six crystal exhibit rooms.
- **Gallery 3 — Crystals at the atomic scale**: Six block-scale crystal structure models—copper (`fcc`, `Fm-3m`), alpha-iron (`bcc`, `Im-3m`), rock salt (`NaCl`, `Fm-3m`), caesium chloride (`CsCl`, `Pm-3m`), strontium titanate perovskite (`SrTiO3`, `Pm-3m`), and diamond (`C`, `Fd-3m`)—each paired with a unit-cell diagram and a gold clue crystal (`/hunt`), flanked by mineral study desks, 16 hanging brass-rod skylight lanterns, and `Dr. Ada Miller` on the north promenade.
- **Portal Hall**: Framed portals ordered by tier leading to 23 expanded (`R = 68`) themed symmetry worlds on the connected **Symmetry Continent**, tier-aligned rugs, four seating gardens, the grand **Symmetry Continent Directory Desk** (`crystalminer:continent_atlas`), exact `2/m` and chiral `222` sculptures, `Scout Nova`, and six side-wall portals (`exhibit_1`–`exhibit_6`) leading to walk-in unit-cell crystal exhibit rooms.
- **Four-Wing Museum Campus**: Walk outside through the Foyer or Gallery 1 side doors (or teleport via `/goto park`, `cafe`, `library`, `observatory`, `amphitheatre`, `promenade`, `help_desk`) to explore **South Grand Symmetry Park** (Bragg Reflecting Pool and two exact `23 × 23` `4mm` parterre gardens), **West Bravais Park** (SW **Bravais Orchard & Outdoor `p4m` Symmetry Chess Pavilion**, Café Lattice with `Barista Matteo` and `PhD Student Sam`, exact 180°-symmetric **2-Fold Hedge Maze**, Hexagonal Crystal Gazebo, and **Symmetry Amphitheatre**), **East Campus** (SE **Haüy Cleavage Courtyard & Calcite Fountain**, two-story **Royal Crystallographic Library** with `Archivist Clara` and `Quiet Reader Owen`, copper-domed **X-Ray Diffraction Observatory** topped by a 4-fold Laue skylight with `Astronomer Astrid`, and NE **Astronomer's Sundial Terrace**), and the **North Crystal Promenade & Statue Terrace**.
- **Symmetry Town & Underground Crystal Mine**: Six surrounding architectural districts and a full subterranean mine complex reachable on foot or via `/goto market`, `clocktower`, `synchrotron`, `glasshouse`, `mine`, `geodes`, `belltower`, and `artisans`:
  - **South — Crystal Canal, Symmetry Market Square & Clock Tower**: Arched stone bridges spanning the Crystal Canal, Canal Mine Express Kiosk, 24 m **Octahedral Clock Tower** (`Clockmaker Horatio`), six craft stalls (`Gem Cutter Maya`, `Baker Emil`), and eight furnished Academic Townhouses with clickable doors.
  - **North — Synchrotron Storage Ring Lab**: Circular copper-and-glass storage ring (`R_in = 24`, `R_out = 34`) lined with clickable `beamline_magnet` consoles, four tangential Beamline Hutches (`BL-1`–`BL-4`), walk-in courtyard park & fountain, visitor terrace, and `Dr. Lin`.
  - **Southwest — Arched Botanical Glasshouse & Phyllotaxis Conservatory**: Vaulted glass conservatory with honeycomb `mosaic_6` flooring, golden-angle floral beds, interactive conservatory console, and `Botanist Iris`.
  - **Southeast — Mineralogy Guild Hall, Mine Headframe & Underground Crystal Mine**: Assay Office (`geode_lab`), Mine Headframe, walkable spiral descent shaft, and clickable **Mine Cage Elevator** `waystone` connecting `(146, 1, -76)` ↔ `(146, -18, -76)`. Below ground (`Y = -26..-5`), `Chief Geologist Dr. Mohs` and `Miner Pip` staff timbered `mine_rail` drifts branching into **4 Giant Walk-In Crystal Geode Caverns**: *Amethyst Cathedral* (`SiO2`, `P3_1 2 1`), *Fluorite Cube Vault* (`CaF2`, `Fm-3m`), *Pyrite Striation Chamber* (`FeS2`, `Pa-3`), and *Emerald Beryl Grotto* (`Be3Al2Si6O18`, `P6/mcc`).
  - **Northwest & Northeast**: **Artisans' Lapidary Quarter** (`Lapidary Master Kaito`) with a 22 m climbable **West Crystal Lookout Tower**, and the 26 m **Crystal Bell Tower** (`Bellkeeper Sol`) overlooking the **Geode Sculpture Park**.
- **Procedural Crystal World Terrain & Connected 23-World Symmetry Continent**: Beyond Symmetry Town's flat plateau, `mapgen_terrain.lua` deterministically generates five crystallographic biomes—*Crystal Highlands* (snow-capped peaks up to `y = 50` with glowing amethyst & quartz spires), *Symmetry Pine Forest* (oak & tapered pine conifers, wildflowers, crystal clusters), *Stratified Crystal Canyon* (sandstone rivers at `y = 0`), *Basalt Symmetry Badlands* (stepped mesas with ancient 3-, 4-, and 6-fold monoliths), and *Subterranean Geode Caverns* (`y = -48..-12`, safely excluded beneath Town, Museum, Campus, and Underground Mine). All 23 symmetry worlds expand to radius `R = 68` on a `5 × 5` continent grid (`160`-block spacing), joined by 36 paved inter-world **Crystal Avenues**, 15 river-crossing stone bridge arches, 20 **Crystal Overlook Belvederes**, 23 world `waystone`s, and 4 **Tier Junction Plazas** (with `Cartographer Vera` at the SW Junction `(480, 1, 480)`).
- **14-Book Library & 37-NPC Cast**: Twenty-six reading lecterns and interactive bookshelves across the museum, campus, town, and mine—and `/books` anywhere—open 14 illustrated crystallography volumes offline with persistent **Reader's Passport** progress (`X / 14 books read`). All **37 immortal NPCs** (1 guide, 8 visitors, 4 AI-capable personas with deterministic offline fallbacks, and 24 museum/campus/town/mine/continent character NPCs across 21 bespoke 6-face pixel-art skins) display role-coloured floating nametags, turn to face interacting players, and open centered dialogue cards (`crystalminer:npc_dialog`) with portraits, `Next` cycling, and landmark actions.

<table>
  <tr>
    <td width="50%"><img src="docs/images/aerial_south_town.jpg" alt="South aerial panorama of Symmetry Town: Market Square, 24 m Octahedral Clock Tower, Crystal Canal and arched bridges, Bragg Reflecting Pool, Museum, Botanical Glasshouse, Mine Headframe, Lookout and Bell Towers, and snow-capped Crystal Highlands on the horizon"></td>
    <td width="50%"><img src="docs/images/aerial_north_synchrotron.jpg" alt="North aerial panorama over the circular Synchrotron Storage Ring and four tangential beamline hutches, North Promenade, Observatory dome, Bell and Lookout Towers, Museum, and southern mountain horizon"></td>
  </tr>
  <tr>
    <td>South Town Panorama: Market Square, Clock Tower, Crystal Canal, Bragg Park, Museum, Glasshouse, Mine Headframe, and Crystal Highlands horizon.</td>
    <td>North Panorama: Synchrotron Storage Ring with four beamline hutches, North Promenade, Observatory dome, Lookout &amp; Bell Towers, and Museum.</td>
  </tr>
  <tr>
    <td><img src="docs/images/town_market_clocktower.jpg" alt="Symmetry Town South showing the Crystal Canal, arched stone bridges, Symmetry Market Square craft stalls, Octahedral Clock Tower, and Academic Townhouses"></td>
    <td><img src="docs/images/town_synchrotron_ring.jpg" alt="Synchrotron Storage Ring Lab front atrium with Dr. Lin, glowing blue beamline magnets visible through the curved glass ring, tangential beamline hutch, and twin snow-capped crystal peaks"></td>
  </tr>
  <tr>
    <td>Symmetry Town South: Crystal Canal, arched stone bridges, Market Square stalls, Octahedral Clock Tower, and Academic Townhouses.</td>
    <td>Synchrotron Storage Ring Lab: glowing <code>beamline_magnet</code> ring, Dr. Lin, tangential beamline hutches, and snow-capped peaks.</td>
  </tr>
  <tr>
    <td><img src="docs/images/town_glasshouse_interior.jpg" alt="Interior barrel-vault view of the Botanical Glasshouse and Phyllotaxis Conservatory with Fibonacci crystal-orchid beds, hexagonal mosaic_6 floor, and Botanist Iris"></td>
    <td><img src="docs/images/town_mine_headframe.jpg" alt="Southeast Mineralogy Guild Hall and 23 m timber Crystal Mine Headframe above the spiral descent shaft and glowing Mine Cage Elevator waystone, with snow peaks behind"></td>
  </tr>
  <tr>
    <td>Botanical Glasshouse interior: arched glass vault, Fibonacci crystal-orchid beds, hexagonal <code>mosaic_6</code> floor, and Botanist Iris.</td>
    <td>SE Mineralogy Guild &amp; Crystal Mine Headframe: spiral descent shaft, Mine Cage Elevator <code>waystone</code>, ore rail, and mountain backdrop.</td>
  </tr>
</table>

<table>
  <tr>
    <td width="50%"><img src="docs/images/biome_highlands_river.jpg" alt="Live procedural Crystal World terrain showing 48 m snow-capped Amethyst and Quartz Highlands with crystal spires, a winding mineral river in a sandstone canyon, pine and oak forest hills, and basalt monoliths"></td>
    <td width="50%"><img src="docs/images/continent_junction.jpg" alt="Southwest Symmetry Continent Junction Plaza at (480, 480) with Cartographer Vera, glowing Atlas waystone, mosaic plaza, corner lanterns, radiating Crystal Avenues, and stone river bridge"></td>
  </tr>
  <tr>
    <td>Procedural Crystal World biomes: 48 m Amethyst &amp; Quartz Highlands, winding mineral river canyon, pine/oak forest, and basalt monoliths.</td>
    <td>SW Continent Junction Plaza <code>(480, 480)</code>: Cartographer Vera, Atlas <code>waystone</code>, and Crystal Avenues linking neighbouring symmetry worlds.</td>
  </tr>
  <tr>
    <td><img src="docs/images/world_spiral_tower.jpg" alt="Expanded R=68 Spiral Tower (P4_1) world showing the central four-fold screw helix, walkable helical tower folly, Quartz Pavilion, pine and oak sanctuary, and cardinal avenues"></td>
    <td><img src="docs/images/world_weave_tiles.jpg" alt="Expanded R=68 Weave Tiles (p4g) Pattern Garden showing the 36x36 symmetry floor, Weaver's Studio, Trellis Garden, corner pergolas, perimeter ring path, and cardinal avenues"></td>
  </tr>
  <tr>
    <td>Expanded <code>R = 68</code> Spiral Tower (<code>P4_1</code>): helical screw sculpture, walkable tower folly, pine/oak sanctuary, and cardinal avenues.</td>
    <td>Expanded <code>R = 68</code> Pattern Garden — Weave Tiles (<code>p4g</code>): <code>36 × 36</code> symmetry tessellation, studios, pergolas, and North Belvedere.</td>
  </tr>
</table>

<table>
  <tr>
    <td width="50%"><img src="docs/images/campus_bragg_park.jpg" alt="South Grand Symmetry Park with the mm2 Bragg Reflecting Pool, 4mm obelisk, and two 23x23 4mm parterre gardens"></td>
    <td width="50%"><img src="docs/images/campus_library.jpg" alt="Royal Crystallographic Library ground-floor rotunda with Archivist Clara, reading lecterns, and dark-oak shelf friezes"></td>
  </tr>
  <tr>
    <td>South Grand Symmetry Park: Bragg Reflecting Pool (<code>mm2</code>/<code>4mm</code>) and twin <code>23 × 23</code> <code>4mm</code> parterres.</td>
    <td>Royal Crystallographic Library: interactive bookshelves, reading lecterns, and Archivist Clara.</td>
  </tr>
  <tr>
    <td><img src="docs/images/campus_observatory.jpg" alt="X-Ray Diffraction Observatory interior with central diffractometer, 4-fold Laue skylight, and Astronomer Astrid"></td>
    <td><img src="docs/images/campus_cafe_maze.jpg" alt="West Bravais Park showing Café Lattice, the exact 180-degree 2-Fold Hedge Maze, Hexagonal Crystal Gazebo, and Symmetry Amphitheatre"></td>
  </tr>
  <tr>
    <td>X-Ray Diffraction Observatory: virtual Laue diffractometer, 4-fold skylight, and Astronomer Astrid.</td>
    <td>West Bravais Park: Café Lattice, 2-Fold Hedge Maze (180° symmetry), Crystal Gazebo, and Amphitheatre.</td>
  </tr>
</table>

<details>
<summary><strong>More world showcase views: Underground Crystal Mine &amp; all 4 Geode Caverns, Town towers &amp; street, Campus courtyards, and Mystery Lab (13 views)</strong></summary>

<table>
  <tr>
    <td width="50%"><img src="docs/images/mine_hub_tunnel.jpg" alt="Underground Mine Hub at depth Y=-18 with Chief Geologist Dr. Mohs, return elevator waystone, spiral shaft stairs, and timber-shored mine_rail tunnel"></td>
    <td width="50%"><img src="docs/images/geode_amethyst.jpg" alt="Amethyst Cathedral walk-in giant crystal geode cavern inside the Underground Crystal Mine with glowing purple quartz prisms, basalt dome, and mineral reflecting pool"></td>
  </tr>
  <tr>
    <td>Underground Mine Hub (<code>Y = -18</code>): Chief Geologist Dr. Mohs, return elevator, and timber-shored <code>mine_rail</code> drift.</td>
    <td><em>Amethyst Cathedral</em>: Quartz (<code>SiO2</code>, trigonal <code>P3_1 2 1</code>) vaulted basalt/ore dome and glowing prisms.</td>
  </tr>
  <tr>
    <td><img src="docs/images/geode_fluorite.jpg" alt="Fluorite Cube Vault giant geode cavern with stepped cyan and pink CaF2 cubic Fm-3m formations over underground mineral pools"></td>
    <td><img src="docs/images/geode_pyrite.jpg" alt="Pyrite Striation Chamber giant geode cavern with glowing amber FeS2 cubic Pa-3 crystal pillars, ore veins, and assay desk"></td>
  </tr>
  <tr>
    <td><em>Fluorite Cube Vault</em>: Fluorite (<code>CaF2</code>, cubic <code>Fm-3m</code>) stepped cyan &amp; pink cube clusters.</td>
    <td><em>Pyrite Striation Chamber</em>: Pyrite (<code>FeS2</code>, cubic <code>Pa-3</code>) glowing amber pillars and ore veins.</td>
  </tr>
  <tr>
    <td><img src="docs/images/geode_emerald.jpg" alt="Emerald Beryl Grotto giant geode cavern with tall hexagonal P6/mcc emerald prisms, stone bridge over mineral pool, and moss-stone vault"></td>
    <td><img src="docs/images/town_market_street.jpg" alt="Street view inside Symmetry Market Square with the 24 m Octahedral Clock Tower, six red and teal craft stalls, Clockmaker Horatio, Gem Cutter Maya, Baker Emil, and townhouses"></td>
  </tr>
  <tr>
    <td><em>Emerald Beryl Grotto</em>: Beryl (<code>Be3Al2Si6O18</code>, hexagonal <code>P6/mcc</code>) emerald prisms and mineral pool bridge.</td>
    <td>Symmetry Market Square street view: 24 m Octahedral Clock Tower, six craft stalls, and town NPCs.</td>
  </tr>
  <tr>
    <td><img src="docs/images/town_artisans_lookout.jpg" alt="Northwest Artisans' Lapidary Workshop Quarter with Lapidary Master Kaito, studio vitrines, and the climbable 22 m West Crystal Lookout Tower"></td>
    <td><img src="docs/images/town_bell_tower.jpg" alt="Northeast 26 m Crystal Bell Tower with verdigris spire and crystal carillon, Bellkeeper Sol, and Geode Sculpture Park"></td>
  </tr>
  <tr>
    <td>NW Artisans' Lapidary Quarter: Master Kaito, specimen studio, and 22 m climbable West Crystal Lookout Tower.</td>
    <td>NE Crystal Bell Tower: 26 m verdigris spire, crystal carillon, Bellkeeper Sol, and Geode Sculpture Park.</td>
  </tr>
  <tr>
    <td><img src="docs/images/town_synchrotron.jpg" alt="Overhead view of the Synchrotron Storage Ring Lab north of campus showing the circular copper roof, central courtyard fountain, and all four tangential beamline hutches"></td>
    <td><img src="docs/images/town_glasshouse_canal.jpg" alt="Exterior view of the arched Botanical Glasshouse and Phyllotaxis Conservatory beside the Crystal Canal and Academic Townhouses"></td>
  </tr>
  <tr>
    <td>Synchrotron Storage Ring overview: full accelerator ring, interior courtyard park, and all four beamline hutches.</td>
    <td>Botanical Glasshouse exterior overlooking the Crystal Canal and Symmetry Town townhouses.</td>
  </tr>
  <tr>
    <td><img src="docs/images/campus_bravais_orchard.jpg" alt="Southwest Campus Bravais Orchard and Outdoor Symmetry Chess Pavilion with 2D p4m checkered travertine and slate patio, crystal rooks, and timber pergola"></td>
    <td><img src="docs/images/campus_hauy_courtyard.jpg" alt="Southeast Campus Haüy Cleavage Courtyard and -3m Calcite Fountain with four specimen vitrines, colonnade, Royal Library, and Mine Headframe beyond"></td>
  </tr>
  <tr>
    <td>SW Campus: Bravais Orchard &amp; Outdoor Symmetry Chess Pavilion (<code>2D p4m</code> patio and Bragg pergola).</td>
    <td>SE Campus: Haüy Cleavage Courtyard &amp; <code>-3m</code> Calcite Fountain with four specimen vitrines.</td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/images/world_mystery_lab.jpg" alt="Expanded R=68 Mystery Lab world showing the Detective's Study Manor, neutral courtyard, pine and oak sanctuary, crystal outcrops, and cardinal avenue"></td>
  </tr>
  <tr>
    <td colspan="2">Expanded <code>R = 68</code> Mystery Lab: Detective's Study Manor, neutral courtyard, crystal sanctuary, and cardinal avenue (hidden symmetry kept spoiler-free).</td>
  </tr>
</table>

</details>

### Interactive museum, campus, town, and signage systems

Every one of the **13 offline interactive systems** runs with zero HTTP calls and respects all five protected assessment, quiz, prediction, and clue dialogs:

- **Adaptive Day/Night signage (`/signtheme [auto|day|night]`)**: Warm-ivory parchment plaques in daylight (`glow = 5`) transition automatically at night (`tod < 0.21` or `tod > 0.79`) to illuminated obsidian-navy placards (`glow = 9`) with champagne-ivory lettering and glowing cyan metadata lines.
- **Interactive bookshelves & Reader's Passport**: Click any museum, campus, town, mine, or world bookshelf (or lectern) to read its featured volume and track `X / 14 books read` across sessions.
- **Chalkboard Bragg's Law Lab**: Click any chalkboard in the Workshop, Library, Café, Observatory, Amphitheatre, Town, or symmetry worlds to tune lattice spacing `d`, angle `θ`, X-ray source (`Mo-Kα`, `Cu-Kα`, `Cr-Kα`), and order `n` for $2d \sin\theta = n\lambda$, snap to exact Bragg peaks, or browse the *Point Groups Quick Ref*.
- **Virtual Laue Diffractometer**: Click the Observatory diffractometer to scan NaCl (`Fm-3m`, 4-fold), Copper (`Fm-3m`, 4-fold), Diamond (`Fd-3m`, systematic absences), Quartz (`P3_1 2 1` / `P3_2 2 1`, 6-fold via Friedel's Law), and a 10-fold golden-ratio Quasicrystal.
- **Café Lattice 14 Bravais Espresso Menu**: Click the counter to sample 6 blends spanning all 7 crystal systems and 14 Bravais lattices, granting a 60-second caffeine speed boost (`speed = 1.45, jump = 1.18`) that reconciles cleanly with sitting and disconnects.
- **Unit Cell Shop & Mineral Specimen Vitrines**: Click any vitrine for curated mineral specimen cards (8 minerals) or click the Foyer shop counter to equip 4 free hotbar block palettes (*Classic Rainbow*, *Gemstone Vault*, *Earth & Mineral*, *Monochrome Blueprint*).
- **2-Fold Hedge Maze Timer**: Click any of the 4 exact 180°-symmetric amber entrance beacons and race to the central emerald crystal to record your personal best time.
- **Symmetry Amphitheatre Live 3D Stage Demos**: Click the stage console to step through 6 live 3D demonstrations (`P1`, `4`, `m`, `-1`, `-4`, and the `4_1` screw helix) suspended over the stage and auto-cleared back to air.
- **Sittable chairs & benches**: Right-click any chair or bench to sit down; press **Space**, **Shift**, move away, or right-click again to stand up.
- **Mystery Lab Detective's Elimination Notebook**: Click the chalkboard or study desk in the Mystery Lab to log your own rotation, mirror, inversion, and copy-count observations across sessions without spoilers.
- **Synchrotron X-Ray Beamline Console (`crystalminer:synchrotron_lab`)**: Click any `beamline_magnet` console or `Dr. Lin` in the Synchrotron Storage Ring Lab to tune photon energy across 7 steps (`6–25 keV`), compute exact CODATA 2018 wavelength $\lambda = 12.3984198 / E$, compare against Cu-Kα (`1.5406 Å`) and Mo-Kα (`0.7107 Å`), inspect $d_{\min}$, and calculate exact Bragg $2\theta$ across 5 crystal planes (`Si (111)`, `NaCl (200)`, `Diamond (111)`, `Quartz (101)`, `Lysozyme`).
- **Underground Crystal Mine Mineral Identifier (`crystalminer:geode_lab`)**: Click crystal ore veins, the Assay Office counter, `Dr. Mohs`, `Miner Pip`, or `Master Kaito` to inspect 8 mine species cards (formulas, crystal systems, space groups, Mohs hardness, cleavage, luster, habits) and play the 3-step **Field Identification Challenge** (Hardness → Cleavage & Luster → Habit & Space Group).
- **Botanical Glasshouse Conservatory Guide (`crystalminer:glasshouse_guide`)**: Click the Glasshouse waystone, conservatory console, or `Botanist Iris` to compare 5 real natural symmetry phenomena: Sunflower phyllotaxis (`137.508°` golden angle), Honeycomb (`p6m`), Snowflake Ice Ih (`6/mmm`), Radiolaria (`m-3-5`), and Nautilus/Quartz chirality.
- **5×5 Symmetry Continent Atlas (`crystalminer:continent_atlas`) & Mine Cage Elevator**: Click the Portal Hall Directory Desk, any of the 23 world `waystone`s, any of the 4 Continent Junction `waystone`s, or `Cartographer Vera` to see your live coordinates, connected N/S/E/W Crystal Avenue neighbours, distances, tier badges, and 1-click travel to unlocked worlds and Town hubs. Click any Mine Elevator `waystone` (Canal Express Kiosk, Mine Headframe, or Underground Mine Hub) for instant smooth transit between `(146, 1, -76)` and `(146, -18, -76)`.

### Five-tier curriculum

| Tier | Theme | Places and symmetry groups | Quiz items |
|---|---|---|---:|
| **0** | Symmetry Gate | Gallery 1 (Displays A–D), Try-it Pad (chirality & improper operations) | 5 |
| **1** | Single operations | Mirror Plaza (`m`), Twofold Yard (`2`), Fourfold Tower (`4`), Inversion Core (`-1`), Translation Hall (`P1`) | 8 |
| **2** | Combining operations | Twin Mirrors (`mm2`), Monoclinic Cube (`2/m`), Square Court (`4mm`), Orthorhombic Cube (`mmm`) | 7 |
| **3** | Three dimensions | Diagonal Cube (`3`), Rotoinversion Room (`-4`), Bar-Three Room (`-3`), Kaleidoscope (`m-3m`), Impossible Room (6-fold grid restriction) | 7 |
| **4** | Lattices and space groups | Screw Hall (`P2_1`), Glide Hall (`Pa`), Spiral Tower (`P4_1`), Mystery Lab (hidden `4/m`), Free Lab (`/symmetry`, `/whatsymmetry`, `/challenge`), Pattern Garden: Mirror Tiles (`pmm`), Glide Tiles (`pgg`), Pinwheel Tiles (`p4`), Weave Tiles (`p4g`) | 13 |

Answering every `/quiz` question at a learner's current tier unlocks building in the next tier's worlds. Worlds above a learner's tier can be visited and observed, while a single allowlist (`core.is_protected`) prevents non-teachers from modifying locked regions, museum architecture, arrival plazas, exhibit rooms, or the Try-it Pad `COPY` box.

<table>
  <tr>
    <td width="50%"><img src="docs/images/guide_window.jpg" alt="The Fourfold Tower guide window: a picture, numbered steps and an 'In the real world' line"></td>
    <td width="50%"><img src="docs/images/hud_fourfold_tower.jpg" alt="The Fourfold Tower with a four-bladed windmill and the stereogram of point group 4 in the corner of the screen"></td>
  </tr>
  <tr>
    <td>Plain-language guide window with numbered steps and a real-world example.</td>
    <td>Fourfold Tower (<code>4</code>) with 3D axis markers and the corner stereogram.</td>
  </tr>
</table>

## Commands

### Learner and visitor commands

| Command | Description |
|---|---|
| `/guide` | List available controls and commands in chat |
| `/explain` | Re-open the illustrated guide window for your current location |
| `/quiz` | Answer tier questions for the current world (or review questions once completed) |
| `/progress` | Show your current tier and how many questions remain to unlock the next tier |
| `/regions`, `/goto <place>`, `/spawn`, `/home` | List all regions, teleport to a region ID, campus landmark (`park`, `cafe`, `library`, `observatory`, `amphitheatre`, `promenade`, `help_desk`), or Symmetry Town & Mine landmark (`market`, `clocktower`, `synchrotron`, `glasshouse`, `mine`, `geodes`, `belltower`, `artisans`), or return to the museum foyer (`/home` is an alias for `/spawn`) |
| `/map [town\|mine\|continent]` | Open the interactive 3-tab visual World Map (Symmetry Town & Campus, Underground Crystal Mine & 4 Geodes, 5×5 Symmetry Continent) with live `"YOU"` marker, clickable `[Track]` / `[Go]` buttons, and `Back to Museum Foyer` |
| `/minimap [on\|wide\|radar\|off]` | Configure the live corner minimap (enabled automatically on join; auto-switches to Underground Mine Radar below `y = -5`; press **V** anytime to cycle) |
| `/track <place\|off>` | Place or clear a glowing gold 3D waypoint beacon pointing toward any museum, campus, town, mine, geode, or symmetry-world landmark (auto-clears upon arrival) |
| `/compass [on\|off]` | Show or hide the right-aligned below-minimap Navigation & Compass bar (facing direction, current zone, coordinates, and active waypoint or nearest landmark) |
| `/books [book_id]` | Browse or read the 14 crystallography books with Reader's Passport progress (also accessible by clicking any reading lectern or bookshelf) |
| `/support [controls\|faq\|ai\|ask]` | Open Concierge Aura's 4-tab Help Desk (controls & clickable campus warps, offline FAQ, AI backend setup guide, and offline/online help chat) |
| `/signtheme [auto\|day\|night]` | Inspect or switch the adaptive day/night signage theme (auto switches by Luanti time of day) |
| `/elements <all\|axes\|mirrors\|centres\|cells\|none>` | Filter 3D *International Tables* symmetry-element particle markers |
| `/stereogram <on\|off>` | Show or hide the corner stereographic projection |
| `/hint [on\|off]` | Show or hide the `"Next: ..."` guidance line above the hotbar |
| `/predict [on\|off]` | Re-enable the multiplicity prediction prompt in the current region, or toggle predictions |
| `/step [on\|off]` | Reveal symmetry copies one operation at a time, naming each transformation |
| `/byhand [hint\|off]` | Disable automatic copying so you place each symmetric copy yourself (`/byhand hint` highlights one missing position) |
| `/hunt` | List solved and remaining clue crystals in Gallery 3 |
| `/tour [next\|back\|end]` | Run the 6-stop, 10-minute guided visitor tour (unlocks building at the active tour stop only) |
| `/pretest [intro\|full]`, `/posttest [intro\|full]` | Take the 5-item `intro` lesson assessment or 11-item `full` curriculum assessment |
| `/whatsymmetry` | Detect the exact 3D point group of the finite block structure built in the current region |
| `/symmetry <symbol or description>` | Set the Free Lab to any of the 25 cubic-grid point groups by Hermann–Mauguin symbol offline (e.g. `/symmetry 4mm`, `/symmetry -2`); natural-language descriptions require the optional AI tutor |
| `/challenge`, `/clearlab` | Request a point-group construction challenge in the Free Lab, or clear the Free Lab (requires standing near the Free Lab for non-teachers) |
| `/nextexhibit` | Advance the Portal Hall crystal exhibit room you are currently visiting to another structure (Gallery 2 displays their preview holograms) |
| `/ask [question]` | Open Prism's tutor window (shows an offline notice unless `crystalminer.tutor_enabled = true`) |

### Teacher commands (`teacher` privilege)

In singleplayer mode, the player holds `teacher` automatically. On a hosted server, the host holds all privileges and can grant teacher access with `/grant <name> teacher`.

| Command | Description |
|---|---|
| `/class [all\|intro\|full]` | Open the class dashboard with scope switcher (`All`, `Full (11)`, `Intro (5)`): every learner's tier, quiz count, `full` and `intro` pre/post-test scores (`All` shows simultaneous results side-by-side, e.g. `8/11 \| 4/5i`), raw paired means plus supplementary Hake `<g>` and Marx–Cummings `c`, prediction accuracy, discoveries, and online status |
| `/settier <0-4> [player]` | Set an existing player's tier (clears answered quiz IDs at tiers `>= <tier>` when lowering a tier so progression never soft-locks) |
| `/showcase [region \| clear]` | Seed 20 symmetry worlds with example builds (each generated from a single asymmetric seed by the engine), or clear them (`clear` removes student builds in those regions) |
| `/exportdata [tag]` | Export pseudonymous, name-free CSV files (`crystalminer_tests[_<tag>].csv`, `crystalminer_predictions[_<tag>].csv`, `crystalminer_discoveries[_<tag>].csv`) into the Luanti world directory (analyze offline with `python3 tools/analyze_assessments.py <world>/crystalminer_tests.csv [--json]`) |
| `/cleardata [player] confirm` | Delete stored pseudonymous assessment records (`assess:<player>`) from `mod_storage` for one learner or for the entire world |
| `/exhibit list`, `/exhibit next [1-6]` | List the crystal structure currently displayed in each of the 6 exhibit rooms, or load the next structure into room `1`–`6` (or the current room) |
| `/clearbillboard` | Reset Prism's south-wall billboard in Visitor Information to the default welcome and glossary screen and clear any persisted Q&A |

## Optional networked features

Both networked integrations are **disabled by default** in [`settingtypes.txt`](settingtypes.txt) so classrooms run offline without configuration, external accounts, or unexpected data transmission.

### 1. Live Materials Project crystal exhibits (`crystalminer.live_exhibits = false`)

In default offline mode, the six permanent exhibit rooms (`exhibit_1`–`exhibit_6`) and their Gallery 2 particle holograms display three built-in bulk crystal structures from [`data/mpcontribs/`](data/mpcontribs/) (`CaTiO3`, `SrTiO3`, `MgMn4O8`, CC BY 4.0) with zero HTTP calls.

To fetch additional bulk structures live from the MPContribs REST API:
1. Set `crystalminer.live_exhibits = true` and add `crystalminer` to `secure.http_mods` in `minetest.conf`.
2. Supply a Materials Project API key via `crystalminer.mp_api_key` in `minetest.conf` or the `CRYSTALMINER_MP_API_KEY` / `MP_API_KEY` / `MP_API` environment variable (see [`.env.example`](.env.example)).
3. Outbound requests query only structure lists and structure IDs (capped at 30 list requests, 60 detail requests, 60 s wall-clock budget, 3-error circuit breaker, maximum 2 concurrent room loads, sending zero student data) and automatically fall back to the built-in samples on failure.

### 2. Prism & persona AI chat (`crystalminer.tutor_enabled = false`)

Prism (at the Visitor Information desk), Concierge Aura (`/support`), Archivist Clara (Royal Library), Barista Matteo (Café Lattice), and Scout Nova (Portal Hall) are grounded in the reviewed curriculum text from `content.lua`, `guides.lua`, and `sculptures.lua` and enforce a hard Mystery Lab anti-leak guard. In default offline mode (`crystalminer.tutor_enabled = false`), zero HTTP calls are made: `/symmetry <symbol>` accepts all canonical Hermann–Mauguin symbols offline, `/support` and the persona NPCs run deterministic offline Q&A, and `/books` serves all 14 books locally.

To enable optional live AI chat:
1. Set `crystalminer.tutor_enabled = true` and add `crystalminer` to `secure.http_mods` in `minetest.conf`.
2. Choose any supported backend via `crystalminer.tutor_model`:
   - **Local servers (no API key)**: `ollama/<model>` (`http://localhost:11434/v1`), `lm_studio/<model>` (`http://localhost:1234/v1`), or `llamacpp/local` (`http://127.0.0.1:8080/v1`).
   - **Non-API local subscription CLI bridge (`tools/ai_bridge.py`)**: Run `python3 tools/ai_bridge.py` (Python 3 stdlib only, loopback-only `127.0.0.1:8787`, 128 KiB request / 64,000-character prompt caps carrying full ~24k-char persona prompts, boolean-only `/health` binary detection, static tool-disabled/sandboxed `shell=False` subprocesses in an empty temp directory, optional `CRYSTALMINER_BRIDGE_TOKEN`) and set `crystalminer.tutor_model` to `local_bridge/claude:sonnet` (or `claude:opus`), `local_bridge/agy:gemini-4-hydrogen-low` (or `agy:gemini-4-carbon-low`, `agy:claude-sonnet-5-5-low`), `local_bridge/codex`, `local_bridge/gemini`, or `local_bridge/ollama:<model>`. See [docs/INSTALLATION.md](docs/INSTALLATION.md).
   - **Hosted API providers**: `deepseek/deepseek-flash`, `anthropic/claude-opus-5-5`, `openai/<model>`, `gemini/<model>`, `groq/<model>`, `mistral/<model>`, `openrouter/<org>/<model>`, etc. with the corresponding environment API key (see [`settingtypes.txt`](settingtypes.txt) and [`.env.example`](.env.example)).
3. By default, `crystalminer.billboard_broadcast = false` keeps student `/ask` conversations private to the learner's own chat window; unmoderated prompts while thinking and off-topic refusals are never broadcast to the public south-wall billboard. If an instructor explicitly sets `crystalminer.billboard_broadcast = true`, answered on-topic Q&A pairs appear without player names on the Visitor Information wall and can be cleared at any time with `/clearbillboard`.

#### Quick setup: Power NPCs with your own Claude or AGY subscription (no API key)

Already signed into the **Claude CLI** (`claude`) or **Antigravity CLI** (`agy`)—or `codex`, `gemini`, or local `ollama`—on your machine? Run the stdlib-only loopback bridge to power Prism (`/ask`), Concierge Aura (`/support`), Archivist Clara, Barista Matteo, and Scout Nova using your existing subscription with **zero separate API keys**:

**Step 1 — Start the local loopback bridge and check detected CLIs:**

```bash
# In one terminal from the repository root (binds strictly to 127.0.0.1:8787):
python3 tools/ai_bridge.py

# Verify which signed-in CLIs are ready (booleans only, no paths leaked):
curl -s http://127.0.0.1:8787/health
```

**Step 2 — Paste one 4-line block into your Luanti `minetest.conf` (inside Luanti's User Data Folder) and restart Luanti:**

*Option A — Claude subscription (`claude:sonnet` or `claude:opus`):*

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
crystalminer.tutor_model = local_bridge/claude:sonnet
crystalminer.tutor_timeout = 60
```

*Option B — Antigravity (`agy`) subscription (`agy:gemini-4-hydrogen-low`, `agy:gemini-4-carbon-low`, or `agy:claude-sonnet-5-5-low`; run `agy models` to list IDs):*

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
crystalminer.tutor_model = local_bridge/agy:gemini-4-hydrogen-low
crystalminer.tutor_timeout = 60
```

*Option C — Codex CLI, Gemini CLI, or local Ollama via the bridge:*

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
# Pick one: local_bridge/codex | local_bridge/gemini | local_bridge/ollama:llama3.2
crystalminer.tutor_model = local_bridge/codex
crystalminer.tutor_timeout = 60
```

*(Optional shared bearer auth: export `CRYSTALMINER_BRIDGE_TOKEN` in the same environment as both `tools/ai_bridge.py` and Luanti. See [docs/INSTALLATION.md](docs/INSTALLATION.md) for all flags and direct Ollama/LM Studio/`llama.cpp` presets.)*

### AI & Non-AI NPCs in action

All 37 NPCs display role-coloured floating nametags, turn toward interacting players, and operate across three interaction tiers:

1. **Offline character & visitor NPCs (32 NPCs)**: 24 museum, campus, town, mine, world, and continent characters plus 8 museum visitors run 100% offline with zero latency, opening centered `crystalminer:npc_dialog` portrait cards with multi-tip cycling (`Next`) and one-click landmark actions.
2. **Offline-fallback AI personas (5 NPCs)**: In default offline mode (`crystalminer.tutor_enabled = false`), Concierge Aura (`/support`), Archivist Clara, Barista Matteo, Scout Nova, and Prism make zero HTTP calls and answer instantly via grounded deterministic rules with strict Mystery Lab anti-leak guards.
3. **Live subscription CLI bridge & local/hosted AI**: Enabling `crystalminer.tutor_enabled = true` with `tools/ai_bridge.py` (or Ollama/LM Studio/`llama.cpp`/hosted APIs) upgrades those 5 personas in place to live curriculum-grounded chat using existing signed-in `claude`, `agy`, `codex`, `gemini`, or `ollama` subscriptions—no separate API keys required.

<table>
  <tr>
    <td width="50%"><img src="docs/images/ui_ai_clara_claude.jpg" alt="Archivist Clara in the Royal Crystallographic Library with her golden floating nametag and live local_bridge/claude:sonnet persona chat window explaining why Shelf 231 is strictly empty and space groups stop at 230"></td>
    <td width="50%"><img src="docs/images/ui_ai_matteo_agy.jpg" alt="Barista Matteo behind the Café Lattice espresso bar with his floating nametag and live local_bridge/agy:gemini-4-hydrogen-low persona chat window explaining why periodic 5-fold pastries violate the crystallographic restriction"></td>
  </tr>
  <tr>
    <td><strong>Archivist Clara</strong> (<code>crystalminer:persona_chat</code>): live <code>local_bridge/claude:sonnet</code> reply grounded in library history, with quick prompts and <em>Open 14-Book Library</em> action.</td>
    <td><strong>Barista Matteo</strong> (<code>crystalminer:persona_chat</code>): live <code>local_bridge/agy:gemini-4-hydrogen-low</code> reply on the crystallographic restriction, with <em>Open 14 Bravais Espresso Menu</em> action.</td>
  </tr>
  <tr>
    <td><img src="docs/images/ui_support_aura.jpg" alt="Concierge Aura at the Museum Foyer Help & AI Support Desk with her cyan floating nametag and the 4-tab /support Help Desk on Tab 4 Ask Support answering how to use /map and visit the Underground Crystal Mine via local_bridge/claude:sonnet"></td>
    <td><img src="docs/images/ui_npc_dialog_mohs.jpg" alt="Chief Geologist Dr. Mohs in the Underground Crystal Mine Hub at depth Y=-18 with his floating nametag above the centered crystalminer:npc_dialog offline portrait card displaying Tip 1/4 and Open Underground Mineral Identifier button"></td>
  </tr>
  <tr>
    <td><strong>Concierge Aura</strong> (<code>crystalminer:support</code>): 4-tab Help Desk (Controls &amp; Landmarks, Offline FAQ, Connect AI, Ask Support) answering <code>/map</code> &amp; Underground Mine questions live via <code>local_bridge/claude:sonnet</code>.</td>
    <td><strong>Chief Geologist Dr. Mohs</strong> (<code>crystalminer:npc_dialog</code>): 100% offline zero-latency portrait card with pixel-art sprite, multi-tip cycling, and <em>Open Underground Mineral Identifier</em> action.</td>
  </tr>
</table>

## Experimental browser companion

[`experimental/web/`](experimental/web/README.md) contains an experimental Three.js and PHP browser companion generated from the Lua crystallographic engine (`luajit tools/export_web.lua` and `tools/export_museum.sh`). It is retained in the repository to preserve shared scientific export tooling and development history, but it is **outside the primary JOSE educational software submission** (which evaluates the offline-first Luanti game). Its verification runs in a separate CI job (`experimental-web`) and optional test flag (`tests/run_all.sh --with-web`).

## Testing and development

### Requirements

- **LuaJIT** (`luajit` or `lua5.1`) for the 30 pure-Lua unit test suites and performance benchmark (`tests/bench_performance.lua`).
- **Python 3** (stdlib only) for `tests/test_ai_bridge.py` and `tools/analyze_assessments.py`.
- **Luanti server** (`luanti --server`, `luantiserver`, or `minetestserver`, version 5.4+) for the headless in-server integration self-test (`mods/crystalminer/selftest.lua`).
- **Optional (asset regeneration only)**: Python 3 with pinned dependencies in [`tools/requirements.txt`](tools/requirements.txt) (`Pillow==12.2.0`, `numpy==2.4.4`, `soundfile==0.13.1`, or `ffmpeg` with `libvorbis`) and DejaVu Sans fonts (`tools/font_util.py`). All generated textures, glyph metrics, sounds, meshes, and baked exhibits are committed to the repository, so normal installation and testing require no asset build step.
- **Optional (experimental web tests only)**: Node.js 22+ and PHP CLI (`php -l`).

### Running the verification suite

Run the primary Luanti verification suite (all pure-Lua unit tests + headless Luanti in-server `selftest.lua`):

```bash
tests/run_all.sh [path-to-luanti-binary]
```

To also run the experimental browser companion syntax and Lua-to-JS parity tests:

```bash
tests/run_all.sh --with-web [path-to-luanti-binary]
```

### Automated test suites

| Suite | Scope verified |
|---|---|
| `tests/test_symmetry.lua` | Doubled-integer affine operations, group closure, 32 point groups, 17 plane groups, ITVolA aliases (`-2 -> m`), invalid symbol rejection, and 3D detection |
| `tests/test_science.lua` | Independent crystallographic invariants, chirality/improper operations, coordination numbers, and curriculum claims |
| `tests/test_content.lua` | All 23 symmetry regions, group orders, non-overlapping bounds, glossary, and quiz answers |
| `tests/test_elements.lua` | 3D symmetry-element marker coordinates, `-4`/`-6` axis deduplication, `O(N^2)` mirror-plane outlines, and texture resolution |
| `tests/test_decor.lua` | World architecture clearances and non-overlapping island bounds |
| `tests/test_showcase.lua` | Exact point/space-group invariance of all 20 `/showcase` builds |
| `tests/test_assess.lua` | `full` (11-item) and `intro` (5-item) scopes, bounds validation, Hake `<g>` and Marx–Cummings `c`, RFC 4180 + formula-safe name-free CSV exports, `/class` scoping, and deferred post-test offers |
| `tests/test_csv_repro.lua` | Cross-language exact-agreement regression test verifying `tools/analyze_assessments.py` matches `assess.lua` across full, intro, reconstructed cross-scope, incomplete/excluded, and prediction CSV exports |
| `tests/test_lessons.lua` | Tier progression, review question cycling, and `/settier` higher-tier answer reset |
| `tests/test_modes.lua` | `/byhand` cross-region dig isolation, multi-player dig handling, and `/step` player relocation and timer cleanup |
| `tests/test_museum.lua` | Gallery 3 atomic crystal models, coordination checks, clue crystals, and stereographic projections (cubic and 120° hexagonal) |
| `tests/test_exhibits.lua` | Baked fallback structures, 6 exhibit rooms/portals, offline default, CC BY 4.0 plaques, and room concurrency edge cases |
| `tests/test_exhibit_live.lua` | MPContribs bulk/disorder filters, `0.7 Å` `[0,1)^3` voxelization, Cordero bond rules, Pauling/Hill formulas, and stoichiometry deduplication |
| `tests/test_exhibit_notice.lua` | Loading-stage HUD lifecycle and Luanti 5.4–5.18 HUD field compatibility |
| `tests/test_hologram.lua` | Gallery 2 3-tier LOD hologram point budgets, visibility gating, mapblock emergence retries, and plaque text |
| `tests/test_signs.lua` | DejaVu glyph metrics, adaptive day/night sign textures & glow, `/signtheme`, lectern geometry, scenery hooks, UTF-8 safety, and single-pass `on_activate` deserialization |
| `tests/test_interactions.lua` | All 13 offline interactive gameplay systems: Bragg's Law math, Laue diffractometer symmetries, Café Lattice caffeine/sit reconciliation, 8 mineral cards & 4 palettes, Hedge Maze timer, 6 Amphitheatre stage demos, Mystery Lab notebook anti-leak, Synchrotron CODATA 2018 console, Mine Mineral Identifier & Field Challenge, Botanical Glasshouse guide, 5×5 Continent Atlas & Mine Elevator, 5-dialog guards, and formspec UI hygiene (zero `bgcolor[...;true]`, zero clipped/overlapping buttons) |
| `tests/test_navigation.lua` | 8-point compass yaw math, cardinal/vertical bearings, 51-landmark catalog alignment, North-up map projection, 3-tab `/map` formspec & UI hygiene, native minimap & underground auto-radar, right-aligned below-minimap compass HUD, 3D waypoint beacon & auto-arrival chime, `/home`, 5-dialog non-interference, zero Mystery Lab leaks, and `GSET = 0` bytecode audit |
| `tests/test_ui_theme.lua` | Unified Slate, Teal & Warm Gold `ui_theme.lua` design system verification across every modal and HUD in the game: canonical `#0F172A` backgrounds, zero unstyled default-grey dialogs, zero `bgcolor[...;true]`, consistent top-right `Close` placement on every full modal, zero clipped/overlapping/out-of-bounds buttons, Prism offline notice deduplication, below-minimap compass HUD placement, zero `4/m` leaks, and `GSET = 0` bytecode audit |
| `tests/test_terrain.lua` | Procedural `mapgen_terrain.lua` O(1) flat-zone clearance mask, all 5 crystallographic biomes & horizon peaks, subterranean cave exclusion under Town/Mine/Roads, 36-link road continuity, chunk-seam voxel exactness, 80³ benchmark, 19 new nodes & 20 PNGs |
| `tests/test_town.lua` | All 7 pairwise-disjoint Symmetry Town & Underground Crystal Mine boxes, 3D walkable BFS from surface headframe down spiral shaft to all 4 Giant Geode Caverns, NPC/waypoint clearances, 3D sign backing/corridors, lecterns, and zero Mystery Lab spoilers |
| `tests/test_guides.lua` | Consistency between guide orbit counts, board text, and symmetry engine multiplicities |
| `tests/test_next_hint.lua` | Context-sensitive `"Next: ..."` hint progression |
| `tests/test_sounds.lua` | Audio asset coverage for every registered node and Minetest 5.4 `dynamic_add_media` compatibility |
| `tests/test_billboard.lua` | Single-frame `768x448` billboard texture budget, UTF-8 safety, `billboard_broadcast = false` default, refusal suppression, and `/clearbillboard` |
| `tests/test_tutor.lua` | Grounded curriculum prompt construction, provider configurations, rate limiting, bounded retries, secret redaction, and offline default |
| `tests/test_books.lua` | All 14 interactive books, hypertext italics/bold, Mystery Lab anti-leak, 5-dialog non-interference guard, all 9 exact sculptures, and interior furniture invariants |
| `tests/test_campus.lua` | 4-wing campus bounds (`579` mapblocks), `4mm` parterres & Observatory skylight, `mm2`/`4mm` Bragg Pool, 180° Hedge Maze symmetry & BFS solvability, Royal Library stairs, NPC/waypoint clearances, and campus signs |
| `tests/test_npc_roster.lua` | 37-NPC roster parity, 21 custom skins, stationary facings, Mystery Lab anti-leak & offline oracle check, `llamacpp`/`local_bridge` presets, and `/support` runtime |
| `tests/test_ai_bridge.py` | Loopback-only binding, DNS-rebinding `Host`/`Origin`/`Sec-Fetch-Site` guards, `SUBMODEL_RE` flag-injection blocking, empty temp `cwd`, and tool-disabled CLI argv for `tools/ai_bridge.py` |
| `tests/test_offline_acceptance.lua` | End-to-end offline curriculum, 45-minute Tier-1 lesson, `intro` pre/post assessment, name-free CSV export, and Hake/Marx–Cummings scoring |
| `tests/bench_performance.lua` | Billboard VRAM budget, deduplicated symmetry markers, $O(N^2)$ mirror planes, symmetry throughput, `VoxelManip` call counts, and 500-cycle memory bounds |
| `mods/crystalminer/selftest.lua` | Headless Luanti server integration checks (255 runtime checks across world emergence, procedural terrain & SW Continent Junction, Symmetry Town & Underground Mine geodes, protection allowlist, quizzes, modes, tour, exhibits, holograms, adaptive signage, 37 NPCs, all 13 interactive mechanics, expanded `R = 68` worlds, assessments, CSV export, and teacher commands) |
| `tests/test_web.mjs` | Experimental browser companion parity against Lua (`--with-web` / `experimental-web` CI job) |

GitHub Actions ([`.github/workflows/tests.yml`](.github/workflows/tests.yml)) runs the primary `luanti` matrix across Minetest `5.4.1` (Ubuntu 22.04), Minetest `5.6.1` (Ubuntu 24.04), and official Luanti `5.18.1` (GHCR), separated from the independent `experimental-web` job.

## Project layout

```text
game.conf                         Luanti game manifest (min_minetest_version = 5.4, singlenode)
settingtypes.txt                  Configurable settings (offline defaults for tutor, billboard, live exhibits)
CONTRIBUTING.md                   Community contribution, testing, and scientific review guidelines
CITATION.cff                      Software citation metadata (CFF 1.2.0)
LICENSE, LICENSE.media, LICENSE.fonts   LGPL-2.1-or-later, CC BY-SA 4.0 / CC BY 4.0, Bitstream Vera
data/mpcontribs/                  Checked-in CC BY 4.0 MPContribs crystal structures (CaTiO3, SrTiO3, MgMn4O8-0)
docs/
  INSTALLATION.md                 Reproducible offline installation and acceptance test
  LEARNERS.md                     Learner controls, museum tour, modes, and tier guide
  TEACHERS.md                     45-minute lesson plan, teacher commands, hosting, and pilot protocol
  SCIENCE.md                      Mathematical and crystallographic reference and caveats
  ASSESSMENT.md                   Assessment items, scoring formulas, CSV schemas, and data governance
  images/                         Screenshots used in documentation
paper/
  paper.md, paper.bib             JOSE manuscript draft and verified BibTeX references
mods/crystalminer/                Primary Luanti game mod (55 Lua modules)
  init.lua                        Kernel, procedural mapgen_terrain wiring, zone HUD, single allowlist protection, mapblock emergence, quizzes, commands
  ui_theme.lua                    Pure-Lua unified Slate, Teal & Warm Gold UI design system (canonical colours, preambles, top-right Close headers, and button/table/list styles)
  navigation.lua                  Native minimap & underground radar, right-aligned below-minimap compass HUD, 3D waypoint beacons, 3-tab interactive /map, /track, /minimap, /compass, /home
  mapgen_terrain.lua              Pure-Lua procedural 5-biome Crystal World terrain, subterranean geode caverns, and 23-World Continent road/bridge/junction network
  scenery_nodes.lua               42 web-compatible architectural, geological, conifer, crystal ore, synchrotron, waystone, mosaic, vitrine, furniture, and crystal nodes
  interactions.lua                13 offline interactive systems (Bragg lab, diffractometer, café, shop/vitrines, maze timer, stage demos, sitting, Mystery Lab notebook, synchrotron lab, geode identifier, glasshouse guide, 5x5 Continent Atlas & Mine Elevator)
  symmetry.lua                    Pure-Lua doubled-integer affine engine (32 point groups, 17 plane groups, detection)
  elements.lua                    3D symmetry-element marker geometry and differential particle spawner sync
  stereo.lua                      International Tables stereographic projection (orthonormal & 120° hexagonal)
  content.lua                     Curriculum text, 23 world specs, 40 tier quizzes, 11 assessment items, 6 clues
  lessons.lua                     Pure-Lua tier progression, review cycling, and tier reset logic
  assess.lua                      Pure-Lua assessment scoring (Hake <g>, Marx-Cummings c) and formula-safe CSVs
  learning.lua                    Runtime pre/post-tests (full & intro), multiplicity predictions, /class, /exportdata, /cleardata
  guides.lua, guide_window.lua    Plain-language step-by-step guides, real-world examples, and guide formspecs
  library_books.lua               Pure-Lua 14-book crystallography catalog, paginated reader, and /books
  next_hint.lua                   Dynamic "Next: ..." HUD guidance and /hint
  modes.lua                       /step slow-motion named copies and /byhand manual symmetry construction
  tour.lua                        6-stop guided visitor tour (/tour) scoped to the active stop
  gate.lua                        Symmetry Gate Display A-D geometry
  decor.lua, world_builds.lua, worlds.lua  Expanded R=68 symmetry worlds, cardinal continent roads, belvederes, waystones, arrival plazas, arches, boards, and portals
  lobby.lua, doors.lua            Museum of Crystals and Symmetry building, rooms, Portal Hall, and doors
  campus_layout.lua, campus.lua   4-wing Museum Campus grounds, Bragg Pool, Bravais Orchard, Haüy Courtyard, Sundial Terrace, Café Lattice, Hedge Maze, Library, Observatory, Promenade, and /goto waypoints
  town_layout.lua, town.lua       6-district Symmetry Town (Crystal Canal, Market & Clock Tower, Synchrotron Ring, Botanical Glasshouse, Guild & Mine Headframe, Artisans' Quarter, Bell Tower) & Underground Crystal Mine with 4 Giant Geode Caverns
  signs.lua, sign_metrics.lua     Adaptive day/night DejaVu Sans entity signs (/signtheme), glyph width metrics, and framed pictures
  furniture.lua, sculptures.lua   Carpets, Compass Rose, sittable benches, Help Desk, Unit Cell Shop, Continent Directory Desk, vitrines, lecterns, floor plan, and 9 exact sculptures
  npc_roster.lua, npc.lua         37 immortal NPCs with floating nametags and centered dialogue cards (1 guide, 8 visitors, 4 AI personas, 24 museum/campus/town/mine/world/continent characters across 21 skins)
  support.lua                     4-tab /support concierge (Concierge Aura) and offline/online persona chat UI
  museum.lua, structures.lua      Gallery 3 atomic crystal models (Cu, Fe, NaCl, CsCl, SrTiO3, C) and clue crystals
  exhibits.lua                    6 permanent crystal exhibit portals and walk-in room shells
  exhibit_data.lua                Baked offline MPContribs voxel geometry for CaTiO3, SrTiO3, and MgMn4O8
  exhibit_elements.lua            96 Jmol colours and Cordero et al. (2008) covalent radii
  exhibit_colours.lua             Derived element colour table
  exhibit_structures.lua          Shared exhibit structure helpers
  exhibit_live.lua                Pure-Lua MPContribs 0.7 Å voxelizer, bulk/disorder filter, and formula formatter
  exhibit_dynamic.lua             Exhibit room lifecycle, offline fallback rotation, /exhibit, and /nextexhibit
  exhibit_notice.lua              On-screen exhibit loading HUD notice
  hologram.lua, hologram_logic.lua, gallery2_layout.lua   Gallery 2 3-tier LOD particle holograms and layout
  tutor.lua, tutor_window.lua     Optional multi-provider AI client (hosted APIs, Ollama/LM Studio/llama.cpp, local_bridge) and Prism chat window
  billboard.lua, pixel_font.lua   Visitor Information 768x448 south-wall pixel billboard and DejaVu Mono metrics
  sounds.lua                      Synthesized audio effects and node sounds (sounds/, optional_sounds/)
  selftest.lua                    Headless in-server integration verification suite
  models/crystalminer_atom.obj    Rounded superellipsoid atom mesh (generated by tools/make_atoms.py)
  textures/                       Deterministically generated block, scenery, NPC skin, glyph, figure, stereogram, and atom PNGs
menu/                             Luanti main-menu icon and header banner
tests/                            30 LuaJIT unit test suites, Python ai_bridge tests, headless server test runner, and run_all.sh
tools/                            Deterministic offline Python/Lua asset generators (incl. make_npc_art.py), loopback ai_bridge.py, web exporters, and analyze_assessments.py
experimental/web/                 Experimental Three.js + PHP browser companion (outside primary JOSE scope)
```

**Coordinate convention:** Crystal axes (`x` east, `y` north, `z` up) map to Luanti world axes (`X` east, `Y` up, `Z` north) via `S.CRYSTAL_TO_WORLD` (`x, z, y`).

## Credits and acknowledgements

- [Luanti](https://www.luanti.org), the free and open-source voxel game engine crystalminer runs on.
- **MolCraft** (Lorch & Mills, 2015, University of Hull), whose central hall of teleporters, walk-around molecular models, and quiz chests inspired the Museum of Crystals and Symmetry, Portal Hall, and Gallery 3 clue crystals.
- [Graw & Stalke (2022)](https://doi.org/10.1107/S1600576721012218), *J. Appl. Cryst.* 55, 144–148, motivating interactive 3D instruction for translational symmetry elements (screw axes and glide planes).
- *International Tables for Crystallography, Volume A: Space-Group Symmetry* (ed. M. I. Aroyo, 6th ed., 2016) for point-group orders, plane-group multiplicities, Hermann–Mauguin conventions, and graphical symmetry symbols.
- [DejaVu fonts](https://dejavu-fonts.github.io/) (derived from Bitstream Vera) for sign, figure, and billboard glyph rendering ([LICENSE.fonts](LICENSE.fonts)).
- The [Materials Project](https://materialsproject.org) ([Jain et al., 2013](https://doi.org/10.1063/1.4812323)) and [MPContribs](https://contribs.materialsproject.org) ([Huck et al., 2016](https://doi.org/10.1002/cpe.3698)) for the crystal structure records in `data/mpcontribs/` (CC BY 4.0; see [LICENSE.media](LICENSE.media)), [Cordero et al. (2008)](https://doi.org/10.1039/B801115J) for covalent radii, and ASE's `jmol_colors` table for Jmol element colours.
- Project contributors: Viejay Ordillo ([@vzordillo](https://github.com/vzordillo)) for project direction, base game and pedagogical design, core crystallographic symmetry engine, museum worlds, assessments, and system integration; Lenard Tamayo ([@lvtamayo](https://github.com/lvtamayo)) for the crystal exhibit rooms and MPContribs pipeline; Davis Magpantay ([@Dexva](https://github.com/Dexva)) for the museum NPCs; [@aritraroy24](https://github.com/aritraroy24) for Prism's chat window, pixel billboard, and multi-provider tutor settings; and Rev Odevilas ([@rbsodevilas](https://github.com/rbsodevilas)) and Yuan Placides ([@yplacides](https://github.com/yplacides)) for project presentations and documentation write-ups. Originated at the Open Scientific Intelligence (OSI) Hackathon 2026.
- Portions of the software, figures, documentation, and tests were drafted and audited with AI assistance from Anthropic Claude, OpenAI Codex, and Google Gemini through the Google Antigravity for Science program; the authors directed all design decisions and independently verified the resulting code and scientific content.

## Licence

- **Source code**: GNU Lesser General Public License v2.1 or later ([LICENSE](LICENSE)).
- **Original textures, figures, audio, 3D atom mesh, and curriculum text**: Creative Commons Attribution-ShareAlike 4.0 International ([LICENSE.media](LICENSE.media)).
- **Font glyph rasters**: Rendered from DejaVu fonts under the Bitstream Vera license ([LICENSE.fonts](LICENSE.fonts)).
- **MPContribs crystal structure data** (`data/mpcontribs/` and derived voxel tables): Creative Commons Attribution 4.0 International ([LICENSE.media](LICENSE.media)).

Copyright (c) 2026 Viejay Ordillo and the crystalminer contributors.
