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

T.finish()
