-- Interactive gameplay systems for crystalminer's museum, campus, and symmetry worlds:
--   1. Interactive Bookshelves (delegating to library_books.lua Reader's Passport & open_shelf)
--   2. Chalkboard Bragg's Law Lab & Point Groups Quick Ref (crystalminer:bragg_lab)
--   3. X-Ray Observatory Virtual Laue Diffractometer (crystalminer:diffractometer)
--   4. Cafe Lattice 14 Bravais Lattices Espresso Menu + 60s Caffeine Boost (crystalminer:cafe_menu)
--   5. Unit Cell Shop & 8 Mineral Specimen Vitrines + 4 Hotbar Palettes (specimen_card, unit_cell_shop)
--   6. 2-Fold Hedge Maze Timed Challenge + Personal Best & 180-deg Symmetry Explanation
--   7. Symmetry Amphitheatre Live 3D Stage Demos (6 live stepped symmetry operations)
--   8. Sittable Chairs & Benches (cm.sit_toggle with Jump/Sneak stand-up & physics reconciliation)
--   9. Mystery Lab Detective's Elimination Notebook (spoiler-free student observation log)
--
-- Pure Lua math, catalogs, formspec builders, and state machines when required outside Luanti;
-- binds cleanly to `core` and `crystalminer` when loaded inside Luanti. Zero global writes,
-- strict non-interference with all 5 protected dialogs, and strict zero Mystery Lab spoilers.

local deps = ...
local initial_storage = type(deps) == "table" and deps.storage or nil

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
I.SIT_EYE_OFFSET = { x = 0, y = -0.55, z = 0 }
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
	return I.formspec_escape((tostring(s or ""):gsub("\\", "\\\\"):gsub("<", "\\<")))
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
		cell = "a != b != c; alpha != beta != gamma",
		bravais = 1,
		centring = "P",
		point_groups = 2,
		examples = "1, -1",
	},
	{
		system = "Monoclinic",
		cell = "a != b != c; alpha = gamma = 90 deg, beta != 90 deg",
		bravais = 2,
		centring = "P, C",
		point_groups = 3,
		examples = "2, m, 2/m (gypsum)",
	},
	{
		system = "Orthorhombic",
		cell = "a != b != c; alpha = beta = gamma = 90 deg",
		bravais = 4,
		centring = "P, C, I, F",
		point_groups = 3,
		examples = "222, mm2, mmm (olivine)",
	},
	{
		system = "Tetragonal",
		cell = "a = b != c; alpha = beta = gamma = 90 deg",
		bravais = 2,
		centring = "P, I",
		point_groups = 7,
		examples = "4, -4, 422, 4mm, -42m (chalcopyrite)",
	},
	{
		system = "Trigonal",
		cell = "a = b = c, alpha = beta = gamma != 90 deg (R) or hex axes",
		bravais = 1,
		centring = "R (rhombohedral)",
		point_groups = 5,
		examples = "3, -3 (dolomite), 32 (quartz), 3m, -3m (calcite)",
	},
	{
		system = "Hexagonal",
		cell = "a = b != c; alpha = beta = 90 deg, gamma = 120 deg",
		bravais = 1,
		centring = "P",
		point_groups = 7,
		examples = "6, -6, 622, 6mm, -62m, 6/mmm (emerald)",
	},
	{
		system = "Cubic",
		cell = "a = b = c; alpha = beta = gamma = 90 deg",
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
	local match = (d > 0 and lambda > 0 and delta <= I.BRAGG_LIMITS.tol)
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
		notice = "Adjust d, theta, X-ray tube, and order n until 2d sin(theta) = n * lambda!",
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
			st.notice = string.format(
				"No Bragg peak exists: n*lambda = %.2f A exceeds 2d = %.2f A (sin(theta) > 1). Increase d, lower n, or use shorter lambda.",
				ev.rhs, 2 * st.d)
		elseif ev.theta_exact < I.BRAGG_LIMITS.theta_min or ev.theta_exact > I.BRAGG_LIMITS.theta_max then
			st.notice = string.format(
				"Exact Bragg angle is %.1f deg (outside 10..80 deg goniometer range). Adjust d, n, or X-ray source.",
				ev.theta_exact)
		else
			st.theta = round_to(ev.theta_exact, 0.1)
			st.notice = string.format("Snapped to exact Bragg peak at theta = %.2f deg!", ev.theta_exact)
		end
		changed = true
	end
	if not changed then return st, "ignore", false end
	local src = I.XRAY_BY_ID[st.source] or I.XRAY_SOURCES[2]
	local ev = I.bragg_eval(st.d, st.theta, src.lambda, st.n)
	if not fields.snap then
		if ev.match then
			st.notice = string.format("Constructive interference! Waves reinforce in phase (error %.3f A <= 0.12 A).", ev.delta)
		elseif not ev.possible then
			st.notice = string.format("Impossible order: n*lambda (%.2f A) > 2d (%.2f A). Decrease n or lambda, or increase d.", ev.rhs, 2 * st.d)
		else
			st.notice = string.format("Off-peak by %.2f A. Exact Bragg angle for these settings: %.2f deg.", ev.delta, ev.theta_exact)
		end
	end
	local chime = (st.tab == "lab") and ev.match == true
	return st, "update", chime
end

function I.bragg_formspec(state)
	local st = state or I.default_bragg_state()
	local src = I.XRAY_BY_ID[st.source] or I.XRAY_SOURCES[2]
	local ev = I.bragg_eval(st.d, st.theta, src.lambda, st.n)
	local is_lab = st.tab ~= "ref"
	local fs = {
		"formspec_version[4]size[16.2,11.2]",
		"bgcolor[#151A26F5;true]",
		"style_type[button;bgcolor=#28324A;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		is_lab and "style[tab_lab;bgcolor=#2D5B72;textcolor=#FFF6CC]" or "style[tab_ref;bgcolor=#2D5B72;textcolor=#FFF6CC]",
		"box[0.35,0.35;15.5,1.15;#1E2638FF]",
		"hypertext[0.55,0.44;10.2,0.95;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=20 color=#FFD866><b>Chalkboard: Bragg's Law Lab</b></style>\n"
			.. "Interactive X-ray interference workbench  |  <b>2 d sin(theta) = n * lambda</b>]",
		"button[10.9,0.52;2.3,0.75;tab_lab;Bragg's Law Lab]",
		"button[13.35,0.52;2.35,0.75;tab_ref;Point Groups Quick Ref]",
	}

	if is_lab then
		local banner_col = ev.match and "#184634FF" or (ev.possible and "#3B2B1AFF" or "#471F26FF")
		local status_txt = ev.match
			and "<style size=17 color=#7CE8B0><b>CONSTRUCTIVE INTERFERENCE — BRAGG PEAK!</b></style>"
			or (ev.possible
				and "<style size=17 color=#FFD078><b>DESTRUCTIVE INTERFERENCE (Off-Peak)</b></style>"
				or "<style size=17 color=#FF8B8B><b>NO DIFFRACTION POSSIBLE (n * lambda &gt; 2d)</b></style>")
		local exact_str = ev.possible and string.format("%.2f deg", ev.theta_exact) or "none (sin(theta) > 1)"

		-- Left: Visual atomic-plane spacing + path-difference bar diagram.
		fs[#fs + 1] = "box[0.35,1.7;7.5,7.3;#0F1522FF]"
		fs[#fs + 1] = "label[0.6,2.0;" .. I.formspec_escape("Crystal Plane Spacing Diagram (d = " .. string.format("%.2f A", st.d) .. ")") .. "]"
		-- Draw 4 parallel atomic planes spaced proportionally to d (1.5..5.0 A).
		local spacing = 0.55 + ((st.d - 1.5) / 3.5) * 0.72
		for row = 0, 3 do
			local py = 2.65 + row * spacing
			if py <= 6.2 then
				fs[#fs + 1] = string.format("box[0.7,%.2f;6.8,0.06;#396E8AFF]", py)
				for col = 0, 6 do
					fs[#fs + 1] = string.format("box[%.2f,%.2f;0.24,0.24;#7DD3FCFF]", 0.9 + col * 1.0, py - 0.09)
				end
			end
		end
		-- Path-length comparison bars (LHS vs RHS).
		local max_bar = 10.0
		local lhs_w = clamp((ev.lhs / max_bar) * 6.5, 0.15, 6.5)
		local rhs_w = clamp((ev.rhs / max_bar) * 6.5, 0.15, 6.5)
		local lhs_col = ev.match and "#5EEAD4FF" or "#60A5FAFF"
		fs[#fs + 1] = "label[0.65,6.65;" .. I.formspec_escape(string.format("Path diff  2d sin(theta) = %.3f A", ev.lhs)) .. "]"
		fs[#fs + 1] = "box[0.65,6.92;6.5,0.34;#1D273AFF]"
		fs[#fs + 1] = string.format("box[0.65,6.92;%.2f,0.34;%s]", lhs_w, lhs_col)
		fs[#fs + 1] = "label[0.65,7.55;" .. I.formspec_escape(string.format("Target     n * lambda    = %.3f A", ev.rhs)) .. "]"
		fs[#fs + 1] = "box[0.65,7.82;6.5,0.34;#1D273AFF]"
		fs[#fs + 1] = string.format("box[0.65,7.82;%.2f,0.34;#FBBF24FF]", rhs_w)
		fs[#fs + 1] = "label[0.65,8.55;" .. I.formspec_escape("Exact Bragg angle: " .. exact_str .. "   |   Tolerance: +/- 0.12 A") .. "]"

		-- Right: Interactive parameter controls.
		fs[#fs + 1] = "box[8.1,1.7;7.75,7.3;#192132FF]"
		fs[#fs + 1] = "box[8.3,1.9;7.35,1.25;" .. banner_col .. "]"
		fs[#fs + 1] = "hypertext[8.5,2.02;6.95,1.05;status;<global size=13 color=#E6EDF8>"
			.. status_txt .. "\n" .. ht_escape(st.notice) .. "]"

		-- d spacing steppers
		fs[#fs + 1] = "label[8.35,3.55;" .. I.formspec_escape(string.format("Interplanar spacing d:  %.2f A  (1.50 .. 5.00 A)", st.d)) .. "]"
		fs[#fs + 1] = "button[8.35,3.82;1.8,0.68;d_dec;- 0.25 A]"
		fs[#fs + 1] = "button[10.35,3.82;1.8,0.68;d_inc;+ 0.25 A]"

		-- theta steppers
		fs[#fs + 1] = "label[8.35,4.85;" .. I.formspec_escape(string.format("Grazing angle theta:  %.1f deg  (10 .. 80 deg)", st.theta)) .. "]"
		fs[#fs + 1] = "button[8.35,5.12;1.6,0.68;th_dec5;-5 deg]"
		fs[#fs + 1] = "button[10.1,5.12;1.5,0.68;th_dec1;-1 deg]"
		fs[#fs + 1] = "button[11.75,5.12;1.5,0.68;th_inc1;+1 deg]"
		fs[#fs + 1] = "button[13.4,5.12;1.6,0.68;th_inc5;+5 deg]"

		-- X-ray source selector
		fs[#fs + 1] = "label[8.35,6.15;" .. I.formspec_escape("X-ray tube wavelength lambda (" .. src.label .. "):") .. "]"
		for idx, item in ipairs(I.XRAY_SOURCES) do
			local bx = 8.35 + (idx - 1) * 2.45
			if item.id == st.source then
				fs[#fs + 1] = "style[src_" .. item.id .. ";bgcolor=#2C5B6E;textcolor=#FFF6CC]"
			end
			fs[#fs + 1] = string.format("button[%.2f,6.42;2.3,0.68;src_%s;%s]", bx, item.id, I.formspec_escape(item.label))
		end

		-- Diffraction order n
		fs[#fs + 1] = "label[8.35,7.42;" .. I.formspec_escape("Diffraction order n (1..3):") .. "]"
		for ord = 1, 3 do
			local bx = 8.35 + (ord - 1) * 1.45
			if ord == st.n then
				fs[#fs + 1] = "style[n_" .. ord .. ";bgcolor=#2C5B6E;textcolor=#FFF6CC]"
			end
			fs[#fs + 1] = string.format("button[%.2f,7.68;1.3,0.68;n_%d;n = %d]", bx, ord, ord)
		end

		-- Snap learning button
		fs[#fs + 1] = "style[snap;bgcolor=#275B43;textcolor=#E8FFF4]"
		fs[#fs + 1] = "button[12.75,7.68;2.9,0.68;snap;Snap to Bragg peak]"

		fs[#fs + 1] = "label[0.45,9.45;" .. I.formspec_escape("Physics tip: " .. src.note) .. "]"
	else
		-- Tab 2: Point Groups Quick Ref (7 systems, 14 Bravais lattices, 32 point groups; ZERO Mystery Lab spoilers).
		local lines = {
			"<global size=14 color=#E8EEF8>",
			"<style size=18 color=#9FD8FF><b>The 7 Crystal Systems, 14 Bravais Lattices &amp; 32 Point Groups</b></style>\n",
			"In 3D periodic crystals, only 1-, 2-, 3-, 4-, and 6-fold rotations fit a repeating lattice (25 of the 32 point groups fit crystalminer's cubic block grid).\n\n",
		}
		for _, row in ipairs(I.POINT_GROUP_SYSTEMS) do
			lines[#lines + 1] = string.format(
				"<b>%s</b>  (%d Bravais: %s  |  %d point groups) — %s\n   <i>Examples:</i> %s\n",
				ht_escape(row.system), row.bravais, ht_escape(row.centring),
				row.point_groups, ht_escape(row.cell), ht_escape(row.examples))
		end
		lines[#lines + 1] = "\n<style size=16 color=#FFD866><b>Hermann-Mauguin Symbol Key</b></style>\n"
		lines[#lines + 1] = "<b>1, 2, 3, 4, 6</b>: n-fold rotation (turn by 360/n deg)   |   <b>m</b>: mirror plane   |   <b>-1</b>: inversion centre\n"
		lines[#lines + 1] = "<b>-3, -4, -6</b>: rotoinversion (rotate then invert)   |   <b>/</b>: mirror perpendicular to axis (as in 2/m or 6/mmm)\n"
		lines[#lines + 1] = "<b>Total counts:</b> 7 crystal systems  |  14 Bravais lattices  |  32 point groups  |  230 space groups."

		fs[#fs + 1] = "box[0.35,1.7;15.5,7.6;#101622FF]"
		fs[#fs + 1] = "hypertext[0.65,1.9;14.9,7.2;ref_body;" .. table.concat(lines) .. "]"
	end

	fs[#fs + 1] = "button_exit[12.75,10.1;3.1,0.78;close;Close]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 3. Virtual Laue Diffractometer

I.LAUE_SAMPLES = {
	{
		id = "nacl",
		name = "Rock Salt (NaCl)",
		formula = "NaCl",
		space_group = "Fm-3m",
		laue_class = "m-3m",
		zone_axis = "[001]",
		symmetry_fold = 4,
		color = "#6EE7F9",
		absent_note = "FCC (Fm-3m): h,k,l must be all-even or all-odd. All-even peaks like (2,0,0) and (4,2,0) are strong (f_Na + f_Cl); all-odd peaks like (1,1,1) are dimmer (|f_Na - f_Cl|).",
		friedel_note = "Centrosymmetric cubic crystal: 4-fold diffraction symmetry down [001] matches the cube's 4-fold axis.",
	},
	{
		id = "copper",
		name = "Copper (Cu)",
		formula = "Cu",
		space_group = "Fm-3m",
		laue_class = "m-3m",
		zone_axis = "[001]",
		symmetry_fold = 4,
		color = "#FDBA74",
		absent_note = "Monatomic FCC (Fm-3m): every all-even and all-odd reflection — including (2,0,0), (2,2,0), (4,2,0), and (1,1,1) — diffracts strongly with F = 4 * f_Cu.",
		friedel_note = "Exact 4-fold [001] symmetry; compare the bright (2,0,0) and (4,2,0) spots against Diamond's missing reflections!",
	},
	{
		id = "diamond",
		name = "Diamond (C)",
		formula = "C",
		space_group = "Fd-3m",
		laue_class = "m-3m",
		zone_axis = "[001]",
		symmetry_fold = 4,
		color = "#C4B5FD",
		absent_note = "Diamond glide absences (Fd-3m): all-odd reflections like (1,1,1) & (3,1,1) appear, while all-even peaks require h+k+l = 4n! Thus (2,0,0) and (4,2,0) are SYSTEMATICALLY ABSENT unlike NaCl & Cu!",
		friedel_note = "Exact 4-fold [001] symmetry, with 12 FCC reflections extinguished by the two-carbon tetrahedral basis at (0,0,0) & (1/4,1/4,1/4).",
	},
	{
		id = "quartz",
		name = "Alpha-Quartz (SiO2)",
		formula = "SiO2",
		space_group = "P3_1 2 1 / P3_2 2 1",
		laue_class = "-3m",
		zone_axis = "[0001]",
		symmetry_fold = 6,
		color = "#F472B6",
		absent_note = "Trigonal hexagonal reciprocal grid (h k i 0, i = -(h+k)): sharp concentric 6-fold rings along [0001].",
		friedel_note = "Friedel's Law in action! Quartz itself is chiral trigonal (point group 32, 3-fold only), but diffraction adds inversion (-1), elevating its [0001] Laue pattern to exact 6-fold symmetry (-3m)!",
	},
	{
		id = "quasicrystal",
		name = "Al-Mn Quasicrystal",
		formula = "Al86Mn14",
		space_group = "Icosahedral (non-periodic)",
		laue_class = "m-3-5 (10-fold axis)",
		zone_axis = "5-fold icosahedral axis",
		symmetry_fold = 10,
		color = "#FDE047",
		absent_note = "No periodic unit cell! Sharp discrete spots form concentric 10-fold rings whose radii scale by the exact golden ratio phi = (1 + sqrt(5))/2 = 1.6180...",
		friedel_note = "Dan Shechtman (1982, Nobel 2011): 5-fold order + Friedel's Law inversion yields a forbidden 10-fold diffraction pattern!",
	},
}

I.LAUE_BY_ID = {}
for _, s in ipairs(I.LAUE_SAMPLES) do
	I.LAUE_BY_ID[s.id] = s
end

local function generate_cubic_spots(sample_id)
	local spots = {}
	local scale = 4.8
	-- Zero-order Laue zone (l = 0, all-even h, k) and first-order layer (l = 1, all-odd h, k).
	for h = -4, 4 do
		for k = -4, 4 do
			if not (h == 0 and k == 0) then
				local he, ke = (h % 2 == 0), (k % 2 == 0)
				if he and ke then
					local l = 0
					local r2 = h * h + k * k + l * l
					if r2 <= 20 then
						local allow = true
						if sample_id == "diamond" and ((h + k + l) % 4 ~= 0) then
							allow = false
						end
						if allow then
							local base_i = math.max(0.35, 1.0 - 0.025 * r2)
							if sample_id == "nacl" then
								base_i = math.min(0.98, base_i + 0.06)
							elseif sample_id == "diamond" then
								base_i = math.min(0.92, base_i + 0.04)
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
				elseif (not he) and (not ke) then
					local l = 1
					local r2 = h * h + k * k + l * l
					if r2 <= 19 then
						local base_i = math.max(0.35, 1.0 - 0.028 * r2)
						if sample_id == "nacl" then
							-- All-odd NaCl reflections depend on |f_Na - f_Cl| and are physically weaker.
							base_i = math.max(0.22, base_i * 0.42)
						elseif sample_id == "diamond" then
							base_i = math.min(0.94, base_i)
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
	end
	return spots
end

local function generate_quartz_spots()
	-- Reciprocal hexagonal lattice down [0001]: a* = (1, 0), b* = (1/2, sqrt(3)/2).
	-- Norm squared in reciprocal space is h^2 + h*k + k^2. Exact 6-fold rotational symmetry (Friedel's Law).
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
		"formspec_version[4]size[16.6,11.2]",
		"bgcolor[#111622F5;true]",
		"style_type[button;bgcolor=#253048;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		"style[fire_beam;bgcolor=#1F5C52;textcolor=#E8FFF9]",
		"box[0.35,0.35;15.9,1.1;#1B2335FF]",
		"hypertext[0.55,0.43;15.5,0.95;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=20 color=#FFD866><b>X-Ray Observatory — Virtual Laue Diffractometer</b></style>\n"
			.. "Select a crystal specimen and fire virtual X-rays to observe its reciprocal-space symmetry.]",
	}

	-- Left: Dark detector plate (7.2 x 7.2 box centered at x=4.05, y=5.3).
	local px, py, psize = 0.45, 1.7, 7.2
	local cx, cy = px + psize / 2, py + psize / 2
	local radius = 3.15
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;#060911FF]", px, py, psize, psize)
	-- Faint crosshair & detector rim guides.
	fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,0.03;#1D283EFF]", px + 0.25, cy, psize - 0.5)
	fs[#fs + 1] = string.format("box[%.2f,%.2f;0.03,%.2f;#1D283EFF]", cx, py + 0.25, psize - 0.5)
	-- Central beamstop dot.
	fs[#fs + 1] = string.format("box[%.2f,%.2f;0.24,0.24;#334155FF]", cx - 0.12, cy - 0.12)
	-- Glowing diffraction spots mapped from (u, v) in [-1, 1].
	for _, sp in ipairs(spots) do
		local sz = 0.12 + sp.intensity * 0.16
		local sx = cx + sp.u * radius - sz / 2
		local sy = cy - sp.v * radius - sz / 2
		local alpha = math.floor(clamp(120 + sp.intensity * 135, 120, 255))
		local col = string.format("%s%02X", sample.color, alpha)
		fs[#fs + 1] = string.format("box[%.2f,%.2f;%.2f,%.2f;%s]", sx, sy, sz, sz, col)
	end
	fs[#fs + 1] = string.format("label[0.5,9.12;%s]", I.formspec_escape(
		string.format("Detector plate: %d reflections  |  Observed rotational symmetry: %d-fold  |  Beam scans: %d",
			#spots, sample.symmetry_fold, scans)))

	-- Right: Sample picker & scientific analysis panel.
	fs[#fs + 1] = "box[7.95,1.7;8.3,7.6;#182032FF]"
	fs[#fs + 1] = "label[8.2,1.95;Select Crystal Sample:]"
	for idx, item in ipairs(I.LAUE_SAMPLES) do
		local col_idx = (idx - 1) % 2
		local row_idx = math.floor((idx - 1) / 2)
		local bx = 8.2 + col_idx * 3.95
		local by = 2.28 + row_idx * 0.82
		if item.id == id then
			fs[#fs + 1] = "style[sample_" .. item.id .. ";bgcolor=#325478;textcolor=#FFF6CC]"
		end
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.8,0.7;sample_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.name))
	end
	fs[#fs + 1] = "button[12.15,3.92;3.8,0.7;fire_beam;Fire X-Ray Beam]"

	local beam_banner = beam_fired
		and "<style color=#7CE8B0><b>Beam pulse recorded! Diffraction plate refreshed.</b></style>\n\n"
		or ""
	local info = "<global size=13 color=#E6EDF8>"
		.. beam_banner
		.. "<style size=17 color=#FFD866><b>" .. ht_escape(sample.name) .. "</b></style>   (" .. ht_escape(sample.formula) .. ")\n"
		.. "<b>Space group:</b> " .. ht_escape(sample.space_group)
		.. "   |   <b>Laue class:</b> " .. ht_escape(sample.laue_class) .. "\n"
		.. "<b>Beam axis:</b> " .. ht_escape(sample.zone_axis)
		.. "   |   <b>Plate symmetry:</b> " .. sample.symmetry_fold .. "-fold   |   <b>Spots:</b> " .. #spots .. "\n\n"
		.. "<style color=#9FD8FF><b>Systematic Absences &amp; Pattern Structure</b></style>\n"
		.. ht_escape(sample.absent_note) .. "\n\n"
		.. "<style color=#9FD8FF><b>Friedel's Law &amp; Symmetry Note</b></style>\n"
		.. ht_escape(sample.friedel_note)
	fs[#fs + 1] = "hypertext[8.2,4.82;7.8,4.35;diff_info;" .. info .. "]"
	fs[#fs + 1] = "button_exit[13.0,9.95;3.25,0.8;close;Close]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 4. Cafe Lattice Espresso Menu

-- 6 drinks covering all 7 crystal systems & 14 Bravais lattices (1 + 2 + 4 + 2 + 2 + 3 = 14).
I.CAFE_DRINKS = {
	{
		id = "triclinic_cortado",
		name = "Triclinic Cortado",
		system = "Triclinic",
		bravais_count = 1,
		centring = "P",
		params = "a != b != c, alpha != beta != gamma",
		note = "No 90-degree corners anywhere — poured boldly off-kilter.",
	},
	{
		id = "monoclinic_macchiato",
		name = "Monoclinic Macchiato",
		system = "Monoclinic",
		bravais_count = 2,
		centring = "P, C",
		params = "a != b != c, alpha = gamma = 90 deg, beta != 90 deg",
		note = "One tilted beta angle and a silky 2/m foam swirl.",
	},
	{
		id = "orthorhombic_americano",
		name = "Orthorhombic Americano",
		system = "Orthorhombic",
		bravais_count = 4,
		centring = "P, C, I, F",
		params = "a != b != c, alpha = beta = gamma = 90 deg",
		note = "All four Bravais centring types packed into one crisp 90-degree mug.",
	},
	{
		id = "tetragonal_matcha",
		name = "Tetragonal Matcha",
		system = "Tetragonal",
		bravais_count = 2,
		centring = "P, I",
		params = "a = b != c, alpha = beta = gamma = 90 deg",
		note = "Square base, stretched c-axis — whisked with exact 4-fold poise.",
	},
	{
		id = "trigonal_hexagonal_latte",
		name = "Trigonal/Hexagonal Honey Latte",
		system = "Trigonal & Hexagonal",
		bravais_count = 2,
		centring = "R (trigonal) + P (hexagonal)",
		params = "R: a=b=c, alpha=beta=gamma!=90 deg | Hex P: a=b!=c, alpha=beta=90 deg, gamma=120 deg",
		note = "Honeycomb 6-fold foam meets rhombohedral sweetness (strictly zero 5-fold pastries!).",
	},
	{
		id = "fcc_flat_white",
		name = "Face-Centred Flat White",
		system = "Cubic",
		bravais_count = 3,
		centring = "P, I, F",
		params = "a = b = c, alpha = beta = gamma = 90 deg",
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
		"formspec_version[4]size[16.0,10.6]",
		"bgcolor[#1A1614F5;true]",
		"style_type[button;bgcolor=#3A2C24;textcolor=#FAF0E6]",
		"style[close;bgcolor=#463E3A]",
		"box[0.35,0.35;15.3,1.2;#2A201BFF]",
		"hypertext[0.55,0.44;14.9,1.0;hdr;<global size=14 color=#E6D5C3>"
			.. "<style size=21 color=#FBBF24><b>Café Lattice — 14 Bravais Lattices Espresso Menu</b></style>\n"
			.. "6 scientifically exact blends spanning all 7 crystal systems &amp; 14 Bravais lattices. Ordering grants a 60s speed + jump boost!]",
	}
	for idx, drink in ipairs(I.CAFE_DRINKS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.4 + col * 7.75
		local by = 1.8 + row * 1.45
		if sel and sel.id == drink.id then
			fs[#fs + 1] = "style[order_" .. drink.id .. ";bgcolor=#5A3D22;textcolor=#FFF5D6]"
		end
		local title = string.format("%s  (%s · %d Bravais)", drink.name, drink.system, drink.bravais_count)
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.45,1.22;order_%s;%s]",
			bx, by, drink.id, I.formspec_escape(title))
	end

	fs[#fs + 1] = "box[0.4,6.35;15.2,2.9;#120F0EFF]"
	local detail
	if sel then
		local boost_line = boost_active
			and "<style color=#7CE8B0><b>Caffeine boost active for 60s! (+45% walk speed, +18% jump height)</b></style>\n"
			or ""
		detail = "<global size=14 color=#F2E7DC>"
			.. boost_line
			.. "<style size=18 color=#FBBF24><b>Now Serving: " .. ht_escape(sel.name) .. "</b></style>\n"
			.. "<b>Crystal system:</b> " .. ht_escape(sel.system)
			.. "   |   <b>Bravais lattices:</b> " .. sel.bravais_count .. " (" .. ht_escape(sel.centring) .. ")\n"
			.. "<b>Unit cell parameters:</b> " .. ht_escape(sel.params) .. "\n"
			.. "<i>" .. ht_escape(sel.note) .. "</i>"
	else
		detail = "<global size=14 color=#D8C8B8>"
			.. "Click any blend above to brew your cup, inspect its Bravais lattice parameters, and enjoy a 60-second caffeine boost around campus!\n\n"
			.. "<i>House rule (crystallographic restriction): Cafe Lattice serves 1-, 2-, 3-, 4-, and 6-fold pastries only. Five-fold croissants violate periodic lattice law.</i>"
	end
	fs[#fs + 1] = "hypertext[0.65,6.55;14.7,2.55;cafe_info;" .. detail .. "]"
	fs[#fs + 1] = "button_exit[12.3,9.55;3.3,0.75;close;Close]"
	return table.concat(fs)
end

---------------------------------------------------------------------------- 5. Mineral Specimens & Unit Cell Shop

I.SPECIMENS = {
	{
		id = "fluorite",
		name = "Fluorite",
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
		formula = "NaCl",
		system = "Cubic",
		point_group = "m-3m",
		space_group = "Fm-3m",
		cleavage = "Perfect cubic {001} in 3 directions at 90 deg",
		mohs = "2.5",
		color = "#E2E8F0",
		note = "Solved by W. H. and W. L. Bragg in 1913: every Na+ sits symmetrically surrounded by 6 Cl- neighbours on an FCC lattice.",
	},
	{
		id = "quartz",
		name = "Alpha-Quartz",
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
		formula = "CaCO3",
		system = "Trigonal",
		point_group = "-3m",
		space_group = "R-3c",
		cleavage = "Perfect rhombohedral {10-11} in 3 directions",
		mohs = "3",
		color = "#FDE68A",
		note = "Hauy dropped a calcite crystal around 1781 and noticed identical rhombohedral shards — launching modern unit-cell theory.",
	},
	{
		id = "dolomite",
		name = "Dolomite",
		formula = "CaMg(CO3)2",
		system = "Trigonal",
		point_group = "-3",
		space_group = "R-3",
		cleavage = "Perfect rhombohedral {10-11} in 3 directions",
		mohs = "3.5 - 4",
		color = "#F9A8D4",
		note = "Replacing half of calcite's calcium layers with ordered magnesium twists the carbonate groups and lowers symmetry from -3m to -3.",
	},
	{
		id = "emerald",
		name = "Emerald (Green Beryl)",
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
		formula = "CuFeS2",
		system = "Tetragonal",
		point_group = "-42m",
		space_group = "I-42d",
		cleavage = "Poor {011}; uneven fracture",
		mohs = "3.5 - 4",
		color = "#F59E0B",
		note = "Ordered Cu and Fe cations double the cubic sphalerite cell along c, showcasing an exact -4 rotoinversion axis.",
	},
}

I.SPECIMEN_BY_ID = {}
for _, sp in ipairs(I.SPECIMENS) do
	I.SPECIMEN_BY_ID[sp.id] = sp
end

I.SPECIMEN_ALIASES = {
	amber = "pyrite",
	gold = "pyrite",
	amethyst = "quartz",
	purple = "quartz",
	cyan = "fluorite",
	salt = "halite",
	green = "emerald",
	beryl = "emerald",
	pink = "dolomite",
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
		subtitle = "High-contrast primary spectrum for symmetry regions",
		blocks = { "red", "orange", "yellow", "lime", "green", "cyan", "blue", "purple" },
	},
	{
		id = "gemstone_vault",
		name = "Gemstone Vault",
		subtitle = "Amethyst, aquamarine, emerald, ruby, sapphire & crystal glass",
		blocks = { "purple", "cyan", "green", "magenta", "pink", "light_blue", "blue", "glass" },
	},
	{
		id = "earth_mineral",
		name = "Earth & Mineral",
		subtitle = "Ochre, amber, pyrite gold, cinnabar, malachite, olivine & calcite",
		blocks = { "brown", "orange", "yellow", "red", "green", "lime", "grey", "white" },
	},
	{
		id = "monochrome_blueprint",
		name = "Monochrome Blueprint",
		subtitle = "Crisp architectural drafting neutrals with cyan & glass accents",
		blocks = { "white", "light_grey", "grey", "black", "blue", "light_blue", "cyan", "glass" },
	},
}

I.PALETTE_BY_ID = {}
for _, pal in ipairs(I.PALETTES) do
	I.PALETTE_BY_ID[pal.id] = pal
end

--- Builds a full 32-slot hotbar+inventory item list placing the palette's 8 blocks in hotbar
-- slots 1..8 and the remaining 9 registered buildable blocks in slots 9..17 (zero blocks lost).
function I.build_palette_inventory(palette_id)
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
	while #list < 32 do
		list[#list + 1] = ""
	end
	return list
end

function I.specimen_formspec(specimen_id)
	local sp = I.resolve_specimen(specimen_id)
	local fs = {
		"formspec_version[4]size[15.6,10.0]",
		"bgcolor[#151A26F5;true]",
		"style_type[button;bgcolor=#28324A;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		"style[open_shop;bgcolor=#2C5548;textcolor=#E8FFF4]",
		"box[0.35,0.35;14.9,1.2;#1E2638FF]",
		"box[0.55,0.52;0.7,0.85;" .. sp.color .. "FF]",
		"hypertext[1.45,0.44;13.6,1.0;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=21 color=#FFD866><b>Mineral Specimen Card: " .. ht_escape(sp.name) .. "</b></style>\n"
			.. "Formula: <b>" .. ht_escape(sp.formula) .. "</b>   |   System: <b>" .. ht_escape(sp.system)
			.. "</b>   |   Point Group: <b>" .. ht_escape(sp.point_group) .. "</b>]",
		"box[0.35,1.8;14.9,4.5;#101521FF]",
		"hypertext[0.65,2.05;14.3,4.0;spec_body;<global size=15 color=#EDF2FA>"
			.. "<b>Chemical Formula:</b>  " .. ht_escape(sp.formula) .. "\n"
			.. "<b>Crystal System:</b>  " .. ht_escape(sp.system) .. "\n"
			.. "<b>Point Group (Crystal Class):</b>  <style color=#FFD866><b>" .. ht_escape(sp.point_group) .. "</b></style>"
			.. "   (Space Group: <b>" .. ht_escape(sp.space_group) .. "</b>)\n"
			.. "<b>Cleavage / Fracture:</b>  " .. ht_escape(sp.cleavage) .. "\n"
			.. "<b>Mohs Hardness:</b>  " .. ht_escape(sp.mohs) .. "\n\n"
			.. "<style color=#9FD8FF><b>Curator's Field Note</b></style>\n" .. ht_escape(sp.note) .. "]",
		"label[0.45,6.6;Browse all 8 Museum Mineral Specimens:]",
	}
	for idx, item in ipairs(I.SPECIMENS) do
		local col = (idx - 1) % 4
		local row = math.floor((idx - 1) / 4)
		local bx = 0.4 + col * 3.74
		local by = 6.95 + row * 0.92
		if item.id == sp.id then
			fs[#fs + 1] = "style[spec_" .. item.id .. ";bgcolor=#34527A;textcolor=#FFF6CC]"
		end
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.55,0.78;spec_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.name .. " (" .. item.point_group .. ")"))
	end
	fs[#fs + 1] = "button[0.4,8.95;4.4,0.75;open_shop;Visit The Unit Cell Shop]"
	fs[#fs + 1] = "button_exit[12.0,8.95;3.25,0.75;close;Close]"
	return table.concat(fs)
end

function I.unit_cell_shop_formspec(active_palette_id, notice)
	local fs = {
		"formspec_version[4]size[16.0,10.6]",
		"bgcolor[#151A26F5;true]",
		"style_type[button;bgcolor=#28324A;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		"box[0.35,0.35;15.3,1.25;#1E2638FF]",
		"hypertext[0.55,0.44;14.9,1.08;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=21 color=#FFD866><b>The Unit Cell Shop</b></style>\n"
			.. "Free Mineral Building Palette Kits for your hotbar (slots 1-8) + Museum Specimen Cards. Order 1 unit cell; a mole brings 6.02 x 10^23!]",
	}
	if type(notice) == "string" and notice ~= "" then
		fs[#fs + 1] = "box[0.4,1.75;15.2,0.72;#1C4636FF]"
		fs[#fs + 1] = "label[0.65,2.1;" .. I.formspec_escape(notice) .. "]"
	end
	fs[#fs + 1] = "label[0.45,2.72;Choose a Free Hotbar Building Palette Kit (all 17 free blocks remain in your inventory):]"
	for idx, pal in ipairs(I.PALETTES) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.4 + col * 7.75
		local by = 3.05 + row * 1.48
		if pal.id == active_palette_id then
			fs[#fs + 1] = "style[pal_" .. pal.id .. ";bgcolor=#255848;textcolor=#E8FFF4]"
		end
		local label = pal.name .. "  [" .. table.concat(pal.blocks, ", ") .. "]"
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.45,1.24;pal_%s;%s]",
			bx, by, pal.id, I.formspec_escape(label))
	end
	fs[#fs + 1] = "label[0.45,6.22;Inspect Curated Mineral Specimen Cards (Vitrines):]"
	for idx, item in ipairs(I.SPECIMENS) do
		local col = (idx - 1) % 4
		local row = math.floor((idx - 1) / 4)
		local bx = 0.4 + col * 3.82
		local by = 6.55 + row * 0.96
		fs[#fs + 1] = string.format("button[%.2f,%.2f;3.64,0.8;spec_%s;%s]",
			bx, by, item.id, I.formspec_escape(item.name .. " (" .. item.formula .. ")"))
	end
	fs[#fs + 1] = "label[0.45,9.85;All building blocks in crystalminer are free and unlimited.]"
	fs[#fs + 1] = "button_exit[12.3,9.5;3.3,0.78;close;Close]"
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
		and "<style size=17 color=#7CE8B0><b>NEW PERSONAL BEST!</b></style>\n\n"
		or ""
	local body = "<global size=15 color=#EBF2FA>"
		.. badge
		.. string.format("<b>Run Time:</b>  %.2f seconds\n", t)
		.. string.format("<b>Personal Best:</b>  %.2f seconds\n\n", b)
		.. "<style size=17 color=#9FD8FF><b>The 180-Degree Rotational Symmetry Shortcut</b></style>\n"
		.. "This 35x35 Hedge Maze has exact <b>2-fold rotational symmetry (point group 2)</b> around the central emerald crystal: "
		.. "every hedge wall at (dx, dz) has an identical twin at (-dx, -dz).\n\n"
		.. "That means the shortest path from the <b>North gate</b> is the exact 180-degree rotated mirror-image of the shortest path from the <b>South gate</b> "
		.. "(and <b>East</b> is the exact 180-degree twin of <b>West</b>). Once you map one route, turn your turns by 180 degrees to speed-run the opposite gate!"
	return table.concat({
		"formspec_version[4]size[14.2,8.8]",
		"bgcolor[#121D1BF5;true]",
		"style_type[button;bgcolor=#23453C;textcolor=#EEFFF8]",
		"style[close;bgcolor=#3A4644]",
		"box[0.35,0.35;13.5,1.15;#1B332DFF]",
		"hypertext[0.55,0.44;13.1,0.95;hdr;<global size=14 color=#C8E8DD>"
			.. "<style size=21 color=#FFD866><b>Two-Fold Hedge Maze — Run Complete!</b></style>\n"
			.. "Symmetry 2 (180-degree rotation around the emerald centre)]",
		"box[0.35,1.72;13.5,5.7;#0D1514FF]",
		"hypertext[0.65,1.95;12.9,5.25;maze_body;" .. body .. "]",
		"button[0.4,7.7;4.2,0.78;restart_maze;Start Another Timed Run]",
		"button_exit[10.6,7.7;3.25,0.78;close;Close]",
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
		summary = "Rotates 90 degrees about Y then inverts through the centre: (-z, -y, x) — alternating high and low!",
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
		local seed = { { 1, 0, 0 }, { 2, 0, 0 }, { 2, 1, 0 }, { 2, 0, 1 } }
		local rot_steps = {
			{ colour = "red",    label = "Step 1/4: 0 deg — Original motif",        fn = function(x, y, z) return x, y, z end },
			{ colour = "yellow", label = "Step 2/4: 90 deg — Quarter turn (-z,y,x)", fn = function(x, y, z) return -z, y, x end },
			{ colour = "lime",   label = "Step 3/4: 180 deg — Half turn (-x,y,-z)",  fn = function(x, y, z) return -x, y, -z end },
			{ colour = "cyan",   label = "Step 4/4: 270 deg — Three-quarter turn (z,y,-x)", fn = function(x, y, z) return z, y, -x end },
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
			{ colour = "orange", label = "Step 2/4: -4 once: turn 90 deg + invert (-z,-y,x)", fn = function(x, y, z) return -z, -y, x end },
			{ colour = "lime",   label = "Step 3/4: (-4)^2 = 2-fold turn (-x,y,-z)",  fn = function(x, y, z) return -x, y, -z end },
			{ colour = "cyan",   label = "Step 4/4: (-4)^3 = turn 270 deg + invert (z,-y,-x)", fn = function(x, y, z) return z, -y, -x end },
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
			{ colour = "red",    label = "Step 1/5: y = 4 — Start arm (+X)",                  pts = { { 1, -2, 0 }, { 2, -2, 0 } } },
			{ colour = "orange", label = "Step 2/5: y = 5 — 90 deg turn + 1/4 pitch (+Z)",    pts = { { 0, -1, 1 }, { 0, -1, 2 } } },
			{ colour = "yellow", label = "Step 3/5: y = 6 — 180 deg turn + 2/4 pitch (-X)",   pts = { { -1, 0, 0 }, { -2, 0, 0 } } },
			{ colour = "lime",   label = "Step 4/5: y = 7 — 270 deg turn + 3/4 pitch (-Z)",   pts = { { 0, 1, -1 }, { 0, 1, -2 } } },
			{ colour = "cyan",   label = "Step 5/5: y = 8 — 360 deg = 1 full pitch (+4 up!)", pts = { { 1, 2, 0 }, { 2, 2, 0 } } },
		}
		for _, hs in ipairs(helix) do
			steps[#steps + 1] = { label = hs.label, blocks = world_blocks(o, gy, hs.pts, hs.colour) }
		end
	end

	return { demo = demo, steps = steps }
end

function I.stage_demo_formspec(active_id, status_msg)
	local fs = {
		"formspec_version[4]size[15.4,9.8]",
		"bgcolor[#151A26F5;true]",
		"style_type[button;bgcolor=#28324A;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		"style[clear_stage;bgcolor=#553438;textcolor=#FFE6E6]",
		"box[0.35,0.35;14.7,1.2;#1E2638FF]",
		"hypertext[0.55,0.44;14.3,1.0;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=21 color=#FFD866><b>Symmetry Amphitheatre — Live 3D Stage Demos</b></style>\n"
			.. "Launch a stepped 3D symmetry sculpture floating cleanly above the Amphitheatre stage! Blocks auto-clear back to air afterward.]",
	}
	if type(status_msg) == "string" and status_msg ~= "" then
		fs[#fs + 1] = "box[0.4,1.72;14.6,0.7;#1C4636FF]"
		fs[#fs + 1] = "label[0.65,2.06;" .. I.formspec_escape(status_msg) .. "]"
	end
	for idx, dm in ipairs(I.STAGE_DEMOS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.4 + col * 7.45
		local by = 2.68 + row * 1.85
		if dm.id == active_id then
			fs[#fs + 1] = "style[demo_" .. dm.id .. ";bgcolor=#2C5A72;textcolor=#FFF6CC]"
		end
		fs[#fs + 1] = string.format("button[%.2f,%.2f;7.15,0.85;demo_%s;Run: %s]",
			bx, by, dm.id, I.formspec_escape(dm.name))
		fs[#fs + 1] = string.format("hypertext[%.2f,%.2f;7.15,0.82;desc_%s;<global size=12 color=#B8C6DC>%s]",
			bx + 0.08, by + 0.9, dm.id, ht_escape(dm.summary))
	end
	fs[#fs + 1] = "button[0.4,8.65;3.8,0.78;clear_stage;Clear Stage Now]"
	fs[#fs + 1] = "label[4.45,9.02;Look toward the stage above Prof. Symmetry to watch each step!]"
	fs[#fs + 1] = "button_exit[11.8,8.65;3.25,0.78;close;Close]"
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
	local state_style = {
		["?"] = "bgcolor=#2B354D;textcolor=#DDE6F5",
		["yes"] = "bgcolor=#205642;textcolor=#E6FFF4",
		["no"] = "bgcolor=#592B32;textcolor=#FFE6E9",
	}
	local fs = {
		"formspec_version[4]size[14.8,10.2]",
		"bgcolor[#141824F5;true]",
		"style_type[button;bgcolor=#28324A;textcolor=#F2F4FA]",
		"style[close;bgcolor=#3D4356]",
		"style[nb_reset;bgcolor=#4C353B;textcolor=#FFE8EB]",
		"box[0.35,0.35;14.1,1.25;#1E2538FF]",
		"hypertext[0.55,0.44;13.7,1.08;hdr;<global size=14 color=#C8D4EA>"
			.. "<style size=21 color=#FFD866><b>Mystery Lab — Detective's Elimination Notebook</b></style>\n"
			.. "Log your own experimental clues as you test the hidden region! Click each check to cycle: Untested (?) -> YES -> NO.]",
	}
	for idx, item in ipairs(I.NOTEBOOK_CHECKS) do
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		local bx = 0.45 + col * 7.05
		local by = 1.9 + row * 1.12
		local st = cur[item.key] or "?"
		fs[#fs + 1] = "style[chk_" .. item.key .. ";" .. (state_style[st] or state_style["?"]) .. "]"
		local lbl = item.label .. "   [" .. (state_text[st] or "Untested (?)") .. "]"
		fs[#fs + 1] = string.format("button[%.2f,%.2f;6.75,0.92;chk_%s;%s]",
			bx, by, item.key, I.formspec_escape(lbl))
	end

	-- Block count observed stepper
	fs[#fs + 1] = "box[0.45,5.42;13.85,1.25;#1B2335FF]"
	fs[#fs + 1] = "label[0.7,6.02;" .. I.formspec_escape("Block count observed from 1 off-axis seed:   " .. cur.cnt) .. "]"
	fs[#fs + 1] = "button[8.2,5.68;1.5,0.72;cnt_dec;- 1]"
	fs[#fs + 1] = "button[9.9,5.68;1.5,0.72;cnt_inc;+ 1]"
	fs[#fs + 1] = "button[11.6,5.68;1.8,0.72;cnt_inc4;+ 4]"

	-- Spoiler-free investigative procedure card
	fs[#fs + 1] = "box[0.45,6.9;13.85,1.95;#0F1420FF]"
	fs[#fs + 1] = "hypertext[0.7,7.08;13.35,1.6;tips;<global size=13 color=#CFD9EB>"
		.. "<style color=#9FD8FF><b>Field Investigation Method (Zero Spoilers)</b></style>\n"
		.. "1. Place a single coloured block strictly off-axis (away from planes and axes) and count the total copies.\n"
		.. "2. Build a small lopsided L-shape to check whether copies stay the same handedness (proper rotations) or flip handedness (improper mirrors, inversions, or rotoinversions).\n"
		.. "3. When ready to verify your deduction, run <b>/whatsymmetry</b> on your cluster or answer <b>/quiz</b>!]"

	fs[#fs + 1] = "button[0.45,9.12;3.4,0.76;nb_reset;Reset Notebook]"
	fs[#fs + 1] = "button_exit[11.0,9.12;3.3,0.76;close;Close]"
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
	local caffeine_active = {} -- name -> { seq = N, drink = id }
	local caffeine_seq = {}
	local seated = {}          -- name -> { pos = {x,y,z}, prev_pos = {x,y,z} }
	local maze_runs = {}       -- name -> { start = seconds }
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

	local function clear_stage_demo()
		stage_state.seq = stage_state.seq + 1
		stage_state.active_id = nil
		if engine_core.set_node then
			for _, p in ipairs(stage_state.blocks) do
				engine_core.set_node({ x = p.x, y = p.y, z = p.z }, { name = "air" })
			end
		end
		stage_state.blocks = {}
		return true
	end
	cm_table.clear_stage_demo = clear_stage_demo

	local function run_stage_demo(name, demo_id)
		local gy = tonumber(cm_table.GROUND_Y) or 0
		local plan = I.stage_demo_steps(demo_id, gy)
		clear_stage_demo()
		local seq = stage_state.seq
		stage_state.active_id = plan.demo.id
		local placed_keys = {}
		local function place_step(step)
			if stage_state.seq ~= seq then return end
			if engine_core.set_node then
				for _, b in ipairs(step.blocks) do
					local pos = { x = b.x, y = b.y, z = b.z }
					local cur = engine_core.get_node and engine_core.get_node(pos) or { name = "air" }
					local k = b.x .. "," .. b.y .. "," .. b.z
					if cur.name == "air" or cur.name == "ignore" or placed_keys[k] then
						engine_core.set_node(pos, { name = b.name })
						if not placed_keys[k] then
							placed_keys[k] = true
							stage_state.blocks[#stage_state.blocks + 1] = pos
						end
					end
				end
			end
			if name and online_player(name) then
				say(name, "[Stage Demo · " .. plan.demo.name .. "] " .. step.label, "#80E0FF")
				play_sound("crystalminer_copy", name)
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
				if name and online_player(name) then
					say(name, "[Stage Demo] Stage cleared cleanly back to air.", "#A0A0A0")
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

	local function start_maze_run(name)
		if type(name) ~= "string" or name == "" then return false, "Missing player name." end
		local pl = online_player(name)
		if engine_core.get_player_by_name and not pl then return false, "Player is not online." end
		local t0 = now_s()
		maze_runs[name] = { start = t0 }
		play_sound("crystalminer_portal", name)
		if pl and cm_table.show_title then
			cm_table.show_title(pl, "2-Fold Maze Timer Started!", "Race to the central emerald crystal")
		end
		say(name, "2-Fold Hedge Maze timer started! Reach the central emerald crystal — every corridor has a 180-degree twin across the centre.", "#7CE8B0")
		return true, t0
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

	-------------------------------------------------------- Cafe Order & Palette Swap Actions

	local function apply_cafe_order(name, drink_id)
		local drink = I.CAFE_BY_ID[drink_id]
		if not drink then return false end
		cafe_state[name] = { drink = drink.id }
		local seq = (caffeine_seq[name] or 0) + 1
		caffeine_seq[name] = seq
		caffeine_active[name] = { seq = seq, drink = drink.id }
		apply_player_physics(name)
		play_sound("crystalminer_glass", name)
		say(name, string.format("[Cafe Lattice] Served %s (%s, %d Bravais: %s) — 60s caffeine boost active!",
			drink.name, drink.system, drink.bravais_count, drink.centring), "#FBBF24")
		if engine_core.after then
			engine_core.after(I.CAFFEINE_DURATION, function()
				local active = caffeine_active[name]
				if not active or active.seq ~= seq then return end
				caffeine_active[name] = nil
				if online_player(name) then
					apply_player_physics(name)
					say(name, "[Cafe Lattice] Your caffeine boost has worn off.", "#B8C4DC")
				end
			end)
		end
		return true
	end

	local function apply_palette_kit(name, palette_id)
		local list = I.build_palette_inventory(palette_id)
		local pal = I.PALETTE_BY_ID[palette_id]
		if not list or not pal then return false end
		local pl = online_player(name)
		if pl and pl.get_inventory then
			local inv = pl:get_inventory()
			if inv then
				if inv.set_size then inv:set_size("main", 32) end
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
						engine_core.show_formspec(name, I.FORMS.stage, I.stage_demo_formspec(dm.id, "Running live 3D demo: " .. dm.name .. "!"))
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
					start_maze_run(name)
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
			caffeine_seq[name] = (caffeine_seq[name] or 0) + 1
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
			bragg_state[name] = nil
			diff_state[name] = nil
			cafe_state[name] = nil
			shop_state[name] = nil
			specimen_state[name] = nil
			if resolve_storage() then
				mem_maze_best[name] = nil
				mem_notebook[name] = nil
			end
		end)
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
