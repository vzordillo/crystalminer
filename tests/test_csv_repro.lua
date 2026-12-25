-- Cross-language reproducibility regression suite verifying exact agreement
-- (within 1e-12) between mods/crystalminer/assess.lua and tools/analyze_assessments.py.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local A = require("assess")
local LM = require("learning")
local content = require("content")
local T = require("testlib")

print("csv reproducibility (Lua <-> Python)")

local items = content.assessment.items
local intro_items = A.items_for(items, "intro")

-- Minimal RFC 8259 JSON decoder in pure Lua (supports escapes including \r, \t, \uXXXX).
local function json_decode(s)
	local i = 1
	local function ws() i = s:find("[^ \t\r\n]", i) or (#s + 1) end
	local escapes = {
		['"'] = '"', ["\\"] = "\\", ["/"] = "/",
		b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
	}
	local function utf8_from_cp(cp)
		if cp < 0x80 then
			return string.char(cp)
		elseif cp < 0x800 then
			return string.char(0xC0 + math.floor(cp / 64), 0x80 + (cp % 64))
		end
		return string.char(
			0xE0 + math.floor(cp / 4096),
			0x80 + (math.floor(cp / 64) % 64),
			0x80 + (cp % 64)
		)
	end
	local value
	local function parse_str()
		local out = {}
		i = i + 1
		while true do
			local c = s:sub(i, i)
			if c == "" then error("unterminated string") end
			if c == '"' then i = i + 1; return table.concat(out) end
			if c == "\\" then
				local e = s:sub(i + 1, i + 1)
				if e == "u" then
					local hex = s:sub(i + 2, i + 5)
					local cp = (#hex == 4) and tonumber(hex, 16) or nil
					if not cp then error("bad unicode escape") end
					out[#out + 1] = utf8_from_cp(cp)
					i = i + 6
				else
					local rep = escapes[e]
					if not rep then error("bad escape \\" .. tostring(e)) end
					out[#out + 1] = rep
					i = i + 2
				end
			else
				out[#out + 1] = c
				i = i + 1
			end
		end
	end
	function value()
		ws()
		local c = s:sub(i, i)
		if c == "{" then
			local o = {}
			i = i + 1
			ws()
			if s:sub(i, i) == "}" then i = i + 1; return o end
			while true do
				ws()
				if s:sub(i, i) ~= '"' then error("expected string key") end
				local k = parse_str()
				ws()
				if s:sub(i, i) ~= ":" then error("expected ':'") end
				i = i + 1
				o[k] = value()
				ws()
				local d = s:sub(i, i)
				i = i + 1
				if d == "}" then return o end
				if d ~= "," then error("expected ',' or '}'") end
			end
		elseif c == "[" then
			local arr = {}
			i = i + 1
			ws()
			if s:sub(i, i) == "]" then i = i + 1; return arr end
			while true do
				arr[#arr + 1] = value()
				ws()
				local d = s:sub(i, i)
				i = i + 1
				if d == "]" then return arr end
				if d ~= "," then error("expected ',' or ']'") end
			end
		elseif c == '"' then
			return parse_str()
		elseif s:sub(i, i + 3) == "true" then
			i = i + 4
			return true
		elseif s:sub(i, i + 4) == "false" then
			i = i + 5
			return false
		elseif s:sub(i, i + 3) == "null" then
			i = i + 4
			return nil
		else
			local n = s:match("^-?%d+%.?%d*[eE][-+]?%d+", i) or s:match("^-?%d+%.?%d*", i)
			if not n or n == "" then error("unexpected token at " .. tostring(i)) end
			i = i + #n
			return tonumber(n)
		end
	end
	local ok, res = pcall(function()
		local v = value()
		ws()
		if i <= #s then error("trailing characters at " .. tostring(i)) end
		return v
	end)
	if not ok then return nil, res end
	return res
end

local function cmd_succeeded(rc)
	return rc == 0 or rc == true
end

local function read_all(path)
	local f = io.open(path, "rb")
	if not f then return "" end
	local data = f:read("*a") or ""
	f:close()
	return data
end

local function with_temp_dir(fn)
	local dir = os.tmpname()
	os.remove(dir)
	T.ok(cmd_succeeded(os.execute('mkdir -p "' .. dir .. '"')), "mkdir temp dir")
	local created = {}
	local out_path = dir .. "/__stdout.txt"
	local err_path = dir .. "/__stderr.txt"

	local ctx = { dir = dir }
	function ctx.write(name, text)
		local path = dir .. "/" .. name
		created[path] = true
		local f = assert(io.open(path, "wb"))
		assert(f:write(text))
		assert(f:close())
		return path
	end
	function ctx.run_analyzer(args_str)
		local cmd = 'python3 tools/analyze_assessments.py ' .. args_str
			.. ' >"' .. out_path .. '" 2>"' .. err_path .. '"'
		local rc = os.execute(cmd)
		return cmd_succeeded(rc), read_all(out_path), read_all(err_path)
	end
	function ctx.run_json(args_str)
		local ok, stdout, stderr = ctx.run_analyzer("--json " .. args_str)
		T.ok(ok, "analyze_assessments.py failed: " .. stderr)
		local parsed, jerr = json_decode(stdout)
		T.ok(parsed ~= nil, "JSON decode failed: " .. tostring(jerr) .. "\n" .. stdout)
		return parsed
	end

	local ok, err = pcall(fn, ctx)
	for path in pairs(created) do os.remove(path) end
	os.remove(out_path)
	os.remove(err_path)
	os.execute('rmdir "' .. dir .. '"')
	if not ok then error(err, 0) end
end

local function assert_close(actual, expected, tol, label)
	if expected == nil then
		T.eq(actual, nil, label .. " expected nil")
	else
		T.ok(type(actual) == "number", label .. " expected number, got " .. tostring(actual))
		local diff = math.abs(actual - expected)
		T.ok(diff <= tol, string.format(
			"%s diff %.3e exceeds %.1e (py=%s, lua=%s)",
			label, diff, tol, tostring(actual), tostring(expected)
		))
	end
end

local function assert_summary_parity(py_s, lua_s, label)
	T.eq(py_s.scope, lua_s.scope, label .. ".scope")
	T.eq(py_s.items, lua_s.items, label .. ".items")
	T.eq(py_s.n_pre, lua_s.n_pre, label .. ".n_pre")
	T.eq(py_s.n_post, lua_s.n_post, label .. ".n_post")
	T.eq(py_s.n_paired, lua_s.n_paired, label .. ".n_paired")
	T.eq(py_s.n_gain, lua_s.n_gain, label .. ".n_gain")
	T.eq(py_s.n_change, lua_s.n_change, label .. ".n_change")

	assert_close(py_s.mean_pre, lua_s.mean_pre, 1e-12, label .. ".mean_pre")
	assert_close(py_s.mean_post, lua_s.mean_post, 1e-12, label .. ".mean_post")
	assert_close(py_s.paired_mean_pre, lua_s.paired_mean_pre, 1e-12, label .. ".paired_mean_pre")
	assert_close(py_s.paired_mean_post, lua_s.paired_mean_post, 1e-12, label .. ".paired_mean_post")
	assert_close(py_s.hake_gain, lua_s.hake_gain, 1e-12, label .. ".hake_gain")
	assert_close(py_s.mean_gain, lua_s.mean_gain, 1e-12, label .. ".mean_gain")
	assert_close(py_s.mean_change, lua_s.mean_change, 1e-12, label .. ".mean_change")

	-- Accounting identities across paired and excluded buckets.
	T.eq(py_s.n_pre, py_s.n_paired + py_s.excluded.unpaired_pre_only.count, label .. " pre accounting")
	T.eq(py_s.n_post, py_s.n_paired + py_s.excluded.unpaired_post_only.count, label .. " post accounting")
	T.eq(
		py_s.n_paired,
		py_s.n_change + py_s.excluded.marx_cummings_floor_ceiling_ties.count,
		label .. " Marx-Cummings tie accounting"
	)
end

local function assert_list_eq(actual, expected, label)
	T.eq(#actual, #expected, label .. " length")
	for idx = 1, #expected do
		T.eq(actual[idx], expected[idx], label .. "[" .. idx .. "]")
	end
end

local function answer_first_n(rec, phase, item_list, n_correct, n_answered, t_val)
	local limit = n_answered or #item_list
	for idx = 1, limit do
		local it = item_list[idx]
		local choice
		if idx <= n_correct then
			choice = it.answer
		else
			-- Alternate between "I don't know yet" and wrong distractor 0 (or 1 if answer == 0).
			local idk = #it.options - 1
			local wrong = (it.answer == 0) and 1 or 0
			choice = (idx % 2 == 0) and idk or wrong
		end
		T.ok(A.answer(rec, phase, item_list, it.id, choice, t_val or 100))
	end
end

T.run("canonical item bank and empty export match content.lua and assess.lua", function()
	with_temp_dir(function(ctx)
		local tests_path = ctx.write("tests.csv", A.tests_csv({}, items))
		local py = ctx.run_json('"' .. tests_path .. '"')

		T.eq(py.total_test_rows, 0)
		T.eq(py.total_test_participants, 0)
		T.eq(py.predictions, nil)
		T.eq(py.discoveries, nil)

		-- Cross-check every canonical item against mods/crystalminer/content.lua and A.INTRO_IDS.
		T.eq(#py.item_bank.full_ids, #items)
		for idx, it in ipairs(items) do
			T.eq(py.item_bank.full_ids[idx], it.id)
			local pit = py.item_bank.items[idx]
			T.eq(pit.id, it.id)
			T.eq(pit.tag, it.tag)
			T.eq(pit.answer, it.answer)
			assert_list_eq(pit.options, it.options, "options:" .. it.id)
		end
		assert_list_eq(py.item_bank.intro_ids, A.INTRO_IDS, "INTRO_IDS")

		assert_summary_parity(py.scopes.full, A.summary({}, items, "full"), "empty.full")
		assert_summary_parity(py.scopes.intro, A.summary({}, items, "intro"), "empty.intro")
		T.eq(py.scopes.intro.n_reconstructed_from_full, 0)
	end)
end)

T.run("pure intro cohort matches assess.lua with ties, regressions, unpaired, and partials", function()
	local recs = {}

	-- Paired learners: improvement (1->4), regression (4->2), floor tie (0->0), ceiling tie (5->5), middle tie (3->3).
	recs.a = A.new("i_imp")
	answer_first_n(recs.a, "pre_intro", intro_items, 1, 5, 10)
	answer_first_n(recs.a, "post_intro", intro_items, 4, 5, 20)

	recs.b = A.new("i_reg")
	answer_first_n(recs.b, "pre_intro", intro_items, 4, 5, 10)
	answer_first_n(recs.b, "post_intro", intro_items, 2, 5, 20)

	recs.c = A.new("i_floor")
	answer_first_n(recs.c, "pre_intro", intro_items, 0, 5, 10)
	answer_first_n(recs.c, "post_intro", intro_items, 0, 5, 20)

	recs.d = A.new("i_ceil")
	answer_first_n(recs.d, "pre_intro", intro_items, 5, 5, 10)
	answer_first_n(recs.d, "post_intro", intro_items, 5, 5, 20)

	recs.e = A.new("i_midtie")
	answer_first_n(recs.e, "pre_intro", intro_items, 3, 5, 10)
	answer_first_n(recs.e, "post_intro", intro_items, 3, 5, 20)

	-- Unpaired pre_intro only (with partial 3/5 post_intro).
	recs.f = A.new("i_pre_only")
	answer_first_n(recs.f, "pre_intro", intro_items, 2, 5, 10)
	answer_first_n(recs.f, "post_intro", intro_items, 2, 3, 20)

	-- Unpaired post_intro only (with partial 4/5 pre_intro).
	recs.g = A.new("i_post_only")
	answer_first_n(recs.g, "pre_intro", intro_items, 2, 4, 10)
	answer_first_n(recs.g, "post_intro", intro_items, 5, 5, 20)

	with_temp_dir(function(ctx)
		local tests_path = ctx.write("tests.csv", A.tests_csv(recs, items))
		local py = ctx.run_json('"' .. tests_path .. '"')

		assert_summary_parity(py.scopes.intro, A.summary(recs, items, "intro"), "pure_intro.intro")
		assert_summary_parity(py.scopes.full, A.summary(recs, items, "full"), "pure_intro.full")

		T.eq(py.scopes.full.n_pre, 0)
		T.eq(py.scopes.full.n_post, 0)
		T.eq(py.scopes.full.n_paired, 0)
		T.eq(py.scopes.intro.n_reconstructed_from_full, 0)
		T.eq(py.scopes.intro.n_paired, 5)
		T.eq(py.scopes.intro.n_change, 3)

		local ex = py.scopes.intro.excluded
		assert_list_eq(ex.incomplete_pre_intro.participants, { "i_post_only" }, "inc_pre_intro")
		assert_list_eq(ex.incomplete_post_intro.participants, { "i_pre_only" }, "inc_post_intro")
		assert_list_eq(ex.unpaired_pre_only.participants, { "i_pre_only" }, "unpaired_pre")
		assert_list_eq(ex.unpaired_post_only.participants, { "i_post_only" }, "unpaired_post")
		assert_list_eq(ex.floor_ties.participants, { "i_floor" }, "floor_ties")
		assert_list_eq(ex.ceiling_ties.participants, { "i_ceil" }, "ceiling_ties")
		assert_list_eq(
			ex.marx_cummings_floor_ceiling_ties.participants,
			{ "i_ceil", "i_floor" },
			"mc_ties"
		)

		-- Participant table sorted by participant ID.
		T.eq(#py.scopes.intro.participants, 7)
		T.eq(py.scopes.intro.participants[1].participant, "i_ceil")
		T.eq(py.scopes.intro.participants[1].delta, 0)
		T.eq(py.scopes.intro.participants[3].participant, "i_imp")
		T.eq(py.scopes.intro.participants[3].pre_score, 1)
		T.eq(py.scopes.intro.participants[3].post_score, 4)
		T.eq(py.scopes.intro.participants[3].delta, 3)
	end)
end)

T.run("pure full cohort matches assess.lua without polluting intro and verifies item frequencies", function()
	local recs = {}

	-- Paired learners: 3->9, 11->7 (ceiling regression!), 0->0 (floor tie), 11->11 (ceiling tie), 6->6 (mid tie).
	recs.s1 = A.new("f_01")
	answer_first_n(recs.s1, "pre", items, 3, 11, 10)
	answer_first_n(recs.s1, "post", items, 9, 11, 20)

	recs.s2 = A.new("f_02")
	answer_first_n(recs.s2, "pre", items, 11, 11, 10)
	answer_first_n(recs.s2, "post", items, 7, 11, 20)

	recs.s3 = A.new("f_03")
	answer_first_n(recs.s3, "pre", items, 0, 11, 10)
	answer_first_n(recs.s3, "post", items, 0, 11, 20)

	recs.s4 = A.new("f_04")
	answer_first_n(recs.s4, "pre", items, 11, 11, 10)
	answer_first_n(recs.s4, "post", items, 11, 11, 20)

	recs.s5 = A.new("f_05")
	answer_first_n(recs.s5, "pre", items, 6, 11, 10)
	answer_first_n(recs.s5, "post", items, 6, 11, 20)

	-- Unpaired full pre only + partial 8/11 full post.
	recs.s6 = A.new("f_pre_only")
	answer_first_n(recs.s6, "pre", items, 4, 11, 10)
	answer_first_n(recs.s6, "post", items, 5, 8, 20)

	-- Partial 6/11 full pre + complete full post (unpaired post-only).
	recs.s7 = A.new("f_post_only")
	answer_first_n(recs.s7, "pre", items, 4, 6, 10)
	answer_first_n(recs.s7, "post", items, 10, 11, 20)

	with_temp_dir(function(ctx)
		local tests_path = ctx.write("crystalminer_tests.csv", A.tests_csv(recs, items))
		local py = ctx.run_json('"' .. tests_path .. '"')

		assert_summary_parity(py.scopes.full, A.summary(recs, items, "full"), "pure_full.full")
		assert_summary_parity(py.scopes.intro, A.summary(recs, items, "intro"), "pure_full.intro")

		-- Full-only learners never pollute intro counts.
		T.eq(py.scopes.intro.n_pre, 0)
		T.eq(py.scopes.intro.n_post, 0)
		T.eq(py.scopes.intro.n_paired, 0)

		-- Verify item-level frequencies sum to n_pre / n_post and match exact per-item accuracy.
		T.eq(#py.scopes.full.item_frequencies, 11)
		for idx, it in ipairs(items) do
			local freq = py.scopes.full.item_frequencies[idx]
			T.eq(freq.id, it.id)
			T.eq(freq.tag, it.tag)
			T.eq(freq.pre.n, py.scopes.full.n_pre)
			T.eq(freq.post.n, py.scopes.full.n_post)

			local sum_pre_choices, sum_post_choices = 0, 0
			for c = 1, #it.options do
				sum_pre_choices = sum_pre_choices + freq.pre.choice_counts[c]
				sum_post_choices = sum_post_choices + freq.post.choice_counts[c]
				T.eq(freq.pre.choices[tostring(c - 1)], freq.pre.choice_counts[c])
				T.eq(freq.post.choices[tostring(c - 1)], freq.post.choice_counts[c])
			end
			T.eq(sum_pre_choices, py.scopes.full.n_pre)
			T.eq(sum_post_choices, py.scopes.full.n_post)
			T.eq(freq.pre.correct, freq.pre.choice_counts[it.answer + 1])
			T.eq(freq.post.correct, freq.post.choice_counts[it.answer + 1])
			T.eq(freq.pre.idk, freq.pre.choice_counts[#it.options])
			T.eq(freq.post.idk, freq.post.choice_counts[#it.options])
			assert_close(freq.pre.pct_correct, 100 * freq.pre.correct / freq.pre.n, 1e-12, "pre_pct:" .. it.id)
			assert_close(freq.post.pct_correct, 100 * freq.post.correct / freq.post.n, 1e-12, "post_pct:" .. it.id)
		end
	end)
end)

T.run("mixed reconstruction, simultaneous full+intro, formula IDs, predictions, discoveries, and tags", function()
	local recs = {}

	-- 1. Reconstructed intro baseline from complete 11/11 full pre + post_intro (formula-prefixed IDs).
	recs.eq = A.new("=p_eq")
	answer_first_n(recs.eq, "pre", items, 2, 11, 10)
	answer_first_n(recs.eq, "post_intro", intro_items, 5, 5, 25)
	A.record_prediction(recs.eq, "mirror_plaza", 2, 2, 2, 15)
	A.record_prediction(recs.eq, "mirror_plaza", 2, 1, 2, 16) -- special position (1 < 2), wrong guess

	recs.minus = A.new("-p_minus")
	answer_first_n(recs.minus, "pre", items, 4, 11, 10)
	answer_first_n(recs.minus, "post_intro", intro_items, 3, 5, 25)
	A.record_prediction(recs.minus, "fourfold_tower", 1, 1, 4, 18) -- special position, correct

	-- 2. Learner with BOTH complete full (pre + post) AND complete intro (pre_intro + post_intro).
	recs.both = A.new("@p_both")
	answer_first_n(recs.both, "pre", items, 3, 11, 10)
	answer_first_n(recs.both, "post", items, 10, 11, 40)
	answer_first_n(recs.both, "pre_intro", intro_items, 1, 5, 11)
	answer_first_n(recs.both, "post_intro", intro_items, 4, 5, 22)
	A.record_prediction(recs.both, "fourfold_tower", 4, 4, 4, 19)

	-- 3. Learner with complete full (pre + post) AND post_intro (reconstructed intro + paired full!).
	recs.shared_pre = A.new("+p_plus")
	answer_first_n(recs.shared_pre, "pre", items, 5, 11, 10)
	answer_first_n(recs.shared_pre, "post", items, 9, 11, 50)
	answer_first_n(recs.shared_pre, "post_intro", intro_items, 5, 5, 24)

	-- 4. Pure intro pair with tab/CR and literal-leading-apostrophe IDs.
	recs.tab = A.new("\tp_tab")
	answer_first_n(recs.tab, "pre_intro", intro_items, 0, 5, 10)
	answer_first_n(recs.tab, "post_intro", intro_items, 4, 5, 20)

	recs.cr = A.new("\rp_cr")
	answer_first_n(recs.cr, "pre_intro", intro_items, 2, 5, 10)
	answer_first_n(recs.cr, "post_intro", intro_items, 5, 5, 20)

	recs.quote = A.new("'p_literal_quote")
	answer_first_n(recs.quote, "pre_intro", intro_items, 1, 5, 10)
	answer_first_n(recs.quote, "post_intro", intro_items, 3, 5, 20)

	local disc_map = {
		eq = { copper = true, diamond = true },
		both = { copper = true, ["=special_disc"] = true },
		quote = { perovskite = true },
	}

	with_temp_dir(function(ctx)
		local names_a = LM.export_filenames("pilot_A")
		local tests_a = ctx.write(names_a.tests, A.tests_csv(recs, items))
		ctx.write(names_a.predictions, A.predictions_csv(recs))
		ctx.write(names_a.discoveries, A.discoveries_csv(recs, disc_map))

		-- Decoy differently-tagged sibling files in the same folder must NOT be mixed into pilot_A.
		ctx.write("crystalminer_predictions_other.csv", "participant,region,guess,actual,operations,correct,time\np_x,mirror_plaza,2,2,2,1,1\n")
		ctx.write("predictions.csv", "participant,region,guess,actual,operations,correct,time\np_y,mirror_plaza,2,2,2,1,1\n")

		local py = ctx.run_json('"' .. tests_a .. '"')

		assert_summary_parity(py.scopes.full, A.summary(recs, items, "full"), "mixed.full")
		assert_summary_parity(py.scopes.intro, A.summary(recs, items, "intro"), "mixed.intro")

		-- 3 intro pairs came from pre_intro (@p_both, \tp_tab, \rp_cr, 'p_literal_quote -> 4)
		-- and 3 came from complete 11-item full pre (=p_eq, -p_minus, +p_plus -> 3).
		T.eq(py.scopes.intro.n_paired, 7)
		T.eq(py.scopes.intro.n_reconstructed_from_full, 3)

		-- Verify exact formula-prefix unstripping on participant IDs (and preservation of "'p_literal_quote").
		local seen_ids = {}
		for _, p in ipairs(py.scopes.intro.participants) do
			seen_ids[p.participant] = p
		end
		T.ok(seen_ids["=p_eq"] and seen_ids["=p_eq"].reconstructed_from_full == true)
		T.ok(seen_ids["-p_minus"] and seen_ids["-p_minus"].reconstructed_from_full == true)
		T.ok(seen_ids["+p_plus"] and seen_ids["+p_plus"].reconstructed_from_full == true)
		T.ok(seen_ids["@p_both"] and seen_ids["@p_both"].reconstructed_from_full == false)
		T.ok(seen_ids["\tp_tab"] ~= nil)
		T.ok(seen_ids["\rp_cr"] ~= nil)
		T.ok(seen_ids["'p_literal_quote"] ~= nil, "literal leading apostrophe must not be stripped")

		-- Verify predictions summary: all attempts (4 total, 3 correct = 75%) vs first attempt
		-- per (participant, region) (=p_eq repeated mirror_plaza: t=15 right, t=16 wrong -> 3/3 = 100%).
		T.ok(py.predictions ~= nil)
		T.eq(py.predictions.total, 4)
		T.eq(py.predictions.participants, 3)
		T.eq(py.predictions.correct, 3)
		assert_close(py.predictions.accuracy, 0.75, 1e-12, "predictions.accuracy")
		assert_close(py.predictions.pct_correct, 75.0, 1e-12, "predictions.pct_correct")
		T.eq(py.predictions.special_position_total, 2)
		T.eq(py.predictions.special_position_correct, 1)
		T.eq(py.predictions.by_region.mirror_plaza.total, 2)
		T.eq(py.predictions.by_region.mirror_plaza.correct, 1)
		assert_close(py.predictions.by_region.mirror_plaza.pct_correct, 50.0, 1e-12, "mirror_plaza.pct")
		T.eq(py.predictions.by_region.fourfold_tower.total, 2)
		T.eq(py.predictions.by_region.fourfold_tower.correct, 2)
		assert_close(py.predictions.by_region.fourfold_tower.pct_correct, 100.0, 1e-12, "fourfold_tower.pct")

		T.eq(py.predictions.repeated_attempts, 1)
		T.eq(py.predictions.participants_with_repeats, 1)
		T.eq(py.predictions.first_attempt.total, 3)
		T.eq(py.predictions.first_attempt.participants, 3)
		T.eq(py.predictions.first_attempt.correct, 3)
		assert_close(py.predictions.first_attempt.accuracy, 1.0, 1e-12, "first_attempt.accuracy")
		assert_close(py.predictions.first_attempt.pct_correct, 100.0, 1e-12, "first_attempt.pct")
		T.eq(py.predictions.first_attempt.special_position_total, 1)
		T.eq(py.predictions.first_attempt.special_position_correct, 1)
		T.eq(py.predictions.first_attempt.by_region.mirror_plaza.total, 1)
		T.eq(py.predictions.first_attempt.by_region.mirror_plaza.correct, 1)
		assert_close(py.predictions.first_attempt.by_region.mirror_plaza.pct_correct, 100.0, 1e-12, "first.mirror")
		T.eq(py.predictions.all_attempts.total, 4)
		T.eq(py.predictions.all_attempts.correct, 3)
		assert_close(py.predictions.all_attempts.pct_correct, 75.0, 1e-12, "all_attempts.pct")

		-- Verify discoveries summary and formula-prefix unescaping on discovery IDs.
		T.ok(py.discoveries ~= nil)
		T.eq(py.discoveries.total, 5)
		T.eq(py.discoveries.participants, 3)
		T.eq(py.discoveries.by_discovery.copper, 2)
		T.eq(py.discoveries.by_discovery.diamond, 1)
		T.eq(py.discoveries.by_discovery.perovskite, 1)
		T.eq(py.discoveries.by_discovery["=special_disc"], 1)
		assert_list_eq(py.discoveries.by_participant["=p_eq"], { "copper", "diamond" }, "disc:=p_eq")

		-- Also verify tests_<tag>.csv auto-discovery and default Markdown output mode.
		local short_tests = ctx.write("tests_sec2.csv", A.tests_csv(recs, items))
		ctx.write("predictions_sec2.csv", A.predictions_csv(recs))
		ctx.write("discoveries_sec2.csv", A.discoveries_csv(recs, disc_map))
		local py_short = ctx.run_json('"' .. short_tests .. '"')
		T.eq(py_short.predictions.total, 4)
		T.eq(py_short.discoveries.total, 5)

		local ok_md, md_out, md_err = ctx.run_analyzer('"' .. short_tests .. '"')
		T.ok(ok_md, md_err)
		T.ok(md_out:find("20 percentage points", 1, true) ~= nil, "formative 5-item note in report")
		T.ok(md_out:find("Supplementary Descriptive Normalized Metrics", 1, true) ~= nil)
		T.ok(md_out:find("Multiplicity Predictions Summary", 1, true) ~= nil)
		T.ok(md_out:find("Gallery 3 Clue Discoveries Summary", 1, true) ~= nil)
	end)
end)

T.run("F01 Python analyzer excludes incomplete 5/11 and 10/11 full pre-tests from intro pairing", function()
	-- Learner 1: answered ONLY the 5 INTRO_IDS in phase "pre" (5/11 incomplete full pre!) + complete post_intro.
	local r_inc5 = A.new("p_inc5")
	for _, it in ipairs(intro_items) do
		T.ok(A.answer(r_inc5, "pre", items, it.id, 0, 10))
		T.ok(A.answer(r_inc5, "post_intro", intro_items, it.id, it.answer, 20))
	end

	-- Learner 2: answered 10 of 11 full items in "pre" (missing lattice_cscl) + complete post_intro.
	local r_inc10 = A.new("p_inc10")
	answer_first_n(r_inc10, "pre", items, 5, 10, 10)
	answer_first_n(r_inc10, "post_intro", intro_items, 5, 5, 20)

	-- Learner 3: answered all 11 of 11 full items in "pre" + complete post_intro (eligible baseline).
	local r_full11 = A.new("p_full11")
	answer_first_n(r_full11, "pre", items, 2, 11, 10)
	answer_first_n(r_full11, "post_intro", intro_items, 5, 5, 20)

	with_temp_dir(function(ctx)
		-- Standalone 5/11 case: n_paired MUST be 0.
		local single_path = ctx.write("tests_inc5.csv", A.tests_csv({ a = r_inc5 }, items))
		local py_single = ctx.run_json('"' .. single_path .. '"')
		T.eq(py_single.scopes.intro.n_pre, 0)
		T.eq(py_single.scopes.intro.n_post, 1)
		T.eq(py_single.scopes.intro.n_paired, 0)
		T.eq(py_single.scopes.intro.n_reconstructed_from_full, 0)
		assert_list_eq(py_single.scopes.intro.excluded.incomplete_pre.participants, { "p_inc5" }, "inc_pre_5")
		assert_list_eq(
			py_single.scopes.intro.excluded.incomplete_full_pre_for_intro.participants,
			{ "p_inc5" },
			"f01_excl_5"
		)

		-- Combined 5/11 + 10/11 + 11/11 cohort: only p_full11 pairs.
		local mix_recs = { a = r_inc5, b = r_inc10, c = r_full11 }
		local mix_path = ctx.write("tests_mix.csv", A.tests_csv(mix_recs, items))
		local py_mix = ctx.run_json('"' .. mix_path .. '"')
		T.eq(py_mix.scopes.intro.n_pre, 1)
		T.eq(py_mix.scopes.intro.n_post, 3)
		T.eq(py_mix.scopes.intro.n_paired, 1)
		T.eq(py_mix.scopes.intro.n_reconstructed_from_full, 1)
		assert_list_eq(
			py_mix.scopes.intro.excluded.incomplete_full_pre_for_intro.participants,
			{ "p_inc10", "p_inc5" },
			"f01_excl_mix"
		)
	end)
end)

T.run("F01 cross-language parity: assess.lua and Python agree on incomplete 5/11 and 10/11 full pre-tests", function()
	local r_inc5 = A.new("p_inc5")
	for _, it in ipairs(intro_items) do
		T.ok(A.answer(r_inc5, "pre", items, it.id, 0, 10))
		T.ok(A.answer(r_inc5, "post_intro", intro_items, it.id, it.answer, 20))
	end

	local r_inc10 = A.new("p_inc10")
	answer_first_n(r_inc10, "pre", items, 5, 10, 10)
	answer_first_n(r_inc10, "post_intro", intro_items, 5, 5, 20)

	local r_full11 = A.new("p_full11")
	answer_first_n(r_full11, "pre", items, 2, 11, 10)
	answer_first_n(r_full11, "post_intro", intro_items, 5, 5, 20)

	with_temp_dir(function(ctx)
		local single_recs = { a = r_inc5 }
		local single_path = ctx.write("tests_inc5.csv", A.tests_csv(single_recs, items))
		local py_single = ctx.run_json('"' .. single_path .. '"')
		local lua_single_intro = A.summary(single_recs, items, "intro")
		T.eq(py_single.scopes.intro.n_paired, 0, "py_single.intro.n_paired")
		T.eq(lua_single_intro.n_paired, 0, "lua_single.intro.n_paired (F01)")
		assert_summary_parity(py_single.scopes.intro, lua_single_intro, "f01_single.intro")
		assert_summary_parity(py_single.scopes.full, A.summary(single_recs, items, "full"), "f01_single.full")

		local mix_recs = { a = r_inc5, b = r_inc10, c = r_full11 }
		local mix_path = ctx.write("tests_mix.csv", A.tests_csv(mix_recs, items))
		local py_mix = ctx.run_json('"' .. mix_path .. '"')
		assert_summary_parity(py_mix.scopes.intro, A.summary(mix_recs, items, "intro"), "f01_mix.intro")
		assert_summary_parity(py_mix.scopes.full, A.summary(mix_recs, items, "full"), "f01_mix.full")
	end)
end)

T.run("CLI flags (--predictions, --discoveries, directory input) and malformed CSV rejection", function()
	local r = A.new("p_cli")
	answer_first_n(r, "pre_intro", intro_items, 2, 5, 10)
	answer_first_n(r, "post_intro", intro_items, 4, 5, 20)
	A.record_prediction(r, "mirror_plaza", 2, 2, 2, 15)

	with_temp_dir(function(ctx)
		ctx.write("crystalminer_tests.csv", A.tests_csv({ a = r }, items))
		local custom_pred = ctx.write("custom_pred.csv", A.predictions_csv({ a = r }))
		local custom_disc = ctx.write("custom_disc.csv", A.discoveries_csv({ a = r }, { a = { iron = true } }))

		-- Directory argument resolves crystalminer_tests.csv; explicit flags override auto-discovery.
		local py = ctx.run_json(
			'--predictions "' .. custom_pred .. '" --discoveries "' .. custom_disc .. '" "' .. ctx.dir .. '"'
		)
		T.eq(py.scopes.intro.n_paired, 1)
		T.eq(py.predictions.total, 1)
		T.eq(py.predictions.correct, 1)
		T.eq(py.discoveries.total, 1)
		T.eq(py.discoveries.by_discovery.iron, 1)

		-- Malformed CSVs fail with non-zero exit and clear error message.
		local bad_cols = ctx.write("bad_cols.csv", "participant,phase\np1,pre\n")
		local ok1, _, err1 = ctx.run_analyzer('"' .. bad_cols .. '"')
		T.eq(ok1, false, "missing columns must fail")
		T.ok(err1:find("missing required CSV columns", 1, true) ~= nil, err1)

		local bad_choice = ctx.write(
			"bad_choice.csv",
			"participant,phase,item,tag,choice,correct,time,scope\np1,pre,order4,group order,99,0,10,full\n"
		)
		local ok2, _, err2 = ctx.run_analyzer('"' .. bad_choice .. '"')
		T.eq(ok2, false, "out-of-range choice must fail")
		T.ok(err2:find("out of range", 1, true) ~= nil, err2)

		local bad_item = ctx.write(
			"bad_item.csv",
			"participant,phase,item,tag,choice,correct,time,scope\np1,pre,not_an_item,unknown,0,0,10,full\n"
		)
		local ok3, _, err3 = ctx.run_analyzer('"' .. bad_item .. '"')
		T.eq(ok3, false, "unknown item_id must fail")
		T.ok(err3:find("unknown item", 1, true) ~= nil, err3)

		-- Mismatched choice vs correct (order4 answer is 2: choice=0 with correct=1, or choice=2 with correct=0).
		local bad_cor1 = ctx.write(
			"bad_cor1.csv",
			"participant,phase,item,tag,choice,correct,time,scope\np1,pre,order4,group order,0,1,10,full\n"
		)
		local ok4, _, err4 = ctx.run_analyzer('"' .. bad_cor1 .. '"')
		T.eq(ok4, false, "wrong choice marked correct=1 must fail")
		T.ok(err4:find("does not match", 1, true) ~= nil, err4)

		local bad_cor0 = ctx.write(
			"bad_cor0.csv",
			"participant,phase,item,tag,choice,correct,time,scope\np1,pre,order4,group order,2,0,10,full\n"
		)
		local ok5, _, err5 = ctx.run_analyzer('"' .. bad_cor0 .. '"')
		T.eq(ok5, false, "right choice marked correct=0 must fail")
		T.ok(err5:find("does not match", 1, true) ~= nil, err5)

		-- Duplicate (participant, discovery) rows in discoveries.csv are deduplicated (matching assess.lua set semantics).
		local dup_disc = ctx.write(
			"dup_disc.csv",
			"participant,discovery\np01,rocksalt\np01,rocksalt\np02,rocksalt\np01,copper\np01,copper\n"
		)
		local py_dup = ctx.run_json('--discoveries "' .. dup_disc .. '" "' .. ctx.dir .. '"')
		T.eq(py_dup.discoveries.total, 3, "duplicate discovery rows deduplicated")
		T.eq(py_dup.discoveries.participants, 2)
		T.eq(py_dup.discoveries.by_discovery.rocksalt, 2)
		T.eq(py_dup.discoveries.by_discovery.copper, 1)
		assert_list_eq(py_dup.discoveries.by_participant.p01, { "copper", "rocksalt" }, "dedup p01")
		assert_list_eq(py_dup.discoveries.by_participant.p02, { "rocksalt" }, "dedup p02")
	end)
end)

T.run("predictions separate first-attempt accuracy from repeated /predict attempts", function()
	-- Exact third-audit regression example: wrong first attempt (t=100), right repeat (t=101).
	local demo = A.new("demo")
	A.record_prediction(demo, "mirror", 1, 2, 2, 100)
	A.record_prediction(demo, "mirror", 2, 2, 2, 101)

	local lua_stats = A.prediction_stats(demo)
	T.eq(lua_stats.first_correct, 0)
	T.eq(lua_stats.first_total, 1)
	T.eq(lua_stats.all_correct, 1)
	T.eq(lua_stats.all_total, 2)
	T.eq(LM.format_prediction_cell(demo), "0/1 (1/2 all)")

	-- Equal-timestamp tie-breaking (first submitted row wins) and out-of-order CSV timestamps.
	local tie = A.new("tie_user")
	A.record_prediction(tie, "mirror", 1, 2, 2, 200) -- first submitted at t=200 (wrong)
	A.record_prediction(tie, "mirror", 2, 2, 2, 200) -- second submitted at t=200 (right)
	A.record_prediction(tie, "fourfold_tower", 4, 4, 4, 210) -- later row (right)
	A.record_prediction(tie, "fourfold_tower", 2, 4, 4, 205) -- earlier timestamp out of order (wrong)

	local tie_lua = A.prediction_stats(tie)
	T.eq(tie_lua.first_correct, 0)
	T.eq(tie_lua.first_total, 2)
	T.eq(tie_lua.all_correct, 2)
	T.eq(tie_lua.all_total, 4)

	with_temp_dir(function(ctx)
		-- 1. Exact single-participant audit example (demo: 0% first-attempt, 50% all-attempt).
		local t1 = ctx.write("crystalminer_tests_demo.csv", A.tests_csv({ d = demo }, items))
		ctx.write("crystalminer_predictions_demo.csv", A.predictions_csv({ d = demo }))
		local py_demo = ctx.run_json('"' .. t1 .. '"')

		T.eq(py_demo.predictions.participants, 1)
		T.eq(py_demo.predictions.total, 2)
		assert_close(py_demo.predictions.pct_correct, 50.0, 1e-12, "demo.all.pct")
		T.eq(py_demo.predictions.repeated_attempts, 1)
		T.eq(py_demo.predictions.participants_with_repeats, 1)

		T.eq(py_demo.predictions.first_attempt.participants, 1)
		T.eq(py_demo.predictions.first_attempt.total, 1)
		T.eq(py_demo.predictions.first_attempt.correct, 0)
		assert_close(py_demo.predictions.first_attempt.accuracy, 0.0, 1e-12, "demo.first.acc")
		assert_close(py_demo.predictions.first_attempt.pct_correct, 0.0, 1e-12, "demo.first.pct")
		T.eq(py_demo.predictions.first_attempt.by_region.mirror.total, 1)
		T.eq(py_demo.predictions.first_attempt.by_region.mirror.correct, 0)
		assert_close(py_demo.predictions.first_attempt.by_region.mirror.pct_correct, 0.0, 1e-12, "demo.first.mirror")

		T.eq(py_demo.predictions.all_attempts.total, 2)
		T.eq(py_demo.predictions.all_attempts.correct, 1)
		assert_close(py_demo.predictions.all_attempts.pct_correct, 50.0, 1e-12, "demo.all_attempts.pct")
		T.eq(py_demo.predictions.all_attempts.by_region.mirror.total, 2)
		T.eq(py_demo.predictions.all_attempts.by_region.mirror.correct, 1)
		assert_close(py_demo.predictions.all_attempts.by_region.mirror.pct_correct, 50.0, 1e-12, "demo.all.mirror")

		-- Verify Markdown report surfaces both metrics distinctly.
		local ok_md, md_out = ctx.run_analyzer('"' .. t1 .. '"')
		T.eq(ok_md, true)
		T.ok(md_out:find("First-attempt accuracy", 1, true) ~= nil, md_out)
		T.ok(md_out:find("0/1 (0.0%)", 1, true) ~= nil, md_out)
		T.ok(md_out:find("All-attempt accuracy", 1, true) ~= nil, md_out)
		T.ok(md_out:find("1/2 (50.0%)", 1, true) ~= nil, md_out)

		-- 2. Equal-timestamp and out-of-order timestamp parity between Lua and Python.
		local t2 = ctx.write("crystalminer_tests_tie.csv", A.tests_csv({ d = demo, t = tie }, items))
		ctx.write("crystalminer_predictions_tie.csv", A.predictions_csv({ d = demo, t = tie }))
		local py_tie = ctx.run_json('"' .. t2 .. '"')

		T.eq(py_tie.predictions.first_attempt.total, lua_stats.first_total + tie_lua.first_total)
		T.eq(py_tie.predictions.first_attempt.correct, lua_stats.first_correct + tie_lua.first_correct)
		T.eq(py_tie.predictions.all_attempts.total, lua_stats.all_total + tie_lua.all_total)
		T.eq(py_tie.predictions.all_attempts.correct, lua_stats.all_correct + tie_lua.all_correct)
		T.eq(py_tie.predictions.repeated_attempts, 3)
		T.eq(py_tie.predictions.participants_with_repeats, 2)
	end)
end)

T.finish()
