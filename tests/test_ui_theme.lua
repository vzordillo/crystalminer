-- Automated UI Consistency & Layout Regression Suite for crystalminer.
-- Audits EVERY modal and HUD in the entire game:
--   1. Shared pure-Lua `ui_theme.lua` design tokens, helpers, zero `core` calls, GSET == 0.
--   2. Full-game source scan: zero `bgcolor[...;true]`, zero `4/m` leaks in UI modules,
--      GSET == 0 on all modified UI modules (`init.lua` GSET == 1).
--   3. Live-rendered audit of EVERY full modal & compact prompt across ALL states:
--      Progress Board (`I`), Teacher `/class`, Assessment Intro & Items, Prism (`/ask`) +
--      offline notice deduplication, Support (`/support` tabs 1..4), Persona Chat (all 3),
--      NPC Dialog (all 37 NPCs), Guide Window, Library Catalog & 14 Books, World Map (`/map`
--      all 3 tabs), all 12 Interactive Labs, Symmetry Quiz (all 40 items), Try-it Pad
--      Prediction (all 4 levers), Orbit Count Prediction, and Gallery 3 Clue Crystals (all 6).
--   4. Canonical `#0F172A` background, unified `#1A2438FF` header bar, consistent top-right
--      `Close` button on every full modal, zero unstyled default-grey dialogs, zero clipped
--      buttons, zero overlapping buttons, and zero out-of-bounds widgets.
--   5. Compass HUD positioned cleanly on right margin below circular minimap (x=1, y=0,
--      offset.y >= 220 when minimap active; offset.y <= 24 when `/minimap off`).

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local UI = require("ui_theme")
local N = require("navigation")
local I = require("interactions")
local B = require("library_books")
local R = require("npc_roster")
local content = require("content")
local guides = require("guides")
local T = require("testlib")

print("ui_theme & full-game UI consistency")

---------------------------------------------------------------------------- formspec parser

local function utf8_len(s)
	local n = 0
	for _ in tostring(s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
	return n
end

local function unescape(s)
	return (tostring(s or ""):gsub("\\(.)", "%1"))
end

-- Strict Luanti formspec tokenizer & syntax validator matching GUIFormSpecMenu::parseElement:
-- catches unescaped '[' inside elements, premature ']' leaking trailing text, unbalanced ']',
-- invalid element arity (especially hypertext != 4 parts from unescaped ';'), and HTML entities
-- (&amp;, &lt;, &gt;) which Luanti hypertext does NOT decode (and whose ';' breaks formspecs!).
local function validate_luanti_syntax(tag, fs)
	local i, len = 1, #fs
	local elem_count = 0
	local hypertext_nodes = {}
	while i <= len do
		local ws_s, ws_e = fs:find("^[ \t\r\n]+", i)
		if ws_e then i = ws_e + 1 end
		if i > len then break end
		local ns, ne, name = fs:find("^([a-z0-9_]+)%[", i)
		T.ok(ns ~= nil, string.format(
			"%s: unexpected non-element token at byte %d: %q",
			tag, i, fs:sub(i, math.min(len, i + 40))))
		local j = ne + 1
		local parts, cur = {}, {}
		local closed = false
		while j <= len do
			local ch = fs:sub(j, j)
			if ch == "\\" and j < len then
				cur[#cur + 1] = fs:sub(j, j + 1)
				j = j + 2
			elseif ch == "[" then
				error(string.format(
					"%s: unescaped '[' inside %s[...] near %q",
					tag, name, fs:sub(math.max(1, j - 15), math.min(len, j + 25))))
			elseif ch == ";" then
				parts[#parts + 1] = table.concat(cur)
				cur = {}
				j = j + 1
			elseif ch == "]" then
				parts[#parts + 1] = table.concat(cur)
				closed = true
				j = j + 1
				break
			else
				cur[#cur + 1] = ch
				j = j + 1
			end
		end
		T.ok(closed, string.format("%s: unclosed element %s[...]", tag, name))
		elem_count = elem_count + 1
		if name == "hypertext" then
			T.eq(#parts, 4, string.format(
				"%s: hypertext '%s' must have exactly 4 ';'-separated parts (got %d; unescaped ';' in text?): %q",
				tag, parts[3] or "?", #parts, (parts[4] or ""):sub(1, 80)))
			local txt = parts[4] or ""
			T.ok(txt:find("&amp;", 1, true) == nil and txt:find("&lt;", 1, true) == nil
				and txt:find("&gt;", 1, true) == nil and txt:find("&quot;", 1, true) == nil,
				string.format("%s: hypertext '%s' contains HTML entity (&amp;/&lt;/&gt;) unsupported by Luanti",
					tag, parts[3] or "?"))
			local _, _, hw, hh = (parts[2] or ""):find("^([^,]+),([^,]+)$")
			hypertext_nodes[#hypertext_nodes + 1] = {
				name = parts[3] or "",
				w = tonumber(hw) or 0,
				h = tonumber(hh) or 0,
				raw = txt,
			}
		elseif name == "box" then
			T.eq(#parts, 3, tag .. ": box must have 3 parts")
		elseif name == "button" or name == "button_exit" then
			T.eq(#parts, 4, tag .. ": " .. name .. " must have 4 parts")
		elseif name == "label" then
			T.eq(#parts, 2, tag .. ": label must have 2 parts")
		elseif name == "image" then
			T.eq(#parts, 3, tag .. ": image must have 3 parts")
		elseif name == "field" or name == "textarea" then
			T.eq(#parts, 5, tag .. ": " .. name .. " must have 5 parts")
		end
		i = j
	end
	T.ok(elem_count >= 2, tag .. ": parsed valid formspec elements")
	return hypertext_nodes
end

local function parse_buttons(fs)
	local out = {}
	local i, len, in_scroll = 1, #fs, false
	while i <= len do
		local s, e, kind = fs:find("([a-z_]+)%[", i)
		if not s then break end
		if kind == "scroll_container" then in_scroll = true
		elseif kind == "scroll_container_end" then in_scroll = false end
		if kind == "button" or kind == "button_exit" then
			local j, buf = e + 1, {}
			while j <= len do
				local ch = fs:sub(j, j)
				if ch == "\\" and j < len then buf[#buf + 1] = fs:sub(j, j + 1); j = j + 2
				elseif ch == "]" then break
				else buf[#buf + 1] = ch; j = j + 1 end
			end
			local inner = table.concat(buf)
			local parts, cur, k = {}, {}, 1
			while k <= #inner do
				local ch = inner:sub(k, k)
				if ch == "\\" and k < #inner then cur[#cur + 1] = inner:sub(k, k + 1); k = k + 2
				elseif ch == ";" then parts[#parts + 1] = table.concat(cur); cur = {}; k = k + 1
				else cur[#cur + 1] = ch; k = k + 1 end
			end
			parts[#parts + 1] = table.concat(cur)
			local x, y = parts[1]:match("^([^,]+),([^,]+)$")
			local w, h = parts[2]:match("^([^,]+),([^,]+)$")
			local label = unescape(parts[4] or "")
			local max_line = 0
			for line in (label .. "\n"):gmatch("(.-)\n") do
				local l = utf8_len(line)
				if l > max_line then max_line = l end
			end
			out[#out + 1] = {
				kind = kind,
				x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h),
				name = parts[3] or "", label = label, chars = max_line, scroll = in_scroll,
			}
			i = j + 1
		else
			i = e + 1
		end
	end
	return out
end

local function audit_formspec(tag, fs, mode)
	T.ok(type(fs) == "string" and #fs > 40, tag .. " returned non-empty formspec")
	T.ok(fs:find("formspec_version%[4%]") ~= nil, tag .. " uses formspec_version[4]")
	local hypertext_nodes = validate_luanti_syntax(tag, fs)
	-- Check header bar hypertext vertical fit so titles/subtitles never clip or spawn scrollbars.
	for _, ht in ipairs(hypertext_nodes) do
		if ht.name == "hdr" or ht.name == "book_hdr" or ht.name == "npc_hdr" then
			local plain = unescape(ht.raw):gsub("<[^>]+>", "")
			local lines = 0
			local chars_per_unit = 6.2
			local per_line = math.max(12, math.floor(ht.w * chars_per_unit))
			for para in (plain .. "\n"):gmatch("(.-)\n") do
				lines = lines + math.max(1, math.ceil(utf8_len(para) / per_line))
			end
			-- Title (~0.42u) + subsequent lines (~0.30u each) must fit cleanly inside ht.h + small slack
			local est_h = 0.42 + math.max(0, lines - 1) * 0.30
			T.ok(est_h <= ht.h + 0.08, string.format(
				"%s header '%s' overflows vertically: %d wrapped lines (est %.2fu > h=%.2fu, w=%.2fu, text=%q)",
				tag, ht.name, lines, est_h, ht.h, ht.w, plain))
		end
	end
	T.ok(fs:find("bgcolor%[[^%]]*;true%]") == nil, tag .. " has zero bgcolor[...;true]")
	T.ok(fs:find("#0F172A", 1, true) ~= nil, tag .. " uses canonical #0F172A Slate background")
	T.ok(fs:find("style_type%[button;bgcolor=#24324AFF;textcolor=#F1F5F9%]", 1) ~= nil,
		tag .. " applies unified default button style (no raw grey)")
	T.ok(fs:find("#1A2438FF", 1, true) ~= nil, tag .. " includes unified #1A2438FF header bar")

	local sz_w, sz_h = fs:match("size%[([^,]+),([^%]]+)%]")
	sz_w, sz_h = tonumber(sz_w), tonumber(sz_h)
	T.ok(sz_w and sz_h and sz_w > 0 and sz_h > 0, tag .. " declares valid size[W,H]")

	if mode == "compact" then
		T.ok(fs:find("bgcolor%[#0F172AF0;false%]") ~= nil, tag .. " uses compact #0F172AF0;false backdrop")
		T.ok(fs:find("position%[0%.5,0%.97%]anchor%[0%.5,1%]") ~= nil, tag .. " is bottom-docked")
	else
		T.ok(fs:find("bgcolor%[#0F172AF5;both;#00000066%]") ~= nil, tag .. " uses full modal #0F172AF5;both;#00000066 backdrop")
	end

	local btns = parse_buttons(fs)
	local top_right_close = false
	local compact_close = false
	for idx, b in ipairs(btns) do
		local need = b.chars * 0.165 + 0.38
		T.ok(b.w and b.w >= need, string.format(
			"%s button '%s' clips text: w=%.2f < need=%.2f (chars=%d, label=%q)",
			tag, b.name, b.w or -1, need, b.chars, b.label))
		if not b.scroll then
			T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= sz_w + 0.01 and b.y + b.h <= sz_h + 0.01,
				string.format("%s button '%s' (%.2f,%.2f %.2fx%.2f) inside %.2fx%.2f",
					tag, b.name, b.x or -1, b.y or -1, b.w or -1, b.h or -1, sz_w, sz_h))
			if b.kind == "button_exit" and b.label == "Close"
				and b.x >= sz_w - 2.60 and b.y <= 0.85 and b.w >= 1.90 then
				top_right_close = true
			end
			if b.kind == "button_exit" and b.label == "Close"
				and b.x >= sz_w - 2.20 and b.y <= 0.70 and b.w >= 1.35 then
				compact_close = true
			end
		end
		for j = idx + 1, #btns do
			local o = btns[j]
			if b.scroll == o.scroll then
				local ox = math.min(b.x + b.w, o.x + o.w) - math.max(b.x, o.x)
				local oy = math.min(b.y + b.h, o.y + o.h) - math.max(b.y, o.y)
				T.ok(not (ox > 0.005 and oy > 0.005), string.format(
					"%s buttons '%s' and '%s' overlap (ox=%.2f, oy=%.2f)", tag, b.name, o.name, ox, oy))
			end
		end
	end
	if mode == "full" then
		T.ok(top_right_close, tag .. " places Close button cleanly in top-right header bar")
	elseif mode == "compact" then
		T.ok(compact_close, tag .. " places compact Close button_exit cleanly in top-right header bar")
	end
	return #btns
end

---------------------------------------------------------------------------- 1. Pure theme module

T.run("ui_theme.lua pure tokens, builders, and zero core dependency", function()
	T.eq(rawget(_G, "core"), nil, "loaded cleanly with zero core global")
	T.eq(UI.BG, "#0F172AF5")
	T.eq(UI.BG_COMPACT, "#0F172AF0")
	T.eq(UI.DIM, "#00000066")
	T.eq(UI.HEADER, "#1A2438FF")
	T.eq(UI.PANEL, "#141D2EFF")
	T.eq(UI.WELL, "#0B1120FF")
	T.eq(UI.CARD_DARK, "#182338FF")
	T.eq(UI.CARD_ERR, "#361D26FF")
	T.eq(UI.CARD_OK, "#16382EFF")
	T.eq(UI.CARD_WARN, "#382916FF")
	T.eq(UI.BTN, "#24324AFF")
	T.eq(UI.BTN_PRIMARY, "#0F766EFF")
	T.eq(UI.BTN_ACCENT, "#9A6712FF")
	T.eq(UI.BTN_CLOSE, "#334155FF")
	T.eq(UI.TITLE, "#FFD866")

	local sample = UI.preamble(16, 10) .. UI.header(16, "Test Title", "Subtitle")
	audit_formspec("ui_theme:sample", sample, "full")
	local compact = UI.preamble(12, 4.5, { compact = true }) .. UI.compact_header(12, "Compact", "Sub")
	audit_formspec("ui_theme:compact", compact, "compact")
end)

---------------------------------------------------------------------------- 2. Static & bytecode audit

T.run("source hygiene: zero bgcolor[...;true], zero 4/m leaks, and GSET == 0 across UI modules", function()
	local p_ls = assert(io.popen("ls mods/crystalminer/*.lua"))
	local lua_files = p_ls:read("*a")
	p_ls:close()
	local scanned = 0
	for path in lua_files:gmatch("[^\r\n]+") do
		scanned = scanned + 1
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:find("bgcolor%[[^%]]*;true%]") == nil, path .. " has zero bgcolor[...;true]")
	end
	T.ok(scanned >= 55, "scanned all crystalminer Lua modules (" .. scanned .. ")")

	local forbidden_pg = "4" .. "/m"
	local ui_mods = {
		"mods/crystalminer/ui_theme.lua",
		"mods/crystalminer/tutor_window.lua",
		"mods/crystalminer/interactions.lua",
		"mods/crystalminer/support.lua",
		"mods/crystalminer/npc.lua",
		"mods/crystalminer/navigation.lua",
		"mods/crystalminer/library_books.lua",
		"mods/crystalminer/guide_window.lua",
		"mods/crystalminer/learning.lua",
		"mods/crystalminer/museum.lua",
	}
	local function count_gsets(path)
		local ok, bc = pcall(require, "jit.bc")
		if ok and bc and bc.dump then
			local n = 0
			bc.dump(assert(loadfile(path)), {
				write = function(_, s) for _ in s:gmatch("%sGSET%s") do n = n + 1 end end,
				flush = function() end,
			}, true)
			return n
		end
		local p = assert(io.popen("luajit -bl " .. path, "r"))
		local out = p:read("*a") or ""
		p:close()
		local n = 0
		for _ in out:gmatch("%sGSET%s") do n = n + 1 end
		return n
	end
	for _, path in ipairs(ui_mods) do
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:lower():find(forbidden_pg, 1, true) == nil, path .. " has zero 4/m leaks")
		T.eq(count_gsets(path), 0, path .. " has GSET == 0")
	end
	T.eq(count_gsets("mods/crystalminer/init.lua"), 1, "init.lua has GSET == 1")
end)

---------------------------------------------------------------------------- 3. Pure-Lua modal audit

T.run("pure-Lua modals: all 12 interactions labs, /map (3 tabs), and 14-book library pass unified audit", function()
	local total_btns = 0
	local all_read = {}
	for _, bk in ipairs(B.list) do all_read[bk.id] = true end

	local cases = {
		{ "bragg:lab", I.bragg_formspec(I.default_bragg_state()) },
		{ "bragg:impossible", I.bragg_formspec({ tab = "lab", d = 1.5, theta = 30, source = "cu", n = 3, notice = "No peak." }) },
		{ "bragg:ref", I.bragg_formspec({ tab = "ref", d = 2.5, theta = 30, source = "cu", n = 1, notice = "" }) },
		{ "shop:notice", I.unit_cell_shop_formspec("gemstone_vault", "Equipped Gemstone Vault!") },
		{ "shop:plain", I.unit_cell_shop_formspec("classic_rainbow", "") },
		{ "maze_finish:best", I.maze_finish_formspec(14.5, 14.5, true) },
		{ "maze_finish:rep", I.maze_finish_formspec(19.2, 14.5, false) },
		{ "stage_demo:on", I.stage_demo_formspec("roto_bar4", "Running live 3D demo!") },
		{ "stage_demo:idle", I.stage_demo_formspec(nil, "") },
		{ "notebook:?", I.mystery_notebook_formspec(I.default_notebook()) },
		{ "notebook:filled", I.mystery_notebook_formspec({ r2 = "yes", r3 = "no", r4 = "yes", mv = "no", mh = "yes", inv = "yes", cnt = 48 }) },
		{ "geode:chal:0", I.geode_lab_formspec({ tab = "challenge", target_idx = 1 }) },
		{ "geode:chal:solved", I.geode_lab_formspec({ tab = "challenge", target_idx = 3, step_hardness = true, step_cleavage = true, step_habit = true, solved = true }) },
		{ "sync:outside", I.synchrotron_formspec({ energy_idx = 1, plane_id = "lysozyme", theta_max = 45 }) },
		{ "books:cat:all", B.catalog_formspec({ read_map = all_read, read_count = 14, highlight = all_read, shelf_name = "Royal Library" }) },
		{ "books:cat:empty", B.catalog_formspec({}) },
	}
	for _, s in ipairs(I.LAUE_SAMPLES) do
		cases[#cases + 1] = { "diff:" .. s.id, I.diffractometer_formspec(s.id, true, 2) }
	end
	for _, d in ipairs(I.CAFE_DRINKS) do
		cases[#cases + 1] = { "cafe:" .. d.id, I.cafe_formspec(d.id, true) }
	end
	cases[#cases + 1] = { "cafe:none", I.cafe_formspec(nil, false) }
	for _, sp in ipairs(I.SPECIMENS) do
		cases[#cases + 1] = { "spec:" .. sp.id, I.specimen_formspec(sp.id) }
	end
	for ei = 1, #I.SYNCHROTRON_ENERGIES do
		cases[#cases + 1] = { "sync:e" .. ei, I.synchrotron_formspec({ energy_idx = ei, plane_id = "lysozyme", theta_max = 90 }) }
	end
	for _, sp in ipairs(I.GEODE_SPECIES) do
		cases[#cases + 1] = { "geode:cat:" .. sp.id, I.geode_lab_formspec({ tab = "catalog", selected = sp.id }) }
	end
	for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do
		cases[#cases + 1] = { "glasshouse:" .. tp.id, I.glasshouse_formspec(tp.id) }
	end
	for _, tier in ipairs({ 0, 1, 4 }) do
		cases[#cases + 1] = { "atlas:town:t" .. tier, I.continent_atlas_formspec({ x = 0, y = 1, z = 70 }, tier, "") }
		cases[#cases + 1] = { "atlas:cont:t" .. tier, I.continent_atlas_formspec({ x = 720, y = 1, z = 720 }, tier, "Locked") }
		cases[#cases + 1] = { "atlas:corner:t" .. tier, I.continent_atlas_formspec({ x = 1040, y = 1, z = 1040 }, tier, "") }
	end
	for _, bk in ipairs(B.list) do
		cases[#cases + 1] = { "book:p1:" .. bk.id, B.book_formspec(bk.id, 1, { read_map = all_read, read_count = 14, shelf_name = "Royal Crystallographic Library" }) }
		cases[#cases + 1] = { "book:p2:" .. bk.id, B.book_formspec(bk.id, 2, { read_map = all_read, read_count = 14 }) }
		cases[#cases + 1] = { "book:last:" .. bk.id, B.book_formspec(bk.id, #bk.pages, { read_map = all_read, read_count = 14 }) }
	end
	for tab = 1, 3 do
		for _, tier in ipairs({ 0, 1, 4 }) do
			for _, trk in ipairs({ false, true }) do
				cases[#cases + 1] = {
					string.format("map:t%d:tier%d:trk%s", tab, tier, tostring(trk)),
					N.map_formspec({
						pos = tab == 2 and { x = 146, y = -18, z = -76 }
							or (tab == 3 and { x = 480, y = 1, z = 480 } or { x = 0, y = 1, z = -44 }),
						yaw = 0, tab = tab, tier = tier,
						tracked_id = trk and (tab == 2 and "amethyst_cathedral" or (tab == 3 and "mystery_lab" or "market")) or nil,
					}),
				}
			end
		end
	end

	for _, c in ipairs(cases) do
		total_btns = total_btns + audit_formspec(c[1], c[2], "full")
	end
	T.ok(total_btns >= 1200, "audited >= 1200 pure-Lua modal buttons (" .. total_btns .. ")")
end)

---------------------------------------------------------------------------- 4. Runtime modals + Prism dedup + Compass HUD

local function with_full_runtime(fn)
	local saved = {
		core = rawget(_G, "core"),
		crystalminer = rawget(_G, "crystalminer"),
		vector = rawget(_G, "vector"),
		PcgRandom = rawget(_G, "PcgRandom"),
		VoxelArea = rawget(_G, "VoxelArea"),
	}
	local storage_data, players, forms, cmds = {}, {}, {}, {}
	local join_cbs, recv_cbs = {}, {}
	local cids, next_cid = { air = 0, ignore = 1 }, 2
	local function get_cid(name)
		if not cids[name] then cids[name] = next_cid; next_cid = next_cid + 1 end
		return cids[name]
	end
	local storage = {
		get_string = function(_, k) return storage_data[k] or "" end,
		set_string = function(_, k, v) storage_data[k] = (v == nil or v == "") and nil or tostring(v) end,
		to_table = function() return { fields = storage_data } end,
	}
	local function make_player(name, pos)
		local p = {
			pos = pos or { x = 0, y = 1, z = -44 },
			yaw = 0,
			huds = {},
			next_hud = 0,
			hud_flags = {},
			minimap_selected = 0,
			inv_fs = "",
		}
		p.obj = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = p.pos.x, y = p.pos.y, z = p.pos.z } end,
			set_pos = function(_, np) p.pos = { x = np.x, y = np.y, z = np.z } end,
			get_look_horizontal = function() return p.yaw end,
			set_look_horizontal = function(_, y) p.yaw = y end,
			set_look_vertical = function() end,
			get_look_dir = function() return { x = 0, y = 0, z = 1 } end,
			get_properties = function() return { eye_height = 1.625 } end,
			set_armor_groups = function() end,
			set_inventory_formspec = function(_, fs) p.inv_fs = fs end,
			get_inventory = function()
				return { set_size = function() end, contains_item = function() return false end, add_item = function() end }
			end,
			hud_set_flags = function(_, fl) for k, v in pairs(fl) do p.hud_flags[k] = v end end,
			hud_get_flags = function() return p.hud_flags end,
			set_minimap_modes = function(_, modes, idx) p.minimap_modes = modes; p.minimap_selected = idx end,
			hud_add = function(_, def)
				p.next_hud = p.next_hud + 1
				p.huds[p.next_hud] = def
				return p.next_hud
			end,
			hud_change = function(_, id, field, val)
				if p.huds[id] then p.huds[id][field] = val end
			end,
			hud_remove = function(_, id) p.huds[id] = nil end,
		}
		players[name] = p
		return p
	end

	local fake_core = {
		EMERGE_CANCELLED = 3, EMERGE_ERRORED = 4,
		features = { dynamic_add_media_table = true },
		registered_nodes = {}, registered_entities = {}, registered_chatcommands = cmds,
		settings = {
			get_bool = function(_, _, def) return def end,
			get = function() return nil end,
		},
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		get_worldpath = function() return "/tmp" end,
		get_mod_storage = function() return storage end,
		request_http_api = function() return nil end,
		get_us_time = function() return 1000000 end,
		get_timeofday = function() return 0.5 end,
		set_timeofday = function() end,
		set_mapgen_setting = function() end,
		log = function() end,
		pos_to_string = function(p) return string.format("(%d,%d,%d)", p.x, p.y, p.z) end,
		colorize = function(_, text) return tostring(text) end,
		formspec_escape = function(s) return UI.esc(s) end,
		serialize = function() return "return {}" end,
		deserialize = function() return nil end,
		write_json = function() return "{}" end,
		parse_json = function() return {} end,
		dynamic_add_media = function(_, cb) if cb then cb() end; return true end,
		sound_play = function() return 1 end,
		get_content_id = get_cid,
		get_name_from_content_id = function() return "air" end,
		register_privilege = function() end,
		register_item = function() end,
		register_alias = function() end,
		register_lbm = function() end,
		register_node = function() end,
		register_entity = function() end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		override_chatcommand = function(name, def)
			cmds[name] = cmds[name] or {}
			for k, v in pairs(def) do cmds[name][k] = v end
		end,
		register_on_generated = function() end,
		register_on_protection_violation = function() end,
		record_protection_violation = function() end,
		is_protected = function() return false end,
		handle_node_drops = function() end,
		item_drop = function(s) return s end,
		register_on_newplayer = function() end,
		register_on_respawnplayer = function() end,
		register_on_joinplayer = function(cb) join_cbs[#join_cbs + 1] = cb end,
		register_on_leaveplayer = function() end,
		register_on_placenode = function() end,
		register_on_dignode = function() end,
		register_on_player_receive_fields = function(cb) recv_cbs[#recv_cbs + 1] = cb end,
		register_on_mods_loaded = function() end,
		register_globalstep = function() end,
		after = function() end,
		get_node = function() return { name = "air" } end,
		set_node = function() end,
		get_meta = function() return { get_string = function() return "" end, set_string = function() end } end,
		load_area = function() end,
		emerge_area = function() end,
		get_objects_inside_radius = function() return {} end,
		add_entity = function() return nil end,
		add_particlespawner = function() return 1 end,
		delete_particlespawner = function() end,
		get_connected_players = function()
			local out = {}
			for _, p in pairs(players) do out[#out + 1] = p.obj end
			return out
		end,
		get_player_by_name = function(n) return players[n] and players[n].obj or nil end,
		get_player_privs = function() return { teacher = true } end,
		set_player_privs = function() end,
		check_player_privs = function() return true end,
		chat_send_player = function() end,
		show_formspec = function(who, form, fs) forms[who] = { form = form, fs = fs } end,
		close_formspec = function(who) forms[who] = nil end,
	}
	rawset(_G, "core", fake_core)
	rawset(_G, "vector", {
		round = function(p) return { x = math.floor(p.x + 0.5), y = math.floor(p.y + 0.5), z = math.floor(p.z + 0.5) } end,
		add = function(a, b) return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z } end,
		subtract = function(a, b) return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z } end,
		multiply = function(a, s) return { x = a.x * s, y = a.y * s, z = a.z * s } end,
		distance = function(a, b)
			local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
			return math.sqrt(dx * dx + dy * dy + dz * dz)
		end,
	})
	rawset(_G, "PcgRandom", function()
		local n = 1
		return { next = function(_, lo, hi) n = n + 1; return lo + (n % (hi - lo + 1)) end }
	end)
	rawset(_G, "VoxelArea", { new = function(_, t) return { index = function() return 1 end, MinEdge = t.MinEdge, MaxEdge = t.MaxEdge } end })

	local ok, err = pcall(function()
		assert(loadfile("mods/crystalminer/init.lua"))()
		fn({
			cm = rawget(_G, "crystalminer"),
			cmds = cmds,
			forms = forms,
			make_player = make_player,
			join = function(p) for _, cb in ipairs(join_cbs) do cb(p.obj) end end,
		})
	end)
	for k, v in pairs(saved) do rawset(_G, k, v) end
	if not ok then error(err) end
end

T.run("runtime modals: Progress Board, /class, Assessment, Prism (dedup), Support, Personas, NPCs, Guides, Quiz, Predict, Clue", function()
	with_full_runtime(function(env)
		local cm = env.cm
		local alice = env.make_player("alice", { x = 41, y = 1, z = -39 })
		env.join(alice)

		local total_btns = 0

		-- 1. Progress Board (I) across tiers 0..4
		for tier = 0, 4 do
			cm.progress("alice").tier = tier
			total_btns = total_btns + audit_formspec("board:tier" .. tier, cm.board_formspec("alice"), "full")
		end
		cm.progress("alice").tier = 1

		-- 2. Teacher /class Dashboard across all 3 scopes
		for _, scope in ipairs({ "all", "full", "intro" }) do
			env.cmds.class.func("alice", scope)
			total_btns = total_btns + audit_formspec("class:" .. scope, env.forms.alice.fs, "full")
		end

		-- 3. Pre/Post Assessment Intro & all 11 items
		for _, kind in ipairs({ "pre", "post" }) do
			for _, scope in ipairs({ "full", "intro" }) do
				total_btns = total_btns + audit_formspec("assess_intro:" .. kind .. ":" .. scope,
					cm.intro_formspec(kind, scope, scope == "intro" and 5 or 11), "full")
			end
		end
		for idx, it in ipairs(content.assessment.items) do
			total_btns = total_btns + audit_formspec("assess_item:" .. idx,
				cm.test_formspec("pre", "full", it, idx, #content.assessment.items), "full")
		end

		-- 4. Prism (/ask): unified frame across all 5 tiers + ZERO duplicate offline "I'm asleep" cards!
		cm.tutor_ask("alice", "What is symmetry?", true)
		cm.tutor_ask("alice", "Mirror or inversion?", true)
		cm.tutor_ask("alice", "Why do crystals repeat?", true)
		for tier = 0, 4 do
			cm.progress("alice").tier = tier
			total_btns = total_btns + audit_formspec("prism:offline:t" .. tier, cm.tutor_formspec("alice"), "full")
		end
		cm.progress("alice").tier = 1
		local prism_fs = cm.tutor_formspec("alice")
		local asleep_count = 0
		local needle = UI.esc(content.tutor.off)
		local pos = 1
		while true do
			local s = prism_fs:find(needle, pos, true)
			if not s then break end
			asleep_count = asleep_count + 1
			pos = s + #needle
		end
		T.eq(asleep_count, 1, "Prism offline modal renders exactly ONE 'I'm asleep' status card (no stacking)")
		T.ok(prism_fs:find("field[5.35,9.25;9.9,0.85;msg;;]", 1, true) ~= nil, "Prism preserves exact input field coordinates")

		-- 5. Support Concierge (/support) across all 4 tabs
		for tab = 1, 4 do
			cm.open_support("alice", tab)
			total_btns = total_btns + audit_formspec("support:tab" .. tab, cm.support_formspec("alice"), "full")
		end

		-- 6. AI Personas (librarian, barista, scout)
		for _, pid in ipairs({ "librarian", "barista", "scout" }) do
			cm.open_persona_chat("alice", pid)
			total_btns = total_btns + audit_formspec("persona:" .. pid, cm.persona_formspec("alice"), "full")
		end

		-- 7. All 37 NPC dialogue cards
		for _, spec in ipairs(R.list) do
			total_btns = total_btns + audit_formspec("npc:" .. spec.id, cm.npc_dialog_formspec(spec, 1), "full")
		end

		-- 8. Guide Window (with and without image, locked & unlocked)
		local guide_cnt = 0
		for id, g in pairs(guides) do
			if type(g) == "table" and g.title then
				guide_cnt = guide_cnt + 1
				total_btns = total_btns + audit_formspec("guide:" .. id,
					cm.guide_formspec(id, { "Extra tier note." }, "Locked until tier 2."), "full")
			end
		end
		T.ok(guide_cnt >= 20, "audited all place guides (" .. guide_cnt .. ")")

		-- 9. Compact bottom-docked prompts: Quiz (all 40 items), Try-it Pad (4 levers), Predict Count, Clues (all 6)
		local q_count = 0
		for _, area in ipairs({ content.gate, unpack(content.regions) }) do
			for _, qs in pairs(area.quiz or {}) do
				for _, q in ipairs(qs) do
					q_count = q_count + 1
					total_btns = total_btns + audit_formspec("quiz:" .. tostring(area.id) .. "#" .. q_count,
						cm.quiz_formspec(q, { wrong = { [0] = true }, feedback = "Not quite. " .. (q.hint or ""), review = (q_count == 1) }),
						"compact")
				end
			end
		end
		T.ok(q_count >= 40, "audited all quiz items (" .. q_count .. ")")

		for _, lever in ipairs(cm.LEVERS) do
			total_btns = total_btns + audit_formspec("predict_lever:" .. lever.letter,
				cm.predict_lever_formspec(lever), "compact")
		end
		for _, opts in ipairs({ { 1, 2, 4 }, { 1, 2, 4, 8 }, { 1, 2, 6, 12, 24 } }) do
			total_btns = total_btns + audit_formspec("predict_count:" .. #opts,
				cm.predict_count_formspec(opts), "compact")
		end
		for _, ex in ipairs(content.museum.exhibits) do
			total_btns = total_btns + audit_formspec("clue:" .. ex.id,
				cm.clue_formspec(ex, "Not quite. Count the nearest neighbours."), "compact")
		end

		-- 10. Compass HUD placement: right-aligned below circular minimap, zero top-left/top-center overlap!
		local compass_huds = {}
		for _, h in pairs(alice.huds) do
			if h.type == "text" and h.position and h.position.y == 0 then
				compass_huds[#compass_huds + 1] = h
			end
		end
		T.eq(#compass_huds, 2, "two compass HUD lines active on join")
		local ys = {}
		for _, h in ipairs(compass_huds) do
			T.eq(h.position.x, 1, "compass HUD on right edge (x=1)")
			T.eq(h.position.y, 0, "compass HUD top-anchored (y=0)")
			T.eq(h.alignment.x, -1, "compass HUD right-aligned")
			T.ok(h.offset.y >= 220, "compass HUD tucked below ~210px circular minimap (y=" .. tostring(h.offset.y) .. ")")
			ys[#ys + 1] = h.offset.y
		end
		table.sort(ys)
		T.eq(ys[1], 228, "compass line 1 at offset.y=228")
		T.eq(ys[2], 248, "compass line 2 at offset.y=248")

		-- /minimap off shifts compass HUD cleanly up to y <= 24 (line 1 = 16, line 2 = 36)
		env.cmds.minimap.func("alice", "off")
		local compact_ys = {}
		for _, h in ipairs(compass_huds) do compact_ys[#compact_ys + 1] = h.offset.y end
		table.sort(compact_ys)
		T.ok(compact_ys[1] <= 24, "compass line 1 shifts up when minimap off (y=" .. tostring(compact_ys[1]) .. ")")
		T.eq(compact_ys[1], 16)
		T.eq(compact_ys[2], 36)

		T.ok(total_btns >= 500, "audited >= 500 runtime modal buttons (" .. total_btns .. ")")
	end)
end)

T.finish()
