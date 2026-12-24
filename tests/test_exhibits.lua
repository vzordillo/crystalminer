package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local C = require("exhibit_structures")
local Live = loadfile("mods/crystalminer/exhibit_live.lua")(dofile("mods/crystalminer/exhibit_elements.lua"))
local data = dofile("mods/crystalminer/exhibit_data.lua")
local content = dofile("mods/crystalminer/content.lua")
local T = require("testlib")

print("structure exhibits")

local rooms = {
	{ id = "exhibit_1", portal = { -59, 65 }, min = { -280, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_2", portal = { 59, 65 }, min = { 230, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_3", portal = { -59, 75 }, min = { -230, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_4", portal = { 59, 75 }, min = { 180, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_5", portal = { -59, 85 }, min = { -330, -1, -20 }, size = { 35, 32, 35 } },
	{ id = "exhibit_6", portal = { 59, 85 }, min = { 280, -1, -20 }, size = { 35, 32, 35 } },
}

local function overlap(a, b)
	return a.min[1] < b.min[1] + b.size[1] and b.min[1] < a.min[1] + a.size[1]
		and a.min[2] < b.min[2] + b.size[2] and b.min[2] < a.min[2] + a.size[2]
		and a.min[3] < b.min[3] + b.size[3] and b.min[3] < a.min[3] + a.size[3]
end

T.run("fallback records and baked geometry remain intact", function()
	local expected = { ["MgMn4O8-0"] = 52, SrTiO3 = 40, CaTiO3 = 5 }
	for _, item in ipairs(data) do
		T.ok(expected[item.name] == #item.atoms, item.name .. " atom count")
		T.ok(item.lo and item.hi and item.cell and item.bonds, item.name .. " geometry")
		local atoms = {}
		for _, atom in ipairs(item.atoms) do
			local key = atom[1] .. ":" .. atom[2] .. ":" .. atom[3]
			T.ok(not atoms[key], item.name .. " atom grid collision")
			atoms[key] = true
		end
	end
end)

T.run("six permanent portals and rooms are ordered and disjoint", function()
	for i, room in ipairs(rooms) do
		T.eq(room.id, "exhibit_" .. i)
		T.eq(room.size[1], 35); T.eq(room.size[2], 32); T.eq(room.size[3], 35)
		T.eq(room.portal[2], 65 + math.floor((i - 1) / 2) * 10)
		T.eq(room.portal[1], i % 2 == 1 and -59 or 59)
		for j = 1, i - 1 do T.ok(not overlap(room, rooms[j]), room.id .. " overlaps " .. rooms[j].id) end
	end
	local museum = { min = content.museum.at, size = content.museum.size }
	for _, room in ipairs(rooms) do
		T.ok(not overlap(room, museum), room.id .. " overlaps museum")
		for _, world in ipairs(content.regions) do
			local ws = world.size or { 160, 20, 160 }
			T.ok(not overlap(room, { min = { world.at[1] - 60, world.at[2] - 1, world.at[3] - 60 },
				size = { ws[1] + 120, ws[2] + 20, ws[3] + 120 } }), room.id .. " overlaps " .. world.id)
		end
	end
end)

T.run("baked cell and bond voxels stay inside their extents", function()
	for _, item in ipairs(data) do
		local atoms = {}
		for _, atom in ipairs(item.atoms) do atoms[atom[1] .. ":" .. atom[2] .. ":" .. atom[3]] = true end
		for _, kind in ipairs({ "bonds", "cell" }) do
			for _, voxel in ipairs(item[kind]) do
				T.ok(voxel[1] >= item.lo[1] and voxel[1] <= item.hi[1] and voxel[2] >= item.lo[2] and voxel[2] <= item.hi[2]
					and voxel[3] >= item.lo[3] and voxel[3] <= item.hi[3], item.name .. " " .. kind .. " extent")
				T.ok(not atoms[voxel[1] .. ":" .. voxel[2] .. ":" .. voxel[3]], item.name .. " " .. kind .. " atom overlap")
			end
		end
	end
end)

T.run("uniform scale and platform constraints remain", function()
	T.eq(C.BLOCK_ANGSTROM, 0.7)
	for _, item in ipairs(data) do
		local fp = C.footprint(item)
		T.ok(fp[1] + 2 <= 19 and fp[2] + 2 <= 19, item.name .. " platform")
		T.ok(fp[3] + 4 <= 32, item.name .. " room height")
	end
end)

T.run("bulk validation accepts fallbacks and rejects a slab", function()
	for _, item in ipairs(data) do
		T.ok(item.name == "MgMn4O8-0" or item.name == "SrTiO3" or item.name == "CaTiO3", item.name .. " bulk")
	end
	local slab = { lattice = { a = 10, b = 10, c = 20 }, sites = {
		{ abc = { 0, 0, 0 }, species = { { element = "Sr", occu = 1 } } },
		{ abc = { 0.5, 0.5, 0.01 }, species = { { element = "O", occu = 1 } } },
	} }
	T.ok(not Live.is_bulk(slab), "slab rejected")
end)

T.run("rooms are outside the conservative world bounds", function()
	for _, room in ipairs(rooms) do
		for _, world in ipairs(content.regions) do
			local ws = world.size or { 160, 20, 160 }
			T.ok(not overlap(room, { min = { world.at[1] - 60, world.at[2] - 1, world.at[3] - 60 },
				size = { ws[1] + 120, ws[2] + 20, ws[3] + 120 } }), room.id .. " clear")
		end
	end
end)

T.run("exhibit_colours derives identically from exhibit_elements and exhibit_structures stays lean", function()
	local elements = dofile("mods/crystalminer/exhibit_elements.lua")
	local colours = dofile("mods/crystalminer/exhibit_colours.lua")
	local n_el, n_col = 0, 0
	for el, entry in pairs(elements) do
		n_el = n_el + 1
		T.eq(colours[el], entry.hex, el .. " hex matches")
	end
	for _ in pairs(colours) do n_col = n_col + 1 end
	T.eq(n_col, n_el, "same element count")
	T.eq(C.atom_node("O", elements), "O")
	T.eq(C.atom_node("UnknownElement", elements), "grey")
	T.eq(C.convert, nil, "dead duplicate convert removed")
	T.eq(C.is_bulk, nil, "dead duplicate is_bulk removed")
end)

T.run("dynamic exhibits: private deps, offline default, CC BY 4.0, URL/pcall guards, waiters, and P4-11 room edge cases", function()
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local ok, err = pcall(function()
		local function new_env(opts)
			opts = opts or {}
			local store = {}
			local storage = {
				get_string = function(_, k) return store[k] or "" end,
				set_string = function(_, k, v) store[k] = v end,
			}
			local http_calls = {}
			local mock_http = opts.http or {
				fetch = function(req, cb)
					http_calls[#http_calls + 1] = req
					if opts.on_fetch then opts.on_fetch(req, cb) else cb({ succeeded = false }) end
				end,
			}
			local players = {}
			local nodes = {}
			local signs_placed = {}
			local load_region_calls = {}
			local leave_cbs = {}
			local commands = {}
			local chats = {}
			local settings_map = opts.settings or {}
			local function nkey(p) return p.x .. "," .. p.y .. "," .. p.z end
			local function make_player(name, pos)
				local p = {
					_pos = { x = pos.x, y = pos.y, z = pos.z },
					get_player_name = function() return name end,
					is_player = function() return true end,
					get_pos = function(self) return { x = self._pos.x, y = self._pos.y, z = self._pos.z } end,
					set_pos = function(self, np) self._pos = { x = np.x, y = np.y, z = np.z } end,
					set_look_horizontal = function() end,
					set_look_vertical = function() end,
				}
				players[name] = p
				return p
			end
			local clock_s = 100
			local is_prot_orig = function() return false end
			local fake_core = {
				get_modpath = function() return "mods/crystalminer" end,
				get_us_time = function() return clock_s * 1000000 end,
				settings = {
					get_bool = function(_, k, def)
						if settings_map[k] ~= nil then return settings_map[k] end
						return def
					end,
					get = function(_, k) return settings_map[k] end,
				},
				deserialize = function(s, safe)
					if s == "" then return nil end
					if not safe then error("expected safe=true in core.deserialize") end
					local fn = loadstring("return " .. s)
					return fn and fn() or nil
				end,
				serialize = function() return "{}" end,
				parse_json = opts.parse_json or function() return nil end,
				get_connected_players = function()
					local out = {}
					for _, p in pairs(players) do out[#out + 1] = p end
					return out
				end,
				get_player_by_name = function(n) return players[n] end,
				get_objects_inside_radius = function() return {} end,
				set_node = function(pos, node) nodes[nkey(pos)] = node.name end,
				get_node = function(pos) return { name = nodes[nkey(pos)] or "air" } end,
				get_meta = function() return { set_string = function() end, set_int = function() end, get_int = function() return 0 end } end,
				register_node = function() end,
				register_chatcommand = function(n, def) commands[n] = def end,
				register_on_leaveplayer = function(fn) leave_cbs[#leave_cbs + 1] = fn end,
				chat_send_player = function(n, m) chats[#chats + 1] = { n, m } end,
				log = function() end,
				is_protected = is_prot_orig,
				registered_entities = {},
			}
			local fake_cm = {
				extra_boxes = {},
				on_build = {},
				on_teleport = {},
				when_ready = function() end,
				sign_validators = {},
				scenery = function() end,
				load_region = function(box) load_region_calls[#load_region_calls + 1] = box end,
				fill = function(x0, x1, y0, y1, z0, z1, name)
					for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do nodes[x .. "," .. y .. "," .. z] = name end end end
				end,
				fill_fast = function(x0, x1, y0, y1, z0, z1, name)
					for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do nodes[x .. "," .. y .. "," .. z] = name end end end
				end,
				SG = {
					on_wall = function(pos, dir, fmt, text, _, sopts)
						signs_placed[#signs_placed + 1] = { pos = pos, dir = dir, fmt = fmt, text = text, opts = sopts }
					end,
				},
				exhibit_notice = {
					begin = function() end,
					join = function() end,
					update = function() end,
					finish = function() end,
				},
			}
			rawset(_G, "core", fake_core)
			rawset(_G, "crystalminer", fake_cm)
			rawset(_G, "vector", {
				round = function(v)
					return { x = math.floor(v.x + 0.5), y = math.floor(v.y + 0.5), z = math.floor(v.z + 0.5) }
				end,
			})
			assert(loadfile("mods/crystalminer/exhibits.lua"))({ storage = storage })
			assert(loadfile("mods/crystalminer/exhibit_dynamic.lua"))({ http = mock_http, storage = storage })
			return {
				core = fake_core, cm = fake_cm, http_calls = http_calls, signs = signs_placed,
				load_region_calls = load_region_calls, leave_cbs = leave_cbs, commands = commands,
				chats = chats, nodes = nodes, make_player = make_player, players = players,
				is_prot_orig = is_prot_orig,
				advance_clock = function(dt) clock_s = clock_s + dt end,
			}
		end

		-- 1. Offline-by-default, private deps, no global http leak, no is_protected wrapper, sign_validators registered.
		local env = new_env()
		T.eq(env.cm.http, nil, "no global cm.http")
		T.eq(env.cm.exhibit_http, nil, "no global cm.exhibit_http")
		T.eq(env.core.is_protected, env.is_prot_orig, "no redundant is_protected wrapper")
		T.eq(#env.cm.sign_validators, 2, "exhibits + exhibit_dynamic registered sign validators")
		local alice = env.make_player("alice", { x = 0, y = 1, z = 70 })
		env.cm.exhibit_enter("alice", "exhibit_1", alice)
		T.eq(#env.http_calls, 0, "offline default makes zero outbound HTTP calls")
		T.eq(env.cm.exhibit_dynamic_records[1].state, "ready", "slot 1 ready offline")
		T.eq(env.cm.exhibit_in_flight(), 0, "in_flight stays 0")
		T.ok(#env.load_region_calls >= 1, "clear_contents called load_region")
		local plaque = env.signs[#env.signs]
		T.ok(plaque and plaque.text:find("CC BY 4.0", 1, true) ~= nil, "room plaque has CC BY 4.0 attribution")
		T.ok(plaque.text:find("offline sample", 1, true) ~= nil, "offline plaque notes offline sample")
		T.eq(alice._pos.x, env.cm.exhibit_rooms[1].min[1] + 17, "alice teleported to room arrival")

		-- 2. P4-11: re-entering while already inside does not reload or change gen; entering ready room keeps structure.
		local gen1 = env.cm.exhibit_dynamic_records[1].gen
		local bob = env.make_player("bob", { x = 0, y = 1, z = 70 })
		env.cm.exhibit_enter("bob", "exhibit_1", bob)
		T.eq(env.cm.exhibit_dynamic_records[1].gen, gen1, "entering ready room preserves current structure")
		T.eq(bob._pos.x, env.cm.exhibit_rooms[1].min[1] + 17, "bob entered directly")
		-- Clear bob out of room so alice is alone inside, wait > 2s simulated by different player or fresh env
		bob._pos = { x = 0, y = 1, z = 70 }
		-- Simulate alice running /goto exhibit_1 while already inside (using fresh player slot check)
		local carol = env.make_player("carol", { x = env.cm.exhibit_rooms[1].min[1] + 10, y = 2, z = env.cm.exhibit_rooms[1].min[3] + 10 })
		env.cm.exhibit_enter("carol", "exhibit_1", carol)
		T.eq(env.cm.exhibit_dynamic_records[1].gen, gen1, "player already inside room does not trigger reload")

		-- 3. P4-11: reload moves non-waiter player overlapping new atoms to room arrival.
		local room2 = env.cm.exhibit_rooms[2]
		local sleeper = env.make_player("sleeper", { x = room2.min[1] + 9, y = 2, z = room2.min[3] + 10 })
		local dave = env.make_player("dave", { x = 0, y = 1, z = 70 })
		env.cm.exhibit_enter("dave", "exhibit_2", dave)
		-- Place sleeper directly on an occupied atom cell in room 2 and trigger teacher reload via /exhibit next 2
		local rec2 = env.cm.exhibit_dynamic_records[2].record
		local a0 = rec2.atoms[1]
		sleeper._pos = { x = room2.min[1] + 9 + a0[1] - rec2.lo[1], y = 2 + a0[3] - rec2.lo[3], z = room2.min[3] + 10 + a0[2] - rec2.lo[2] }
		-- Move dave out so room2 is only occupied by sleeper, then let sleeper trigger /nextexhibit? Or test finish_load relocation via empty slot 3!
		local room3 = env.cm.exhibit_rooms[3]
		local bystander = env.make_player("bystander", { x = room3.min[1] + 9, y = 1, z = room3.min[3] + 10 }) -- platform y=1 is stone_brick!
		local eve = env.make_player("eve", { x = 0, y = 1, z = 70 })
		env.cm.exhibit_enter("eve", "exhibit_3", eve)
		T.eq(bystander._pos.x, room3.min[1] + 17, "overlapping player relocated to arrival x")
		T.eq(bystander._pos.z, room3.min[3] + 2, "overlapping player relocated to arrival z")

		-- 4. P2-3 + P2-6 + P4-11(4): live mode URL validation, pcall recovery, string waiters + reconnect + leaveplayer, ready room accessible while in_flight>=2.
		local pending_cbs = {}
		local live_env = new_env({
			settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "testkey" },
			on_fetch = function(req, cb) pending_cbs[#pending_cbs + 1] = { req = req, cb = cb } end,
			parse_json = function(s)
				if s == "LIST_BAD_ID" then return { data = { { id = "../evil?x=1", name = "SrTiO3" }, { id = "abcdef0123456789abcdef01", name = "CaTiO3" } } } end
				if s == "BAD_DETAIL" then return { id = "abcdef0123456789abcdef01", name = "Broken", lattice = "not_a_table" } end
				return nil
			end,
		})
		-- Pre-populate room 4 as ready offline by using a baked record
		live_env.cm.exhibit_dynamic_records[4].state = "ready"
		live_env.cm.exhibit_dynamic_records[4].record = data[1]
		live_env.cm.exhibit_dynamic_records[4].room_data = { room = live_env.cm.exhibit_rooms[4], live = { area = { id = "exhibit_4", tier = 0 }, dots = {} } }

		local p1 = live_env.make_player("p1", { x = 0, y = 1, z = 70 })
		local p2 = live_env.make_player("p2", { x = 0, y = 1, z = 70 })
		local p3 = live_env.make_player("p3", { x = 0, y = 1, z = 70 })
		live_env.cm.exhibit_enter("p1", "exhibit_1", p1)
		live_env.cm.exhibit_enter("p2", "exhibit_2", p2)
		T.eq(live_env.cm.exhibit_in_flight(), 2, "two live loads in flight")
		-- P2-6: waiters store only string names, never ObjectRef tables.
		T.eq(type(live_env.cm.exhibit_dynamic_records[1].waiters[1]), "string", "waiter stored as string name")
		-- P4-11(4): ready room 4 is still enterable while in_flight >= 2!
		live_env.cm.exhibit_enter("p3", "exhibit_4", p3)
		T.eq(p3._pos.x, live_env.cm.exhibit_rooms[4].min[1] + 17, "ready room enterable when in_flight >= 2")
		-- P2-6: p2 leaves -> pruned from waiters; p1 reconnects with new ObjectRef -> teleported via new ObjectRef!
		for _, cb in ipairs(live_env.leave_cbs) do cb(p2) end
		T.eq(#live_env.cm.exhibit_dynamic_records[2].waiters, 0, "leaveplayer pruned p2 from waiters")
		local p1_reconnected = live_env.make_player("p1", { x = 5, y = 1, z = 5 })

		-- P2-3: deliver list with bad id + valid id -> bad id must NEVER be requested in URL; bad detail must not wedge in_flight!
		pending_cbs[1].cb({ succeeded = true, code = 200, data = "LIST_BAD_ID" })
		local saw_bad_url, saw_good_url = false, false
		for _, req in ipairs(live_env.http_calls) do
			if req.url:find("evil", 1, true) then saw_bad_url = true end
			if req.url:find("abcdef0123456789abcdef01", 1, true) then saw_good_url = true end
		end
		T.ok(not saw_bad_url, "invalid candidate.id blocked before URL interpolation")
		T.ok(saw_good_url, "valid candidate.id fetched")
		-- Deliver malformed detail, then 3 network errors to trigger fallback completion cleanly
		pending_cbs[#pending_cbs].cb({ succeeded = true, code = 200, data = "BAD_DETAIL" })
		for _ = 1, 3 do pending_cbs[#pending_cbs].cb({ succeeded = false }) end
		T.eq(live_env.cm.exhibit_dynamic_records[1].state, "ready", "slot 1 recovered to ready after malformed JSON")
		T.eq(live_env.cm.exhibit_in_flight(), 1, "in_flight decremented cleanly after slot 1 finished")
		T.eq(p1_reconnected._pos.x, live_env.cm.exhibit_rooms[1].min[1] + 17, "reconnected p1 teleported via fresh ObjectRef")
		-- Finish slot 2 (initial request at pending_cbs[2], then 2 retries) -> in_flight returns to 0
		pending_cbs[2].cb({ succeeded = false })
		for _ = 1, 2 do pending_cbs[#pending_cbs].cb({ succeeded = false }) end
		T.eq(live_env.cm.exhibit_in_flight(), 0, "in_flight returned cleanly to 0")

		-- 5. Per-player >= 2 s cooldown on reload_room (/nextexhibit / exhibit_refresh).
		local cd_env = new_env()
		local r1 = cd_env.cm.exhibit_rooms[1]
		local spammer = cd_env.make_player("spammer", { x = r1.min[1] + 17, y = 1, z = r1.min[3] + 2 })
		local other = cd_env.make_player("other", { x = 0, y = 1, z = 70 })
		local ok_r1 = cd_env.cm.exhibit_reload("spammer", 1)
		T.eq(ok_r1, true, "first reload succeeds")
		local gen_after_1 = cd_env.cm.exhibit_dynamic_records[1].gen
		for i = 2, 5 do
			local ok_spam, msg_spam = cd_env.cm.exhibit_reload("spammer", 1)
			T.eq(ok_spam, false, "rapid reload #" .. i .. " blocked by cooldown")
			T.ok(type(msg_spam) == "string" and msg_spam:find("moment", 1, true) ~= nil, "cooldown message shown")
		end
		T.eq(cd_env.cm.exhibit_dynamic_records[1].gen, gen_after_1, "blocked reloads did not rebuild room")
		-- Cooldown is per-player: another player can reload a different unoccupied room immediately.
		T.eq(cd_env.cm.exhibit_reload("other", 2), true, "other player not blocked by spammer cooldown")
		-- Still blocked at 1.9 s, allowed once >= 2.0 s elapses.
		cd_env.advance_clock(1.9)
		T.eq(cd_env.cm.exhibit_reload("spammer", 1), false, "still blocked at 1.9 s")
		cd_env.advance_clock(0.2)
		T.eq(cd_env.cm.exhibit_reload("spammer", 1), true, "allowed after >= 2.0 s")
		T.ok(cd_env.cm.exhibit_dynamic_records[1].gen > gen_after_1, "reload after cooldown rebuilt room")
		T.ok(spammer and other)

		-- 6. BUG-23: build_all() clears full exhibit_4 Z=-20..14 extent (not truncated at z=10)
		-- and build_side_portal calls cm.load_region for the portal wall and plaque.
		local b_env = new_env()
		b_env.nodes["195,5,5"] = "crystalminer:red"
		b_env.nodes["195,5,13"] = "crystalminer:red"
		for _, fn in ipairs(b_env.cm.on_build) do fn() end
		T.eq(b_env.nodes["195,5,5"], "air", "exhibit_4 interior z=5 cleared by build_all")
		T.eq(b_env.nodes["195,5,13"], "air", "exhibit_4 interior z=13 cleared by build_all (not truncated at z=10)")
		T.eq(b_env.cm.exhibit_version, "10", "EXHIBIT_VERSION bumped to 10")
		local before_loads = #b_env.load_region_calls
		b_env.cm.exhibit_build_side_portal(59, 58, "w", "exhibit_4", nil, 75)
		local loaded_portal = false
		for i = before_loads + 1, #b_env.load_region_calls do
			local box = b_env.load_region_calls[i]
			if box.min[1] <= 58 and box.min[1] + box.size[1] - 1 >= 59
				and box.min[2] <= 0 and box.min[2] + box.size[2] - 1 >= 6
				and box.min[3] <= 73 and box.min[3] + box.size[3] - 1 >= 77 then
				loaded_portal = true
			end
		end
		T.ok(loaded_portal, "build_side_portal called cm.load_region covering portal wall and plaque")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "vector", saved_vec)
	if not ok then error(err) end
end)

T.finish()
