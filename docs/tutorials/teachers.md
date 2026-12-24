# crystalminer: A Guide for Teachers

crystalminer is a free, offline-first Luanti game for teaching crystallographic symmetry—from reflection, rotation, and inversion to point-group combinations, 3D cubic groups, screw axes, glide planes, and 2D plane groups. Learners build inside 3D voxel worlds that apply a mathematical symmetry group to every block they place or remove, predicting outcomes before copies appear.

The curriculum is written in plain language suitable for secondary-school learners (ages ~12+), introductory undergraduate chemistry, mineralogy, and materials science courses, and museum outreach. No prior crystallography or gaming background is required.

> **Current classroom evaluation status:** crystalminer has been verified through automated mathematical and headless server tests, **but a classroom pilot with students has not yet been conducted**. No empirical claims about student learning gains are made at this stage. Section 7 provides a ready-to-run classroom pilot protocol aligned with the introductory lesson and assessment.

## 1. Curriculum overview (Tiers 0–4)

Learners progress across five tiers. Answering every `/quiz` question in a tier unlocks building in the next tier's worlds. Worlds above a learner's tier can be visited and observed, but block placement and removal are locked until unlocked (or visited via `/tour`).

| Tier | Curriculum theme | Locations and Hermann–Mauguin symbols | Quiz items | Core concepts |
|---|---|---|---:|---|
| **0** | Symmetry Gate | Gallery 1 (Displays A–D), Workshop Try-it Pad | 5 | Translation, rotation, reflection, inversion; handedness (chirality) and improper symmetry operations |
| **1** | Single operations | Mirror Plaza (`m`), Twofold Yard (`2`), Fourfold Tower (`4`), Inversion Core (`-1`), Translation Hall (`P1`) | 8 | Individual symmetry elements, general vs. special site multiplicity, 3D unit-cell lattice repetition |
| **2** | Combining operations | Twin Mirrors (`mm2`), Monoclinic Cube (`2/m`), Square Court (`4mm`), Orthorhombic Cube (`mmm`) | 7 | Group closure: how combining two generators produces emergent rotations or an inversion centre |
| **3** | Three dimensions | Diagonal Cube (`3`), Rotoinversion Room (`-4`), Bar-Three Room (`-3`), Kaleidoscope (`m-3m`), Impossible Room | 7 | Body-diagonal `[111]` 3-fold axes, `-4` vs. `-3` rotoinversions, order-48 octahedral group, crystallographic restriction |
| **4** | Lattices and space groups | Screw Hall (`P2_1`), Glide Hall (`Pa`), Spiral Tower (`P4_1`), Mystery Lab (hidden `4/m`), Free Lab, Pattern Garden (`pmm`, `pgg`, `p4`, `p4g`) | 13 | Translational symmetry operations ($2_1$, $4_1$, glides), 2D wallpaper/plane groups, deducing and constructing point groups |

For mathematical details, crystallographic conventions, and intentional voxel-grid simplifications, see [docs/reference/science.md](../reference/science.md).

## 2. A 45-minute introductory lesson (Tier 0–1)

This single-session lesson introduces **reflection, rotation, and inversion** through construction and prediction, paired with the **5-item `intro` assessment** (`order4`, `order6`, `on_element`, `handedness`, `inversion`) so baseline and post-lesson checks match what students actually experience in 45 minutes.

### Preparation before class (5–10 minutes ahead)

1. Install Luanti and crystalminer on the instructor host and student workstations (see [docs/how-to/installation.md](../how-to/installation.md)). No internet access or API keys are needed.
2. In Luanti's main menu, open **Settings → Content: Games → crystalminer** and set **Assessment scope** (`crystalminer.assessment_scope`) to **`intro`** (keep **Offer the pre- and post-test** `crystalminer.pretest = true`).
3. Create and launch the world once before class (~30 seconds to build the museum and all 23 worlds), then restart it with **Host Server** ticked (default UDP port `30000`).
4. Assign each student a pseudonymous login handle (for example `seat01`–`seat25`) rather than their real name.

### Lesson schedule

| Time | Activity | Instructor notes and key prompts |
|---|---|---|
| **0–5 min** | **Foyer arrival & 5-item `intro` pre-test** | Students join and land in the Museum Foyer (`/spawn` returns anyone who wanders). The 5-item `"Before you start (intro)"` window opens automatically (or students type `/pretest intro`). Emphasize that `"I don't know yet"` is encouraged over guessing. |
| **5–13 min** | **Gallery 1 (Symmetry Gate) & `/quiz`** | Walk north into Gallery 1. Compare Displays **A** (reflection), **B** (rotation), **C** (translation), and **D** (inversion). Students type `/quiz` and answer all 5 questions (each display question orients the student toward that display with a slight offset so avatars do not overlap). Reaching `5/5` unlocks **Tier 1**. |
| **13–19 min** | **Workshop Try-it Pad (chirality prediction)** | Walk west from the foyer into the Workshop. Students build a small asymmetric 3D shape in `YOUR SHAPE`, punch levers **T**, **R**, **M**, and **I**, and predict whether the result can be rotated in 3D to match their original shape. *(Each lever click snapshots the student's shape before opening the prompt, though having pairs take turns keeps the shared `COPY` display clear.)* Discuss: why do **M** and **I** reverse handedness unless the shape has an improper symmetry operation of its own? |
| **19–34 min** | **Three Tier-1 worlds: reflection (`m`), rotation (`4`), inversion (`-1`)** | Walk north to the **Portal Hall** and visit three Tier-1 worlds:<br>1. **Mirror Plaza (`m`)**: Predict how many blocks 1 block makes away from vs. *inside* the light-blue mirror sheet; build half a shape.<br>2. **Fourfold Tower (`4`)**: Predict multiplicity (`4` off-pole vs. `1` on the red square pole); run `/step on` to see `90°`, `180°`, and `270°` turns named one by one.<br>3. **Inversion Core (`-1`)**: Press **K** to fly into the floating cube and right-click empty air to place a block 3 nodes ahead; try `/byhand` to place the inverted copy through the white centre disc manually.<br>Run `/quiz` in each visited world. |
| **34–39 min** | **Gallery 3 atomic crystals (or Portal Hall Exhibit 1)** | Fly around **Copper**, **Iron**, **Rock salt**, **Caesium chloride**, **Perovskite**, and **Diamond** in Gallery 3 and punch 1–2 gold clue crystals (`/hunt`), or step into **Crystal Exhibit 1** off the Portal Hall to see an offline MPContribs unit cell. |
| **39–45 min** | **Paired 5-item `intro` post-test & wrap-up** | Ask all Tier-1 students to type **`/posttest intro`** (students who answered all 8 Tier-1 questions and reached Tier 2 are offered it automatically once any open window closes). Open `/class intro` (or `/class`) to check completion, review raw score shifts and prediction accuracy, and run `/exportdata lesson1` to save name-free CSVs in the world folder for offline analysis with `tools/analyze_assessments.py`. |

### Alternative formats

- **10-minute open-day or lecture demonstration**: Run `/showcase` to populate 20 worlds with symmetric builds generated from single asymmetric seeds (warning: this empties those 20 regions first, removing any existing student builds inside them), or have visitors type `/tour` (`/tour next`, `/tour back`, `/tour end`) for a 6-stop self-guided route.
- **Multi-session course sequence (3–4 sessions)**: Set `crystalminer.assessment_scope = full` (11 items). Cover Tiers 0–1 in Session 1, Tiers 2–3 (combining operations, 3D cubic groups, `-4` vs. `-3`, crystallographic restriction) in Session 2, and Tier 4 (screw axes, glide planes, 2D plane groups, Mystery Lab, Free Lab challenges, and `/posttest full`) in Sessions 3–4.

## 3. Verified command reference

Teacher commands require the `teacher` privilege. Singleplayer grants `teacher` automatically; on a hosted server, the host account holds all privileges and can grant teacher access to colleagues or TAs with `/grant <name> teacher`.

### Teacher commands

| Command | Privilege | What it does |
|---|---|---|
| `/class [all\|intro\|full]` | `teacher` | Opens the live class progress dashboard with interactive scope buttons (`All`, `Full (11)`, `Intro (5)`): player handle, tier, quiz answers, pre- and post-test scores (`All` displays simultaneous full and intro scores side-by-side, e.g. `8/11 \| 4/5i`), raw paired means alongside supplementary Hake `<g>` and Marx–Cummings `c`, right/total multiplicity predictions, Gallery 3 discoveries, and online status |
| `/settier <0-4> [player]` | `teacher` | Sets an existing player's tier (defaults to yourself if `[player]` is omitted). Lowering a tier clears answered quiz IDs at tiers `>= <tier>` so the learner can re-progress cleanly without soft-locking; raising a tier fires level-up hooks and refreshes markers/stereograms |
| `/showcase [region \| clear]` | `teacher` | Clears 20 symmetry worlds (or one `<region>`) first—removing any existing student blocks inside them—then places example asymmetric seeds and lets the symmetry engine build every copy; `/showcase clear` empties all 20 showcase regions (also removing any student blocks inside them) without placing examples |
| `/exportdata [tag]` | `teacher` | Writes three name-free, formula-injection-safe CSV files (`crystalminer_tests[_<tag>].csv`, `crystalminer_predictions[_<tag>].csv`, `crystalminer_discoveries[_<tag>].csv`) into the Luanti world directory (`<tag>` accepts letters, digits, `_`, `-`) |
| `/cleardata [player] confirm` | `teacher` | Permanently deletes stored pseudonymous assessment records (`assess:<player>`) from `mod_storage` for one learner (`/cleardata seat01 confirm`) or all learners (`/cleardata confirm`) |
| `/exhibit list` | `teacher` | Lists the crystal structure and reduced chemical formula currently displayed in each of the 6 Portal Hall crystal exhibit rooms (previewed by the Gallery 2 holograms) |
| `/exhibit next [1-6]` | `teacher` | Advances exhibit room `1`–`6` (or the room you are standing in) to the next offline sample (or live MPContribs structure when `crystalminer.live_exhibits = true`) |
| `/clearbillboard` | `teacher` | Resets Prism's south-wall billboard in Visitor Information to the default welcome and glossary display and clears any persisted Q&A |

### Key learner commands to highlight in class

| Command | Purpose |
|---|---|
| `/pretest [intro\|full]`, `/posttest [intro\|full]` | Launch the 5-item introductory assessment or 11-item full assessment |
| `/quiz` | Open tier questions for the current location (or review questions once completed) |
| `/explain` | Re-open the illustrated step-by-step guide window for the current location |
| `/step [on\|off]` | Reveal symmetry copies one operation at a time with plain-language operation names |
| `/byhand [hint\|off]` | Turn off automatic copying so learners place each symmetric copy manually |
| `/predict [on\|off]` | Re-trigger the multiplicity prediction prompt on the next placed block, or toggle predictions |
| `/whatsymmetry` | Compute the exact 3D point group of the finite block build in the current region |
| `/symmetry <symbol>` | Set the Tier-4 Free Lab to any of the 25 cubic-grid point groups offline (e.g. `/symmetry 4mm`, `/symmetry -2`) |
| `/challenge`, `/clearlab` | Start a Free Lab point-group build challenge, or clear the Free Lab |
| `/elements <all\|axes\|mirrors\|centres\|cells\|none>` | Filter 3D *International Tables* symmetry-element markers |
| `/stereogram <on\|off>` | Show or hide the corner stereographic projection |
| `/tour [next\|back\|end]` | Run the 10-minute, 6-stop guided visitor tour |
| `/books [book_id]` | Browse or read the 14 crystallography volumes offline (also on 26 museum, campus, town, and mine lecterns; blocked while quizzes, tests, clues, or predictions are active so reading never interrupts assessments) |
| `/support [controls\|faq\|ai\|ask]` | Open Concierge Aura's 4-tab Help Desk (controls, clickable campus `/goto` warps, offline FAQ, AI setup guide, and offline/online help chat) |
| `/spawn`, `/home`, `/goto <place>`, `/regions` | Return to the museum foyer (`/home` is an alias for `/spawn`), teleport to a region, campus landmark (`park`, `cafe`, `library`, `observatory`, `amphitheatre`, `promenade`, `help_desk`), or Symmetry Town & Mine landmark (`market`, `clocktower`, `synchrotron`, `glasshouse`, `mine`, `geodes`, `belltower`, `artisans`), or list all region IDs |

## 4. Classroom multiplayer, security, and offline defaults

crystalminer is hardened for shared local-network classrooms:

- **Strict allowlist block protection (`core.is_protected`)**: Although every student receives `interact`, `fly`, `fast`, and infinite 99-block stacks, non-teachers can place or dig blocks **only** inside unlocked symmetry build regions (`tier >= region.tier`, or the active stop of `/tour`) and inside the Try-it Pad's `YOUR SHAPE` (`PAD_BUILD`) box. Museum walls and roofs, all four outdoor campus wings (South Park, West Bravais Park, Royal Library, X-Ray Observatory, North Promenade), signs, lecterns, portals, arrival plazas, themed world builds, exhibit rooms, and the Try-it Pad's `COPY` (`PAD_RESULT`) box cannot be altered by students. All 37 NPCs carry `immortal = 1` armor and cannot be damaged or removed.
- **Multiplayer isolation in shared spaces**:
  - Clicking a Try-it Pad lever snapshots `YOUR SHAPE` immediately for that student, so another student editing the box while the prediction prompt is open does not corrupt grading.
  - Non-teacher `/clearlab` and `/symmetry` commands require standing in or immediately beside the Free Lab, preventing a student elsewhere on the server from wiping classmates' Free Lab builds.
  - Free Lab `/challenge` verification tracks recent block ownership so a student cannot claim challenge credit by running `/whatsymmetry` on a classmate's build.
  - `/byhand` isolates manual digging to the region where the student's seed block lives, and `/tour` unlocks building only at the learner's current active tour stop.
  - Item dropping (**Q**) is disabled so floors remain clean, and symmetry copies or `/showcase` builds automatically lift any overlapping player upward (`free_trapped_players`).
- **Offline and privacy-preserving defaults (`settingtypes.txt`)**:
  - `crystalminer.tutor_enabled = false`: No outbound LLM calls are made unless an instructor explicitly enables AI chat and configures a local server (Ollama, LM Studio, `llama.cpp`), a hosted API provider, or the hardened loopback-only non-API subscription bridge (`tools/ai_bridge.py`, Python 3 stdlib only, tool-disabled `shell=False` subprocesses in an isolated empty temp directory). Offline, Prism shows an offline notice while `/support` and the persona NPCs (Concierge Aura, Archivist Clara, Barista Matteo, Scout Nova) serve deterministic offline guidance with strict Mystery Lab anti-leak guards.
  - `crystalminer.billboard_broadcast = false`: Even when Prism is enabled, student `/ask` conversations stay private inside the student's own window. Unmoderated free-text prompts while thinking and off-topic refusals are never shown on the public wall; if an instructor explicitly opts into `crystalminer.billboard_broadcast = true`, `/clearbillboard` resets the wall immediately.
  - `crystalminer.live_exhibits = false`: Exhibit rooms serve the three bundled offline MPContribs crystal structures (`CaTiO3`, `SrTiO3`, `MgMn4O8`) with zero internet requests.

## 5. Assessment and student data privacy

See [docs/reference/assessment.md](../reference/assessment.md) for the complete item bank, Hake (1998) normalized gain `<g>` and Marx & Cummings (2007) normalized change `c` formulas, CSV schemas, and privacy documentation. In summary:

- **Pseudonymous storage, name-free CSV exports**: Inside the world folder's `mod_storage`, records are keyed under `assess:<player_name>` so returning students resume their own pre/post record and instructors can monitor `/class`. Each record carries a random collision-checked hexadecimal participant ID, and `/exportdata [tag]` writes **only** that random ID—never player handles—into the three CSV files. Run `python3 tools/analyze_assessments.py <world>/crystalminer_tests_<tag>.csv [--json]` offline to reproduce `/class` summaries, item-level response frequencies, excluded/incomplete counts, and prediction accuracy cleanly.
- **Retention control**: Instructors can erase one learner's stored assessment record (`/cleardata <player> confirm`) or all stored assessment records (`/cleardata confirm`) at the end of a session.
- **Research ethics**: If you intend to publish or present student assessment, prediction, or observation data as human-subjects research, obtain institutional ethics / IRB approval and informed consent beforehand. The in-game notice is not a substitute for informed consent.

## 6. Known classroom limitations

- **No empirical student pilot data yet**: Timing estimates in the 45-minute lesson plan are developer estimates pending classroom piloting (Section 7).
- **Initial world build (~30 s)**: A brand-new world takes roughly half a minute to emerge and build all 23 islands and the museum; pre-building the world before students connect avoids any wait at the start of class.
- **Shared Try-it Pad and Free Lab**: The Try-it Pad (`5 x 5 x 5`) and Free Lab (`21 x 21 x 21`) are shared physical spaces in multiplayer. Have students work in pairs or take turns at the Try-it Pad, or host smaller group worlds when running Free Lab `/challenge` activities with large cohorts.
- **Cubic voxel grid constraint**: As taught in the **Impossible Room** and **Free Lab**, 7 hexagonal crystallographic point groups (`6`, `-6`, `6/m`, `622`, `6mm`, `-62m`, `6/mmm`) and 5 hexagonal/trigonal plane groups (`p3`, `p3m1`, `p31m`, `p6`, `p6m`) cannot map $\mathbb{Z}^3$ onto itself and are taught conceptually and via stereograms rather than live voxel copying (see [docs/reference/science.md](../reference/science.md)).

## 7. Ready-to-run classroom pilot protocol

Because JOSE requires educational software submissions to report authentic teaching experience, this protocol provides a structured, low-burden design for piloting crystalminer in a single 45–60 minute class or laboratory session.

### 7.1 Pilot research question and scope

> *How do learners use interactive 3D construction and prediction in crystalminer to distinguish basic crystallographic symmetry operations (reflection, proper rotation, and inversion) and site multiplicity, and where do interface or spatial-navigation barriers arise during classroom adoption?*

- **Recommended setting**: An introductory chemistry, mineralogy, materials science, or secondary-school science class (10–30 learners), ideally co-observed or taught by **an instructor who did not author the crystalminer codebase** to test independent adoptability of [docs/how-to/installation.md](../how-to/installation.md) and Section 2 above.
- **Scope**: The 45-minute Tier 0–1 lesson paired with `crystalminer.assessment_scope = intro` (`/pretest intro` and `/posttest intro`), executed completely offline.

### 7.2 Evidence and observations to collect

1. **Independent instructor setup log (before class)**:
   - Time required for the instructor to install Luanti + crystalminer offline, pre-build the world, configure `assessment_scope = intro`, and verify LAN client connection.
   - Any ambiguity encountered in `docs/how-to/installation.md` or `docs/tutorials/teachers.md`.
2. **In-session structured classroom observations**:
   - **Completion milestones**: Proportion of learners completing the 5-item `pre_intro`, unlocking Tier 1 (Gallery 1 `/quiz`), testing the Try-it Pad, visiting at least two Tier-1 worlds, and completing `/posttest intro` within 45 minutes.
   - **Conceptual confusions**: Which operations learners confuse on Gallery 1 Displays A–D, the Try-it Pad, or Tier-1 worlds (e.g., 2-fold rotation `2` vs. mirror reflection `m`, or reflection `m` vs. 3D inversion `-1`).
   - **Prediction behavior**: How learners reason when placing a block on a symmetry element (`on_element`, e.g., directly in Mirror Plaza's blue dot sheet or Fourfold Tower's red square axis) versus a general position, and whether `/step` or `/byhand` helps resolve discrepant predictions.
   - **3D navigation and UX friction**: Any difficulty toggling fly mode (**K**), placing mid-air blocks in floating cubes (`Inversion Core`), reading 3D markers/stereograms, or sharing the Try-it Pad.
3. **Exported game artefacts (`/exportdata pilot_YYYYMMDD`)**:
   - `crystalminer_tests_pilot_YYYYMMDD.csv` (`pre_intro` and `post_intro` responses across the 5 aligned items).
   - `crystalminer_predictions_pilot_YYYYMMDD.csv` (first-block multiplicity guesses vs. actual orbit counts per region).
   - Analyze offline with `python3 tools/analyze_assessments.py <world>/crystalminer_tests_pilot_YYYYMMDD.csv [--json]` (exact agreement with `/class` summaries; see [docs/reference/assessment.md §5.5](../reference/assessment.md#55-canonical-csv-pairing-and-reproducible-offline-analysis-toolsanalyze_assessmentspy)).
   - Keep claims strictly proportional to a single-group formative pilot: report raw pre/post score distributions, item-level response frequencies, paired participant counts, excluded/incomplete observations, prediction accuracy, qualitative misconceptions, and usability fixes as primary outputs, with Hake `<g>` and Marx–Cummings `c` as supplementary descriptive metrics.

### 7.3 Post-pilot reporting template (`TODO` after conducting pilot)

> **TODO (post-pilot):** After conducting the classroom pilot under appropriate institutional ethics review, replace this placeholder with verified pilot findings (and summarize them in `paper/paper.md` under *Experience of use*):
> - `TODO: Cohort & course context` (institution type, course level, number of participating students, session duration, offline LAN vs. singleplayer).
> - `TODO: Instructor adoption experience` (setup time, hardware/OS used, any friction encountered by an independent instructor).
> - `TODO: Activity completion & timing` (how far students progressed across Gallery 1, Try-it Pad, and Tier-1 worlds within the allotted time).
> - `TODO: Observed learner reasoning & usability friction` (specific symmetry misconceptions surfaced by predictions, `/step`, or `/byhand`, and any control/UI adjustments identified).
> - `TODO: Descriptive assessment & prediction summary` (paired `n`, `pre_intro` and `post_intro` score distributions, Hake `<g>`, Marx & Cummings `c`, and first-block prediction accuracy).

## 8. Scientific sources for real-world examples

Every symmetry world's arrival board and guide window connects its group to a real molecule, mineral, crystal, or architectural tiling. Authoritative primary crystallographic and chemical references for all 21 real-world examples—along with unit-cell provenance and pedagogical simplifications—are compiled in **[docs/reference/science.md §8](../reference/science.md#8-real-world-curriculum-examples-and-primary-sources)**.
