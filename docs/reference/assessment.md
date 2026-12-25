# Assessment, Scoring, and Data Governance Reference

This document specifies crystalminer's built-in learning assessment instruments, multiplicity prediction logging, statistical summary formulas, exported CSV schemas, and student data privacy model, verified directly against [`../../mods/crystalminer/assess.lua`](../../mods/crystalminer/assess.lua), [`../../mods/crystalminer/learning.lua`](../../mods/crystalminer/learning.lua), and [`../../mods/crystalminer/content.lua`](../../mods/crystalminer/content.lua).

> **Validation status:** All scoring formulas, input-bounds checks, scope separations, cross-language CSV reproducibility, and CSV serialization invariants are verified by automated unit and headless server tests (`tests/test_assess.lua`, `tests/test_csv_repro.lua`, `mods/crystalminer/selftest.lua`). **Classroom piloting and psychometric item validation with student cohorts have not yet been conducted** (`TODO: post-pilot item difficulty, completion rates, and empirical score distributions`; see [docs/tutorials/teachers.md §7](../tutorials/teachers.md#7-ready-to-run-classroom-pilot-protocol)).

---

## 1. Assessment scopes and lifecycle (`full` vs. `intro`)

crystalminer supports two distinct paired pre/post-assessment scopes so single-session introductory lessons and multi-session full-curriculum deployments remain methodologically aligned and never mix in storage or CSV analysis:

| Scope | Phase keys in storage & CSV | Item count | Target curriculum endpoint | Settings & commands |
|---|---|---:|---|---|
| **`full`** *(default)* | `pre`, `post` | **11 items** | Full 5-tier curriculum (Tiers 0–4: point groups, crystallographic restriction, screws, glides, lattices) | `crystalminer.assessment_scope = full`; `/pretest [full]`, `/posttest [full]` |
| **`intro`** | `pre_intro`, `post_intro` | **5 items** | 45-minute introductory lesson (Tiers 0–1: group order, site on symmetry element, handedness, inversion) | `crystalminer.assessment_scope = intro`; `/pretest intro`, `/posttest intro` |

### 1.1 Eligibility and automatic-offer rules (`learning.lua`)

1. **Master toggle (`crystalminer.pretest`, default `true`)**:
   - Controls **both** automatic pre-test offers on join and automatic post-test offers on tier advancement (`M.should_offer_pretest`, `M.should_offer_posttest`). When set to `false`, neither test is prompted automatically, though learners can still invoke `/pretest` and `/posttest` manually if instructed.
2. **Pre-test guard (`M.can_pretest`)**:
   - Must be taken at **Tier 0** before unlocking higher tiers. If a learner has already advanced to `tier > 0` without taking the pre-test, `/pretest` declines to record a contaminated baseline (`"The pre-test is only for before you start (tier 0)"`).
   - Automatically offered once 2 seconds after joining at Tier 0 (polling `cm.window_open(name)` so it never overwrites an active window, while `guide_window.lua` defers arrival guides until the pre-test prompt is completed or dismissed).
3. **Post-test guard and deferred automatic offers (`M.can_posttest`, `M.should_offer_posttest`)**:
   - Requires a **completed baseline pre-test** (`A.has_pre`):
     - For `full`, `pre` (all 11 items) must be complete, and the learner must have reached `max_tier` (**Tier 4**). Automatically offered 4 seconds after levelling up to Tier 4.
     - For `intro`, an eligible baseline is **either** a completed 5-item `pre_intro` **or** a **completed 11-item** full `pre` (`A.complete(rec, "pre", items)`). An incomplete full pre-test (for example, 5–10 of 11 responses recorded in `pre`, even if all 5 introductory item IDs are among them) does **not** qualify as an introductory baseline and is excluded from `/posttest intro` eligibility and paired summaries. Manual `/posttest intro` is unlocked as soon as the learner completes the Symmetry Gate quiz (**Tier 1 or higher**), allowing instructors to administer it at the end of a 45-minute single-session class even if not every student finished all 8 Tier-1 questions. Automatic offer under `crystalminer.assessment_scope = intro` triggers upon reaching **Tier 2** (`M.posttest_trigger_tier`, completion of all Tier-1 worlds).
   - **Deferred retry while busy**: Automatic post-test prompts are not marked as offered until the test window is actually presented. If another assessment or formspec window (`cm.window_open(name)`) is open when the delayed trigger fires, crystalminer keeps the prompt pending, retries periodically while busy, and presents the post-test **once** when the learner returns to normal gameplay (clearing any pending retry if the learner disconnects, completes the test manually, or assessments are disabled).
4. **Formspec input integrity (`A.answer`, `M.step_test_fields`, `M.step_predict_fields`)**:
   - `A.answer` validates that `phase` belongs to `{ pre, post, pre_intro, post_intro }`, `item_id` exists in the active scope's item list, and `choice` is an integer satisfying `0 <= choice < #it.options`. Out-of-range or non-integer client packets return `false` without mutating the record.
   - Pressing `Esc` during a test preserves already-answered items so the learner can finish remaining items later via `/pretest` or `/posttest`.

---

## 2. Complete assessment item bank

Every item is written in plain language explaining any technical term without giving away the answer, and every item concludes with `"I don't know yet"` (scored as incorrect, `correct = 0`, to reduce blind guessing). Option indices (`choice` and `answer`) are **0-based** (`0` to `#options - 1`).

| # | Item ID (`item`) | Concept tag (`tag`) | In `intro`? | Options (`0`-based; bold = correct `answer`) | Curriculum alignment |
|---:|---|---|:---:|---|---|
| 1 | `order4` | `group order` | **Yes** | `0`: 1, `1`: 2, **`2`: 4**, `3`: 8, `4`: I don't know yet | Tier 1 (`Fourfold Tower`, `4`) |
| 2 | `order6` | `group order (transfer)` | **Yes** | `0`: 2, `1`: 3, **`2`: 6**, `3`: 12, `4`: I don't know yet | Transfer item (6-fold rotation not buildable on cubic grid) |
| 3 | `on_element` | `site on a symmetry element` | **Yes** | **`0`: 1**, `1`: 2, `2`: I don't know yet | Tier 1 (`Mirror Plaza` & special-position predictions) |
| 4 | `handedness` | `handedness` | **Yes** | `0`: Turning it (a rotation), `1`: Sliding it (a translation), **`2`: Mirroring it (a reflection)**, `3`: None of these, `4`: I don't know yet | Tier 0 (`Symmetry Gate` & `Try-it Pad`) |
| 5 | `inversion` | `inversion` | **Yes** | `0`: 2 west and 3 up, **`1`: 2 west and 3 down**, `2`: 2 east and 3 down, `3`: I don't know yet | Tier 0–1 (`Symmetry Gate` Display D & `Inversion Core`, `-1`) |
| 6 | `combine_mm` | `combining operations` | No | **`0`: A half turn about the line where the mirrors meet**, `1`: A quarter turn about that line, `2`: A trip through a centre point (an inversion), `3`: Nothing else, `4`: I don't know yet | Tier 2 (`Twin Mirrors`, `mm2`) |
| 7 | `rotoinversion` | `rotoinversion` | No | `0`: Yes, **`1`: No**, `2`: I don't know yet | Tier 3 (`Rotoinversion Room`, `-4`) |
| 8 | `restriction` | `crystallographic restriction` | No | `0`: Yes, **`1`: No**, `2`: Only cubic crystals, `3`: I don't know yet | Tier 3 (`Impossible Room` & Gallery 2 `1982` panel) |
| 9 | `screw` | `screw axis` | No | `0`: Turns it half a turn, **`1`: Turns it half a turn and moves it half a repeat along the axis**, `2`: Mirrors it and moves it half a repeat, `3`: I don't know yet | Tier 4 (`Screw Hall`, `P2_1`) |
| 10 | `glide` | `glide plane` | No | **`0`: Mirrors it, then slides it along the mirror by part of a repeat (usually half)**, `1`: Turns it, then slides it along the turning axis, `2`: Mirrors it twice, `3`: I don't know yet | Tier 4 (`Glide Hall`, `Pa`, & `Glide Tiles`, `pgg`) |
| 11 | `lattice_cscl` | `lattice versus structure` | No | `0`: Yes, there is an ion at the centre, **`1`: No: the ion at the centre is a different kind**, `2`: I don't know yet | Gallery 3 (`Caesium chloride`, `Pm-3m` vs. `Iron`, `Im-3m`) |

---

## 3. In-world multiplicity predictions (`predictions`)

In every multi-operation or periodic symmetry world (excluding `Free Lab`, `Mystery Lab`, and 1-operation non-periodic `Impossible Room`), the first block a learner places opens `crystalminer:predict_count` before symmetric copies materialize:

- The engine computes the exact distinct orbit size `actual = #S.images(r, pos.x, pos.y, pos.z)` for that coordinate alongside the general-position product `operations = #r.group.ops * cells`.
- Up to four sorted candidate counts are generated by `A.count_options(actual, operations)`—always including both `actual` and `operations` so placing a block directly on a mirror plane, rotation axis, or inversion centre tests whether the learner recognizes reduced site multiplicity.
- Submitted guesses are validated strictly against `pd.options` (`M.step_predict_fields`) before logging `{ region, guess, actual, operations, t }`. If a player disconnects while the prompt is open, the uncopied seed block is removed (`learning.lua`, `on_leaveplayer`, lines 1013–1022) so shared worlds never retain asymmetric orphan blocks.

---

## 4. Scoring formulas, class dashboard views, and limitations

`A.summary(records, items, scope)` in [`../../mods/crystalminer/assess.lua`](../../mods/crystalminer/assess.lua) computes separate descriptive summaries for `full` ($N = 11$) and `intro` ($N = 5$), displayed in the teacher `/class` dashboard and reproduced offline by [`../../tools/analyze_assessments.py`](../../tools/analyze_assessments.py).

### 4.0 Teacher dashboard scopes (`/class [all|intro|full]`)

Teachers can inspect classroom progress across all scopes or focus on one scope using `/class [all|intro|full]` (default `all`) or the interactive scope switcher buttons (**`All`**, **`Full (11)`**, **`Intro (5)`**) at the top of the dashboard:

- **`All`** *(default)*: Displays both full and introductory scores side-by-side in each learner's pre/post cells whenever both exist (for example, `8/11 | 4/5i`), ensuring simultaneous results from both scopes are never concealed.
- **`Full (11)`**: Displays full 11-item pre/post results and the full-scope summary.
- **`Intro (5)`**: Displays introductory 5-item results and the intro-scope summary, including any eligible completed 11-item `pre` baseline scored on the 5 introductory items (labeled e.g. `3/5 (from full)`).

### 4.1 Hake (1998) class-average normalized gain $\langle g \rangle$

For all $n_{\text{paired}}$ learners who completed **both** the baseline pre-test and the post-test for the given scope, let $\langle \text{pre} \rangle_{\text{paired}}$ and $\langle \text{post} \rangle_{\text{paired}}$ denote the paired class mean raw scores out of $N$:

$$\langle g \rangle = \frac{\langle \text{post} \rangle_{\text{paired}} - \langle \text{pre} \rangle_{\text{paired}}}{N - \langle \text{pre} \rangle_{\text{paired}}}$$

- **Why ratio of paired class means is used**: Computing single-student Hake ratios $g_i = (\text{post}_i - \text{pre}_i)/(N - \text{pre}_i)$ and averaging them produces severe negative bias whenever a high-pre-test learner regresses (for example, $10 \to 4$ on an 11-item test yields $g_i = -6.0$, whereas gains are bounded above by $+1.0$) and forces omission of learners who score $N/N$ on the pre-test and regress on the post-test. Using paired class means matches Hake (1998) directly and retains ceiling-pre-test learners in the cohort mean.
- **Edge cases**: `hake_gain` returns `nil` when `n_paired == 0` or when $\langle \text{pre} \rangle_{\text{paired}} = N$ (entire class at ceiling on the pre-test; division by zero).

### 4.2 Marx & Cummings (2007) symmetric individual normalized change $c_i$

To summarize individual-level changes symmetrically across $[-1, +1]$, `A.normalized_change(pre, post, max)` implements Marx & Cummings (2007):

$$c_i = \begin{cases}
\dfrac{\text{post}_i - \text{pre}_i}{N - \text{pre}_i} \in (0, 1] & \text{if } \text{post}_i > \text{pre}_i \\[10pt]
\dfrac{\text{post}_i - \text{pre}_i}{\text{pre}_i} \in [-1, 0) & \text{if } \text{post}_i < \text{pre}_i \\[10pt]
0 & \text{if } 0 < \text{post}_i = \text{pre}_i < N \\[4pt]
\text{nil (excluded)} & \text{if } \text{post}_i = \text{pre}_i = 0 \text{ or } \text{post}_i = \text{pre}_i = N
\end{cases}$$

- **Edge cases**: Per Marx & Cummings (2007), learners tied at the floor ($0 \to 0$) or ceiling ($N \to N$) have undefined normalized change (`nil`) and are excluded from `mean_change` (whose denominator `n_change` is displayed explicitly alongside `n_paired` in `/class`, e.g., `Paired: 18 (raw mean 4.5 -> 7.6/11). Supplementary: Hake <g>=0.48 (n=18), Marx-Cummings c=0.46 (n=17)`).
- **Intro pairing rule**: In `A.summary(..., "intro")`, a learner is included only if they completed `pre_intro` (all 5 `A.INTRO_IDS` items) or completed `post_intro` (all 5 `A.INTRO_IDS` items), ensuring full-curriculum-only learners do not inflate `n_pre` for the intro summary. If a learner completed the **entire 11-item `pre`** at Tier 0 and later completed `post_intro` at the end of a single session, their introductory baseline is computed across the 5 `A.INTRO_IDS` items in `pre`. Learners with an **incomplete full `pre`** (5–10 of 11 responses) are strictly excluded from the introductory baseline and from `n_paired`.

### 4.3 Methodological limitations and formative reporting guidance

- **5-item formative resolution**: Each item on the 5-item `intro` assessment shifts an individual learner's raw percentage score by **20 percentage points** (and each item on the 11-item `full` assessment shifts scores by ~9.1 percentage points). Accordingly, the 5-item `intro` instrument is designed for **exploratory formative classroom observations** rather than high-resolution individual measurement.
- **Recommended primary vs. supplementary pilot outputs**: For classroom pilots and evaluation reports, instructors and researchers should report **raw pre/post score distributions, item-level response frequencies, paired participant counts (`n_paired`), missing and excluded observations (such as incomplete pre- or post-tests), in-world multiplicity prediction accuracy, and qualitative conceptual misconceptions** as primary outputs. Treat Hake class-average normalized gain $\langle g \rangle$ and Marx–Cummings individual normalized change $c$ as **supplementary descriptive metrics**.
- **Psychometric validation status**: Independent subject-matter and psychometric review of item wording, distractors, and empirical item statistics is recommended prior to making formal psychometric claims.
- **`"I don't know yet"` coding**: Selecting `"I don't know yet"` is scored identically to an incorrect distractor (`correct = 0`) in `A.score`, though raw `choice` indices in `crystalminer_tests.csv` allow researchers to distinguish `"I don't know yet"` (`choice == #options - 1`) from misconception distractors during offline analysis.

---

## 5. CSV export schemas and spreadsheet safety (`/exportdata [tag]`)

Running `/exportdata` (or `/exportdata <tag>`, where `<tag>` matches `^[%w_%-]+$`, e.g., `/exportdata chem101_sec2`) writes three UTF-8 LF-delimited RFC 4180 CSV files directly into `core.get_worldpath()`. Every file handle open, write, and close is checked (`write_file_checked`), returning an explicit error message in chat if the filesystem is read-only or a file is locked by another program.

### 5.1 `crystalminer_tests[_<tag>].csv`

One row per recorded pre- or post-test item response, sorted by `participant` ID, then phase (`pre`, `post`, `pre_intro`, `post_intro`), then canonical item order:

| Column | Type | Description |
|---|---|---|
| `participant` | hex string | Random collision-checked participant ID (8 hex digits, e.g. `a1b2c3d4`, with 16-hex-digit fallback) |
| `phase` | enum string | `pre` or `post` (full 11-item test); `pre_intro` or `post_intro` (5-item intro lesson test) |
| `item` | string | Item ID (`order4`, `order6`, `on_element`, `handedness`, `inversion`, `combine_mm`, `rotoinversion`, `restriction`, `screw`, `glide`, `lattice_cscl`) |
| `tag` | string | Concept probed by the item (see Section 2 table) |
| `choice` | integer | `0`-based index of the option chosen (`#options - 1` corresponds to `"I don't know yet"`) |
| `correct` | `0` or `1` | `1` if `choice == item.answer`, else `0` |
| `time` | integer | Unix epoch timestamp (`os.time()`, seconds) when the response was submitted |
| `scope` | enum string | `full` (for `pre`/`post`) or `intro` (for `pre_intro`/`post_intro`). Raw rows faithfully record the test administered (`pre` remains `scope = full`); do **not** filter literally on `scope == "intro"` if any learner paired a completed 11-item `pre` with `post_intro` — use the canonical pairing procedure and reference script in Section 5.5 |

### 5.2 `crystalminer_predictions[_<tag>].csv`

One row per submitted multiplicity prediction in a symmetry world (preserving every submitted attempt in raw form):

| Column | Type | Description |
|---|---|---|
| `participant` | hex string | Random participant ID matching `crystalminer_tests.csv` |
| `region` | string | Symmetry world ID (e.g. `mirror_plaza`, `fourfold_tower`, `kaleidoscope`, `screw_hall`) |
| `guess` | integer | Total block count predicted by the learner |
| `actual` | integer | Exact distinct block count produced by `S.images` at the placed coordinate |
| `operations` | integer | General-position multiplicity (`#group.ops * cells`); `actual < operations` indicates placement on a symmetry element |
| `correct` | `0` or `1` | `1` if `guess == actual`, else `0` |
| `time` | integer | Unix epoch timestamp (`os.time()`, seconds) |

**How dismissed prompts, disconnects, and repeated attempts are handled:**

- **Dismissed prompts (`Esc` / closing the window without choosing an option):** The symmetric block copies are still placed and the region is marked as visited (`p.predicted[region] = true`) so the modal does not reappear on subsequent blocks, and **no row is written** to `crystalminer_predictions.csv`.
- **Disconnects mid-prompt:** `on_leaveplayer` removes the uncopied seed block without marking the region predicted and writes **no row**.
- **Repeated attempts (`/predict`):** A learner can explicitly run `/predict` inside a region to practice predicting again; each subsequent submission appends another raw row to `crystalminer_predictions.csv`. To prevent practice repeats from inflating first-attempt accuracy or over-weighting prolific learners, `tools/analyze_assessments.py` (and `/class` via `A.prediction_stats`) preserves all raw rows while reporting **two separate metrics**:
  1. **First-attempt accuracy (`first_attempt`):** Only the earliest submitted prediction per `(participant, region)` (ordered by timestamp, breaking ties by CSV submission order).
  2. **All-attempt accuracy (`all_attempts`):** Every submitted prediction row, alongside `repeated_attempts` and `participants_with_repeats`. In `/class`, learners with repeats display as `<first_right>/<first_total> (<all_right>/<all_total> all)` (e.g. `0/1 (1/2 all)`).

### 5.3 `crystalminer_discoveries[_<tag>].csv`

One row per solved Gallery 3 clue crystal discovery, sorted by `(participant, discovery)`:

| Column | Type | Description |
|---|---|---|
| `participant` | hex string | Random participant ID matching `crystalminer_tests.csv` |
| `discovery` | string | Solved Gallery 3 exhibit ID (`copper`, `iron`, `rocksalt`, `cscl`, `perovskite`, `diamond`) |

### 5.4 Formula-injection neutralization (`A.csv_field`)

All non-numeric string cells are passed through `A.csv_field`:
1. Any string whose first character is `=`, `+`, `-`, `@`, horizontal tab (`\t`), or carriage return (`\r`) is prefixed with a single quote (`'`) so spreadsheet applications (Excel, LibreOffice Calc, Google Sheets) never execute cell text as a formula, while genuine Lua `number` columns remain unquoted numeric literals.
2. Any field containing `,`, `"`, `\r`, or `\n` is enclosed in double quotes with internal quotes doubled (`""`) per RFC 4180.

### 5.5 Canonical CSV pairing and reproducible offline analysis (`tools/analyze_assessments.py`)

Raw rows in `crystalminer_tests[_<tag>].csv` remain faithful to the assessment phase administered: every response recorded during the 11-item `pre` test stays `phase = pre`, `scope = full`. Filtering a spreadsheet literally on `scope == "intro"` therefore drops any learner who completed the full 11-item `pre` at Tier 0 and later took `post_intro`.

To reproduce `/class` summaries exactly from exported CSVs, follow the canonical pairing procedure:

1. **`full` scope (11 items)**: Pair participants who recorded all 11 canonical items in `phase = pre` and all 11 canonical items in `phase = post`.
2. **`intro` scope (5 items: `order4`, `order6`, `on_element`, `handedness`, `inversion`)**:
   - Mark `post_intro` complete iff all 5 introductory item IDs are present in `phase = post_intro`.
   - Select the introductory baseline as follows:
     1. If all 5 introductory items are present in `phase = pre_intro`, use `pre_intro`.
     2. Otherwise, if `post_intro` is complete **and** all **11** full items are present in `phase = pre`, reconstruct the introductory baseline from those `phase = pre` rows restricted to the 5 introductory item IDs.
     3. Incomplete `pre` records (fewer than 11 items) and incomplete `pre_intro`/`post_intro` records (fewer than 5 items) are excluded from paired scoring and reported explicitly under excluded/incomplete observations.

crystalminer ships a zero-dependency Python 3 reference script, [`../../tools/analyze_assessments.py`](../../tools/analyze_assessments.py), implementing this exact procedure:

```bash
python3 tools/analyze_assessments.py <world>/crystalminer_tests.csv
python3 tools/analyze_assessments.py <world>/crystalminer_tests.csv --json
```

Matching `crystalminer_predictions[_<tag>].csv` and `crystalminer_discoveries[_<tag>].csv` files in the same directory are auto-discovered (or can be passed explicitly via `--predictions` and `--discoveries`). The script reports per-scope paired counts (including reconstructed baselines from completed 11-item `pre` records), raw pre/post score distributions and per-participant deltas, item-level response frequencies and accuracy, missing/excluded observation counts, separate **first-attempt** (earliest submission per participant and region) and **all-attempt** multiplicity prediction summaries, discovery summaries, and supplementary Hake $\langle g \rangle$ and Marx–Cummings $c$ metrics. Automated cross-language regression tests (`tests/test_csv_repro.lua`) verify exact numerical agreement between `tools/analyze_assessments.py` and in-game `/class` summaries (`mods/crystalminer/assess.lua`).

---

## 6. Data governance, privacy, and retention

### 6.1 Pseudonymous records with name-free CSV exports

crystalminer's assessment storage is **pseudonymous, not unconditionally anonymous**:

- **What is stored and where**: Inside the Luanti world directory (`<user-data-folder>/worlds/<world-name>/`, typically in `mod_storage.sqlite`), crystalminer stores:
  - `assess:<player_name>`: serialized Lua table holding the learner's random hexadecimal `id` (generated via `SecureRandom` with `PcgRandom` fallback and uniqueness verification across `all_records()`), `pre`, `post`, `pre_intro`, `post_intro`, and `predictions`.
  - `assess_index`: serialized list of `<player_name>` keys that have persisted assessment records.
  - `progress:<player_name>` and `progress_index`: curriculum tier, answered `/quiz` IDs, visited guides, challenge index, and Gallery 3 discoveries.
- **Why `assess:<player_name>` is keyed by handle**: Keying internal `mod_storage` by Luanti player handle allows a student who disconnects and reconnects (or returns in a second class session) to pair their post-test with their pre-test, and allows the instructor to view per-student progress in `/class`.
- **Who can access the handle-to-ID link**:
  1. Anyone with filesystem read access to the server's Luanti world directory (`mod_storage`).
  2. In-game accounts holding the `teacher` privilege can view player handles alongside scores in `/class` (which does not display the hexadecimal `participant` ID, though timestamp or score matching could correlate a small class).
  3. Within the Lua runtime, `storage` is kept private to `mods/crystalminer/init.lua` and injected via `loadfile` closures rather than exposed on `_G.crystalminer`, preventing unprivileged third-party mods from reading assessment records.
  4. **Exported CSV files (`crystalminer_*.csv`) never contain player handles.**
- **Recommended classroom practice**: Instruct students to connect using assigned pseudonymous handles (e.g. `seat01`, `crystal07`) rather than real names or student ID numbers.

### 6.2 Record erasure (`/cleardata`)

Instructors holding the `teacher` privilege can erase stored assessment records directly in-game:

- **Erase a single learner's assessment record**:
  ```text
  /cleardata <player_name> confirm
  ```
  Clears `mod_storage["assess:<player_name>"]`, removes `<player_name>` from `assess_index`, and clears in-memory session state for that learner.
- **Erase all stored assessment records in the world**:
  ```text
  /cleardata confirm
  ```
  Clears every `assess:<player_name>` entry, resets `assess_index`, and clears in-memory assessment caches. (Exported CSV files previously written to the world folder on disk must be deleted separately from the host filesystem when no longer needed.)

### 6.3 External network transmission disclosure

- **Default offline configuration** (`crystalminer.tutor_enabled = false`, `crystalminer.live_exhibits = false`): crystalminer performs **zero outbound network requests**. No telemetry, analytics, crash reports, assessment responses, or player identifiers ever leave the local machine or LAN server.
- **When optional live exhibits are enabled** (`crystalminer.live_exhibits = true`): The server sends HTTPS `GET` requests to `https://contribs-api.materialsproject.org/structures/` containing only chemical element symbols (e.g. `Ti`) and 24-character MPContribs structure IDs, authenticated with the instructor's Materials Project API key. Zero player names, actions, or assessment data are transmitted.
- **When the optional AI tutor / persona chat is enabled** (`crystalminer.tutor_enabled = true`): When a learner submits `/ask <question>`, a free-text `/symmetry <description>` that is not a known Hermann–Mauguin symbol, or a live question to `Concierge Aura` (`/support` Tab 4) or the three AI persona NPCs (`Archivist Clara`, `Barista Matteo`, `Scout Nova`), the server sends an HTTP(S) `POST` request to the instructor-configured endpoint (`crystalminer.tutor_base_url` / `crystalminer.tutor_model`). The payload contains the static curriculum or persona reference text, the learner's numeric tier (`0`–`4`), the display name of the world they are standing in, recent turns of their active chat session, and up to 300 characters of their typed question. **Player usernames and assessment records are never included in tutor or persona API requests.** If an instructor configures a hosted commercial LLM provider rather than a local model (such as Ollama or `tools/ai_bridge.py` on localhost), students should be informed and instructed never to type personal information into AI chat.

---

## 7. References

- Hake, R. R. (1998). Interactive-engagement versus traditional methods: A six-thousand-student survey of mechanics test data for introductory physics courses. *American Journal of Physics*, 66(1), 64–74. https://doi.org/10.1119/1.18809
- Marx, J. D., & Cummings, K. (2007). Normalized change. *American Journal of Physics*, 75(1), 87–91. https://doi.org/10.1119/1.2372468
