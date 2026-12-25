-- Measuring and supporting learning at run time: the pre- and post-test, predictions before the
-- copies appear, the teacher's class view and data export. The scoring and CSV logic is in
-- assess.lua; pure assessment state transitions live at the top of this module so unit tests can
-- exercise them without Luanti, separated from formspec presentation and engine callbacks below.
--
-- Privacy model: assessment records are pseudonymous. In mod_storage, each record is keyed by
-- player name ("assess:<name>") so returning learners resume their own record, while exported CSV
-- files contain only random participant ids and never player names. Teachers can remove stored
-- records with /cleardata.

local deps = ...
local in_game = rawget(_G, "core") ~= nil and rawget(_G, "crystalminer") ~= nil
local A = in_game and dofile(core.get_modpath("crystalminer") .. "/assess.lua") or require("assess")

---------------------------------------------------------------------------- pure state & policy

local M = { A = A }

local function trim(s)
	return tostring(s or ""):match("^%s*(.-)%s*$")
end

local function plural(n, one, many)
	return n .. " " .. (n == 1 and one or (many or (one .. "s")))
end

--- Normalizes a scope string ("full" or "intro"). Empty input returns `fallback` ("full" default).
--- Unknown values return nil.
function M.normalize_scope(raw, fallback)
	local def = (fallback == "intro") and "intro" or "full"
	local s = trim(raw):lower()
	if s == "" then return def end
	if s == "full" or s == "intro" then return s end
	return nil
end

--- Normalizes a /class view scope ("all", "full", or "intro"). Empty input returns `fallback` ("all").
--- Unknown values return nil.
function M.normalize_class_scope(raw, fallback)
	local def = (fallback == "full" or fallback == "intro") and fallback or "all"
	local s = trim(raw):lower()
	if s == "" then return def end
	if s == "all" or s == "full" or s == "intro" then return s end
	return nil
end

--- Maps a scope button click in crystalminer:class to a view scope, or nil.
function M.class_scope_from_fields(fields)
	if type(fields) ~= "table" then return nil end
	if fields.scope_all then return "all" end
	if fields.scope_full then return "full" end
	if fields.scope_intro then return "intro" end
	return nil
end

--- Formats the Pre-test and Post-test dashboard cells for one learner record under `view_scope`:
---   "all"   — displays both full and intro scores when both are completed (e.g. "8/11 | 4/5i"),
---             never concealing introductory results behind full results.
---   "intro" — displays 5-item intro scores, including an eligible completed full pre-test
---             scored on the 5 intro items when paired with post_intro ("3/5 (from full)").
---   "full"  — displays full 11-item scores only.
function M.format_dashboard_cells(rec, items, view_scope)
	view_scope = M.normalize_class_scope(view_scope, "all") or "all"
	if type(rec) ~= "table" then return "", "" end
	local intro_items = A.items_for(items, "intro") or {}
	local has_full_pre = A.complete(rec, "pre", items)
	local has_full_post = A.complete(rec, "post", items)
	local has_intro_pre = A.complete(rec, "pre_intro", intro_items)
	local has_intro_post = A.complete(rec, "post_intro", intro_items)

	if view_scope == "full" then
		local pre = has_full_pre and (A.score(rec, "pre", items) .. "/" .. #items) or ""
		local post = has_full_post and (A.score(rec, "post", items) .. "/" .. #items) or ""
		return pre, post
	end

	if view_scope == "intro" then
		local post = has_intro_post and (A.score(rec, "post_intro", intro_items) .. "/" .. #intro_items) or ""
		local pre = ""
		if has_intro_pre then
			pre = A.score(rec, "pre_intro", intro_items) .. "/" .. #intro_items
		elseif has_intro_post and A.intro_baseline_phase(rec, items) == "pre" then
			pre = A.score(rec, "pre", intro_items) .. "/" .. #intro_items .. " (from full)"
		end
		return pre, post
	end

	local pre_parts, post_parts = {}, {}
	if has_full_pre then pre_parts[#pre_parts + 1] = A.score(rec, "pre", items) .. "/" .. #items end
	if has_intro_pre then pre_parts[#pre_parts + 1] = A.score(rec, "pre_intro", intro_items) .. "/" .. #intro_items .. "i" end
	if has_full_post then post_parts[#post_parts + 1] = A.score(rec, "post", items) .. "/" .. #items end
	if has_intro_post then post_parts[#post_parts + 1] = A.score(rec, "post_intro", intro_items) .. "/" .. #intro_items .. "i" end
	return table.concat(pre_parts, " | "), table.concat(post_parts, " | ")
end

--- Validates an optional /exportdata tag suffix. Empty/nil returns "".
function M.validate_export_tag(tag)
	local s = trim(tag)
	if s == "" then return "" end
	if not s:match("^[%w_%-]+$") then
		return nil, "Invalid export tag: use only letters, digits, _ and -."
	end
	return s
end

function M.export_filenames(tag)
	local suffix = (tag and tag ~= "") and ("_" .. tag) or ""
	return {
		tests = "crystalminer_tests" .. suffix .. ".csv",
		predictions = "crystalminer_predictions" .. suffix .. ".csv",
		discoveries = "crystalminer_discoveries" .. suffix .. ".csv",
	}
end

function M.command_label(kind, scope)
	local base = kind == "pre" and "/pretest" or "/posttest"
	return scope == "intro" and (base .. " intro") or base
end

--- Tier at which the automatic post-test is offered for a scope:
---   "full"  -> max_tier (top of the full curriculum)
---   "intro" -> min(2, max_tier) (completion of Tier-1 single-operation worlds; teachers running
---              a 45-minute single-session lesson at Tier 1 can run /posttest intro manually).
function M.posttest_trigger_tier(max_tier, scope)
	if scope == "intro" then return math.min(2, max_tier) end
	return max_tier
end

--- Checks whether a learner may run /pretest [intro|full].
function M.can_pretest(rec, items, tier, scope, default_scope)
	scope = M.normalize_scope(scope, default_scope or "full")
	if not scope then return { ok = false, message = "Usage: /pretest [intro|full]" } end
	local phase = A.phase_name("pre", scope)
	local sub = A.items_for(items, scope)
	if A.complete(rec, phase, sub) then
		return {
			ok = true, already_done = true, phase = phase, scope = scope, items = sub,
			message = "You have already answered these. " .. M.command_label("post", scope) .. " asks them again at the end.",
		}
	end
	if (tier or 0) > 0 then
		return {
			ok = false,
			message = "The pre-test is only for before you start (tier 0). You are already at tier " .. tostring(tier) .. ".",
		}
	end
	return { ok = true, already_done = false, phase = phase, scope = scope, items = sub }
end

--- Checks whether a learner may run /posttest [intro|full].
function M.can_posttest(rec, items, tier, max_tier, scope, default_scope)
	scope = M.normalize_scope(scope, default_scope or "full")
	if not scope then return { ok = false, message = "Usage: /posttest [intro|full]" } end
	local phase = A.phase_name("post", scope)
	local sub = A.items_for(items, scope)
	local has_pre, pre_phase = A.has_pre(rec, items, scope)
	if not has_pre then
		local pre_cmd = scope == "intro" and "/pretest intro (or /pretest)" or "/pretest"
		return { ok = false, message = "Take " .. pre_cmd .. " first, so there is something to compare with." }
	end
	if A.complete(rec, phase, sub) then
		return {
			ok = true, already_done = true, phase = phase, scope = scope, items = sub, pre_phase = pre_phase,
			message = scope == "intro"
				and "You have already answered the introductory post-test. Thank you!"
				or "You have already answered the questions at the end. Thank you!",
		}
	end
	local t = tier or 0
	if scope == "full" and t < max_tier then
		return {
			ok = false,
			message = "Reach tier " .. tostring(max_tier) .. " first to take the full post-test (you are at tier "
				.. tostring(t) .. "). For the introductory lesson post-test, use /posttest intro.",
		}
	end
	if scope == "intro" and t < 1 then
		return {
			ok = false,
			message = "Complete the Symmetry Gate quiz (reach tier 1) before taking the introductory post-test.",
		}
	end
	return { ok = true, already_done = false, phase = phase, scope = scope, items = sub, pre_phase = pre_phase }
end

--- Whether the automatic pre-test should be offered on join.
function M.should_offer_pretest(rec, items, tier, already_offered, enabled, scope)
	if not enabled or already_offered or (tier or 0) ~= 0 then return false end
	scope = M.normalize_scope(scope, "full")
	local phase = A.phase_name("pre", scope)
	local sub = A.items_for(items, scope)
	return not A.complete(rec, phase, sub)
end

--- Whether the automatic post-test should be offered on levelling up.
--- Requires crystalminer.pretest enabled AND a completed baseline pre-test for paired measurement.
function M.should_offer_posttest(rec, items, tier, max_tier, already_offered, enabled, scope)
	if not enabled or already_offered then return false end
	scope = M.normalize_scope(scope, "full")
	if (tier or 0) < M.posttest_trigger_tier(max_tier, scope) then return false end
	local phase = A.phase_name("post", scope)
	local sub = A.items_for(items, scope)
	if A.complete(rec, phase, sub) then return false end
	if not A.has_pre(rec, items, scope) then return false end
	return true, phase, scope
end

--- Creates mutable per-player tracking state for automatic post-test scheduling.
function M.new_posttest_state()
	return { offered = {}, scheduled = {} }
end

--- Schedules an automatic post-test for `name` if eligible and neither already offered nor
--- already scheduled for the target phase. Does NOT mark `state.offered[name]` until
--- presentation occurs in `M.step_posttest_offer`.
function M.schedule_posttest(state, name, rec, items, tier, max_tier, enabled, scope)
	scope = M.normalize_scope(scope, "full")
	local target_phase = A.phase_name("post", scope)
	local already = (state.offered[name] == target_phase) or (state.scheduled[name] == target_phase)
	local due, phase, eff_scope = M.should_offer_posttest(
		rec, items, tier, max_tier, already, enabled, scope)
	if not due then return false, nil, nil end
	state.scheduled[name] = phase
	return true, phase, eff_scope
end

--- Evaluates a delayed automatic post-test callback.
--- Returns:
---   "present" — clear pending schedule, mark offered, and present the post-test now.
---   "retry"   — another assessment or window is open; keep scheduled and retry shortly.
---   "cancel"  — offline, disabled, completed, missing baseline, already offered, or stale;
---               clear pending schedule and stop retrying.
function M.step_posttest_offer(state, name, phase, scope, rec, items, env)
	if state.offered[name] == phase then
		if state.scheduled[name] == phase then state.scheduled[name] = nil end
		return "cancel"
	end
	if state.scheduled[name] ~= phase then
		return "cancel"
	end
	if not env or not env.online or not env.enabled then
		state.scheduled[name] = nil
		return "cancel"
	end
	local sub = A.items_for(items, scope) or items
	if env.tier ~= nil and env.max_tier ~= nil and env.tier < M.posttest_trigger_tier(env.max_tier, scope) then
		state.scheduled[name] = nil
		return "cancel"
	end
	if A.complete(rec, phase, sub) or not A.has_pre(rec, items, scope) then
		state.scheduled[name] = nil
		return "cancel"
	end
	if env.testing or env.window_open then
		state.scheduled[name] = phase
		return "retry"
	end
	state.scheduled[name] = nil
	state.offered[name] = phase
	return "present"
end

local function item_index(sub, item_id)
	for i, x in ipairs(sub) do
		if x.id == item_id then return i end
	end
	return 1
end

local function resolve_test_scope(st)
	if st.scope then return st.scope end
	return (st.phase == "pre_intro" or st.phase == "post_intro") and "intro" or "full"
end

local function next_test_step(st, rec, items, saved)
	local scope = resolve_test_scope(st)
	local sub = A.items_for(items, scope) or items
	local kind = (st.phase == "pre" or st.phase == "pre_intro") and "pre" or "post"
	local it = A.next_item(rec, st.phase, sub)
	if not it then
		local score = A.score(rec, st.phase, sub)
		local pre_score, has_pre, pre_phase = 0, false, nil
		if kind == "post" then
			has_pre, pre_phase = A.has_pre(rec, items, scope)
			if has_pre and pre_phase then pre_score = A.score(rec, pre_phase, sub) end
		end
		return {
			action = "complete", kind = kind, scope = scope, phase = st.phase,
			score = score, pre_score = pre_score, has_pre = has_pre, pre_phase = pre_phase,
			total = #sub, saved = saved,
		}
	end
	st.item = it.id
	return {
		action = "show_item", kind = kind, scope = scope, phase = st.phase,
		item = it, index = item_index(sub, it.id), total = #sub, saved = saved,
	}
end

--- Pure state transition for the crystalminer:test formspec.
--- Mutates `st` and `rec` only on valid input; returns an action descriptor for the UI layer.
function M.step_test_fields(st, rec, items, fields, now)
	if not st or type(fields) ~= "table" then return { action = "ignore" } end
	local scope = resolve_test_scope(st)
	local sub = A.items_for(items, scope) or items
	local kind = (st.phase == "pre" or st.phase == "pre_intro") and "pre" or "post"
	if st.intro then
		if fields.start then
			st.intro = false
			return next_test_step(st, rec, items, false)
		end
		return { action = "dismiss", command = M.command_label(kind, scope) }
	end
	for k in pairs(fields) do
		local digits = type(k) == "string" and k:match("^opt_(%d+)$")
		if digits then
			local ok = A.answer(rec, st.phase, sub, st.item, tonumber(digits), now)
			if not ok then return { action = "invalid" } end
			return next_test_step(st, rec, items, true)
		end
	end
	if fields.quit then return { action = "escape", command = M.command_label(kind, scope) } end
	return { action = "ignore" }
end

--- Pure state transition for the crystalminer:predict_count formspec.
--- Accepts a guess only when it belongs to pd.options; rejects spoofed values cleanly.
function M.step_predict_fields(pd, fields)
	if not pd or type(fields) ~= "table" then return { action = "ignore" } end
	local valid = {}
	for _, opt in ipairs(pd.options or {}) do valid[opt] = true end
	local saw_opt = false
	for k in pairs(fields) do
		local digits = type(k) == "string" and k:match("^n_(%d+)$")
		if digits then
			saw_opt = true
			local n = tonumber(digits)
			if valid[n] then return { action = "submit", guess = n } end
		end
	end
	if fields.quit then return { action = "dismiss", guess = nil } end
	if saw_opt then return { action = "invalid" } end
	return { action = "ignore" }
end

--- Formats one learner's Predictions cell for /class.
--- Shows first-attempt accuracy per region, appending "(r/n all)" when repeated /predict
--- attempts exist so repeats never inflate first-attempt accuracy.
function M.format_prediction_cell(rec)
	if not rec then return "" end
	local s = A.prediction_stats(rec)
	if s.all_total == 0 then return "" end
	local first = s.first_correct .. "/" .. s.first_total
	if s.all_total > s.first_total then
		return first .. " (" .. s.all_correct .. "/" .. s.all_total .. " all)"
	end
	return first
end

--- Generates a participant id not present in `existing_ids` ({ [id] = true }).
function M.new_unique_id(existing_ids, next_u16)
	for _ = 1, 64 do
		local id = string.format("%04x%04x", next_u16(), next_u16())
		if not existing_ids[id] then return id end
	end
	-- Fallback to 64-bit hex if the 32-bit space were ever crowded.
	for _ = 1, 64 do
		local id = string.format("%04x%04x%04x%04x", next_u16(), next_u16(), next_u16(), next_u16())
		if not existing_ids[id] then return id end
	end
	return string.format("%04x%04x%04x%04x", next_u16(), next_u16(), next_u16(), next_u16())
end

if not in_game then return M end

---------------------------------------------------------------------------- in the game

local cm = crystalminer
local UI
do
	local ok_u, loaded_u = pcall(function() return cm.load and cm.load("ui_theme") end)
	if ok_u and type(loaded_u) == "table" then
		UI = loaded_u
	else
		local mp = core.get_modpath and core.get_modpath("crystalminer")
		UI = mp and assert(loadfile(mp .. "/ui_theme.lua"))() or require("ui_theme")
	end
end
local S, L, content = cm.S, cm.L, cm.content
local storage = (type(deps) == "table" and deps.storage) or cm.storage
cm.A = A
cm.learning = M

local ITEMS = content.assessment.items
local say = cm.say

local function configured_scope()
	return M.normalize_scope(core.settings:get("crystalminer.assessment_scope") or "", "full") or "full"
end

local function assessment_enabled()
	return core.settings:get_bool("crystalminer.pretest", true)
end

---------------------------------------------------------------------------- pseudonymous records

local records = {}
local known_names = nil   -- lazy set of player names with persisted "assess:<name>" records
local cleared_names = nil -- lazy set of player names cleared via /cleardata (suppresses export backfill)
local id_nonce = 0

local function safe_deserialize_table(s)
	if type(s) ~= "string" or s == "" then return nil end
	local v = core.deserialize(s, true)
	if type(v) ~= "table" then return nil end
	return v
end

local function save_index()
	if not known_names then return end
	local list = {}
	for who in pairs(known_names) do list[#list + 1] = who end
	table.sort(list)
	storage:set_string("assess_index", core.serialize(list))
end

local function ensure_index()
	if known_names then return known_names end
	known_names = {}
	local raw = storage:get_string("assess_index")
	local list = safe_deserialize_table(raw)
	if list then
		for _, who in ipairs(list) do
			if type(who) == "string" and who ~= "" then known_names[who] = true end
		end
		return known_names
	end
	-- One-time migration for worlds created before assess_index existed.
	local fields = storage:to_table().fields
	for key in pairs(fields) do
		local who = key:match("^assess:(.+)$")
		if who then known_names[who] = true end
	end
	save_index()
	return known_names
end

local function index_add(name)
	local idx = ensure_index()
	if not idx[name] then
		idx[name] = true
		save_index()
	end
end

local function index_remove(name)
	local idx = ensure_index()
	if idx[name] then
		idx[name] = nil
		save_index()
	end
end

local function save_cleared()
	if not cleared_names then return end
	local list = {}
	for who in pairs(cleared_names) do list[#list + 1] = who end
	table.sort(list)
	storage:set_string("assess_cleared", #list > 0 and core.serialize(list) or "")
end

local function ensure_cleared()
	if cleared_names then return cleared_names end
	cleared_names = {}
	local list = safe_deserialize_table(storage:get_string("assess_cleared"))
	if list then
		for _, who in ipairs(list) do
			if type(who) == "string" and who ~= "" then cleared_names[who] = true end
		end
	end
	return cleared_names
end

local function cleared_add(name)
	if type(name) ~= "string" or name == "" then return end
	local set = ensure_cleared()
	if not set[name] then
		set[name] = true
		save_cleared()
	end
end

local function cleared_remove(name)
	if type(name) ~= "string" or name == "" then return end
	local set = ensure_cleared()
	if set[name] then
		set[name] = nil
		save_cleared()
	end
end

--- Every stored pseudonymous record, keyed internally by player name (names never leave
--- this function's callers' scope or enter exported CSVs).
local function all_records()
	local out = {}
	local idx = ensure_index()
	for who in pairs(idx) do
		if records[who] then
			out[who] = records[who]
		else
			local loaded = safe_deserialize_table(storage:get_string("assess:" .. who))
			if loaded then out[who] = A.normalize_record(loaded, loaded.id or "") end
		end
	end
	for who, rec in pairs(records) do out[who] = rec end
	return out
end
cm.all_records = all_records

local function new_id()
	local used = {}
	for _, rec in pairs(all_records()) do
		if type(rec.id) == "string" and rec.id ~= "" then used[rec.id] = true end
	end
	local sr = rawget(_G, "SecureRandom")
	local rand = sr and sr() or nil
	id_nonce = id_nonce + 1
	local pcg = PcgRandom((core.get_us_time() + id_nonce * 7919) % 2147483647)
	local function next_u16()
		if rand then
			local bytes = rand:next_bytes(2)
			if type(bytes) == "string" and #bytes == 2 then
				return bytes:byte(1) * 256 + bytes:byte(2)
			end
		end
		return pcg:next(0, 65535)
	end
	return M.new_unique_id(used, next_u16)
end

local function peek_record(name)
	if records[name] then return records[name] end
	local loaded = safe_deserialize_table(storage:get_string("assess:" .. name))
	if loaded then return A.normalize_record(loaded, loaded.id or "") end
	return nil
end

local function record(name)
	if not records[name] then
		local loaded = safe_deserialize_table(storage:get_string("assess:" .. name))
		if loaded then
			records[name] = A.normalize_record(loaded, new_id())
		else
			records[name] = A.new(new_id())
		end
	end
	return records[name]
end
cm.record = record

local function save_record(name)
	storage:set_string("assess:" .. name, core.serialize(record(name)))
	index_add(name)
	cleared_remove(name)
end

--- Ensures `name` has a persisted pseudonymous assessment record (stable participant ID in
--- mod_storage and assess_index) without retaining an in-memory cache entry for offline players.
local function ensure_participant_record(name)
	cleared_remove(name)
	if records[name] then
		save_record(name)
		return records[name]
	end
	local loaded = safe_deserialize_table(storage:get_string("assess:" .. name))
	local rec
	if loaded then
		local had_id = type(loaded.id) == "string" and loaded.id ~= ""
		rec = A.normalize_record(loaded, had_id and loaded.id or new_id())
		if not had_id or not ensure_index()[name] then
			storage:set_string("assess:" .. name, core.serialize(rec))
			index_add(name)
		end
	else
		rec = A.new(new_id())
		storage:set_string("assess:" .. name, core.serialize(rec))
		index_add(name)
	end
	if core.get_player_by_name(name) ~= nil then
		records[name] = rec
	end
	return rec
end
cm.ensure_participant_record = ensure_participant_record

---------------------------------------------------------------------------- formspec presentation

local function intro_lines(kind, scope, count)
	if scope == "intro" then
		if kind == "pre" then
			return {
				"Before you explore, try " .. count .. " quick warm-up questions about mirrors, turns, and inversion to see what feels familiar already.",
				"This isn't a graded exam, and nobody expects you to know the answers yet — the museum and Tier 1 worlds will teach every idea hands-on.",
				"Whenever you aren't sure, pick 'I don't know yet' rather than guessing. You'll see these same " .. count .. " questions again at the end so you can celebrate how much you learned.",
				"Your answers are exported under a random ID without your name.",
			}
		end
		return {
			"Nice work on the introductory lesson! Here are the " .. count .. " warm-up questions from the beginning for one last look.",
			"Give them your best shot now and see how far your symmetry instincts have come. Your answers are exported under a random ID without your name.",
		}
	end
	return kind == "pre" and content.assessment.intro or content.assessment.post_intro
end

local function intro_formspec(kind, scope, count)
	local lines = intro_lines(kind, scope, count)
	local later_cmd = M.command_label(kind, scope)
	local title = kind == "pre"
		and (scope == "intro" and "Before You Start · Intro Warm-Up" or "Before You Start · Quick Warm-Up")
		or (scope == "intro" and "After the Introductory Lesson (Post-Test)" or "Now That You Have Played (Post-Test)")
	local sub = count .. " questions  ·  Pseudonymous · exported without your name"
	return table.concat({
		UI.preamble(14.6, 7.4),
		UI.header(14.6, title, sub, { close_name = "close" }),
		"box[0.35,1.68;13.90,4.20;" .. UI.WELL .. "]",
		"hypertext[0.65,1.92;13.30,3.74;intro_body;<global size=15 color=" .. UI.TEXT .. ">"
			.. UI.ht_esc(table.concat(lines, "\n\n")) .. "]",
		UI.style_primary("start"),
		"button[0.35,6.12;6.80,0.84;start;Start]",
		"button[7.45,6.12;6.80,0.84;later;" .. core.formspec_escape("Not now (" .. later_cmd .. " later)") .. "]",
	})
end
cm.intro_formspec = intro_formspec

local function test_formspec(kind, scope, it, k, total)
	local prefix = kind == "pre"
		and (scope == "intro" and "Before you start (intro)" or "Before you start")
		or (scope == "intro" and "After the introductory lesson" or "Now that you have played")
	local w = 16.4
	local n = #it.options
	local opt_y0 = 4.44
	local h = opt_y0 + 0.94 * n + 0.24
	local fill_w = math.max(0.20, 15.70 * (k / math.max(1, total)))
	local fs = {
		UI.preamble(w, h),
		UI.header(w, prefix, "Question " .. k .. " of " .. total, { close_name = "close" }),
		"box[0.35,1.64;15.70,0.16;" .. UI.PANEL .. "]",
		string.format("box[0.35,1.64;%.2f,0.16;%s]", fill_w, UI.BTN_PRIMARY),
		"box[0.35,1.94;15.70,2.30;" .. UI.WELL .. "]",
		"hypertext[0.65,2.12;15.10,1.94;test_q;<global size=16 color=" .. UI.TEXT .. ">" .. UI.ht_esc(it.q) .. "]",
	}
	local y = opt_y0
	for i, opt in ipairs(it.options) do
		fs[#fs + 1] = string.format("button[0.35,%.2f;15.70,0.80;opt_%d;%s]",
			y, i - 1, core.formspec_escape(opt))
		y = y + 0.94
	end
	return table.concat(fs)
end
cm.test_formspec = test_formspec

local function predict_formspec(options)
	local w = 11.6
	local body = "This place copies every block you build. Guess before you look: "
		.. "how many blocks will there be in all, counting the one you just placed?"
	local fs = {
		UI.preamble(w, 4.15, { compact = true }),
		UI.compact_header(w, "Predict Before You See", "Include the block you just placed"),
		"box[0.35,1.24;10.90,1.40;" .. UI.WELL .. "]",
		"hypertext[0.55,1.38;10.50,1.14;pred_q;<global size=15 color=" .. UI.TEXT .. ">" .. UI.ht_esc(body) .. "]",
	}
	local gap = 0.18
	local bw = (10.90 - gap * (#options - 1)) / math.max(1, #options)
	for i, n in ipairs(options) do
		local bx = 0.35 + (i - 1) * (bw + gap)
		fs[#fs + 1] = string.format("button[%.2f,2.86;%.2f,0.92;n_%d;%d]", bx, bw, n, n)
	end
	return table.concat(fs)
end
cm.predict_count_formspec = predict_formspec

local function summary_line(label, s)
	local parts = {
		label .. "Pre: " .. s.n_pre .. " done"
			.. (s.mean_pre and string.format(" (mean %.1f/%d)", s.mean_pre, s.items) or ""),
		"Post: " .. s.n_post .. " done"
			.. (s.mean_post and string.format(" (mean %.1f/%d)", s.mean_post, s.items) or ""),
		"Paired: " .. s.n_paired
			.. (s.paired_mean_pre and s.paired_mean_post
				and string.format(" (raw mean %.1f -> %.1f/%d)", s.paired_mean_pre, s.paired_mean_post, s.items) or ""),
	}
	local supp = {}
	if s.hake_gain ~= nil then
		supp[#supp + 1] = string.format("Hake <g>=%.2f (n=%d)", s.hake_gain, s.n_gain)
	end
	if s.mean_change ~= nil then
		supp[#supp + 1] = string.format("Marx-Cummings c=%.2f (n=%d)", s.mean_change, s.n_change)
	end
	if #supp > 0 then
		parts[#parts + 1] = "Supplementary: " .. table.concat(supp, ", ")
	end
	return table.concat(parts, ". ")
end

local CLASS_VIEW_LABELS = { all = "All", full = "Full (11)", intro = "Intro (5)" }
local CLASS_VIEW_BUTTONS = { all = "scope_all", full = "scope_full", intro = "scope_intro" }

local function class_formspec(rows, recs, view_scope)
	view_scope = M.normalize_class_scope(view_scope, "all") or "all"
	local read_progress = cm.peek_progress or cm.progress
	local merged, seen = {}, {}
	for _, r in ipairs(rows or {}) do
		if r and r.name and not seen[r.name] then
			seen[r.name] = true
			merged[#merged + 1] = r
		end
	end
	for who in pairs(recs or {}) do
		if not seen[who] then
			seen[who] = true
			local p = read_progress(who)
			local n = 0
			for _ in pairs(p.answered or {}) do n = n + 1 end
			merged[#merged + 1] = {
				name = who,
				tier = p.tier or 0,
				answered = n,
				left = L.remaining(content, p),
				online = core.get_player_by_name(who) ~= nil,
			}
		end
	end
	table.sort(merged, function(a, b) return a.name < b.name end)
	local pre_col = view_scope == "full" and "Pre (11)" or (view_scope == "intro" and "Pre (5)" or "Pre-test")
	local post_col = view_scope == "full" and "Post (11)" or (view_scope == "intro" and "Post (5)" or "Post-test")
	local fs = {
		UI.preamble(15.2, 10.8),
		UI.header(15.2, "Class Progress Dashboard",
			#merged .. " player(s)  ·  Scope: " .. CLASS_VIEW_LABELS[view_scope], { close_name = "close" }),
		UI.style_primary(CLASS_VIEW_BUTTONS[view_scope]),
		"button[0.35,1.66;2.20,0.68;scope_all;All]",
		"button[2.70,1.66;2.60,0.68;scope_full;Full (11)]",
		"button[5.45,1.66;2.60,0.68;scope_intro;Intro (5)]",
		"hypertext[8.25,1.82;6.60,0.44;cls_leg;<global halign=right size=13 color=" .. UI.MUTED
			.. ">" .. UI.ht_esc("Teacher view  ·  /exportdata [tag]  ·  /cleardata") .. "]",
		"box[0.35,2.50;14.50,5.62;" .. UI.WELL .. "]",
		UI.table_options(),
		"tablecolumns[text;text,align=center;text,align=center;text,align=center;text,align=center;text,align=center;text,align=center;text]",
		"table[0.50,2.62;14.20,5.38;class;Name,Tier,Answered," .. pre_col .. "," .. post_col .. ",Predictions right,Discoveries,Online",
	}
	for _, r in ipairs(merged) do
		local rec = recs[r.name]
		local pre, post = M.format_dashboard_cells(rec, ITEMS, view_scope)
		local pred = M.format_prediction_cell(rec)
		local disc = 0
		for _ in pairs(read_progress(r.name).discoveries or {}) do disc = disc + 1 end
		fs[#fs + 1] = "," .. core.formspec_escape(r.name) .. "," .. r.tier .. "," .. r.answered
			.. "," .. core.formspec_escape(pre) .. "," .. core.formspec_escape(post)
			.. "," .. pred .. "," .. (disc > 0 and disc or "") .. "," .. (r.online and "yes" or "")
	end
	fs[#fs + 1] = ";1]"
	local s_full = A.summary(recs, ITEMS, "full")
	local s_intro = A.summary(recs, ITEMS, "intro")
	local lines = {}
	if view_scope == "full" then
		lines[#lines + 1] = summary_line("Full (" .. s_full.items .. " items): ", s_full)
		lines[#lines + 1] = "/exportdata [tag] saves CSVs without names; /cleardata removes stored records."
	elseif view_scope == "intro" then
		lines[#lines + 1] = summary_line("Intro (" .. s_intro.items .. " items): ", s_intro)
		lines[#lines + 1] = "5-item formative check (1 item = 20 percentage points). /exportdata [tag] saves CSVs without names; /cleardata removes stored records."
	else
		lines[#lines + 1] = summary_line("Full (" .. s_full.items .. " items): ", s_full)
		lines[#lines + 1] = summary_line("Intro (" .. s_intro.items .. " items): ", s_intro)
		lines[#lines + 1] = "Cells with 'i' are 5-item intro scores ('|' shows both). /exportdata [tag] saves CSVs without names; /cleardata removes stored records."
	end
	fs[#fs + 1] = "box[0.35,8.28;14.50,2.16;" .. UI.PANEL .. "]"
	fs[#fs + 1] = "hypertext[0.60,8.44;14.00,1.84;cls_sum;<global size=13 color=" .. UI.TEXT .. ">"
		.. UI.ht_esc(table.concat(lines, "\n")) .. "]"
	return table.concat(fs)
end
cm.class_formspec = class_formspec

---------------------------------------------------------------------------- pre- and post-test

local testing = {}
local offered = {}
local post_state = M.new_posttest_state()
cm.posttest_state = post_state

local local_join_seq = {}
local next_local_join_seq = 0
local function current_join_seq(name)
	if cm.join_seq then return cm.join_seq(name) end
	return local_join_seq[name]
end

local function test_tier_eligible(st, tier)
	if not st then return false end
	local t = tier or 0
	local scope = st.scope or ((st.phase == "pre_intro" or st.phase == "post_intro") and "intro" or "full")
	if st.phase == "pre" or st.phase == "pre_intro" then
		return t == 0
	end
	if scope == "intro" then
		return t >= 1
	end
	return t >= L.max_tier(content)
end

local function offer_test(name, phase, scope)
	if not scope then
		scope = (phase == "pre_intro" or phase == "post_intro") and "intro" or "full"
	end
	local kind = (phase == "pre" or phase == "pre_intro") and "pre" or "post"
	if kind == "pre" then offered[name] = true end
	local sub = A.items_for(ITEMS, scope) or ITEMS
	testing[name] = { phase = phase, scope = scope, intro = true }
	core.show_formspec(name, "crystalminer:test", intro_formspec(kind, scope, #sub))
end
cm.offer_test = offer_test

if cm.on_tier_changed then
	table.insert(cm.on_tier_changed, function(who, new_tier)
		if not core.get_player_by_name(who) then return end
		local st = testing[who]
		if st and not test_tier_eligible(st, new_tier) then
			testing[who] = nil
			core.close_formspec(who, "crystalminer:test")
			say(who, "Your tier changed, so the assessment closed for now.", "#FFFF60")
		end
		local sched = post_state.scheduled[who]
		if sched then
			local sched_scope = (sched == "post_intro") and "intro" or "full"
			if (new_tier or 0) < M.posttest_trigger_tier(L.max_tier(content), sched_scope) then
				post_state.scheduled[who] = nil
			end
		end
	end)
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "crystalminer:test" then return false end
	local name = player:get_player_name()
	local st = testing[name]
	if not st then
		if type(fields) ~= "table" or not fields.quit then
			core.close_formspec(name, "crystalminer:test")
		end
		return true
	end
	if not test_tier_eligible(st, cm.progress(name).tier) then
		testing[name] = nil
		if type(fields) ~= "table" or not fields.quit then
			core.close_formspec(name, "crystalminer:test")
			say(name, "Your tier changed, so this assessment is no longer open right now.", "#FFFF60")
		end
		return true
	end
	local rec = st.intro and peek_record(name) or record(name)
	local res = M.step_test_fields(st, rec, ITEMS, fields, os.time())
	if res.saved then save_record(name) end
	if res.action == "show_item" then
		core.show_formspec(name, "crystalminer:test", test_formspec(res.kind, res.scope, res.item, res.index, res.total))
	elseif res.action == "complete" then
		testing[name] = nil
		core.close_formspec(name, "crystalminer:test")
		if res.kind == "pre" then
			say(name, "Thanks for answering! Go explore and build — you'll see these questions again at the end to see how much you've learned.", "#60FF60")
		elseif res.has_pre then
			local gain = res.score - res.pre_score
			local cheer = gain > 0
				and (" That's +" .. gain .. " more than when you started — awesome progress!")
				or (res.score == res.total and " A perfect score — well done!" or " Great job sticking with it!")
			say(name, "Well done! You went from " .. res.pre_score .. " of " .. res.total
				.. " at the start to " .. res.score .. " of " .. res.total .. " now." .. cheer, "#60FF60")
		else
			say(name, "Well done! You scored " .. res.score .. " of " .. res.total .. ".", "#60FF60")
		end
	elseif res.action == "dismiss" then
		testing[name] = nil
		core.close_formspec(name, "crystalminer:test")
		say(name, "You can take the questions later with " .. res.command .. ".", "#A0A0A0")
	elseif res.action == "escape" then
		-- Closed with Escape: keep what was answered; the rest can be finished later.
		testing[name] = nil
		local kind = (st.phase == "pre" or st.phase == "pre_intro") and "pre" or "post"
		local cmd_lbl = res.command or M.command_label(kind, st.scope)
		say(name, "Saved your answers so far — type " .. cmd_lbl .. " anytime to finish!", "#A0A0A0")
	end
	return true
end)

-- The pre-test is offered once per visit, before any guide window: guide_window.lua holds its
-- guides back while cm.pretest_due(name) is true.
function cm.pretest_due(name)
	return M.should_offer_pretest(peek_record(name), ITEMS, cm.progress(name).tier, offered[name],
		assessment_enabled(), configured_scope())
end

local function offer_when_free(name, seq)
	if seq ~= nil and current_join_seq(name) ~= seq then return end
	if not core.get_player_by_name(name) or not cm.pretest_due(name) then return end
	-- Never over another crystalminer window (a /quiz typed quickly, say): try again shortly.
	-- (cm.window_open forgets a window after 10 minutes, so this cannot wait for ever.)
	if cm.window_open and cm.window_open(name) then
		core.after(2, offer_when_free, name, seq)
		return
	end
	local scope = configured_scope()
	offered[name] = true
	offer_test(name, A.phase_name("pre", scope), scope)
end

local function offer_post_when_free(name, phase, scope, seq)
	if seq ~= nil and current_join_seq(name) ~= seq then return end
	local online = core.get_player_by_name(name) ~= nil
	local rec = online and peek_record(name) or nil
	local action = M.step_posttest_offer(post_state, name, phase, scope, rec, ITEMS, {
		online = online,
		enabled = assessment_enabled(),
		testing = testing[name] ~= nil,
		window_open = cm.window_open ~= nil and cm.window_open(name) ~= nil,
		tier = online and cm.progress(name).tier or nil,
		max_tier = L.max_tier(content),
	})
	if action == "retry" then
		core.after(2, offer_post_when_free, name, phase, scope, seq)
	elseif action == "present" then
		offer_test(name, phase, scope)
	end
end
cm.offer_post_when_free = offer_post_when_free

table.insert(cm.on_join, function(name)
	if not cm.join_seq then
		next_local_join_seq = next_local_join_seq + 1
		local_join_seq[name] = next_local_join_seq
	end
	local seq = current_join_seq(name)
	if cm.pretest_due(name) then
		core.after(4, offer_when_free, name, seq)
	else
		offered[name] = true
	end
end)

table.insert(cm.on_levelled, function(name)
	if not core.get_player_by_name(name) then return end
	local due, phase, scope = M.schedule_posttest(
		post_state, name, peek_record(name), ITEMS, cm.progress(name).tier, L.max_tier(content),
		assessment_enabled(), configured_scope())
	if due then
		core.after(4, offer_post_when_free, name, phase, scope, current_join_seq(name))
	end
end)

core.register_chatcommand("pretest", {
	params = "[intro|full]",
	description = "Answer the questions from the start of the game (full curriculum or intro lesson)",
	func = function(name, param)
		local check = M.can_pretest(peek_record(name), ITEMS, cm.progress(name).tier, param, configured_scope())
		if not check.ok then return false, check.message end
		if check.already_done then return true, check.message end
		offer_test(name, check.phase, check.scope)
		return true
	end,
})

core.register_chatcommand("posttest", {
	params = "[intro|full]",
	description = "Answer the questions again after playing (full at top tier, or intro after tier 1)",
	func = function(name, param)
		local check = M.can_posttest(peek_record(name), ITEMS, cm.progress(name).tier, L.max_tier(content), param, configured_scope())
		if not check.ok then return false, check.message end
		if check.already_done then return true, check.message end
		offer_test(name, check.phase, check.scope)
		return true
	end,
})

---------------------------------------------------------------------------- predict before you see

-- The first block a player places in a region waits until they predict how many blocks there
-- will be. The true count comes from the engine for that exact spot, so a block on a symmetry
-- element (fewer copies) is handled correctly, and the explanation says why.
local pending = {}
local predict_disabled = {}

--- Count for a node: distinct images, group operations per cell, number of cells.
local function counts(live, pos)
	local r = live.region
	local n = #S.images(r, pos.x, pos.y, pos.z)
	local ops = #r.group.ops
	local cells = 1
	if r.cell then cells = (r.size[1] / r.cell[1]) * (r.size[2] / r.cell[2]) * (r.size[3] / r.cell[3]) end
	return n, ops, cells
end
cm.counts = counts

local function wants_prediction(name, live)
	if predict_disabled[name] or live.area.free or live.area.hidden then return false end
	if #live.region.group.ops == 1 and not live.region.cell then return false end
	local p = cm.progress(name)
	p.predicted = p.predicted or {}
	return not p.predicted[live.area.id]
end

table.insert(cm.on_place, function(name, pos, node)
	local live = cm.region_at(pos)
	if not live then return false end
	local pd = pending[name]
	if pd then
		if pos.x == pd.pos.x and pos.y == pd.pos.y and pos.z == pd.pos.z then
			core.set_node(pos, pd.node)
		else
			core.set_node(pos, { name = "air" })
		end
		core.show_formspec(name, "crystalminer:predict_count", predict_formspec(pd.options))
		return true
	end
	if not wants_prediction(name, live) then return false end
	local n, ops, cells = counts(live, pos)
	pending[name] = { pos = { x = pos.x, y = pos.y, z = pos.z }, node = node, live = live, n = n, ops = ops, cells = cells,
		options = A.count_options(n, ops * cells) }
	core.show_formspec(name, "crystalminer:predict_count", predict_formspec(pending[name].options))
	return true
end)

local function explain_count(name, pd, guess)
	local symbol = pd.live.symbol
	if guess then
		say(name, guess == pd.n and core.colorize("#60FF60", "Spot on — " .. pd.n .. " blocks!")
			or core.colorize("#FF9060", "Good guess (" .. guess .. ") — there are actually " .. pd.n .. " blocks here."))
	end
	local full = pd.ops * pd.cells
	if pd.cells > 1 then
		if pd.n == full then
			say(name, "This place has " .. plural(pd.ops, "symmetry move") .. " (" .. symbol .. ") in each of its " .. pd.cells
				.. " boxes, and each one makes a copy: " .. pd.ops .. " x " .. pd.cells .. " = " .. full .. ".")
		else
			say(name, "This place has " .. plural(pd.ops, "symmetry move") .. " in each of its " .. pd.cells .. " boxes, but your "
				.. "block sits right on a pole, mirror or centre point, so some copies land on top of each other: "
				.. pd.n .. " different places.")
		end
	elseif pd.n == pd.ops then
		say(name, "This place has " .. plural(pd.ops, "symmetry move") .. " (" .. symbol .. "), and each one puts a copy in a "
			.. "different place.")
	else
		say(name, "This place has " .. plural(pd.ops, "symmetry move") .. " (" .. symbol .. "), but your block sits right on a "
			.. "pole, mirror or centre point, so some copies land on top of each other: " .. pd.n
			.. " different places. Try a block further from the middle.")
	end
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "crystalminer:predict_count" then return false end
	local name = player:get_player_name()
	local pd = pending[name]
	if not pd then return true end
	local res = M.step_predict_fields(pd, fields)
	if res.action ~= "submit" and res.action ~= "dismiss" then return true end
	pending[name] = nil
	core.close_formspec(name, formname)
	-- The copies appear whether or not a prediction was made.
	if core.get_node(pd.pos).name == pd.node.name then cm.copy_to_images(pd.pos, pd.node, name) end
	local p = cm.progress(name)
	p.predicted = p.predicted or {}
	p.predicted[pd.live.area.id] = true
	cm.save_progress(name)
	if res.guess ~= nil then
		if cm.sound then
			cm.sound(res.guess == pd.n and "crystalminer_right" or "crystalminer_wrong", name)
		end
		A.record_prediction(record(name), pd.live.area.id, res.guess, pd.n, pd.ops * pd.cells, os.time())
		save_record(name)
	end
	explain_count(name, pd, res.guess)
	return true
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	local pd = pending[name]
	pending[name] = nil
	if pd and core.get_node(pd.pos).name == pd.node.name then
		-- Remove the uncopied seed block so disconnecting mid-prediction leaves no orphan block.
		core.set_node(pd.pos, { name = "air" })
	end
	offered[name], post_state.offered[name], post_state.scheduled[name], testing[name] = nil, nil, nil, nil
	predict_disabled[name], records[name], local_join_seq[name] = nil, nil, nil
end)

core.register_chatcommand("predict", {
	params = "[on|off]",
	description = "Predict again in this region (or turn predictions on or off)",
	func = function(name, param)
		param = param:trim():lower()
		if param == "off" then predict_disabled[name] = true return true, "Predictions are off. Type /predict on whenever you want them back." end
		if param == "on" then predict_disabled[name] = nil return true, "Predictions are on!" end
		if param ~= "" then return false, "Usage: /predict [on|off]" end
		local player = core.get_player_by_name(name)
		local live = player and cm.region_near(player:get_pos())
		if not live then return false, "Stand in a symmetry region first, then type /predict." end
		local p = cm.progress(name)
		p.predicted = p.predicted or {}
		p.predicted[live.area.id] = nil
		predict_disabled[name] = nil
		return true, "Place a block in " .. live.area.name .. " and predict how many copies will appear!"
	end,
})

---------------------------------------------------------------------------- teacher: class view, export and retention

local function show_class_dashboard(name, view_scope)
	local rows = cm.class_rows()
	local recs = all_records()
	core.show_formspec(name, "crystalminer:class", class_formspec(rows, recs, view_scope))
end

core.override_chatcommand("class", {
	params = "[all|intro|full]",
	description = "See every student's tier, progress, and assessment scores (teachers; default: all)",
	privs = { teacher = true },
	func = function(name, param)
		local view_scope = M.normalize_class_scope(param, "all")
		if not view_scope then return false, "Usage: /class [all|intro|full]" end
		show_class_dashboard(name, view_scope)
		return true
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "crystalminer:class" then return false end
	local name = player:get_player_name()
	if not core.check_player_privs(name, { teacher = true }) then return true end
	local view_scope = M.class_scope_from_fields(fields)
	if view_scope then show_class_dashboard(name, view_scope) end
	return true
end)

local function write_file_checked(dir, fname, text)
	local f, err = io.open(dir .. "/" .. fname, "w")
	if not f then return false, "Could not write " .. fname .. ": " .. tostring(err) end
	local ok, werr = f:write(text)
	local cok, cerr = f:close()
	if not ok then return false, "Could not write " .. fname .. ": " .. tostring(werr) end
	if cok == nil and cerr then return false, "Could not close " .. fname .. ": " .. tostring(cerr) end
	return true
end

local function has_discoveries(disc)
	if type(disc) ~= "table" then return false end
	for _, found in pairs(disc) do
		if found then return true end
	end
	return false
end

local function export(dir, tag)
	local clean_tag, tag_err = M.validate_export_tag(tag)
	if not clean_tag then return nil, tag_err end
	local names = M.export_filenames(clean_tag)
	local recs = all_records()
	local cleared = ensure_cleared()
	local read_progress = cm.peek_progress or cm.progress
	for _, row in ipairs(cm.class_rows()) do
		if not recs[row.name] and not cleared[row.name] and has_discoveries(read_progress(row.name).discoveries) then
			recs[row.name] = ensure_participant_record(row.name)
		end
	end
	local files = {
		{ names.tests, A.tests_csv(recs, ITEMS) },
		{ names.predictions, A.predictions_csv(recs) },
		{ names.discoveries, A.discoveries_csv(recs, function(who) return read_progress(who).discoveries end) },
	}
	for _, entry in ipairs(files) do
		local ok, err = write_file_checked(dir, entry[1], entry[2])
		if not ok then return nil, err end
	end
	return A.summary(recs, ITEMS, "full"), names, A.summary(recs, ITEMS, "intro")
end
cm.export = export

core.register_chatcommand("exportdata", {
	params = "[tag]",
	description = "Save test answers, predictions and discoveries (no names) as CSV files in the world folder (teachers)",
	privs = { teacher = true },
	func = function(_, param)
		local s, names_or_err, s_intro = export(core.get_worldpath(), param)
		if not s then return false, names_or_err end
		local msg = "Saved " .. names_or_err.tests .. ", " .. names_or_err.predictions .. " and "
			.. names_or_err.discoveries .. " in the world folder. Full: " .. s.n_pre .. " pre-tests, "
			.. s.n_post .. " post-tests, " .. s.n_paired .. " pairs."
		if s_intro and (s_intro.n_pre > 0 or s_intro.n_post > 0) then
			msg = msg .. " Intro: " .. s_intro.n_pre .. " pre-tests, " .. s_intro.n_post .. " post-tests, "
				.. s_intro.n_paired .. " pairs."
		end
		return true, msg
	end,
})

local function clear_records(who)
	local read_progress = cm.peek_progress or cm.progress
	if who and who ~= "" then
		local had_disc = read_progress and has_discoveries(read_progress(who).discoveries) and not ensure_cleared()[who]
		local had = storage:get_string("assess:" .. who) ~= "" or records[who] ~= nil or testing[who] ~= nil or had_disc
		if testing[who] and core.get_player_by_name(who) then
			core.close_formspec(who, "crystalminer:test")
		end
		storage:set_string("assess:" .. who, "")
		index_remove(who)
		if had then cleared_add(who) end
		records[who], testing[who] = nil, nil
		offered[who] = core.get_player_by_name(who) and true or nil
		post_state.offered[who], post_state.scheduled[who] = nil, nil
		return had and 1 or 0
	end
	for name in pairs(testing) do
		if core.get_player_by_name(name) then
			core.close_formspec(name, "crystalminer:test")
		end
	end
	local idx = ensure_index()
	local targets = {}
	for name in pairs(idx) do targets[name] = true end
	for name in pairs(records) do targets[name] = true end
	local cleared = ensure_cleared()
	local n = 0
	for name in pairs(targets) do
		storage:set_string("assess:" .. name, "")
		cleared[name] = true
		n = n + 1
	end
	if cm.class_rows and read_progress then
		for _, row in ipairs(cm.class_rows()) do
			if has_discoveries(read_progress(row.name).discoveries) then
				cleared[row.name] = true
			end
		end
	end
	save_cleared()
	known_names = {}
	save_index()
	records, testing, offered = {}, {}, {}
	if core.get_connected_players then
		for _, pl in ipairs(core.get_connected_players()) do
			local pname = pl and pl:get_player_name()
			if pname then offered[pname] = true end
		end
	end
	post_state.offered, post_state.scheduled = {}, {}
	return n
end
cm.clear_records = clear_records

core.register_chatcommand("cleardata", {
	params = "[player] confirm",
	description = "Delete stored pseudonymous assessment records from mod_storage (teachers; requires 'confirm')",
	privs = { teacher = true },
	func = function(_, param)
		local args = {}
		for w in trim(param):gmatch("%S+") do args[#args + 1] = w end
		if #args == 1 and args[1] == "confirm" then
			local n = clear_records(nil)
			return true, "Cleared " .. plural(n, "stored assessment record") .. " from mod_storage."
		elseif #args == 2 and args[2] == "confirm" then
			local n = clear_records(args[1])
			if n == 0 then return false, "No stored assessment record found for " .. args[1] .. "." end
			return true, "Cleared stored assessment record for " .. args[1] .. "."
		end
		return false, "Records are stored pseudonymously in mod_storage under assess:<player>. "
			.. "Use '/cleardata confirm' to delete all records, or '/cleardata <player> confirm' for one player."
	end,
})

return M
