-- Where to draw a region's symmetry elements: points along rotation axes, the outline of each
-- mirror plane, the inversion centre, and unit-cell edges for lattices. Pure Lua.
--
-- Luanti nodes are centred on integer positions, so a node at x spans [x - 0.5, x + 0.5] and
-- a doubled coordinate d is at world position d / 2 - 0.5.

-- Loaded with loadfile(...)(symmetry), since mod security does not allow require.
local S = ...

local E = {}

E.COLOURS = {
	axis2 = "#FFD700", axis3 = "#32CD32", axis4 = "#FF3030",
	rotoinversion = "#B040FF", mirror = "#40C0FF", inversion = "#FFFFFF", lattice = "#FF8C00",
}

local SQRT3 = math.sqrt(3)
local ROTO_RANK = { ["-3"] = 1, ["-4"] = 2, ["-6"] = 3 }

-- World axes place crystal a1 along +X, crystal c along +Y, and crystal a2 at 120 deg in XZ.
local function hex_to_cart_world(v)
	return { v[1] - 0.5 * v[3], v[2], (SQRT3 / 2) * v[3] }
end

local function clean_zero(v)
	return math.abs(v) < 1e-9 and 0 or v
end

local function vlen(v)
	return math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
end

local function vnorm(v)
	local l = vlen(v)
	return { v[1] / l, v[2] / l, v[3] / l }
end

local function gcd(a, b)
	a, b = math.abs(a), math.abs(b)
	while b ~= 0 do a, b = b, a % b end
	return a
end

--- Treats v and -v as the same line; supports both integer cubic and floating-point hexagonal vectors.
local function dir_key(v, is_hex)
	local s = 1
	for _, x in ipairs(v) do
		if math.abs(x) > 1e-9 then
			s = x > 0 and 1 or -1
			break
		end
	end
	local u = { clean_zero(s * v[1]), clean_zero(s * v[2]), clean_zero(s * v[3]) }
	if is_hex then
		local n = vnorm(u)
		n = { clean_zero(n[1]), clean_zero(n[2]), clean_zero(n[3]) }
		return string.format("%.4f,%.4f,%.4f", n[1], n[2], n[3]), n
	end
	return u[1] .. "," .. u[2] .. "," .. u[3], u
end

local function inside(p, lo, hi)
	return p[1] >= lo[1] - 1e-7 and p[1] <= hi[1] + 1e-7
		and p[2] >= lo[2] - 1e-7 and p[2] <= hi[2] + 1e-7
		and p[3] >= lo[3] - 1e-7 and p[3] <= hi[3] + 1e-7
end

-- Kinds, for the per-player filter: "axes", "mirrors", "centres", "cells".
-- size is the particle size; the inversion centre is drawn larger with its own texture.
-- Deduplicates overlapping markers by (x, y, z, kind, symbol).
local function add(dots, seen, x, y, z, colour, kind, size, symbol)
	local px, py, pz = clean_zero(x - 0.5), clean_zero(y - 0.5), clean_zero(z - 0.5)
	local k = string.format("%.4f,%.4f,%.4f|%s|%s", px, py, pz, kind, symbol or "")
	if seen[k] then return end
	seen[k] = true
	local d = { pos = { x = px, y = py, z = pz }, colour = colour, kind = kind, size = size or 1.5 }
	if symbol then d.symbol = symbol end
	dots[#dots + 1] = d
end

-- Exact parametric slab intersection of line o + t * u (unit u) with axis-aligned box [lo, hi].
local function clip_line_to_box(o, u, lo, hi)
	local tmin, tmax = -math.huge, math.huge
	for a = 1, 3 do
		if math.abs(u[a]) < 1e-9 then
			if o[a] < lo[a] - 1e-7 or o[a] > hi[a] + 1e-7 then return nil end
		else
			local t1 = (lo[a] - o[a]) / u[a]
			local t2 = (hi[a] - o[a]) / u[a]
			if t1 > t2 then t1, t2 = t2, t1 end
			if t1 > tmin then tmin = t1 end
			if t2 < tmax then tmax = t2 end
			if tmin > tmax + 1e-7 then return nil end
		end
	end
	if tmax < tmin then tmax = tmin end
	return tmin, tmax
end

-- symbol: "2", "3", "4", "6", "-3", "-4", "-6", drawn with the International Tables shape for that axis.
local function line(dots, seen, o, v, lo, hi, colour, symbol)
	local len = vlen(v)
	for t = -30, 30, 0.75 do
		local p = { o[1] + t * v[1] / len, o[2] + t * v[2] / len, o[3] + t * v[3] / len }
		if inside(p, lo, hi) then
			add(dots, seen, p[1], p[2], p[3], colour, "axes", 2.2, symbol)
		end
	end
end

-- Sample a periodic axis segment inside [lo, hi]. Flat 2D regions (length <= 1) get one marker on top.
local function periodic_line(dots, seen, o, u, tmin, tmax, colour, symbol, step)
	if tmax - tmin <= 1 + 1e-6 then
		local t = tmax
		add(dots, seen, o[1] + t * u[1], o[2] + t * u[2], o[3] + t * u[3], colour, "axes", 2.2, symbol)
		return
	end
	local len = tmax - tmin
	local n = math.max(1, math.floor(len / step + 0.5))
	for i = 0, n do
		local t = tmin + (len * i) / n
		add(dots, seen, o[1] + t * u[1], o[2] + t * u[2], o[3] + t * u[3], colour, "axes", 2.2, symbol)
	end
end

-- Determines whether (x, y, z) lies on a true boundary edge of the plane n.(p-o) = 0 clipped to
-- [lo, hi], and whether the coordinate varying along that edge is an integer (uniform parity for
-- both cardinal and diagonal mirrors).
local function face_outline_hit(x, y, z, n, lo, hi)
	if (n[2] ~= 0 or n[3] ~= 0) and (x == lo[1] or x == hi[1]) then
		return true, (2 * (n[2] ~= 0 and z or y)) % 2 == 0
	end
	if (n[1] ~= 0 or n[3] ~= 0) and (y == lo[2] or y == hi[2]) then
		return true, (2 * (n[1] ~= 0 and z or x)) % 2 == 0
	end
	if (n[1] ~= 0 or n[2] ~= 0) and (z == lo[3] or z == hi[3]) then
		return true, (2 * (n[2] ~= 0 and x or y)) % 2 == 0
	end
	return false, false
end

--- Where the plane cuts the faces of the box (its outline), plus a sparse grid of smaller dots
-- across the plane every `spacing` nodes, so it reads as a sheet rather than a line.
-- Iterates only the two non-pivot axes and solves the plane equation directly (O(N^2)).
local function plane_outline(dots, seen, o, n, lo, hi, spacing)
	local pivot = 1
	for a = 1, 3 do
		if math.abs(n[a]) == 1 then pivot = a break
		elseif n[a] ~= 0 then pivot = a end
	end
	local a1 = pivot == 1 and 2 or 1
	local a2 = pivot == 3 and 2 or 3
	local np, n1, n2 = n[pivot], n[a1], n[a2]
	local op, o1, o2 = o[pivot], o[a1], o[a2]
	local lo_p, hi_p = lo[pivot], hi[pivot]
	local pt = { 0, 0, 0 }
	for v1 = lo[a1], hi[a1], 0.5 do
		local d1 = n1 * (v1 - o1)
		for v2 = lo[a2], hi[a2], 0.5 do
			local vp = op - (d1 + n2 * (v2 - o2)) / np
			if vp >= lo_p and vp <= hi_p and (2 * vp) % 1 == 0 then
				pt[pivot], pt[a1], pt[a2] = vp, v1, v2
				local x, y, z = pt[1], pt[2], pt[3]
				local on_face, whole = face_outline_hit(x, y, z, n, lo, hi)
				if on_face and (spacing <= 2 or whole) then
					add(dots, seen, x, y, z, E.COLOURS.mirror, "mirrors")
				elseif not on_face and (x - o[1]) % spacing == 0 and (y - o[2]) % spacing == 0 and (z - o[3]) % spacing == 0 then
					add(dots, seen, x, y, z, E.COLOURS.mirror, "mirrors", 0.8)
				end
			end
		end
	end
end

-- Exact plane-box polygon clipper for irrational (hexagonal) normals and 3D periodic mirrors/glides.
local BOX_EDGES = {
	{ 1, 2 }, { 3, 4 }, { 5, 6 }, { 7, 8 },
	{ 1, 3 }, { 2, 4 }, { 5, 7 }, { 6, 8 },
	{ 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
}

local function plane_polygon(dots, seen, o, n_in, lo, hi, edge_step, interior_spacing, outline_size, interior_size)
	local n = vnorm(n_in)
	local d = n[1] * o[1] + n[2] * o[2] + n[3] * o[3]
	local corners = {
		{ lo[1], lo[2], lo[3] }, { hi[1], lo[2], lo[3] },
		{ lo[1], hi[2], lo[3] }, { hi[1], hi[2], lo[3] },
		{ lo[1], lo[2], hi[3] }, { hi[1], lo[2], hi[3] },
		{ lo[1], hi[2], hi[3] }, { hi[1], hi[2], hi[3] },
	}
	local verts = {}
	local function add_vert(p)
		for _, q in ipairs(verts) do
			if math.abs(p[1] - q[1]) < 1e-6 and math.abs(p[2] - q[2]) < 1e-6 and math.abs(p[3] - q[3]) < 1e-6 then
				return
			end
		end
		verts[#verts + 1] = p
	end
	for _, e in ipairs(BOX_EDGES) do
		local a, b = corners[e[1]], corners[e[2]]
		local fa = n[1] * a[1] + n[2] * a[2] + n[3] * a[3] - d
		local fb = n[1] * b[1] + n[2] * b[2] + n[3] * b[3] - d
		if math.abs(fa) <= 1e-7 then add_vert(a) end
		if math.abs(fb) <= 1e-7 then add_vert(b) end
		if (fa < -1e-7 and fb > 1e-7) or (fa > 1e-7 and fb < -1e-7) then
			local t = fa / (fa - fb)
			add_vert({ a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]), a[3] + t * (b[3] - a[3]) })
		end
	end
	if #verts < 2 then return end

	local u = math.abs(n[2]) < 0.9
		and vnorm({ n[3], 0, -n[1] })
		or { 1, 0, 0 }
	local w = {
		n[2] * u[3] - n[3] * u[2],
		n[3] * u[1] - n[1] * u[3],
		n[1] * u[2] - n[2] * u[1],
	}
	local cx, cy, cz = 0, 0, 0
	for _, v in ipairs(verts) do cx, cy, cz = cx + v[1], cy + v[2], cz + v[3] end
	cx, cy, cz = cx / #verts, cy / #verts, cz / #verts
	table.sort(verts, function(a, b)
		local aa = math.atan2((a[1] - cx) * w[1] + (a[2] - cy) * w[2] + (a[3] - cz) * w[3],
			(a[1] - cx) * u[1] + (a[2] - cy) * u[2] + (a[3] - cz) * u[3])
		local ba = math.atan2((b[1] - cx) * w[1] + (b[2] - cy) * w[2] + (b[3] - cz) * w[3],
			(b[1] - cx) * u[1] + (b[2] - cy) * u[2] + (b[3] - cz) * u[3])
		return aa < ba
	end)

	local osize = outline_size or 1.5
	local isize = interior_size or 0.8
	local nverts = #verts
	for i = 1, nverts do
		local a = verts[i]
		local b = verts[i % nverts + 1]
		local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		if len > 1e-7 then
			local steps = math.max(1, math.floor(len / edge_step + 0.5))
			for s = 0, steps do
				local t = s / steps
				add(dots, seen, a[1] + t * dx, a[2] + t * dy, a[3] + t * dz, E.COLOURS.mirror, "mirrors", osize)
			end
		end
	end

	if interior_spacing and interior_spacing > 0 and nverts >= 3 then
		local smin, smax, tmin, tmax = math.huge, -math.huge, math.huge, -math.huge
		for _, v in ipairs(verts) do
			local rx, ry, rz = v[1] - o[1], v[2] - o[2], v[3] - o[3]
			local sv = rx * u[1] + ry * u[2] + rz * u[3]
			local tv = rx * w[1] + ry * w[2] + rz * w[3]
			if sv < smin then smin = sv end
			if sv > smax then smax = sv end
			if tv < tmin then tmin = tv end
			if tv > tmax then tmax = tv end
		end
		local s0 = math.ceil(smin / interior_spacing) * interior_spacing
		local t0 = math.ceil(tmin / interior_spacing) * interior_spacing
		for sv = s0, smax, interior_spacing do
			for tv = t0, tmax, interior_spacing do
				local px = o[1] + sv * u[1] + tv * w[1]
				local py = o[2] + sv * u[2] + tv * w[2]
				local pz = o[3] + sv * u[3] + tv * w[3]
				if inside({ px, py, pz }, lo, hi) then
					local on_b = false
					if (math.abs(n[2]) > 1e-7 or math.abs(n[3]) > 1e-7) and (math.abs(px - lo[1]) < 1e-5 or math.abs(px - hi[1]) < 1e-5) then on_b = true end
					if (math.abs(n[1]) > 1e-7 or math.abs(n[3]) > 1e-7) and (math.abs(py - lo[2]) < 1e-5 or math.abs(py - hi[2]) < 1e-5) then on_b = true end
					if (math.abs(n[1]) > 1e-7 or math.abs(n[2]) > 1e-7) and (math.abs(pz - lo[3]) < 1e-5 or math.abs(pz - hi[3]) < 1e-5) then on_b = true end
					if not on_b then
						add(dots, seen, px, py, pz, E.COLOURS.mirror, "mirrors", isize)
					end
				end
			end
		end
	end
end

-- Exact 3x3 linear solver for (I - W) u = b (used for periodic rotoinversion fixed points).
local function solve_3x3(m, b)
	local a11, a12, a13 = m[1], m[2], m[3]
	local a21, a22, a23 = m[4], m[5], m[6]
	local a31, a32, a33 = m[7], m[8], m[9]
	local c11 = a22 * a33 - a23 * a32
	local c12 = -(a21 * a33 - a23 * a31)
	local c13 = a21 * a32 - a22 * a31
	local det = a11 * c11 + a12 * c12 + a13 * c13
	if math.abs(det) < 1e-9 then return nil end
	local c21 = -(a12 * a33 - a13 * a32)
	local c22 = a11 * a33 - a13 * a31
	local c23 = -(a11 * a32 - a12 * a31)
	local c31 = a12 * a23 - a13 * a22
	local c32 = -(a11 * a23 - a13 * a21)
	local c33 = a11 * a22 - a12 * a21
	return {
		(c11 * b[1] + c21 * b[2] + c31 * b[3]) / det,
		(c12 * b[1] + c22 * b[2] + c32 * b[3]) / det,
		(c13 * b[1] + c23 * b[2] + c33 * b[3]) / det,
	}
end

local function lattice(r, dots, seen)
	for axis = 1, 3 do
		local a1, a2 = axis % 3 + 1, (axis + 1) % 3 + 1
		for i = 0, r.size[a1], r.cell[a1] do
			for j = 0, r.size[a2], r.cell[a2] do
				for t = 0, r.size[axis] do
					local p = {}
					p[axis], p[a1], p[a2] = r.min[axis] + t, r.min[a1] + i, r.min[a2] + j
					add(dots, seen, p[1], p[2], p[3], E.COLOURS.lattice, "cells")
				end
			end
		end
	end
end

-- Solves (W - I) u + tau + l for every periodic operation across cells intersecting [lo, hi] and
-- appends symmetry-element markers ("axes", "mirrors", "centres") alongside the lattice cells.
local function sorted_keys(t)
	local ks = {}
	for k in pairs(t) do ks[#ks + 1] = k end
	table.sort(ks)
	return ks
end

local function periodic_elements(r, dots, seen)
	if #r.group.ops <= 1 then return end
	local lo = { r.min[1], r.min[2], r.min[3] }
	local hi = { lo[1] + r.size[1], lo[2] + r.size[2], lo[3] + r.size[3] }
	local C = r.cell
	local size = r.size
	local flat_2d = (size[2] <= 1)

	local corners = {}
	for _, x in ipairs({ 0, size[1] }) do
		for _, y in ipairs({ 0, size[2] }) do
			for _, z in ipairs({ 0, size[3] }) do
				corners[#corners + 1] = { x, y, z }
			end
		end
	end

	-- Collect unique axes/screws, rotoinversions, mirror/glide planes, and inversion centres.
	local proper_lines, roto_lines, planes = {}, {}, {}

	local function line_key(dkey, u0)
		return dkey .. "|" .. string.format("%.3f,%.3f,%.3f", clean_zero(u0[1]), clean_zero(u0[2]), clean_zero(u0[3]))
	end

	for _, op in ipairs(r.group.ops) do
		local k = S.kind(op)
		local tau = { op.t[1] / 2, op.t[2] / 2, op.t[3] / 2 }
		if k == "2" or k == "3" or k == "4" or k == "6" then
			local v = S.fixed_direction(op, 1)
			if v then
				local dkey, dir = dir_key(v, false)
				local u = vnorm(dir)
				local fold = tonumber(k)
				local wt = S.transpose(op)
				local denom = 3 - S.trace(op)
				-- Pick one nonzero axis component a_fix to eliminate lattice shifts parallel to the axis.
				local a_fix = 1
				for a = 1, 3 do if dir[a] ~= 0 then a_fix = a break end end
				local idx_lo, idx_hi = { 0, 0, 0 }, { 0, 0, 0 }
				for a = 1, 3 do
					if a ~= a_fix then
						local mn, mx = math.huge, -math.huge
						for _, c in ipairs(corners) do
							local wc = S.apply_linear(op, c)
							local diff = { c[1] - wc[1] - tau[1], c[2] - wc[2] - tau[2], c[3] - wc[3] - tau[3] }
							local val = (diff[a] - (dir[a] / dir[a_fix]) * diff[a_fix]) / C[a]
							if val < mn then mn = val end
							if val > mx then mx = val end
						end
						idx_lo[a] = math.floor(mn - 1e-6)
						idx_hi[a] = math.ceil(mx + 1e-6)
					end
				end
				for i = idx_lo[1], idx_hi[1] do
					for j = idx_lo[2], idx_hi[2] do
						for l = idx_lo[3], idx_hi[3] do
							local b = { tau[1] + i * C[1], tau[2] + j * C[2], tau[3] + l * C[3] }
							local wtb = S.apply_linear(wt, b)
							local q = { b[1] - wtb[1], b[2] - wtb[2], b[3] - wtb[3] }
							local qdot = q[1] * u[1] + q[2] * u[2] + q[3] * u[3]
							local u0 = {
								(q[1] - qdot * u[1]) / denom,
								(q[2] - qdot * u[2]) / denom,
								(q[3] - qdot * u[3]) / denom,
							}
							local tmin, tmax = clip_line_to_box(
								{ lo[1] + u0[1], lo[2] + u0[2], lo[3] + u0[3] }, u, lo, hi
							)
							if tmin then
								local lk = line_key(dkey, u0)
								local prev = proper_lines[lk]
								if not prev or fold > prev.fold then
									proper_lines[lk] = {
										fold = fold,
										o = { lo[1] + u0[1], lo[2] + u0[2], lo[3] + u0[3] },
										u = u, tmin = tmin, tmax = tmax,
									}
								end
							end
						end
					end
				end
			end
		elseif k == "-3" or k == "-4" or k == "-6" then
			local v = S.fixed_direction(op, -1)
			if v then
				local dkey, dir = dir_key(v, false)
				local u = vnorm(dir)
				local w = op.w
				local imw = { 1 - w[1], -w[2], -w[3], -w[4], 1 - w[5], -w[6], -w[7], -w[8], 1 - w[9] }
				local idx_lo, idx_hi = { 0, 0, 0 }, { 0, 0, 0 }
				for a = 1, 3 do
					local mn, mx = math.huge, -math.huge
					for _, c in ipairs(corners) do
						local wc = S.apply_linear(op, c)
						local val = (c[a] - wc[a] - tau[a]) / C[a]
						if val < mn then mn = val end
						if val > mx then mx = val end
					end
					idx_lo[a] = math.floor(mn - 1e-6)
					idx_hi[a] = math.ceil(mx + 1e-6)
				end
				for i = idx_lo[1], idx_hi[1] do
					for j = idx_lo[2], idx_hi[2] do
						for l = idx_lo[3], idx_hi[3] do
							local b = { tau[1] + i * C[1], tau[2] + j * C[2], tau[3] + l * C[3] }
							local p = solve_3x3(imw, b)
							if p then
								local pdot = p[1] * u[1] + p[2] * u[2] + p[3] * u[3]
								local u0 = { p[1] - pdot * u[1], p[2] - pdot * u[2], p[3] - pdot * u[3] }
								local tmin, tmax = clip_line_to_box(
									{ lo[1] + u0[1], lo[2] + u0[2], lo[3] + u0[3] }, u, lo, hi
								)
								if tmin then
									local lk = line_key(dkey, u0)
									local prev = roto_lines[lk]
									if not prev or ROTO_RANK[k] > ROTO_RANK[prev.k] then
										roto_lines[lk] = {
											k = k,
											o = { lo[1] + u0[1], lo[2] + u0[2], lo[3] + u0[3] },
											u = u, tmin = tmin, tmax = tmax,
										}
									end
								end
							end
						end
					end
				end
			end
		elseif k == "m" then
			local v = S.fixed_direction(op, -1)
			if v then
				local dkey, dir = dir_key(v, false)
				local nsq = dir[1] * dir[1] + dir[2] * dir[2] + dir[3] * dir[3]
				local g = gcd(gcd(dir[1] * C[1], dir[2] * C[2]), dir[3] * C[3])
				local vdot_tau = dir[1] * tau[1] + dir[2] * tau[2] + dir[3] * tau[3]
				local dmin, dmax = math.huge, -math.huge
				for _, c in ipairs(corners) do
					local val = dir[1] * c[1] + dir[2] * c[2] + dir[3] * c[3]
					if val < dmin then dmin = val end
					if val > dmax then dmax = val end
				end
				local m_lo = math.ceil((2 * dmin - vdot_tau) / g - 1e-6)
				local m_hi = math.floor((2 * dmax - vdot_tau) / g + 1e-6)
				for m = m_lo, m_hi do
					local d = (vdot_tau + m * g) / 2
					-- Exact criterion: plane dir.u = d is a true mirror iff (2*d/||dir||^2)*dir - tau is in L.
					local is_mirror = true
					for a = 1, 3 do
						local rem = (2 * d * dir[a]) / nsq - tau[a]
						if math.abs(rem - math.floor(rem / C[a] + 0.5) * C[a]) > 1e-6 then
							is_mirror = false
							break
						end
					end
					local pk = dkey .. "|" .. string.format("%.3f", clean_zero(d))
					local prev = planes[pk]
					if not prev or (is_mirror and not prev.is_mirror) then
						local scale = d / nsq
						planes[pk] = {
							dir = dir,
							is_mirror = is_mirror,
							o = { lo[1] + scale * dir[1], lo[2] + scale * dir[2], lo[3] + scale * dir[3] },
						}
					end
				end
			end
		elseif k == "-1" then
			local idx_lo, idx_hi = { 0, 0, 0 }, { 0, 0, 0 }
			for a = 1, 3 do
				idx_lo[a] = math.ceil((-tau[a]) / C[a] - 1e-6)
				idx_hi[a] = math.floor((2 * size[a] - tau[a]) / C[a] + 1e-6)
			end
			for i = idx_lo[1], idx_hi[1] do
				for j = idx_lo[2], idx_hi[2] do
					for l = idx_lo[3], idx_hi[3] do
						local p = {
							lo[1] + (tau[1] + i * C[1]) / 2,
							lo[2] + (tau[2] + j * C[2]) / 2,
							lo[3] + (tau[3] + l * C[3]) / 2,
						}
						if inside(p, lo, hi) then
							add(dots, seen, p[1], p[2], p[3], E.COLOURS.inversion, "centres", 4)
						end
					end
				end
			end
		end
	end

	-- Emit axes/screws and rotoinversions (matching point-group ITVolA symbol rules).
	for _, lk in ipairs(sorted_keys(proper_lines)) do
		local entry = proper_lines[lk]
		local rk = roto_lines[lk] and roto_lines[lk].k or nil
		local fold = entry.fold
		if not (fold == 2 and rk == "-4") and not (fold == 3 and rk == "-6") then
			local colour = (fold == 4 or fold == 6) and E.COLOURS.axis4 or fold == 3 and E.COLOURS.axis3 or E.COLOURS.axis2
			local symbol = (fold == 3 and rk == "-3") and "-3" or tostring(fold)
			periodic_line(dots, seen, entry.o, entry.u, entry.tmin, entry.tmax, colour, symbol, 1.5)
		end
	end
	for _, lk in ipairs(sorted_keys(roto_lines)) do
		local entry = roto_lines[lk]
		local pf = proper_lines[lk] and proper_lines[lk].fold or nil
		local k = entry.k
		if not pf or (k == "-4" and pf == 2) or (k == "-6" and pf == 3) then
			periodic_line(dots, seen, entry.o, entry.u, entry.tmin, entry.tmax, E.COLOURS.rotoinversion, k, 1.5)
		end
	end

	-- Emit mirror and glide planes (true mirrors solid size 1.5; glides lighter/dashed size 0.9-1.0).
	local plane_keys = sorted_keys(planes)
	local dense_2d = #plane_keys > 30
	for _, pk in ipairs(plane_keys) do
		local pl = planes[pk]
		local dir = pl.dir
		if flat_2d and dir[2] == 0 then
			-- Flat 2D tiling: draw one crisp line on the top surface y = hi[2].
			local tdir = vnorm({ -dir[3], 0, dir[1] })
			local orig = { pl.o[1], hi[2], pl.o[3] }
			local tmin, tmax = clip_line_to_box(orig, tdir, { lo[1], hi[2], lo[3] }, hi)
			if tmin then
				local step = pl.is_mirror and (dense_2d and 2.0 or 1.5) or (dense_2d and 4.0 or 3.0)
				local msize = pl.is_mirror and 1.5 or 0.9
				local len = tmax - tmin
				local steps = math.max(1, math.floor(len / step + 0.5))
				for s = 0, steps do
					local t = tmin + (len * s) / steps
					add(dots, seen, orig[1] + t * tdir[1], hi[2], orig[3] + t * tdir[3], E.COLOURS.mirror, "mirrors", msize)
				end
			end
		else
			local edge_step = pl.is_mirror and 1.5 or 2.0
			local osize = pl.is_mirror and 1.5 or 1.0
			plane_polygon(dots, seen, pl.o, dir, lo, hi, edge_step, 4, osize, 0.8)
		end
	end
end

--- Dots for a region from symmetry.region(). Coordinates are world positions.
-- Each dot: pos, colour, kind ("axes", "mirrors", "centres", "cells") and particle size.
function E.dots(r)
	local dots, seen = {}, {}
	if r.cell then
		lattice(r, dots, seen)
		periodic_elements(r, dots, seen)
		return dots
	end
	local lo = { r.min[1], r.min[2], r.min[3] }
	local hi = { lo[1] + r.size[1], lo[2] + r.size[2], lo[3] + r.size[3] }
	local o = { r.origin[1] / 2, r.origin[2] / 2, r.origin[3] / 2 }

	local is_hex = false
	for _, op in ipairs(r.group.ops) do
		if not S.is_signed_permutation(op) then
			is_hex = true
			break
		end
	end

	local proper, proper_dir, roto, roto_dir, mirrors, inversion = {}, {}, {}, {}, {}, false
	for _, op in ipairs(r.group.ops) do
		local k = S.kind(op)
		if k == "2" or k == "3" or k == "4" or k == "6" then
			local v = S.fixed_direction(op, 1)
			if v then
				if is_hex then v = hex_to_cart_world(v) end
				local key, dir = dir_key(v, is_hex)
				proper[key] = math.max(proper[key] or 0, tonumber(k))
				proper_dir[key] = dir
			end
		elseif k == "-3" or k == "-4" or k == "-6" then
			local v = S.fixed_direction(op, -1)
			if v then
				if is_hex then v = hex_to_cart_world(v) end
				local key, dir = dir_key(v, is_hex)
				if not roto[key] or ROTO_RANK[k] > ROTO_RANK[roto[key]] then
					roto[key], roto_dir[key] = k, dir
				end
			end
		elseif k == "m" then
			local v = S.fixed_direction(op, -1)
			if v then
				if is_hex then v = hex_to_cart_world(v) end
				local key, dir = dir_key(v, is_hex)
				mirrors[key] = dir
			end
		elseif k == "-1" then
			inversion = true
		end
	end

	for _, key in ipairs(sorted_keys(proper)) do
		local fold = proper[key]
		-- Because (-4)^2 = 2 and (-6)^2 = 3, omit the redundant lower proper marker along pure
		-- -4 or -6 axes (matching ITVolA and stereo.lua).
		if not (fold == 2 and roto[key] == "-4") and not (fold == 3 and roto[key] == "-6") then
			local colour = (fold == 4 or fold == 6) and E.COLOURS.axis4 or fold == 3 and E.COLOURS.axis3 or E.COLOURS.axis2
			-- A 3-fold axis that is also a -3 axis is drawn with the -3 symbol (International Tables),
			-- keeping the 3-fold colour.
			local symbol = (fold == 3 and roto[key] == "-3") and "-3" or tostring(fold)
			line(dots, seen, o, proper_dir[key], lo, hi, colour, symbol)
		end
	end
	for _, key in ipairs(sorted_keys(roto)) do
		local k = roto[key]
		if not proper[key] or (k == "-4" and proper[key] == 2) or (k == "-6" and proper[key] == 3) then
			line(dots, seen, o, roto_dir[key], lo, hi, E.COLOURS.rotoinversion, k)
		end
	end
	local mirror_keys = sorted_keys(mirrors)
	local n_mirrors = #mirror_keys
	-- Fill planes densely when there are few, sparsely when there are many (the Kaleidoscope has 9).
	local spacing = n_mirrors <= 2 and 2 or 4
	for _, mk in ipairs(mirror_keys) do
		local n = mirrors[mk]
		if is_hex then
			plane_polygon(dots, seen, o, n, lo, hi, spacing <= 2 and 0.5 or 1.0, spacing, 1.5, 0.8)
		else
			plane_outline(dots, seen, o, n, lo, hi, spacing)
		end
	end
	if inversion then add(dots, seen, o[1], o[2], o[3], E.COLOURS.inversion, "centres", 4) end
	return dots
end

---------------------------------------------------------------------------- markers on screen

-- Each dot is shown to a player by its own particle spawner that never ends (time = 0), placed
-- at the dot's exact position (minpos = maxpos), and deleted when the player should no longer
-- see it. The server sends one packet when a spawner is added and one when it is deleted, and
-- none while it runs: the client spawns the particles itself.
--
-- A spawner cannot be told to keep one particle alive: in Luanti (5.4.1 to 5.17.0,
-- src/client/particles.cpp, ParticleSpawner::step) an endless spawner makes amount + 1 tries per
-- client frame, each succeeding with probability dtime, so particles start at random times at
-- a mean rate of amount + 1 per second. A dot is blank only if no particle started within the
-- last MARKER_EXPTIME seconds, a fraction exp(-(amount + 1) * MARKER_EXPTIME) of the time:
-- exp(-6), about 0.25 %, with the values below. The overlapping copies are invisible because
-- they are identical and the textures' alpha is 0 or 255. Deleting a spawner does not remove
-- particles it already made, so a hidden dot disappears within MARKER_EXPTIME seconds.
E.MARKER_AMOUNT, E.MARKER_EXPTIME = 1, 3

-- Allowed crystallographic axis texture symbols (crystalminer_sym_<symbol>.png);
-- any unknown symbol falls back safely to crystalminer_dot.png.
local SYM_TEXTURES = { ["2"] = true, ["3"] = true, ["4"] = true, ["6"] = true, ["-3"] = true, ["-4"] = true, ["-6"] = true }

function E.marker_texture(d)
	if d.kind == "centres" then return "crystalminer_centre.png" end
	local base = (d.symbol and SYM_TEXTURES[d.symbol]) and ("sym_" .. d.symbol) or "dot"
	return "crystalminer_" .. base .. ".png^[colorize:" .. d.colour .. ":255"
end

--- The add_particlespawner definition for dot d, seen only by player name. Legacy fields only
-- (minpos, minexptime, ...), which every version from 5.4 on understands.
function E.marker_def(d, name)
	local still = { x = 0, y = 0, z = 0 }
	return {
		amount = E.MARKER_AMOUNT, time = 0,
		minpos = d.pos, maxpos = d.pos, minvel = still, maxvel = still, minacc = still, maxacc = still,
		minexptime = E.MARKER_EXPTIME, maxexptime = E.MARKER_EXPTIME, minsize = d.size, maxsize = d.size,
		texture = E.marker_texture(d), glow = 14, playername = name,
	}
end

--- Whether add_particlespawner succeeded. The docs say it returns -1 on failure, but the engine
-- (5.4.1 and 5.17.0, l_add_particlespawner) pushes that as a u32, so Lua sees 4294967295;
-- 5.17 also returns 0 when it has run out of ids. Real ids start at 1. Note that 5.17 no longer fails for a player who is not connected: it returns an id and sends nothing.
function E.spawner_ok(id)
	return type(id) == "number" and id >= 1 and id < 4294967295
end

--- Brings one player's markers up to date and returns the new state (or nil when none show).
-- m: the state from the last call, { dots = <dots table>, filter = <string>, ids = { [i] = id } }.
-- dots: the dots the player should see (nil for none); filter: nil for all, else a kind.
-- add(d) returns a spawner id (see E.spawner_ok); delete(id) removes one. Only the
-- differences are sent: nothing at all when nothing changed.
function E.sync_markers(m, dots, filter, add, delete)
	if dots and #dots == 0 then dots = nil end
	local key = filter or "all"
	if m and m.dots == dots and m.filter == key then return m end
	if m and m.dots ~= dots then
		for _, id in pairs(m.ids) do delete(id) end
		m = nil
	end
	if not dots then return nil end
	m = m or { dots = dots, ids = {} }
	m.filter = key
	for i, d in ipairs(dots) do
		local want = filter == nil or filter == d.kind
		local id = m.ids[i]
		if want and not id then
			id = add(d)
			if E.spawner_ok(id) then m.ids[i] = id end
		elseif id and not want then
			delete(id)
			m.ids[i] = nil
		end
	end
	return m
end

return E
