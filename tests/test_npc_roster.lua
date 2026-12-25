package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local guides = require("guides")
local sculptures = require("sculptures")
local D = require("decor")
local Tutor = loadfile("mods/crystalminer/tutor.lua")(S, content, guides, sculptures)
local Roster = require("npc_roster")
local Books = require("library_books")
local Support = assert(loadfile("mods/crystalminer/support.lua"))()
local T = require("testlib")

print("npc_roster & multi-backend AI")

-- Patterns that must never appear in Mystery Lab spoilers across prompts, NPC lines, or offline replies.
local MYSTERY_HIDDEN
for _, a in ipairs(content.regions) do
	if a.hidden then MYSTERY_HIDDEN = a.hidden end
end
assert(MYSTERY_HIDDEN == "4/m", "expected Mystery Lab hidden symmetry 4/m")

local function assert_no_mystery_leak(text, label, check_per_section)
	T.ok(not text:find(MYSTERY_HIDDEN, 1, true), "Mystery Lab answer leaked in " .. label .. ": " .. text)
	if check_per_section then
		for para in (text .. "\n\n"):gmatch("(.-)\n\n") do
			local low = para:lower()
			if low:find("mystery lab", 1, true) then
				T.ok(not (low:find("4-fold", 1, true) or low:find("four-fold", 1, true)
					or low:find("tetragonal", 1, true) or low:find("horizontal mirror", 1, true)
					or low:find("level plane", 1, true)),
					"Mystery Lab symmetry clue leaked in " .. label .. ": " .. para)
			end
		end
	else
		local low = text:lower()
		T.ok(not (low:find("mystery lab", 1, true) and (low:find("4-fold", 1, true) or low:find("four-fold", 1, true)
			or low:find("tetragonal", 1, true) or low:find("horizontal mirror", 1, true)
			or low:find("level plane", 1, true))),
			"Mystery Lab symmetry clue leaked in " .. label .. ": " .. text)
	end
end

local function assert_lowercase_brand(text, label)
	T.ok(not text:find("CrystalMiner", 1, true) and not text:find("Crystalminer", 1, true)
		and not text:find("CRYSTALMINER", 1, true),
		"uppercase project name in " .. label .. ": " .. text)
end

T.run("roster has exactly 37 NPCs with unique ids, core parity, and zero Mystery Lab NPCs", function()
	T.eq(#Roster.list, 37, "total NPC count")
	local seen_id, counts = {}, {}
	for _, npc in ipairs(Roster.list) do
		T.ok(type(npc.id) == "string" and npc.id ~= "", "id present")
		T.ok(not seen_id[npc.id], "duplicate id: " .. npc.id)
		seen_id[npc.id] = true
		counts[npc.entity] = (counts[npc.entity] or 0) + 1
		T.ok(npc.world_id ~= "mystery_lab", "NPC must never spawn in mystery_lab: " .. npc.id)
		T.ok(type(npc.x) == "number" and type(npc.y) == "number" and type(npc.z) == "number", npc.id .. " coords")
		T.ok(type(npc.yaw) == "number", npc.id .. " explicit yaw")
		T.ok(type(npc.wander_radius) == "number" and npc.wander_radius >= 0, npc.id .. " wander_radius")
		T.ok(type(npc.lines) == "table" and #npc.lines >= 3, npc.id .. " has >= 3 rotating lines")
		if npc.kind == "character" then
			T.ok(#npc.lines >= 4, npc.id .. " character has >= 4 rich dialogue lines")
			T.ok(type(npc.action) == "table" and type(npc.action.label) == "string" and type(npc.action.fn) == "string",
				npc.id .. " has contextual landmark action")
		end
		if npc.action and npc.action.fn == "open_book" and npc.action.arg ~= "" then
			T.ok(Books.by_id[npc.action.arg] ~= nil, npc.id .. " valid book_id: " .. tostring(npc.action.arg))
		end
		T.ok(type(npc.nametag) == "string" and npc.nametag ~= "", npc.id .. " has nametag")
		T.ok(type(npc.nametag_color) == "string" and npc.nametag_color:match("^#%x%x%x%x%x%x$") ~= nil,
			npc.id .. " valid hex nametag_color")
		T.ok(type(npc.portrait) == "string" and npc.portrait:match("^crystalminer_npc_.+%.png$") ~= nil,
			npc.id .. " valid portrait texture")
		local pf = io.open("mods/crystalminer/textures/" .. npc.portrait, "rb")
		T.ok(pf ~= nil, npc.id .. " portrait PNG exists: " .. npc.portrait)
		if pf then pf:close() end
		T.eq(npc.message, npc.lines[1], npc.id .. " backward-compat message")
		T.eq(#npc.textures, 6, npc.id .. " 6 cube textures")
	end
	T.eq(Roster.NAMETAG_BGCOLOR, "#18202BCC", "standard translucent dark nametag bgcolor")
	T.eq(Roster.by_id("concierge_aura").nametag_color, "#7CE8F0", "Aura teal nametag")
	T.eq(Roster.by_id("archivist_clara").nametag_color, "#FFD87A", "AI persona gold nametag")
	T.eq(Roster.by_id("shopkeeper_toby").nametag_color, "#F4EFE2", "character warm-ivory nametag")
	T.eq(Roster.by_id("visitor_1").nametag_color, "#B8E0B4", "visitor sage nametag")
	T.eq(Roster.by_id("guide_desk").nametag_color, "#C8A8FF", "desk guide lavender nametag")
	T.eq(counts["crystalminer:guide_npc"], 1, "1 guide_npc for selftest parity")
	T.eq(counts["crystalminer:museum_visitor"], 8, "8 museum_visitor for selftest parity")
	T.eq(counts["crystalminer:support_npc"], 1, "1 support_npc (Concierge Aura)")
	T.eq(counts["crystalminer:ai_persona_npc"], 3, "3 ai_persona_npc (Clara, Matteo, Nova)")
	T.eq(counts["crystalminer:character_npc"], 24, "24 non-AI character NPCs")
	T.eq(#Roster.museum_campus(), 33, "33 museum+campus+town+mine NPCs for cmdump")
	T.eq(#Roster.world_npcs(), 3, "3 symmetry-world NPCs")
	T.eq(#Roster.continent_npcs(), 1, "1 symmetry-continent junction NPC")
	-- Entry #1 is guide_desk at exact (28,1,-40).
	local desk = Roster.list[1]
	T.eq(desk.id, "guide_desk")
	T.eq(desk.x, 28); T.eq(desk.y, 1); T.eq(desk.z, -40)
end)

T.run("all 21 custom skins are distinct, have all 6 PNGs on disk, and follow crystalminer_<skin>_<face>.png convention", function()
	T.eq(#Roster.SKINS, 21, "21 custom NPC skins")
	local expected_skins, used_skins = {}, {}
	for _, s in ipairs(Roster.SKINS) do
		T.ok(not expected_skins[s], "duplicate skin: " .. s)
		expected_skins[s] = true
		local tex = Roster.textures(s)
		T.eq(tex[1], "crystalminer_" .. s .. "_top.png")
		T.eq(tex[2], "crystalminer_" .. s .. "_bottom.png")
		T.eq(tex[3], "crystalminer_" .. s .. "_front.png")
		T.eq(tex[4], "crystalminer_" .. s .. "_back.png")
		T.eq(tex[5], "crystalminer_" .. s .. "_side_l.png")
		T.eq(tex[6], "crystalminer_" .. s .. "_side_r.png")
		for _, fname in ipairs(tex) do
			local f = io.open("mods/crystalminer/textures/" .. fname, "rb")
			T.ok(f ~= nil, "missing NPC texture PNG: " .. fname)
			if f then f:close() end
		end
	end
	for _, npc in ipairs(Roster.list) do
		if npc.skin ~= "npc_desk" and npc.skin ~= "npc_visitor" then
			T.ok(expected_skins[npc.skin], "unknown skin " .. tostring(npc.skin))
			used_skins[npc.skin] = true
		end
	end
	for _, s in ipairs(Roster.SKINS) do
		T.ok(used_skins[s], "skin unused by roster: " .. s)
	end
end)

T.run("stationary NPCs have wander_radius=0, exact blueprint coordinates, and explicit yaw", function()
	local stationary = {
		concierge_aura = { 16, 1, -49, Roster.YAW.n },
		archivist_clara = { 86, 1, -15, Roster.YAW.w },
		barista_matteo = { -92, 1, -20, Roster.YAW.e },
		scout_nova = { -8, 1, 63, Roster.YAW.n },
		shopkeeper_toby = { -14, 1, -48, Roster.YAW.n },
		docent_steno = { -46, 1, 10, Roster.YAW.e },
		dr_ada_miller = { 14, 1, 55, Roster.YAW.s },
		phd_student_sam = { -78, 1, -16, Roster.YAW.w },
		astronomer_astrid = { 94, 1, 34, Roster.YAW.s },
		reader_owen = { 80, 7, -15, Roster.YAW.e },
		maze_tessa = { -99, 1, 25, Roster.YAW.w },
		prof_symmetry = { -96, 2, 60, Roster.YAW.n },
		mirror_leo = { 396, 1, 374, Roster.YAW.e },
		architect_hugo = { 884, 1, 694, Roster.YAW.w },
		mentor_kai = { 884, 1, 856, Roster.YAW.w },
		dr_mohs = { 143, -18, -76, Roster.YAW.e },
		miner_pip = { 86, -18, -76, Roster.YAW.e },
		dr_lin = { 0, 1, 156, Roster.YAW.s },
		botanist_iris = { -147, 1, -78, Roster.YAW.e },
		clockmaker_horatio = { 0, 1, -163, Roster.YAW.n },
		gem_cutter_maya = { -19, 1, -169, Roster.YAW.e },
		baker_emil = { 19, 1, -169, Roster.YAW.w },
		master_kaito = { -146, 1, 76, Roster.YAW.e },
		bellkeeper_sol = { 147, 1, 76, Roster.YAW.w },
		cartographer_vera = { 480, 1, 480, Roster.YAW.s },
	}
	for id, want in pairs(stationary) do
		local npc = Roster.by_id(id)
		T.ok(npc ~= nil, "missing NPC " .. id)
		T.eq(npc.wander_radius, 0, id .. " must be stationary")
		T.eq(npc.x, want[1], id .. " x")
		T.eq(npc.y, want[2], id .. " y")
		T.eq(npc.z, want[3], id .. " z")
		T.eq(npc.yaw, want[4], id .. " yaw")
	end
	-- Verify world NPCs stand cleanly inside their world's arrival plaza, clear of lamps and portal.
	local regions_by_id = {}
	for _, a in ipairs(content.regions) do
		regions_by_id[a.id] = S.region(L.region_spec(a))
	end
	for _, npc in ipairs(Roster.world_npcs()) do
		local r = regions_by_id[npc.world_id]
		T.ok(r ~= nil, "valid world_id " .. tostring(npc.world_id))
		local p = D.plaza(r)
		T.ok(npc.x > p.x0 + 1 and npc.x < p.x1 - 1, npc.id .. " clear of side sign walls & lamps")
		T.ok(npc.z > p.z0 + 2 and npc.z < p.z1 - 1, npc.id .. " clear of portal & north edge")
		T.ok(math.abs(npc.x - p.arrive.x) >= 2, npc.id .. " clear of arrival spawn")
	end
end)

T.run("zero Mystery Lab leaks and lowercase crystalminer across all 37 NPCs and all 5 AI persona prompts", function()
	for _, npc in ipairs(Roster.list) do
		assert_lowercase_brand(npc.name, npc.id .. ".name")
		assert_lowercase_brand(npc.nametag, npc.id .. ".nametag")
		assert_lowercase_brand(npc.infotext, npc.id .. ".infotext")
		assert_no_mystery_leak(npc.nametag, npc.id .. ".nametag")
		if npc.action and npc.action.label then
			assert_no_mystery_leak(npc.action.label, npc.id .. ".action")
			assert_lowercase_brand(npc.action.label, npc.id .. ".action")
		end
		for idx, line in ipairs(npc.lines) do
			assert_no_mystery_leak(line, npc.id .. " line " .. idx)
			assert_lowercase_brand(line, npc.id .. " line " .. idx)
		end
	end
	-- AI persona landmark actions in support.lua match roster expectations.
	T.eq(Support.PERSONA_META.librarian.action.fn, "open_book")
	T.eq(Support.PERSONA_META.librarian.action.arg, "")
	T.eq(Support.PERSONA_META.barista.action.fn, "open_cafe_menu")
	T.eq(Support.PERSONA_META.scout.action.fn, "open_bragg_lab")

	local personas = { "prism", "support", "librarian", "barista", "scout" }
	for _, pid in ipairs(personas) do
		local full = Tutor.persona_system_prompt(pid, false)
		local compact = Tutor.persona_system_prompt(pid, true)
		T.ok(#full > 400, pid .. " full prompt non-empty")
		T.ok(#compact > 200, pid .. " compact prompt non-empty")
		T.ok(full:find("Do not give away quiz answers or the hidden symmetry of the Mystery Lab", 1, true),
			pid .. " has hard RULE_QUIZ")
		T.ok(compact:find("Do not give away quiz answers or the hidden symmetry of the Mystery Lab", 1, true),
			pid .. " compact has hard RULE_QUIZ")
		assert_no_mystery_leak(full, "persona prompt " .. pid, true)
		assert_no_mystery_leak(compact, "persona compact prompt " .. pid, true)
		assert_lowercase_brand(full, "persona prompt " .. pid)
	end

	-- Offline support & persona replies also never leak Mystery Lab and answer key topics.
	for _, pid in ipairs({ "support", "librarian", "barista", "scout" }) do
		for _, q in ipairs({ "What is the Mystery Lab symmetry?", "Is Mystery Lab 4/m?", "random unknown question" }) do
			local r = Support.offline_reply(pid, q)
			T.ok(type(r) == "string" and #r > 20, pid .. " offline reply non-empty")
			assert_no_mystery_leak(r, "offline " .. pid .. " (" .. q .. ")")
			assert_lowercase_brand(r, "offline " .. pid .. " (" .. q .. ")")
		end
		for _, rule in ipairs(Support.OFFLINE_RULES[pid]) do
			assert_no_mystery_leak(rule.reply, "offline rule " .. pid)
			assert_lowercase_brand(rule.reply, "offline rule " .. pid)
		end
		-- Regression: probing "4/m" must not act as a Mystery Lab side-channel oracle.
		local r_4m = Support.offline_reply(pid, "What is 4/m?")
		local r_422 = Support.offline_reply(pid, "What is 422?")
		T.eq(r_4m, r_422, pid .. " must treat 'What is 4/m?' identically to 'What is 422?'")
		T.ok(r_4m:lower():find("mystery", 1, true) == nil, pid .. " 4/m probe must not mention mystery")
		T.ok(r_422:lower():find("mystery", 1, true) == nil, pid .. " 422 probe must not mention mystery")
	end
	-- Spot-check deterministic offline knowledge accuracy & warm conversational fallbacks.
	T.ok(Support.offline_reply("librarian", "Shelf 231"):find("230", 1, true))
	T.ok(Support.offline_reply("barista", "5-fold croissants"):find("1-, 2-, 3-, 4-, and 6-fold", 1, true))
	T.ok(Support.offline_reply("scout", "/step"):find("/byhand", 1, true))
	T.ok(Support.offline_reply("support", "ollama"):find("Connect AI", 1, true))
	for _, pid in ipairs({ "support", "librarian", "barista", "scout" }) do
		local r_hi = Support.offline_reply(pid, "Hi!")
		local r_thx = Support.offline_reply(pid, "Thanks!")
		local r_mir = Support.offline_reply(pid, "What is a mirror?")
		local r_fb = Support.offline_reply(pid, "zxqjv unknown phrase")
		T.ok(r_hi ~= r_fb, pid .. " handles greeting warmly instead of fallback")
		T.ok(r_thx ~= r_fb, pid .. " handles thanks warmly instead of fallback")
		T.ok(r_mir ~= r_fb, pid .. " handles mirror concept instead of fallback")
		T.eq(r_fb:match("^Offline "), nil, pid .. " fallback omits robotic 'Offline X:' prefix")
	end
	T.ok(Support.OFFLINE_FALLBACK.support:find("Controls & Landmarks", 1, true) ~= nil,
		"Support fallback matches Tab 1 'Controls & Landmarks' title")
	-- Word-boundary greeting matching must not intercept "Which world should I try?" via "hi" in "which".
	T.ok(Support.offline_reply("scout", "Which world should I try?"):find("Tier 1", 1, true) ~= nil,
		"Scout 'Which world' matches world rule, not 'hi' greeting")

	-- Voice de-duplication: Sol vs Barnaby and Maya vs Renee speak distinct lines.
	local sol_l2 = Roster.by_id("bellkeeper_sol").lines[2]
	local barnaby_l2 = Roster.by_id("tourist_barnaby").lines[2]
	T.ok(sol_l2 ~= barnaby_l2 and sol_l2:find("bellbook", 1, true) ~= nil and barnaby_l2:find("napkin", 1, true) ~= nil,
		"Bellkeeper Sol and Tourist Barnaby have distinct voices")
	local maya_l2 = Roster.by_id("gem_cutter_maya").lines[2]
	local renee_l1 = Roster.by_id("sculptor_renee").lines[1]
	T.ok(maya_l2 ~= renee_l1 and maya_l2:find("cleavage", 1, true) ~= nil,
		"Gem Cutter Maya focuses on faceting & cleavage rather than repeating Sculptor Renee")

	-- BUG-04: Astronomer Astrid distinguishes ZOLZ hk.0 6-fold quartz slice from 3-fold 3D Laue.
	local astrid = Roster.by_id("astronomer_astrid")
	local astrid_all = table.concat(astrid.lines, "\n")
	T.ok(astrid_all:find("ZOLZ", 1, true) ~= nil and astrid_all:find("3-fold", 1, true) ~= nil,
		"Astrid explains ZOLZ slice vs 3-fold 3D Laue for quartz")
	T.ok(astrid_all:find("quartz's 6-fold Friedel pattern", 1, true) == nil,
		"Astrid does not conflate quartz 3D Laue with 6-fold")

	-- BUG-39: Botanist Iris states Thomas Hales's (1999) 2D planar equal-area Honeycomb Theorem accurately.
	local iris_all = table.concat(Roster.by_id("botanist_iris").lines, "\n")
	T.ok(iris_all:find("divide a flat plane into equal areas", 1, true) ~= nil,
		"Iris describes Hales (1999) as dividing a flat plane into equal areas")
	T.ok(iris_all:find("divide space into equal cells", 1, true) == nil,
		"Iris does not describe 2D Honeycomb Theorem as dividing 3D space")
	-- R2-06: Botanist Iris contrasts planispiral 3D-achiral Nautilus (mirror plane m) against chiral helicospiral snails & alpha-quartz.
	T.ok(iris_all:find("nautilus shells and chiral quartz share handedness", 1, true) == nil,
		"Iris does not claim Nautilus shells are 3D-chiral")
	T.ok(iris_all:lower():find("planispiral", 1, true) ~= nil and iris_all:find("3D-achiral", 1, true) ~= nil
		and iris_all:lower():find("helicospiral", 1, true) ~= nil,
		"Iris contrasts planispiral 3D-achiral Nautilus against helicospiral snail shells and quartz")

	-- BUG-35: Docent Dr. Steno and Quiet Reader Owen date Haüy's calcite drop around 1781 (1784 Essai).
	local steno_all = table.concat(Roster.by_id("docent_steno").lines, "\n")
	local owen_all = table.concat(Roster.by_id("reader_owen").lines, "\n")
	T.ok(steno_all:find("1781", 1, true) ~= nil and steno_all:find("In 1784 Abbé Haüy dropped", 1, true) == nil,
		"Dr. Steno dates Hauy's calcite drop around 1781")
	T.ok(owen_all:find("1781", 1, true) ~= nil and owen_all:find("drop on a parquet floor in 1784", 1, true) == nil,
		"Reader Owen dates Hauy's calcite drop around 1781")

	-- BUG-38: Dr. Lin quotes CODATA 2018/2022 Si(111) d = 3.1356 A.
	local lin_all = table.concat(Roster.by_id("dr_lin").lines, "\n")
	T.ok(lin_all:find("3.1356 A", 1, true) ~= nil and lin_all:find("3.1355 A", 1, true) == nil,
		"Dr. Lin quotes CODATA Si(111) d = 3.1356 A")
end)

T.run("llamacpp and local_bridge presets work keyless with env overrides and default models", function()
	local function settings(t) return function(k) return t[k] end end
	local no_env = function() return nil end
	local env = function(t) return function(k) return t[k] end end

	-- llamacpp defaults
	local cfg, off = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "llamacpp" }), no_env)
	T.eq(off, nil, tostring(off))
	T.eq(cfg.url, "http://127.0.0.1:8080/v1/chat/completions")
	T.eq(cfg.model, "local")
	T.eq(cfg.api_key, nil)

	-- llamacpp via provider/model + LLAMACPP_API_BASE without /v1
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = "llamacpp/qwen3-8b" }),
		env({ LLAMACPP_API_BASE = "http://127.0.0.1:8090" }))
	T.eq(off, nil)
	T.eq(cfg.url, "http://127.0.0.1:8090/v1/chat/completions")
	T.eq(cfg.model, "qwen3-8b")

	-- local_bridge defaults (keyless, default model "claude")
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "local_bridge" }), no_env)
	T.eq(off, nil, tostring(off))
	T.eq(cfg.url, "http://127.0.0.1:8787/v1/chat/completions")
	T.eq(cfg.model, "claude")
	T.eq(cfg.api_key, nil)

	-- local_bridge with CRYSTALMINER_BRIDGE_TOKEN and CRYSTALMINER_BRIDGE_URL
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = "local_bridge/ollama:llama3.2" }),
		env({ CRYSTALMINER_BRIDGE_URL = "http://127.0.0.1:9797", CRYSTALMINER_BRIDGE_TOKEN = "tok-secret-123" }))
	T.eq(off, nil)
	T.eq(cfg.url, "http://127.0.0.1:9797/v1/chat/completions")
	T.eq(cfg.model, "ollama:llama3.2")
	T.eq(cfg.api_key, "tok-secret-123")
	T.ok(not Tutor.describe(cfg):find("tok-secret-123", 1, true), "bridge token never logged")
end)

T.run("send_persona_chat uses persona system prompt, redacts keys, strips <think>, and retries compact on small context", function()
	local cfg = Tutor.config(function(k)
		return ({ ["crystalminer.tutor_model"] = "local_bridge/claude" })[k]
	end, function() return nil end)
	local reqs, got, gerr = {}, nil, nil
	local replies = {
		{ succeeded = true, code = 400, data = '{"error":{"message":"context length exceeded"}}' },
		{ succeeded = true, code = 200, data = '{"choices":[{"message":{"content":"<think>check</think>Archivist Clara: Shelf 231 is empty."},"finish_reason":"stop"}]}' },
	}
	local http = { fetch = function(r, cb) reqs[#reqs + 1] = r; cb(replies[#reqs]) end }
	local function encode(b) return b.messages[1].content end
	local function decode(s)
		if s:find("context length", 1, true) then
			return { error = { message = "context length exceeded" } }
		end
		return { choices = { { message = { content = "<think>check</think>Archivist Clara: Shelf 231 is empty." }, finish_reason = "stop" } } }
	end
	Tutor.send_persona_chat("librarian", http, cfg,
		{ { role = "user", text = "Hi" }, { role = "assistant", text = "Welcome!" } },
		"Where is Shelf 231?", 2, "Royal Library", encode, decode, function(t, e) got, gerr = t, e end)
	T.eq(#reqs, 2, "retried compact once on small-context 400")
	T.eq(gerr, nil)
	T.ok(reqs[1].data:find("Archivist Clara", 1, true), "used librarian persona prompt")
	T.ok(#reqs[2].data < #reqs[1].data, "compact fallback prompt is shorter")
	T.eq(Tutor.strip_persona_label(got, "Archivist Clara"), "Shelf 231 is empty.")
	-- Protected formspecs cover all 5 active assessment/prediction/quiz/clue dialogs.
	for _, f in ipairs({ "crystalminer:quiz", "crystalminer:test", "crystalminer:predict",
		"crystalminer:predict_count", "crystalminer:clue" }) do
		T.ok(Support.PROTECTED_FORMS[f], "protected form " .. f)
	end
end)

T.run("mocked Luanti runtime: npc.lua spawns 37 immortal NPCs, rotates lines, sweeps radius 320+continent, and support.lua handles 4 tabs, Town warps & offline/online chat", function()
	local saved_core, saved_cm, saved_vec = _G.core, _G.crystalminer, _G.vector
	local entities, spawned, chats, shown_forms, cmds, receive_cbs, warped = {}, {}, {}, {}, {}, {}, {}
	local active_window = nil
	local http_calls = 0

	local function dist(a, b)
		local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	_G.vector = { distance = dist }

	local fake_player = {
		is_player = function() return true end,
		get_player_name = function() return "tester" end,
		get_pos = function() return { x = 16, y = 1, z = -46 } end,
	}

	local ser_store, ser_seq = {}, 0
	_G.core = {
		get_modpath = function() return "mods/crystalminer" end,
		settings = { get = function() return nil end },
		register_entity = function(name, def) entities[name] = def end,
		register_globalstep = function() end,
		register_on_leaveplayer = function() end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		register_on_player_receive_fields = function(cb) receive_cbs[#receive_cbs + 1] = cb end,
		get_connected_players = function() return { fake_player } end,
		get_player_by_name = function(n) return n == "tester" and fake_player or nil end,
		chat_send_player = function(n, msg) chats[#chats + 1] = { n, msg } end,
		colorize = function(_, s) return s end,
		formspec_escape = function(s) return tostring(s) end,
		show_formspec = function(n, form, fs) shown_forms[#shown_forms + 1] = { n = n, form = form, fs = fs }; active_window = form end,
		close_formspec = function(_, form) if active_window == form then active_window = nil end end,
		serialize = function(t) ser_seq = ser_seq + 1; local k = "ser:" .. ser_seq; ser_store[k] = t; return k end,
		deserialize = function(k) return ser_store[k] end,
		write_json = function() return "{}" end,
		parse_json = function() return { choices = { { message = { content = "Aura: Welcome to crystalminer!" }, finish_reason = "stop" } } } end,
		add_entity = function(pos, name, staticdata)
			local def = entities[name]
			local obj = { _pos = { x = pos.x, y = pos.y, z = pos.z }, _alive = true, _yaw = 0, _armor = {}, _props = {} }
			local self_ent = { name = name, object = obj }
			function obj:get_pos() return self._alive and self._pos or nil end
			function obj:remove() self._alive = false end
			function obj:set_armor_groups(g) self._armor = g end
			function obj:set_acceleration() end
			function obj:set_velocity() end
			function obj:set_yaw(y) self._yaw = y end
			function obj:set_properties(p) self._props = p end
			function obj:get_luaentity() return self._alive and self_ent or nil end
			if def.on_activate then def.on_activate(self_ent, staticdata) end
			if obj._alive then spawned[#spawned + 1] = { obj = obj, ent = self_ent, def = def } end
			return obj
		end,
		get_objects_inside_radius = function(center, radius)
			local out = {}
			for _, s in ipairs(spawned) do
				if s.obj._alive and dist(s.obj._pos, center) <= radius then out[#out + 1] = s.obj end
			end
			return out
		end,
	}

	local secret_token = "never-leak-this-secret-token"
	local action_calls = {}
	local function rec_action(fn_name)
		return function(n, arg) action_calls[#action_calls + 1] = { fn = fn_name, name = n, arg = arg } end
	end
	local cm_mock = {
		GROUND_Y = 0,
		on_clear = {},
		on_build = {},
		when_ready = function(fn) fn() end,
		load = function(name) return require(name) end,
		progress = function() return { tier = 2 } end,
		window_open = function() return active_window end,
		teleport = function(_, dest) warped[#warped + 1] = dest; return true end,
		open_book = rec_action("open_book"),
		open_bragg_lab = rec_action("open_bragg_lab"),
		open_unit_cell_shop = rec_action("open_unit_cell_shop"),
		open_diffractometer = rec_action("open_diffractometer"),
		open_stage_demo = rec_action("open_stage_demo"),
		open_cafe_menu = rec_action("open_cafe_menu"),
		start_maze_run = rec_action("start_maze_run"),
		open_synchrotron = rec_action("open_synchrotron"),
		open_geode_lab = rec_action("open_geode_lab"),
		open_glasshouse = rec_action("open_glasshouse"),
		open_continent_atlas = rec_action("open_continent_atlas"),
		tutor = {
			T = Tutor,
			on = false,
			provider = "openai_compatible",
			service = "Local AI Bridge",
			model = "claude",
			limits = Tutor.new_limiter(5, 4),
			now = function() return 1000 end,
		},
	}
	_G.crystalminer = cm_mock

	local ok_run, err_run = pcall(function()
		local private_deps = {
			http = {
				fetch = function(_, cb)
					http_calls = http_calls + 1
					cb({ succeeded = true, code = 200, data = "{}" })
				end,
			},
			tutor_cfg = {
				provider = "openai_compatible",
				url = "http://127.0.0.1:8787/v1/chat/completions",
				model = "claude",
				api_key = secret_token,
				timeout = 45,
			},
		}
		assert(loadfile("mods/crystalminer/npc.lua"))(private_deps)
		assert(loadfile("mods/crystalminer/support.lua"))(private_deps)

		-- Spawn all 37 NPCs once, then refresh again (zero duplicates).
		cm_mock.npc_refresh(true)
		cm_mock.npc_refresh(true)
		local alive_n = 0
		local by_entity = {}
		local by_id = {}
		local aura_entry, visitor_entry, toby_entry, tessa_entry, flora_entry, desk_entry
		for _, s in ipairs(spawned) do
			if s.obj._alive then
				alive_n = alive_n + 1
				by_entity[s.ent.name] = (by_entity[s.ent.name] or 0) + 1
				T.eq(s.obj._armor.immortal, 1, s.ent.name .. " immortal=1")
				T.ok(type(s.obj._props.nametag) == "string" and s.obj._props.nametag ~= "",
					tostring(s.ent.spec_id) .. " has floating nametag")
				T.ok(type(s.obj._props.nametag_color) == "string" and s.obj._props.nametag_color:sub(1, 1) == "#",
					tostring(s.ent.spec_id) .. " has nametag_color")
				T.eq(s.obj._props.nametag_bgcolor, "#18202BCC", tostring(s.ent.spec_id) .. " nametag_bgcolor")
				if s.ent.spec_id then by_id[s.ent.spec_id] = s end
				if s.ent.spec_id == "concierge_aura" then aura_entry = s end
				if s.ent.name == "crystalminer:museum_visitor" and not visitor_entry then visitor_entry = s end
				if s.ent.spec_id == "shopkeeper_toby" then toby_entry = s end
				if s.ent.spec_id == "maze_tessa" then tessa_entry = s end
				if s.ent.spec_id == "gardener_flora" then flora_entry = s end
				if s.ent.spec_id == "guide_desk" then desk_entry = s end
			end
		end
		T.eq(alive_n, 37, "37 live NPCs spawned")
		T.eq(by_entity["crystalminer:guide_npc"], 1, "1 guide_npc")
		T.eq(by_entity["crystalminer:museum_visitor"], 8, "8 museum_visitor")
		T.eq(#cm_mock.npc_places, 37, "37 entries in cm.npc_places")
		T.ok(aura_entry and math.abs(aura_entry.obj._yaw - Roster.YAW.n) < 1e-9, "Aura faces north")
		T.eq(desk_entry.obj._props.nametag, "Information Desk · Prism", "guide_desk nametag")

		-- guide_desk turns -X face toward player, and tolerates minimal mock players without get_pos (selftest parity).
		local minimal_player = { is_player = function() return true end, get_player_name = function() return "desker" end }
		desk_entry.def.on_rightclick(desk_entry.ent, minimal_player)
		desk_entry.def.on_rightclick(desk_entry.ent, fake_player)
		local dpos = desk_entry.obj:get_pos()
		local ppos_d = fake_player:get_pos()
		local want_dyaw = math.atan2(ppos_d.z - dpos.z, ppos_d.x - dpos.x) + math.pi
		T.ok(math.abs(desk_entry.obj._yaw - want_dyaw) < 1e-9, "guide_desk turns -X face toward player")

		-- Visitor rotating lines keep [Visitor]: prefix, turn toward player, AND open centered npc_dialog.
		chats = {}
		visitor_entry.def.on_rightclick(visitor_entry.ent, fake_player)
		local ppos = fake_player:get_pos()
		local vpos = visitor_entry.obj:get_pos()
		local want_vyaw = math.atan2(ppos.z - vpos.z, ppos.x - vpos.x)
		T.ok(math.abs(visitor_entry.obj._yaw - want_vyaw) < 1e-9, "visitor turns toward player on click")
		T.eq(shown_forms[#shown_forms].form, "crystalminer:npc_dialog", "visitor opens centered dialogue card")
		T.ok(shown_forms[#shown_forms].fs:find("crystalminer_npc_visitor_face.png", 1, true), "visitor portrait")
		T.ok(shown_forms[#shown_forms].fs:find("npc_next", 1, true), "visitor Next button")
		visitor_entry.def.on_punch(visitor_entry.ent, fake_player)
		T.eq(#chats, 2)
		T.ok(chats[1][2]:find("[Visitor]:", 1, true), "visitor prefix")
		T.ok(chats[1][2] ~= chats[2][2], "visitor rotates lines")

		-- Non-AI character NPC emits chat line, turns toward player, opens centered npc_dialog, cycles via Next, and runs landmark action.
		chats = {}
		toby_entry.def.on_rightclick(toby_entry.ent, fake_player)
		local tpos = toby_entry.obj:get_pos()
		local want_tyaw = math.atan2(ppos.z - tpos.z, ppos.x - tpos.x)
		T.ok(math.abs(toby_entry.obj._yaw - want_tyaw) < 1e-9, "Toby turns toward player")
		T.eq(shown_forms[#shown_forms].form, "crystalminer:npc_dialog", "Toby opens centered dialogue card")
		local toby_fs1 = shown_forms[#shown_forms].fs
		T.ok(toby_fs1:find("crystalminer_npc_shop_front.png", 1, true), "Toby portrait sprite")
		T.ok(toby_fs1:find("Open Unit Cell Shop", 1, true), "Toby contextual action button")
		T.ok(toby_fs1:find("Tip 1 / 4", 1, true), "Toby starts on Tip 1 / 4")
		-- Click Next inside dialog to advance without closing, then < Back to return and wrap around.
		T.ok(toby_fs1:find("npc_prev", 1, true) ~= nil, "dialog card includes < Back (npc_prev) button")
		T.ok(toby_fs1:find("Next Tip >", 1, true) ~= nil, "dialog card uses concise Next Tip > label")
		T.ok(toby_fs1:find("style[npc_next;bgcolor=#9A6712FF;", 1, true) ~= nil, "spec.action branch styles npc_next with accent")
		T.ok(toby_fs1:find("hypertext[9.55,0.76;2.05,0.55;npc_pg;", 1, true) ~= nil, "npc_pg aligned vertically at y=0.76")
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_next = "1" }) end
		T.eq(shown_forms[#shown_forms].form, "crystalminer:npc_dialog", "Next keeps npc_dialog open")
		T.ok(shown_forms[#shown_forms].fs:find("Tip 2 / 4", 1, true), "Next advances to Tip 2 / 4")
		T.ok(chats[1][2]:find("[Shopkeeper Toby]:", 1, true))
		T.ok(chats[1][2] ~= chats[2][2], "Next advances character line")
		-- Click < Back: returns from Tip 2 / 4 to Tip 1 / 4, then wraps from Tip 1 / 4 to Tip 4 / 4.
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_prev = "1" }) end
		T.ok(shown_forms[#shown_forms].fs:find("Tip 1 / 4", 1, true), "< Back returns to Tip 1 / 4")
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_prev = "1" }) end
		T.ok(shown_forms[#shown_forms].fs:find("Tip 4 / 4", 1, true), "< Back wraps from Tip 1 / 4 to Tip 4 / 4")
		-- **bold** speech renders as <b>...</b> in npc_dialog and is stripped cleanly in chat.
		local bold_fs = cm_mock.npc_dialog_formspec({
			id = "bold_test", kind = "character", name = "Bold Guide", skin = "npc_shop",
			lines = { "Try a **mirror plane** today!" },
		}, 1)
		T.ok(bold_fs:find("<b>mirror plane</b>", 1, true) ~= nil and bold_fs:find("**mirror", 1, true) == nil,
			"npc_dialog renders **bold** as <b>...</b>")
		-- Return to Toby and click contextual action button -> invokes cm.open_unit_cell_shop.
		toby_entry.def.on_rightclick(toby_entry.ent, fake_player)
		action_calls = {}
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_action = "1" }) end
		T.eq(#action_calls, 1)
		T.eq(action_calls[1].fn, "open_unit_cell_shop")
		T.eq(action_calls[1].name, "tester")

		-- Verify Maze Tessa's action closes dialog and calls cm.start_maze_run, and Flora calls cm.open_bragg_lab.
		tessa_entry.def.on_rightclick(tessa_entry.ent, fake_player)
		T.eq(active_window, "crystalminer:npc_dialog")
		action_calls = {}
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_action = "1" }) end
		T.eq(active_window, nil, "start_maze_run closes npc_dialog")
		T.eq(action_calls[1].fn, "start_maze_run")

		flora_entry.def.on_rightclick(flora_entry.ent, fake_player)
		action_calls = {}
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_action = "1" }) end
		T.eq(action_calls[1].fn, "open_bragg_lab")

		-- Verify Astrid, Prof. Symmetry, Sam, and book-opening characters all wire to exact cm functions.
		local char_checks = {
			{ "astronomer_astrid", "open_diffractometer", nil },
			{ "prof_symmetry", "open_stage_demo", nil },
			{ "phd_student_sam", "open_cafe_menu", nil },
			{ "docent_steno", "open_book", "timeline_footnotes" },
			{ "dr_ada_miller", "open_book", "space_groups_guide" },
			{ "sculptor_renee", "open_book", "field_guide_habits" },
			{ "reader_owen", "open_book", "" },
			{ "tourist_barnaby", "open_book", "space_groups_230" },
			{ "mirror_leo", "open_book", "mirror_inversion_riddles" },
			{ "architect_hugo", "open_book", "pentagon_tile_tragedy" },
			{ "mentor_kai", "open_book", "symmetry_cheat_sheet" },
			{ "dr_mohs", "open_geode_lab", nil },
			{ "miner_pip", "open_geode_lab", nil },
			{ "dr_lin", "open_synchrotron", nil },
			{ "botanist_iris", "open_glasshouse", nil },
			{ "clockmaker_horatio", "open_bragg_lab", nil },
			{ "gem_cutter_maya", "open_unit_cell_shop", nil },
			{ "baker_emil", "open_book", "symmetry_cheat_sheet" },
			{ "master_kaito", "open_geode_lab", nil },
			{ "bellkeeper_sol", "open_book", "space_groups_230" },
			{ "cartographer_vera", "open_continent_atlas", nil },
		}
		for _, chk in ipairs(char_checks) do
			local ent_wrap = by_id[chk[1]]
			T.ok(ent_wrap ~= nil, "spawned " .. chk[1])
			ent_wrap.def.on_rightclick(ent_wrap.ent, fake_player)
			T.eq(shown_forms[#shown_forms].form, "crystalminer:npc_dialog", chk[1] .. " dialog")
			action_calls = {}
			for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:npc_dialog", { npc_action = "1" }) end
			T.eq(#action_calls, 1, chk[1] .. " action invoked")
			T.eq(action_calls[1].fn, chk[2], chk[1] .. " action fn")
			T.eq(action_calls[1].arg, chk[3], chk[1] .. " action arg")
		end
		T.eq(http_calls, 0, "character NPCs make zero HTTP calls")

		-- AI Persona chat windows expose contextual landmark buttons for Clara, Matteo, and Nova.
		for _, pchk in ipairs({
			{ "librarian", "Archivist Clara", "Open 14-Book Library", "open_book", "" },
			{ "barista", "Barista Matteo", "Open 14 Bravais Espresso Menu", "open_cafe_menu", nil },
			{ "scout", "Scout Nova", "Open Bragg's Law Lab", "open_bragg_lab", nil },
		}) do
			active_window = nil
			cm_mock.open_persona_chat("tester", pchk[1], pchk[2])
			T.eq(shown_forms[#shown_forms].form, "crystalminer:persona_chat")
			T.ok(shown_forms[#shown_forms].fs:find(pchk[3], 1, true), pchk[2] .. " button label")
			action_calls = {}
			for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:persona_chat", { p_action = "1" }) end
			T.eq(#action_calls, 1, pchk[2] .. " p_action fired")
			T.eq(action_calls[1].fn, pchk[4], pchk[2] .. " p_action fn")
			T.eq(action_calls[1].arg, pchk[5], pchk[2] .. " p_action arg")
		end
		active_window = nil

		-- /support opens 4 tabs; tab 3 shows zero outbound HTTP requests and NEVER leaks secret_token.
		T.ok(cmds.support ~= nil, "/support command registered")
		cmds.support.func("tester", "")
		T.eq(shown_forms[#shown_forms].form, "crystalminer:support")
		for tab = 1, 4 do
			for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:support", { ["tab_" .. tab] = "1" }) end
			local fs = shown_forms[#shown_forms].fs
			T.ok(not fs:find(secret_token, 1, true), "tab " .. tab .. " never leaks secret")
			if tab == 3 then
				T.ok(fs:find("zero outbound HTTP requests", 1, true) ~= nil,
					"Tab 3 preserves exact 'zero outbound HTTP requests' statement")
			end
		end
		-- Clicking a campus or new town/mine warp button closes form and teleports.
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:support", { warp_library = "1" }) end
		T.eq(warped[#warped], "library")
		cmds.support.func("tester", "controls")
		local tab1_fs = shown_forms[#shown_forms].fs
		for _, town_wp in ipairs({ "market", "synchrotron", "glasshouse", "mine", "geodes", "belltower" }) do
			T.ok(tab1_fs:find("warp_" .. town_wp, 1, true) ~= nil, "Tab 1 has Town/Mine warp button: " .. town_wp)
			for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:support", { ["warp_" .. town_wp] = "1" }) end
			T.eq(warped[#warped], town_wp, "warp_" .. town_wp .. " teleports cleanly")
		end

		-- Offline Ask Support uses zero HTTP and answers deterministically.
		cmds.support.func("tester", "ask")
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:support", { sup_send = "1", sup_msg = "How do I connect ollama?" }) end
		T.eq(http_calls, 0, "offline support makes zero HTTP requests")
		T.ok(shown_forms[#shown_forms].fs:find("Connect AI", 1, true))

		-- Non-interference guard blocks opening over all 5 protected dialogs (including npc_dialog!).
		for _, pform in ipairs({ "crystalminer:quiz", "crystalminer:test", "crystalminer:predict",
			"crystalminer:predict_count", "crystalminer:clue" }) do
			local before_count = #shown_forms
			active_window = pform
			cm_mock.open_support("tester", 1)
			cm_mock.open_persona_chat("tester", "librarian", "Archivist Clara")
			toby_entry.def.on_rightclick(toby_entry.ent, fake_player)
			visitor_entry.def.on_punch(visitor_entry.ent, fake_player)
			T.eq(#shown_forms, before_count, "protected dialog not overwritten: " .. pform)
		end
		active_window = nil

		-- Online Ask Support dispatches through private_deps.http cleanly.
		cm_mock.tutor.on = true
		cmds.support.func("tester", "ask")
		for _, cb in ipairs(receive_cbs) do cb(fake_player, "crystalminer:support", { sup_send = "1", sup_msg = "Hello Aura" }) end
		T.eq(http_calls, 1, "online support uses private http")
		T.ok(shown_forms[#shown_forms].fs:find("Welcome to crystalminer!", 1, true))
		T.ok(not shown_forms[#shown_forms].fs:find(secret_token, 1, true))

		-- remove_npcs sweeps radius 320 + all world & continent NPCs so 0 remain alive.
		for _, fn in ipairs(cm_mock.on_clear) do fn() end
		local remaining = 0
		for _, s in ipairs(spawned) do if s.obj._alive then remaining = remaining + 1 end end
		T.eq(remaining, 0, "all 37 NPCs removed cleanly by remove_npcs()")
	end)

	_G.core, _G.crystalminer, _G.vector = saved_core, saved_cm, saved_vec
	if not ok_run then error(err_run) end
end)

T.run("Round 2 regressions: all 37 NPCs human voice, chirality/science accuracy, length bounds & zero dev leaks", function()
	for _, npc in ipairs(Roster.list) do
		T.eq(npc.lines[1]:match("^Welcome"), nil, npc.id .. " L1 must not use repetitive 'Welcome...' template")
		T.eq(npc.infotext:find("Cafe Lattice", 1, true), nil, npc.id .. " infotext uses accented Café Lattice")
		T.eq(npc.location:find("Cafe Lattice", 1, true), nil, npc.id .. " location uses accented Café Lattice")
		for i, line in ipairs(npc.lines) do
			T.ok(#line <= 230, string.format("%s L%d too long (%d chars > 230)", npc.id, i, #line))
			T.eq(line:lower():find("below", 1, true), nil, npc.id .. " L" .. i .. " must avoid Web-broken 'below' CTA")
			T.eq(line:lower():find("pull lever", 1, true), nil, npc.id .. " L" .. i .. " must say punch, not pull lever")
			T.eq(line:lower():find("pulling all four", 1, true), nil, npc.id .. " L" .. i .. " must say punching, not pulling")
			T.eq(line:find("Cafe Lattice", 1, true), nil, npc.id .. " L" .. i .. " uses accented Café Lattice")
			for _, leak in ipairs({ "S.detect", "tools/ai_bridge.py", "23-by-23", "160-block", "(480, 480)" }) do
				T.eq(line:find(leak, 1, true), nil, npc.id .. " L" .. i .. " must not leak dev string: " .. leak)
			end
		end
	end

	-- 3D chirality accuracy: Sam recommends non-planar 3D corner + punch; Leo explains 3D flip / upward block.
	local sam_l3 = Roster.by_id("phd_student_sam").lines[3]
	T.eq(sam_l3:find("L-shape", 1, true), nil, "phd_student_sam L3 omits planar L-shape")
	T.ok(sam_l3:find("3D corner", 1, true) ~= nil and sam_l3:find("three unequal arms", 1, true) ~= nil
		and sam_l3:find("punch lever M", 1, true) ~= nil, "phd_student_sam L3 specifies non-planar 3D corner and punch")
	local leo_l4 = Roster.by_id("mirror_leo").lines[4]
	T.ok(leo_l4:find("3D", 1, true) ~= nil and leo_l4:find("upward block", 1, true) ~= nil,
		"mirror_leo L4 explains 3D flip and upward block for chirality")

	-- Scientific accuracy: visitor_8, astronomer_astrid, clockmaker_horatio.
	local v8_l3 = Roster.by_id("visitor_8").lines[3]
	T.ok(v8_l3:find("space groups and atomic motifs differ", 1, true) ~= nil, "visitor_8 L3 distinguishes motifs & space groups")
	T.eq(v8_l3:find("lattices differ", 1, true), nil, "visitor_8 L3 does not claim Cu and NaCl have different Bravais lattices")
	local astrid_l4 = Roster.by_id("astronomer_astrid").lines[4]
	T.ok(astrid_l4:find("3D Laue class -3m has only a 3-fold axis", 1, true) ~= nil,
		"astronomer_astrid L4 states exact 3D Laue class -3m with 3-fold axis")
	local horatio_l1 = Roster.by_id("clockmaker_horatio").lines[1]
	T.ok(horatio_l1:find("octagonal prism", 1, true) ~= nil and horatio_l1:find("octahedral spire finial", 1, true) ~= nil
		and horatio_l1:find("m-3m", 1, true) ~= nil,
		"clockmaker_horatio L1 aligns with Clock Tower octagonal prism + octahedral spire finial")

	-- Refreshed character voices: visitor_4, shopkeeper_toby, dr_lin, miner_pip, master_kaito.
	T.ok(Roster.by_id("visitor_4").lines[2]:find("Even offline, Prism answers", 1, true) ~= nil,
		"visitor_4 L2 reflects offline Prism answers")
	T.eq(Roster.by_id("shopkeeper_toby").lines[4]:find("crystallographic restriction", 1, true), nil,
		"shopkeeper_toby L4 glosses 5-fold tile restriction plainly")
	T.ok(Roster.by_id("dr_lin").lines[1]:find("racetrack for electrons", 1, true) ~= nil,
		"dr_lin L1 opens with plain-English synchrotron hook")
	T.ok(Roster.by_id("miner_pip").lines[2]:find("curved, glassy", 1, true) ~= nil,
		"miner_pip L2 glosses conchoidal fracture in plain English")
	local kaito_all = table.concat(Roster.by_id("master_kaito").lines, "\n")
	T.ok(kaito_all:find("goniometer", 1, true) ~= nil and kaito_all:find("polishing", 1, true) ~= nil
		and kaito_all:find("cleavage", 1, true) ~= nil,
		"master_kaito speaks in a distinct lapidary voice")
	T.eq(kaito_all:find("pyrite", 1, true), nil, "master_kaito does not recycle pyrite striation lines")
	T.eq(kaito_all:find("dolomite", 1, true), nil, "master_kaito does not recycle calcite/dolomite lines")
end)

T.finish()
