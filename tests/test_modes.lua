package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local T = require("testlib")

print("modes (/step and /byhand)")

local function new_modes_env(opts)
	opts = opts or {}
	local nodes = {}
	local players = {}
	local afters = {}
	local cmds = {}
	local leave_cbs = {}
	local chats = {}
	local hud_texts = {}
	local hud_next = 0
	local function nkey(p) return p.x .. "," .. p.y .. "," .. p.z end

	local reg_a = S.region({ min = { 0, 1, 0 }, size = opts.reg_a_size or { 7, 7, 7 }, generators = { "-x,y,z" } })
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

local function with_env(fn, opts)
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local saved_trim = string.trim
	if not string.trim then
		string.trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	end
	local env = new_modes_env(opts)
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

T.run("Stage2 modes: /step dig-replace cancel, /byhand token guard, case/usage parsing, fixed-point & sounds, AABB relocation, leave-area clear, and Mystery Lab spoiler guard", function()
	with_env(function(env)
		local sounds = {}
		env.cm.sound = function(snd, who) sounds[#sounds + 1] = { snd = snd, who = who } end
		local alice = env.make_player("alice", { x = 1, y = 1, z = 1 })

		-- 1. Case-insensitive / trimmed parsing & usage on unknown tokens.
		local ok_on = env.cmds.step.func("alice", "  ON ")
		T.eq(ok_on, true, "/step '  ON ' enables step mode")
		T.eq(env.cm.step_on.alice, true, "step_on enabled")
		local ok_bad_step, err_bad_step = env.cmds.step.func("alice", "bogus")
		T.eq(ok_bad_step, false, "/step bogus returns usage error")
		T.ok(err_bad_step:find("Usage:", 1, true) ~= nil, "/step usage message")
		T.eq(env.cm.step_on.alice, true, "invalid /step token did not toggle step_on off")

		local ok_bad_bh, err_bad_bh = env.cmds.byhand.func("alice", "bogus")
		T.eq(ok_bad_bh, false, "/byhand bogus returns usage error")
		T.ok(err_bad_bh:find("Usage:", 1, true) ~= nil, "/byhand usage message")
		T.eq(env.cm.byhand.alice, nil, "invalid /byhand token did not start session")

		-- 2. /step dig-and-replace race: digging seed cancels old job even if same colour is replaced immediately.
		local s1 = { x = 1, y = 1, z = 1 }
		local img1 = { x = 5, y = 1, z = 1 }
		env.core.set_node(s1, { name = "crystalminer:red" })
		env.cm.on_place[2]("alice", s1, { name = "crystalminer:red" })
		local old_cb = env.afters[#env.afters - 1].fn
		-- Dig s1, then immediately re-place the same colour at s1.
		env.core.remove_node(s1)
		env.cm.on_dig[1]("alice", s1)
		env.core.set_node(s1, { name = "crystalminer:red" })
		-- Firing the old job callback MUST NOT stamp img1 because on_dig cancelled the old job.
		old_cb()
		T.eq(env.core.get_node(img1).name, "air", "dig cancelled old /step job even after same-colour replace")

		-- 3. /step on fixed point (mirror plane x = 3) explains fixed point cleanly instead of "Copy 0 of 0".
		local mid = { x = 3, y = 1, z = 1 }
		env.core.set_node(mid, { name = "crystalminer:blue" })
		env.cm.on_place[2]("alice", mid, { name = "crystalminer:blue" })
		T.ok(env.hud_texts.alice:find("Fixed point", 1, true) ~= nil, "fixed point HUD explains 0 extra copies")
		T.eq(env.hud_texts.alice:find("Copy 0 of 0", 1, true), nil, "no awkward 'Copy 0 of 0'")

		-- 4. Fallback relocate_trapped checks +/-0.3 AABB edge overlap and places feet at y - 0.5 (never jamming ceiling at y+2).
		local bob = env.make_player("bob", { x = 4.65, y = 0.5, z = 1 }) -- overlaps x=5 by 0.15!
		env.core.set_node({ x = 5, y = 4, z = 1 }, { name = "crystalminer:slate" }) -- ceiling at y=4 (covers [3.5, 4.5])
		local s_edge = { x = 1, y = 2, z = 1 }
		env.core.set_node(s_edge, { name = "crystalminer:orange" })
		env.cm.on_place[2]("alice", s_edge, { name = "crystalminer:orange" })
		local edge_cb = env.afters[#env.afters - 1].fn
		local snd_before = #sounds
		edge_cb()
		-- Only 1 air node (y=3) sits between placed block y=2 and ceiling y=4, so player lifts above y=4 to y=5-0.5=4.5!
		T.eq(bob._pos.y, 4.5, "edge-overlapping player skips 1-block gap under ceiling y=4 and lands flush at y=4.5")
		T.ok(#sounds > snd_before and sounds[#sounds].snd == "crystalminer_copy", "/step played crystalminer_copy")

		-- Verify strict 2-block-high ceiling clearance: floor=0, placed at y=1, air at y=2 & y=3, ceiling at y=4 -> feet at y=2-0.5=1.5, head=3.2 < 3.5!
		local carol = env.make_player("carol", { x = 5.0, y = 0.5, z = 2 })
		env.core.set_node({ x = 5, y = 4, z = 2 }, { name = "crystalminer:slate" })
		local s_ceil = { x = 1, y = 1, z = 2 }
		env.core.set_node(s_ceil, { name = "crystalminer:yellow" })
		env.cm.on_place[2]("alice", s_ceil, { name = "crystalminer:yellow" })
		env.afters[#env.afters - 1].fn()
		T.eq(carol._pos.y, 1.5, "feet at y-0.5=1.5 keeps head (3.2) strictly below ceiling node y=4 ([3.5, 4.5])")

		-- 5. /byhand wrong placement removed immediately on /byhand off (no orphan) and stale 0.8s timer won't delete later blocks.
		env.cmds.step.func("alice", "OFF")
		T.eq(env.cm.step_on.alice, nil, "/step OFF disables step mode")
		env.cmds.byhand.func("alice", "  ON ")
		local bh_seed = { x = 1, y = 3, z = 3 }
		local wrong_pos = { x = 2, y = 3, z = 3 }
		env.core.set_node(bh_seed, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", bh_seed, { name = "crystalminer:red" })
		env.core.set_node(wrong_pos, { name = "crystalminer:red" })
		local snd_w = #sounds
		env.cm.on_place[1]("alice", wrong_pos, { name = "crystalminer:red" })
		T.ok(#sounds > snd_w and sounds[#sounds].snd == "crystalminer_wrong", "/byhand wrong placement plays wrong sound")
		local remove_cb = env.afters[#env.afters].fn
		-- Player turns /byhand OFF before 0.8s elapses -> pending wrong block is immediately removed (no stranded orphan)!
		env.cmds.byhand.func("alice", "  OFF ")
		T.eq(env.core.get_node(wrong_pos).name, "air", "/byhand off immediately removes pending wrong placement")
		-- If a new block is placed at wrong_pos later, the stale 0.8s timer must NOT delete it!
		env.core.set_node(wrong_pos, { name = "crystalminer:red" })
		remove_cb()
		T.eq(env.core.get_node(wrong_pos).name, "crystalminer:red", "stale 0.8s timer did not delete newly placed block after /byhand off")

		-- Leaving st.live clears /byhand cleanly.
		env.cmds.byhand.func("alice", "")
		env.core.set_node(bh_seed, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", bh_seed, { name = "crystalminer:red" })
		T.ok(env.cm.byhand.alice ~= nil and env.cm.byhand.alice.seed ~= nil, "byhand seeded in Region A")
		env.cm.on_area[1]("alice", "reg_b", env.live_b)
		T.eq(env.cm.byhand.alice, nil, "leaving st.live ended /byhand cleanly")
		T.eq(env.hud_texts.alice, nil, "leaving st.live cleared /byhand HUD")

		-- 6. Mystery Lab spoiler guard: hidden unsolved region withholds op text in /step, /byhand, and /byhand hint.
		env.live_a.area.hidden = "secret"
		env.live_a.area.id = "mystery_lab"
		env.live_a.area.tier = 4
		local answered = {}
		env.cm.progress = function() return { tier = 4, answered = answered } end
		env.cmds.step.func("alice", "on")
		local ms = { x = 1, y = 4, z = 4 }
		env.core.set_node(ms, { name = "crystalminer:cyan" })
		env.cm.on_place[2]("alice", ms, { name = "crystalminer:cyan" })
		env.afters[#env.afters - 1].fn()
		T.eq(env.hud_texts.alice:find("reflection", 1, true), nil, "hidden unsolved /step withholds reflection name")
		T.ok(env.hud_texts.alice:find("hidden symmetry move", 1, true) ~= nil, "hidden unsolved /step shows spoiler-free label")

		env.cmds.step.func("alice", "off")
		env.cmds.byhand.func("alice", "")
		local mbs = { x = 1, y = 5, z = 4 }
		env.core.set_node(mbs, { name = "crystalminer:cyan" })
		env.cm.on_place[1]("alice", mbs, { name = "crystalminer:cyan" })
		local ok_h, msg_h = env.cmds.byhand.func("alice", "HINT")
		T.eq(ok_h, true, "/byhand HINT case-insensitive works")
		T.eq(msg_h:find("reflection", 1, true), nil, "hidden unsolved /byhand hint withholds reflection name")
		-- Once mystery_lab.4.0 is answered, full op description unlocks!
		answered["mystery_lab.4.0"] = true
		local ok_h2, msg_h2 = env.cmds.byhand.func("alice", "hint")
		T.eq(ok_h2, true)
		T.ok(msg_h2:find("reflection", 1, true) ~= nil, "solved Mystery Lab unlocks op description in /byhand hint")
		T.ok(alice ~= nil)
	end)
end)

T.run("R2-213 #3 & #7: /byhand pending_wrong cleans up on finish/leave/disconnect, protects Player B orbits, and ends on lock", function()
	with_env(function(env)
		local alice = env.make_player("alice", { x = 1, y = 1, z = 1 })
		env.make_player("bob", { x = 2, y = 1, z = 1 })

		-- 1. Completing /byhand within 0.8s of a wrong placement immediately clears the wrong block (no orphan).
		env.cmds.byhand.func("alice", "")
		local seed = { x = 1, y = 1, z = 1 }
		local img = { x = 5, y = 1, z = 1 }
		local wrong = { x = 2, y = 1, z = 1 }
		env.core.set_node(seed, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", seed, { name = "crystalminer:red" })
		env.core.set_node(wrong, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", wrong, { name = "crystalminer:red" })
		-- Immediately place the valid copy to complete /byhand before 0.8s elapses:
		env.core.set_node(img, { name = "crystalminer:red" })
		env.cm.on_place[1]("alice", img, { name = "crystalminer:red" })
		T.eq(env.cm.byhand.alice, nil, "alice completed /byhand")
		T.eq(env.core.get_node(wrong).name, "air", "wrong block immediately removed on /byhand completion")

		-- 2. Disconnecting within 0.8s of a wrong placement removes it immediately.
		env.cmds.byhand.func("alice", "")
		env.core.set_node(seed, { name = "crystalminer:blue" })
		env.cm.on_place[1]("alice", seed, { name = "crystalminer:blue" })
		env.core.set_node(wrong, { name = "crystalminer:blue" })
		env.cm.on_place[1]("alice", wrong, { name = "crystalminer:blue" })
		env.leave_cbs[1](alice)
		T.eq(env.core.get_node(wrong).name, "air", "disconnect immediately removed pending wrong block")

		-- 3. Multiplayer orbit protection: Alice places wrong block at `wrong`, digs it, and Bob places a valid
		-- same-colour block at `wrong` (or its mirror `wrong_img`) within 0.8s -> Alice's timer must NOT corrupt Bob's orbit!
		env.make_player("alice", { x = 1, y = 1, z = 1 })
		env.cmds.byhand.func("alice", "")
		env.core.set_node(seed, { name = "crystalminer:green" })
		env.cm.on_place[1]("alice", seed, { name = "crystalminer:green" })
		env.core.set_node(wrong, { name = "crystalminer:green" })
		env.cm.on_place[1]("alice", wrong, { name = "crystalminer:green" })
		local wrong_cb1 = env.afters[#env.afters].fn
		-- Alice digs wrong, Bob places green at wrong (normal non-/byhand placement).
		env.core.remove_node(wrong)
		env.cm.on_dig[1]("alice", wrong)
		env.core.set_node(wrong, { name = "crystalminer:green" })
		T.eq(env.cm.on_place[1]("bob", wrong, { name = "crystalminer:green" }), false, "bob normal place passes through")
		wrong_cb1()
		T.eq(env.core.get_node(wrong).name, "crystalminer:green", "dig + bob place cancelled Alice's 0.8s timer")

		-- Also test when Bob places at the mirror image of Alice's wrong block (without Alice digging first):
		local wrong2 = { x = 2, y = 2, z = 1 }
		local wrong2_mirror = { x = 4, y = 2, z = 1 }
		env.core.set_node(wrong2, { name = "crystalminer:yellow" })
		env.cm.on_place[1]("alice", wrong2, { name = "crystalminer:yellow" })
		local wrong_cb2 = env.afters[#env.afters].fn
		-- Bob places at mirror image (4,2,1) whose orbit overwrites (2,2,1)!
		env.core.set_node(wrong2_mirror, { name = "crystalminer:yellow" })
		T.eq(env.cm.on_place[1]("bob", wrong2_mirror, { name = "crystalminer:yellow" }), false, "bob orbit place passes through")
		wrong_cb2()
		T.eq(env.core.get_node(wrong2).name, "crystalminer:yellow", "bob orbit placement cancelled overlapping pending_wrong timer")

		-- 4. check_byhand_access ends /byhand and cleans pending_wrong when cm.unlocked returns false.
		local wrong3 = { x = 2, y = 3, z = 1 }
		env.core.set_node(wrong3, { name = "crystalminer:orange" })
		env.cm.on_place[1]("alice", wrong3, { name = "crystalminer:orange" })
		env.cm.unlocked = function() return false end
		env.cm.check_byhand_access("alice")
		T.eq(env.cm.byhand.alice, nil, "check_byhand_access ended locked /byhand")
		T.eq(env.core.get_node(wrong3).name, "air", "check_byhand_access removed pending wrong block")
	end)
end)

T.run("R2-240 #2 & #3: unseeded /byhand seed preserves other player's pending_wrong orbit, and /byhand restart cleans up pending_wrong", function()
	with_env(function(env)
		env.make_player("alice", { x = 2, y = 1, z = 2 })
		env.make_player("bob", { x = 1, y = 1, z = 1 })

		-- 1. R2-240 #2: In m region (min={0,1,0}, size={11,5,11}, mirror plane x=5), bob seeds (1,1,1) and places
		-- wrong block at (8,1,2) (mirror image of (2,1,2)); alice runs /byhand (unseeded) and places her single seed
		-- at (2,1,2). Bob's pending_wrong at (8,1,2) MUST survive alice's seed and clean up when the 0.8s timer fires!
		env.cmds.byhand.func("bob", "")
		local bob_seed = { x = 1, y = 1, z = 1 }
		local bob_wrong = { x = 8, y = 1, z = 2 }
		env.core.set_node(bob_seed, { name = "crystalminer:red" })
		T.eq(env.cm.on_place[1]("bob", bob_seed, { name = "crystalminer:red" }), true, "bob seed accepted")
		env.core.set_node(bob_wrong, { name = "crystalminer:red" })
		T.eq(env.cm.on_place[1]("bob", bob_wrong, { name = "crystalminer:red" }), true, "bob wrong placement handled")
		local bob_wrong_cb = env.afters[#env.afters].fn

		env.cmds.byhand.func("alice", "")
		local alice_seed = { x = 2, y = 1, z = 2 }
		env.core.set_node(alice_seed, { name = "crystalminer:blue" })
		T.eq(env.cm.on_place[1]("alice", alice_seed, { name = "crystalminer:blue" }), true, "alice unseeded seed accepted")
		T.ok(env.cm.byhand.bob.pending_wrong and env.cm.byhand.bob.pending_wrong["8,1,2"] ~= nil,
			"alice's single-block seed did not cancel bob's pending_wrong at mirror image (8,1,2)")

		bob_wrong_cb()
		T.eq(env.core.get_node(bob_wrong).name, "air", "bob's wrong block at (8,1,2) cleaned up when 0.8s timer fired")
		T.eq(env.core.get_node(alice_seed).name, "crystalminer:blue", "alice's seed at (2,1,2) preserved")

		-- Conversely, if alice is seeded in Region B (st.live ~= live_a) and places a block in Region A at (2,1,2),
		-- copy_to_images WILL copy across the whole orbit, so bob's pending_wrong at (8,1,2) IS cancelled.
		env.cmds.byhand.func("alice", "")
		local alice_b_seed = { x = 101, y = 1, z = 1 }
		env.core.set_node(alice_b_seed, { name = "crystalminer:green" })
		env.cm.on_place[1]("alice", alice_b_seed, { name = "crystalminer:green" })
		local bob_wrong2 = { x = 8, y = 2, z = 2 }
		local alice_a_pos = { x = 2, y = 2, z = 2 }
		env.core.set_node(bob_wrong2, { name = "crystalminer:red" })
		env.cm.on_place[1]("bob", bob_wrong2, { name = "crystalminer:red" })
		local bob_wrong2_cb = env.afters[#env.afters].fn
		env.core.set_node(alice_a_pos, { name = "crystalminer:red" })
		T.eq(env.cm.on_place[1]("alice", alice_a_pos, { name = "crystalminer:red" }), false,
			"alice seeded in Region B falls through to normal orbit copy in Region A")
		bob_wrong2_cb()
		T.eq(env.core.get_node(bob_wrong2).name, "crystalminer:red",
			"orbit placement from player seeded in another region cancelled overlapping pending_wrong timer")

		-- 2. R2-240 #3: Re-running /byhand (or /byhand on / /byhand start) within 0.8s of a wrong placement
		-- immediately removes the pending wrong block instead of orphaning it!
		for _, param in ipairs({ "", "on", "start" }) do
			env.cmds.byhand.func("bob", "")
			local s = { x = 1, y = 1, z = 3 }
			local w = { x = 3, y = 1, z = 3 }
			env.core.set_node(s, { name = "crystalminer:red" })
			env.cm.on_place[1]("bob", s, { name = "crystalminer:red" })
			env.core.set_node(w, { name = "crystalminer:red" })
			env.cm.on_place[1]("bob", w, { name = "crystalminer:red" })
			local stale_cb = env.afters[#env.afters].fn
			-- Restart /byhand before 0.8s timer fires:
			local ok_r = env.cmds.byhand.func("bob", param)
			T.eq(ok_r, true, "/byhand " .. param .. " restart succeeded")
			T.eq(env.core.get_node(w).name, "air", "/byhand " .. param .. " immediately cleaned up pending wrong block at (3,1,3)")
			-- Stale 0.8s timer must NOT remove a new block subsequently placed at (3,1,3).
			env.core.set_node(w, { name = "crystalminer:red" })
			stale_cb()
			T.eq(env.core.get_node(w).name, "crystalminer:red", "stale timer after /byhand " .. param .. " did not delete new block")
			env.core.remove_node(w)
		end
	end, { reg_a_size = { 11, 5, 11 } })
end)

T.finish()
