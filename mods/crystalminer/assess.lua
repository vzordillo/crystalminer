-- Measuring learning: the same short test before and after playing, predictions players make in
-- the regions, and the discoveries they find. Pure Lua (no Luanti calls), so it can be tested.
--
-- Privacy model: records are pseudonymous. At runtime, learning.lua stores each record in
-- mod_storage under "assess:<player_name>" so returning players resume their own record, while
-- each record carries a random participant id and exported CSV files never contain player names.
--
-- Two assessment scopes are supported so single-session lessons and full-curriculum use stay
-- separated in storage and exported CSVs:
--   "full"  — all 11 items (phases "pre" and "post", automatic post-test at max tier).
--   "intro" — 5 items aligned with the 45-minute introductory lesson covering reflection,
--             rotation and inversion / Tier 1 (phases "pre_intro" and "post_intro").
--
-- record = {
--   id = "a1b2c3d4",
--   pre = { [item_id] = { choice, correct, t } },
--   post = { ... },
--   pre_intro = { ... },
--   post_intro = { ... },
--   predictions = { { region, guess, actual, operations, t } },
-- }

local A = {}

--- Item ids aligned with the 45-minute introductory lesson (Symmetry Gate, Try-it Pad, and
--- Tier-1 single operations: reflection, rotation, inversion).
A.INTRO_IDS = { "order4", "order6", "on_element", "handedness", "inversion" }

local INTRO_SET = {}
for _, id in ipairs(A.INTRO_IDS) do INTRO_SET[id] = true end

A.VALID_PHASES = { pre = true, post = true, pre_intro = true, post_intro = true }

function A.new(id)
	return { id = id, pre = {}, post = {}, pre_intro = {}, post_intro = {}, predictions = {} }
end

--- Ensures a deserialized record table has all expected sub-tables (backward-compatible with
--- older records that lacked pre_intro / post_intro).
function A.normalize_record(rec, fallback_id)
	if type(rec) ~= "table" then return A.new(fallback_id) end
	if type(rec.id) ~= "string" or rec.id == "" then rec.id = fallback_id end
	if type(rec.pre) ~= "table" then rec.pre = {} end
	if type(rec.post) ~= "table" then rec.post = {} end
	if type(rec.pre_intro) ~= "table" then rec.pre_intro = {} end
	if type(rec.post_intro) ~= "table" then rec.post_intro = {} end
	if type(rec.predictions) ~= "table" then rec.predictions = {} end
	return rec
end

--- Returns the item list for a scope: "full" (default, all items) or "intro" (5 introductory items).
--- Returns nil for an unknown scope.
function A.items_for(items, scope)
	if scope == nil or scope == "full" then return items end
	if scope ~= "intro" then return nil end
	local out = {}
	for _, it in ipairs(items) do
		if INTRO_SET[it.id] then out[#out + 1] = it end
	end
	return out
end

--- Maps (kind, scope) to the storage phase key ("pre", "post", "pre_intro", "post_intro").
function A.phase_name(kind, scope)
	if scope == "intro" then
		if kind == "pre" then return "pre_intro" end
		if kind == "post" then return "post_intro" end
	elseif scope == nil or scope == "full" then
		if kind == "pre" or kind == "post" then return kind end
	end
	return nil
end

local function item_by_id(items, id)
	for _, it in ipairs(items) do
		if it.id == id then return it end
	end
end

local function phase_bucket(rec, phase)
	if type(rec) ~= "table" then return nil end
	local b = rec[phase]
	return type(b) == "table" and b or nil
end

--- Records one answer. choice must be an integer 0-based index with 0 <= choice < #it.options;
--- the last option is "I don't know yet". Returns false without modifying rec on invalid input.
function A.answer(rec, phase, items, item_id, choice, t)
	if type(rec) ~= "table" or not A.VALID_PHASES[phase] then return false end
	local it = item_by_id(items, item_id)
	if not it or type(it.options) ~= "table" then return false end
	if type(choice) ~= "number" or choice ~= choice or math.floor(choice) ~= choice
		or choice < 0 or choice >= #it.options then
		return false
	end
	if type(rec[phase]) ~= "table" then rec[phase] = {} end
	rec[phase][item_id] = { choice = choice, correct = choice == it.answer, t = t or 0 }
	return true
end

--- The first item of a phase not yet answered, or nil when the phase is complete.
function A.next_item(rec, phase, items)
	local bucket = phase_bucket(rec, phase) or {}
	for _, it in ipairs(items) do
		if not bucket[it.id] then return it end
	end
end

function A.complete(rec, phase, items)
	if #items == 0 then return false end
	return A.next_item(rec, phase, items) == nil
end

--- Returns the baseline pre-test phase key ("pre_intro" or "pre") eligible for the introductory
--- scope, or nil if neither baseline is complete. For "intro", either a completed 5-item
--- "pre_intro" or a completed full "pre" (all items in `items` answered) supplies the baseline;
--- an incomplete full pre-test does not qualify.
function A.intro_baseline_phase(rec, items)
	local sub = A.items_for(items, "intro")
	if not sub or #sub == 0 then return nil end
	if A.complete(rec, "pre_intro", sub) then return "pre_intro" end
	if A.complete(rec, "pre", items) then return "pre" end
	return nil
end

--- Whether rec has a complete baseline pre-test for `scope`, and which phase key holds it.
--- For "intro", either a completed intro pre-test ("pre_intro") or a completed full pre-test
--- ("pre", all items in `items` answered) supplies the paired baseline.
function A.has_pre(rec, items, scope)
	if scope == "intro" then
		local phase = A.intro_baseline_phase(rec, items)
		return phase ~= nil, phase
	end
	local sub = A.items_for(items, scope)
	if not sub or #sub == 0 then return false, nil end
	if A.complete(rec, "pre", sub) then return true, "pre" end
	return false, nil
end

--- Correct answers and number of items in a phase (counting only answered items as attempted).
function A.score(rec, phase, items)
	local bucket = phase_bucket(rec, phase) or {}
	local correct = 0
	for _, it in ipairs(items) do
		local a = bucket[it.id]
		if a and a.correct then correct = correct + 1 end
	end
	return correct, #items
end

--- Normalized gain formula (Hake, 1998, Am. J. Phys. 66(1), 64-74):
---   g = (post - pre) / (max - pre)
--- Intended for class-average scores: <g> = (<post> - <pre>) / (max - <pre>).
--- Undefined (nil) when pre >= max (ceiling; division by zero) or max <= 0.
--- Caution: for individual students, this ratio is asymmetric for regressions (unbounded below
--- as pre approaches max); use A.normalized_change for symmetric individual scores in [-1, 1].
function A.gain(pre, post, max)
	if not max or max <= 0 or pre >= max then return nil end
	return (post - pre) / (max - pre)
end

--- Symmetric individual normalized change (Marx & Cummings, 2007, Am. J. Phys. 75(1), 87-91):
---   if post > pre:  c = (post - pre) / (max - pre)   in (0, 1]
---   if post < pre:  c = (post - pre) / pre           in [-1, 0)
---   if post == pre: nil when pre == 0 or pre == max (floor/ceiling tie dropped per Marx & Cummings),
---                   otherwise 0.
--- Returns nil for out-of-range inputs (max <= 0, pre or post outside [0, max]).
function A.normalized_change(pre, post, max)
	if not max or max <= 0 or pre < 0 or post < 0 or pre > max or post > max then return nil end
	if post > pre then
		return (post - pre) / (max - pre)
	elseif post < pre then
		return (post - pre) / pre
	else
		if pre == 0 or pre == max then return nil end
		return 0
	end
end

function A.record_prediction(rec, region, guess, actual, operations, t)
	if type(rec.predictions) ~= "table" then rec.predictions = {} end
	rec.predictions[#rec.predictions + 1] = { region = region, guess = guess, actual = actual,
		operations = operations, t = t or 0 }
end

--- Summarizes one learner's submitted multiplicity predictions, separating:
---   * first_correct / first_total: first submitted prediction per region (earliest timestamp,
---     breaking ties by submission order)
---   * all_correct / all_total: every submitted prediction (including repeats requested via /predict)
function A.prediction_stats(rec)
	local preds = type(rec) == "table" and rec.predictions or nil
	if type(preds) ~= "table" or #preds == 0 then
		return { first_correct = 0, first_total = 0, all_correct = 0, all_total = 0 }
	end
	local all_correct, all_total = 0, 0
	local first_by_region = {}
	for idx, p in ipairs(preds) do
		all_total = all_total + 1
		local ok = p.guess == p.actual
		if ok then all_correct = all_correct + 1 end
		local region = tostring(p.region or "")
		local t = tonumber(p.t) or 0
		local prev = first_by_region[region]
		if not prev or t < prev.t then
			first_by_region[region] = { t = t, idx = idx, ok = ok }
		end
	end
	local first_correct, first_total = 0, 0
	for _, entry in pairs(first_by_region) do
		first_total = first_total + 1
		if entry.ok then first_correct = first_correct + 1 end
	end
	return {
		first_correct = first_correct, first_total = first_total,
		all_correct = all_correct, all_total = all_total,
	}
end

--- Class summary over complete records for a scope ("full" default, or "intro").
---
--- Scoring statistics:
---   * hake_gain (also exposed as mean_gain for backward compatibility): Hake's (1998)
---     class-average normalized gain <g> = (paired_mean_post - paired_mean_pre) / (items - paired_mean_pre)
---     computed across all paired learners (nil when n_paired == 0 or paired_mean_pre >= items).
---     Using class averages avoids the negative skew of averaging asymmetric individual ratios
---     and retains learners who score at ceiling on the pre-test and regress on the post-test.
---   * mean_change / n_change: unweighted mean of Marx & Cummings (2007) symmetric individual
---     normalized change c in [-1, 1] across paired learners with defined c (floor/ceiling ties
---     0->0 and max->max are excluded per Marx & Cummings).
---
--- Note on scope = "intro": a learner is counted only if they completed "pre_intro" or
--- "post_intro" (so full-curriculum-only learners do not pollute intro summaries). A learner
--- who completed the entire full "pre" (all items in `items`) and then took "post_intro" is
--- paired against their "pre" answers on the intro item subset; incomplete full pre-tests are
--- not eligible baselines.
function A.summary(records, items, scope)
	scope = scope or "full"
	local sub = A.items_for(items, scope) or {}
	local n_pre, n_post, n_pair = 0, 0, 0
	local sum_pre, sum_post, pair_pre, pair_post = 0, 0, 0, 0
	local sum_change, n_change = 0, 0
	for _, rec in pairs(records) do
		local pre_done, pre_phase, post_done, post_phase
		if scope == "intro" then
			post_phase = "post_intro"
			post_done = A.complete(rec, post_phase, sub)
			local base_phase = A.intro_baseline_phase(rec, items)
			if base_phase == "pre_intro" then
				pre_done, pre_phase = true, "pre_intro"
			elseif post_done and base_phase == "pre" then
				pre_done, pre_phase = true, "pre"
			else
				pre_done, pre_phase = false, "pre_intro"
			end
		else
			pre_phase, post_phase = "pre", "post"
			pre_done = A.complete(rec, pre_phase, sub)
			post_done = A.complete(rec, post_phase, sub)
		end
		local pre, max = A.score(rec, pre_phase, sub)
		local post = A.score(rec, post_phase, sub)
		if pre_done then n_pre, sum_pre = n_pre + 1, sum_pre + pre end
		if post_done then n_post, sum_post = n_post + 1, sum_post + post end
		if pre_done and post_done then
			n_pair, pair_pre, pair_post = n_pair + 1, pair_pre + pre, pair_post + post
			local c = A.normalized_change(pre, post, max)
			if c ~= nil then n_change, sum_change = n_change + 1, sum_change + c end
		end
	end
	local function mean(s, n) return n > 0 and s / n or nil end
	local paired_mean_pre = mean(pair_pre, n_pair)
	local paired_mean_post = mean(pair_post, n_pair)
	local hake_gain = nil
	if paired_mean_pre ~= nil and #sub > 0 and paired_mean_pre < #sub then
		hake_gain = (paired_mean_post - paired_mean_pre) / (#sub - paired_mean_pre)
	end
	return {
		items = #sub, scope = scope,
		n_pre = n_pre, n_post = n_post, n_paired = n_pair,
		mean_pre = mean(sum_pre, n_pre), mean_post = mean(sum_post, n_post),
		paired_mean_pre = paired_mean_pre, paired_mean_post = paired_mean_post,
		hake_gain = hake_gain, mean_gain = hake_gain,
		n_gain = hake_gain ~= nil and n_pair or 0,
		mean_change = mean(sum_change, n_change), n_change = n_change,
	}
end

--- Escapes one CSV field (RFC 4180) and neutralizes spreadsheet formula prefixes
--- (=, +, -, @, tab, CR) on non-numeric values so exported CSVs are safe to open in
--- spreadsheet software without altering numeric columns.
function A.csv_field(v)
	if type(v) == "number" then return tostring(v) end
	local s = tostring(v == nil and "" or v)
	if s:find("^[=+@\t\r%-]") then s = "'" .. s end
	if s:find('[,"\r\n]') then s = '"' .. s:gsub('"', '""') .. '"' end
	return s
end

local function csv(rows)
	local out = {}
	for _, r in ipairs(rows) do
		local f = {}
		for i, v in ipairs(r) do f[i] = A.csv_field(v) end
		out[#out + 1] = table.concat(f, ",")
	end
	return table.concat(out, "\n") .. "\n"
end

local CSV_PHASES = {
	{ phase = "pre", scope = "full" },
	{ phase = "post", scope = "full" },
	{ phase = "pre_intro", scope = "intro" },
	{ phase = "post_intro", scope = "intro" },
}

--- One row per answer: participant, phase, item, tag, choice, correct, unix time, scope.
--- Intro ("pre_intro"/"post_intro", scope "intro") and full ("pre"/"post", scope "full")
--- responses are always tagged separately so they are never mixed in analysis.
function A.tests_csv(records, items)
	local rows = { { "participant", "phase", "item", "tag", "choice", "correct", "time", "scope" } }
	local ids = {}
	for _, rec in pairs(records) do ids[#ids + 1] = rec end
	table.sort(ids, function(a, b) return tostring(a.id) < tostring(b.id) end)
	for _, rec in ipairs(ids) do
		for _, spec in ipairs(CSV_PHASES) do
			local bucket = phase_bucket(rec, spec.phase)
			if bucket then
				for _, it in ipairs(items) do
					local a = bucket[it.id]
					if a then
						rows[#rows + 1] = { rec.id, spec.phase, it.id, it.tag, a.choice, a.correct and 1 or 0, a.t, spec.scope }
					end
				end
			end
		end
	end
	return csv(rows)
end

--- One row per prediction: participant, region, guess, actual, operations, correct, time.
function A.predictions_csv(records)
	local rows = { { "participant", "region", "guess", "actual", "operations", "correct", "time" } }
	local ids = {}
	for _, rec in pairs(records) do ids[#ids + 1] = rec end
	table.sort(ids, function(a, b) return tostring(a.id) < tostring(b.id) end)
	for _, rec in ipairs(ids) do
		for _, p in ipairs(rec.predictions or {}) do
			rows[#rows + 1] = { rec.id, p.region, p.guess, p.actual, p.operations, p.guess == p.actual and 1 or 0, p.t }
		end
	end
	return csv(rows)
end

--- One row per discovery: participant, discovery.
--- `discoveries_for` may be a function(player_key) -> { [id] = true } or a table keyed by player_key.
function A.discoveries_csv(records, discoveries_for)
	local list = {}
	for who, rec in pairs(records) do
		local disc = type(discoveries_for) == "function" and discoveries_for(who)
			or (type(discoveries_for) == "table" and discoveries_for[who]) or nil
		if type(disc) == "table" then
			for id, found in pairs(disc) do
				if found then list[#list + 1] = { rec.id, id } end
			end
		end
	end
	table.sort(list, function(a, b)
		local a1, b1 = tostring(a[1]), tostring(b[1])
		if a1 ~= b1 then return a1 < b1 end
		return tostring(a[2]) < tostring(b[2])
	end)
	local rows = { { "participant", "discovery" } }
	for _, entry in ipairs(list) do rows[#rows + 1] = entry end
	return csv(rows)
end

--- Answer options for "how many blocks?": the true count plus up to three plausible wrong ones,
-- including the group's number of operations when the block sits on a symmetry element.
function A.count_options(actual, operations)
	local set, list = {}, {}
	local function add(n)
		n = math.floor(n)
		if n >= 1 and not set[n] then
			set[n] = true
			list[#list + 1] = n
		end
	end
	add(actual)
	add(operations)
	add(actual * 2)
	if actual % 2 == 0 then add(actual / 2) end
	add(actual + 1)
	add(1)
	add(operations * 2)
	if operations % 2 == 0 then add(operations / 2) end
	add(actual + 2)
	add(actual + 3)
	local keep = { actual }
	for _, n in ipairs(list) do
		if n ~= actual and #keep < 4 then keep[#keep + 1] = n end
	end
	table.sort(keep)
	return keep
end

return A
