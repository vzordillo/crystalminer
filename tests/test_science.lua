-- Checks the scientific claims the game's text makes, beyond group orders (see test_content.lua).
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local content = require("content")
local G = loadfile("mods/crystalminer/gate.lua")(S)
local T = require("testlib")

print("science claims")

T.run("the gate motif has no symmetry, so each display shows exactly one operation", function()
	local nodes = {}
	for _, m in ipairs(G.MOTIF) do nodes[(2 * m[1] + 1) .. "," .. (2 * m[2] + 1) .. "," .. (2 * m[3] + 1)] = "a" end
	T.eq(#S.detect(nodes).ops, 1, "motif symmetry")
	local expect = { A = "m", B = "2", C = "1", D = "-1" }
	for _, d in ipairs(G.displays(content.gate.at)) do
		-- Every grid operation (any translation) that maps the original onto the copy.
		local A, B = {}, {}
		for _, p in ipairs(d.original) do A[#A + 1] = { 2 * p.x + 1, 2 * p.y + 1, 2 * p.z + 1 } end
		for _, p in ipairs(d.copy) do B[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = true end
		local kinds = {}
		for _, o in ipairs(S.point_group("m-3m").group.ops) do
			for k in pairs(B) do
				local bx, by, bz = k:match("(-?%d+),(-?%d+),(-?%d+)")
				local w = S.apply(o, A[1])
				local t = { tonumber(bx) - w[1], tonumber(by) - w[2], tonumber(bz) - w[3] }
				local ok = true
				for _, p in ipairs(A) do
					local q = S.apply(o, p)
					if not B[(q[1] + t[1]) .. "," .. (q[2] + t[2]) .. "," .. (q[3] + t[3])] then ok = false break end
				end
				if ok then kinds[#kinds + 1] = S.kind(o) end
			end
		end
		T.eq(#kinds, 1, "display " .. d.letter .. " operations")
		T.eq(kinds[1], expect[d.letter], "display " .. d.letter)
	end
end)

T.run("gate displays read A to D from left to right, originals on the left", function()
	-- Players spawn facing south (-Z), so larger x is further left.
	local prev = math.huge
	for _, d in ipairs(G.displays(content.gate.at)) do
		T.ok(d.label.x < prev, "order")
		prev = d.label.x
		local omin, cmax = math.huge, -math.huge
		for _, p in ipairs(d.original) do omin = math.min(omin, p.x) end
		for _, p in ipairs(d.copy) do cmax = math.max(cmax, p.x) end
		T.ok(omin > cmax, "display " .. d.letter .. ": original east of copy")
	end
end)

T.run("exactly 12 of the 17 plane groups fit the block grid, with the right multiplicities", function()
	T.eq(#S.plane_catalog, 17)
	local fit = 0
	for _, e in ipairs(S.plane_catalog) do
		for _, cell in ipairs({ 4, 6, 8 }) do
			local g = S.plane_group(e.symbol, cell, cell)
			T.eq(#g.ops, e.multiplicity, e.symbol .. " multiplicity")
			T.eq(S.fits_grid(g), not e.hexagonal_basis, e.symbol .. " fits")
		end
		if not e.hexagonal_basis then fit = fit + 1 end
	end
	T.eq(fit, 12)
	-- Why the other 5 cannot: each has a 3-fold rotation, and no grid operation that keeps up
	-- pointing up has order 3 (they form 4/mmm, whose operations have orders 1, 2 and 4).
	for _, e in ipairs(S.plane_catalog) do
		if e.hexagonal_basis then T.ok(S.signature(S.plane_group(e.symbol))["3"], e.symbol .. " has a 3-fold rotation") end
	end
	for _, o in ipairs(S.point_group("m-3m").group.ops) do
		if o.w[9] == 1 then T.ok(S.kind(o) ~= "3", "vertical-preserving 3-fold") end
	end
end)

-- Points of the doubled grid of one cell (period P) fixed by an operation, modulo the lattice.
local function fixed_points(o, P)
	local out = {}
	for x = 0, P - 1 do
		for y = 0, P - 1 do
			if (o.w[1] * x + o.w[2] * y + o.t[1] - x) % P == 0 and (o.w[4] * x + o.w[5] * y + o.t[2] - y) % P == 0 then
				out[#out + 1] = x .. "," .. y
			end
		end
	end
	return out
end

local function elements(symbol)
	local g = S.plane_group(symbol, 6, 6)
	local mirrors, glides, fourfold = {}, 0, {}
	for _, o in ipairs(g.ops) do
		if S.kind(o) == "m" then
			local f = fixed_points(o, 12)
			if #f > 0 then mirrors[#mirrors + 1] = f else glides = glides + 1 end
		elseif S.kind(o) == "4" then
			for _, p in ipairs(fixed_points(o, 12)) do fourfold[#fourfold + 1] = p end
		end
	end
	return mirrors, glides, fourfold
end

T.run("pgg has glide lines and no mirror lines; p4 has neither", function()
	local m, g = elements("pgg")
	T.eq(#m, 0, "pgg mirrors")
	T.ok(g > 0, "pgg glides")
	m, g = elements("p4")
	T.eq(#m + g, 0, "p4 reflections")
end)

T.run("pmm has mirror lines that cross at 2-fold points", function()
	local m = elements("pmm")
	T.ok(#m >= 2, "two mirror directions")
	local g = S.plane_group("pmm", 6, 6)
	for _, o in ipairs(g.ops) do
		if S.kind(o) == "2" then
			for _, p in ipairs(fixed_points(o, 12)) do
				local on = 0
				for _, f in ipairs(m) do
					for _, q in ipairs(f) do if q == p then on = on + 1 break end end
				end
				T.eq(on, 2, "2-fold point " .. p .. " lies on both mirrors")
			end
		end
	end
end)

T.run("p4g has mirrors and glides, but no mirror passes through a 4-fold point", function()
	local m, g, four = elements("p4g")
	T.eq(#m, 2, "p4g has exactly 2 mirrors by fixed-point test")
	T.eq(g, 2, "p4g has exactly 2 glides by fixed-point test")
	T.ok(#four > 0)
	for _, p in ipairs(four) do
		for _, f in ipairs(m) do
			for _, q in ipairs(f) do T.ok(q ~= p, "4-fold point " .. p .. " on a mirror") end
		end
	end
	-- S.describe_op agrees with the fixed-point classification on all 17 plane groups (including p4g op #5).
	local EXPECT_MG = {
		p1 = { 0, 0 }, p2 = { 0, 0 }, pm = { 1, 0 }, pg = { 0, 1 }, cm = { 1, 1 },
		pmm = { 2, 0 }, pmg = { 1, 1 }, pgg = { 0, 2 }, cmm = { 2, 2 },
		p4 = { 0, 0 }, p4m = { 4, 0 }, p4g = { 2, 2 },
		p3 = { 0, 0 }, p3m1 = { 3, 0 }, p31m = { 3, 0 }, p6 = { 0, 0 }, p6m = { 6, 0 },
	}
	for _, e in ipairs(S.plane_catalog) do
		local pg = S.plane_group(e.symbol, 6, 6)
		local dm, dg = 0, 0
		for _, o in ipairs(pg.ops) do
			if S.kind(o) == "m" then
				local desc = S.describe_op(o, pg.periods)
				if desc:find("^a glide:") then dg = dg + 1
				elseif desc:find("^a reflection in ") then dm = dm + 1 end
			end
		end
		T.eq(dm, EXPECT_MG[e.symbol][1], e.symbol .. " describe_op mirrors")
		T.eq(dg, EXPECT_MG[e.symbol][2], e.symbol .. " describe_op glides")
	end
	-- Specifically verify Weave Tiles (p4g) op #5 (y+1/2, x+1/2, z) describes as a diagonal mirror.
	local weave = S.region({
		min = { 0, 1, 0 }, cell = { 6, 1, 6 }, counts = { 2, 1, 2 },
		generators = { "-y,x,z", "-x+1/2,y+1/2,z" },
	})
	local found_op5 = false
	for _, o in ipairs(weave.group.ops) do
		if S.key(o) == "0,0,1,0,1,0,1,0,0|6,0,6" then
			found_op5 = true
			T.eq(S.describe_op(o, weave.group.periods), "a reflection in a diagonal plane",
				"Weave Tiles p4g op #5 describes as diagonal mirror")
		end
	end
	T.ok(found_op5, "Weave Tiles p4g contains op #5")
end)

T.run("screw and glide facts in the text: 4_1 four times is one cell, its mirror image is 4_3, a glide twice is a cell", function()
	local cell = { 16, 16, 16 }
	local s41 = S.parse("-y,x,z+1/4", cell)
	local p = S.IDENTITY
	for _ = 1, 4 do p = S.compose(s41, p) end
	T.eq(S.key(p), S.key(S.op({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, { 0, 0, 16 })), "(4_1)^4 = one cell up")
	-- Mirror image: conjugate by a reflection; the result is a quarter turn the other way with the same rise (4_3 = 4_1^3 mod lattice).
	local m = S.parse("-x,y,z")
	local mirrored = S.compose(S.compose(m, s41), m)
	local s43 = S.parse("y,-x,z+1/4", cell)
	T.eq(S.key(mirrored), S.key(s43), "mirror image of 4_1 is y,-x,z+1/4")
	local s41_cubed = S.modulo(S.compose(s41, S.compose(s41, s41)), cell)
	T.ok(S.key(S.modulo(s43, cell)) ~= S.key(S.modulo(s41, cell)), "4_3 differs from 4_1")
	T.eq(S.linear(s43).w[2], S.linear(s41_cubed).w[2], "same turn sense as (4_1)^3")
	-- A glide twice is a whole-cell translation along the plane.
	local g = S.parse("x+1/2,-y,z", cell)
	T.eq(S.key(S.compose(g, g)), S.key(S.op({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, { 16, 0, 0 })))
	-- Screws and glides have a non-zero intrinsic translation; a plain rotation does not.
	local sum = S.intrinsic(s41)
	T.ok(sum[3] ~= 0, "4_1 intrinsic")
	sum = S.intrinsic(S.parse("-x,-y,z"))
	T.ok(sum[1] == 0 and sum[2] == 0 and sum[3] == 0, "2-fold has none")
end)

T.run("-3 contains a 3-fold axis and an inversion centre; -4 contains neither 4 nor -1", function()
	local g = S.point_group("-3").group
	T.eq(#g.ops, 6)
	T.ok(S.signature(g)["3"] == 2 and S.signature(g)["-1"] == 1)
	local m4 = S.signature(S.point_group("-4").group)
	T.ok(not m4["4"] and not m4["-1"])
end)

T.run("a shape matches its mirror image exactly when it has an improper symmetry", function()
	local function has_improper(nodes)
		for _, o in ipairs(S.detect(nodes).ops) do if S.det(o) < 0 then return true end end
		return false
	end
	local L_shape = {}
	for _, m in ipairs(G.MOTIF) do L_shape[(2 * m[1] + 1) .. "," .. (2 * m[2] + 1) .. "," .. (2 * m[3] + 1)] = "a" end
	T.ok(not has_improper(L_shape), "the chiral motif")
	T.ok(has_improper({ ["1,1,1"] = "a", ["3,1,1"] = "a", ["1,3,1"] = "a" }), "a flat L is achiral (it lies in a mirror plane)")
	-- An 8-block -4 (S_4) shape is achiral despite having neither a mirror plane nor an inversion centre:
	-- orbit of (1,0,1) and (2,1,1) under -4 = (y,-x,-z) in doubled coords about (0,0,0).
	local s4 = {}
	for _, p in ipairs({
		{ 1, 0, 1 }, { 0, -1, -1 }, { -1, 0, 1 }, { 0, 1, -1 },
		{ 2, 1, 1 }, { 1, -2, -1 }, { -2, -1, 1 }, { -1, 2, -1 },
	}) do
		s4[(2 * p[1] + 1) .. "," .. (2 * p[2] + 1) .. "," .. (2 * p[3] + 1)] = "a"
	end
	local g4, e4 = S.detect(s4)
	T.eq(e4.symbol, "-4", "8-block S_4 shape has exact symmetry -4")
	T.ok(not S.signature(g4)["m"] and not S.signature(g4)["-1"], "-4 shape has no mirror and no inversion")
	T.ok(has_improper(s4), "-4 shape is still achiral via improper rotoinversion")
end)

T.run("stereogram projects all 32 point groups cleanly, including all 7 hexagonal groups", function()
	local P = require("stereo")
	for _, e in ipairs(S.catalog) do
		local ms = P.marks(S, e.group.ops)
		local pts, axes, rim = 0, {}, false
		for _, m in ipairs(ms) do
			T.ok(m.u * m.u + m.v * m.v <= 1.0001, e.symbol .. " mark inside unit disc")
			if m.kind == "above" or m.kind == "below" then pts = pts + 1
			elseif m.kind == "axis" then axes[#axes + 1] = m
			elseif m.kind == "rim" then rim = true end
		end
		T.eq(pts, #e.group.ops, e.symbol .. " general point count")
		local tex = P.texture(ms, 128)
		T.ok(not tex:find("nan", 1, true), e.symbol .. " texture has no NaN")
		if e.symbol == "-62m" then
			T.ok(rim, "-62m has horizontal mirror rim")
			-- Central -6 plus 3 horizontal 2-fold axes (6 rim poles at 0, 60, 120, 180, 240, 300 deg).
			local n_m6, n_2 = 0, 0
			for _, a in ipairs(axes) do
				if a.symbol == "m6" then n_m6 = n_m6 + 1
				elseif a.symbol == "2" then n_2 = n_2 + 1 end
			end
			T.eq(n_m6, 1, "-62m central -6 pole")
			T.eq(n_2, 6, "-62m 6 equatorial 2-fold poles")
		elseif e.symbol == "6mm" or e.symbol == "6/mmm" then
			local has_6 = false
			for _, a in ipairs(axes) do if a.symbol == "6" then has_6 = true end end
			T.ok(has_6, e.symbol .. " has 6-fold pole")
		end
	end
end)

local function png_size(path)
	local f = assert(io.open(path, "rb"))
	local hdr = f:read(24)
	f:close()
	assert(#hdr == 24 and hdr:sub(1, 8) == "\137PNG\r\n\26\n", "valid PNG: " .. path)
	local function u32(s, i)
		local b1, b2, b3, b4 = s:byte(i, i + 3)
		return ((b1 * 256 + b2) * 256 + b3) * 256 + b4
	end
	return u32(hdr, 17), u32(hdr, 21)
end

T.run("stereogram preserves lower-hemisphere rings under coincident upper poles in all 10 horizontal-mirror groups", function()
	local P = require("stereo")
	local wa, ha = png_size("mods/crystalminer/textures/crystalminer_st_above.png")
	local wb, hb = png_size("mods/crystalminer/textures/crystalminer_st_below.png")
	T.eq(wa, ha, "st_above is square")
	T.eq(wb, hb, "st_below is square")
	T.ok(wb >= wa + 6, string.format("st_below (%d px) must cleanly enclose st_above (%d px) with concentric gap", wb, wa))

	-- Independently identify all horizontal-mirror point groups from S.catalog (m with normal along +/-z).
	local expected_offset = (wb - wa) / 2
	local hm_count = 0
	for _, e in ipairs(S.catalog) do
		local has_hm = false
		for _, o in ipairs(e.group.ops) do
			if S.kind(o) == "m" then
				local n = S.fixed_direction(o, -1)
				if n and n[1] == 0 and n[2] == 0 and n[3] ~= 0 then has_hm = true; break end
			end
		end
		if has_hm then
			hm_count = hm_count + 1
			local ms = P.marks(S, e.group.ops)
			local tex = P.texture(ms, 128)
			local last_below_idx, first_above_idx = 0, math.huge
			local below_centers, above_centers = {}, {}
			local idx = 0
			for xs, ys, name in tex:gmatch(":(%-?%d+),(%-?%d+)=(crystalminer_st_[%w_]+%.png)") do
				idx = idx + 1
				local x, y = tonumber(xs), tonumber(ys)
				if name == "crystalminer_st_below.png" then
					last_below_idx = idx
					below_centers[(x + wb / 2) .. "," .. (y + hb / 2)] = { x = x, y = y }
				elseif name == "crystalminer_st_above.png" then
					if idx < first_above_idx then first_above_idx = idx end
					above_centers[(x + wa / 2) .. "," .. (y + ha / 2)] = { x = x, y = y }
				end
			end
			T.ok(last_below_idx > 0 and last_below_idx < first_above_idx,
				e.symbol .. " draws all st_below rings strictly before st_above dots")
			local pairs_checked = 0
			for key, ap in pairs(above_centers) do
				local bp = below_centers[key]
				T.ok(bp ~= nil, e.symbol .. " coincident lower ring centered with upper dot at " .. key)
				T.eq(ap.x - bp.x, expected_offset, e.symbol .. " concentric x offset")
				T.eq(ap.y - bp.y, expected_offset, e.symbol .. " concentric y offset")
				pairs_checked = pairs_checked + 1
			end
			T.eq(pairs_checked, #e.group.ops / 2, e.symbol .. " exact coincident pole pair count")
		end
	end
	T.eq(hm_count, 10, "exactly 10 crystallographic point groups have a horizontal mirror plane")
end)

-- Stdlib-only PNG RGBA alpha decoder (works anywhere python3 exists; zero third-party deps).
local function decode_png_alpha(path)
	local py = [[python3 -c '
import struct, sys, zlib
data = open(sys.argv[1], "rb").read()
assert data[:8] == b"\x89PNG\r\n\x1a\n"
pos, idat = 8, bytearray()
w = h = 0
while pos < len(data):
    ln, kind = struct.unpack(">I4s", data[pos:pos+8])
    chunk = data[pos+8:pos+8+ln]
    pos += 12 + ln
    if kind == b"IHDR":
        w, h, bd, ct = struct.unpack(">IIBB", chunk[:10])
        assert bd == 8 and ct == 6
    elif kind == b"IDAT":
        idat.extend(chunk)
raw = zlib.decompress(bytes(idat))
stride = 1 + 4 * w
for y in range(h):
    assert raw[y * stride] == 0
    row = "".join("#" if raw[y * stride + 1 + 4 * x + 3] > 0 else "." for x in range(w))
    print(row)
' ]] .. string.format("%q", path)
	local p = assert(io.popen(py, "r"))
	local rows = {}
	for line in p:lines() do
		if #line > 0 then rows[#rows + 1] = line end
	end
	p:close()
	return rows
end

T.run("ITVolA -4 and -6 rotoinversion icons use open outer polygon enclosing filled inner symbol", function()
	local function alpha_at(rows, x, y)
		return rows[y + 1]:sub(x + 1, x + 1) == "#"
	end
	-- 16x16 3D marker icons (sym_-4, sym_-6): open frame + transparent interior moat + filled center.
	local sym4 = decode_png_alpha("mods/crystalminer/textures/crystalminer_sym_-4.png")
	T.eq(#sym4, 16, "sym_-4 height 16")
	T.ok(alpha_at(sym4, 7, 7) and alpha_at(sym4, 8, 8), "sym_-4 center filled (2-fold lens)")
	T.ok(not alpha_at(sym4, 7, 4) and not alpha_at(sym4, 7, 11), "sym_-4 interior above/below lens is open")
	T.ok(alpha_at(sym4, 7, 1) and alpha_at(sym4, 1, 7) and alpha_at(sym4, 14, 7), "sym_-4 outer square border opaque")

	local sym6 = decode_png_alpha("mods/crystalminer/textures/crystalminer_sym_-6.png")
	T.eq(#sym6, 16, "sym_-6 height 16")
	T.ok(alpha_at(sym6, 7, 7) and alpha_at(sym6, 8, 8), "sym_-6 center filled (3-fold triangle)")
	T.ok(not alpha_at(sym6, 7, 3) and not alpha_at(sym6, 7, 11), "sym_-6 interior above/below triangle is open")
	T.ok(alpha_at(sym6, 7, 1) and alpha_at(sym6, 7, 14), "sym_-6 outer hexagon border opaque")

	-- 13x13 stereogram icons (st_m4, st_m6): same ITVolA polarity (open outer, filled inner).
	local stm4 = decode_png_alpha("mods/crystalminer/textures/crystalminer_st_m4.png")
	T.eq(#stm4, 13, "st_m4 height 13")
	T.ok(alpha_at(stm4, 6, 6), "st_m4 center filled (2-fold lens)")
	T.ok(not alpha_at(stm4, 6, 3) and not alpha_at(stm4, 6, 9), "st_m4 interior above/below lens is open")
	T.ok(alpha_at(stm4, 6, 1) and alpha_at(stm4, 1, 6) and alpha_at(stm4, 11, 6), "st_m4 outer square border opaque")

	local stm6 = decode_png_alpha("mods/crystalminer/textures/crystalminer_st_m6.png")
	T.eq(#stm6, 13, "st_m6 height 13")
	T.ok(alpha_at(stm6, 6, 6), "st_m6 center filled (3-fold triangle)")
	T.ok(not alpha_at(stm6, 6, 2) and not alpha_at(stm6, 6, 9), "st_m6 interior above/below triangle is open")
	T.ok(alpha_at(stm6, 6, 1) and alpha_at(stm6, 6, 11), "st_m6 outer hexagon border opaque")

	-- docs/reference/science.md reflects ITVolA open outer / filled inner convention.
	local f = assert(io.open("docs/reference/science.md", "rb"))
	local md = f:read("*a")
	f:close()
	T.ok(md:find("inscribed lens cutout", 1, true) == nil, "science.md no longer describes inverted lens cutout")
	T.ok(md:find("open", 1, true) ~= nil and md:find("filled", 1, true) ~= nil, "science.md describes open outer / filled inner ITVolA symbols")
end)

T.run("ITVolA hexagonal plane groups p3m1 vs p31m distinguish <100> vs <210> mirrors", function()
	local function m_normals(sym)
		local g = S.plane_group(sym)
		local out = {}
		for _, o in ipairs(g.ops) do
			if S.kind(o) == "m" then
				local v = S.fixed_dir(o, -1)
				out[v[1] .. "," .. v[2] .. "," .. v[3]] = true
			end
		end
		return out
	end
	local a = m_normals("p3m1")
	T.ok(a["1,0,0"] and a["0,1,0"] and a["1,1,0"], "p3m1 mirrors normal to <100>")
	local b = m_normals("p31m")
	T.ok(b["1,-1,0"] and b["2,1,0"] and b["1,2,0"], "p31m mirrors normal to <210>")
end)

T.run("turns are named with the right sense: the Fourfold Tower's generator turns east to north", function()
	local o = S.conjugate(S.parse("-y,x,z"), S.CRYSTAL_TO_WORLD)
	local v = S.apply_linear(o, { 1, 0, 0 })
	T.ok(v[1] == 0 and v[2] == 0 and v[3] == 1, "east goes to north")
	-- Seen from above with north up and east to the right, east to north is anticlockwise.
	T.eq(S.describe_op(o), "a quarter turn (90 degrees, anticlockwise seen from above) about the vertical axis")
	local o3 = S.compose(o, S.compose(o, o))
	T.eq(S.describe_op(o3), "three quarters of a turn (270 degrees, anticlockwise seen from above) about the vertical axis")
	T.eq(S.describe_op(S.parse("-x,-y,-z")), "an inversion through the centre")
end)

T.run("stereogram mirror great circles keep both +a and -a rim endpoints across all 14 mirror groups", function()
	local P = require("stereo")
	local SQRT3 = math.sqrt(3)
	local function to_cart(v, is_hex)
		if not is_hex then return v end
		return { v[1] - 0.5 * v[2], (SQRT3 / 2) * v[2], v[3] }
	end
	local function unit(v)
		local l = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2)
		return { v[1] / l, v[2] / l, v[3] / l }
	end
	local checked_groups = 0
	for _, e in ipairs(S.catalog) do
		local non_horiz_mirrors = {}
		for _, o in ipairs(e.group.ops) do
			if S.kind(o) == "m" then
				local n = unit(to_cart(S.fixed_direction(o, -1), e.hexagonal_basis))
				if math.abs(n[3]) <= 0.999 then
					non_horiz_mirrors[#non_horiz_mirrors + 1] = n
				end
			end
		end
		if #non_horiz_mirrors > 0 then
			checked_groups = checked_groups + 1
			local ms = P.marks(S, e.group.ops)
			local mirror_marks = {}
			for _, m in ipairs(ms) do
				if m.kind == "mirror" then mirror_marks[#mirror_marks + 1] = m end
			end
			if e.symbol == "m" then
				T.eq(#mirror_marks, 31, "single mirror plane emits 31 marks (0..180 step 6 inclusive)")
			end
			for _, n in ipairs(non_horiz_mirrors) do
				local a = unit({ n[2], -n[1], 0 })
				local has_pos, has_neg = false, false
				for _, m in ipairs(mirror_marks) do
					if math.abs(m.u - a[1]) < 1e-4 and math.abs(m.v - a[2]) < 1e-4 then has_pos = true end
					if math.abs(m.u + a[1]) < 1e-4 and math.abs(m.v + a[2]) < 1e-4 then has_neg = true end
				end
				T.ok(has_pos and has_neg, e.symbol .. " mirror plane retains both +a and -a rim endpoints")
			end
		end
	end
	T.eq(checked_groups, 14, "all 14 vertical/inclined mirror point groups checked")
end)

T.run("periodic E.dots markers match ITVolA element classification across all 7 non-P1 periodic worlds", function()
	local L = require("lessons")
	local E = assert(loadfile("mods/crystalminer/elements.lua"))(S)
	local non_p1 = 0
	for _, a in ipairs(content.regions) do
		if a.periodic and a.symbol ~= "P1" then
			non_p1 = non_p1 + 1
			local r = S.region(L.region_spec(a))
			local dots = E.dots(r)
			local has_rot_op, has_ref_op = false, false
			for _, o in ipairs(r.group.ops) do
				local k = S.kind(o)
				if k == "2" or k == "3" or k == "4" or k == "6" then has_rot_op = true
				elseif k == "m" then has_ref_op = true end
			end
			local axes, mirrors = 0, 0
			for _, d in ipairs(dots) do
				if d.kind == "axes" then axes = axes + 1
				elseif d.kind == "mirrors" then mirrors = mirrors + 1 end
			end
			T.eq(axes > 0, has_rot_op, a.id .. " axes match rotational/screw operations")
			T.eq(mirrors > 0, has_ref_op, a.id .. " mirrors/glides match reflection/glide operations")
		end
	end
	T.eq(non_p1, 7, "all 7 non-P1 periodic worlds verified")
end)

T.finish()
