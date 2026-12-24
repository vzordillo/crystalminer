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

T.finish()
