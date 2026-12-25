package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local A = require("assess")
local LM = require("learning")
local content = require("content")
local T = require("testlib")

print("assessment")

local items = content.assessment.items

T.run("every item has a correct option that is not 'I don't know yet'", function()
	local ids = {}
	for _, it in ipairs(items) do
		T.ok(not ids[it.id], "duplicate id " .. it.id)
		ids[it.id] = true
		T.ok(it.answer >= 0 and it.answer < #it.options - 1, it.id .. " answer index")
		T.eq(it.options[#it.options], "I don't know yet", it.id)
		T.ok(it.tag and #it.tag > 0, it.id .. " tag")
	end
end)

local function opt(id)
	for _, it in ipairs(items) do if it.id == id then return it.options[it.answer + 1] end end
end

T.run("answers that depend on symmetry facts agree with the engine", function()
	T.eq(opt("order4"), tostring(#S.point_group("4").group.ops))
	T.eq(opt("order6"), tostring(#S.point_group("6").group.ops))
	-- A block on a mirror plane is its own image.
	local r = S.region({ min = { 0, 1, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-x,y,z" } })
	T.eq(opt("on_element"), tostring(#S.images(r, 7, 3, 4)))
	-- Inversion: (2 east, 3 up) -> (2 west, 3 down).
	local v = S.apply(S.parse("-x,-y,-z"), { 2, 0, 3 })
	T.ok(v[1] == -2 and v[3] == -3 and opt("inversion") == "2 west and 3 down")
	-- Two perpendicular mirrors contain a 2-fold axis, but no 4-fold axis and no inversion.
	local mm2 = S.point_group("mm2").group
	T.ok(S.contains(mm2, S.parse("-x,-y,z")) and not S.signature(mm2)["4"] and not S.signature(mm2)["-1"])
	T.eq(opt("combine_mm"), "A half turn about the line where the mirrors meet")
	-- -4 does not contain a 4-fold rotation.
	T.ok(not S.signature(S.point_group("-4").group)["4"] and opt("rotoinversion") == "No")
	-- No crystallographic point group has a 5-fold operation: all 32 have kinds 1, 2, 3, 4, 6 only.
	for _, e in ipairs(S.catalog) do
		for k in pairs(S.signature(e.group)) do T.ok(k ~= "?", e.symbol) end
	end
	T.eq(opt("restriction"), "No")
end)

T.run("records score, complete and compute normalized gain", function()
	local rec = A.new("abc")
	for _, it in ipairs(items) do A.answer(rec, "pre", items, it.id, (it.id == "order4") and it.answer or #it.options - 1, 1) end
	T.ok(A.complete(rec, "pre", items))
	T.eq(select(1, A.score(rec, "pre", items)), 1)
	for _, it in ipairs(items) do A.answer(rec, "post", items, it.id, it.answer, 2) end
	T.eq(select(1, A.score(rec, "post", items)), #items)
	T.eq(A.gain(1, #items, #items), 1)
	T.eq(A.gain(#items, #items, #items), nil)
	local s = A.summary({ rec }, items)
	T.eq(s.n_paired, 1)
	T.eq(s.mean_gain, 1)
end)

T.run("exports contain anonymous ids only and escape commas", function()
	local rec = A.new("p01")
	A.answer(rec, "pre", items, items[1].id, 0, 5)
	A.record_prediction(rec, "mirror_plaza", 2, 2, 2, 6)
	local csv = A.tests_csv({ alice = rec }, items)
	T.ok(not csv:find("alice"), "name leaked")
	T.ok(csv:find("p01,pre," .. items[1].id, 1, true))
	T.ok(A.predictions_csv({ rec }):find("p01,mirror_plaza,2,2,2,1,6", 1, true))
	T.ok(A.tests_csv({ rec }, { { id = "x", tag = "a,b", options = { "1", "I don't know" }, answer = 0 } }) ~= nil)
end)

T.run("count options include the true count and the number of operations", function()
	local o = A.count_options(4, 8)
	local has4, has8 = false, false
	for _, n in ipairs(o) do has4, has8 = has4 or n == 4, has8 or n == 8 end
	T.ok(has4 and has8 and #o == 4)
	T.eq(A.count_options(1, 2)[1], 1)
	-- Uniformly 4 distinct sorted options across all world orders and special-position counts (including actual == 1).
	for _, ops in ipairs({ 1, 2, 3, 4, 6, 8, 12, 24, 48 }) do
		for actual = 1, ops do
			if ops % actual == 0 then
				local opts = A.count_options(actual, ops)
				T.eq(#opts, 4, string.format("count_options(%d,%d) length == 4", actual, ops))
				local has_actual, has_ops = false, false
				for i, v in ipairs(opts) do
					T.ok(v >= 1, "positive option")
					if i > 1 then T.ok(opts[i - 1] < v, string.format("strictly sorted (%d,%d)", actual, ops)) end
					if v == actual then has_actual = true end
					if v == ops then has_ops = true end
				end
				T.ok(has_actual and has_ops, string.format("contains actual=%d and ops=%d", actual, ops))
			end
		end
	end
end)

T.run("A.answer rejects out-of-range, non-integer, and unknown inputs cleanly", function()
	local rec = A.new("val1")
	local it = items[1]
	T.eq(A.answer(rec, "pre", items, it.id, -1, 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, #it.options, 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, 99, 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, 1.5, 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, "0", 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, 0 / 0, 1), false)
	T.eq(A.answer(rec, "pre", items, it.id, math.huge, 1), false)
	T.eq(A.answer(rec, "bogus", items, it.id, 0, 1), false)
	T.eq(A.answer(rec, "pre", items, "no_such_item", 0, 1), false)
	T.eq(rec.pre[it.id], nil, "rejected answers must not corrupt record")
	T.eq(A.answer(rec, "pre", items, it.id, #it.options - 1, 1), true)
	T.eq(rec.pre[it.id].choice, #it.options - 1)
end)

T.run("A.summary computes Hake (1998) class-average gain and Marx & Cummings (2007) change", function()
	local function make_student(id, pre_n, post_n)
		local r = A.new(id)
		for i, it in ipairs(items) do
			A.answer(r, "pre", items, it.id, i <= pre_n and it.answer or (#it.options - 1), 1)
			A.answer(r, "post", items, it.id, i <= post_n and it.answer or (#it.options - 1), 2)
		end
		return r
	end
	-- 9 students improve 4 -> 8/11 and 1 student regresses 10 -> 4/11.
	-- Hake class <g> = (7.6 - 4.6) / (11 - 4.6) = 3.0 / 6.4 = 0.46875.
	local recs = {}
	for i = 1, 9 do recs["s" .. i] = make_student("s" .. i, 4, 8) end
	recs.reg = make_student("reg", 10, 4)
	local s = A.summary(recs, items)
	T.eq(s.n_paired, 10)
	T.eq(s.n_gain, 10)
	T.ok(math.abs(s.hake_gain - (3.0 / 6.4)) < 1e-9, tostring(s.hake_gain))
	T.eq(s.mean_gain, s.hake_gain)
	-- Marx & Cummings individual c: 9 * (4/7) + 1 * (-6/10) averaged over 10.
	local expect_c = (9 * (4 / 7) + (-6 / 10)) / 10
	T.eq(s.n_change, 10)
	T.ok(math.abs(s.mean_change - expect_c) < 1e-9, tostring(s.mean_change))

	-- A student at ceiling on pre who regresses (11 -> 8) is included in Hake <g> and in c.
	local mix = { a = make_student("a", 11, 8), b = make_student("b", 5, 5) }
	local sm = A.summary(mix, items)
	T.eq(sm.n_paired, 2)
	T.ok(math.abs(sm.hake_gain - ((6.5 - 8) / (11 - 8))) < 1e-9, tostring(sm.hake_gain))
	T.ok(math.abs(A.normalized_change(11, 8, 11) - (-3 / 11)) < 1e-9)
	T.eq(A.normalized_change(5, 5, 11), 0)
	T.eq(A.normalized_change(0, 0, 11), nil)
	T.eq(A.normalized_change(11, 11, 11), nil)
	T.eq(A.normalized_change(0, 11, 11), 1)
	T.eq(A.normalized_change(11, 0, 11), -1)

	-- All paired students at ceiling on pre -> Hake <g> undefined (nil).
	local ceil_s = A.summary({ a = make_student("a", 11, 11) }, items)
	T.eq(ceil_s.hake_gain, nil)
	T.eq(ceil_s.n_gain, 0)
	T.eq(ceil_s.mean_change, nil)
	T.eq(ceil_s.n_change, 0)
end)

T.run("intro scope aligns with the 45-minute lesson and never mixes with full CSV rows", function()
	local intro = A.items_for(items, "intro")
	T.eq(#intro, 5)
	T.eq(A.items_for(items, "unknown"), nil)

	-- Student A takes intro pre + intro post.
	local ra = A.new("pa")
	for _, it in ipairs(intro) do
		T.ok(A.answer(ra, "pre_intro", intro, it.id, #it.options - 1, 10))
		T.ok(A.answer(ra, "post_intro", intro, it.id, it.answer, 20))
	end
	-- Student B takes full pre + full post (must not pollute intro summary).
	local rb = A.new("pb")
	for _, it in ipairs(items) do
		T.ok(A.answer(rb, "pre", items, it.id, #it.options - 1, 10))
		T.ok(A.answer(rb, "post", items, it.id, it.answer, 20))
	end
	-- Student C takes full pre at join, then takes intro post at end of 45-min lesson.
	local rc = A.new("pc")
	for _, it in ipairs(items) do T.ok(A.answer(rc, "pre", items, it.id, #it.options - 1, 10)) end
	for _, it in ipairs(intro) do T.ok(A.answer(rc, "post_intro", intro, it.id, it.answer, 25)) end

	local s_full = A.summary({ a = ra, b = rb, c = rc }, items, "full")
	T.eq(s_full.items, #items)
	T.eq(s_full.n_pre, 2)
	T.eq(s_full.n_post, 1)
	T.eq(s_full.n_paired, 1)

	local s_intro = A.summary({ a = ra, b = rb, c = rc }, items, "intro")
	T.eq(s_intro.items, 5)
	T.eq(s_intro.n_pre, 2)
	T.eq(s_intro.n_post, 2)
	T.eq(s_intro.n_paired, 2)
	T.eq(s_intro.hake_gain, 1)

	local csv = A.tests_csv({ a = ra, b = rb }, items)
	T.ok(csv:find("pa,pre_intro,order4,", 1, true) ~= nil and csv:find(",10,intro\n", 1, true) ~= nil)
	T.ok(csv:find("pa,post_intro,order4,", 1, true) ~= nil and csv:find(",20,intro\n", 1, true) ~= nil)
	T.ok(csv:find("pb,pre,order4,", 1, true) ~= nil and csv:find(",10,full\n", 1, true) ~= nil)
	T.ok(csv:find("pb,post,order4,", 1, true) ~= nil and csv:find(",20,full\n", 1, true) ~= nil)
end)

T.run("CSV escaping neutralizes formula prefixes, quotes CR, and routes discoveries safely", function()
	T.eq(A.csv_field(-4), "-4", "negative numbers stay numeric")
	T.eq(A.csv_field("=SUM(A1:A2)"), "'=SUM(A1:A2)")
	T.eq(A.csv_field("+cmd"), "'+cmd")
	T.eq(A.csv_field("-2+3"), "'-2+3")
	T.eq(A.csv_field("@foo"), "'@foo")
	T.eq(A.csv_field("\tbad"), "'\tbad")
	T.eq(A.csv_field("a\rb"), '"a\rb"')
	T.eq(A.csv_field("\r=1"), '"\'\r=1"')
	T.eq(A.csv_field('x,"y"'), '"x,""y"""')

	local recs = { alice = A.new("p01"), bob = A.new("=p02") }
	local disc_csv = A.discoveries_csv(recs, {
		alice = { copper = true, ["=evil,1\r2"] = true },
		bob = { diamond = true },
	})
	T.ok(not disc_csv:find("alice", 1, true) and not disc_csv:find("bob", 1, true))
	T.ok(disc_csv:find("'=p02,diamond\n", 1, true) ~= nil, disc_csv)
	T.ok(disc_csv:find('p01,"\'=evil,1\r2"\n', 1, true) ~= nil, disc_csv)
	T.ok(disc_csv:find("p01,copper\n", 1, true) ~= nil, disc_csv)
end)

T.run("learning state transitions enforce pretest/posttest guards, settings, and input validation", function()
	local intro = A.items_for(items, "intro")
	local rec = A.new("u1")

	-- Pre-test allowed at tier 0, blocked once tier > 0, rejects unknown scope.
	T.eq(LM.can_pretest(rec, items, 0, "").ok, true)
	T.eq(LM.can_pretest(rec, items, 1, "").ok, false)
	T.eq(LM.can_pretest(rec, items, 0, "bogus").ok, false)

	-- Post-test requires pre-test and tier threshold (full: max_tier; intro: tier >= 1).
	T.eq(LM.can_posttest(rec, items, 4, 4, "full").ok, false)
	T.eq(LM.can_posttest(rec, items, 1, 4, "intro").ok, false)

	-- Automatic offers respect crystalminer.pretest = false for BOTH pre and post.
	T.eq(LM.should_offer_pretest(rec, items, 0, false, false, "full"), false)
	T.eq(LM.should_offer_pretest(rec, items, 0, false, true, "full"), true)
	-- Without completed pre-test, automatic post-test is never offered.
	T.eq(LM.should_offer_posttest(rec, items, 4, 4, false, true, "full"), false)

	-- Complete full pre-test via step_test_fields and verify invalid choice rejection.
	local st = { phase = "pre", scope = "full", intro = true }
	local step = LM.step_test_fields(st, rec, items, { start = "Start" }, 100)
	T.eq(step.action, "show_item")
	T.eq(step.item.id, items[1].id)
	T.eq(LM.step_test_fields(st, rec, items, { opt_99 = "x" }, 101).action, "invalid")
	T.eq(rec.pre[items[1].id], nil)
	for i, it in ipairs(items) do
		step = LM.step_test_fields(st, rec, items, { ["opt_" .. it.answer] = "x" }, 100 + i)
		if i < #items then T.eq(step.action, "show_item") else T.eq(step.action, "complete") end
	end
	T.eq(step.score, #items)
	T.eq(LM.can_pretest(rec, items, 0, "full").already_done, true)

	-- Full post-test blocked at tier 0 and tier 1, allowed at tier 4; intro post-test blocked at tier 0, allowed at tier 1.
	T.eq(LM.can_posttest(rec, items, 0, 4, "full").ok, false)
	T.eq(LM.can_posttest(rec, items, 1, 4, "full").ok, false)
	T.eq(LM.can_posttest(rec, items, 4, 4, "full").ok, true)
	T.eq(LM.can_posttest(rec, items, 0, 4, "intro").ok, false)
	T.eq(LM.can_posttest(rec, items, 1, 4, "intro").ok, true)

	-- Automatic post-test respects enabled flag and trigger tier.
	T.eq(LM.should_offer_posttest(rec, items, 4, 4, false, false, "full"), false)
	T.eq(LM.should_offer_posttest(rec, items, 4, 4, false, true, "full"), true)
	T.eq(LM.should_offer_posttest(rec, items, 4, 4, true, true, "full"), false)
	T.eq(LM.should_offer_posttest(rec, items, 1, 4, false, true, "intro"), false)
	T.eq(LM.should_offer_posttest(rec, items, 2, 4, false, true, "intro"), true)

	-- Predict-count validation rejects spoofed options not in pd.options.
	local pd = { options = { 1, 2, 4, 8 } }
	T.eq(LM.step_predict_fields(pd, { n_999 = "999" }).action, "invalid")
	local ok_pred = LM.step_predict_fields(pd, { n_4 = "4" })
	T.eq(ok_pred.action, "submit")
	T.eq(ok_pred.guess, 4)
	local esc_pred = LM.step_predict_fields(pd, { quit = "true" })
	T.eq(esc_pred.action, "dismiss")
	T.eq(esc_pred.guess, nil)
	local spoof_quit = LM.step_predict_fields(pd, { n_999 = "999", quit = "true" })
	T.eq(spoof_quit.action, "dismiss")
	T.eq(spoof_quit.guess, nil)

	-- Export tag validation and unique participant id collision avoidance.
	T.eq(LM.validate_export_tag(""), "")
	T.eq(LM.validate_export_tag("pilot_2026-a"), "pilot_2026-a")
	T.eq(LM.validate_export_tag("../escape"), nil)
	T.eq(LM.validate_export_tag("bad tag"), nil)
	T.eq(LM.export_filenames("p1").tests, "crystalminer_tests_p1.csv")
	local seq = { 1, 2, 1, 2, 3, 4 }
	local idx = 0
	local uid = LM.new_unique_id({ ["00010002"] = true }, function()
		idx = idx + 1
		return seq[idx] or 9
	end)
	T.eq(uid, "00030004")
	T.eq(#intro, 5)
end)

T.run("F01: incomplete full pre-tests do not qualify as introductory baselines", function()
	local intro = A.items_for(items, "intro")
	local function make_full_pre(id, n)
		local r = A.new(id)
		for i = 1, n do
			A.answer(r, "pre", items, items[i].id, items[i].answer, i)
		end
		return r
	end

	-- 5 of 11 full pre-test items answered (the 5 intro items, but full pre is incomplete):
	-- must be rejected for intro post-test and excluded from intro n_paired.
	local r5 = make_full_pre("p5", 5)
	T.eq(A.complete(r5, "pre", items), false)
	T.eq(A.intro_baseline_phase(r5, items), nil)
	local has5, phase5 = A.has_pre(r5, items, "intro")
	T.eq(has5, false)
	T.eq(phase5, nil)
	T.eq(LM.can_posttest(r5, items, 1, 4, "intro").ok, false)
	T.eq(LM.should_offer_posttest(r5, items, 2, 4, false, true, "intro"), false)
	for _, it in ipairs(intro) do
		T.ok(A.answer(r5, "post_intro", intro, it.id, it.answer, 20))
	end
	local s5 = A.summary({ r5 = r5 }, items, "intro")
	T.eq(s5.n_pre, 0)
	T.eq(s5.n_post, 1)
	T.eq(s5.n_paired, 0)

	-- 10 of 11 full pre-test items answered: still incomplete, must still be rejected.
	local r10 = make_full_pre("p10", 10)
	T.eq(A.complete(r10, "pre", items), false)
	T.eq(A.intro_baseline_phase(r10, items), nil)
	T.eq(LM.can_posttest(r10, items, 1, 4, "intro").ok, false)
	for _, it in ipairs(intro) do A.answer(r10, "post_intro", intro, it.id, it.answer, 20) end
	T.eq(A.summary({ r10 = r10 }, items, "intro").n_paired, 0)

	-- All 11 of 11 full pre-test items answered: eligible baseline for intro post-test.
	local r11 = make_full_pre("p11", 11)
	T.eq(A.complete(r11, "pre", items), true)
	T.eq(A.intro_baseline_phase(r11, items), "pre")
	local has11, phase11 = A.has_pre(r11, items, "intro")
	T.eq(has11, true)
	T.eq(phase11, "pre")
	T.eq(LM.can_posttest(r11, items, 1, 4, "intro").ok, true)
	T.eq(LM.should_offer_posttest(r11, items, 2, 4, false, true, "intro"), true)
	-- Step through post_intro via step_test_fields and confirm pre_score uses full pre's 5 intro items.
	local r11_step = A.new("p11s")
	for i, it in ipairs(items) do
		local ch = (i <= 3) and it.answer or (#it.options - 1) -- 3/5 correct on intro subset
		A.answer(r11_step, "pre", items, it.id, ch, i)
	end
	local st = { phase = "post_intro", scope = "intro", intro = true }
	LM.step_test_fields(st, r11_step, items, { start = "Start" }, 50)
	local done_step
	for i, it in ipairs(intro) do
		done_step = LM.step_test_fields(st, r11_step, items, { ["opt_" .. it.answer] = "x" }, 50 + i)
	end
	T.eq(done_step.action, "complete")
	T.eq(done_step.has_pre, true)
	T.eq(done_step.pre_phase, "pre")
	T.eq(done_step.pre_score, 3)
	T.eq(done_step.score, 5)
	for _, it in ipairs(intro) do A.answer(r11, "post_intro", intro, it.id, it.answer, 20) end
	local s11 = A.summary({ r11 = r11 }, items, "intro")
	T.eq(s11.n_pre, 1)
	T.eq(s11.n_post, 1)
	T.eq(s11.n_paired, 1)

	-- Complete 5/5 pre_intro is accepted; partial 4/5 pre_intro is rejected.
	local ri_part = A.new("pi4")
	for i = 1, 4 do A.answer(ri_part, "pre_intro", intro, intro[i].id, intro[i].answer, i) end
	T.eq(A.intro_baseline_phase(ri_part, items), nil)
	T.eq(LM.can_posttest(ri_part, items, 1, 4, "intro").ok, false)
	for _, it in ipairs(intro) do A.answer(ri_part, "post_intro", intro, it.id, it.answer, 20) end
	T.eq(A.summary({ rp = ri_part }, items, "intro").n_paired, 0)

	local ri_full = A.new("pi5")
	for i = 1, 5 do A.answer(ri_full, "pre_intro", intro, intro[i].id, intro[i].answer, i) end
	T.eq(A.intro_baseline_phase(ri_full, items), "pre_intro")
	T.eq(LM.can_posttest(ri_full, items, 1, 4, "intro").ok, true)
	-- When both pre_intro and full pre are complete, pre_intro takes precedence.
	for i, it in ipairs(items) do A.answer(ri_full, "pre", items, it.id, #it.options - 1, i) end
	T.eq(A.intro_baseline_phase(ri_full, items), "pre_intro")
end)

T.run("F03: class dashboard cells show simultaneous full and intro results without concealment", function()
	local intro = A.items_for(items, "intro")
	local function fill_phase(rec, phase, list, n_correct)
		for i, it in ipairs(list) do
			A.answer(rec, phase, list, it.id, i <= n_correct and it.answer or (#it.options - 1), i)
		end
	end

	-- Scope normalization and formspec button mapping.
	T.eq(LM.normalize_class_scope(""), "all")
	T.eq(LM.normalize_class_scope(nil), "all")
	T.eq(LM.normalize_class_scope("  ALL "), "all")
	T.eq(LM.normalize_class_scope("Full"), "full")
	T.eq(LM.normalize_class_scope("intro"), "intro")
	T.eq(LM.normalize_class_scope("bogus"), nil)
	T.eq(LM.class_scope_from_fields({ scope_all = "All" }), "all")
	T.eq(LM.class_scope_from_fields({ scope_full = "Full (11)" }), "full")
	T.eq(LM.class_scope_from_fields({ scope_intro = "Intro (5)" }), "intro")
	T.eq(LM.class_scope_from_fields({ quit = "true" }), nil)

	-- Learner with BOTH full (8/11 -> 10/11) and intro (4/5 -> 5/5).
	local both = A.new("both")
	fill_phase(both, "pre", items, 8)
	fill_phase(both, "post", items, 10)
	fill_phase(both, "pre_intro", intro, 4)
	fill_phase(both, "post_intro", intro, 5)
	local pre_all, post_all = LM.format_dashboard_cells(both, items, "all")
	T.eq(pre_all, "8/11 | 4/5i")
	T.eq(post_all, "10/11 | 5/5i")
	local pre_f, post_f = LM.format_dashboard_cells(both, items, "full")
	T.eq(pre_f, "8/11")
	T.eq(post_f, "10/11")
	local pre_i, post_i = LM.format_dashboard_cells(both, items, "intro")
	T.eq(pre_i, "4/5")
	T.eq(post_i, "5/5")

	-- Learner with complete full pre (3/5 correct on intro subset, 7/11 total) + intro post (5/5).
	local cross = A.new("cross")
	for i, it in ipairs(items) do
		local ok = (i <= 3) or (i >= 6 and i <= 9) -- 3 in intro (1..5), 4 in remaining (6..11) => 7/11
		A.answer(cross, "pre", items, it.id, ok and it.answer or (#it.options - 1), i)
	end
	fill_phase(cross, "post_intro", intro, 5)
	local c_pre_i, c_post_i = LM.format_dashboard_cells(cross, items, "intro")
	T.eq(c_pre_i, "3/5 (from full)")
	T.eq(c_post_i, "5/5")
	local c_pre_a, c_post_a = LM.format_dashboard_cells(cross, items, "all")
	T.eq(c_pre_a, "7/11")
	T.eq(c_post_a, "5/5i")
	local c_pre_f, c_post_f = LM.format_dashboard_cells(cross, items, "full")
	T.eq(c_pre_f, "7/11")
	T.eq(c_post_f, "")

	-- Learner with incomplete 5/11 full pre + intro post: intro baseline stays blank (F01 consistency).
	local inc = A.new("inc")
	for i = 1, 5 do A.answer(inc, "pre", items, items[i].id, items[i].answer, i) end
	fill_phase(inc, "post_intro", intro, 4)
	local i_pre_i, i_post_i = LM.format_dashboard_cells(inc, items, "intro")
	T.eq(i_pre_i, "")
	T.eq(i_post_i, "4/5")

	-- Full-only learner must not pollute intro view; intro-only learner must not appear in full view.
	local full_only = A.new("fo")
	fill_phase(full_only, "pre", items, 6)
	fill_phase(full_only, "post", items, 9)
	local fo_pi, fo_qi = LM.format_dashboard_cells(full_only, items, "intro")
	T.eq(fo_pi, "")
	T.eq(fo_qi, "")

	local intro_only = A.new("io")
	fill_phase(intro_only, "pre_intro", intro, 2)
	fill_phase(intro_only, "post_intro", intro, 4)
	local io_pf, io_qf = LM.format_dashboard_cells(intro_only, items, "full")
	T.eq(io_pf, "")
	T.eq(io_qf, "")
	local io_pa, io_qa = LM.format_dashboard_cells(intro_only, items, "all")
	T.eq(io_pa, "2/5i")
	T.eq(io_qa, "4/5i")

	local nil_p, nil_q = LM.format_dashboard_cells(nil, items, "all")
	T.eq(nil_p, "")
	T.eq(nil_q, "")
end)

T.run("F05: automatic post-test retries while busy and presents exactly once when free", function()
	local rec = A.new("f05")
	for i, it in ipairs(items) do A.answer(rec, "pre", items, it.id, it.answer, i) end

	local state = LM.new_posttest_state()
	local presentations = 0

	-- 1. Learner reaches triggering tier (tier 4 of 4): scheduled, NOT yet marked offered.
	local due, phase, scope = LM.schedule_posttest(state, "alice", rec, items, 4, 4, true, "full")
	T.eq(due, true)
	T.eq(phase, "post")
	T.eq(scope, "full")
	T.eq(state.scheduled.alice, "post")
	T.eq(state.offered.alice, nil)

	-- Duplicate levelling while timer is pending must not queue a second timer.
	T.eq(LM.schedule_posttest(state, "alice", rec, items, 4, 4, true, "full"), false)

	-- 2. Delayed callback fires while another assessment (testing[name]) is active -> retry.
	local act1 = LM.step_posttest_offer(state, "alice", phase, scope, rec, items, {
		online = true, enabled = true, testing = true, window_open = false,
	})
	T.eq(act1, "retry")
	T.eq(state.scheduled.alice, "post")
	T.eq(state.offered.alice, nil)

	-- 3. Next callback fires while another crystalminer window (e.g. guide/quiz) is open -> retry.
	local act2 = LM.step_posttest_offer(state, "alice", phase, scope, rec, items, {
		online = true, enabled = true, testing = false, window_open = true,
	})
	T.eq(act2, "retry")
	T.eq(state.scheduled.alice, "post")
	T.eq(state.offered.alice, nil)

	-- 4. Learner closes interface and returns to gameplay -> presented exactly once.
	local act3 = LM.step_posttest_offer(state, "alice", phase, scope, rec, items, {
		online = true, enabled = true, testing = false, window_open = false,
	})
	T.eq(act3, "present")
	if act3 == "present" then presentations = presentations + 1 end
	T.eq(presentations, 1)
	T.eq(state.scheduled.alice, nil)
	T.eq(state.offered.alice, "post")

	-- 5. Subsequent callbacks or levelling events never present or reschedule a second time.
	local act4 = LM.step_posttest_offer(state, "alice", phase, scope, rec, items, {
		online = true, enabled = true, testing = false, window_open = false,
	})
	T.eq(act4, "cancel")
	T.eq(LM.schedule_posttest(state, "alice", rec, items, 4, 4, true, "full"), false)
	T.eq(presentations, 1)

	-- 6. Disconnect / leaveplayer cancels stale timers cleanly even if player reconnects.
	local state2 = LM.new_posttest_state()
	local due2, p2, sc2 = LM.schedule_posttest(state2, "bob", rec, items, 2, 4, true, "intro")
	T.eq(due2, true)
	T.eq(p2, "post_intro")
	state2.scheduled.bob = nil -- simulated leaveplayer cleanup
	T.eq(LM.step_posttest_offer(state2, "bob", p2, sc2, rec, items, {
		online = true, enabled = true, testing = false, window_open = false,
	}), "cancel")
	T.eq(state2.offered.bob, nil)

	-- 7. Disabling assessment or completing post-test manually cancels pending timer cleanly.
	local due3, p3, sc3 = LM.schedule_posttest(state2, "bob", rec, items, 2, 4, true, "intro")
	T.eq(due3, true)
	T.eq(LM.step_posttest_offer(state2, "bob", p3, sc3, rec, items, {
		online = true, enabled = false, testing = false, window_open = false,
	}), "cancel")
	T.eq(state2.scheduled.bob, nil)
	T.eq(state2.offered.bob, nil)

	-- 8. Offline callback cancels and clears pending schedule.
	local due4, p4, sc4 = LM.schedule_posttest(state2, "bob", rec, items, 2, 4, true, "intro")
	T.eq(due4, true)
	T.eq(LM.step_posttest_offer(state2, "bob", p4, sc4, rec, items, {
		online = false, enabled = true, testing = false, window_open = false,
	}), "cancel")
	T.eq(state2.scheduled.bob, nil)
end)

local function with_learning_env(fn)
	local L = require("lessons")
	local saved_core = rawget(_G, "core")
	local saved_cm = rawget(_G, "crystalminer")
	local saved_pcg = rawget(_G, "PcgRandom")

	local settings = { ["crystalminer.pretest"] = true, ["crystalminer.assessment_scope"] = "full" }
	local store_map = {}
	local storage = {
		get_string = function(_, k) return store_map[k] or "" end,
		set_string = function(_, k, v) store_map[k] = v end,
		to_table = function() return { fields = store_map } end,
	}
	local players = {}
	local privs = { teacher_a = { teacher = true }, student_a = { interact = true } }
	local progress_map = {}
	local open_win = {}
	local timers = {}
	local forms = {}
	local form_history = {}
	local recv_cbs = {}
	local leave_cbs = {}
	local cmds = { class = { privs = { teacher = true } } }
	local chats = {}
	local us_clock = 1000
	local seq_id = 0

	local function make_player(who)
		local p = { get_player_name = function() return who end }
		players[who] = p
		return p
	end
	local function get_prog(who)
		if not progress_map[who] then
			progress_map[who] = { tier = 0, answered = {}, discoveries = {} }
		end
		return progress_map[who]
	end

	local fake_core = {
		get_modpath = function() return "mods/crystalminer" end,
		get_us_time = function() us_clock = us_clock + 13; return us_clock end,
		settings = {
			get = function(_, k) local v = settings[k]; return v ~= nil and tostring(v) or nil end,
			get_bool = function(_, k, def) if settings[k] == nil then return def end return settings[k] == true end,
		},
		serialize = function(v)
			if type(v) == "table" then return "return {}" end
			return "return " .. tostring(v)
		end,
		deserialize = function() return nil end,
		formspec_escape = function(s) return tostring(s):gsub("([\\,%[%];])", "\\%1") end,
		get_player_by_name = function(who) return players[who] end,
		check_player_privs = function(who, req)
			local p = privs[who] or {}
			for k, v in pairs(req) do if v and not p[k] then return false end end
			return true
		end,
		show_formspec = function(who, formname, fs)
			forms[who] = { name = formname, fs = fs }
			form_history[#form_history + 1] = { who = who, name = formname, fs = fs }
		end,
		close_formspec = function(who, formname)
			if forms[who] and (formname == "" or forms[who].name == formname) then forms[who] = nil end
		end,
		after = function(delay, cb, ...)
			local args = { ... }
			local n = select("#", ...)
			timers[#timers + 1] = { delay = delay, cb = cb, args = args, n = n }
		end,
		register_on_player_receive_fields = function(cb) recv_cbs[#recv_cbs + 1] = cb end,
		register_on_leaveplayer = function(cb) leave_cbs[#leave_cbs + 1] = cb end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		override_chatcommand = function(name, def)
			cmds[name] = cmds[name] or {}
			for k, v in pairs(def) do cmds[name][k] = v end
		end,
		get_node = function() return { name = "air" } end,
		set_node = function() end,
		colorize = function(_, s) return s end,
		get_worldpath = function() return "/tmp" end,
	}
	local fake_cm = {
		S = S, L = L, content = content,
		say = function(who, msg) chats[#chats + 1] = { who = who, msg = msg } end,
		progress = get_prog,
		save_progress = function() end,
		window_open = function(who) return open_win[who] end,
		class_rows = function()
			local rows = {}
			for who, p in pairs(progress_map) do
				rows[#rows + 1] = { name = who, tier = p.tier, answered = 0, online = players[who] ~= nil }
			end
			table.sort(rows, function(a, b) return a.name < b.name end)
			return rows
		end,
		on_join = {}, on_levelled = {}, on_place = {},
	}
	local fake_pcg = function()
		return { next = function(_, lo, hi) seq_id = seq_id + 1; return lo + (seq_id % (hi - lo + 1)) end }
	end

	rawset(_G, "core", fake_core)
	rawset(_G, "crystalminer", fake_cm)
	rawset(_G, "PcgRandom", fake_pcg)
	assert(loadfile("mods/crystalminer/learning.lua"))({ storage = storage })

	local function submit(player_obj, formname, fields)
		for i = #recv_cbs, 1, -1 do
			if recv_cbs[i](player_obj, formname, fields) then return true end
		end
		return false
	end
	local env = {
		cm = fake_cm, cmds = cmds, settings = settings, players = players, privs = privs,
		open_win = open_win, timers = timers, forms = forms, form_history = form_history,
		leave_cbs = leave_cbs, chats = chats, make_player = make_player, get_prog = get_prog,
		submit = submit,
	}
	local ok, err = pcall(fn, env)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "PcgRandom", saved_pcg)
	if not ok then error(err) end
end

T.run("F03 & F05 runtime: /class scope switching, teacher privilege gate, and post-test retry lifecycle", function()
	with_learning_env(function(env)
		local intro = A.items_for(items, "intro")
		local teacher = env.make_player("teacher_a")
		local student = env.make_player("student_a")

		-- Seed simultaneous full + intro record on student_a.
		env.get_prog("student_a").tier = 4
		local rec = env.cm.record("student_a")
		for i, it in ipairs(items) do
			A.answer(rec, "pre", items, it.id, i <= 8 and it.answer or (#it.options - 1), i)
			A.answer(rec, "post", items, it.id, i <= 10 and it.answer or (#it.options - 1), 10 + i)
		end
		for i, it in ipairs(intro) do
			A.answer(rec, "pre_intro", intro, it.id, i <= 4 and it.answer or (#it.options - 1), 30 + i)
			A.answer(rec, "post_intro", intro, it.id, it.answer, 40 + i)
		end

		-- /class defaults to "all", displays BOTH full and intro, and rejects invalid scope.
		T.eq(env.cmds.class.privs.teacher, true)
		T.eq(env.cmds.class.func("teacher_a", "invalid"), false)
		T.eq(env.cmds.class.func("teacher_a", ""), true)
		local fs_all = env.forms.teacher_a.fs
		T.ok(fs_all:find("8/11 | 4/5i", 1, true) ~= nil, "all view shows both pre scores")
		T.ok(fs_all:find("10/11 | 5/5i", 1, true) ~= nil, "all view shows both post scores")
		T.ok(fs_all:find("scope_all", 1, true) ~= nil and fs_all:find("scope_full", 1, true) ~= nil
			and fs_all:find("scope_intro", 1, true) ~= nil, "scope selector buttons present")

		-- Non-teacher spoofing crystalminer:class receive_fields must NOT receive a dashboard.
		env.forms.student_a = nil
		env.submit(student, "crystalminer:class", { scope_intro = "Intro (5)" })
		T.eq(env.forms.student_a, nil)

		-- Teacher clicking scope buttons switches cleanly between Intro (5) and Full (11).
		env.submit(teacher, "crystalminer:class", { scope_intro = "Intro (5)" })
		local fs_intro = env.forms.teacher_a.fs
		T.ok(fs_intro:find("Intro (5)", 1, true) ~= nil and fs_intro:find("4/5", 1, true) ~= nil
			and fs_intro:find("8/11", 1, true) == nil, "intro view scopes to 5-item results")

		env.submit(teacher, "crystalminer:class", { scope_full = "Full (11)" })
		local fs_full = env.forms.teacher_a.fs
		T.ok(fs_full:find("Full (11)", 1, true) ~= nil and fs_full:find("8/11", 1, true) ~= nil
			and fs_full:find("4/5i", 1, true) == nil, "full view scopes to 11-item results")

		-- F05 full runtime sequence on learner_b:
		-- completes full pre -> reaches max tier -> another assessment (testing[name]) is active when
		-- delayed callback fires -> closes assessment -> another window is open -> closes window ->
		-- next callback presents post-test EXACTLY ONCE.
		local learner_b = env.make_player("learner_b")
		env.get_prog("learner_b").tier = 4
		local rec_b = env.cm.record("learner_b")
		for i, it in ipairs(items) do A.answer(rec_b, "pre", items, it.id, it.answer, i) end

		-- Fire on_levelled: queues 4s timer, sets scheduled (NOT offered).
		for _, cb in ipairs(env.cm.on_levelled) do cb("learner_b") end
		T.eq(#env.timers, 1)
		T.eq(env.timers[1].delay, 4)
		T.eq(env.cm.posttest_state.scheduled.learner_b, "post")
		T.eq(env.cm.posttest_state.offered.learner_b, nil)

		-- Learner opens another assessment (intro post-test), so testing["learner_b"] is active.
		env.cm.offer_test("learner_b", "post_intro", "intro")
		local test_shows_before = 0
		for _, h in ipairs(env.form_history) do
			if h.who == "learner_b" and h.name == "crystalminer:test" then test_shows_before = test_shows_before + 1 end
		end
		T.eq(test_shows_before, 1)

		-- Delayed 4s timer fires while testing["learner_b"] is active -> must reschedule (2s), not drop!
		local t1 = table.remove(env.timers, 1)
		t1.cb(unpack(t1.args, 1, t1.n))
		T.eq(#env.timers, 1)
		T.eq(env.timers[1].delay, 2)
		T.eq(env.cm.posttest_state.scheduled.learner_b, "post")
		T.eq(env.cm.posttest_state.offered.learner_b, nil)

		-- Learner dismisses the other assessment, but opens a guide window (window_open is truthy).
		env.submit(learner_b, "crystalminer:test", { later = "Not now" })
		env.open_win.learner_b = "crystalminer:guide"
		local t2 = table.remove(env.timers, 1)
		t2.cb(unpack(t2.args, 1, t2.n))
		T.eq(#env.timers, 1)
		T.eq(env.timers[1].delay, 2)
		T.eq(env.cm.posttest_state.scheduled.learner_b, "post")
		T.eq(env.cm.posttest_state.offered.learner_b, nil)

		-- Learner closes the guide window and returns to gameplay -> next callback presents post-test once!
		env.open_win.learner_b = nil
		local t3 = table.remove(env.timers, 1)
		t3.cb(unpack(t3.args, 1, t3.n))
		T.eq(#env.timers, 0)
		T.eq(env.cm.posttest_state.scheduled.learner_b, nil)
		T.eq(env.cm.posttest_state.offered.learner_b, "post")

		local test_shows_after = 0
		for _, h in ipairs(env.form_history) do
			if h.who == "learner_b" and h.name == "crystalminer:test" then test_shows_after = test_shows_after + 1 end
		end
		T.eq(test_shows_after - test_shows_before, 1, "post-test presented exactly once")

		-- Subsequent levelling or stray callback never presents a second time.
		for _, cb in ipairs(env.cm.on_levelled) do cb("learner_b") end
		T.eq(#env.timers, 0)
		t3.cb(unpack(t3.args, 1, t3.n))
		local test_shows_final = 0
		for _, h in ipairs(env.form_history) do
			if h.who == "learner_b" and h.name == "crystalminer:test" then test_shows_final = test_shows_final + 1 end
		end
		T.eq(test_shows_final, test_shows_after, "never presented a second time")

		-- Disconnect clears posttest_state cleanly.
		for _, cb in ipairs(env.leave_cbs) do cb(learner_b) end
		T.eq(env.cm.posttest_state.offered.learner_b, nil)
		T.eq(env.cm.posttest_state.scheduled.learner_b, nil)
	end)
end)

T.run("predictions: dismissed prompts write no rows, /predict repeats stay separate from first-attempt stats", function()
	-- Dismissed prompt via Esc (fields.quit) returns dismiss with guess=nil -> no prediction recorded.
	local pd = { options = { 1, 2, 4 } }
	local dismissed = LM.step_predict_fields(pd, { quit = "true" })
	T.eq(dismissed.action, "dismiss")
	T.eq(dismissed.guess, nil)

	-- First submission wrong, repeated /predict submission right in same region:
	-- first-attempt accuracy = 0/1 (0%), all-attempt accuracy = 1/2 (50%).
	local r = A.new("demo")
	A.record_prediction(r, "mirror", 1, 2, 2, 100)
	A.record_prediction(r, "mirror", 2, 2, 2, 101)

	local ps = A.prediction_stats(r)
	T.eq(ps.first_correct, 0)
	T.eq(ps.first_total, 1)
	T.eq(ps.all_correct, 1)
	T.eq(ps.all_total, 2)
	T.eq(LM.format_prediction_cell(r), "0/1 (1/2 all)")

	-- Raw CSV still preserves both attempts.
	local raw_csv = A.predictions_csv({ r })
	T.ok(raw_csv:find("demo,mirror,1,2,2,0,100", 1, true))
	T.ok(raw_csv:find("demo,mirror,2,2,2,1,101", 1, true))

	-- Learner without repeats renders compact "1/1" without "(... all)".
	local r2 = A.new("single")
	A.record_prediction(r2, "mirror_plaza", 2, 2, 2, 50)
	T.eq(LM.format_prediction_cell(r2), "1/1")
end)

T.run("R2-16: learning.lua on_levelled skips offline players without populating records or scheduling timers", function()
	with_learning_env(function(env)
		env.get_prog("offline_user").tier = 4
		for _, cb in ipairs(env.cm.on_levelled) do cb("offline_user") end
		T.eq(#env.timers, 0, "no post-test timer scheduled for offline player")
		T.eq(env.cm.all_records()["offline_user"], nil, "no in-memory records entry created for offline player")
	end)
end)

T.run("R2-212/213: warm pre-test title/copy, 4s delay, Esc resume note, join_seq guard, and tier-demotion test guard", function()
	with_learning_env(function(env)
		local p = env.make_player("sara")
		env.get_prog("sara").tier = 0

		-- 1. Warm pre-test intro title & preserved pseudonymous/command strings (both full and intro scopes).
		local fs_full = env.cm.intro_formspec("pre", "full", 11)
		T.ok(fs_full:find("Before You Start · Quick Warm-Up", 1, true) ~= nil, "full pre-test warm title")
		T.ok(fs_full:find("/pretest", 1, true) ~= nil, "full pre-test keeps /pretest command in button")
		T.ok(fs_full:find("exported under a random ID without your name", 1, true) ~= nil, "full keeps privacy sentence")
		T.ok(fs_full:find("Pseudonymous · exported without your name", 1, true) ~= nil, "full keeps subtitle")

		local fs_intro = env.cm.intro_formspec("pre", "intro", 5)
		T.ok(fs_intro:find("Before You Start · Intro Warm-Up", 1, true) ~= nil, "intro pre-test warm title")
		T.ok(fs_intro:find("This isn't a graded exam", 1, true) ~= nil, "intro pre-test copy warmed up")
		T.ok(fs_intro:find("exported under a random ID without your name", 1, true) ~= nil, "intro keeps privacy sentence")

		-- 2. Initial on_join pre-test delay is 4s (not 2s), and reconnect invalidates Session-1 timer via join_seq.
		local cur_seq = 1
		env.cm.join_seq = function(who) return who == "sara" and cur_seq or nil end
		for _, cb in ipairs(env.cm.on_join) do cb("sara") end
		T.eq(#env.timers, 1, "on_join scheduled 1 pretest timer")
		T.eq(env.timers[1].delay, 4, "initial pretest offer delayed to 4s")
		local sess1_timer = table.remove(env.timers, 1)
		-- Simulate rapid disconnect + reconnect (join_seq advances to 2).
		for _, cb in ipairs(env.leave_cbs) do cb(p) end
		cur_seq = 2
		sess1_timer.cb(unpack(sess1_timer.args, 1, sess1_timer.n))
		T.eq(env.forms.sara, nil, "stale Session-1 offer_when_free did NOT pop pretest on Session 2")

		-- 3. Mid-test Escape emits friendly resume chat note for /pretest and /posttest.
		env.cm.offer_test("sara", "pre", "full")
		env.submit(p, "crystalminer:test", { start = "Start" })
		env.submit(p, "crystalminer:test", { opt_0 = "1" })
		local chats_before = #env.chats
		env.submit(p, "crystalminer:test", { quit = "true" })
		T.ok(#env.chats > chats_before, "mid-test Esc sent chat note")
		T.ok(env.chats[#env.chats].msg:find("Saved your answers so far — type /pretest anytime to finish!", 1, true) ~= nil,
			"Esc chat note tells learner answers are saved and how to resume with /pretest")

		-- 4. Re-check tier eligibility on submit in crystalminer:test (rejects posttest submit after demotion).
		local p2 = env.make_player("demoted")
		env.get_prog("demoted").tier = 4
		local rec2 = env.cm.record("demoted")
		for i, it in ipairs(items) do A.answer(rec2, "pre", items, it.id, it.answer, i) end
		env.cm.offer_test("demoted", "post", "full")
		env.submit(p2, "crystalminer:test", { start = "Start" })
		-- Teacher demotes learner to Tier 1 mid-posttest before in-flight click arrives.
		env.get_prog("demoted").tier = 1
		env.submit(p2, "crystalminer:test", { opt_2 = "4" })
		T.eq(env.forms.demoted, nil, "ineligible posttest submit closed formspec")
		T.eq(next(rec2.post), nil, "ineligible posttest submit recorded zero post-test answers")
	end)
end)

T.finish()
