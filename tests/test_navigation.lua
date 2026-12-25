-- Comprehensive tests for mods/crystalminer/navigation.lua:
-- 8-point Luanti yaw compass_dir, bearing_label (cardinal/ordinal/vertical),
-- nearest_landmark across Museum/Campus/Town/Underground Mine/Continent/Wilds,
-- landmark catalog alignment with town_layout/campus_layout/mapgen_terrain/content,
-- map_coords (North UP, East RIGHT, clamping), 3-tab /map formspec generation,
-- bound runtime (native minimap modes & flags, top-center compass HUD diffing,
-- 3D waypoint beacon + auto-arrival chime + clear, underground auto-radar +
-- /minimap off override, /compass, /track, /home, /map button handlers),
-- 5-dialog non-interference, STRICT zero Mystery Lab 4/m / casing leaks, and GSET audit.

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local N = require("navigation")
local TL = require("town_layout")
local CL = require("campus_layout")
local MT = require("mapgen_terrain")
local content = require("content")
local T = require("testlib")

print("navigation, minimap, compass & /map")

local BLOCKED_DIALOGS = {
	"crystalminer:quiz",
	"crystalminer:test",
	"crystalminer:predict",
	"crystalminer:predict_count",
	"crystalminer:clue",
}

local function assert_near(actual, expected, eps, label)
	T.ok(type(actual) == "number" and math.abs(actual - expected) <= eps,
		string.format("%s: expected %.4f +/- %.4f, got %s", label, expected, eps, tostring(actual)))
end

---------------------------------------------------------------------------- 1. Compass & Bearing

T.run("compass_dir maps all 8 Luanti yaw directions accurately (0=N, pi/2=W, pi=S, 3pi/2=E)", function()
	local pi = math.pi
	local cases = {
		{ 0,            "N" },
		{ pi / 4,       "NW" },
		{ pi / 2,       "W" },
		{ 3 * pi / 4,   "SW" },
		{ pi,           "S" },
		{ 5 * pi / 4,   "SE" },
		{ 3 * pi / 2,   "E" },
		{ 7 * pi / 4,   "NE" },
		{ 2 * pi,       "N" },
		{ -pi / 2,      "E" },
		{ -pi / 4,      "NE" },
		{ -pi,          "S" },
		{ 0.1,          "N" },
		{ 2 * pi - 0.1, "N" },
	}
	for _, c in ipairs(cases) do
		T.eq(N.compass_dir(c[1]), c[2], "yaw=" .. tostring(c[1]))
	end
end)

T.run("bearing_label formats horizontal, ordinal, vertical (|dy|>=8), and combined bearings", function()
	T.eq(N.bearing_label({ x = 0, y = 1, z = -186 }, { x = 0, y = 1, z = -44 }), "142 m N", "due north")
	T.eq(N.bearing_label({ x = 30, y = 1, z = 30 }, { x = 3, y = 1, z = 3 }), "38 m SW", "southwest")
	T.eq(N.bearing_label({ x = 0, y = 1, z = 0 }, { x = 50, y = 1, z = 0 }), "50 m E", "due east")
	T.eq(N.bearing_label({ x = 0, y = 1, z = 0 }, { x = -25, y = 1, z = 25 }), "35 m NW", "northwest")
	T.eq(N.bearing_label({ x = 146, y = 1, z = -76 }, { x = 146, y = -18, z = -76 }), "19 m down", "vertical down")
	T.eq(N.bearing_label({ x = 146, y = -18, z = -76 }, { x = 146, y = 1, z = -76 }), "19 m up", "vertical up")
	T.eq(N.bearing_label({ x = 0, y = 1, z = -44 }, { x = 146, y = -18, z = -76 }), "149 m E, 19 m down", "combined")
	T.eq(N.bearing_label({ x = 10, y = 1, z = 10 }, { x = 10, y = 1, z = 10 }), "0 m", "same spot")
end)

---------------------------------------------------------------------------- 2. Landmark Catalog & nearest_landmark

T.run("LANDMARKS catalog covers Museum, Campus, Town, 4 Geodes, 23 Worlds, and 4 Junctions with exact coordinates", function()
	-- Museum Foyer matches content.lobby.spawn
	local foyer = N.LANDMARK_BY_ID.museum
	T.ok(foyer ~= nil, "museum landmark exists")
	T.eq(foyer.pos.x, content.lobby.spawn.x, "foyer x")
	T.eq(foyer.pos.y, content.lobby.spawn.y, "foyer y")
	T.eq(foyer.pos.z, content.lobby.spawn.z, "foyer z")

	-- All 7 campus waypoints present and exact
	for id, wp in pairs(CL.WAYPOINTS) do
		local lm = N.LANDMARK_BY_ID[id]
		T.ok(lm ~= nil, "campus landmark " .. id)
		T.eq(lm.pos.x, wp.pos.x, id .. " x")
		T.eq(lm.pos.z, wp.pos.z, id .. " z")
	end

	-- All 8 town/mine waypoints present and exact
	for id, wp in pairs(TL.WAYPOINTS) do
		local lm = N.LANDMARK_BY_ID[id]
		T.ok(lm ~= nil, "town landmark " .. id)
		T.eq(lm.pos.x, wp.pos.x, id .. " x")
		T.eq(lm.pos.y, wp.pos.y, id .. " y")
		T.eq(lm.pos.z, wp.pos.z, id .. " z")
	end

	-- All 4 Underground Geode Caverns present with exact centers & walkable goals
	for _, g in ipairs(TL.GEODE_CAVERNS) do
		local lm = N.LANDMARK_BY_ID[g.id]
		T.ok(lm ~= nil, "geode landmark " .. g.id)
		T.eq(lm.category, "mine", g.id .. " category")
		T.eq(lm.pos.x, g.goal.x, g.id .. " goal x")
		T.eq(lm.pos.y, g.goal.y, g.id .. " goal y")
		T.eq(lm.pos.z, g.goal.z, g.id .. " goal z")
		T.eq(lm.center.x, g.cx, g.id .. " center x")
		T.eq(lm.center.z, g.cz, g.id .. " center z")
	end

	-- All 23 Symmetry Worlds from content.regions present; Mystery Lab symbol strictly "?"
	T.eq(#content.regions, 23, "23 content regions")
	for _, r in ipairs(content.regions) do
		local lm = N.LANDMARK_BY_ID[r.id]
		T.ok(lm ~= nil, "world landmark " .. r.id)
		T.eq(lm.tier, r.tier, r.id .. " tier")
		if r.id == "mystery_lab" then
			T.eq(lm.symbol, "?", "mystery_lab symbol is '?'")
			T.eq(lm.label, "Mystery Lab (?)", "mystery_lab label")
		end
	end

	-- All 4 Continent Junction Plazas from mapgen_terrain.lua present
	for _, j in ipairs(MT.JUNCTIONS) do
		local lm = N.LANDMARK_BY_ID[j.id]
		T.ok(lm ~= nil, "junction landmark " .. j.id)
		T.eq(lm.pos.x, j.cx, j.id .. " x")
		T.eq(lm.pos.z, j.cz, j.id .. " z")
	end

	-- Alias resolution
	T.eq(N.find_landmark("home").id, "museum", "alias home -> museum")
	T.eq(N.find_landmark("spawn").id, "museum", "alias spawn -> museum")
	T.eq(N.find_landmark("foyer").id, "museum", "alias foyer -> museum")
	T.eq(N.find_landmark("amethyst").id, "amethyst_cathedral", "alias amethyst")
	T.eq(N.find_landmark("Clock Tower").id, "clocktower", "label lookup Clock Tower")
end)

T.run("nearest_landmark resolves accurately across Museum, Town, Underground Mine, Continent, and Wild Highlands", function()
	local n_foyer = N.nearest_landmark({ x = 2, y = 1, z = -43 })
	T.eq(n_foyer.id, "museum", "near foyer")

	local n_market = N.nearest_landmark({ x = 5, y = 1, z = -152 })
	T.eq(n_market.id, "market", "near market")

	local n_mine_hub = N.nearest_landmark({ x = 144, y = -18, z = -76 })
	T.eq(n_mine_hub.id, "geodes", "near underground mine hub")

	local n_amethyst = N.nearest_landmark({ x = 84, y = -18, z = -26 })
	T.eq(n_amethyst.id, "amethyst_cathedral", "near amethyst cathedral underground")

	local n_emerald = N.nearest_landmark({ x = -38, y = -18, z = -75 })
	T.eq(n_emerald.id, "emerald_grotto", "near emerald grotto underground")

	local n_junc = N.nearest_landmark({ x = 482, y = 1, z = 479 })
	T.eq(n_junc.id, "junction_sw", "near SW continent junction")

	local n_myst = N.nearest_landmark({ x = 720, y = 1, z = 880 })
	T.eq(n_myst.id, "mystery_lab", "at mystery_lab")
	T.eq(n_myst.label, "Mystery Lab (?)", "mystery_lab nearest label spoiler-free")

	local n_wild = N.nearest_landmark({ x = 220, y = 39, z = -280 })
	T.eq(n_wild.id, "mine", "wild Highlands points back to nearest Town landmark")
	T.ok(n_wild.bearing:find("N", 1, true) ~= nil, "wild Highlands bearing points generally north-west toward town")
end)

---------------------------------------------------------------------------- 3. map_coords & Formspecs

T.run("map_coords orients North UP (higher z -> smaller py), East RIGHT (higher x -> larger px), and clamps safely", function()
	local b = N.MAP_BOUNDS[1] -- x=-170..170, z=-228..236
	local bx, by, bw, bh = 1.0, 2.0, 10.0, 8.0

	-- Exact corners
	local wx, ny, c_nw = N.map_coords(b.x0, b.z1, b, bx, by, bw, bh)
	assert_near(wx, bx, 1e-6, "NW x = left")
	assert_near(ny, by, 1e-6, "NW y = top")
	T.eq(c_nw, false, "NW unclamped")

	local ex, sy, c_se = N.map_coords(b.x1, b.z0, b, bx, by, bw, bh)
	assert_near(ex, bx + bw, 1e-6, "SE x = right")
	assert_near(sy, by + bh, 1e-6, "SE y = bottom")
	T.eq(c_se, false, "SE unclamped")

	-- North (Synchrotron z=148) is ABOVE South (Market z=-153)
	local _, y_north = N.map_coords(0, 148, b, bx, by, bw, bh)
	local _, y_south = N.map_coords(0, -153, b, bx, by, bw, bh)
	T.ok(y_north < y_south, "North z=148 has smaller formspec y than South z=-153")

	-- East (Mine x=146) is RIGHT of West (Glasshouse x=-134)
	local x_east = N.map_coords(146, -76, b, bx, by, bw, bh)
	local x_west = N.map_coords(-134, -78, b, bx, by, bw, bh)
	T.ok(x_east > x_west, "East x=146 has larger formspec x than West x=-134")

	-- Out-of-bounds clamping
	local cx1, cy1, cl1 = N.map_coords(999, 999, b, bx, by, bw, bh)
	assert_near(cx1, bx + bw, 1e-6, "clamped max x")
	assert_near(cy1, by, 1e-6, "clamped max z -> top")
	T.eq(cl1, true, "out of bounds flagged clamped")

	local cx2, cy2, cl2 = N.map_coords(-999, -999, b, bx, by, bw, bh)
	assert_near(cx2, bx, 1e-6, "clamped min x")
	assert_near(cy2, by + bh, 1e-6, "clamped min z -> bottom")
	T.eq(cl2, true, "negative out of bounds flagged clamped")
end)

T.run("3-tab /map formspec renders Town/Campus, Underground Mine, and 23-World Continent cleanly", function()
	T.eq(N.default_tab({ x = 0, y = 1, z = -44 }), 1, "default tab 1 at museum")
	T.eq(N.default_tab({ x = 146, y = -18, z = -76 }), 2, "default tab 2 underground")
	T.eq(N.default_tab({ x = 400, y = 1, z = 400 }), 3, "default tab 3 on continent")

	local fs1 = N.map_formspec({ pos = { x = 0, y = 1, z = -44 }, yaw = 0, tab = 1, tier = 1, tracked_id = "market" })
	T.ok(fs1:find("Symmetry Town & Campus", 1, true) ~= nil, "tab 1 title")
	T.ok(fs1:find("you_pin", 1, true) ~= nil, "tab 1 live YOU pin")
	T.ok(fs1:find("wp_star", 1, true) ~= nil, "tab 1 tracked star pin")
	T.ok(fs1:find("track_market", 1, true) ~= nil, "tab 1 Track market button")
	T.ok(fs1:find("go_market", 1, true) ~= nil, "tab 1 Go market button")
	T.ok(fs1:find("Back to Museum Foyer", 1, true) ~= nil, "tab 1 Back to Museum Foyer button")

	local fs2 = N.map_formspec({ pos = { x = 146, y = -18, z = -76 }, yaw = math.pi / 2, tab = 2, tier = 1, tracked_id = "amethyst_cathedral" })
	T.ok(fs2:find("Underground Crystal Mine", 1, true) ~= nil, "tab 2 title")
	T.ok(fs2:find("Amethyst Cathedral", 1, true) ~= nil, "tab 2 Amethyst Cathedral")
	T.ok(fs2:find("Fluorite Cube Vault", 1, true) ~= nil, "tab 2 Fluorite Cube Vault")
	T.ok(fs2:find("Pyrite Striation Chamber", 1, true) ~= nil, "tab 2 Pyrite Striation Chamber")
	T.ok(fs2:find("Emerald Beryl Grotto", 1, true) ~= nil, "tab 2 Emerald Beryl Grotto")
	T.ok(fs2:find("Elevator to Surface", 1, true) ~= nil, "tab 2 Elevator to Surface button")
	T.ok(fs2:find("you_pin", 1, true) ~= nil, "tab 2 live YOU pin underground")
	T.ok(fs2:find("wp_star", 1, true) ~= nil, "tab 2 tracked star pin")

	local fs3 = N.map_formspec({ pos = { x = 480, y = 1, z = 480 }, yaw = 0, tab = 3, tier = 1, tracked_id = "mystery_lab" })
	T.ok(fs3:find("5x5 Symmetry Continent", 1, true) ~= nil, "tab 3 title")
	T.ok(fs3:find("Mystery Lab (?)", 1, true) ~= nil, "tab 3 Mystery Lab (?)")
	T.ok(fs3:find("Lock", 1, true) ~= nil, "tab 3 locked worlds marked for tier 1")
	T.ok(fs3:find("track_mystery_lab", 1, true) ~= nil, "tab 3 Track available even for locked worlds")
	T.ok(fs3:find("junction_sw", 1, true) ~= nil, "tab 3 Continent Junction Plaza")
	T.ok(fs3:find("you_pin", 1, true) ~= nil, "tab 3 live YOU pin")
	T.ok(fs3:find("wp_star", 1, true) ~= nil, "tab 3 tracked star pin")
end)

---------------------------------------------------------------------------- 4. Bound Runtime Harness

local function make_mock_runtime()
	local env = {
		cmds = {},
		join_cbs = {},
		leave_cbs = {},
		recv_cbs = {},
		globalsteps = {},
		shown = {},
		closed = {},
		chats = {},
		sounds = {},
		teleports = {},
		players = {},
		active_window = {},
		tiers = {},
	}

	function env.add_player(name, pos, yaw)
		local p = {
			name = name,
			pos = { x = pos.x, y = pos.y, z = pos.z },
			yaw = yaw or 0,
			hud_flags = {},
			minimap_calls = {},
			huds = {},
			hud_changes = 0,
			next_hud = 0,
		}
		p.obj = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = p.pos.x, y = p.pos.y, z = p.pos.z } end,
			set_pos = function(_, np) p.pos = { x = np.x, y = np.y, z = np.z } end,
			get_look_horizontal = function() return p.yaw end,
			set_look_horizontal = function(_, y) p.yaw = y end,
			set_look_vertical = function() end,
			hud_set_flags = function(_, fl)
				for k, v in pairs(fl) do p.hud_flags[k] = v end
			end,
			hud_get_flags = function() return p.hud_flags end,
			set_minimap_modes = function(_, modes, idx)
				p.minimap_modes = modes
				p.minimap_selected = idx
				p.minimap_calls[#p.minimap_calls + 1] = { modes = modes, idx = idx }
			end,
			hud_add = function(_, def)
				p.next_hud = p.next_hud + 1
				p.huds[p.next_hud] = def
				return p.next_hud
			end,
			hud_change = function(_, id, field, val)
				p.hud_changes = p.hud_changes + 1
				if p.huds[id] then p.huds[id][field] = val end
			end,
			hud_remove = function(_, id) p.huds[id] = nil end,
		}
		env.players[name] = p
		env.tiers[name] = env.tiers[name] or 1
		return p
	end

	env.core = {
		formspec_escape = function(s) return N.formspec_escape(s) end,
		get_player_by_name = function(n) return env.players[n] and env.players[n].obj or nil end,
		get_connected_players = function()
			local out = {}
			for _, p in pairs(env.players) do out[#out + 1] = p.obj end
			return out
		end,
		register_on_joinplayer = function(fn) env.join_cbs[#env.join_cbs + 1] = fn end,
		register_on_leaveplayer = function(fn) env.leave_cbs[#env.leave_cbs + 1] = fn end,
		register_on_player_receive_fields = function(fn) env.recv_cbs[#env.recv_cbs + 1] = fn end,
		register_globalstep = function(fn) env.globalsteps[#env.globalsteps + 1] = fn end,
		register_chatcommand = function(name, def) env.cmds[name] = def end,
		show_formspec = function(who, form, fs)
			env.shown[#env.shown + 1] = { who = who, form = form, fs = fs }
			env.active_window[who] = form
		end,
		close_formspec = function(who, form)
			env.closed[#env.closed + 1] = { who = who, form = form }
			if env.active_window[who] == form or form == "" then env.active_window[who] = nil end
		end,
		chat_send_player = function(who, msg)
			env.chats[#env.chats + 1] = { who = who, msg = msg }
		end,
		load_area = function() end,
	}

	env.cm = {
		GROUND_Y = 0,
		SPAWN = { x = 0, y = 1, z = -44 },
		on_teleport = {},
		window_open = function(n) return env.active_window[n] end,
		progress = function(n) return { tier = env.tiers[n] or 1 } end,
		say = function(who, msg) env.chats[#env.chats + 1] = { who = who, msg = msg } end,
		sound = function(snd, who) env.sounds[#env.sounds + 1] = { snd = snd, who = who } end,
		zone_at = function(pos)
			local tz = TL.zone_at(pos.x, pos.z, pos.y)
			if tz then return tz end
			return CL.zone_at(pos.x, pos.z)
		end,
		teleport = function(who, id)
			env.teleports[#env.teleports + 1] = { who = who, id = id }
			local pl = env.players[who]
			for _, hook in ipairs(env.cm.on_teleport) do
				if hook(who, id, pl.obj) then return true end
			end
			local lm = N.find_landmark(id)
			if lm and pl then
				pl.obj:set_pos(lm.pos)
				return true
			end
			return false, "unknown"
		end,
	}

	N.bind(env.core, env.cm)

	function env.join(p)
		for _, cb in ipairs(env.join_cbs) do cb(p.obj) end
	end
	function env.leave(p)
		for _, cb in ipairs(env.leave_cbs) do cb(p.obj) end
	end
	function env.tick(dt)
		for _, cb in ipairs(env.globalsteps) do cb(dt or 0.5) end
	end
	function env.submit(p, form, fields)
		for _, cb in ipairs(env.recv_cbs) do
			if cb(p.obj, form, fields) then return true end
		end
		return false
	end

	return env
end

T.run("bound runtime: join minimap/compass setup, zero packet spam, /minimap, underground auto-radar & /compass", function()
	local env = make_mock_runtime()
	local alice = env.add_player("alice", { x = 0, y = 1, z = -44 }, 0)
	env.join(alice)

	-- Minimap flags & 0-indexed surface 2D mode on join
	T.eq(alice.hud_flags.healthbar, false, "healthbar disabled")
	T.eq(alice.hud_flags.breathbar, false, "breathbar disabled")
	T.eq(alice.hud_flags.minimap, true, "minimap enabled on join")
	T.eq(alice.hud_flags.minimap_radar, true, "minimap_radar enabled on join")
	T.eq(#alice.minimap_modes, 4, "4 minimap modes")
	T.eq(alice.minimap_selected, 0, "selected_mode is 0-indexed surface 2D")
	T.eq(alice.minimap_modes[1].type, "surface", "mode 0 is surface")
	T.eq(alice.minimap_modes[3].type, "radar", "mode 2 is radar")
	T.eq(alice.minimap_modes[4].type, "off", "mode 3 is off")

	-- Right-aligned below-minimap Compass HUD created with 2 elements and zero packet spam on idle ticks
	local hud_cnt = 0
	local ys = {}
	for _, h in pairs(alice.huds) do
		hud_cnt = hud_cnt + 1
		T.eq(h.position.x, 1, "compass right-aligned x=1 (zero top-left chat overlap)")
		T.eq(h.position.y, 0, "compass top-anchored y=0")
		T.eq(h.alignment.x, -1, "compass right-aligned alignment.x=-1")
		T.eq(h.alignment.y, 1, "compass top-aligned alignment.y=1")
		T.eq(h.offset.x, -16, "compass right margin offset.x=-16")
		ys[#ys + 1] = h.offset.y
	end
	table.sort(ys)
	T.eq(hud_cnt, 2, "two compass HUD lines created")
	T.eq(ys[1], 228, "compass line 1 sits cleanly below circular minimap (y=228)")
	T.eq(ys[2], 248, "compass line 2 sits cleanly below line 1 (y=248)")
	local before_changes = alice.hud_changes
	env.tick(0.5)
	env.tick(0.5)
	T.eq(alice.hud_changes, before_changes, "zero hud_change packets when stationary")

	-- Auto-switch to underground radar when descending to y=-18, back to surface at y=1
	alice.obj:set_pos({ x = 146, y = -18, z = -76 })
	env.tick(0.5)
	T.eq(alice.minimap_selected, 2, "auto-switches to radar (index 2) underground")
	alice.obj:set_pos({ x = 146, y = 1, z = -76 })
	env.tick(0.5)
	T.eq(alice.minimap_selected, 0, "auto-returns to surface (index 0) on surface")

	-- Manual /minimap off is strictly respected even when descending underground AND shifts compass HUD up
	local ok_off = env.cmds.minimap.func("alice", "off")
	T.eq(ok_off, true, "/minimap off succeeds")
	T.eq(alice.minimap_selected, 3, "/minimap off selects index 3")
	local off_ys = {}
	for _, h in pairs(alice.huds) do off_ys[#off_ys + 1] = h.offset.y end
	table.sort(off_ys)
	T.eq(off_ys[1], 16, "/minimap off shifts compass line 1 up to y=16")
	T.eq(off_ys[2], 36, "/minimap off shifts compass line 2 up to y=36")
	alice.obj:set_pos({ x = 146, y = -18, z = -76 })
	env.tick(0.5)
	T.eq(alice.minimap_selected, 3, "manual /minimap off is NOT overridden underground")

	-- /minimap wide, radar, on (restores below-minimap compass offset)
	T.eq(env.cmds.minimap.func("alice", "wide"), true)
	T.eq(alice.minimap_selected, 1, "/minimap wide selects index 1")
	local wide_ys = {}
	for _, h in pairs(alice.huds) do wide_ys[#wide_ys + 1] = h.offset.y end
	table.sort(wide_ys)
	T.eq(wide_ys[1], 228, "/minimap wide restores compass line 1 below minimap (y=228)")
	T.eq(wide_ys[2], 248, "/minimap wide restores compass line 2 below minimap (y=248)")
	T.eq(env.cmds.minimap.func("alice", "radar"), true)
	T.eq(alice.minimap_selected, 2, "/minimap radar selects index 2")
	T.eq(env.cmds.minimap.func("alice", "on"), true)
	T.eq(alice.minimap_selected, 0, "/minimap on selects index 0")

	-- /compass off removes HUDs; /compass on restores them
	T.eq(env.cmds.compass.func("alice", "off"), true)
	local remaining = 0
	for _ in pairs(alice.huds) do remaining = remaining + 1 end
	T.eq(remaining, 0, "/compass off removes compass HUD elements")
	T.eq(env.cmds.compass.func("alice", "on"), true)
	remaining = 0
	for _ in pairs(alice.huds) do remaining = remaining + 1 end
	T.eq(remaining, 2, "/compass on restores both compass HUD elements")

	-- /home teleports to foyer
	T.eq(env.cmds.home.func("alice", ""), true)
	T.eq(env.teleports[#env.teleports].id, "foyer", "/home teleports to foyer")
end)

T.run("bound runtime: /track 3D waypoint beacon, amber compass line, auto-arrival chime, /map handlers & 5-dialog guard", function()
	local env = make_mock_runtime()
	local bob = env.add_player("bob", { x = 0, y = 1, z = -44 }, 0)
	env.tiers.bob = 1
	env.join(bob)

	-- /track market adds a live 3D waypoint HUD element
	local ok_trk, msg_trk = env.cmds.track.func("bob", "market")
	T.eq(ok_trk, true, "/track market succeeds")
	T.ok(msg_trk:find("Symmetry Market Square", 1, true) ~= nil, "track confirmation mentions landmark")
	local wp_hud = nil
	for _, h in pairs(bob.huds) do
		if h.type == "waypoint" then wp_hud = h end
	end
	T.ok(wp_hud ~= nil, "3D waypoint HUD element added")
	T.eq(wp_hud.name, "★ Symmetry Market Square", "waypoint name has star prefix")
	T.eq(wp_hud.text, " m", "waypoint distance suffix")
	T.eq(wp_hud.number, 0xFFD87A, "waypoint amber/gold color")
	T.eq(wp_hud.precision, 1, "waypoint precision 1")

	-- Compass Line 2 turned warm gold (0xFFD87A) showing tracked waypoint
	local st = N.get_state("bob")
	T.eq(st.color2, 0xFFD87A, "compass line 2 turns warm gold while tracking")
	T.ok(st.line2:find("Waypoint: Symmetry Market Square", 1, true) ~= nil, "compass line 2 shows waypoint")

	-- Arriving within 8 blocks auto-clears waypoint, plays chime, and chats confirmation
	local sounds_before = #env.sounds
	bob.obj:set_pos({ x = 2, y = 1, z = -150 })
	env.tick(0.5)
	T.eq(st.tracked, nil, "waypoint auto-cleared upon arrival")
	T.eq(st.wp_hud_id, nil, "waypoint HUD id cleared")
	T.eq(#env.sounds, sounds_before + 1, "arrival chime played")
	T.eq(env.sounds[#env.sounds].snd, "crystalminer_right", "pleasant arrival chime")
	T.ok(env.chats[#env.chats].msg:find("Arrived at Symmetry Market Square!", 1, true) ~= nil, "arrival chat sent")
	T.eq(st.color2, 0xB8D0E8, "compass line 2 returns to cool silver after arrival")

	-- /map opens crystalminer:world_map across all 3 tabs + handles Track, Go, locked worlds, Geodes, Junctions, Home
	T.eq(env.cmds.map.func("bob", ""), true, "/map opens")
	T.eq(env.shown[#env.shown].form, N.MAP_FORM, "world_map formspec shown")
	env.submit(bob, N.MAP_FORM, { tab_2 = "1" })
	T.ok(env.shown[#env.shown].fs:find("Underground Crystal Mine", 1, true) ~= nil, "tab_2 switches to Underground Mine")
	env.submit(bob, N.MAP_FORM, { go_amethyst_cathedral = "1" })
	T.eq(bob.pos.x, 86, "Go amethyst_cathedral teleports to exact walkable goal x")
	T.eq(bob.pos.y, -18, "Go amethyst_cathedral teleports underground y=-18")
	T.eq(bob.pos.z, -28, "Go amethyst_cathedral teleports to exact walkable goal z")

	-- Tab 3 locked world blocks [Go] but allows [Track]; unlocked world & junction allow [Go]
	env.cmds.map.func("bob", "continent")
	local tp_before = #env.teleports
	env.submit(bob, N.MAP_FORM, { go_mystery_lab = "1" })
	T.eq(#env.teleports, tp_before, "locked Tier-4 mystery_lab blocks Go for Tier-1 player")
	T.ok(env.shown[#env.shown].fs:find("Locked until Tier 4", 1, true) ~= nil, "locked notice displayed")

	env.submit(bob, N.MAP_FORM, { track_mystery_lab = "1" })
	T.eq(st.tracked.id, "mystery_lab", "locked world CAN still be tracked")
	env.submit(bob, N.MAP_FORM, { clear_wp = "1" })
	T.eq(st.tracked, nil, "clear_wp clears waypoint")

	env.submit(bob, N.MAP_FORM, { go_junction_sw = "1" })
	T.eq(bob.pos.x, 480, "Go junction_sw teleports to SW Junction x")
	T.eq(bob.pos.z, 477, "Go junction_sw lands clear of Cartographer Vera & waystone")

	env.cmds.map.func("bob", "town")
	env.submit(bob, N.MAP_FORM, { go_foyer = "1" })
	T.eq(env.teleports[#env.teleports].id, "foyer", "Back to Museum Foyer teleports to foyer")

	-- Strict non-interference across ALL 5 protected dialogs
	for _, form in ipairs(BLOCKED_DIALOGS) do
		env.active_window.bob = form
		local shown_before = #env.shown
		local ok_open = env.cmds.map.func("bob", "")
		T.eq(ok_open, false, "/map blocked while " .. form .. " is open")
		T.eq(#env.shown, shown_before, "zero show_formspec calls while " .. form .. " is open")
		T.eq(env.cm.is_protected_dialog("bob"), true, "cm.is_protected_dialog detects " .. form)
	end
	env.active_window.bob = nil

	-- Leave cleanup removes all HUD elements and state
	env.cmds.track.func("bob", "library")
	env.leave(bob)
	T.eq(N.get_state("bob"), nil, "nav_state cleaned on disconnect")
	local leftovers = 0
	for _ in pairs(bob.huds) do leftovers = leftovers + 1 end
	T.eq(leftovers, 0, "all navigation HUDs removed on disconnect")
end)

---------------------------------------------------------------------------- 5. Anti-Spoiler & GSET Audit

T.run("STRICT ZERO 4/m or CrystalMiner leaks across source & all rendered map formspecs, and GSET audit", function()
	local forbidden_pg = "4" .. "/m"
	local forbidden_brand = { "CrystalMiner", "Crystalminer" }
	for _, path in ipairs({ "mods/crystalminer/navigation.lua", "mods/crystalminer/support.lua" }) do
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:lower():find(forbidden_pg, 1, true) == nil, path .. " has ZERO occurrences of 4/m")
		for _, bad in ipairs(forbidden_brand) do
			T.ok(src:find(bad, 1, true) == nil, path .. " has ZERO occurrences of " .. bad)
		end
	end

	-- Audit every tab and tier combination of rendered /map formspecs
	for tab = 1, 3 do
		for tier = 0, 4 do
			local fs = N.map_formspec({
				pos = tab == 2 and { x = 146, y = -18, z = -76 } or (tab == 3 and { x = 720, y = 1, z = 880 } or { x = 0, y = 1, z = -44 }),
				yaw = 0,
				tab = tab,
				tier = tier,
				tracked_id = "mystery_lab",
				selected_id = "mystery_lab",
			})
			T.ok(fs:lower():find(forbidden_pg, 1, true) == nil,
				"rendered /map tab=" .. tab .. " tier=" .. tier .. " has ZERO 4/m")
			for _, bad in ipairs(forbidden_brand) do
				T.ok(fs:find(bad, 1, true) == nil,
					"rendered /map tab=" .. tab .. " tier=" .. tier .. " has ZERO " .. bad)
			end
		end
	end

	-- Bytecode GSET verification via in-process jit.bc.dump (works even under luajit -joff wrappers)
	local function count_gsets(path)
		local ok, bc = pcall(require, "jit.bc")
		if ok and bc and bc.dump then
			local n = 0
			bc.dump(assert(loadfile(path)), {
				write = function(_, s) for _ in s:gmatch("%sGSET%s") do n = n + 1 end end,
				flush = function() end,
			}, true)
			return n
		end
		local p = assert(io.popen("luajit -bl " .. path, "r"))
		local out = p:read("*a") or ""
		p:close()
		local n = 0
		for _ in out:gmatch("%sGSET%s") do n = n + 1 end
		return n
	end
	T.eq(count_gsets("mods/crystalminer/navigation.lua"), 0, "navigation.lua has GSET == 0")
	T.eq(count_gsets("mods/crystalminer/support.lua"), 0, "support.lua has GSET == 0")
	T.eq(count_gsets("mods/crystalminer/init.lua"), 1, "init.lua has GSET == 1")
end)

T.run("Formspec UI hygiene: zero bgcolor[...;true], zero clipped buttons, zero overlaps across all /map tabs", function()
	local function utf8_len(s)
		local n = 0
		for _ in tostring(s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
		return n
	end
	local function unescape(s) return (s:gsub("\\(.)", "%1")) end
	local function parse_buttons(fs)
		local out = {}
		local i, len, in_scroll = 1, #fs, false
		while i <= len do
			local s, e, kind = fs:find("([a-z_]+)%[", i)
			if not s then break end
			if kind == "scroll_container" then in_scroll = true
			elseif kind == "scroll_container_end" then in_scroll = false end
			if kind == "button" or kind == "button_exit" then
				local j, buf = e + 1, {}
				while j <= len do
					local ch = fs:sub(j, j)
					if ch == "\\" and j < len then buf[#buf + 1] = fs:sub(j, j + 1); j = j + 2
					elseif ch == "]" then break
					else buf[#buf + 1] = ch; j = j + 1 end
				end
				local inner = table.concat(buf)
				local parts, cur, k = {}, {}, 1
				while k <= #inner do
					local ch = inner:sub(k, k)
					if ch == "\\" and k < #inner then cur[#cur + 1] = inner:sub(k, k + 1); k = k + 2
					elseif ch == ";" then parts[#parts + 1] = table.concat(cur); cur = {}; k = k + 1
					else cur[#cur + 1] = ch; k = k + 1 end
				end
				parts[#parts + 1] = table.concat(cur)
				local x, y = parts[1]:match("^([^,]+),([^,]+)$")
				local w, h = parts[2]:match("^([^,]+),([^,]+)$")
				local label = unescape(parts[4] or "")
				local max_line = 0
				for line in (label .. "\n"):gmatch("(.-)\n") do
					local l = utf8_len(line)
					if l > max_line then max_line = l end
				end
				out[#out + 1] = {
					x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h),
					name = parts[3] or "", label = label, chars = max_line, scroll = in_scroll,
				}
				i = j + 1
			else
				i = e + 1
			end
		end
		return out
	end

	-- Verify ZERO bgcolor[...;true] across mods/crystalminer/*.lua
	local p_ls = assert(io.popen("ls mods/crystalminer/*.lua"))
	local lua_files = p_ls:read("*a")
	p_ls:close()
	for path in lua_files:gmatch("[^\r\n]+") do
		local f = assert(io.open(path, "rb"))
		local src = f:read("*a")
		f:close()
		T.ok(src:find("bgcolor%[[^%]]*;true%]") == nil, path .. " has zero bgcolor[...;true]")
	end

	local checked = 0
	for tab = 1, 3 do
		for _, tier in ipairs({ 0, 1, 4 }) do
			for _, trk in ipairs({ false, true }) do
				local fs = N.map_formspec({
					pos = tab == 2 and { x = 146, y = -18, z = -76 }
						or (tab == 3 and { x = 480, y = 1, z = 480 } or { x = 0, y = 1, z = -44 }),
					yaw = 0,
					tab = tab,
					tier = tier,
					tracked_id = trk and (tab == 2 and "amethyst_cathedral" or (tab == 3 and "mystery_lab" or "market")) or nil,
				})
				T.ok(fs:find("bgcolor%[[^%]]*;both;", 1) ~= nil, "tab=" .. tab .. " uses solid both bgcolor")
				local btns = parse_buttons(fs)
				local sz_w, sz_h = fs:match("size%[([^,]+),([^%]]+)%]")
				sz_w, sz_h = tonumber(sz_w), tonumber(sz_h)
				for idx, b in ipairs(btns) do
					checked = checked + 1
					local need = b.chars * 0.160 + 0.30
					T.ok(b.w and b.w >= need, string.format(
						"/map tab=%d tier=%d button '%s' clips text: w=%.2f < need=%.2f (chars=%d, label=%q)",
						tab, tier, b.name, b.w or -1, need, b.chars, b.label))
					if not b.scroll and sz_w and sz_h then
						T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= sz_w + 0.01 and b.y + b.h <= sz_h + 0.01,
							string.format("/map tab=%d button '%s' inside bounds", tab, b.name))
					end
					for j = idx + 1, #btns do
						local o = btns[j]
						if b.scroll == o.scroll then
							local ox = math.min(b.x + b.w, o.x + o.w) - math.max(b.x, o.x)
							local oy = math.min(b.y + b.h, o.y + o.h) - math.max(b.y, o.y)
							T.ok(not (ox > 0.005 and oy > 0.005), string.format(
								"/map tab=%d buttons '%s' and '%s' overlap (ox=%.2f, oy=%.2f)", tab, b.name, o.name, ox, oy))
						end
					end
				end
			end
		end
	end
	T.ok(checked >= 400, "verified >= 400 /map buttons (" .. checked .. ")")
end)

T.run("Stage2 navigation: world arrival plaza clear, cm.unlocked override, scrollbar persistence, Clock Tower pin, expanded sel_card, and stationary HUD cache", function()
	local env = make_mock_runtime()
	-- Track place_label/zone_at calls to verify stationary HUD skip.
	local zone_calls = 0
	local orig_zone_at = env.cm.zone_at
	env.cm.zone_at = function(pos)
		zone_calls = zone_calls + 1
		return orig_zone_at(pos)
	end
	env.core.explode_scrollbar_event = function(raw)
		local t, v = tostring(raw):match("^([^:]+):(%-?%d+)$")
		return { type = t or "INV", value = tonumber(v) or 0 }
	end
	local tour_unlocked = false
	env.cm.live_by_id = function(id)
		if id == "mystery_lab" then return { area = { id = "mystery_lab", tier = 4, name = "Mystery Lab" } } end
		if id == "mirror_plaza" then return { area = { id = "mirror_plaza", tier = 1, name = "Mirror Plaza" } } end
		return nil
	end
	env.cm.unlocked = function(name, live)
		if tour_unlocked and live.area.id == "mystery_lab" then return true end
		return (env.tiers[name] or 0) >= live.area.tier
	end
	env.cm.region_near = function(pos)
		-- Simulate Mirror Plaza world box (landing plaza is 25m south of (400, 1, 400)).
		if pos.x >= 350 and pos.x <= 450 and pos.z >= 350 and pos.z <= 450 then
			return { area = { id = "mirror_plaza", name = "Mirror Plaza", tier = 1 } }
		end
		return nil
	end

	local alice = env.add_player("alice", { x = 0, y = 1, z = -44 }, 0)
	env.tiers.alice = 1
	env.join(alice)

	-- 1. Stationary compass HUD skips recompute (zero zone_at/nearest_landmark calls when unchanged).
	local calls_after_join = zone_calls
	env.tick(0.5)
	env.tick(0.5)
	env.tick(0.5)
	T.eq(zone_calls, calls_after_join, "stationary ticks skip update_compass_hud recompute")

	-- 2. Tracked Symmetry World waypoint clears at landing plaza (25m south of lm.pos) via region_near.
	T.eq(env.cmds.track.func("alice", "mirror_plaza"), true, "/track mirror_plaza succeeds")
	alice.obj:set_pos({ x = 400, y = 1, z = 375 }) -- 25m south of lm.pos (400, 1, 400) -> > 8m!
	env.tick(0.5)
	local st = N.get_state("alice")
	T.eq(st.tracked, nil, "world waypoint cleared upon entering world arrival plaza (25m from centre)")
	T.ok(env.chats[#env.chats].msg:find("Arrived at Mirror Plaza!", 1, true) ~= nil, "world arrival message sent")

	-- 3. /map respects cm.unlocked override (e.g. during /tour).
	env.cmds.map.func("alice", "continent")
	local tp_before = #env.teleports
	env.submit(alice, N.MAP_FORM, { go_mystery_lab = "1" })
	T.eq(#env.teleports, tp_before, "mystery_lab blocked when cm.unlocked is false")
	tour_unlocked = true
	env.cmds.map.func("alice", "continent")
	local fs_unlocked = env.shown[#env.shown].fs
	T.ok(fs_unlocked:find("button[4.94,", 1, true) ~= nil, "tab 3 renders action buttons")
	env.submit(alice, N.MAP_FORM, { go_mystery_lab = "1" })
	T.eq(#env.teleports, tp_before + 1, "mystery_lab Go permitted when cm.unlocked override returns true")
	tour_unlocked = false

	-- 4. Scrollbar position persists across Track clicks and resets on tab switch.
	env.cmds.map.func("alice", "town")
	env.submit(alice, N.MAP_FORM, { nav_scroll = "CHG:42", track_belltower = "1" })
	local fs_scrolled = env.shown[#env.shown].fs
	T.ok(fs_scrolled:find("scrollbar[17.50,5.70;0.28,5.60;vertical;nav_scroll;42]", 1, true) ~= nil,
		"nav_scroll persisted value 42 across Track redraw with expanded sel_card geometry")
	env.submit(alice, N.MAP_FORM, { tab_3 = "1" })
	local fs_tab3 = env.shown[#env.shown].fs
	T.ok(fs_tab3:find("scrollbar[17.50,5.70;0.28,5.60;vertical;nav_scroll;0]", 1, true) ~= nil,
		"switching tabs resets nav_scroll to 0")

	-- 5. Tab 1 removes duplicate top_foyer, expands sel_card (h=2.00, text h=1.34), and harmonizes pin labels.
	local fs_town = N.map_formspec({ pos = { x = 0, y = 1, z = -44 }, yaw = 0, tab = 1, tier = 1 })
	T.eq(fs_town:find("top_foyer", 1, true), nil, "duplicate top_foyer button removed")
	T.ok(fs_town:find("go_foyer;Back to Museum Foyer (/home)", 1, true) ~= nil, "single go_foyer button retained")
	T.ok(fs_town:find("sel_clocktower", 1, true) ~= nil, "Tab 1 includes clickable Clock Tower pin")
	T.ok(fs_town:find("box[11.35,3.32;6.37,2.00;", 1, true) ~= nil, "sel_card expanded to h=2.00 (+0.38u)")
	T.ok(fs_town:find("hypertext[11.50,3.40;6.08,1.34;sel_card;", 1, true) ~= nil, "sel_card hypertext expanded to h=1.34")
	T.ok(fs_town:find("scroll_container[11.32,5.70;6.12,5.60;", 1, true) ~= nil, "scroll list shifted to y=5.70, view_h=5.60")
	T.eq(N.LANDMARK_BY_ID.cafe.short, "Café", "cafe short pin harmonized to Café")
	T.eq(N.LANDMARK_BY_ID.mine.short, "Mine Entry", "mine short pin harmonized to Mine Entry")
	T.eq(N.LANDMARK_BY_ID.inversion_core.short, "Inversion", "inversion_core pin harmonized to Inversion")
	T.eq(N.LANDMARK_BY_ID.impossible_room.short, "No 5-Fold", "impossible_room pin harmonized to No 5-Fold")
end)

T.finish()
