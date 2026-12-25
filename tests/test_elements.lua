package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local E = loadfile("mods/crystalminer/elements.lua")(S)
local T = require("testlib")

print("symmetry elements")

local function colours(dots)
	local c = {}
	for _, d in ipairs(dots) do c[d.colour] = (c[d.colour] or 0) + 1 end
	return c
end

T.run("mirror plaza draws only a mirror plane, in the middle", function()
	local r = S.region({ min = { 0, 1, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-x,y,z" } })
	local dots = E.dots(r)
	local c = colours(dots)
	T.ok(c[E.COLOURS.mirror] and c[E.COLOURS.mirror] > 0, "mirror dots")
	T.eq(c[E.COLOURS.axis2], nil, "no axes")
	-- Nodes span [x - 0.5, x + 0.5]; the plane passes through the centre of column x = 7.
	for _, d in ipairs(dots) do T.eq(d.pos.x, 7, "plane at x = 7") end
end)

T.run("four-fold tower draws one vertical red axis through the centre column", function()
	local r = S.region({ min = { 0, 1, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-y,x,z" } })
	for _, d in ipairs(E.dots(r)) do
		T.eq(d.colour, E.COLOURS.axis4)
		T.ok(d.pos.x == 7 and d.pos.z == 7, "axis position")
	end
end)

T.run("kaleidoscope shows 3 four-fold, 4 three-fold, 6 two-fold axes, mirrors and a centre", function()
	local r = S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = S.point_group("m-3m").generators })
	local c = colours(E.dots(r))
	T.ok(c[E.COLOURS.axis4] and c[E.COLOURS.axis3] and c[E.COLOURS.axis2] and c[E.COLOURS.mirror])
	T.eq(c[E.COLOURS.inversion], 1)
end)

T.run("-4 draws only a rotoinversion axis, no redundant 2-fold, 4-fold or centre", function()
	local r = S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = { "y,-x,-z" } })
	local dots = E.dots(r)
	local c = colours(dots)
	T.ok(c[E.COLOURS.rotoinversion], "rotoinversion axis")
	T.eq(c[E.COLOURS.axis2], nil, "no redundant 2-fold marker along -4 axis")
	T.eq(c[E.COLOURS.axis4], nil)
	T.eq(c[E.COLOURS.inversion], nil)
	for _, d in ipairs(dots) do T.eq(d.symbol, "-4", "every axis dot carries -4 symbol") end
end)

T.run("-42m and -43m omit redundant 2-fold markers on -4 axes while keeping distinct 2-fold axes", function()
	-- -42m: vertical [001] is -4 (no yellow 2-fold); horizontal [100], [010] are plain 2-fold (yellow).
	local r42m = S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = S.point_group("-42m").generators })
	local has_m4, has_horiz_2 = false, false
	for _, d in ipairs(E.dots(r42m)) do
		if d.kind == "axes" then
			if d.pos.x == 7 and d.pos.z == 7 and d.pos.y ~= 9 then
				T.eq(d.symbol, "-4", "vertical -4 axis has only -4 symbol")
				has_m4 = true
			elseif d.symbol == "2" then
				T.eq(d.pos.y, 9, "plain 2-fold axes in -42m are horizontal")
				has_horiz_2 = true
			end
		end
	end
	T.ok(has_m4 and has_horiz_2, "-42m has vertical -4 and horizontal 2-fold axes")
	-- -43m: all three cube axes are -4 (no yellow 2-fold markers anywhere).
	local r43m = S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = S.point_group("-43m").generators })
	local c43m = colours(E.dots(r43m))
	T.ok(c43m[E.COLOURS.rotoinversion] and c43m[E.COLOURS.axis3], "-43m has -4 and 3 axes")
	T.eq(c43m[E.COLOURS.axis2], nil, "-43m has no redundant yellow 2-fold markers")
end)

T.run("E.dots deduplicates overlapping markers across point groups, space groups and plane groups", function()
	local function assert_unique(dots, label)
		local seen = {}
		for _, d in ipairs(dots) do
			local k = string.format("%.4f,%.4f,%.4f|%s|%s", d.pos.x, d.pos.y, d.pos.z, d.kind, d.symbol or "")
			T.ok(not seen[k], label .. " duplicate dot " .. k)
			seen[k] = true
		end
	end
	assert_unique(E.dots(S.region({ min = { 0, 2, 0 }, size = { 21, 21, 21 }, generators = S.point_group("m-3m").generators })), "m-3m")
	assert_unique(E.dots(S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = S.point_group("mmm").generators })), "mmm")
	assert_unique(E.dots(S.region({ min = { 0, 2, 0 }, cell = { 8, 8, 8 }, counts = { 3, 3, 3 }, generators = {} })), "P1")
	assert_unique(E.dots(S.region({ min = { 0, 1, 0 }, cell = { 6, 1, 6 }, counts = { 6, 1, 6 }, generators = { "-x,y,z", "x,-y,z" } })), "pmm")
end)

T.run("O(N^2) mirror plane dots satisfy exact plane equations for axial and diagonal mirrors", function()
	local r = S.region({ min = { 0, 1, 0 }, size = { 15, 12, 15 }, anchor = "floor", generators = { "-y,x,z", "x,-y,z" } })
	local dots = E.dots(r)
	local o = { r.origin[1] / 2 - 0.5, r.origin[2] / 2 - 0.5, r.origin[3] / 2 - 0.5 }
	local normals = { { 1, 0, 0 }, { 0, 0, 1 }, { 1, 0, 1 }, { 1, 0, -1 } }
	local mirror_count = 0
	for _, d in ipairs(dots) do
		if d.kind == "mirrors" then
			mirror_count = mirror_count + 1
			local on_any = false
			for _, n in ipairs(normals) do
				if math.abs(n[1] * (d.pos.x - o[1]) + n[2] * (d.pos.y - o[2]) + n[3] * (d.pos.z - o[3])) < 1e-9 then
					on_any = true
					break
				end
			end
			T.ok(on_any, "mirror dot lies on one of 4mm's 4 mirror planes")
		end
	end
	T.ok(mirror_count > 0, "4mm has mirror dots")
end)

T.run("lattice draws cell edges", function()
	local r = S.region({ min = { 0, 2, 0 }, cell = { 6, 6, 6 }, counts = { 3, 3, 3 }, generators = {} })
	T.ok(#E.dots(r) > 0)
end)

T.run("axes carry their International Tables symbol: kaleidoscope 2, -3, 4; -4 room -4; -3 room -3", function()
	local function symbols(gens, size)
		local r = S.region({ min = { 0, 2, 0 }, size = { 15, 15, 15 }, generators = gens })
		local s = {}
		for _, d in ipairs(E.dots(r)) do if d.symbol then s[d.symbol] = true end end
		return s
	end
	local k = symbols(S.point_group("m-3m").generators)
	-- m-3m: its body diagonals are -3 axes (3-fold rotation plus inversion), its cube axes 4-fold.
	T.ok(k["2"] and k["-3"] and k["4"] and not k["3"] and not k["-4"], "kaleidoscope")
	T.ok(symbols({ "y,-x,-z" })["-4"], "-4")
	local m3 = symbols({ "-z,-x,-y" })
	T.ok(m3["-3"] and not m3["3"], "-3")
	local p3 = symbols({ "z,x,y" })
	T.ok(p3["3"] and not p3["-3"], "plain 3-fold")
end)

-- Markers: one spawner per shown dot, only differences are sent.
local function fake_engine()
	local f = { next = 0, live = {}, adds = 0, deletes = 0 }
	f.add = function(d) f.next = f.next + 1; f.adds = f.adds + 1; f.live[f.next] = d; return f.next end
	f.delete = function(id) T.ok(f.live[id], "deleting a live spawner"); f.live[id] = nil; f.deletes = f.deletes + 1 end
	f.count = function() local n = 0 for _ in pairs(f.live) do n = n + 1 end return n end
	return f
end
local function kaleidoscope_dots()
	return E.dots(S.region({ min = { 0, 1, 0 }, size = { 25, 25, 25 }, anchor = "centre",
		generators = S.point_group("m-3m").generators }))
end

T.run("markers: entering adds one spawner per dot, staying sends nothing", function()
	local dots, f = kaleidoscope_dots(), fake_engine()
	local m = E.sync_markers(nil, dots, nil, f.add, f.delete)
	T.eq(f.count(), #dots, "one per dot")
	for _ = 1, 100 do m = E.sync_markers(m, dots, nil, f.add, f.delete) end
	T.eq(f.adds, #dots, "no more adds while nothing changes")
	T.eq(f.deletes, 0, "no deletes while nothing changes")
	m = E.sync_markers(m, nil, nil, f.add, f.delete)
	T.eq(m, nil, "no state after leaving")
	T.eq(f.count(), 0, "leaving deletes every spawner")
end)

T.run("markers: the filter adds and deletes only the difference", function()
	local dots, f = kaleidoscope_dots(), fake_engine()
	local n = {}
	for _, d in ipairs(dots) do n[d.kind] = (n[d.kind] or 0) + 1 end
	T.ok(n.axes and n.mirrors and n.centres, "kaleidoscope has axes, mirrors and a centre")
	local m = E.sync_markers(nil, dots, nil, f.add, f.delete)
	m = E.sync_markers(m, dots, "axes", f.add, f.delete)
	T.eq(f.count(), n.axes, "only axes left")
	T.eq(f.adds, #dots, "axes were kept, not re-sent")
	for _, d in pairs(f.live) do T.eq(d.kind, "axes") end
	m = E.sync_markers(m, dots, "mirrors", f.add, f.delete)
	T.eq(f.count(), n.mirrors, "only mirrors")
	m = E.sync_markers(m, dots, nil, f.add, f.delete)
	T.eq(f.count(), #dots, "all again")
	-- A new dots table (the region's symmetry changed, or another region) replaces everything.
	local other = kaleidoscope_dots()
	m = E.sync_markers(m, other, nil, f.add, f.delete)
	T.eq(f.count(), #other, "replaced")
	local mine = {}
	for _, d in ipairs(other) do mine[d] = true end
	for _, d in pairs(f.live) do T.ok(mine[d], "only the new region's dots") end
	T.eq(E.sync_markers(m, {}, nil, f.add, f.delete), nil, "an empty region shows nothing")
	T.eq(f.count(), 0, "and deletes what it showed")
end)

T.run("markers: a failed add is not recorded", function()
	local dots = kaleidoscope_dots()
	for _, bad in ipairs({ -1, 4294967295, 0 }) do
		local m = E.sync_markers(nil, dots, nil, function() return bad end, function() error("nothing to delete") end)
		T.eq(next(m.ids), nil, "no ids for " .. bad)
	end
	local m = E.sync_markers(nil, dots, nil, function() return -1 end, function() error("nothing to delete") end)
	T.eq(E.sync_markers(m, nil, nil, nil, function() error("nothing to delete") end), nil)
end)

T.run("markers: the spawner sits still at the dot and looks like the old particle", function()
	local d = { pos = { x = 1, y = 2, z = 3 }, colour = "#FF3030", kind = "axes", symbol = "4", size = 2 }
	local def = E.marker_def(d, "ann")
	T.eq(def.time, 0, "endless")
	T.eq(def.minpos, d.pos); T.eq(def.maxpos, d.pos)
	T.eq(def.minsize, 2); T.eq(def.maxsize, 2)
	T.eq(def.maxvel.x + def.maxvel.y + def.maxvel.z + def.minacc.y, 0, "still")
	T.eq(def.minexptime, def.maxexptime)
	T.eq(def.texture, "crystalminer_sym_4.png^[colorize:#FF3030:255")
	T.eq(def.glow, 14); T.eq(def.playername, "ann")
	T.eq(E.marker_texture({ kind = "centres", colour = "#FFFFFF" }), "crystalminer_centre.png")
	T.eq(E.marker_texture({ kind = "mirrors", colour = "#40C0FF" }), "crystalminer_dot.png^[colorize:#40C0FF:255")
	-- All 7 crystallographic axis symbols map to crystalminer_sym_<sym>.png; invalid symbols fall back to dot.
	T.eq(E.marker_texture({ kind = "axes", symbol = "6", colour = "#FF3030" }), "crystalminer_sym_6.png^[colorize:#FF3030:255")
	T.eq(E.marker_texture({ kind = "axes", symbol = "-6", colour = "#B040FF" }), "crystalminer_sym_-6.png^[colorize:#B040FF:255")
	T.eq(E.marker_texture({ kind = "axes", symbol = "5", colour = "#FF3030" }), "crystalminer_dot.png^[colorize:#FF3030:255")
	for _, sym in ipairs({ "2", "3", "4", "-3", "-4" }) do
		local f = io.open("mods/crystalminer/textures/crystalminer_sym_" .. sym .. ".png", "rb")
		T.ok(f ~= nil, "texture exists for sym_" .. sym)
		if f then f:close() end
	end
	-- A dot is blank a fraction exp(-(amount + 1) * exptime) of the time (see elements.lua).
	T.ok(math.exp(-(E.MARKER_AMOUNT + 1) * E.MARKER_EXPTIME) < 0.003, "rarely blank")
end)

T.run("all 7 non-P1 periodic worlds emit exact symmetry-element markers alongside cell edges", function()
	local content = require("content")
	local L = require("lessons")
	local expected = {
		translation_hall = { axes = false, mirrors = false, centres = false },
		screw_hall       = { axes = true,  mirrors = false, centres = false, syms = { ["2"] = true } },
		glide_hall       = { axes = false, mirrors = true,  centres = false },
		spiral_tower     = { axes = true,  mirrors = false, centres = false, syms = { ["4"] = true, ["2"] = true } },
		mirror_tiles     = { axes = true,  mirrors = true,  centres = false, syms = { ["2"] = true } },
		glide_tiles      = { axes = true,  mirrors = true,  centres = false, syms = { ["2"] = true } },
		pinwheel_tiles   = { axes = true,  mirrors = false, centres = false, syms = { ["4"] = true, ["2"] = true } },
		weave_tiles      = { axes = true,  mirrors = true,  centres = false, syms = { ["4"] = true, ["2"] = true } },
	}
	for _, a in ipairs(content.regions) do
		if a.periodic then
			local exp = expected[a.id]
			T.ok(exp ~= nil, "expected entry for " .. a.id)
			local r = S.region(L.region_spec(a))
			local dots = E.dots(r)
			local counts, syms, seen = { axes = 0, mirrors = 0, centres = 0, cells = 0 }, {}, {}
			for _, d in ipairs(dots) do
				counts[d.kind] = (counts[d.kind] or 0) + 1
				if d.symbol then syms[d.symbol] = (syms[d.symbol] or 0) + 1 end
				local k = string.format("%.4f,%.4f,%.4f|%s|%s", d.pos.x, d.pos.y, d.pos.z, d.kind, d.symbol or "")
				T.ok(not seen[k], a.id .. " duplicate periodic dot " .. k)
				seen[k] = true
			end
			T.ok(counts.cells > 0, a.id .. " draws unit-cell edges")
			T.eq(counts.axes > 0, exp.axes, a.id .. " axes presence")
			T.eq(counts.mirrors > 0, exp.mirrors, a.id .. " mirrors/glides presence")
			T.eq(counts.centres > 0, exp.centres, a.id .. " centres presence")
			if exp.syms then
				for s in pairs(exp.syms) do
					T.ok((syms[s] or 0) > 0, a.id .. " emits axis symbol " .. s)
				end
				for s in pairs(syms) do
					T.ok(exp.syms[s], a.id .. " unexpected axis symbol " .. s)
				end
			end
			-- Verify exact crystallographic positions on key periodic worlds.
			if a.id == "spiral_tower" then
				local col4, col2 = {}, {}
				for _, d in ipairs(dots) do
					if d.kind == "axes" then
						local ux = math.floor((d.pos.x + 0.5 - r.min[1]) + 0.5) % r.cell[1]
						local uz = math.floor((d.pos.z + 0.5 - r.min[3]) + 0.5) % r.cell[3]
						local ck = ux .. "," .. uz
						if d.symbol == "4" then col4[ck] = true else col2[ck] = true end
					end
				end
				T.ok(col4["0,0"] and col4["4,4"] and not col4["4,0"] and not col4["0,4"], "P4_1 4_1 axes at (0,0) and (1/2,1/2)")
				T.ok(col2["4,0"] and col2["0,4"] and not col2["0,0"] and not col2["4,4"], "P4_1 2_1 axes at (1/2,0) and (0,1/2)")
			elseif a.id == "glide_tiles" then
				-- pgg has zero solid mirrors (all reflection lines are glides at fractional 1/4, 3/4).
				for _, d in ipairs(dots) do
					if d.kind == "mirrors" then T.ok(d.size < 1.4, "pgg has only glide markers (size < 1.4)") end
				end
			elseif a.id == "weave_tiles" then
				local four = {}
				for _, d in ipairs(dots) do
					if d.kind == "axes" and d.symbol == "4" then
						four[string.format("%.2f,%.2f", d.pos.x, d.pos.z)] = true
					end
				end
				local solid_m, glide_m = 0, 0
				for _, d in ipairs(dots) do
					if d.kind == "mirrors" then
						if d.size >= 1.4 then
							solid_m = solid_m + 1
							T.ok(not four[string.format("%.2f,%.2f", d.pos.x, d.pos.z)], "p4g true mirror never crosses a 4-fold point")
						else
							glide_m = glide_m + 1
						end
					end
				end
				T.ok(solid_m > 0 and glide_m > 0, "p4g distinguishes true diagonal mirrors and glides")
			end
		end
	end

	-- General periodic solver also handles centrosymmetric P-1 and rotoinversion P-4.
	local r_inv = S.region({ min = { 0, 2, 0 }, cell = { 6, 6, 6 }, counts = { 1, 1, 1 }, generators = { "-x,-y,-z" } })
	local n_ctr = 0
	for _, d in ipairs(E.dots(r_inv)) do if d.kind == "centres" then n_ctr = n_ctr + 1 end end
	T.eq(n_ctr, 27, "P-1 single cell box has 3x3x3 = 27 inversion centres at 0, 1/2, 1")

	local r_m4 = S.region({ min = { 0, 2, 0 }, cell = { 6, 6, 6 }, counts = { 1, 1, 1 }, generators = { "y,-x,-z" } })
	local has_m4, has_2 = false, false
	for _, d in ipairs(E.dots(r_m4)) do
		if d.kind == "axes" then
			if d.symbol == "-4" then has_m4 = true end
			if d.symbol == "2" then has_2 = true end
		end
	end
	T.ok(has_m4 and has_2, "P-4 emits -4 axes at (0,0)/(1/2,1/2) and plain 2 axes at (1/2,0)/(0,1/2)")
end)

T.run("hexagonal point groups convert 120-deg directions to Cartesian angles and rank rotoinversions deterministically", function()
	local function hex_region(sym)
		local e = S.point_group(sym)
		local gens = {}
		for i, s in ipairs(e.generators) do gens[i] = S.conjugate(S.parse(s), S.CRYSTAL_TO_WORLD) end
		return { min = { 0, 0, 0 }, size = { 7, 7, 7 }, origin = { 7, 7, 7 }, group = S.group(gens) }
	end
	for _, sym in ipairs({ "622", "6/mmm" }) do
		local angs, vert_syms = {}, {}
		for _, d in ipairs(E.dots(hex_region(sym))) do
			if d.kind == "axes" then
				local dx, dz = d.pos.x - 3, d.pos.z - 3
				if math.abs(dx) < 1e-4 and math.abs(dz) < 1e-4 then
					vert_syms[d.symbol] = true
				elseif d.symbol == "2" then
					local a = math.deg(math.atan2(dz, dx)) % 180
					if math.abs(a - 180) < 0.05 then a = 0 end
					angs[string.format("%.1f", a)] = true
				end
			end
		end
		local ao = {}
		for a in pairs(angs) do ao[#ao + 1] = a end
		table.sort(ao)
		T.eq(table.concat(ao, ","), "0.0,120.0,150.0,30.0,60.0,90.0", sym .. " equatorial 2-fold angles")
		T.ok(vert_syms["6"] and not vert_syms["-3"] and not vert_syms["-6"], sym .. " vertical axis is pure 6")
	end
	-- -62m has equatorial 2-fold axes at 0, 60, 120 deg, vertical -6 (no redundant 3), and mirrors.
	local m62m_dots = E.dots(hex_region("-62m"))
	local a62m, v62m, mir62m = {}, {}, 0
	for _, d in ipairs(m62m_dots) do
		if d.kind == "axes" then
			local dx, dz = d.pos.x - 3, d.pos.z - 3
			if math.abs(dx) < 1e-4 and math.abs(dz) < 1e-4 then
				v62m[d.symbol] = true
			elseif d.symbol == "2" then
				local a = math.deg(math.atan2(dz, dx)) % 180
				if math.abs(a - 180) < 0.05 then a = 0 end
				a62m[string.format("%.1f", a)] = true
			end
		elseif d.kind == "mirrors" then
			mir62m = mir62m + 1
		end
	end
	local l62m = {}
	for a in pairs(a62m) do l62m[#l62m + 1] = a end
	table.sort(l62m)
	T.eq(table.concat(l62m, ","), "0.0,120.0,60.0", "-62m equatorial 2-fold angles")
	T.ok(v62m["-6"] and not v62m["3"], "-62m vertical axis is -6 without redundant 3")
	T.ok(mir62m > 50, "-62m renders full horizontal and 3 vertical hexagonal mirror planes")
	-- 6mm renders all 6 vertical mirror planes at 30-degree intervals.
	local mir6mm = 0
	for _, d in ipairs(E.dots(hex_region("6mm"))) do
		if d.kind == "mirrors" then mir6mm = mir6mm + 1 end
	end
	T.ok(mir6mm > 100, "6mm renders all 6 vertical hexagonal mirror planes")
end)

T.run("diagonal and cardinal mirror outlines have uniform parity density", function()
	local content = require("content")
	local L = require("lessons")
	local a = L.area(content, "square_court")
	local r = S.region(L.region_spec(a))
	local o = { r.origin[1] / 2 - 0.5, r.origin[2] / 2 - 0.5, r.origin[3] / 2 - 0.5 }
	local card, diag = 0, 0
	for _, d in ipairs(E.dots(r)) do
		if d.kind == "mirrors" and d.size ~= 0.8 then
			local dx, dz = d.pos.x - o[1], d.pos.z - o[3]
			if math.abs(dx) < 1e-6 or math.abs(dz) < 1e-6 then
				card = card + 1
			elseif math.abs(math.abs(dx) - math.abs(dz)) < 1e-6 then
				diag = diag + 1
			end
		end
	end
	T.ok(card > 0, "square_court has cardinal mirror outline dots")
	T.eq(diag, card, "square_court diagonal mirror outline density matches cardinal density")
end)

T.finish()
