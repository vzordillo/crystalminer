# Optional AI Chat and Live Crystal Exhibits

Both networked integrations in crystalminer are **disabled by default** in [`settingtypes.txt`](../../settingtypes.txt) so classrooms run completely offline without configuration, external accounts, API keys, or unexpected data transmission. Enable either feature only when you explicitly want live Materials Project lookups or live AI tutor chat on a host you control.

---

## 1. Live Materials Project crystal exhibits (`crystalminer.live_exhibits = false`)

In default offline mode, the six permanent Portal Hall exhibit rooms (`exhibit_1`–`exhibit_6`) and their Gallery 2 particle holograms display three built-in bulk crystal structures from [`data/mpcontribs/`](../../data/mpcontribs/) (`CaTiO3`, `SrTiO3`, `MgMn4O8`, CC BY 4.0) with zero HTTP calls.

To fetch additional bulk structures live from the MPContribs REST API:

1. Set `crystalminer.live_exhibits = true` and add `crystalminer` to `secure.http_mods` in `minetest.conf`.
2. Supply a Materials Project API key via `crystalminer.mp_api_key` in `minetest.conf` or the `CRYSTALMINER_MP_API_KEY` / `MP_API_KEY` / `MP_API` environment variable (see [`.env.example`](../../.env.example)).
3. Outbound requests query only structure lists and structure IDs (capped at 30 list requests, 60 detail requests, 60 s wall-clock budget, 3-error circuit breaker, maximum 2 concurrent room loads, sending zero student data) and automatically fall back to the built-in samples on failure.

---

## 2. Prism and persona AI chat (`crystalminer.tutor_enabled = false`)

Prism (at the Visitor Information desk), Concierge Aura (`/support`), Archivist Clara (Royal Library), Barista Matteo (Café Lattice), and Scout Nova (Portal Hall) are grounded in the reviewed curriculum text from `content.lua`, `guides.lua`, and `sculptures.lua` and enforce a hard Mystery Lab anti-leak guard. In default offline mode (`crystalminer.tutor_enabled = false`), zero HTTP calls are made: `/symmetry <symbol>` accepts all canonical Hermann–Mauguin symbols offline, `/support` and the persona NPCs run deterministic offline Q&A, and `/books` serves all 14 books locally.

To enable optional live AI chat:

1. Set `crystalminer.tutor_enabled = true` and add `crystalminer` to `secure.http_mods` in `minetest.conf`.
2. Choose any supported backend via `crystalminer.tutor_model`:
   - **Local servers (no API key)**: `ollama/<model>` (`http://localhost:11434/v1`), `lm_studio/<model>` (`http://localhost:1234/v1`), or `llamacpp/local` (`http://127.0.0.1:8080/v1`).
   - **Non-API local subscription CLI bridge (`tools/ai_bridge.py`)**: Run `python3 tools/ai_bridge.py` (Python 3 stdlib only, loopback-only `127.0.0.1:8787`, 128 KiB request / 64,000-character prompt caps carrying full ~24k-char persona prompts, boolean-only `/health` binary detection, static tool-disabled/sandboxed `shell=False` subprocesses in an empty temp directory, optional `CRYSTALMINER_BRIDGE_TOKEN`) and set `crystalminer.tutor_model` to `local_bridge/claude:sonnet` (or `claude:opus`), `local_bridge/agy:gemini-4-hydrogen-low` (or `agy:gemini-4-carbon-low`, `agy:claude-sonnet-5-5-low`), `local_bridge/codex`, `local_bridge/gemini`, or `local_bridge/ollama:<model>`. See [installation.md §6](installation.md#6-optional-ai-tutor-local-presets-and-subscription-cli-bridge) for all bridge flags and direct presets.
   - **Hosted API providers**: `deepseek/deepseek-flash`, `anthropic/claude-opus-5-5`, `openai/<model>`, `gemini/<model>`, `groq/<model>`, `mistral/<model>`, `openrouter/<org>/<model>`, etc. with the corresponding environment API key (see [`settingtypes.txt`](../../settingtypes.txt) and [`.env.example`](../../.env.example)).
3. By default, `crystalminer.billboard_broadcast = false` keeps student `/ask` conversations private to the learner's own chat window; unmoderated prompts while thinking and off-topic refusals are never broadcast to the public south-wall billboard. If an instructor explicitly sets `crystalminer.billboard_broadcast = true`, answered on-topic Q&A pairs appear without player names on the Visitor Information wall and can be cleared at any time with `/clearbillboard`.

---

## 3. Quick setup: Power NPCs with your own Claude or AGY subscription (no API key)

Already signed into the **Claude CLI** (`claude`) or **Antigravity CLI** (`agy`)—or `codex`, `gemini`, or local `ollama`—on your machine? Run the stdlib-only loopback bridge to power Prism (`/ask`), Concierge Aura (`/support`), Archivist Clara, Barista Matteo, and Scout Nova using your existing subscription with **zero separate API keys**:

### Step 1 — Start the local loopback bridge and check detected CLIs

```bash
# In one terminal from the repository root (binds strictly to 127.0.0.1:8787):
python3 tools/ai_bridge.py

# Verify which signed-in CLIs are ready (booleans only, no paths leaked):
curl -s http://127.0.0.1:8787/health
```

### Step 2 — Paste one 4-line block into your Luanti `minetest.conf` and restart Luanti

Open `minetest.conf` inside Luanti's User Data Folder (**About → Open User Data Folder**) and add one of the configurations below:

**Option A — Claude subscription (`claude:sonnet` or `claude:opus`):**

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
crystalminer.tutor_model = local_bridge/claude:sonnet
crystalminer.tutor_timeout = 60
```

**Option B — Antigravity (`agy`) subscription (`agy:gemini-4-hydrogen-low`, `agy:gemini-4-carbon-low`, or `agy:claude-sonnet-5-5-low`; run `agy models` to list IDs):**

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
crystalminer.tutor_model = local_bridge/agy:gemini-4-hydrogen-low
crystalminer.tutor_timeout = 60
```

**Option C — Codex CLI, Gemini CLI, or local Ollama via the bridge:**

```ini
secure.http_mods = crystalminer
crystalminer.tutor_enabled = true
# Pick one: local_bridge/codex | local_bridge/gemini | local_bridge/ollama:llama3.2
crystalminer.tutor_model = local_bridge/codex
crystalminer.tutor_timeout = 60
```

*(Optional shared bearer auth: export `CRYSTALMINER_BRIDGE_TOKEN` in the same environment as both `tools/ai_bridge.py` and Luanti. See [installation.md §6](installation.md#6-optional-ai-tutor-local-presets-and-subscription-cli-bridge) for all bridge flags and direct Ollama/LM Studio/`llama.cpp` presets.)*

---

## 4. AI and non-AI NPCs in action

All **37 NPCs** display role-coloured floating nametags, turn toward interacting players, and operate across three interaction tiers:

1. **Offline character & visitor NPCs (32 NPCs)**: 24 museum, campus, town, mine, world, and continent characters plus 8 museum visitors run 100% offline with zero latency, opening centered `crystalminer:npc_dialog` portrait cards with multi-tip cycling (`Next`) and one-click landmark actions.
2. **Offline-fallback AI personas (5 NPCs)**: In default offline mode (`crystalminer.tutor_enabled = false`), Concierge Aura (`/support`), Archivist Clara, Barista Matteo, Scout Nova, and Prism make zero HTTP calls and answer instantly via grounded deterministic rules with strict Mystery Lab anti-leak guards.
3. **Live subscription CLI bridge & local/hosted AI**: Enabling `crystalminer.tutor_enabled = true` with `tools/ai_bridge.py` (or Ollama/LM Studio/`llama.cpp`/hosted APIs) upgrades those 5 personas in place to live curriculum-grounded chat using existing signed-in `claude`, `agy`, `codex`, `gemini`, or `ollama` subscriptions—no separate API keys required.

<table>
  <tr>
    <td width="50%"><img src="../images/ui_ai_clara_claude.jpg" alt="Archivist Clara in the Royal Crystallographic Library with her golden floating nametag and live local_bridge/claude:sonnet persona chat window explaining why Shelf 231 is strictly empty and space groups stop at 230"></td>
    <td width="50%"><img src="../images/ui_ai_matteo_agy.jpg" alt="Barista Matteo behind the Café Lattice espresso bar with his floating nametag and live local_bridge/agy:gemini-4-hydrogen-low persona chat window explaining why periodic 5-fold pastries violate the crystallographic restriction"></td>
  </tr>
  <tr>
    <td><strong>Archivist Clara</strong> (<code>crystalminer:persona_chat</code>): live <code>local_bridge/claude:sonnet</code> reply grounded in library history, with quick prompts and <em>Open 14-Book Library</em> action.</td>
    <td><strong>Barista Matteo</strong> (<code>crystalminer:persona_chat</code>): live <code>local_bridge/agy:gemini-4-hydrogen-low</code> reply on the crystallographic restriction, with <em>Open 14 Bravais Espresso Menu</em> action.</td>
  </tr>
  <tr>
    <td><img src="../images/ui_support_aura.jpg" alt="Concierge Aura at the Museum Foyer Help & AI Support Desk with her cyan floating nametag and the 4-tab /support Help Desk on Tab 4 Ask Support answering how to use /map and visit the Underground Crystal Mine via local_bridge/claude:sonnet"></td>
    <td><img src="../images/ui_npc_dialog_mohs.jpg" alt="Chief Geologist Dr. Mohs in the Underground Crystal Mine Hub at depth Y=-18 with his floating nametag above the centered crystalminer:npc_dialog offline portrait card displaying Tip 1/4 and Open Underground Mineral Identifier button"></td>
  </tr>
  <tr>
    <td><strong>Concierge Aura</strong> (<code>crystalminer:support</code>): 4-tab Help Desk (Controls &amp; Landmarks, Offline FAQ, Connect AI, Ask Support) answering <code>/map</code> &amp; Underground Mine questions live via <code>local_bridge/claude:sonnet</code>.</td>
    <td><strong>Chief Geologist Dr. Mohs</strong> (<code>crystalminer:npc_dialog</code>): 100% offline zero-latency portrait card with pixel-art sprite, multi-tip cycling, and <em>Open Underground Mineral Identifier</em> action.</td>
  </tr>
</table>

For data-transmission details when optional network features are enabled, see [assessment.md §6.3](../reference/assessment.md#63-external-network-transmission-disclosure).
