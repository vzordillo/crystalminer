package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local T = require("testlib")

print("modes (/step and /byhand)")

local function new_modes_env()
	local nodes = {}
	local players = {}
	local afters = {}
	local cmds = {}
	local leave_cbs = {}
	local chats = {}
	local hud_texts = {}
	local hud_next = 0
	local function nkey(p) return p.x .. "," .. p.y .. "," .. p.z end

	local reg_a = S.region({ min = { 0, 1, 0 }, size = { 7, 7, 7 }, generators = { "-x,y,z" } })
	local reg_b = S.region({ min = { 100, 1, 0 }, size = { 7, 7, 7 }, generators = { "-x,y,z" } })
	local live_a = { area = { id = "reg_a", name = "Region A" }, symbol = "m", region = reg_a }
	local live_b = { area = { id = "reg_b", name = "Region B" }, symbol = "m", region = reg_b }
	local function in_reg(r, p)
		return p.x >= r.min[1] and p.x < r.min[1] + r.size[1]
			and p.y >= r.min[2] and p.y < r.min[2] + r.size[2]
			and p.z >= r.min[3] and p.z < r.min[3] + r.size[3]
	end
	local function region_at(p)
		if in_reg(reg_a, p) then return live_a end
		if in_reg(reg_b, p) then return live_b end
		return nil
	end

	local function make_player(name, pos)
		local p = {
			_pos = { x = pos.x, y = pos.y, z = pos.z },
			get_player_name = function() return name end,
			get_pos = function(self) return { x = self._pos.x, y = self._pos.y, z = self._pos.z } end,
			set_pos = function(self, np) self._pos = { x = np.x, y = np.y, z = np.z } end,
			hud_add = function(_, def)
				hud_next = hud_next + 1
				hud_texts[name] = def.text
				return hud_next
			end,
			hud_change = function(_, _, field, val)
				if field == "text" then hud_texts[name] = val end
			end,
			hud_remove = function() hud_texts[name] = nil end,
		}
		players[name] = p
		return p
	end

	local fake_core = {
		get_player_by_name = function(n) return players[n] end,
		get_connected_players = function()
			local out = {}
			for _, p in pairs(players) do out[#out + 1] = p end
			return out
		end,
		get_node = function(p) return { name = nodes[nkey(p)] or "air" } end,
		set_node = function(p, n) nodes[nkey(p)] = n.name end,
		remove_node = function(p) nodes[nkey(p)] = "air" end,
		after = function(delay, fn) afters[#afters + 1] = { delay = delay, fn = fn } end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		register_on_leaveplayer = function(fn) leave_cbs[#leave_cbs + 1] = fn end,
		colorize = function(_, s) return s end,
		add_particlespawner = function() end,
	}
	local fake_cm = {
		S = S,
		say = function(n, m) chats[#chats + 1] = { n, m } end,
		region_at = region_at,
		load_region = function() end,
		on_place = {},
		on_dig = {},
		on_area = {},
	}
	local fake_vec = {
		round = function(v) return { x = math.floor(v.x + 0.5), y = math.floor(v.y + 0.5), z = math.floor(v.z + 0.5) } end,
		subtract = function(a, b) return { x = a.x - b, y = a.y - b, z = a.z - b } end,
		add = function(a, b) return { x = a.x + b, y = a.y + b, z = a.z + b } end,
	}
	return {
		core = fake_core, cm = fake_cm, vec = fake_vec,
		nodes = nodes, players = players, afters = afters, cmds = cmds,
		leave_cbs = leave_cbs, chats = chats, hud_texts = hud_texts,
		live_a = live_a, live_b = live_b, make_player = make_player, nkey = nkey,
	}
end

local function with_env(fn)
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local saved_trim = string.trim
	if not string.trim then
		string.trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	end
	local env = new_modes_env()
	rawset(_G, "core", env.core)
	rawset(_G, "crystalminer", env.cm)
	rawset(_G, "vector", env.vec)
	assert(loadfile("mods/crystalminer/modes.lua"))()
	local ok, err = pcall(fn, env)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "vector", saved_vec)
	string.trim = saved_trim
	if not ok then error(err) end
end

T.run("[P4-2] /byhand on_dig does not suppress symmetry in other regions and handles multi-player digs", function()
	with_env(function(env)
		env.make_player("alice", { x = 1, y = 1, z = 1 })
		env.make_player("bob", { x = 1, y = 1, z = 1 })
		env.cmds.byhand.func("alice", "")
		-- Alice places seed at (1, 1, 1) in Region A (mirror image is (5, 1, 1)).
		local seed = { x = 1, y = 1, z = 1 }
		local img = { x = 5, y = 1, z = 1 }
		env.core.set_node(seed, { name = "crystalminer:red" })
		T.eq(env.cm.on_place[1]("alice", seed, { name = "crystalminer:red" }), true, "seed accepted")
		T.ok(env.cm.byhand.alice.seed ~= nil, "seed recorded")

		-- Alice walks to Region B and digs a block there -> on_dig MUST return false so copy_to_images runs!
		local other_pos = { x = 101, y = 1, z = 1 }
		T.eq(env.cm.on_dig[1]("alice", other_pos), false, "dig in other region returns false")
		T.ok(env.cm.byhand.alice ~= nil and env.cm.byhand.alice.seed ~= nil, "Region A puzzle untouched")

		-- Another player (bob) digs Alice's seed in Region A -> Alice's /byhand ends cleanly, and returns false for bob.
		T.eq(env.cm.on_dig[1]("bob", seed), false, "bob dig uses normal symmetry copy")
		T.eq(env.cm.byhand.alice, nil, "alice byhand ended when bob dug her seed")

		-- Start again: alice places seed in a 4-copy region or 2-copy region, bob digs the mirror image -> orbit hits seed -> ends cleanly.
		env.cmds.byhand.func("alice", "")
		env.core.set_node(seed, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", seed, { name = "crystalminer:red" })
		T.eq(env.cm.on_dig[1]("bob", img), false, "bob digs image in Region A")
		T.eq(env.cm.byhand.alice, nil, "alice byhand ended when bob's symmetric dig erased her seed")
	end)
end)

T.run("[P4-13] /step relocates trapped players, versions HUD timers, and completes copies on area leave or disconnect", function()
	with_env(function(env)
		local alice = env.make_player("alice", { x = 1, y = 1, z = 1 })
		local bob = env.make_player("bob", { x = 5, y = 1, z = 1 }) -- standing at mirror image of (1,1,1)!
		env.cmds.step.func("alice", "on")

		-- First placement: seed at (1, 1, 1), image at (5, 1, 1) where bob stands.
		local s1 = { x = 1, y = 1, z = 1 }
		env.core.set_node(s1, { name = "crystalminer:blue" })
		-- on_place[2] is step mode (on_place[1] is byhand)
		T.eq(env.cm.on_place[2]("alice", s1, { name = "crystalminer:blue" }), true)
		local first_copy_cb = env.afters[1].fn
		local first_clear_cb = env.afters[2].fn

		-- Second overlapping placement BEFORE first clear timer fires: seed at (1, 2, 1), image at (5, 2, 1).
		local s2 = { x = 1, y = 2, z = 1 }
		env.core.set_node(s2, { name = "crystalminer:green" })
		T.eq(env.cm.on_place[2]("alice", s2, { name = "crystalminer:green" }), true)
		local second_hud_before = env.hud_texts.alice
		T.ok(second_hud_before ~= nil, "second placement set HUD")

		-- Fire first placement's copy callback -> places block at (5,1,1), relocates bob upward, does NOT overwrite second HUD!
		first_copy_cb()
		T.eq(env.core.get_node({ x = 5, y = 1, z = 1 }).name, "crystalminer:blue", "first copy placed")
		T.ok(bob._pos.y > 1, "trapped player relocated upward")
		T.eq(env.hud_texts.alice, second_hud_before, "older /step copy did not clobber newer HUD")

		-- Fire first placement's HUD clear timer -> MUST NOT clear second placement's HUD!
		first_clear_cb()
		T.eq(env.hud_texts.alice, second_hud_before, "older clear timer did not wipe newer HUD")

		-- Alice leaves Region A (on_area fires with live_b) -> second placement's pending copy completes immediately and HUD clears!
		env.cm.on_area[1]("alice", "reg_b", env.live_b)
		T.eq(env.core.get_node({ x = 5, y = 2, z = 1 }).name, "crystalminer:green", "leaving region completed pending /step copy")
		T.eq(env.hud_texts.alice, nil, "leaving region cleared /step HUD")

		-- Third placement followed by disconnect -> completes pending copy cleanly and cleans state!
		local s3 = { x = 1, y = 3, z = 1 }
		env.core.set_node(s3, { name = "crystalminer:yellow" })
		env.cm.on_place[2]("alice", s3, { name = "crystalminer:yellow" })
		env.leave_cbs[1](alice)
		T.eq(env.core.get_node({ x = 5, y = 3, z = 1 }).name, "crystalminer:yellow", "disconnect completed pending /step copy")
		T.eq(env.cm.step_on.alice, nil, "disconnect cleared step_on")
	end)
end)

T.run("BUG-08: reset_region_modes ends /byhand and cancels pending /step jobs only for the target region", function()
	with_env(function(env)
		env.make_player("alice", { x = 1, y = 1, z = 1 })
		env.make_player("bob", { x = 101, y = 1, z = 1 })
		env.make_player("carol", { x = 1, y = 1, z = 1 })
		env.make_player("unseeded", { x = 1, y = 1, z = 1 })

		-- Alice has seeded /byhand in Region A; Bob has seeded /byhand in Region B; unseeded is waiting for seed.
		env.cmds.byhand.func("alice", "")
		env.cmds.byhand.func("bob", "")
		env.cmds.byhand.func("unseeded", "")
		local seed_a = { x = 1, y = 1, z = 1 }
		local seed_b = { x = 101, y = 1, z = 1 }
		env.core.set_node(seed_a, { name = "crystalminer:red" })
		env.core.set_node(seed_b, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", seed_a, { name = "crystalminer:red" })
		env.cm.on_place[1]("bob", seed_b, { name = "crystalminer:red" })

		-- Carol has an in-flight /step job in Region A (seed at (1,2,1), pending copy at (5,2,1)).
		env.cmds.step.func("carol", "on")
		local step_seed = { x = 1, y = 2, z = 1 }
		env.core.set_node(step_seed, { name = "crystalminer:blue" })
		env.cm.on_place[2]("carol", step_seed, { name = "crystalminer:blue" })
		T.ok(env.hud_texts.carol ~= nil, "carol /step HUD active")

		-- Reset Region A: must end Alice's /byhand and cancel Carol's /step WITHOUT stamping (5,2,1),
		-- while leaving Bob's Region B /byhand and unseeded's pending /byhand untouched.
		T.ok(type(env.cm.reset_region_modes) == "function", "cm.reset_region_modes exported")
		env.cm.reset_region_modes(env.live_a, "Region A changed.")
		T.eq(env.cm.byhand.alice, nil, "alice /byhand in Region A ended")
		T.eq(env.hud_texts.alice, nil, "alice HUD cleared")
		T.ok(env.cm.byhand.bob ~= nil and env.cm.byhand.bob.seed ~= nil, "bob /byhand in Region B preserved")
		T.ok(env.cm.byhand.unseeded ~= nil and env.cm.byhand.unseeded.seed == nil, "unseeded /byhand preserved")
		T.eq(env.hud_texts.carol, nil, "carol /step HUD cleared")

		-- Firing all queued timers and running /step off must NOT stamp the cancelled copy at (5,2,1).
		for _, job in ipairs(env.afters) do job.fn() end
		env.cmds.step.func("carol", "off")
		T.eq(env.core.get_node({ x = 5, y = 2, z = 1 }).name, "air", "cancelled /step job did not stamp copy")
	end)
end)

T.finish()
