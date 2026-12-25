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
		T.eq(b_env.cm.exhibit_version, "11", "EXHIBIT_VERSION bumped to 11")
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

T.run("R2-01: exhibit podium plaques, back-wall panels, and portal plaques never duplicate across entry, restarts, or v9/v10->v11 upgrades", function()
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local function serialize_val(v)
		local tv = type(v)
		if tv == "number" or tv == "boolean" then return tostring(v) end
		if tv == "string" then return string.format("%q", v) end
		if tv == "table" then
			local parts = {}
			for k, val in pairs(v) do
				local ks = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", tostring(k)) .. "]")
				parts[#parts + 1] = ks .. "=" .. serialize_val(val)
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
		return "nil"
	end
	local ok, err = pcall(function()
		local function boot(store, run_world_build)
			local storage = {
				get_string = function(_, k) return store[k] or "" end,
				set_string = function(_, k, v) store[k] = v end,
			}
			local ready_cbs = {}
			local signs = {}
			local players = {}
			local fake_core = {
				EMERGE_CANCELLED = 3, EMERGE_ERRORED = 4,
				get_modpath = function() return "mods/crystalminer" end,
				get_us_time = function() return 100000000 end,
				settings = { get_bool = function(_, _, def) return def end, get = function() return nil end },
				serialize = function(v) return "return " .. serialize_val(v) end,
				deserialize = function(s, safe)
					if type(s) ~= "string" or s == "" then return nil end
					if not safe then error("expected safe=true") end
					local fn = loadstring(s)
					if not fn then return nil end
					setfenv(fn, {})
					local ok_d, res = pcall(fn)
					return ok_d and res or nil
				end,
				emerge_area = function(p1, p2, cb)
					local bx0, bx1 = math.floor(math.min(p1.x, p2.x) / 16), math.floor(math.max(p1.x, p2.x) / 16)
					local by0, by1 = math.floor(math.min(p1.y, p2.y) / 16), math.floor(math.max(p1.y, p2.y) / 16)
					local bz0, bz1 = math.floor(math.min(p1.z, p2.z) / 16), math.floor(math.max(p1.z, p2.z) / 16)
					for bz = bz0, bz1 do
						for by = by0, by1 do
							for bx = bx0, bx1 do cb({ x = bx, y = by, z = bz }, 0, 0) end
						end
					end
				end,
				get_connected_players = function()
					local out = {}
					for _, p in pairs(players) do out[#out + 1] = p end
					return out
				end,
				get_player_by_name = function(n) return players[n] end,
				get_objects_inside_radius = function() return {} end, -- simulates sleeping distant mapblocks
				set_node = function() end,
				get_node = function() return { name = "air" } end,
				get_meta = function() return { set_string = function() end, set_int = function() end, get_int = function() return 0 end } end,
				register_node = function() end,
				register_chatcommand = function() end,
				register_on_leaveplayer = function() end,
				chat_send_player = function() end,
				log = function() end,
				registered_entities = {},
			}
			local fake_cm = {
				extra_boxes = {}, on_build = {}, on_teleport = {}, sign_validators = {},
				when_ready = function(f) ready_cbs[#ready_cbs + 1] = f end,
				scenery = function() end,
				load_region = function() end,
				fill = function() end,
				fill_fast = function() end,
				SG = {
					on_wall = function(pos, dir, fmt, text, dy, sopts)
						local dmap = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
						local d = dmap[dir] or { 0, 0 }
						local p = { x = pos.x + d[1] * 0.52, y = pos.y + (dy or 0), z = pos.z + d[2] * 0.52 }
						signs[#signs + 1] = { pos = p, format = fmt, text = text, opts = sopts }
					end,
				},
				exhibit_notice = { begin = function() end, join = function() end, update = function() end, finish = function() end },
			}
			rawset(_G, "core", fake_core)
			rawset(_G, "crystalminer", fake_cm)
			rawset(_G, "vector", { round = function(v) return { x = math.floor(v.x + 0.5), y = math.floor(v.y + 0.5), z = math.floor(v.z + 0.5) } end })
			assert(loadfile("mods/crystalminer/exhibits.lua"))({ storage = storage })
			assert(loadfile("mods/crystalminer/exhibit_dynamic.lua"))({ storage = storage })
			if run_world_build then
				for _, fn in ipairs(fake_cm.on_build) do fn() end
			end
			for _, fn in ipairs(ready_cbs) do fn() end
			local function survives(sign)
				local self_obj = { object = { get_pos = function() return sign.pos end } }
				for _, v in ipairs(fake_cm.sign_validators) do
					if v(self_obj, { format = sign.format, text = sign.text, opts = sign.opts }) == false then
						return false
					end
				end
				return true
			end
			local function add_player(name, pos)
				local p = {
					_pos = { x = pos.x, y = pos.y, z = pos.z },
					get_player_name = function() return name end,
					is_player = function() return true end,
					get_pos = function(self) return self._pos end,
					set_pos = function(self, np) self._pos = np end,
					set_look_horizontal = function() end,
					set_look_vertical = function() end,
				}
				players[name] = p
				return p
			end
			return { cm = fake_cm, signs = signs, survives = survives, add_player = add_player }
		end

		local function count_surviving(all_signs, survives)
			local pod1, wall1, port1, pod2 = 0, 0, 0, 0
			for _, s in ipairs(all_signs) do
				if survives(s) then
					local o = s.opts or {}
					if o.exhibit_podium == 1 then pod1 = pod1 + 1 end
					if o.exhibit_podium == 2 then pod2 = pod2 + 1 end
					if o.exhibit_room == "exhibit_1" then wall1 = wall1 + 1 end
					if o.exhibit_portal == 1 then port1 = port1 + 1 end
				end
			end
			return pod1, wall1, port1, pod2
		end

		-- Boot 1: Fresh world build + first entry into exhibit_1 (room 1 sleeping when entered).
		local store = {}
		local persisted_signs = {}
		local b1 = boot(store, true)
		T.eq(b1.cm.exhibit_version, "11", "EXHIBIT_VERSION is 11")
		T.eq(store["exhibit_plaque_version"], "11", "PLAQUE_GEN tied to EXHIBIT_VERSION")
		local v1 = b1.add_player("visitor1", { x = -59, y = 1, z = 65 })
		b1.cm.exhibit_enter("visitor1", "exhibit_1", v1)
		for _, s in ipairs(b1.signs) do persisted_signs[#persisted_signs + 1] = s end
		local pod1, wall1, port1, pod2 = count_surviving(persisted_signs, b1.survives)
		T.eq(pod1, 1, "Boot 1: exactly 1 podium plaque in visited room 1")
		T.eq(wall1, 1, "Boot 1: exactly 1 back-wall panel in visited room 1")
		T.eq(port1, 1, "Boot 1: exactly 1 portal plaque for exhibit 1")
		T.eq(pod2, 1, "Boot 1: exactly 1 podium plaque in unvisited room 2")

		-- Boot 2 & Boot 3: Pure server restarts with unchanged EXHIBIT_VERSION must not duplicate signs or bump gen unsaved.
		for boot_n = 2, 3 do
			local bn = boot(store, false)
			for _, s in ipairs(bn.signs) do persisted_signs[#persisted_signs + 1] = s end
			pod1, wall1, port1, pod2 = count_surviving(persisted_signs, bn.survives)
			T.eq(pod1, 1, "Boot " .. boot_n .. ": exactly 1 podium plaque in room 1")
			T.eq(wall1, 1, "Boot " .. boot_n .. ": exactly 1 back-wall panel in room 1")
			T.eq(port1, 1, "Boot " .. boot_n .. ": exactly 1 portal plaque for exhibit 1")
			T.eq(pod2, 1, "Boot " .. boot_n .. ": exactly 1 podium plaque in unvisited room 2")
			T.eq(#bn.signs, 0, "Boot " .. boot_n .. ": unchanged restart spawns zero redundant signs")
		end

		-- Boot 4: Upgrade from a buggy v10 world (duplicate untagged podium plaques, unversioned @g2 back-wall panels, v1 portal plaque).
		local legacy_store = {
			exhibit_version = "10",
			exhibit_plaque_version = "1",
			dynamic_exhibits = store["dynamic_exhibits"]:gsub('%["built_version"%]="11",?', ""):gsub(',%["built_version"%]="11"', ""),
		}
		local legacy_signs = {
			{ pos = { x = -258, y = 1.65, z = -15.52 }, format = "plaque", text = "old pod1", opts = { exhibit_podium = 1 } },
			{ pos = { x = -258, y = 1.65, z = -15.52 }, format = "plaque", text = "old pod1 dup", opts = { exhibit_podium = 1 } },
			{ pos = { x = -263, y = 5, z = 13.48 }, format = "panel", text = "old wall1@g1", opts = { exhibit_room = "exhibit_1", exhibit_gen = 1 } },
			{ pos = { x = -263, y = 5, z = 13.48 }, format = "panel", text = "old buggy wall1@g2", opts = { exhibit_room = "exhibit_1", exhibit_gen = 2 } },
			{ pos = { x = -57.48, y = 3, z = 65 }, format = "plaque", text = "old port1", opts = { exhibit_portal = 1, exhibit_portal_gen = "1" } },
			{ pos = { x = 252, y = 1.65, z = -15.52 }, format = "plaque", text = "old pod2", opts = { exhibit_podium = 2 } },
		}
		local b4 = boot(legacy_store, false)
		for _, s in ipairs(b4.signs) do legacy_signs[#legacy_signs + 1] = s end
		pod1, wall1, port1, pod2 = count_surviving(legacy_signs, b4.survives)
		T.eq(pod1, 1, "Boot 4 (v10->v11): stale podium plaques pruned, exactly 1 survives")
		T.eq(wall1, 1, "Boot 4 (v10->v11): stale unversioned @g1/@g2 panels pruned, exactly 1 survives")
		T.eq(port1, 1, "Boot 4 (v10->v11): stale v1 portal plaque pruned, exactly 1 survives")
		T.eq(pod2, 1, "Boot 4 (v10->v11): stale unvisited room 2 podium pruned, exactly 1 survives")
		T.eq(legacy_store["exhibit_version"], "11", "Boot 4 persisted exhibit_version=11")
		T.ok(legacy_store["dynamic_exhibits"]:find('"gen"]=2', 1, true) ~= nil, "Boot 4 persisted updated entry.gen via save_records()")

		-- Boot 5: Pure restart immediately after v10->v11 upgrade stays cleanly at 1 each.
		local b5 = boot(legacy_store, false)
		for _, s in ipairs(b5.signs) do legacy_signs[#legacy_signs + 1] = s end
		pod1, wall1, port1, pod2 = count_surviving(legacy_signs, b5.survives)
		T.eq(pod1, 1, "Boot 5 (post-upgrade restart): pod1=1")
		T.eq(wall1, 1, "Boot 5 (post-upgrade restart): wall1=1")
		T.eq(port1, 1, "Boot 5 (post-upgrade restart): port1=1")
		T.eq(pod2, 1, "Boot 5 (post-upgrade restart): pod2=1")
		T.eq(#b5.signs, 0, "Boot 5 (post-upgrade restart): zero redundant signs spawned")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "vector", saved_vec)
	if not ok then error(err) end
end)

T.run("Stage2 exhibits: even 6-room offline distribution, Room 1 refresh visits all 3, 70s watchdog, single save_records, right-click refresh & portal sound gating", function()
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local ok, err = pcall(function()
		local function new_env(opts)
			opts = opts or {}
			local store = {}
			local save_writes = 0
			local storage = {
				get_string = function(_, k) return store[k] or "" end,
				set_string = function(_, k, v)
					if k == "dynamic_exhibits" then save_writes = save_writes + 1 end
					store[k] = v
				end,
			}
			local pending_http, afters, sounds, registered_nodes = {}, {}, {}, {}
			local players, clock_s = {}, 100
			local settings_map = opts.settings or {}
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
			local mock_http = {
				fetch = function(req, cb) pending_http[#pending_http + 1] = { req = req, cb = cb } end,
			}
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
				deserialize = function() return nil end,
				serialize = function() return "{}" end,
				parse_json = function() return nil end,
				get_connected_players = function()
					local out = {}
					for _, p in pairs(players) do out[#out + 1] = p end
					return out
				end,
				get_player_by_name = function(n) return players[n] end,
				get_objects_inside_radius = function() return {} end,
				set_node = function() end,
				get_node = function() return { name = "air" } end,
				get_meta = function() return { set_string = function() end, set_int = function() end, get_int = function() return 1 end } end,
				register_node = function(n, def) registered_nodes[n] = def end,
				register_chatcommand = function() end,
				register_on_leaveplayer = function() end,
				chat_send_player = function() end,
				after = function(delay, fn) afters[#afters + 1] = { delay = delay, fn = fn } end,
				log = function() end,
				registered_entities = {},
			}
			local fake_cm = {
				extra_boxes = {}, on_build = {}, on_teleport = {}, sign_validators = {},
				when_ready = function() end,
				scenery = function(name, _, _, extra) registered_nodes["crystalminer:" .. name] = extra or {} end,
				load_region = function() end,
				fill = function() end,
				fill_fast = function() end,
				sound = function(snd, who) sounds[#sounds + 1] = { snd = snd, who = who } end,
				SG = { on_wall = function() end },
				exhibit_notice = { begin = function() end, join = function() end, update = function() end, finish = function() end },
			}
			rawset(_G, "core", fake_core)
			rawset(_G, "crystalminer", fake_cm)
			rawset(_G, "vector", { round = function(v) return { x = math.floor(v.x + 0.5), y = math.floor(v.y + 0.5), z = math.floor(v.z + 0.5) } end })
			assert(loadfile("mods/crystalminer/exhibits.lua"))({ storage = storage })
			assert(loadfile("mods/crystalminer/exhibit_dynamic.lua"))({ http = mock_http, storage = storage })
			return {
				cm = fake_cm, players = players, make_player = make_player,
				pending_http = pending_http, afters = afters, sounds = sounds,
				registered_nodes = registered_nodes,
				get_saves = function() return save_writes end,
				reset_saves = function() save_writes = 0 end,
				advance = function(dt) clock_s = clock_s + dt end,
			}
		end

		-- 1. Offline Rooms 1..6 distribute all 3 baked structures evenly (2x each), and each offline load writes save_records once.
		local env = new_env()
		local alice = env.make_player("alice", { x = 0, y = 1, z = 70 })
		local counts = {}
		for slot = 1, 6 do
			env.reset_saves()
			alice:set_pos({ x = 0, y = 1, z = 70 })
			env.advance(3)
			env.cm.exhibit_enter("alice", "exhibit_" .. slot, alice)
			T.eq(env.get_saves(), 1, "offline enter slot " .. slot .. " calls save_records once (no duplicate)")
			local nm = env.cm.exhibit_dynamic_records[slot].record.name
			counts[nm] = (counts[nm] or 0) + 1
		end
		T.eq(counts["MgMn4O8-0"], 2, "MgMn4O8-0 shown in 2 of 6 rooms")
		T.eq(counts["SrTiO3"], 2, "SrTiO3 shown in 2 of 6 rooms")
		T.eq(counts["CaTiO3"], 2, "CaTiO3 shown in 2 of 6 rooms")

		-- 2. Room 1 refresh visits all 3 baked structures (both with all 6 rooms full and with Room 1 alone).
		local seen_full = { [env.cm.exhibit_dynamic_records[1].record.name] = true }
		for _ = 1, 5 do
			env.advance(3)
			env.cm.exhibit_reload("alice", 1)
			seen_full[env.cm.exhibit_dynamic_records[1].record.name] = true
		end
		T.ok(seen_full["MgMn4O8-0"] and seen_full["SrTiO3"] and seen_full["CaTiO3"],
			"Room 1 refresh with 6 rooms full visits all 3 baked structures")

		local solo = new_env()
		local bob = solo.make_player("bob", { x = 0, y = 1, z = 70 })
		solo.cm.exhibit_enter("bob", "exhibit_1", bob)
		local seen_solo = { [solo.cm.exhibit_dynamic_records[1].record.name] = true }
		for _ = 1, 5 do
			solo.advance(3)
			solo.cm.exhibit_reload("bob", 1)
			seen_solo[solo.cm.exhibit_dynamic_records[1].record.name] = true
		end
		T.ok(seen_solo["MgMn4O8-0"] and seen_solo["SrTiO3"] and seen_solo["CaTiO3"],
			"Room 1 solo refresh visits all 3 baked structures including CaTiO3")

		-- 3. exhibit_refresh has both on_punch and on_rightclick.
		local rdef = solo.registered_nodes["crystalminer:exhibit_refresh"]
		T.ok(type(rdef.on_punch) == "function" and type(rdef.on_rightclick) == "function",
			"exhibit_refresh registers both on_punch and on_rightclick")
		local gen_before = solo.cm.exhibit_dynamic_records[1].gen
		solo.advance(3)
		rdef.on_rightclick({ x = 0, y = 1, z = 0 }, nil, bob)
		T.ok(solo.cm.exhibit_dynamic_records[1].gen > gen_before, "right-clicking exhibit_refresh reloads room")

		-- 4. Portal shimmer sound fires ONLY on actual teleports (not cooldown/already-inside/async-start).
		local snd_before = #solo.sounds
		solo.cm.exhibit_enter("bob", "exhibit_1", bob) -- cooldown (< 2s)
		T.eq(#solo.sounds, snd_before, "no portal sound on cooldown rejection")
		solo.advance(3)
		solo.cm.exhibit_enter("bob", "exhibit_1", bob) -- bob is already inside room 1
		T.eq(#solo.sounds, snd_before, "no portal sound when already inside room")
		bob:set_pos({ x = 0, y = 1, z = 70 })
		solo.advance(3)
		solo.cm.exhibit_enter("bob", "exhibit_1", bob) -- actual teleport into ready room 1
		T.eq(#solo.sounds, snd_before + 1, "portal sound plays once on actual teleport")
		T.eq(solo.sounds[#solo.sounds].snd, "crystalminer_portal", "portal shimmer sound played")

		-- 5. Live 70s watchdog recovers a stalled HTTP callback, frees in_flight, plays sound on actual teleport, and ignores zombie callbacks.
		local live = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "k" } })
		local carol = live.make_player("carol", { x = 0, y = 1, z = 70 })
		local hook_res = live.cm.on_teleport[1]("carol", "exhibit_1", carol)
		T.eq(hook_res, "handled", "on_teleport returns 'handled' so init.lua skips premature portal sound")
		T.eq(#live.sounds, 0, "no portal sound when async live load begins")
		T.eq(live.cm.exhibit_in_flight(), 1, "in_flight=1 while stalled")
		T.eq(#live.afters, 1, "watchdog scheduled")
		T.eq(live.afters[1].delay, 70, "70s watchdog delay")
		local zombie_cb = live.pending_http[1].cb
		-- Fire the 70s watchdog (simulating dropped HTTP callback).
		live.afters[1].fn()
		T.eq(live.cm.exhibit_in_flight(), 0, "watchdog decremented in_flight back to 0")
		T.eq(live.cm.exhibit_dynamic_records[1].state, "ready", "watchdog recovered room to ready with baked fallback")
		T.eq(#live.sounds, 1, "portal sound played when watchdog teleported waiter")
		-- Late zombie HTTP callback must be ignored even if a new load starts later.
		local gen_after_wd = live.cm.exhibit_dynamic_records[1].gen
		zombie_cb({ succeeded = false })
		T.eq(live.cm.exhibit_dynamic_records[1].gen, gen_after_wd, "zombie HTTP callback ignored after watchdog")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "vector", saved_vec)
	if not ok then error(err) end
end)

T.run("R2-213 #6 & #11: exhibit API key/URL validation, remote /exhibit next no_teleport, protected-form/left-museum skip, and AABB/free_trapped_players relocation", function()
	local saved_core, saved_cm, saved_vec = rawget(_G, "core"), rawget(_G, "crystalminer"), rawget(_G, "vector")
	local ok, err = pcall(function()
		local function new_env(opts)
			opts = opts or {}
			local store = {}
			local storage = {
				get_string = function(_, k) return store[k] or "" end,
				set_string = function(_, k, v) store[k] = v end,
			}
			local pending_http, chats, players, voxels, cmds = {}, {}, {}, {}, {}
			local window_map = {}
			local freed_calls = {}
			local settings_map = opts.settings or {}
			local clock_s = 100
			local function vkey(p) return p.x .. "," .. p.y .. "," .. p.z end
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
			local mock_http = {
				fetch = function(req, cb) pending_http[#pending_http + 1] = { req = req, cb = cb } end,
			}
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
				deserialize = function() return nil end,
				serialize = function() return "{}" end,
				parse_json = function() return nil end,
				get_connected_players = function()
					local out = {}
					for _, p in pairs(players) do out[#out + 1] = p end
					return out
				end,
				get_player_by_name = function(n) return players[n] end,
				get_objects_inside_radius = function() return {} end,
				set_node = function(p, n) voxels[vkey(p)] = n.name end,
				get_node = function(p) return { name = voxels[vkey(p)] or "air" } end,
				get_meta = function() return { set_string = function() end, set_int = function() end, get_int = function() return 1 end } end,
				register_node = function() end,
				register_chatcommand = function(name, def) cmds[name] = def end,
				register_on_leaveplayer = function() end,
				chat_send_player = function(who, msg) chats[#chats + 1] = { who = who, msg = msg } end,
				after = function() end,
				log = function() end,
				registered_entities = {},
				registered_nodes = {},
			}
			local fake_cm = {
				GROUND_Y = 0,
				extra_boxes = {}, on_build = {}, on_teleport = {}, sign_validators = {},
				when_ready = function() end,
				scenery = function() end,
				load_region = function() end,
				fill = function(x0, x1, y0, y1, z0, z1, name)
					for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do
						voxels[x .. "," .. y .. "," .. z] = name
					end end end
				end,
				fill_fast = function() end,
				say = function(who, msg) chats[#chats + 1] = { who = who, msg = msg } end,
				window_open = function(who) return window_map[who] end,
				is_protected_form = function(f) return f == "crystalminer:quiz" or f == "crystalminer:test" end,
				SG = { on_wall = function() end },
				exhibit_notice = { begin = function() end, join = function() end, update = function() end, finish = function() end },
			}
			if opts.with_free_trapped then
				fake_cm.free_trapped_players = function(changed)
					freed_calls[#freed_calls + 1] = changed
				end
			end
			rawset(_G, "core", fake_core)
			rawset(_G, "crystalminer", fake_cm)
			rawset(_G, "vector", { round = function(v) return { x = math.floor(v.x + 0.5), y = math.floor(v.y + 0.5), z = math.floor(v.z + 0.5) } end })
			assert(loadfile("mods/crystalminer/exhibits.lua"))({ storage = storage })
			assert(loadfile("mods/crystalminer/exhibit_dynamic.lua"))({ http = mock_http, storage = storage })
			return {
				cm = fake_cm, cmds = cmds, make_player = make_player, pending_http = pending_http,
				chats = chats, window_map = window_map, freed_calls = freed_calls, voxels = voxels,
				advance = function(dt) clock_s = clock_s + dt end,
			}
		end

		-- 1. api_key rejects control chars (%c) and trims whitespace; api_base rejects non-http(s) / whitespace / %c URLs.
		local bad_key = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "abc\r\nX-Evil: 1" } })
		local p_bk = bad_key.make_player("t1", { x = 0, y = 1, z = 70 })
		bad_key.cm.exhibit_enter("t1", "exhibit_1", p_bk)
		T.eq(#bad_key.pending_http, 0, "control-char mp_api_key rejected with zero outbound HTTP calls")

		local bad_url = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "  good_key  ", ["crystalminer.mp_api_url"] = "ftp://evil.example/api" } })
		local p_bu = bad_url.make_player("t2", { x = 0, y = 1, z = 70 })
		bad_url.cm.exhibit_enter("t2", "exhibit_1", p_bu)
		T.eq(#bad_url.pending_http, 0, "non-http(s) mp_api_url rejected with zero outbound HTTP calls")

		local space_url = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "good_key", ["crystalminer.mp_api_url"] = "https://bad host/api" } })
		local p_su = space_url.make_player("t3", { x = 0, y = 1, z = 70 })
		space_url.cm.exhibit_enter("t3", "exhibit_1", p_su)
		T.eq(#space_url.pending_http, 0, "whitespace mp_api_url rejected with zero outbound HTTP calls")

		local trim_key = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "  trimmed_key  ", ["crystalminer.mp_api_url"] = "  https://api.example.org/  " } })
		local p_tk = trim_key.make_player("t4", { x = 0, y = 1, z = 70 })
		trim_key.cm.exhibit_enter("t4", "exhibit_1", p_tk)
		T.eq(#trim_key.pending_http, 1, "trimmed valid key + URL issues HTTP request")
		T.eq(trim_key.pending_http[1].req.extra_headers[1], "X-API-KEY: trimmed_key", "API key trimmed in header")
		T.ok(trim_key.pending_http[1].req.url:find("^https://api%.example%.org/structures/") ~= nil, "API base trimmed cleanly")

		-- 2. Remote /exhibit next <slot> tags waiter no_teleport=true without pulling teacher out of Portal Hall / Continent.
		local rem = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "k" }, with_free_trapped = true })
		local teacher = rem.make_player("teacher", { x = 0, y = 1, z = 70 })
		local ok_r = rem.cm.exhibit_reload("teacher", 2)
		T.eq(ok_r, true, "remote /exhibit next 2 started")
		T.eq(type(rem.cm.exhibit_dynamic_records[2].waiters[1]), "string", "waiters stay pure strings")
		-- Fail 3 HTTP requests to finish load with baked fallback.
		for _ = 1, 3 do
			local req = table.remove(rem.pending_http, 1)
			if req then req.cb({ succeeded = false, code = 500 }) end
		end
		T.eq(teacher._pos.x, 0, "remote teacher NOT auto-teleported into exhibit room (x unchanged)")
		T.eq(teacher._pos.z, 70, "remote teacher NOT auto-teleported into exhibit room (z unchanged)")
		T.eq(#rem.freed_calls, 0, "relocate_overlapping_players uses room-safe AABB -> doorway instead of cm.free_trapped_players")
		local saw_ready_note = false
		for _, c in ipairs(rem.chats) do
			if c.who == "teacher" and c.msg:find("Exhibit 2 is ready", 1, true) then saw_ready_note = true end
		end
		T.eq(saw_ready_note, true, "remote teacher notified in chat when exhibit finished")

		-- 3. Waiter with protected form open OR waiter who left the museum is NOT force-teleported on async completion.
		local prot = new_env({ settings = { ["crystalminer.live_exhibits"] = true, ["crystalminer.mp_api_key"] = "k" } })
		local quiz_p = prot.make_player("quizzer", { x = 0, y = 1, z = 70 })
		local wander_p = prot.make_player("wanderer", { x = 0, y = 1, z = 70 })
		prot.cm.exhibit_enter("quizzer", "exhibit_1", quiz_p)
		prot.cm.exhibit_enter("wanderer", "exhibit_1", wander_p)
		-- While async load is in flight: quizzer opens /quiz; wanderer teleports to Mirror Plaza (400, 1, 400).
		prot.window_map.quizzer = "crystalminer:quiz"
		wander_p:set_pos({ x = 400, y = 1, z = 400 })
		for _ = 1, 3 do
			local req = table.remove(prot.pending_http, 1)
			if req then req.cb({ succeeded = false, code = 500 }) end
		end
		T.eq(quiz_p._pos.z, 70, "waiter in protected crystalminer:quiz NOT auto-teleported")
		T.eq(wander_p._pos.x, 400, "waiter who left museum NOT yanked back from Symmetry Continent")

		-- 4. Fallback AABB relocation catches edge-overlapping player inside room.
		local aabb = new_env()
		local r1 = aabb.cm.exhibit_rooms[1]
		local model_x, model_y, model_z = r1.min[1] + 9, 2, r1.min[3] + 10
		local bystander = aabb.make_player("bystander", { x = model_x - 1.65, y = model_y - 1.0, z = model_z })
		local ent = aabb.make_player("entrant", { x = 0, y = 1, z = 70 })
		bystander:set_pos({ x = model_x - 1.65, y = 0.5, z = model_z })
		aabb.cm.exhibit_enter("entrant", "exhibit_1", ent)
		T.eq(bystander._pos.x, r1.min[1] + 17, "AABB relocation moved edge-overlapping bystander to room entrance")
		T.eq(bystander._pos.z, r1.min[3] + 2, "AABB relocation moved bystander to entrance z")

		-- 5. R2-240 #1: Even when cm.free_trapped_players is present (as in live init.lua), a player inside
		-- exhibit_1 at corner pillar (-273, 1, -12) with a protected quiz form open is relocated inside the
		-- doorway and NEVER ejected onto the sealed y = 30.5 exhibit roof!
		local roof_env = new_env({ with_free_trapped = true })
		local ex1 = roof_env.cm.exhibit_rooms[1]
		-- Simulate init.lua's cm.free_trapped_players behavior (scanning upward past sealed y=30 roof to y=30.5).
		roof_env.cm.free_trapped_players = function(changed)
			roof_env.freed_calls[#roof_env.freed_calls + 1] = changed
			for _, pl in ipairs(core.get_connected_players()) do
				local p = pl:get_pos()
				if changed[math.floor(p.x + 0.5) .. "," .. math.floor(p.y + 0.5) .. "," .. math.floor(p.z + 0.5)] then
					pl:set_pos({ x = p.x, y = ex1.min[2] + ex1.size[2] - 0.5, z = p.z }) -- y = 30.5 on roof!
				end
			end
		end
		local bob = roof_env.make_player("bob", { x = -273, y = 1, z = -12 })
		roof_env.window_map.bob = "crystalminer:quiz"
		local reload_ok = roof_env.cm.exhibit_reload("bob")
		T.eq(reload_ok, true, "exhibit_reload succeeded for bob in exhibit_1")
		T.eq(#roof_env.freed_calls, 0, "relocate_overlapping_players never delegated to cm.free_trapped_players")
		T.eq(bob._pos.x, ex1.min[1] + 17, "bob relocated inside exhibit_1 doorway x (-263)")
		T.eq(bob._pos.y, 1, "bob stays inside room at y=1, NOT ejected onto sealed y=30.5 roof")
		T.eq(bob._pos.z, ex1.min[3] + 2, "bob relocated inside exhibit_1 doorway z (-18)")

		-- Non-overlapping bystander in clear air inside an exhibit room is left untouched on load.
		local ex2 = roof_env.cm.exhibit_rooms[2]
		local clear_guest = roof_env.make_player("clear_guest", { x = ex2.min[1] + 17, y = 1, z = ex2.min[3] + 4 })
		local entrant2 = roof_env.make_player("entrant2", { x = 0, y = 1, z = 70 })
		roof_env.cm.exhibit_enter("entrant2", "exhibit_2", entrant2)
		T.eq(#roof_env.freed_calls, 0, "exhibit_enter never delegated to cm.free_trapped_players")
		T.eq(clear_guest._pos.z, ex2.min[3] + 4, "non-overlapping bystander in clear air is not moved")
	end)
	rawset(_G, "core", saved_core)
	rawset(_G, "crystalminer", saved_cm)
	rawset(_G, "vector", saved_vec)
	if not ok then error(err) end
end)

T.finish()
