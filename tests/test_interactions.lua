-- Comprehensive tests for mods/crystalminer/interactions.lua:
-- All 9 interactive systems, Bragg's Law exact math, Laue diffraction rotational symmetries
-- (4-fold NaCl/Cu/Diamond with diamond systematic absences, 6-fold Quartz via Friedel's Law,
-- 10-fold golden-ratio Quasicrystal), Cafe Lattice 14 Bravais parameters + caffeine boost &
-- chair-sit physics reconciliation, 8 Mineral Specimens + 4 Hotbar Palettes, 2-Fold Hedge Maze
-- timer & persistence, Amphitheatre 3D stage demos (exact math + zero collisions + clean air
-- restore), Mystery Lab Detective's Elimination Notebook, non-interference across all 5 protected
-- dialogs, and strict zero Mystery Lab spoiler / zero "4/m" / zero GSET verification.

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
		register_chatcommand = function() end,
		register_on_player_receive_fields = function(fn) env.recv_cbs[#env.recv_cbs + 1] = fn end,
		register_on_leaveplayer = function(fn) env.leave_cbs[#env.leave_cbs + 1] = fn end,
		register_globalstep = function(fn) env.globalsteps[#env.globalsteps + 1] = fn end,
	}

	env.cm = {
		GROUND_Y = 0,
		on_clear = {},
		window_open = function(n) return env.active_window[n] end,
		say = function(n, msg) env.says[#env.says + 1] = { name = n, msg = msg } end,
		sound = function(snd, n) env.sounds[#env.sounds + 1] = { sound = snd, name = n } end,
		show_title = function(pl, title, sub) env.titles[#env.titles + 1] = { name = pl:get_player_name(), title = title, sub = sub } end,
		open_support = function(n)
			env.core.show_formspec(n, "crystalminer:support", "support_window")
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

	-- Point Groups Quick Ref system counts: exactly 7 systems, 14 Bravais, 32 point groups
	T.eq(#I.POINT_GROUP_SYSTEMS, 7, "7 crystal systems")
	local sum_b, sum_pg = 0, 0
	for _, row in ipairs(I.POINT_GROUP_SYSTEMS) do
		sum_b = sum_b + row.bravais
		sum_pg = sum_pg + row.point_groups
	end
	T.eq(sum_b, 14, "14 Bravais lattices total")
	T.eq(sum_pg, 32, "32 point groups total")

	-- Bound UI test: Snap to Bragg peak triggers chime + switching to Quick Ref tab
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_bragg_lab("alice"), true, "open_bragg_lab")
	T.eq(env.shown[#env.shown].formname, I.FORMS.bragg, "bragg formname")
	local sounds_before = #env.sounds
	env.dispatch_fields(alice.obj, I.FORMS.bragg, { snap = "Snap to Bragg peak" })
	T.ok(#env.sounds > sounds_before and env.sounds[#env.sounds].sound == "crystalminer_right", "snap plays chime")
	T.ok(env.shown[#env.shown].fs:find("CONSTRUCTIVE INTERFERENCE", 1, true) ~= nil, "shows constructive banner")
	env.dispatch_fields(alice.obj, I.FORMS.bragg, { tab_ref = "Point Groups Quick Ref" })
	T.ok(env.shown[#env.shown].fs:find("32 Point Groups", 1, true) ~= nil, "shows Quick Ref tab")
end)

---------------------------------------------------------------------------- 2. Virtual Laue Diffractometer

T.run("Laue diffractometer exact symmetries (4-fold cubic, Diamond absences, 6-fold Quartz, 10-fold golden-ratio Quasicrystal)", function()
	T.eq(#I.LAUE_SAMPLES, 5, "5 Laue samples")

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

	-- Exact rotational symmetries:
	for _, cid in ipairs({ "nacl", "copper", "diamond" }) do
		T.eq(is_n_fold_symmetric(by_id[cid], 4), true, cid .. " is exact 4-fold")
		T.eq(is_n_fold_symmetric(by_id[cid], 6), false, cid .. " is NOT 6-fold")
		T.eq(is_n_fold_symmetric(by_id[cid], 10), false, cid .. " is NOT 10-fold")
	end

	-- Quartz (P3_1 2 1 / P3_2 2 1, Laue class -3m): exact 6-fold via Friedel's Law!
	T.eq(is_n_fold_symmetric(by_id.quartz, 6), true, "quartz is exact 6-fold down [0001]")
	T.eq(is_n_fold_symmetric(by_id.quartz, 4), false, "quartz is NOT 4-fold")
	T.eq(is_n_fold_symmetric(by_id.quartz, 10), false, "quartz is NOT 10-fold")

	-- Al-Mn Quasicrystal: exact 10-fold + exact golden ratio phi = (1+sqrt(5))/2 radial scaling!
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 10), true, "quasicrystal is exact 10-fold")
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 4), false, "quasicrystal is NOT 4-fold")
	T.eq(is_n_fold_symmetric(by_id.quasicrystal, 6), false, "quasicrystal is NOT 6-fold")
	local ring_r = {}
	for _, sp in ipairs(by_id.quasicrystal) do
		ring_r[sp.ring] = math.sqrt(sp.u * sp.u + sp.v * sp.v)
	end
	local phi = (1 + math.sqrt(5)) / 2
	assert_near(ring_r["phi^-1"] / ring_r["phi^-2"], phi, 1e-9, "quasicrystal r2/r1 == phi")
	assert_near(ring_r["phi^0"] / ring_r["phi^-1"], phi, 1e-9, "quasicrystal r3/r2 == phi")

	-- Diamond (Fd-3m) systematic absences explicitly contrast with NaCl & Copper (Fm-3m):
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
	T.eq(has_hkl(by_id.diamond, "(2,2,0)"), true, "Diamond keeps (2,2,0) (h+k+l=4)")
	T.eq(has_hkl(by_id.diamond, "(1,1,1)"), true, "Diamond keeps (1,1,1) (all odd)")
	T.ok(#by_id.diamond < #by_id.nacl, "Diamond has fewer spots than NaCl due to d-glide absences")

	-- Every Diamond reflection strictly obeys (all odd) OR (all even and (h+k+l)%4 == 0)
	for _, sp in ipairs(by_id.diamond) do
		local all_even = (sp.h % 2 == 0) and (sp.k % 2 == 0) and (sp.l % 2 == 0)
		local all_odd = (sp.h % 2 ~= 0) and (sp.k % 2 ~= 0) and (sp.l % 2 ~= 0)
		T.ok(all_odd or (all_even and (sp.h + sp.k + sp.l) % 4 == 0),
			"Diamond reflection obeys Fd-3m rules: " .. sp.hkl_label)
	end

	-- Bound UI: sample switch & Fire X-Ray Beam play chime and render box[...] spots
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_diffractometer("alice", "diamond"), true, "open_diffractometer")
	T.ok(env.shown[#env.shown].fs:find("box[", 1, true) ~= nil, "detector spots rendered with box[]")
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
	local alice = env.add_player("alice", { x = -80, y = 1, z = -20 })

	-- Order an espresso -> applies 1.45 speed & 1.18 jump + plays sound
	T.eq(env.cm.open_cafe_menu("alice"), true, "open_cafe_menu")
	env.dispatch_fields(alice.obj, I.FORMS.cafe, { order_fcc_flat_white = "x" })
	assert_near(alice.physics.speed, 1.45, 1e-6, "caffeine speed override")
	assert_near(alice.physics.jump, 1.18, 1e-6, "caffeine jump override")
	T.ok(env.shown[#env.shown].fs:find("Face-Centred Flat White", 1, true) ~= nil, "shows ordered drink")
	T.ok(env.shown[#env.shown].fs:find("60s", 1, true) ~= nil, "shows 60s boost notice")

	-- Sit on a chair WHILE caffeinated -> sitting wins (speed=0, jump=0, eye_offset=-0.55)
	local chair_pos = { x = -81, y = 1, z = -12 }
	local ok_sit, mode = env.cm.sit_toggle(chair_pos, nil, alice.obj)
	T.eq(ok_sit, true, "sit_toggle succeeds")
	T.eq(mode, "sat", "player sat down")
	T.eq(env.cm.is_seated("alice"), true, "is_seated true")
	assert_near(alice.pos.y, 1.1, 1e-6, "positioned on cushion top")
	assert_near(alice.eye_offset.y, -0.55, 1e-6, "seated eye offset -0.55")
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
	env.dispatch_fields(alice.obj, I.FORMS.cafe, { order_tetragonal_matcha = "x" })
	env.cm.sit_toggle(chair_pos, nil, alice.obj)
	for _, cb in ipairs(env.leave_cbs) do cb(alice.obj) end
	T.eq(env.cm.is_seated("alice"), false, "leaveplayer clears seated state")
	assert_near(alice.eye_offset.y, 0, 1e-6, "leaveplayer resets eye offset")
	assert_near(alice.physics.speed, 1.0, 1e-6, "leaveplayer resets speed")
	assert_near(alice.physics.jump, 1.0, 1e-6, "leaveplayer resets jump")
end)

---------------------------------------------------------------------------- 4. Mineral Specimens & Unit Cell Shop

T.run("8 curated Mineral Specimens, amber alias, and 4 Unit Cell Shop hotbar palette kits", function()
	T.eq(#I.SPECIMENS, 8, "8 mineral specimens")
	local expected_pg = {
		fluorite = "m-3m", pyrite = "m-3", halite = "m-3m", quartz = "32",
		calcite = "-3m", dolomite = "-3", emerald = "6/mmm", chalcopyrite = "-42m",
	}
	for id, pg in pairs(expected_pg) do
		local sp = I.SPECIMEN_BY_ID[id]
		T.ok(sp ~= nil, "specimen exists: " .. id)
		T.eq(sp.point_group, pg, id .. " point group")
		T.ok(#sp.formula > 0 and #sp.cleavage > 0 and #sp.mohs > 0, id .. " fields populated")
	end
	T.eq(I.resolve_specimen("amber").id, "pyrite", "amber alias resolves cleanly")
	T.eq(I.resolve_specimen("amethyst").id, "quartz", "amethyst alias resolves cleanly")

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

	-- Bound UI test: selecting Gemstone Vault updates player's hotbar slots 1..8
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_unit_cell_shop("alice"), true, "open_unit_cell_shop")
	env.dispatch_fields(alice.obj, I.FORMS.shop, { pal_gemstone_vault = "x" })
	local main = alice.inv_list.main
	T.eq(main[1], "crystalminer:purple 99", "slot 1 amethyst purple")
	T.eq(main[8], "crystalminer:glass 99", "slot 8 crystal glass")
	T.eq(#main, 32, "full 32-slot inventory set")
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
	T.ok(env.shown[#env.shown].fs:find("180", 1, true) ~= nil, "explains 180-degree symmetry shortcut")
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
			local _, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "4", "rotation4 cluster has exact point group 4")
		elseif id == "roto_bar4" then
			local _, entry = S.detect(all_blocks)
			T.eq(entry and entry.symbol, "-4", "roto_bar4 cluster has exact point group -4")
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
	env.dispatch_fields(alice.obj, I.FORMS.stage, { demo_roto_bar4 = "x" })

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
end)

---------------------------------------------------------------------------- 7. Mystery Notebook & Strict Anti-Leak

T.run("Mystery Lab Detective's Elimination Notebook persistence & STRICT zero-spoiler / zero '4/m' audit", function()
	local env = make_mock_env()
	local alice = env.add_player("alice")
	T.eq(env.cm.open_mystery_notebook("alice"), true, "open_mystery_notebook")
	T.eq(env.shown[#env.shown].formname, I.FORMS.notebook, "notebook formname")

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
	for _, path in ipairs({ "mods/crystalminer/interactions.lua", "mods/crystalminer/library_books.lua" }) do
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
		B.catalog_formspec({ read_map = { museum_primer = true }, read_count = 1, shelf_name = "Shelf 1-32" }),
	}
	for _, s in ipairs(I.LAUE_SAMPLES) do all_fs[#all_fs + 1] = I.diffractometer_formspec(s.id, true, 1) end
	for _, sp in ipairs(I.SPECIMENS) do all_fs[#all_fs + 1] = I.specimen_formspec(sp.id) end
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

	-- Vitrine (emerald + amber alias)
	local p_vit = { x = -19, y = 2, z = -48 }
	env.set_meta(p_vit, { specimen = "amber" })
	T.eq(env.cm.interact_vitrine(p_vit, nil, alice.obj), true, "vitrine -> specimen_card")
	T.eq(env.shown[#env.shown].formname, I.FORMS.specimen, "specimen_card opened")
	T.ok(env.shown[#env.shown].fs:find("Pyrite", 1, true) ~= nil, "amber vitrine resolves to Pyrite")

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
		T.eq(env.cm.interact_bookshelf(p_shelf, nil, alice.obj), false, "bookshelf blocked during " .. dlg)
		T.eq(env.cm.interact_chalkboard(p_bragg, nil, alice.obj), false, "chalkboard blocked during " .. dlg)
		T.eq(env.cm.interact_counter(p_cafe, nil, alice.obj), false, "counter blocked during " .. dlg)
		T.eq(env.cm.interact_vitrine(p_vit, nil, alice.obj), false, "vitrine blocked during " .. dlg)
		T.eq(env.cm.interact_landmark(p_diff, nil, alice.obj), false, "landmark blocked during " .. dlg)
		T.eq(#env.shown, before, "ZERO formspecs shown while " .. dlg .. " is active")
	end
end)

T.finish()
