-- Comprehensive tests for mods/crystalminer/interactions.lua:
-- All 13 interactive systems, Bragg's Law exact math (impossible-peak & snap-range guards),
-- ZOLZ diffraction rotational symmetries (4-fold NaCl/Cu/Diamond with diamond systematic absences,
-- 6-fold Quartz via Friedel's Law, 10-fold golden-ratio Quasicrystal), Café Lattice 14 Bravais
-- parameters + caffeine boost & zero-leak disconnect cleanup + chair-sit physics reconciliation,
-- 11 Mineral & Mineraloid Specimens (including Gypsum 2/m, Olivine mmm, Amber amorphous) + 4 Hotbar
-- Palettes (preserving non-buildable stacks in slots 18-32), 2-Fold Hedge Maze timer & persistence,
-- Amphitheatre 3D stage demos (chiral PG=2 rotation4 seed -> PG=4 orbit, free_trapped_players +
-- 25m spectator broadcast), Mystery Lab Detective's Elimination Notebook, Continent Atlas Euclidean
-- argmin & harmonized labels, non-interference across all 5 protected dialogs, and strict zero
-- Mystery Lab spoiler / zero "4/m" / zero GSET verification.

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local I = require("interactions")
local B = require("library_books")
local S = require("symmetry")
local T = require("testlib")

print("interactive gameplay systems")

local BLOCKED_DIALOGS = {
	"crystalminer:quiz",
	"crystalminer:test",
	"crystalminer:predict",
	"crystalminer:predict_count",
	"crystalminer:clue",
}

local function assert_near(actual, expected, eps, label)
	T.ok(type(actual) == "number" and math.abs(actual - expected) <= eps,
		string.format("%s: expected %.6f +/- %.6f, got %s", label, expected, eps, tostring(actual)))
end

-- Checks exact N-fold rotational invariance of a 2D spot set { { u, v, intensity }, ... }.
local function is_n_fold_symmetric(spots, n, tol)
	tol = tol or 1e-5
	local ang = 2 * math.pi / n
	local ca, sa = math.cos(ang), math.sin(ang)
	for _, sp in ipairs(spots) do
		local ru = sp.u * ca - sp.v * sa
		local rv = sp.u * sa + sp.v * ca
		local matched = false
		for _, other in ipairs(spots) do
			local du, dv = other.u - ru, other.v - rv
			if du * du + dv * dv <= tol * tol and math.abs(other.intensity - sp.intensity) <= 1e-4 then
				matched = true
				break
			end
		end
		if not matched then return false end
	end
	return true
end

-- Helper to build a rich Luanti mock harness for binding I + B together.
local function make_mock_env()
	local env = {
		now = 100.0,
		store = {},
		shown = {},
		closed = {},
		sounds = {},
		says = {},
		titles = {},
		nodes = {},
		metas = {},
		after_queue = {},
		recv_cbs = {},
		leave_cbs = {},
		shutdown_cbs = {},
		ready_cbs = {},
		load_area_calls = {},
		free_trapped_calls = {},
		globalsteps = {},
		active_window = {},
		players = {},
	}
	local function nkey(pos) return pos.x .. "," .. pos.y .. "," .. pos.z end

	env.storage = {
		get_string = function(_, k) return env.store[k] or "" end,
		set_string = function(_, k, v) env.store[k] = tostring(v) end,
	}

	function env.add_player(name, pos)
		local p = {
			name = name,
			pos = pos or { x = 0, y = 1, z = 0 },
			yaw = 0,
			pitch = 0,
			eye_offset = { x = 0, y = 0, z = 0 },
			physics = { speed = 1.0, jump = 1.0 },
			control = { jump = false, sneak = false },
			inv_list = {},
		}
		local inv = {
			set_size = function(_, listname, sz)
				p.inv_size = sz
				p.inv_list[listname] = p.inv_list[listname] or {}
			end,
			set_list = function(_, listname, list)
				p.inv_list[listname] = {}
				for idx, v in ipairs(list) do p.inv_list[listname][idx] = v end
			end,
			get_list = function(_, listname) return p.inv_list[listname] or {} end,
		}
		p.obj = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = p.pos.x, y = p.pos.y, z = p.pos.z } end,
			set_pos = function(_, np) p.pos = { x = np.x, y = np.y, z = np.z } end,
			get_look_horizontal = function() return p.yaw end,
			set_look_horizontal = function(_, y) p.yaw = y end,
			set_look_vertical = function(_, v) p.pitch = v end,
			set_eye_offset = function(_, off) p.eye_offset = { x = off.x, y = off.y, z = off.z } end,
			set_physics_override = function(_, ov)
				p.physics = { speed = ov.speed, jump = ov.jump }
			end,
			get_player_control = function() return p.control end,
			get_inventory = function() return inv end,
		}
		env.players[name] = p
		return p
	end

	function env.set_meta(pos, fields)
		local k = nkey(pos)
		env.metas[k] = env.metas[k] or {}
		for fk, fv in pairs(fields) do env.metas[k][fk] = fv end
	end

	function env.fire_after_up_to(t_limit)
		local ran = 0
		for _, job in ipairs(env.after_queue) do
			if not job.done and job.at <= t_limit then
				job.done = true
				job.fn()
				ran = ran + 1
			end
		end
		return ran
	end

	env.core = {
		formspec_escape = function(s) return I.formspec_escape(s) end,
		get_us_time = function() return math.floor(env.now * 1e6) end,
		get_player_by_name = function(n) return env.players[n] and env.players[n].obj or nil end,
		get_connected_players = function()
			local names, out = {}, {}
			for n in pairs(env.players) do names[#names + 1] = n end
			table.sort(names)
			for _, n in ipairs(names) do out[#out + 1] = env.players[n].obj end
			return out
		end,
		show_formspec = function(name, formname, fs)
			env.shown[#env.shown + 1] = { name = name, formname = formname, fs = fs }
			env.active_window[name] = formname
		end,
		close_formspec = function(name, formname)
			env.closed[#env.closed + 1] = { name = name, formname = formname }
			if env.active_window[name] == formname then env.active_window[name] = nil end
		end,
		set_node = function(pos, def)
			env.nodes[nkey(pos)] = { name = def.name, param2 = def.param2 or 0 }
		end,
		get_node = function(pos)
			return env.nodes[nkey(pos)] or { name = "air", param2 = 0 }
		end,
		get_meta = function(pos)
			local k = nkey(pos)
			env.metas[k] = env.metas[k] or {}
			return {
				get_string = function(_, f) return env.metas[k][f] or "" end,
				set_string = function(_, f, v) env.metas[k][f] = tostring(v) end,
			}
		end,
		after = function(delay, fn)
			env.after_queue[#env.after_queue + 1] = { at = env.now + delay, fn = fn, done = false }
		end,
		load_area = function(p1, p2)
			env.load_area_calls[#env.load_area_calls + 1] = { min = p1, max = p2 }
		end,
		register_chatcommand = function() end,
		register_on_player_receive_fields = function(fn) env.recv_cbs[#env.recv_cbs + 1] = fn end,
		register_on_leaveplayer = function(fn) env.leave_cbs[#env.leave_cbs + 1] = fn end,
		register_on_shutdown = function(fn) env.shutdown_cbs[#env.shutdown_cbs + 1] = fn end,
		register_globalstep = function(fn) env.globalsteps[#env.globalsteps + 1] = fn end,
	}

	env.cm = {
		GROUND_Y = 0,
		on_clear = {},
		teleports = {},
		tiers = {},
		when_ready = function(fn) env.ready_cbs[#env.ready_cbs + 1] = fn end,
		window_open = function(n) return env.active_window[n] end,
		say = function(n, msg) env.says[#env.says + 1] = { name = n, msg = msg } end,
		sound = function(snd, n) env.sounds[#env.sounds + 1] = { sound = snd, name = n } end,
		show_title = function(pl, title, sub) env.titles[#env.titles + 1] = { name = pl:get_player_name(), title = title, sub = sub } end,
		progress = function(n) return { tier = env.cm.tiers[n] or 0 } end,
		teleport = function(n, dest)
			env.cm.teleports[#env.cm.teleports + 1] = { name = n, dest = dest }
			return true
		end,
		open_support = function(n)
			env.core.show_formspec(n, "crystalminer:support", "support_window")
		end,
		free_trapped_players = function(changed)
			env.free_trapped_calls[#env.free_trapped_calls + 1] = changed
		end,
	}

	function env.dispatch_fields(player_obj, formname, fields)
		for _, cb in ipairs(env.recv_cbs) do
			if cb(player_obj, formname, fields) then return true end
		end
		return false
	end

	B.bind(env.core, env.cm, env.storage)
	I.bind(env.core, env.cm, env.storage)
	return env
end

---------------------------------------------------------------------------- 1. Bragg's Law Exact Math

T.run("Bragg's Law exact math, impossible orders, Snap to Bragg peak, and Point Groups Quick Ref", function()
	-- NaCl (200) d = 2.82 A, Cu-Ka lambda = 1.54 A, n = 1 -> exact theta = asin(1.54 / 5.64) = 15.846 deg
	local ev = I.bragg_eval(2.82, 15.846, 1.54, 1)
	assert_near(ev.lhs, 2 * 2.82 * math.sin(math.rad(15.846)), 1e-9, "lhs exact")
	assert_near(ev.rhs, 1.54, 1e-9, "rhs exact")
	assert_near(ev.theta_exact, math.deg(math.asin(1.54 / (2 * 2.82))), 1e-9, "theta_exact")
	T.eq(ev.possible, true, "possible peak")
	T.eq(ev.match, true, "exact peak matches")

	-- Tolerance boundary +/- 0.12 A
	local d_val = 2.5
	local th_in = math.deg(math.asin((1.54 + 0.11) / (2 * d_val)))
	local th_out = math.deg(math.asin((1.54 + 0.13) / (2 * d_val)))
	T.eq(I.bragg_eval(d_val, th_in, 1.54, 1).match, true, "within 0.12 A tolerance matches")
	T.eq(I.bragg_eval(d_val, th_out, 1.54, 1).match, false, "outside 0.12 A tolerance does not match")

	-- Higher orders and all 3 X-ray tubes (Mo 0.71, Cu 1.54, Cr 2.29)
	T.eq(I.XRAY_BY_ID.mo.lambda, 0.71, "Mo-Ka 0.71 A")
	T.eq(I.XRAY_BY_ID.cu.lambda, 1.54, "Cu-Ka 1.54 A")
	T.eq(I.XRAY_BY_ID.cr.lambda, 2.29, "Cr-Ka 2.29 A")
	local ev_cr2 = I.bragg_eval(3.0, 49.76, 2.29, 2)
	assert_near(ev_cr2.theta_exact, math.deg(math.asin(4.58 / 6.0)), 1e-6, "Cr-Ka n=2 exact angle")
	T.eq(ev_cr2.match, true, "Cr-Ka n=2 matches")

	-- Impossible order: n * lambda > 2 * d (e.g., d=1.5, Cr-Ka=2.29, n=2 -> 4.58 > 3.0)
	local imp = I.bragg_eval(1.5, 45.0, 2.29, 2)
	T.eq(imp.theta_exact, nil, "impossible order returns nil theta_exact")
	T.eq(imp.possible, false, "possible is false")
	T.eq(imp.match, false, "impossible order never matches")

	-- R2-#12: Impossible order within +/-0.12 A path-difference tolerance (2d = 3.00 < n*lambda = 3.08,
	-- 2d*sin(85 deg) = 2.9886 -> delta = 0.0914 <= 0.12) MUST still report match = false and NEVER show
	-- CONSTRUCTIVE INTERFERENCE — BRAGG PEAK!
	local imp_close = I.bragg_eval(1.50, 85.0, 1.54, 2)
	T.eq(imp_close.theta_exact, nil, "near- grazing impossible reflection has nil theta_exact")
	T.eq(imp_close.possible, false, "near-grazing impossible reflection has possible = false")
	T.ok(imp_close.delta <= I.BRAGG_LIMITS.tol, "delta lies inside 0.12 A tolerance")
	T.eq(imp_close.match, false, "impossible reflection with delta <= 0.12 A still has match = false")
	local imp_fs = I.bragg_formspec({ tab = "lab", d = 1.50, theta = 85.0, source = "cu", n = 2, notice = "" })
	T.eq(imp_fs:find("CONSTRUCTIVE INTERFERENCE", 1, true), nil,
		"impossible reflection never displays CONSTRUCTIVE INTERFERENCE banner")
	T.ok(imp_fs:find("NO DIFFRACTION POSSIBLE", 1, true) ~= nil,
		"impossible reflection displays NO DIFFRACTION POSSIBLE banner")

	-- R2-#12: Rejected Snap to Bragg peak (both impossible n*lambda > 2d and out-of-range < 10 deg or > 80 deg)
	-- MUST return chime = false and NEVER display CONSTRUCTIVE INTERFERENCE — BRAGG PEAK!
	local st_low, act_low, chime_low = I.step_bragg(
		{ tab = "lab", d = 4.50, theta = 10.0, source = "cu", n = 1, notice = "" },
		{ snap = "Snap to Bragg peak" })
	T.eq(act_low, "update", "out-of-range low snap updates notice")
	T.eq(chime_low, false, "rejected < 10 deg snap suppresses chime")
	T.ok(st_low.notice:find("outside the 10°–80° goniometer range", 1, true) ~= nil,
		"out-of-range < 10 deg snap explains goniometer range")
	local fs_low = I.bragg_formspec(st_low)
	T.eq(fs_low:find("CONSTRUCTIVE INTERFERENCE", 1, true), nil,
		"rejected < 10 deg snap does not display green CONSTRUCTIVE INTERFERENCE banner")
	T.ok(fs_low:find("OUTSIDE GONIOMETER RANGE", 1, true) ~= nil,
		"rejected < 10 deg snap displays OUTSIDE GONIOMETER RANGE warning banner")

	local st_hi, _, chime_hi = I.step_bragg(
		{ tab = "lab", d = 2.30, theta = 80.0, source = "cr", n = 2, notice = "" }, -- asin(4.58/4.60) = 84.65 deg > 80 deg
		{ snap = "Snap to Bragg peak" })
	T.eq(chime_hi, false, "rejected > 80 deg snap suppresses chime")
	T.ok(st_hi.notice:find("outside the 10°–80° goniometer range", 1, true) ~= nil,
		"out-of-range > 80 deg snap explains goniometer range")

	local _, _, chime_imp = I.step_bragg(
		{ tab = "lab", d = 1.50, theta = 80.0, source = "cu", n = 2, notice = "" },
		{ snap = "Snap to Bragg peak" })
	T.eq(chime_imp, false, "impossible snap suppresses chime")

	-- Point Groups Quick Ref system counts: exactly 7 systems, 14 Bravais, 32 point groups
	T.eq(#I.POINT_GROUP_SYSTEMS, 7, "7 crystal systems")
	local sum_b, sum_pg = 0, 0
	for _, row in ipairs(I.POINT_GROUP_SYSTEMS) do
		sum_b = sum_b + row.bravais
		sum_pg = sum_pg + row.point_groups
	end
	T.eq(sum_b, 14, "14 Bravais lattices total")
	T.eq(sum_pg, 32, "32 point groups total")

	-- BUG-19: Trigonal crystal system uses EITHER primitive hexagonal (hP / P, e.g. quartz P3_1 2 1)
	-- or rhombohedral (hR / R, e.g. calcite R-3c), NOT exclusively R!
	local trig = nil
	for _, row in ipairs(I.POINT_GROUP_SYSTEMS) do
		if row.system == "Trigonal" then trig = row; break end
	end
	T.ok(trig ~= nil, "Trigonal system row present")
	T.ok(trig.centring ~= "R (rhombohedral)", "Trigonal centring does not claim exclusively R")
	T.ok(trig.centring:find("P", 1, true) ~= nil and trig.centring:find("R", 1, true) ~= nil,
		"Trigonal centring lists both rhombohedral R and shared hexagonal P")
	local latte = I.CAFE_BY_ID.trigonal_hexagonal_latte
	T.ok(latte ~= nil and latte.centring:find("R (trigonal) + P (hexagonal)", 1, true) == nil,
		"Cafe Latte does not assign P exclusively to hexagonal")
	T.ok(latte.centring:find("shared", 1, true) ~= nil or latte.note:find("quartz", 1, true) ~= nil,
		"Cafe Latte explains that trigonal quartz shares hexagonal P while calcite uses R")

	-- Bound UI test: Snap to Bragg peak triggers chime + switching to Quick Ref tab
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_bragg_lab("alice"), true, "open_bragg_lab")
	T.eq(env.shown[#env.shown].formname, I.FORMS.bragg, "bragg formname")
	local init_bragg_fs = env.shown[#env.shown].fs
	T.ok(init_bragg_fs:find("X-ray tube wavelength λ — Cu-Kα (1.54 Å):", 1, true) ~= nil,
		"Bragg Lab X-ray tube label uses em-dash and single parentheses")
	T.ok(init_bragg_fs:find("))", 1, true) == nil, "Bragg Lab has no double closing parentheses")
	local sounds_before = #env.sounds
	env.dispatch_fields(alice.obj, I.FORMS.bragg, { snap = "Snap to Bragg peak" })
	T.ok(#env.sounds > sounds_before and env.sounds[#env.sounds].sound == "crystalminer_right", "snap plays chime")
	T.ok(env.shown[#env.shown].fs:find("CONSTRUCTIVE INTERFERENCE", 1, true) ~= nil, "shows constructive banner")
	-- Bound UI check: out-of-range snap at d = 4.50 A, theta = 10 deg, Cu-Ka, n = 1 does NOT play chime
	for _ = 1, 8 do env.dispatch_fields(alice.obj, I.FORMS.bragg, { d_inc = "+ 0.25 Å" }) end -- 2.50 -> 4.50 A
	for _ = 1, 2 do env.dispatch_fields(alice.obj, I.FORMS.bragg, { th_dec5 = "-5°" }) end     -- 17.9 -> 10.0 deg
	local sounds_before_rej = #env.sounds
	env.dispatch_fields(alice.obj, I.FORMS.bragg, { snap = "Snap to Bragg peak" })
	T.eq(#env.sounds, sounds_before_rej, "bound UI plays zero chime when snap is out of goniometer range")
	T.eq(env.shown[#env.shown].fs:find("CONSTRUCTIVE INTERFERENCE", 1, true), nil,
		"bound UI suppresses CONSTRUCTIVE INTERFERENCE banner on rejected snap")
	env.dispatch_fields(alice.obj, I.FORMS.bragg, { tab_ref = "Point Groups Quick Ref" })
	local ref_fs = env.shown[#env.shown].fs
	T.ok(ref_fs:find("32 Point Groups", 1, true) ~= nil, "shows Quick Ref tab")
	T.ok(ref_fs:find("≠", 1, true) ~= nil and ref_fs:find("90°", 1, true) ~= nil,
		"Quick Ref tab uses typographic ≠ and ° symbols")
	T.eq(ref_fs:find("!=", 1, true), nil, "Quick Ref tab has zero programmer !=")
	T.eq(ref_fs:find(" deg", 1, true), nil, "Quick Ref tab has zero plain ' deg'")
end)

---------------------------------------------------------------------------- 2. Zero-Layer Reciprocal-Space (ZOLZ) Diffractometer

T.run("Observatory ZOLZ diffractometer exact symmetries (4-fold [001] hk0 cubic, Diamond d-glide absences, 6-fold Quartz hk.0 ZOLZ vs 3m 3D Laue, 10-fold SAED Quasicrystal)", function()
	T.eq(#I.LAUE_SAMPLES, 5, "5 diffractometer samples")

	local by_id = {}
	for _, s in ipairs(I.LAUE_SAMPLES) do
		local spots = I.laue_spots(s.id)
		T.ok(#spots >= 20, s.id .. " has rich spot count (" .. #spots .. ")")
		for _, sp in ipairs(spots) do
			T.ok(type(sp.u) == "number" and type(sp.v) == "number", s.id .. " numeric u,v")
			T.ok(sp.u * sp.u + sp.v * sp.v <= 1.0001, s.id .. " spot inside unit detector disc")
			T.ok(sp.u * sp.u + sp.v * sp.v > 1e-4, s.id .. " non-zero diffracted spot")
			T.ok(type(sp.intensity) == "number" and sp.intensity > 0 and sp.intensity <= 1.0, s.id .. " intensity in (0,1]")
			T.ok(type(sp.hkl_label) == "string" and #sp.hkl_label > 0, s.id .. " hkl_label present")
		end
		by_id[s.id] = spots
	end

	-- BUG-04: Cubic [001] ZOLZ (hk0) spots MUST lie strictly on the single reciprocal plane l == 0
	-- (ZERO l = 1 overlay!), with exact coordinates from cubic reciprocal basis a*=(1,0), b*=(0,1).
	local expected_fcc, expected_dia = {}, {}
	for h = -6, 6, 2 do
		for k = -6, 6, 2 do
			local r2 = h * h + k * k
			if r2 > 0 and r2 <= 40 then
				local lbl = string.format("(%d,%d,0)", h, k)
				expected_fcc[lbl] = { h = h, k = k, l = 0 }
				if (h + k) % 4 == 0 then
					expected_dia[lbl] = { h = h, k = k, l = 0 }
				end
			end
		end
	end
	local function check_cubic_zolz(id, expected_map, want_count)
		local spots = by_id[id]
		T.eq(#spots, want_count, id .. " exact [001] hk0 spot count")
		local scale = nil
		local seen = {}
		for _, sp in ipairs(spots) do
			T.eq(sp.l, 0, id .. " spot " .. sp.hkl_label .. " strictly on l=0 ZOLZ")
			T.ok(sp.h % 2 == 0 and sp.k % 2 == 0, id .. " spot " .. sp.hkl_label .. " has even h,k")
			local exp = expected_map[sp.hkl_label]
			T.ok(exp ~= nil, id .. " unexpected hk0 spot: " .. sp.hkl_label)
			seen[sp.hkl_label] = true
			local r_hkl = math.sqrt(sp.h * sp.h + sp.k * sp.k)
			local r_uv = math.sqrt(sp.u * sp.u + sp.v * sp.v)
			local s_here = r_hkl / r_uv
			scale = scale or s_here
			assert_near(sp.u, sp.h / scale, 1e-9, id .. " u == h/scale for " .. sp.hkl_label)
			assert_near(sp.v, sp.k / scale, 1e-9, id .. " v == k/scale for " .. sp.hkl_label)
		end
		for lbl in pairs(expected_map) do
			T.ok(seen[lbl], id .. " missing expected hk0 reflection " .. lbl)
		end
	end
	check_cubic_zolz("nacl", expected_fcc, 36)
	check_cubic_zolz("copper", expected_fcc, 36)
	check_cubic_zolz("diamond", expected_dia, 20)

	-- Exact rotational symmetries:
	for _, cid in ipairs({ "nacl", "copper", "diamond" }) do
		T.eq(is_n_fold_symmetric(by_id[cid], 4), true, cid .. " is exact 4-fold")
		T.eq(is_n_fold_symmetric(by_id[cid], 6), false, cid .. " is NOT 6-fold")
		T.eq(is_n_fold_symmetric(by_id[cid], 10), false, cid .. " is NOT 10-fold")
	end

	-- Quartz [0001] hk.0 ZOLZ (l = 0): exact reciprocal hexagonal basis a*=(1,0), b*=(1/2, sqrt(3)/2)
	-- yields 36 spots with exact 6-fold (6mm) slice symmetry via Friedel's law, while 3D [0001] Laue is 3m!
	T.eq(#by_id.quartz, 36, "quartz exact hk.0 ZOLZ spot count")
	local s3h = math.sqrt(3) / 2
	for _, sp in ipairs(by_id.quartz) do
		T.eq(sp.l, 0, "quartz spot strictly on l=0 hk.0 ZOLZ")
		T.eq(sp.i, -(sp.h + sp.k), "quartz Miller-Bravais i = -(h+k)")
		assert_near(sp.u, (sp.h + 0.5 * sp.k) / 3.3, 1e-9, "quartz u from hexagonal reciprocal basis")
		assert_near(sp.v, (sp.k * s3h) / 3.3, 1e-9, "quartz v from hexagonal reciprocal basis")
	end
	T.eq(is_n_fold_symmetric(by_id.quartz, 6), true, "quartz hk.0 ZOLZ is exact 6-fold")
	T.eq(is_n_fold_symmetric(by_id.quartz, 4), false, "quartz is NOT 4-fold")
	T.eq(is_n_fold_symmetric(by_id.quartz, 10), false, "quartz is NOT 10-fold")

	-- Al-Mn Quasicrystal 5-fold-axis SAED ZOLZ: exact 10-fold + exact golden ratio phi = (1+sqrt(5))/2 radial scaling!
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 10), true, "quasicrystal SAED ZOLZ is exact 10-fold")
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 4), false, "quasicrystal is NOT 4-fold")
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 6), false, "quasicrystal is NOT 6-fold")
	local ring_r = {}
	for _, sp in ipairs(by_id.quasicrystal) do
		ring_r[sp.ring] = math.sqrt(sp.u * sp.u + sp.v * sp.v)
	end
	local phi = (1 + math.sqrt(5)) / 2
	assert_near(ring_r["phi^-1"] / ring_r["phi^-2"], phi, 1e-9, "quasicrystal r2/r1 == phi")
	assert_near(ring_r["phi^0"] / ring_r["phi^-1"], phi, 1e-9, "quasicrystal r3/r2 == phi")

	-- Diamond (Fd-3m) hk0 d-glide systematic absences explicitly contrast with NaCl & Copper (Fm-3m):
	local function has_hkl(spots, target)
		for _, sp in ipairs(spots) do
			if sp.hkl_label == target then return true end
		end
		return false
	end
	T.eq(has_hkl(by_id.nacl, "(2,0,0)"), true, "NaCl has (2,0,0)")
	T.eq(has_hkl(by_id.copper, "(2,0,0)"), true, "Copper has (2,0,0)")
	T.eq(has_hkl(by_id.diamond, "(2,0,0)"), false, "Diamond extinguishes (2,0,0)")
	T.eq(has_hkl(by_id.nacl, "(4,2,0)"), true, "NaCl has (4,2,0)")
	T.eq(has_hkl(by_id.copper, "(4,2,0)"), true, "Copper has (4,2,0)")
	T.eq(has_hkl(by_id.diamond, "(4,2,0)"), false, "Diamond extinguishes (4,2,0)")
	T.eq(has_hkl(by_id.nacl, "(6,0,0)"), true, "NaCl has (6,0,0)")
	T.eq(has_hkl(by_id.diamond, "(6,0,0)"), false, "Diamond extinguishes (6,0,0)")
	T.eq(has_hkl(by_id.diamond, "(2,2,0)"), true, "Diamond keeps (2,2,0) (h+k=4)")
	T.eq(has_hkl(by_id.diamond, "(4,0,0)"), true, "Diamond keeps (4,0,0) (h+k=4)")
	T.eq(has_hkl(by_id.diamond, "(6,2,0)"), true, "Diamond keeps (6,2,0) (h+k=8)")
	T.eq(#by_id.nacl - #by_id.diamond, 16, "Diamond d-glide extinguishes 16 FCC hk0 spots")

	-- Scientific copy accuracy checks (BUG-04):
	local fs_q = I.diffractometer_formspec("quartz", false, 0)
	T.ok(fs_q:find("Virtual Laue Diffractometer", 1, true) == nil, "viewer not mislabeled as polychromatic Laue")
	T.ok(fs_q:find("Laue pattern to exact 6-fold", 1, true) == nil, "quartz does not claim 6-fold 3D Laue")
	T.ok(fs_q:find("3m", 1, true) ~= nil and fs_q:find("6mm", 1, true) ~= nil, "quartz contrasts 3D [0001] Laue 3m vs hk.0 ZOLZ 6mm")
	local fs_qc = I.diffractometer_formspec("quasicrystal", false, 0)
	T.ok(I.LAUE_BY_ID.quasicrystal.laue_class:find("10-fold axis", 1, true) == nil, "m-3-5 not mislabeled as having 10-fold axis")
	T.ok(fs_qc:find("-5", 1, true) ~= nil and fs_qc:find("5m", 1, true) ~= nil and fs_qc:find("SAED", 1, true) ~= nil,
		"quasicrystal distinguishes -5 rotoinversion / 5m 3D Laue vs 10mm SAED ZOLZ")
	local fs_dia = I.diffractometer_formspec("diamond", false, 0)
	T.ok(fs_dia:find("d-glide", 1, true) ~= nil and fs_dia:find("Wyckoff 8a", 1, true) ~= nil,
		"diamond distinguishes hk0 d-glide from 3D Wyckoff 8a basis extinction")

	-- R2-20: Verify Weiss zone law (h*u + k*v + l*w == 0) on every explicit (h,k,l) + [uvw] ZOLZ pairing
	-- in NaCl & Diamond notes, and verify magnitude bars on |F| = 4|f_Na - f_Cl|.
	do
		local function parse_zone3(zstr)
			local u, v, w = zstr:match("^(-?%d),?(-?%d),?(-?%d)$")
			return tonumber(u), tonumber(v), tonumber(w)
		end
		for _, sid in ipairs({ "nacl", "diamond" }) do
			local note = (sid == "nacl") and I.LAUE_BY_ID[sid].absent_note or I.LAUE_BY_ID[sid].friedel_note
			T.ok(note:find("(1,1,1)", 1, true) == nil, sid .. " ZOLZ note does not pair (1,1,1) with [110] ZOLZ")
			local h, k, l, zstr = note:match("%((-?%d+),(-?%d+),(-?%d+)%)%s+on%s+%[([%-0-9]+)%]%s+ZOLZ")
			T.ok(h ~= nil and zstr ~= nil, sid .. " names an explicit (h,k,l) plane on [uvw] ZOLZ")
			local u, v, w = parse_zone3(zstr)
			T.ok(u ~= nil and v ~= nil and w ~= nil, sid .. " parses 3-index cubic zone axis [" .. tostring(zstr) .. "]")
			T.eq(tonumber(h) * u + tonumber(k) * v + tonumber(l) * w, 0,
				sid .. " obeys Weiss zone law hu + kv + lw == 0 for (" .. h .. "," .. k .. "," .. l .. ") on [" .. zstr .. "]")
			T.eq(math.abs(tonumber(h)) % 2, 1, sid .. " h is odd")
			T.eq(math.abs(tonumber(k)) % 2, 1, sid .. " k is odd")
			T.eq(math.abs(tonumber(l)) % 2, 1, sid .. " l is odd")
			T.ok(note:find("{111}", 1, true) ~= nil, sid .. " cites {111} family notation")
		end
		local nacl_note = I.LAUE_BY_ID.nacl.absent_note
		T.ok(nacl_note:find("|F| = 4|f_Na - f_Cl|", 1, true) ~= nil,
			"NaCl note uses magnitude bars |F| = 4|f_Na - f_Cl|")
		T.ok(nacl_note:find("where F = 4|f_Na - f_Cl|", 1, true) == nil,
			"NaCl note does not equate signed F to 4|f_Na - f_Cl|")
	end

	-- Bound UI: sample switch & Fire X-Ray Beam play chime, render box[...] spots,
	-- and visually separate Fire X-Ray Beam on the left detector console from the 5 right-side sample buttons.
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_diffractometer("alice", "diamond"), true, "open_diffractometer")
	local diff_fs0 = env.shown[#env.shown].fs
	T.ok(diff_fs0:find("box[", 1, true) ~= nil, "detector spots rendered with box[]")
	local fb_x = tonumber(diff_fs0:match("button%[([0-9%.]+),[0-9%.]+;[0-9%.]+,[0-9%.]+;fire_beam;Fire X%-Ray Beam%]"))
	T.ok(fb_x ~= nil and fb_x < 8.0, "Fire X-Ray Beam button separated onto left detector camera bar")
	local before_snd = #env.sounds
	env.dispatch_fields(alice.obj, I.FORMS.diffractometer, { sample_quasicrystal = "x" })
	T.ok(#env.sounds > before_snd and env.sounds[#env.sounds].sound == "crystalminer_right", "beam chime played")
	T.ok(env.shown[#env.shown].fs:find("10-fold", 1, true) ~= nil, "displays 10-fold symmetry")
end)

---------------------------------------------------------------------------- 3. Cafe Lattice & Chair Sitting Physics

T.run("Cafe Lattice 14 Bravais espresso menu, 60s caffeine boost, sitting reconciliation & disconnect cleanup", function()
	T.eq(#I.CAFE_DRINKS, 6, "6 cafe drinks")
	local total_bravais = 0
	for _, d in ipairs(I.CAFE_DRINKS) do
		total_bravais = total_bravais + d.bravais_count
		T.ok(type(d.params) == "string" and #d.params > 5, d.id .. " lattice params")
	end
	T.eq(total_bravais, 14, "6 drinks span all 14 Bravais lattices")

	local env = make_mock_env()
	local alice = env.add_player("alice", { x = -80, y = 1, z = -12 })

	-- Order an espresso -> applies 1.45 speed & 1.18 jump + plays sound
	T.eq(env.cm.open_cafe_menu("alice"), true, "open_cafe_menu")
	env.dispatch_fields(alice.obj, I.FORMS.cafe, { order_fcc_flat_white = "x" })
	assert_near(alice.physics.speed, 1.45, 1e-6, "caffeine speed override")
	assert_near(alice.physics.jump, 1.18, 1e-6, "caffeine jump override")
	T.ok(env.shown[#env.shown].fs:find("Face-Centred Flat White", 1, true) ~= nil, "shows ordered drink")
	T.ok(env.shown[#env.shown].fs:find("60s", 1, true) ~= nil, "shows 60s boost notice")

	-- Seat reach check (#174 #11): sitting from > 4.0 blocks away is rejected cleanly.
	alice.obj:set_pos({ x = -80, y = 1, z = -20 }) -- 8.06 blocks from (-81, 1, -12)
	local says_far = #env.says
	local ok_far, mode_far = env.cm.sit_toggle({ x = -81, y = 1, z = -12 }, nil, alice.obj)
	T.eq(ok_far, false, "sit_toggle > 4.0 blocks away rejected")
	T.eq(mode_far, "too_far", "returns too_far reason")
	T.eq(env.cm.is_seated("alice"), false, "player remains unseated when too far")
	T.ok(#env.says > says_far and env.says[#env.says].msg == "Move closer to take a seat.",
		"clear reach hint shown when > 4.0 blocks away")
	alice.obj:set_pos({ x = -81, y = 1, z = -16.05 }) -- 4.05 blocks away (> 4.0)
	local ok_edge_far = env.cm.sit_toggle({ x = -81, y = 1, z = -12 }, nil, alice.obj)
	T.eq(ok_edge_far, false, "sit_toggle at 4.05 blocks rejected")
	alice.obj:set_pos({ x = -80, y = 1, z = -12 }) -- 1.0 block away (<= 4.0)

	-- Sit on a chair WHILE caffeinated -> sitting wins (speed=0, jump=0, eye_offset=-5.5)
	local chair_pos = { x = -81, y = 1, z = -12 }
	local ok_sit, mode = env.cm.sit_toggle(chair_pos, nil, alice.obj)
	T.eq(ok_sit, true, "sit_toggle succeeds")
	T.eq(mode, "sat", "player sat down")
	T.eq(env.cm.is_seated("alice"), true, "is_seated true")
	assert_near(alice.pos.y, 1.1, 1e-6, "positioned on cushion top")
	assert_near(alice.eye_offset.y, -5.5, 1e-6, "seated eye offset -5.5 (tenths of a node)")
	assert_near(alice.physics.speed, 0, 1e-6, "seated speed 0")
	assert_near(alice.physics.jump, 0, 1e-6, "seated jump 0")

	-- Stand up via Jump in globalstep -> restores active caffeine boost (1.45 / 1.18)!
	alice.control.jump = true
	env.globalsteps[1](0.2)
	alice.control.jump = false
	T.eq(env.cm.is_seated("alice"), false, "stood up on Jump")
	assert_near(alice.eye_offset.y, 0, 1e-6, "eye offset restored")
	assert_near(alice.physics.speed, 1.45, 1e-6, "caffeine boost preserved after standing")
	assert_near(alice.physics.jump, 1.18, 1e-6, "caffeine jump preserved after standing")

	-- 60 seconds later -> caffeine wears off cleanly back to 1.0 / 1.0
	env.now = env.now + 61
	env.fire_after_up_to(env.now)
	assert_near(alice.physics.speed, 1.0, 1e-6, "speed reverted after 60s")
	assert_near(alice.physics.jump, 1.0, 1e-6, "jump reverted after 60s")

	-- Sit again, test Sneak stand-up, then right-click stand-up, then teleport stand-up, then disconnect cleanup
	env.cm.sit_toggle(chair_pos, nil, alice.obj)
	alice.control.sneak = true
	env.globalsteps[1](0.2)
	alice.control.sneak = false
	T.eq(env.cm.is_seated("alice"), false, "stood up on Sneak")

	env.cm.sit_toggle(chair_pos, nil, alice.obj)
	local ok_up, up_mode = env.cm.sit_toggle(chair_pos, nil, alice.obj)
	T.eq(ok_up, true, "second right-click stands up")
	T.eq(up_mode, "stood", "stood mode")

	-- Teleport away while seated keeps new teleport position and unlocks physics
	env.cm.sit_toggle(chair_pos, nil, alice.obj)
	alice.obj:set_pos({ x = 76, y = 1, z = -16 })
	env.globalsteps[1](0.2)
	T.eq(env.cm.is_seated("alice"), false, "teleport stands up automatically")
	assert_near(alice.pos.x, 76, 1e-6, "teleported x preserved")
	assert_near(alice.physics.speed, 1.0, 1e-6, "physics unlocked after teleport")

	-- Disconnect while seated + caffeinated resets everything cleanly
	alice.obj:set_pos({ x = -80, y = 1, z = -12 })
	env.dispatch_fields(alice.obj, I.FORMS.cafe, { order_tetragonal_matcha = "x" })
	env.cm.sit_toggle(chair_pos, nil, alice.obj)
	for _, cb in ipairs(env.leave_cbs) do cb(alice.obj) end
	T.eq(env.cm.is_seated("alice"), false, "leaveplayer clears seated state")
	assert_near(alice.eye_offset.y, 0, 1e-6, "leaveplayer resets eye offset")
	assert_near(alice.physics.speed, 1.0, 1e-6, "leaveplayer resets speed")
	assert_near(alice.physics.jump, 1.0, 1e-6, "leaveplayer resets jump")

	-- R2-11: Seat-occupancy check blocks a second player on the same bench/chair (including rounded coords),
	-- permits adjacent seats, lets the occupant stand up, and frees seats on stand-up or disconnect.
	local bob = env.add_player("bob", { x = -80, y = 1, z = -11 })
	local ok_a, mode_a = env.cm.sit_toggle(chair_pos, nil, alice.obj)
	T.eq(ok_a, true, "alice sits on unoccupied chair")
	T.eq(mode_a, "sat", "alice sat mode")

	local says_before = #env.says
	local ok_b, mode_b = env.cm.sit_toggle(chair_pos, nil, bob.obj)
	T.eq(ok_b, false, "bob blocked from sitting on alice's occupied seat")
	T.eq(mode_b, "occupied", "occupied reason returned")
	T.eq(env.cm.is_seated("bob"), false, "bob remains unseated")
	T.eq(env.cm.is_seated("alice"), true, "alice remains seated")
	assert_near(bob.pos.x, -80, 1e-6, "bob x unchanged when rejected")
	assert_near(bob.pos.z, -11, 1e-6, "bob z unchanged when rejected")
	assert_near(bob.eye_offset.y, 0, 1e-6, "bob eye offset unchanged when rejected")
	assert_near(bob.physics.speed, 1.0, 1e-6, "bob speed unchanged when rejected")
	T.ok(#env.says > says_before and env.says[#env.says].name == "bob"
		and env.says[#env.says].msg:lower():find("already", 1, true) ~= nil,
		"bob receives clear occupied-seat chat notice")

	-- Fractional coordinates rounding to the same integer seat node are also rejected.
	local ok_b_frac, mode_b_frac = env.cm.sit_toggle({ x = -81.1, y = 1.0, z = -11.9 }, nil, bob.obj)
	T.eq(ok_b_frac, false, "rounded coordinates matching occupied seat are rejected")
	T.eq(mode_b_frac, "occupied", "rounded coordinates return occupied")

	-- Adjacent bench seat succeeds independently.
	local adj_pos = { x = -80, y = 1, z = -12 }
	local ok_adj, mode_adj = env.cm.sit_toggle(adj_pos, nil, bob.obj)
	T.eq(ok_adj, true, "bob can sit on adjacent bench node")
	T.eq(mode_adj, "sat", "bob sat on adjacent bench")
	T.eq(env.cm.is_seated("bob"), true, "bob is seated on adjacent bench")

	-- Occupant can still stand up freely by right-clicking her seat; bob stays seated.
	local ok_stand_a, mode_stand_a = env.cm.sit_toggle(chair_pos, nil, alice.obj)
	T.eq(ok_stand_a, true, "occupant alice stands up freely")
	T.eq(mode_stand_a, "stood", "alice stood mode")
	T.eq(env.cm.is_seated("alice"), false, "alice no longer seated")
	T.eq(env.cm.is_seated("bob"), true, "bob stays seated when alice stands")

	-- Disconnect frees bob's seat so alice can immediately sit there.
	for _, cb in ipairs(env.leave_cbs) do cb(bob.obj) end
	T.eq(env.cm.is_seated("bob"), false, "bob disconnect frees seat")
	local ok_reuse, mode_reuse = env.cm.sit_toggle(adj_pos, nil, alice.obj)
	T.eq(ok_reuse, true, "alice sits in seat freed by bob's disconnect")
	T.eq(mode_reuse, "sat", "alice sat in freed seat")

	-- Stale offline occupant without leaveplayer does not permanently lock the seat.
	env.players.alice = nil
	local ok_stale, mode_stale = env.cm.sit_toggle(adj_pos, nil, bob.obj)
	T.eq(ok_stale, true, "bob can take seat left by stale offline occupant")
	T.eq(mode_stale, "sat", "bob sat after stale occupant purge")
	T.eq(env.cm.is_seated("alice"), false, "stale offline occupant purged")
	env.cm.sit_toggle(adj_pos, nil, bob.obj)

	-- R2-#2: Verify ZERO per-player table entries remain across all bound closure tables after disconnect
	-- (specifically zero caffeine_seq[name] leak even for players who never visit Café Lattice or who reconnect!),
	-- and verify monotonic next_caffeine_seq protects reconnected sessions from stale 60s timer cancellation.
	local charlie = env.add_player("charlie", { x = 0, y = 1, z = -44 }) -- never orders coffee
	for _, cb in ipairs(env.leave_cbs) do
		cb(bob.obj)
		cb(charlie.obj)
	end
	local leave_fn = env.leave_cbs[#env.leave_cbs]
	local checked_tables = 0
	for uv_idx = 1, 40 do
		local uv_name, uv_val = debug.getupvalue(leave_fn, uv_idx)
		if not uv_name then break end
		T.ok(uv_name ~= "caffeine_seq", "per-player caffeine_seq table completely eliminated")
		if type(uv_val) == "table" and uv_name ~= "I" and uv_name ~= "state_box" and uv_name ~= "cm_table" and uv_name ~= "engine_core" then
			checked_tables = checked_tables + 1
			T.eq(next(uv_val), nil, "zero leaked per-player entries in " .. uv_name .. " after disconnect")
		end
	end
	T.ok(checked_tables >= 12, "verified zero leak across >= 12 per-player state tables (" .. checked_tables .. ")")

	-- Reconnect within 60s: Session 1's 60s timer must NOT cancel Session 2's fresh caffeine boost.
	local dana1 = env.add_player("dana", { x = -80, y = 1, z = -12 })
	env.cm.open_cafe_menu("dana")
	env.dispatch_fields(dana1.obj, I.FORMS.cafe, { order_triclinic_cortado = "x" })
	assert_near(dana1.physics.speed, 1.45, 1e-6, "Session 1 caffeine active")
	env.now = env.now + 20
	for _, cb in ipairs(env.leave_cbs) do cb(dana1.obj) end
	env.players.dana = nil
	env.now = env.now + 5
	local dana2 = env.add_player("dana", { x = -80, y = 1, z = -12 })
	env.cm.open_cafe_menu("dana")
	env.dispatch_fields(dana2.obj, I.FORMS.cafe, { order_monoclinic_macchiato = "x" })
	assert_near(dana2.physics.speed, 1.45, 1e-6, "Session 2 caffeine active")
	-- Fire Session 1's timer at t0 + 60s (before Session 2's timer at t0 + 85s):
	env.now = env.now + 40
	env.fire_after_up_to(env.now)
	assert_near(dana2.physics.speed, 1.45, 1e-6, "Session 1 stale timer did NOT cancel Session 2 boost")
	-- Advance past Session 2's 60s timer:
	env.now = env.now + 25
	env.fire_after_up_to(env.now)
	assert_near(dana2.physics.speed, 1.0, 1e-6, "Session 2 boost expires cleanly at its own 60s deadline")
end)

---------------------------------------------------------------------------- 4. Mineral Specimens & Unit Cell Shop

T.run("11 curated Mineral & Mineraloid Specimens (Gypsum 2/m, Olivine mmm, Amber amorphous) & 4 palette kits preserving slots 18-32", function()
	T.eq(#I.SPECIMENS, 11, "11 curated mineral & mineraloid specimens")
	local expected_pg = {
		fluorite = "m-3m", pyrite = "m-3", halite = "m-3m", quartz = "32",
		calcite = "-3m", dolomite = "-3", emerald = "6/mmm", chalcopyrite = "-42m",
		gypsum = "2/m", olivine = "mmm", amber = "None (amorphous)",
	}
	for id, pg in pairs(expected_pg) do
		local sp = I.SPECIMEN_BY_ID[id]
		T.ok(sp ~= nil, "specimen exists: " .. id)
		T.eq(sp.point_group, pg, id .. " point group")
		T.ok(#sp.formula > 0 and #sp.cleavage > 0 and #sp.mohs > 0, id .. " fields populated")
	end
	-- R2-#14 & #15: Dedicated ITA-exact gypsum (C2/c, 2/m), olivine (Pnma, mmm), and amorphous amber cards!
	local gyp = I.resolve_specimen("gypsum")
	T.eq(gyp.id, "gypsum", "gypsum resolves to dedicated card")
	T.eq(gyp.system, "Monoclinic", "gypsum Monoclinic")
	T.eq(gyp.point_group, "2/m", "gypsum point group 2/m")
	T.eq(gyp.space_group, "C2/c", "gypsum space group C2/c")
	T.eq(gyp.mohs, "2", "gypsum Mohs 2")
	T.ok(gyp.cleavage:find("{010}", 1, true) ~= nil and gyp.note:find("ITA #15", 1, true) ~= nil,
		"gypsum cites {010} cleavage and ITA #15")

	local oli = I.resolve_specimen("olivine")
	T.eq(oli.id, "olivine", "olivine resolves to dedicated card")
	T.eq(oli.system, "Orthorhombic", "olivine Orthorhombic")
	T.eq(oli.point_group, "mmm", "olivine point group mmm")
	T.eq(oli.space_group, "Pnma", "olivine space group Pnma")
	T.eq(oli.mohs, "6.5 - 7", "olivine Mohs 6.5 - 7")
	T.ok(oli.cleavage:find("conchoidal", 1, true) ~= nil and oli.note:find("ITA #62", 1, true) ~= nil,
		"olivine cites conchoidal fracture and ITA #62")

	local amb = I.resolve_specimen("amber")
	T.eq(amb.id, "amber", "amber resolves directly to amber mineraloid card (NOT pyrite!)")
	T.eq(I.SPECIMEN_ALIASES.amber, nil, "wrong amber = 'pyrite' alias removed")
	T.eq(amb.system, "Amorphous (mineraloid)", "amber system is Amorphous (mineraloid)")
	T.eq(amb.point_group, "None (amorphous)", "amber point group is None (amorphous)")
	T.ok(amb.space_group:find("None", 1, true) ~= nil and amb.space_group:find("non-crystalline", 1, true) ~= nil,
		"amber space group clearly states None / non-crystalline")
	T.eq(amb.mohs, "2 - 2.5", "amber Mohs 2 - 2.5")
	T.ok(amb.note:lower():find("mineraloid", 1, true) ~= nil and amb.note:lower():find("unit cell", 1, true) ~= nil,
		"amber note explains mineraloid lacks crystal lattice / unit cell")

	T.eq(I.resolve_specimen("amethyst").id, "quartz", "amethyst alias resolves cleanly")
	-- BUG-37: Calcite & Dolomite cleavage cards state structural {10-14} alongside morphological {10-11}.
	T.ok(I.SPECIMEN_BY_ID.calcite.cleavage:find("{10-14} (morphological {10-11})", 1, true) ~= nil,
		"specimen calcite cleavage cites {10-14} (morphological {10-11})")
	T.ok(I.SPECIMEN_BY_ID.dolomite.cleavage:find("{10-14} (morphological {10-11})", 1, true) ~= nil,
		"specimen dolomite cleavage cites {10-14} (morphological {10-11})")
	-- BUG-21: Specimen dolomite note references R-3c c-glide planes.
	T.ok(I.SPECIMEN_BY_ID.dolomite.note:find("c-glide", 1, true) ~= nil,
		"specimen dolomite note explains R-3c c-glide breaking")

	-- 4 palettes using ONLY registered crystalminer:<colour> / glass blocks
	local valid_build = {}
	for _, b in ipairs(I.ALL_BUILD_BLOCKS) do valid_build["crystalminer:" .. b .. " 99"] = true end
	T.eq(#I.PALETTES, 4, "4 building palette kits")
	for _, pal in ipairs(I.PALETTES) do
		T.eq(#pal.blocks, 8, pal.id .. " has 8 hotbar blocks")
		local inv_list = I.build_palette_inventory(pal.id)
		T.eq(#inv_list, 32, pal.id .. " produces 32-slot list")
		local seen = {}
		for idx = 1, 17 do
			T.ok(valid_build[inv_list[idx]], pal.id .. " slot " .. idx .. " is valid registered block: " .. tostring(inv_list[idx]))
			T.ok(not seen[inv_list[idx]], pal.id .. " no duplicate block " .. tostring(inv_list[idx]))
			seen[inv_list[idx]] = true
		end
	end

	-- Unit Cell Shop keeps pal_top = 2.52 constant across empty notice and equipped notice (zero layout jump)
	local shop_plain = I.unit_cell_shop_formspec("classic_rainbow", "")
	local shop_eq = I.unit_cell_shop_formspec("gemstone_vault", "Equipped!")
	T.ok(shop_plain:find("box[0.35,2.52;15.30,3.56;", 1, true) ~= nil
		and shop_eq:find("box[0.35,2.52;15.30,3.56;", 1, true) ~= nil,
		"Unit Cell Shop keeps pal_top = 2.52 constant so cards never jump")

	-- Bound UI test & R2-#10: selecting Gemstone Vault updates slots 1..17 while preserving
	-- non-buildable stacks (both string itemstrings and ItemStack objects) in slots 18..32!
	local env = make_mock_env()
	local alice = env.add_player("alice")
	local mock_itemstack = {
		is_empty = function() return false end,
		get_name = function() return "admin:inspector_tool" end,
		to_string = function() return "admin:inspector_tool 1 0 \"meta\"" end,
	}
	local pre_inv = {}
	for i = 1, 32 do pre_inv[i] = "" end
	pre_inv[18] = "custom:pocket_goniometer 1"
	pre_inv[20] = "crystalminer:red 42" -- duplicate buildable block should NOT linger as duplicate
	pre_inv[25] = "default:pick_diamond 1"
	pre_inv[32] = mock_itemstack
	alice.obj:get_inventory():set_list("main", pre_inv)

	T.eq(env.cm.open_unit_cell_shop("alice"), true, "open_unit_cell_shop")
	env.dispatch_fields(alice.obj, I.FORMS.shop, { pal_gemstone_vault = "x" })
	local main = alice.inv_list.main
	T.eq(main[1], "crystalminer:purple 99", "slot 1 amethyst purple")
	T.eq(main[8], "crystalminer:glass 99", "slot 8 crystal glass")
	T.eq(#main, 32, "full 32-slot inventory set")
	T.eq(main[18], "custom:pocket_goniometer 1", "non-buildable stack in slot 18 preserved")
	T.eq(main[20], "", "duplicate buildable block in slot 20 cleared cleanly")
	T.eq(main[25], "default:pick_diamond 1", "non-buildable stack in slot 25 preserved")
	T.eq(main[32], mock_itemstack, "ItemStack object in slot 32 preserved")
end)

---------------------------------------------------------------------------- 5. 2-Fold Hedge Maze Timer

T.run("2-Fold Hedge Maze timed run, personal best persistence, and 180-degree shortcut dialog", function()
	local env = make_mock_env()
	env.add_player("alice")

	-- Finishing without starting fails gracefully
	local ok_none = env.cm.finish_maze_run("alice")
	T.eq(ok_none, false, "finish without active run returns false")

	-- First run: 18.5s -> sets personal best
	local ok_start = env.cm.start_maze_run("alice")
	T.eq(ok_start, true, "start_maze_run succeeds")
	env.now = env.now + 18.5
	local ok1, elapsed1, best1, new1 = env.cm.finish_maze_run("alice")
	T.eq(ok1, true, "first finish succeeds")
	assert_near(elapsed1, 18.5, 1e-4, "elapsed 18.5s")
	assert_near(best1, 18.5, 1e-4, "best 18.5s")
	T.eq(new1, true, "first run is new best")
	T.eq(env.shown[#env.shown].formname, I.FORMS.maze_finish, "opens maze_finish dialog")
	local maze_fs = env.shown[#env.shown].fs
	T.ok(maze_fs:find("180", 1, true) ~= nil, "explains 180-degree symmetry shortcut")
	-- BUG-20: 180-degree proper rotation (point group 2) preserves handedness — NEVER a mirror-image!
	T.ok(maze_fs:find("mirror-image", 1, true) == nil, "2-fold maze modal never calls 180-deg rotation a mirror-image")
	T.ok(maze_fs:find("turn your turns by 180 degrees", 1, true) == nil, "2-fold maze modal avoids broken 'turn your turns' phrasing")
	T.ok(maze_fs:find("left turns stay left turns", 1, true) ~= nil or maze_fs:find("left/right turns", 1, true) ~= nil,
		"2-fold maze modal explains that proper 180-deg rotation preserves left/right handedness")
	T.ok(tonumber(env.store["maze_best:alice"]) ~= nil, "persisted in mod_storage")

	-- Second run (slower: 25.0s) -> keeps 18.5s best
	env.cm.start_maze_run("alice")
	env.now = env.now + 25.0
	local ok2, elapsed2, best2, new2 = env.cm.finish_maze_run("alice")
	T.eq(ok2, true, "second finish succeeds")
	assert_near(elapsed2, 25.0, 1e-4, "elapsed 25.0s")
	assert_near(best2, 18.5, 1e-4, "best remains 18.5s")
	T.eq(new2, false, "slower run is not new best")

	-- Third run (faster: 12.25s) -> updates personal best
	env.cm.start_maze_run("alice")
	env.now = env.now + 12.25
	local ok3, elapsed3, best3, new3 = env.cm.finish_maze_run("alice")
	T.eq(ok3, true, "third finish succeeds")
	assert_near(elapsed3, 12.25, 1e-4, "elapsed 12.25s")
	assert_near(best3, 12.25, 1e-4, "best updated to 12.25s")
	T.eq(new3, true, "faster run sets new best")
	assert_near(env.cm.maze_best_time("alice"), 12.25, 1e-3, "maze_best_time reads persisted value")

	-- Anti-cheat & 180-degree symmetry reinforcement (#174 #2):
	-- Starting from outer North beacon (-99, 2, 42) leaves player position untouched;
	-- starting from central courtyard (|x + 101| <= 5 and |z - 25| <= 5) or clicking restart_maze
	-- teleports player to alternating South (-101, 1, 7) yaw 0 and North (-101, 1, 43) yaw pi gates!
	local alice_p = env.players.alice
	alice_p.obj:set_pos({ x = -99, y = 2, z = 42 })
	alice_p.obj:set_look_horizontal(1.23)
	env.cm.start_maze_run("alice")
	T.eq(alice_p.pos.x, -99, "outer beacon start preserves x")
	T.eq(alice_p.pos.y, 2, "outer beacon start preserves y")
	T.eq(alice_p.pos.z, 42, "outer beacon start preserves z")
	assert_near(alice_p.yaw, 1.23, 1e-9, "outer beacon start preserves yaw")

	-- Tessa courtyard start at (-99, 1, 25) -> 1st teleport goes to South gate (-101, 1, 7), yaw 0
	alice_p.obj:set_pos({ x = -99, y = 1, z = 25 })
	env.cm.start_maze_run("alice")
	T.eq(alice_p.pos.x, -101, "courtyard start #1 teleports x to -101")
	T.eq(alice_p.pos.y, 1, "courtyard start #1 teleports y to 1")
	T.eq(alice_p.pos.z, 7, "courtyard start #1 teleports z to South gate 7")
	assert_near(alice_p.yaw, 0, 1e-9, "South gate faces North (yaw 0)")

	-- Clicking restart_maze on maze_finish modal -> 2nd teleport alternates to North gate (-101, 1, 43), yaw pi
	alice_p.obj:set_pos({ x = -101, y = 1, z = 25 })
	env.now = env.now + 20.0
	env.cm.finish_maze_run("alice")
	env.dispatch_fields(alice_p.obj, I.FORMS.maze_finish, { restart_maze = "Start Another Timed Run" })
	T.eq(env.active_window.alice, nil, "restart_maze closes maze_finish modal")
	T.eq(alice_p.pos.x, -101, "restart_maze #2 teleports x to -101")
	T.eq(alice_p.pos.y, 1, "restart_maze #2 teleports y to 1")
	T.eq(alice_p.pos.z, 43, "restart_maze #2 teleports z to North gate 43")
	assert_near(alice_p.yaw, math.pi, 1e-9, "North gate faces South (yaw pi)")

	-- Another courtyard start alternates back to South gate (-101, 1, 7), yaw 0
	alice_p.obj:set_pos({ x = -105, y = 1, z = 29 }) -- boundary |x+101|=4<=5, |z-25|=4<=5
	env.cm.start_maze_run("alice")
	T.eq(alice_p.pos.z, 7, "courtyard start #3 alternates back to South gate 7")
	assert_near(alice_p.yaw, 0, 1e-9, "South gate faces North again")
end)

---------------------------------------------------------------------------- 6. Symmetry Amphitheatre 3D Stage Demos

T.run("Amphitheatre 6 live 3D stage demos: exact symmetry, zero stage collisions, and clean auto-clear", function()
	T.eq(#I.STAGE_DEMOS, 6, "6 stage demos")
	local expected_ids = { "translation", "rotation4", "mirror", "inversion", "roto_bar4", "screw_41" }

	for _, id in ipairs(expected_ids) do
		local plan = I.stage_demo_steps(id, 0)
		T.eq(plan.demo.id, id, "demo id " .. id)
		T.ok(#plan.steps >= 3, id .. " has >= 3 steps")
		local all_blocks = {}
		for _, step in ipairs(plan.steps) do
			T.ok(#step.blocks >= 1, id .. " step places blocks")
			for _, b in ipairs(step.blocks) do
				-- Strictly clear of Prof. Symmetry (-96,2..3,60), lectern (-96,2,62), console (-93,2,60), chalkboard (z=56)
				T.ok(b.y >= 4 and b.y <= 9, id .. " floats cleanly at y=" .. b.y)
				T.ok(b.z >= 57 and b.z <= 61, id .. " stays inside z=57..61 (got " .. b.z .. ")")
				T.ok(b.x >= -100 and b.x <= -92, id .. " stays inside x=-100..-92 (got " .. b.x .. ")")
				all_blocks[(2 * b.x + 1) .. "," .. (2 * b.y + 1) .. "," .. (2 * b.z + 1)] = "a"
			end
		end
		-- Verify exact point-group symmetry of completed geometric sculptures (ignoring distinct step colours):
		if id == "rotation4" then
			-- R2-#11: Step 1 seed MUST itself be a genuinely 3D-chiral helical tetracube (PG = 2, order 2,
			-- zero mirrors/inversions — NOT achiral 3m!), while its 4-step orbit has exact PG = 4!
			local seed_nodes = {}
			for _, b in ipairs(plan.steps[1].blocks) do
				seed_nodes[(2 * b.x + 1) .. "," .. (2 * b.y + 1) .. "," .. (2 * b.z + 1)] = "a"
			end
			local seed_grp, seed_entry = S.detect(seed_nodes)
			T.eq(seed_entry and seed_entry.symbol, "2", "rotation4 Step 1 seed is genuinely chiral PG = 2")
			T.eq(#seed_grp.ops, 2, "rotation4 Step 1 seed has order 2 (zero mirrors or inversions)")
			local orb_grp, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "4", "rotation4 4-step orbit has exact point group 4")
			T.eq(#orb_grp.ops, 4, "rotation4 4-step orbit has order 4")
		elseif id == "roto_bar4" then
			local _, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "-4", "roto_bar4 cluster has exact point group -4")
			-- Independently derive -4 = I o R_90 from rotation4's +90 deg world turn (-z, y, x)
			-- composed with spatial inversion (-x, -y, -z) => (z, -y, -x), matching symmetry.lua.
			local o = I.STAGE_ORIGIN
			local r4_s1 = I.stage_demo_steps("rotation4", 0).steps[1].blocks[1]
			local r4_s2 = I.stage_demo_steps("rotation4", 0).steps[2].blocks[1]
			-- Confirm rotation4 Step 2 rotates (+1,0,0) -> (0,0,+1) anticlockwise seen from above.
			T.eq(r4_s1.x - o.x, 1); T.eq(r4_s1.z - o.z, 0)
			T.eq(r4_s2.x - o.x, 0); T.eq(r4_s2.z - o.z, 1)
			-- Compose that +90 deg turn with inversion (-1) on every seed block of roto_bar4 Step 1.
			local bar4_world = S.conjugate(S.parse("y,-x,-z"), S.CRYSTAL_TO_WORLD)
			for idx, b1 in ipairs(plan.steps[1].blocks) do
				local dx, dy, dz = b1.x - o.x, b1.y - o.y, b1.z - o.z
				-- Step 2: I(R_90(dx, dy, dz)) = I(-dz, dy, dx) = (dz, -dy, -dx) == bar4_world(dx, dy, dz)
				local w2 = S.apply_linear(bar4_world, { dx, dy, dz })
				local b2 = plan.steps[2].blocks[idx]
				T.eq(b2.x - o.x, dz, "roto_bar4 Step 2 x == +dz (I o R_90)")
				T.eq(b2.y - o.y, -dy, "roto_bar4 Step 2 y == -dy (I o R_90)")
				T.eq(b2.z - o.z, -dx, "roto_bar4 Step 2 z == -dx (I o R_90)")
				T.eq(b2.x - o.x, w2[1], "roto_bar4 Step 2 matches symmetry.lua -4 x")
				T.eq(b2.y - o.y, w2[2], "roto_bar4 Step 2 matches symmetry.lua -4 y")
				T.eq(b2.z - o.z, w2[3], "roto_bar4 Step 2 matches symmetry.lua -4 z")
				-- Step 3: (-4)^2 = (-dx, dy, -dz)
				local b3 = plan.steps[3].blocks[idx]
				T.eq(b3.x - o.x, -dx, "roto_bar4 Step 3 x == -dx")
				T.eq(b3.y - o.y, dy, "roto_bar4 Step 3 y == +dy")
				T.eq(b3.z - o.z, -dz, "roto_bar4 Step 3 z == -dz")
				-- Step 4: (-4)^3 = I(R_270(dx, dy, dz)) = (-dz, -dy, dx)
				local b4 = plan.steps[4].blocks[idx]
				T.eq(b4.x - o.x, -dz, "roto_bar4 Step 4 x == -dz (I o R_270)")
				T.eq(b4.y - o.y, -dy, "roto_bar4 Step 4 y == -dy (I o R_270)")
				T.eq(b4.z - o.z, dx, "roto_bar4 Step 4 z == +dx (I o R_270)")
			end
			T.ok(plan.demo.summary:find("(z, -y, -x)", 1, true) ~= nil, "roto_bar4 summary states (z, -y, -x)")
			T.ok(plan.steps[2].label:find("(z,-y,-x)", 1, true) ~= nil, "roto_bar4 Step 2 label states (z,-y,-x)")
			T.ok(plan.steps[4].label:find("(-z,-y,x)", 1, true) ~= nil, "roto_bar4 Step 4 label states (-z,-y,x)")
		elseif id == "inversion" then
			local _, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "-1", "inversion cluster has exact point group -1")
		elseif id == "mirror" then
			local _, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "m", "mirror cluster has exact point group m")
		elseif id == "screw_41" then
			-- Step 1 (y=4) and Step 5 (y=8) have identical (x, z) shifted by +4 in Y (full pitch)
			local s1, s5 = plan.steps[1].blocks[1], plan.steps[5].blocks[1]
			T.eq(s5.x, s1.x, "screw_41 completes full turn in x")
			T.eq(s5.z, s1.z, "screw_41 completes full turn in z")
			T.eq(s5.y - s1.y, 4, "screw_41 rises +4 full pitch in 4 quarter-turns")
		end
	end

	-- Bound lifecycle test: places blocks via core.after, never overwrites non-air, clears cleanly back to air
	local env = make_mock_env()
	local alice = env.add_player("alice")
	-- Place a permanent sentinel block at Prof. Symmetry's spot to prove it is never touched
	env.core.set_node({ x = -96, y = 2, z = 60 }, { name = "crystalminer:marble" })
	T.eq(env.cm.open_stage_demo("alice"), true, "open_stage_demo")
	T.ok(env.shown[#env.shown].fs:find("box[0.35,1.68;14.70,0.68;", 1, true) ~= nil,
		"idle stage_demo modal renders calm default prompt banner at y=1.68")
	local closed_before_demo = #env.closed
	env.dispatch_fields(alice.obj, I.FORMS.stage, { demo_roto_bar4 = "x" })
	T.ok(#env.closed > closed_before_demo and env.closed[#env.closed].formname == I.FORMS.stage,
		"clicking demo_* closes stage_demo modal so 3D stage animation is visible")
	T.eq(env.active_window.alice, nil, "stage_demo active window cleared on demo_* click")
	-- Step 1 already placed synchronously at t = 0
	local step1_count = 0
	for k, n in pairs(env.nodes) do
		if k ~= "-96,2,60" and n.name ~= "air" then step1_count = step1_count + 1 end
	end
	T.eq(step1_count, 4, "Step 1 executes synchronously at t=0 when demo_* is clicked")

	-- Advance through all 4 steps (0s, 0.9s, 1.8s, 2.7s), before auto-clear (4*0.9 + 4.5 = 8.1s)
	env.fire_after_up_to(env.now + 3.0)
	local placed_count = 0
	for k, n in pairs(env.nodes) do
		if k ~= "-96,2,60" and n.name ~= "air" then placed_count = placed_count + 1 end
	end
	T.eq(placed_count, 16, "roto_bar4 placed all 16 blocks")
	T.eq(env.core.get_node({ x = -96, y = 2, z = 60 }).name, "crystalminer:marble", "stage floor untouched")

	-- Advance past auto-clear -> all 16 demo blocks return to air
	env.fire_after_up_to(env.now + 10.0)
	local leftover = 0
	for k, n in pairs(env.nodes) do
		if k ~= "-96,2,60" and n.name ~= "air" then leftover = leftover + 1 end
	end
	T.eq(leftover, 0, "stage cleared cleanly back to air")

	-- BUG-12: register_on_shutdown cleans mid-demo blocks + calls load_area; when_ready sweeps stale orphaned demo nodes
	-- while strictly preserving permanent stage console crystal (-93, 4, 60) crystalminer:crystal_cyan.
	T.ok(#env.shutdown_cbs >= 1, "register_on_shutdown registered for stage demo cleanup")
	T.ok(#env.ready_cbs >= 1, "when_ready startup sweep registered for stale stage demo nodes")
	env.load_area_calls = {}
	env.core.set_node({ x = -93, y = 4, z = 60 }, { name = "crystalminer:crystal_cyan" })
	env.dispatch_fields(alice.obj, I.FORMS.stage, { demo_screw_41 = "x" })
	env.fire_after_up_to(env.now + 4.0) -- mid-demo before auto-clear
	T.ok(#env.load_area_calls >= 1, "run_stage_demo loads stage area before placing")
	local mid_demo = 0
	for k, n in pairs(env.nodes) do
		if k ~= "-96,2,60" and k ~= "-93,4,60" and n.name ~= "air" then mid_demo = mid_demo + 1 end
	end
	T.eq(mid_demo, 10, "screw_41 placed 10 blocks mid-demo")
	local loads_before_sd = #env.load_area_calls
	for _, cb in ipairs(env.shutdown_cbs) do cb() end
	T.ok(#env.load_area_calls > loads_before_sd, "shutdown cleanup calls load_area before clearing")
	local stranded = 0
	for k, n in pairs(env.nodes) do
		if k ~= "-96,2,60" and k ~= "-93,4,60" and n.name ~= "air" then stranded = stranded + 1 end
	end
	T.eq(stranded, 0, "shutdown leaves 0 stranded demo nodes")
	T.eq(env.core.get_node({ x = -93, y = 4, z = 60 }).name, "crystalminer:crystal_cyan", "permanent console crystal preserved on shutdown")

	-- Simulate a hard crash leaving untracked demo blocks on the stage across server restart.
	env.core.set_node({ x = -96, y = 6, z = 59 }, { name = "crystalminer:white" })
	env.core.set_node({ x = -95, y = 7, z = 59 }, { name = "crystalminer:red" })
	env.core.set_node({ x = -97, y = 5, z = 58 }, { name = "crystalminer:glass" })
	local loads_before_ready = #env.load_area_calls
	for _, cb in ipairs(env.ready_cbs) do cb() end
	T.ok(#env.load_area_calls > loads_before_ready, "startup sweep calls load_area")
	T.eq(env.core.get_node({ x = -96, y = 6, z = 59 }).name, "air", "startup sweep cleared orphaned white block")
	T.eq(env.core.get_node({ x = -95, y = 7, z = 59 }).name, "air", "startup sweep cleared orphaned red block")
	T.eq(env.core.get_node({ x = -97, y = 5, z = 58 }).name, "air", "startup sweep cleared orphaned glass block")
	T.eq(env.core.get_node({ x = -93, y = 4, z = 60 }).name, "crystalminer:crystal_cyan", "startup sweep preserved console crystal")

	-- R2-#8: run_stage_demo calls cm.free_trapped_players(step_changed) on every step AND broadcasts
	-- step captions + sound cues + auto-clear caption to connected players within 25m of STAGE_ORIGIN
	-- (-96, 6, 59), excluding players > 25m away.
	local env_aud = make_mock_env()
	local init_p = env_aud.add_player("initiator", { x = -93, y = 2, z = 60 })  -- ~5.1m from (-96,6,59) <= 25m
	env_aud.add_player("spectator", { x = -96, y = 2, z = 72 })                 -- ~13.6m from (-96,6,59) <= 25m
	env_aud.add_player("back_row", { x = -96, y = 6, z = 84 })                  -- exact 25.0m <= 25m
	env_aud.add_player("foyer_far", { x = 0, y = 1, z = -44 })                  -- ~141m > 25m
	env_aud.cm.open_stage_demo("initiator")
	env_aud.dispatch_fields(init_p.obj, I.FORMS.stage, { demo_rotation4 = "x" })
	T.eq(#env_aud.free_trapped_calls, 1, "free_trapped_players called immediately on Step 1")
	local s1_expected = I.stage_demo_steps("rotation4", 0).steps[1].blocks
	for _, b in ipairs(s1_expected) do
		T.eq(env_aud.free_trapped_calls[1][b.x .. "," .. b.y .. "," .. b.z], true,
			"Step 1 changed map includes placed block " .. b.x .. "," .. b.y .. "," .. b.z)
	end
	env_aud.fire_after_up_to(env_aud.now + 10.0) -- steps 2..4 + auto-clear
	T.eq(#env_aud.free_trapped_calls, 4, "free_trapped_players called on all 4 rotation4 steps")

	local caption_cnt = { initiator = 0, spectator = 0, back_row = 0, foyer_far = 0 }
	local sound_cnt = { initiator = 0, spectator = 0, back_row = 0, foyer_far = 0 }
	for _, s in ipairs(env_aud.says) do
		if s.msg:find("[Stage Demo", 1, true) then
			caption_cnt[s.name] = (caption_cnt[s.name] or 0) + 1
		end
	end
	for _, snd in ipairs(env_aud.sounds) do
		if snd.sound == "crystalminer_copy" then
			sound_cnt[snd.name] = (sound_cnt[snd.name] or 0) + 1
		end
	end
	-- 4 step captions + 1 clear caption = 5 captions, 4 copy sound cues for each audience member <= 25m:
	T.eq(caption_cnt.initiator, 5, "initiator at console receives all 4 step captions + clear notice")
	T.eq(caption_cnt.spectator, 5, "seated spectator within 25m receives all 4 step captions + clear notice")
	T.eq(caption_cnt.back_row, 5, "25m boundary spectator receives all 4 step captions + clear notice")
	T.eq(caption_cnt.foyer_far, 0, "distant player > 25m receives ZERO stage captions")
	T.eq(sound_cnt.initiator, 4, "initiator receives 4 stage sound cues")
	T.eq(sound_cnt.spectator, 4, "spectator within 25m receives 4 stage sound cues")
	T.eq(sound_cnt.back_row, 4, "25m boundary spectator receives 4 stage sound cues")
	T.eq(sound_cnt.foyer_far, 0, "distant player > 25m receives ZERO stage sound cues")
end)

---------------------------------------------------------------------------- 7. Mystery Notebook & Strict Anti-Leak

T.run("Mystery Lab Detective's Elimination Notebook persistence & STRICT zero-spoiler / zero '4/m' audit", function()
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_mystery_notebook("alice"), true, "open_mystery_notebook")
	T.eq(env.shown[#env.shown].formname, I.FORMS.notebook, "notebook formname")
	local nb_fs0 = env.shown[#env.shown].fs
	T.ok(nb_fs0:find("strictly off-axis", 1, true) == nil, "notebook uses plain language instead of 'strictly off-axis'")
	T.ok(nb_fs0:find("/quiz", 1, true) ~= nil, "notebook advises checking deduction via /quiz")

	-- Cycle 2-fold: ? -> yes -> no -> ?; increment block count +4
	env.dispatch_fields(alice.obj, I.FORMS.notebook, { chk_r2 = "x" })
	T.ok(env.store["mystery_notes:alice"]:find("r2=yes", 1, true) ~= nil, "r2 toggled to yes")
	env.dispatch_fields(alice.obj, I.FORMS.notebook, { chk_r2 = "x" })
	T.ok(env.store["mystery_notes:alice"]:find("r2=no", 1, true) ~= nil, "r2 toggled to no")
	env.dispatch_fields(alice.obj, I.FORMS.notebook, { cnt_inc4 = "x" })
	T.ok(env.store["mystery_notes:alice"]:find("cnt=4", 1, true) ~= nil, "cnt incremented to 4")
	env.dispatch_fields(alice.obj, I.FORMS.notebook, { nb_reset = "x" })
	T.ok(env.store["mystery_notes:alice"]:find("r2=?", 1, true) ~= nil and env.store["mystery_notes:alice"]:find("cnt=0", 1, true) ~= nil, "notebook reset")

	-- STRICT ZERO "4/m" & ZERO uppercase CrystalMiner across BOTH source files AND all rendered formspecs!
	local forbidden_pg = "4" .. "/m"
	for _, path in ipairs({
		"mods/crystalminer/interactions.lua",
		"mods/crystalminer/library_books.lua",
		"mods/crystalminer/furniture.lua",
		"mods/crystalminer/npc_roster.lua",
		"mods/crystalminer/npc.lua",
		"mods/crystalminer/support.lua",
	}) do
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:lower():find(forbidden_pg, 1, true) == nil, path .. " has ZERO occurrences of 4/m")
		T.ok(src:find("CrystalMiner", 1, true) == nil, path .. " has ZERO CrystalMiner casing")
		T.ok(src:find("Crystalminer", 1, true) == nil, path .. " has ZERO Crystalminer casing")
	end

	local all_fs = {
		I.bragg_formspec(I.default_bragg_state()),
		I.bragg_formspec({ tab = "ref", d = 2.5, theta = 30, source = "cu", n = 1, notice = "" }),
		I.cafe_formspec("fcc_flat_white", true),
		I.unit_cell_shop_formspec("gemstone_vault", "Equipped!"),
		I.maze_finish_formspec(14.5, 14.5, true),
		I.stage_demo_formspec("roto_bar4", "Running"),
		I.mystery_notebook_formspec({ r2 = "yes", r3 = "no", r4 = "yes", mv = "no", mh = "yes", inv = "yes", cnt = 8 }),
		I.synchrotron_formspec(I.default_synchrotron_state()),
		I.geode_lab_formspec(I.default_geode_state(1)),
		I.geode_lab_formspec({ tab = "challenge", target_idx = 3, step_hardness = true, step_cleavage = true, step_habit = true }),
		I.continent_atlas_formspec({ x = 480, y = 1, z = 480 }, 4, ""),
		I.continent_atlas_formspec({ x = 720, y = 1, z = 880 }, 4, ""),
		B.catalog_formspec({ read_map = { museum_primer = true }, read_count = 1, shelf_name = "Shelf 1-32" }),
	}
	for _, s in ipairs(I.LAUE_SAMPLES) do all_fs[#all_fs + 1] = I.diffractometer_formspec(s.id, true, 1) end
	for _, sp in ipairs(I.SPECIMENS) do all_fs[#all_fs + 1] = I.specimen_formspec(sp.id) end
	for _, sp in ipairs(I.GEODE_SPECIES) do
		all_fs[#all_fs + 1] = I.geode_lab_formspec({ tab = "catalog", selected = sp.id })
	end
	for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do all_fs[#all_fs + 1] = I.glasshouse_formspec(tp.id) end
	for idx, fs in ipairs(all_fs) do
		T.ok(fs:lower():find(forbidden_pg, 1, true) == nil, "rendered formspec #" .. idx .. " has ZERO 4/m")
		T.ok(fs:find("CrystalMiner", 1, true) == nil, "rendered formspec #" .. idx .. " uses lowercase crystalminer")
	end
end)

---------------------------------------------------------------------------- 8. Block Dispatchers & 5-Dialog Non-Interference

T.run("Block dispatchers (bookshelf, chalkboard, counter, vitrine, landmark) and 5-dialog non-interference", function()
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.storage, nil, "[P1-1] cm.storage stays nil")

	-- Bookshelf (labelled + unlabelled)
	local p_shelf = { x = 78, y = 2, z = -30 }
	env.set_meta(p_shelf, { book_id = "space_groups_230", shelf_name = "Shelf 231" })
	T.eq(env.cm.interact_bookshelf(p_shelf, nil, alice.obj), true, "interact_bookshelf labelled")
	T.eq(env.shown[#env.shown].formname, B.FORM, "opens book form")
	T.eq(env.cm.books_read_count("alice"), 1, "bookshelf click records Reader's Passport")

	local p_unlabelled = { x = 59, y = 1, z = -40 }
	T.eq(env.cm.interact_bookshelf(p_unlabelled, nil, alice.obj), true, "interact_bookshelf unlabelled falls back to catalog")
	T.ok(env.shown[#env.shown].fs:find("Library of crystalminer", 1, true) ~= nil, "unlabelled opens catalog")

	-- Chalkboard (Bragg Lab vs Mystery Notebook)
	local p_bragg = { x = 100, y = 2, z = -33 }
	env.set_meta(p_bragg, { interact = "bragg_lab" })
	T.eq(env.cm.interact_chalkboard(p_bragg, nil, alice.obj), true, "chalkboard -> bragg_lab")
	T.eq(env.shown[#env.shown].formname, I.FORMS.bragg, "bragg_lab opened")

	local p_nb = { x = 300, y = 2, z = 300 }
	env.set_meta(p_nb, { interact = "mystery_notebook" })
	T.eq(env.cm.interact_chalkboard(p_nb, nil, alice.obj), true, "mystery chalkboard -> notebook")
	T.eq(env.shown[#env.shown].formname, I.FORMS.notebook, "mystery_notebook opened")

	-- Counter (cafe_menu, unit_cell_shop, support)
	local p_cafe = { x = -91, y = 1, z = -20 }
	env.set_meta(p_cafe, { interact = "cafe_menu" })
	T.eq(env.cm.interact_counter(p_cafe, nil, alice.obj), true, "counter -> cafe_menu")
	T.eq(env.shown[#env.shown].formname, I.FORMS.cafe, "cafe_menu opened")

	local p_shop = { x = -16, y = 1, z = -49 }
	env.set_meta(p_shop, { interact = "unit_cell_shop" })
	T.eq(env.cm.interact_counter(p_shop, nil, alice.obj), true, "counter -> unit_cell_shop")
	T.eq(env.shown[#env.shown].formname, I.FORMS.shop, "unit_cell_shop opened")

	local p_sup = { x = 15, y = 1, z = -48 }
	env.set_meta(p_sup, { interact = "support" })
	T.eq(env.cm.interact_counter(p_sup, nil, alice.obj), true, "counter -> support")
	T.eq(env.shown[#env.shown].formname, "crystalminer:support", "support opened")

	-- Vitrine (amber amorphous mineraloid card — no longer misaliased to Pyrite!)
	local p_vit = { x = -19, y = 2, z = -48 }
	env.set_meta(p_vit, { specimen = "amber" })
	T.eq(env.cm.interact_vitrine(p_vit, nil, alice.obj), true, "vitrine -> specimen_card")
	T.eq(env.shown[#env.shown].formname, I.FORMS.specimen, "specimen_card opened")
	T.ok(env.shown[#env.shown].fs:find("Mineral Specimen Card: Amber", 1, true) ~= nil
		and env.shown[#env.shown].fs:find("Amorphous (mineraloid)", 1, true) ~= nil,
		"amber vitrine opens dedicated amorphous Amber mineraloid card")

	-- Landmarks (diffractometer, maze_start, maze_finish, stage_demo, specimen)
	local p_diff = { x = 94, y = 3, z = 42 }
	env.set_meta(p_diff, { interact = "diffractometer" })
	T.eq(env.cm.interact_landmark(p_diff, nil, alice.obj), true, "landmark -> diffractometer")
	T.eq(env.shown[#env.shown].formname, I.FORMS.diffractometer, "diffractometer opened")

	local p_ms = { x = -99, y = 2, z = 42 }
	env.set_meta(p_ms, { interact = "maze_start" })
	T.eq(env.cm.interact_landmark(p_ms, nil, alice.obj), true, "landmark -> maze_start")
	env.now = env.now + 9.5
	local p_mf = { x = -101, y = 1, z = 25 }
	env.set_meta(p_mf, { interact = "maze_finish" })
	T.eq(env.cm.interact_landmark(p_mf, nil, alice.obj), true, "landmark -> maze_finish")
	T.eq(env.shown[#env.shown].formname, I.FORMS.maze_finish, "maze_finish opened")

	local p_st = { x = -93, y = 2, z = 60 }
	env.set_meta(p_st, { interact = "stage_demo" })
	T.eq(env.cm.interact_landmark(p_st, nil, alice.obj), true, "landmark -> stage_demo")
	T.eq(env.shown[#env.shown].formname, I.FORMS.stage, "stage_demo opened")

	-- New landmarks & counters: synchrotron, geode_lab, glasshouse, continent_atlas, mine_elevator
	local p_sync = { x = 0, y = 2, z = 186 }
	env.set_meta(p_sync, { interact = "synchrotron" })
	T.eq(env.cm.interact_landmark(p_sync, nil, alice.obj), true, "landmark -> synchrotron")
	T.eq(env.shown[#env.shown].formname, I.FORMS.synchrotron, "synchrotron_lab opened")

	local p_geo = { x = 140, y = -18, z = -76 }
	env.set_meta(p_geo, { interact = "geode_lab" })
	T.eq(env.cm.interact_landmark(p_geo, nil, alice.obj), true, "landmark -> geode_lab")
	T.eq(env.shown[#env.shown].formname, I.FORMS.geode_lab, "geode_lab opened")

	local p_gh = { x = -147, y = 1, z = -80 }
	env.set_meta(p_gh, { interact = "glasshouse" })
	T.eq(env.cm.interact_landmark(p_gh, nil, alice.obj), true, "landmark -> glasshouse")
	T.eq(env.shown[#env.shown].formname, I.FORMS.glasshouse, "glasshouse_guide opened")

	local p_atlas = { x = 0, y = 1, z = 66 }
	env.set_meta(p_atlas, { interact = "continent_atlas" })
	T.eq(env.cm.interact_counter(p_atlas, nil, alice.obj), true, "counter -> continent_atlas")
	T.eq(env.shown[#env.shown].formname, I.FORMS.continent_atlas, "continent_atlas opened via counter")
	T.eq(env.cm.interact_landmark(p_atlas, nil, alice.obj), true, "landmark -> continent_atlas")

	local p_elev = { x = 148, y = 1, z = -76 }
	env.set_meta(p_elev, { interact = "mine_elevator" })
	T.eq(env.cm.interact_landmark(p_elev, nil, alice.obj), true, "landmark -> mine_elevator")
	T.eq(alice.pos.y, -18, "mine_elevator moved player underground to y=-18")

	-- Non-interference across ALL 5 protected dialogs for EVERY opener & dispatcher!
	for _, dlg in ipairs(BLOCKED_DIALOGS) do
		env.active_window.alice = dlg
		local before = #env.shown
		T.eq(env.cm.open_bragg_lab("alice"), false, "bragg blocked during " .. dlg)
		T.eq(env.cm.open_diffractometer("alice"), false, "diffractometer blocked during " .. dlg)
		T.eq(env.cm.open_cafe_menu("alice"), false, "cafe blocked during " .. dlg)
		T.eq(env.cm.open_specimen_card("alice", "fluorite"), false, "specimen blocked during " .. dlg)
		T.eq(env.cm.open_unit_cell_shop("alice"), false, "shop blocked during " .. dlg)
		T.eq(env.cm.open_stage_demo("alice"), false, "stage blocked during " .. dlg)
		T.eq(env.cm.open_mystery_notebook("alice"), false, "notebook blocked during " .. dlg)
		T.eq(env.cm.open_synchrotron("alice"), false, "synchrotron blocked during " .. dlg)
		T.eq(env.cm.open_geode_lab("alice"), false, "geode_lab blocked during " .. dlg)
		T.eq(env.cm.open_glasshouse("alice"), false, "glasshouse blocked during " .. dlg)
		T.eq(env.cm.open_continent_atlas("alice"), false, "continent_atlas blocked during " .. dlg)
		T.eq(env.cm.use_mine_elevator("alice"), false, "mine_elevator blocked during " .. dlg)
		T.eq(env.cm.interact_bookshelf(p_shelf, nil, alice.obj), false, "bookshelf blocked during " .. dlg)
		T.eq(env.cm.interact_chalkboard(p_bragg, nil, alice.obj), false, "chalkboard blocked during " .. dlg)
		T.eq(env.cm.interact_counter(p_cafe, nil, alice.obj), false, "counter blocked during " .. dlg)
		T.eq(env.cm.interact_counter(p_atlas, nil, alice.obj), false, "atlas counter blocked during " .. dlg)
		T.eq(env.cm.interact_vitrine(p_vit, nil, alice.obj), false, "vitrine blocked during " .. dlg)
		T.eq(env.cm.interact_landmark(p_diff, nil, alice.obj), false, "landmark blocked during " .. dlg)
		T.eq(env.cm.interact_landmark(p_sync, nil, alice.obj), false, "synchrotron landmark blocked during " .. dlg)
		T.eq(env.cm.interact_landmark(p_elev, nil, alice.obj), false, "mine_elevator landmark blocked during " .. dlg)
		T.eq(#env.shown, before, "ZERO formspecs shown while " .. dlg .. " is active")
	end
end)

---------------------------------------------------------------------------- 9. Synchrotron X-Ray Beamline Console

T.run("Synchrotron beamline console: exact CODATA 2018 lambda=12.3984198/E, Bragg 2*theta, d_min, and UI", function()
	T.eq(I.HC_KEV_ANGSTROM, 12.3984198, "CODATA 2018 hc/e constant")
	T.eq(#I.SYNCHROTRON_ENERGIES, 7, "7 selectable photon energies")
	T.eq(#I.SYNCHROTRON_PLANES, 5, "5 selectable crystal planes")

	-- Invalid energies return nil
	T.eq(I.synchrotron_wavelength(0), nil, "0 keV returns nil")
	T.eq(I.synchrotron_wavelength(-5), nil, "negative keV returns nil")

	-- Exact wavelength for every selectable energy (6, 8, 10, 12.4, 15, 20, 25 keV)
	for _, kev in ipairs({ 6, 8, 10, 12.4, 15, 20, 25 }) do
		assert_near(I.synchrotron_wavelength(kev), 12.3984198 / kev, 1e-12, "lambda(" .. kev .. " keV)")
	end
	assert_near(I.synchrotron_wavelength(12.4), 0.9998725645, 1e-7, "12.4 keV ~ 1.00 A")

	-- Exact Bragg 2*theta = 2 * arcsin(lambda / (2*d)) for all 5 planes at 12.4 keV and
	-- consistent NIST SRD 128 K-alpha1 lines: Cu-K-alpha1 (1.5406 A / 8.0478 keV) & Mo-K-alpha1 (0.7093 A / 17.4793 keV).
	-- Independently derive CODATA 2018/2022 Si(111) d = a_Si / sqrt(3) = 5.431020511 / sqrt(3) = 3.1356012 -> 3.1356 A.
	local si_d_codata = math.floor((5.431020511 / math.sqrt(3)) * 10000 + 0.5) / 10000
	T.eq(si_d_codata, 3.1356, "CODATA Si(111) d-spacing rounds to 3.1356 A")
	T.eq(I.SYNCHROTRON_LAB_REFS.cu_ka.label, "Cu-K-alpha1", "Cu lab ref explicitly labeled K-alpha1")
	T.eq(I.SYNCHROTRON_LAB_REFS.mo_ka.label, "Mo-K-alpha1", "Mo lab ref explicitly labeled K-alpha1")
	assert_near(I.SYNCHROTRON_LAB_REFS.cu_ka.lambda, 1.5406, 1e-9, "Cu-Ka1 lambda")
	assert_near(I.SYNCHROTRON_LAB_REFS.cu_ka.kev, 8.0478, 1e-9, "Cu-Ka1 keV")
	assert_near(I.SYNCHROTRON_LAB_REFS.mo_ka.lambda, 0.7093, 1e-9, "Mo-Ka1 lambda")
	assert_near(I.SYNCHROTRON_LAB_REFS.mo_ka.kev, 17.4793, 2e-4, "Mo-Ka1 keV (NIST SRD 128 17479.34 eV)")
	assert_near(I.HC_KEV_ANGSTROM / I.SYNCHROTRON_LAB_REFS.cu_ka.kev, I.SYNCHROTRON_LAB_REFS.cu_ka.lambda, 1e-4, "Cu-Ka1 lambda == hc/E")
	assert_near(I.HC_KEV_ANGSTROM / I.SYNCHROTRON_LAB_REFS.mo_ka.kev, I.SYNCHROTRON_LAB_REFS.mo_ka.lambda, 1e-4, "Mo-Ka1 lambda == hc/E")

	local expected_d = {
		si_111 = si_d_codata, nacl_200 = 2.8201, diamond_111 = 2.0593,
		quartz_101 = 3.3435, lysozyme = 1.50,
	}
	local lam124 = I.synchrotron_wavelength(12.4)
	for pid, d_val in pairs(expected_d) do
		local pl = I.SYNCHROTRON_PLANE_BY_ID[pid]
		T.ok(pl ~= nil, "plane exists: " .. pid)
		assert_near(pl.d, d_val, 1e-9, pid .. " d-spacing")
		local two_th = I.bragg_two_theta(pl.d, lam124)
		assert_near(two_th, 2 * math.deg(math.asin(lam124 / (2 * pl.d))), 1e-9, pid .. " 2*theta at 12.4 keV")
		local cu_2th = I.bragg_two_theta(pl.d, 1.5406)
		assert_near(cu_2th, 2 * math.deg(math.asin(1.5406 / (2 * pl.d))), 1e-9, pid .. " Cu-Ka1 2*theta")
		local mo_2th = I.bragg_two_theta(pl.d, 0.7093)
		assert_near(mo_2th, 2 * math.deg(math.asin(0.7093 / (2 * pl.d))), 1e-9, pid .. " Mo-Ka1 2*theta")
		T.ok(mo_2th < cu_2th, pid .. " shorter Mo-Ka1 gives smaller 2*theta than Cu-Ka1")
	end

	-- Impossible Bragg reflection (lambda > 2*d) returns nil
	T.eq(I.bragg_two_theta(0.5, 1.5406), nil, "impossible reflection returns nil")
	T.eq(I.bragg_two_theta(0, 1.0), nil, "zero d returns nil")

	-- Minimum resolvable d_min = lambda / (2 * sin(theta_max))
	assert_near(I.synchrotron_d_min(lam124, 60), lam124 / (2 * math.sin(math.rad(60))), 1e-12, "d_min at 60 deg")
	assert_near(I.synchrotron_d_min(lam124, 90), lam124 / 2, 1e-12, "d_min at 90 deg == lambda/2")

	-- Bound UI test: tuning energy to 25 keV and plane to Lysozyme updates readout cleanly
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_synchrotron("alice"), true, "open_synchrotron")
	T.eq(env.shown[#env.shown].formname, I.FORMS.synchrotron, "synchrotron formname")
	env.dispatch_fields(alice.obj, I.FORMS.synchrotron, { e_7 = "25 keV" })
	env.dispatch_fields(alice.obj, I.FORMS.synchrotron, { pl_lysozyme = "Lysozyme" })
	local fs = env.shown[#env.shown].fs
	T.ok(fs:find("25.0 keV", 1, true) ~= nil, "displays 25.0 keV")
	T.ok(fs:find("0.4959 A", 1, true) ~= nil, "displays exact 25 keV wavelength 0.4959 A")
	T.ok(fs:find("Lysozyme protein", 1, true) ~= nil, "displays Lysozyme plane")
	T.ok(fs:find("Cu-K-alpha1", 1, true) ~= nil and fs:find("Mo-K-alpha1", 1, true) ~= nil, "labels both lab lines as K-alpha1")
	T.ok(fs:find("1.5406 A", 1, true) ~= nil and fs:find("0.7093 A", 1, true) ~= nil, "compares Cu-Ka1 and Mo-Ka1")
	T.ok(fs:find("Max Bragg Angle θ_max (detector cone 2θ_max)", 1, true) ~= nil,
		"Synchrotron clarifies Max Bragg Angle θ_max vs detector cone 2θ_max")
	T.ok(fs:find("Detector Half-Angle", 1, true) == nil, "legacy Detector Half-Angle label removed")
end)

---------------------------------------------------------------------------- 10. Underground Mine Mineral Identifier

T.run("Underground Crystal Mine Mineral Identifier: 8 crystal species & 3-step Field ID Challenge", function()
	T.eq(#I.GEODE_SPECIES, 8, "8 geode mineral species")
	local expected_sg = {
		amethyst_quartz = "P3_1 2 1 / P3_2 2 1",
		fluorite = "Fm-3m",
		pyrite = "Pa-3",
		emerald_beryl = "P6/mcc",
		calcite = "R-3c",
		halite = "Fm-3m",
		chalcopyrite = "I-42d",
		dolomite = "R-3",
	}
	for id, sg in pairs(expected_sg) do
		local sp = I.GEODE_BY_ID[id]
		T.ok(sp ~= nil, "geode species exists: " .. id)
		T.eq(sp.space_group, sg, id .. " space group")
		T.ok(#sp.formula > 0 and #sp.system > 0 and #sp.mohs > 0 and #sp.cleavage > 0 and #sp.luster > 0,
			id .. " has complete mineralogical fields")
	end
	-- BUG-37: Geode Calcite & Dolomite cleavage labels cite structural {10-14} (morphological {10-11}).
	-- Independently verify R-3c structural {10-14} interplanar angle for calcite (a=4.9896 A, c=17.0610 A):
	-- cos(phi) = (h1*h2 + k1*k2 + (h1*k2 + k1*h2)/2 + (3*a^2/(4*c^2))*l1*l2) / norm => ~74.94 deg / 105.06 deg!
	do
		local a, c = 4.9896, 17.0610
		local g33 = 3 * a * a / (4 * c * c)
		local function dot_hex(h1, k1, l1, h2, k2, l2)
			return h1 * h2 + k1 * k2 + 0.5 * (h1 * k2 + k1 * h2) + g33 * l1 * l2
		end
		local n1 = math.sqrt(dot_hex(1, 0, 4, 1, 0, 4))
		local n2 = math.sqrt(dot_hex(-1, 1, 4, -1, 1, 4))
		local ang = math.deg(math.acos(dot_hex(1, 0, 4, -1, 1, 4) / (n1 * n2)))
		assert_near(ang, 74.94, 0.1, "calcite structural {10-14} cleavage angle ~74.9 deg")
		assert_near(180 - ang, 105.06, 0.1, "calcite structural {10-14} supplement ~105.1 deg")
	end
	T.ok(I.GEODE_BY_ID.calcite.cleavage:find("{10-14} (morphological {10-11})", 1, true) ~= nil,
		"geode calcite cleavage cites {10-14} (morphological {10-11})")
	T.ok(I.GEODE_BY_ID.dolomite.cleavage:find("{10-14} (morphological {10-11})", 1, true) ~= nil,
		"geode dolomite cleavage cites {10-14} (morphological {10-11})")
	-- BUG-35: Haüy's accidental calcite drop dated around 1781 (not 1784).
	T.ok(I.GEODE_BY_ID.calcite.note:find("around 1781", 1, true) ~= nil,
		"geode calcite dates Hauy's drop around 1781")
	T.ok(I.GEODE_BY_ID.calcite.note:find("dropped calcite in 1784", 1, true) == nil,
		"geode calcite does not date drop to 1784")
	-- BUG-21: Geode dolomite explains R-3c c-glide planes broken by alternating Ca/Mg layers.
	T.ok(I.GEODE_BY_ID.dolomite.note:find("c-glide", 1, true) ~= nil,
		"geode dolomite note explains calcite R-3c c-glide breaking")
	T.ok(I.GEODE_BY_ID.dolomite.note:find("removing calcite's mirror planes", 1, true) == nil,
		"geode dolomite note does not claim calcite atomic structure has pure mirrors")
	-- R2-18: Independently verify chalcopyrite (CuFeS2, I-42d, No. 122) Wyckoff 4a (Cu) & 4b (Fe)
	-- coordinates have 50:50 mixed Cu/Fe on every (001) metal plane z in {0, 1/4, 1/2, 3/4}.
	do
		local cu_4a = { { 0, 0, 0 }, { 0, 0.5, 0.25 }, { 0.5, 0.5, 0.5 }, { 0.5, 0, 0.75 } }
		local fe_4b = { { 0, 0, 0.5 }, { 0, 0.5, 0.75 }, { 0.5, 0.5, 0 }, { 0.5, 0, 0.25 } }
		for _, z in ipairs({ 0, 0.25, 0.5, 0.75 }) do
			local ncu, nfe = 0, 0
			for _, p in ipairs(cu_4a) do if p[3] == z then ncu = ncu + 1 end end
			for _, p in ipairs(fe_4b) do if p[3] == z then nfe = nfe + 1 end end
			T.eq(ncu, 1, "I-42d chalcopyrite z=" .. z .. " has 1 Cu (mixed 50:50 plane)")
			T.eq(nfe, 1, "I-42d chalcopyrite z=" .. z .. " has 1 Fe (mixed 50:50 plane)")
		end
	end
	T.ok(I.GEODE_BY_ID.chalcopyrite.note:find("Ordered copper and iron layers", 1, true) == nil,
		"geode chalcopyrite note does not claim pure Cu/Fe (001) layers")
	T.ok(I.GEODE_BY_ID.chalcopyrite.note:find("Ordered Cu and Fe cations double the cubic sphalerite cell vertically along c", 1, true) ~= nil,
		"geode chalcopyrite note accurately describes ordered Cu and Fe cations doubling along c")

	-- Bound UI test: switch to Field Identification Challenge, run all 3 steps, wrong guess vs right guess, next specimen
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_geode_lab("alice"), true, "open_geode_lab")
	T.eq(env.shown[#env.shown].formname, I.FORMS.geode_lab, "geode_lab formname")
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { tab_challenge = "x" })
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { test_hardness = "x" })
	T.ok(env.shown[#env.shown].fs:find("Mohs 7", 1, true) ~= nil, "step 1 reveals Amethyst Mohs 7")
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { test_cleavage = "x" })
	T.ok(env.shown[#env.shown].fs:find("conchoidal", 1, true) ~= nil, "step 2 reveals conchoidal fracture")
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { test_habit = "x" })
	T.ok(env.shown[#env.shown].fs:find("P3_1 2 1", 1, true) ~= nil, "step 3 reveals quartz space group")

	-- Wrong guess does not play chime or mark solved
	local snd_before = #env.sounds
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { guess_pyrite = "x" })
	T.eq(#env.sounds, snd_before, "wrong guess does not chime")
	T.ok(env.shown[#env.shown].fs:find("Not Pyrite", 1, true) ~= nil, "wrong guess gives diagnostic feedback")

	-- Correct guess plays chime, increments score, and nudges Next Specimen >
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { guess_amethyst_quartz = "x" })
	T.ok(#env.sounds > snd_before and env.sounds[#env.sounds].sound == "crystalminer_right", "correct ID chimes")
	T.ok(env.shown[#env.shown].fs:find("Exact match", 1, true) ~= nil, "shows exact match banner")
	T.ok(env.shown[#env.shown].fs:find("Next Specimen", 1, true) ~= nil, "nudges Next Specimen")

	-- Next specimen loads #2 (Fluorite) and resets step flags
	env.dispatch_fields(alice.obj, I.FORMS.geode_lab, { next_specimen = "x" })
	T.ok(env.shown[#env.shown].fs:find("Unknown Geode #2", 1, true) ~= nil, "advanced to Unknown Geode #2")
	T.ok(env.shown[#env.shown].fs:find("Untested", 1, true) ~= nil, "steps reset for new specimen")
end)

---------------------------------------------------------------------------- 11. Botanical Glasshouse Conservatory Guide

T.run("Botanical Glasshouse Conservatory Guide: 5 biological/mineral symmetry phenomena & golden angle", function()
	T.eq(#I.GLASSHOUSE_TOPICS, 5, "5 glasshouse phenomena")
	local sun = I.GLASSHOUSE_BY_ID.sunflower_phyllotaxis
	T.ok(sun ~= nil, "sunflower phyllotaxis present")
	assert_near(sun.angle_deg, 137.507764, 1e-4, "exact golden angle 137.508 deg")
	T.ok(I.GLASSHOUSE_BY_ID.honeycomb_tessellation.symmetry:find("p6m", 1, true) ~= nil, "honeycomb p6m")
	T.ok(I.GLASSHOUSE_BY_ID.snowflake_dendrites.symmetry:find("6/mmm", 1, true) ~= nil, "snowflake 6/mmm")
	T.ok(I.GLASSHOUSE_BY_ID.radiolaria_skeletons.symmetry:find("m-3-5", 1, true) ~= nil, "radiolaria m-3-5")
	-- BUG-17: protein viral capsids built from chiral L-amino acids have chiral rotational 532 (60 ops), NOT achiral m-3-5 (120 ops).
	local rad = I.GLASSHOUSE_BY_ID.radiolaria_skeletons
	T.ok(rad.symmetry:find("532", 1, true) ~= nil, "radiolaria/capsid card cites chiral 532 for viral capsids")
	T.ok(rad.summary:find("532", 1, true) ~= nil and rad.summary:find("60", 1, true) ~= nil and rad.summary:find("L-amino", 1, true) ~= nil,
		"viral capsids attributed chiral 532 (60 ops) due to L-amino acids")
	T.ok(rad.summary:find("viral capsids build hollow silica or protein shells with 120-operation", 1, true) == nil,
		"viral capsids not attributed achiral 120-op m-3-5")
	-- R2-21: Coat proteins include achiral glycine (not exclusively chiral L-amino acids); preserve "many"/"icosahedral" qualifiers.
	T.ok(rad.detail:find("consist exclusively of chiral L-amino acids", 1, true) == nil,
		"viral capsid detail does not overgeneralise achiral glycine")
	T.ok(rad.detail:find("achiral glycine", 1, true) ~= nil and rad.detail:find("no D-enantiomers", 1, true) ~= nil,
		"viral capsid detail accounts for achiral glycine with no D-enantiomers")
	T.ok(rad.symmetry:find("icosahedral viral capsids", 1, true) ~= nil
		and rad.summary:find("many viral capsids", 1, true) ~= nil
		and rad.detail:find("icosahedral viruses", 1, true) ~= nil
		and rad.detail:find("icosahedral capsids", 1, true) ~= nil,
		"viral capsid qualifiers ('many', 'icosahedral') preserved")
	-- R2-06: Independently verify a planispiral logarithmic shell (pitch = 0, mirror plane m) is 3D-achiral
	-- (R_y(180) o M_x superimposes it with Hausdorff distance 0), whereas a helicospiral shell (pitch > 0) is 3D-chiral.
	do
		local function make_shell(pitch)
			local pts = {}
			for k = 1, 24 do
				local th = k * 0.4
				local r = math.exp(0.18 * th)
				local zc, w = pitch * r, 0.2 * r
				for _, dz in ipairs({ -w, 0.0, w }) do
					pts[#pts + 1] = { r * math.cos(th), r * math.sin(th), zc + dz }
				end
			end
			return pts
		end
		local function hausdorff_ry180_mx(pts)
			local worst = 0
			for _, p in ipairs(pts) do
				-- M_x(x,y,z) = (-x,y,z), then R_y(180)(x',y',z') = (-x',y',-z') => composite (x, y, -z)
				local tx, ty, tz = p[1], p[2], -p[3]
				local best = math.huge
				for _, q in ipairs(pts) do
					local dx, dy, dz = tx - q[1], ty - q[2], tz - q[3]
					local d = math.sqrt(dx * dx + dy * dy + dz * dz)
					if d < best then best = d end
				end
				if best > worst then worst = best end
			end
			return worst
		end
		assert_near(hausdorff_ry180_mx(make_shell(0.0)), 0.0, 1e-12, "planispiral shell is 3D-achiral (Hausdorff == 0)")
		T.ok(hausdorff_ry180_mx(make_shell(0.5)) > 1.0, "helicospiral shell is 3D-chiral (Hausdorff > 0)")
	end
	local naut = I.GLASSHOUSE_BY_ID.nautilus_quartz_spirals
	T.ok(naut ~= nil, "nautilus_quartz_spirals topic ID preserved")
	T.ok(naut.symmetry:find("P3_1 2 1", 1, true) ~= nil and naut.symmetry:find("P3_2 2 1", 1, true) ~= nil,
		"nautilus/quartz card names quartz P3_1 2 1 / P3_2 2 1")
	T.ok(naut.symmetry:lower():find("planispiral", 1, true) ~= nil and naut.symmetry:find("3D-achiral", 1, true) ~= nil,
		"nautilus/quartz symmetry identifies Nautilus as planispiral and 3D-achiral")
	T.ok(naut.summary:lower():find("snail and nautilus shells", 1, true) == nil,
		"nautilus/quartz summary does not lump Nautilus with chiral snail shells")
	T.ok(naut.summary:find("3D-achiral", 1, true) ~= nil and naut.summary:lower():find("helicospiral", 1, true) ~= nil,
		"nautilus/quartz summary contrasts 3D-achiral Nautilus against chiral helicospiral snails")
	T.ok(naut.detail:lower():find("planispiral", 1, true) ~= nil and naut.detail:lower():find("helicospiral", 1, true) ~= nil,
		"nautilus/quartz detail contrasts planispiral Nautilus with helicospiral snail shells")
	T.ok(naut.detail:lower():find("achiral glycine", 1, true) ~= nil,
		"nautilus/quartz detail qualifies achiral glycine alongside L-amino acids")
	local wcmd_f = assert(io.open("docs/reference/world-and-commands.md", "rb"))
	local wcmd = wcmd_f:read("*a"); wcmd_f:close()
	T.ok(wcmd:find("Nautilus/Quartz chirality", 1, true) == nil,
		"world-and-commands.md does not label Nautilus as chiral")
	T.ok(wcmd:find("planispiral", 1, true) ~= nil and wcmd:find("3D-achiral", 1, true) ~= nil,
		"world-and-commands.md accurately describes planispiral Nautilus as 3D-achiral")

	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_glasshouse("alice"), true, "open_glasshouse")
	T.eq(env.shown[#env.shown].formname, I.FORMS.glasshouse, "glasshouse formname")
	T.ok(env.shown[#env.shown].fs:find("137.508", 1, true) ~= nil, "displays golden angle")
	for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do
		env.dispatch_fields(alice.obj, I.FORMS.glasshouse, { ["gh_" .. tp.id] = "x" })
		T.ok(env.shown[#env.shown].fs:find(tp.title, 1, true) ~= nil, "renders topic " .. tp.id)
	end
end)

---------------------------------------------------------------------------- 12. 5x5 Symmetry Continent Atlas & Mine Elevator

T.run("5x5 Symmetry Continent Atlas (neighbors, distances, tier locks, one-click travel) & Mine Elevator", function()
	T.eq(#I.CONTINENT_WORLDS, 23, "23 worlds on 5x5 continent grid")
	T.eq(#I.CONTINENT_JUNCTIONS, 4, "4 continent tier junction plazas")
	T.eq(I.CONTINENT_BY_ID.mystery_lab.symbol, "?", "Mystery Lab shows '?' with zero spoiler")

	-- Cardinal neighbors along Crystal Avenues
	local mp_nbs = I.continent_neighbors("mirror_plaza")
	T.eq(#mp_nbs, 2, "Mirror Plaza corner has 2 cardinal neighbors (N & E)")
	local kal_nbs = I.continent_neighbors("kaleidoscope")
	T.eq(#kal_nbs, 4, "Kaleidoscope interior world has all 4 cardinal neighbors")

	-- Location & distance helpers (including R2-#13 true Euclidean argmin inside all 4 Tier Junction Plazas)
	local loc_junc = I.continent_location({ x = 480, y = 1, z = 480 })
	T.eq(loc_junc.kind, "junction", "detects SW Tier-1/2 Junction Plaza")
	T.eq(#loc_junc.neighbors, 4, "SW junction links 4 surrounding worlds")
	assert_near(loc_junc.nearest_dist, math.sqrt(80 * 80 + 80 * 80), 1e-9, "junction centre distance")

	-- At SW waystone (480, 483), northern linked worlds (z=560 -> dz=77, d=111.036m) are strictly closer
	-- than SW mirror_plaza (z=400 -> dz=-83, d=115.278m).
	local p_ws = { x = 480, y = 1, z = 483 }
	local loc_ws = I.continent_location(p_ws)
	T.eq(loc_ws.kind, "junction", "(480,483) is inside SW Junction")
	T.ok(loc_ws.nearest_world.id ~= "mirror_plaza", "(480,483) does NOT hardcode SW mirror_plaza")
	assert_near(loc_ws.nearest_dist, I.continent_distance(p_ws, I.CONTINENT_BY_ID.monoclinic_cube), 1e-9,
		"(480,483) nearest_dist equals true Euclidean minimum (~111.04m)")

	-- At NE corner of SW junction box (504, 504), monoclinic_cube (560, 560) is the unique Euclidean argmin (~79.20m).
	local p_ne = { x = 504, y = 1, z = 504 }
	local loc_ne = I.continent_location(p_ne)
	T.eq(loc_ne.kind, "junction", "(504,504) is inside SW Junction")
	T.eq(loc_ne.nearest_world.id, "monoclinic_cube", "(504,504) unique Euclidean argmin is monoclinic_cube")
	assert_near(loc_ne.nearest_dist, math.sqrt(56 * 56 + 56 * 56), 1e-9, "(504,504) exact 79.196m nearest_dist")

	-- Verify Euclidean argmin across all 4 Tier Junction Plazas at offset sample points:
	for _, j in ipairs(I.CONTINENT_JUNCTIONS) do
		for _, off in ipairs({ { -18, -15 }, { 19, -12 }, { -14, 17 }, { 21, 22 }, { 0, 3 } }) do
			local pt = { x = j.x + off[1], y = 1, z = j.z + off[2] }
			local loc_pt = I.continent_location(pt)
			T.eq(loc_pt.kind, "junction", j.id .. " sample inside junction")
			local true_min = math.huge
			for _, w in ipairs(I.CONTINENT_WORLDS) do
				local d = I.continent_distance(pt, w)
				if d < true_min then true_min = d end
			end
			assert_near(loc_pt.nearest_dist, true_min, 1e-9, j.id .. " nearest_dist matches global Euclidean argmin")
			assert_near(I.continent_distance(pt, loc_pt.nearest_world), true_min, 1e-9,
				j.id .. " nearest_world achieves global Euclidean argmin")
		end
	end

	-- Verify harmonized Continent Atlas labels have zero choppy abbreviations ("." truncation):
	for _, w in ipairs(I.CONTINENT_WORLDS) do
		T.eq(w.short:find(".", 1, true), nil, w.id .. " short label has no truncated period: " .. w.short)
	end
	for _, h in ipairs(I.ATLAS_HUB_DESTS) do
		T.eq(h.short:find(".", 1, true), nil, h.id .. " hub short label has no truncated period: " .. h.short)
	end

	local loc_mine = I.continent_location({ x = 146, y = -18, z = -76 })
	T.eq(loc_mine.kind, "town", "mine sits in town zone")
	T.ok(loc_mine.label:find("Underground", 1, true) ~= nil, "mine label reports underground")
	assert_near(I.continent_distance({ x = 400, z = 400 }, { x = 560, z = 400 }), 160.0, 1e-9, "160m world spacing")

	-- Bound Atlas UI: unlocked world teleports in 1 click; locked world blocks with tier message; hub travels cleanly
	local env = make_mock_env()
	local alice = env.add_player("alice", { x = 480, y = 1, z = 480 })
	env.cm.tiers.alice = 1
	T.eq(env.cm.open_continent_atlas("alice"), true, "open_continent_atlas")
	T.eq(env.shown[#env.shown].formname, I.FORMS.continent_atlas, "continent_atlas formname")
	local atlas_fs0 = env.shown[#env.shown].fs
	T.ok(atlas_fs0:find("SW Tier-1/2 Junction Plaza", 1, true) ~= nil, "shows current junction position")
	T.ok(atlas_fs0:find("distance shown in metres", 1, true) ~= nil, "Continent Atlas aligns distance label to metres")
	T.ok(atlas_fs0:find("Follow paved roads between worlds", 1, true) ~= nil
		and atlas_fs0:find("Compass: N=Row5", 1, true) == nil,
		"Continent Atlas replaces dev debug card with Crystal Avenues card")

	-- Locked Tier 3 world -> stays open with tier notice, zero teleport
	env.dispatch_fields(alice.obj, I.FORMS.continent_atlas, { atlas_kaleidoscope = "x" })
	T.eq(#env.cm.teleports, 0, "locked world does not teleport")
	T.ok(env.shown[#env.shown].fs:find("unlocks at Tier 3", 1, true) ~= nil, "shows Tier 3 unlock hint")

	--Unlocked Tier 1 world -> closes form and teleports
	env.dispatch_fields(alice.obj, I.FORMS.continent_atlas, { atlas_mirror_plaza = "x" })
	T.eq(#env.cm.teleports, 1, "unlocked world teleports in 1 click")
	T.eq(env.cm.teleports[1].dest, "mirror_plaza", "teleported to mirror_plaza")

	-- cm.unlocked override (e.g. /tour stop) unlocks a higher-tier world in Continent Atlas UI & click handler
	env.cm.tiers.alice = 0
	env.cm.unlocked = function(who, target)
		local id = target and ((target.area and target.area.id) or target.id)
		return who == "alice" and id == "kaleidoscope"
	end
	T.eq(env.cm.open_continent_atlas("alice"), true, "open_continent_atlas with cm.unlocked override")
	local tour_atlas_fs = env.shown[#env.shown].fs
	T.ok(tour_atlas_fs:find("Tier 0\\<\\/b\\> (1/23)", 1, true) ~= nil
		or tour_atlas_fs:find("(1/23)", 1, true) ~= nil,
		"Continent Atlas counts /tour unlocked world in unlocked total")
	T.ok(tour_atlas_fs:find("Kaleidoscope \\[m-3m\\]\nT3 ·", 1, true) ~= nil,
		"Continent Atlas marks /tour overridden Tier-3 world as open T3 instead of T3 Lock")
	env.dispatch_fields(alice.obj, I.FORMS.continent_atlas, { atlas_kaleidoscope = "x" })
	T.eq(env.cm.teleports[#env.cm.teleports].dest, "kaleidoscope",
		"Continent Atlas allows 1-click travel to world unlocked via cm.unlocked")
	env.cm.unlocked = nil
	env.cm.tiers.alice = 1

	-- Town hub quick travel
	env.cm.open_continent_atlas("alice")
	env.dispatch_fields(alice.obj, I.FORMS.continent_atlas, { hub_market = "x" })
	T.eq(env.cm.teleports[#env.cm.teleports].dest, "market", "hub button teleports to market")

	-- Mine Cage Elevator: surface -> underground (146,-18,-76) -> back up to surface (146,1,-76),
	-- calling core.load_area before set_pos and clearing sit state!
	alice.pos = { x = 8, y = 1, z = -126 } -- Canal Express surface kiosk
	env.cm.sit_toggle({ x = 8, y = 1, z = -125 }, nil, alice.obj)
	T.eq(env.cm.is_seated("alice"), true, "seated before elevator ride")
	local loads_before_elev = #env.load_area_calls
	local ok_dn, tgt_dn, dir_dn = env.cm.use_mine_elevator("alice")
	T.eq(ok_dn, true, "mine elevator descends from surface")
	T.eq(dir_dn, "down", "direction down")
	T.ok(#env.load_area_calls > loads_before_elev, "use_mine_elevator calls core.load_area before set_pos")
	local last_load = env.load_area_calls[#env.load_area_calls]
	T.ok(last_load.min.x <= 146 and last_load.max.x >= 146
		and last_load.min.y <= -18 and last_load.max.y >= -18
		and last_load.min.z <= -76 and last_load.max.z >= -76,
		"load_area covers underground destination (146,-18,-76)")
	T.eq(env.cm.is_seated("alice"), false, "mine elevator safely clears sit state")
	assert_near(alice.eye_offset.y, 0, 1e-6, "eye offset restored after elevator")
	T.eq(tgt_dn.x, 146); T.eq(tgt_dn.y, -18); T.eq(tgt_dn.z, -76)
	T.eq(alice.pos.x, 146); T.eq(alice.pos.y, -18); T.eq(alice.pos.z, -76)

	local loads_before_up = #env.load_area_calls
	local ok_up, tgt_up, dir_up = env.cm.use_mine_elevator("alice")
	T.eq(ok_up, true, "mine elevator ascends from underground")
	T.eq(dir_up, "up", "direction up")
	T.ok(#env.load_area_calls > loads_before_up, "ascending elevator also calls core.load_area")
	T.eq(tgt_up.x, 146); T.eq(tgt_up.y, 1); T.eq(tgt_up.z, -76)
	T.eq(alice.pos.x, 146); T.eq(alice.pos.y, 1); T.eq(alice.pos.z, -76)
end)

---------------------------------------------------------------------------- 13. Densified Museum Interior Sightlines & Collisions

T.run("Densified museum interiors (furniture.lua): Compass Rose, Gallery 1-3 sightlines & Portal Hall Atlas Desk", function()
	local content = require("content")
	local G2 = require("gallery2_layout")
	local nodes, metas = {}, {}
	local function key(x, y, z) return x .. "," .. y .. "," .. z end
	local function get(x, y, z)
		local n = nodes[key(x, y, z)]
		return n and n.name or "air"
	end
	for x = G2.haeuy.base.x0, G2.haeuy.base.x1 do
		for z = G2.haeuy.base.z0, G2.haeuy.base.z1 do
			nodes[key(x, 1, z)] = { name = "crystalminer:marble", param2 = 0 }
		end
	end
	local mock_core = {
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		register_node = function() end,
		set_node = function(pos, def) nodes[key(pos.x, pos.y, pos.z)] = { name = def.name, param2 = def.param2 or 0 } end,
		get_node = function(pos) return nodes[key(pos.x, pos.y, pos.z)] or { name = "air", param2 = 0 } end,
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
		GROUND_Y = 0, BOOKS = B, content = content, lobby = { Z0 = -50 },
		on_build = {}, when_ready = function() end, node_sounds = function() return {} end,
		load = function(n) return require(n) end,
		SG = { on_wall = function() end, place = function() end, place_picture = function() end },
	}
	local chunk = assert(loadfile("mods/crystalminer/furniture.lua"))
	setfenv(chunk, setmetatable({ core = mock_core, crystalminer = mock_cm }, { __index = _G }))
	chunk({})
	mock_cm.furnish()

	-- Foyer: central red carpet x = -2..1 unobstructed (carpet at -1..0, air at -2 and 1), Compass Rose mosaics, slate vitrines
	for z = -49, -31 do
		T.eq(get(-1, 1, z), "crystalminer:carpet", "foyer carpet -1," .. z)
		T.eq(get(0, 1, z), "crystalminer:carpet", "foyer carpet 0," .. z)
		T.eq(get(-2, 1, z), "air", "foyer carpet border clear -2," .. z)
		T.eq(get(1, 1, z), "air", "foyer carpet border clear 1," .. z)
	end
	T.eq(get(-6, 0, -40), "crystalminer:mosaic_4", "Foyer compass rose W center")
	T.eq(get(5, 0, -40), "crystalminer:mosaic_4", "Foyer compass rose E center (mirrors -6 across x = -0.5)")
	T.eq(get(-4, 0, -40), "crystalminer:mosaic_6", "Foyer compass rose W inner")
	T.eq(get(3, 0, -40), "crystalminer:mosaic_6", "Foyer compass rose E inner")
	-- R2-22: Entire inlaid Symmetry Compass Rose (x in -8..7, z in -43..-37, y = 0) obeys exact 2D 2mm symmetry
	-- about (-0.5, -40) with zero collisions above both outer islands.
	do
		local rose_count, mx_err, mz_err, r2_err = 0, 0, 0, 0
		for x = -8, 7 do
			for z = -43, -37 do
				local v = nodes[key(x, 0, z)] and nodes[key(x, 0, z)].name or nil
				if v then
					rose_count = rose_count + 1
					local vm = nodes[key(-1 - x, 0, z)] and nodes[key(-1 - x, 0, z)].name or nil
					local vz = nodes[key(x, 0, -80 - z)] and nodes[key(x, 0, -80 - z)].name or nil
					local vr = nodes[key(-1 - x, 0, -80 - z)] and nodes[key(-1 - x, 0, -80 - z)].name or nil
					if vm ~= v then mx_err = mx_err + 1 end
					if vz ~= v then mz_err = mz_err + 1 end
					if vr ~= v then r2_err = r2_err + 1 end
				end
			end
		end
		T.eq(rose_count, 34, "Foyer compass rose has all 34 inlaid tiles")
		T.eq(mx_err, 0, "Foyer compass rose exact E-W mirror across x = -0.5")
		T.eq(mz_err, 0, "Foyer compass rose exact N-S mirror across z = -40")
		T.eq(r2_err, 0, "Foyer compass rose exact 2-fold rotation about (-0.5, -40)")
		for _, cx in ipairs({ -6, 5 }) do
			for dx = -1, 1 do
				for dz = -3, 3 do
					for y = 1, 2 do
						T.eq(get(cx + dx, y, -40 + dz), "air",
							"Foyer compass rose island headroom clear at " .. (cx + dx) .. "," .. y .. "," .. (-40 + dz))
					end
				end
			end
		end
		-- Sculpture-axis floor accents remain aligned with Fluorite (-12,-40) & Pyrite (12,-40).
		T.eq(get(-12, 0, -34), "crystalminer:mosaic_4", "Foyer W sculpture-axis floor accent")
		T.eq(get(12, 0, -34), "crystalminer:mosaic_4", "Foyer E sculpture-axis floor accent")
	end
	T.eq(get(-14, 1, -32), "crystalminer:slate", "Foyer slate vitrine W")
	T.eq(get(14, 2, -32), "crystalminer:display_case", "Foyer slate vitrine E case")

	-- Gallery 1: Displays A-D sightlines & /goto symmetry_gate (0,1,-12) strictly clear; promenade along z=-10..-9
	for _, sx in ipairs({ -21, -7, 7, 21 }) do
		for z = -25, -11 do
			for y = 1, 4 do T.eq(get(sx, y, z), "air", "G1 display sightline clear " .. sx .. "," .. y .. "," .. z) end
		end
	end
	T.eq(get(0, 1, -12), "air", "/goto symmetry_gate clear")
	T.eq(get(0, 2, -12), "air", "/goto symmetry_gate head clear")
	T.eq(get(0, 1, -9), "crystalminer:bench", "G1 central promenade bench")
	T.eq(get(-54, 1, -9), "crystalminer:bench", "G1 west wing promenade bench")
	T.eq(get(54, 1, -9), "crystalminer:bench", "G1 east wing promenade bench")

	-- Gallery 2: all 12 history panel 2-block viewing corridors strictly clear
	for _, pz in ipairs(G2.panel_z) do
		for dz = -2, 2 do
			for y = 1, 4 do
				T.eq(get(-59, y, pz + dz), "air", "G2 west panel corridor clear -59," .. y .. "," .. (pz + dz))
				T.eq(get(-58, y, pz + dz), "air", "G2 west panel corridor clear -58," .. y .. "," .. (pz + dz))
				T.eq(get(-18, y, pz + dz), "air", "G2 east panel corridor clear -18," .. y .. "," .. (pz + dz))
				T.eq(get(-17, y, pz + dz), "air", "G2 east panel corridor clear -17," .. y .. "," .. (pz + dz))
			end
		end
	end
	T.eq(get(-53, 1, 14), "crystalminer:table", "G2 west study alcove table")
	T.eq(get(-23, 1, 14), "crystalminer:table", "G2 east study alcove table")

	-- Gallery 3: central viewing aisle x=7..15, z=2..48 is 100% OPEN (every y=1..20) & all 6 atomic model/stele zones clear!
	for x = 7, 15 do
		for z = 2, 48 do
			for y = 1, 20 do
				T.eq(get(x, y, z), "air", "G3 central viewing aisle open at " .. x .. "," .. y .. "," .. z)
			end
		end
	end
	local AT = content.museum.at
	for i, ex in ipairs(content.museum.exhibits) do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local size = 2 * ex.n + 1
		local sx, sz = AT[1] + 4 + col * 23, AT[3] + 8 + row * 26
		local x0, z0 = sx + math.floor((19 - size) / 2), sz
		for x = x0 - 1, x0 + size do
			for z = z0 - 1, z0 + size do
				for y = 1, 19 do
					T.eq(get(x, y, z), "air", "G3 model footprint clear (" .. ex.id .. ") at " .. x .. "," .. y .. "," .. z)
				end
			end
		end
		-- Clue & steles row (z0 - 3)
		for x = x0 - 4, x0 + ex.n do
			for y = 1, 4 do
				T.eq(get(x, y, z0 - 3), "air", "G3 stele/clue clear (" .. ex.id .. ") at " .. x .. "," .. y .. "," .. (z0 - 3))
			end
		end
	end
	T.eq(get(-14, 1, 10), "crystalminer:table", "G3 west perimeter study desk")
	T.eq(get(57, 1, 37), "crystalminer:table", "G3 east perimeter study desk")
	T.eq(get(0, 18, 22), "crystalminer:lantern", "G3 hanging skylight lantern drop")

	-- Portal Hall: Continent Directory Desk at z=66 with interact='continent_atlas', seating gardens clear of side exhibit portals
	for x = -2, 2 do
		T.eq(get(x, 1, 66), "crystalminer:cafe_counter", "Portal Hall Directory Desk at " .. x .. ",66")
		local m = metas[key(x, 1, 66)]
		T.eq(m and m.interact, "continent_atlas", "Directory Desk wired to continent_atlas")
	end
	for _, ez in ipairs({ 65, 75, 85 }) do
		for dz = -2, 2 do
			for y = 1, 6 do
				for _, ex in ipairs({ -59, -58, -57, 57, 58, 59 }) do
					T.eq(get(ex, y, ez + dz), "air", "Portal Hall side exhibit clear at " .. ex .. "," .. y .. "," .. (ez + dz))
				end
			end
		end
	end
	-- Portal pads at z=87..89 strictly clear
	for x = -57, 57 do
		for z = 85, 89 do
			for y = 1, 6 do T.eq(get(x, y, z), "air", "Portal Hall portal approach clear " .. x .. "," .. y .. "," .. z) end
		end
	end
end)

---------------------------------------------------------------------------- 14. Formspec UI Hygiene & Anti-Clipping Guards

T.run("Formspec UI hygiene: zero bgcolor[...;true], zero clipped buttons, zero overlaps across all modals", function()
	local function utf8_len(s)
		local n = 0
		for _ in tostring(s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
		return n
	end
	local function unescape(s) return (s:gsub("\\(.)", "%1")) end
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

	-- 1. Zero bgcolor[...;true] across every Lua file in mods/crystalminer/
	local p_ls = assert(io.popen("ls mods/crystalminer/*.lua"))
	local lua_files = p_ls:read("*a")
	p_ls:close()
	local file_count = 0
	for path in lua_files:gmatch("[^\r\n]+") do
		file_count = file_count + 1
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:find("bgcolor%[[^%]]*;true%]") == nil,
			path .. " must not use bgcolor[...;true] (leaves formspec window transparent in formspec_version[4])")
	end
	T.ok(file_count >= 50, "scanned all crystalminer Lua modules (" .. file_count .. ")")

	-- 2. Every button in every state of every modal passes anti-clipping and zero-overlap checks
	local all_read = {}
	for _, bk in ipairs(B.list) do all_read[bk.id] = true end
	local cases = {
		{ "bragg:lab", I.bragg_formspec(I.default_bragg_state()) },
		{ "bragg:ref", I.bragg_formspec({ tab = "ref", d = 2.5, theta = 30, source = "cu", n = 1, notice = "" }) },
		{ "shop", I.unit_cell_shop_formspec("gemstone_vault", "Equipped!") },
		{ "maze_finish", I.maze_finish_formspec(14.5, 14.5, true) },
		{ "stage_demo", I.stage_demo_formspec("roto_bar4", "Running") },
		{ "notebook:?", I.mystery_notebook_formspec(I.default_notebook()) },
		{ "notebook:yes", I.mystery_notebook_formspec({ r2 = "yes", r3 = "no", r4 = "yes", mv = "no", mh = "yes", inv = "yes", cnt = 48 }) },
		{ "geode:chal", I.geode_lab_formspec({ tab = "challenge", target_idx = 3, step_hardness = true, step_cleavage = true, step_habit = true, solved = true }) },
		{ "books:cat:all", B.catalog_formspec({ read_map = all_read, read_count = 14, highlight = all_read }) },
		{ "books:cat:empty", B.catalog_formspec({}) },
	}
	for _, s in ipairs(I.LAUE_SAMPLES) do
		cases[#cases + 1] = { "diff:" .. s.id, I.diffractometer_formspec(s.id, true, 1) }
	end
	for _, d in ipairs(I.CAFE_DRINKS) do
		cases[#cases + 1] = { "cafe:" .. d.id, I.cafe_formspec(d.id, true) }
	end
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
		cases[#cases + 1] = { "atlas:cont:t" .. tier, I.continent_atlas_formspec({ x = 1040, y = 1, z = 1040 }, tier, "Locked") }
	end
	for _, bk in ipairs(B.list) do
		cases[#cases + 1] = { "book:" .. bk.id, B.book_formspec(bk.id, 2, { read_map = all_read, read_count = 14 }) }
	end

	local checked_buttons = 0
	for _, c in ipairs(cases) do
		local tag, fs = c[1], c[2]
		T.ok(fs:find("bgcolor%[[^%]]*;true%]") == nil, tag .. " has solid modal bgcolor")
		local btns = parse_buttons(fs)
		local sz_w, sz_h = fs:match("size%[([^,]+),([^%]]+)%]")
		sz_w, sz_h = tonumber(sz_w), tonumber(sz_h)
		for idx, b in ipairs(btns) do
			checked_buttons = checked_buttons + 1
			local need = b.chars * 0.160 + 0.30
			T.ok(b.w and b.w >= need, string.format(
				"%s button '%s' clips text: w=%.2f < need=%.2f (chars=%d, label=%q)",
				tag, b.name, b.w or -1, need, b.chars, b.label))
			if not b.scroll and sz_w and sz_h then
				T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= sz_w + 0.01 and b.y + b.h <= sz_h + 0.01,
					string.format("%s button '%s' stays inside modal bounds", tag, b.name))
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
	end
	T.ok(checked_buttons >= 500, "verified >= 500 formspec buttons (" .. checked_buttons .. ")")
end)

---------------------------------------------------------------------------- 15. Typography, Plain-English Glosses & Modal Polish

T.run("R2 typography ('Café Lattice', ≠, °), plain-English glosses, ch_stat height, and Synchrotron/Bragg preservation", function()
	-- 1. Zero "Cafe Lattice", "!=", or " deg" across Café Menu, Bragg Quick Ref, and Glasshouse formspecs:
	local cafe_idle = I.cafe_formspec(nil, false)
	T.ok(cafe_idle:find("Café Lattice", 1, true) ~= nil, "idle Café Menu uses accented Café Lattice")
	T.eq(cafe_idle:find("Cafe Lattice", 1, true), nil, "idle Café Menu has zero unaccented Cafe Lattice")
	for _, d in ipairs(I.CAFE_DRINKS) do
		local fs = I.cafe_formspec(d.id, true)
		T.eq(fs:find("!=", 1, true), nil, d.id .. " Café drink card has zero programmer !=")
		T.eq(fs:find(" deg", 1, true), nil, d.id .. " Café drink card has zero plain ' deg'")
		T.ok(fs:find("°", 1, true) ~= nil or fs:find("≠", 1, true) ~= nil, d.id .. " uses typographic ≠ / °")
	end

	local env = make_mock_env()
	local alice = env.add_player("alice")
	env.cm.open_cafe_menu("alice")
	env.dispatch_fields(alice.obj, I.FORMS.cafe, { order_triclinic_cortado = "x" })
	T.ok(env.says[#env.says].msg:find("[Café Lattice]", 1, true) ~= nil, "Café order chat uses [Café Lattice]")
	T.eq(env.says[#env.says].msg:find("[Cafe Lattice]", 1, true), nil, "Café order chat has zero [Cafe Lattice]")

	for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do
		local fs = I.glasshouse_formspec(tp.id)
		T.eq(fs:find(" deg", 1, true), nil, tp.id .. " Glasshouse card has zero plain ' deg'")
		T.ok(fs:find("°", 1, true) ~= nil, tp.id .. " Glasshouse card uses ° symbol")
	end

	-- 2. Glasshouse Topic 5 (nautilus_quartz_spirals) de-duplicates summary vs detail while keeping all key terms:
	local naut = I.GLASSHOUSE_BY_ID.nautilus_quartz_spirals
	T.ok(naut.summary ~= naut.detail, "Topic 5 summary and detail are distinct")
	T.eq(naut.detail:find("superimposes its mirror twin", 1, true), nil,
		"Topic 5 detail does not repeat summary's 3D shell flip explanation")
	T.ok(naut.detail:find("P3_1 2 1", 1, true) ~= nil and naut.detail:find("P3_2 2 1", 1, true) ~= nil,
		"Topic 5 detail preserves quartz P3_1 2 1 / P3_2 2 1 screw axes")

	-- 3. Plain-English glosses in Diffractometer & Geode Lab + expanded ch_stat banner height (1.02):
	local diff_fs = I.diffractometer_formspec("nacl", false, 0)
	T.ok(diff_fs:find("In plain English:", 1, true) ~= nil and diff_fs:find("Zero-Order Laue Zone (ZOLZ)", 1, true) ~= nil,
		"Diffractometer includes 1-sentence plain-English ZOLZ/SAED gloss")

	local geo_cat_fs = I.geode_lab_formspec({ tab = "catalog", selected = "amethyst_quartz" })
	T.ok(geo_cat_fs:find("Field terms:", 1, true) ~= nil
		and geo_cat_fs:find("conchoidal", 1, true) ~= nil
		and geo_cat_fs:find("vitreous", 1, true) ~= nil,
		"Geode Lab catalog includes 1-sentence plain-English field-term gloss")

	local geo_chal_fs = I.geode_lab_formspec({
		tab = "challenge", target_idx = 1, step_hardness = true, step_cleavage = true, step_habit = true, solved = true,
		notice = "Exact match! It is Amethyst Quartz (SiO2 (Fe3+), P3_1 2 1 / P3_2 2 1) — click Next Specimen > to try another!",
	})
	T.ok(geo_chal_fs:find("box[0.35,2.50;15.90,1.02;", 1, true) ~= nil,
		"Geode Lab challenge banner expanded to h=1.02 so 150-char match banners never clip")

	-- 4. Preserved Synchrotron & Bragg Lab exact readout strings:
	local sync124 = I.synchrotron_formspec(I.default_synchrotron_state())
	T.ok(sync124:find("0.9999 A", 1, true) ~= nil
		and sync124:find("1.5406 A", 1, true) ~= nil
		and sync124:find("0.7093 A", 1, true) ~= nil
		and sync124:find("CODATA 2018", 1, true) ~= nil,
		"Synchrotron preserves exact 0.9999 A, 1.5406 A, 0.7093 A, and CODATA 2018 strings")
	local sync25 = I.synchrotron_formspec({ energy_idx = 7, plane_id = "lysozyme", theta_max = 60 })
	T.ok(sync25:find("0.4959 A", 1, true) ~= nil, "Synchrotron preserves exact 0.4959 A at 25 keV")
	local bragg_def = I.bragg_formspec(I.default_bragg_state())
	T.ok(bragg_def:find("X-ray tube wavelength λ — Cu-Kα (1.54 Å):", 1, true) ~= nil,
		"Bragg Lab preserves exact X-ray tube wavelength λ — Cu-Kα (1.54 Å): label")
end)

T.finish()
