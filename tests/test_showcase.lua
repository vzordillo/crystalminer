-- The /showcase builds: each seed stays inside its region, its copies never clash, the finished
-- build has exactly the symmetry its region claims, and the counts the text gives are right.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local T = require("testlib")

print("showcase")

--- Builds a region's showcase in the engine: map "x,y,z" -> colour, and per-seed image counts.
local function build(a)
	local r = S.region(L.region_spec(a))
	local nodes, counts = {}, {}
	for i, b in ipairs(L.showcase_blocks(a)) do
		local x, y, z = r.min[1] + b[1], r.min[2] + b[2], r.min[3] + b[3]
		T.ok(S.contains_pos(r, x, y, z), a.id .. " seed " .. i .. " outside the region")
		local ims = S.images(r, x, y, z)
		counts[i] = #ims
		for _, im in ipairs(ims) do
			local k = im.x .. "," .. im.y .. "," .. im.z
			T.ok(nodes[k] == nil or nodes[k] == b[4], a.id .. ": two colours land on " .. k)
			nodes[k] = b[4]
		end
	end
	return r, nodes, counts
end

T.run("showcases exist for the regions used in a demo", function()
	local n = 0
	for _, a in ipairs(content.regions) do if a.showcase then n = n + 1 end end
	T.ok(n >= 15, "showcases: " .. n)
end)

T.run("every showcase stays inside its region and its copies never clash", function()
	for _, a in ipairs(content.regions) do
		if a.showcase then build(a) end
	end
end)

T.run("each finished point-group build has exactly its region's symmetry", function()
	for _, a in ipairs(content.regions) do
		if a.showcase and not a.periodic then
			local _, nodes = build(a)
			local doubled = {}
			for k, c in pairs(nodes) do
				local x, y, z = k:match("(-?%d+),(-?%d+),(-?%d+)")
				doubled[(2 * x + 1) .. "," .. (2 * y + 1) .. "," .. (2 * z + 1)] = c
			end
			local _, e = S.detect(doubled)
			T.eq(e and e.symbol, a.symbol, a.id)
		end
	end
end)

T.run("each finished periodic build (all 8 space/plane groups) has exactly its region's symmetry", function()
	local oh_ops, d4_ops = {}, {}
	for _, o in ipairs(S.point_group("m-3m").group.ops) do
		local w = S.conjugate(o, S.CRYSTAL_TO_WORLD)
		oh_ops[#oh_ops + 1] = w
		if w.w[5] == 1 and w.w[2] == 0 and w.w[4] == 0 and w.w[6] == 0 and w.w[8] == 0 then
			d4_ops[#d4_ops + 1] = w
		end
	end
	local checked = 0
	for _, a in ipairs(content.regions) do
		if a.periodic then
			T.ok(a.showcase ~= nil, a.id .. " has a showcase")
			checked = checked + 1
			local r, nodes = build(a)
			local is_2d = (r.cell[2] == 1 and r.size[2] == 1)
			local P = { 2 * r.cell[1], 2 * r.cell[2], 2 * r.cell[3] }
			local cell_nodes, pts = {}, {}
			for k, c in pairs(nodes) do
				local x, y, z = k:match("(-?%d+),(-?%d+),(-?%d+)")
				local dx = (tonumber(x) - r.min[1]) % r.cell[1]
				local dy = (tonumber(y) - r.min[2]) % r.cell[2]
				local dz = (tonumber(z) - r.min[3]) % r.cell[3]
				local ck = (2 * dx + 1) .. "," .. (2 * dy + 1) .. "," .. (2 * dz + 1)
				if not cell_nodes[ck] then
					cell_nodes[ck] = c
					pts[#pts + 1] = { { 2 * dx + 1, 2 * dy + 1, 2 * dz + 1 }, c }
				end
			end
			local lin_ops = is_2d and d4_ops or oh_ops
			local found = {}
			local p0, c0 = pts[1][1], pts[1][2]
			for _, W in ipairs(lin_ops) do
				local wp0 = S.apply_linear(W, p0)
				local tried = {}
				for _, q in ipairs(pts) do
					if q[2] == c0 then
						local t = {
							(q[1][1] - wp0[1]) % P[1],
							is_2d and 0 or ((q[1][2] - wp0[2]) % P[2]),
							(q[1][3] - wp0[3]) % P[3],
						}
						local tk = t[1] .. "," .. t[2] .. "," .. t[3]
						if not tried[tk] then
							tried[tk] = true
							local cand = S.op(W.w, t)
							local ok = true
							for _, e in ipairs(pts) do
								local v = S.apply(cand, e[1])
								local vk = (v[1] % P[1]) .. "," .. (v[2] % P[2]) .. "," .. (v[3] % P[3])
								if cell_nodes[vk] ~= e[2] then ok = false break end
							end
							if ok then found[#found + 1] = cand end
						end
					end
				end
			end
			T.eq(#found, #r.group.ops, a.id .. " (" .. a.symbol .. ") exact periodic op count")
			for _, f in ipairs(found) do
				T.ok(r.group.set[S.key(f)], a.id .. " has no accidental supergroup symmetry " .. S.key(f))
			end
		end
	end
	T.eq(checked, 8, "all 8 periodic showcases checked for exact symmetry")

	-- pinwheel_tiles (p4) and weave_tiles (p4g) share identical seed coordinates, and p4g doubles cell occupancy.
	local p4_a = L.area(content, "pinwheel_tiles")
	local p4g_a = L.area(content, "weave_tiles")
	local p4_s, p4g_s = L.showcase_blocks(p4_a), L.showcase_blocks(p4g_a)
	T.eq(#p4_s, #p4g_s, "p4 and p4g seed same hook block count")
	for i = 1, #p4_s do
		T.eq(p4_s[i][1], p4g_s[i][1], "same seed dx #" .. i)
		T.eq(p4_s[i][2], p4g_s[i][2], "same seed dy #" .. i)
		T.eq(p4_s[i][3], p4g_s[i][3], "same seed dz #" .. i)
	end
	local _, p4_nodes = build(p4_a)
	local _, p4g_nodes = build(p4g_a)
	local n4, n4g = 0, 0
	for _ in pairs(p4_nodes) do n4 = n4 + 1 end
	for _ in pairs(p4g_nodes) do n4g = n4g + 1 end
	T.eq(n4g, 2 * n4, "weave_tiles (p4g) genuinely doubles pinwheel_tiles (p4) pattern")
end)

T.run("the counts the showcase text gives are right", function()
	local _, _, k = build(L.area(content, "kaleidoscope"))
	T.eq(k[1], 48, "yellow, general position")
	T.eq(k[2], 8, "green, on a 3-fold axis")
	T.eq(k[3], 6, "red, on a 4-fold axis")
	local _, _, d = build(L.area(content, "diagonal_cube"))
	T.eq(d[1], 3, "cyan hook")
	T.eq(d[4], 1, "white block on the 3-fold axis")
	local _, _, t = build(L.area(content, "twin_mirrors"))
	T.eq(t[1], 4, "seat")
	local _, _, b = build(L.area(content, "bar_three_room"))
	T.eq(b[1], 6, "-3 hook")
	local _, _, m = build(L.area(content, "rotoinversion_room"))
	T.eq(m[1], 4, "-4 hook")
	local _, _, f = build(L.area(content, "fourfold_tower"))
	T.eq(f[9], 4, "sail")
	local _, _, p = build(L.area(content, "mirror_plaza"))
	local body, wing = 0, 0
	for _, c in ipairs(p) do if c == 1 then body = body + 1 else wing = wing + 1 end end
	T.ok(body > 0 and wing > 0, "butterfly has a body on the mirror and wings off it")
end)

T.run("the -4 copies alternate up and down", function()
	local a = L.area(content, "rotoinversion_room")
	local r = S.region(L.region_spec(a))
	local seed = L.showcase_blocks(a)[1]
	local up, down = 0, 0
	for _, im in ipairs(S.images(r, r.min[1] + seed[1], r.min[2] + seed[2], r.min[3] + seed[3])) do
		if im.y - r.min[2] > 7 then up = up + 1 else down = down + 1 end
	end
	T.eq(up, 2) T.eq(down, 2)
end)

T.finish()
