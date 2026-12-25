-- Interactive gameplay systems for crystalminer's museum, campus, and symmetry worlds:
--   1. Interactive Bookshelves (delegating to library_books.lua Reader's Passport & open_shelf)
--   2. Chalkboard Bragg's Law Lab & Point Groups Quick Ref (crystalminer:bragg_lab)
--   3. X-Ray Observatory Zero-Layer Reciprocal-Space (ZOLZ) Diffractometer (crystalminer:diffractometer)
--   4. Café Lattice 14 Bravais Lattices Espresso Menu + 60s Caffeine Boost (crystalminer:cafe_menu)
--   5. Unit Cell Shop & 11 Mineral/Mineraloid Specimen Vitrines + 4 Hotbar Palettes (specimen_card, unit_cell_shop)
--   6. 2-Fold Hedge Maze Timed Challenge + Personal Best & 180° Symmetry Explanation
--   7. Symmetry Amphitheatre Live 3D Stage Demos (6 live stepped symmetry operations)
--   8. Sittable Chairs & Benches (cm.sit_toggle with Jump/Sneak stand-up & physics reconciliation)
--   9. Mystery Lab Detective's Elimination Notebook (spoiler-free student observation log)
--  10. Synchrotron X-Ray Beamline Console (crystalminer:synchrotron_lab, CODATA 2018 hc/E)
--  11. Underground Crystal Mine Mineral Identifier & 3-Step Field Challenge (crystalminer:geode_lab)
--  12. Botanical & Natural Symmetry Conservatory Guide (crystalminer:glasshouse_guide)
--  13. 5x5 Symmetry Continent Atlas (crystalminer:continent_atlas) & Mine Cage Elevator
--
-- Pure Lua math, catalogs, formspec builders, and state machines when required outside Luanti;
-- binds cleanly to `core` and `crystalminer` when loaded inside Luanti. Zero global writes,
-- strict non-interference with all 5 protected dialogs, and strict zero Mystery Lab spoilers.

local deps = ...
local initial_storage = type(deps) == "table" and deps.storage or nil

local UI
do
	local cm_g = rawget(_G, "crystalminer")
	local core_g = rawget(_G, "core")
	if type(cm_g) == "table" and type(cm_g.load) == "function" then
		UI = cm_g.load("ui_theme")
	elseif type(core_g) == "table" and type(core_g.get_modpath) == "function" then
		local mp = core_g.get_modpath("crystalminer")
		if mp then UI = assert(loadfile(mp .. "/ui_theme.lua"))() end
	end
	if not UI then UI = require("ui_theme") end
end

local I = {}

I.FORMS = {
	bragg = "crystalminer:bragg_lab",
	diffractometer = "crystalminer:diffractometer",
	cafe = "crystalminer:cafe_menu",
	specimen = "crystalminer:specimen_card",
	shop = "crystalminer:unit_cell_shop",
	stage = "crystalminer:stage_demo",
	notebook = "crystalminer:mystery_notebook",
	maze_finish = "crystalminer:maze_finish",
	synchrotron = "crystalminer:synchrotron_lab",
	geode_lab = "crystalminer:geode_lab",
	glasshouse = "crystalminer:glasshouse_guide",
	continent_atlas = "crystalminer:continent_atlas",
}

-- Active assessment, quiz, prediction, and Gallery 3 clue dialogs that must never be overwritten.
I.BLOCKED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

I.MAZE_BEST_PREFIX = "maze_best:"
I.NOTEBOOK_PREFIX = "mystery_notes:"
I.CAFFEINE_DURATION = 60
I.CAFFEINE_PHYSICS = { speed = 1.45, jump = 1.18 }
I.NORMAL_PHYSICS = { speed = 1.0, jump = 1.0 }
I.SIT_PHYSICS = { speed = 0, jump = 0 }
I.SIT_EYE_OFFSET = { x = 0, y = -5.5, z = 0 }
I.STAND_EYE_OFFSET = { x = 0, y = 0, z = 0 }

I.PHI = (1 + math.sqrt(5)) / 2

function I.is_blocked_window(formname)
	return type(formname) == "string" and I.BLOCKED_FORMS[formname] == true
end

function I.can_open(name, window_open_fn)
	local active = type(window_open_fn) == "function" and window_open_fn(name) or nil
	if I.is_blocked_window(active) then
		return false, "Finish your active quiz, test, clue, or prediction first.", active
	end
	return true, nil, active
end

local function pure_formspec_escape(s)
	return (tostring(s or ""):gsub("\\", "\\\\"):gsub("%[", "\\["):gsub("%]", "\\]"):gsub(";", "\\;"):gsub(",", "\\,"))
end

function I.formspec_escape(s)
	local c = rawget(_G, "core")
	if c and c.formspec_escape then return c.formspec_escape(tostring(s or "")) end
	return pure_formspec_escape(s)
end

local function ht_escape(s)
	return I.formspec_escape((tostring(s or ""):gsub("\\", "\\\\"):gsub("<", "\\<"):gsub(">", "\\>")))
end

local function round_to(val, step)
	return math.floor(val / step + 0.5) * step
end

local function clamp(val, lo, hi)
	if val < lo then return lo end
	if val > hi then return hi end
	return val
end

---------------------------------------------------------------------------- 2. Bragg's Law Lab

I.BRAGG_LIMITS = {
	d_min = 1.5,
	d_max = 5.0,
	d_step = 0.25,
	theta_min = 10.0,
	theta_max = 80.0,
	n_min = 1,
	n_max = 3,
	tol = 0.12,
}

I.XRAY_SOURCES = {
	{ id = "mo", label = "Mo-Kα (0.71 Å)", short = "Mo-Kα", lambda = 0.71, note = "Short wavelength: packs higher-order peaks into smaller angles." },
	{ id = "cu", label = "Cu-Kα (1.54 Å)", short = "Cu-Kα", lambda = 1.54, note = "Workhorse laboratory X-ray source for minerals and salts." },
	{ id = "cr", label = "Cr-Kα (2.29 Å)", short = "Cr-Kα", lambda = 2.29, note = "Longer wavelength: spreads low-angle reflections widely apart." },
}

I.XRAY_BY_ID = {}
for _, src in ipairs(I.XRAY_SOURCES) do
	I.XRAY_BY_ID[src.id] = src
end

-- Exact 7 crystal systems, 14 Bravais lattices, and 32 crystallographic point groups (counts exact;
-- representative examples chosen from museum exhibits with zero Mystery Lab spoilers).
I.POINT_GROUP_SYSTEMS = {
	{
		system = "Triclinic",
		cell = "a ≠ b ≠ c; alpha ≠ beta ≠ gamma",
		bravais = 1,
		centring = "P",
		point_groups = 2,
		examples = "1, -1",
	},
	{
		system = "Monoclinic",
		cell = "a ≠ b ≠ c; alpha = gamma = 90°, beta ≠ 90°",
		bravais = 2,
		centring = "P, C",
		point_groups = 3,
		examples = "2, m, 2/m (gypsum)",
	},
	{
		system = "Orthorhombic",
		cell = "a ≠ b ≠ c; alpha = beta = gamma = 90°",
		bravais = 4,
		centring = "P, C, I, F",
		point_groups = 3,
		examples = "222, mm2, mmm (olivine)",
	},
	{
		system = "Tetragonal",
		cell = "a = b ≠ c; alpha = beta = gamma = 90°",
		bravais = 2,
		centring = "P, I",
		point_groups = 7,
		examples = "4, -4, 422, 4mm, -42m (chalcopyrite)",
	},
	{
		system = "Trigonal",
		cell = "Hex axes (P: a=b≠c, gamma=120°) or rhombohedral (R: a=b=c, alpha=beta=gamma≠90°)",
		bravais = 1,
		centring = "R (unique hR) or shared hex P (hP)",
		point_groups = 5,
		examples = "3, -3 (dolomite, R), 32 (quartz, hex P), 3m, -3m (calcite, R)",
	},
	{
		system = "Hexagonal",
		cell = "a = b ≠ c; alpha = beta = 90°, gamma = 120°",
		bravais = 1,
		centring = "P",
		point_groups = 7,
		examples = "6, -6, 622, 6mm, -62m, 6/mmm (emerald)",
	},
	{
		system = "Cubic",
		cell = "a = b = c; alpha = beta = gamma = 90°",
		bravais = 3,
		centring = "P, I, F",
		point_groups = 5,
		examples = "23, m-3 (pyrite), 432, -43m, m-3m (halite, fluorite)",
	},
}

--- Exact Bragg's Law evaluation: 2 * d * sin(theta) = n * lambda.
-- Returns { d, theta, lambda, n, lhs, rhs, delta, theta_exact, possible, match }.
function I.bragg_eval(d_angstrom, theta_deg, lambda_angstrom, order_n)
	local d = tonumber(d_angstrom) or 2.5
	local theta = tonumber(theta_deg) or 20.0
	local lambda = tonumber(lambda_angstrom) or 1.54
	local n = math.max(1, math.floor(tonumber(order_n) or 1))
	local lhs = 2 * d * math.sin(math.rad(theta))
	local rhs = n * lambda
	local theta_exact = nil
	if d > 0 and rhs >= 0 then
		local ratio = rhs / (2 * d)
		if ratio >= 0 and ratio <= 1 then
			theta_exact = math.deg(math.asin(ratio))
		end
	end
	local delta = math.abs(lhs - rhs)
	local match = (theta_exact ~= nil and d > 0 and lambda > 0 and delta <= I.BRAGG_LIMITS.tol)
	return {
		d = d,
		theta = theta,
		lambda = lambda,
		n = n,
		lhs = lhs,
		rhs = rhs,
		delta = delta,
		theta_exact = theta_exact,
		possible = theta_exact ~= nil,
		match = match,
	}
end

function I.default_bragg_state()
	return {
		tab = "lab",
		d = 2.5,
		theta = 30.0,
		source = "cu",
		n = 1,
		notice = "Tune spacing d, angle θ, X-ray source, or order n until 2d sin θ = nλ — or click Snap to Bragg peak.",
	}
end

function I.step_bragg(state, fields)
	local st = {
		tab = (state and state.tab) or "lab",
		d = (state and state.d) or 2.5,
		theta = (state and state.theta) or 30.0,
		source = (state and state.source) or "cu",
		n = (state and state.n) or 1,
		notice = (state and state.notice) or "",
	}
	if type(fields) ~= "table" then return st, "ignore", false end
	if fields.quit then return st, "close", false end
	local changed = false
	if fields.tab_lab then
		st.tab = "lab"
		changed = true
	elseif fields.tab_ref then
		st.tab = "ref"
		changed = true
	end
	if fields.d_dec then
		st.d = clamp(round_to(st.d - I.BRAGG_LIMITS.d_step, 0.05), I.BRAGG_LIMITS.d_min, I.BRAGG_LIMITS.d_max)
		changed = true
	elseif fields.d_inc then
		st.d = clamp(round_to(st.d + I.BRAGG_LIMITS.d_step, 0.05), I.BRAGG_LIMITS.d_min, I.BRAGG_LIMITS.d_max)
		changed = true
	elseif fields.th_dec5 then
		st.theta = clamp(round_to(st.theta - 5, 0.1), I.BRAGG_LIMITS.theta_min, I.BRAGG_LIMITS.theta_max)
		changed = true
	elseif fields.th_dec1 then
		st.theta = clamp(round_to(st.theta - 1, 0.1), I.BRAGG_LIMITS.theta_min, I.BRAGG_LIMITS.theta_max)
		changed = true
	elseif fields.th_inc1 then
		st.theta = clamp(round_to(st.theta + 1, 0.1), I.BRAGG_LIMITS.theta_min, I.BRAGG_LIMITS.theta_max)
		changed = true
	elseif fields.th_inc5 then
		st.theta = clamp(round_to(st.theta + 5, 0.1), I.BRAGG_LIMITS.theta_min, I.BRAGG_LIMITS.theta_max)
		changed = true
	elseif fields.src_mo then
		st.source = "mo"
		changed = true
	elseif fields.src_cu then
		st.source = "cu"
		changed = true
	elseif fields.src_cr then
		st.source = "cr"
		changed = true
	elseif fields.n_1 then
		st.n = 1
		changed = true
	elseif fields.n_2 then
		st.n = 2
		changed = true
	elseif fields.n_3 then
		st.n = 3
		changed = true
	elseif fields.snap then
		local src = I.XRAY_BY_ID[st.source] or I.XRAY_SOURCES[2]
		local ev = I.bragg_eval(st.d, st.theta, src.lambda, st.n)
		if not ev.possible then
			st.snap_rejected = true
			st.notice = string.format(
				"No Bragg peak exists here: nλ = %.2f Å exceeds 2d = %.2f Å (sin θ > 1). Try larger d, lower n, or shorter λ.",
				ev.rhs, 2 * st.d)
		elseif ev.theta_exact < I.BRAGG_LIMITS.theta_min or ev.theta_exact > I.BRAGG_LIMITS.theta_max then
			st.snap_rejected = true
			st.notice = string.format(
				"Exact Bragg angle θ = %.1f° lies outside the 10°–80° goniometer range. Try adjusting d, n, or X-ray tube.",
				ev.theta_exact)
		else
			st.theta = round_to(ev.theta_exact, 0.1)
			st.notice = string.format("Snapped to exact Bragg peak at θ = %.2f°!", ev.theta_exact)
		end
		changed = true
	end
	if not changed then return st, "ignore", false end
	local src = I.XRAY_BY_ID[st.source] or I.XRAY_SOURCES[2]
	local ev = I.bragg_eval(st.d, st.theta, src.lambda, st.n)
	if not fields.snap then
		if ev.match then
			st.notice = string.format("Waves reinforce in phase! Path difference matches nλ within %.3f Å (±0.12 Å tolerance).", ev.delta)
		elseif not ev.possible then
			st.notice = string.format("nλ (%.2f Å) exceeds maximum path difference 2d (%.2f Å). Try larger d, lower n, or shorter λ.", ev.rhs, 2 * st.d)
		else
			local dir_hint = (st.theta < ev.theta_exact) and "raise θ toward" or "lower θ toward"
			st.notice = string.format("Off-peak by %.2f Å — %s %.2f° (or click Snap to Bragg peak).", ev.delta, dir_hint, ev.theta_exact)
		end
	end
	local chime = (st.tab == "lab") and (not st.snap_rejected) and ev.match == true
	return st, "update", chime
end

function I.bragg_formspec(state)
	local st = state or I.default_bragg_state()
	local src = I.XRAY_BY_ID[st.source] or I.XRAY_SOURCES[2]
	local ev = I.bragg_eval(st.d, st.theta, src.lambda, st.n)
	local is_lab = st.tab ~= "ref"
	local fs = {
		UI.preamble(16.2, 11.2),
		UI.header(16.2, "Chalkboard: Bragg's Law Lab",
			"X-ray interference workbench  |  <b>2d sin θ = nλ</b>",
			{ sub_raw = true, close_name = "close" }),
		is_lab and UI.style_primary("tab_lab") or UI.style_primary("tab_ref"),
		"button[0.35,1.65;4.20,0.68;tab_lab;Bragg's Law Lab]",
		"button[4.75,1.65;4.60,0.68;tab_ref;Point Groups Quick Ref]",
	}

	if is_lab then
		local show_match = ev.match and not st.snap_rejected
		local banner_col = show_match and UI.CARD_OK or (ev.possible and UI.CARD_WARN or UI.CARD_ERR)
		local status_txt = show_match
			and "<style size=17 color=" .. UI.OK_TEXT .. "><b>CONSTRUCTIVE INTERFERENCE — BRAGG PEAK!</b></style>"
			or (ev.possible
				and (st.snap_rejected
					and "<style size=17 color=" .. UI.WARN_TEXT .. "><b>BRAGG PEAK OUTSIDE GONIOMETER RANGE (10°–80°)</b></style>"
					or "<style size=17 color=" .. UI.WARN_TEXT .. "><b>DESTRUCTIVE INTERFERENCE (Off-Peak)</b></style>")
				or "<style size=17 color=" .. UI.ERR_TEXT .. "><b>NO DIFFRACTION POSSIBLE (nλ " .. UI.ht_esc(">") .. " 2d)</b></style>")
		local exact_str = ev.possible and string.format("%.2f°", ev.theta_exact) or "none (sin θ > 1)"

		-- Left: Visual atomic-plane spacing + path-difference bar diagram.
		fs[#fs + 1] = "box[0.35,2.48;7.50,7.28;" .. UI.WELL .. "]"
		fs[#fs + 1] = "label[0.60,2.78;" .. I.formspec_escape("Crystal Plane Spacing Diagram (d = " .. string.format("%.2f Å", st.d) .. ")") .. "]"
		local spacing = 0.55 + ((st.d - 1.5) / 3.5) * 0.72
		for row = 0, 3 do
			local py = 3.40 + row * spacing
			if py <= 6.95 then
				fs[#fs + 1] = string.format("box[0.70,%.2f;6.80,0.06;#396E8AFF]", py)
				for col = 0, 6 do
					fs[#fs + 1] = string.format("box[%.2f,%.2f;0.24,0.24;#7DD3FCFF]", 0.90 + col * 1.0, py - 0.09)
				end
			end
		end
		-- Path-length comparison bars (LHS vs RHS).
		local max_bar = 10.0
		local lhs_w = clamp((ev.lhs / max_bar) * 6.5, 0.15, 6.5)
		local rhs_w = clamp((ev.rhs / max_bar) * 6.5, 0.15, 6.5)
		local lhs_col = ev.match and "#5EEAD4FF" or "#60A5FAFF"
		fs[#fs + 1] = "label[0.65,7.40;" .. I.formspec_escape(string.format("Path diff  2d sin θ = %.3f Å", ev.lhs)) .. "]"
		fs[#fs + 1] = "box[0.65,7.68;6.50,0.34;" .. UI.CARD_DARK .. "]"
		fs[#fs + 1] = string.format("box[0.65,7.68;%.2f,0.34;%s]", lhs_w, lhs_col)
		fs[#fs + 1] = "label[0.65,8.30;" .. I.formspec_escape(string.format("Target     nλ       = %.3f Å", ev.rhs)) .. "]"
		fs[#fs + 1] = "box[0.65,8.58;6.50,0.34;" .. UI.CARD_DARK .. "]"
		fs[#fs + 1] = string.format("box[0.65,8.58;%.2f,0.34;#FBBF24FF]", rhs_w)
		fs[#fs + 1] = "label[0.65,9.32;" .. I.formspec_escape("Exact Bragg angle: " .. exact_str .. "   |   Tolerance: ±0.12 Å") .. "]"

		-- Right: Interactive parameter controls.
		fs[#fs + 1] = "box[8.10,2.48;7.75,7.28;" .. UI.PANEL .. "]"
		fs[#fs + 1] = "box[8.25,2.66;7.45,1.25;" .. banner_col .. "]"
		fs[#fs + 1] = "hypertext[8.45,2.78;7.05,1.05;status;<global size=13 color=" .. UI.TEXT .. ">"
			.. status_txt .. "\n" .. ht_escape(st.notice) .. "]"

		-- d spacing steppers
		fs[#fs + 1] = "label[8.25,4.28;" .. I.formspec_escape(string.format("Interplanar spacing d:  %.2f Å  (1.50 – 5.00 Å)", st.d)) .. "]"
		fs[#fs + 1] = "button[8.25,4.55;1.80,0.68;d_dec;- 0.25 Å]"
		fs[#fs + 1] = "button[10.25,4.55;1.80,0.68;d_inc;+ 0.25 Å]"

		-- theta steppers
		fs[#fs + 1] = "label[8.25,5.58;" .. I.formspec_escape(string.format("Grazing angle θ:  %.1f°  (10° – 80°)", st.theta)) .. "]"
		fs[#fs + 1] = "button[8.25,5.85;1.60,0.68;th_dec5;-5°]"
		fs[#fs + 1] = "button[10.00,5.85;1.50,0.68;th_dec1;-1°]"
		fs[#fs + 1] = "button[11.65,5.85;1.50,0.68;th_inc1;+1°]"
		fs[#fs + 1] = "button[13.30,5.85;1.60,0.68;th_inc5;+5°]"

		-- X-ray source selector
		fs[#fs + 1] = "label[8.25,6.88;" .. I.formspec_escape("X-ray tube wavelength λ — " .. src.label .. ":") .. "]"
		for idx, item in ipairs(I.XRAY_SOURCES) do
			local bx = 8.25 + (idx - 1) * 2.51
			if item.id == st.source then
				fs[#fs + 1] = UI.style_primary("src_" .. item.id)
			end
			local btn_lbl = string.format("%s %.2f Å", item.short, item.lambda)
			fs[#fs + 1] = string.format("button[%.2f,7.15;2.43,0.68;src_%s;%s]", bx, item.id, I.formspec_escape(btn_lbl))
		end

		-- Diffraction order n
		fs[#fs + 1] = "label[8.25,8.16;" .. I.formspec_escape("Diffraction order n (1..3):") .. "]"
		for ord = 1, 3 do
			local bx = 8.25 + (ord - 1) * 1.33
			if ord == st.n then
				fs[#fs + 1] = UI.style_primary("n_" .. ord)
			end
			fs[#fs + 1] = string.format("button[%.2f,8.42;1.25,0.68;n_%d;n = %d]", bx, ord, ord)
		end

		-- Snap learning button
		fs[#fs + 1] = UI.style_accent("snap")
		fs[#fs + 1] = "button[12.26,8.42;3.44,0.68;snap;Snap to Bragg peak]"

		fs[#fs + 1] = "box[0.35,9.94;15.50,0.88;" .. UI.PANEL .. "]"
		fs[#fs + 1] = "hypertext[0.55,10.14;15.10,0.52;tip;<global size=13 color=" .. UI.SUB .. "><b>Physics tip:</b> " .. ht_escape(src.note) .. "]"
	else
		-- Tab 2: Point Groups Quick Ref (7 systems, 14 Bravais lattices, 32 point groups; ZERO Mystery Lab spoilers).
		local lines = {
			"<global size=14 color=" .. UI.TEXT .. ">",
			"<style size=18 color=" .. UI.INFO_TEXT .. "><b>The 7 Crystal Systems, 14 Bravais Lattices & 32 Point Groups</b></style>\n",
			"In 3D periodic crystals, only 1-, 2-, 3-, 4-, and 6-fold rotations fit a repeating lattice (25 of the 32 point groups fit crystalminer's cubic block grid).\n\n",
		}
		for _, row in ipairs(I.POINT_GROUP_SYSTEMS) do
			lines[#lines + 1] = string.format(
				"<b>%s</b>  (%d Bravais: %s  |  %d point groups) — %s\n   <i>Examples:</i> %s\n",
				ht_escape(row.system), row.bravais, ht_escape(row.centring),
				row.point_groups, ht_escape(row.cell), ht_escape(row.examples))
		end
		lines[#lines + 1] = "\n<style size=16 color=" .. UI.TITLE .. "><b>Hermann-Mauguin Symbol Key</b></style>\n"
		lines[#lines + 1] = "<b>1, 2, 3, 4, 6</b>: n-fold rotation (turn by 360°/n)   |   <b>m</b>: mirror plane   |   <b>-1</b>: inversion centre\n"
		lines[#lines + 1] = "<b>-3, -4, -6</b>: rotoinversion (rotate then invert)   |   <b>/</b>: mirror perpendicular to axis (as in 2/m or 6/mmm)\n"
		lines[#lines + 1] = "<b>Total counts:</b> 7 crystal systems  |  14 Bravais lattices  |  32 point groups  |  230 space groups."

		fs[#fs + 1] = "box[0.35,2.48;15.50,8.34;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.65,2.70;14.90,7.90;ref_body;" .. table.concat(lines) .. "]"
	end

	return table.concat(fs)
end

---------------------------------------------------------------------------- 3. Zero-Layer Reciprocal-Space (ZOLZ) Diffractometer

I.LAUE_SAMPLES = {
	{
		id = "nacl",
		name = "Rock Salt (NaCl)",
		formula = "NaCl",
		space_group = "Fm-3m",
		laue_class = "m-3m",
		zone_axis = "[001] ZOLZ (hk0)",
		symmetry_fold = 4,
		color = "#6EE7F9",
		absent_note = "FCC [001] zero layer (hk0, l = 0): F-centring requires h, k, l all-even or all-odd, so l = 0 allows only even (h,k,0) spots (all-odd {111} peaks lie off this plane, e.g. (1,-1,1) on [110] ZOLZ where |F| = 4|f_Na - f_Cl| is weak). Every (h,k,0) spot here — including (2,0,0), (4,2,0), and (6,0,0) — diffracts strongly with F = 4(f_Na + f_Cl).",
		friedel_note = "Centrosymmetric cubic Laue class m-3m: exact 4-fold (4mm) symmetry on the [001] hk0 zero-layer reciprocal slice matches the cube's 4-fold axis.",
	},
	{
		id = "copper",
		name = "Copper (Cu)",
		formula = "Cu",
		space_group = "Fm-3m",
		laue_class = "m-3m",
		zone_axis = "[001] ZOLZ (hk0)",
		symmetry_fold = 4,
		color = "#FDBA74",
		absent_note = "Monatomic FCC [001] zero layer (hk0, l = 0): every even (h,k,0) reflection — including (2,0,0), (2,2,0), (4,0,0), (4,2,0), and (6,0,0) — diffracts strongly with F = 4 * f_Cu. Compare these 36 spots directly against Diamond's 20!",
		friedel_note = "Exact 4-fold (4mm) [001] ZOLZ symmetry; in real space Cu has a smaller unit cell (a = 3.615 A vs NaCl 5.640 A), so its reciprocal lattice spacing 1/a is wider in inverse angstroms.",
	},
	{
		id = "diamond",
		name = "Diamond (C)",
		formula = "C",
		space_group = "Fd-3m",
		laue_class = "m-3m",
		zone_axis = "[001] ZOLZ (hk0)",
		symmetry_fold = 4,
		color = "#C4B5FD",
		absent_note = "Fd-3m d-glide absences on [001] ZOLZ (hk0, l = 0): besides F-centring (h, k even), the diamond d-glide requires h + k = 4n! Thus 16 FCC hk0 spots — including (2,0,0), (4,2,0), and (6,0,0) — are SYSTEMATICALLY ABSENT, leaving (2,2,0), (4,0,0), (4,4,0), and (6,2,0).",
		friedel_note = "Exact 4-fold (4mm) [001] ZOLZ symmetry. In 3D, Diamond's Wyckoff 8a two-carbon basis at (0,0,0) & (1/4,1/4,1/4) additionally extinguishes general all-even reflections with h+k+l ≠ 4n (such as (2,2,2)), while all-odd {111} peaks lie off l = 0 (e.g. (1,-1,1) on [110] ZOLZ).",
	},
	{
		id = "quartz",
		name = "Alpha-Quartz (SiO2)",
		formula = "SiO2",
		space_group = "P3_1 2 1 / P3_2 2 1",
		laue_class = "-3m (3D [0001] Laue: 3m)",
		zone_axis = "[0001] ZOLZ (hk.0)",
		symmetry_fold = 6,
		color = "#F472B6",
		absent_note = "Hexagonal zero-layer reciprocal slice (hk.0, i = -(h+k), l = 0) down [0001]: 36 sharp spots form concentric 6-fold (6mm) rings on this 2D precession / SAED section.",
		friedel_note = "Friedel's Law on l = 0 vs 3D Laue: Quartz is chiral trigonal (point group 32). On the 2D hk.0 zero layer, Friedel inversion pairs (h,k,i,0) with (-h,-k,-i,0), yielding exact 6-fold (6mm) slice symmetry. By contrast, a true 3D polychromatic [0001] X-ray Laue photo samples l > 0 (Friedel sends l to -l, not +l) and has 3-fold (3m) symmetry — distinguishing trigonal -3m from hexagonal 6/mmm!",
	},
	{
		id = "quasicrystal",
		name = "Al-Mn Quasicrystal",
		formula = "Al86Mn14",
		space_group = "Icosahedral (non-periodic)",
		laue_class = "m-3-5 (icosahedral; -5 axis)",
		zone_axis = "5-fold axis SAED ZOLZ",
		symmetry_fold = 10,
		color = "#FDE047",
		absent_note = "No periodic unit cell! In Dan Shechtman's 1982 TEM electron diffraction (SAED) zero-layer slice perpendicular to a 5-fold axis, sharp spots form 10-fold (10mm) rings whose radii scale by the golden ratio phi = (1 + sqrt(5))/2 = 1.6180...",
		friedel_note = "Important distinction: icosahedral m-3-5 (order 120) has six -5 rotoinversion axes and ZERO proper 10-fold rotation axes! A 3D polychromatic Laue photo along a 5-fold axis has 5-fold (5m) symmetry; on this 2D SAED zero layer, Friedel's Law pairs +g and -g in the plane to produce the famous 10-fold (10mm) pattern (Nobel 2011).",
	},
}

I.LAUE_BY_ID = {}
for _, s in ipairs(I.LAUE_SAMPLES) do
	I.LAUE_BY_ID[s.id] = s
end

local function generate_cubic_spots(sample_id)
	local spots = {}
	local scale = 6.8
	-- Strictly the [001] Zero-Order Laue Zone (hk0, l = 0) on orthonormal cubic reciprocal basis
	-- a* = (1, 0), b* = (0, 1). F-centring on l = 0 allows only even h, k; Fd-3m d-glide adds h+k = 4n.
	for h = -6, 6, 2 do
		for k = -6, 6, 2 do
			local l = 0
			local r2 = h * h + k * k
			if r2 > 0 and r2 <= 40 then
				local allow = true
				if sample_id == "diamond" and ((h + k) % 4 ~= 0) then
					allow = false
				end
				if allow then
					local base_i = math.max(0.35, 1.0 - 0.014 * r2)
					if sample_id == "nacl" then
						base_i = math.min(0.98, base_i + 0.04)
					elseif sample_id == "diamond" then
						base_i = math.min(0.94, base_i + 0.02)
					end
					local lbl = string.format("(%d,%d,%d)", h, k, l)
					spots[#spots + 1] = {
						u = h / scale,
						v = k / scale,
						intensity = base_i,
						hkl_label = lbl,
						hkl = lbl,
						h = h, k = k, l = l,
					}
				end
			end
		end
	end
	return spots
end

local function generate_quartz_spots()
	-- Zero-layer [0001] reciprocal hexagonal slice (hk.0, l = 0): a* = (1, 0), b* = (1/2, sqrt(3)/2).
	-- Norm squared in reciprocal space is h^2 + h*k + k^2. Exact 6-fold (6mm) on the l = 0 ZOLZ slice.
	local spots = {}
	local s3_half = math.sqrt(3) / 2
	local scale = 3.3
	for h = -3, 3 do
		for k = -3, 3 do
			local q2 = h * h + h * k + k * k
			if q2 > 0 and q2 <= 9 then
				local u = (h + 0.5 * k) / scale
				local v = (k * s3_half) / scale
				local intensity = math.max(0.38, 1.02 - 0.065 * q2)
				local i_idx = -(h + k)
				local lbl = string.format("(%d,%d,%d,0)", h, k, i_idx)
				spots[#spots + 1] = {
					u = u,
					v = v,
					intensity = intensity,
					hkl_label = lbl,
					hkl = lbl,
					h = h, k = k, i = i_idx, l = 0,
				}
			end
		end
	end
	return spots
end

local function generate_quasicrystal_spots()
	-- Exact 10-fold icosahedral diffraction rings with golden-ratio radial scaling:
	-- r2 / r1 = phi, r3 / r2 = phi, plus half-step 10-fold secondary star ring r4 = r1 * 2*cos(18 deg).
	local spots = {}
	local phi = I.PHI
	local r3 = 0.90
	local r2 = r3 / phi
	local r1 = r2 / phi
	local r4 = r1 * 2 * math.cos(math.rad(18))
	local rings = {
		{ name = "phi^-2", r = r1, offset = 0,  intensity = 0.62 },
		{ name = "phi^-1", r = r2, offset = 0,  intensity = 0.96 },
		{ name = "phi^0",  r = r3, offset = 0,  intensity = 0.86 },
		{ name = "star",   r = r4, offset = 18, intensity = 0.52 },
	}
	for _, ring in ipairs(rings) do
		for idx = 0, 9 do
			local ang = math.rad(idx * 36 + ring.offset)
			local lbl = string.format("%s[%d]", ring.name, idx)
			spots[#spots + 1] = {
				u = ring.r * math.cos(ang),
				v = ring.r * math.sin(ang),
				intensity = ring.intensity,
				hkl_label = lbl,
				hkl = lbl,
				ring = ring.name,
				radius = ring.r,
			}
		end
	end
	return spots
end

--- Generates exact 2D diffraction spots `{ { u, v, intensity, hkl_label }, ... }` for sample_id
-- in { "nacl", "copper", "diamond", "quartz", "quasicrystal" }.
function I.laue_spots(sample_id)
	local id = type(sample_id) == "string" and sample_id:lower() or "nacl"
	if not I.LAUE_BY_ID[id] then id = "nacl" end
	if id == "quartz" then return generate_quartz_spots() end
	if id == "quasicrystal" then return generate_quasicrystal_spots() end
	return generate_cubic_spots(id)
end

function I.diffractometer_formspec(sample_id, beam_fired, scan_count)
	local id = (type(sample_id) == "string" and I.LAUE_BY_ID[sample_id]) and sample_id or "nacl"
	local sample = I.LAUE_BY_ID[id]
	local spots = I.laue_spots(id)
	local scans = math.max(0, math.floor(tonumber(scan_count) or 0))
	local fs = {
		UI.preamble(16.6, 11.2),
		UI.header(16.6, "X-Ray Observatory — Reciprocal-Space (ZOLZ) Viewer",
			"Compare zero-layer (ZOLZ / SAED) diffraction patterns across 5 crystal specimens.",
			{ close_name = "close" }),
		UI.style_accent("fire_beam"),
	}

	-- Left: Detector panel, pitch-dark detector plate, & dedicated X-Ray Beam shutter bar.
	fs[#fs + 1] = "box[0.35,1.68;7.55,9.14;" .. UI.PANEL .. "]"
	local px, py, psize = 0.50, 1.84, 7.25
	local cx, cy = px + psize / 2, py + psize / 2
	local radius = 3.15
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", px, py, psize, psize, UI.WELL)
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,0.03;#1D283EFF]", px + 0.25, cy, psize - 0.50)
	fs[#fs + 1] = string.format("box[%.2f,%.2f;0.03,%.2f;#1D283EFF]", cx, py + 0.25, psize - 0.50)
	fs[#fs + 1] = string.format("box[%.2f,%.2f;0.24,0.24;#334155FF]", cx - 0.12, cy - 0.12)
	for _, sp in ipairs(spots) do
		local sz = 0.12 + sp.intensity * 0.16
		local sx = cx + sp.u * radius - sz / 2
		local sy = cy - sp.v * radius - sz / 2
		local alpha = math.floor(clamp(120 + sp.intensity * 135, 120, 255))
		local col = string.format("%s%02X", sample.color, alpha)
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", sx, sy, sz, sz, col)
	end
	fs[#fs + 1] = "box[0.50,9.24;7.25,1.42;" .. UI.CARD_DARK .. "]"
	fs[#fs + 1] = "hypertext[0.66,9.36;3.82,1.18;plate_stat;<global size=13 color=" .. UI.SUB .. ">"
		.. string.format("<b>Detector:</b> %d reflections\n<b>Symmetry:</b> %d-fold\n<b>Beam scans:</b> %d",
			#spots, sample.symmetry_fold, scans) .. "]"
	fs[#fs + 1] = "button[4.58,9.55;3.05,0.80;fire_beam;Fire X-Ray Beam]"

	-- Right: Sample picker (5 crystal specimens) & scientific analysis panel.
	fs[#fs + 1] = "box[8.10,1.68;8.15,9.14;" .. UI.PANEL .. "]"
	fs[#fs + 1] = "label[8.30,1.94;Select Crystal Specimen (5):]"
	for idx, item in ipairs(I.LAUE_SAMPLES) do
		local col_idx = (idx - 1) % 2
		local row_idx = math.floor((idx - 1) / 2)
		local bx = 8.30 + col_idx * 3.92
		local by = 2.26 + row_idx * 0.82
		if item.id == id then
			fs[#fs + 1] = UI.style_primary("sample_" .. item.id)
		end
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.78,0.70;sample_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.name))
	end

	local beam_banner = beam_fired
		and "<style color=" .. UI.OK_TEXT .. "><b>X-ray pulse recorded — diffraction plate updated!</b></style>\n\n"
		or ""
	local info = "<global size=13 color=" .. UI.TEXT .. ">"
		.. beam_banner
		.. "<style size=17 color=" .. UI.TITLE .. "><b>" .. ht_escape(sample.name) .. "</b></style>   (" .. ht_escape(sample.formula) .. ")\n"
		.. "<b>Space group:</b> " .. ht_escape(sample.space_group)
		.. "   |   <b>Laue class:</b> " .. ht_escape(sample.laue_class) .. "\n"
		.. "<b>Beam axis:</b> " .. ht_escape(sample.zone_axis)
		.. "   |   <b>Plate symmetry:</b> " .. sample.symmetry_fold .. "-fold   |   <b>Spots:</b> " .. #spots .. "\n"
		.. "<i>In plain English: a Zero-Order Laue Zone (ZOLZ) slice is a flat 2D X-ray or electron (SAED) snapshot where missing spots reveal hidden glides or cell centring.</i>\n\n"
		.. "<style color=" .. UI.INFO_TEXT .. "><b>Systematic Absences & Pattern Structure</b></style>\n"
		.. ht_escape(sample.absent_note) .. "\n\n"
		.. "<style color=" .. UI.INFO_TEXT .. "><b>Friedel's Law & Symmetry Note</b></style>\n"
		.. ht_escape(sample.friedel_note)
	fs[#fs + 1] = "box[8.30,4.80;7.72,5.84;" .. UI.WELL .. "]"
	fs[#fs + 1] = "hypertext[8.52,5.00;7.28,5.44;diff_info;" .. info .. "]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 4. Café Lattice Espresso Menu

-- 6 drinks covering all 7 crystal systems & 14 Bravais lattices (1 + 2 + 4 + 2 + 2 + 3 = 14).
I.CAFE_DRINKS = {
	{
		id = "triclinic_cortado",
		name = "Triclinic Cortado",
		system = "Triclinic",
		bravais_count = 1,
		centring = "P",
		params = "a ≠ b ≠ c, alpha ≠ beta ≠ gamma",
		note = "No 90-degree corners anywhere — poured boldly off-kilter.",
	},
	{
		id = "monoclinic_macchiato",
		name = "Monoclinic Macchiato",
		system = "Monoclinic",
		bravais_count = 2,
		centring = "P, C",
		params = "a ≠ b ≠ c, alpha = gamma = 90°, beta ≠ 90°",
		note = "One tilted beta angle and a silky 2/m foam swirl.",
	},
	{
		id = "orthorhombic_americano",
		name = "Orthorhombic Americano",
		system = "Orthorhombic",
		bravais_count = 4,
		centring = "P, C, I, F",
		params = "a ≠ b ≠ c, alpha = beta = gamma = 90°",
		note = "All four Bravais centring types packed into one crisp 90-degree mug.",
	},
	{
		id = "tetragonal_matcha",
		name = "Tetragonal Matcha",
		system = "Tetragonal",
		bravais_count = 2,
		centring = "P, I",
		params = "a = b ≠ c, alpha = beta = gamma = 90°",
		note = "Square base, stretched c-axis — whisked with exact 4-fold poise.",
	},
	{
		id = "trigonal_hexagonal_latte",
		name = "Trigonal/Hexagonal Honey Latte",
		system = "Trigonal & Hexagonal",
		bravais_count = 2,
		centring = "R (rhombohedral hR) + P (primitive hexagonal hP, shared by trigonal & hexagonal)",
		params = "hR: a=b=c, alpha=beta=gamma≠90° (calcite) | hP: a=b≠c, alpha=beta=90°, gamma=120° (quartz & emerald)",
		note = "Two Bravais lattices (hR and hP) serve both crystal systems: calcite uses R, while trigonal quartz (P3_1 2 1) and hexagonal emerald share P (strictly zero 5-fold pastries!).",
	},
	{
		id = "fcc_flat_white",
		name = "Face-Centred Flat White",
		system = "Cubic",
		bravais_count = 3,
		centring = "P, I, F",
		params = "a = b = c, alpha = beta = gamma = 90°",
		note = "Close-packed 12-neighbour microfoam (Fm-3m) — Copper and NaCl's favourite brew.",
	},
}

I.CAFE_BY_ID = {}
for _, d in ipairs(I.CAFE_DRINKS) do
	I.CAFE_BY_ID[d.id] = d
end

function I.cafe_formspec(ordered_id, boost_active)
	local sel = (type(ordered_id) == "string" and I.CAFE_BY_ID[ordered_id]) or nil
	local fs = {
		UI.preamble(16.0, 10.6),
		UI.header(16.0, "Café Lattice — 14 Bravais Lattices Espresso Menu",
			"6 blends spanning all 7 crystal systems & 14 Bravais lattices (+60s boost).",
			{ title_color = UI.ACCENT.cafe, close_name = "close" }),
		"box[0.35,1.68;15.30,4.82;" .. UI.PANEL .. "]",
	}
	for idx, drink in ipairs(I.CAFE_DRINKS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.55 + col * 7.55
		local by = 1.88 + row * 1.48
		if sel and sel.id == drink.id then
			fs[#fs + 1] = UI.style_accent("order_" .. drink.id)
		end
		local title = string.format("%s\n%s · %d Bravais", drink.name, drink.system, drink.bravais_count)
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.35,1.26;order_%s;%s]",
			bx, by, drink.id, I.formspec_escape(title))
	end

	fs[#fs + 1] = "box[0.35,6.70;15.30,3.52;" .. UI.WELL .. "]"
	local detail
	if sel then
		local boost_line = boost_active
			and "<style color=" .. UI.OK_TEXT .. "><b>Caffeine boost active for 60s! (+45% walk speed, +18% jump height)</b></style>\n"
			or ""
		detail = "<global size=14 color=" .. UI.TEXT .. ">"
			.. boost_line
			.. "<style size=18 color=" .. UI.ACCENT.cafe .. "><b>Now Serving: " .. ht_escape(sel.name) .. "</b></style>\n"
			.. "<b>Crystal system:</b> " .. ht_escape(sel.system)
			.. "   |   <b>Bravais lattices:</b> " .. sel.bravais_count .. " (" .. ht_escape(sel.centring) .. ")\n"
			.. "<b>Unit cell parameters:</b> " .. ht_escape(sel.params) .. "\n"
			.. "<i>" .. ht_escape(sel.note) .. "</i>"
	else
		detail = "<global size=14 color=" .. UI.SUB .. ">"
			.. "Click any blend above to brew your cup, inspect its Bravais lattice parameters, and enjoy a 60-second caffeine boost around campus!\n\n"
			.. "<i>House rule (crystallographic restriction): Café Lattice serves 1-, 2-, 3-, 4-, and 6-fold pastries only. Five-fold croissants violate periodic lattice law.</i>"
	end
	fs[#fs + 1] = "hypertext[0.65,6.92;14.70,3.10;cafe_info;" .. detail .. "]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 5. Mineral Specimens & Unit Cell Shop

I.SPECIMENS = {
	{
		id = "fluorite",
		name = "Fluorite",
		short = "Fluorite",
		shop_label = "Fluorite (CaF2)",
		formula = "CaF2",
		system = "Cubic",
		point_group = "m-3m",
		space_group = "Fm-3m",
		cleavage = "Perfect octahedral {111} in 4 directions",
		mohs = "4",
		color = "#67E8F9",
		note = "Grows as cubes or purple octahedra depending on temperature, yet always splits into sharp octahedra along {111}.",
	},
	{
		id = "pyrite",
		name = "Pyrite (Fool's Gold)",
		short = "Pyrite",
		shop_label = "Pyrite (FeS2)",
		formula = "FeS2",
		system = "Cubic",
		point_group = "m-3",
		space_group = "Pa-3",
		cleavage = "Indistinct {001}; conchoidal to uneven fracture",
		mohs = "6 - 6.5",
		color = "#FBBF24",
		note = "Fine striations run at 90 degrees on adjacent cube faces — proving pyrite lacks 4-fold symmetry and has point group m-3, not m-3m!",
	},
	{
		id = "halite",
		name = "Halite (Rock Salt)",
		short = "Halite",
		shop_label = "Halite (NaCl)",
		formula = "NaCl",
		system = "Cubic",
		point_group = "m-3m",
		space_group = "Fm-3m",
		cleavage = "Perfect cubic {001} in 3 directions at 90°",
		mohs = "2.5",
		color = "#E2E8F0",
		note = "Solved by W. H. and W. L. Bragg in 1913: every Na+ sits symmetrically surrounded by 6 Cl- neighbours on an FCC lattice.",
	},
	{
		id = "quartz",
		name = "Alpha-Quartz",
		short = "Quartz",
		shop_label = "Quartz (SiO2)",
		formula = "SiO2",
		system = "Trigonal",
		point_group = "32",
		space_group = "P3_1 2 1 / P3_2 2 1",
		cleavage = "None (conchoidal fracture)",
		mohs = "7",
		color = "#C084FC",
		note = "Genuinely chiral: left- and right-handed helices built around 3_1 and 3_2 screw axes rotate polarized light in opposite senses.",
	},
	{
		id = "calcite",
		name = "Calcite (Iceland Spar)",
		short = "Calcite",
		shop_label = "Calcite (CaCO3)",
		formula = "CaCO3",
		system = "Trigonal",
		point_group = "-3m",
		space_group = "R-3c",
		cleavage = "Perfect rhombohedral {10-14} (morphological {10-11}) in 3 directions",
		mohs = "3",
		color = "#FDE68A",
		note = "Hauy dropped a calcite crystal around 1781 and noticed identical rhombohedral shards — launching modern unit-cell theory.",
	},
	{
		id = "dolomite",
		name = "Dolomite",
		short = "Dolomite",
		shop_label = "Dolomite (R-3)",
		formula = "CaMg(CO3)2",
		system = "Trigonal",
		point_group = "-3",
		space_group = "R-3",
		cleavage = "Perfect rhombohedral {10-14} (morphological {10-11}) in 3 directions",
		mohs = "3.5 - 4",
		color = "#F9A8D4",
		note = "Replacing half of calcite's calcium layers with ordered magnesium breaks calcite's R-3c c-glide planes (and rotates the carbonate groups off the 2-fold axes), lowering symmetry from -3m to -3.",
	},
	{
		id = "emerald",
		name = "Emerald (Green Beryl)",
		short = "Emerald",
		shop_label = "Emerald (Beryl)",
		formula = "Be3Al2Si6O18 (Cr3+)",
		system = "Hexagonal",
		point_group = "6/mmm",
		space_group = "P6/mcc",
		cleavage = "Imperfect basal {0001}",
		mohs = "7.5 - 8",
		color = "#34D399",
		note = "Six-membered silicate rings stack into six-sided hexagonal prisms; trace chromium ions impart emerald's vivid green.",
	},
	{
		id = "chalcopyrite",
		name = "Chalcopyrite",
		short = "Chalcopyrite",
		shop_label = "Chalcopyrite (-42m)",
		formula = "CuFeS2",
		system = "Tetragonal",
		point_group = "-42m",
		space_group = "I-42d",
		cleavage = "Poor {011}; uneven fracture",
		mohs = "3.5 - 4",
		color = "#F59E0B",
		note = "Ordered Cu and Fe cations double the cubic sphalerite cell along c, showcasing an exact -4 rotoinversion axis.",
	},
	{
		id = "gypsum",
		name = "Gypsum",
		short = "Gypsum",
		shop_label = "Gypsum (2/m)",
		formula = "CaSO4·2H2O",
		system = "Monoclinic",
		point_group = "2/m",
		space_group = "C2/c",
		luster = "Pearly on {010}, vitreous elsewhere",
		cleavage = "Perfect {010} sheets; distinct {100} and {011}",
		mohs = "2",
		color = "#F1F5F9",
		note = "Defines Mohs hardness 2: water layers between CaSO4 sheets create perfect {010} cleavage in monoclinic C2/c (ITA #15), forming glassy selenite blades and classic swallowtail twins.",
	},
	{
		id = "olivine",
		name = "Olivine",
		short = "Olivine",
		shop_label = "Olivine (mmm)",
		formula = "(Mg,Fe)2SiO4",
		system = "Orthorhombic",
		point_group = "mmm",
		space_group = "Pnma",
		luster = "Vitreous (olive-green)",
		cleavage = "Poor {010} and {100}; brittle conchoidal fracture",
		mohs = "6.5 - 7",
		color = "#84CC16",
		note = "Upper-mantle silicate and gem peridot: isolated SiO4 tetrahedra linked by Mg2+/Fe2+ crystallize in orthorhombic Pnma (ITA #62, point group mmm) as vitreous olive-green crystals.",
	},
	{
		id = "amber",
		name = "Amber",
		short = "Amber",
		badge = "amorphous",
		shop_label = "Amber (mineraloid)",
		formula = "Fossilized tree resin (C10H16O)n",
		system = "Amorphous (mineraloid)",
		point_group = "None (amorphous)",
		space_group = "None — non-crystalline organic resin",
		luster = "Resinous (warm honey-gold)",
		cleavage = "None (smooth conchoidal fracture)",
		mohs = "2 - 2.5",
		color = "#D97706",
		note = "Amber is an amorphous organic mineraloid, not a crystal: cross-linked resin polymers solidify with no repeating crystal lattice or unit cell, producing a broad X-ray halo instead of sharp Bragg peaks.",
	},
}

I.SPECIMEN_BY_ID = {}
for _, sp in ipairs(I.SPECIMENS) do
	I.SPECIMEN_BY_ID[sp.id] = sp
end

I.SPECIMEN_ALIASES = {
	gold = "pyrite",
	amethyst = "quartz",
	purple = "quartz",
	cyan = "fluorite",
	salt = "halite",
	green = "emerald",
	beryl = "emerald",
	pink = "dolomite",
	selenite = "gypsum",
	peridot = "olivine",
	resin = "amber",
}

function I.resolve_specimen(id, pos)
	if type(id) == "string" and id ~= "" then
		local key = id:match("^%s*(.-)%s*$"):lower()
		if I.SPECIMEN_BY_ID[key] then return I.SPECIMEN_BY_ID[key] end
		local mapped = I.SPECIMEN_ALIASES[key]
		if mapped and I.SPECIMEN_BY_ID[mapped] then return I.SPECIMEN_BY_ID[mapped] end
	end
	if type(pos) == "table" and type(pos.x) == "number" and type(pos.z) == "number" then
		local idx = (math.abs(math.floor(pos.x) * 7 + math.floor(pos.z) * 13) % #I.SPECIMENS) + 1
		return I.SPECIMENS[idx]
	end
	return I.SPECIMENS[1]
end

-- All 17 registered buildable blocks from init.lua.
I.ALL_BUILD_BLOCKS = {
	"red", "orange", "yellow", "lime", "green", "cyan", "blue", "purple",
	"magenta", "pink", "light_blue", "brown", "black", "grey", "light_grey", "white", "glass",
}

I.PALETTES = {
	{
		id = "classic_rainbow",
		name = "Classic Rainbow",
		tag = "8 vivid primary spectrum hues",
		subtitle = "High-contrast primary spectrum for symmetry regions",
		blocks = { "red", "orange", "yellow", "lime", "green", "cyan", "blue", "purple" },
	},
	{
		id = "gemstone_vault",
		name = "Gemstone Vault",
		tag = "Crystals, gems & crystal glass",
		subtitle = "Amethyst, aquamarine, emerald, ruby, sapphire & crystal glass",
		blocks = { "purple", "cyan", "green", "magenta", "pink", "light_blue", "blue", "glass" },
	},
	{
		id = "earth_mineral",
		name = "Earth & Mineral",
		tag = "Ochre, pyrite, malachite & calcite",
		subtitle = "Ochre, amber, pyrite gold, cinnabar, malachite, olivine & calcite",
		blocks = { "brown", "orange", "yellow", "red", "green", "lime", "grey", "white" },
	},
	{
		id = "monochrome_blueprint",
		name = "Monochrome Blueprint",
		tag = "Slate neutrals, cyan & glass",
		subtitle = "Crisp architectural drafting neutrals with cyan & glass accents",
		blocks = { "white", "light_grey", "grey", "black", "blue", "light_blue", "cyan", "glass" },
	},
}

I.PALETTE_BY_ID = {}
for _, pal in ipairs(I.PALETTES) do
	I.PALETTE_BY_ID[pal.id] = pal
end

I.BUILD_BLOCK_ITEMS = {}
for _, col in ipairs(I.ALL_BUILD_BLOCKS) do
	I.BUILD_BLOCK_ITEMS["crystalminer:" .. col] = true
end

local function is_non_buildable_stack(entry)
	if type(entry) == "string" then
		local iname = entry:match("^%s*([^%s]+)")
		return iname ~= nil and iname ~= "" and not I.BUILD_BLOCK_ITEMS[iname]
	end
	if type(entry) == "userdata" or type(entry) == "table" then
		if type(entry.is_empty) == "function" and entry:is_empty() then return false end
		local iname = type(entry.get_name) == "function" and entry:get_name() or nil
		if type(iname) == "string" and iname ~= "" then
			return not I.BUILD_BLOCK_ITEMS[iname]
		end
		if type(entry.to_string) == "function" then
			local raw = entry:to_string()
			local parsed = type(raw) == "string" and raw:match("^%s*([^%s]+)") or nil
			return parsed ~= nil and parsed ~= "" and not I.BUILD_BLOCK_ITEMS[parsed]
		end
	end
	return false
end

--- Builds a full 32-slot hotbar+inventory item list placing the palette's 8 blocks in hotbar
-- slots 1..8 and the remaining 9 registered buildable blocks in slots 9..17, while preserving
-- any non-buildable stacks already held in slots 18..32 (or beyond) of `existing_list`.
function I.build_palette_inventory(palette_id, existing_list)
	local pal = I.PALETTE_BY_ID[palette_id]
	if not pal then return nil end
	local list, used = {}, {}
	for _, col in ipairs(pal.blocks) do
		list[#list + 1] = "crystalminer:" .. col .. " 99"
		used[col] = true
	end
	for _, col in ipairs(I.ALL_BUILD_BLOCKS) do
		if not used[col] then
			list[#list + 1] = "crystalminer:" .. col .. " 99"
			used[col] = true
		end
	end
	local total_slots = 32
	if type(existing_list) == "table" and #existing_list > total_slots then
		total_slots = #existing_list
	end
	for slot = #list + 1, total_slots do
		local prev = type(existing_list) == "table" and existing_list[slot] or nil
		if is_non_buildable_stack(prev) then
			list[slot] = prev
		else
			list[slot] = ""
		end
	end
	return list
end

function I.specimen_formspec(specimen_id)
	local sp = I.resolve_specimen(specimen_id)
	local sub = "Formula: <b>" .. ht_escape(sp.formula) .. "</b>   |   System: <b>" .. ht_escape(sp.system)
		.. "</b>   |   Point Group: <b>" .. ht_escape(sp.point_group) .. "</b>"
	local mohs_line = "<b>Mohs Hardness:</b>  " .. ht_escape(sp.mohs)
		.. (sp.luster and ("   |   <b>Luster:</b>  " .. ht_escape(sp.luster)) or "")
	local fs = {
		UI.preamble(16.0, 10.8),
		UI.header(16.0, "Mineral Specimen Card: " .. sp.name, sub, {
			left_pad = 0.85, sub_raw = true, close_name = "close",
		}),
		"box[0.55,0.52;0.65,0.80;" .. sp.color .. "FF]",
		UI.style_accent("open_shop"),
		"box[0.35,1.68;15.30,4.52;" .. UI.WELL .. "]",
		"hypertext[0.65,1.88;14.70,4.12;spec_body;<global size=15 color=" .. UI.TEXT .. ">"
			.. "<b>Chemical Formula:</b>  " .. ht_escape(sp.formula) .. "\n"
			.. "<b>Crystal System:</b>  " .. ht_escape(sp.system) .. "\n"
			.. "<b>Point Group (Crystal Class):</b>  <style color=" .. UI.TITLE .. "><b>" .. ht_escape(sp.point_group) .. "</b></style>"
			.. "   (Space Group: <b>" .. ht_escape(sp.space_group) .. "</b>)\n"
			.. "<b>Cleavage / Fracture:</b>  " .. ht_escape(sp.cleavage) .. "\n"
			.. mohs_line .. "\n\n"
			.. "<style color=" .. UI.INFO_TEXT .. "><b>Curator's Field Note</b></style>\n" .. ht_escape(sp.note) .. "]",
		"box[0.35,6.36;15.30,3.24;" .. UI.PANEL .. "]",
		"label[0.55,6.60;Browse all " .. #I.SPECIMENS .. " Museum Mineral & Mineraloid Specimens:]",
	}
	for idx, item in ipairs(I.SPECIMENS) do
		local col = (idx - 1) % 4
		local row = math.floor((idx - 1) / 4)
		local bx = 0.52 + col * 3.76
		local by = 6.86 + row * 0.88
		if item.id == sp.id then
			fs[#fs + 1] = UI.style_primary("spec_" .. item.id)
		end
		local badge = item.badge or item.point_group
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.62,0.76;spec_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.short .. " (" .. badge .. ")"))
		fs[#fs + 1] = string.format("tooltip[spec_%s;%s]",
			item.id, I.formspec_escape(item.name .. " — " .. item.formula))
	end
	fs[#fs + 1] = "button[0.35,9.74;4.50,0.74;open_shop;Visit The Unit Cell Shop]"
	return table.concat(fs)
end

function I.unit_cell_shop_formspec(active_palette_id, notice)
	local fs = {
		UI.preamble(16.0, 10.8),
		UI.header(16.0, "The Unit Cell Shop",
			"Free hotbar palette kits (slots 1–8) & Museum Specimen Cards.",
			{ close_name = "close" }),
	}
	local has_notice = (type(notice) == "string" and notice ~= "")
	if has_notice then
		fs[#fs + 1] = "box[0.35,1.68;15.30,0.68;" .. UI.CARD_OK .. "]"
		fs[#fs + 1] = "hypertext[0.60,1.86;14.80,0.40;shop_not;<global size=14 color=" .. UI.OK_TEXT .. "><b>" .. ht_escape(notice) .. "</b>]"
	else
		local active_pal = I.PALETTE_BY_ID[active_palette_id]
		local prompt = active_pal
			and ("Active hotbar kit: " .. active_pal.name .. " — click any palette below to swap slots 1–8 instantly.")
			or "Pick a palette kit below to load hotbar slots 1–8, or open a mineral vitrine card."
		fs[#fs + 1] = "box[0.35,1.68;15.30,0.68;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.60,1.86;14.80,0.40;shop_not;<global size=14 color=" .. UI.SUB .. ">" .. ht_escape(prompt) .. "]"
	end
	local pal_top = 2.52
	fs[#fs + 1] = string.format("box[0.35,%.2f;15.30,3.56;%s]", pal_top, UI.PANEL)
	fs[#fs + 1] = string.format("label[0.55,%.2f;Choose a Free Hotbar Building Palette Kit (all 17 free blocks remain in your inventory):]", pal_top + 0.24)
	for idx, pal in ipairs(I.PALETTES) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.55 + col * 7.55
		local by = pal_top + 0.56 + row * 1.44
		if pal.id == active_palette_id then
			fs[#fs + 1] = UI.style_primary("pal_" .. pal.id)
		end
		local label = pal.name .. "\n" .. pal.tag
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.35,1.24;pal_%s;%s]",
			bx, by, pal.id, I.formspec_escape(label))
		fs[#fs + 1] = string.format("tooltip[pal_%s;%s]",
			pal.id, I.formspec_escape("Hotbar slots 1-8: " .. table.concat(pal.blocks, ", ")))
	end
	local spec_top = pal_top + 3.74
	fs[#fs + 1] = string.format("box[0.35,%.2f;15.30,3.44;%s]", spec_top, UI.PANEL)
	fs[#fs + 1] = string.format("label[0.55,%.2f;Inspect Curated Mineral & Mineraloid Specimen Cards (Vitrines):]", spec_top + 0.24)
	for idx, item in ipairs(I.SPECIMENS) do
		local col = (idx - 1) % 4
		local row = math.floor((idx - 1) / 4)
		local bx = 0.52 + col * 3.76
		local by = spec_top + 0.52 + row * 0.92
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.62,0.78;spec_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.shop_label))
		fs[#fs + 1] = string.format("tooltip[spec_%s;%s]",
			item.id, I.formspec_escape(item.name .. " (" .. item.formula .. ", " .. item.point_group .. ")"))
	end
	fs[#fs + 1] = "box[0.35,9.86;15.30,0.56;" .. UI.WELL .. "]"
	fs[#fs + 1] = "hypertext[0.55,10.00;14.90,0.34;shop_foot;<global size=13 color=" .. UI.MUTED
		.. ">All building blocks in crystalminer are free and unlimited.]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 6. 2-Fold Hedge Maze Timed Challenge

function I.maze_best_update(prev_best, elapsed)
	local t = math.max(0.01, tonumber(elapsed) or 0.01)
	local prev = tonumber(prev_best)
	if not prev or prev <= 0 or t < prev then
		return t, true
	end
	return prev, false
end

function I.maze_finish_formspec(elapsed, best, is_new_best)
	local t = math.max(0.01, tonumber(elapsed) or 0.01)
	local b = tonumber(best) or t
	local badge = is_new_best
		and "<style size=17 color=" .. UI.OK_TEXT .. "><b>NEW PERSONAL BEST!</b></style>\n\n"
		or ""
	local body = "<global size=15 color=" .. UI.TEXT .. ">"
		.. badge
		.. string.format("<b>Run Time:</b>  %.2f seconds\n", t)
		.. string.format("<b>Personal Best:</b>  %.2f seconds\n\n", b)
		.. "<style size=17 color=" .. UI.INFO_TEXT .. "><b>The 180-Degree Rotational Symmetry Shortcut</b></style>\n"
		.. "This 35x35 Hedge Maze has exact <b>2-fold rotational symmetry (point group 2)</b> around the central emerald crystal: "
		.. "every hedge wall at (dx, dz) has an identical twin at (-dx, -dz).\n\n"
		.. "That means the shortest path from the <b>North gate</b> is the exact 180-degree rotated twin (no mirror involved — left turns stay left turns!) of the shortest path from the <b>South gate</b> "
		.. "(and <b>East</b> is the exact 180-degree twin of <b>West</b>). Once you map one route, reverse your compass headings (N/S and E/W) while keeping every left/right turn identical to speed-run the opposite gate!"
	return table.concat({
		UI.preamble(14.2, 8.8),
		UI.header(14.2, "Two-Fold Hedge Maze — Run Complete!",
			"Symmetry 2 (180-degree rotation around the emerald centre)", { close_name = "close" }),
		UI.style_primary("restart_maze"),
		"box[0.35,1.68;13.50,5.74;" .. UI.WELL .. "]",
		"hypertext[0.65,1.92;12.90,5.28;maze_body;" .. body .. "]",
		"button[0.35,7.68;4.60,0.78;restart_maze;Start Another Timed Run]",
	})
end

---------------------------------------------------------------------------- 7. Symmetry Amphitheatre 3D Stage Demos

-- Floating cleanly above the Amphitheatre stage floor (y=1), strictly clear of:
--   Prof. Symmetry at (-96, 2, 60) (occupying y=2..3),
--   Stage Lectern at (-96, 2, 62),
--   Stage Console at (-93, 2, 60),
--   Chalkboard backdrop at z=56.
-- Every placed demo voxel stays strictly inside x in -99..-92, y in 4..8, z in 57..61!
I.STAGE_ORIGIN = { x = -96, y = 6, z = 59 }
I.STAGE_AUDIENCE_RADIUS = 25

I.STAGE_DEMO_BOUNDS = { x0 = -99, x1 = -92, y0 = 4, y1 = 8, z0 = 57, z1 = 61 }

I.STAGE_DEMO_NODES = {
	["crystalminer:red"] = true,
	["crystalminer:orange"] = true,
	["crystalminer:yellow"] = true,
	["crystalminer:lime"] = true,
	["crystalminer:cyan"] = true,
	["crystalminer:magenta"] = true,
	["crystalminer:glass"] = true,
	["crystalminer:white"] = true,
}

I.STAGE_DEMOS = {
	{
		id = "translation",
		name = "Translation (P1)",
		summary = "Slides a 3-block motif along +X by one lattice vector (+3 blocks) without turning.",
	},
	{
		id = "rotation4",
		name = "4-Fold Rotation (4)",
		summary = "Turns a chiral motif by 90, 180, and 270 degrees about the vertical Y axis.",
	},
	{
		id = "mirror",
		name = "Mirror Reflection (m)",
		summary = "Reflects a chiral motif across a vertical glass mirror plane (-x, y, z), reversing handedness.",
	},
	{
		id = "inversion",
		name = "Inversion Centre (-1)",
		summary = "Sends every block (dx, dy, dz) through the central white focus to (-dx, -dy, -dz).",
	},
	{
		id = "roto_bar4",
		name = "4-Fold Rotoinversion (-4)",
		summary = "Rotates 90 degrees about Y then inverts through the centre: (z, -y, -x) — alternating high and low!",
	},
	{
		id = "screw_41",
		name = "4-Fold Screw Axis (4_1)",
		summary = "Right-handed 4-step helix: each 90-degree turn rises +1 block until 4 steps complete a full pitch (+4)!",
	},
}

I.STAGE_DEMO_BY_ID = {}
for _, dm in ipairs(I.STAGE_DEMOS) do
	I.STAGE_DEMO_BY_ID[dm.id] = dm
end

local function world_blocks(origin, ground_y, offsets, colour)
	local out = {}
	local node_name = colour:find(":", 1, true) and colour or ("crystalminer:" .. colour)
	for i, o in ipairs(offsets) do
		out[i] = {
			x = origin.x + o[1],
			y = ground_y + origin.y + o[2],
			z = origin.z + o[3],
			name = node_name,
		}
	end
	return out
end

--- Pure geometry builder for all 6 Amphitheatre live 3D stage demonstrations.
function I.stage_demo_steps(demo_id, ground_y)
	local id = (type(demo_id) == "string" and I.STAGE_DEMO_BY_ID[demo_id]) and demo_id or "rotation4"
	local demo = I.STAGE_DEMO_BY_ID[id]
	local gy = tonumber(ground_y) or 0
	local o = I.STAGE_ORIGIN
	local steps = {}

	if id == "translation" then
		local base = { { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 } }
		local shifts = {
			{ dx = -3, colour = "red",    label = "Step 1/3: Original motif (identity)" },
			{ dx = 0,  colour = "orange", label = "Step 2/3: Translation +a (+3 along X, no rotation)" },
			{ dx = 3,  colour = "yellow", label = "Step 3/3: Translation +2a (+6 along X, periodic repeat)" },
		}
		for _, sh in ipairs(shifts) do
			local shifted = {}
			for i, b in ipairs(base) do shifted[i] = { b[1] + sh.dx, b[2], b[3] } end
			steps[#steps + 1] = { label = sh.label, blocks = world_blocks(o, gy, shifted, sh.colour) }
		end
	elseif id == "rotation4" then
		local seed = { { 1, 0, 0 }, { 2, 0, 0 }, { 1, 1, 0 }, { 2, 0, 1 } }
		local rot_steps = {
			{ colour = "red",    label = "Step 1/4: 0° — Original motif",        fn = function(x, y, z) return x, y, z end },
			{ colour = "yellow", label = "Step 2/4: 90° — Quarter turn (-z,y,x)", fn = function(x, y, z) return -z, y, x end },
			{ colour = "lime",   label = "Step 3/4: 180° — Half turn (-x,y,-z)",  fn = function(x, y, z) return -x, y, -z end },
			{ colour = "cyan",   label = "Step 4/4: 270° — Three-quarter turn (z,y,-x)", fn = function(x, y, z) return z, y, -x end },
		}
		for _, rs in ipairs(rot_steps) do
			local pts = {}
			for i, b in ipairs(seed) do
				local rx, ry, rz = rs.fn(b[1], b[2], b[3])
				pts[i] = { rx, ry, rz }
			end
			steps[#steps + 1] = { label = rs.label, blocks = world_blocks(o, gy, pts, rs.colour) }
		end
	elseif id == "mirror" then
		local sheet = {}
		for dy = -1, 1 do
			for dz = -1, 1 do sheet[#sheet + 1] = { 0, dy, dz } end
		end
		local left_motif = { { -2, 0, 0 }, { -1, 0, 0 }, { -2, 1, 0 }, { -1, 0, 1 } }
		local right_motif = {}
		for i, b in ipairs(left_motif) do right_motif[i] = { -b[1], b[2], b[3] } end
		steps[1] = { label = "Step 1/3: Vertical mirror plane m (x = -96)", blocks = world_blocks(o, gy, sheet, "glass") }
		steps[2] = { label = "Step 2/3: Original chiral motif (left hand)", blocks = world_blocks(o, gy, left_motif, "red") }
		steps[3] = { label = "Step 3/3: Mirror reflection (-x, y, z) — opposite hand!", blocks = world_blocks(o, gy, right_motif, "cyan") }
	elseif id == "inversion" then
		local upper = { { 1, 1, 1 }, { 2, 1, 1 }, { 2, 2, 1 }, { 1, 1, 2 } }
		local lower = {}
		for i, b in ipairs(upper) do lower[i] = { -b[1], -b[2], -b[3] } end
		steps[1] = { label = "Step 1/3: Inversion centre (-1) at stage focus", blocks = world_blocks(o, gy, { { 0, 0, 0 } }, "white") }
		steps[2] = { label = "Step 2/3: Original motif in upper octant (+x, +y, +z)", blocks = world_blocks(o, gy, upper, "red") }
		steps[3] = { label = "Step 3/3: Inverted twin (-x, -y, -z) in opposite lower octant", blocks = world_blocks(o, gy, lower, "magenta") }
	elseif id == "roto_bar4" then
		local seed = { { 1, 1, 0 }, { 2, 1, 0 }, { 2, 2, 0 }, { 2, 1, 1 } }
		local ops = {
			{ colour = "red",    label = "Step 1/4: Identity (upper east)",           fn = function(x, y, z) return x, y, z end },
			{ colour = "orange", label = "Step 2/4: -4 once: turn 90° + invert (z,-y,-x)", fn = function(x, y, z) return z, -y, -x end },
			{ colour = "lime",   label = "Step 3/4: (-4)^2 = 2-fold turn (-x,y,-z)",  fn = function(x, y, z) return -x, y, -z end },
			{ colour = "cyan",   label = "Step 4/4: (-4)^3 = turn 270° + invert (-z,-y,x)", fn = function(x, y, z) return -z, -y, x end },
		}
		for _, op in ipairs(ops) do
			local pts = {}
			for i, b in ipairs(seed) do
				local rx, ry, rz = op.fn(b[1], b[2], b[3])
				pts[i] = { rx, ry, rz }
			end
			steps[#steps + 1] = { label = op.label, blocks = world_blocks(o, gy, pts, op.colour) }
		end
	elseif id == "screw_41" then
		-- Right-handed 4_1 screw axis: quarter turn (-z, y+1, x) per step, pitch = +4 along Y.
		local helix = {
			{ colour = "red",    label = "Step 1/5: y = 4 — Start arm (+X)",                pts = { { 1, -2, 0 }, { 2, -2, 0 } } },
			{ colour = "orange", label = "Step 2/5: y = 5 — 90° turn + 1/4 pitch (+Z)",    pts = { { 0, -1, 1 }, { 0, -1, 2 } } },
			{ colour = "yellow", label = "Step 3/5: y = 6 — 180° turn + 2/4 pitch (-X)",   pts = { { -1, 0, 0 }, { -2, 0, 0 } } },
			{ colour = "lime",   label = "Step 4/5: y = 7 — 270° turn + 3/4 pitch (-Z)",   pts = { { 0, 1, -1 }, { 0, 1, -2 } } },
			{ colour = "cyan",   label = "Step 5/5: y = 8 — 360° = 1 full pitch (+4 up!)", pts = { { 1, 2, 0 }, { 2, 2, 0 } } },
		}
		for _, hs in ipairs(helix) do
			steps[#steps + 1] = { label = hs.label, blocks = world_blocks(o, gy, hs.pts, hs.colour) }
		end
	end

	return { demo = demo, steps = steps }
end

function I.stage_demo_formspec(active_id, status_msg)
	local fs = {
		UI.preamble(15.4, 9.8),
		UI.header(15.4, "Symmetry Amphitheatre — Live 3D Stage Demos",
			"Launch a stepped 3D symmetry demo above the stage (auto-clears afterward).",
			{ close_name = "close" }),
		UI.style_danger("clear_stage"),
	}
	if type(status_msg) == "string" and status_msg ~= "" then
		fs[#fs + 1] = "box[0.35,1.68;14.70,0.68;" .. UI.CARD_OK .. "]"
		fs[#fs + 1] = "hypertext[0.60,1.86;14.20,0.40;st_not;<global size=14 color=" .. UI.OK_TEXT .. "><b>" .. ht_escape(status_msg) .. "</b>]"
	else
		local active_dm = type(active_id) == "string" and I.STAGE_DEMO_BY_ID[active_id] or nil
		local prompt = active_dm
			and ("Currently playing: " .. active_dm.name .. " — pick another operation or clear the stage below.")
			or "Pick any operation below — this window closes automatically so you can watch the 3D stage live."
		fs[#fs + 1] = "box[0.35,1.68;14.70,0.68;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.60,1.86;14.20,0.40;st_not;<global size=14 color=" .. UI.SUB .. ">" .. ht_escape(prompt) .. "]"
	end
	fs[#fs + 1] = "box[0.35,2.52;14.70,5.90;" .. UI.PANEL .. "]"
	for idx, dm in ipairs(I.STAGE_DEMOS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.55 + col * 7.25
		local by = 2.70 + row * 1.88
		if dm.id == active_id then
			fs[#fs + 1] = UI.style_primary("demo_" .. dm.id)
		end
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.05,0.84;demo_%s;Run: %s]",
			bx, by, dm.id, I.formspec_escape(dm.name))
		fs[#fs + 1] = string.format("hypertext[%.2f,%.2f;7.05,0.82;desc_%s;<global size=12 color=%s>%s]",
			bx + 0.08, by + 0.90, dm.id, UI.SUB, ht_escape(dm.summary))
	end
	fs[#fs + 1] = "button[0.35,8.66;3.80,0.78;clear_stage;Clear Stage Now]"
	fs[#fs + 1] = "hypertext[4.40,8.90;10.60,0.45;st_foot;<global size=13 color=" .. UI.MUTED
		.. ">Look toward the stage above Prof. Symmetry to watch each step!]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 9. Mystery Lab Detective's Elimination Notebook

-- Strictly spoiler-free student observation checklist (records ONLY what the student enters;
-- never hints, validates, or names any Mystery Lab answer).
I.NOTEBOOK_CHECKS = {
	{ key = "r2",  label = "2-fold axis?" },
	{ key = "r3",  label = "3-fold axis?" },
	{ key = "r4",  label = "4-fold axis?" },
	{ key = "mv",  label = "Vertical mirror?" },
	{ key = "mh",  label = "Horizontal mirror?" },
	{ key = "inv", label = "Inversion centre?" },
}

local TRI_NEXT = { ["?"] = "yes", ["yes"] = "no", ["no"] = "?" }
local TRI_VALID = { ["?"] = true, ["yes"] = true, ["no"] = true }

function I.default_notebook()
	return { r2 = "?", r3 = "?", r4 = "?", mv = "?", mh = "?", inv = "?", cnt = 0 }
end

function I.serialize_notebook(note)
	local n = type(note) == "table" and note or I.default_notebook()
	local parts = {}
	for _, item in ipairs(I.NOTEBOOK_CHECKS) do
		local v = TRI_VALID[n[item.key]] and n[item.key] or "?"
		parts[#parts + 1] = item.key .. "=" .. v
	end
	local cnt = clamp(math.floor(tonumber(n.cnt) or 0), 0, 48)
	parts[#parts + 1] = "cnt=" .. cnt
	return table.concat(parts, ",")
end

function I.parse_notebook(raw)
	local note = I.default_notebook()
	if type(raw) == "table" then
		for _, item in ipairs(I.NOTEBOOK_CHECKS) do
			if TRI_VALID[raw[item.key]] then note[item.key] = raw[item.key] end
		end
		note.cnt = clamp(math.floor(tonumber(raw.cnt) or 0), 0, 48)
		return note
	end
	if type(raw) == "string" and raw ~= "" then
		for k, v in raw:gmatch("([%w_]+)=([%w%?]+)") do
			if k == "cnt" then
				note.cnt = clamp(math.floor(tonumber(v) or 0), 0, 48)
			elseif note[k] ~= nil and TRI_VALID[v] then
				note[k] = v
			end
		end
	end
	return note
end

function I.step_notebook(note, fields)
	local cur = I.parse_notebook(note)
	if type(fields) ~= "table" then return cur, "ignore" end
	if fields.quit then return cur, "close" end
	if fields.nb_reset then
		return I.default_notebook(), "update"
	end
	if fields.cnt_dec then
		cur.cnt = clamp(cur.cnt - 1, 0, 48)
		return cur, "update"
	elseif fields.cnt_inc then
		cur.cnt = clamp(cur.cnt + 1, 0, 48)
		return cur, "update"
	elseif fields.cnt_inc4 then
		cur.cnt = clamp(cur.cnt + 4, 0, 48)
		return cur, "update"
	end
	for _, item in ipairs(I.NOTEBOOK_CHECKS) do
		if fields["chk_" .. item.key] then
			cur[item.key] = TRI_NEXT[cur[item.key]] or "?"
			return cur, "update"
		end
	end
	return cur, "ignore"
end

function I.mystery_notebook_formspec(note)
	local cur = I.parse_notebook(note)
	local state_text = { ["?"] = "Untested (?)", ["yes"] = "Observed (YES)", ["no"] = "Ruled Out (NO)" }
	local fs = {
		UI.preamble(14.8, 10.2),
		UI.header(14.8, "Mystery Lab — Detective's Elimination Notebook",
			"Log your clues for the hidden region. Click each check: ? / YES / NO.",
			{ close_name = "close" }),
		UI.style_danger("nb_reset"),
		"box[0.35,1.68;14.10,3.52;" .. UI.PANEL .. "]",
	}
	for idx, item in ipairs(I.NOTEBOOK_CHECKS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.55 + col * 6.95
		local by = 1.86 + row * 1.08
		local st = cur[item.key] or "?"
		if st == "yes" then
			fs[#fs + 1] = UI.style_primary("chk_" .. item.key)
		elseif st == "no" then
			fs[#fs + 1] = UI.style_danger("chk_" .. item.key)
		end
		local lbl = item.label .. "   [" .. (state_text[st] or "Untested (?)") .. "]"
		fs[#fs + 1] = string.format("button[%.2f,%.2f;6.75,0.92;chk_%s;%s]",
			bx, by, item.key, I.formspec_escape(lbl))
	end

	-- Block count observed stepper
	fs[#fs + 1] = "box[0.35,5.38;14.10,1.24;" .. UI.PANEL .. "]"
	fs[#fs + 1] = "label[0.65,5.98;" .. I.formspec_escape("Total blocks counted from 1 off-centre block:   " .. cur.cnt) .. "]"
	fs[#fs + 1] = "button[8.20,5.64;1.50,0.72;cnt_dec;- 1]"
	fs[#fs + 1] = "button[9.90,5.64;1.50,0.72;cnt_inc;+ 1]"
	fs[#fs + 1] = "button[11.60,5.64;1.80,0.72;cnt_inc4;+ 4]"

	-- Spoiler-free investigative procedure card
	fs[#fs + 1] = "box[0.35,6.82;14.10,2.04;" .. UI.WELL .. "]"
	fs[#fs + 1] = "hypertext[0.65,7.02;13.50,1.66;tips;<global size=13 color=" .. UI.SUB .. ">"
		.. "<style color=" .. UI.INFO_TEXT .. "><b>Detective's Field Guide (Spoiler-Free)</b></style>\n"
		.. "1. Place one coloured block away from the centre, middle lines, and diagonals, then count how many blocks appear in total.\n"
		.. "2. Add 2–3 blocks into an uneven L-shape to see whether copies only turn around an axis or also flip across a plane or through the centre.\n"
		.. "3. Once you have narrowed down the clues above, check your deduction with <b>/quiz</b> (solving it unlocks <b>/whatsymmetry</b> here too)!]"

	fs[#fs + 1] = "button[0.35,9.08;3.40,0.76;nb_reset;Reset Notebook]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 10. Synchrotron X-Ray Beamline Console

-- CODATA 2018 exact value: hc / e = 12.3984198 keV * Angstrom.
I.HC_KEV_ANGSTROM = 12.3984198

I.SYNCHROTRON_ENERGIES = { 6, 8, 10, 12.4, 15, 20, 25 }

-- NIST SRD 128 K-alpha1 (K-L3) characteristic lines: Cu 8047.78 eV (1.5406 A), Mo 17479.34 eV (0.7093 A).
I.SYNCHROTRON_LAB_REFS = {
	cu_ka = { label = "Cu-K-alpha1", lambda = 1.5406, kev = 8.0478 },
	mo_ka = { label = "Mo-K-alpha1", lambda = 0.7093, kev = 17.4793 },
}

I.SYNCHROTRON_PLANES = {
	{
		id = "si_111",
		label = "Si (111)",
		short = "Si (111)",
		d = 3.1356, -- CODATA 2018/2022 a_Si = 5.431020511 A => a/sqrt(3) = 3.1356012 A
		crystal = "Silicon (Fd-3m)",
		note = "Workhorse synchrotron double-crystal monochromator plane — filters white undulator radiation to one crisp photon energy.",
	},
	{
		id = "nacl_200",
		label = "NaCl (200)",
		short = "NaCl (200)",
		d = 2.8201,
		crystal = "Rock Salt (Fm-3m)",
		note = "Classic cubic cleavage plane solved by W. H. and W. L. Bragg in 1913.",
	},
	{
		id = "diamond_111",
		label = "Diamond (111)",
		short = "Diamond (111)",
		d = 2.0593,
		crystal = "Diamond (Fd-3m)",
		note = "Strong tetrahedral carbon reflection; high-heat-load synchrotron beamlines use diamond monochromators.",
	},
	{
		id = "quartz_101",
		label = "Quartz (101)",
		short = "Quartz (101)",
		d = 3.3435,
		crystal = "Alpha-Quartz (P3_1 2 1)",
		note = "Strongest powder diffraction line of quartz, used globally as a d-spacing calibration standard.",
	},
	{
		id = "lysozyme",
		label = "Lysozyme protein",
		short = "Lysozyme",
		d = 1.50,
		crystal = "Tetragonal Lysozyme (P4_3 2_1 2)",
		note = "High-resolution macromolecular crystallography spacing — requires bright, tunable synchrotron X-rays!",
	},
}

I.SYNCHROTRON_PLANE_BY_ID = {}
for _, pl in ipairs(I.SYNCHROTRON_PLANES) do
	I.SYNCHROTRON_PLANE_BY_ID[pl.id] = pl
end

--- Exact X-ray wavelength lambda (Angstroms) from photon energy E (keV): lambda = hc / E.
function I.synchrotron_wavelength(kev)
	local e = tonumber(kev)
	if not e or e <= 0 then return nil end
	return I.HC_KEV_ANGSTROM / e
end

--- Exact Bragg scattering angle 2*theta (degrees) for interplanar spacing d (A) and wavelength lambda (A).
-- Returns nil when n * lambda > 2 * d (reflection geometrically unreachable).
function I.bragg_two_theta(d_angstrom, lambda_angstrom, order_n)
	local d = tonumber(d_angstrom)
	local lam = tonumber(lambda_angstrom)
	local n = math.max(1, math.floor(tonumber(order_n) or 1))
	if not d or d <= 0 or not lam or lam <= 0 then return nil end
	local ratio = (n * lam) / (2 * d)
	if ratio < 0 or ratio > 1 then return nil end
	return 2 * math.deg(math.asin(ratio))
end

--- Minimum resolvable interplanar spacing d_min = lambda / (2 * sin(theta_max)).
function I.synchrotron_d_min(lambda_angstrom, theta_max_deg)
	local lam = tonumber(lambda_angstrom)
	local th = tonumber(theta_max_deg) or 60
	if not lam or lam <= 0 or th <= 0 or th > 90 then return nil end
	return lam / (2 * math.sin(math.rad(th)))
end

function I.default_synchrotron_state()
	return {
		energy_idx = 4, -- 12.4 keV (~1.00 A standard macromolecular beamline)
		plane_id = "si_111",
		theta_max = 60,
	}
end

function I.step_synchrotron(state, fields)
	local st = {
		energy_idx = clamp(math.floor(tonumber(state and state.energy_idx) or 4), 1, #I.SYNCHROTRON_ENERGIES),
		plane_id = (state and I.SYNCHROTRON_PLANE_BY_ID[state.plane_id]) and state.plane_id or "si_111",
		theta_max = tonumber(state and state.theta_max) or 60,
	}
	if type(fields) ~= "table" then return st, "ignore" end
	if fields.quit then return st, "close" end
	local changed = false
	for idx = 1, #I.SYNCHROTRON_ENERGIES do
		if fields["e_" .. idx] then
			st.energy_idx = idx
			changed = true
			break
		end
	end
	for _, pl in ipairs(I.SYNCHROTRON_PLANES) do
		if fields["pl_" .. pl.id] then
			st.plane_id = pl.id
			changed = true
			break
		end
	end
	for _, th in ipairs({ 45, 60, 90 }) do
		if fields["thmax_" .. th] then
			st.theta_max = th
			changed = true
			break
		end
	end
	return st, changed and "update" or "ignore"
end

function I.synchrotron_formspec(state)
	local st = state or I.default_synchrotron_state()
	local idx = clamp(math.floor(tonumber(st.energy_idx) or 4), 1, #I.SYNCHROTRON_ENERGIES)
	local kev = I.SYNCHROTRON_ENERGIES[idx]
	local lam = I.synchrotron_wavelength(kev)
	local plane = I.SYNCHROTRON_PLANE_BY_ID[st.plane_id] or I.SYNCHROTRON_PLANES[1]
	local th_max = tonumber(st.theta_max) or 60
	local d_min = I.synchrotron_d_min(lam, th_max)
	local d_limit = lam / 2
	local two_th = I.bragg_two_theta(plane.d, lam, 1)
	local cu_2th = I.bragg_two_theta(plane.d, I.SYNCHROTRON_LAB_REFS.cu_ka.lambda, 1)
	local mo_2th = I.bragg_two_theta(plane.d, I.SYNCHROTRON_LAB_REFS.mo_ka.lambda, 1)
	local resolvable = (two_th ~= nil) and (plane.d >= d_min - 1e-9)

	local fs = {
		UI.preamble(16.6, 11.2),
		UI.header(16.6, "Synchrotron X-Ray Beamline Console",
			"Tune storage-ring energy E (keV)  |  <b>λ = 12.3984198 / E (CODATA 2018)</b>",
			{ title_color = UI.ACCENT.teal, sub_raw = true, close_name = "close" }),
	}

	-- Energy selector row
	fs[#fs + 1] = "label[0.45,1.76;Select Synchrotron Photon Energy E (keV):]"
	for i, e_val in ipairs(I.SYNCHROTRON_ENERGIES) do
		local bx = 0.35 + (i - 1) * 2.28
		if i == idx then
			fs[#fs + 1] = UI.style_primary("e_" .. i)
		end
		local lbl = (e_val % 1 == 0) and string.format("%d keV", e_val) or string.format("%.1f keV", e_val)
		fs[#fs + 1] = string.format("button[%.2f,2.04;2.14,0.72;e_%d;%s]", bx, i, I.formspec_escape(lbl))
	end

	-- Plane selector row
	fs[#fs + 1] = "label[0.45,3.00;Select Target Crystal Plane (hkl):]"
	for i, pl in ipairs(I.SYNCHROTRON_PLANES) do
		local bx = 0.35 + (i - 1) * 3.20
		if pl.id == plane.id then
			fs[#fs + 1] = UI.style_accent("pl_" .. pl.id)
		end
		fs[#fs + 1] = string.format("button[%.2f,3.26;3.04,0.88;pl_%s;%s]",
			bx, pl.id, I.formspec_escape(pl.short .. "\nd = " .. string.format("%.2f Å", pl.d)))
	end

	-- Left panel: Wavelength comparison bars + scattering angle readout
	fs[#fs + 1] = "box[0.35,4.34;7.80,6.46;" .. UI.WELL .. "]"
	fs[#fs + 1] = "label[0.62,4.64;Wavelength Comparison vs Laboratory X-Ray Tubes (max 2.2 A):]"
	local function bar_w(val, max_v) return clamp((val / max_v) * 6.90, 0.12, 6.90) end
	fs[#fs + 1] = "label[0.62,5.08;" .. I.formspec_escape(string.format("Synchrotron (%.1f keV):  λ = %.4f A", kev, lam)) .. "]"
	fs[#fs + 1] = "box[0.62,5.34;6.90,0.34;" .. UI.CARD_DARK .. "]"
	fs[#fs + 1] = string.format("box[0.62,5.34;%.2f,0.34;#2DD4BFFF]", bar_w(lam, 2.2))

	local cu_ref = I.SYNCHROTRON_LAB_REFS.cu_ka
	local mo_ref = I.SYNCHROTRON_LAB_REFS.mo_ka
	fs[#fs + 1] = "label[0.62,5.92;" .. I.formspec_escape(
		string.format("Lab %s (%.2f keV):  λ = %.4f A", cu_ref.label, cu_ref.kev, cu_ref.lambda)) .. "]"
	fs[#fs + 1] = "box[0.62,6.18;6.90,0.34;" .. UI.CARD_DARK .. "]"
	fs[#fs + 1] = string.format("box[0.62,6.18;%.2f,0.34;#F59E0BFF]", bar_w(cu_ref.lambda, 2.2))

	fs[#fs + 1] = "label[0.62,6.76;" .. I.formspec_escape(
		string.format("Lab %s (%.2f keV): λ = %.4f A", mo_ref.label, mo_ref.kev, mo_ref.lambda)) .. "]"
	fs[#fs + 1] = "box[0.62,7.02;6.90,0.34;" .. UI.CARD_DARK .. "]"
	fs[#fs + 1] = string.format("box[0.62,7.02;%.2f,0.34;#60A5FAFF]", bar_w(mo_ref.lambda, 2.2))

	-- Max Bragg angle selector (clarifying theta_max vs detector cone 2*theta_max)
	fs[#fs + 1] = "label[0.62,7.78;" .. I.formspec_escape(string.format("Max Bragg Angle θ_max (detector cone 2θ_max): %d° / %d°", th_max, 2 * th_max)) .. "]"
	for i, th in ipairs({ 45, 60, 90 }) do
		local bx = 0.62 + (i - 1) * 2.38
		if th == th_max then
			fs[#fs + 1] = UI.style_primary("thmax_" .. th)
		end
		fs[#fs + 1] = string.format("button[%.2f,8.08;2.22,0.70;thmax_%d;θ_max %d°]", bx, th, th)
	end
	fs[#fs + 1] = "label[0.62,9.24;" .. I.formspec_escape(string.format("Resolvable d_min = λ / (2 sin θ_max) = %.4f A", d_min)) .. "]"
	fs[#fs + 1] = "label[0.62,9.80;" .. I.formspec_escape(string.format("Theoretical backscattering limit (λ / 2) = %.4f A", d_limit)) .. "]"

	-- Right panel: Exact Bragg angle 2*theta & beamline physics readout
	fs[#fs + 1] = "box[8.35,4.34;7.90,6.46;" .. UI.PANEL .. "]"
	local banner_col = resolvable and UI.CARD_OK or (two_th and UI.CARD_WARN or UI.CARD_ERR)
	local status_str = resolvable
		and string.format("<style size=17 color=%s><b>PEAK DETECTED AT 2θ = %.2f°</b></style>", UI.OK_TEXT, two_th)
		or (two_th
			and string.format("<style size=16 color=%s><b>OUTSIDE DETECTOR CONE (2θ = %.2f° %s %d°)</b></style>", UI.WARN_TEXT, two_th, UI.ht_esc(">"), 2 * th_max)
			or "<style size=16 color=" .. UI.ERR_TEXT .. "><b>NO REFLECTION POSSIBLE (λ " .. UI.ht_esc(">") .. " 2d)</b></style>")
	fs[#fs + 1] = "box[8.55,4.52;7.50,0.88;" .. banner_col .. "]"
	fs[#fs + 1] = "hypertext[8.72,4.68;7.15,0.62;sync_stat;<global size=14 color=" .. UI.TEXT .. ">" .. status_str .. "]"

	local detail = "<global size=14 color=" .. UI.TEXT .. ">"
		.. "<b>Target Plane:</b> " .. ht_escape(plane.label) .. "   (" .. ht_escape(plane.crystal) .. ")\n"
		.. string.format("<b>Interplanar spacing d:</b> %.4f A\n", plane.d)
		.. string.format("<b>Synchrotron (%.1f keV, %.4f A):</b>  2θ = %s\n",
			kev, lam, two_th and string.format("%.2f°  (θ = %.2f°)", two_th, two_th / 2) or "unreachable")
		.. string.format("<b>With lab %s (%.4f A):</b>  2θ = %s\n",
			cu_ref.label, cu_ref.lambda, cu_2th and string.format("%.2f°", cu_2th) or "unreachable")
		.. string.format("<b>With lab %s (%.4f A):</b>  2θ = %s\n\n",
			mo_ref.label, mo_ref.lambda, mo_2th and string.format("%.2f°", mo_2th) or "unreachable")
		.. "<style color=" .. UI.INFO_TEXT .. "><b>Beamline Physics Note</b></style>\n"
		.. ht_escape(plane.note) .. "\n\n"
		.. "<i>Raising E shortens λ, compressing diffraction cones (smaller 2θ) and shrinking d_min so fine atomic details fit onto the detector!</i>"
	fs[#fs + 1] = "box[8.55,5.58;7.50,5.02;" .. UI.WELL .. "]"
	fs[#fs + 1] = "hypertext[8.75,5.76;7.10,4.66;sync_info;" .. detail .. "]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 11. Underground Crystal Mine Mineral Identifier

I.GEODE_SPECIES = {
	{
		id = "amethyst_quartz",
		name = "Amethyst Quartz",
		formula = "SiO2 (Fe3+)",
		system = "Trigonal",
		space_group = "P3_1 2 1 / P3_2 2 1",
		point_group = "32",
		mohs = "7",
		mohs_clue = "Mohs 7 — scratches steel knife (5.5) and window glass (5.5) effortlessly.",
		cleavage = "None (conchoidal shell-like fracture)",
		luster = "Vitreous (glassy)",
		habit = "Six-sided striated prisms capped by sharp trigonal points",
		color = "#C084FC",
		note = "Trace iron ions plus natural irradiation give quartz its purple amethyst glow; its 3_1 / 3_2 screw axes make every crystal chiral.",
	},
	{
		id = "fluorite",
		name = "Fluorite",
		formula = "CaF2",
		system = "Cubic",
		space_group = "Fm-3m",
		point_group = "m-3m",
		mohs = "4",
		mohs_clue = "Mohs 4 — scratches a copper coin (3.5), scratched by a steel knife (5.5); defines step 4 on Mohs scale!",
		cleavage = "Perfect octahedral {111} in 4 directions",
		luster = "Vitreous (glassy)",
		habit = "Translucent cubic blocks and stepped purple/cyan octahedra",
		color = "#67E8F9",
		note = "Named for Latin 'fluere' (to flow) and the namesake of fluorescence; cleaving a cube's corners cleanly yields an octahedron.",
	},
	{
		id = "pyrite",
		name = "Pyrite",
		formula = "FeS2",
		system = "Cubic",
		space_group = "Pa-3",
		point_group = "m-3",
		mohs = "6 - 6.5",
		mohs_clue = "Mohs 6 - 6.5 — harder than a steel knife (5.5), unlike soft gold (2.5) or chalcopyrite (3.5-4)!",
		cleavage = "Indistinct; conchoidal to uneven brittle fracture",
		luster = "Metallic (pale brass-yellow)",
		habit = "Striated cubes (adjacent face grooves meet at 90°) and twelve-sided pyritohedra",
		color = "#FBBF24",
		note = "Those perpendicular cube-face striations prove pyrite's point group is m-3 (missing 4-fold symmetry), not m-3m.",
	},
	{
		id = "emerald_beryl",
		name = "Emerald Beryl",
		formula = "Be3Al2Si6O18 (Cr3+)",
		system = "Hexagonal",
		space_group = "P6/mcc",
		point_group = "6/mmm",
		mohs = "7.5 - 8",
		mohs_clue = "Mohs 7.5 - 8 — scratches quartz (7) cleanly; one of the hardest mine crystals!",
		cleavage = "Imperfect basal {0001} across the prism",
		luster = "Vitreous to resinous",
		habit = "Flat-topped six-sided hexagonal columns built from stacked silicate rings",
		color = "#34D399",
		note = "Chromium or vanadium replacing tiny fractions of aluminium turns colourless beryl into deep green emerald.",
	},
	{
		id = "calcite",
		name = "Calcite",
		formula = "CaCO3",
		system = "Trigonal",
		space_group = "R-3c",
		point_group = "-3m",
		mohs = "3",
		mohs_clue = "Mohs 3 — scratches a fingernail (2.5) but is easily scratched by a copper coin (3.5); defines step 3 on Mohs scale.",
		cleavage = "Perfect rhombohedral {10-14} (morphological {10-11}) in 3 directions (74.9° / 105.1°)",
		luster = "Vitreous to pearly",
		habit = "Transparent rhombohedra showing dramatic double refraction (Iceland spar)",
		color = "#FDE68A",
		note = "Abbe Hauy dropped calcite around 1781 and realized every broken shard shared the exact same rhombohedral cleavage angle (published in his 1784 Essai).",
	},
	{
		id = "halite",
		name = "Halite",
		formula = "NaCl",
		system = "Cubic",
		space_group = "Fm-3m",
		point_group = "m-3m",
		mohs = "2.5",
		mohs_clue = "Mohs 2.5 — just barely scratched by a fingernail (2.5) and completely water-soluble.",
		cleavage = "Perfect cubic {001} in 3 directions at exact 90 degrees",
		luster = "Vitreous (glassy)",
		habit = "Crisp transparent cubes and stepped skeletal hopper crystals",
		color = "#E2E8F0",
		note = "Alternating Na+ and Cl- ions sit in 6-fold octahedral coordination on a face-centred cubic lattice (Bragg, 1913).",
	},
	{
		id = "chalcopyrite",
		name = "Chalcopyrite",
		formula = "CuFeS2",
		system = "Tetragonal",
		space_group = "I-42d",
		point_group = "-42m",
		mohs = "3.5 - 4",
		mohs_clue = "Mohs 3.5 - 4 — easily scratched by a steel knife (5.5), distinguishing it quickly from hard pyrite (6-6.5)!",
		cleavage = "Poor {011}; brittle uneven fracture",
		luster = "Metallic (deep brass-yellow, often iridescent peacock tarnish)",
		habit = "Disphenoidal tetragonal wedges showcasing a genuine -4 rotoinversion axis",
		color = "#F59E0B",
		note = "Ordered Cu and Fe cations double the cubic sphalerite cell vertically along c, dropping symmetry to tetragonal -42m.",
	},
	{
		id = "dolomite",
		name = "Dolomite",
		formula = "CaMg(CO3)2",
		system = "Trigonal",
		space_group = "R-3",
		point_group = "-3",
		mohs = "3.5 - 4",
		mohs_clue = "Mohs 3.5 - 4 — noticeably harder than calcite (3) and fizzes only slowly in dilute acid when powdered.",
		cleavage = "Perfect rhombohedral {10-14} (morphological {10-11}) in 3 directions",
		luster = "Vitreous to pearly (often satiny pink or white)",
		habit = "Curved saddle-shaped rhombohedra built from alternating Ca and Mg layers",
		color = "#F9A8D4",
		note = "Ordered alternating Ca and Mg layers break calcite's R-3c c-glide planes (and rotate the carbonate triangles off the 2-fold axes), lowering symmetry to R-3 (point group -3).",
	},
}

I.GEODE_BY_ID = {}
for _, sp in ipairs(I.GEODE_SPECIES) do
	I.GEODE_BY_ID[sp.id] = sp
end

function I.default_geode_state(target_idx)
	local tidx = clamp(math.floor(tonumber(target_idx) or 1), 1, #I.GEODE_SPECIES)
	return {
		tab = "catalog", -- "catalog" or "challenge"
		selected = I.GEODE_SPECIES[1].id,
		target_idx = tidx,
		step_hardness = false,
		step_cleavage = false,
		step_habit = false,
		solved = false,
		score = 0,
		notice = "Run the 3 field tests below (Hardness, Cleavage & Luster, Crystal Habit) to identify the unknown geode!",
	}
end

function I.step_geode(state, fields)
	local src = type(state) == "table" and state or I.default_geode_state(1)
	local st = {
		tab = src.tab == "challenge" and "challenge" or "catalog",
		selected = I.GEODE_BY_ID[src.selected] and src.selected or I.GEODE_SPECIES[1].id,
		target_idx = clamp(math.floor(tonumber(src.target_idx) or 1), 1, #I.GEODE_SPECIES),
		step_hardness = src.step_hardness == true,
		step_cleavage = src.step_cleavage == true,
		step_habit = src.step_habit == true,
		solved = src.solved == true,
		score = math.max(0, math.floor(tonumber(src.score) or 0)),
		notice = tostring(src.notice or ""),
	}
	if type(fields) ~= "table" then return st, "ignore", false end
	if fields.quit then return st, "close", false end
	if fields.tab_catalog then
		st.tab = "catalog"
		return st, "update", false
	elseif fields.tab_challenge then
		st.tab = "challenge"
		return st, "update", false
	end

	if st.tab == "catalog" then
		for _, sp in ipairs(I.GEODE_SPECIES) do
			if fields["geo_" .. sp.id] then
				st.selected = sp.id
				return st, "update", false
			end
		end
		return st, "ignore", false
	end

	-- Field Identification Challenge mode
	local target = I.GEODE_SPECIES[st.target_idx]
	if fields.test_hardness then
		st.step_hardness = true
		st.notice = "Step 1 complete: Mohs scratch test recorded!"
		return st, "update", false
	elseif fields.test_cleavage then
		st.step_cleavage = true
		st.notice = "Step 2 complete: Cleavage planes & surface luster inspected!"
		return st, "update", false
	elseif fields.test_habit then
		st.step_habit = true
		st.notice = "Step 3 complete: Goniometer crystal habit & space group logged!"
		return st, "update", false
	elseif fields.next_specimen then
		st.target_idx = (st.target_idx % #I.GEODE_SPECIES) + 1
		st.step_hardness = false
		st.step_cleavage = false
		st.step_habit = false
		st.solved = false
		st.notice = "Loaded unknown geode specimen #" .. st.target_idx .. ". Run the 3 field tests!"
		return st, "update", false
	end

	for _, sp in ipairs(I.GEODE_SPECIES) do
		if fields["guess_" .. sp.id] then
			if sp.id == target.id then
				if not st.solved then st.score = st.score + 1 end
				st.solved = true
				st.step_hardness, st.step_cleavage, st.step_habit = true, true, true
				st.notice = "Exact match! It is " .. target.name .. " (" .. target.formula .. ", " .. target.space_group .. ") — click Next Specimen > to try another!"
				return st, "update", true
			else
				st.notice = "Not " .. sp.name .. " (Mohs " .. sp.mohs .. ", " .. sp.system .. ", " .. sp.luster
					.. "). Compare closely against your field test clues!"
				return st, "update", false
			end
		end
	end
	return st, "ignore", false
end

function I.geode_lab_formspec(state)
	local st = state or I.default_geode_state(1)
	local is_challenge = st.tab == "challenge"
	local fs = {
		UI.preamble(16.6, 11.2),
		UI.header(16.6, "Crystal Mine — Mineral Identifier",
			"8 geode & ore species: formulas, space groups, Mohs hardness & field testing",
			{ close_name = "close" }),
		is_challenge and UI.style_primary("tab_challenge") or UI.style_primary("tab_catalog"),
		"button[0.35,1.65;3.80,0.68;tab_catalog;8 Mineral Cards]",
		"button[4.35,1.65;4.20,0.68;tab_challenge;Field ID Challenge]",
	}

	if not is_challenge then
		local sp = I.GEODE_BY_ID[st.selected] or I.GEODE_SPECIES[1]
		fs[#fs + 1] = "box[0.35,2.50;15.90,5.00;" .. UI.WELL .. "]"
		fs[#fs + 1] = "box[0.58,2.72;0.52,4.55;" .. sp.color .. "FF]"
		local card = "<global size=15 color=" .. UI.TEXT .. ">"
			.. "<style size=20 color=" .. sp.color .. "><b>" .. ht_escape(sp.name) .. "</b></style>   (" .. ht_escape(sp.formula) .. ")\n"
			.. "<b>Crystal System:</b> " .. ht_escape(sp.system)
			.. "   |   <b>Space Group:</b> <style color=" .. UI.TITLE .. "><b>" .. ht_escape(sp.space_group) .. "</b></style>"
			.. "   (Point Group: <b>" .. ht_escape(sp.point_group) .. "</b>)\n"
			.. "<b>Mohs Hardness:</b> " .. ht_escape(sp.mohs)
			.. "   |   <b>Luster:</b> " .. ht_escape(sp.luster) .. "\n"
			.. "<b>Cleavage / Fracture:</b> " .. ht_escape(sp.cleavage) .. "\n"
			.. "<b>Crystal Habit:</b> " .. ht_escape(sp.habit) .. "\n\n"
			.. "<style color=" .. UI.INFO_TEXT .. "><b>Mine Assay Note</b></style>\n" .. ht_escape(sp.note) .. "\n"
			.. "<style size=13 color=" .. UI.SUB .. "><i>Field terms: <b>cleavage</b> splits along flat atomic planes, <b>conchoidal</b> fracture chips in curved glass-like shells, and <b>vitreous</b> luster shines like glass.</i></style>"
		fs[#fs + 1] = "hypertext[1.35,2.68;14.65,4.68;geo_card;" .. card .. "]"
		fs[#fs + 1] = "box[0.35,7.68;15.90,3.12;" .. UI.PANEL .. "]"
		fs[#fs + 1] = "label[0.55,7.94;Inspect any of the 8 Underground Mine Crystal Species:]"
		for idx, item in ipairs(I.GEODE_SPECIES) do
			local col = (idx - 1) % 4
			local row = math.floor((idx - 1) / 4)
			local bx = 0.52 + col * 3.92
			local by = 8.28 + row * 1.16
			if item.id == sp.id then
				fs[#fs + 1] = UI.style_primary("geo_" .. item.id)
			end
			fs[#fs + 1] = string.format("button[%.2f,%.2f;3.78,0.98;geo_%s;%s]",
				bx, by, item.id, I.formspec_escape(item.name .. "\nMohs " .. item.mohs))
		end
	else
		local tidx = clamp(math.floor(tonumber(st.target_idx) or 1), 1, #I.GEODE_SPECIES)
		local score = math.max(0, math.floor(tonumber(st.score) or 0))
		local notice = tostring(st.notice or "")
		local target = I.GEODE_SPECIES[tidx] or I.GEODE_SPECIES[1]
		local banner_col = st.solved and UI.CARD_OK or UI.PANEL
		fs[#fs + 1] = "box[0.35,2.50;15.90,1.02;" .. banner_col .. "]"
		fs[#fs + 1] = "hypertext[0.60,2.57;12.20,0.88;ch_stat;<global size=14 color=" .. UI.TEXT .. "><b>Unknown Geode #"
			.. tidx .. "</b>  |  Identified: <b>" .. score .. "</b>  —  " .. ht_escape(notice) .. "]"
		fs[#fs + 1] = UI.style_accent("next_specimen")
		fs[#fs + 1] = "button[13.05,2.67;3.02,0.68;next_specimen;Next Specimen >]"

		-- 3 interactive step buttons
		if st.step_hardness then fs[#fs + 1] = UI.style_primary("test_hardness") end
		if st.step_cleavage then fs[#fs + 1] = UI.style_primary("test_cleavage") end
		if st.step_habit then fs[#fs + 1] = UI.style_primary("test_habit") end
		fs[#fs + 1] = "button[0.35,3.66;5.15,0.76;test_hardness;1. Test Mohs Hardness]"
		fs[#fs + 1] = "button[5.72,3.66;5.15,0.76;test_cleavage;2. Inspect Cleavage & Luster]"
		fs[#fs + 1] = "button[11.10,3.66;5.15,0.76;test_habit;3. Check Habit & Symmetry]"

		-- Revealed field assay log
		local c1 = st.step_hardness and ht_escape(target.mohs_clue) or "<i>Untested — click Step 1 to run a Mohs scratch test.</i>"
		local c2 = st.step_cleavage and (ht_escape(target.cleavage) .. "  |  <b>Luster:</b> " .. ht_escape(target.luster))
			or "<i>Untested — click Step 2 to inspect cleavage planes and surface luster.</i>"
		local c3 = st.step_habit and (ht_escape(target.habit) .. "  |  <b>System:</b> " .. ht_escape(target.system)
			.. " (" .. ht_escape(target.space_group) .. ")")
			or "<i>Untested — click Step 3 to measure crystal habit and symmetry.</i>"
		fs[#fs + 1] = "box[0.35,4.56;15.90,2.94;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.65,4.70;15.30,2.66;clues;<global size=14 color=" .. UI.TEXT .. ">"
			.. "<b>Step 1 — Hardness:</b> " .. c1 .. "\n\n"
			.. "<b>Step 2 — Cleavage & Luster:</b> " .. c2 .. "\n\n"
			.. "<b>Step 3 — Crystal Habit:</b> " .. c3 .. "\n"
			.. "<style size=12 color=" .. UI.SUB .. "><i>Tip: cleavage splits flat, conchoidal fracture chips in curved glass shells, and vitreous means glass-like shine.</i></style>]"

		fs[#fs + 1] = "box[0.35,7.68;15.90,3.12;" .. UI.PANEL .. "]"
		fs[#fs + 1] = "label[0.55,7.94;Identify this unknown geode specimen:]"
		for idx, item in ipairs(I.GEODE_SPECIES) do
			local col = (idx - 1) % 4
			local row = math.floor((idx - 1) / 4)
			local bx = 0.52 + col * 3.92
			local by = 8.28 + row * 1.16
			if st.solved and item.id == target.id then
				fs[#fs + 1] = UI.style_primary("guess_" .. item.id)
			end
			fs[#fs + 1] = string.format("button[%.2f,%.2f;3.78,0.98;guess_%s;%s]",
				bx, by, item.id, I.formspec_escape(item.name))
		end
	end

	return table.concat(fs)
end

---------------------------------------------------------------------------- 12. Botanical & Natural Symmetry Conservatory Guide

I.GLASSHOUSE_TOPICS = {
	{
		id = "sunflower_phyllotaxis",
		title = "Sunflower Phyllotaxis",
		symmetry = "137.508° Golden Angle (Fibonacci spirals)",
		angle_deg = 360 * (1 - 1 / I.PHI), -- exact 137.50776405...°
		category = "Non-periodic optimal packing",
		color = "#FACC15",
		summary = "Each new sunflower floret buds at the golden angle 360° / phi^2 = 137.508° from the last — the most irrational turn, preventing radial spokes so seeds pack tightly without gaps.",
		detail = "Count the clockwise and counter-clockwise spiral arcs (parastichies) on a sunflower head and you almost always land on consecutive Fibonacci numbers such as 21 & 34 or 34 & 55. Unlike periodic crystal lattices, living stems grow outward radially, so irrational golden-angle spacing beats rational 3-, 4-, or 6-fold angles.",
		connection = "Compare with Dan Shechtman's Al-Mn quasicrystals in the X-Ray Observatory: golden-ratio order (phi = 1.6180...) thrives whenever periodicity is relaxed!",
	},
	{
		id = "honeycomb_tessellation",
		title = "Honeycomb Tessellation",
		symmetry = "Plane group p6m (6-fold hexagonal lattice)",
		angle_deg = 120.0,
		category = "Minimal-perimeter 2D crystal tiling",
		color = "#F59E0B",
		summary = "Bees build hexagonal cells meeting at exact 120-degree corners (plane group p6m): Thomas Hales proved in 1999 that hexagons divide a plane into equal areas using the least total wax perimeter.",
		detail = "Because 360 / 120 = 3, three hexagons meet cleanly at every vertex with zero wasted space — obeying the exact same crystallographic restriction that permits 6-fold lattices in graphite and emerald beryl while banning periodic 5-fold honeycombs.",
		connection = "Visit the Impossible Room and Tile Gardens (pmm, pgg, p4, p4g) to see why 12 of the 17 plane groups fit our square grid while the 5 trigonal/hexagonal ones need 120-degree geometry.",
	},
	{
		id = "snowflake_dendrites",
		title = "Snowflake Dendrites",
		symmetry = "Hexagonal Ice Ih (point group 6/mmm, space group P6_3/mmc)",
		angle_deg = 60.0,
		category = "Molecular hydrogen-bonded crystal",
		color = "#67E8F9",
		summary = "Every water molecule in ordinary ice Ih forms four tetrahedral hydrogen bonds that link into puckered hexagonal rings — imparting macroscopic 6/mmm hexagonal symmetry to falling snow crystals.",
		detail = "As a tiny ice prism tumbles through shifting clouds of temperature and supersaturation, all six corners experience virtually identical growth conditions simultaneously, sprouting six matched dendritic arms while remaining unique from every other snowflake.",
		connection = "Compare Ice Ih (6/mmm) with Emerald Beryl (P6/mcc, 6/mmm) in the Underground Mine and Diamond's tetrahedral carbon network in Gallery 3.",
	},
	{
		id = "radiolaria_skeletons",
		title = "Radiolaria Skeletons",
		symmetry = "Icosahedral m-3-5 (radiolarians) / chiral 532 (icosahedral viral capsids)",
		angle_deg = 72.0,
		category = "Finite biological polyhedra",
		color = "#A78BFA",
		summary = "Microscopic marine radiolarians (such as Circogonia icosahedra) build hollow silica polyhedra approaching 120-operation icosahedral symmetry m-3-5 (six 5-fold axes), while many viral capsids have chiral rotational icosahedral symmetry 532 (60 proper rotations, no mirrors or inversion) because their coat proteins are built from chiral L-amino acids!",
		detail = "How do radiolarians and icosahedral viruses break the crystallographic restriction? They are finite closed objects, not infinitely repeating periodic lattices! And because biological viral coat proteins are built from chiral L-amino acids (plus achiral glycine), with no D-enantiomers, mirror reflections and inversion are impossible — leaving icosahedral capsids with only the 60 proper rotations of point group 532.",
		connection = "Visit the Impossible Room to see why 5-fold pentagons fail to tile space periodically, and fire the Observatory Diffractometer on Al-Mn Quasicrystal for 10-fold SAED diffraction spots.",
	},
	{
		id = "nautilus_quartz_spirals",
		title = "Nautilus & Quartz Spirals",
		symmetry = "Planispiral mirror m (Nautilus, 3D-achiral) vs chiral helicospiral snails & P3_1 2 1 / P3_2 2 1 quartz",
		angle_deg = 120.0,
		category = "Planispiral symmetry vs 3D chirality",
		color = "#34D399",
		summary = "A spiral is not automatically 3D-chiral! A chambered Nautilus coils flat in a single plane with a dividing mirror m (3D-achiral — flipping the shell over in 3D matches its reflection), whereas a helicospiral snail shell climbs out of that plane into a handed 3D cone lacking any mirror, inversion, or rotoinversion.",
		detail = "Crystals draw the same contrast between planispiral mirror symmetry (point group m) and helicospiral screw axes: alpha-quartz links SiO4 tetrahedra into right-handed P3_1 2 1 or left-handed P3_2 2 1 helices (120° turns paired with 1/3-cell shifts along c) that rotate polarized light in opposite directions. Biochemistry is homochiral too: ribosomal proteins use L-amino acids (plus achiral glycine), and canonical B-DNA winds into a right-handed helix!",
		connection = "Test chirality on the Workshop Try-it Pad (lever M), climb the 4_1 helix in Spiral Tower, and inspect Amethyst Quartz in the Underground Crystal Mine.",
	},
}

I.GLASSHOUSE_BY_ID = {}
for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do
	I.GLASSHOUSE_BY_ID[tp.id] = tp
end

function I.glasshouse_formspec(topic_id)
	local id = (type(topic_id) == "string" and I.GLASSHOUSE_BY_ID[topic_id]) and topic_id or I.GLASSHOUSE_TOPICS[1].id
	local tp = I.GLASSHOUSE_BY_ID[id]
	local fs = {
		UI.preamble(16.2, 10.8),
		UI.header(16.2, "Botanical & Natural Symmetry Conservatory Guide",
			"Explore how plants, shells, snow, and crystals shape symmetry across nature.",
			{ close_name = "close" }),
		-- Left sidebar: 5 topic buttons
		"box[0.35,1.68;5.35,8.76;" .. UI.PANEL .. "]",
		"label[0.55,1.94;Natural Phenomena (5):]",
	}

	for idx, item in ipairs(I.GLASSHOUSE_TOPICS) do
		local by = 2.26 + (idx - 1) * 1.56
		if item.id == id then
			fs[#fs + 1] = UI.style_primary("gh_" .. item.id)
		end
		fs[#fs + 1] = string.format("button[0.52,%.2f;5.00,1.34;gh_%s;%s]",
			by, item.id, I.formspec_escape(idx .. ". " .. item.title))
	end

	-- Right detail conservatory card
	fs[#fs + 1] = "box[5.90,1.68;9.95,8.76;" .. UI.WELL .. "]"
	fs[#fs + 1] = "box[6.12,1.92;9.50,0.12;" .. tp.color .. "FF]"
	local body = "<global size=15 color=" .. UI.TEXT .. ">"
		.. "<style size=21 color=" .. tp.color .. "><b>" .. ht_escape(tp.title) .. "</b></style>\n"
		.. "<b>Symmetry Classification:</b> <style color=" .. UI.TITLE .. "><b>" .. ht_escape(tp.symmetry) .. "</b></style>\n"
		.. "<b>Characteristic Angle:</b> " .. string.format("%.3f°", tp.angle_deg)
		.. "   |   <b>Regime:</b> " .. ht_escape(tp.category) .. "\n\n"
		.. "<style color=" .. UI.OK_TEXT .. "><b>How It Works</b></style>\n"
		.. ht_escape(tp.summary) .. "\n\n"
		.. "<style color=" .. UI.INFO_TEXT .. "><b>Crystallographic Comparison</b></style>\n"
		.. ht_escape(tp.detail) .. "\n\n"
		.. "<style color=" .. UI.WARN_TEXT .. "><b>Where to Explore in crystalminer</b></style>\n"
		.. ht_escape(tp.connection)
	fs[#fs + 1] = "hypertext[6.15,2.20;9.45,8.00;gh_body;" .. body .. "]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 13. 5x5 Symmetry Continent Atlas & Mine Elevator

-- Exact 5x5 Symmetry Continent grid (col 1..5 = X 400..1040 W->E, row 1..5 = Z 400..1040 S->N).
-- Zero Mystery Lab spoilers: Mystery Lab strictly displays symbol "?".
I.CONTINENT_WORLDS = {
	{ id = "mirror_plaza",       name = "Mirror Plaza",       short = "Mirror Plaza",  symbol = "m",    tier = 1, col = 1, row = 1, cx = 400,  cz = 400 },
	{ id = "twofold_yard",       name = "Twofold Yard",       short = "Twofold Yard",  symbol = "2",    tier = 1, col = 2, row = 1, cx = 560,  cz = 400 },
	{ id = "fourfold_tower",     name = "Fourfold Tower",     short = "Fourfold",      symbol = "4",    tier = 1, col = 3, row = 1, cx = 720,  cz = 400 },
	{ id = "inversion_core",     name = "Inversion Core",     short = "Inversion",     symbol = "-1",   tier = 1, col = 4, row = 1, cx = 880,  cz = 400 },
	{ id = "translation_hall",   name = "Translation Hall",   short = "Translation",   symbol = "P1",   tier = 1, col = 5, row = 1, cx = 1040, cz = 400 },

	{ id = "twin_mirrors",       name = "Twin Mirrors",       short = "Twin Mirrors",  symbol = "mm2",  tier = 2, col = 1, row = 2, cx = 400,  cz = 560 },
	{ id = "monoclinic_cube",    name = "Monoclinic Cube",    short = "Monoclinic",    symbol = "2/m",  tier = 2, col = 2, row = 2, cx = 560,  cz = 560 },
	{ id = "square_court",       name = "Square Court",       short = "Square Court",  symbol = "4mm",  tier = 2, col = 3, row = 2, cx = 720,  cz = 560 },
	{ id = "orthorhombic_cube",  name = "Orthorhombic Cube",  short = "Orthorhombic",  symbol = "mmm",  tier = 2, col = 4, row = 2, cx = 880,  cz = 560 },
	{ id = "diagonal_cube",      name = "Diagonal Cube",      short = "Diagonal Cube", symbol = "3",    tier = 3, col = 5, row = 2, cx = 1040, cz = 560 },

	{ id = "rotoinversion_room", name = "Rotoinversion Room", short = "Rotoinversion", symbol = "-4",   tier = 3, col = 1, row = 3, cx = 400,  cz = 720 },
	{ id = "bar_three_room",     name = "Bar-Three Room",     short = "Bar-Three",     symbol = "-3",   tier = 3, col = 2, row = 3, cx = 560,  cz = 720 },
	{ id = "kaleidoscope",       name = "Kaleidoscope",       short = "Kaleidoscope",  symbol = "m-3m", tier = 3, col = 3, row = 3, cx = 720,  cz = 720 },
	{ id = "impossible_room",    name = "Impossible Room",    short = "Impossible",    symbol = "1",    tier = 3, col = 4, row = 3, cx = 880,  cz = 720 },
	{ id = "screw_hall",         name = "Screw Hall",         short = "Screw Hall",    symbol = "P2_1", tier = 4, col = 5, row = 3, cx = 1040, cz = 720 },

	{ id = "glide_hall",         name = "Glide Hall",         short = "Glide Hall",    symbol = "Pa",   tier = 4, col = 1, row = 4, cx = 400,  cz = 880 },
	{ id = "spiral_tower",       name = "Spiral Tower",       short = "Spiral Tower",  symbol = "P4_1", tier = 4, col = 2, row = 4, cx = 560,  cz = 880 },
	{ id = "mystery_lab",        name = "Mystery Lab",        short = "Mystery Lab",   symbol = "?",    tier = 4, col = 3, row = 4, cx = 720,  cz = 880 },
	{ id = "free_lab",           name = "Free Lab",           short = "Free Lab",      symbol = "1",    tier = 4, col = 4, row = 4, cx = 880,  cz = 880 },
	{ id = "mirror_tiles",       name = "Mirror Tiles",       short = "Mirror Tiles",  symbol = "pmm",  tier = 4, col = 5, row = 4, cx = 1040, cz = 880 },

	{ id = "glide_tiles",        name = "Glide Tiles",        short = "Glide Tiles",   symbol = "pgg",  tier = 4, col = 1, row = 5, cx = 400,  cz = 1040 },
	{ id = "pinwheel_tiles",     name = "Pinwheel Tiles",     short = "Pinwheel",      symbol = "p4",   tier = 4, col = 2, row = 5, cx = 560,  cz = 1040 },
	{ id = "weave_tiles",        name = "Weave Tiles",        short = "Weave Tiles",   symbol = "p4g",  tier = 4, col = 3, row = 5, cx = 720,  cz = 1040 },
}

I.CONTINENT_BY_ID = {}
I.CONTINENT_GRID = {}
for _, w in ipairs(I.CONTINENT_WORLDS) do
	I.CONTINENT_BY_ID[w.id] = w
	I.CONTINENT_GRID[w.col .. "," .. w.row] = w
end

I.CONTINENT_JUNCTIONS = {
	{ id = "sw_junction", name = "SW Tier-1/2 Junction Plaza", x = 480, z = 480, worlds = { "mirror_plaza", "twofold_yard", "twin_mirrors", "monoclinic_cube" } },
	{ id = "se_junction", name = "SE Tier-1/2 Junction Plaza", x = 800, z = 480, worlds = { "fourfold_tower", "inversion_core", "square_court", "orthorhombic_cube" } },
	{ id = "nw_junction", name = "NW Tier-3/4 Junction Plaza", x = 480, z = 800, worlds = { "rotoinversion_room", "bar_three_room", "glide_hall", "spiral_tower" } },
	{ id = "ne_junction", name = "NE Tier-3/4 Junction Plaza", x = 800, z = 800, worlds = { "kaleidoscope", "impossible_room", "mystery_lab", "free_lab" } },
}

I.ATLAS_HUB_DESTS = {
	{ id = "portal_hall", label = "Portal Hall",      short = "Portal Hall",   x = 0,   z = 70 },
	{ id = "foyer",       label = "Museum Foyer",     short = "Museum Foyer",  x = 0,   z = -44 },
	{ id = "market",      label = "Market Square",    short = "Market Square", x = 0,   z = -153 },
	{ id = "synchrotron", label = "Synchrotron Lab",  short = "Synchrotron",   x = 0,   z = 148 },
	{ id = "geodes",      label = "Underground Mine", short = "Mine Hub",      x = 146, z = -76 },
}

I.MINE_SURFACE_POS = { x = 146, y = 1, z = -76 }
I.MINE_HUB_POS = { x = 146, y = -18, z = -76 }

I.MAZE_CENTER = { x = -101, z = 25, court_half = 5 }
I.MAZE_START_GATES = {
	{ id = "south", label = "South Gate", x = -101, y = 1, z = 7,  yaw = 0 },
	{ id = "north", label = "North Gate", x = -101, y = 1, z = 43, yaw = math.pi },
}
I.SEAT_MAX_REACH = 4.0

--- Computes horizontal distance (blocks) between two { x, z } positions.
function I.continent_distance(pos_a, pos_b)
	local ax = tonumber(pos_a and pos_a.x) or 0
	local az = tonumber(pos_a and pos_a.z) or 0
	local bx = tonumber(pos_b and (pos_b.x or pos_b.cx)) or 0
	local bz = tonumber(pos_b and (pos_b.z or pos_b.cz)) or 0
	local dx, dz = bx - ax, bz - az
	return math.sqrt(dx * dx + dz * dz)
end

--- Returns cardinal neighbors { { dir = "N"|"S"|"E"|"W", world = w }, ... } connected along Crystal Avenues.
function I.continent_neighbors(world_id)
	local w = I.CONTINENT_BY_ID[world_id]
	if not w then return {} end
	local dirs = {
		{ "N", 0, 1 },
		{ "S", 0, -1 },
		{ "E", 1, 0 },
		{ "W", -1, 0 },
	}
	local out = {}
	for _, d in ipairs(dirs) do
		local nb = I.CONTINENT_GRID[(w.col + d[2]) .. "," .. (w.row + d[3])]
		if nb then out[#out + 1] = { dir = d[1], world = nb } end
	end
	return out
end

--- Summarizes player's current location on the Symmetry Continent or Symmetry Town.
function I.continent_location(player_pos)
	local p = type(player_pos) == "table" and player_pos or { x = 0, y = 1, z = 70 }
	local px, py, pz = tonumber(p.x) or 0, tonumber(p.y) or 1, tonumber(p.z) or 0
	-- Check Town / Museum / Mine plateau first
	if px >= -200 and px <= 200 and pz >= -250 and pz <= 250 then
		local area = (py <= -6) and "Underground Crystal Mine" or "Symmetry Town & Museum"
		return {
			kind = "town",
			label = area,
			current_world = nil,
			neighbors = {},
			nearest_world = I.CONTINENT_BY_ID.mirror_plaza,
			nearest_dist = I.continent_distance(p, I.CONTINENT_BY_ID.mirror_plaza),
		}
	end
	-- Check the 4 Tier Junction Plazas
	for _, j in ipairs(I.CONTINENT_JUNCTIONS) do
		if math.abs(px - j.x) <= 24 and math.abs(pz - j.z) <= 24 then
			local nbs = {}
			local best_nb, best_nb_d = nil, math.huge
			for _, wid in ipairs(j.worlds) do
				local w = I.CONTINENT_BY_ID[wid]
				if w then
					nbs[#nbs + 1] = { dir = "Link", world = w }
					local d = I.continent_distance(p, w)
					if d < best_nb_d then
						best_nb, best_nb_d = w, d
					end
				end
			end
			return {
				kind = "junction",
				label = j.name,
				junction = j,
				current_world = nil,
				neighbors = nbs,
				nearest_world = best_nb or I.CONTINENT_BY_ID.mirror_plaza,
				nearest_dist = best_nb and best_nb_d or 0,
			}
		end
	end
	-- Otherwise find nearest Symmetry World
	local best, best_d = I.CONTINENT_WORLDS[1], math.huge
	for _, w in ipairs(I.CONTINENT_WORLDS) do
		local d = I.continent_distance(p, w)
		if d < best_d then best, best_d = w, d end
	end
	local inside = (math.abs(px - best.cx) <= 72 and math.abs(pz - best.cz) <= 72)
	return {
		kind = inside and "world" or "wilds",
		label = inside and (best.name .. " (" .. best.symbol .. ", Tier " .. best.tier .. ")")
			or ("Crystal Wilds near " .. best.name),
		current_world = inside and best or nil,
		neighbors = I.continent_neighbors(best.id),
		nearest_world = best,
		nearest_dist = best_d,
	}
end

--- Computes Mine Cage Elevator destination (surface <-> underground hub).
function I.mine_elevator_target(player_pos, ground_y)
	local gy = tonumber(ground_y) or 0
	local py = tonumber(player_pos and player_pos.y) or (gy + 1)
	if py <= gy - 6 then
		return {
			x = I.MINE_SURFACE_POS.x,
			y = gy + I.MINE_SURFACE_POS.y,
			z = I.MINE_SURFACE_POS.z,
		}, "up", "Surface Mine Headframe"
	end
	return {
		x = I.MINE_HUB_POS.x,
		y = gy + I.MINE_HUB_POS.y,
		z = I.MINE_HUB_POS.z,
	}, "down", "Underground Crystal Mine Hub"
end

function I.continent_atlas_formspec(player_pos, player_tier, notice, is_unlocked_fn)
	local p = type(player_pos) == "table" and player_pos or { x = 0, y = 1, z = 70 }
	local tier = math.max(0, math.floor(tonumber(player_tier) or 0))
	local loc = I.continent_location(p)
	local function world_open(w)
		if type(is_unlocked_fn) == "function" then
			return is_unlocked_fn(w) == true
		end
		return w.tier <= tier
	end
	local unlocked_cnt = 0
	for _, w in ipairs(I.CONTINENT_WORLDS) do
		if world_open(w) then unlocked_cnt = unlocked_cnt + 1 end
	end
	local tier_bg = {
		[1] = "#1E4D5CFF",
		[2] = "#2B4C7EFF",
		[3] = "#4E3474FF",
		[4] = "#165246FF",
	}

	local sub_ht = string.format("<b>Tier %d</b> (%d/23)  ·  <b>Here:</b> %s (%d, %d, %d)  ·  <b>Nearest:</b> %s (%.0fm)",
		tier, unlocked_cnt, ht_escape(loc.label), math.floor(p.x or 0), math.floor(p.y or 1), math.floor(p.z or 0),
		ht_escape(loc.nearest_world.name), loc.nearest_dist)

	local fs = {
		UI.preamble(18.7, 11.6),
		UI.header(18.7, "5x5 Symmetry Continent Atlas", sub_ht, {
			sub_raw = true, close_name = "close",
		}),
	}

	-- Connected Crystal Avenue neighbors strip
	local nb_parts = {}
	for _, item in ipairs(loc.neighbors) do
		local w = item.world
		local badge = world_open(w) and ("T" .. w.tier) or ("T" .. w.tier .. " Locked")
		nb_parts[#nb_parts + 1] = "<b>" .. ht_escape(item.dir .. ":") .. "</b> "
			.. ht_escape(string.format("%s [%s, %s, %.0fm]", w.name, w.symbol, badge, I.continent_distance(p, w)))
	end
	local nb_line = #nb_parts > 0
		and ("<b>Crystal Avenue Connections:</b> " .. table.concat(nb_parts, "   |   "))
		or "<b>Crystal Avenues:</b> Travel to any unlocked Symmetry World below (160 m spacing along N/S/E/W roads) or warp across Symmetry Town!"
	if type(notice) == "string" and notice ~= "" then
		nb_line = "<style color=" .. UI.WARN_TEXT .. "><b>" .. ht_escape(notice) .. "</b></style>\n" .. nb_line
	end
	fs[#fs + 1] = "box[0.35,1.68;18.00,0.92;" .. UI.WELL .. "]"
	fs[#fs + 1] = "hypertext[0.55,1.78;17.60,0.75;atlas_nb;<global size=13 color=" .. UI.TEXT .. ">" .. nb_line .. "]"

	-- 5x5 grid: Row 5 (North, Z=1040) at top -> Row 1 (South, Z=400) at bottom
	fs[#fs + 1] = "label[0.42,2.80;North (Z=1040) at top · Click any UNLOCKED world for instant travel (distance shown in metres):]"
	for row = 5, 1, -1 do
		local by = 3.04 + (5 - row) * 1.24
		for col = 1, 5 do
			local bx = 0.35 + (col - 1) * 3.62
			local w = I.CONTINENT_GRID[col .. "," .. row]
			if w then
				local is_open = world_open(w)
				local is_here = (loc.current_world and loc.current_world.id == w.id)
				local d = math.floor(I.continent_distance(p, w) + 0.5)
				if is_here then
					fs[#fs + 1] = UI.style_accent("atlas_" .. w.id)
				elseif is_open then
					fs[#fs + 1] = "style[atlas_" .. w.id .. ";bgcolor=" .. (tier_bg[w.tier] or UI.BTN) .. ";textcolor=" .. UI.BTN_TEXT .. "]"
				else
					fs[#fs + 1] = UI.style_disabled("atlas_" .. w.id)
				end
				local badge = is_here and "HERE" or (is_open and ("T" .. w.tier) or ("T" .. w.tier .. " Lock"))
				local lbl = string.format("%s [%s]\n%s · %dm", w.short, w.symbol, badge, d)
				fs[#fs + 1] = string.format("button[%.2f,%.2f;3.52,1.10;atlas_%s;%s]",
					bx, by, w.id, I.formspec_escape(lbl))
			else
				fs[#fs + 1] = string.format("box[%.2f,%.2f;3.52,1.10;%s]", bx, by, UI.PANEL)
				local wild_txt = (col == 4)
					and "<global size=11 color=" .. UI.MUTED .. "><b>Crystal Highlands</b>\nAmethyst peaks & wild geode caves"
					or "<global size=11 color=" .. UI.MUTED .. "><b>Crystal Avenues</b>\nFollow paved roads between worlds"
				fs[#fs + 1] = string.format("hypertext[%.2f,%.2f;3.32,0.95;wild_%d_%d;%s]",
					bx + 0.10, by + 0.10, col, row, wild_txt)
			end
		end
	end

	-- Bottom Town Hub one-click quick travel strip (5 evenly-spaced primary buttons)
	fs[#fs + 1] = "label[0.42,9.38;Symmetry Town & Museum Hub Quick Travel:]"
	for i, hub in ipairs(I.ATLAS_HUB_DESTS) do
		local bx = 0.35 + (i - 1) * 3.62
		local d = math.floor(I.continent_distance(p, hub) + 0.5)
		fs[#fs + 1] = UI.style_primary("hub_" .. hub.id)
		fs[#fs + 1] = string.format("button[%.2f,9.65;3.52,0.90;hub_%s;%s]",
			bx, hub.id, I.formspec_escape(hub.short .. "\n(" .. d .. "m)"))
	end
	fs[#fs + 1] = "label[0.42,10.85;Tier Badges: T1 Single Ops | T2 Combining | T3 3D & Cubic | T4 Lattices, Screws, Glides & Tiles (unlock via /quiz)]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- Luanti bindings

local bound_targets = setmetatable({}, { __mode = "k" })

--- Attaches all interactive dispatchers, direct openers, formspec handlers, chair-sit globalstep,
-- caffeine timers, stage demos, and disconnect cleanup to a Luanti `core` + `cm` table.
-- Safe to call more than once (idempotent); never exposes storage on `cm`.
function I.bind(engine_core, cm_table, mod_storage)
	if not engine_core or not cm_table then return I end
	cm_table.INTERACTIONS = I
	local existing = bound_targets[cm_table]
	if existing then
		if mod_storage and not existing.storage then existing.storage = mod_storage end
		return I
	end
	local state_box = { storage = mod_storage }
	bound_targets[cm_table] = state_box

	-- Per-player transient states (all cleaned on on_leaveplayer).
	local bragg_state = {}
	local diff_state = {}
	local cafe_state = {}
	local shop_state = {}
	local specimen_state = {}
	local synchrotron_state = {}
	local geode_state = {}
	local glasshouse_state = {}
	local atlas_notice = {}
	local caffeine_active = {} -- name -> { seq = N, drink = id }
	local next_caffeine_seq = 0
	local seated = {}          -- name -> { pos = {x,y,z}, prev_pos = {x,y,z} }
	local maze_runs = {}       -- name -> { start = seconds }
	local maze_gate_seq = {}   -- name -> alternating outer gate counter (1=South, 2=North)
	local mem_maze_best = {}   -- fallback when no storage/progress
	local mem_notebook = {}    -- fallback when no storage/progress

	-- Shared live Amphitheatre stage demo tracker.
	local stage_state = { seq = 0, blocks = {}, active_id = nil }

	local function resolve_storage()
		return state_box.storage or cm_table.storage
	end

	local function now_s()
		if engine_core.get_us_time then return engine_core.get_us_time() / 1e6 end
		return os.clock()
	end

	local function say(name, text, colour)
		if cm_table.say then
			cm_table.say(name, text, colour)
		elseif engine_core.chat_send_player then
			engine_core.chat_send_player(name, text)
		end
	end

	local function play_sound(sound_name, player_name)
		if cm_table.sound then cm_table.sound(sound_name, player_name) end
	end

	local function online_player(name)
		if type(name) ~= "string" or name == "" then return nil end
		if engine_core.get_player_by_name then
			return engine_core.get_player_by_name(name)
		end
		return nil
	end

	local function player_name_of(player)
		if type(player) == "string" then return player end
		if player and player.is_player and not player:is_player() then return nil end
		if player and player.get_player_name then return player:get_player_name() end
		return nil
	end

	local function check_open(name)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		if engine_core.get_player_by_name and not engine_core.get_player_by_name(name) then
			return false, "Player is not online."
		end
		local ok, reason = I.can_open(name, cm_table.window_open)
		if not ok then
			say(name, reason, "#FFFF60")
			return false, reason
		end
		return true
	end

	-- Unified physics reconciler: sitting ALWAYS wins over caffeine boost while seated;
	-- standing restores caffeine boost if still active, or normal physics otherwise.
	local function apply_player_physics(name, player)
		local pl = player or online_player(name)
		if not pl or not pl.set_physics_override then return end
		if seated[name] then
			pl:set_physics_override({ speed = I.SIT_PHYSICS.speed, jump = I.SIT_PHYSICS.jump })
		elseif caffeine_active[name] then
			pl:set_physics_override({ speed = I.CAFFEINE_PHYSICS.speed, jump = I.CAFFEINE_PHYSICS.jump })
		else
			pl:set_physics_override({ speed = I.NORMAL_PHYSICS.speed, jump = I.NORMAL_PHYSICS.jump })
		end
	end

	-------------------------------------------------------- storage helpers (Maze Best & Mystery Notebook)

	local function load_maze_best(name)
		local st = resolve_storage()
		if st and type(st.get_string) == "function" then
			local v = tonumber(st:get_string(I.MAZE_BEST_PREFIX .. name))
			if v and v > 0 then return v end
			return nil
		end
		if type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			local v = type(p) == "table" and tonumber(p.maze_best) or nil
			if v and v > 0 then return v end
		end
		return mem_maze_best[name]
	end

	local function save_maze_best(name, val)
		mem_maze_best[name] = val
		local encoded = string.format("%.3f", val)
		local st = resolve_storage()
		if st and type(st.set_string) == "function" then
			st:set_string(I.MAZE_BEST_PREFIX .. name, encoded)
		elseif type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			if type(p) == "table" then
				p.maze_best = val
				if type(cm_table.save_progress) == "function" then cm_table.save_progress(name) end
			end
		end
	end

	local function load_notebook(name)
		local st = resolve_storage()
		if st and type(st.get_string) == "function" then
			local raw = st:get_string(I.NOTEBOOK_PREFIX .. name)
			local parsed = I.parse_notebook(raw)
			mem_notebook[name] = parsed
			return parsed
		end
		if type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			if type(p) == "table" and p.mystery_notes ~= nil then
				local parsed = I.parse_notebook(p.mystery_notes)
				mem_notebook[name] = parsed
				return parsed
			end
		end
		local parsed = I.parse_notebook(mem_notebook[name])
		mem_notebook[name] = parsed
		return parsed
	end

	local function save_notebook(name, note)
		local clean = I.parse_notebook(note)
		mem_notebook[name] = clean
		local encoded = I.serialize_notebook(clean)
		local st = resolve_storage()
		if st and type(st.set_string) == "function" then
			st:set_string(I.NOTEBOOK_PREFIX .. name, encoded)
		elseif type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			if type(p) == "table" then
				p.mystery_notes = encoded
				if type(cm_table.save_progress) == "function" then cm_table.save_progress(name) end
			end
		end
	end

	-------------------------------------------------------- Direct Openers

	local function open_bragg_lab(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = bragg_state[name] or I.default_bragg_state()
		bragg_state[name] = st
		engine_core.show_formspec(name, I.FORMS.bragg, I.bragg_formspec(st))
		return true
	end
	cm_table.open_bragg_lab = open_bragg_lab

	local function open_diffractometer(name, sample_id)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = diff_state[name] or { sample = "nacl", scans = 0 }
		if type(sample_id) == "string" and I.LAUE_BY_ID[sample_id] then
			st.sample = sample_id
		end
		diff_state[name] = st
		engine_core.show_formspec(name, I.FORMS.diffractometer, I.diffractometer_formspec(st.sample, false, st.scans))
		return true
	end
	cm_table.open_diffractometer = open_diffractometer

	local function open_cafe_menu(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = cafe_state[name] or {}
		cafe_state[name] = st
		engine_core.show_formspec(name, I.FORMS.cafe, I.cafe_formspec(st.drink, caffeine_active[name] ~= nil))
		return true
	end
	cm_table.open_cafe_menu = open_cafe_menu

	local function open_specimen_card(name, specimen_id, pos)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local sp = I.resolve_specimen(specimen_id, pos)
		specimen_state[name] = sp.id
		engine_core.show_formspec(name, I.FORMS.specimen, I.specimen_formspec(sp.id))
		return true
	end
	cm_table.open_specimen_card = open_specimen_card

	local function open_unit_cell_shop(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = shop_state[name] or { palette = "classic_rainbow", notice = "" }
		shop_state[name] = st
		engine_core.show_formspec(name, I.FORMS.shop, I.unit_cell_shop_formspec(st.palette, st.notice))
		return true
	end
	cm_table.open_unit_cell_shop = open_unit_cell_shop

	local function stage_bounds()
		local gy = tonumber(cm_table.GROUND_Y) or 0
		local b = I.STAGE_DEMO_BOUNDS
		return { x = b.x0, y = gy + b.y0, z = b.z0 }, { x = b.x1, y = gy + b.y1, z = b.z1 }
	end

	local function load_stage_area()
		if engine_core.load_area then
			local pmin, pmax = stage_bounds()
			engine_core.load_area(pmin, pmax)
		end
	end

	local function clear_stage_demo()
		stage_state.seq = stage_state.seq + 1
		stage_state.active_id = nil
		load_stage_area()
		if engine_core.set_node then
			for _, p in ipairs(stage_state.blocks) do
				engine_core.set_node({ x = p.x, y = p.y, z = p.z }, { name = "air" })
			end
			-- Also sweep any stale demo-coloured nodes stranded inside the stage air volume
			-- (e.g., after an abrupt crash/kill), strictly leaving non-demo nodes untouched.
			if engine_core.get_node then
				local pmin, pmax = stage_bounds()
				for x = pmin.x, pmax.x do
					for y = pmin.y, pmax.y do
						for z = pmin.z, pmax.z do
							local pos = { x = x, y = y, z = z }
							local cur = engine_core.get_node(pos)
							if cur and I.STAGE_DEMO_NODES[cur.name] then
								engine_core.set_node(pos, { name = "air" })
							end
						end
					end
				end
			end
		end
		stage_state.blocks = {}
		return true
	end
	cm_table.clear_stage_demo = clear_stage_demo

	local function stage_audience(initiator_name, gy)
		local ox = I.STAGE_ORIGIN.x
		local oy = (tonumber(gy) or 0) + I.STAGE_ORIGIN.y
		local oz = I.STAGE_ORIGIN.z
		local r2 = I.STAGE_AUDIENCE_RADIUS * I.STAGE_AUDIENCE_RADIUS
		local out, seen = {}, {}
		if type(engine_core.get_connected_players) == "function" then
			for _, pl in ipairs(engine_core.get_connected_players() or {}) do
				local pname = player_name_of(pl)
				local p = pname and pl.get_pos and pl:get_pos() or nil
				if pname and not seen[pname] and p
					and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" then
					local dx, dy, dz = p.x - ox, p.y - oy, p.z - oz
					if dx * dx + dy * dy + dz * dz <= r2 then
						seen[pname] = true
						out[#out + 1] = pname
					end
				end
			end
		elseif initiator_name and online_player(initiator_name) then
			out[1] = initiator_name
		end
		return out
	end

	local function run_stage_demo(name, demo_id)
		local gy = tonumber(cm_table.GROUND_Y) or 0
		local plan = I.stage_demo_steps(demo_id, gy)
		clear_stage_demo()
		local seq = stage_state.seq
		stage_state.active_id = plan.demo.id
		local placed_keys = {}
		local function place_step(step)
			if stage_state.seq ~= seq then return end
			load_stage_area()
			local step_changed = {}
			local any_placed = false
			if engine_core.set_node then
				for _, b in ipairs(step.blocks) do
					local pos = { x = b.x, y = b.y, z = b.z }
					local cur = engine_core.get_node and engine_core.get_node(pos) or { name = "air" }
					local k = b.x .. "," .. b.y .. "," .. b.z
					if cur.name == "air" or cur.name == "ignore" or placed_keys[k] then
						engine_core.set_node(pos, { name = b.name })
						step_changed[k] = true
						any_placed = true
						if not placed_keys[k] then
							placed_keys[k] = true
							stage_state.blocks[#stage_state.blocks + 1] = pos
						end
					end
				end
			end
			if any_placed and type(cm_table.free_trapped_players) == "function" then
				cm_table.free_trapped_players(step_changed)
			end
			local msg = "[Stage Demo · " .. plan.demo.name .. "] " .. step.label
			for _, listener in ipairs(stage_audience(name, gy)) do
				say(listener, msg, "#80E0FF")
				play_sound("crystalminer_copy", listener)
			end
		end

		if engine_core.after then
			for idx, step in ipairs(plan.steps) do
				local delay = (idx - 1) * 0.9
				if delay == 0 then
					place_step(step)
				else
					engine_core.after(delay, function() place_step(step) end)
				end
			end
			local clear_delay = (#plan.steps) * 0.9 + 4.5
			engine_core.after(clear_delay, function()
				if stage_state.seq ~= seq then return end
				clear_stage_demo()
				for _, listener in ipairs(stage_audience(name, gy)) do
					say(listener, "[Stage Demo] Stage cleared cleanly back to air.", "#A0A0A0")
				end
			end)
		else
			for _, step in ipairs(plan.steps) do place_step(step) end
		end
		return true, plan.demo
	end
	cm_table.run_stage_demo = run_stage_demo

	local function open_stage_demo(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		engine_core.show_formspec(name, I.FORMS.stage, I.stage_demo_formspec(stage_state.active_id, ""))
		return true
	end
	cm_table.open_stage_demo = open_stage_demo

	local function open_mystery_notebook(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local note = load_notebook(name)
		engine_core.show_formspec(name, I.FORMS.notebook, I.mystery_notebook_formspec(note))
		return true
	end
	cm_table.open_mystery_notebook = open_mystery_notebook

	local function open_synchrotron(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = synchrotron_state[name] or I.default_synchrotron_state()
		synchrotron_state[name] = st
		engine_core.show_formspec(name, I.FORMS.synchrotron, I.synchrotron_formspec(st))
		return true
	end
	cm_table.open_synchrotron = open_synchrotron

	local function open_geode_lab(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local st = geode_state[name] or I.default_geode_state(1)
		geode_state[name] = st
		engine_core.show_formspec(name, I.FORMS.geode_lab, I.geode_lab_formspec(st))
		return true
	end
	cm_table.open_geode_lab = open_geode_lab

	local function open_glasshouse(name, topic_id)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local tid = (type(topic_id) == "string" and I.GLASSHOUSE_BY_ID[topic_id]) and topic_id
			or glasshouse_state[name] or I.GLASSHOUSE_TOPICS[1].id
		glasshouse_state[name] = tid
		engine_core.show_formspec(name, I.FORMS.glasshouse, I.glasshouse_formspec(tid))
		return true
	end
	cm_table.open_glasshouse = open_glasshouse

	local function player_tier_of(name)
		if type(cm_table.progress) == "function" then
			local p = cm_table.progress(name)
			if type(p) == "table" and tonumber(p.tier) then
				return math.max(0, math.floor(tonumber(p.tier)))
			end
		end
		return 0
	end

	local function is_world_unlocked(name, w, tier)
		if type(cm_table.unlocked) == "function" then
			local target = (type(cm_table.live_by_id) == "function" and cm_table.live_by_id(w.id)) or w
			return cm_table.unlocked(name, target) == true
		end
		local t = (tier ~= nil) and tier or player_tier_of(name)
		return w.tier <= t
	end

	local function open_continent_atlas(name, notice)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local pl = online_player(name)
		local pos = (pl and pl.get_pos and pl:get_pos()) or { x = 0, y = 1, z = 70 }
		local tier = player_tier_of(name)
		if notice ~= nil then atlas_notice[name] = notice end
		engine_core.show_formspec(name, I.FORMS.continent_atlas,
			I.continent_atlas_formspec(pos, tier, atlas_notice[name], function(w)
				return is_world_unlocked(name, w, tier)
			end))
		return true
	end
	cm_table.open_continent_atlas = open_continent_atlas

	local function stand_up(name, player, keep_pos)
		local info = seated[name]
		if not info then return false end
		seated[name] = nil
		local pl = player or online_player(name)
		if pl then
			if pl.set_eye_offset then
				pl:set_eye_offset({ x = I.STAND_EYE_OFFSET.x, y = I.STAND_EYE_OFFSET.y, z = I.STAND_EYE_OFFSET.z })
			end
			apply_player_physics(name, pl)
			if not keep_pos and pl.set_pos and info.pos then
				local target = info.prev_pos
				local use_prev = false
				if target and type(target.x) == "number" and type(target.y) == "number" and type(target.z) == "number" then
					local dx = target.x - info.pos.x
					local dz = target.z - info.pos.z
					if dx * dx + dz * dz <= 4.0 then use_prev = true end
				end
				if use_prev then
					pl:set_pos({ x = target.x, y = target.y, z = target.z })
				else
					pl:set_pos({ x = info.pos.x, y = info.pos.y + 0.55, z = info.pos.z })
				end
			end
		end
		return true
	end

	local function start_maze_run(name, force_gate)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		local pl = online_player(name)
		if engine_core.get_player_by_name and not pl then return false, "Player is not online." end
		local cur_pos = pl and pl.get_pos and pl:get_pos() or nil
		local mc = I.MAZE_CENTER
		local in_courtyard = cur_pos
			and type(cur_pos.x) == "number" and type(cur_pos.z) == "number"
			and math.abs(cur_pos.x - mc.x) <= mc.court_half
			and math.abs(cur_pos.z - mc.z) <= mc.court_half
		local gate_used = nil
		if pl and pl.set_pos and (force_gate == true or in_courtyard) then
			if seated[name] then stand_up(name, pl, true) end
			local idx = ((maze_gate_seq[name] or 0) % #I.MAZE_START_GATES) + 1
			maze_gate_seq[name] = idx
			local g = I.MAZE_START_GATES[idx]
			local gy = tonumber(cm_table.GROUND_Y) or 0
			local target = { x = g.x, y = gy + g.y, z = g.z }
			if engine_core.load_area then
				engine_core.load_area(
					{ x = target.x - 4, y = target.y - 2, z = target.z - 4 },
					{ x = target.x + 4, y = target.y + 4, z = target.z + 4 })
			end
			pl:set_pos(target)
			if pl.set_look_horizontal then pl:set_look_horizontal(g.yaw) end
			if pl.set_look_vertical then pl:set_look_vertical(0) end
			gate_used = g
		end
		local t0 = now_s()
		maze_runs[name] = { start = t0 }
		play_sound("crystalminer_portal", name)
		if pl and cm_table.show_title then
			cm_table.show_title(pl, "2-Fold Maze Timer Started!",
				gate_used and (gate_used.label .. " — race to the central emerald crystal") or "Race to the central emerald crystal")
		end
		if gate_used then
			say(name, "2-Fold Hedge Maze timer started at the " .. gate_used.label
				.. "! Reach the central emerald crystal — every corridor has a 180-degree twin across the centre.", "#7CE8B0")
		else
			say(name, "2-Fold Hedge Maze timer started! Reach the central emerald crystal — every corridor has a 180-degree twin across the centre.", "#7CE8B0")
		end
		return true, t0, gate_used
	end
	cm_table.start_maze_run = start_maze_run

	local function finish_maze_run(name)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		if engine_core.get_player_by_name and not online_player(name) then
			return false, "Player is not online."
		end
		local run = maze_runs[name]
		if not run then
			say(name, "Click any 2-Fold Maze entrance beacon (or talk to Tessa) to start a timed run first!", "#FFFF60")
			return false, "No active maze run."
		end
		maze_runs[name] = nil
		local elapsed = math.max(0.01, now_s() - run.start)
		local prev_best = load_maze_best(name)
		local best, is_new_best = I.maze_best_update(prev_best, elapsed)
		if is_new_best then save_maze_best(name, best) end
		play_sound("crystalminer_right", name)
		say(name, string.format("2-Fold Maze finished in %.2fs! Personal best: %.2fs%s",
			elapsed, best, is_new_best and " (NEW BEST!)" or ""), "#60FF60")
		local can_show = I.can_open(name, cm_table.window_open)
		if can_show then
			engine_core.show_formspec(name, I.FORMS.maze_finish, I.maze_finish_formspec(elapsed, best, is_new_best))
		end
		return true, elapsed, best, is_new_best
	end
	cm_table.finish_maze_run = finish_maze_run

	local function sit_toggle(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local pl = (type(player) == "table" and player.set_pos) and player or online_player(name)
		if not pl then return false end
		if seated[name] then
			stand_up(name, pl)
			say(name, "You stand up.", "#B8C4DC")
			return true, "stood"
		end
		if type(pos) ~= "table" or type(pos.x) ~= "number" or type(pos.y) ~= "number" or type(pos.z) ~= "number" then
			return false
		end
		local prev_pos = pl.get_pos and pl:get_pos() or nil
		if prev_pos and type(prev_pos.x) == "number" and type(prev_pos.y) == "number" and type(prev_pos.z) == "number" then
			local dx, dy, dz = prev_pos.x - pos.x, prev_pos.y - pos.y, prev_pos.z - pos.z
			local max_r = I.SEAT_MAX_REACH
			if dx * dx + dy * dy + dz * dz > max_r * max_r then
				say(name, "Move closer to take a seat.", "#FFFF60")
				return false, "too_far"
			end
		end
		local rx, ry, rz = math.floor(pos.x + 0.5), math.floor(pos.y + 0.5), math.floor(pos.z + 0.5)
		local occupied = false
		local stale = nil
		for other_name, info in pairs(seated) do
			if other_name ~= name and info and info.pos then
				if engine_core.get_player_by_name and not online_player(other_name) then
					stale = stale or {}
					stale[#stale + 1] = other_name
				elseif math.floor(info.pos.x + 0.5) == rx
					and math.floor(info.pos.y + 0.5) == ry
					and math.floor(info.pos.z + 0.5) == rz then
					occupied = true
					break
				end
			end
		end
		if stale then
			for _, sname in ipairs(stale) do seated[sname] = nil end
		end
		if occupied then
			say(name, "Someone is already sitting here.", "#FFFF60")
			return false, "occupied"
		end
		seated[name] = {
			pos = { x = pos.x, y = pos.y, z = pos.z },
			prev_pos = prev_pos and { x = prev_pos.x, y = prev_pos.y, z = prev_pos.z } or nil,
		}
		if pl.set_pos then
			pl:set_pos({ x = pos.x, y = pos.y + 0.1, z = pos.z })
		end
		if pl.set_eye_offset then
			pl:set_eye_offset({ x = I.SIT_EYE_OFFSET.x, y = I.SIT_EYE_OFFSET.y, z = I.SIT_EYE_OFFSET.z })
		end
		apply_player_physics(name, pl)
		say(name, "You take a seat. Press Jump, Sneak, or right-click again to stand up.", "#B8C4DC")
		return true, "sat"
	end
	cm_table.sit_toggle = sit_toggle

	cm_table.is_seated = function(name)
		return seated[name] ~= nil
	end

	cm_table.maze_best_time = function(name)
		return load_maze_best(name)
	end

	local function use_mine_elevator(name)
		local ok, err = check_open(name)
		if not ok then return false, err end
		local pl = online_player(name)
		if not pl or not pl.set_pos then return false, "Player is not online." end
		local cur_pos = (pl.get_pos and pl:get_pos()) or { x = 0, y = 1, z = 0 }
		if seated[name] then
			stand_up(name, pl, true)
		end
		local target, direction, label = I.mine_elevator_target(cur_pos, cm_table.GROUND_Y)
		if engine_core.load_area then
			engine_core.load_area(
				{ x = target.x - 4, y = target.y - 2, z = target.z - 4 },
				{ x = target.x + 4, y = target.y + 4, z = target.z + 4 })
		end
		pl:set_pos({ x = target.x, y = target.y, z = target.z })
		if pl.set_look_horizontal then pl:set_look_horizontal(math.pi / 2) end
		if pl.set_look_vertical then pl:set_look_vertical(0) end
		play_sound("crystalminer_portal", name)
		if cm_table.show_title then
			cm_table.show_title(pl, label, direction == "down" and "Depth -18: 4 Giant Crystal Geode Caverns" or "Returned to Symmetry Town SE")
		end
		if direction == "down" then
			say(name, string.format(
				"[Mine Cage Elevator] Welcome down to the %s (%d, %d, %d) — four giant crystal geode caverns branch out from here!",
				label, target.x, target.y, target.z), "#7CE8F0")
		else
			say(name, string.format(
				"[Mine Cage Elevator] Back up in daylight at the %s (%d, %d, %d).",
				label, target.x, target.y, target.z), "#7CE8F0")
		end
		return true, target, direction
	end
	cm_table.use_mine_elevator = use_mine_elevator

	-------------------------------------------------------- Block Dispatchers

	local function get_meta_str(pos, field)
		if not pos or not engine_core.get_meta then return "" end
		local m = engine_core.get_meta(pos)
		if not m or not m.get_string then return "" end
		return m:get_string(field) or ""
	end

	local function interact_bookshelf(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local book_id = get_meta_str(pos, "book_id")
		local shelf_name = get_meta_str(pos, "shelf_name")
		if cm_table.open_shelf then
			return cm_table.open_shelf(name, shelf_name, book_id)
		end
		if cm_table.open_book then
			return cm_table.open_book(name, book_id)
		end
		return false
	end
	cm_table.interact_bookshelf = interact_bookshelf

	local function interact_chalkboard(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local mode = get_meta_str(pos, "interact")
		if mode == "mystery_notebook" then return open_mystery_notebook(name) end
		if mode == "cafe_menu" then return open_cafe_menu(name) end
		if mode == "diffractometer" then return open_diffractometer(name) end
		if mode == "stage_demo" then return open_stage_demo(name) end
		if mode == "synchrotron" then return open_synchrotron(name) end
		if mode == "geode_lab" then return open_geode_lab(name) end
		if mode == "glasshouse" then return open_glasshouse(name) end
		if mode == "continent_atlas" then return open_continent_atlas(name, "") end
		return open_bragg_lab(name)
	end
	cm_table.interact_chalkboard = interact_chalkboard

	local function interact_counter(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local mode = get_meta_str(pos, "interact")
		if mode == "support" then
			local ok, err = check_open(name)
			if not ok then return false, err end
			if cm_table.open_support then
				cm_table.open_support(name)
				return true
			end
			return false
		elseif mode == "unit_cell_shop" then
			return open_unit_cell_shop(name)
		elseif mode == "mystery_notebook" then
			return open_mystery_notebook(name)
		elseif mode == "synchrotron" then
			return open_synchrotron(name)
		elseif mode == "geode_lab" then
			return open_geode_lab(name)
		elseif mode == "glasshouse" then
			return open_glasshouse(name)
		elseif mode == "continent_atlas" then
			return open_continent_atlas(name, "")
		elseif mode == "mine_elevator" then
			return use_mine_elevator(name)
		elseif mode == "specimen" then
			return open_specimen_card(name, get_meta_str(pos, "specimen"), pos)
		end
		return open_cafe_menu(name)
	end
	cm_table.interact_counter = interact_counter

	local function interact_vitrine(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local spec = get_meta_str(pos, "specimen")
		return open_specimen_card(name, spec, pos)
	end
	cm_table.interact_vitrine = interact_vitrine

	local function interact_landmark(pos, _, player)
		local name = player_name_of(player)
		if not name then return false end
		local mode = get_meta_str(pos, "interact")
		if mode == "" then return false end
		if mode == "diffractometer" then return open_diffractometer(name) end
		if mode == "maze_start" then return start_maze_run(name) end
		if mode == "maze_finish" then return finish_maze_run(name) end
		if mode == "stage_demo" then return open_stage_demo(name) end
		if mode == "bragg_lab" then return open_bragg_lab(name) end
		if mode == "cafe_menu" then return open_cafe_menu(name) end
		if mode == "unit_cell_shop" then return open_unit_cell_shop(name) end
		if mode == "mystery_notebook" then return open_mystery_notebook(name) end
		if mode == "synchrotron" then return open_synchrotron(name) end
		if mode == "geode_lab" then return open_geode_lab(name) end
		if mode == "glasshouse" then return open_glasshouse(name) end
		if mode == "continent_atlas" then return open_continent_atlas(name, "") end
		if mode == "mine_elevator" then return use_mine_elevator(name) end
		if mode == "specimen" then return open_specimen_card(name, get_meta_str(pos, "specimen"), pos) end
		if mode == "support" then
			local ok, err = check_open(name)
			if not ok then return false, err end
			if cm_table.open_support then
				cm_table.open_support(name)
				return true
			end
			return false
		end
		if mode == "bookshelf" or mode == "book" then
			return interact_bookshelf(pos, nil, player)
		end
		return false
	end
	cm_table.interact_landmark = interact_landmark

	-------------------------------------------------------- Café Order & Palette Swap Actions

	local function apply_cafe_order(name, drink_id)
		local drink = I.CAFE_BY_ID[drink_id]
		if not drink then return false end
		cafe_state[name] = { drink = drink.id }
		next_caffeine_seq = next_caffeine_seq + 1
		local seq = next_caffeine_seq
		caffeine_active[name] = { seq = seq, drink = drink.id }
		apply_player_physics(name)
		play_sound("crystalminer_glass", name)
		say(name, string.format("[Café Lattice] Served %s (%s, %d Bravais: %s) — 60s caffeine boost active!",
			drink.name, drink.system, drink.bravais_count, drink.centring), "#FBBF24")
		if engine_core.after then
			engine_core.after(I.CAFFEINE_DURATION, function()
				local active = caffeine_active[name]
				if not active or active.seq ~= seq then return end
				caffeine_active[name] = nil
				if online_player(name) then
					apply_player_physics(name)
					say(name, "[Café Lattice] Your espresso boost has worn off — drop by Café Lattice anytime for a fresh cup!", "#B8C4DC")
				end
			end)
		end
		return true
	end

	local function apply_palette_kit(name, palette_id)
		local pal = I.PALETTE_BY_ID[palette_id]
		if not pal then return false end
		local pl = online_player(name)
		if pl and pl.get_inventory then
			local inv = pl:get_inventory()
			if inv then
				local existing = inv.get_list and inv:get_list("main") or nil
				if not existing and inv.get_stack then
					local sz = (inv.get_size and inv:get_size("main")) or 32
					existing = {}
					for idx = 18, math.max(32, sz) do
						existing[idx] = inv:get_stack("main", idx)
					end
				end
				local list = I.build_palette_inventory(palette_id, existing)
				if inv.set_size then
					local cur_sz = inv.get_size and inv:get_size("main") or 0
					if cur_sz < #list then inv:set_size("main", #list) end
				end
				if inv.set_list then
					inv:set_list("main", list)
				elseif inv.set_stack then
					for idx, item in ipairs(list) do inv:set_stack("main", idx, item) end
				end
			end
		end
		shop_state[name] = {
			palette = pal.id,
			notice = "Equipped hotbar kit: " .. pal.name .. " (" .. table.concat(pal.blocks, ", ") .. ")!",
		}
		play_sound("crystalminer_right", name)
		say(name, "[Unit Cell Shop] Hotbar switched to " .. pal.name .. " palette!", "#7CE8B0")
		return true
	end

	-------------------------------------------------------- Formspec Receive Fields

	if engine_core.register_on_player_receive_fields then
		engine_core.register_on_player_receive_fields(function(player, formname, fields)
			local name = player_name_of(player)
			if not name then return false end

			if formname == I.FORMS.bragg then
				local st, action, chime = I.step_bragg(bragg_state[name], fields)
				if action == "close" then return true end
				if action == "ignore" then return true end
				bragg_state[name] = st
				if not I.can_open(name, cm_table.window_open) then return true end
				if chime then play_sound("crystalminer_right", name) end
				engine_core.show_formspec(name, I.FORMS.bragg, I.bragg_formspec(st))
				return true
			end

			if formname == I.FORMS.diffractometer then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				local st = diff_state[name] or { sample = "nacl", scans = 0 }
				local updated, fired = false, false
				for _, item in ipairs(I.LAUE_SAMPLES) do
					if fields["sample_" .. item.id] then
						st.sample = item.id
						st.scans = st.scans + 1
						updated, fired = true, true
						break
					end
				end
				if fields.fire_beam then
					st.scans = st.scans + 1
					updated, fired = true, true
				end
				if updated then
					diff_state[name] = st
					if fired then play_sound("crystalminer_right", name) end
					engine_core.show_formspec(name, I.FORMS.diffractometer, I.diffractometer_formspec(st.sample, fired, st.scans))
				end
				return true
			end

			if formname == I.FORMS.cafe then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				for _, drink in ipairs(I.CAFE_DRINKS) do
					if fields["order_" .. drink.id] then
						apply_cafe_order(name, drink.id)
						engine_core.show_formspec(name, I.FORMS.cafe, I.cafe_formspec(drink.id, caffeine_active[name] ~= nil))
						return true
					end
				end
				return true
			end

			if formname == I.FORMS.specimen then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				if fields.open_shop then
					open_unit_cell_shop(name)
					return true
				end
				for _, sp in ipairs(I.SPECIMENS) do
					if fields["spec_" .. sp.id] then
						specimen_state[name] = sp.id
						engine_core.show_formspec(name, I.FORMS.specimen, I.specimen_formspec(sp.id))
						return true
					end
				end
				return true
			end

			if formname == I.FORMS.shop then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				for _, pal in ipairs(I.PALETTES) do
					if fields["pal_" .. pal.id] then
						apply_palette_kit(name, pal.id)
						local st = shop_state[name]
						engine_core.show_formspec(name, I.FORMS.shop, I.unit_cell_shop_formspec(st.palette, st.notice))
						return true
					end
				end
				for _, sp in ipairs(I.SPECIMENS) do
					if fields["spec_" .. sp.id] then
						open_specimen_card(name, sp.id)
						return true
					end
				end
				return true
			end

			if formname == I.FORMS.stage then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				if fields.clear_stage then
					clear_stage_demo()
					engine_core.show_formspec(name, I.FORMS.stage, I.stage_demo_formspec(nil, "Stage cleared back to air."))
					return true
				end
				for _, dm in ipairs(I.STAGE_DEMOS) do
					if fields["demo_" .. dm.id] then
						run_stage_demo(name, dm.id)
						if engine_core.close_formspec then engine_core.close_formspec(name, I.FORMS.stage) end
						return true
					end
				end
				return true
			end

			if formname == I.FORMS.notebook then
				local cur = load_notebook(name)
				local updated, action = I.step_notebook(cur, fields)
				if action == "close" or action == "ignore" then return true end
				save_notebook(name, updated)
				if not I.can_open(name, cm_table.window_open) then return true end
				engine_core.show_formspec(name, I.FORMS.notebook, I.mystery_notebook_formspec(updated))
				return true
			end

			if formname == I.FORMS.maze_finish then
				if type(fields) ~= "table" or fields.quit then return true end
				if fields.restart_maze then
					if engine_core.close_formspec then engine_core.close_formspec(name, I.FORMS.maze_finish) end
					start_maze_run(name, true)
				end
				return true
			end

			if formname == I.FORMS.synchrotron then
				local st, action = I.step_synchrotron(synchrotron_state[name], fields)
				if action == "close" or action == "ignore" then return true end
				synchrotron_state[name] = st
				if not I.can_open(name, cm_table.window_open) then return true end
				engine_core.show_formspec(name, I.FORMS.synchrotron, I.synchrotron_formspec(st))
				return true
			end

			if formname == I.FORMS.geode_lab then
				local st, action, chime = I.step_geode(geode_state[name], fields)
				if action == "close" or action == "ignore" then return true end
				geode_state[name] = st
				if not I.can_open(name, cm_table.window_open) then return true end
				if chime then play_sound("crystalminer_right", name) end
				engine_core.show_formspec(name, I.FORMS.geode_lab, I.geode_lab_formspec(st))
				return true
			end

			if formname == I.FORMS.glasshouse then
				if type(fields) ~= "table" or fields.quit then return true end
				if not I.can_open(name, cm_table.window_open) then return true end
				for _, tp in ipairs(I.GLASSHOUSE_TOPICS) do
					if fields["gh_" .. tp.id] then
						glasshouse_state[name] = tp.id
						engine_core.show_formspec(name, I.FORMS.glasshouse, I.glasshouse_formspec(tp.id))
						return true
					end
				end
				return true
			end

			if formname == I.FORMS.continent_atlas then
				if type(fields) ~= "table" or fields.quit then
					atlas_notice[name] = nil
					return true
				end
				if not I.can_open(name, cm_table.window_open) then return true end
				local pl = online_player(name)
				local tier = player_tier_of(name)
				for _, w in ipairs(I.CONTINENT_WORLDS) do
					if fields["atlas_" .. w.id] then
						if is_world_unlocked(name, w, tier) then
							atlas_notice[name] = nil
							if seated[name] then stand_up(name, pl, true) end
							if engine_core.close_formspec then engine_core.close_formspec(name, I.FORMS.continent_atlas) end
							if type(cm_table.teleport) == "function" then
								cm_table.teleport(name, w.id)
							end
						else
							open_continent_atlas(name, string.format(
								"%s unlocks at Tier %d (you are Tier %d). Answer /quiz questions in your open tier to unlock!",
								w.name, w.tier, tier))
						end
						return true
					end
				end
				for _, hub in ipairs(I.ATLAS_HUB_DESTS) do
					if fields["hub_" .. hub.id] then
						atlas_notice[name] = nil
						if seated[name] then stand_up(name, pl, true) end
						if engine_core.close_formspec then engine_core.close_formspec(name, I.FORMS.continent_atlas) end
						if type(cm_table.teleport) == "function" then
							local ok_tp, msg = cm_table.teleport(name, hub.id)
							if not ok_tp and msg then say(name, msg, "#FFFF60") end
						end
						return true
					end
				end
				return true
			end

			return false
		end)
	end

	-------------------------------------------------------- Lightweight Chair-Sit Globalstep

	if engine_core.register_globalstep then
		local sit_timer = 0
		engine_core.register_globalstep(function(dtime)
			if next(seated) == nil then return end
			sit_timer = sit_timer + (tonumber(dtime) or 0)
			if sit_timer < 0.15 then return end
			sit_timer = 0
			for name, info in pairs(seated) do
				local pl = online_player(name)
				if not pl then
					seated[name] = nil
				else
					local ctrl = pl.get_player_control and pl:get_player_control() or nil
					local moved_away = false
					if pl.get_pos and info.pos then
						local p = pl:get_pos()
						if p then
							local dx, dy, dz = p.x - info.pos.x, p.y - (info.pos.y + 0.1), p.z - info.pos.z
							if dx * dx + dy * dy + dz * dz > 2.25 then moved_away = true end
						end
					end
					if moved_away or (ctrl and (ctrl.jump or ctrl.sneak)) then
						stand_up(name, pl, moved_away)
					end
				end
			end
		end)
	end

	-------------------------------------------------------- Disconnect Cleanup

	if engine_core.register_on_leaveplayer then
		engine_core.register_on_leaveplayer(function(player)
			local name = player_name_of(player)
			if not name then return end
			-- Cancel caffeine & stand up before resetting physics/eye offset cleanly.
			caffeine_active[name] = nil
			if seated[name] then
				seated[name] = nil
				if player and player.set_eye_offset then
					player:set_eye_offset({ x = I.STAND_EYE_OFFSET.x, y = I.STAND_EYE_OFFSET.y, z = I.STAND_EYE_OFFSET.z })
				end
			end
			if player and player.set_physics_override then
				player:set_physics_override({ speed = I.NORMAL_PHYSICS.speed, jump = I.NORMAL_PHYSICS.jump })
			end
			maze_runs[name] = nil
			maze_gate_seq[name] = nil
			bragg_state[name] = nil
			diff_state[name] = nil
			cafe_state[name] = nil
			shop_state[name] = nil
			specimen_state[name] = nil
			synchrotron_state[name] = nil
			geode_state[name] = nil
			glasshouse_state[name] = nil
			atlas_notice[name] = nil
			if resolve_storage() then
				mem_maze_best[name] = nil
				mem_notebook[name] = nil
			end
		end)
	end

	if engine_core.register_on_shutdown then
		engine_core.register_on_shutdown(clear_stage_demo)
	end

	if type(cm_table.when_ready) == "function" then
		cm_table.when_ready(clear_stage_demo)
	end

	if type(cm_table.on_clear) == "table" then
		table.insert(cm_table.on_clear, clear_stage_demo)
	end

	return I
end

if rawget(_G, "core") and rawget(_G, "crystalminer") then
	I.bind(core, crystalminer, initial_storage)
end

return I
