package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local T = require("testlib")

print("symmetry engine")

-- Orders of the 32 crystallographic point groups (International Tables for Crystallography, Vol. A).
local ORDERS = {
	["1"] = 1, ["-1"] = 2, ["2"] = 2, ["m"] = 2, ["2/m"] = 4, ["222"] = 4, ["mm2"] = 4, ["mmm"] = 8,
	["4"] = 4, ["-4"] = 4, ["4/m"] = 8, ["422"] = 8, ["4mm"] = 8, ["-42m"] = 8, ["4/mmm"] = 16,
	["3"] = 3, ["-3"] = 6, ["32"] = 6, ["3m"] = 6, ["-3m"] = 12,
	["6"] = 6, ["-6"] = 6, ["6/m"] = 12, ["622"] = 12, ["6mm"] = 12, ["-62m"] = 12, ["6/mmm"] = 24,
	["23"] = 12, ["m-3"] = 24, ["432"] = 24, ["-43m"] = 24, ["m-3m"] = 48,
}

local function set_of(images)
	local s = {}
	for _, im in ipairs(images) do s[im.x .. "," .. im.y .. "," .. im.z] = true end
	return s
end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

T.run("catalog has all 32 groups with correct orders", function()
	T.eq(#S.catalog, 32, "catalog size")
	for _, e in ipairs(S.catalog) do T.eq(#e.group.ops, ORDERS[e.symbol], "order of " .. e.symbol) end
end)

T.run("signatures tell all 32 groups apart", function()
	local seen = {}
	for _, e in ipairs(S.catalog) do
		T.ok(not seen[e.signature_key], "duplicate signature for " .. e.symbol)
		seen[e.signature_key] = true
	end
end)

T.run("exactly 25 groups fit the node grid", function()
	local n = 0
	for _, e in ipairs(S.catalog) do
		if S.fits_grid(e.group) then n = n + 1 end
		T.eq(S.fits_grid(e.group), not e.hexagonal_basis, e.symbol)
	end
	T.eq(n, 25, "groups that fit")
end)

-- The hexagonal groups cannot fit the grid in any orientation: each contains a 6 or -6 operation,
-- and no grid operation is one (determinant and trace do not depend on orientation).
T.run("no grid operation is six-fold", function()
	local cubic = S.point_group("m-3m").group
	T.eq(#cubic.ops, 48, "m-3m order")
	for _, o in ipairs(cubic.ops) do
		T.ok(S.is_signed_permutation(o))
		local k = S.kind(o)
		T.ok(k ~= "6" and k ~= "-6", "six-fold operation in m-3m")
	end
	for _, e in ipairs(S.catalog) do
		if e.hexagonal_basis then
			local sig = S.signature(e.group)
			T.ok(sig["6"] or sig["-6"], e.symbol .. " lacks a 6 or -6")
		end
	end
end)

T.run("the 25 grid groups are subgroups of m-3m", function()
	local cubic = S.point_group("m-3m").group
	for _, e in ipairs(S.catalog) do
		if not e.hexagonal_basis then
			for _, o in ipairs(e.group.ops) do T.ok(S.contains(cubic, o), e.symbol) end
		end
	end
end)

T.run("combining operations produces new ones", function()
	T.ok(S.contains(S.point_group("mm2").group, S.parse("-x,-y,z")), "mm2 has a 2-fold axis")
	T.ok(S.contains(S.point_group("2/m").group, S.parse("-x,-y,-z")), "2/m has an inversion centre")
	local m4 = S.point_group("-4").group
	T.ok(S.contains(m4, S.parse("-x,-y,z")), "-4 has a 2-fold axis")
	T.ok(not S.signature(m4)["4"], "-4 has no 4-fold axis")
	T.ok(not S.contains(m4, S.parse("-x,-y,-z")), "-4 has no inversion centre")
end)

T.run("identify works in any orientation", function()
	T.eq(S.identify(S.group({ S.parse("-x,y,z") })).symbol, "m")
	T.eq(S.identify(S.group({ S.parse("x,-z,y"), S.parse("x,-y,z") })).symbol, "4mm")
end)

T.run("normalize accepts ITVolA aliases and rejects invalid symbols", function()
	-- Canonical and whitespace/unicode variants
	T.eq(S.normalize("4"), "4")
	T.eq(S.normalize("-4"), "-4")
	T.eq(S.normalize(" 2 / m "), "2/m")
	T.eq(S.normalize("−2"), "m")
	T.eq(S.normalize("‾4"), "-4")
	T.eq(S.normalize("m−3m"), "m-3m")
	-- Equivalent rotoinversions (ITVolA: -2 = m, 3/m = -6)
	T.eq(S.normalize("-2"), "m")
	T.eq(S.point_group("-2").symbol, "m")
	T.eq(S.signature(S.point_group("-2").group)["m"], 1, "-2 must be improper mirror, not proper 2")
	T.eq(S.point_group("3/m").symbol, "-6")
	-- Setting variants and full Hermann-Mauguin symbols
	for alias, canonical in pairs({
		["2mm"] = "mm2", ["m2m"] = "mm2",
		["-4m2"] = "-42m", ["-6m2"] = "-62m",
		["321"] = "32", ["312"] = "32",
		["3m1"] = "3m", ["31m"] = "3m",
		["-3m1"] = "-3m", ["-31m"] = "-3m", ["-3 2/m"] = "-3m",
		["2/m 2/m 2/m"] = "mmm",
		["4/m 2/m 2/m"] = "4/mmm",
		["6/m 2/m 2/m"] = "6/mmm",
		["4/m -3 2/m"] = "m-3m",
		["2/m -3"] = "m-3",
		-- Valid unambiguous unbarred shorthands
		["m3"] = "m-3", ["m3m"] = "m-3m", ["43m"] = "-43m",
		["42m"] = "-42m", ["4m2"] = "-42m", ["62m"] = "-62m", ["6m2"] = "-62m",
	}) do
		T.eq(S.normalize(alias), canonical, "normalize " .. alias)
		T.eq(S.point_group(alias).symbol, canonical, "point_group " .. alias)
	end
	-- Invalid symbols must NOT silently map to proper groups
	for _, invalid in ipairs({ "-32", "-422", "-622", "-222", "-4mm", "-6mm", "-2/m", "5", "5m", "", "nonsense" }) do
		T.eq(S.point_group(invalid), nil, "reject invalid symbol " .. invalid)
	end
	T.eq(S.point_group(nil), nil, "reject nil")
end)

-- Independent ITVolA Table 10.1.2.2 classification: 11 proper (chiral/Sohncke) point groups,
-- 11 centrosymmetric Laue classes, and 10 non-centrosymmetric achiral point groups.
T.run("ITVolA chirality, Laue classes, metric invariance and group axioms across all 32 point groups", function()
	local CHIRAL = {
		["1"] = true, ["2"] = true, ["222"] = true, ["4"] = true, ["422"] = true,
		["3"] = true, ["32"] = true, ["6"] = true, ["622"] = true, ["23"] = true, ["432"] = true,
	}
	local LAUE = {
		["-1"] = true, ["2/m"] = true, ["mmm"] = true, ["4/m"] = true, ["4/mmm"] = true,
		["-3"] = true, ["-3m"] = true, ["6/m"] = true, ["6/mmm"] = true, ["m-3"] = true, ["m-3m"] = true,
	}
	local inv = S.parse("-x,-y,-z")
	-- 2 * metric tensor (kept exact integer): 2*I for orthonormal, {{2,-1,0},{-1,2,0},{0,0,2}} for hexagonal.
	local G2_ORTH = { { 2, 0, 0 }, { 0, 2, 0 }, { 0, 0, 2 } }
	local G2_HEX = { { 2, -1, 0 }, { -1, 2, 0 }, { 0, 0, 2 } }
	local n_chiral, n_laue, n_noncentro_achiral = 0, 0, 0
	for _, e in ipairs(S.catalog) do
		local g = e.group
		local G2 = e.hexagonal_basis and G2_HEX or G2_ORTH
		local pos, neg = 0, 0
		for _, o in ipairs(g.ops) do
			local d = S.det(o)
			T.ok(d == 1 or d == -1, e.symbol .. " unimodular")
			if d == 1 then pos = pos + 1 else neg = neg + 1 end
			-- Metric preservation: W^T (2G) W == 2G
			for i = 1, 3 do
				for j = 1, 3 do
					local acc = 0
					for k = 1, 3 do
						for l = 1, 3 do acc = acc + o.w[(k - 1) * 3 + i] * G2[k][l] * o.w[(l - 1) * 3 + j] end
					end
					T.eq(acc, G2[i][j], e.symbol .. " metric (" .. i .. "," .. j .. ")")
				end
			end
			-- Order and inverse closure: o^(n-1) is in G and o^n = I
			local ord = S.order(o)
			T.ok(ord == 1 or ord == 2 or ord == 3 or ord == 4 or ord == 6, e.symbol .. " crystallographic order")
			local p = S.IDENTITY
			for _ = 1, ord - 1 do p = S.compose(o, p) end
			T.ok(S.contains(g, p), e.symbol .. " inverse in group")
			T.eq(S.key(S.compose(o, p)), S.key(S.IDENTITY), e.symbol .. " o^ord = I")
			-- Every non-identity, non-inversion operation has a non-nil integer fixed direction.
			local k = S.kind(o)
			if k ~= "1" and k ~= "-1" then
				local sgn = (k == "m" or k:sub(1, 1) == "-") and -1 or 1
				T.ok(S.fixed_direction(o, sgn) ~= nil, e.symbol .. " fixed_direction for " .. k)
			end
		end
		if CHIRAL[e.symbol] then
			n_chiral = n_chiral + 1
			T.eq(neg, 0, e.symbol .. " chiral has no improper ops")
			T.ok(not S.contains(g, inv), e.symbol .. " chiral lacks -1")
		else
			T.eq(pos, neg, e.symbol .. " achiral has equal proper and improper ops")
			if LAUE[e.symbol] then
				n_laue = n_laue + 1
				T.ok(S.contains(g, inv), e.symbol .. " Laue class contains -1")
			else
				n_noncentro_achiral = n_noncentro_achiral + 1
				T.ok(not S.contains(g, inv), e.symbol .. " non-centrosymmetric achiral lacks -1")
			end
		end
	end
	T.eq(n_chiral, 11, "11 chiral point groups")
	T.eq(n_laue, 11, "11 Laue classes")
	T.eq(n_noncentro_achiral, 10, "10 non-centrosymmetric achiral point groups")
end)

-- Independent ITVolA Vol. A No. 189 (P-62m) setting check in the 120-degree hexagonal basis:
-- secondary <100> = { [100], [010], [110] } carry 2-fold axes; tertiary <210> = { [1-10], [210], [120] }
-- are normals to the vertical mirror planes.
T.run("ITVolA hexagonal -62m setting has 2-fold axes along <100> and mirrors normal to <210>", function()
	local g = S.point_group("-62m").group
	T.eq(#g.ops, 12)
	local two_dirs, m_dirs = {}, {}
	for _, o in ipairs(g.ops) do
		local k = S.kind(o)
		if k == "2" then
			local v = S.fixed_dir(o, 1)
			two_dirs[v[1] .. "," .. v[2] .. "," .. v[3]] = true
		elseif k == "m" then
			local v = S.fixed_dir(o, -1)
			m_dirs[v[1] .. "," .. v[2] .. "," .. v[3]] = true
		end
	end
	T.ok(two_dirs["1,0,0"] and two_dirs["0,1,0"] and two_dirs["1,1,0"] and count(two_dirs) == 3,
		"-62m 2-fold axes along <100>")
	T.ok(m_dirs["0,0,1"] and m_dirs["1,-1,0"] and m_dirs["2,1,0"] and m_dirs["1,2,0"] and count(m_dirs) == 4,
		"-62m mirror normals along [001] and <210>")
end)

-- Independent ITVolA subgroup chains (lattice of crystallographic point groups).
T.run("ITVolA subgroup relations hold for key cubic, tetragonal, trigonal and hexagonal chains", function()
	local function is_subgroup(sub, sup)
		local gs, gp = S.point_group(sub).group, S.point_group(sup).group
		for _, o in ipairs(gs.ops) do
			if not S.contains(gp, o) then return false end
		end
		return true
	end
	for _, pair in ipairs({
		{ "1", "2" }, { "2", "2/m" }, { "2/m", "mmm" }, { "mmm", "4/mmm" }, { "4/mmm", "m-3m" },
		{ "-4", "-42m" }, { "-42m", "4/mmm" }, { "4mm", "4/mmm" }, { "422", "4/mmm" },
		{ "3", "-3" }, { "-3", "-3m" }, { "-3m", "m-3m" }, { "32", "-3m" }, { "3m", "-3m" },
		{ "23", "m-3" }, { "m-3", "m-3m" }, { "23", "-43m" }, { "-43m", "m-3m" }, { "23", "432" }, { "432", "m-3m" },
		{ "6", "6/m" }, { "6/m", "6/mmm" }, { "622", "6/mmm" }, { "6mm", "6/mmm" },
		{ "-6", "-62m" }, { "-62m", "6/mmm" },
	}) do
		T.ok(is_subgroup(pair[1], pair[2]), pair[1] .. " subgroup of " .. pair[2])
	end
end)

-- Independently hand-derived orbit coordinates and Wyckoff multiplicities for -4 and m-3m.
T.run("independent ITVolA orbit coordinates for -4 and Wyckoff multiplicities for m-3m", function()
	-- -4 region centred at node (5, 5, 5): generator (x,y,z) -> (y,-x,-z) in crystal axes (X=x, Y=z, Z=y).
	-- Seed (6, 7, 5) has crystal offset (+1, 0, +2): orbit is (+1,0,+2), (0,-1,-2), (-1,0,+2), (0,+1,-2)
	-- -> world (6,7,5), (5,3,4), (4,7,5), (5,3,6).
	local r4 = S.region({ min = { 0, 0, 0 }, size = { 11, 11, 11 }, generators = { "y,-x,-z" } })
	local s4 = set_of(S.images(r4, 6, 7, 5))
	T.ok(s4["6,7,5"] and s4["5,3,4"] and s4["4,7,5"] and s4["5,3,6"] and count(s4) == 4, "-4 general orbit")
	-- On the -4 axis away from centre: site symmetry 2, multiplicity 4/2 = 2 -> (5,7,5) and (5,3,5).
	local axis = set_of(S.images(r4, 5, 7, 5))
	T.ok(axis["5,7,5"] and axis["5,3,5"] and count(axis) == 2, "-4 axis special position")
	-- At the centre: site symmetry -4, multiplicity 1.
	T.eq(#S.images(r4, 5, 5, 5), 1, "-4 origin special position")

	-- m-3m Wyckoff multiplicities in an 11x11x11 cube centred at (5,5,5).
	local rc = S.region({ min = { 0, 0, 0 }, size = { 11, 11, 11 }, generators = S.point_group("m-3m").generators })
	T.eq(#S.images(rc, 6, 7, 8), 48, "m-3m general position (site sym 1)")
	T.eq(#S.images(rc, 6, 6, 8), 24, "m-3m diagonal mirror (site sym m)")
	T.eq(#S.images(rc, 5, 6, 8), 24, "m-3m axial mirror (site sym m)")
	T.eq(#S.images(rc, 5, 7, 7), 12, "m-3m <110> 2-fold axis (site sym mm2)")
	T.eq(#S.images(rc, 7, 7, 7), 8, "m-3m <111> 3-fold axis (site sym 3m)")
	T.eq(#S.images(rc, 5, 5, 8), 6, "m-3m <100> 4-fold axis (site sym 4mm)")
	T.eq(#S.images(rc, 5, 5, 5), 1, "m-3m origin (site sym m-3m)")
end)

T.run("mirror perpendicular to x reflects east and west", function()
	local r = S.region({ min = { 0, 10, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-x,y,z" } })
	local s = set_of(S.images(r, 2, 11, 5))
	T.ok(s["2,11,5"] and s["12,11,5"] and count(s) == 2, "mirror images")
	T.eq(#S.images(r, 7, 11, 5), 1, "node on the plane")
end)

T.run("four-fold axis makes four copies off the axis, one on it", function()
	local r = S.region({ min = { 0, 10, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-y,x,z" } })
	T.eq(#S.images(r, 2, 15, 4), 4)
	T.eq(#S.images(r, 7, 15, 7), 1)
	for _, im in ipairs(S.images(r, 2, 15, 4)) do T.eq(im.y, 15, "height kept") end
end)

T.run("inversion maps through the centre", function()
	local r = S.region({ min = { 0, 11, 0 }, size = { 15, 15, 15 }, generators = { "-x,-y,-z" } })
	-- Centre node (7, 18, 7).
	local s = set_of(S.images(r, 1, 12, 3))
	T.ok(s["1,12,3"] and s["13,24,11"] and count(s) == 2)
end)

T.run("kaleidoscope makes 48 copies of a general node", function()
	local r = S.region({ min = { 0, 11, 0 }, size = { 15, 15, 15 }, generators = S.point_group("m-3m").generators })
	T.eq(#r.group.ops, 48)
	T.eq(#S.images(r, 8, 20, 10), 48)
end)

T.run("floor region rejects operations that flip up and down", function()
	T.fails(function()
		S.region({ min = { 0, 10, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-x,-y,-z" } })
	end)
end)

T.run("three-fold axis needs a cube", function()
	T.fails(function() S.region({ min = { 0, 11, 0 }, size = { 15, 13, 15 }, generators = { "z,x,y" } }) end)
	local r = S.region({ min = { 0, 11, 0 }, size = { 15, 15, 15 }, generators = { "z,x,y" } })
	T.eq(#S.images(r, 8, 20, 10), 3)
end)

T.run("three-fold axis turns east to north to up", function()
	-- Crystal x is east, y north, z up; (x,y,z) -> (z,x,y) sends east to north.
	local o = S.conjugate(S.parse("z,x,y"), S.CRYSTAL_TO_WORLD)
	local v = S.apply_linear(o, { 1, 0, 0 }) -- world east
	T.ok(v[1] == 0 and v[2] == 0 and v[3] == 1, "east -> north (world +Z)")
	v = S.apply_linear(o, { 0, 0, 1 }) -- world north
	T.ok(v[1] == 0 and v[2] == 1 and v[3] == 0, "north -> up")
end)

T.run("hexagonal group cannot be a region", function()
	T.fails(function() S.region({ min = { 0, 11, 0 }, size = { 15, 15, 15 }, generators = { "x-y,x,z" } }) end)
end)

T.run("lattice repeats the node in every cell", function()
	local r = S.region({ min = { 0, 11, 0 }, cell = { 6, 6, 6 }, counts = { 3, 3, 3 }, generators = {} })
	local ims = S.images(r, 1, 12, 2)
	T.eq(#ims, 27)
	T.ok(set_of(ims)["13,24,14"])
end)

T.run("screw axis turns half a turn and rises half a cell", function()
	local r = S.region({ min = { 0, 11, 0 }, cell = { 6, 6, 6 }, counts = { 1, 2, 1 }, generators = { "-x,-y,z+1/2" } })
	T.eq(#r.group.ops, 2)
	local s = set_of(S.images(r, 1, 11, 2))
	T.ok(s["1,11,2"] and s["1,17,2"] and s["4,14,3"] and s["4,20,3"] and count(s) == 4)
end)

T.run("half-cell translation needs an even cell", function()
	T.fails(function()
		S.region({ min = { 0, 11, 0 }, cell = { 5, 5, 5 }, counts = { 2, 2, 2 }, generators = { "-x,-y,z+1/2" } })
	end)
end)

T.run("detector finds the symmetry of a build", function()
	local r = S.region({ min = { 0, 10, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-y,x,z", "x,-y,z" } })
	local build = {}
	for _, b in ipairs({ { 2, 10, 5 }, { 3, 11, 5 }, { 9, 12, 13 } }) do
		for _, im in ipairs(S.images(r, b[1], b[2], b[3])) do
			build[(2 * im.x + 1) .. "," .. (2 * im.y + 1) .. "," .. (2 * im.z + 1)] = "stone"
		end
	end
	local _, e = S.detect(build)
	T.eq(e.symbol, "4mm")
end)

T.run("detector distinguishes node types", function()
	local build = { ["1,1,1"] = "stone", ["5,1,1"] = "stone" }
	-- Two equal nodes in a row: a 4-fold axis along the row, mirrors and an inversion centre.
	T.eq(select(2, S.detect(build)).symbol, "4/mmm")
	build["5,1,1"] = "gold"
	T.eq(select(2, S.detect(build)).symbol, "4mm")
end)

T.run("describe lists operations by kind", function()
	T.eq(S.describe(S.point_group("2/m").group),
		"Operations: 1 identity, 1 two-fold rotation, 1 mirror reflection, 1 inversion.")
end)

T.run("the corner check finds every misfit the full check finds", function()
	-- Compare with checking every node, for boxes that fit and boxes that do not.
	local function full_ok(spec)
		local ok, r = pcall(S.region, spec)
		if not ok then return false end
		for x = 0, r.size[1] - 1 do for y = 0, r.size[2] - 1 do for z = 0, r.size[3] - 1 do
			for _, im in ipairs(S.images(r, r.min[1] + x, r.min[2] + y, r.min[3] + z)) do
				if not S.contains_pos(r, im.x, im.y, im.z) then return false end
			end
		end end end
		return true
	end
	for _, gens in ipairs({ { "z,x,y" }, { "-y,x,z" }, { "-x,-y,-z" }, S.point_group("m-3m").generators }) do
		for _, size in ipairs({ { 9, 9, 9 }, { 9, 7, 9 }, { 7, 9, 9 }, { 8, 8, 8 } }) do
			local spec = { min = { 0, 5, 0 }, size = size, generators = gens }
			local corner_ok = pcall(S.region, spec)
			T.eq(corner_ok, full_ok(spec), table.concat(gens, ";") .. " " .. table.concat(size, "x"))
		end
	end
end)

T.run("describe_op periodic coset test classifies p4g mirrors and glides exactly", function()
	-- Weave Tiles (p4g) world-axis op #5: crystal y+1/2,x+1/2,z -> world 0,0,1,0,1,0,1,0,0|6,0,6.
	local r = S.region({
		min = { 0, 1, 0 }, cell = { 6, 1, 6 }, counts = { 2, 1, 2 },
		generators = { "-y,x,z", "-x+1/2,y+1/2,z" },
	})
	local mirrors, glides, op5_desc = 0, 0, nil
	for _, o in ipairs(r.group.ops) do
		local d = S.describe_op(o, r.group.periods)
		if S.key(o) == "0,0,1,0,1,0,1,0,0|6,0,6" then op5_desc = d end
		if S.kind(o) == "m" then
			if d:find("^a glide:") then glides = glides + 1
			elseif d:find("^a reflection in ") then mirrors = mirrors + 1 end
		end
	end
	T.eq(op5_desc, "a reflection in a diagonal plane", "p4g op #5 is a diagonal mirror, not a glide")
	T.eq(mirrors, 2, "p4g has exactly 2 mirrors")
	T.eq(glides, 2, "p4g has exactly 2 glides")

	-- A genuine diagonal glide (-y+1/2,-x,z -> crystal shift along x-y) still classifies as a glide.
	local diag_glide = S.conjugate(S.parse("-y+1/2,-x,z", { 12, 12, 2 }), S.CRYSTAL_TO_WORLD)
	T.ok(S.describe_op(diag_glide, { 12, 2, 12 }):find("^a glide:") ~= nil, "genuine diagonal glide")

	-- A pure 3-fold rotation shifted off the origin (z+1/2,x+1/2,y has t1+t2+t3 = P ≡ 0 mod P) is not a screw.
	local shifted_3 = S.conjugate(S.parse("z+1/2,x+1/2,y", { 12, 12, 12 }), S.CRYSTAL_TO_WORLD)
	T.ok(not S.describe_op(shifted_3, { 12, 12, 12 }):find("^a screw:"), "shifted pure 3-fold is not a screw")
end)

T.run("has_intrinsic_translation classifies shifted hexagonal mirrors vs glides and screws exactly", function()
	-- Shifted hexagonal pure mirror (-x,-x+y+1/2,z fixes x=6 mod 12; sum=(0,12,0) in (I+W)L).
	local hex_mirror = S.parse("-x,-x+y+1/2,z", { 12, 12, 2 })
	T.eq(S.describe_op(hex_mirror, { 12, 12, 2 }), "a reflection in a diagonal plane",
		"shifted hexagonal mirror is a reflection, not a glide")

	-- Genuine hexagonal c-glide along z in the same mirror plane.
	local hex_c_glide = S.parse("-x,-x+y,z+1/2", { 12, 12, 2 })
	T.ok(S.describe_op(hex_c_glide, { 12, 12, 2 }):find("^a glide:") ~= nil,
		"genuine hexagonal c-glide classifies as a glide")

	-- Quarter-cell shift along y fixes no point mod 12 (sum=(0,6,0) not in (I+W)L = 12*Z).
	local hex_q_glide = S.parse("-x,-x+y+1/4,z", { 12, 12, 2 })
	T.ok(S.describe_op(hex_q_glide, { 12, 12, 2 }):find("^a glide:") ~= nil,
		"non-lattice hexagonal mirror shift classifies as a glide")

	-- Shifted pure 6-fold rotation vs genuine 6_1 screw axis.
	local hex_rot = S.parse("x-y+1/2,x,z", { 12, 12, 12 })
	T.ok(not S.describe_op(hex_rot, { 12, 12, 12 }):find("^a screw:"),
		"shifted pure hexagonal 6-fold is not a screw")
	local hex_screw = S.parse("x-y,x,z+1/6", { 12, 12, 12 })
	T.ok(S.describe_op(hex_screw, { 12, 12, 12 }):find("^a screw:") ~= nil,
		"hexagonal 6_1 screw classifies as a screw")
end)

T.run("lattice-metric invariance: square plane groups and periodic regions reject unequal swapped cell axes", function()
	for _, sym in ipairs({ "p4", "p4m", "p4g" }) do
		T.fails(function() S.plane_group(sym, 6, 8) end)
		local g, e = S.plane_group(sym, 6, 6)
		T.eq(#g.ops, e.multiplicity, sym .. " equal square cell succeeds")
	end
	-- Rectangular/oblique plane groups still accept unequal cx ~= cy.
	for _, sym in ipairs({ "p1", "p2", "pm", "pg", "cm", "pmm", "pmg", "pgg", "cmm" }) do
		local g, e = S.plane_group(sym, 6, 8)
		T.eq(#g.ops, e.multiplicity, sym .. " rectangular cell succeeds")
	end
	-- Periodic regions with 4-fold or 3-fold axis-swapping generators reject unequal cell lengths.
	T.fails(function()
		S.region({ min = { 0, 1, 0 }, cell = { 6, 1, 8 }, counts = { 2, 1, 2 }, generators = { "-y,x,z" } })
	end)
	T.fails(function()
		S.region({ min = { 0, 1, 0 }, cell = { 6, 1, 8 }, counts = { 2, 1, 2 }, generators = { "-y,x,z", "-x+1/2,y+1/2,z" } })
	end)
	T.fails(function()
		S.region({ min = { 0, 1, 0 }, cell = { 6, 1, 10 }, counts = { 2, 1, 2 }, generators = { "-y,x,z", "-x+1/2,y+1/2,z" } })
	end)
	T.fails(function()
		S.region({ min = { 0, 1, 0 }, cell = { 6, 6, 8 }, counts = { 2, 2, 2 }, generators = { "z,x,y" } })
	end)
	-- Direct S.validate check catches manually constructed periodic region with non-invariant metric.
	local bad_r = S.region({ min = { 0, 1, 0 }, cell = { 6, 1, 6 }, counts = { 2, 1, 2 }, generators = { "-y,x,z" } })
	bad_r.cell = { 6, 1, 8 }
	T.fails(function() S.validate(bad_r) end)
end)

T.finish()
