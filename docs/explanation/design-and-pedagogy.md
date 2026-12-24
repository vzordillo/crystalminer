# Pedagogical Design, Release Scope, and Offline-First Architecture

This document explains why crystalminer is built around constructive 3D voxel symmetry, how its five pedagogical mechanisms work together, what belongs inside the primary offline-first Luanti educational release versus optional integrations, and why the experimental browser companion is scoped separately.

---

## 1. Educational contribution

Spatial symmetry operations—especially operations that combine point transformations with lattice translations, such as screw axes and glide planes, or improper rotoinversions such as `-4`—are difficult to reconstruct from two-dimensional textbook projections alone ([Graw & Stalke, 2022](https://doi.org/10.1107/S1600576721012218)). crystalminer addresses this teaching problem through five design mechanisms:

- **Constructive symmetry.** Learners build discrete 3D motifs inside bounded regions and observe symmetry operations act directly on their own blocks rather than viewing static pre-rendered shapes.
- **Prediction before observation.** On the Try-it Pad, learners predict whether a translated, rotated, reflected, or inverted shape can be rigidly rotated to match the original before seeing the copy. On the first placement in each symmetry world, learners predict the orbit multiplicity—including sites lying directly on a mirror plane, rotation axis, or inversion centre—before copies materialize.
- **Active decomposition modes.** `/step` reveals symmetry-generated copies one operation at a time with plain-language operation names, and `/byhand` disables automatic copying so learners place each symmetric image manually against immediate coordinate verification.
- **Progressive 3D-to-2D linking.** Five curriculum tiers progress from single operations (Tier 0–1) and operation products (Tier 2) to 3D cubic point groups and the crystallographic restriction (Tier 3), then periodic space-group operations, plane groups, and symmetry identification (Tier 4), paired continuously with *International Tables* 3D markers and corner stereographic projections.
- **Instructor and assessment tooling.** Built-in teacher commands (`/class`, `/settier`, `/showcase`, `/exportdata`, `/cleardata`) and two paired assessment scopes (`intro` 5-item lesson check and `full` 11-item curriculum check) support structured classroom instruction without external accounts or cloud services.

For crystallographic engine details and deliberate voxel-grid simplifications, see [science.md](../reference/science.md). For assessment design, scoring formulas, and data governance, see [assessment.md](../reference/assessment.md).

---

## 2. Release scope and offline-first architecture

The primary research and educational release is the **offline-first Luanti game** (`mods/crystalminer/`). Out of the box, every curriculum tier, world, atomic model, book, interactive lab, NPC, and assessment runs locally with zero outbound network requests, zero API keys, and zero software cost:

| Component | Status | Network & credentials |
|---|---|---|
| Luanti game (`mods/crystalminer/`) | Primary release | Fully offline; zero credentials |
| Pure-Lua crystallographic engine (`symmetry.lua`, `elements.lua`, `stereo.lua`) | Primary release | Pure Lua; independently unit-tested |
| Built-in museum, 4-wing campus, Symmetry Town & Underground Mine, procedural Crystal World terrain, 14 books, 6 atomic models, and 3 baked MPContribs exhibits | Primary release | Bundled locally; CC BY-SA 4.0 / CC BY 4.0 |
| 5-tier curriculum, 23 connected `R = 68` symmetry worlds, 13 interactive labs, guides, `/step`, `/byhand`, `/tour`, `/support`, `/books`, 37 NPCs, and assessments | Primary release | Stored locally in Luanti `mod_storage` |
| Prism & persona AI chat (`crystalminer.tutor_enabled`) | Optional (disabled by default) | Requires `secure.http_mods` + local Ollama/LM Studio/`llama.cpp`, hosted API key, or loopback `tools/ai_bridge.py` |
| Live MPContribs exhibit fetcher (`crystalminer.live_exhibits`) | Optional (disabled by default) | Requires `secure.http_mods` + Materials Project API key |
| Browser Three.js/PHP companion ([`experimental/web/`](../../experimental/web/README.md)) | Experimental companion | Separate from primary JOSE Luanti release |

Keeping the mathematical core (`symmetry.lua`, `elements.lua`, `stereo.lua`, `content.lua`, `lessons.lua`, `assess.lua`, `guides.lua`, `structures.lua`, `exhibit_live.lua`, `tutor.lua`) pure Lua 5.1 / LuaJIT with zero engine dependencies allows fast standalone mathematical verification while keeping privileged Luanti handles (`http`, `mod_storage`) isolated inside `mods/crystalminer/init.lua` closures.

**Coordinate convention:** Crystal axes (`x` east, `y` north, `z` up) map to Luanti world axes (`X` east, `Y` up, `Z` north) via `S.CRYSTAL_TO_WORLD` (`x, z, y`).

---

## 3. Experimental browser companion scope rationale

[`experimental/web/`](../../experimental/web/README.md) contains an experimental Three.js and PHP browser companion generated from the Lua crystallographic engine (`luajit tools/export_web.lua` and `tools/export_museum.sh`). It is retained in the repository to preserve shared scientific export tooling and development history, but it is **outside the primary JOSE educational software submission** (which evaluates the offline-first Luanti game).

Because the primary release gate must not depend on Node.js, PHP, or external web servers, the browser companion is verified in a separate CI job (`experimental-web`) and optional local test flag (`tests/run_all.sh --with-web`).
