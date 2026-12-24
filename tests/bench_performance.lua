-- Reproducible LuaJIT performance & resource-bound verification suite for crystalminer.
--
-- Usage:
--   luajit tests/bench_performance.lua
--   luajit tests/bench_performance.lua --with-server [path-to-luanti-binary]
--
-- Verifies and measures:
--   1. [P2-1] Billboard [combine texture & client VRAM growth across 25 12-line classroom Q&A turns.
--   2. [P2-8] Symmetry markers (E.dots) zero-duplicate invariant across all 23 worlds & O(N^2) vs
--             historical O(N^3) plane_outline wall-clock timing across 100 iterations of m-3m.
--   3. [P2-2] Symmetry engine throughput (S.images / S.detect) & VoxelManip (cm.fill_fast) vs
--             core.set_node / core.get_node call counts and runtime across bulk operations.
--   4. [P2-9] Extended-play memory & table-leak check across 500 synthetic player join/play/leave
--             cycles against assess, elements.markers, exhibit_notice, billboard, and full engine.

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

if not string.trim then
	function string.trim(s)
		return s:match("^%s*(.-)%s*$")
	end
end

local T = require("testlib")
local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local A = require("assess")
local E = assert(loadfile("mods/crystalminer/elements.lua"))(S)
local B_pure = assert(loadfile("mods/crystalminer/billboard.lua"))()

---------------------------------------------------------------------------- monotonic clock

local now_s
do
	local ok_ffi, ffi = pcall(require, "ffi")
	local clk_id = ok_ffi and (ffi.os == "OSX" and 6 or (ffi.os == "Linux" and 1 or nil)) or nil
	if clk_id then
		local ok_cdef = pcall(function()
			ffi.cdef([[
				typedef struct { long tv_sec; long tv_nsec; } cm_bench_timespec_t;
				int clock_gettime(int clk_id, cm_bench_timespec_t *tp);
			]])
		end)
		if ok_cdef then
			local ts = ffi.new("cm_bench_timespec_t")
			if ffi.C.clock_gettime(clk_id, ts) == 0 then
				now_s = function()
					ffi.C.clock_gettime(clk_id, ts)
					return tonumber(ts.tv_sec) + tonumber(ts.tv_nsec) * 1e-9
				end
			end
		end
	end
	if not now_s then
		now_s = os.clock
	end
end

local function full_gc_kib()
	collectgarbage("collect")
	collectgarbage("collect")
	collectgarbage("collect")
	return collectgarbage("count")
end

local function table_count(t)
	local n = 0
	for _ in pairs(t or {}) do n = n + 1 end
	return n
end

local WITH_SERVER = false
local SERVER_BIN = nil
for i = 1, #arg do
	if arg[i] == "--with-server" then
		WITH_SERVER = true
		if arg[i + 1] and not arg[i + 1]:match("^%-") then
			SERVER_BIN = arg[i + 1]
		end
	end
end

print("================================================================================")
print("crystalminer Performance & Resource-Bound Verification Suite")
print(string.format("Runtime: %s | OS: %s", (_G.jit and _G.jit.version) or _VERSION,
	(_G.jit and _G.jit.os .. "/" .. _G.jit.arch) or "standard"))
print("================================================================================")

---------------------------------------------------------------------------- 1. [P2-1] Billboard VRAM & [combine strings

print("\n[1/4] [P2-1] Billboard [combine Texture & Client VRAM Growth (25 x 12-line Q&A)")

-- Construct 25 distinct crystallography classroom Q&A pairs whose wrapped answers are
-- deterministically 12 lines on the 68-column billboard screen.
local function make_12_line_answer(turn_idx)
	local reg = content.regions[(turn_idx - 1) % #content.regions + 1]
	local lines = {
		string.format("Turn %d (%s, %s): **symmetry** maps a shape to itself.", turn_idx, reg.name, reg.symbol),
		"A **mirror** plane reflects left into right across a flat sheet.",
		"A **rotation** axis turns blocks by 180, 120, 90, or 60 degrees.",
		"An **inversion** centre sends each (x, y, z) to (-x, -y, -z).",
		"A **rotoinversion** like -4 pairs a 90-degree turn and inversion.",
		"Periodic crystals forbid 5-fold axes because pentagons leave gaps.",
		"In the **Kaleidoscope** (m-3m), 48 moves copy one general block.",
		"A block placed on a mirror or axis merges its overlapping copies.",
		"Space groups add **glide** planes and **screw** axes across cells.",
		"Fourteen **Bravais** lattices classify all 3D crystal repeats.",
		"Chiral shapes lack mirrors, inversion centres, and -4 axes.",
		string.format("Try /goto %s and run /whatsymmetry on your build.", reg.id),
	}
	return table.concat(lines, "\n")
end

local QA_TURNS = {}
for i = 1, 25 do
	local q = string.format("Q%02d: How do mirror, rotation, and lattice operations combine?", i)
	local a = make_12_line_answer(i)
	QA_TURNS[i] = { q = q, a = a }
end

-- Self-contained reference simulator for historical main:mods/crystalminer/billboard.lua
-- (1536x896 uncompressed RGBA = 5.25 MiB/texture, B.TYPE_STEP = 0.3s line-by-line reveal = 0..12).
local function simulate_historical_billboard(turns)
	local words = content.tutor.board
	local hist_w, hist_h = B_pure.FONT.screen.w, B_pure.FONT.screen.h -- 1536 x 896
	local function hist_rows(state)
		local rows = {}
		local function add(ls) for _, l in ipairs(ls) do rows[#rows + 1] = l end end
		if state.q and state.q ~= "" then
			add(B_pure.lines(words.asked, "g"))
			local q = B_pure.lines(state.q, "c")
			for i = 1, math.min(#q, 3) do rows[#rows + 1] = q[i] end
			rows[#rows + 1] = {}
		end
		add(B_pure.lines(words.answer, "v"))
		if state.mode == "thinking" then
			add(B_pure.lines(words.thinking, "g"))
			return rows
		end
		local a = B_pure.lines(state.a or "", "w")
		local room = B_pure.ROWS - #rows
		local shown = math.min(#a, state.reveal or #a)
		if #a > room then
			shown = math.min(shown, room - 1)
			for i = 1, shown do rows[#rows + 1] = a[i] end
			if shown == room - 1 then add(B_pure.lines(words.more, "g")) end
			return rows
		end
		for i = 1, shown do rows[#rows + 1] = a[i] end
		return rows
	end
	local F = B_pure.FONT
	local function draw(parts, line, x, y)
		for i, ch in ipairs(line) do
			if ch[1] ~= 32 then
				parts[#parts + 1] = (x + (i - 1) * F.w) .. "," .. y .. "=crystalminer_px_" .. ch[2] .. "_" .. ch[1] .. ".png"
			end
		end
	end
	local function hist_texture(rows)
		local parts = { "[combine:" .. hist_w .. "x" .. hist_h .. ":0,0=crystalminer_billboard_screen.png" }
		local hy = math.floor((F.screen.header - F.h) / 2)
		local title = B_pure.lines(words.title, "v", B_pure.COLS)[1] or {}
		draw(parts, title, B_pure.MARGIN, hy)
		local hint = B_pure.lines(words.hint, "g", B_pure.COLS - #title - 2)[1] or {}
		draw(parts, hint, hist_w - B_pure.MARGIN - #hint * F.w, hy)
		for r, line in ipairs(rows) do draw(parts, line, B_pure.MARGIN, B_pure.BODY_TOP + (r - 1) * F.h) end
		return table.concat(parts, ":")
	end

	local answer_cache, full_cache = {}, {}
	local per_answer_counts = {}
	for _, turn in ipairs(turns) do
		local ask_tex = hist_texture(hist_rows({ mode = "thinking", q = turn.q }))
		full_cache[ask_tex] = true
		local turn_unique = {}
		local n_lines = B_pure.answer_lines({ a = turn.a })
		-- reveal starts at 0 on billboard_answered(), then increments 1..n_lines on 0.3s globalsteps
		for rev = 0, n_lines do
			local tex = hist_texture(hist_rows({ mode = "answer", q = turn.q, a = turn.a, reveal = rev }))
			turn_unique[tex] = true
			answer_cache[tex] = true
			full_cache[tex] = true
		end
		per_answer_counts[#per_answer_counts + 1] = table_count(turn_unique)
	end
	return {
		w = hist_w,
		h = hist_h,
		bytes_per_tex = hist_w * hist_h * 4,
		per_answer = per_answer_counts[1],
		unique_answer_textures = table_count(answer_cache),
		unique_full_turn_textures = table_count(full_cache),
	}
end

-- Mount live billboard.lua in an isolated mock env to measure actual emitted entity textures.
local function run_live_billboard_sim(broadcast_flag, turns)
	local store = {}
	local mock_storage = {
		get_string = function(_, k) return store[k] or "" end,
		set_string = function(_, k, v) store[k] = v end,
	}
	local globalsteps, entities = {}, {}
	local cm = {
		content = content,
		GROUND_Y = 0,
		WORLD_VERSION = "22",
		on_build = {},
		SG = { YAW = { n = 0 }, DIR = { n = { x = 0, z = 1 } } },
		node_sounds = function() return {} end,
		load = function(name) return require(name:gsub("%.lua$", "")) end,
	}
	local env = setmetatable({
		crystalminer = cm,
		core = {
			get_modpath = function() return "mods/crystalminer" end,
			settings = {
				get_bool = function(_, k, def)
					if k == "crystalminer.billboard_broadcast" then return broadcast_flag end
					return def
				end,
			},
			deserialize = function(s, safe)
				assert(safe == true, "billboard must call core.deserialize with safe=true")
				if s == "" then return nil end
				local fn = loadstring(s)
				return fn and fn() or nil
			end,
			serialize = function(t)
				return string.format("return { v = %q, dir = %q, q = %q, a = %q }",
					tostring(t.v or ""), tostring(t.dir or ""), tostring(t.q or ""), tostring(t.a or ""))
			end,
			register_chatcommand = function() end,
			register_globalstep = function(fn) globalsteps[#globalsteps + 1] = fn end,
			register_entity = function(name, def) entities[name] = def end,
			register_node = function() end,
			register_lbm = function() end,
		},
	}, { __index = _G })

	setfenv(assert(loadfile("mods/crystalminer/billboard.lua")), env)({ storage = mock_storage })

	-- Activate one live billboard entity on the Visitor Information wall and capture every texture sent.
	local emitted = {}
	local board_obj = {
		get_pos = function() return { x = 40, y = 9.5, z = -49.48 } end,
		set_yaw = function() end,
		set_armor_groups = function() end,
		set_properties = function(_, props)
			if props.textures and props.textures[1] then
				emitted[#emitted + 1] = props.textures[1]
			end
		end,
		remove = function() end,
	}
	entities["crystalminer:billboard"].on_activate(
		{ object = board_obj },
		string.format("return { v = %q, dir = %q }", cm.WORLD_VERSION, "n")
	)
	-- Ignore initial idle welcome frame when counting Q&A turn emissions.
	emitted = {}

	local answer_only_cache = {}
	local full_turn_cache = {}
	local per_answer_emitted = {}
	local min_len, max_len, sum_len, count_len = math.huge, 0, 0, 0

	local t0 = now_s()
	for _, turn in ipairs(turns) do
		-- Free-text classroom question: tutor_window.lua passes nil for unmoderated free text.
		local before_ask = #emitted
		cm.billboard_asked(nil)
		local qa_emitted_this_turn = (#emitted - before_ask)
		for idx = before_ask + 1, #emitted do
			full_turn_cache[emitted[idx]] = true
		end

		local before_ans = #emitted
		cm.billboard_answered(turn.q, turn.a)
		qa_emitted_this_turn = qa_emitted_this_turn + (#emitted - before_ans)
		-- Advance 20 globalstep ticks of 0.3s (6.0s total, covering historical 12 * 0.3s = 3.6s typing window).
		for _ = 1, 20 do
			for _, step in ipairs(globalsteps) do step(0.3) end
		end
		local ans_unique = {}
		if broadcast_flag then
			for idx = before_ans + 1, #emitted do
				local tex = emitted[idx]
				ans_unique[tex] = true
				answer_only_cache[tex] = true
				full_turn_cache[tex] = true
				local len = #tex
				if len < min_len then min_len = len end
				if len > max_len then max_len = len end
				sum_len = sum_len + len
				count_len = count_len + 1
			end
		else
			assert(qa_emitted_this_turn == 0, "billboard_asked/answered must emit 0 textures when broadcast=false")
		end
		per_answer_emitted[#per_answer_emitted + 1] = table_count(ans_unique)
	end
	local elapsed_ms = (now_s() - t0) * 1000

	return {
		per_answer = per_answer_emitted[1] or 0,
		per_answer_all = per_answer_emitted,
		unique_answer_textures = table_count(answer_only_cache),
		unique_full_turn_textures = table_count(full_turn_cache),
		min_len = count_len > 0 and min_len or 0,
		max_len = max_len,
		mean_len = count_len > 0 and (sum_len / count_len) or 0,
		elapsed_ms = elapsed_ms,
	}
end

local bb_hist, bb_off, bb_on

T.run("[P2-1] billboard 768x448 single-frame update cuts 25-turn client VRAM by 52.00x (zero growth when default-off)", function()
	T.eq(B_pure.TYPE_STEP, nil, "B.TYPE_STEP removed")
	T.eq(B_pure.TEX_W, 768, "target width 768")
	T.eq(B_pure.TEX_H, 448, "target height 448")
	for i, turn in ipairs(QA_TURNS) do
		T.eq(B_pure.answer_lines({ a = turn.a }), 12, "turn " .. i .. " has exact 12-line answer")
		local rows, complete = B_pure.rows({ mode = "answer", q = turn.q, a = turn.a }, content.tutor.board)
		T.ok(complete, "single-frame complete")
		T.eq(#rows, 16, "4 header/question rows + 12 answer rows = 16 <= 17 screen rows")
	end

	bb_hist = simulate_historical_billboard(QA_TURNS)
	bb_off = run_live_billboard_sim(false, QA_TURNS)
	bb_on = run_live_billboard_sim(true, QA_TURNS)

	T.eq(bb_off.unique_answer_textures, 0, "default billboard_broadcast=false emits 0 Q&A textures")
	T.eq(bb_off.unique_full_turn_textures, 0, "default billboard_broadcast=false emits 0 thinking textures")

	for i, n in ipairs(bb_on.per_answer_all) do
		T.eq(n, 1, "turn " .. i .. " emits exactly 1 texture for 12-line answer")
	end
	T.eq(bb_hist.per_answer, 13, "historical typed billboard emitted 13 textures per 12-line answer")
	T.eq(bb_on.unique_answer_textures, 25, "25 unique answer textures across 25 turns")
	T.eq(bb_hist.unique_answer_textures, 325, "325 historical answer textures across 25 turns")
	T.eq(bb_on.unique_full_turn_textures, 26, "1 shared thinking texture + 25 answer textures = 26")
	T.eq(bb_hist.unique_full_turn_textures, 350, "25 raw-question thinking + 325 typing textures = 350")
	T.ok(bb_on.max_len < 60000, "max [combine string byte length stays safely under 60,000 B serializeString16 limit")
end)

if bb_hist and bb_on then
	local cur_bytes_per_tex = B_pure.TEX_W * B_pure.TEX_H * 4
	local cur_mib_per_tex = cur_bytes_per_tex / (1024 * 1024)
	local hist_mib_per_tex = bb_hist.bytes_per_tex / (1024 * 1024)
	local cur_ans_mib = (bb_on.unique_answer_textures * cur_bytes_per_tex) / (1024 * 1024)
	local hist_ans_mib = (bb_hist.unique_answer_textures * bb_hist.bytes_per_tex) / (1024 * 1024)
	local cur_full_mib = (bb_on.unique_full_turn_textures * cur_bytes_per_tex) / (1024 * 1024)
	local hist_full_mib = (bb_hist.unique_full_turn_textures * bb_hist.bytes_per_tex) / (1024 * 1024)

	print(string.format("  %-44s | %14s | %14s | %10s",
		"Metric (25 turns, 12-line answers)", "Historical", "Current", "Improvement"))
	print("  " .. string.rep("-", 91))
	print(string.format("  %-44s | %14s | %14s | %10s",
		"Target RGBA texture resolution",
		string.format("%dx%d", bb_hist.w, bb_hist.h),
		string.format("%dx%d", B_pure.TEX_W, B_pure.TEX_H),
		"4.00x area"))
	print(string.format("  %-44s | %10.4f MiB | %10.4f MiB | %9.2fx",
		"Uncompressed RGBA per cached texture",
		hist_mib_per_tex, cur_mib_per_tex, hist_mib_per_tex / cur_mib_per_tex))
	print(string.format("  %-44s | %14d | %14d | %9.2fx",
		"Unique [combine textures per 12-line answer",
		bb_hist.per_answer, bb_on.per_answer, bb_hist.per_answer / bb_on.per_answer))
	print(string.format("  %-44s | %14d | %14d | %9.2fx",
		"Cumulative answer textures (25 turns, opt-in)",
		bb_hist.unique_answer_textures, bb_on.unique_answer_textures,
		bb_hist.unique_answer_textures / bb_on.unique_answer_textures))
	print(string.format("  %-44s | %10.4f MiB | %10.4f MiB | %9.2fx",
		"Client VRAM cache (25 answers, opt-in)",
		hist_ans_mib, cur_ans_mib, hist_ans_mib / cur_ans_mib))
	print(string.format("  %-44s | %10.4f MiB | %10.4f MiB | %9.2fx",
		"Client VRAM cache (25 full ask+ans turns)",
		hist_full_mib, cur_full_mib, hist_full_mib / cur_full_mib))
	print(string.format("  %-44s | %10.4f MiB | %10.4f MiB | %10s",
		"Client VRAM cache (default broadcast=false)",
		hist_full_mib, 0.0, "eliminated"))
	print(string.format("  [combine string length (25 x 12-line answers): min=%d B, mean=%.1f B, max=%d B (limit 60,000 B); CPU=%.2f ms",
		bb_on.min_len, bb_on.mean_len, bb_on.max_len, bb_on.elapsed_ms))
end

---------------------------------------------------------------------------- 2. [P2-8] E.dots & plane_outline

print("\n[2/4] [P2-8] Symmetry Markers (E.dots) Across 23 Worlds & plane_outline O(N^2) vs O(N^3)")

-- Self-contained local benchmark reference of historical main:mods/crystalminer/elements.lua
-- (including O(N^3) 0.5-grid plane_outline scan and un-deduplicated lattice/mirror/axis dots).
local function historical_plane_outline(dots, o, n, lo, hi, spacing)
	local iters = 0
	for x = lo[1], hi[1], 0.5 do
		for y = lo[2], hi[2], 0.5 do
			for z = lo[3], hi[3], 0.5 do
				iters = iters + 1
				if n[1] * (x - o[1]) + n[2] * (y - o[2]) + n[3] * (z - o[3]) == 0 then
					local on_face = x == lo[1] or x == hi[1] or y == lo[2] or y == hi[2] or z == lo[3] or z == hi[3]
					local whole = (2 * (x + y + z)) % 2 == 0
					if on_face and (spacing <= 2 or whole) then
						dots[#dots + 1] = {
							pos = { x = x - 0.5, y = y - 0.5, z = z - 0.5 },
							colour = E.COLOURS.mirror, kind = "mirrors", size = 1.5,
						}
					elseif not on_face and (x - o[1]) % spacing == 0 and (y - o[2]) % spacing == 0 and (z - o[3]) % spacing == 0 then
						dots[#dots + 1] = {
							pos = { x = x - 0.5, y = y - 0.5, z = z - 0.5 },
							colour = E.COLOURS.mirror, kind = "mirrors", size = 0.8,
						}
					end
				end
			end
		end
	end
	return iters
end

local function current_plane_outline_ref(dots, seen, o, n, lo, hi, spacing)
	local iters = 0
	local pivot = 1
	for a = 1, 3 do
		if math.abs(n[a]) == 1 then pivot = a; break
		elseif n[a] ~= 0 then pivot = a end
	end
	local a1 = pivot == 1 and 2 or 1
	local a2 = pivot == 3 and 2 or 3
	local np, n1, n2 = n[pivot], n[a1], n[a2]
	local op, o1, o2 = o[pivot], o[a1], o[a2]
	local lo_p, hi_p = lo[pivot], hi[pivot]
	local pt = { 0, 0, 0 }
	local function add_mirror(x, y, z, size)
		local px = math.abs(x - 0.5) < 1e-9 and 0 or (x - 0.5)
		local py = math.abs(y - 0.5) < 1e-9 and 0 or (y - 0.5)
		local pz = math.abs(z - 0.5) < 1e-9 and 0 or (z - 0.5)
		local k = string.format("%.4f,%.4f,%.4f|mirrors|", px, py, pz)
		if seen[k] then return end
		seen[k] = true
		dots[#dots + 1] = { pos = { x = px, y = py, z = pz }, colour = E.COLOURS.mirror, kind = "mirrors", size = size or 1.5 }
	end
	for v1 = lo[a1], hi[a1], 0.5 do
		local d1 = n1 * (v1 - o1)
		for v2 = lo[a2], hi[a2], 0.5 do
			iters = iters + 1
			local vp = op - (d1 + n2 * (v2 - o2)) / np
			if vp >= lo_p and vp <= hi_p and (2 * vp) % 1 == 0 then
				pt[pivot], pt[a1], pt[a2] = vp, v1, v2
				local x, y, z = pt[1], pt[2], pt[3]
				local on_face = x == lo[1] or x == hi[1] or y == lo[2] or y == hi[2] or z == lo[3] or z == hi[3]
				local whole = (2 * (x + y + z)) % 2 == 0
				if on_face and (spacing <= 2 or whole) then
					add_mirror(x, y, z, 1.5)
				elseif not on_face and (x - o[1]) % spacing == 0 and (y - o[2]) % spacing == 0 and (z - o[3]) % spacing == 0 then
					add_mirror(x, y, z, 0.8)
				end
			end
		end
	end
	return iters
end

local function historical_dots(r)
	local function add(dots, x, y, z, colour, kind, size)
		dots[#dots + 1] = { pos = { x = x - 0.5, y = y - 0.5, z = z - 0.5 }, colour = colour, kind = kind, size = size or 1.5 }
	end
	if r.cell then
		local dots = {}
		for axis = 1, 3 do
			local a1, a2 = axis % 3 + 1, (axis + 1) % 3 + 1
			for i = 0, r.size[a1], r.cell[a1] do
				for j = 0, r.size[a2], r.cell[a2] do
					for t = 0, r.size[axis] do
						local p = {}
						p[axis], p[a1], p[a2] = r.min[axis] + t, r.min[a1] + i, r.min[a2] + j
						add(dots, p[1], p[2], p[3], E.COLOURS.lattice, "cells")
					end
				end
			end
		end
		return dots
	end
	local lo = { r.min[1], r.min[2], r.min[3] }
	local hi = { lo[1] + r.size[1], lo[2] + r.size[2], lo[3] + r.size[3] }
	local o = { r.origin[1] / 2, r.origin[2] / 2, r.origin[3] / 2 }
	local function dir_key(v)
		local s = 1
		for _, x in ipairs(v) do if x ~= 0 then s = x > 0 and 1 or -1; break end end
		return (s * v[1]) .. "," .. (s * v[2]) .. "," .. (s * v[3]), { s * v[1], s * v[2], s * v[3] }
	end
	local proper, proper_dir, roto, roto_dir, mirrors, inversion = {}, {}, {}, {}, {}, false
	for _, op in ipairs(r.group.ops) do
		local k = S.kind(op)
		if k == "2" or k == "3" or k == "4" or k == "6" then
			local v = S.fixed_direction(op, 1)
			if v then
				local key, dir = dir_key(v)
				proper[key] = math.max(proper[key] or 0, tonumber(k))
				proper_dir[key] = dir
			end
		elseif k == "-3" or k == "-4" or k == "-6" then
			local v = S.fixed_direction(op, -1)
			if v then local key, dir = dir_key(v); roto[key], roto_dir[key] = k, dir end
		elseif k == "m" then
			local v = S.fixed_direction(op, -1)
			if v then local key, dir = dir_key(v); mirrors[key] = dir end
		elseif k == "-1" then
			inversion = true
		end
	end
	local dots = {}
	local function line(v, colour, symbol)
		local len = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2)
		for t = -30, 30, 0.75 do
			local p = { o[1] + t * v[1] / len, o[2] + t * v[2] / len, o[3] + t * v[3] / len }
			if p[1] >= lo[1] and p[1] <= hi[1] and p[2] >= lo[2] and p[2] <= hi[2] and p[3] >= lo[3] and p[3] <= hi[3] then
				add(dots, p[1], p[2], p[3], colour, "axes", 2.2)
				dots[#dots].symbol = symbol
			end
		end
	end
	for key, fold in pairs(proper) do
		local colour = fold == 4 and E.COLOURS.axis4 or fold == 3 and E.COLOURS.axis3 or E.COLOURS.axis2
		local symbol = (fold == 3 and roto[key] == "-3") and "-3" or tostring(fold)
		line(proper_dir[key], colour, symbol)
	end
	for key, k in pairs(roto) do
		if not proper[key] or proper[key] == 2 then line(roto_dir[key], E.COLOURS.rotoinversion, k) end
	end
	local n_mirrors = 0
	for _ in pairs(mirrors) do n_mirrors = n_mirrors + 1 end
	local spacing = n_mirrors <= 2 and 2 or 4
	for _, n in pairs(mirrors) do historical_plane_outline(dots, o, n, lo, hi, spacing) end
	if inversion then add(dots, o[1], o[2], o[3], E.COLOURS.inversion, "centres", 4) end
	return dots
end

local function count_exact_duplicates(dots)
	local seen, dups = {}, 0
	for _, d in ipairs(dots) do
		local px = math.abs(d.pos.x) < 1e-9 and 0 or d.pos.x
		local py = math.abs(d.pos.y) < 1e-9 and 0 or d.pos.y
		local pz = math.abs(d.pos.z) < 1e-9 and 0 or d.pos.z
		local k = string.format("%.4f,%.4f,%.4f|%s|%s", px, py, pz, d.kind, d.symbol or "")
		if seen[k] then dups = dups + 1 else seen[k] = true end
	end
	return dups
end

local world_rows = {}
local total_new_dots, total_old_dots, total_new_dups, total_old_dups = 0, 0, 0, 0
local plane_bench = {}

T.run("[P2-8] E.dots has 0 exact duplicates across all 23 worlds (eliminating 1,435 redundant spawners)", function()
	T.eq(#content.regions, 23, "23 symmetry worlds")
	for i, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		-- Also verify raw E.dots(r) even for hidden mystery_lab has 0 exact duplicates.
		local raw_dots = E.dots(r)
		T.eq(count_exact_duplicates(raw_dots), 0, a.id .. " raw E.dots has 0 duplicates")

		local cur = a.hidden and {} or raw_dots
		local old = a.hidden and {} or historical_dots(r)
		local cur_dups = count_exact_duplicates(cur)
		local old_dups = count_exact_duplicates(old)
		T.eq(cur_dups, 0, a.id .. " has 0 exact duplicates")

		total_new_dots = total_new_dots + #cur
		total_old_dots = total_old_dots + #old
		total_new_dups = total_new_dups + cur_dups
		total_old_dups = total_old_dups + old_dups

		world_rows[i] = {
			idx = i, id = a.id, symbol = a.symbol,
			new_dots = #cur, new_dups = cur_dups,
			old_dots = #old, old_dups = old_dups,
			saved = #old - #cur,
		}
	end

	-- Cross-check historical duplicate benchmarks cited in AUDIT_REPORT.md [P2-8].
	local by_id = {}
	for _, row in ipairs(world_rows) do by_id[row.id] = row end
	T.eq(by_id.mirror_tiles.old_dups, 196, "historical pmm 196 duplicates")
	T.eq(by_id.glide_tiles.old_dups, 196, "historical pgg 196 duplicates")
	T.eq(by_id.pinwheel_tiles.old_dups, 196, "historical p4 196 duplicates")
	T.eq(by_id.weave_tiles.old_dups, 196, "historical p4g 196 duplicates")
	T.eq(by_id.kaleidoscope.old_dups, 144, "historical kaleidoscope 144 duplicates")
	T.eq(by_id.translation_hall.old_dups, 128, "historical translation_hall 128 duplicates")
	T.eq(by_id.screw_hall.old_dups, 128, "historical screw_hall 128 duplicates")
	T.eq(by_id.rotoinversion_room.saved, 29, "rotoinversion_room removes 29 redundant 2-fold markers on -4 axis")
	T.eq(total_new_dups, 0, "0 total duplicates across all 23 worlds")
end)

T.run("[P2-8] O(N^2) plane_outline matches deduplicated O(N^3) mirror points and accelerates 100x m-3m runs", function()
	local m3m_gens = S.point_group("m-3m").generators
	local cases = {
		{ label = "Free Lab /symmetry m-3m (21x21x21)", size = { 21, 21, 21 }, expected_n3_iters = 715563, expected_n2_iters = 16641 },
		{ label = "Kaleidoscope m-3m (25x25x25)", size = { 25, 25, 25 }, expected_n3_iters = 1193859, expected_n2_iters = 23409 },
	}
	for _, c in ipairs(cases) do
		local r = S.region({ min = { 0, 2, 0 }, size = c.size, anchor = "centre", generators = m3m_gens })
		local lo = { r.min[1], r.min[2], r.min[3] }
		local hi = { lo[1] + r.size[1], lo[2] + r.size[2], lo[3] + r.size[3] }
		local o = { r.origin[1] / 2, r.origin[2] / 2, r.origin[3] / 2 }
		local mirrors = {}
		local seen_m = {}
		for _, op in ipairs(r.group.ops) do
			if S.kind(op) == "m" then
				local v = S.fixed_direction(op, -1)
				local s = 1
				for _, x in ipairs(v) do if x ~= 0 then s = x > 0 and 1 or -1; break end end
				local k = (s * v[1]) .. "," .. (s * v[2]) .. "," .. (s * v[3])
				if not seen_m[k] then
					seen_m[k] = true
					mirrors[#mirrors + 1] = { s * v[1], s * v[2], s * v[3] }
				end
			end
		end
		T.eq(#mirrors, 9, "m-3m has 9 mirror planes")

		-- Verify exact geometric point-set equivalence and loop counts on 1 pass.
		local d_n3, iters_n3 = {}, 0
		for _, n in ipairs(mirrors) do iters_n3 = iters_n3 + historical_plane_outline(d_n3, o, n, lo, hi, 4) end
		local d_n2, seen_n2, iters_n2 = {}, {}, 0
		for _, n in ipairs(mirrors) do iters_n2 = iters_n2 + current_plane_outline_ref(d_n2, seen_n2, o, n, lo, hi, 4) end

		T.eq(iters_n3, c.expected_n3_iters, c.label .. " O(N^3) grid iterations")
		T.eq(iters_n2, c.expected_n2_iters, c.label .. " O(N^2) grid iterations")

		local set_n3 = {}
		for _, d in ipairs(d_n3) do
			local px = math.abs(d.pos.x) < 1e-9 and 0 or d.pos.x
			local py = math.abs(d.pos.y) < 1e-9 and 0 or d.pos.y
			local pz = math.abs(d.pos.z) < 1e-9 and 0 or d.pos.z
			set_n3[string.format("%.4f,%.4f,%.4f|%.1f", px, py, pz, d.size)] = true
		end
		T.eq(table_count(set_n3), #d_n2, "O(N^2) produces identical unique mirror dot count to O(N^3)")
		for _, d in ipairs(d_n2) do
			local k = string.format("%.4f,%.4f,%.4f|%.1f", d.pos.x, d.pos.y, d.pos.z, d.size)
			T.ok(set_n3[k], "O(N^2) dot matches O(N^3): " .. k)
		end

		-- Warmup JIT before 100-iteration wall-clock measurement.
		for _ = 1, 5 do
			local tmp = {}
			for _, n in ipairs(mirrors) do historical_plane_outline(tmp, o, n, lo, hi, 4) end
			local tmp2, s2 = {}, {}
			for _, n in ipairs(mirrors) do current_plane_outline_ref(tmp2, s2, o, n, lo, hi, 4) end
			E.dots(r)
		end

		local t_n3_0 = now_s()
		for _ = 1, 100 do
			local tmp = {}
			for _, n in ipairs(mirrors) do historical_plane_outline(tmp, o, n, lo, hi, 4) end
		end
		local ms_n3 = (now_s() - t_n3_0) * 1000

		local t_n2_0 = now_s()
		for _ = 1, 100 do
			local tmp, s2 = {}, {}
			for _, n in ipairs(mirrors) do current_plane_outline_ref(tmp, s2, o, n, lo, hi, 4) end
		end
		local ms_n2 = (now_s() - t_n2_0) * 1000

		local t_edots_0 = now_s()
		for _ = 1, 100 do E.dots(r) end
		local ms_edots = (now_s() - t_edots_0) * 1000

		T.ok(ms_n2 < ms_n3, c.label .. " O(N^2) faster than O(N^3)")
		plane_bench[#plane_bench + 1] = {
			label = c.label,
			iters_n3 = iters_n3,
			iters_n2 = iters_n2,
			ms_n3 = ms_n3,
			ms_n2 = ms_n2,
			ms_edots = ms_edots,
			speedup = ms_n3 / math.max(ms_n2, 1e-6),
		}
	end
end)

print(string.format("  %-3s %-20s | %-6s | %8s | %8s | %8s | %8s | %8s",
	"#", "World ID", "Symbol", "Old Dots", "Old Dups", "New Dots", "New Dups", "Removed"))
print("  " .. string.rep("-", 85))
for _, r in ipairs(world_rows) do
	print(string.format("  %2d  %-20s | %-6s | %8d | %8d | %8d | %8d | %8d",
		r.idx, r.id, r.symbol, r.old_dots, r.old_dups, r.new_dots, r.new_dups, r.saved))
end
print("  " .. string.rep("-", 85))
print(string.format("  %-24s | %-6s | %8d | %8d | %8d | %8d | %8d",
	"TOTAL (23 worlds)", "all", total_old_dots, total_old_dups, total_new_dots, total_new_dups,
	total_old_dots - total_new_dots))

print("\n  plane_outline Benchmark (100 iterations of m-3m, 9 mirror planes):")
print(string.format("  %-36s | %12s | %12s | %10s | %10s | %8s | %11s",
	"Region", "O(N^3) iters", "O(N^2) iters", "O(N^3) ms", "O(N^2) ms", "Speedup", "Full E.dots"))
print("  " .. string.rep("-", 116))
for _, pb in ipairs(plane_bench) do
	print(string.format("  %-36s | %12d | %12d | %10.2f | %10.2f | %7.2fx | %8.2f ms",
		pb.label, pb.iters_n3, pb.iters_n2, pb.ms_n3, pb.ms_n2, pb.speedup, pb.ms_edots))
end

---------------------------------------------------------------------------- Mocked Engine Harness for Sections 3 & 4

-- Builds a self-contained in-process Luanti server harness capable of loading init.lua and all 18
-- feature modules, backed by a compact flat-array VoxelManip & sparse voxel map with call counters.
local function create_mock_server()
	local srv = {
		counters = {
			set_node = 0,
			get_node = 0,
			vm_read = 0,
			vm_write = 0,
			spawner_add = 0,
			spawner_del = 0,
		},
		voxels = {},          -- sparse key -> content_id (only non-air stored)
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
		settings_str = {},
		nodes = {},
		entities = {},
		commands = {},
		privs = {},
		players = {},
		live_spawners = {},
		free_spawner_ids = {},
		next_spawner_id = 0,
		objects = {},
		on_joinplayers = {},
		on_newplayers = {},
		on_leaveplayers = {},
		on_placenodes = {},
		on_dignodes = {},
		on_receive_fields = {},
		on_mods_loaded = {},
		globalsteps = {},
		after_queue = {},
		us_time = 1000000,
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

	function srv.reset_counters()
		for k in pairs(srv.counters) do srv.counters[k] = 0 end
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
				srv.counters.vm_read = srv.counters.vm_read + 1
				emin = {
					x = math.min(p1.x, p2.x),
					y = math.min(p1.y, p2.y),
					z = math.min(p1.z, p2.z),
				}
				emax = {
					x = math.max(p1.x, p2.x),
					y = math.max(p1.y, p2.y),
					z = math.max(p1.z, p2.z),
				}
				local sx = emax.x - emin.x + 1
				local sy = emax.y - emin.y + 1
				local sz = emax.z - emin.z + 1
				buf = {}
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emin.z + sz - 1 do
					for y = emin.y, emin.y + sy - 1 do
						for x = emin.x, emin.x + sx - 1 do
							buf[idx] = vox[pkey(x, y, z)] or 1
							idx = idx + 1
						end
					end
				end
				return emin, emax
			end,
			get_data = function()
				return buf
			end,
			set_data = function(_, d)
				buf = d
			end,
			calc_lighting = function() end,
			write_to_map = function()
				srv.counters.vm_write = srv.counters.vm_write + 1
				if not buf or not emin then return end
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emax.z do
					for y = emin.y, emax.y do
						for x = emin.x, emax.x do
							local cid = buf[idx]
							local k = pkey(x, y, z)
							if cid == 1 or cid == nil then
								vox[k] = nil
							else
								vox[k] = cid
							end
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
		settings = {
			get_bool = function(_, k, def)
				if srv.settings_bool[k] ~= nil then return srv.settings_bool[k] end
				return def
			end,
			get = function(_, k) return srv.settings_str[k] end,
		},
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		get_worldpath = function() return "/tmp" end,
		get_mod_storage = function() return storage_obj end,
		request_http_api = function() return nil end,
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
			local ok, res = pcall(fn)
			return ok and res or nil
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
		register_entity = function(name, def)
			srv.entities[name] = def
		end,
		register_chatcommand = function(name, def)
			srv.commands[name] = def
		end,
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
		register_on_player_receive_fields = function(fn) srv.on_receive_fields[#srv.on_receive_fields + 1] = fn end,
		register_on_mods_loaded = function(fn) srv.on_mods_loaded[#srv.on_mods_loaded + 1] = fn end,
		register_on_shutdown = function() end,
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
			srv.counters.set_node = srv.counters.set_node + 1
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		swap_node = function(pos, node)
			srv.counters.set_node = srv.counters.set_node + 1
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		remove_node = function(pos)
			srv.counters.set_node = srv.counters.set_node + 1
			srv.voxels[pkey(pos.x, pos.y, pos.z)] = nil
		end,
		get_node = function(pos)
			srv.counters.get_node = srv.counters.get_node + 1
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
				is_player = function() return false end,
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
			srv.counters.spawner_add = srv.counters.spawner_add + 1
			local id = srv.free_spawner_ids[#srv.free_spawner_ids]
			if id then
				srv.free_spawner_ids[#srv.free_spawner_ids] = nil
			else
				srv.next_spawner_id = srv.next_spawner_id + 1
				id = srv.next_spawner_id
			end
			srv.live_spawners[id] = def and def.playername or true
			return id
		end,
		delete_particlespawner = function(id)
			srv.counters.spawner_del = srv.counters.spawner_del + 1
			if srv.live_spawners[id] ~= nil then
				srv.live_spawners[id] = nil
				srv.free_spawner_ids[#srv.free_spawner_ids + 1] = id
			end
		end,
		chat_send_player = function() end,
		show_formspec = function() end,
		close_formspec = function() end,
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

	function srv.connect_player(name, is_teacher)
		local pos = { x = 0, y = 1, z = -44 }
		local huds, next_hud = {}, 0
		local inv_items = {}
		srv.privs[name] = { interact = true, shout = true, fly = true, fast = true, teacher = is_teacher == true or nil }
		local player = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = pos.x, y = pos.y, z = pos.z } end,
			set_pos = function(_, p) pos = { x = p.x, y = p.y, z = p.z } end,
			get_look_dir = function() return { x = 0, y = 0, z = 1 } end,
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
			_huds = huds,
		}
		srv.players[name] = player
		for _, fn in ipairs(srv.on_newplayers) do fn(player) end
		for _, fn in ipairs(srv.on_joinplayers) do fn(player) end
		return player
	end

	function srv.disconnect_player(name)
		local player = srv.players[name]
		if not player then return end
		for _, fn in ipairs(srv.on_leaveplayers) do fn(player) end
		srv.players[name] = nil
		srv.privs[name] = nil
	end

	function srv.flush_after(max_delay)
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

	function srv.boot()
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
		-- Avoid executing world build over 5,587 blocks during boot when we want fast targeted tests;
		-- set world_version + exhibit_version + hologram_version dynamically from the loaded mod so
		-- world_ready turns true on first tick without version drift.
		srv.storage_data["exhibit_plaque_version"] = "1"
		srv.storage_data["hologram_version"] = "3"
		assert(loadfile("mods/crystalminer/init.lua"))()
		local cm = _G.crystalminer
		srv.storage_data["world_version"] = tostring(cm.WORLD_VERSION)
		srv.storage_data["exhibit_version"] = tostring(cm.exhibit_version)
		for _, fn in ipairs(srv.on_mods_loaded) do fn() end
		srv.flush_after(0)
		return cm
	end

	function srv.teardown()
		rawset(_G, "core", nil)
		rawset(_G, "vector", nil)
		rawset(_G, "VoxelArea", nil)
		rawset(_G, "ItemStack", nil)
		rawset(_G, "PcgRandom", nil)
		rawset(_G, "crystalminer", nil)
	end

	return srv
end

---------------------------------------------------------------------------- 3. [P2-2] Symmetry Throughput & VoxelManip

print("\n[3/4] [P2-2] Symmetry Engine Throughput & VoxelManip (cm.fill_fast) Bulk Operations")

local sym_metrics = {}

T.run("[P2-2] S.images & S.detect throughput across m-3m orbits and all 23 worlds", function()
	local kal_area
	for _, a in ipairs(content.regions) do
		if a.id == "kaleidoscope" then kal_area = a; break end
	end
	local kal_reg = S.region(L.region_spec(kal_area))

	-- 10,000 full 48-image m-3m orbit generations across 5 asymmetric general positions.
	local gen_offsets = { { 1, 2, 4 }, { 1, 3, 5 }, { 2, 3, 6 }, { 1, 4, 7 }, { 2, 5, 8 } }
	for _, off in ipairs(gen_offsets) do
		T.eq(#S.images(kal_reg, kal_reg.min[1] + off[1], kal_reg.min[2] + off[2], kal_reg.min[3] + off[3]), 48,
			"general position in m-3m has 48 distinct images")
	end
	for _ = 1, 200 do
		S.images(kal_reg, kal_reg.min[1] + 1, kal_reg.min[2] + 2, kal_reg.min[3] + 4)
	end -- JIT warmup
	local t0 = now_s()
	local total_imgs = 0
	for i = 1, 10000 do
		local off = gen_offsets[(i % 5) + 1]
		local imgs = S.images(kal_reg, kal_reg.min[1] + off[1], kal_reg.min[2] + off[2], kal_reg.min[3] + off[3])
		total_imgs = total_imgs + #imgs
	end
	sym_metrics.m3m_orbits_ms = (now_s() - t0) * 1000
	sym_metrics.m3m_total_imgs = total_imgs

	-- Periodic lattice orbit generation across all 8 periodic worlds (1,000 sweeps = 8,000 calls).
	local periodic_regs = {}
	for _, a in ipairs(content.regions) do
		if a.periodic then periodic_regs[#periodic_regs + 1] = S.region(L.region_spec(a)) end
	end
	T.eq(#periodic_regs, 8, "8 periodic space/plane worlds")
	for _, pr in ipairs(periodic_regs) do S.images(pr, pr.min[1] + 1, pr.min[2], pr.min[3] + 2) end
	local tp0 = now_s()
	local periodic_imgs = 0
	for _ = 1, 1000 do
		for _, pr in ipairs(periodic_regs) do
			periodic_imgs = periodic_imgs + #S.images(pr, pr.min[1] + 1, pr.min[2], pr.min[3] + 2)
		end
	end
	sym_metrics.periodic_ms = (now_s() - tp0) * 1000
	sym_metrics.periodic_calls = 1000 * #periodic_regs
	sym_metrics.periodic_imgs = periodic_imgs

	-- S.detect across all 23 worlds: build a 4-block chiral L-tetromino motif + its symmetry orbit in each world.
	local world_builds = {}
	local motif = { { 1, 0, 1, "red" }, { 2, 0, 1, "blue" }, { 1, 0, 2, "lime" }, { 1, 1, 1, "yellow" } }
	for i, a in ipairs(content.regions) do
		local r = S.region(L.region_spec(a))
		local nodes = {}
		for _, m in ipairs(motif) do
			local bx = r.min[1] + math.min(m[1], r.size[1] - 1)
			local by = r.min[2] + math.min(m[2], r.size[2] - 1)
			local bz = r.min[3] + math.min(m[3], r.size[3] - 1)
			for _, im in ipairs(S.images(r, bx, by, bz)) do
				nodes[(2 * im.x + 1) .. "," .. (2 * im.y + 1) .. "," .. (2 * im.z + 1)] = "crystalminer:" .. m[4]
			end
		end
		local g, entry = S.detect(nodes)
		T.ok(g and entry ~= nil, "S.detect identifies " .. a.id)
		if not r.cell then
			local expected = a.hidden and S.identify(r.group).symbol or a.symbol
			T.eq(entry.symbol, expected, a.id .. " detected symbol matches " .. expected)
		end
		world_builds[i] = nodes
	end

	-- 100 full 23-world S.detect sweeps (2,300 detections).
	for _ = 1, 3 do
		for i = 1, 23 do S.detect(world_builds[i]) end
	end
	local td0 = now_s()
	for _ = 1, 100 do
		for i = 1, 23 do S.detect(world_builds[i]) end
	end
	sym_metrics.detect_23x100_ms = (now_s() - td0) * 1000

	-- Dense 480-block m-3m build (10 distinct 48-image orbits) S.detect x 100 iterations.
	local dense_nodes = {}
	local seeds = {
		{ 1, 2, 4, "red" }, { 1, 2, 5, "orange" }, { 1, 3, 5, "yellow" }, { 1, 3, 6, "lime" }, { 1, 4, 6, "cyan" },
		{ 2, 3, 5, "blue" }, { 2, 3, 6, "purple" }, { 2, 4, 6, "magenta" }, { 2, 4, 7, "pink" }, { 3, 4, 7, "white" },
	}
	for _, sd in ipairs(seeds) do
		for _, im in ipairs(S.images(kal_reg, kal_reg.min[1] + sd[1], kal_reg.min[2] + sd[2], kal_reg.min[3] + sd[3])) do
			dense_nodes[(2 * im.x + 1) .. "," .. (2 * im.y + 1) .. "," .. (2 * im.z + 1)] = "crystalminer:" .. sd[4]
		end
	end
	T.eq(table_count(dense_nodes), 480, "dense m-3m test build has 480 blocks")
	local _, dense_entry = S.detect(dense_nodes)
	T.eq(dense_entry.symbol, "m-3m", "dense 480-block build detected as m-3m")
	local tdd0 = now_s()
	for _ = 1, 100 do S.detect(dense_nodes) end
	sym_metrics.detect_480x100_ms = (now_s() - tdd0) * 1000
end)

local bulk_rows = {}
local fill_bench = {}

T.run("[P2-2] bulk operations (clear_region, /clearlab, clear_box, clear_contents, build_shell, build_all, analyse) use VoxelManip", function()
	local srv = create_mock_server()
	local ok, err = pcall(function()
		local cm = srv.boot()
		local teacher = srv.connect_player("teacher_bench", true)
		cm.progress("teacher_bench").tier = 4

		-- 1. /clearlab (Free Lab: 21x21x21 = 9,261 voxels)
		local free_live = cm.live_by_id("free_lab")
		teacher:set_pos({ x = free_live.region.min[1] + 5, y = free_live.region.min[2] + 1, z = free_live.region.min[3] + 5 })
		srv.reset_counters()
		local t0 = now_s()
		local ok_cl = srv.commands.clearlab.func("teacher_bench", "")
		local ms_cl = (now_s() - t0) * 1000
		T.ok(ok_cl, "/clearlab succeeded")
		T.eq(srv.counters.set_node, 0, "/clearlab makes 0 core.set_node calls")
		T.eq(srv.counters.vm_write, 1, "/clearlab performs 1 VoxelManip batch write")
		bulk_rows[#bulk_rows + 1] = {
			op = "/clearlab (21x21x21 Free Lab)",
			voxels = 21 * 21 * 21,
			old_calls = 9261,
			new_calls = srv.counters.set_node,
			vm_ops = srv.counters.vm_write,
			ms = ms_cl,
		}

		-- 2. clear_region via /showcase clear on kaleidoscope (25x25x25 = 15,625 voxels) & all showcase regions
		cm.showcase("kaleidoscope")
		srv.reset_counters()
		-- Clear all showcase regions and inspect per-region VoxelManip usage:
		local n_sc = 0
		local sc_voxels = 0
		for _, lv in ipairs(cm.regions) do
			if lv.area.showcase then
				n_sc = n_sc + 1
				sc_voxels = sc_voxels + lv.region.size[1] * lv.region.size[2] * lv.region.size[3]
			end
		end
		local t_cr = now_s()
		local cleared = cm.showcase("clear")
		local ms_cr = (now_s() - t_cr) * 1000
		T.eq(cleared, n_sc, "cleared all showcase regions")
		T.eq(srv.counters.set_node, 0, "clear_region makes 0 core.set_node calls")
		T.eq(srv.counters.vm_write, n_sc, "clear_region performs 1 VoxelManip write per region")
		bulk_rows[#bulk_rows + 1] = {
			op = string.format("clear_region x%d showcases (incl. 25^3)", n_sc),
			voxels = sc_voxels,
			old_calls = sc_voxels,
			new_calls = srv.counters.set_node,
			vm_ops = srv.counters.vm_write,
			ms = ms_cr,
		}

		-- 3. exhibits.lua build_shell (35x32x35 room: 6,736 shell nodes)
		local room1 = cm.exhibit_rooms[1]
		srv.reset_counters()
		local t_bs = now_s()
		cm.exhibit_build_shell(room1)
		local ms_bs = (now_s() - t_bs) * 1000
		T.eq(srv.counters.set_node, 0, "exhibit build_shell makes 0 core.set_node calls")
		T.eq(srv.counters.vm_write, 1, "exhibit build_shell performs 1 VoxelManip batch write")
		bulk_rows[#bulk_rows + 1] = {
			op = "exhibits.build_shell (35x32x35 room)",
			voxels = 6736,
			old_calls = 6736,
			new_calls = srv.counters.set_node,
			vm_ops = srv.counters.vm_write,
			ms = ms_bs,
		}

		-- 4. exhibit_dynamic.lua enter/build_ready (clear_contents 33x30x33 + build_shell + atoms/decor)
		-- Note: build_ready itself performs 0 core.set_node calls (3 VoxelManip batch writes);
		-- hologram.lua's cm.exhibit_changed listener places 1 plaque backing block on Gallery 2 pedestal.
		srv.reset_counters()
		local t_br = now_s()
		local ok_tp = cm.teleport("teacher_bench", "exhibit_1")
		local ms_br = (now_s() - t_br) * 1000
		T.ok(ok_tp, "teleport to exhibit_1 builds offline structure cleanly")
		T.ok(srv.counters.set_node <= 1, "build_ready makes 0 room set_node calls (<=1 for hologram plaque mount)")
		T.eq(srv.counters.vm_write, 3, "exhibit_1 load uses 3 VoxelManip passes (clear_contents, shell, model)")
		bulk_rows[#bulk_rows + 1] = {
			op = "exhibit_dynamic build_ready (clear+shell+atoms)",
			voxels = 33 * 30 * 33 + 6736 + 330,
			old_calls = 39736,
			new_calls = srv.counters.set_node,
			vm_ops = srv.counters.vm_write,
			ms = ms_br,
		}

		-- 5. exhibits.lua on_build -> build_all (9 legacy clear_box + 6 build_shell + 6 hall side portals)
		-- Trigger exhibits.lua's registered cm.on_build callback (the one that sets cm.exhibit_version).
		local expected_exhibit_version = tostring(cm.exhibit_version)
		local expected_portal_nodes = #cm.exhibit_rooms * 20
		srv.storage_data["exhibit_version"] = nil
		local exhibits_build_fn
		for _, fn in ipairs(cm.on_build) do
			srv.reset_counters()
			srv.storage_data["exhibit_version"] = nil
			fn()
			if srv.storage_data["exhibit_version"] == expected_exhibit_version then
				exhibits_build_fn = fn
				break
			end
		end
		T.ok(exhibits_build_fn ~= nil, "located exhibits.lua build_all hook")
		srv.reset_counters()
		local t_ba = now_s()
		exhibits_build_fn()
		local ms_ba = (now_s() - t_ba) * 1000
		T.eq(srv.counters.vm_write, 15, "build_all runs 15 VoxelManip batch writes (9 clear_box + 6 build_shell)")
		T.eq(srv.counters.set_node, expected_portal_nodes, "build_all uses core.set_node only for 6 x 20-node hall portals (120 vs 374,122)")
		bulk_rows[#bulk_rows + 1] = {
			op = "exhibits.build_all (9 clear_box + 6 rooms)",
			voxels = 374080,
			old_calls = 374122,
			new_calls = srv.counters.set_node,
			vm_ops = srv.counters.vm_write,
			ms = ms_ba,
		}

		-- 6. cm.analyse (/whatsymmetry on 25x25x25 kaleidoscope = 15,625 voxels, 48-block m-3m orbit)
		local kal_live = cm.live_by_id("kaleidoscope")
		cm.showcase("kaleidoscope")
		srv.reset_counters()
		local t_an = now_s()
		local g, entry = cm.analyse(kal_live)
		local ms_an = (now_s() - t_an) * 1000
		T.ok(g and entry and entry.symbol == "m-3m", "cm.analyse detects m-3m showcase")
		T.eq(srv.counters.get_node, 0, "cm.analyse makes 0 core.get_node calls")
		T.eq(srv.counters.vm_read, 1, "cm.analyse performs 1 VoxelManip:read_from_map scan")
		bulk_rows[#bulk_rows + 1] = {
			op = "cm.analyse (25x25x25 Kaleidoscope get_node)",
			voxels = 15625,
			old_calls = 15625,
			new_calls = srv.counters.get_node,
			vm_ops = srv.counters.vm_read,
			ms = ms_an,
		}

		-- Direct 20-iteration fill_fast (VoxelManip) vs fill (core.set_node) comparison in mock harness.
		for _, box in ipairs({
			{ label = "Free Lab box (21x21x21 = 9,261 nodes) x20", x1 = 20, y1 = 20, z1 = 20, iters = 20 },
			{ label = "Exhibit room (35x32x35 = 39,200 nodes) x20", x1 = 34, y1 = 31, z1 = 34, iters = 20 },
		}) do
			cm.fill_fast(0, box.x1, 0, box.y1, 0, box.z1, "crystalminer:stone_brick")
			cm.fill(0, box.x1, 0, box.y1, 0, box.z1, "crystalminer:stone_brick")

			srv.reset_counters()
			local tf0 = now_s()
			for _ = 1, box.iters do cm.fill(0, box.x1, 0, box.y1, 0, box.z1, "crystalminer:stone_brick") end
			local ms_fill = (now_s() - tf0) * 1000
			local calls_fill = srv.counters.set_node

			srv.reset_counters()
			local tff0 = now_s()
			for _ = 1, box.iters do cm.fill_fast(0, box.x1, 0, box.y1, 0, box.z1, "crystalminer:stone_brick") end
			local ms_fast = (now_s() - tff0) * 1000
			local vm_fast = srv.counters.vm_write

			fill_bench[#fill_bench + 1] = {
				label = box.label,
				calls_fill = calls_fill,
				vm_fast = vm_fast,
				ms_fill = ms_fill,
				ms_fast = ms_fast,
			}
		end
	end)
	srv.teardown()
	if not ok then error(err) end
end)

print("  3A. Pure Symmetry Engine Throughput:")
print(string.format("      m-3m S.images (10,000 general orbits, %d images): %.2f ms (%.2f us/orbit, %.0f orbits/s)",
	sym_metrics.m3m_total_imgs, sym_metrics.m3m_orbits_ms,
	(sym_metrics.m3m_orbits_ms * 1000) / 10000, 10000 / (sym_metrics.m3m_orbits_ms / 1000)))
print(string.format("      Periodic S.images (%d calls across 8 space/plane worlds, %d images): %.2f ms (%.2f us/call)",
	sym_metrics.periodic_calls, sym_metrics.periodic_imgs, sym_metrics.periodic_ms,
	(sym_metrics.periodic_ms * 1000) / sym_metrics.periodic_calls))
print(string.format("      S.detect across all 23 worlds x 100 sweeps (2,300 detections): %.2f ms (%.2f us/detect, %.0f/s)",
	sym_metrics.detect_23x100_ms, (sym_metrics.detect_23x100_ms * 1000) / 2300,
	2300 / (sym_metrics.detect_23x100_ms / 1000)))
print(string.format("      S.detect on dense 480-block m-3m build x 100 runs: %.2f ms (%.3f ms/detect)",
	sym_metrics.detect_480x100_ms, sym_metrics.detect_480x100_ms / 100))

print("\n  3B. [P2-2] Bulk Operation Engine Boundary Calls (core.set_node / get_node -> VoxelManip):")
print(string.format("  %-46s | %9s | %11s | %10s | %7s | %8s",
	"Operation", "Voxels", "Old Calls", "New Calls", "VM Ops", "Mock ms"))
print("  " .. string.rep("-", 105))
for _, r in ipairs(bulk_rows) do
	print(string.format("  %-46s | %9d | %11d | %10d | %7d | %8.2f",
		r.op, r.voxels, r.old_calls, r.new_calls, r.vm_ops, r.ms))
end

for _, fb in ipairs(fill_bench) do
	print(string.format("  Mock harness %-42s: cm.fill=%6.2f ms (%d set_node) vs cm.fill_fast=%6.2f ms (%d VM writes)",
		fb.label, fb.ms_fill, fb.calls_fill, fb.ms_fast, fb.vm_fast))
end

---------------------------------------------------------------------------- 4. [P2-9] Extended-Play Memory & Leak Check

full_gc_kib()
print("\n[4/4] Extended-Play Memory & Table-Leak Check (500 Player Join/Play/Disconnect Cycles)")

local mem_pure_checkpoints = {}
local mem_full_checkpoints = {}
local leak_summary = {}

T.run("500 synthetic player join/play/disconnect cycles keep LuaJIT GC memory bounded (zero leaks)", function()
	-- Part 4A: Standalone state managers (assess, elements.markers, exhibit_notice, billboard)
	local kal_reg
	for _, a in ipairs(content.regions) do
		if a.id == "kaleidoscope" then kal_reg = S.region(L.region_spec(a)); break end
	end
	local kal_dots = E.dots(kal_reg)
	local items = content.assessment.items
	local intro_items = A.items_for(items, "intro")

	-- Mount exhibit_notice and billboard with lightweight mock core.
	local notice_leave_cbs = {}
	local active_players = {}
	local live_spawners = {}
	local free_sp = {}
	local next_sp = 0
	local bb_steps, bb_entities = {}, {}
	local bb_store = {}
	local cm_sub = {
		content = content, GROUND_Y = 0, WORLD_VERSION = "22", on_build = {},
		SG = { YAW = { n = 0 }, DIR = { n = { x = 0, z = 1 } } },
		node_sounds = function() return {} end,
		load = function(name) return require(name:gsub("%.lua$", "")) end,
	}
	rawset(_G, "core", {
		get_modpath = function() return "mods/crystalminer" end,
		get_us_time = function() return 1000000 end,
		get_player_by_name = function(n) return active_players[n] end,
		after = function() end,
		register_on_leaveplayer = function(fn) notice_leave_cbs[#notice_leave_cbs + 1] = fn end,
		settings = { get_bool = function(_, k, def)
			if k == "crystalminer.billboard_broadcast" then return true end
			return def
		end },
		deserialize = function(s, safe)
			assert(safe == true)
			if s == "" then return nil end
			local fn = loadstring(s)
			return fn and fn() or nil
		end,
		serialize = function(t)
			return string.format("return { v = %q, dir = %q, q = %q, a = %q }",
				tostring(t.v or ""), tostring(t.dir or ""), tostring(t.q or ""), tostring(t.a or ""))
		end,
		register_chatcommand = function() end,
		register_globalstep = function(fn) bb_steps[#bb_steps + 1] = fn end,
		register_entity = function(name, def) bb_entities[name] = def end,
		register_node = function() end,
		register_lbm = function() end,
	})
	rawset(_G, "crystalminer", cm_sub)

	local ok_a, err_a = pcall(function()
		local N = assert(loadfile("mods/crystalminer/exhibit_notice.lua"))()
		assert(loadfile("mods/crystalminer/billboard.lua"))({
			storage = {
				get_string = function(_, k) return bb_store[k] or "" end,
				set_string = function(_, k, v) bb_store[k] = v end,
			},
		})

		local board_alive = true
		local board_obj = {
			get_pos = function() return board_alive and { x = 40, y = 9.5, z = -49.48 } or nil end,
			set_yaw = function() end,
			set_armor_groups = function() end,
			set_properties = function() end,
			remove = function() end,
		}
		bb_entities["crystalminer:billboard"].on_activate(
			{ object = board_obj },
			string.format("return { v = %q, dir = %q }", cm_sub.WORLD_VERSION, "n")
		)

		local session_assess = {}
		local session_markers = {}

		local function one_manager_cycle(idx)
			local pname = string.format("student_%04d", idx)
			local huds = {}
			local pl = {
				get_player_name = function() return pname end,
				get_hp = function() return 20 end,
				hud_add = function(_, def) local id = #huds + 1; huds[id] = def; return id end,
				hud_change = function(_, id, f, v) if huds[id] then huds[id][f] = v end end,
				hud_remove = function(_, id) huds[id] = nil end,
			}
			active_players[pname] = pl

			-- 1. assess: pre, post, pre_intro, post_intro, predictions, summary & CSV
			local rec = A.new(string.format("%08x", idx))
			session_assess[pname] = rec
			for _, it in ipairs(items) do
				A.answer(rec, "pre", items, it.id, 0, idx)
				A.answer(rec, "post", items, it.id, it.answer, idx + 600)
			end
			for _, it in ipairs(intro_items) do
				A.answer(rec, "pre_intro", intro_items, it.id, 0, idx)
				A.answer(rec, "post_intro", intro_items, it.id, it.answer, idx + 600)
			end
			A.record_prediction(rec, "kaleidoscope", 48, 48, 48, idx)
			A.summary(session_assess, items, "full")
			if idx % 25 == 0 then
				A.tests_csv(session_assess, items)
				A.predictions_csv(session_assess)
			end

			-- 2. elements.markers: enter kaleidoscope (1,607 spawners), filter axes -> mirrors -> all
			local add_sp = function(d)
				local id = free_sp[#free_sp]
				if id then
					free_sp[#free_sp] = nil
				else
					next_sp = next_sp + 1
					id = next_sp
				end
				live_spawners[id] = d
				return id
			end
			local del_sp = function(id)
				if live_spawners[id] ~= nil then
					live_spawners[id] = nil
					free_sp[#free_sp + 1] = id
				end
			end
			local m = E.sync_markers(nil, kal_dots, nil, add_sp, del_sp)
			m = E.sync_markers(m, kal_dots, "axes", add_sp, del_sp)
			m = E.sync_markers(m, kal_dots, "mirrors", add_sp, del_sp)
			m = E.sync_markers(m, kal_dots, nil, add_sp, del_sp)
			session_markers[pname] = m

			-- 3. exhibit_notice: begin -> update -> finish
			N.begin(pname, (idx % 6) + 1)
			N.update(pname, "checking", "Checking record 1 of up to 60")
			N.finish(pname, true, "SrTiO3", (idx % 6) + 1)

			-- 4. billboard: ask + answer + globalstep idle/timeout rotation
			cm_sub.billboard_asked(nil)
			cm_sub.billboard_answered("What is m-3m?", "Cubic symmetry with 48 operations (#" .. (idx % 10) .. ").")
			for _, step in ipairs(bb_steps) do step(21.0) end

			-- Disconnect cleanup across all 4 managers
			session_markers[pname] = E.sync_markers(session_markers[pname], nil, nil, add_sp, del_sp)
			for _, cb in ipairs(notice_leave_cbs) do cb(pl) end
			session_assess[pname] = nil
			active_players[pname] = nil
		end

		-- Warmup 100 cycles so LuaJIT trace & side-trace compilation (hotloop=56) stabilizes.
		for i = 1, 100 do one_manager_cycle(i) end
		cm_sub.billboard_clear()
		local baseline_kib = full_gc_kib()
		mem_pure_checkpoints[#mem_pure_checkpoints + 1] = { cycle = 0, kib = baseline_kib }

		for i = 1, 500 do
			one_manager_cycle(1000 + i)
			if i % 100 == 0 then
				cm_sub.billboard_clear()
				mem_pure_checkpoints[#mem_pure_checkpoints + 1] = { cycle = i, kib = full_gc_kib() }
			end
		end

		-- Also verify dead billboard entity pruning leaves 0 retained dead entities.
		board_alive = false
		cm_sub.billboard_answered("Prune check?", "Removing unloaded entity reference.")
		cm_sub.billboard_clear()

		local final_kib = mem_pure_checkpoints[#mem_pure_checkpoints].kib
		local delta_kib = final_kib - baseline_kib
		T.eq(table_count(live_spawners), 0, "0 leaked particle spawners after 500 cycles")
		T.eq(table_count(cm_sub.exhibit_notice_states), 0, "0 leaked exhibit_notice states after 500 cycles")
		T.eq(table_count(session_markers), 0, "0 leaked marker states after 500 cycles")
		T.eq(table_count(session_assess), 0, "0 leaked session assess records after 500 cycles")
		-- 500 x 1,607 spawners + 11-item pre/post records + HUD notices would leak >40,000 KiB if uncleaned.
		T.ok(delta_kib < 64, string.format("standalone managers GC delta %.2f KiB >= 64 KiB", delta_kib))

		leak_summary.pure_base_kib = baseline_kib
		leak_summary.pure_final_kib = final_kib
		leak_summary.pure_delta_kib = delta_kib
	end)
	rawset(_G, "core", nil)
	rawset(_G, "crystalminer", nil)
	if not ok_a then error(err_a) end

	-- Part 4B: Full 19-module engine simulation — 500 join/play/disconnect cycles across a 30-seat
	-- classroom (tests all 12 register_on_leaveplayer handlers in init, learning, modes, guide_window,
	-- museum, next_hint, tour, tutor_window, exhibit_notice, exhibit_dynamic, hologram).
	local srv = create_mock_server()
	local ok_b, err_b = pcall(function()
		local cm = srv.boot()
		local kal_live = cm.live_by_id("kaleidoscope")
		local mir_live = cm.live_by_id("mirror_plaza")

		local function one_engine_session(seat_idx)
			local pname = string.format("seat_%02d", (seat_idx - 1) % 30 + 1)
			local pl = srv.connect_player(pname, false)
			srv.flush_after(2)
			cm.progress(pname).tier = 3

			-- Visit Mirror Plaza & Kaleidoscope, triggering guides, stereograms, markers, hints
			cm.teleport(pname, "mirror_plaza")
			pl:set_pos({ x = mir_live.region.min[1] + 2, y = mir_live.region.min[2] + 1, z = mir_live.region.min[3] + 2 })
			for _, gs in ipairs(srv.globalsteps) do gs(0.6) end

			cm.teleport(pname, "kaleidoscope")
			pl:set_pos({ x = kal_live.region.min[1] + 3, y = kal_live.region.min[2] + 3, z = kal_live.region.min[3] + 3 })
			for _, gs in ipairs(srv.globalsteps) do gs(0.6) end

			-- Exercise Gallery 2 holograms, /tour, /step, /byhand, /quiz, /ask, exhibit_notice
			pl:set_pos({ x = -38, y = 1, z = 40 })
			cm.hologram_step_player(pl)
			srv.commands.tour.func(pname, "")
			srv.commands.step.func(pname, "on")
			srv.commands.byhand.func(pname, "")
			cm.show_quiz(pname)
			cm.open_tutor(pname)
			cm.exhibit_notice.begin(pname, 1)

			-- Disconnect and verify all per-player tables & spawners clean up
			srv.disconnect_player(pname)
			srv.after_queue = {}
		end

		-- Warmup 120 cycles so all 19 modules' LuaJIT traces & side-traces stabilize before baseline.
		for i = 1, 120 do one_engine_session(i) end
		local base_full = full_gc_kib()
		mem_full_checkpoints[#mem_full_checkpoints + 1] = { cycle = 0, kib = base_full }

		for i = 1, 500 do
			one_engine_session(i)
			if i % 100 == 0 then
				mem_full_checkpoints[#mem_full_checkpoints + 1] = { cycle = i, kib = full_gc_kib() }
			end
		end

		local final_full = mem_full_checkpoints[#mem_full_checkpoints].kib
		local delta_full = final_full - base_full
		local tail_delta_full = final_full - mem_full_checkpoints[3].kib -- cycle 200 -> 500

		T.eq(table_count(srv.live_spawners), 0, "0 live particle spawners after 500 engine sessions")
		T.eq(table_count(cm.markers), 0, "cm.markers empty")
		T.eq(table_count(cm.current_area), 0, "cm.current_area empty")
		T.eq(table_count(cm.pending_question), 0, "cm.pending_question empty")
		T.eq(table_count(cm.byhand), 0, "cm.byhand empty")
		T.eq(table_count(cm.step_on), 0, "cm.step_on empty")
		T.eq(table_count(cm.tour_state), 0, "cm.tour_state empty")
		T.eq(table_count(cm.hologram_viewers), 0, "cm.hologram_viewers empty")
		T.eq(table_count(cm.exhibit_notice_states), 0, "cm.exhibit_notice_states empty")
		T.ok(delta_full < 128, string.format("full engine 500-cycle GC delta %.2f KiB >= 128 KiB", delta_full))
		T.ok(tail_delta_full < 48, string.format("full engine steady-state tail delta (200->500) %.2f KiB >= 48 KiB", tail_delta_full))

		leak_summary.full_base_kib = base_full
		leak_summary.full_final_kib = final_full
		leak_summary.full_delta_kib = delta_full
	end)
	srv.teardown()
	if not ok_b then error(err_b) end
end)

if leak_summary.pure_base_kib and leak_summary.full_base_kib then
	print(string.format("  %-46s | %10s | %10s | %10s | %10s",
		"Memory Suite (500 cycles, post-warmup full GC)", "Base KiB", "Final KiB", "Delta KiB", "Per Cycle"))
	print("  " .. string.rep("-", 98))
	print(string.format("  %-46s | %10.2f | %10.2f | %+10.2f | %+7.3f KiB",
		"4A. Pure/Mocked Managers (assess/markers/notice/bb)",
		leak_summary.pure_base_kib, leak_summary.pure_final_kib,
		leak_summary.pure_delta_kib, leak_summary.pure_delta_kib / 500))
	print(string.format("  %-46s | %10.2f | %10.2f | %+10.2f | %+7.3f KiB",
		"4B. Full 19-Module Engine (30-seat churn x 500)",
		leak_summary.full_base_kib, leak_summary.full_final_kib,
		leak_summary.full_delta_kib, leak_summary.full_delta_kib / 500))

	local p_pts, f_pts = {}, {}
	for _, cp in ipairs(mem_pure_checkpoints) do p_pts[#p_pts + 1] = string.format("%d:%.1f", cp.cycle, cp.kib) end
	for _, cp in ipairs(mem_full_checkpoints) do f_pts[#f_pts + 1] = string.format("%d:%.1f", cp.cycle, cp.kib) end
	print("  4A GC checkpoints (cycle:KiB): " .. table.concat(p_pts, " -> "))
	print("  4B GC checkpoints (cycle:KiB): " .. table.concat(f_pts, " -> "))
end

---------------------------------------------------------------------------- Optional Headless Luanti --server Probe

if WITH_SERVER then
	print("\n[Optional] Headless Luanti --server C++ Engine Timing Probe (read-only temp world)")
	T.run("headless Luanti --server world emerge, build, VoxelManip vs set_node & analyse timing", function()
		local function find_luanti()
			if SERVER_BIN then return SERVER_BIN end
			local candidates = {
				"/Applications/luanti.app/Contents/MacOS/luanti",
				"/Applications/Luanti.app/Contents/MacOS/luanti",
				"/Applications/minetest.app/Contents/MacOS/minetest",
				"/usr/games/minetestserver",
			}
			for _, c in ipairs(candidates) do
				local f = io.open(c, "rb")
				if f then f:close(); return c end
			end
			local p = io.popen("command -v luantiserver minetestserver luanti minetest 2>/dev/null | head -n 1")
			local found = p and p:read("*l") or nil
			if p then p:close() end
			return (found and found ~= "") and found or nil
		end

		local bin = find_luanti()
		T.ok(bin ~= nil, "Luanti binary found for --with-server")
		local mode = bin:match("server$") and "" or "--server"

		local p_pwd = assert(io.popen("pwd"))
		local repo = assert(p_pwd:read("*l"))
		p_pwd:close()

		local p_tmp = assert(io.popen("mktemp -d"))
		local tmp = assert(p_tmp:read("*l"))
		p_tmp:close()

		local ok_srv, err_srv = pcall(function()
			assert(os.execute(string.format(
				'mkdir -p %q/games %q/world/worldmods/cm_bench '
				.. '%q/home/.minetest/games %q/home/.luanti/games '
				.. '%q"/home/Library/Application Support/minetest/games" '
				.. '%q"/home/Library/Application Support/luanti/games" && '
				.. 'ln -s %q %q/games/crystalminer && '
				.. 'ln -s %q %q/home/.minetest/games/crystalminer && '
				.. 'ln -s %q %q/home/.luanti/games/crystalminer && '
				.. 'ln -s %q %q"/home/Library/Application Support/minetest/games/crystalminer" && '
				.. 'ln -s %q %q"/home/Library/Application Support/luanti/games/crystalminer"',
				tmp, tmp, tmp, tmp, tmp, tmp,
				repo, tmp, repo, tmp, repo, tmp, repo, tmp, repo, tmp
			)))

			local f_wmt = assert(io.open(tmp .. "/world/world.mt", "w"))
			f_wmt:write("gameid = crystalminer\nbackend = sqlite3\nplayer_backend = sqlite3\nauth_backend = sqlite3\nmod_storage_backend = sqlite3\n")
			f_wmt:close()

			local f_cfg = assert(io.open(tmp .. "/minetest.conf", "w"))
			f_cfg:write("crystalminer.selftest = false\nserver_announce = false\nmax_forceloaded_blocks = 64\nnum_emerge_threads = 4\n")
			f_cfg:close()

			local f_mc = assert(io.open(tmp .. "/world/worldmods/cm_bench/mod.conf", "w"))
			f_mc:write("name = cm_bench\ndepends = crystalminer\n")
			f_mc:close()

			local f_init = assert(io.open(tmp .. "/world/worldmods/cm_bench/init.lua", "w"))
			f_init:write([[
local cm = crystalminer
local t_boot = core.get_us_time()
cm.when_ready(function()
	local t_world = core.get_us_time()
	cm.when_exhibits_ready(function()
		local t_exhibits = core.get_us_time()
		local room = cm.exhibit_rooms[1]
		local x0, y0, z0 = room.min[1] + 1, room.min[2] + 1, room.min[3] + 1
		local x1, y1, z1 = x0 + 32, y0 + 29, z0 + 32 -- 33x30x33 = 32,670 voxels
		cm.load_region(room)

		local t_f0 = core.get_us_time()
		cm.fill(x0, x1, y0, y1, z0, z1, "crystalminer:stone_brick")
		local us_fill_32k = core.get_us_time() - t_f0

		local t_ff0 = core.get_us_time()
		cm.fill_fast(x0, x1, y0, y1, z0, z1, "air")
		local us_fast_32k = core.get_us_time() - t_ff0

		local fl = cm.live_by_id("free_lab")
		local r = fl.region
		cm.load_region(r)
		local t_fl0 = core.get_us_time()
		cm.fill(r.min[1], r.min[1] + r.size[1] - 1, r.min[2], r.min[2] + r.size[2] - 1, r.min[3], r.min[3] + r.size[3] - 1, "crystalminer:red")
		local us_fill_9k = core.get_us_time() - t_fl0

		local t_flf0 = core.get_us_time()
		cm.fill_fast(r.min[1], r.min[1] + r.size[1] - 1, r.min[2], r.min[2] + r.size[2] - 1, r.min[3], r.min[3] + r.size[3] - 1, "air")
		local us_fast_9k = core.get_us_time() - t_flf0

		local kal = cm.live_by_id("kaleidoscope")
		cm.showcase("kaleidoscope")
		local t_an0 = core.get_us_time()
		local g, entry = cm.analyse(kal)
		local us_analyse = core.get_us_time() - t_an0

		local st = cm.emerge_stats or {}
		local f = assert(io.open(core.get_worldpath() .. "/bench_server.txt", "w"))
		f:write(string.format("world_ready_ms=%.2f\n", (t_world - t_boot) / 1000))
		f:write(string.format("exhibits_ready_ms=%.2f\n", (t_exhibits - t_boot) / 1000))
		f:write(string.format("emerge_blocks=%d\n", st.total or 0))
		f:write(string.format("emerge_retries=%d\n", st.retries or 0))
		f:write(string.format("emerge_late=%d\n", st.late or 0))
		f:write(string.format("fill_32670_ms=%.3f\n", us_fill_32k / 1000))
		f:write(string.format("fill_fast_32670_ms=%.3f\n", us_fast_32k / 1000))
		f:write(string.format("fill_9261_ms=%.3f\n", us_fill_9k / 1000))
		f:write(string.format("fill_fast_9261_ms=%.3f\n", us_fast_9k / 1000))
		f:write(string.format("analyse_15625_ms=%.3f\n", us_analyse / 1000))
		f:write(string.format("analyse_symbol=%s\n", entry and entry.symbol or "?"))
		f:close()
		core.request_shutdown("benchmark complete", false, 0)
	end)
end)
]])
			f_init:close()

			local t_wall0 = now_s()
			os.execute(string.format(
				'HOME=%q/home MINETEST_GAME_PATH=%q/games LUANTI_GAME_PATH=%q/games %q %s --world %q/world --config %q/minetest.conf --port 30299 > %q/server.log 2>&1',
				tmp, tmp, tmp, bin, mode, tmp, tmp, tmp
			))
			local wall_s = now_s() - t_wall0

			local f_res = io.open(tmp .. "/world/bench_server.txt", "r")
			T.ok(f_res ~= nil, "headless server wrote bench_server.txt")
			local kv = {}
			for line in f_res:lines() do
				local k, v = line:match("^([^=]+)=(.*)$")
				if k then kv[k] = v end
			end
			f_res:close()
			T.eq(kv.analyse_symbol, "m-3m", "real server cm.analyse detected m-3m")
			T.eq(tonumber(kv.emerge_late), 0, "0 late map chunks after build")

			local f32, ff32 = tonumber(kv.fill_32670_ms), tonumber(kv.fill_fast_32670_ms)
			local f9, ff9 = tonumber(kv.fill_9261_ms), tonumber(kv.fill_fast_9261_ms)
			print(string.format("  Binary: %s %s (total process wall time: %.2f s)", bin, mode, wall_s))
			print(string.format("  Initial emerge + world build (%s mapblocks, %s retries, %s late): %s ms (exhibits ready: %s ms)",
				kv.emerge_blocks, kv.emerge_retries, kv.emerge_late, kv.world_ready_ms, kv.exhibits_ready_ms))
			print(string.format("  Real C++ 33x30x33 exhibit interior (32,670 nodes): cm.fill=%s ms vs cm.fill_fast=%s ms (%.2fx speedup)",
				kv.fill_32670_ms, kv.fill_fast_32670_ms, f32 / math.max(ff32, 0.001)))
			print(string.format("  Real C++ 21x21x21 Free Lab clear   ( 9,261 nodes): cm.fill=%s ms vs cm.fill_fast=%s ms (%.2fx speedup)",
				kv.fill_9261_ms, kv.fill_fast_9261_ms, f9 / math.max(ff9, 0.001)))
			print(string.format("  Real C++ cm.analyse (25x25x25 = 15,625 nodes VoxelManip + S.detect): %s ms (detected %s)",
				kv.analyse_15625_ms, kv.analyse_symbol))
		end)
		os.execute(string.format("rm -rf %q", tmp))
		if not ok_srv then error(err_srv) end
	end)
end

print("\n================================================================================")
T.finish()
