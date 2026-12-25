# World, Interactive Systems, and Commands Reference

This reference catalogs crystalminer's controls, Museum of Crystals and Symmetry, 4-Wing Campus, Symmetry Town, Underground Crystal Mine, Procedural Crystal World & 5×5 Symmetry Continent, all interactive lab systems, the 5-tier 23-world curriculum, the 37-NPC cast, and all learner and teacher chat commands.

For step-by-step learner walkthroughs, see [learners.md](../tutorials/learners.md). For optional AI chat and NPC screenshots, see [ai-and-live-exhibits.md](../how-to/ai-and-live-exhibits.md).

---

## 1. Controls summary

| Input | Action |
|---|---|
| **W A S D** + mouse | Walk and look around |
| **K** | Toggle fly mode (**Space** to rise, **Shift** to descend) |
| **J** | Toggle fast movement |
| **Right-click** | Place selected block (when pointing at empty air inside a region or Try-it Pad, places 3 nodes ahead of eye position); interact with signs or NPCs |
| **Left-click** (punch) | Dig/remove blocks in buildable regions; trigger portals, Try-it Pad levers, clue crystals, and NPC dialogue |
| **1 – 8** / mouse wheel | Select coloured building block (blocks are infinite; **Q** item-dropping is disabled to keep floors clear) |
| **I** | Open progress board (tier status, remaining quizzes, **World Map**, **Return to Museum**, teleport buttons, and all 17 free buildable blocks: 16 colours plus glass) |
| **V** | Cycle the live corner minimap (`crystalminer Map (2D)`, `Wide Map (360m)`, `Underground Mine Radar`, `Off`) |
| **T** or **/** | Open chat to enter commands (e.g. `/map`, `/track`, `/home`, `/quiz`, `/step`, `/tour`, `/guide`) |

---

## 2. Museum of Crystals and Symmetry

Players spawn in the foyer of the **Museum of Crystals and Symmetry**:

- **Foyer, Workshop, and Visitor Information**: Orientation boards, floor plan, inlaid **Symmetry Compass Rose** mosaic island and four slate-plinth crystal vitrines, the **Help & AI Support Desk** (`Concierge Aura`, `/support`), **The Unit Cell Shop** (`Shopkeeper Toby`, crystal vitrines), the **Try-it Pad** to the west (levers **T**, **R**, **M**, **I** testing chirality—where a mirror or inversion copy can be rotated to match the original if and only if the shape possesses an improper symmetry operation: a mirror plane, an inversion centre, or a rotoinversion such as `-4`—plus a craft reading nook), and **Visitor Information** to the east (glossary, reading corner, Prism desk, and south-wall pixel billboard).
- **Gallery 1 — Four kinds of symmetry**: Displays A–D introducing translation, rotation, reflection, and inversion (the Tier-0 Symmetry Gate quiz), Curator's Bench & Planter Promenade, exact crystallographic sculptures (including `-4` rotoinversion and `-43m` tetrahedral sculptures), and west/east double side doors opening onto the outdoor campus.
- **Gallery 2 — A history of crystallography & holograms**: Twelve illustrated history panels from Steno (1669) to the International Year of Crystallography (2014), woven aisle runners, study seating alcoves, six specimen vitrines, Haüy's stepped octahedron, `Docent Dr. Steno`, and six static particle-hologram pedestals previewing the six crystal exhibit rooms.
- **Gallery 3 — Crystals at the atomic scale**: Six block-scale crystal structure models—copper (`fcc`, `Fm-3m`), alpha-iron (`bcc`, `Im-3m`), rock salt (`NaCl`, `Fm-3m`), caesium chloride (`CsCl`, `Pm-3m`), strontium titanate perovskite (`SrTiO3`, `Pm-3m`), and diamond (`C`, `Fd-3m`)—each paired with a unit-cell diagram and a gold clue crystal (`/hunt`), flanked by mineral study desks, 16 hanging brass-rod skylight lanterns, and `Dr. Ada Miller` on the north promenade.
- **Portal Hall**: Framed portals ordered by tier leading to 23 expanded (`R = 68`) themed symmetry worlds on the connected **Symmetry Continent**, tier-aligned rugs, four seating gardens, the grand **Symmetry Continent Directory Desk** (`crystalminer:continent_atlas`), exact `2/m` and chiral `222` sculptures, `Scout Nova`, and six side-wall portals (`exhibit_1`–`exhibit_6`) leading to walk-in unit-cell crystal exhibit rooms.

<table>
  <tr>
    <td width="50%"><img src="../images/foyer.jpg" alt="The museum foyer: red carpet framed by an inlaid Symmetry Compass Rose, four crystal vitrines, welcome board, and four-symmetries diagram"></td>
    <td width="50%"><img src="../images/gallery1.jpg" alt="Gallery 1: the Symmetry Gate displays, each with a plaque"></td>
  </tr>
  <tr>
    <td>The foyer: inlaid Symmetry Compass Rose, crystal vitrines, and welcome board.</td>
    <td>Gallery 1: the four displays of the Symmetry Gate.</td>
  </tr>
  <tr>
    <td><img src="../images/gallery3.jpg" alt="Gallery 3: crystal-structure models built one block per atom beneath hanging skylight lanterns"></td>
    <td><img src="../images/portal_hall.jpg" alt="The Portal Hall: Symmetry Continent Directory Desk, seating gardens, sculptures, and framed portals to all 23 symmetry worlds"></td>
  </tr>
  <tr>
    <td>Gallery 3: crystal structures built one block per atom beneath skylight lanterns.</td>
    <td>The Portal Hall: Continent Directory Desk, seating gardens, and portals to all 23 symmetry worlds and 6 exhibit rooms.</td>
  </tr>
</table>

---

## 3. Four-Wing Museum Campus

Walk outside through the Foyer or Gallery 1 side doors (or teleport via `/goto park`, `cafe`, `library`, `observatory`, `amphitheatre`, `promenade`, `help_desk`) to explore all four campus wings:

- **South Grand Symmetry Park**: Bragg Reflecting Pool (`mm2` basin with `4mm` crystal obelisk) and two exact `23 × 23` `4mm` parterre gardens.
- **West Bravais Park**: SW **Bravais Orchard & Outdoor `p4m` Symmetry Chess Pavilion**, Café Lattice with `Barista Matteo` and `PhD Student Sam`, exact 180°-symmetric **2-Fold Hedge Maze**, Hexagonal Crystal Gazebo, and **Symmetry Amphitheatre**.
- **East Campus**: SE **Haüy Cleavage Courtyard & Calcite Fountain**, two-story **Royal Crystallographic Library** with `Archivist Clara` and `Quiet Reader Owen`, copper-domed **X-Ray Diffraction Observatory** topped by a 4-fold Laue skylight with `Astronomer Astrid`, and NE **Astronomer's Sundial Terrace**.
- **North Crystal Promenade & Statue Terrace**: Towering crystal monuments, twin reflecting pools, pergola lectern, and `Sculptor Renée`.

<table>
  <tr>
    <td width="50%"><img src="../images/campus_bragg_park.jpg" alt="South Grand Symmetry Park with the mm2 Bragg Reflecting Pool, 4mm obelisk, and two 23x23 4mm parterre gardens"></td>
    <td width="50%"><img src="../images/campus_library.jpg" alt="Royal Crystallographic Library ground-floor rotunda with Archivist Clara, reading lecterns, and dark-oak shelf friezes"></td>
  </tr>
  <tr>
    <td>South Grand Symmetry Park: Bragg Reflecting Pool (<code>mm2</code>/<code>4mm</code>) and twin <code>23 × 23</code> <code>4mm</code> parterres.</td>
    <td>Royal Crystallographic Library: interactive bookshelves, reading lecterns, and Archivist Clara.</td>
  </tr>
  <tr>
    <td><img src="../images/campus_observatory.jpg" alt="X-Ray Diffraction Observatory interior with central diffractometer, 4-fold Laue skylight, and Astronomer Astrid"></td>
    <td><img src="../images/campus_cafe_maze.jpg" alt="West Bravais Park showing Café Lattice, the exact 180-degree 2-Fold Hedge Maze, Hexagonal Crystal Gazebo, and Symmetry Amphitheatre"></td>
  </tr>
  <tr>
    <td>X-Ray Diffraction Observatory: reciprocal-space (ZOLZ) diffraction viewer, 4-fold skylight, and Astronomer Astrid.</td>
    <td>West Bravais Park: Café Lattice, 2-Fold Hedge Maze (180° symmetry), Crystal Gazebo, and Amphitheatre.</td>
  </tr>
  <tr>
    <td><img src="../images/campus_bravais_orchard.jpg" alt="Southwest Campus Bravais Orchard and Outdoor Symmetry Chess Pavilion with 2D p4m checkered travertine and slate patio, crystal rooks, and timber pergola"></td>
    <td><img src="../images/campus_hauy_courtyard.jpg" alt="Southeast Campus Haüy Cleavage Courtyard and -3m Calcite Fountain with four specimen vitrines, colonnade, Royal Library, and Mine Headframe beyond"></td>
  </tr>
  <tr>
    <td>SW Campus: Bravais Orchard &amp; Outdoor Symmetry Chess Pavilion (<code>2D p4m</code> patio and Bragg pergola).</td>
    <td>SE Campus: Haüy Cleavage Courtyard &amp; <code>-3m</code> Calcite Fountain with four specimen vitrines.</td>
  </tr>
</table>

---

## 4. Symmetry Town and Underground Crystal Mine

Six surrounding architectural districts and a full subterranean mine complex are reachable on foot or via `/goto market`, `clocktower`, `synchrotron`, `glasshouse`, `mine`, `geodes`, `belltower`, and `artisans`:

- **South — Crystal Canal, Symmetry Market Square & Clock Tower**: Arched stone bridges spanning the Crystal Canal, Canal Mine Express Kiosk, 24 m **Octahedral Clock Tower** (`Clockmaker Horatio`), six craft stalls (`Gem Cutter Maya`, `Baker Emil`), and eight furnished Academic Townhouses with clickable doors.
- **North — Synchrotron Storage Ring Lab**: Circular copper-and-glass storage ring (`R_in = 24`, `R_out = 34`) lined with clickable `beamline_magnet` consoles, four tangential Beamline Hutches (`BL-1`–`BL-4`), walk-in courtyard park & fountain, visitor terrace, and `Dr. Lin`.
- **Southwest — Arched Botanical Glasshouse & Phyllotaxis Conservatory**: Vaulted glass conservatory with honeycomb `mosaic_6` flooring, golden-angle floral beds, interactive conservatory console, and `Botanist Iris`.
- **Northwest & Northeast**: **Artisans' Lapidary Quarter** (`Lapidary Master Kaito`) with a 22 m climbable **West Crystal Lookout Tower**, and the 26 m **Crystal Bell Tower** (`Bellkeeper Sol`) overlooking the **Geode Sculpture Park**.
- **Southeast — Mineralogy Guild Hall, Mine Headframe & Underground Crystal Mine**: Assay Office (`geode_lab`), Mine Headframe, walkable spiral descent shaft, and clickable **Mine Cage Elevator** `waystone` connecting `(146, 1, -76)` ↔ `(146, -18, -76)`. Below ground (`Y = -26..-5`), `Chief Geologist Dr. Mohs` and `Miner Pip` staff timbered `mine_rail` drifts branching into **4 Giant Walk-In Crystal Geode Caverns**: *Amethyst Cathedral* (`SiO2`, `P3_1 2 1`), *Fluorite Cube Vault* (`CaF2`, `Fm-3m`), *Pyrite Striation Chamber* (`FeS2`, `Pa-3`), and *Emerald Beryl Grotto* (`Be3Al2Si6O18`, `P6/mcc`).

### Symmetry Town districts

<table>
  <tr>
    <td width="50%"><img src="../images/aerial_south_town.jpg" alt="South aerial panorama of Symmetry Town: Market Square, 24 m Octahedral Clock Tower, Crystal Canal and arched bridges, Bragg Reflecting Pool, Museum, Botanical Glasshouse, Mine Headframe, Lookout and Bell Towers, and snow-capped Crystal Highlands on the horizon"></td>
    <td width="50%"><img src="../images/aerial_north_synchrotron.jpg" alt="North aerial panorama over the circular Synchrotron Storage Ring and four tangential beamline hutches, North Promenade, Observatory dome, Bell and Lookout Towers, Museum, and southern mountain horizon"></td>
  </tr>
  <tr>
    <td>South Town Panorama: Market Square, Clock Tower, Crystal Canal, Bragg Park, Museum, Glasshouse, Mine Headframe, and Crystal Highlands horizon.</td>
    <td>North Panorama: Synchrotron Storage Ring with four beamline hutches, North Promenade, Observatory dome, Lookout &amp; Bell Towers, and Museum.</td>
  </tr>
  <tr>
    <td><img src="../images/town_market_clocktower.jpg" alt="Symmetry Town South showing the Crystal Canal, arched stone bridges, Symmetry Market Square craft stalls, Octahedral Clock Tower, and Academic Townhouses"></td>
    <td><img src="../images/town_market_street.jpg" alt="Street view inside Symmetry Market Square with the 24 m Octahedral Clock Tower, six red and teal craft stalls, Clockmaker Horatio, Gem Cutter Maya, Baker Emil, and townhouses"></td>
  </tr>
  <tr>
    <td>Symmetry Town South: Crystal Canal, arched stone bridges, Market Square stalls, Octahedral Clock Tower, and Academic Townhouses.</td>
    <td>Symmetry Market Square street view: 24 m Octahedral Clock Tower, six craft stalls, and town NPCs.</td>
  </tr>
  <tr>
    <td><img src="../images/town_synchrotron_ring.jpg" alt="Synchrotron Storage Ring Lab front atrium with Dr. Lin, glowing blue beamline magnets visible through the curved glass ring, tangential beamline hutch, and twin snow-capped crystal peaks"></td>
    <td><img src="../images/town_synchrotron.jpg" alt="Overhead view of the Synchrotron Storage Ring Lab north of campus showing the circular copper roof, central courtyard fountain, and all four tangential beamline hutches"></td>
  </tr>
  <tr>
    <td>Synchrotron Storage Ring Lab: glowing <code>beamline_magnet</code> ring, Dr. Lin, tangential beamline hutches, and snow-capped peaks.</td>
    <td>Synchrotron Storage Ring overview: full accelerator ring, interior courtyard park, and all four beamline hutches.</td>
  </tr>
  <tr>
    <td><img src="../images/town_glasshouse_interior.jpg" alt="Interior barrel-vault view of the Botanical Glasshouse and Phyllotaxis Conservatory with Fibonacci crystal-orchid beds, hexagonal mosaic_6 floor, and Botanist Iris"></td>
    <td><img src="../images/town_glasshouse_canal.jpg" alt="Exterior view of the arched Botanical Glasshouse and Phyllotaxis Conservatory beside the Crystal Canal and Academic Townhouses"></td>
  </tr>
  <tr>
    <td>Botanical Glasshouse interior: arched glass vault, Fibonacci crystal-orchid beds, hexagonal <code>mosaic_6</code> floor, and Botanist Iris.</td>
    <td>Botanical Glasshouse exterior overlooking the Crystal Canal and Symmetry Town townhouses.</td>
  </tr>
  <tr>
    <td><img src="../images/town_artisans_lookout.jpg" alt="Northwest Artisans' Lapidary Workshop Quarter with Lapidary Master Kaito, studio vitrines, and the climbable 22 m West Crystal Lookout Tower"></td>
    <td><img src="../images/town_bell_tower.jpg" alt="Northeast 26 m Crystal Bell Tower with verdigris spire and crystal carillon, Bellkeeper Sol, and Geode Sculpture Park"></td>
  </tr>
  <tr>
    <td>NW Artisans' Lapidary Quarter: Master Kaito, specimen studio, and 22 m climbable West Crystal Lookout Tower.</td>
    <td>NE Crystal Bell Tower: 26 m verdigris spire, crystal carillon, Bellkeeper Sol, and Geode Sculpture Park.</td>
  </tr>
</table>

### Underground Crystal Mine and 4 giant geode caverns

<table>
  <tr>
    <td width="50%"><img src="../images/town_mine_headframe.jpg" alt="Southeast Mineralogy Guild Hall and 23 m timber Crystal Mine Headframe above the spiral descent shaft and glowing Mine Cage Elevator waystone, with snow peaks behind"></td>
    <td width="50%"><img src="../images/mine_hub_tunnel.jpg" alt="Underground Mine Hub at depth Y=-18 with Chief Geologist Dr. Mohs, return elevator waystone, spiral shaft stairs, and timber-shored mine_rail tunnel"></td>
  </tr>
  <tr>
    <td>SE Mineralogy Guild &amp; Crystal Mine Headframe: spiral descent shaft, Mine Cage Elevator <code>waystone</code>, ore rail, and mountain backdrop.</td>
    <td>Underground Mine Hub (<code>Y = -18</code>): Chief Geologist Dr. Mohs, return elevator, and timber-shored <code>mine_rail</code> drift.</td>
  </tr>
  <tr>
    <td><img src="../images/geode_amethyst.jpg" alt="Amethyst Cathedral walk-in giant crystal geode cavern inside the Underground Crystal Mine with glowing purple quartz prisms, basalt dome, and mineral reflecting pool"></td>
    <td><img src="../images/geode_fluorite.jpg" alt="Fluorite Cube Vault giant geode cavern with stepped cyan and pink CaF2 cubic Fm-3m formations over underground mineral pools"></td>
  </tr>
  <tr>
    <td><em>Amethyst Cathedral</em>: Quartz (<code>SiO2</code>, trigonal <code>P3_1 2 1</code>) vaulted basalt/ore dome and glowing prisms.</td>
    <td><em>Fluorite Cube Vault</em>: Fluorite (<code>CaF2</code>, cubic <code>Fm-3m</code>) stepped cyan &amp; pink cube clusters.</td>
  </tr>
  <tr>
    <td><img src="../images/geode_pyrite.jpg" alt="Pyrite Striation Chamber giant geode cavern with glowing amber FeS2 cubic Pa-3 crystal pillars, ore veins, and assay desk"></td>
    <td><img src="../images/geode_emerald.jpg" alt="Emerald Beryl Grotto giant geode cavern with tall hexagonal P6/mcc emerald prisms, stone bridge over mineral pool, and moss-stone vault"></td>
  </tr>
  <tr>
    <td><em>Pyrite Striation Chamber</em>: Pyrite (<code>FeS2</code>, cubic <code>Pa-3</code>) glowing amber pillars and ore veins.</td>
    <td><em>Emerald Beryl Grotto</em>: Beryl (<code>Be3Al2Si6O18</code>, hexagonal <code>P6/mcc</code>) emerald prisms and mineral pool bridge.</td>
  </tr>
</table>

---

## 5. Procedural Crystal World, 5×5 Symmetry Continent, and 23 Symmetry Worlds

Beyond Symmetry Town's flat plateau, `mapgen_terrain.lua` deterministically generates five crystallographic biomes—*Crystal Highlands* (snow-capped peaks up to `y = 50` with glowing amethyst & quartz spires), *Symmetry Pine Forest* (oak & tapered pine conifers, wildflowers, crystal clusters), *Stratified Crystal Canyon* (sandstone rivers at `y = 0`), *Basalt Symmetry Badlands* (stepped mesas with ancient 3-, 4-, and 6-fold monoliths), and *Subterranean Geode Caverns* (`y = -48..-12`, safely excluded beneath Town, Museum, Campus, and Underground Mine).

All 23 symmetry worlds expand to radius `R = 68` on a `5 × 5` continent grid (`160`-block spacing), joined by 36 paved inter-world **Crystal Avenues**, 15 river-crossing stone bridge arches, 20 **Crystal Overlook Belvederes**, 23 world `waystone`s, and 4 **Tier Junction Plazas** (with `Cartographer Vera` at the SW Junction `(480, 1, 480)`).

<table>
  <tr>
    <td width="50%"><img src="../images/biome_highlands_river.jpg" alt="Live procedural Crystal World terrain showing 48 m snow-capped Amethyst and Quartz Highlands with crystal spires, a winding mineral river in a sandstone canyon, pine and oak forest hills, and basalt monoliths"></td>
    <td width="50%"><img src="../images/continent_junction.jpg" alt="Southwest Symmetry Continent Junction Plaza at (480, 480) with Cartographer Vera, glowing Atlas waystone, mosaic plaza, corner lanterns, radiating Crystal Avenues, and stone river bridge"></td>
  </tr>
  <tr>
    <td>Procedural Crystal World biomes: 48 m Amethyst &amp; Quartz Highlands, winding mineral river canyon, pine/oak forest, and basalt monoliths.</td>
    <td>SW Continent Junction Plaza <code>(480, 480)</code>: Cartographer Vera, Atlas <code>waystone</code>, and Crystal Avenues linking neighbouring symmetry worlds.</td>
  </tr>
  <tr>
    <td><img src="../images/mirror_plaza.jpg" alt="Mirror Plaza: an orange-and-black butterfly bisected by the vertical blue mirror plane, with a symmetric pavilion and reflecting pool beyond"></td>
    <td><img src="../images/kaleidoscope.jpg" alt="The Kaleidoscope world: a star built from one seed piece by 48 symmetry operations, framed inside the open glass cube with 3D symmetry markers"></td>
  </tr>
  <tr>
    <td>Mirror Plaza (<code>m</code>): build half a butterfly and the mirror plane generates the other half.</td>
    <td>The Kaleidoscope (<code>m-3m</code>): 48 symmetry operations turn one asymmetric seed into a star.</td>
  </tr>
  <tr>
    <td><img src="../images/hud_fourfold_tower.jpg" alt="Expanded R=68 Fourfold Tower with a four-bladed windmill, procedural Crystal Highlands horizon, top-right circular minimap and compass HUD, and corner stereogram of point group 4"></td>
    <td><img src="../images/guide_window.jpg" alt="The Fourfold Tower field guide window in the unified Slate, Teal and Warm Gold theme with diagram, numbered steps, real-world example, and top-right Close button"></td>
  </tr>
  <tr>
    <td>Expanded <code>R = 68</code> Fourfold Tower (<code>4</code>) with 3D axis markers, circular minimap &amp; compass HUD, and corner stereogram.</td>
    <td>Unified field guide window with diagram, numbered steps, and a real-world example.</td>
  </tr>
  <tr>
    <td><img src="../images/world_spiral_tower.jpg" alt="Expanded R=68 Spiral Tower (P4_1) world showing the central four-fold screw helix, walkable helical tower folly, Quartz Pavilion, pine and oak sanctuary, and cardinal avenues"></td>
    <td><img src="../images/world_weave_tiles.jpg" alt="Expanded R=68 Weave Tiles (p4g) Pattern Garden showing the 36x36 symmetry floor, Weaver's Studio, Trellis Garden, corner pergolas, perimeter ring path, and cardinal avenues"></td>
  </tr>
  <tr>
    <td>Expanded <code>R = 68</code> Spiral Tower (<code>P4_1</code>): helical screw sculpture, walkable tower folly, pine/oak sanctuary, and cardinal avenues.</td>
    <td>Expanded <code>R = 68</code> Pattern Garden — Weave Tiles (<code>p4g</code>): <code>36 × 36</code> symmetry tessellation, studios, pergolas, and North Belvedere.</td>
  </tr>
  <tr>
    <td colspan="2"><img src="../images/world_mystery_lab.jpg" alt="Expanded R=68 Mystery Lab world showing the Detective's Study Manor, neutral courtyard, pine and oak sanctuary, crystal outcrops, and cardinal avenue"></td>
  </tr>
  <tr>
    <td colspan="2">Expanded <code>R = 68</code> Mystery Lab: Detective's Study Manor, neutral courtyard, crystal sanctuary, and cardinal avenue (hidden symmetry kept spoiler-free).</td>
  </tr>
</table>

### Five-tier curriculum (23 symmetry worlds)

| Tier | Theme | Places and symmetry groups | Quiz items |
|---|---|---|---:|
| **0** | Symmetry Gate | Gallery 1 (Displays A–D), Try-it Pad (chirality & improper operations) | 5 |
| **1** | Single operations | Mirror Plaza (`m`), Twofold Yard (`2`), Fourfold Tower (`4`), Inversion Core (`-1`), Translation Hall (`P1`) | 8 |
| **2** | Combining operations | Twin Mirrors (`mm2`), Monoclinic Cube (`2/m`), Square Court (`4mm`), Orthorhombic Cube (`mmm`) | 7 |
| **3** | Three dimensions | Diagonal Cube (`3`), Rotoinversion Room (`-4`), Bar-Three Room (`-3`), Kaleidoscope (`m-3m`), Impossible Room (6-fold grid restriction) | 7 |
| **4** | Lattices and space groups | Screw Hall (`P2_1`), Glide Hall (`Pa`), Spiral Tower (`P4_1`), Mystery Lab (hidden point group), Free Lab (`/symmetry`, `/whatsymmetry`, `/challenge`), Pattern Garden: Mirror Tiles (`pmm`), Glide Tiles (`pgg`), Pinwheel Tiles (`p4`), Weave Tiles (`p4g`) | 13 |

Answering every `/quiz` question at a learner's current tier unlocks building in the next tier's worlds. Worlds above a learner's tier can be visited and observed, while a single allowlist (`core.is_protected`) prevents non-teachers from modifying locked regions, museum architecture, arrival plazas, exhibit rooms, or the Try-it Pad `COPY` box.

---

## 6. Interactive museum, campus, town, and signage systems

Every offline interactive lab and UI system runs with zero HTTP calls and respects all five protected assessment, quiz, prediction, and clue dialogs:

- **Adaptive Day/Night signage (`/signtheme [auto|day|night]`)**: Warm-ivory parchment plaques in daylight (`glow = 5`) transition automatically at night (`tod < 0.21` or `tod > 0.79`) to illuminated obsidian-navy placards (`glow = 9`) with champagne-ivory lettering and glowing cyan metadata lines.
- **Interactive bookshelves & Reader's Passport**: Click any museum, campus, town, mine, or world bookshelf (or lectern) to read its featured volume and track `X / 14 books read` across sessions.
- **Chalkboard Bragg's Law Lab**: Click any chalkboard in the Workshop, Library, Café, Observatory, Amphitheatre, Town, or symmetry worlds to tune lattice spacing `d`, angle `θ`, X-ray source (`Mo-Kα`, `Cu-Kα`, `Cr-Kα`), and order `n` for $2d \sin\theta = n\lambda$, snap to exact Bragg peaks, or browse the *Point Groups Quick Ref*.
- **Reciprocal-Space (ZOLZ) Diffractometer**: Click the Observatory diffractometer to inspect zero-layer (ZOLZ / precession / SAED) diffraction slices for NaCl (`Fm-3m`, `[001]` `hk0` 4-fold), Copper (`Fm-3m`, `[001]` `hk0` 4-fold), Diamond (`Fd-3m`, `[001]` `hk0` `d`-glide absences `h+k=4n`), α-Quartz (`P3_1 2 1` / `P3_2 2 1`, 6-fold `6mm` on the `hk.0` ZOLZ slice via Friedel's Law vs 3-fold `3m` in 3D `[0001]` Laue), and an icosahedral `m-3-5` Al–Mn Quasicrystal (10-fold `10mm` golden-ratio SAED ZOLZ along a `-5` axis).
- **Café Lattice 14 Bravais Espresso Menu**: Click the counter to sample 6 blends spanning all 7 crystal systems and 14 Bravais lattices, granting a 60-second caffeine speed boost (`speed = 1.45, jump = 1.18`) that reconciles cleanly with sitting and disconnects.
- **Unit Cell Shop & Mineral Specimen Vitrines**: Click any vitrine for curated mineral specimen cards (8 minerals) or click the Foyer shop counter to equip 4 free hotbar block palettes (*Classic Rainbow*, *Gemstone Vault*, *Earth & Mineral*, *Monochrome Blueprint*).
- **2-Fold Hedge Maze Timer**: Click any of the 4 exact 180°-symmetric amber entrance beacons and race to the central emerald crystal to record your personal best time.
- **Symmetry Amphitheatre Live 3D Stage Demos**: Click the stage console to step through 6 live 3D demonstrations (`P1`, `4`, `m`, `-1`, `-4`, and the `4_1` screw helix) suspended over the stage and auto-cleared back to air.
- **Sittable chairs & benches**: Right-click any chair or bench to sit down; press **Space**, **Shift**, move away, or right-click again to stand up.
- **Mystery Lab Detective's Elimination Notebook**: Click the chalkboard or study desk in the Mystery Lab to log your own rotation, mirror, inversion, and copy-count observations across sessions without spoilers.
- **Synchrotron X-Ray Beamline Console (`crystalminer:synchrotron_lab`)**: Click any `beamline_magnet` console or `Dr. Lin` in the Synchrotron Storage Ring Lab to tune photon energy across 7 steps (`6–25 keV`), compute exact CODATA 2018 wavelength $\lambda = 12.3984198 / E$, compare against Cu-Kα1 (`1.5406 Å`) and Mo-Kα1 (`0.7093 Å`), inspect $d_{\min}$, and calculate exact Bragg $2\theta$ across 5 crystal planes (`Si (111)`, `NaCl (200)`, `Diamond (111)`, `Quartz (101)`, `Lysozyme`).
- **Underground Crystal Mine Mineral Identifier (`crystalminer:geode_lab`)**: Click crystal ore veins, the Assay Office counter, `Dr. Mohs`, `Miner Pip`, or `Master Kaito` to inspect 8 mine species cards (formulas, crystal systems, space groups, Mohs hardness, cleavage, luster, habits) and play the 3-step **Field Identification Challenge** (Hardness → Cleavage & Luster → Habit & Space Group).
- **Botanical Glasshouse Conservatory Guide (`crystalminer:glasshouse_guide`)**: Click the Glasshouse waystone, conservatory console, or `Botanist Iris` to compare 5 real natural symmetry phenomena: Sunflower phyllotaxis (`137.508°` golden angle), Honeycomb (`p6m`), Snowflake Ice Ih (`6/mmm`), Radiolaria (`m-3-5`) / icosahedral viral capsids (`532`), and planispiral *Nautilus* symmetry (`m`, 3D-achiral) vs. chiral helicospiral snail shells and α-quartz (`P3_1 2 1` / `P3_2 2 1`).
- **5×5 Symmetry Continent Atlas (`crystalminer:continent_atlas`) & Mine Cage Elevator**: Click the Portal Hall Directory Desk, any of the 23 world `waystone`s, any of the 4 Continent Junction `waystone`s, or `Cartographer Vera` to see your live coordinates, connected N/S/E/W Crystal Avenue neighbours, distances, tier badges, and 1-click travel to unlocked worlds and Town hubs. Click any Mine Elevator `waystone` (Canal Express Kiosk, Mine Headframe, or Underground Mine Hub) for instant smooth transit between `(146, 1, -76)` and `(146, -18, -76)`.

<table>
  <tr>
    <td width="50%"><img src="../images/ui_world_map.jpg" alt="Unified Slate, Teal and Warm Gold 3-tab interactive /map World Map showing Symmetry Town and Campus with live YOU marker, tracked Synchrotron waypoint, clickable pins, and top-right circular minimap with below-minimap compass HUD"></td>
    <td width="50%"><img src="../images/ui_bragg_lab.jpg" alt="Unified Slate, Teal and Warm Gold Chalkboard Bragg's Law Lab modal over the Bravais Orchard and Chess Pavilion chalkboard showing constructive interference, atomic-plane diagram, X-ray tube selector, and Snap to Bragg peak control"></td>
  </tr>
  <tr>
    <td>Interactive 3-tab <code>/map</code> World Map &amp; Navigator with live <code>YOU</code> position, <code>[Track]</code>/<code>[Go]</code> waypoints, and top-right circular minimap + compass HUD.</td>
    <td>Chalkboard Bragg's Law Lab (<code>crystalminer:bragg_lab</code>): live $2d \sin\theta = n\lambda$ atomic-plane diagram, X-ray source switcher, and <em>Point Groups Quick Ref</em>.</td>
  </tr>
</table>

---

## 7. 14-Book Library and 37-NPC cast

- **14-Book Library**: Twenty-six reading lecterns across the museum, campus, town, and mine (plus 9 symmetry-world lecterns, 35 total) and interactive bookshelves—and `/books` anywhere—open 14 illustrated crystallography volumes offline with persistent **Reader's Passport** progress (`X / 14 books read`).
- **37 Immortal NPCs**: The world is populated by **37 immortal NPCs** across 21 bespoke 6-face pixel-art skins—32 offline characters (8 museum visitors and 24 museum, campus, town, mine, world, and continent characters) plus 5 AI-capable personas (`Prism` at Visitor Information, `Concierge Aura`, `Archivist Clara`, `Barista Matteo`, and `Scout Nova`) with deterministic offline fallbacks. Every NPC displays a role-coloured floating nametag, turns to face interacting players, and opens a centered dialogue card (`crystalminer:npc_dialog`) with portraits, `Next` tip cycling, and landmark actions. See [ai-and-live-exhibits.md §4](../how-to/ai-and-live-exhibits.md#4-ai-and-non-ai-npcs-in-action) for NPC interaction tiers and live screenshots.

---

## 8. Commands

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
| `/signtheme [auto\|day\|night]` | Inspect the adaptive day/night signage theme (teachers may switch between `auto`, `day`, and `night`; `auto` tracks Luanti time of day) |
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
| `/showcase [region \| clear]` | Seed 20 symmetry worlds (or one `<region>`) with example builds (each generated from a single asymmetric seed by the engine; placing examples first empties each region it fills, including any student builds there), or clear all 20 showcase regions (`clear` also removes student builds in those regions) |
| `/exportdata [tag]` | Export pseudonymous, name-free CSV files (`crystalminer_tests[_<tag>].csv`, `crystalminer_predictions[_<tag>].csv`, `crystalminer_discoveries[_<tag>].csv`) into the Luanti world directory (analyze offline with `python3 tools/analyze_assessments.py <world>/crystalminer_tests.csv [--json]`) |
| `/cleardata [player] confirm` | Delete stored pseudonymous assessment records (`assess:<player>`) from `mod_storage` for one learner or for the entire world |
| `/exhibit list`, `/exhibit next [1-6]` | List the crystal structure currently displayed in each of the 6 exhibit rooms, or load the next structure into room `1`–`6` (or the current room) |
| `/clearbillboard` | Reset Prism's south-wall billboard in Visitor Information to the default welcome and glossary screen and clear any persisted Q&A |
