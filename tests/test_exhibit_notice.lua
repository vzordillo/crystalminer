package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local N = loadfile("mods/crystalminer/exhibit_notice.lua")()
local T = require("testlib")

print("exhibit notice")

T.run("stages build readable status lines", function()
	local title, line = N.lines("searching", 7)
	T.eq(title, "Loading a random crystal structure")
	T.eq(line, "Searching the Materials Project.. 7 s")
	local _, checking = N.lines("checking", 3, "Checking record 3 of up to 60")
	T.eq(checking, "Checking record 3 of up to 60 3 s")
	local _, building = N.lines("building", 4)
	T.eq(building, "4 s")
end)

T.run("dots and elapsed text cycle", function()
	T.eq(N.dots(0), "."); T.eq(N.dots(1), ".."); T.eq(N.dots(2), "..."); T.eq(N.dots(3), ".")
	T.eq(N.elapsed(7.9), "7 s"); T.eq(N.elapsed(-1), "0 s")
end)

T.run("success and failure text", function()
	local title, line = N.success("MgMn4O8-0", 3)
	T.eq(title, "Structure ready: MgMn4O8-0"); T.eq(line, "Entering exhibit room 3")
	local fail_title, fail_line = N.failure("Could not load a new structure; showing fallback")
	T.eq(fail_title, "Loading crystal structure"); T.eq(fail_line, "Could not load a new structure; showing fallback")
end)

T.run("long display names are bounded", function()
	local long = N.display_name(string.rep("x", 100))
	T.ok(#long <= 48, "name length")
	T.ok(long:sub(-3) == "...", "ellipsis")
end)

T.run("HUD elements pass both type and hud_elem_type and reuse ids on update", function()
	local added, changes, removed, leave_cbs = {}, {}, 0, {}
	local player = {
		get_player_name = function() return "alice" end,
		get_hp = function() return 20 end,
		hud_add = function(_, def)
			added[#added + 1] = def
			return #added
		end,
		hud_change = function(_, id, field, val)
			changes[#changes + 1] = { id = id, field = field, val = val }
		end,
		hud_remove = function() removed = removed + 1 end,
	}
	local saved_core, saved_cm = rawget(_G, "core"), rawget(_G, "crystalminer")
	rawset(_G, "core", {
		get_us_time = function() return 1000000 end,
		get_player_by_name = function(n) return n == "alice" and player or nil end,
		after = function() end,
		register_on_leaveplayer = function(fn) leave_cbs[#leave_cbs + 1] = fn end,
	})
	rawset(_G, "crystalminer", {})
	local ok, err = pcall(function()
		local mod = loadfile("mods/crystalminer/exhibit_notice.lua")()
		mod.begin("alice", 1)
		T.eq(#added, 2, "two HUD elements added")
		T.eq(added[1].type, "text", "title type=text")
		T.eq(added[1].hud_elem_type, "text", "title hud_elem_type=text")
		T.eq(added[2].type, "text", "status type=text")
		T.eq(added[2].hud_elem_type, "text", "status hud_elem_type=text")
		mod.update("alice", "checking", "Checking record 1 of up to 60")
		T.eq(#added, 2, "update does not re-add HUD elements")
		T.ok(#changes >= 2, "update changes HUD text")
		for _, cb in ipairs(leave_cbs) do cb(player) end
		T.eq(removed, 2, "leaveplayer removes both HUD elements")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	if not ok then error(err) end
end)

T.run("rapid begin/finish cycles clean up prior HUD elements with zero leaks", function()
	local live_huds, next_id, added_total, removed_total, timers = {}, 0, 0, 0, {}
	local clock_s = 100
	local player = {
		get_player_name = function() return "bob" end,
		get_hp = function() return 20 end,
		hud_add = function(_, def)
			next_id = next_id + 1
			added_total = added_total + 1
			live_huds[next_id] = def.text
			return next_id
		end,
		hud_change = function(_, id, _, val)
			if live_huds[id] ~= nil then live_huds[id] = val end
		end,
		hud_remove = function(_, id)
			if live_huds[id] ~= nil then
				live_huds[id] = nil
				removed_total = removed_total + 1
			end
		end,
	}
	local function live_count()
		local n = 0
		for _ in pairs(live_huds) do n = n + 1 end
		return n
	end
	local saved_core, saved_cm = rawget(_G, "core"), rawget(_G, "crystalminer")
	rawset(_G, "core", {
		get_us_time = function() return clock_s * 1000000 end,
		get_player_by_name = function(n) return n == "bob" and player or nil end,
		after = function(_, fn, arg) timers[#timers + 1] = { fn = fn, arg = arg } end,
		register_on_leaveplayer = function() end,
	})
	rawset(_G, "crystalminer", {})
	local ok, err = pcall(function()
		local mod = loadfile("mods/crystalminer/exhibit_notice.lua")()
		for i = 1, 5 do
			mod.begin("bob", 1)
			T.eq(live_count(), 2, "cycle " .. i .. " after begin has exactly 2 live HUDs")
			mod.finish("bob", true, "SrTiO3", 1)
			T.eq(live_count(), 2, "cycle " .. i .. " after finish has exactly 2 live HUDs")
		end
		T.eq(added_total, 10, "5 rapid cycles added 10 HUD elements")
		T.eq(removed_total, 8, "previous 4 cycles' HUD elements were immediately removed")
		-- Advance clock past SUCCESS_SECONDS and run queued timers: stale timers no-op, latest removes final 2.
		clock_s = clock_s + mod.SUCCESS_SECONDS + 1
		local q = timers
		timers = {}
		for _, t in ipairs(q) do t.fn(t.arg) end
		T.eq(live_count(), 0, "0 leaked HUD IDs remain after expiry")
		T.eq(removed_total, 10, "all 10 HUD elements cleanly removed")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	if not ok then error(err) end
end)

T.finish()
