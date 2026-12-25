package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local L = require("lessons")
local T = require("testlib")
local content = require("content")

print("content")

-- Crystal class (point group of the linear parts) of each space-group and plane-group region.
-- A floor pattern's mirror lines are vertical mirror planes in 3D, so pmm and pgg have class mm2.
local SPACE_GROUP_CLASS = { P1 = "1", P2_1 = "2", P4_1 = "4", Pa = "m", pmm = "mm2", pgg = "mm2", p4 = "4", p4g = "4mm" }

local function region(id)
	return S.region(L.region_spec(L.area(content, id)))
end

T.run("every region builds and has the symmetry its name claims", function()
	for _, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		local found = S.identify(S.linear_parts(r.group)).symbol
		local expected = a.hidden or (a.periodic and SPACE_GROUP_CLASS[a.symbol]) or a.symbol
		T.eq(found, expected, a.id)
	end
end)

T.run("group orders stated in quizzes match the engine", function()
	local orders = { mirror_plaza = 2, twofold_yard = 2, fourfold_tower = 4, twin_mirrors = 4,
		monoclinic_cube = 4, square_court = 8, orthorhombic_cube = 8, diagonal_cube = 3, kaleidoscope = 48,
		bar_three_room = 6 }
	for id, n in pairs(orders) do T.eq(#region(id).group.ops, n, id) end
	local hall = L.area(content, "translation_hall")
	T.eq(#S.images(region("translation_hall"), hall.at[1], hall.at[2], hall.at[3]), 27, "translation hall")
	-- Floor tilings: copies per cell (the quiz answers) times the number of cells, for a node in
	-- general position.
	for id, per_cell in pairs({ mirror_tiles = 4, glide_tiles = 4, pinwheel_tiles = 4, weave_tiles = 8 }) do
		local a = L.area(content, id)
		local cells = a.periodic.counts[1] * a.periodic.counts[2] * a.periodic.counts[3]
		T.eq(#S.images(region(id), a.at[1] + 1, a.at[2], a.at[3] + 2), per_cell * cells, id)
	end
end)

T.run("quiz answers point at an option and explain why", function()
	local total = 0
	for t = 0, L.max_tier(content) do
		for _, q in ipairs(L.questions_for_tier(content, t)) do
			total = total + 1
			T.ok(q.answer >= 0 and q.answer < #q.options, q.id)
			T.ok(q.why and #q.why > 0, q.id)
			T.ok(type(q.hint) == "string" and #q.hint >= 20, q.id .. " has diagnostic hint")
			if q.id:find("^mystery_lab%.") then
				T.eq(q.hint:lower():find("4/m", 1, true), nil, q.id .. " hint must not spoil 4/m")
			end
		end
	end
	T.eq(total, 40, "all 40 quiz items (Tier 0-4) checked for hints")
end)

T.run("every tier below the top has questions", function()
	for t = 0, L.max_tier(content) - 1 do T.ok(#L.questions_for_tier(content, t) > 0, "tier " .. t) end
end)

T.run("regions do not overlap each other or the gate", function()
	local boxes = {}
	for _, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		boxes[#boxes + 1] = { a.id, r.min, r.size }
	end
	local g = content.gate.at
	boxes[#boxes + 1] = { "gate", { g[1] - 3, g[2], g[3] - 5 }, { 58, 10, 10 } }
	for i = 1, #boxes do
		for j = i + 1, #boxes do
			local a, b = boxes[i], boxes[j]
			local apart = false
			for _, k in ipairs({ 1, 3 }) do
				if a[2][k] + a[3][k] + 3 <= b[2][k] or b[2][k] + b[3][k] + 3 <= a[2][k] then apart = true end
			end
			T.ok(apart, a[1] .. " overlaps " .. b[1])
		end
	end
end)

T.run("challenge targets can be built on the grid", function()
	for _, a in ipairs(content.regions) do
		for _, c in ipairs(a.challenges or {}) do T.ok(S.fits_grid(S.point_group(c.target).group), c.target) end
	end
end)

T.run("answering every question walks through the tiers", function()
	local p = L.new_progress()
	for t = 0, L.max_tier(content) - 1 do
		T.eq(p.tier, t)
		local qs = L.questions_for_tier(content, t)
		for i, q in ipairs(qs) do T.eq(L.record_correct(content, p, q.id), i == #qs, q.id) end
	end
	T.eq(p.tier, L.max_tier(content))
end)

T.run("gate questions carry their display and a hint into the game", function()
	local qs = L.questions(content.gate, 0)
	T.eq(qs[1].display, "A")
	T.ok(qs[1].hint and #qs[1].hint > 0, "hint")
	local G = loadfile("mods/crystalminer/gate.lua")(S)
	local letters = {}
	for _, d in ipairs(G.displays(content.gate.at)) do letters[d.letter] = true end
	for _, q in ipairs(qs) do T.ok(not q.display or letters[q.display], q.id) end
end)

T.run("question ids round-trip", function()
	local q = L.questions_for_tier(content, 0)[1]
	T.eq(L.question(content, q.id).q, q.q)
	T.eq(L.question(content, "nonsense"), nil)
end)

T.run("explanations grow with tier", function()
	local m = L.area(content, "mirror_plaza")
	T.ok(#L.explanation(m, 1) < #L.explanation(m, 3))
	T.eq(#L.explanation(m, 0), 0)
end)

T.run("scientific accuracy checks on glossary, history, controls and assessment items", function()
	-- P3-5: achiral glossary definition includes improper symmetry / rotoinversion (-4).
	local chiral_entry
	for _, g in ipairs(content.glossary) do
		if g:find("^Chiral:") then chiral_entry = g end
	end
	T.ok(chiral_entry ~= nil, "chiral glossary entry present")
	T.ok(chiral_entry:find("improper", 1, true) and chiral_entry:find("-4", 1, true),
		"achiral definition includes improper symmetry and -4 rotoinversion")
	-- P3-10: 1982 history panel notes 10-fold diffraction spots from 5-fold symmetry (Friedel's law).
	local h1982
	for _, h in ipairs(content.lobby.history) do
		if h.year == "1982" then h1982 = h end
	end
	T.ok(h1982 and h1982.text:find("5-fold", 1, true) and h1982.text:find("10-fold", 1, true)
		and h1982.text:find("Friedel", 1, true), "1982 panel explains 5-fold / 10-fold diffraction (Friedel's law)")
	-- P4-20: onboarding controls include K (fly), J (fast), I (progress), and left-click/punch.
	local intro_text = table.concat(content.intro, " ")
	for _, text in ipairs({ intro_text, content.lobby.welcome }) do
		T.ok(text:find("K to fly", 1, true) and text:find("J", 1, true)
			and text:find("I", 1, true) and text:find("punch", 1, true), "controls hint present")
	end
	-- All 11 assessment items have unique ids, valid answers, and "I don't know yet" last.
	local seen, by_id = {}, {}
	T.eq(#content.assessment.items, 11, "11 assessment items")
	for _, it in ipairs(content.assessment.items) do
		T.ok(not seen[it.id], "unique assessment id " .. it.id)
		seen[it.id] = true
		by_id[it.id] = it
		T.ok(it.answer >= 0 and it.answer < #it.options - 1, it.id .. " answer is a substantive option")
		T.eq(it.options[#it.options], "I don't know yet", it.id .. " last option")
	end
	-- [SCI-BUG] #6 & Pedagogy #3: rotoinversion avoids claiming -4 has no other symmetry; restriction specifies periodic crystal.
	T.eq(by_id.rotoinversion.q:find("no other symmetry", 1, true), nil, "rotoinversion avoids self-contradiction")
	T.ok(by_id.rotoinversion.q:find("beyond what '-4' forces", 1, true) ~= nil, "rotoinversion clarifies forced closure")
	T.eq(by_id.rotoinversion.answer, 1, "rotoinversion answer index preserved")
	T.ok(by_id.restriction.q:find("Can a repeating (periodic) crystal have a 5-fold rotation axis?", 1, true) ~= nil,
		"restriction stem aligns with periodic crystal vs quasicrystal distinction")
	T.eq(by_id.restriction.answer, 1, "restriction answer index preserved")
	-- quiz_review.label stays free of formspec-escaped punctuation so selftest literal find stays exact.
	T.eq(content.quiz_review.label:find("[,;%[%]\\<>]"), nil, "quiz_review.label has no formspec-escaped chars")
end)

local function read_text_file(path)
	local f = assert(io.open(path, "r"))
	local s = f:read("*a")
	f:close()
	return s
end

T.run("R2-09: settingtypes.txt provider API key env names match tutor.lua", function()
	local Tutor = assert(loadfile("mods/crystalminer/tutor.lua"))(S, content)
	local st = read_text_file("settingtypes.txt")
	T.eq(st:find("FIREWORKS_AI_KEY", 1, true), nil,
		"settingtypes.txt must not list stale FIREWORKS_AI_KEY")
	T.ok(st:find("FIREWORKS_AI_API_KEY", 1, true) ~= nil,
		"settingtypes.txt must document FIREWORKS_AI_API_KEY")
	for _, pid in ipairs({
		"deepseek", "anthropic", "openai", "gemini", "groq", "mistral",
		"openrouter", "together_ai", "xai", "fireworks_ai", "perplexity", "cerebras",
	}) do
		local p = Tutor.PROVIDERS[pid]
		T.ok(p and type(p.env) == "string", "provider " .. pid .. " has env key")
		T.ok(st:find(p.env, 1, true) ~= nil,
			"settingtypes.txt documents " .. p.env .. " for " .. pid)
		local cfg, err = Tutor.config(
			function(k)
				if k == "crystalminer.tutor_model" then return pid .. "/test-model" end
				return nil
			end,
			function(e)
				if e == p.env then return "secret-for-" .. pid end
				return nil
			end
		)
		T.eq(err, nil, pid .. " Tutor.config succeeds with documented env " .. p.env)
		T.ok(cfg ~= nil and cfg.api_key == "secret-for-" .. pid, pid .. " api_key resolved from " .. p.env)
	end
end)

T.run("R2-17: offline tutor notice, .env.example, and tutorials match current docs, counts, landmarks, and compass HUD", function()
	-- 1. content.tutor.off and .env.example point to docs/how-to/ai-and-live-exhibits.md (not removed README heading).
	T.eq(content.tutor.off:find("Optional networked features", 1, true), nil,
		"content.tutor.off must not cite removed README heading 'Optional networked features'")
	T.ok(content.tutor.off:find("docs/how-to/ai-and-live-exhibits.md", 1, true) ~= nil,
		"content.tutor.off references docs/how-to/ai-and-live-exhibits.md")
	T.ok(content.tutor.off:find("/support", 1, true) ~= nil,
		"content.tutor.off mentions /support")

	local env_ex = read_text_file(".env.example")
	T.eq(env_ex:find("Optional networked features", 1, true), nil,
		".env.example must not cite removed README heading 'Optional networked features'")
	T.ok(env_ex:find("docs/how-to/ai-and-live-exhibits.md", 1, true) ~= nil,
		".env.example references docs/how-to/ai-and-live-exhibits.md")

	-- 2. docs/tutorials/teachers.md reflects 26 lecterns, 37 immortal NPCs, /home, and Town/Mine /goto landmarks.
	local Roster = require("npc_roster")
	T.eq(#Roster.list, 37, "roster has 37 NPCs")
	local teachers = read_text_file("docs/tutorials/teachers.md")
	T.eq(teachers:find("15 museum/campus lecterns", 1, true), nil,
		"teachers.md must not list stale 15 lecterns")
	T.ok(teachers:find("26 ", 1, true) ~= nil and teachers:find("lecterns", 1, true) ~= nil,
		"teachers.md lists 26 lecterns")
	T.eq(teachers:find("All 27 NPCs", 1, true), nil,
		"teachers.md must not list stale 27 NPCs")
	T.ok(teachers:find("All 37 NPCs", 1, true) ~= nil,
		"teachers.md lists All 37 NPCs")
	T.ok(teachers:find("`/home`", 1, true) ~= nil,
		"teachers.md documents /home")
	for _, lm in ipairs({ "market", "clocktower", "synchrotron", "glasshouse", "mine", "geodes", "belltower", "artisans" }) do
		T.ok(teachers:find("`" .. lm .. "`", 1, true) ~= nil,
			"teachers.md documents Symmetry Town/Mine /goto landmark `" .. lm .. "`")
	end

	-- 3. docs/tutorials/learners.md describes the below-minimap Navigation & Compass bar.
	local learners = read_text_file("docs/tutorials/learners.md")
	T.eq(learners:find("top-center Navigation & Compass bar", 1, true), nil,
		"learners.md must not call the compass HUD 'top-center'")
	T.ok(learners:find("below-minimap Navigation & Compass bar", 1, true) ~= nil,
		"learners.md describes the below-minimap Navigation & Compass bar")
end)

T.run("Stage 3B regressions: 3D non-planar chirality hint and honest pseudonymous assessment wording", function()
	-- 1. Planar L-shapes have point group m (3D-achiral); 3D corner with 3 unequal arms has point group 1 (chiral).
	local function to_nodes(list)
		local out = {}
		for _, p in ipairs(list) do out[(2 * p[1] + 1) .. "," .. (2 * p[2] + 1) .. "," .. (2 * p[3] + 1)] = "red" end
		return out
	end
	local planar_l = to_nodes({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 3, 0, 0 }, { 0, 1, 0 } })
	local corner_3d = to_nodes({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 3, 0, 0 }, { 0, 1, 0 }, { 0, 2, 0 }, { 0, 0, 1 } })
	local _, pg_l = S.detect(planar_l)
	local _, pg_3d = S.detect(corner_3d)
	T.eq(pg_l.symbol, "m", "planar L-shape is 3D-achiral (point group m)")
	T.eq(pg_3d.symbol, "1", "non-planar 3D corner with unequal arms is strictly chiral (point group 1)")

	-- inversion_core.1.1 hint recommends a non-planar 3D corner with three unequal arms; zero quiz hints claim L-shape is chiral.
	local inv_q = L.question(content, "inversion_core.1.1")
	T.ok(inv_q ~= nil and inv_q.hint:find("3D corner", 1, true) ~= nil
		and inv_q.hint:find("three unequal arms", 1, true) ~= nil,
		"inversion_core.1.1 hint recommends a 3D corner with three unequal arms: " .. tostring(inv_q and inv_q.hint))
	for t = 0, L.max_tier(content) do
		for _, q in ipairs(L.questions_for_tier(content, t)) do
			T.eq(q.hint:find("L-shape", 1, true), nil, q.id .. " hint must not claim a planar L-shape is 3D-chiral")
		end
	end

	-- 2. Honest pseudonymous assessment wording in content.lua and learning.lua (matching docs/reference/assessment.md).
	local intro_all = table.concat(content.assessment.intro, " ") .. " " .. table.concat(content.assessment.post_intro, " ")
	T.eq(intro_all:lower():find("anonym", 1, true), nil,
		"content.lua assessment intro/post_intro must not claim unconditional anonymity")
	T.eq(intro_all:lower():find("saved without your name", 1, true), nil,
		"content.lua must not claim answers are saved without player name in mod_storage")
	T.ok(content.assessment.intro[#content.assessment.intro]:find("exported under a random ID without your name", 1, true) ~= nil,
		"content.lua pre-test intro states answers are exported under a random ID without name")
	T.ok(content.assessment.post_intro[#content.assessment.post_intro]:find("exported under a random ID without your name", 1, true) ~= nil,
		"content.lua post-test intro states answers are exported under a random ID without name")

	local learning_src = read_text_file("mods/crystalminer/learning.lua")
	T.eq(learning_src:find("anonymous and saved without your name", 1, true), nil,
		"learning.lua must not claim answers are anonymous and saved without player name")
	T.eq(learning_src:find("Anonymous · saved without your name", 1, true), nil,
		"learning.lua header must not claim Anonymous · saved without your name")
	T.ok(learning_src:find("Pseudonymous · exported without your name", 1, true) ~= nil,
		"learning.lua header states Pseudonymous · exported without your name")
	T.ok(learning_src:find("exported under a random ID without your name", 1, true) ~= nil,
		"learning.lua intro lines state answers are exported under a random ID without name")
end)

T.run("Round 2 UX & pedagogy polish: 3D chirality, offline Free Lab /symmetry, glossary & quiz glosses, tour & plaques", function()
	-- 1. content.intro[3] clarifies T or / and Enter.
	T.ok(content.intro[3]:find("Press T or /", 1, true) ~= nil and content.intro[3]:find("Enter", 1, true) ~= nil,
		"intro mentions Press T or / and Enter")

	-- 2. Glossary defines Identity and General position without disturbing indices 1..9 for Foyer board.
	local has_id, has_gp = false, false
	for _, g in ipairs(content.glossary) do
		if g:find("^Identity:") then has_id = true end
		if g:find("^General position:") then has_gp = true end
	end
	T.ok(has_id and has_gp, "glossary defines Identity and General position")

	-- 3. /tour Stop 2 specifies non-planar 3D corner with three unequal arms; all tour stops <= 175 chars.
	T.eq(content.tour[2].at, "tryit_pad")
	T.ok(content.tour[2].text:find("3D corner", 1, true) ~= nil
		and content.tour[2].text:find("three unequal arms", 1, true) ~= nil,
		"/tour Stop 2 specifies non-planar 3D corner with three unequal arms")
	for i, stop in ipairs(content.tour) do
		T.ok(#stop.text <= 175, "tour stop " .. i .. " fits concise HUD limit (" .. #stop.text .. " chars)")
	end

	-- 4. free_lab.explain leads with offline-ready /symmetry symbols and notes AI mode.
	local fl_text = table.concat(L.area(content, "free_lab").explain[4], " ")
	T.ok(fl_text:find("/symmetry 4mm", 1, true) ~= nil
		and fl_text:find("-4", 1, true) ~= nil
		and fl_text:find("m-3m", 1, true) ~= nil,
		"free_lab.explain leads with offline-ready point-group symbols")
	T.ok(fl_text:find("/symmetry 6", 1, true) ~= nil, "free_lab.explain mentions /symmetry 6")

	-- 5. General position & identity glossed inline on quizzes; diagonal_cube.3.0 warmed up.
	for _, qid in ipairs({ "square_court.2.0", "mirror_tiles.4.0", "pinwheel_tiles.4.0", "weave_tiles.4.0" }) do
		local q = L.question(content, qid)
		T.ok(q and q.q:find("off every", 1, true) ~= nil, qid .. " glosses general position inline")
	end
	for _, qid in ipairs({ "monoclinic_cube.2.1", "orthorhombic_cube.2.0", "bar_three_room.3.1", "mirror_tiles.4.0" }) do
		local q = L.question(content, qid)
		T.ok(q and q.why:find("leaving the block", 1, true) ~= nil, qid .. " glosses identity inline")
	end
	local dc_q = L.question(content, "diagonal_cube.3.0")
	T.ok(dc_q and #dc_q.why >= 50 and dc_q.why:find("3 blocks", 1, true) ~= nil,
		"diagonal_cube.3.0 explanation warmed up")

	-- 6. Gallery 2 1935 and 2014 plaques fit SG.texture("panel", ...).
	local SG = require("signs")
	for _, h in ipairs(content.lobby.history) do
		if h.year == "1935" or h.year == "2014" then
			T.ok(#h.text >= 140, "history " .. h.year .. " plaque expanded")
			local _, fits = SG.texture("panel", "# " .. h.year .. "  " .. h.who .. "\n" .. h.text)
			T.ok(fits, "history " .. h.year .. " plaque fits sign panel")
		end
	end

	-- 7. screw_hall avoids unqualified "spiral staircase" for 180-degree 2_1 zig-zag steps.
	local sh = L.area(content, "screw_hall")
	T.eq(sh.showcase.text:find("spiral staircase", 1, true), nil, "screw_hall showcase avoids unqualified spiral staircase")
	T.ok(sh.showcase.text:find("zig-zag", 1, true) ~= nil, "screw_hall showcase describes zig-zag climb")
end)

T.finish()
