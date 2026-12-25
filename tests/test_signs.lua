-- Every sign in the game: its text fits its sign, every character has a glyph, and the texture
-- string stays well below Luanti's limit.
package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local L = require("lessons")
local S = require("symmetry")
local D = require("decor")
local CL = require("campus_layout")
local content = require("content")
local SG = require("signs")
local GD = require("guides")
local T = require("testlib")

print("signs")

local LB, W = content.lobby, content.worlds

-- Luanti clears an entity texture longer than 65535 bytes (ObjectProperties::validate, which
-- serialises textures with serializeString16). Keep a margin.
local MAX_TEXTURE = 60000

--- Every sign the game builds, as { format, text, where, opts }, mirroring lobby.lua, worlds.lua,
-- museum.lua and furniture.lua.
local function all_signs()
	local out = {}
	local function add(format, text, where, opts) out[#out + 1] = { format, text, where, opts } end
	-- Banners over the doorways (lobby.lua) and the information desk (furniture.lua).
	for _, b in ipairs({
		"# MUSEUM OF CRYSTALS AND SYMMETRY\nWelcome. The doors open with a click.",
		"# GALLERY 1\nFour kinds of symmetry", "# WORKSHOP\nThe Try-it Pad", "# VISITOR INFORMATION\nHow to explore · Ask Prism, the AI tutor",
		"# GALLERY 2\nA history of crystallography", "# GALLERY 3\nCrystals at the atomic scale",
		"# FOYER\nWay out, welcome and map", "# PORTAL HALL\nTo the symmetry worlds",
		content.tutor.desk,
	}) do add("banner", b, "banner " .. b:match("^# ([^\n]*)")) end
	for _, k in ipairs({ "welcome", "information", "workshop", "gallery1", "gallery2", "gallery3", "portals" }) do
		add("board", LB[k], k)
	end
	add("board", GD.board_text(GD.tryit_pad), "Try-it Pad board")
	add("board", GD.board_text(GD.symmetry_gate), "Gallery 1 board")
	add("board", GD.howto, "how to")
	local words = { "# Words to know" }
	for i = 1, 9 do words[#words + 1] = content.glossary[i] end
	add("board", table.concat(words, "\n"), "words to know")
	for _, l in ipairs({ "A", "B", "C", "D" }) do add("panel", string.format(LB.display, l), "display " .. l) end
	for _, h in ipairs(LB.history) do add("panel", "# " .. h.year .. "  " .. h.who .. "\n" .. h.text, "history " .. h.year) end
	add("plaque", "# Haüy's idea, in blocks\nIdentical cubes, stacked, make an octahedron with stepped faces. From far away the steps vanish and the faces look flat.", "Haüy")
	for _, ex in ipairs(content.museum.exhibits) do add("panel", "# " .. ex.name .. "\n" .. table.concat(ex.facts, " "), ex.id) end
	for _, a in ipairs(content.regions) do
		local idea = ((a.explain or {})[a.tier] or {})[1] or ""
		add("plaque", "# " .. a.name .. "\n## Symmetry " .. a.symbol .. " · tier " .. a.tier .. "\n" .. idea, "portal " .. a.id,
			{ tier = a.tier })
		-- The world's main board (worlds.lua info_text): the guide if there is one, else the explanation.
		local board
		if GD[a.id] then
			board = GD.board_text(GD[a.id])
			if a.tier > 0 then board = board .. "\n\n" .. string.format(W.locked, a.tier) end
		else
			local lines = { "# " .. a.name, "## Symmetry " .. a.symbol .. " · tier " .. a.tier, "" }
			for _, l in ipairs(L.explanation(a, a.tier)) do lines[#lines + 1] = l end
			lines[#lines + 1] = ""
			lines[#lines + 1] = string.format(W.locked, a.tier)
			board = table.concat(lines, "\n")
		end
		add("board", board, "board " .. a.id)
		add("banner", "# " .. a.name:upper() .. "\nSymmetry " .. a.symbol .. " · tier " .. a.tier, "arch " .. a.id,
			{ tier = a.tier })
	end
	add("banner", "# TIER 1\nFirst symmetries", "portal tier 1", { tier = 1 })
	add("banner", "# TIER 2\nCombining symmetries", "portal tier 2", { tier = 2 })
	add("banner", "# TIER 3\nCubic and rotoinversion", "portal tier 3", { tier = 3 })
	add("banner", "# TIER 4\nLattices, tiles and Free Lab", "portal tier 4", { tier = 4 })
	for _, sc in ipairs(require("sculptures").list) do add("plaque", sc.plaque, "sculpture " .. sc.id) end
	-- Interior furniture plaques (furniture.lua: Help & AI Support Desk, The Unit Cell Shop).
	do
		local fcm = {
			GROUND_Y = 0,
			content = content,
			lobby = { Z0 = -50 },
			SG = { on_wall = function() end, place = function() end, place_picture = function() end },
			node_sounds = function() return {} end,
			on_build = {},
			when_ready = function() end,
			load = function(n) return require(n) end,
		}
		local fenv = setmetatable({
			crystalminer = fcm,
			core = { register_node = function() end },
		}, { __index = _G })
		setfenv(assert(loadfile("mods/crystalminer/furniture.lua")), fenv)()
		for _, pq in ipairs(fcm.interior_plaques or {}) do
			add(pq.format, pq.text, "interior " .. (pq.id or "plaque"), pq.opts)
		end
	end
	-- Campus signs (campus_layout.lua).
	for i, s in ipairs(CL.build_plan().signs or {}) do
		add(s.format, s.text, "campus " .. (s.id or tostring(i)), s.opts)
	end
	-- World-build signs across all 23 symmetry worlds (world_builds.lua via decor.lua).
	for _, a in ipairs(content.regions) do
		local reg = S.region(L.region_spec(a, a.generators))
		local extras = D.world_extras(reg, a.style, a.id)
		for i, s in ipairs(extras.signs or {}) do
			add(s.format, s.text, "world_build " .. a.id .. " #" .. i, s.opts)
		end
	end
	add("plaque", "# YOUR SHAPE\nBuild your shape in this box.", "pad build")
	add("plaque", "# COPY\nThe lever's copy appears here.", "pad copy")
	for _, w in ipairs({ "T\nslide", "R\nturn half a turn", "M\nmirror", "I\nthrough the centre" }) do
		add("label", "# " .. w, "lever " .. w:sub(1, 1))
	end
	add("plaque", "# To the museum\nPunch the portal to go back to the Portal Hall.", "portal back")
	return out
end

-- Largest size of each format before the redesign: no sign may grow (they hang between pillars,
-- under lintels and just above the floor).
local LIMIT = { plaque = { 384, 192 }, panel = { 576, 384 }, board = { 768, 576 }, banner = { 768, 192 }, label = { 192, 96 } }

T.run("every sign's text fits its sign, which is no larger than before", function()
	for _, s in ipairs(all_signs()) do
		local _, fits, w, h = SG.texture(s[1], s[2], s[4])
		T.ok(fits, s[3] .. " does not fit a " .. s[1])
		T.ok(w <= LIMIT[s[1]][1] and h <= LIMIT[s[1]][2], s[3] .. " is larger than a " .. s[1] .. " used to be")
		T.eq(h % SG.STEP, 0, s[3] .. ": height on the grid")
	end
end)

T.run("every texture string is far below Luanti's 65535-byte limit (day and night)", function()
	for _, s in ipairs(all_signs()) do
		local day_tex, day_fits, dw, dh = SG.texture(s[1], s[2], s[4])
		T.ok(#day_tex < MAX_TEXTURE, s[3] .. ": day texture string of " .. #day_tex .. " bytes")
		T.ok(day_tex:sub(1, 9) == "[combine:", s[3] .. ": day texture is pure [combine:")
		T.ok(not day_tex:find("%[colorize:", 1), s[3] .. ": day texture has no [colorize")
		local nopts = { theme = "night" }
		if type(s[4]) == "table" then
			for k, v in pairs(s[4]) do nopts[k] = v end
		end
		local night_tex, night_fits, nw, nh = SG.texture(s[1], s[2], nopts)
		T.eq(night_fits, day_fits, s[3] .. ": night fits matches day")
		T.eq(nw, dw, s[3] .. ": night width matches day")
		T.eq(nh, dh, s[3] .. ": night height matches day")
		T.ok(#night_tex < MAX_TEXTURE, s[3] .. ": night texture string of " .. #night_tex .. " bytes")
		T.ok(night_tex:sub(1, #"crystalminer_nsign_") == "crystalminer_nsign_", s[3] .. ": night texture uses nsign base")
	end
end)

T.run("every character on every sign has a glyph and metrics in every set", function()
	for _, s in ipairs(all_signs()) do
		local text = s[2]:gsub("%?", ""):gsub("\n", " ")
		for _, c in ipairs(SG.codepoints(text)) do
			T.ok(c ~= 63, s[3] .. ": a character has no glyph in: " .. s[2]:sub(1, 60))
		end
	end
	for name, set in pairs(SG.METRICS) do
		for c in pairs(SG.METRICS.r20.adv) do
			T.ok(set.adv[c] ~= nil, name .. " has no advance for " .. c)
		end
		for _, c in ipairs({ 8216, 8217, 8722 }) do T.ok(set.adv[c] ~= nil, name .. " lacks " .. c) end
	end
end)

T.run("every image a sign texture names exists (day, night, and all nsign backgrounds)", function()
	local seen = {}   -- each file once: opening files on a shared folder is slow
	local function check_file(name)
		if seen[name] then return end
		seen[name] = true
		local f = io.open("mods/crystalminer/textures/" .. name, "rb")
		T.ok(f ~= nil, "missing texture " .. name)
		if f then f:close() end
	end
	for _, s in ipairs(all_signs()) do
		local tex = SG.texture(s[1], s[2], s[4])
		for name in tex:gmatch("([%w_]+%.png)") do check_file(name) end
		local nopts = { theme = "night" }
		if type(s[4]) == "table" then
			for k, v in pairs(s[4]) do nopts[k] = v end
		end
		local ntex = SG.texture(s[1], s[2], nopts)
		for name in ntex:gmatch("([%w_]+%.png)") do check_file(name) end
	end
	-- Verify every allowed format/height background exists in both day and night sets.
	for fmt, def in pairs(SG.FORMATS) do
		for h = def.minh, def.maxh, SG.STEP do
			check_file("crystalminer_sign_" .. fmt .. "_" .. h .. ".png")
			check_file("crystalminer_nsign_" .. fmt .. "_" .. h .. ".png")
		end
	end
	check_file("crystalminer_sign_rule.png")
	check_file("crystalminer_nsign_rule.png")
	check_file("crystalminer_lectern_top.png")
end)

T.run("wrapping keeps words whole and within the width", function()
	local lines = SG.wrap("r20", "alpha beta gamma delta epsilon", 120)
	T.ok(#lines >= 2, "wraps")
	local words = {}
	for _, l in ipairs(lines) do
		T.ok(l.w <= 120, "line within width")
		words[#words + 1] = string.char(unpack(l.cps))
	end
	T.eq(table.concat(words, " "), "alpha beta gamma delta epsilon", "words kept whole")
	T.eq(SG.measure("r20", SG.codepoints("ii")) < SG.measure("r20", SG.codepoints("MM")), true, "proportional widths")
end)

T.run("SG.layout rebalances 2-line orphan-word titles (< 35% maxw) without altering SG.wrap", function()
	-- SG.wrap remains strictly greedy for body copy and existing unit tests.
	local plaque_maxw = SG.FORMATS.plaque.w - SG.FORMATS.plaque.x0 - SG.FORMATS.plaque.pr
	local banner_maxw = SG.FORMATS.banner.w - 2 * SG.FORMATS.banner.pad

	for _, title in ipairs({
		"Shelf Bravais: 14 Lattices",
		"Shelf 231: Strictly Empty",
		"Help & AI Support Desk",
	}) do
		local raw = SG.wrap("b26", title, plaque_maxw)
		T.eq(#raw, 2, title .. " greedy wrap is 2 lines")
		T.ok(math.floor(raw[2].w) < 0.35 * plaque_maxw, title .. " greedy line 2 is < 35% maxw")
		local bal = SG.wrap_title("b26", title, plaque_maxw)
		T.eq(#bal, 2, title .. " balanced wrap stays 2 lines")
		T.ok(math.abs(bal[1].w - bal[2].w) < math.abs(raw[1].w - raw[2].w),
			title .. " balanced closer to midpoint")
		local has_space = false
		for _, c in ipairs(bal[2].cps) do if c == 32 then has_space = true end end
		T.ok(has_space, title .. " line 2 is no longer a 1-word orphan")
	end

	-- Centred banner title rebalancing ("SYNCHROTRON STORAGE" / "RING" -> "SYNCHROTRON" / "STORAGE RING").
	local syn_raw = SG.wrap("c44", "SYNCHROTRON STORAGE RING", banner_maxw)
	local syn_bal = SG.wrap_title("c44", "SYNCHROTRON STORAGE RING", banner_maxw)
	T.eq(#syn_raw, 2); T.eq(#syn_bal, 2)
	T.ok(math.abs(syn_bal[1].w - syn_bal[2].w) < 20, "SYNCHROTRON / STORAGE RING balanced near midpoint")
	local parts, h, fits = SG.layout("banner", "# SYNCHROTRON STORAGE RING\nTune X-ray keV · Meet Dr. Lin inside")
	T.ok(fits and #parts > 0 and h <= SG.FORMATS.banner.maxh, "SG.layout fits balanced banner")

	-- Titles whose 2nd line is already >= 35% of maxw remain untouched.
	local ok_raw = SG.wrap("b26", "Shelf Habits: Cleavage", plaque_maxw)
	local ok_bal = SG.wrap_title("b26", "Shelf Habits: Cleavage", plaque_maxw)
	T.eq(ok_bal[1].w, ok_raw[1].w, "non-orphan 2-line title unchanged")
end)

T.run("lobby.lua VoxelManip batch matches set_node fallback, upgrades Display A-D panels, lowers Tier banners, and worlds.lua passes arch tier", function()
	local G = assert(loadfile("mods/crystalminer/gate.lua"))(S)
	local function run_lobby(use_vm)
		local map, doors, signs = {}, {}, {}
		local vm_writes, get_node_calls, set_node_calls = 0, 0, 0
		local cids, cid_to_name, next_cid = { ["air"] = 1 }, { [1] = "air" }, 2
		local function cid_of(name)
			if not cids[name] then
				cids[name] = next_cid
				cid_to_name[next_cid] = name
				next_cid = next_cid + 1
			end
			return cids[name]
		end
		-- Pre-seed one display floor tile at (0, 0, -20) to verify set_floor_if_not_display preserves it.
		map["0,0,-20"] = "crystalminer:floor"
		local regions = {}
		for i = 1, 4 do
			local a = content.regions[i]
			regions[i] = { area = a, region = S.region(L.region_spec(a)), symbol = a.symbol }
		end
		local cm = {
			GROUND_Y = 0, content = content, G = G, GUIDES = GD,
			PAD_BUILD = { x = -48, z = -42 }, PAD_RESULT = { x = -40, z = -42 },
			LEVERS = { { x = -46, letter = "T", text = "T: slide" } }, LEVER_Z = -37,
			regions = regions, extra_boxes = {}, on_clear = {}, before_build = {}, on_build = {}, on_teleport = {},
			load_region = function() end,
			fill_fast = function() end,
			place_door = function(pos, along, open, mirror)
				doors[#doors + 1] = string.format("%d,%d,%d:%s:%s:%s", pos.x, pos.y, pos.z, along, tostring(open), tostring(mirror))
				map[pos.x .. "," .. pos.y .. "," .. pos.z] = open and "crystalminer:door_bottom_open" or "crystalminer:door_bottom"
				map[pos.x .. "," .. (pos.y + 1) .. "," .. pos.z] = open and "crystalminer:door_top_open" or "crystalminer:door_top"
			end,
			SG = {
				on_wall = function(wall, dir, fmt, txt, dy, opts)
					signs[#signs + 1] = { wall = wall, dir = dir, fmt = fmt, txt = txt, dy = dy, opts = opts }
				end,
				place = function(pos, dir, fmt, txt, opts)
					signs[#signs + 1] = { pos = pos, dir = dir, fmt = fmt, txt = txt, opts = opts }
				end,
				place_picture = function() end,
			},
		}
		local mock_core = {
			set_node = function(pos, node)
				set_node_calls = set_node_calls + 1
				map[pos.x .. "," .. pos.y .. "," .. pos.z] = node.name
			end,
			get_node = function(pos)
				get_node_calls = get_node_calls + 1
				return { name = map[pos.x .. "," .. pos.y .. "," .. pos.z] or "air" }
			end,
			get_meta = function() return { set_string = function() end } end,
			get_objects_inside_radius = function() return {} end,
		}
		local mock_va
		if use_vm then
			mock_va = {
				new = function(_, o)
					local min_e, max_e = o.MinEdge, o.MaxEdge
					local sx = max_e.x - min_e.x + 1
					local sy = max_e.y - min_e.y + 1
					return {
						index = function(_, x, y, z)
							return (z - min_e.z) * sy * sx + (y - min_e.y) * sx + (x - min_e.x) + 1
						end,
					}
				end,
			}
			mock_core.get_content_id = cid_of
			mock_core.get_voxel_manip = function()
				local emin, emax, area, buf, p2buf
				return {
					read_from_map = function(_, p1, p2)
						emin, emax = p1, p2
						area = mock_va:new({ MinEdge = emin, MaxEdge = emax })
						buf, p2buf = {}, {}
						for z = emin.z, emax.z do
							for y = emin.y, emax.y do
								for x = emin.x, emax.x do
									local vi = area:index(x, y, z)
									buf[vi] = cid_of(map[x .. "," .. y .. "," .. z] or "air")
									p2buf[vi] = 0
								end
							end
						end
						return emin, emax
					end,
					get_data = function() return buf end,
					get_param2_data = function() return p2buf end,
					set_data = function(_, d) buf = d end,
					set_param2_data = function(_, p) p2buf = p end,
					write_to_map = function(_, light)
						T.eq(light, true, "lobby VoxelManip calculates lighting")
						vm_writes = vm_writes + 1
						for z = emin.z, emax.z do
							for y = emin.y, emax.y do
								for x = emin.x, emax.x do
									local nm = cid_to_name[buf[area:index(x, y, z)]] or "air"
									if nm == "air" then map[x .. "," .. y .. "," .. z] = nil else map[x .. "," .. y .. "," .. z] = nm end
								end
							end
						end
					end,
				}
			end
		end
		local saved_va = rawget(_G, "VoxelArea")
		if use_vm then rawset(_G, "VoxelArea", mock_va) else rawset(_G, "VoxelArea", nil) end
		local ok, err = pcall(function()
			local env = setmetatable({ crystalminer = cm, core = mock_core }, { __index = _G })
			setfenv(assert(loadfile("mods/crystalminer/lobby.lua")), env)()
			cm.before_build[1]()
			cm.on_build[1]()
		end)
		rawset(_G, "VoxelArea", saved_va)
		T.ok(ok, "lobby.lua executed cleanly: " .. tostring(err))
		return map, doors, signs, vm_writes, get_node_calls, set_node_calls
	end

	local map_fb, doors_fb, signs_fb = run_lobby(false)
	local map_vm, doors_vm, _, vm_writes, vm_gets, vm_sets = run_lobby(true)
	T.eq(vm_writes, 2, "lobby before_build + build_portals run in 2 VoxelManip writes")
	T.eq(vm_gets, 0, "lobby VoxelManip batch eliminates 34k core.get_node calls")
	T.eq(vm_sets, 49, "only the 7x7 Try-it Pad sign wall in build_signs uses direct set_node (build_portals is VM-batched)")
	T.eq(table.concat(doors_vm, "|"), table.concat(doors_fb, "|"), "doors placed identically after VoxelManip flush")
	T.eq(map_vm["0,0,-20"], "crystalminer:floor", "display floor preserved by VoxelManip pass")
	T.eq(map_vm["-1,1,-50"], "crystalminer:door_bottom", "front door not overwritten by VoxelManip")
	local checked = 0
	for k, v in pairs(map_fb) do
		if v ~= "air" then
			T.eq(map_vm[k], v, "VoxelManip vs fallback mismatch at " .. k)
			checked = checked + 1
		end
	end
	T.ok(checked > 30000, "verified 30k+ museum & portal nodes match 100% between VoxelManip and fallback")

	-- Verify solid_lower_bay eliminates roof_glass behind Foyer south wall plaques (-19..-14, 13..18)
	-- and Gallery 2 west wall 1982 history panel/diagram (z <= 58), and Haüy plinth has y=2 marble frontispiece.
	for _, x in ipairs({ -19, -18, -17, -16, -15, -14, 13, 14, 15, 16, 17, 18 }) do
		for y = 1, 8 do
			T.ok(map_vm[x .. "," .. y .. ",-50"] ~= "crystalminer:roof_glass",
				"Foyer south wall solid backing (no roof_glass) at x=" .. x .. ",y=" .. y)
		end
	end
	for z = 51, 58 do
		for y = 1, 8 do
			T.ok(map_vm["-60," .. y .. "," .. z] ~= "crystalminer:roof_glass",
				"Gallery 2 west wall 1982 bay solid backing (no roof_glass) at z=" .. z .. ",y=" .. y)
		end
	end
	for x = -39, -37 do
		T.eq(map_vm[x .. ",2,19"], "crystalminer:marble", "Haüy plinth y=2 marble frontispiece at x=" .. x)
	end
	local hauy_y
	for _, s in ipairs(signs_fb) do
		if s.txt and s.txt:find("^# Haüy's idea, in blocks\n") then hauy_y = s.wall.y end
	end
	T.eq(hauy_y, 1.32, "Haüy plinth plaque raised to y = 1.32 backed by y=1..2 marble")

	-- Verify Gallery 1 Display A-D use "panel" and Portal Hall TIER 1..4 banners sit at y = 10.0.
	local display_panels, tier_at_10 = 0, 0
	for _, s in ipairs(signs_fb) do
		if s.wall and s.wall.z == -30 and s.dir == "n" and s.txt:find("^# Display [ABCD]\n") then
			T.eq(s.fmt, "panel", "Gallery 1 Display sign upgraded to panel")
			display_panels = display_panels + 1
		elseif s.wall and s.wall.z == 90 and s.txt:find("^# TIER [1234]\n") then
			T.eq(s.wall.y, 10.0, "Portal Hall Tier banner lowered to y = 10.0")
			tier_at_10 = tier_at_10 + 1
		end
	end
	T.eq(display_panels, 4, "all 4 Display A-D wall panels placed")
	T.eq(tier_at_10, 4, "all 4 Portal Hall TIER banners placed at y = 10.0")

	-- Verify worlds.lua passes { tier = live.area.tier } to entrance arch banners.
	local arch_opts
	local a3 = content.regions[11] -- tier 3 region
	local live3 = { area = a3, region = S.region(L.region_spec(a3)), symbol = a3.symbol }
	local wcm = {
		content = content, D = D, L = L, GROUND_Y = 0, GUIDES = GD, regions = { live3 },
		on_build = {}, on_clear = {}, load_region = function() end,
		world_box = function() return { min = { 0, 0, 0 }, size = { 10, 10, 10 } } end,
		SG = {
			on_wall = function(_, dir, fmt, _, _, opts)
				if fmt == "banner" and dir == "s" then arch_opts = opts end
			end,
			place = function() end,
		},
	}
	local wenv = setmetatable({ crystalminer = wcm, core = {
		set_node = function() end,
		get_node = function() return { name = "air", param2 = 0 } end,
		get_meta = function() return { set_string = function() end } end,
		get_objects_inside_radius = function() return {} end,
	} }, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/worlds.lua")), wenv)()
	wcm.on_build[1]()
	T.ok(type(arch_opts) == "table" and arch_opts.tier == a3.tier, "worlds.lua arch banner receives { tier = live.area.tier }")
end)

T.run("title, meta lines and typography", function()
	local title, meta, paras = SG.parse("# Kaleidoscope\n## Symmetry m-3m · tier 3\nThe full symmetry.\n\nMore.")
	T.eq(title, "Kaleidoscope", "title")
	T.eq(#meta, 1, "one meta line")
	T.eq(#paras, 3, "two paragraphs and a break")
	local tex = SG.texture("plaque", "# Kaleidoscope\n## Symmetry m-3m · tier 3\nIt's -4, not '4'.", { tier = 3 })
	T.ok(tex:find("crystalminer_b26_75.png", 1, true), "bold title K")
	T.ok(tex:find("crystalminer_b17_8722.png", 1, true), "minus in m-3m on the meta line")
	T.ok(tex:find("crystalminer_r18_8722.png", 1, true), "minus in -4")
	T.ok(tex:find("crystalminer_r18_8217.png", 1, true) and tex:find("crystalminer_r18_8216.png", 1, true), "curly quotes")
	T.ok(tex:find("crystalminer_sign_bar_3.png", 1, true), "tier-coloured bar")
	local short = select(4, SG.texture("board", "# Hi\nShort."))
	T.eq(short, SG.FORMATS.board.minh, "a short board is sized to its text")
	local tex2 = SG.texture("label", "# T\nslide")
	T.ok(tex2:find("crystalminer_b34_84.png", 1, true), "big T on a label")
end)

T.run("truncated or invalid UTF-8 sequences never crash SG.codepoints", function()
	for _, bad in ipairs({
		"\195",                -- truncated 2-byte lead
		"\226\130",            -- truncated 3-byte sequence
		"\240\159\152",        -- truncated 4-byte sequence
		"\128", "\191",        -- stray continuation bytes
		"\255",                -- invalid high byte
		"SrTiO3\195",          -- trailing truncated lead
		"Ca\195Ti\128O\226\1303", -- malformed bytes interleaved with ASCII
	}) do
		local cps = SG.codepoints(bad)
		T.ok(type(cps) == "table" and #cps >= 1)
	end
	local cps = SG.codepoints("A\195B\128C")
	T.eq(#cps, 5)
	T.eq(cps[1], 65); T.eq(cps[2], 63); T.eq(cps[3], 66); T.eq(cps[4], 63); T.eq(cps[5], 67)
	-- Valid multi-byte UTF-8 still decodes cleanly (U+00C5 = Å, U+00B7 = ·, U+2212 = −).
	local valid = SG.codepoints("Å·−")
	T.eq(valid[1], 197); T.eq(valid[2], 183); T.eq(valid[3], 8722)
end)

T.run("sign on_activate deserializes once with safe=true and runs cm.sign_validators", function()
	local entities, deser_calls, safe_flags = {}, 0, {}
	local cm = { WORLD_VERSION = "22", load = function(n) return require(n) end }
	local env = setmetatable({ crystalminer = cm, core = {
		get_modpath = function() return "mods/crystalminer" end,
		deserialize = function(s, safe)
			deser_calls = deser_calls + 1
			safe_flags[#safe_flags + 1] = safe
			if s == "not_a_table" then return 42 end
			if s == "valid" then return { format = "label", text = "# T\nslide", v = "22", opts = { tag = "ok" } } end
			if s == "rejected" then return { format = "label", text = "# T\nslide", v = "22", opts = { tag = "bad" } } end
			return nil
		end,
		serialize = function() return "" end,
		register_entity = function(name, def) entities[name] = def end,
	} }, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/signs.lua")), env)()
	T.ok(type(cm.sign_validators) == "table", "exposes sign_validators")
	cm.sign_validators[#cm.sign_validators + 1] = function(_, d)
		return not (d.opts and d.opts.tag == "bad")
	end

	local function activate(sdata)
		local removed, props = false, nil
		local self = { object = {
			remove = function() removed = true end,
			set_properties = function(_, p) props = p end,
		} }
		entities["crystalminer:sign"].on_activate(self, sdata)
		return removed, props
	end

	local r1 = activate("not_a_table")
	T.ok(r1, "non-table staticdata removes entity")
	local r2 = activate("rejected")
	T.ok(r2, "validator returning false removes entity")
	local r3, p3 = activate("valid")
	T.ok(not r3 and p3 ~= nil, "valid sign activates")
	T.eq(p3.glow, SG.GLOW.day, "daylight glow applied on activate")
	T.eq(deser_calls, 3, "exactly one deserialize call per activation")
	for _, sf in ipairs(safe_flags) do T.eq(sf, true, "safe=true passed") end
end)

T.run("SG.theme_for_time, SG.GLOW, and adaptive night texture structure", function()
	T.eq(SG.GLOW.day, 5, "day glow")
	T.eq(SG.GLOW.night, 9, "night glow")
	T.eq(SG.GLOW.picture_day, 4, "picture day glow")
	T.eq(SG.GLOW.picture_night, 7, "picture night glow")
	T.eq(SG.theme_for_time(0.0), "night", "midnight is night")
	T.eq(SG.theme_for_time(0.209), "night", "pre-dawn is night")
	T.eq(SG.theme_for_time(0.21), "day", "0.21 dawn boundary is day")
	T.eq(SG.theme_for_time(0.5), "day", "noon is day")
	T.eq(SG.theme_for_time(0.79), "day", "0.79 dusk boundary is day")
	T.eq(SG.theme_for_time(0.791), "night", "post-dusk is night")
	T.eq(SG.theme_for_time(1.0), "night", "1.0 is night")
	T.eq(SG.theme_for_time(nil), "day", "nil tod defaults to day")

	-- Board with title, meta, and body: obsidian base + night rule + ivory text + cyan meta.
	local btex = SG.texture("board", "# Observatory\n## Symmetry 4mm · tier 2\nDiffraction reveals atomic lattices.", { theme = "night" })
	T.ok(btex:find("^crystalminer_nsign_board_%d+%.png%^"), "night board starts with nsign background")
	T.ok(btex:find("crystalminer_nsign_rule.png", 1, true), "night board uses glowing night rule")
	T.ok(btex:find("^[colorize:#F5F0E4:255)", 1, true), "night text colorized warm champagne-ivory")
	T.ok(btex:find("^[colorize:#7ADCE6:255)", 1, true), "night meta b17 colorized luminous cyan")
	-- Confirm meta b17 glyphs stay in the cyan layer and title/body stay in the ivory layer.
	local ivory_layer = btex:match("%(%[combine:[^%(%)]+%^%[colorize:#F5F0E4:255%)")
	local cyan_layer = btex:match("%(%[combine:[^%(%)]+%^%[colorize:#7ADCE6:255%)")
	T.ok(ivory_layer and ivory_layer:find("crystalminer_b34_", 1, true) and not ivory_layer:find("crystalminer_b17_", 1, true),
		"ivory layer carries title/body only")
	T.ok(cyan_layer and cyan_layer:find("crystalminer_b17_", 1, true) and not cyan_layer:find("crystalminer_b34_", 1, true),
		"cyan layer carries b17 meta only")

	-- Sign without meta lines must not emit an empty cyan colorize layer.
	local plain = SG.texture("plaque", "# Simple\nJust body text.", { theme = "night", tier = 3 })
	T.ok(not plain:find("#7ADCE6", 1, true), "no empty cyan layer when no meta lines")
	T.ok(plain:find("crystalminer_sign_bar_3.png", 1, true), "night plaque keeps vivid vertical tier bar")

	-- Night banner with tier bar uses horizontal tier hbar + obsidian background + ivory title + warm champagne-gold subtitle.
	local banner = SG.texture("banner", "# TIER 2\nCombining symmetries", { theme = "night", tier = 2 })
	T.ok(banner:find("^crystalminer_nsign_banner_%d+%.png%^"), "night banner uses nsign base")
	T.ok(banner:find("crystalminer_sign_hbar_2.png", 1, true), "night banner keeps vivid horizontal tier bar")
	T.ok(banner:find("^[colorize:#F5F0E4:255)", 1, true), "night banner title colorized ivory")
	T.ok(banner:find("^[colorize:#D8C49A:255)", 1, true), "night banner subtitle colorized warm champagne-gold")
	local b_ivory = banner:match("%(%[combine:[^%(%)]+%^%[colorize:#F5F0E4:255%)")
	local b_sub = banner:match("%(%[combine:[^%(%)]+%^%[colorize:#D8C49A:255%)")
	local t_prefix = "crystalminer_" .. SG.FORMATS.banner.title[1] .. "_"
	local s_prefix = "crystalminer_" .. SG.FORMATS.banner.sub .. "_"
	T.ok(b_ivory and b_ivory:find(t_prefix, 1, true) and not b_ivory:find(s_prefix, 1, true),
		"night banner ivory layer carries title glyphs only")
	T.ok(b_sub and b_sub:find(s_prefix, 1, true) and not b_sub:find(t_prefix, 1, true),
		"night banner champagne-gold layer carries subtitle glyphs only")
	local title_only_banner = SG.texture("banner", "# GALLERY 1", { theme = "night" })
	T.ok(not title_only_banner:find("#D8C49A", 1, true), "single-line night banner omits empty subtitle layer")
end)

T.run("adaptive Luanti globalstep, /signtheme, glow, and removed-sign pruning", function()
	local entities, cmds, steps, tod = {}, {}, {}, 0.5
	local teachers = { tester = true }
	local cm = { WORLD_VERSION = "25", load = function(n) return require(n) end, is_teacher = function(n) return teachers[n] == true end }
	local env = setmetatable({ crystalminer = cm, core = {
		get_modpath = function() return "mods/crystalminer" end,
		get_timeofday = function() return tod end,
		deserialize = function(s)
			if s == "sign1" then return { format = "plaque", text = "# Hall\n## Meta\nBody.", opts = { tier = 1 }, v = "25" } end
			if s == "pic1" then return { picture = "crystalminer_art_plan.png", w = 4, h = 3, v = "25" } end
			return nil
		end,
		serialize = function() return "" end,
		register_entity = function(name, def) entities[name] = def end,
		register_globalstep = function(fn) steps[#steps + 1] = fn end,
		register_chatcommand = function(name, def) cmds[name] = def end,
	} }, { __index = _G })
	local loaded_sg = setfenv(assert(loadfile("mods/crystalminer/signs.lua")), env)()

	T.eq(#steps, 1, "globalstep registered")
	T.ok(cmds.signtheme ~= nil, "/signtheme command registered")
	T.eq(loaded_sg.current_theme(), "day", "noon resolves to day")

	local alive1, props1, sets1 = true, nil, 0
	local e1 = { object = {
		get_pos = function() return alive1 and { x = 0, y = 1, z = 0 } or nil end,
		remove = function() alive1 = false end,
		set_properties = function(_, p) props1 = p; sets1 = sets1 + 1 end,
	} }
	local alive2, props2, sets2 = true, nil, 0
	local e2 = { object = {
		get_pos = function() return alive2 and { x = 2, y = 1, z = 0 } or nil end,
		remove = function() alive2 = false end,
		set_properties = function(_, p) props2 = p; sets2 = sets2 + 1 end,
	} }

	entities["crystalminer:sign"].on_activate(e1, "sign1")
	entities["crystalminer:sign"].on_activate(e2, "pic1")
	T.eq(props1.glow, 5, "text sign starts with day glow 5")
	T.eq(props2.glow, 4, "picture sign starts with day glow 4")
	T.ok(props1.textures[1]:sub(1, 9) == "[combine:", "day text sign uses pure [combine:")
	T.eq(e1.data.opts.theme, nil, "staticdata opts not mutated")

	-- Flip time to night: globalstep waits 2.0s before refreshing.
	tod = 0.90
	steps[1](1.0)
	T.eq(sets1, 1, "no refresh before 2.0s interval")
	steps[1](1.0)
	T.eq(sets1, 2, "text sign refreshed on night transition")
	T.eq(sets2, 2, "picture sign refreshed on night transition")
	T.eq(props1.glow, 9, "night text sign gets glow 9")
	T.eq(props2.glow, 7, "night picture sign gets glow 7")
	T.ok(props1.textures[1]:find("^crystalminer_nsign_plaque_"), "night text sign switches to nsign texture")
	T.eq(e1.data.opts.theme, nil, "staticdata opts still unmutated after night switch")

	-- /signtheme command overrides and status reporting (teacher gate for mutations).
	local ok_stud_status, msg_stud_status = cmds.signtheme.func("student", "")
	T.ok(ok_stud_status and msg_stud_status:find("auto", 1, true), "non-teacher can inspect /signtheme status")
	local ok_stud_set, msg_stud_set = cmds.signtheme.func("student", "night")
	T.eq(ok_stud_set, false, "non-teacher denied /signtheme night")
	T.ok(type(msg_stud_set) == "string" and msg_stud_set:find("teachers", 1, true) ~= nil, "denial mentions teachers")
	local ok_day, msg_day = cmds.signtheme.func("tester", "day")
	T.ok(ok_day and msg_day:find("day", 1, true), "/signtheme day succeeds")
	T.eq(props1.glow, 5, "override day restores glow 5")
	T.eq(props2.glow, 4, "override day restores picture glow 4")
	local ok_status, msg_status = cmds.signtheme.func("tester", "")
	T.ok(ok_status and msg_status:find("day", 1, true), "/signtheme reports status")
	local ok_bad = cmds.signtheme.func("tester", "invalid")
	T.eq(ok_bad, false, "invalid /signtheme argument rejected")
	local ok_multi, msg_multi = cmds.signtheme.func("tester", "day extra")
	T.eq(ok_multi, false, "multi-word /signtheme argument rejected cleanly without crashing")
	T.ok(type(msg_multi) == "string" and msg_multi:find("Usage: /signtheme", 1, true), "multi-word /signtheme returns usage")

	-- Prune removed sign cleanly on refresh.
	alive2 = false
	local ok_auto = cmds.signtheme.func("tester", "auto")
	T.ok(ok_auto, "/signtheme auto succeeds")
	T.eq(props1.glow, 9, "auto at tod 0.90 returns to night glow 9")
	T.eq(sets2, 3, "removed picture entity skipped after get_pos() == nil")
end)

T.run("scenery_nodes lectern nodebox has zero exposed plinth ledge and wires interactive hooks", function()
	local nodes, overrides, meta_map, calls = {}, {}, {}, {}
	local function mkey(p) return p.x .. "," .. p.y .. "," .. p.z end
	local cm = {
		node_sounds = function(kind) return { kind = kind } end,
		open_book = function(name, bid) calls[#calls + 1] = { "open_book", name, bid } end,
		interact_bookshelf = function(pos) calls[#calls + 1] = { "bookshelf", mkey(pos) } end,
		interact_chalkboard = function(pos) calls[#calls + 1] = { "chalkboard", mkey(pos) } end,
		interact_counter = function(pos) calls[#calls + 1] = { "counter", mkey(pos) } end,
		interact_vitrine = function(pos) calls[#calls + 1] = { "vitrine", mkey(pos) } end,
		sit_toggle = function(pos) calls[#calls + 1] = { "sit", mkey(pos) } end,
		interact_landmark = function(pos, node) calls[#calls + 1] = { "landmark", mkey(pos), node.name } end,
	}
	for _, cname in ipairs({
		"crystal_cyan", "crystal_block_cyan", "crystal_purple", "crystal_block_purple",
		"crystal_pink", "crystal_block_pink", "red",
	}) do
		nodes["crystalminer:" .. cname] = { description = cname }
	end
	local placed = 0
	local env = setmetatable({ crystalminer = cm, core = {
		registered_nodes = nodes,
		register_node = function(name, def) nodes[name] = def end,
		override_item = function(name, patch)
			overrides[name] = patch
			for k, v in pairs(patch) do nodes[name][k] = v end
		end,
		get_meta = function(pos)
			local kv = meta_map[mkey(pos)] or {}
			return { get_string = function(_, k) return kv[k] or "" end }
		end,
		item_place_node = function(stack) placed = placed + 1; return stack end,
	} }, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/scenery_nodes.lua")), env)()

	-- 1. Lectern nodebox: column +Y sits strictly underneath desk, so zero plinth ledge shows book pages.
	local lec = nodes["crystalminer:lectern"]
	T.ok(lec and lec.node_box and lec.node_box.type == "fixed", "lectern fixed nodebox registered")
	local boxes = lec.node_box.fixed
	T.eq(#boxes, 3, "lectern has exactly 3 clean architectural boxes")
	local col, desk, book = boxes[1], boxes[2], boxes[3]
	T.eq(col[5], desk[2], "column top meets desk bottom flush")
	T.ok(col[1] >= desk[1] and col[4] <= desk[4] and col[3] >= desk[3] and col[6] <= desk[6],
		"column +Y face is strictly occluded beneath overhanging desk")
	T.eq(desk[5], book[2], "book rests flush on desk top")
	T.ok(book[1] > desk[1] and book[4] < desk[4] and book[3] > desk[3] and book[6] < desk[6],
		"book footprint sits strictly inside desk margin")

	-- 2. Interactive node delegation hooks.
	local player = { is_player = function() return true end, get_player_name = function() return "ada" end }
	local pos = { x = 1, y = 2, z = 3 }
	nodes["crystalminer:bookshelf"].on_rightclick(pos, { name = "crystalminer:bookshelf" }, player)
	nodes["crystalminer:chalkboard"].on_punch(pos, { name = "crystalminer:chalkboard" }, player)
	nodes["crystalminer:cafe_counter"].on_rightclick(pos, { name = "crystalminer:cafe_counter" }, player)
	nodes["crystalminer:display_case"].on_rightclick(pos, { name = "crystalminer:display_case" }, player)
	nodes["crystalminer:chair_node"].on_rightclick(pos, { name = "crystalminer:chair_node" }, player)
	T.eq(calls[1][1], "bookshelf", "bookshelf delegates to cm.interact_bookshelf")
	T.eq(calls[2][1], "chalkboard", "chalkboard delegates to cm.interact_chalkboard")
	T.eq(calls[3][1], "counter", "cafe_counter delegates to cm.interact_counter")
	T.eq(calls[4][1], "vitrine", "display_case delegates to cm.interact_vitrine")
	T.eq(calls[5][1], "sit", "chair_node on_rightclick delegates to cm.sit_toggle")

	-- Bookshelf fallback to cm.open_book(name, "") when interact_bookshelf is absent.
	local saved_bs = cm.interact_bookshelf
	cm.interact_bookshelf = nil
	nodes["crystalminer:bookshelf"].on_rightclick(pos, { name = "crystalminer:bookshelf" }, player)
	T.eq(calls[6][1], "open_book", "bookshelf falls back to cm.open_book")
	T.eq(calls[6][3], "", "bookshelf fallback opens catalog with empty book_id")
	cm.interact_bookshelf = saved_bs

	-- Landmark crystals: only fire when interact metadata is non-empty; otherwise fall through to building.
	local stack = { is_empty = function() return false end, get_name = function() return "crystalminer:red" end }
	local pt = { type = "node", under = pos, above = { x = 1, y = 3, z = 3 } }
	for _, cname in ipairs({
		"crystal_amber", "crystal_emerald", "crystal_block_amber", "crystal_block_emerald",
		"crystal_cyan", "crystal_block_cyan", "crystal_purple", "crystal_block_purple",
	}) do
		local full = "crystalminer:" .. cname
		T.ok(type(nodes[full].on_rightclick) == "function" and type(nodes[full].on_punch) == "function",
			full .. " has landmark hooks")
	end
	local before_calls = #calls
	nodes["crystalminer:crystal_block_cyan"].on_rightclick(pos, { name = "crystalminer:crystal_block_cyan" }, player, stack, pt)
	T.eq(#calls, before_calls, "unlabelled crystal does not trigger interact_landmark")
	T.eq(placed, 1, "unlabelled crystal falls through to normal block placement")

	meta_map[mkey(pos)] = { interact = "stage_demo" }
	nodes["crystalminer:crystal_block_cyan"].on_rightclick(pos, { name = "crystalminer:crystal_block_cyan" }, player, stack, pt)
	T.eq(#calls, before_calls + 1, "labelled crystal triggers cm.interact_landmark")
	T.eq(calls[#calls][1], "landmark", "landmark handler invoked")
	T.eq(placed, 1, "labelled crystal does not place a block on top")

	-- Table: unlabelled tables allow normal placement; Mystery Lab desk with interact="mystery_notebook" fires landmark hook.
	local tpos = { x = 690, y = 1, z = 883 }
	local tpt = { type = "node", under = tpos, above = { x = 690, y = 2, z = 883 } }
	T.ok(type(nodes["crystalminer:table"].on_rightclick) == "function" and type(nodes["crystalminer:table"].on_punch) == "function",
		"table has metadata-guarded landmark hooks")
	local before_tbl = #calls
	nodes["crystalminer:table"].on_rightclick(tpos, { name = "crystalminer:table" }, player, stack, tpt)
	T.eq(#calls, before_tbl, "unlabelled table does not trigger interact_landmark")
	T.eq(placed, 2, "unlabelled table falls through to normal block placement")
	meta_map[mkey(tpos)] = { interact = "mystery_notebook" }
	nodes["crystalminer:table"].on_rightclick(tpos, { name = "crystalminer:table" }, player, stack, tpt)
	nodes["crystalminer:table"].on_punch(tpos, { name = "crystalminer:table" }, player)
	T.eq(#calls, before_tbl + 2, "labelled Mystery Lab table triggers cm.interact_landmark on right-click and punch")
	T.eq(placed, 2, "labelled table does not place a block on top")
end)

T.finish()
