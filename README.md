<p align="center">
  <img src="menu/header.png" alt="crystalminer: Symmetry and crystals, block by block, in a colourful pixel font" width="800">
</p>

# crystalminer

**crystalminer** is an open-source 3D voxel learning environment on [Luanti](https://www.luanti.org) (formerly Minetest) for teaching crystallographic symmetry through construction, prediction, and observation. Learners build inside 23 connected symmetry worlds where every placed or removed block is transformed in real time by the active point group, plane group, or space-group operation: build half a butterfly in Mirror Plaza (`m`) and the mirror plane completes it; place one block in a general position of the Kaleidoscope (`m-3m`) and 48 symmetry-equivalent copies appear.

The primary educational and research release is the **offline-first Luanti game** (`mods/crystalminer/`). Out of the box, crystalminer runs completely offline with zero outbound network requests, zero API keys, and zero software cost: install the game, disconnect from the internet, run a 45-minute introductory lesson or the 5-tier curriculum across the Museum, 4-Wing Campus, Symmetry Town, Underground Crystal Mine, and 23 symmetry worlds, and export name-free CSV assessments locally. Optional networked integrations—**Prism & persona AI chat** (`crystalminer.tutor_enabled = false`), public billboard broadcast (`crystalminer.billboard_broadcast = false`), and **live Materials Project MPContribs exhibits** (`crystalminer.live_exhibits = false`)—are disabled by default.

[![tests](https://github.com/vzordillo/crystalminer/actions/workflows/tests.yml/badge.svg)](https://github.com/vzordillo/crystalminer/actions/workflows/tests.yml)
[![Code licence: LGPL-2.1-or-later](https://img.shields.io/badge/code-LGPL--2.1--or--later-blue.svg)](LICENSE)
[![Media licence: CC BY-SA 4.0](https://img.shields.io/badge/media-CC%20BY--SA%204.0-lightgrey.svg)](LICENSE.media)

<table>
  <tr>
    <td width="50%"><img src="docs/images/mirror_plaza.jpg" alt="Mirror Plaza: an orange-and-black butterfly bisected by the vertical blue mirror plane, with a symmetric pavilion and reflecting pool beyond"></td>
    <td width="50%"><img src="docs/images/kaleidoscope.jpg" alt="The Kaleidoscope world: a star built from one seed piece by 48 symmetry operations, framed inside the open glass cube with 3D symmetry markers"></td>
  </tr>
  <tr>
    <td><strong>Mirror Plaza (<code>m</code>)</strong>: build half a butterfly and the mirror plane generates the other half.</td>
    <td><strong>The Kaleidoscope (<code>m-3m</code>)</strong>: 48 symmetry operations turn one asymmetric seed into a star, with 3D symmetry markers.</td>
  </tr>
</table>

## Quick start (offline, 3 steps)

1. Install **Luanti** (version 5.4+; 5.10+ / 5.18+ recommended) from [luanti.org/downloads](https://www.luanti.org/downloads/) (Windows, macOS, Linux, Android).
2. Clone or extract this repository into `games/crystalminer` inside Luanti's user data folder (**About → Open User Data Folder** in Luanti's main menu), or symlink it there.
3. Launch Luanti, pick the **crystalminer** icon on the **Start Game** tab, click **New**, and click **Play Game** (or tick **Host Server** for an offline classroom LAN).

No external mods, texture packs, internet access, or API keys are required. See [docs/how-to/installation.md](docs/how-to/installation.md) for platform paths, LAN setup, and the offline verification checklist, or [docs/how-to/ai-and-live-exhibits.md](docs/how-to/ai-and-live-exhibits.md) for optional Claude/AGY/Ollama AI chat and live Materials Project exhibits.

## Documentation ([Diátaxis hub](docs/README.md))

| Quadrant | Guide | Summary |
|---|---|---|
| **Tutorials** | [Learner's guide](docs/tutorials/learners.md) | Controls, museum & town tour, predictions, `/step`, `/byhand`, `/whatsymmetry`, and Tiers 0–4 |
| **Tutorials** | [Teacher's guide](docs/tutorials/teachers.md) | 45-minute Tier 0–1 lesson plan, full curriculum, teacher commands, LAN security, and pilot protocol |
| **How-to guides** | [Installation & offline setup](docs/how-to/installation.md) | Windows/macOS/Linux setup, classroom LAN hosting, offline acceptance check, and developer tests |
| **How-to guides** | [Optional AI & live exhibits](docs/how-to/ai-and-live-exhibits.md) | Copy-paste Claude/AGY/Codex/Gemini/Ollama (`tools/ai_bridge.py`), hosted AI, and live MPContribs exhibits |
| **Reference** | [World, labs & commands](docs/reference/world-and-commands.md) | Full Museum, Campus, Town, Underground Mine, 23-world Continent tour, 13 labs, 37 NPCs, and all commands |
| **Reference** | [Scientific reference](docs/reference/science.md) | Doubled-integer affine engine, 32 point groups, cubic-grid constraints, stereograms, and structure provenance |
| **Reference** | [Assessment & governance](docs/reference/assessment.md) | 5-item `intro` / 11-item `full` bank, Hake `<g>` & Marx–Cummings `c`, CSV schemas, and privacy model |
| **Explanation** | [Design & pedagogy](docs/explanation/design-and-pedagogy.md) | Five educational mechanisms, offline-first release scope table, and experimental web boundary |
| **Repository** | [CONTRIBUTING.md](CONTRIBUTING.md) · [CITATION.cff](CITATION.cff) · [experimental/web](experimental/web/README.md) | Contributor workflow, automated test suites, CFF 1.2.0 citation metadata, and experimental Three.js/PHP companion |

## World and UI exhibit

### Symmetry Town and procedural Crystal World biomes

<table>
  <tr>
    <td width="50%"><img src="docs/images/aerial_south_town.jpg" alt="South aerial panorama of Symmetry Town: Market Square, 24 m Octahedral Clock Tower, Crystal Canal and arched bridges, Bragg Reflecting Pool, Museum, Botanical Glasshouse, Mine Headframe, Lookout and Bell Towers, and snow-capped Crystal Highlands on the horizon"></td>
    <td width="50%"><img src="docs/images/biome_highlands_river.jpg" alt="Live procedural Crystal World terrain showing 48 m snow-capped Amethyst and Quartz Highlands with crystal spires, a winding mineral river in a sandstone canyon, pine and oak forest hills, and basalt monoliths"></td>
  </tr>
  <tr>
    <td><strong>Symmetry Town</strong>: Market Square, Octahedral Clock Tower, Crystal Canal, Museum &amp; 4-Wing Campus, Glasshouse, and Mine Headframe.</td>
    <td><strong>Procedural Crystal Biomes</strong>: 48 m Amethyst &amp; Quartz Highlands, sandstone mineral river canyon, pine/oak hills, and basalt monoliths.</td>
  </tr>
</table>

### Synchrotron Lab and Underground Crystal Mine

<table>
  <tr>
    <td width="50%"><img src="docs/images/town_synchrotron_ring.jpg" alt="Synchrotron Storage Ring Lab front atrium with Dr. Lin, glowing blue beamline magnets visible through the curved glass ring, tangential beamline hutch, and twin snow-capped crystal peaks"></td>
    <td width="50%"><img src="docs/images/geode_amethyst.jpg" alt="Amethyst Cathedral walk-in giant crystal geode cavern inside the Underground Crystal Mine with glowing purple quartz prisms, basalt dome, and mineral reflecting pool"></td>
  </tr>
  <tr>
    <td><strong>Synchrotron Storage Ring Lab</strong>: clickable <code>beamline_magnet</code> consoles (6–25 keV CODATA X-rays), Dr. Lin, and four beamline hutches.</td>
    <td><strong>Underground Crystal Mine</strong>: <em>Amethyst Cathedral</em> (<code>SiO2</code>, <code>P3_1 2 1</code>)—one of four walk-in giant geode caverns below depth <code>Y = -18</code>.</td>
  </tr>
</table>

### Unified navigation and interactive labs

<table>
  <tr>
    <td width="50%"><img src="docs/images/ui_world_map.jpg" alt="Unified Slate, Teal and Warm Gold 3-tab interactive /map World Map showing Symmetry Town and Campus with live YOU marker, tracked Synchrotron waypoint, clickable pins, and top-right circular minimap with below-minimap compass HUD"></td>
    <td width="50%"><img src="docs/images/ui_bragg_lab.jpg" alt="Unified Slate, Teal and Warm Gold Chalkboard Bragg's Law Lab modal over the Bravais Orchard and Chess Pavilion chalkboard showing constructive interference, atomic-plane diagram, X-ray tube selector, and Snap to Bragg peak control"></td>
  </tr>
  <tr>
    <td><strong>Unified Navigation (<code>/map</code>)</strong>: 3-tab interactive World Map (Town, Mine, 5×5 Continent), <code>[Track]</code> waypoints, circular minimap, and compass HUD.</td>
    <td><strong>Interactive Labs</strong>: Chalkboard Bragg's Law Lab ($2d \sin\theta = n\lambda$), Reciprocal-Space (ZOLZ) Diffractometer, Synchrotron, Mine Identifier, and 14-Book Library.</td>
  </tr>
</table>

### 3D symmetry markers, stereograms, and field guides

<table>
  <tr>
    <td width="50%"><img src="docs/images/hud_fourfold_tower.jpg" alt="Expanded R=68 Fourfold Tower with a four-bladed windmill, procedural Crystal Highlands horizon, top-right circular minimap and compass HUD, and corner stereogram of point group 4"></td>
    <td width="50%"><img src="docs/images/guide_window.jpg" alt="The Fourfold Tower field guide window in the unified Slate, Teal and Warm Gold theme with diagram, numbered steps, real-world example, and top-right Close button"></td>
  </tr>
  <tr>
    <td><strong>3D Markers &amp; Stereograms</strong>: expanded <code>R = 68</code> Fourfold Tower (<code>4</code>) with <em>International Tables</em> axis markers and corner stereographic projection.</td>
    <td><strong>Field Guides</strong>: illustrated step-by-step guide windows linking each symmetry group to a real molecule, mineral, or tiling.</td>
  </tr>
</table>

### Interactive NPCs and optional AI guides

<table>
  <tr>
    <td width="50%"><img src="docs/images/ui_ai_clara_claude.jpg" alt="Archivist Clara in the Royal Crystallographic Library with her golden floating nametag and live local_bridge/claude:sonnet persona chat window explaining why Shelf 231 is strictly empty and space groups stop at 230"></td>
    <td width="50%"><img src="docs/images/ui_npc_dialog_mohs.jpg" alt="Chief Geologist Dr. Mohs in the Underground Crystal Mine Hub at depth Y=-18 with his floating nametag above the centered crystalminer:npc_dialog offline portrait card displaying Tip 1/4 and Open Underground Mineral Identifier button"></td>
  </tr>
  <tr>
    <td><strong>Optional AI Guides</strong>: Archivist Clara answering live via a local CLI or model server (<code>claude</code>, <code>agy</code>, <code>codex</code>, <code>gemini</code>, or <code>ollama</code>) with zero API keys.</td>
    <td><strong>Offline NPC Cast (37 NPCs)</strong>: Chief Geologist Dr. Mohs's zero-latency offline portrait card with tips and <em>Underground Mineral Identifier</em>.</td>
  </tr>
</table>

Explore the full **41-screenshot visual tour** across every museum gallery, campus wing, town district, underground geode cavern, continent world, and NPC dialog in [docs/reference/world-and-commands.md](docs/reference/world-and-commands.md) and [docs/how-to/ai-and-live-exhibits.md](docs/how-to/ai-and-live-exhibits.md).

## Project layout

```text
game.conf, settingtypes.txt       Luanti game manifest (5.4+, singlenode) and offline-by-default settings
CONTRIBUTING.md, CITATION.cff     Contribution/verification guide, citation metadata, and licences (LICENSE*)
data/mpcontribs/                  Bundled CC BY 4.0 MPContribs crystal structures (CaTiO3, SrTiO3, MgMn4O8)
docs/                             Diátaxis documentation hub (README.md):
  tutorials/                      learners.md, teachers.md
  how-to/                         installation.md, ai-and-live-exhibits.md
  reference/                      world-and-commands.md, science.md, assessment.md
  explanation/                    design-and-pedagogy.md
  images/                         41 full-resolution 1280x800 in-game showcase renders
menu/                             Luanti main-menu icon and header banner
mods/crystalminer/                Primary Luanti mod (pure-Lua symmetry engine, world/town/mine, UI, labs, NPCs)
tools/                            Offline asset generators, loopback ai_bridge.py, assessment analyzer, exporters
tests/                            Pure-Lua unit tests, Python bridge tests, benchmark, and headless server runner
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
