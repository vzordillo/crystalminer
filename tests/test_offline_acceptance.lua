-- End-to-end offline JOSE / ASTRA acceptance test suite (pure LuaJIT, zero network or credentials).
-- Verifies the complete offline curriculum workflow:
--   spawn -> Try-it Pad & Symmetry Gate -> Tier 1 45-minute introductory lesson ->
--   5-item intro pre/post assessment -> name-free CSV export -> Hake <g> & Marx-Cummings c,
--   alongside full-curriculum progression, world buildability, tour/tier isolation, and resource bounds.

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local S = require("symmetry")
local E = loadfile("mods/crystalminer/elements.lua")(S)
local G = loadfile("mods/crystalminer/gate.lua")(S)
local L = require("lessons")
local A = require("assess")
local LM = require("learning")
local H = require("next_hint")
local Tour = require("tour")
local B = require("billboard")
local content = require("content")
local guides = require("guides")
local sculptures = require("sculptures")
local structures = require("structures")
local Tutor = loadfile("mods/crystalminer/tutor.lua")(S, content, guides, sculptures)
local exhibit_elements = dofile("mods/crystalminer/exhibit_elements.lua")
local exhibit_data = dofile("mods/crystalminer/exhibit_data.lua")
local exhibit_live = loadfile("mods/crystalminer/exhibit_live.lua")(exhibit_elements)
local T = require("testlib")

print("offline JOSE acceptance")

T.run("1. offline defaults: network features default off and built-in assets need zero credentials", function()
	local f = assert(io.open("settingtypes.txt", "r"))
	local st_text = f:read("*a")
	f:close()

	T.ok(st_text:find("crystalminer%.tutor_enabled%s+%b()%s+bool%s+false") ~= nil, "tutor_enabled defaults false")
	T.ok(st_text:find("crystalminer%.live_exhibits%s+%b()%s+bool%s+false") ~= nil, "live_exhibits defaults false")
	T.ok(st_text:find("crystalminer%.billboard_broadcast%s+%b()%s+bool%s+false") ~= nil, "billboard_broadcast defaults false")
	T.ok(st_text:find("crystalminer%.pretest%s+%b()%s+bool%s+true") ~= nil, "pretest defaults true")
	T.ok(st_text:find("crystalminer%.assessment_scope%s+%b()%s+enum%s+full") ~= nil, "assessment_scope defaults full")

	-- Zero env vars / zero settings: Tutor.config never makes network calls and reports an off reason cleanly.
	local cfg, off_reason = Tutor.config(function() return nil end, function() return nil end)
	T.ok(type(cfg) == "table" and cfg.api_key == nil and type(off_reason) == "string" and #off_reason > 0,
		"unconfigured tutor stays off cleanly")

	-- All 6 Gallery 3 atomic crystal models and all 3 Gallery 2 baked MPContribs crystal models build offline.
	T.eq(#content.museum.exhibits, 6, "6 Gallery 3 crystal museum exhibits")
	for _, ex in ipairs(content.museum.exhibits) do
		local atoms = structures.model(ex.structure, ex.n or 4)
		T.ok(type(atoms) == "table" and #atoms > 0, "Gallery 3 offline model " .. ex.id)
	end
	T.eq(#exhibit_data, 3, "3 baked Gallery 2 crystal structures")
	local formulas = {}
	for _, rec in ipairs(exhibit_data) do
		T.ok(type(rec.atoms) == "table" and #rec.atoms > 0, "baked atoms for " .. tostring(rec.formula))
		T.ok(type(rec.bonds) == "table" and #rec.bonds > 0, "baked bonds for " .. tostring(rec.formula))
		formulas[rec.formula] = true
	end
	T.ok(formulas["CaTiO3"] and formulas["SrTiO3"] and formulas["MgMn4O8"], "Pauling cation-first formulas in baked data")
	T.eq(exhibit_live.display_formula({ sites = {
		{ species = { { element = "Ti" } } },
		{ species = { { element = "Ca" } } },
		{ species = { { element = "O" } } },
		{ species = { { element = "O" } } },
		{ species = { { element = "O" } } },
	} }), "CaTiO3")
end)

T.run("2. new learner progression: spawn -> Symmetry Gate displays -> Gate quiz -> Tier 1 unlock", function()
	local prog = L.new_progress()
	T.eq(prog.tier, 0)
	T.eq(H.text(content, L, prog, ""), "Next: answer the quiz in Gallery 1 (type /quiz there)")

	-- Gate displays A-D present all 4 fundamental operations on asymmetric motifs.
	local displays = G.displays(content.gate.at)
	T.eq(#displays, 4)
	for i, letter in ipairs({ "A", "B", "C", "D" }) do
		T.eq(displays[i].letter, letter)
		T.ok(#displays[i].original > 0 and #displays[i].original == #displays[i].copy, "display " .. letter)
	end

	local gate_qs = L.questions(content.gate, 0)
	T.eq(#gate_qs, 5)
	for idx, q in ipairs(gate_qs) do
		local levelled = L.record_correct(content, prog, q.id)
		T.eq(levelled, idx == #gate_qs, q.id)
	end
	T.eq(prog.tier, 1)
	T.ok((H.text(content, L, prog, "") or ""):find("Try-it Pad", 1, true) ~= nil, "prompts Try-it Pad before worlds")
	prog.visited = { tryit_pad = true }
	T.eq(H.text(content, L, prog, ""), "Next: go to the Portal Hall and open Mirror Plaza")
end)

T.run("3. 45-minute Tier-1 lesson: independent coordinate verification across reflection, rotation, inversion, lattice", function()
	local function region_for(id)
		local area = L.area(content, id)
		T.ok(area ~= nil, "missing area " .. id)
		return S.region(L.region_spec(area, area.generators)), area
	end

	local function pos_set(ims)
		local set = {}
		for _, im in ipairs(ims) do set[im.x .. "," .. im.y .. "," .. im.z] = true end
		return set
	end

	-- Mirror Plaza (m): mirror plane at x = min.x + 12.
	local r_m = region_for("mirror_plaza")
	local m_off = S.images(r_m, r_m.min[1] + 3, r_m.min[2] + 2, r_m.min[3] + 5)
	T.eq(#m_off, 2)
	local m_set = pos_set(m_off)
	T.ok(m_set[(r_m.min[1] + 3) .. "," .. (r_m.min[2] + 2) .. "," .. (r_m.min[3] + 5)])
	T.ok(m_set[(r_m.min[1] + 21) .. "," .. (r_m.min[2] + 2) .. "," .. (r_m.min[3] + 5)])
	T.eq(#S.images(r_m, r_m.min[1] + 12, r_m.min[2] + 2, r_m.min[3] + 5), 1, "on mirror plane -> 1 block")

	-- Twofold Yard (2): vertical 2-fold axis through (cx, cz) = (min.x + 12, min.z + 12).
	local r_2 = region_for("twofold_yard")
	local cx2, cz2 = r_2.min[1] + 12, r_2.min[3] + 12
	local t2_off = S.images(r_2, cx2 + 4, r_2.min[2] + 1, cz2 - 3)
	T.eq(#t2_off, 2)
	local t2_set = pos_set(t2_off)
	T.ok(t2_set[(cx2 + 4) .. "," .. (r_2.min[2] + 1) .. "," .. (cz2 - 3)])
	T.ok(t2_set[(cx2 - 4) .. "," .. (r_2.min[2] + 1) .. "," .. (cz2 + 3)])
	T.eq(#S.images(r_2, cx2, r_2.min[2] + 1, cz2), 1, "on 2-fold axis -> 1 block")

	-- Fourfold Tower (4): vertical 4-fold axis through (cx, cz) = (min.x + 12, min.z + 12).
	local r_4 = region_for("fourfold_tower")
	local cx4, cz4 = r_4.min[1] + 12, r_4.min[3] + 12
	local f4_off = S.images(r_4, cx4 + 3, r_4.min[2] + 2, cz4 + 1)
	T.eq(#f4_off, 4)
	local f4_set = pos_set(f4_off)
	for _, d in ipairs({ { 3, 1 }, { -1, 3 }, { -3, -1 }, { 1, -3 } }) do
		T.ok(f4_set[(cx4 + d[1]) .. "," .. (r_4.min[2] + 2) .. "," .. (cz4 + d[2])],
			"missing 4-fold image " .. d[1] .. "," .. d[2])
	end
	T.eq(#S.images(r_4, cx4, r_4.min[2] + 2, cz4), 1, "on 4-fold axis -> 1 block")

	-- Inversion Core (-1): 3D inversion centre at (min.x + 10, min.y + 10, min.z + 10).
	local r_i = region_for("inversion_core")
	local cxi, cyi, czi = r_i.min[1] + 10, r_i.min[2] + 10, r_i.min[3] + 10
	local inv_off = S.images(r_i, cxi + 2, cyi - 3, czi + 4)
	T.eq(#inv_off, 2)
	local inv_set = pos_set(inv_off)
	T.ok(inv_set[(cxi + 2) .. "," .. (cyi - 3) .. "," .. (czi + 4)])
	T.ok(inv_set[(cxi - 2) .. "," .. (cyi + 3) .. "," .. (czi - 4)])
	T.eq(#S.images(r_i, cxi, cyi, czi), 1, "at inversion centre -> 1 block")

	-- Translation Hall (P1): 3x3x3 lattice of 8x8x8 unit cells -> 27 translated copies.
	local r_t = region_for("translation_hall")
	local tr_ims = S.images(r_t, r_t.min[1] + 1, r_t.min[2] + 2, r_t.min[3] + 3)
	T.eq(#tr_ims, 27)
	local tr_set = pos_set(tr_ims)
	for ix = 0, 2 do
		for iy = 0, 2 do
			for iz = 0, 2 do
				local k = (r_t.min[1] + 8 * ix + 1) .. "," .. (r_t.min[2] + 8 * iy + 2) .. "," .. (r_t.min[3] + 8 * iz + 3)
				T.ok(tr_set[k], "missing lattice copy " .. k)
			end
		end
	end

	-- World buildability invariant across all 23 worlds (including all 13 floating worlds).
	T.eq(#content.regions, 23)
	local floating_count = 0
	for _, area in ipairs(content.regions) do
		local reg = S.region(L.region_spec(area, area.generators))
		if reg.min[2] >= 2 then floating_count = floating_count + 1 end
		local px = reg.min[1] + math.min(1, reg.size[1] - 1)
		local py = reg.min[2] + math.min(2, reg.size[2] - 1)
		local pz = reg.min[3] + math.min(3, reg.size[3] - 1)
		local ims = S.images(reg, px, py, pz)
		T.ok(#ims >= 1, area.id .. " produces non-empty orbit")
		for _, im in ipairs(ims) do
			T.ok(S.contains_pos(reg, im.x, im.y, im.z), area.id .. " image stays inside region bounds")
		end
	end
	T.eq(floating_count, 13, "13 floating 3D symmetry worlds verified")
end)

T.run("4. end-to-end 45-min classroom cohort: intro pre/post, predictions, CSV export, Hake <g> & Marx-Cummings c", function()
	local items = content.assessment.items
	local intro_items = A.items_for(items, "intro")
	T.eq(#items, 11)
	T.eq(#intro_items, 5)

	local used_ids = {}
	local seed = 100
	local function alloc_id()
		local id = LM.new_unique_id(used_ids, function()
			seed = seed + 257
			return seed % 65536
		end)
		used_ids[id] = true
		return id
	end

	local function run_intro_test(rec, kind, tier, correct_count, t0)
		local chk = kind == "pre"
			and LM.can_pretest(rec, items, tier, "intro", "full")
			or LM.can_posttest(rec, items, tier, L.max_tier(content), "intro", "full")
		T.ok(chk.ok and not chk.already_done, kind .. " should be permitted")
		local st = { phase = chk.phase, scope = "intro", intro = true }
		local step = LM.step_test_fields(st, rec, items, { start = "Start" }, t0)
		T.eq(step.action, "show_item")
		for i, it in ipairs(intro_items) do
			local choice = i <= correct_count and it.answer or (#it.options - 1)
			step = LM.step_test_fields(st, rec, items, { ["opt_" .. choice] = "x" }, t0 + i)
			if i < #intro_items then
				T.eq(step.action, "show_item")
			else
				T.eq(step.action, "complete")
			end
		end
		T.eq(step.score, correct_count)
	end

	-- Cohort of 4 students in a 45-minute Tier-1 classroom session:
	--   alice: 1/5 -> 5/5 (c = +1.0)
	--   bob:   2/5 -> 4/5 (c = +2/3)
	--   carol: 4/5 -> 2/5 (regression: c = -0.5)
	--   dave:  takes pre_intro (2/5) but disconnects before post_intro (unpaired; must not skew <g> or c)
	local cohort = {
		alice = { rec = A.new(alloc_id()), prog = L.new_progress(), pre = 1, post = 5, paired = true },
		bob   = { rec = A.new(alloc_id()), prog = L.new_progress(), pre = 2, post = 4, paired = true },
		carol = { rec = A.new(alloc_id()), prog = L.new_progress(), pre = 4, post = 2, paired = true },
		dave  = { rec = A.new(alloc_id()), prog = L.new_progress(), pre = 2, post = nil, paired = false },
	}

	for name, s in pairs(cohort) do
		-- 1. Intro pre-test at spawn (Tier 0).
		run_intro_test(s.rec, "pre", s.prog.tier, s.pre, 1000)
		-- Intro post-test is blocked before completing Symmetry Gate.
		T.eq(LM.can_posttest(s.rec, items, s.prog.tier, L.max_tier(content), "intro").ok, false, name)

		-- 2. Complete Symmetry Gate quiz -> unlock Tier 1.
		for _, q in ipairs(L.questions(content.gate, 0)) do
			L.record_correct(content, s.prog, q.id)
		end
		T.eq(s.prog.tier, 1, name)

		-- 3. Prediction-before-observation in Mirror Plaza & Fourfold Tower.
		local pd_m = { options = A.count_options(2, 2) }
		T.eq(LM.step_predict_fields(pd_m, { n_999 = "999" }).action, "invalid", "spoof rejected")
		local sub_m = LM.step_predict_fields(pd_m, { n_2 = "2" })
		T.eq(sub_m.action, "submit")
		A.record_prediction(s.rec, "mirror_plaza", sub_m.guess, 2, 2, 1100)

		local pd_4 = { options = A.count_options(1, 4) } -- block placed on 4-fold axis
		local sub_4 = LM.step_predict_fields(pd_4, { n_4 = "4" })
		T.eq(sub_4.action, "submit")
		A.record_prediction(s.rec, "fourfold_tower", sub_4.guess, 1, 4, 1120)

		-- 4. Complete Tier-1 lesson quizzes (Mirror Plaza, Twofold Yard, Fourfold Tower, Inversion Core, Translation Hall).
		for _, q in ipairs(L.questions_for_tier(content, 1)) do
			L.record_correct(content, s.prog, q.id)
		end
		T.eq(s.prog.tier, 2, name)

		-- Full post-test is still blocked at Tier 2, while intro post-test is ready.
		T.eq(LM.can_posttest(s.rec, items, s.prog.tier, L.max_tier(content), "full").ok, false, name)
		if s.paired then
			run_intro_test(s.rec, "post", s.prog.tier, s.post, 2000)
		end
	end

	cohort.alice.prog.discoveries = { copper = true, diamond = true }
	cohort.bob.prog.discoveries = { nacl = true }

	-- Multiplayer isolation: lowering carol's tier via L.set_tier clears carol's Tier>=1 answers without touching alice or bob.
	local ok_set, prev_t = L.set_tier(content, cohort.carol.prog, 1)
	T.ok(ok_set and prev_t == 2 and cohort.carol.prog.tier == 1)
	T.ok(L.remaining(content, cohort.carol.prog) == #L.questions_for_tier(content, 1))
	T.eq(cohort.alice.prog.tier, 2)
	T.eq(cohort.bob.prog.tier, 2)

	local recs = {
		alice = cohort.alice.rec,
		bob = cohort.bob.rec,
		carol = cohort.carol.rec,
		dave = cohort.dave.rec,
	}

	-- Verify Hake (1998) <g> and Marx & Cummings (2007) mean c against hand-computed values:
	--   Paired pre scores: 1, 2, 4 -> mean = 7/3.  Paired post scores: 5, 4, 2 -> mean = 11/3.
	--   Hake <g> = ((11/3) - (7/3)) / (5 - 7/3) = (4/3) / (8/3) = 0.5.
	--   Individual c: alice = +1, bob = +2/3, carol = -2/4 = -1/2 -> mean c = (1 + 2/3 - 1/2) / 3 = 7/18.
	local s_intro = A.summary(recs, items, "intro")
	T.eq(s_intro.items, 5)
	T.eq(s_intro.n_pre, 4)
	T.eq(s_intro.n_post, 3)
	T.eq(s_intro.n_paired, 3)
	T.ok(math.abs(s_intro.hake_gain - 0.5) < 1e-9, "Hake <g>: " .. tostring(s_intro.hake_gain))
	T.eq(s_intro.n_change, 3)
	T.ok(math.abs(s_intro.mean_change - (7 / 18)) < 1e-9, "Marx-Cummings c: " .. tostring(s_intro.mean_change))

	-- Full-scope summary remains completely unpolluted by intro-only records.
	local s_full = A.summary(recs, items, "full")
	T.eq(s_full.n_pre, 0)
	T.eq(s_full.n_post, 0)
	T.eq(s_full.n_paired, 0)

	-- Write and re-parse exported CSV files in /tmp, verifying export integrity and zero name leaks.
	local tag = assert(LM.validate_export_tag("offline_pilot_01"))
	local fnames = LM.export_filenames(tag)
	local tmp_base = os.tmpname()
	os.remove(tmp_base)
	local paths = {
		tests = tmp_base .. "_" .. fnames.tests,
		predictions = tmp_base .. "_" .. fnames.predictions,
		discoveries = tmp_base .. "_" .. fnames.discoveries,
	}
	local payloads = {
		tests = A.tests_csv(recs, items),
		predictions = A.predictions_csv(recs),
		discoveries = A.discoveries_csv(recs, function(who) return cohort[who].prog.discoveries end),
	}
	for k, path in pairs(paths) do
		local wf = assert(io.open(path, "w"))
		assert(wf:write(payloads[k]))
		assert(wf:close())
	end

	local read_back = {}
	for k, path in pairs(paths) do
		local rf = assert(io.open(path, "r"))
		read_back[k] = rf:read("*a")
		rf:close()
		os.remove(path)
		T.eq(read_back[k], payloads[k], "disk round-trip for " .. k)
		for name in pairs(cohort) do
			T.ok(not read_back[k]:find(name, 1, true), "player name leaked in " .. k .. ": " .. name)
		end
	end

	-- Count rows in tests CSV: 1 header + 4*5 pre_intro + 3*5 post_intro = 36 lines, all scoped "intro".
	local test_lines = 0
	for line in read_back.tests:gmatch("[^\n]+") do
		test_lines = test_lines + 1
		if test_lines > 1 then
			T.ok(line:find(",intro$") ~= nil, "every row tagged intro: " .. line)
		end
	end
	T.eq(test_lines, 1 + 4 * 5 + 3 * 5)

	-- Count rows in predictions CSV: 1 header + 4*2 predictions = 9 lines.
	local pred_lines = 0
	for _ in read_back.predictions:gmatch("[^\n]+") do pred_lines = pred_lines + 1 end
	T.eq(pred_lines, 1 + 4 * 2)

	-- Count rows in discoveries CSV: 1 header + 3 discoveries = 4 lines.
	local disc_lines = 0
	for _ in read_back.discoveries:gmatch("[^\n]+") do disc_lines = disc_lines + 1 end
	T.eq(disc_lines, 1 + 3)
end)

T.run("5. full curriculum (Tiers 0-4), tour stop isolation, persistence normalization, and extended-play bounds", function()
	local items = content.assessment.items
	local max_t = L.max_tier(content)
	T.eq(max_t, 4)

	-- Walk a learner from Tier 0 to Tier 4 and verify automatic full post-test eligibility.
	local prog = L.new_progress()
	local rec = A.new("full0001")
	for _, it in ipairs(items) do T.ok(A.answer(rec, "pre", items, it.id, #it.options - 1, 10)) end
	for t = 0, max_t - 1 do
		T.eq(LM.should_offer_posttest(rec, items, prog.tier, max_t, false, true, "full"), false)
		for _, q in ipairs(L.questions_for_tier(content, t)) do
			L.record_correct(content, prog, q.id)
		end
	end
	T.eq(prog.tier, max_t)
	T.eq(LM.should_offer_posttest(rec, items, prog.tier, max_t, false, true, "full"), true)
	T.eq(LM.should_offer_posttest(rec, items, prog.tier, max_t, false, false, "full"), false, "pretest=false suppresses")

	-- Tour stop isolation: active stop only, and leaving ends tour.
	T.eq(Tour.can_build(content.tour, { i = 4 }, "kaleidoscope"), true)
	T.eq(Tour.can_build(content.tour, { i = 4 }, "mirror_plaza"), false)
	T.eq(Tour.should_end_on_area(content.tour, { i = 4 }, "mirror_plaza"), true)
	T.eq(Tour.should_end_on_area(content.tour, { i = 6 }, ""), false, "crystal_museum allows empty area_id")

	-- Legacy persisted record normalization preserves pre/post answers and initializes intro buckets.
	local legacy = A.normalize_record({ id = "leg12345", pre = rec.pre }, "fallback")
	T.eq(legacy.id, "leg12345")
	T.eq(type(legacy.pre_intro), "table")
	T.eq(type(legacy.post_intro), "table")
	T.ok(A.complete(legacy, "pre", items))

	-- Extended-play bounds: billboard renders in 1 single 768x448 texture string (<60 KB),
	-- and 200 marker region transitions leak zero active spawners when leaving.
	local rows, complete = B.rows({
		mode = "answer",
		q = "How do mirror planes and 4-fold axes combine in Square Court?",
		a = "In **4mm**, four vertical mirror planes meet along one **4-fold** axis, making 8 copies.",
	}, content.tutor.board)
	local tex = B.texture(rows, content.tutor.board)
	T.ok(complete == true and B.TEX_W == 768 and B.TEX_H == 448 and #tex < 60000)
	T.ok(tex:find("%^%[resize:768x448$") ~= nil)

	local r_m = S.region(L.region_spec(L.area(content, "mirror_plaza")))
	local r_4 = S.region(L.region_spec(L.area(content, "fourfold_tower")))
	local dots_m, dots_4 = E.dots(r_m), E.dots(r_4)
	local active, next_id = {}, 0
	local state = nil
	for step = 1, 200 do
		local dots = (step % 2 == 1) and dots_m or dots_4
		state = E.sync_markers(state, dots, nil,
			function(d) next_id = next_id + 1; active[next_id] = d; return next_id end,
			function(id) active[id] = nil end)
	end
	state = E.sync_markers(state, nil, nil,
		function(d) next_id = next_id + 1; active[next_id] = d; return next_id end,
		function(id) active[id] = nil end)
	T.eq(state, nil)
	T.eq(next(active), nil, "zero leaked particle spawners after 200 region transitions")
end)

T.run("6. F04 full 9-step multi-module offline runtime workflow under recording + failing HTTP spy", function()
	local http_attempts = 0
	local http_log = {}
	local function fail_http(fn_name, req)
		local url = type(req) == "table" and type(req.url) == "string" and req.url or ""
		http_attempts = http_attempts + 1
		http_log[#http_log + 1] = { fn = fn_name, url = url }
		error("unexpected outbound HTTP call: " .. fn_name .. " " .. url)
	end
	local failing_http_spy = {
		fetch = function(req) fail_http("fetch", req) end,
		fetch_async = function(req) fail_http("fetch_async", req) end,
		fetch_async_get = function(req) fail_http("fetch_async_get", req) end,
	}

	local world_dir = os.tmpname()
	os.remove(world_dir)
	assert(os.execute("mkdir -p " .. string.format("%q", world_dir)))

	local srv = {
		voxels = {},
		meta = {},
		storage_data = {},
		settings_bool = {
			["crystalminer.tutor_enabled"] = false,
			["crystalminer.live_exhibits"] = false,
			["crystalminer.billboard_broadcast"] = false,
			["crystalminer.pretest"] = true,
			["crystalminer.always_day"] = true,
			["crystalminer.sounds"] = false,
			["crystalminer.selftest"] = false,
		},
		settings_str = {
			["crystalminer.assessment_scope"] = "intro",
		},
		nodes = {},
		entities = {},
		commands = {},
		privs = {},
		players = {},
		objects = {},
		chats = {},
		forms = {},
		on_newplayers = {},
		on_joinplayers = {},
		on_leaveplayers = {},
		on_placenodes = {},
		on_dignodes = {},
		on_receive_fields = {},
		on_mods_loaded = {},
		globalsteps = {},
		after_queue = {},
		us_time = 1000000,
		next_spawner = 0,
		live_spawners = {},
	}

	local name_to_cid = { air = 1, ignore = 2 }
	local cid_to_name = { [1] = "air", [2] = "ignore" }
	local next_cid = 2
	local function get_cid(name)
		local id = name_to_cid[name]
		if not id then
			next_cid = next_cid + 1
			id = next_cid
			name_to_cid[name] = id
			cid_to_name[id] = name
		end
		return id
	end

	local function pkey(x, y, z)
		return (x + 2048) * 16777216 + (y + 512) * 16384 + (z + 2048)
	end

	local VoxelAreaClass = {}
	VoxelAreaClass.__index = VoxelAreaClass
	function VoxelAreaClass:new(o)
		local minp, maxp = o.MinEdge, o.MaxEdge
		local sx = maxp.x - minp.x + 1
		local sy = maxp.y - minp.y + 1
		return setmetatable({
			MinEdge = minp, MaxEdge = maxp,
			sx = sx, sy = sy, ystride = sx, zstride = sx * sy,
		}, self)
	end
	function VoxelAreaClass:index(x, y, z)
		return (z - self.MinEdge.z) * self.zstride + (y - self.MinEdge.y) * self.ystride + (x - self.MinEdge.x) + 1
	end
	function VoxelAreaClass:contains(x, y, z)
		return x >= self.MinEdge.x and x <= self.MaxEdge.x
			and y >= self.MinEdge.y and y <= self.MaxEdge.y
			and z >= self.MinEdge.z and z <= self.MaxEdge.z
	end

	local function make_voxel_manip()
		local emin, emax, buf
		return {
			read_from_map = function(_, p1, p2)
				emin = { x = math.min(p1.x, p2.x), y = math.min(p1.y, p2.y), z = math.min(p1.z, p2.z) }
				emax = { x = math.max(p1.x, p2.x), y = math.max(p1.y, p2.y), z = math.max(p1.z, p2.z) }
				buf = {}
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emax.z do
					for y = emin.y, emax.y do
						for x = emin.x, emax.x do
							buf[idx] = vox[pkey(x, y, z)] or 1
							idx = idx + 1
						end
					end
				end
				return emin, emax
			end,
			get_data = function() return buf end,
			set_data = function(_, d) buf = d end,
			calc_lighting = function() end,
			write_to_map = function()
				if not buf or not emin then return end
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emax.z do
					for y = emin.y, emax.y do
						for x = emin.x, emax.x do
							local cid = buf[idx]
							local k = pkey(x, y, z)
							if cid == 1 or cid == nil then vox[k] = nil else vox[k] = cid end
							idx = idx + 1
						end
					end
				end
			end,
		}
	end

	local function serialize_val(v)
		local tv = type(v)
		if tv == "number" or tv == "boolean" then
			return tostring(v)
		elseif tv == "string" then
			return string.format("%q", v)
		elseif tv == "table" then
			local parts = {}
			for k, val in pairs(v) do
				local ks = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", tostring(k)) .. "]")
				parts[#parts + 1] = ks .. "=" .. serialize_val(val)
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
		return "nil"
	end

	local storage_obj = {
		get_string = function(_, k) return srv.storage_data[k] or "" end,
		set_string = function(_, k, v)
			if v == nil or v == "" then srv.storage_data[k] = nil else srv.storage_data[k] = tostring(v) end
		end,
		to_table = function()
			local copy = {}
			for k, v in pairs(srv.storage_data) do copy[k] = v end
			return { fields = copy }
		end,
	}

	local vector_lib = {
		round = function(p)
			return { x = math.floor(p.x + 0.5), y = math.floor(p.y + 0.5), z = math.floor(p.z + 0.5) }
		end,
		add = function(a, b)
			if type(b) == "number" then return { x = a.x + b, y = a.y + b, z = a.z + b } end
			return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
		end,
		subtract = function(a, b)
			if type(b) == "number" then return { x = a.x - b, y = a.y - b, z = a.z - b } end
			return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
		end,
		multiply = function(a, s)
			return { x = a.x * s, y = a.y * s, z = a.z * s }
		end,
		distance = function(a, b)
			local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
			return math.sqrt(dx * dx + dy * dy + dz * dz)
		end,
	}

	local core_mock = {
		EMERGE_CANCELLED = 3,
		EMERGE_ERRORED = 4,
		features = { dynamic_add_media_table = true },
		registered_nodes = srv.nodes,
		registered_entities = srv.entities,
		registered_chatcommands = srv.commands,
		settings = {
			get_bool = function(_, k, def)
				if srv.settings_bool[k] ~= nil then return srv.settings_bool[k] end
				return def
			end,
			set_bool = function(_, k, v) srv.settings_bool[k] = (v == true) end,
			get = function(_, k) return srv.settings_str[k] end,
			set = function(_, k, v) srv.settings_str[k] = v ~= nil and tostring(v) or nil end,
		},
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		get_worldpath = function() return world_dir end,
		get_mod_storage = function() return storage_obj end,
		request_http_api = function() return failing_http_spy end,
		get_us_time = function() return srv.us_time end,
		get_timeofday = function() return 0.5 end,
		set_timeofday = function() end,
		set_mapgen_setting = function() end,
		log = function() end,
		pos_to_string = function(p) return string.format("(%d,%d,%d)", p.x, p.y, p.z) end,
		colorize = function(_, text) return tostring(text) end,
		formspec_escape = function(s) return tostring(s or "") end,
		serialize = function(v) return "return " .. serialize_val(v) end,
		deserialize = function(s, safe)
			if type(s) ~= "string" or s == "" then return nil end
			local fn = loadstring(s)
			if not fn then return nil end
			if safe then setfenv(fn, {}) end
			local ok_d, res = pcall(fn)
			return ok_d and res or nil
		end,
		write_json = function() return "{}" end,
		parse_json = function() return {} end,
		dynamic_add_media = function(_, cb) if cb then cb() end; return true end,
		sound_play = function() return 1 end,
		register_privilege = function() end,
		register_item = function() end,
		register_alias = function() end,
		register_lbm = function() end,
		register_node = function(name, def)
			srv.nodes[name] = def
			get_cid(name)
		end,
		register_entity = function(name, def) srv.entities[name] = def end,
		register_chatcommand = function(name, def) srv.commands[name] = def end,
		override_chatcommand = function(name, def)
			local cur = srv.commands[name] or {}
			for k, v in pairs(def) do cur[k] = v end
			srv.commands[name] = cur
		end,
		register_on_generated = function() end,
		register_on_protection_violation = function() end,
		record_protection_violation = function() end,
		is_protected = function() return false end,
		handle_node_drops = function() end,
		item_drop = function(itemstack) return itemstack end,
		register_on_newplayer = function(fn) srv.on_newplayers[#srv.on_newplayers + 1] = fn end,
		register_on_respawnplayer = function() end,
		register_on_joinplayer = function(fn) srv.on_joinplayers[#srv.on_joinplayers + 1] = fn end,
		register_on_leaveplayer = function(fn) srv.on_leaveplayers[#srv.on_leaveplayers + 1] = fn end,
		register_on_placenode = function(fn) srv.on_placenodes[#srv.on_placenodes + 1] = fn end,
		register_on_dignode = function(fn) srv.on_dignodes[#srv.on_dignodes + 1] = fn end,
		register_on_player_receive_fields = function(fn) table.insert(srv.on_receive_fields, 1, fn) end,
		register_on_mods_loaded = function(fn) srv.on_mods_loaded[#srv.on_mods_loaded + 1] = fn end,
		register_globalstep = function(fn) srv.globalsteps[#srv.globalsteps + 1] = fn end,
		after = function(delay, fn, ...)
			srv.after_queue[#srv.after_queue + 1] = { delay = delay, fn = fn, args = { ... }, n = select("#", ...) }
		end,
		load_area = function() end,
		emerge_area = function(p1, p2, cb)
			local bx0, bx1 = math.floor(math.min(p1.x, p2.x) / 16), math.floor(math.max(p1.x, p2.x) / 16)
			local by0, by1 = math.floor(math.min(p1.y, p2.y) / 16), math.floor(math.max(p1.y, p2.y) / 16)
			local bz0, bz1 = math.floor(math.min(p1.z, p2.z) / 16), math.floor(math.max(p1.z, p2.z) / 16)
			local rem = (bx1 - bx0 + 1) * (by1 - by0 + 1) * (bz1 - bz0 + 1)
			for bz = bz0, bz1 do
				for by = by0, by1 do
					for bx = bx0, bx1 do
						rem = rem - 1
						cb({ x = bx, y = by, z = bz }, 0, rem)
					end
				end
			end
		end,
		get_content_id = get_cid,
		get_name_from_content_id = function(cid) return cid_to_name[cid] or "air" end,
		get_voxel_manip = make_voxel_manip,
		get_mapgen_object = function()
			local vm = make_voxel_manip()
			local emin, emax = vm:read_from_map({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 })
			return vm, emin, emax
		end,
		set_node = function(pos, node)
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		swap_node = function(pos, node)
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		remove_node = function(pos) srv.voxels[pkey(pos.x, pos.y, pos.z)] = nil end,
		get_node = function(pos)
			local cid = srv.voxels[pkey(pos.x, pos.y, pos.z)] or 1
			return { name = cid_to_name[cid] or "air", param2 = 0 }
		end,
		get_meta = function(pos)
			local k = pkey(pos.x, pos.y, pos.z)
			local m = srv.meta[k]
			if not m then
				local kv = {}
				m = {
					set_string = function(_, f, v) kv[f] = tostring(v or "") end,
					get_string = function(_, f) return kv[f] or "" end,
					set_int = function(_, f, v) kv[f] = tonumber(v) or 0 end,
					get_int = function(_, f) return tonumber(kv[f]) or 0 end,
				}
				srv.meta[k] = m
			end
			return m
		end,
		add_entity = function(pos, name, staticdata)
			local def = srv.entities[name]
			local removed = false
			local luaent = { name = name }
			local obj = {
				get_pos = function() return not removed and { x = pos.x, y = pos.y, z = pos.z } or nil end,
				set_pos = function(_, p) pos = { x = p.x, y = p.y, z = p.z } end,
				set_yaw = function() end,
				get_yaw = function() return 0 end,
				set_velocity = function() end,
				set_acceleration = function() end,
				set_armor_groups = function() end,
				set_properties = function() end,
				get_luaentity = function() return luaent end,
				remove = function(self)
					removed = true
					srv.objects[self] = nil
				end,
			}
			luaent.object = obj
			srv.objects[obj] = true
			if def and def.on_activate then
				setmetatable(luaent, { __index = def })
				def.on_activate(luaent, staticdata or "", 0)
			end
			return not removed and obj or nil
		end,
		get_objects_inside_radius = function(centre, radius)
			local out, r2 = {}, radius * radius
			for obj in pairs(srv.objects) do
				local p = obj:get_pos()
				if p then
					local dx, dy, dz = p.x - centre.x, p.y - centre.y, p.z - centre.z
					if dx * dx + dy * dy + dz * dz <= r2 then out[#out + 1] = obj end
				end
			end
			return out
		end,
		add_particlespawner = function(def)
			srv.next_spawner = srv.next_spawner + 1
			srv.live_spawners[srv.next_spawner] = def and def.playername or true
			return srv.next_spawner
		end,
		delete_particlespawner = function(id)
			srv.live_spawners[id] = nil
		end,
		chat_send_player = function(who, msg)
			srv.chats[who] = srv.chats[who] or {}
			srv.chats[who][#srv.chats[who] + 1] = tostring(msg)
		end,
		show_formspec = function(who, formname, fs)
			srv.forms[who] = fs == "" and nil or { name = formname, fs = fs }
		end,
		close_formspec = function(who, formname)
			if srv.forms[who] and (formname == "" or srv.forms[who].name == formname) then
				srv.forms[who] = nil
			end
		end,
		get_player_by_name = function(name) return srv.players[name] end,
		player_exists = function(name)
			return srv.players[name] ~= nil or srv.storage_data["progress:" .. name] ~= nil
		end,
		get_connected_players = function()
			local list = {}
			for _, p in pairs(srv.players) do list[#list + 1] = p end
			return list
		end,
		get_player_privs = function(name)
			srv.privs[name] = srv.privs[name] or {}
			return srv.privs[name]
		end,
		set_player_privs = function(name, pv) srv.privs[name] = pv end,
		check_player_privs = function(name_or_player, required)
			local name = type(name_or_player) == "string" and name_or_player or name_or_player:get_player_name()
			local pv = srv.privs[name] or {}
			if type(required) == "string" then return pv[required] == true end
			for k, v in pairs(required or {}) do
				if v and not pv[k] then return false end
			end
			return true
		end,
	}

	local function connect_player(name, is_teacher)
		local pos = { x = 0, y = 1, z = -44 }
		local look_dir = { x = 0, y = 0, z = 1 }
		local huds, next_hud = {}, 0
		local inv_items = {}
		srv.privs[name] = { interact = true, shout = true, fly = true, fast = true, teacher = is_teacher == true or nil }
		local player = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = pos.x, y = pos.y, z = pos.z } end,
			set_pos = function(_, p) pos = { x = p.x, y = p.y, z = p.z } end,
			get_look_dir = function() return look_dir end,
			set_look_dir = function(_, d) look_dir = { x = d.x, y = d.y, z = d.z } end,
			set_look_horizontal = function() end,
			set_look_vertical = function() end,
			get_properties = function() return { eye_height = 1.625 } end,
			get_hp = function() return 20 end,
			set_armor_groups = function() end,
			hud_set_flags = function() end,
			set_inventory_formspec = function() end,
			hud_add = function(_, def)
				next_hud = next_hud + 1
				huds[next_hud] = def
				return next_hud
			end,
			hud_change = function(_, id, field, val)
				if huds[id] then huds[id][field] = val end
			end,
			hud_remove = function(_, id) huds[id] = nil end,
			get_inventory = function()
				return {
					set_size = function() end,
					contains_item = function(_, _, item) return inv_items[item] == true end,
					add_item = function(_, _, item) inv_items[item:match("^%S+")] = true end,
				}
			end,
		}
		srv.players[name] = player
		for _, fn in ipairs(srv.on_newplayers) do fn(player) end
		for _, fn in ipairs(srv.on_joinplayers) do fn(player) end
		return player
	end

	local function flush_after(max_delay)
		local queue = srv.after_queue
		srv.after_queue = {}
		local kept = {}
		for _, job in ipairs(queue) do
			if not max_delay or job.delay <= max_delay then
				job.fn(unpack(job.args, 1, job.n))
			else
				kept[#kept + 1] = job
			end
		end
		for _, job in ipairs(kept) do srv.after_queue[#srv.after_queue + 1] = job end
	end

	local function submit_form(who, formname, fields)
		local pl = srv.players[who]
		for _, fn in ipairs(srv.on_receive_fields) do
			if fn(pl, formname, fields) then return true end
		end
		return false
	end

	local function place_node(placer, pos, nodename)
		local old = core_mock.get_node(pos)
		local node = { name = nodename }
		core_mock.set_node(pos, node)
		for _, cb in ipairs(srv.on_placenodes) do
			cb(pos, node, placer, old, { get_name = function() return nodename end }, nil)
		end
	end

	local function dig_node(digger, pos)
		local old = core_mock.get_node(pos)
		core_mock.remove_node(pos)
		for _, cb in ipairs(srv.on_dignodes) do
			cb(pos, old, digger)
		end
	end

	local function count_in(reg, nodename)
		local n = 0
		for x = reg.min[1], reg.min[1] + reg.size[1] - 1 do
			for y = reg.min[2], reg.min[2] + reg.size[2] - 1 do
				for z = reg.min[3], reg.min[3] + reg.size[3] - 1 do
					if core_mock.get_node({ x = x, y = y, z = z }).name == nodename then n = n + 1 end
				end
			end
		end
		return n
	end

	local function teardown()
		rawset(_G, "core", nil)
		rawset(_G, "vector", nil)
		rawset(_G, "VoxelArea", nil)
		rawset(_G, "ItemStack", nil)
		rawset(_G, "PcgRandom", nil)
		rawset(_G, "crystalminer", nil)
		os.execute("rm -rf " .. string.format("%q", world_dir))
	end

	local ok_run, err_run = pcall(function()
		rawset(_G, "core", core_mock)
		rawset(_G, "vector", vector_lib)
		rawset(_G, "VoxelArea", VoxelAreaClass)
		rawset(_G, "ItemStack", function(name) return { get_name = function() return name end } end)
		rawset(_G, "PcgRandom", function(seed)
			local s = math.abs(tonumber(seed) or 1) % 2147483647
			if s == 0 then s = 1 end
			return {
				next = function(_, lo, hi)
					s = (s * 48271) % 2147483647
					return lo + (s % (hi - lo + 1))
				end,
			}
		end)

		-- Step 1: Initial world generation (emerge_area + museum + 23 worlds + Gallery 2/3 builds).
		assert(loadfile("mods/crystalminer/init.lua"))()
		for _, fn in ipairs(srv.on_mods_loaded) do fn() end
		flush_after(0)
		local cm = rawget(_G, "crystalminer")
		T.ok(cm ~= nil and cm.http == nil and cm.http_spy == nil, "http spy never exposed on _G.crystalminer")
		T.eq(storage_obj:get_string("world_version"), cm.WORLD_VERSION, "fresh world built to WORLD_VERSION")
		T.eq(cm.emerge_stats.gave_up or 0, 0, "zero abandoned emerge blocks")
		T.eq(cm.emerge_stats.late or 0, 0, "zero late chunks")
		T.eq(#cm.regions, 23, "23 symmetry worlds built")
		T.eq(#cm.museum_layout, 6, "6 Gallery 3 crystal models built")
		T.eq(#cm.exhibit_rooms, 6, "6 Gallery 2 exhibit room shells built")
		T.eq(core_mock.get_node({ x = -1, y = 1, z = cm.lobby.Z0 }).name, "crystalminer:door_bottom", "museum front door built")
		T.eq(core_mock.get_node({ x = cm.hologram_centres[1].x, y = 2, z = cm.hologram_centres[1].z }).name,
			"crystalminer:lamp", "Gallery 2 hologram pedestal built")
		T.eq(http_attempts, 0, "Step 1 world build made zero HTTP attempts")

		-- Step 2: Player arrival (on_newplayer, on_joinplayer, welcome, pre-test due check).
		T.eq(cm.pretest_due("student_f04"), true, "pre_intro due before join")
		local student = connect_player("student_f04", false)
		connect_player("teacher_f04", true)
		T.eq(student:get_pos().z, cm.SPAWN.z, "new player spawned in Foyer")
		flush_after(1) -- welcome + cm.on_join
		flush_after(2) -- automatic pre_intro offer
		local welcome_chat = table.concat(srv.chats["student_f04"] or {}, " ")
		T.ok(welcome_chat:find("crystalminer", 1, true) ~= nil, "welcome message sent on join")
		T.ok(srv.forms["student_f04"] ~= nil and srv.forms["student_f04"].name == "crystalminer:test",
			"automatic pre_intro formspec opened on join")
		T.eq(cm.pretest_due("student_f04"), false, "pretest_due cleared once offered")
		local intro_items = cm.A.items_for(content.assessment.items, "intro")
		submit_form("student_f04", "crystalminer:test", { start = "Start" })
		for idx, it in ipairs(intro_items) do
			local ch = idx == 1 and it.answer or (#it.options - 1) -- 1/5 on pre_intro
			submit_form("student_f04", "crystalminer:test", { ["opt_" .. ch] = "x" })
		end
		T.eq(http_attempts, 0, "Step 2 player arrival & pre_intro made zero HTTP attempts")

		-- Step 3: Exhibits (Portal Hall exhibit room entry/loading + Gallery 2 hologram inspection).
		local ep1 = cm.exhibit_portals[1].pos
		srv.nodes["crystalminer:teleporter"].on_punch(ep1, { name = "crystalminer:teleporter" }, student)
		T.eq(cm.exhibit_dynamic_records[1].state, "ready", "exhibit_1 loaded built-in crystal offline")
		T.ok(cm.exhibit_dynamic_records[1].record ~= nil, "exhibit_1 has baked crystal record")
		T.eq(cm.exhibit_in_flight(), 0, "zero live exhibit fetches in flight")
		local hc1 = cm.hologram_centres[1]
		student:set_pos({ x = hc1.x, y = 1, z = hc1.z })
		cm.hologram_step_player(student)
		T.ok(cm.hologram_viewers["student_f04"] and cm.hologram_viewers["student_f04"][1] ~= nil,
			"Gallery 2 hologram renders loaded offline crystal")
		student:set_pos({ x = 0, y = 1, z = -44 })
		cm.hologram_step_player(student)
		T.eq(http_attempts, 0, "Step 3 offline exhibits & Gallery 2 hologram made zero HTTP attempts")

		-- Step 4: Museum navigation (Foyer -> Gallery 1 -> Gallery 3 clue crystal).
		T.ok(srv.commands.spawn.func("student_f04", "") == true, "navigate to Foyer")
		T.ok(cm.teleport("student_f04", "symmetry_gate") == true, "navigate to Gallery 1")
		T.ok(cm.teleport("student_f04", "crystal_museum") == true, "navigate to Gallery 3")
		local copper_clue = cm.museum_layout[1]
		srv.nodes["crystalminer:clue"].on_punch(copper_clue.clue, { name = "crystalminer:clue" }, student)
		T.ok(srv.forms["student_f04"] and srv.forms["student_f04"].name == "crystalminer:clue", "clue crystal formspec opened")
		submit_form("student_f04", "crystalminer:clue", { ["c_" .. copper_clue.ex.clue.answer] = "x" })
		T.eq(cm.discoveries("student_f04"), 1, "Copper clue crystal discovery recorded")
		T.eq(http_attempts, 0, "Step 4 museum navigation & clue crystal made zero HTTP attempts")

		-- Step 5: Quiz completion (Symmetry Gate Q1-Q5 -> Tier 1 unlock).
		cm.teleport("student_f04", "symmetry_gate")
		cm.current_area["student_f04"] = content.gate.id
		srv.commands.quiz.func("student_f04", "")
		for _, q in ipairs(L.questions(content.gate, 0)) do
			submit_form("student_f04", "crystalminer:quiz", { ["opt_" .. q.answer] = "x" })
		end
		T.eq(cm.progress("student_f04").tier, 1, "Symmetry Gate Q1-Q5 unlocked Tier 1")
		T.eq(http_attempts, 0, "Step 5 Symmetry Gate quiz completion made zero HTTP attempts")

		-- Step 6 & Step 7: Building & Predictions (Try-it Pad lever prediction + Mirror Plaza,
		-- Fourfold Tower, and floating Inversion Core placements, multiplicity predictions & removals).
		cm.teleport("student_f04", "tryit_pad")
		local pb, pr = cm.PAD_BUILD, cm.PAD_RESULT
		for _, o in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 2, 0, 1 }, { 0, 1, 0 }, { 0, 2, 0 } }) do
			core_mock.set_node({ x = pb.x + 1 + o[1], y = pb.y + o[2], z = pb.z + 1 + o[3] }, { name = "crystalminer:red" })
		end
		srv.chats["student_f04"] = {}
		srv.nodes["crystalminer:lever_M"].on_punch({ x = 0, y = 0, z = 0 }, { name = "crystalminer:lever_M" }, student)
		T.ok(srv.forms["student_f04"] and srv.forms["student_f04"].name == "crystalminer:predict", "Try-it Pad prediction form opened")
		submit_form("student_f04", "crystalminer:predict", { no = "x" })
		local pad_reds = 0
		for dx = 0, 4 do for dy = 0, 4 do for dz = 0, 4 do
			if core_mock.get_node({ x = pr.x + dx, y = pr.y + dy, z = pr.z + dz }).name == "crystalminer:red" then
				pad_reds = pad_reds + 1
			end
		end end end
		T.eq(pad_reds, 6, "Try-it Pad COPY box mirrored all 6 blocks")
		T.ok(table.concat(srv.chats["student_f04"] or {}, " "):find("Your guess was right.", 1, true) ~= nil,
			"Try-it Pad chiral lever prediction feedback")

		local mp_reg = cm.live_by_id("mirror_plaza").region
		cm.teleport("student_f04", "mirror_plaza")
		local mp_pos = { x = mp_reg.min[1] + 3, y = mp_reg.min[2], z = mp_reg.min[3] + 5 }
		place_node(student, mp_pos, "crystalminer:red")
		T.eq(count_in(mp_reg, "crystalminer:red"), 1, "Mirror Plaza holds copy until prediction")
		T.ok(srv.forms["student_f04"] and srv.forms["student_f04"].name == "crystalminer:predict_count")
		submit_form("student_f04", "crystalminer:predict_count", { n_2 = "2" })
		T.eq(count_in(mp_reg, "crystalminer:red"), 2, "Mirror Plaza copies block after prediction")
		dig_node(student, mp_pos)
		T.eq(count_in(mp_reg, "crystalminer:red"), 0, "Mirror Plaza removes mirror image on dig")

		local ft_reg = cm.live_by_id("fourfold_tower").region
		cm.teleport("student_f04", "fourfold_tower")
		local ft_pos = { x = ft_reg.min[1] + 3, y = ft_reg.min[2], z = ft_reg.min[3] + 5 }
		place_node(student, ft_pos, "crystalminer:yellow")
		T.eq(count_in(ft_reg, "crystalminer:yellow"), 1, "Fourfold Tower holds copies until prediction")
		submit_form("student_f04", "crystalminer:predict_count", { n_4 = "4" })
		T.eq(count_in(ft_reg, "crystalminer:yellow"), 4, "Fourfold Tower places all 4 rotated copies")
		dig_node(student, ft_pos)
		T.eq(count_in(ft_reg, "crystalminer:yellow"), 0, "Fourfold Tower removes all 4 copies on dig")

		local ic_reg = cm.live_by_id("inversion_core").region
		cm.teleport("student_f04", "inversion_core")
		local ic_pos = { x = ic_reg.min[1] + 3, y = ic_reg.min[2] + 4, z = ic_reg.min[3] + 5 }
		student:set_pos({ x = ic_pos.x, y = ic_pos.y - 1.625, z = ic_pos.z - 3 })
		student:set_look_dir({ x = 0, y = 0, z = 1 })
		cm.place_in_air({ get_name = function() return "crystalminer:cyan" end }, student)
		T.eq(count_in(ic_reg, "crystalminer:cyan"), 1, "Inversion Core place_in_air holds inverted copy until prediction")
		submit_form("student_f04", "crystalminer:predict_count", { n_2 = "2" })
		T.eq(count_in(ic_reg, "crystalminer:cyan"), 2, "Inversion Core places inverted pair")
		dig_node(student, ic_pos)
		T.eq(count_in(ic_reg, "crystalminer:cyan"), 0, "Inversion Core removes inverted pair on dig")
		T.eq(#(cm.record("student_f04").predictions or {}), 3, "3 multiplicity predictions recorded")
		T.eq(http_attempts, 0, "Steps 6 & 7 building and predictions made zero HTTP attempts")

		-- Step 8: Assessment (pre_intro 1/5 -> post_intro 5/5).
		T.ok(srv.commands.posttest.func("student_f04", "intro") == true, "/posttest intro permitted at Tier 1")
		submit_form("student_f04", "crystalminer:test", { start = "Start" })
		for _, it in ipairs(intro_items) do
			submit_form("student_f04", "crystalminer:test", { ["opt_" .. it.answer] = "x" })
		end
		local rec = cm.record("student_f04")
		T.eq(cm.A.score(rec, "pre_intro", intro_items), 1)
		T.eq(cm.A.score(rec, "post_intro", intro_items), 5)
		T.eq(http_attempts, 0, "Step 8 intro assessment completion made zero HTTP attempts")

		-- Step 9: CSV export (/exportdata) with zero player-name leaks.
		T.ok(srv.commands.exportdata.func("teacher_f04", "f04_unit") == true, "/exportdata succeeded")
		local csvs = {}
		for _, kind in ipairs({ "tests", "predictions", "discoveries" }) do
			local rf = assert(io.open(world_dir .. "/crystalminer_" .. kind .. "_f04_unit.csv", "r"))
			csvs[kind] = rf:read("*a")
			rf:close()
			T.ok(not csvs[kind]:find("student_f04", 1, true) and not csvs[kind]:find("teacher_f04", 1, true),
				"no player names in exported " .. kind .. " CSV")
		end
		T.ok(csvs.tests:find(rec.id .. ",pre_intro,", 1, true) ~= nil)
		T.ok(csvs.tests:find(rec.id .. ",post_intro,", 1, true) ~= nil)
		T.ok(csvs.predictions:find(rec.id .. ",mirror_plaza,2,2,", 1, true) ~= nil)
		T.ok(csvs.predictions:find(rec.id .. ",fourfold_tower,4,4,", 1, true) ~= nil)
		T.ok(csvs.predictions:find(rec.id .. ",inversion_core,2,2,", 1, true) ~= nil)
		T.ok(csvs.discoveries:find(rec.id .. ",copper", 1, true) ~= nil)
		T.eq(http_attempts, 0, "Step 9 CSV export completed with zero total HTTP attempts across all 9 steps")

		-- Negative sanity check: prove failing_http_spy increments attempts and throws if invoked directly or via live_exhibits.
		local direct_ok, direct_err = pcall(failing_http_spy.fetch, { url = "https://example.invalid/probe" })
		T.eq(direct_ok, false, "failing HTTP spy throws when fetch is called")
		T.ok(tostring(direct_err):find("unexpected outbound HTTP call", 1, true) ~= nil)
		T.eq(http_attempts, 1)
		srv.settings_bool["crystalminer.live_exhibits"] = true
		srv.settings_str["crystalminer.mp_api_key"] = "probe_key"
		cm.exhibit_reload("teacher_f04", 1)
		T.eq(http_attempts, 2, "enabling live_exhibits hits the exact failing HTTP spy wired into exhibit_dynamic.lua")
		T.ok(http_log[2] and http_log[2].url:find("https://contribs-api.materialsproject.org/structures/", 1, true) == 1)
	end)
	teardown()
	if not ok_run then error(err_run) end
end)

T.finish()
