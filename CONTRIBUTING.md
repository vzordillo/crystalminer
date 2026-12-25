# Contributing to crystalminer

Contributions from crystallography instructors, students, education researchers, and software developers are welcome. This guide covers how to report bugs or scientific issues, propose improvements, run the automated verification suite, and follow crystalminer's architectural conventions.

## Ways to contribute

- **Report software bugs or usability friction**: Installation problems, unclear controls, multiplayer edge cases, or broken commands.
- **Review scientific and crystallographic content**: Point-group, plane-group, or space-group descriptions, Hermann–Mauguin notation, stereograms, 3D symmetry markers, real-world mineral/molecular examples, or unit-cell representations (see [docs/reference/science.md](docs/reference/science.md)).
- **Share classroom pilot feedback or lesson materials**: Observations from running the 45-minute introductory lesson or full curriculum, timing adjustments, common learner misconceptions, or new Free Lab challenges (see [docs/tutorials/teachers.md](docs/tutorials/teachers.md)).
- **Contribute code, curriculum text, or translations**: Bug fixes, regression tests, accessibility improvements, or curriculum edits in [`mods/crystalminer/content.lua`](mods/crystalminer/content.lua) and [`mods/crystalminer/guides.lua`](mods/crystalminer/guides.lua).

## Getting help and reporting issues

Use the [GitHub Issues](https://github.com/vzordillo/crystalminer/issues) tracker for bug reports, scientific questions, feature requests, and instructor support. Keep issue titles short and specific, and apply an appropriate label (e.g., `bug`, `crystallography`, `pedagogy`, `documentation`, `enhancement`).

### Reporting a software bug

Include:
1. Operating system and version (Windows, macOS, or Linux distribution).
2. Luanti version (shown in the bottom corner of Luanti's main menu, e.g., `Luanti 5.18.1`).
3. Whether you are playing in singleplayer or hosting/joining a multiplayer server, and whether any optional settings (`crystalminer.tutor_enabled`, `crystalminer.live_exhibits`, `crystalminer.billboard_broadcast`, `crystalminer.assessment_scope`) differ from defaults.
4. Exact steps or chat commands to reproduce the issue, what happened, and any error lines from Luanti's `debug.txt`.

### Reporting a scientific or pedagogical issue

Include:
1. The exact location in the game (world ID from `/regions`, museum gallery, exhibit room, quiz question, or guide window) and the file/line if known (most learner-facing text lives in [`mods/crystalminer/content.lua`](mods/crystalminer/content.lua) and [`mods/crystalminer/guides.lua`](mods/crystalminer/guides.lua)).
2. The crystallographic or pedagogical inaccuracy (e.g., group symbol, axis orientation, site multiplicity, coordination count, or ambiguous phrasing for first-time learners).
3. An authoritative reference supporting the correction, such as *International Tables for Crystallography, Volume A* (ed. M. I. Aroyo, 2016) or peer-reviewed crystallographic literature, or an intentional pedagogical tradeoff to document in [docs/reference/science.md](docs/reference/science.md).

## Development setup and running tests

### Prerequisites

- **LuaJIT** (`luajit`, or `lua5.1`) to execute the standalone unit test suites.
- **Luanti** (`5.4+`, `5.18+` recommended) providing `luanti --server` (or `luantiserver` / `minetestserver`) for headless integration testing.
- **Optional (experimental browser companion only)**: Node.js 22+ and PHP CLI (`php -l`).
- **Optional (offline asset regeneration only)**: Python 3 with pinned packages in [`tools/requirements.txt`](tools/requirements.txt) (`python3 -m pip install -r tools/requirements.txt`) and DejaVu Sans fonts (resolved across Linux, macOS, Homebrew, Windows, `--font-dir`, or `CRYSTALMINER_FONT_DIR` by [`tools/font_util.py`](tools/font_util.py)).

### Primary verification suite

Run all 32 pure-Lua unit test suites, the Python AI bridge security tests (`tests/test_ai_bridge.py`), and the headless Luanti in-server integration self-test (`mods/crystalminer/selftest.lua`):

```bash
tests/run_all.sh [path-to-luanti-binary]
```

You can also run individual tiers directly:

```bash
# Run a single pure-Lua unit test suite
luajit tests/test_symmetry.lua

# Run all pure-Lua unit test suites
for t in tests/test_*.lua; do luajit "$t" || exit 1; done

# Run the headless Luanti server self-test
tests/run_server_test.sh [path-to-luanti-binary]
```

### Experimental web companion verification

The primary Luanti release gate does not depend on Node.js or PHP. If your change modifies shared domain modules (`symmetry.lua`, `content.lua`, `guides.lua`, `elements.lua`, `exhibit_live.lua`, `exhibit_data.lua`, `tutor.lua`) or anything under `experimental/web/` or `tools/export_*.{lua,sh}`, refresh the static web bundle and run the web suite:

```bash
luajit tools/export_web.lua
tests/run_all.sh --with-web
```

If your change alters physical museum, campus, or town geometry (`lobby.lua`, `furniture.lua`, `sculptures.lua`, `museum.lua`, `campus_layout.lua`, `campus.lua`, `town_layout.lua`, `town.lua`, `npc_roster.lua`, `signs.lua`), also re-snapshot the museum bundle with a Luanti binary:

```bash
tools/export_museum.sh [path-to-luanti-binary]
```

## Architecture and coding conventions

1. **Pure-domain vs. Luanti-shell separation**:
   - Core mathematical, pedagogical, and data-processing modules—`symmetry.lua`, `lessons.lua`, `assess.lua`, `content.lua`, `guides.lua`, `elements.lua`, `stereo.lua`, `structures.lua`, `gate.lua`, `decor.lua`, `exhibit_live.lua`, `hologram_logic.lua`, and `tutor.lua`—must remain pure Lua 5.1 / LuaJIT with **no `core.*` or `minetest.*` engine calls** so they can be tested standalone.
   - Runtime modules that combine pure state logic with Luanti UI (such as `learning.lua` and `tour.lua`) place pure state functions at the top of the file and return early when `core` is absent.
2. **Strict lexical scope hygiene and capability isolation**:
   - Every variable and helper function must be `local`. `_G.crystalminer` (initialized once in `mods/crystalminer/init.lua`) is the sole global variable across the entire Lua codebase.
   - Privileged Luanti handles (`core.request_http_api()` and `core.get_mod_storage()`) stay strictly local to `mods/crystalminer/init.lua` and are passed only to authorized feature modules via `loadfile(...)(private_deps)`. Never attach `http` or `storage` to `_G.crystalminer`.
3. **Offline-by-default invariant**:
   - The primary Luanti game must remain 100% playable, testable, and exportable offline with zero credentials. Optional networked features (`crystalminer.tutor_enabled`, `crystalminer.live_exhibits`, `crystalminer.billboard_broadcast`) must remain `false` by default in [`settingtypes.txt`](settingtypes.txt).
4. **Scientific verification**:
   - Never hardcode or copy engine outputs into tests as unverified ground truth. Mathematical tests in `tests/test_symmetry.lua` and `tests/test_science.lua` should check independently derived *International Tables* orders, coordinates, determinants, and coordination counts.
   - Verify any edited sign or guide copy with `luajit tests/test_signs.lua` and `luajit tests/test_guides.lua` to confirm glyph availability, sign line-width bounds, and numerical agreement with the symmetry engine.

## Pull request workflow

1. Create a dedicated branch for each bug fix or feature (`git checkout -b fix/short-description`); do not commit directly to `main`.
2. Keep changes surgical and focused on the issue being solved. Add or update unit/integration tests for every behavioral or scientific change.
3. Verify that `tests/run_all.sh` passes with zero failures and `git status` shows no unintended generated-file drift.
4. In your pull request description, state:
   - **Defect or goal**: What problem or curriculum need the change addresses.
   - **Change**: Summary of modules or content modified.
   - **Evidence**: Exact verification commands run and their output.

## Community expectations and licensing

crystalminer is maintained for classrooms, learners, and open scientific education. All participants are expected to keep discussions constructive, factual, and respectful, addressing technical or pedagogical changes rather than individuals, and prioritizing learner privacy, classroom safety, and scientific integrity (zero fabricated citations, data, or claims).

By submitting a contribution, you agree that your contributed source code is licensed under the **GNU Lesser General Public License v2.1 or later** ([LICENSE](LICENSE)) and any contributed original media, figures, or lesson text is licensed under **Creative Commons Attribution-ShareAlike 4.0 International** ([LICENSE.media](LICENSE.media)).
