# Installation and Reproducible Offline Setup

crystalminer runs as a self-contained game inside **Luanti** (formerly Minetest). All blocks, textures, font glyphs, diagrams, audio effects, atomic crystal structures, and assessment tools are bundled in the repository. No internet connection, external mods, or API credentials are required to install, teach with, or assess learners in crystalminer.

## 1. Engine requirements

- **Supported engine versions**: Luanti / Minetest **5.4 or newer** (`min_minetest_version = 5.4` in [`../../game.conf`](../../game.conf)).
- **Recommended classroom version**: **Luanti 5.10+ or 5.18+** from [luanti.org/downloads](https://www.luanti.org/downloads/).
- **Continuous integration baseline**: Verified automatically against Minetest `5.4.1` (Ubuntu 22.04), Minetest `5.6.1` (Ubuntu 24.04), and official Luanti `5.18.1` ([`../../.github/workflows/tests.yml`](../../.github/workflows/tests.yml)).
- **Classroom version parity**: When hosting a multiplayer LAN classroom, install the same major/minor Luanti release on the instructor host and all student workstations to ensure network protocol compatibility.

## 2. Installing Luanti and crystalminer

### Step 1: Install Luanti

- **Windows**: Download the official 64-bit portable ZIP or installer from [luanti.org/downloads](https://www.luanti.org/downloads/) and extract or install it.
- **macOS**: Download the `.dmg` bundle from [luanti.org/downloads](https://www.luanti.org/downloads/) and drag **Luanti.app** into `/Applications`, or install via Homebrew:
  ```bash
  brew install --cask luanti
  ```
- **Linux**: Install the official Flatpak (`flatpak install flathub org.luanti.luanti`) or your distribution's `luanti` / `minetest` package (version `5.4` or newer):
  ```bash
  # Debian / Ubuntu
  sudo apt-get update && sudo apt-get install -y minetest
  ```

### Step 2: Locate Luanti's `games/` directory

The most reliable way on every platform is inside Luanti itself:
1. Open **Luanti**.
2. Select the **About** tab at the top of the main menu.
3. Click **Open User Data Folder**.
4. Open the `games` subfolder inside that directory (create a folder named `games` if it does not yet exist).

Typical default user-data paths by operating system (depending on whether your package uses the `luanti` or legacy `minetest` directory name):

| Platform | Typical `games/` path |
|---|---|
| **Windows (portable ZIP)** | `<extracted-luanti-folder>\games\` |
| **Windows (installer)** | `%APPDATA%\Luanti\games\` or `%APPDATA%\Minetest\games\` |
| **macOS** | `~/Library/Application Support/luanti/games/` or `~/Library/Application Support/minetest/games/` |
| **Linux (native)** | `~/.luanti/games/` or `~/.minetest/games/` |
| **Linux (Flatpak)** | `~/.var/app/org.luanti.luanti/.luanti/games/` or `~/.var/app/org.luanti.luanti/.minetest/games/` |

### Step 3: Place `crystalminer` in `games/`

Clone the repository directly into `games/crystalminer`, or download and extract the repository ZIP archive:

```bash
git clone https://github.com/vzordillo/crystalminer.git crystalminer
```

If you downloaded a ZIP archive from GitHub (for example `crystalminer-main.zip`), extract it and rename the folder to **`crystalminer`**. Verify that [`game.conf`](../../game.conf) sits directly at `games/crystalminer/game.conf` (not nested one level deeper as `games/crystalminer/crystalminer-main/game.conf`).

### Step 4: Create and launch a world

1. Start (or restart) **Luanti** and open the **Start Game** tab.
2. Click the **crystalminer** icon in the row of game icons along the bottom of the window.
3. Click **New**, enter a world name (for example `Chem101_Pilot`), leave mapgen set to `singlenode`, and click **Create**.
4. Select the new world and click **Play Game**.
5. On first launch, crystalminer emerges and constructs the Museum of Crystals and Symmetry, 6 crystal exhibit rooms, and 23 symmetry worlds asynchronously (~30 seconds). An on-screen notice (`"Building the museum... please wait a moment."`) appears until construction finishes; subsequent launches load immediately.

## 3. Classroom LAN setup (offline multiplayer)

1. **Pre-build the world before class**: Open your classroom world once in singleplayer and wait ~30 seconds for initial world generation to finish, then exit to the main menu.
2. **Select assessment scope (optional)**: In Luanti's main menu, open **Settings → Content: Games → crystalminer**:
   - For a single 45-minute introductory session covering Tier 0 and Tier 1, set **Assessment scope** (`crystalminer.assessment_scope`) to `intro` (5 items).
   - For multi-session courses covering Tiers 0–4, keep the default `full` (11 items), or turn automatic prompts off via `crystalminer.pretest = false`.
3. **Start the server**: Return to **Start Game**, select **crystalminer** and your pre-built world, tick **Host Server**, verify the port (default UDP `30000`), choose your instructor username and password, and click **Host Game**. (The host account automatically receives the `teacher` privilege; grant it to co-instructors or TAs with `/grant <name> teacher`.)
4. **Connect student machines**: On each student workstation (running the same Luanti version on the same local network, with crystalminer installed or streamed directly from the server), open the **Join Game** tab, enter the instructor computer's LAN IP address and port `30000`, enter an assigned **pseudonymous handle** (for example `seat01`, never the student's full legal name), and click **Register and Join**.

## 4. Reproducible offline acceptance test

Independent instructors and reviewers can verify that crystalminer operates end-to-end without network services or credentials using the following checklist:

1. **Disconnect from the network**: Install Luanti and `games/crystalminer`, confirm no `.env` file or API keys are set, and turn off Wi-Fi / unplug Ethernet.
2. **Launch a fresh world**: Start Luanti, select **crystalminer**, create a new world, click **Play Game**, and wait ~30 seconds for `"Building the museum..."` to clear.
3. **Take the introductory pre-test**: Run `/pretest intro` (or click **Start** if `crystalminer.assessment_scope = intro`) and answer all 5 baseline items.
4. **Unlock Tier 1 at the Symmetry Gate**: Walk north from the foyer into **Gallery 1**, inspect Displays A–D, run `/quiz`, and answer all 5 questions to unlock Tier 1.
5. **Verify chirality prediction on the Try-it Pad**: Walk west from the foyer into the **Workshop**, build an asymmetric block shape inside `YOUR SHAPE`, left-click lever **M**, and submit a handedness prediction before inspecting `COPY`.
6. **Verify construction, prediction, and active modes in Tier 1**: Walk north to the **Portal Hall**, punch the **Mirror Plaza** (`m`) or **Fourfold Tower** (`4`) portal, place a block inside the build region, answer the multiplicity prediction prompt, enable `/step on` to watch named copies appear sequentially, and run `/whatsymmetry`.
7. **Verify offline crystal exhibits**: Return to the **Portal Hall**, punch the **Crystal Exhibit 1** side portal (`exhibit_1`), and confirm that one of the built-in MPContribs crystal structures (`CaTiO3`, `SrTiO3`, or `MgMn4O8`) loads with an `"Offline mode: showing built-in crystal ... (MPContribs, CC BY 4.0)"` notice and zero network errors.
8. **Complete the paired post-test and inspect `/class`**: Run `/posttest intro`, answer the 5 items, and run `/class` to confirm pre/post scores, Hake normalized gain `<g>`, Marx & Cummings normalized change `c`, and prediction counts are displayed.
9. **Verify name-free CSV export**: Run `/exportdata offline_check`, open `<user-data-folder>/worlds/<world-name>/`, and inspect `crystalminer_tests_offline_check.csv`, `crystalminer_predictions_offline_check.csv`, and `crystalminer_discoveries_offline_check.csv`. Confirm all responses are present under a random hexadecimal `participant` ID and zero player usernames appear anywhere in the CSV files.

## 5. Developer and automated test setup (optional)

Developers and reviewers who want to run the automated test suites from a terminal need:

1. **LuaJIT** (or Lua 5.1) for standalone unit tests:
   ```bash
   # macOS (Homebrew)
   brew install luajit

   # Ubuntu / Debian
   sudo apt-get install -y luajit
   ```
2. **Luanti binary** for the headless server integration test (`tests/run_server_test.sh` auto-detects `luantiserver`, `minetestserver`, `luanti`, `minetest`, or `/Applications/luanti.app/Contents/MacOS/luanti`).

Run the primary Luanti verification suite from the repository root:

```bash
tests/run_all.sh
# Or pass an explicit Luanti binary path:
tests/run_all.sh /Applications/luanti.app/Contents/MacOS/luanti
```

### Optional dependencies

- **Experimental browser companion tests (`experimental/web/`)**: Install Node.js 22+ and PHP CLI, then run:
  ```bash
  tests/run_all.sh --with-web
  ```
- **Offline asset regeneration (`tools/*.py`)**: All generated PNGs, glyph tables, OBJ meshes, and Ogg Vorbis audio files are already committed to git. To re-run the Python generators after modifying artwork or font scripts, install the pinned packages in [`../../tools/requirements.txt`](../../tools/requirements.txt):
  ```bash
  python3 -m pip install -r tools/requirements.txt
  ```

## 6. Optional AI tutor: local presets and subscription CLI bridge

By default `crystalminer.tutor_enabled = false`, so crystalminer makes zero outbound HTTP requests and all lessons, quizzes, books, exhibits, and NPCs run offline. To enable optional AI chat for Prism (`/ask`), Concierge Aura (`/support`), Archivist Clara, Barista Matteo, and Scout Nova, add `secure.http_mods = crystalminer` and `crystalminer.tutor_enabled = true` to `minetest.conf`, then choose one of the presets below (also summarized in-game under `/support` → **Connect AI**). For copy-paste `minetest.conf` blocks, live Materials Project MPContribs exhibits, and NPC examples, see [ai-and-live-exhibits.md](ai-and-live-exhibits.md).

### Local AI server presets (no API key required)

| Preset | Default endpoint | Environment override | Example `crystalminer.tutor_model` |
|---|---|---|---|
| **Ollama** | `http://localhost:11434/v1` | `OLLAMA_API_BASE` | `ollama/llama3.2` |
| **LM Studio** | `http://localhost:1234/v1` | `LM_STUDIO_API_BASE` | `lm_studio/<model>` |
| **llama.cpp** | `http://127.0.0.1:8080/v1` | `LLAMACPP_API_BASE` | `llamacpp/local` |

### Non-API subscription CLI bridge (`tools/ai_bridge.py`)

If you already have a signed-in local `claude`, `agy` (Antigravity CLI), `codex`, `gemini`, or `ollama` CLI on the host machine, you can bridge it without separate API billing using the Python 3 standard-library bridge (zero pip dependencies). The bridge automatically discovers installed CLIs on `PATH` and in `~/.local/bin`, `/opt/homebrew/bin`, and `/usr/local/bin`.

```bash
# Optional shared bearer token between the bridge and Luanti:
export CRYSTALMINER_BRIDGE_TOKEN="$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')"

# Runs loopback-only on http://127.0.0.1:8787/v1 (refuses non-loopback --host):
python3 tools/ai_bridge.py --default-backend claude --timeout 45 --max-concurrency 2

# Verify which local CLI binaries are detected (booleans only, no paths leaked):
curl -s http://127.0.0.1:8787/health
```

Then configure `minetest.conf` with your chosen backend:

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
# Claude CLI subscription examples:
crystalminer.tutor_model = local_bridge/claude:sonnet
# crystalminer.tutor_model = local_bridge/claude:opus
# Antigravity (agy) CLI subscription examples (run `agy models` to list available IDs):
# crystalminer.tutor_model = local_bridge/agy:gemini-4-hydrogen-low
# crystalminer.tutor_model = local_bridge/agy:gemini-4-carbon-low
# crystalminer.tutor_model = local_bridge/agy:claude-sonnet-5-5-low
# Other local CLI backends:
# crystalminer.tutor_model = local_bridge/codex
# crystalminer.tutor_model = local_bridge/gemini
# crystalminer.tutor_model = local_bridge/ollama:llama3.2
```

Supported `local_bridge/<spec>` values are `claude`, `agy`, `codex`, `gemini`, `ollama`, or `<backend>:<submodel>` (such as `local_bridge/claude:sonnet`, `local_bridge/claude:opus`, `local_bridge/agy:gemini-4-hydrogen-low`, `local_bridge/agy:gemini-4-carbon-low`, `local_bridge/agy:claude-sonnet-5-5-low`, `local_bridge/codex`, `local_bridge/gemini`, or `local_bridge/ollama:llama3.2`). Override the bridge URL with `CRYSTALMINER_BRIDGE_URL` (default `http://127.0.0.1:8787/v1`). The bridge enforces loopback-only binding, `Host`/`Origin`/`Sec-Fetch-Site` validation, no wildcard CORS, static tool-disabled/sandboxed subprocess arguments (`shell=False`), an isolated empty temporary working directory per call, a 128 KiB body cap, and a 64,000-character prompt cap.

## 7. Troubleshooting

| Symptom | Cause and resolution |
|---|---|
| crystalminer icon does not appear in Luanti's bottom game bar | Ensure the folder is inside `games/` (not `mods/`) and that `games/crystalminer/game.conf` exists directly without an extra nested `crystalminer-main/` subfolder. Restart Luanti. |
| Spawned on flat terrain with `"Building the museum... please wait a moment."` | Normal on the very first launch of a new world (~30 seconds while mapblocks emerge asynchronously). Wait until the notice clears and the museum foyer appears around you. |
| Students get `"Connection timed out"` joining LAN server | Confirm host and student computers are on the same local subnet (some campus guest Wi-Fi networks isolate clients), verify the host firewall permits inbound **UDP port 30000** for Luanti, and confirm identical Luanti versions. |
| Prism says `"I'm asleep: the AI tutor isn't set up on this server yet"` | Expected in default offline mode (`crystalminer.tutor_enabled = false`). No AI tutor is needed for any curriculum tier, quiz, or `/symmetry <symbol>` command. |
