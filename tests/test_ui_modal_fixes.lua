-- Regression suite for Luanti UI modal protection, window tracking, tour guide lock
-- overrides, async AI persona isolation, and librarian offline crystallography dates:
--   BUG-09: cm.show_guide honours cm.unlocked(name, live) override during /tour
--   BUG-10: support.lua isolates conversation state & async replies per (player, persona)
--   BUG-11: guide_window.lua ignores client inventory quit (formname == "") for window_open
--   BUG-26: show_guide, open_tutor, tutor_ask, and support/persona chat respect PROTECTED_FORMS
--   BUG-35: support.lua dates Hauy's accidental calcite drop to around 1781 (matching library_books.lua)

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local guides = require("guides")
local UI = require("ui_theme")
local Tutor = assert(loadfile("mods/crystalminer/tutor.lua"))(S, content, guides)
local T = require("testlib")

print("ui_modal_fixes")

local PROTECTED_LIST = {
	"crystalminer:quiz",
	"crystalminer:test",
	"crystalminer:predict",
	"crystalminer:predict_count",
	"crystalminer:clue",
}

local function with_ui_harness(opts, fn)
	opts = opts or {}
	local saved = {
		core = rawget(_G, "core"),
		crystalminer = rawget(_G, "crystalminer"),
		vector = rawget(_G, "vector"),
	}
	local now_us = 1000000
	local forms, chats, http_reqs = {}, {}, {}
	local field_cbs, mods_cbs, leave_cbs = {}, {}, {}
	local players = {
		alice = {
			is_player = function() return true end,
			get_player_name = function() return "alice" end,
			get_pos = function() return { x = 0, y = 1, z = 0 } end,
		},
	}
	local progress_by_name = {
		alice = { tier = opts.tier or 0, answered = {}, guided = {} },
	}
	local live_regions = opts.live_regions or {}

	local fake_core = {
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		get_us_time = function() return now_us end,
		formspec_escape = function(s) return UI.esc(s) end,
		colorize = function(_, s) return tostring(s) end,
		write_json = function(tbl)
			-- Serialize messages array content so prompt-history isolation can be inspected.
			local parts = {}
			if type(tbl) == "table" and type(tbl.messages) == "table" then
				for _, m in ipairs(tbl.messages) do
					parts[#parts + 1] = tostring(m.role) .. ":" .. tostring(m.content)
				end
			end
			return table.concat(parts, "\n---\n")
		end,
		parse_json = function(s)
			return {
				choices = {
					{ finish_reason = "stop", message = { role = "assistant", content = tostring(s) } },
				},
			}
		end,
		settings = {
			get = function() return nil end,
			get_bool = function(_, _, d) return d end,
		},
		show_formspec = function(name, formname, fs)
			forms[#forms + 1] = { name = name, form = formname, fs = fs }
		end,
		close_formspec = function(name, formname)
			forms[#forms + 1] = { name = name, form = formname, fs = "", closed = true }
		end,
		chat_send_player = function(name, msg)
			chats[#chats + 1] = { name = name, msg = tostring(msg) }
		end,
		get_player_by_name = function(name) return players[name] end,
		register_on_player_receive_fields = function(cb)
			-- Luanti executes newest-registered callbacks first.
			table.insert(field_cbs, 1, cb)
		end,
		register_on_mods_loaded = function(cb) mods_cbs[#mods_cbs + 1] = cb end,
		register_on_leaveplayer = function(cb) leave_cbs[#leave_cbs + 1] = cb end,
		register_globalstep = function() end,
		register_chatcommand = function() end,
		register_node = function() end,
		get_meta = function() return { set_string = function() end } end,
		set_node = function() end,
		get_objects_inside_radius = function() return {} end,
		add_particlespawner = function() return 1 end,
	}

	local cm = {
		S = S,
		L = L,
		content = content,
		GUIDES = guides,
		GROUND_Y = 0,
		on_area = {},
		on_build = {},
		current_area = {},
		node_sounds = function() return {} end,
		load = function(mod) return require(mod:gsub("%.lua$", "")) end,
		progress = function(name)
			progress_by_name[name] = progress_by_name[name] or { tier = 0, answered = {}, guided = {} }
			return progress_by_name[name]
		end,
		save_progress = function() end,
		region_near = function() return nil end,
		live_by_id = function(id) return live_regions[id] end,
		unlocked = opts.unlocked,
		say = function(name, msg)
			chats[#chats + 1] = { name = name, msg = tostring(msg) }
		end,
		tutor = {
			T = Tutor,
			on = opts.tutor_on == true,
			provider = "openai_compatible",
			service = "Ollama",
			model = "llama3.2",
			limits = Tutor.new_limiter(0, 6),
			now = function() return now_us / 1e6 end,
		},
	}

	rawset(_G, "core", fake_core)
	rawset(_G, "crystalminer", cm)
	rawset(_G, "vector", {
		distance = function() return 0 end,
		subtract = function(a) return a end,
		add = function(a) return a end,
	})

	local ok, err = pcall(function()
		local http = {
			fetch = function(req, cb)
				http_reqs[#http_reqs + 1] = { req = req, cb = cb }
			end,
		}
		local tutor_cfg = {
			provider = "openai_compatible",
			url = "http://127.0.0.1:11434/v1/chat/completions",
			model = "llama3.2",
			timeout = 30,
			ask_tokens = 400,
		}
		assert(loadfile("mods/crystalminer/guide_window.lua"))()
		if opts.load_tutor ~= false then
			assert(loadfile("mods/crystalminer/tutor_window.lua"))({ http = http, tutor_cfg = tutor_cfg })
		end
		if opts.load_support ~= false then
			assert(loadfile("mods/crystalminer/support.lua"))({ http = http, tutor_cfg = tutor_cfg })
		end
		for _, cb in ipairs(mods_cbs) do cb() end

		fn({
			core = rawget(_G, "core"),
			cm = cm,
			forms = forms,
			chats = chats,
			http_reqs = http_reqs,
			progress = progress_by_name,
			send_fields = function(pname, formname, fields)
				local pl = players[pname]
				for _, cb in ipairs(field_cbs) do
					if cb(pl, formname, fields) then return true end
				end
				return false
			end,
			leave = function(pname)
				local pl = players[pname]
				players[pname] = nil
				for _, cb in ipairs(leave_cbs) do cb(pl) end
			end,
		})
	end)

	for _, k in ipairs({ "core", "crystalminer", "vector" }) do
		rawset(_G, k, saved[k])
	end
	if not ok then error(err) end
end

T.run("BUG-09: cm.show_guide honours cm.unlocked override for Tier-0 /tour visitors", function()
	local kal_area
	for _, a in ipairs(content.regions) do
		if a.id == "kaleidoscope" then kal_area = a; break end
	end
	T.ok(kal_area ~= nil and kal_area.tier == 3, "located Tier-3 kaleidoscope area")
	local tour_override = false

	with_ui_harness({
		tier = 0,
		load_tutor = false,
		load_support = false,
		live_regions = { kaleidoscope = { area = kal_area, symbol = "m-3m" } },
		unlocked = function(name, live)
			local p = crystalminer.progress(name)
			local a = live.area or live
			return p.tier >= a.tier or (tour_override and a.id == "kaleidoscope")
		end,
	}, function(env)
		-- Outside /tour, Tier-0 visitor sees the locked banner on Tier-3 Kaleidoscope.
		T.eq(env.cm.show_guide("alice", "kaleidoscope"), true)
		T.ok(env.forms[#env.forms].fs:find("Building here opens at tier 3", 1, true) ~= nil,
			"locked banner shown when cm.unlocked is false")

		-- During /tour at unlocked Stop 4, Tier-0 visitor must NOT see the locked banner.
		tour_override = true
		T.eq(env.cm.show_guide("alice", "kaleidoscope"), true)
		local fs = env.forms[#env.forms].fs
		T.eq(fs:find("Building here opens at tier", 1, true), nil,
			"Tier-0 /tour visitor at unlocked stop must not see locked banner")
		T.eq(fs:find("More, for your tier", 1, true), nil,
			"Tier-0 visitor does not receive higher-tier extra notes")

		-- Fallback when cm.unlocked is absent in standalone mocks uses p.tier >= a.tier.
		env.cm.unlocked = nil
		T.eq(env.cm.show_guide("alice", "kaleidoscope"), true)
		T.ok(env.forms[#env.forms].fs:find("Building here opens at tier 3", 1, true) ~= nil,
			"fallback p.tier < a.tier shows locked banner when cm.unlocked is nil")
		env.progress.alice.tier = 4
		T.eq(env.cm.show_guide("alice", "kaleidoscope"), true)
		T.eq(env.forms[#env.forms].fs:find("Building here opens at tier", 1, true), nil,
			"fallback p.tier >= a.tier unlocks cleanly")
	end)
end)

T.run("BUG-11: client inventory quit (formname == '') preserves active server window_open tracking", function()
	with_ui_harness({ load_tutor = false, load_support = false }, function(env)
		env.core.show_formspec("alice", "crystalminer:test", "size[8,6]")
		T.eq(env.cm.window_open("alice"), "crystalminer:test")

		-- Client closes Inventory (I): Luanti delivers formname == "" with fields.quit = "true".
		env.send_fields("alice", "", { quit = "true" })
		T.eq(env.cm.window_open("alice"), "crystalminer:test",
			"inventory close packet must not clear active crystalminer:test tracking")
		T.eq(env.cm.guide_busy("alice"), true, "guide queue remains busy while assessment is open")

		-- Queued guide must NOT flush over the active assessment after inventory quit.
		env.cm.guide_enqueue("alice", "mirror_plaza", 0)
		local shown_id, reason = env.cm.guide_flush("alice", "mirror_plaza", 100)
		T.eq(shown_id, nil)
		T.eq(reason, "busy")
		T.eq(env.cm.window_open("alice"), "crystalminer:test")

		-- Closing the actual crystalminer:test form clears window_open cleanly.
		env.send_fields("alice", "crystalminer:test", { quit = "true" })
		T.eq(env.cm.window_open("alice"), nil)

		-- Server-initiated core.close_formspec(name, "") wildcard close still clears window_open.
		env.core.show_formspec("alice", "crystalminer:quiz", "size[6,4]")
		T.eq(env.cm.window_open("alice"), "crystalminer:quiz")
		env.core.close_formspec("alice", "")
		T.eq(env.cm.window_open("alice"), nil)
	end)
end)

T.run("BUG-26: show_guide, open_tutor, tutor_ask, and support/persona chat never overwrite PROTECTED_FORMS", function()
	with_ui_harness({ tier = 2, tutor_on = false }, function(env)
		for _, pform in ipairs(PROTECTED_LIST) do
			env.core.show_formspec("alice", pform, "size[6,4]")
			local before_count = #env.forms
			T.eq(env.cm.window_open("alice"), pform)

			T.eq(env.cm.show_guide("alice", "mirror_plaza"), false,
				"show_guide must return false over " .. pform)
			env.cm.open_tutor("alice")
			env.cm.open_tutor("alice", "What is a mirror?")
			env.cm.tutor_ask("alice", "What is inversion?", true)
			env.cm.open_support("alice", 1)
			env.cm.open_persona_chat("alice", "librarian", "Archivist Clara")
			env.cm.open_persona_chat("alice", "prism", "Prism")
			env.cm.open_persona_chat("alice", "support", "Concierge Aura")

			-- Pipelined button clicks from previously open chat forms must also not overwrite pform.
			env.send_fields("alice", "crystalminer:tutor", { send = "Send", msg = "pipelined" })
			env.send_fields("alice", "crystalminer:support", { tab_2 = "1" })
			env.send_fields("alice", "crystalminer:persona_chat", { p_send = "Send", p_msg = "pipelined" })

			T.eq(#env.forms, before_count, "no formspec overwritten over " .. pform)
			T.eq(env.cm.window_open("alice"), pform, "protected form remains active: " .. pform)
		end

		-- Once the protected form closes, all windows open normally again.
		env.core.close_formspec("alice", "crystalminer:clue")
		T.eq(env.cm.window_open("alice"), nil)
		T.eq(env.cm.show_guide("alice", "mirror_plaza"), true)
		T.eq(env.cm.window_open("alice"), "crystalminer:guide")
		env.cm.open_tutor("alice")
		T.eq(env.cm.window_open("alice"), "crystalminer:tutor")
		env.cm.open_support("alice", 2)
		T.eq(env.cm.window_open("alice"), "crystalminer:support")
		env.cm.open_persona_chat("alice", "barista", "Barista Matteo")
		T.eq(env.cm.window_open("alice"), "crystalminer:persona_chat")
	end)
end)

T.run("BUG-10: async AI persona replies stay isolated per persona when switching NPCs mid-request", function()
	with_ui_harness({ tier = 2, tutor_on = true }, function(env)
		-- 1. Open Archivist Clara and send an async AI question.
		env.cm.open_persona_chat("alice", "librarian", "Archivist Clara")
		T.eq(env.forms[#env.forms].form, "crystalminer:persona_chat")
		env.send_fields("alice", "crystalminer:persona_chat", {
			p_send = "Send",
			p_msg = "Tell me about Shelf 231",
		})
		T.eq(#env.http_reqs, 1, "Clara HTTP request dispatched")
		T.ok(env.forms[#env.forms].fs:find("Archivist Clara is thinking...", 1, true) ~= nil,
			"Clara shows thinking indicator")

		-- 2. Switch to Barista Matteo while Clara's HTTP request is still in flight.
		env.cm.open_persona_chat("alice", "barista", "Barista Matteo")
		local matteo_open_idx = #env.forms
		local matteo_fs = env.forms[matteo_open_idx].fs
		T.ok(matteo_fs:find("Barista Matteo", 1, true) ~= nil, "Matteo window opened")
		T.eq(matteo_fs:find("Shelf 231", 1, true), nil, "Clara question absent from Matteo log")
		T.eq(matteo_fs:find("is thinking...", 1, true), nil, "Matteo is not falsely marked waiting")

		-- 3. Resolve Clara's async HTTP response while Matteo's window is open.
		local chats_before = #env.chats
		env.http_reqs[1].cb({
			succeeded = true,
			code = 200,
			data = "Shelf 231 is strictly empty in the Royal Library!",
		})

		-- Matteo's active window must NOT be redrawn with Clara's reply or polluted with Clara's message.
		T.eq(#env.forms, matteo_open_idx, "Matteo window was not overwritten by Clara callback")
		local matteo_after_fs = env.cm.persona_formspec("alice")
		T.eq(matteo_after_fs:find("Shelf 231", 1, true), nil,
			"Clara async reply did not bleed into Matteo formspec")
		T.ok(#env.chats > chats_before, "chat notification delivered for background persona reply")
		T.ok(env.chats[#env.chats].msg:find("Archivist Clara", 1, true) ~= nil
			and env.chats[#env.chats].msg:find("Shelf 231 is strictly empty", 1, true) ~= nil,
			"background notification attributed to Archivist Clara")

		-- 4. Asking Matteo a question sends clean history (only system + Matteo's 1 user turn, zero Clara turns).
		env.send_fields("alice", "crystalminer:persona_chat", {
			p_send = "Send",
			p_msg = "Why no 5-fold pastries?",
		})
		T.eq(#env.http_reqs, 2, "Matteo HTTP request dispatched")
		T.eq(env.http_reqs[2].req.data:find("Tell me about Shelf 231", 1, true), nil,
			"Clara user turn absent from Matteo LLM prompt history")
		T.eq(env.http_reqs[2].req.data:find("Shelf 231 is strictly empty in the Royal Library!", 1, true), nil,
			"Clara assistant reply absent from Matteo LLM prompt history")

		-- 5. Re-opening Archivist Clara shows Clara's preserved question and async reply.
		env.cm.open_persona_chat("alice", "librarian", "Archivist Clara")
		local clara_fs = env.forms[#env.forms].fs
		T.ok(clara_fs:find("Tell me about Shelf 231", 1, true) ~= nil
			and clara_fs:find("Shelf 231 is strictly empty in the Royal Library!", 1, true) ~= nil,
			"Clara retained her completed Q&A history")
	end)
end)

T.run("BUG-35: support.lua dates Hauy's accidental calcite drop to around 1781", function()
	T.eq(rawget(_G, "core"), nil, "pure-Lua load without core global")
	local SP = assert(loadfile("mods/crystalminer/support.lua"))()
	local reply = SP.offline_reply("librarian", "How did Hauy drop calcite?")
	T.ok(reply:find("Around 1781 Rene-Just Hauy dropped a calcite crystal", 1, true) ~= nil,
		"expected 'Around 1781 Rene-Just Hauy dropped a calcite crystal', got: " .. tostring(reply))
	T.eq(reply:find("In 1784", 1, true), nil,
		"must not date Hauy's accidental calcite drop to 1784")
end)

T.run("R2-07: set_focus precedes field in /support Tab 4, persona chat, and /ask tutor formspecs", function()
	local function assert_focus_before_field(fs, field_name, label)
		local focus_idx = fs:find("set_focus[" .. field_name .. ";true]", 1, true)
		local field_idx = fs:find(";" .. field_name .. ";;]", 1, true)
		T.ok(focus_idx ~= nil, label .. ": missing set_focus[" .. field_name .. ";true]")
		T.ok(field_idx ~= nil, label .. ": missing field[...;" .. field_name .. ";;]")
		local field_start = fs:sub(1, field_idx):match(".*()field%[")
		T.ok(field_start ~= nil, label .. ": missing field[ start token")
		T.ok(focus_idx < field_start, string.format(
			"%s: set_focus[%s;true] (at %d) must precede field[...] (at %d)",
			label, field_name, focus_idx or -1, field_start or -1))
	end

	with_ui_harness({ tier = 1, tutor_on = false }, function(env)
		-- 1. /support Tab 4 (sup_msg), on initial open and after sending a message.
		T.eq(env.cm.open_support("alice", 4), true)
		assert_focus_before_field(env.forms[#env.forms].fs, "sup_msg", "support Tab 4 open")
		env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = "How do I fly?" })
		assert_focus_before_field(env.forms[#env.forms].fs, "sup_msg", "support Tab 4 post-send")

		-- 2. Persona chats (p_msg) across librarian, barista, and scout, on open and post-send.
		for _, pid in ipairs({ "librarian", "barista", "scout" }) do
			T.eq(env.cm.open_persona_chat("alice", pid), true)
			assert_focus_before_field(env.forms[#env.forms].fs, "p_msg", "persona " .. pid .. " open")
			env.send_fields("alice", "crystalminer:persona_chat", { p_send = "Send", p_msg = "Hello!" })
			assert_focus_before_field(env.forms[#env.forms].fs, "p_msg", "persona " .. pid .. " post-send")
		end

		-- 3. /ask Prism tutor window (msg), on open and post-send.
		T.eq(env.cm.open_tutor("alice"), true)
		assert_focus_before_field(env.forms[#env.forms].fs, "msg", "tutor /ask open")
		env.send_fields("alice", "crystalminer:tutor", { send = "Send", msg = "What is symmetry?" })
		assert_focus_before_field(env.forms[#env.forms].fs, "msg", "tutor /ask post-send")
	end)
end)

T.run("Prism offline replies, Help Desk button, field styling, and closed-window chat delivery", function()
	-- Offline mode: clicking quick-question chip or Send appends user+assistant replies with 0 HTTP.
	with_ui_harness({ tier = 0, tutor_on = false }, function(env)
		T.eq(env.cm.open_tutor("alice"), true)
		local fs0 = env.forms[#env.forms].fs
		T.ok(fs0:find("open_support;Help Desk (/support)", 1, true) ~= nil, "Prism sidebar has Help Desk (/support) button")
		T.ok(fs0:find("style[msg;border=false;bgcolor=#0B1120FF;", 1, true) ~= nil, "Prism msg field has #0B1120FF bgcolor")

		env.send_fields("alice", "crystalminer:tutor", { q1 = "1" })
		T.eq(#env.http_reqs, 0, "offline Prism chip makes zero HTTP calls")
		local msgs = env.cm.tutor_chats.alice.msgs
		T.eq(#msgs, 2, "offline chip appends user + assistant bubbles")
		T.eq(msgs[1].role, "user")
		T.eq(msgs[2].role, "assistant")
		T.ok(msgs[2].text:find("Symmetry", 1, true) ~= nil, "offline reply answers What is symmetry?")

		-- Keep exactly 1 top content.tutor.off notice card after multiple offline questions.
		env.send_fields("alice", "crystalminer:tutor", { send = "Send", msg = "What is the Mystery Lab symmetry?" })
		T.eq(#msgs, 4, "second offline question appends user + assistant bubbles")
		T.eq(msgs[4].text:find("4/m", 1, true), nil, "offline Mystery Lab reply has zero 4/m leak")
		local fs_after = env.forms[#env.forms].fs
		local needle, count, pos = UI.esc(content.tutor.off), 0, 1
		while true do
			local s = fs_after:find(needle, pos, true)
			if not s then break end
			count = count + 1
			pos = s + #needle
		end
		T.eq(count, 1, "still exactly 1 top offline notice card")

		-- Help Desk button opens /support cleanly.
		env.send_fields("alice", "crystalminer:tutor", { open_support = "1" })
		T.eq(env.forms[#env.forms].form, "crystalminer:support", "Help Desk button opens /support")
	end)

	-- Online mode: closing /ask mid-request delivers the reply directly in chat.
	with_ui_harness({ tier = 1, tutor_on = true }, function(env)
		T.eq(env.cm.open_tutor("alice"), true)
		env.send_fields("alice", "crystalminer:tutor", { send = "Send", msg = "What is inversion?" })
		T.eq(#env.http_reqs, 1)
		env.send_fields("alice", "crystalminer:tutor", { quit = "true" })
		local forms_before = #env.forms
		local chats_before = #env.chats
		env.http_reqs[1].cb({
			succeeded = true,
			code = 200,
			data = "An **inversion centre** sends every point through the middle.",
		})
		T.eq(#env.forms, forms_before, "closed /ask window is not forcibly reopened")
		T.ok(#env.chats > chats_before, "reply delivered in chat when /ask closed mid-request")
		local msg = env.chats[#env.chats].msg
		T.ok(msg:find("inversion centre", 1, true) ~= nil, "chat reply contains actual answer text")
		T.eq(msg:find("**", 1, true), nil, "chat reply strips markdown bold asterisks")
		T.ok(msg:find("(Type /ask to keep chatting)", 1, true) ~= nil, "chat reply invites /ask")
	end)
end)

T.run("Support Tab 4 & Persona Chat auto-scroll containers, header portraits, field bgcolor, and Tab 1-3 async notification", function()
	-- Offline auto-scroll, header portraits, and field bgcolor.
	with_ui_harness({ tier = 2, tutor_on = false }, function(env)
		T.eq(env.cm.open_support("alice", 4), true)
		local sfs0 = env.forms[#env.forms].fs
		T.ok(sfs0:find("crystalminer_npc_support_front.png", 1, true) ~= nil, "Support header renders Aura portrait")
		T.ok(sfs0:find("scroll_container[", 1, true) ~= nil and sfs0:find("scroll_container_end[]", 1, true) ~= nil,
			"Support Tab 4 wraps chat log in scroll_container")
		T.ok(sfs0:find("style[sup_msg;border=false;bgcolor=#0B1120FF;", 1, true) ~= nil,
			"Support Tab 4 styles sup_msg field with #0B1120FF")

		for i = 1, 5 do
			env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = "How do I fly? #" .. i })
		end
		local sfs_many = env.forms[#env.forms].fs
		local sup_max = tonumber(sfs_many:match("scrollbar%[[^%]]*;sup_scroll;(%d+)%]"))
		T.ok(sup_max ~= nil and sup_max > 0, "Support Tab 4 scrollbar auto-scrolls to max > 0 (" .. tostring(sup_max) .. ")")

		-- Persona chat auto-scroll & portrait.
		T.eq(env.cm.open_persona_chat("alice", "librarian", "Archivist Clara"), true)
		local pfs0 = env.forms[#env.forms].fs
		T.ok(pfs0:find("crystalminer_npc_librarian_front.png", 1, true) ~= nil, "Persona header renders Clara portrait")
		T.ok(pfs0:find("scroll_container[", 1, true) ~= nil and pfs0:find("scroll_container_end[]", 1, true) ~= nil,
			"Persona Chat wraps chat log in scroll_container")
		T.ok(pfs0:find("style[p_msg;border=false;bgcolor=#0B1120FF;", 1, true) ~= nil,
			"Persona Chat styles p_msg field with #0B1120FF")
		for i = 1, 5 do
			env.send_fields("alice", "crystalminer:persona_chat", { p_send = "Send", p_msg = "Tell me about Shelf 231 #" .. i })
		end
		local pfs_many = env.forms[#env.forms].fs
		local p_max = tonumber(pfs_many:match("scrollbar%[[^%]]*;p_scroll;(%d+)%]"))
		T.ok(p_max ~= nil and p_max > 0, "Persona Chat scrollbar auto-scrolls to max > 0 (" .. tostring(p_max) .. ")")
	end)

	-- Tab 1-3 must NOT swallow async Tab 4 AI replies (#174 #7).
	with_ui_harness({ tier = 2, tutor_on = true }, function(env)
		T.eq(env.cm.open_support("alice", 4), true)
		env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = "Where is the campus?" })
		T.eq(#env.http_reqs, 1, "Tab 4 HTTP request dispatched")

		-- Player switches to Tab 1 while waiting for Aura's async reply.
		env.send_fields("alice", "crystalminer:support", { tab_1 = "1" })
		local forms_before = #env.forms
		local chats_before = #env.chats

		env.http_reqs[1].cb({
			succeeded = true,
			code = 200,
			data = "Step through **Gallery 1**'s **side doors** to visit the campus!",
		})

		T.eq(#env.forms, forms_before, "Tab 1 stays undisturbed when Tab 4 async reply arrives")
		T.ok(#env.chats > chats_before, "chat notification delivered when Tab 1-3 is open during Tab 4 reply")
		local note = env.chats[#env.chats].msg
		T.ok(note:find("Concierge Aura", 1, true) ~= nil and note:find("Gallery 1's side doors", 1, true) ~= nil,
			"chat notification contains Aura attribution and stripped reply text: " .. note)
		T.eq(note:find("**", 1, true), nil, "Tab 1-3 async chat delivery strips raw **bold** markers")
	end)
end)

T.run("Stage 3B regressions: support/scout keyword routing and persona/Prism header & sidebar breathing room", function()
	-- 1. Support & Scout offline keyword routing: word-boundary "ai" and specific mirror/inversion rules before broad "symmetry".
	T.eq(rawget(_G, "core"), nil, "pure-Lua load without core global")
	local SP = assert(loadfile("mods/crystalminer/support.lua"))()

	local r_sup_inv = SP.offline_reply("support", "Explain inversion")
	T.ok(r_sup_inv:find("inversion centre (-1)", 1, true) ~= nil,
		"support 'Explain inversion' must return inversion reply, got: " .. r_sup_inv)
	T.eq(r_sup_inv:find("Connect AI", 1, true), nil,
		"support 'Explain inversion' must not trigger AI setup via 'ai' in 'explain'")
	T.ok(SP.offline_reply("support", "How do I connect AI?"):find("Connect AI", 1, true) ~= nil,
		"support standalone word 'AI' still triggers Connect AI reply")

	local r_sup_mir = SP.offline_reply("support", "What is mirror symmetry?")
	T.ok(r_sup_mir:find("mirror plane (m)", 1, true) ~= nil,
		"support 'What is mirror symmetry?' returns mirror reply, got: " .. r_sup_mir)
	T.eq(r_sup_mir:find("free_lab", 1, true), nil,
		"support 'What is mirror symmetry?' must not be shadowed by broad symmetry/Free Lab rule")

	local r_sct_mir = SP.offline_reply("scout", "What is mirror symmetry?")
	T.ok(r_sct_mir:find("mirror plane (m)", 1, true) ~= nil,
		"scout 'What is mirror symmetry?' returns mirror reply, got: " .. r_sct_mir)
	T.eq(r_sct_mir:find("Start with Tier 1", 1, true), nil,
		"scout 'What is mirror symmetry?' must not match 'try' in 'symmetry'")
	T.eq(r_sct_mir:find("free_lab", 1, true), nil,
		"scout 'What is mirror symmetry?' must not be shadowed by broad symmetry/Free Lab rule")

	local r_sct_inv = SP.offline_reply("scout", "Explain inversion")
	T.ok(r_sct_inv:find("inversion centre (-1)", 1, true) ~= nil,
		"scout 'Explain inversion' returns inversion reply, got: " .. r_sct_inv)
	T.ok(SP.offline_reply("scout", "Which world should I try?"):find("Start with Tier 1", 1, true) ~= nil,
		"scout 'Which world should I try?' still routes to Tier 1 recommendation")

	-- 2. Persona header text_w breathing room & Prism sidebar about box h >= 3.80.
	with_ui_harness({ tier = 2, tutor_on = false }, function(env)
		for _, pid in ipairs({ "librarian", "scout" }) do
			T.eq(env.cm.open_persona_chat("alice", pid), true)
			local fs = env.forms[#env.forms].fs
			T.ok(fs:find("Offline · Instant", 1, true) ~= nil and fs:find("Offline · Instant Replies", 1, true) == nil,
				pid .. " uses compact 'Offline · Instant' badge")
			local hdr_w = tonumber(fs:match("hypertext%[[^;]+;([%d%.]+),[%d%.]+;hdr;"))
			T.ok(hdr_w ~= nil and hdr_w >= 8.0,
				pid .. " header text_w >= 8.0 for 1-line subtitle fit (got " .. tostring(hdr_w) .. ")")
		end

		T.eq(env.cm.open_tutor("alice"), true)
		local tfs = env.forms[#env.forms].fs
		local about_h = tonumber(tfs:match("hypertext%[[^;]+;[%d%.]+,([%d%.]+);about;"))
		T.ok(about_h ~= nil and about_h >= 3.80,
			"Prism sidebar 'about' hypertext h >= 3.80 (got " .. tostring(about_h) .. ")")
		T.ok(tfs:find("field[5.35,9.25;9.9,0.85;msg;;]", 1, true) ~= nil,
			"Prism msg input field geometry preserved")
	end)
end)

T.run("Round 2 regressions: offline /support length guard (with & without T), Tab 4 'New chat', Café Lattice & calm Prism offline card", function()
	-- 1. Calm Prism offline card (no error red UI.CARD_ERR, no redundant second offline bubble),
	--    Tab 4 'New chat' button, Café Lattice consistency, and offline 300-char UTF-8 cap.
	with_ui_harness({ tier = 1, tutor_on = false }, function(env)
		-- Prism offline card uses calm note styling (never error red) and omits redundant bubble.
		T.eq(env.cm.open_tutor("alice"), true)
		local tfs = env.forms[#env.forms].fs
		T.ok(tfs:find(UI.esc(content.tutor.off), 1, true) ~= nil, "Prism offline card renders content.tutor.off")
		T.eq(tfs:find("Offline notes are ready!", 1, true), nil, "Prism omits redundant second offline bubble")
		T.eq(tfs:find(UI.CARD_ERR, 1, true), nil, "Prism offline status card must not use error red UI.CARD_ERR")
		T.eq(tfs:find(UI.ERR_TEXT, 1, true), nil, "Prism offline status header must not use error red UI.ERR_TEXT")

		-- /support Tab 1 & Barista persona standardize Café Lattice; Tab 4 renames Clear -> New chat.
		T.eq(env.cm.open_support("alice", 1), true)
		local sfs1 = env.forms[#env.forms].fs
		T.ok(sfs1:find("Café Lattice", 1, true) ~= nil and sfs1:find("Cafe Lattice", 1, true) == nil,
			"Support Tab 1 uses accented Café Lattice")

		T.eq(env.cm.open_support("alice", 4), true)
		local sfs4 = env.forms[#env.forms].fs
		T.ok(sfs4:find("button[15.38,9.20;2.07,0.82;sup_clear;New chat]", 1, true) ~= nil,
			"Support Tab 4 labels reset button 'New chat'")
		T.eq(sfs4:find(";sup_clear;Clear]", 1, true), nil, "Support Tab 4 omits old 'Clear' label")

		-- Offline /support rejects 301-char ASCII and 301-char UTF-8 payloads before pushing into st.msgs.
		local over_ascii = string.rep("x", 301)
		env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = over_ascii })
		local sfs_over = env.forms[#env.forms].fs
		T.ok(sfs_over:find("300", 1, true) ~= nil, "offline /support shows 300-char limit notice")
		T.eq(sfs_over:find(over_ascii, 1, true), nil, "oversized ASCII payload was NOT pushed into offline support msgs")

		local over_utf8 = string.rep("é", 301)
		env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = over_utf8 })
		local sfs_over_u = env.forms[#env.forms].fs
		T.eq(sfs_over_u:find(over_utf8, 1, true), nil, "oversized 301-char UTF-8 payload was NOT pushed")

		-- Exactly 300 UTF-8 characters (600 bytes) IS accepted offline, and 'New chat' clears it cleanly.
		local ok_utf8 = string.rep("é", 300)
		env.send_fields("alice", "crystalminer:support", { sup_send = "Send", sup_msg = ok_utf8 })
		local sfs_ok = env.forms[#env.forms].fs
		T.ok(sfs_ok:find(ok_utf8, 1, true) ~= nil, "300-char UTF-8 message accepted offline")
		env.send_fields("alice", "crystalminer:support", { sup_clear = "New chat" })
		T.eq(env.forms[#env.forms].fs:find(ok_utf8, 1, true), nil, "'New chat' clears support chat history")

		-- Offline persona chat (Barista Matteo) also enforces the 300-char cap and uses Café Lattice.
		T.eq(env.cm.open_persona_chat("alice", "barista", "Barista Matteo"), true)
		local bfs = env.forms[#env.forms].fs
		T.ok(bfs:find("Café Lattice", 1, true) ~= nil and bfs:find("Cafe Lattice", 1, true) == nil,
			"Barista persona header uses accented Café Lattice")
		env.send_fields("alice", "crystalminer:persona_chat", { p_send = "Send", p_msg = over_ascii })
		local bfs_over = env.forms[#env.forms].fs
		T.ok(bfs_over:find("300", 1, true) ~= nil, "offline persona chat shows 300-char limit notice")
		T.eq(bfs_over:find(over_ascii, 1, true), nil, "oversized payload was NOT pushed into offline persona msgs")
	end)

	-- 2. Fallback length check when cm.tutor / T is nil inside support.lua.
	local saved_core, saved_cm = rawget(_G, "core"), rawget(_G, "crystalminer")
	local forms, field_cbs = {}, {}
	local player = { is_player = function() return true end, get_player_name = function() return "bob" end,
		get_pos = function() return { x = 0, y = 1, z = 0 } end }
	rawset(_G, "core", {
		get_modpath = function() return "mods/crystalminer" end,
		formspec_escape = function(s) return UI.esc(s) end,
		colorize = function(_, s) return tostring(s) end,
		show_formspec = function(n, f, fs) forms[#forms + 1] = { n = n, f = f, fs = fs } end,
		close_formspec = function() end,
		chat_send_player = function() end,
		get_player_by_name = function(n) return n == "bob" and player or nil end,
		register_chatcommand = function() end,
		register_on_player_receive_fields = function(cb) field_cbs[#field_cbs + 1] = cb end,
		register_on_leaveplayer = function() end,
	})
	rawset(_G, "crystalminer", {
		load = function(m) return require(m:gsub("%.lua$", "")) end,
		-- tutor intentionally nil so T is nil inside support.lua!
	})
	local ok_nil, err_nil = pcall(function()
		assert(loadfile("mods/crystalminer/support.lua"))({})
		crystalminer.open_support("bob", 4)
		local over_u = string.rep("é", 301)
		field_cbs[1](player, "crystalminer:support", { sup_send = "Send", sup_msg = over_u })
		T.ok(forms[#forms].fs:find("300", 1, true) ~= nil, "T==nil fallback notices 300-char cap")
		T.eq(forms[#forms].fs:find(over_u, 1, true), nil, "T==nil fallback blocks 301-char UTF-8 payload")
		local ok_u = string.rep("é", 300)
		field_cbs[1](player, "crystalminer:support", { sup_send = "Send", sup_msg = ok_u })
		T.ok(forms[#forms].fs:find(ok_u, 1, true) ~= nil, "T==nil fallback accepts 300-char UTF-8 payload")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	if not ok_nil then error(err_nil) end
end)

T.finish()
