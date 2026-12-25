-- Tests for library_books.lua, the upgraded sculptures.lua, and enriched furniture.lua:
-- all 14 books, crystallographic accuracy, Mystery Lab anti-leak guard, non-interference dialog
-- guard, exact sculpture point groups, sign/glyph fit, and museum interior placement invariants.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local B = require("library_books")
local S = require("symmetry")
local SC = require("sculptures")
local SG = require("signs")
local content = require("content")
local G2 = require("gallery2_layout")
local T = require("testlib")

print("books, sculptures & interior furniture")

local EXPECTED_BOOK_IDS = {
	"museum_primer",
	"chirality_hands",
	"symmetry_cheat_sheet",
	"timeline_footnotes",
	"space_groups_guide",
	"portal_field_guide",
	"space_groups_230",
	"pentagon_tile_tragedy",
	"bragg_dinner_table",
	"mirror_inversion_riddles",
	"hauy_dropped_calcite",
	"shechtman_impossible_spot",
	"xray_invisible_atoms",
	"field_guide_habits",
}

local BLOCKED_DIALOGS = {
	"crystalminer:quiz",
	"crystalminer:test",
	"crystalminer:predict",
	"crystalminer:predict_count",
	"crystalminer:clue",
}

local function check_sign_text(format, text, label)
	local tex, fits, w, h = SG.texture(format, text)
	T.ok(fits, label .. " does not fit a " .. format)
	T.ok(#tex < 60000, label .. " texture too large: " .. #tex)
	T.eq(h % SG.STEP, 0, label .. " height on grid")
	local cleaned = text:gsub("%?", ""):gsub("\n", " ")
	for _, c in ipairs(SG.codepoints(cleaned)) do
		T.ok(c ~= 63, label .. " has unsupported glyph in: " .. text)
	end
	return w, h
end

local function assert_no_mystery_leak(text, label)
	local lower = text:lower()
	T.ok(lower:find("4/m", 1, true) == nil, label .. " leaks '4/m'")
	for line in (lower .. "\n"):gmatch("(.-)\n") do
		if line:find("mystery", 1, true) then
			for _, pat in ipairs({ "4/m", "4%-fold", "fourfold", "tetragonal", "horizontal mirror",
				"%f[%w]8%f[%W]", "upside down", "inversion" }) do
				T.ok(line:find(pat) == nil, label .. " leaks Mystery Lab clue '" .. pat .. "' on line: " .. line)
			end
		end
	end
end

local function assert_lowercase_project_name(text, label)
	T.ok(text:find("CrystalMiner", 1, true) == nil, label .. " uses 'CrystalMiner' instead of 'crystalminer'")
	T.ok(text:find("Crystalminer", 1, true) == nil, label .. " uses 'Crystalminer' instead of 'crystalminer'")
end

T.run("all 14 required books exist with non-empty metadata and pages", function()
	T.eq(#B.list, 14, "total books")
	local seen = {}
	for _, id in ipairs(EXPECTED_BOOK_IDS) do
		local book = B.get(id)
		T.ok(book ~= nil, "missing book " .. id)
		T.ok(not seen[id], "duplicate book " .. id)
		seen[id] = true
		T.eq(book.id, id, "book.id matches key")
		T.ok(type(book.title) == "string" and #book.title > 0, id .. " title")
		T.ok(type(book.subtitle) == "string" and #book.subtitle > 0, id .. " subtitle")
		T.ok(type(book.author) == "string" and #book.author > 0, id .. " author")
		T.ok(type(book.location) == "string" and #book.location > 0, id .. " location")
		T.ok(type(book.pages) == "table" and #book.pages >= 2, id .. " has >= 2 pages")
		for i, p in ipairs(book.pages) do
			T.ok(type(p) == "string" and #p >= 40, id .. " page " .. i .. " non-empty string")
		end
	end
	T.eq(#B.ids(), 14, "B.ids() length")
end)

T.run("all 14 books maintain crystallographic precision, lowercase crystalminer, and zero Mystery Lab leaks", function()
	local corpus = {}
	for _, book in ipairs(B.list) do
		local full = table.concat({ book.title, book.subtitle, book.author, book.location, table.concat(book.pages, "\n") }, "\n")
		assert_no_mystery_leak(full, "book " .. book.id)
		assert_lowercase_project_name(full, "book " .. book.id)
		corpus[#corpus + 1] = full
	end
	local all = table.concat(corpus, "\n")
	T.ok(all:find("crystalminer", 1, true) ~= nil, "mentions lowercase crystalminer")
	T.ok(all:find("-42m", 1, true) ~= nil, "chalcopyrite class -42m")
	T.ok(all:find("dolomite", 1, true) ~= nil and all:find("-3", 1, true) ~= nil, "dolomite -3")
	T.ok(all:find("-3m", 1, true) ~= nil, "calcite -3m")
	T.ok(all:find("3_1", 1, true) ~= nil and all:find("3_2", 1, true) ~= nil, "quartz 3_1/3_2 screw axes")
	T.ok(all:find("2 d sin(theta)", 1, true) ~= nil, "Bragg's law")
	T.ok(all:find("14", 1, true) ~= nil and all:find("Bravais", 1, true) ~= nil, "14 Bravais lattices")
	T.ok(all:find("32", 1, true) ~= nil and all:find("25", 1, true) ~= nil, "32 point groups / 25 cubic-grid")
	T.ok(all:find("230", 1, true) ~= nil, "230 space groups")
	T.ok(all:find("ordered", 1, true) ~= nil and all:find("non-periodic", 1, true) ~= nil, "quasicrystals ordered non-periodic")

	-- Verify italics and bold hypertext rendering (no stray markdown asterisks in rendered pages).
	local hauy_fs = B.book_formspec("hauy_dropped_calcite", 2)
	T.ok(hauy_fs:find("<i>molécules intégrantes</i>", 1, true) ~= nil, "hauy_dropped_calcite renders italics")
	T.ok(hauy_fs:find("*molécules", 1, true) == nil, "no stray asterisk in hauy_dropped_calcite")
	local shechtman_fs = B.book_formspec("shechtman_impossible_spot", 1)
	T.ok(shechtman_fs:find("<i>10 Fold???</i>", 1, true) ~= nil, "shechtman_impossible_spot renders italics")
	T.ok(shechtman_fs:find("*10 Fold", 1, true) == nil, "no stray asterisk in shechtman_impossible_spot")
	local bragg_fs = B.book_formspec("bragg_dinner_table", 1)
	T.ok(bragg_fs:find("<b>2 d sin(theta) = n * lambda</b>", 1, true) ~= nil, "bold math formula preserved")

	-- BUG-21: Calcite (R-3c) has atomic c-glide planes (0 pure vertical mirrors); dolomite (R-3)
	-- breaks calcite's c-glides via ordered alternating Ca/Mg layers.
	local hauy_p3 = B.get("hauy_dropped_calcite").pages[3]
	T.ok(hauy_p3:find("c-glide", 1, true) ~= nil and hauy_p3:find("R-3c", 1, true) ~= nil,
		"hauy_dropped_calcite explains calcite R-3c c-glide planes")
	T.ok(hauy_p3:find("break those vertical mirrors", 1, true) == nil,
		"hauy_dropped_calcite does not claim calcite atomic structure has vertical pure mirrors")
	local habits_p2 = B.get("field_guide_habits").pages[2]
	T.ok(habits_p2:find("c-glide", 1, true) ~= nil, "field_guide_habits cites calcite c-glide planes")
	T.ok(habits_p2:find("ordered Mg layers remove calcite's mirrors", 1, true) == nil,
		"field_guide_habits distinguishes atomic c-glides from point-group mirrors")
end)

T.run("non-interference guard blocks all 5 active assessment/prediction/quiz/clue dialogs", function()
	for _, dlg in ipairs(BLOCKED_DIALOGS) do
		T.eq(B.is_blocked_window(dlg), true, "is_blocked_window(" .. dlg .. ")")
		local ok, reason, active = B.can_open("alice", function() return dlg end)
		T.eq(ok, false, "can_open blocked during " .. dlg)
		T.ok(type(reason) == "string" and #reason > 0, "reason present for " .. dlg)
		T.eq(active, dlg, "reports active formname " .. dlg)
	end
	for _, allowed in ipairs({ nil, "crystalminer:book", "crystalminer:guide", "crystalminer:tutor", "crystalminer:support" }) do
		T.eq(B.is_blocked_window(allowed), false, "not blocked during " .. tostring(allowed))
		local ok = B.can_open("alice", function() return allowed end)
		T.eq(ok, true, "can_open allowed during " .. tostring(allowed))
	end
end)

T.run("bound UI hook: /books, pagination, catalog, and non-interference against all 5 dialogs", function()
	local shown, cmds, recv_cbs, leave_cbs, says = {}, {}, {}, {}, {}
	local active_window = {}
	local online = { alice = true }
	local mock_core = {
		formspec_escape = function(s) return B.formspec_escape(s) end,
		get_player_by_name = function(n) return online[n] and { get_player_name = function() return n end } or nil end,
		show_formspec = function(name, formname, fs)
			shown[#shown + 1] = { name = name, formname = formname, fs = fs }
			active_window[name] = formname
		end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		register_on_player_receive_fields = function(fn) recv_cbs[#recv_cbs + 1] = fn end,
		register_on_leaveplayer = function(fn) leave_cbs[#leave_cbs + 1] = fn end,
	}
	local mock_cm = {
		window_open = function(n) return active_window[n] end,
		say = function(n, msg) says[#says + 1] = { n = n, msg = msg } end,
	}
	B.bind(mock_core, mock_cm)
	-- Idempotent second bind does not duplicate handlers.
	B.bind(mock_core, mock_cm)
	T.eq(#recv_cbs, 1, "single receive_fields handler")
	T.eq(#leave_cbs, 1, "single leaveplayer handler")
	T.ok(cmds.books ~= nil, "/books registered")
	T.ok(type(mock_cm.open_book) == "function", "cm.open_book registered")

	-- Blocked by every one of the 5 protected dialogs.
	for _, dlg in ipairs(BLOCKED_DIALOGS) do
		active_window.alice = dlg
		local before = #shown
		local ok1 = mock_cm.open_book("alice", "museum_primer")
		local ok2 = cmds.books.func("alice", "")
		local ok3 = cmds.books.func("alice", "bragg_dinner_table")
		T.eq(ok1, false, "open_book blocked by " .. dlg)
		T.eq(ok2, false, "/books blocked by " .. dlg)
		T.eq(ok3, false, "/books <id> blocked by " .. dlg)
		T.eq(#shown, before, "show_formspec never called while " .. dlg .. " is active")
	end

	-- Clear dialog: /books opens catalog with all 14 buttons.
	active_window.alice = nil
	local ok_cat = cmds.books.func("alice", "")
	T.eq(ok_cat, true, "/books succeeds when clear")
	T.eq(shown[#shown].formname, "crystalminer:book", "formname is crystalminer:book")
	for _, id in ipairs(EXPECTED_BOOK_IDS) do
		T.ok(shown[#shown].fs:find("open_" .. id, 1, true) ~= nil, "catalog lists " .. id)
	end

	-- Click a book from catalog -> opens page 1, then Next -> page 2, Prev -> page 1, Catalog -> index.
	local fake_player = { get_player_name = function() return "alice" end }
	T.eq(recv_cbs[1](fake_player, "crystalminer:book", { open_chirality_hands = "x" }), true, "open from catalog")
	T.ok(shown[#shown].fs:find("Page 1 of ", 1, true) ~= nil, "opens page 1")
	T.ok(shown[#shown].fs:find("Left Hand", 1, true) ~= nil, "shows chirality book title")

	recv_cbs[1](fake_player, "crystalminer:book", { next = "Next >" })
	T.ok(shown[#shown].fs:find("Page 2 of ", 1, true) ~= nil, "advances to page 2")
	recv_cbs[1](fake_player, "crystalminer:book", { prev = "< Previous" })
	T.ok(shown[#shown].fs:find("Page 1 of ", 1, true) ~= nil, "returns to page 1")
	recv_cbs[1](fake_player, "crystalminer:book", { catalog = "All 14 Books" })
	T.ok(shown[#shown].fs:find("Library of crystalminer", 1, true) ~= nil, "returns to catalog")

	-- Stale book click while a quiz became active must NOT call show_formspec.
	active_window.alice = "crystalminer:quiz"
	local before_stale = #shown
	recv_cbs[1](fake_player, "crystalminer:book", { open_museum_primer = "x" })
	T.eq(#shown, before_stale, "stale book click blocked when quiz active")

	-- Unknown book ID fails cleanly without calling show_formspec.
	active_window.alice = nil
	local before_bad = #shown
	local ok_bad = mock_cm.open_book("alice", "space_group_231_nonexistent")
	T.eq(ok_bad, false, "unknown book returns false")
	T.eq(#shown, before_bad, "unknown book does not open formspec")

	-- Leaveplayer clears reading state cleanly.
	leave_cbs[1](fake_player)
end)

T.run("Reader's Passport tracking, persistence, and cm.open_shelf with 5-dialog guard", function()
	-- Pure serialization & parsing bounds: ignores invalid/bogus IDs and sorts deterministically.
	local parsed, cnt = B.parse_read("bragg_dinner_table,bogus_id,museum_primer,museum_primer,../hack")
	T.eq(cnt, 2, "only valid distinct book IDs counted")
	T.eq(parsed.bragg_dinner_table, true, "bragg_dinner_table parsed")
	T.eq(parsed.museum_primer, true, "museum_primer parsed")
	T.eq(parsed.bogus_id, nil, "invalid book ID dropped")
	T.eq(B.serialize_read(parsed), "bragg_dinner_table,museum_primer", "deterministic bounded serialization")
	T.eq(B.passport_label(0), "Reader's Passport: 0 / 14 books read", "0/14 label")
	T.ok(B.passport_label(14):find("Reader's Passport: 14 / 14 books read", 1, true) ~= nil, "14/14 label")

	-- Mock Luanti + private mod_storage (never exposed on cm).
	local store_data = {}
	local mock_storage = {
		get_string = function(_, k) return store_data[k] or "" end,
		set_string = function(_, k, v) store_data[k] = tostring(v) end,
	}
	local shown, recv_cbs, leave_cbs = {}, {}, {}
	local active_window = {}
	local mock_core = {
		formspec_escape = function(s) return B.formspec_escape(s) end,
		get_player_by_name = function(n) return { get_player_name = function() return n end } end,
		show_formspec = function(name, formname, fs)
			shown[#shown + 1] = { name = name, formname = formname, fs = fs }
			active_window[name] = formname
		end,
		register_chatcommand = function() end,
		register_on_player_receive_fields = function(fn) recv_cbs[#recv_cbs + 1] = fn end,
		register_on_leaveplayer = function(fn) leave_cbs[#leave_cbs + 1] = fn end,
	}
	local mock_cm = {
		window_open = function(n) return active_window[n] end,
		say = function() end,
	}
	B.bind(mock_core, mock_cm, mock_storage)
	T.eq(mock_cm.storage, nil, "storage stays private (not attached to cm)")
	T.eq(mock_cm.books_read_count("bob"), 0, "starts at 0 books read")

	-- Open catalog first -> shows 0 / 14.
	T.eq(mock_cm.open_book("bob", ""), true, "catalog opens")
	T.ok(shown[#shown].fs:find("Reader's Passport: 0 / 14 books read", 1, true) ~= nil, "catalog shows 0 / 14")

	-- Open a book directly -> marks read, shows 1 / 14 in book reader, persists to storage.
	T.eq(mock_cm.open_book("bob", "museum_primer"), true, "open museum_primer")
	T.eq(mock_cm.books_read_count("bob"), 1, "count incremented to 1")
	T.eq(store_data["books_read:bob"], "museum_primer", "persisted under books_read:bob")
	T.ok(shown[#shown].fs:find("Reader's Passport: 1 / 14 books read", 1, true) ~= nil, "reader shows 1 / 14")

	-- Opening the same book again does not double-count.
	T.eq(mock_cm.open_book("bob", "museum_primer", 2), true, "reopen same book")
	T.eq(mock_cm.books_read_count("bob"), 1, "count stays 1 on duplicate read")

	-- open_shelf with valid featured book opens it directly and marks it read (2 / 14).
	T.eq(mock_cm.open_shelf("bob", "Shelf 231: Space Groups", "space_groups_230"), true, "open_shelf featured book")
	T.eq(mock_cm.books_read_count("bob"), 2, "count incremented to 2 via open_shelf")
	T.ok(shown[#shown].fs:find("Why 230", 1, true) ~= nil, "featured book title shown")
	T.ok(shown[#shown].fs:find("Shelf 231: Space Groups", 1, true) ~= nil, "shelf name shown in reader")
	T.ok(shown[#shown].fs:find("Reader's Passport: 2 / 14 books read", 1, true) ~= nil, "reader shows 2 / 14")

	-- open_shelf without book_id opens catalog filtered/highlighted to that shelf and shows 2 / 14.
	T.eq(mock_cm.open_shelf("bob", "Shelf Quasi: Quasicrystals", ""), true, "open_shelf catalog highlight")
	T.ok(shown[#shown].fs:find("Library of crystalminer", 1, true) ~= nil, "catalog opened")
	T.ok(shown[#shown].fs:find("Shelf Quasi: Quasicrystals", 1, true) ~= nil, "shelf label shown in catalog")
	T.ok(shown[#shown].fs:find("Reader's Passport: 2 / 14 books read", 1, true) ~= nil, "catalog shows 2 / 14")
	T.ok(shown[#shown].fs:find("(Read)", 1, true) ~= nil, "read books badged in catalog")

	-- Clicking a 3rd book from catalog increments passport to 3 / 14.
	local bob_player = { get_player_name = function() return "bob" end }
	recv_cbs[1](bob_player, B.FORM, { open_bragg_dinner_table = "x" })
	T.eq(mock_cm.books_read_count("bob"), 3, "catalog click marks book read")
	T.ok(shown[#shown].fs:find("Reader's Passport: 3 / 14 books read", 1, true) ~= nil, "reader shows 3 / 14")

	-- Disconnect and reconnect: Reader's Passport persists cleanly via mod_storage.
	leave_cbs[1](bob_player)
	T.eq(mock_cm.books_read_count("bob"), 3, "count persists after disconnect")

	-- open_shelf strictly blocked by all 5 protected dialogs.
	for _, dlg in ipairs(BLOCKED_DIALOGS) do
		active_window.bob = dlg
		local before = #shown
		local ok = mock_cm.open_shelf("bob", "Shelf 1-32", "symmetry_cheat_sheet")
		T.eq(ok, false, "open_shelf blocked by " .. dlg)
		T.eq(#shown, before, "no formspec shown during " .. dlg)
	end

	-- Reading all 14 books reaches 14 / 14.
	active_window.bob = nil
	for _, id in ipairs(EXPECTED_BOOK_IDS) do
		T.eq(mock_cm.open_book("bob", id), true, "read " .. id)
	end
	T.eq(mock_cm.books_read_count("bob"), 14, "all 14 books read")
	T.ok(shown[#shown].fs:find("Reader's Passport: 14 / 14 books read", 1, true) ~= nil, "shows 14 / 14")
end)

T.run("Book Reader final-page Done Reading exit button, aligned passport/page_num, and spoiler-free Mystery Lab note", function()
	local book = B.get("portal_field_guide")
	local total = #book.pages
	-- Non-final page shows Next > and not Done Reading.
	local fs_first = B.book_formspec("portal_field_guide", 1, { read_count = 14 })
	T.ok(fs_first:find("button[12.45,9.16;2.80,0.80;next;Next >]", 1, true) ~= nil, "page 1 shows Next >")
	T.eq(fs_first:find("Done Reading", 1, true), nil, "page 1 omits Done Reading")
	T.ok(fs_first:find("hypertext[10.95,1.74;4.10,0.44;book_pass;", 1, true) ~= nil, "book_pass aligned at y=1.74 w=4.10")
	T.ok(fs_first:find("hypertext[5.05,9.38;5.50,0.48;page_num;", 1, true) ~= nil, "page_num centered at modal midpoint")

	-- Final page shows primary Done Reading button_exit and no Next >.
	local fs_last = B.book_formspec("portal_field_guide", total, { read_count = 14 })
	T.ok(fs_last:find("style[done;bgcolor=#0F766EFF;", 1, true) ~= nil, "Done Reading uses primary button style")
	T.ok(fs_last:find("button_exit[12.45,9.16;2.80,0.80;done;Done Reading]", 1, true) ~= nil, "final page shows Done Reading exit button")
	T.eq(fs_last:find(";next;Next >]", 1, true), nil, "final page omits Next >")
	T.eq(B.step_fields({ id = "portal_field_guide", page = total }, { done = "Done Reading" }).action, "close",
		"Done Reading field closes cleanly")

	-- Portal Field Guide Mystery Lab note points to /quiz first (not /whatsymmetry to spoil) with zero 4/m.
	local p_last = book.pages[total]
	T.ok(p_last:find("/quiz", 1, true) ~= nil, "Mystery Lab note recommends checking via /quiz")
	T.ok(p_last:find("afterward", 1, true) ~= nil, "Mystery Lab note defers /whatsymmetry until afterward")
	T.eq(p_last:find("4/m", 1, true), nil, "zero 4/m literal in portal_field_guide")
end)

T.run("Round 2 regressions: chirality 3D fix, Symmetry Town primer, prose polish, bullets, > escape & balanced catalog wraps", function()
	-- 1. chirality_hands p2 specifies non-planar 3D corner with three unequal arms (never flat L-shape).
	local ch_p2 = B.get("chirality_hands").pages[2]
	T.eq(ch_p2:find("L-shape", 1, true), nil, "chirality_hands p2 omits planar L-shape")
	T.ok(ch_p2:find("3D corner", 1, true) ~= nil and ch_p2:find("three unequal arms", 1, true) ~= nil
		and ch_p2:find("UP", 1, true) ~= nil, "chirality_hands p2 specifies non-planar 3D corner")

	-- 2. museum_primer p2 mentions /map & V minimap; p3 covers Symmetry Town & Underground Crystal Mine.
	local mp_p2 = B.get("museum_primer").pages[2]
	local mp_p3 = B.get("museum_primer").pages[3]
	T.ok(mp_p2:find("/map", 1, true) ~= nil and mp_p2:find("minimap", 1, true) ~= nil,
		"museum_primer p2 mentions /map and V minimap")
	for _, landmark in ipairs({ "Symmetry Town", "Market Square", "Clock Tower", "Botanical Glasshouse",
		"Synchrotron Ring Lab", "Artisans' Quarter", "Crystal Bell Tower", "Underground Crystal Mine", "Geode Caverns" }) do
		T.ok(mp_p3:find(landmark, 1, true) ~= nil, "museum_primer p3 mentions " .. landmark)
	end

	-- 3. Dense pages broken/tightened cleanly.
	local hauy_p3 = B.get("hauy_dropped_calcite").pages[3]
	local _, para_breaks = hauy_p3:gsub("\n\n", "")
	T.ok(para_breaks >= 2 and #hauy_p3 <= 620, "hauy_dropped_calcite p3 split into crisp paragraphs (" .. #hauy_p3 .. " chars)")
	local pfg_p3 = B.get("portal_field_guide").pages[3]
	T.ok(#pfg_p3 <= 580, "portal_field_guide p3 tightened (" .. #pfg_p3 .. " chars)")
	local tf_p1, tf_p2 = B.get("timeline_footnotes").pages[1], B.get("timeline_footnotes").pages[2]
	T.ok(#tf_p1 <= 600 and #tf_p2 <= 600, "timeline_footnotes p1-p2 trimmed cleanly")
	T.ok(tf_p1:find("1781", 1, true) ~= nil and tf_p2:find("22-year-old", 1, true) ~= nil,
		"timeline_footnotes includes lively margin commentary")

	-- 4. Small clarity/typo polish across books.
	local scs_p1, scs_p3 = B.get("symmetry_cheat_sheet").pages[1], B.get("symmetry_cheat_sheet").pages[3]
	T.eq(scs_p1:find("**/** :", 1, true), nil, "symmetry_cheat_sheet fixes stray space in '**/**:'")
	T.ok(scs_p1:find("**/**:", 1, true) ~= nil, "symmetry_cheat_sheet has '**/**:'")
	T.ok(scs_p3:find("-4", 1, true) ~= nil, "symmetry_cheat_sheet p3 lists -4 marker")
	T.ok(B.get("space_groups_230").pages[3]:find("mirror twins count as one", 1, true) ~= nil,
		"space_groups_230 p3 glosses 219 affine types")
	local bragg_p2, bragg_p3 = B.get("bragg_dinner_table").pages[2], B.get("bragg_dinner_table").pages[3]
	T.ok(bragg_p2:find("(at age 25)", 1, true) ~= nil, "bragg_dinner_table p2 notes age 25 for 1915 Nobel")
	T.ok(bragg_p3:find("Bragg's Law Lab", 1, true) ~= nil and bragg_p3:find("Observatory Diffractometer", 1, true) ~= nil,
		"bragg_dinner_table p3 mentions interactive labs")
	local mir_p2, mir_p3 = B.get("mirror_inversion_riddles").pages[2], B.get("mirror_inversion_riddles").pages[3]
	for _, tok in ipairs({ "**Q2:**", "**A2:**", "**Q3:**", "**A3:**" }) do
		T.ok(mir_p2:find(tok, 1, true) ~= nil, "mirror_inversion_riddles p2 bolds " .. tok)
	end
	for _, tok in ipairs({ "**Q4:**", "**A4:**", "**Q5:**", "**A5:**" }) do
		T.ok(mir_p3:find(tok, 1, true) ~= nil, "mirror_inversion_riddles p3 bolds " .. tok)
	end
	T.ok(B.get("xray_invisible_atoms").pages[2]:find("wider atom spacing makes tighter spots", 1, true) ~= nil,
		"xray_invisible_atoms p2 glosses reciprocal-space fingerprint")

	-- 5. Reader UI polish: leading '- ' -> '• ', '>' escaped in ht_escape, book_meta taller & concise, balanced wraps.
	local pfg_fs = B.book_formspec("portal_field_guide", 3, { read_count = 5, shelf_name = "Shelf 231: Space Groups" })
	T.ok(pfg_fs:find("• <b>Screws", 1, true) ~= nil, "leading '- ' bullets render as '• '")
	T.eq(pfg_fs:find("\n%- ", 1), nil, "zero raw leading '- ' bullets in rendered hypertext")
	T.ok(pfg_fs:find("\\\\<symbol\\\\>", 1, true) ~= nil, "ht_escape escapes both '<' and '>' in hypertext")
	local meta_h = tonumber(pfg_fs:match("hypertext%[[^;]+;[%d%.]+,([%d%.]+);book_meta;"))
	T.ok(meta_h ~= nil and meta_h >= 0.60, "book_meta height >= 0.60 prevents 2-line clip (got " .. tostring(meta_h) .. ")")
	for _, b in ipairs(B.list) do
		T.ok(#b.author + 5 + #b.location <= 75, b.id .. " concise author+location metadata")
	end

	-- Balanced catalog button wrapping leaves zero 1-word orphan tails across all 14 books (read & unread).
	local all_read = {}
	for _, id in ipairs(EXPECTED_BOOK_IDS) do all_read[id] = true end
	for _, opts in ipairs({ { read_map = {} }, { read_map = all_read, highlight = all_read } }) do
		local cat_fs = B.catalog_formspec(opts)
		for lbl in cat_fs:gmatch("button%[[^;]+;[^;]+;open_[%w_]+;([^%]]+)%]") do
			local nl = lbl:find("\n", 1, true)
			if nl then
				local l1, l2 = lbl:sub(1, nl - 1), lbl:sub(nl + 1)
				local w1, w2 = 0, 0
				for _ in l1:gmatch("%S+") do w1 = w1 + 1 end
				for _ in l2:gmatch("%S+") do w2 = w2 + 1 end
				T.ok(w1 >= 2 and w2 >= 2, "balanced wrap without 1-word orphan: " .. lbl:gsub("\n", " | "))
			end
		end
	end
end)

T.run("all 9 sculptures (including 4 new) have exact point groups, counts, coordinates, and valid plaques", function()
	T.eq(#SC.list, 9, "9 total sculptures")
	local expected_new = {
		roto_bar4 = { room = "gallery1", x = 33, z = -10, sym = "-4", count = 13, ops = 4 },
		tetra_bar43m = { room = "gallery1", x = -33, z = -10, sym = "-43m", count = 45, ops = 24 },
		monoclinic_2m = { room = "portal_hall", x = -18, z = 73, sym = "2/m", count = 21, ops = 4 },
		chiral_222 = { room = "portal_hall", x = 18, z = 73, sym = "222", count = 21, ops = 4 },
	}
	local found_new = {}
	for _, sc in ipairs(SC.list) do
		-- Zero duplicate blocks and zero -0 keys.
		local seen, nodes = {}, {}
		for _, b in ipairs(sc.blocks) do
			local k = string.format("%d,%d,%d", b[1], b[2], b[3])
			T.ok(not seen[k], sc.id .. " duplicate block at " .. k)
			seen[k] = true
			nodes[(2 * b[1] + 1) .. "," .. (2 * b[2] + 1) .. "," .. (2 * b[3] + 1)] = b[4]
		end
		if sc.symmetry then
			local g, entry = S.detect(nodes)
			T.eq(entry and entry.symbol, sc.symmetry, sc.id .. " exact point group")
			T.ok(sc.plaque:find(sc.symmetry, 1, true) ~= nil, sc.id .. " plaque names symmetry")
			local spec = expected_new[sc.id]
			if spec then
				found_new[sc.id] = true
				T.eq(sc.room, spec.room, sc.id .. " room")
				T.eq(sc.at[1], spec.x, sc.id .. " x")
				T.eq(sc.at[2], spec.z, sc.id .. " z")
				T.eq(#sc.blocks, spec.count, sc.id .. " block count")
				T.eq(#g.ops, spec.ops, sc.id .. " op count")
			end
		end
		check_sign_text("plaque", sc.plaque, "sculpture " .. sc.id)
		assert_no_mystery_leak(sc.plaque, "sculpture " .. sc.id)
		assert_lowercase_project_name(sc.plaque, "sculpture " .. sc.id)
	end
	for id in pairs(expected_new) do
		T.ok(found_new[id], "missing new sculpture " .. id)
	end
end)

T.run("furniture.lua placements preserve all NPCs, Gallery 2 invariants, vitrines, lecterns, and plaque fits", function()
	local nodes, metas, signs, writes = {}, {}, {}, {}
	local function key(x, y, z) return x .. "," .. y .. "," .. z end
	local function get_node_name(x, y, z)
		local n = nodes[key(x, y, z)]
		return n and n.name or "air"
	end

	-- Pre-populate Gallery 2 Haüy model base (-39..-37, 1, 19..21) just like lobby.lua before_build does.
	for x = G2.haeuy.base.x0, G2.haeuy.base.x1 do
		for z = G2.haeuy.base.z0, G2.haeuy.base.z1 do
			nodes[key(x, 1, z)] = { name = "crystalminer:marble", param2 = 0 }
		end
	end

	local mock_core = {
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		register_node = function() end,
		set_node = function(pos, def)
			local k = key(pos.x, pos.y, pos.z)
			writes[k] = writes[k] or {}
			writes[k][#writes[k] + 1] = def.name
			nodes[k] = { name = def.name, param2 = def.param2 or 0 }
		end,
		get_node = function(pos)
			return nodes[key(pos.x, pos.y, pos.z)] or { name = "air", param2 = 0 }
		end,
		get_meta = function(pos)
			local k = key(pos.x, pos.y, pos.z)
			metas[k] = metas[k] or {}
			return {
				set_string = function(_, f, v) metas[k][f] = v end,
				get_string = function(_, f) return metas[k][f] or "" end,
			}
		end,
	}
	local mock_cm = {
		GROUND_Y = 0,
		BOOKS = B,
		content = content,
		lobby = { Z0 = -50 },
		on_build = {},
		when_ready = function() end,
		node_sounds = function() return {} end,
		load = function(name) return require(name) end,
		SG = {
			on_wall = function(wall, dir, format, text)
				signs[#signs + 1] = { wall = wall, dir = dir, format = format, text = text }
			end,
			place = function(pos, dir, format, text)
				signs[#signs + 1] = { pos = pos, dir = dir, format = format, text = text }
			end,
			place_picture = function() end,
		},
	}

	-- Trap accidental global writes (zero GSETs).
	local leaked_globals = {}
	local env = setmetatable({ core = mock_core, crystalminer = mock_cm }, {
		__index = _G,
		__newindex = function(_, k, v)
			leaked_globals[#leaked_globals + 1] = tostring(k)
			rawset(_G, k, v)
		end,
	})
	local chunk = assert(loadfile("mods/crystalminer/furniture.lua"))
	setfenv(chunk, env)
	chunk({})
	T.eq(#leaked_globals, 0, "furniture.lua global leaks: " .. table.concat(leaked_globals, ", "))

	mock_cm.furnish()

	-- 1. All interior plaques + banners placed by furniture.lua fit and have 0 missing glyphs.
	T.ok(#(mock_cm.interior_plaques or {}) >= 2, "interior plaques exported")
	for i, sg in ipairs(signs) do
		check_sign_text(sg.format, sg.text, "furniture sign #" .. i)
		assert_no_mystery_leak(sg.text, "furniture sign #" .. i)
		assert_lowercase_project_name(sg.text, "furniture sign #" .. i)
	end

	-- 2. Relocated Foyer benches and preserved core nodes.
	T.eq(get_node_name(0, 1, -40), "crystalminer:carpet", "foyer carpet")
	T.eq(get_node_name(0, 1, -9), "crystalminer:bench", "Gallery 1 bench")
	for _, x in ipairs({ -19, -18, -17, 17, 18, 19 }) do
		local n = nodes[key(x, 1, -33)]
		T.ok(n and n.name == "crystalminer:bench" and n.param2 == 2, "relocated foyer bench facing s at " .. x)
	end
	for _, x in ipairs({ -17, -16, -15, 15, 16, 17 }) do
		T.eq(get_node_name(x, 1, -46), "air", "old foyer bench cleared at " .. x .. ",-46")
	end

	-- 3. Spawn stands on the Foyer carpet with air above; every museum NPC spawn cell & /goto waypoint is strictly air/air.
	T.eq(get_node_name(0, 1, -44), "crystalminer:carpet", "spawn y=1 stands on foyer carpet")
	T.eq(get_node_name(0, 2, -44), "air", "spawn y=2 must be air")
	local must_be_clear = {
		{ "goto_help_desk", 16, 1, -46 },
		{ "goto_portal_hall", 0, 1, 70 },
		{ "goto_crystal_museum", 22, 1, -2 },
		{ "guide_npc", 28, 1, -40 },
		{ "visitor_1", -6, 1, -45 },
		{ "visitor_2", 10, 1, -20 },
		{ "visitor_3", -30, 1, -40 },
		{ "visitor_4", 30, 1, -40 },
		{ "visitor_5", -30, 1, -15 },
		{ "visitor_6", 30, 1, -15 },
		{ "visitor_7", -33, 1, 10 },
		{ "visitor_8", 35, 1, 10 },
		{ "concierge_aura", 16, 1, -49 },
		{ "shopkeeper_toby", -14, 1, -48 },
		{ "dr_steno", -46, 1, 10 },
		{ "dr_ada_miller", 14, 1, 55 },
		{ "scout_nova", -8, 1, 63 },
	}
	for _, spot in ipairs(must_be_clear) do
		T.eq(get_node_name(spot[2], spot[3], spot[4]), "air", spot[1] .. " y=1 must be air")
		T.eq(get_node_name(spot[2], spot[3] + 1, spot[4]), "air", spot[1] .. " y=2 must be air")
	end

	-- 4. 1-node-per-voxel vitrine invariant: display_case and crystal_* never share a voxel.
	for k, list in pairs(writes) do
		local has_case, has_crystal = false, false
		for _, nm in ipairs(list) do
			if nm == "crystalminer:display_case" then has_case = true end
			if nm:match("^crystalminer:crystal_") then has_crystal = true end
		end
		T.ok(not (has_case and has_crystal), "vitrine voxel collision at " .. k)
	end
	for _, v in ipairs({ { -19, -48, "amber" }, { -19, -47, "emerald" }, { -6, 55, "amber" }, { 52, 55, "emerald" } }) do
		T.eq(get_node_name(v[1], 1, v[2]), "crystalminer:marble", "vitrine marble " .. v[1] .. "," .. v[2])
		T.eq(get_node_name(v[1], 2, v[2]), "crystalminer:display_case", "vitrine case " .. v[1] .. "," .. v[2])
		T.eq(get_node_name(v[1], 3, v[2]), "crystalminer:crystal_" .. v[3], "vitrine crystal " .. v[1] .. "," .. v[2])
	end

	-- 5. Gallery 2 invariants: carpet, old benches, old hologram cells, new hologram pedestals.
	for x = G2.carpet.x0, G2.carpet.x1 do
		for z = G2.carpet.z0, G2.carpet.z1 do
			local in_hauy = x >= G2.haeuy.base.x0 and x <= G2.haeuy.base.x1
				and z >= G2.haeuy.base.z0 and z <= G2.haeuy.base.z1
			if not in_hauy then
				T.eq(get_node_name(x, 1, z), "crystalminer:carpet", "Gallery 2 carpet at " .. x .. "," .. z)
			end
		end
	end
	for _, x in ipairs({ -50, -26 }) do
		for _, z0 in ipairs({ 7, 39 }) do
			for z = z0, z0 + 2 do
				T.eq(get_node_name(x, 1, z), "air", "Gallery 2 old bench air at " .. x .. "," .. z)
			end
		end
	end
	for _, c in ipairs(G2.pedestals.centres) do
		for dx = -2, 2 do
			for dz = -2, 2 do
				for y = 1, 3 do
					T.eq(get_node_name(c.x + dx, y, c.z + dz), "air", "Gallery 2 pedestal clear")
				end
			end
		end
		T.eq(get_node_name(c.x - 1, 1, c.z - 3), "air", "Gallery 2 pedestal control L clear")
		T.eq(get_node_name(c.x + 1, 1, c.z - 3), "air", "Gallery 2 pedestal control R clear")
	end
	local old_holos = {
		{ x = -45, z = 28 }, { x = -31, z = 28 }, { x = -45, z = 40 },
		{ x = -31, z = 40 }, { x = -45, z = 52 }, { x = -31, z = 52 },
	}
	for _, c in ipairs(old_holos) do
		for dx = -2, 2 do
			for dz = -3, 2 do
				for y = 1, 3 do
					T.eq(get_node_name(c.x + dx, y, c.z + dz), "air", "Gallery 2 old hologram clear")
				end
			end
		end
	end

	-- 6. Workshop Try-it Pad & padsigns box and Gallery 1 Display A-D sightlines remain untouched.
	for x = -53, -35 do
		for z = -49, -36 do
			for y = 1, 6 do
				T.eq(get_node_name(x, y, z), "air", "Try-it Pad clear at " .. x .. "," .. y .. "," .. z)
			end
		end
	end
	for _, sx in ipairs({ -21, -7, 7, 21 }) do
		for z = -25, -11 do
			for y = 1, 3 do
				T.eq(get_node_name(sx, y, z), "air", "Gallery 1 sightline clear at " .. sx .. "," .. z)
			end
		end
	end

	-- 7. Every interior lectern references a real book from library_books.lua.
	local lectern_books = {}
	for k, n in pairs(nodes) do
		if n.name == "crystalminer:lectern" then
			local m = metas[k]
			T.ok(m and type(m.book_id) == "string" and B.get(m.book_id) ~= nil, "valid lectern book_id at " .. k)
			lectern_books[m.book_id] = k
		end
	end
	for _, expect_id in ipairs({
		"museum_primer", "chirality_hands", "symmetry_cheat_sheet",
		"timeline_footnotes", "space_groups_guide", "portal_field_guide",
	}) do
		T.ok(lectern_books[expect_id] ~= nil, "interior lectern placed for " .. expect_id)
	end
end)

T.finish()
