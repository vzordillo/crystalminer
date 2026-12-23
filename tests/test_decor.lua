package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local L = require("lessons")
local content = require("content")
local D = require("decor")
local WB = require("world_builds")
local SG = require("signs")
local T = require("testlib")

print("decor")

local regions = {}
for _, a in ipairs(content.regions) do
	regions[#regions + 1] = { id = a.id, r = S.region(L.region_spec(a)), style = a.style }
end

local placements = {}
for _, e in ipairs(regions) do
	for _, p in ipairs(D.region(e.r, e.style)) do p.from = e.id .. " architecture"; placements[#placements + 1] = p end
	for _, p in ipairs(D.island(e.r, e.style)) do p.from = e.id .. " landscape"; placements[#placements + 1] = p end
end

T.run("every region has a known style", function()
	for _, e in ipairs(regions) do T.ok(D.STYLES[e.style], e.id .. " style " .. tostring(e.style)) end
end)

T.run("no decoration enters a build space or its border, below the roofs", function()
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		for _, p in ipairs(placements) do
			local inside = p.x >= b.x0 - 1 and p.x <= b.x1 + 1 and p.z >= b.z0 - 1 and p.z <= b.z1 + 1
			T.ok(not (inside and p.y <= b.y1 + 1), p.n .. " from " .. p.from .. " at " .. p.x .. "," .. p.y .. "," .. p.z .. " is inside " .. e.id)
		end
	end
end)

T.run("the arrival plaza, the arch and the path to each region are clear", function()
	local solid = {}
	for _, p in ipairs(placements) do if p.y >= 1 then solid[p.x .. "," .. p.y .. "," .. p.z] = p.from end end
	for _, e in ipairs(regions) do
		local b, pl = D.extent(e.r), D.plaza(e.r)
		for x = pl.x0, pl.x1 do
			for z = pl.z0, pl.z1 do
				for y = 1, 6 do T.ok(not solid[x .. "," .. y .. "," .. z], e.id .. " plaza blocked by " .. tostring(solid[x .. "," .. y .. "," .. z])) end
			end
		end
		for z = pl.z1, b.z0 - 2 do
			for x = b.cx - 2, b.cx + 2 do
				for y = 1, 3 do T.ok(not solid[x .. "," .. y .. "," .. z], e.id .. " approach blocked at " .. x .. "," .. y .. "," .. z) end
			end
		end
	end
end)

T.run("worlds do not touch each other or the museum", function()
	local boxes = {}
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local cz = math.floor((b.z0 + b.z1) / 2)
		boxes[#boxes + 1] = { e.id, b.cx - D.ISLAND_RADIUS - 3, b.cx + D.ISLAND_RADIUS + 3, math.min(cz - D.ISLAND_RADIUS, D.plaza(e.r).z0) - 3, cz + D.ISLAND_RADIUS + 3 }
	end
	boxes[#boxes + 1] = { "museum_campus", -128, 128, -122, 142 }
	for i = 1, #boxes do
		for j = i + 1, #boxes do
			local a, c = boxes[i], boxes[j]
			T.ok(a[3] < c[2] or c[3] < a[2] or a[5] < c[4] or c[5] < a[4], a[1] .. " overlaps " .. c[1])
		end
	end
end)

T.run("decorations of different worlds do not collide", function()
	local owner = {}
	for _, p in ipairs(placements) do
		local k = p.x .. "," .. p.y .. "," .. p.z
		local world = p.from:match("^(%S+)")
		if owner[k] and owner[k] ~= world and p.y >= 1 then error(k .. ": " .. owner[k] .. " and " .. world) end
		owner[k] = owner[k] or world
	end
end)

T.run("every world has trees and crystal formations", function()
	for _, e in ipairs(regions) do
		local _, counts = D.island(e.r, e.style)
		T.ok(counts.trees >= 8, e.id .. " trees " .. counts.trees)
		T.ok(counts.formations >= 10, e.id .. " formations " .. counts.formations)
	end
end)

local VALID_NODES = {}
for _, n in ipairs({
	-- Existing scenery & furniture nodes (init.lua, furniture.lua)
	"stone_brick", "slate", "slate_tile", "slate_grid", "slate_pillar", "plaza", "pillar",
	"plaster", "brick", "path", "marble", "planks", "bark", "leaves", "hedge", "fence",
	"lamp", "light_strip", "roof_glass", "glass", "carpet", "bench", "pot", "plant", "post",
	"flower_pink", "flower_blue", "flower_white",
	"crystal_cyan", "crystal_purple", "crystal_pink",
	"crystal_block_cyan", "crystal_block_purple", "crystal_block_pink",
	"tier_lamp_1", "tier_lamp_2", "tier_lamp_3", "tier_lamp_4",
	-- New scenery nodes (scenery_nodes.lua)
	"bookshelf", "lectern", "chalkboard", "water_tile",
	"mosaic_2", "mosaic_3", "mosaic_4", "mosaic_6",
	"table", "chair_node", "lantern", "brick_warm", "wood_beam", "topiary",
	"rug_teal", "rug_amber", "display_case",
	"crystal_amber", "crystal_emerald", "crystal_block_amber", "crystal_block_emerald",
	"copper_roof", "cafe_counter",
}) do VALID_NODES[n] = true end

local VALID_BOOKS = {}
for _, id in ipairs({
	"museum_primer", "chirality_hands", "symmetry_cheat_sheet", "timeline_footnotes",
	"space_groups_guide", "portal_field_guide", "space_groups_230", "pentagon_tile_tragedy",
	"bragg_dinner_table", "mirror_inversion_riddles", "hauy_dropped_calcite",
	"shechtman_impossible_spot", "xray_invisible_atoms", "field_guide_habits",
}) do VALID_BOOKS[id] = true end

T.run("all 23 worlds generate non-empty, spatially valid world_builds", function()
	T.eq(#regions, 23, "23 symmetry worlds")
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local pl = D.plaza(e.r)
		local reach = D.REACH[e.style or "cube"] or 5
		local cz = math.floor((b.z0 + b.z1) / 2)
		T.eq(WB.resolve(b), e.id, "WB.resolve resolves " .. e.id)
		local wb = WB.build(e.id, b, reach, pl)
		T.ok(#wb.placements >= 40, e.id .. " has rich world_builds placements (" .. #wb.placements .. ")")
		T.ok(#wb.keep >= 1, e.id .. " reserves keep-out boxes")
		T.ok(#wb.signs >= 1, e.id .. " has themed signs")
		local seen = {}
		for _, p in ipairs(wb.placements) do
			T.ok(VALID_NODES[p.n], e.id .. " uses valid node " .. tostring(p.n))
			-- Stay inside [b.cx-44..b.cx+44] x [cz-44..cz+44] and vertical world_box limits.
			T.ok(p.x >= b.cx - 44 and p.x <= b.cx + 44, e.id .. " x out of safe island: " .. p.x)
			T.ok(p.z >= cz - 44 and p.z <= cz + 44, e.id .. " z out of safe island: " .. p.z)
			T.ok(p.y >= 0 and p.y <= b.y1 + 10, e.id .. " y out of world_box: " .. p.y)
			-- Clear of build box + border + reach + 3.
			local in_reg = p.x >= b.x0 - reach - 3 and p.x <= b.x1 + reach + 3
				and p.z >= b.z0 - reach - 3 and p.z <= b.z1 + reach + 3
			T.ok(not in_reg, e.id .. " placement enters region+reach+3 at " .. p.x .. "," .. p.z)
			-- Clear of arrival plaza + 3 (also keeps world NPC plaza edges unobstructed).
			local in_plaza = p.x >= pl.x0 - 3 and p.x <= pl.x1 + 3
				and p.z >= pl.z0 - 3 and p.z <= pl.z1 + 3
			T.ok(not in_plaza, e.id .. " placement enters plaza+3 at " .. p.x .. "," .. p.z)
			-- Clear of approach corridor.
			local in_approach = p.x >= b.cx - 7 and p.x <= b.cx + 7 and p.z >= pl.z0 and p.z <= b.z0
			T.ok(not in_approach, e.id .. " placement enters approach at " .. p.x .. "," .. p.z)
			-- Strict 1-node-per-voxel uniqueness.
			local k = p.x .. "," .. p.y .. "," .. p.z
			T.ok(not seen[k], e.id .. " duplicate voxel at " .. k)
			seen[k] = p.n
		end
		-- Every lectern has a valid book_id and matching lectern placement.
		for _, l in ipairs(wb.lecterns) do
			T.ok(VALID_BOOKS[l.book_id], e.id .. " unknown book_id " .. tostring(l.book_id))
			T.eq(seen[l.x .. "," .. l.y .. "," .. l.z], "lectern", e.id .. " lectern placement missing")
			T.ok(not (l.infotext or ""):find("CrystalMiner"), e.id .. " lectern infotext casing")
			T.ok(not (l.infotext or ""):find("Crystalminer"), e.id .. " lectern infotext casing")
		end
		-- Every wall sign has full 3D solid backing (width x height), clear 2-block corridor, and bottom >= 0.50.
		local TANG = { n = { 1, 0 }, s = { 1, 0 }, e = { 0, 1 }, w = { 0, 1 } }
		for _, s in ipairs(wb.signs) do
			if s.wall then
				local _, fits, sw, sh = SG.texture(s.format, s.text, s.opts)
				T.ok(fits, e.id .. " wall sign fits")
				local wn, hn = sw / SG.PX, sh / SG.PX
				local d, t = SG.DIR[s.dir], TANG[s.dir]
				T.ok(d ~= nil, e.id .. " invalid sign dir " .. tostring(s.dir))
				local px, py, pz = s.wall.x, s.wall.y + (s.dy or 0), s.wall.z
				local bot, top = py - hn / 2, py + hn / 2
				T.ok(bot >= 0.50, string.format("%s wall sign clips floor (bot=%.2f)", e.id, bot))
				local y0 = math.floor(bot + 0.5 + 1e-6)
				local y1 = math.floor(top + 0.5 - 1e-6)
				local cx_t = (t[1] ~= 0) and px or pz
				local c0 = math.floor(cx_t - wn / 2 + 0.5 + 1e-6)
				local c1 = math.floor(cx_t + wn / 2 + 0.5 - 1e-6)
				for c = c0, c1 do
					local bx = (t[1] ~= 0) and c or math.floor(px + 0.5)
					local bz = (t[2] ~= 0) and c or math.floor(pz + 0.5)
					for yy = y0, y1 do
						local back = seen[bx .. "," .. yy .. "," .. bz]
						T.ok(back ~= nil and back ~= "roof_glass",
							string.format("%s wall sign unbacked at %d,%d,%d (%s)", e.id, bx, yy, bz, tostring(back)))
						for depth = 1, 2 do
							local fx, fz = bx + d.x * depth, bz + d.z * depth
							local front = seen[fx .. "," .. yy .. "," .. fz]
							T.ok(front == nil,
								string.format("%s wall sign blocked at depth %d (%d,%d,%d)=%s", e.id, depth, fx, yy, fz, tostring(front)))
						end
					end
				end
			end
		end
	end
end)

T.run("WB.meta attaches interactive metadata across all 23 worlds with zero Mystery Lab spoilers", function()
	local total_meta, books_tagged, chalk_tagged, cafe_tagged, vitrines_tagged = 0, 0, 0, 0, 0
	local mystery_notebook_tagged = 0
	local mystery_forbidden = {
		"4/m", "four%-fold", "fourfold", "4%-fold", "tetragonal",
		"horizontal mirror", "mirror plane", "mirror", "inversion",
		"quarter turn", "90°", "90 deg", "order 8", "8 copies", "eight",
	}
	for _, e in ipairs(regions) do
		local b = D.extent(e.r)
		local reach = D.REACH[e.style or "cube"] or 5
		local pl = D.plaza(e.r)
		local wb = WB.build(e.id, b, reach, pl)
		local meta_list = WB.meta(e.id, b, reach, pl)
		T.eq(#meta_list, #wb.meta, e.id .. " WB.meta matches wb.meta")
		local by_pos, meta_by_pos = {}, {}
		for _, p in ipairs(wb.placements) do by_pos[p.x .. "," .. p.y .. "," .. p.z] = p.n end
		for _, m in ipairs(meta_list) do
			total_meta = total_meta + 1
			local k = m.x .. "," .. m.y .. "," .. m.z
			local node_name = by_pos[k]
			T.ok(node_name ~= nil, e.id .. " meta entry has placement at " .. k)
			T.ok(type(m.fields.infotext) == "string" and #m.fields.infotext > 0, e.id .. " meta infotext at " .. k)
			meta_by_pos[k] = m.fields
			if e.id == "mystery_lab" then
				for mk, mv in pairs(m.fields) do
					local low = tostring(mv):lower()
					for _, pat in ipairs(mystery_forbidden) do
						T.ok(not low:find(pat), "mystery_lab meta " .. mk .. " leaked '" .. pat .. "': " .. tostring(mv))
					end
				end
			end
		end
		for _, p in ipairs(wb.placements) do
			local k = p.x .. "," .. p.y .. "," .. p.z
			local fm = meta_by_pos[k]
			if p.n == "bookshelf" then
				T.ok(fm and VALID_BOOKS[fm.book_id] and type(fm.shelf_name) == "string" and #fm.shelf_name > 0,
					e.id .. " bookshelf meta at " .. k)
				books_tagged = books_tagged + 1
			elseif p.n == "chalkboard" then
				if e.id == "mystery_lab" then
					T.ok(fm and fm.interact == "mystery_notebook", "mystery_lab chalkboard opens mystery_notebook")
					mystery_notebook_tagged = mystery_notebook_tagged + 1
				else
					T.ok(fm and fm.interact == "bragg_lab", e.id .. " chalkboard opens bragg_lab")
					chalk_tagged = chalk_tagged + 1
				end
			elseif p.n == "cafe_counter" then
				T.ok(fm and fm.interact == "cafe_menu", e.id .. " cafe_counter opens cafe_menu")
				cafe_tagged = cafe_tagged + 1
			elseif p.n == "display_case" then
				T.ok(fm and fm.interact == "specimen" and type(fm.specimen) == "string" and #fm.specimen > 0,
					e.id .. " display_case vitrine specimen at " .. k)
				vitrines_tagged = vitrines_tagged + 1
			end
		end
	end
	T.ok(total_meta >= 100, "tagged " .. total_meta .. " world_builds interactive nodes")
	T.ok(books_tagged >= 50, "bookshelves tagged (" .. books_tagged .. ")")
	T.ok(chalk_tagged >= 6, "chalkboards tagged (" .. chalk_tagged .. ")")
	T.ok(cafe_tagged >= 15, "cafe counters tagged (" .. cafe_tagged .. ")")
	T.ok(vitrines_tagged >= 20, "display cases tagged (" .. vitrines_tagged .. ")")
	T.eq(mystery_notebook_tagged, 1, "mystery_lab chalkboard tagged for detective notebook")
end)

local SIGN_LIMIT = { plaque = { 384, 192 }, panel = { 576, 384 }, board = { 768, 576 }, banner = { 768, 192 }, label = { 192, 96 } }

T.run("every world_builds sign fits SG.texture() with 0 missing glyphs and lowercase crystalminer", function()
	local total = 0
	for _, e in ipairs(regions) do
		local extras = D.world_extras(e.r, e.style)
		T.ok(#extras.signs >= 1, e.id .. " extras has signs")
		for idx, s in ipairs(extras.signs) do
			total = total + 1
			local label = e.id .. " sign #" .. idx
			local tex, fits, w, h = SG.texture(s.format, s.text, s.opts)
			T.ok(fits, label .. " does not fit " .. tostring(s.format) .. ": " .. s.text)
			T.ok(w <= SIGN_LIMIT[s.format][1] and h <= SIGN_LIMIT[s.format][2], label .. " exceeds format bounds")
			T.ok(#tex < 60000, label .. " texture size " .. #tex)
			local stripped = s.text:gsub("%?", ""):gsub("\n", " ")
			for _, cp in ipairs(SG.codepoints(stripped)) do
				T.ok(cp ~= 63, label .. " has missing glyph in: " .. s.text)
			end
			T.ok(not s.text:find("CrystalMiner"), label .. " must spell crystalminer lowercase")
			T.ok(not s.text:find("Crystalminer"), label .. " must spell crystalminer lowercase")
		end
	end
	T.ok(total >= 40, "verified " .. total .. " world_builds signs")
end)

T.run("mystery_lab world_builds signs and placements contain zero symmetry leaks", function()
	local ml
	for _, e in ipairs(regions) do if e.id == "mystery_lab" then ml = e; break end end
	T.ok(ml ~= nil, "mystery_lab region exists")
	local b = D.extent(ml.r)
	local wb = WB.build(ml.id, b, D.REACH[ml.style], D.plaza(ml.r))
	local forbidden = {
		"4/m", "four%-fold", "fourfold", "4%-fold", "tetragonal",
		"horizontal mirror", "mirror plane", "mirror", "inversion",
		"quarter turn", "90°", "90 deg", "order 8", "8 copies", "eight",
	}
	for idx, s in ipairs(wb.signs) do
		local low = s.text:lower()
		for _, pat in ipairs(forbidden) do
			T.ok(not low:find(pat), "mystery_lab sign #" .. idx .. " leaked '" .. pat .. "': " .. s.text)
		end
	end
	T.eq(#wb.lecterns, 0, "mystery_lab has no spoiler lecterns")
	for _, p in ipairs(wb.placements) do
		T.ok(not p.n:find("^mosaic_"), "mystery_lab uses neutral geometry without " .. p.n)
	end
end)

T.run("key crystallographic and mathematical symmetries in world_builds", function()
	local by_id = {}
	for _, e in ipairs(regions) do by_id[e.id] = e end
	-- 1. mirror_plaza East & West twin gazebos have exact x-mirror symmetry with identical colours.
	local mp = by_id.mirror_plaza
	local mpb = D.extent(mp.r)
	local mp_wb = WB.build("mirror_plaza", mpb, D.REACH[mp.style], D.plaza(mp.r))
	local mp_map = {}
	for _, p in ipairs(mp_wb.placements) do mp_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local checked_mirror = 0
	for _, p in ipairs(mp_wb.placements) do
		if p.x < mpb.cx - 20 then
			local mx = 2 * mpb.cx - p.x
			local twin = mp_map[mx .. "," .. p.y .. "," .. p.z]
			T.ok(twin ~= nil, "mirror_plaza missing mirror twin at " .. mx .. "," .. p.y .. "," .. p.z)
			T.eq(twin.n, p.n, "mirror_plaza colour/node preserved across m at " .. mx .. "," .. p.y .. "," .. p.z)
			checked_mirror = checked_mirror + 1
		end
	end
	T.ok(checked_mirror >= 200, "mirror_plaza checked " .. checked_mirror .. " mirrored blocks")
	-- 2. translation_hall East kiosks repeat identically every +10 in z.
	local th = by_id.translation_hall
	local thb = D.extent(th.r)
	local th_wb = WB.build("translation_hall", thb, D.REACH[th.style], D.plaza(th.r))
	local th_map = {}
	for _, p in ipairs(th_wb.placements) do th_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local th_cz = math.floor((thb.z0 + thb.z1) / 2)
	local checked_trans = 0
	for _, p in ipairs(th_wb.placements) do
		if p.x > thb.cx + 20 and p.z >= th_cz - 13 and p.z <= th_cz - 7 then
			for _, shift in ipairs({ 10, 20 }) do
				local img = th_map[p.x .. "," .. p.y .. "," .. (p.z + shift)]
				T.ok(img ~= nil and img.n == p.n, "translation_hall kiosk shift +" .. shift .. " mismatch for " .. p.n)
			end
			checked_trans = checked_trans + 1
		end
	end
	T.ok(checked_trans >= 80, "translation_hall checked " .. checked_trans .. " translated blocks")
	-- 3. impossible_room carries exact periodic-lattice wording and pentagon_tile_tragedy lectern.
	local ir = by_id.impossible_room
	local ir_ex = D.world_extras(ir.r, ir.style, ir.id)
	local found_exact = false
	for _, s in ipairs(ir_ex.signs) do
		if s.text:find("Periodic lattices allow only 1-, 2-, 3-, 4-, and 6-fold axes. A 3D cubic block grid drops 6-fold too.", 1, true) then
			found_exact = true
		end
	end
	T.ok(found_exact, "impossible_room has exact periodic-lattice wording")
	T.eq(ir_ex.lecterns[1].book_id, "pentagon_tile_tragedy", "impossible_room lectern book")
	-- 4. twin_mirrors 4 corner cloister alcoves have exact mm2 symmetry across x = cx and z = cz.
	local tm = by_id.twin_mirrors
	local tmb = D.extent(tm.r)
	local tm_cz = math.floor((tmb.z0 + tmb.z1) / 2)
	local tm_wb = WB.build("twin_mirrors", tmb, D.REACH[tm.style], D.plaza(tm.r))
	local tm_map = {}
	for _, p in ipairs(tm_wb.placements) do tm_map[p.x .. "," .. p.y .. "," .. p.z] = p end
	local checked_mm2 = 0
	for _, p in ipairs(tm_wb.placements) do
		if p.x <= tmb.cx - 25 and p.z >= tm_cz + 25 then
			local mx, mz = 2 * tmb.cx - p.x, 2 * tm_cz - p.z
			T.eq(tm_map[mx .. "," .. p.y .. "," .. p.z].n, p.n, "twin_mirrors NE mirror match")
			T.eq(tm_map[p.x .. "," .. p.y .. "," .. mz].n, p.n, "twin_mirrors SW mirror match")
			T.eq(tm_map[mx .. "," .. p.y .. "," .. mz].n, p.n, "twin_mirrors SE 2-fold match")
			checked_mm2 = checked_mm2 + 1
		end
	end
	T.ok(checked_mm2 >= 150, "twin_mirrors checked " .. checked_mm2 .. " mm2 blocks")
	-- 5. fourfold_tower & pinwheel_tiles chiral pinwheel beds detect as exact point group 4.
	for _, pid in ipairs({ "fourfold_tower", "pinwheel_tiles" }) do
		local pe = by_id[pid]
		local pb = D.extent(pe.r)
		local pwb = WB.build(pid, pb, D.REACH[pe.style], D.plaza(pe.r))
		local keys = {}
		local xlo = (pid == "fourfold_tower") and (pb.cx + 24) or (pb.x1 + D.REACH[pe.style] + 6)
		local xhi = (pid == "fourfold_tower") and (pb.cx + 34) or (pb.x1 + D.REACH[pe.style] + 14)
		for _, p in ipairs(pwb.placements) do
			if p.x >= xlo and p.x <= xhi and p.y >= 1 then
				keys[(2 * p.x + 1) .. "," .. (2 * p.y + 1) .. "," .. (2 * p.z + 1)] = p.n
			end
		end
		local det = S.detect(keys)
		T.eq(S.identify(det).symbol, "4", pid .. " chiral pinwheel exact point group 4")
		T.eq(#det.ops, 4, pid .. " chiral pinwheel order 4")
	end
end)

T.run("worlds.lua places world_builds signs, attaches lectern metadata, and clears stale signs", function()
	local nodes, metas, entities = {}, {}, {}
	local function pkey(p) return p.x .. "," .. p.y .. "," .. p.z end
	local placed_signs, cleared_stale = 0, false
	local stale_obj = {
		removed = false,
		get_luaentity = function() return { name = "crystalminer:sign" } end,
		get_pos = function() return { x = 880, y = 2, z = 720 } end,
		remove = function(self) self.removed = true; cleared_stale = true end,
	}
	entities[1] = stale_obj
	local ir
	for _, a in ipairs(content.regions) do if a.id == "impossible_room" then ir = a; break end end
	local live = { area = ir, region = S.region(L.region_spec(ir)), symbol = ir.symbol }
	local cm = {
		content = content, D = D, L = L, GROUND_Y = 0,
		GUIDES = require("guides"),
		regions = { live },
		on_build = {}, on_clear = {},
		load_region = function() end,
		world_box = function(lv)
			local b = D.extent(lv.region)
			local cz = math.floor((b.z0 + b.z1) / 2)
			return { min = { b.cx - 54, -1, cz - 54 }, size = { 109, 30, 109 } }
		end,
		SG = {
			on_wall = function() placed_signs = placed_signs + 1 end,
			place = function() placed_signs = placed_signs + 1 end,
		},
	}
	local env = setmetatable({
		crystalminer = cm,
		core = {
			set_node = function(pos, node) nodes[pkey(pos)] = node end,
			get_node = function(pos) return nodes[pkey(pos)] or { name = "air", param2 = 0 } end,
			get_meta = function(pos)
				local k = pkey(pos)
				metas[k] = metas[k] or { kv = {}, set_string = function(self, mk, mv) self.kv[mk] = mv end }
				return metas[k]
			end,
			get_objects_inside_radius = function() return entities end,
		},
	}, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/worlds.lua")), env)()
	T.eq(#cm.on_clear, 1, "worlds.lua registers on_clear")
	T.eq(#cm.on_build, 1, "worlds.lua registers on_build")
	cm.on_clear[1]()
	T.ok(cleared_stale, "on_clear removes stale world signs")
	cm.on_build[1]()
	local ex = D.world_extras(live.region, live.area.style, live.area.id)
	-- 4 standard plaza/arch/portal signs + all world_builds signs.
	T.eq(placed_signs, 4 + #ex.signs, "places all world_builds signs alongside standard signs")
	T.eq(#ex.lecterns, 1, "impossible_room has 1 lectern")
	local l = ex.lecterns[1]
	local lm = metas[l.x .. "," .. l.y .. "," .. l.z]
	T.ok(lm ~= nil, "lectern metadata attached")
	T.eq(lm.kv.book_id, "pentagon_tile_tragedy", "lectern book_id metadata")
	T.ok(type(lm.kv.infotext) == "string" and #lm.kv.infotext > 0, "lectern infotext metadata")
	-- Verify worlds.lua also applies WB.meta onto impossible_room's bookshelves, chalkboard, and vitrine.
	local b = D.extent(live.region)
	local wm = WB.meta(live.area.id, b, D.REACH[live.area.style], D.plaza(live.region))
	T.ok(#wm >= 6, "impossible_room has interactive world metadata (" .. #wm .. ")")
	for _, m in ipairs(wm) do
		local got = metas[m.x .. "," .. m.y .. "," .. m.z]
		T.ok(got ~= nil, "worlds.lua applied meta at " .. m.x .. "," .. m.y .. "," .. m.z)
		for k, v in pairs(m.fields) do
			T.eq(got.kv[k], v, "worlds.lua meta field " .. k)
		end
	end
end)

T.finish()
