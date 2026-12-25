package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local elements = dofile("mods/crystalminer/exhibit_elements.lua")
local Live = loadfile("mods/crystalminer/exhibit_live.lua")(elements)
local baked = dofile("mods/crystalminer/exhibit_data.lua")
local fixtures = dofile("tests/fixtures/exhibit_records.lua")
local content = dofile("mods/crystalminer/content.lua")
local T = require("testlib")

print("live structure pipeline")

local function compact_record()
	local sites = {}
	for x = 0.25, 0.75, 0.5 do for y = 0.25, 0.75, 0.5 do for z = 0.25, 0.75, 0.5 do
		sites[#sites + 1] = { abc = { x, y, z }, species = { { element = (#sites % 2 == 0) and "O" or "Sr", occu = 1 } } }
	end end end
	return { id = "synthetic", name = "Synthetic", md5 = "synthetic", lattice = {
		a = 6, b = 6, c = 6, alpha = 90, beta = 90, gamma = 90,
		matrix = { { 6, 0, 0 }, { 0, 6, 0 }, { 0, 0, 6 } },
	}, sites = sites }
end

T.run("live pipeline prepares bulk geometry", function()
	local out, err = Live.prepare(compact_record())
	T.ok(out, err)
	T.ok(#out.atoms == 8 and #out.bonds > 0, "atoms and bonds")
	T.ok(#out.cell > 0 and out.hi[3] - out.lo[3] + 1 <= 24, "cell geometry")
	T.ok(#out.bonds + #out.cell <= Live.MAX_DOTS, "dot cap")
end)

T.run("live filters reject slabs, disorder, unknown elements, and grid collisions", function()
	local slab = compact_record(); slab.lattice.c = 20; slab.lattice.matrix[3][3] = 20
	T.ok(not Live.is_bulk(slab), "slab rejected")
	local disorder = compact_record(); disorder.sites[1].species[1].occu = 0.5
	T.ok(not Live.prepare(disorder), "disorder rejected")
	local unknown = compact_record(); unknown.sites[1].species[1].element = "Xx"
	T.ok(not Live.prepare(unknown), "unknown element rejected")
	local collision = compact_record(); collision.sites[2].abc = collision.sites[1].abc
	T.ok(not Live.prepare(collision), "grid collision rejected")
end)

T.run("similarity uses reduced formula and anonymous stoichiometry", function()
	local sr = Live.fingerprint_formula("SrTiO3")
	local ca = Live.fingerprint_formula("CaTiO3")
	local mg = Live.fingerprint_formula("MgMn4O8")
	T.eq(sr.formula, "O3Sr1Ti1")
	T.eq(sr.anonymous, "1,1,3-3")
	T.ok(sr.anonymous == ca.anonymous and sr.formula ~= ca.formula, "ABO3 structures are similar")
	T.ok(mg.anonymous ~= sr.anonymous, "different stoichiometry is distinct")
	T.ok(Live.similar({ formula = "CaTiO3" }, { sr }), "formula or anonymous match")
end)

T.run("entry exclusion uses other current rooms and this room's previous record", function()
	local a, b, c = { formula = "A1B1O3", anonymous = "1,1,3-3" }, { formula = "C1D1O3", anonymous = "1,1,3-3" }, { formula = "E1F2", anonymous = "1,2-2" }
	local current = { record = { sites = {} }, fingerprint = a }
	local excluded = Live.exclusion_fingerprints({ current, { record = { sites = {} }, fingerprint = b } }, c, current)
	T.eq(#excluded, 2)
	T.ok(Live.similar_fingerprint(a, excluded), "other current fingerprint excluded")
	T.ok(Live.similar_fingerprint(c, excluded), "previous fingerprint excluded")
end)

T.run("structure-name parser handles formulas and suffixes", function()
	T.eq(Live.name_fingerprint("BaTi(SiO3)3").formula, "Ba1O9Si3Ti1")
	T.eq(Live.name_fingerprint("Ca(TiS2)4").formula, "Ca1S8Ti4")
	T.eq(Live.name_fingerprint("Ca(Ti(SO4)2)2").formula, "Ca1O16S4Ti2")
	T.eq(Live.name_fingerprint("Ag10Sn10CS20N").formula, "Ag10C1N1S20Sn10")
	T.eq(Live.name_fingerprint("BaTiO3-0").anonymous, "1,1,3-3")
	T.eq(Live.name_fingerprint("junk"), nil)
	-- Unclosed parentheses, stray closing parentheses, empty groups, and zero counts must return nil.
	for _, bad in ipairs({ "BaTi(SiO3", "(Fe2O3", "Fe2O3)", "", "-0", "Ca()O", "Fe0O3", "Ca(TiS2)0" }) do
		T.eq(Live.name_fingerprint(bad), nil, "reject malformed name " .. bad)
	end
end)

T.run("fingerprint_formula handles parenthesized multipliers and non-formula prefixes", function()
	local paren = Live.fingerprint_formula("Ca(TiS2)4")
	T.eq(paren.formula, "Ca1S8Ti4", "parenthesized multiplier applied")
	T.eq(paren.anonymous, "1,4,8-3", "parenthesized anonymous stoichiometry")
	local prefixed = Live.fingerprint_formula("alpha-SrTiO3")
	T.eq(prefixed.formula, "O3Sr1Ti1", "prefix does not cause repeated element matches")
	T.eq(prefixed.anonymous, "1,1,3-3")
	local pref_paren = Live.fingerprint_formula("alpha-Ca(TiS2)4")
	T.eq(pref_paren.formula, "Ca1S8Ti4", "prefix + parenthesized group")
	local empty = Live.fingerprint_formula("")
	T.eq(empty.formula, "")
	T.eq(empty.anonymous, "-0")
end)

T.run("overflowing formula multipliers do not hang reduce_pairs", function()
	local huge_formula = "H" .. string.rep("9", 310)
	T.eq(Live.name_fingerprint(huge_formula), nil, "strict parser rejects overflowing multiplier")
	local nested_huge = string.rep("(", 60) .. "H" .. string.rep(")1000000", 60)
	T.eq(Live.name_fingerprint(nested_huge), nil, "strict parser rejects nested multiplier overflow")
	local lenient = Live.fingerprint_formula(huge_formula)
	T.eq(lenient.formula, "", "lenient parser skips overflowing multiplier")
	T.eq(lenient.anonymous, "-0", "lenient parser returns empty anonymous fingerprint")
	local mixed = Live.fingerprint_formula("Ca" .. string.rep("9", 310) .. "O3")
	T.eq(mixed.formula, "O1", "lenient parser preserves finite elements beside overflowing token")
	local lenient_nested = Live.fingerprint_formula("alpha-" .. nested_huge .. "O2")
	T.eq(lenient_nested.formula, "O1", "lenient parser rejects overflowing nested parenthesized group")
end)

T.run("display_formula orders inorganic crystals by Pauling electronegativity and organics by Hill order", function()
	local function make_sites(spec)
		local sites = {}
		for _, pair in ipairs(spec) do
			for _ = 1, pair[2] do sites[#sites + 1] = { species = { { element = pair[1], occu = 1 } } } end
		end
		return { sites = sites }
	end
	T.eq(Live.display_formula(make_sites({ { "O", 6 }, { "Ti", 2 }, { "Ca", 2 } })), "CaTiO3")
	T.eq(Live.display_formula(make_sites({ { "O", 3 }, { "Sr", 1 }, { "Ti", 1 } })), "SrTiO3")
	T.eq(Live.display_formula(make_sites({ { "O", 8 }, { "Mn", 4 }, { "Mg", 1 } })), "MgMn4O8")
	T.eq(Live.display_formula(make_sites({ { "O", 3 }, { "C", 1 }, { "Ca", 1 } })), "CaCO3")
	-- Organic (both C and H present): IUPAC Hill order (C, H, then alphabetical).
	T.eq(Live.display_formula(make_sites({ { "H", 4 }, { "C", 1 } })), "CH4")
	T.eq(Live.display_formula(make_sites({ { "O", 1 }, { "H", 4 }, { "C", 1 } })), "CH4O")
	T.eq(Live.display_formula(make_sites({ { "O", 11 }, { "H", 22 }, { "C", 12 } })), "C12H22O11")
	-- Prepared records emit clean display formulas and round-trip through fingerprint().
	local out = assert(Live.prepare(compact_record()))
	T.eq(out.formula, "SrO", "compact_record display formula omits 1 subscripts")
	T.eq(Live.fingerprint(out).formula, "O1Sr1", "prepared record fingerprint matches internal key")
	local expect_display = { "MgMn4O8", "SrTiO3", "CaTiO3" }
	for i, fixture in ipairs(fixtures) do
		local prep = assert(Live.prepare(fixture))
		T.eq(prep.formula, expect_display[i], fixture.name .. " display formula")
		T.eq(Live.fingerprint(prep).formula, Live.fingerprint(fixture).formula, fixture.name .. " fingerprint round-trip")
	end
end)

T.run("prepare rejects malformed MPContribs JSON fields without crashing", function()
	T.ok(not Live.prepare(nil), "nil record")
	T.ok(not Live.prepare("bad"), "non-table record")
	local function bad(mutate, label)
		local r = compact_record()
		mutate(r)
		local ok, out, err = pcall(Live.prepare, r)
		T.ok(ok, label .. " must not throw: " .. tostring(out))
		T.ok(not out and type(err) == "string", label .. " rejected cleanly")
	end
	bad(function(r) r.id = nil end, "missing id")
	bad(function(r) r.id = "" end, "empty id")
	bad(function(r) r.id = 12345 end, "numeric id")
	bad(function(r) r.name = { "bad" } end, "table name")
	bad(function(r) r.formula = 42 end, "numeric formula")
	bad(function(r) r.lattice.a = nil end, "missing a")
	bad(function(r) r.lattice.b = 0 end, "zero b")
	bad(function(r) r.lattice.c = -6 end, "negative c")
	bad(function(r) r.lattice.a = 0 / 0 end, "NaN a")
	bad(function(r) r.lattice.a = math.huge end, "Inf a")
	bad(function(r) r.lattice.alpha = 180 end, "angle 180")
	bad(function(r) r.lattice.gamma = "90" end, "string angle")
	bad(function(r) r.lattice.matrix = { { 6, 0, 0 }, { 0, 6, 0 } } end, "2x3 matrix")
	bad(function(r) r.lattice.matrix[2] = { 0, "6", 0 } end, "string matrix entry")
	bad(function(r) r.lattice.matrix = { { 6, 0, 0 }, { 6, 0, 0 }, { 0, 0, 6 } } end, "singular matrix")
	bad(function(r) r.sites[1].abc = { 0.25, 0.25 } end, "2-element abc")
	bad(function(r) r.sites[1].abc = { 0.25, 0 / 0, 0.25 } end, "NaN abc")
	bad(function(r) r.sites[1].species = nil end, "missing species")
	bad(function(r) r.sites[1] = "bad" end, "non-table site")
end)

T.run("prepare rejects absurdly large lattice.matrix before line_voxels rasterization", function()
	for _, scale in ipairs({ 5000, 1e7, 1e150 }) do
		local r = compact_record()
		-- Keep lattice.a/b/c small so is_bulk passes while lattice.matrix spans thousands/millions of Angstroms.
		r.lattice.a, r.lattice.b, r.lattice.c = 4, 4, 4
		r.lattice.matrix = { { scale, 0, 0 }, { 0, scale, 0 }, { 0, 0, scale } }
		local t0 = os.clock()
		local out, err = Live.prepare(r)
		local dt = os.clock() - t0
		T.eq(out, nil, "oversized matrix rejected for scale=" .. tostring(scale))
		T.ok(err == "horizontal footprint is too large" or err == "degenerate lattice matrix",
			"clear rejection reason: " .. tostring(err))
		T.ok(dt < 0.05, "rejected before line_voxels in <50ms (took " .. string.format("%.4fs", dt) .. ")")
	end
	-- Also check tall z-only oversized matrix fails fast before line_voxels.
	local tall = compact_record()
	tall.lattice.a, tall.lattice.b, tall.lattice.c = 4, 4, 4
	tall.lattice.matrix = { { 4, 0, 0 }, { 0, 4, 0 }, { 0, 0, 1e7 } }
	local t0 = os.clock()
	local out, err = Live.prepare(tall)
	local dt = os.clock() - t0
	T.eq(out, nil, "tall oversized matrix rejected")
	T.eq(err, "cell is too tall", "tall matrix error")
	T.ok(dt < 0.05, "tall matrix rejected fast")
end)

T.run("filtered list candidates keep malformed names for record-level checks", function()
	local list = {
		{ id = "similar", name = "BaTiO3-0" }, { id = "nested", name = "BaTi(SiO3)3" },
		{ id = "malformed", name = "junk" }, { id = "seen", name = "Ca(TiS2)4" },
	}
	local candidates, similar = Live.filter_name_candidates(list, { Live.fingerprint_formula("SrTiO3") }, { seen = true })
	T.eq(similar, 1)
	T.eq(#candidates, 2)
	T.eq(candidates[1].id, "nested")
	T.eq(candidates[2].id, "malformed")
	local empty = Live.filter_name_candidates({}, {})
	T.eq(#empty, 0)
end)

T.run("live slots are ordered, limited, and outside existing worlds", function()
	local slots = {
		{ portal = { -59, 65 }, min = { -280, -1, -20 } }, { portal = { 59, 65 }, min = { 230, -1, -20 } },
		{ portal = { -59, 75 }, min = { -230, -1, -20 } }, { portal = { 59, 75 }, min = { 180, -1, -20 } },
		{ portal = { -59, 85 }, min = { -330, -1, -20 } }, { portal = { 59, 85 }, min = { 280, -1, -20 } },
	}
	local function overlap(a, b)
		return a.min[1] < b.min[1] + b.size[1] and b.min[1] < a.min[1] + a.size[1]
			and a.min[3] < b.min[3] + b.size[3] and b.min[3] < a.min[3] + a.size[3]
	end
	for _, slot in ipairs(slots) do
		local room = { min = slot.min, size = { 35, 32, 35 } }
		T.ok(not overlap(room, { min = content.museum.at, size = content.museum.size }), "slot outside museum")
		for _, world in ipairs(content.regions) do
			local size = world.size or { 160, 20, 160 }
			T.ok(not overlap(room, { min = { world.at[1] - 60, -1, world.at[3] - 60 }, size = { size[1] + 120, 52, size[3] + 120 } }), "slot outside world")
		end
	end
	for i = 1, #slots - 1 do T.ok(slots[i].min[1] ~= slots[i + 1].min[1], "slots are distinct") end
end)

T.run("live dots are white bonds and orange cells", function()
	local out = assert(Live.prepare(compact_record()))
	local dots = Live.dots(out, { x = 10, y = 2, z = 20 })
	T.eq(#dots, #out.bonds + #out.cell)
	for i = 1, #out.bonds do T.eq(dots[i].colour, "#FFFFFF"); T.eq(dots[i].kind, "bonds") end
	for i = #out.bonds + 1, #dots do T.eq(dots[i].colour, "#FF8C00"); T.eq(dots[i].kind, "cells") end
end)

T.run("live dots align with integer atom node centers without (-0.5) plinth shift", function()
	local origin = { x = -271, y = 2, z = -10 }
	for _, rec in ipairs(baked) do
		local dots = Live.dots(rec, origin)
		T.ok(#dots == #rec.bonds + #rec.cell and #dots > 0, rec.formula .. " dot count")
		local b1 = rec.bonds[1]
		T.eq(dots[1].pos.x, origin.x + b1[1] - rec.lo[1], rec.formula .. " bond[1] x")
		T.eq(dots[1].pos.y, origin.y + b1[3] - rec.lo[3], rec.formula .. " bond[1] y")
		T.eq(dots[1].pos.z, origin.z + b1[2] - rec.lo[2], rec.formula .. " bond[1] z")
		local c1 = rec.cell[1]
		local ci = #rec.bonds + 1
		T.eq(dots[ci].pos.x, origin.x + c1[1] - rec.lo[1], rec.formula .. " cell[1] x")
		T.eq(dots[ci].pos.y, origin.y + c1[3] - rec.lo[3], rec.formula .. " cell[1] y")
		T.eq(dots[ci].pos.z, origin.z + c1[2] - rec.lo[2], rec.formula .. " cell[1] z")
		for _, d in ipairs(dots) do
			T.ok(d.pos.y >= origin.y, rec.formula .. " dot above plinth top (got y=" .. tostring(d.pos.y) .. ")")
		end
	end
end)

T.run("runtime pipeline matches the three baked structures", function()
	for i, fixture in ipairs(fixtures) do
		local out = assert(Live.prepare(fixture))
		local expected = baked[i]
		T.eq(#out.atoms, #expected.atoms, fixture.name .. " atom parity")
		for j, atom in ipairs(expected.atoms) do
			for axis = 1, 4 do T.eq(out.atoms[j][axis], atom[axis], fixture.name .. " atom parity") end
		end
		for axis = 1, 3 do T.eq(out.lo[axis], expected.lo[axis], fixture.name .. " lo parity"); T.eq(out.hi[axis], expected.hi[axis], fixture.name .. " hi parity") end
		for _, kind in ipairs({ "cell", "bonds" }) do
			T.eq(#out[kind], #expected[kind], fixture.name .. " " .. kind .. " count parity")
			for j, voxel in ipairs(expected[kind]) do
				for axis = 1, 3 do T.eq(out[kind][j][axis], voxel[axis], fixture.name .. " " .. kind .. " parity") end
			end
		end
	end
end)

T.run("intermetallic (anion_count == 0) bonding is invariant to record.sites ordering and uses true pair radii", function()
	local function check_pair(label, a, el1, el2, expect_tag)
		local lat = {
			a = a, b = a, c = a, alpha = 90, beta = 90, gamma = 90,
			matrix = { { a, 0, 0 }, { 0, a, 0 }, { 0, 0, a } },
		}
		local s1 = { species = { { element = el1, occu = 1 } }, abc = { 0, 0, 0 } }
		local s2 = { species = { { element = el2, occu = 1 } }, abc = { 0.5, 0.5, 0.5 } }
		local va, erra = Live.prepare({ id = label .. "_ab", formula = el1 .. el2, lattice = lat, sites = { s1, s2 } })
		local vb, errb = Live.prepare({ id = label .. "_ba", formula = el1 .. el2, lattice = lat, sites = { s2, s1 } })
		T.ok(va, label .. " [el1,el2]: " .. tostring(erra))
		T.ok(vb, label .. " [el2,el1]: " .. tostring(errb))
		T.ok(#va.bonds > 0, label .. " has bonds")
		T.eq(#va.bonds, #vb.bonds, label .. " bond voxel count invariant to site order")
		for k = 1, #va.bonds do
			for axis = 1, 4 do
				T.eq(va.bonds[k][axis], vb.bonds[k][axis], label .. " bond[" .. k .. "][" .. axis .. "]")
			end
			T.eq(va.bonds[k][4], expect_tag, label .. " canonical alphabetical bond tag")
		end
	end
	-- B2 NiAl: r(Al)=1.21, r(Ni)=1.24, a=2.88 A.
	check_pair("NiAl", 2.88, "Al", "Ni", "Al")
	-- B2 CsAu: r(Au)=1.36 < r(Cs)=2.44, a=4.26 A (d=3.69 A < 1.25*(1.36+2.44)=4.75 A,
	-- whereas 1.25*2*r(Au)=3.40 A would wrongly drop bonds from Cs to Au images!).
	check_pair("CsAu", 4.26, "Cs", "Au", "Au")
end)

T.finish()
