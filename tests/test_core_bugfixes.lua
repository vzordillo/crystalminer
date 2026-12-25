-- Regression tests for core Lua engine, persistence, bounds, modes, quiz, and tutor bugfixes.
-- Boots mods/crystalminer/init.lua in an isolated in-memory Luanti mock server (zero network).

package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path

local T = require("testlib")
local unpack = table.unpack or unpack

print("core bugfixes")

local function with_server(fn, opts)
	opts = opts or {}
	local saved_core = rawget(_G, "core")
	local saved_vec = rawget(_G, "vector")
	local saved_va = rawget(_G, "VoxelArea")
	local saved_is = rawget(_G, "ItemStack")
	local saved_pcg = rawget(_G, "PcgRandom")
	local saved_cm = rawget(_G, "crystalminer")
	local saved_trim = string.trim

	if not string.trim then
		string.trim = function(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
	end

	local tmp_suffix = tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
	local world_dir = "/tmp/crystalminer_core_bugfixes_" .. tmp_suffix
	os.execute("mkdir -p " .. string.format("%q", world_dir))

	local srv = {
		voxels = {},
		meta = {},
		nodes = {},
		entities = {},
		objects = {},
		commands = {},
		players = {},
		privs = {},
		chats = {},
		forms = {},
		on_newplayers = {},
		on_joinplayers = {},
		on_leaveplayers = {},
		on_placenodes = {},
		on_dignodes = {},
		on_receive_fields = {},
		on_mods_loaded = {},
		on_prot_violations = {},
		globalsteps = {},
		after_queue = {},
		storage_data = {},
		settings_bool = {},
		settings_str = {},
		us_time = 1000000000, -- 1000.0 s
		next_spawner = 0,
		live_spawners = {},
		sounds = {},
	}
	for k, v in pairs(opts.storage or {}) do srv.storage_data[k] = v end
	for k, v in pairs(opts.settings_bool or {}) do srv.settings_bool[k] = v end
	for k, v in pairs(opts.settings_str or {}) do srv.settings_str[k] = v end

	-- Pre-seed current world_version & exhibit_version unless opts.full_build is requested,
	-- so unit tests boot in milliseconds while keeping all runtime callbacks identical.
	if not opts.full_build then
		local f = assert(io.open("mods/crystalminer/init.lua", "r"))
		local init_src = f:read("*a")
		f:close()
		local wv = init_src:match('local WORLD_VERSION = "([^"]+)"')
		if wv then srv.storage_data["world_version"] = wv end
		local ef = assert(io.open("mods/crystalminer/exhibits.lua", "r"))
		local ex_src = ef:read("*a")
		ef:close()
		local ev = ex_src:match('local EXHIBIT_VERSION = "([^"]+)"')
		if ev then srv.storage_data["exhibit_version"] = ev end
		srv.storage_data["exhibit_plaque_version"] = ev or "1"
	end

	local name_to_cid = { air = 1, ignore = 2 }
	local cid_to_name = { [1] = "air", [2] = "ignore" }
	local next_cid = 3
	local function get_cid(name)
		local id = name_to_cid[name]
		if not id then
			id = next_cid
			next_cid = next_cid + 1
			name_to_cid[name] = id
			cid_to_name[id] = name
		end
		return id
	end
	local function pkey(x, y, z) return x .. "," .. y .. "," .. z end

	local VoxelAreaClass = {}
	VoxelAreaClass.__index = VoxelAreaClass
	function VoxelAreaClass:new(spec)
		local mn, mx = spec.MinEdge, spec.MaxEdge
		local sx = mx.x - mn.x + 1
		local sy = mx.y - mn.y + 1
		return setmetatable({
			MinEdge = mn, MaxEdge = mx,
			sx = sx, sy = sy, ystride = sx, zstride = sx * sy,
		}, self)
	end
	function VoxelAreaClass:index(x, y, z)
		return (z - self.MinEdge.z) * self.zstride + (y - self.MinEdge.y) * self.ystride + (x - self.MinEdge.x) + 1
	end
	function VoxelAreaClass:contains(x, y, z)
		return x >= self.MinEdge.x and x <= self.MaxEdge.x
			and y >= self.MinEdge.y and y <= self.MaxEdge.y
			and z >= self.MinEdge.z and z <= self.MaxEdge.z
	end

	local function make_voxel_manip()
		local emin, emax, buf, sx, sy
		if opts.sparse_vm then
			return {
				read_from_map = function(_, p1, p2)
					emin = { x = math.min(p1.x, p2.x), y = math.min(p1.y, p2.y), z = math.min(p1.z, p2.z) }
					emax = { x = math.max(p1.x, p2.x), y = math.max(p1.y, p2.y), z = math.max(p1.z, p2.z) }
					sx = emax.x - emin.x + 1
					sy = emax.y - emin.y + 1
					buf = {}
					return emin, emax
				end,
				get_data = function() return buf end,
				set_data = function(_, d) buf = d end,
				calc_lighting = function() end,
				write_to_map = function()
					if not buf or not emin then return end
					local vox = srv.voxels
					local stride_z = sx * sy
					for vi, cid in pairs(buf) do
						local idx0 = vi - 1
						local lx = idx0 % sx
						local ly = math.floor(idx0 / sx) % sy
						local lz = math.floor(idx0 / stride_z)
						local k = pkey(emin.x + lx, emin.y + ly, emin.z + lz)
						if cid == 1 or cid == nil then vox[k] = nil else vox[k] = cid end
					end
				end,
			}
		end
		return {
			read_from_map = function(_, p1, p2)
				emin = { x = math.min(p1.x, p2.x), y = math.min(p1.y, p2.y), z = math.min(p1.z, p2.z) }
				emax = { x = math.max(p1.x, p2.x), y = math.max(p1.y, p2.y), z = math.max(p1.z, p2.z) }
				buf = {}
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emax.z do
					for y = emin.y, emax.y do
						for x = emin.x, emax.x do
							buf[idx] = vox[pkey(x, y, z)] or 1
							idx = idx + 1
						end
					end
				end
				return emin, emax
			end,
			get_data = function(_, dst)
				if type(dst) == "table" then
					for i = 1, #buf do dst[i] = buf[i] end
					buf = dst
				end
				return buf
			end,
			set_data = function(_, d) buf = d end,
			calc_lighting = function() end,
			write_to_map = function()
				if not buf or not emin then return end
				local idx = 1
				local vox = srv.voxels
				for z = emin.z, emax.z do
					for y = emin.y, emax.y do
						for x = emin.x, emax.x do
							local cid = buf[idx]
							local k = pkey(x, y, z)
							if cid == 1 or cid == nil then vox[k] = nil else vox[k] = cid end
							idx = idx + 1
						end
					end
				end
			end,
		}
	end

	local function serialize_val(v)
		local tv = type(v)
		if tv == "number" or tv == "boolean" then
			return tostring(v)
		elseif tv == "string" then
			return string.format("%q", v)
		elseif tv == "table" then
			local parts = {}
			for k, val in pairs(v) do
				local ks = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", tostring(k)) .. "]")
				parts[#parts + 1] = ks .. "=" .. serialize_val(val)
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
		return "nil"
	end

	local storage_obj = {
		get_string = function(_, k) return srv.storage_data[k] or "" end,
		set_string = function(_, k, v)
			if v == nil or v == "" then srv.storage_data[k] = nil else srv.storage_data[k] = tostring(v) end
		end,
		to_table = function()
			local copy = {}
			for k, v in pairs(srv.storage_data) do copy[k] = v end
			return { fields = copy }
		end,
	}

	local vector_lib = {
		round = function(p)
			return { x = math.floor(p.x + 0.5), y = math.floor(p.y + 0.5), z = math.floor(p.z + 0.5) }
		end,
		add = function(a, b)
			if type(b) == "number" then return { x = a.x + b, y = a.y + b, z = a.z + b } end
			return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
		end,
		subtract = function(a, b)
			if type(b) == "number" then return { x = a.x - b, y = a.y - b, z = a.z - b } end
			return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
		end,
		multiply = function(a, s) return { x = a.x * s, y = a.y * s, z = a.z * s } end,
		distance = function(a, b)
			local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
			return math.sqrt(dx * dx + dy * dy + dz * dz)
		end,
	}

	local core_mock = {
		EMERGE_CANCELLED = 3,
		EMERGE_ERRORED = 4,
		features = { dynamic_add_media_table = true },
		registered_nodes = srv.nodes,
		registered_entities = srv.entities,
		registered_chatcommands = srv.commands,
		settings = {
			get_bool = function(_, k, def)
				if srv.settings_bool[k] ~= nil then return srv.settings_bool[k] end
				return def
			end,
			set_bool = function(_, k, v) srv.settings_bool[k] = (v == true) end,
			get = function(_, k) return srv.settings_str[k] end,
			set = function(_, k, v) srv.settings_str[k] = v ~= nil and tostring(v) or nil end,
		},
		get_modpath = function() return "mods/crystalminer" end,
		get_current_modname = function() return "crystalminer" end,
		get_worldpath = function() return world_dir end,
		get_mod_storage = function() return storage_obj end,
		request_http_api = function() return nil end,
		get_us_time = function() return srv.us_time end,
		get_timeofday = function() return 0.5 end,
		set_timeofday = function() end,
		set_mapgen_setting = function() end,
		log = function() end,
		pos_to_string = function(p) return string.format("(%d,%d,%d)", p.x, p.y, p.z) end,
		colorize = function(_, text) return tostring(text) end,
		strip_colors = function(s) return tostring(s) end,
		formspec_escape = function(s) return tostring(s or "") end,
		serialize = function(v) return "return " .. serialize_val(v) end,
		deserialize = function(s, safe)
			if type(s) ~= "string" or s == "" then return nil end
			local fn = loadstring(s)
			if not fn then return nil end
			if safe then setfenv(fn, {}) end
			local ok_d, res = pcall(fn)
			return ok_d and res or nil
		end,
		write_json = function() return "{}" end,
		parse_json = function() return {} end,
		dynamic_add_media = function(_, cb) if cb then cb() end; return true end,
		sound_play = function(spec, params)
			srv.sounds[#srv.sounds + 1] = { spec = spec, params = params }
			return #srv.sounds
		end,
		register_privilege = function() end,
		register_item = function() end,
		register_alias = function() end,
		register_lbm = function() end,
		register_node = function(name, def)
			srv.nodes[name] = def
			get_cid(name)
		end,
		register_entity = function(name, def) srv.entities[name] = def end,
		register_chatcommand = function(name, def) srv.commands[name] = def end,
		override_chatcommand = function(name, def)
			local cur = srv.commands[name] or {}
			for k, v in pairs(def) do cur[k] = v end
			srv.commands[name] = cur
		end,
		register_on_generated = function() end,
		register_on_protection_violation = function(fn) srv.on_prot_violations[#srv.on_prot_violations + 1] = fn end,
		record_protection_violation = function(pos, name)
			for _, fn in ipairs(srv.on_prot_violations) do fn(pos, name) end
		end,
		is_protected = function() return false end,
		handle_node_drops = function() end,
		item_drop = function(itemstack) return itemstack end,
		register_on_newplayer = function(fn) srv.on_newplayers[#srv.on_newplayers + 1] = fn end,
		register_on_respawnplayer = function() end,
		register_on_joinplayer = function(fn) srv.on_joinplayers[#srv.on_joinplayers + 1] = fn end,
		register_on_leaveplayer = function(fn) srv.on_leaveplayers[#srv.on_leaveplayers + 1] = fn end,
		register_on_placenode = function(fn) srv.on_placenodes[#srv.on_placenodes + 1] = fn end,
		register_on_dignode = function(fn) srv.on_dignodes[#srv.on_dignodes + 1] = fn end,
		register_on_player_receive_fields = function(fn) table.insert(srv.on_receive_fields, 1, fn) end,
		register_on_mods_loaded = function(fn) srv.on_mods_loaded[#srv.on_mods_loaded + 1] = fn end,
		register_globalstep = function(fn) srv.globalsteps[#srv.globalsteps + 1] = fn end,
		after = function(delay, fn, ...)
			srv.after_queue[#srv.after_queue + 1] = { delay = delay, fn = fn, args = { ... }, n = select("#", ...) }
		end,
		load_area = function() end,
		emerge_area = function(p1, p2, cb)
			local bx0, bx1 = math.floor(math.min(p1.x, p2.x) / 16), math.floor(math.max(p1.x, p2.x) / 16)
			local by0, by1 = math.floor(math.min(p1.y, p2.y) / 16), math.floor(math.max(p1.y, p2.y) / 16)
			local bz0, bz1 = math.floor(math.min(p1.z, p2.z) / 16), math.floor(math.max(p1.z, p2.z) / 16)
			local rem = (bx1 - bx0 + 1) * (by1 - by0 + 1) * (bz1 - bz0 + 1)
			for bz = bz0, bz1 do
				for by = by0, by1 do
					for bx = bx0, bx1 do
						rem = rem - 1
						cb({ x = bx, y = by, z = bz }, 0, rem)
					end
				end
			end
		end,
		get_content_id = get_cid,
		get_name_from_content_id = function(cid) return cid_to_name[cid] or "air" end,
		get_voxel_manip = make_voxel_manip,
		set_node = function(pos, node)
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		swap_node = function(pos, node)
			local cid = get_cid(node.name)
			local k = pkey(pos.x, pos.y, pos.z)
			if cid == 1 then srv.voxels[k] = nil else srv.voxels[k] = cid end
		end,
		remove_node = function(pos) srv.voxels[pkey(pos.x, pos.y, pos.z)] = nil end,
		get_node = function(pos)
			local cid = srv.voxels[pkey(pos.x, pos.y, pos.z)] or 1
			return { name = cid_to_name[cid] or "air", param2 = 0 }
		end,
		get_meta = function(pos)
			local k = pkey(pos.x, pos.y, pos.z)
			local m = srv.meta[k]
			if not m then
				local kv = {}
				m = {
					set_string = function(_, f, v) kv[f] = tostring(v or "") end,
					get_string = function(_, f) return kv[f] or "" end,
					set_int = function(_, f, v) kv[f] = tonumber(v) or 0 end,
					get_int = function(_, f) return tonumber(kv[f]) or 0 end,
				}
				srv.meta[k] = m
			end
			return m
		end,
		add_entity = function(pos, name, staticdata)
			local def = srv.entities[name]
			local removed = false
			local luaent = { name = name }
			local obj = {
				is_player = function() return false end,
				get_pos = function() return not removed and { x = pos.x, y = pos.y, z = pos.z } or nil end,
				set_pos = function(_, p) pos = { x = p.x, y = p.y, z = p.z } end,
				set_yaw = function() end,
				get_yaw = function() return 0 end,
				set_velocity = function() end,
				set_acceleration = function() end,
				set_armor_groups = function() end,
				set_properties = function() end,
				get_luaentity = function() return luaent end,
				remove = function(self)
					removed = true
					srv.objects[self] = nil
				end,
			}
			luaent.object = obj
			srv.objects[obj] = true
			if def and def.on_activate then
				setmetatable(luaent, { __index = def })
				def.on_activate(luaent, staticdata or "", 0)
			end
			return not removed and obj or nil
		end,
		get_objects_inside_radius = function(centre, radius)
			local out, r2 = {}, radius * radius
			for obj in pairs(srv.objects) do
				local p = obj:get_pos()
				if p then
					local dx, dy, dz = p.x - centre.x, p.y - centre.y, p.z - centre.z
					if dx * dx + dy * dy + dz * dz <= r2 then out[#out + 1] = obj end
				end
			end
			return out
		end,
		add_particlespawner = function(def)
			srv.next_spawner = srv.next_spawner + 1
			srv.live_spawners[srv.next_spawner] = def and def.playername or true
			return srv.next_spawner
		end,
		delete_particlespawner = function(id) srv.live_spawners[id] = nil end,
		chat_send_player = function(who, msg)
			srv.chats[who] = srv.chats[who] or {}
			srv.chats[who][#srv.chats[who] + 1] = tostring(msg)
		end,
		show_formspec = function(who, formname, fs)
			srv.forms[who] = fs == "" and nil or { name = formname, fs = fs }
		end,
		close_formspec = function(who, formname)
			if srv.forms[who] and (formname == "" or srv.forms[who].name == formname) then
				srv.forms[who] = nil
			end
		end,
		get_player_by_name = function(name) return srv.players[name] end,
		player_exists = function(name)
			return srv.players[name] ~= nil
				or srv.storage_data["progress:" .. name] ~= nil
				or srv.storage_data["assess:" .. name] ~= nil
		end,
		get_connected_players = function()
			local list = {}
			for _, p in pairs(srv.players) do list[#list + 1] = p end
			return list
		end,
		get_player_privs = function(name)
			srv.privs[name] = srv.privs[name] or {}
			return srv.privs[name]
		end,
		set_player_privs = function(name, pv) srv.privs[name] = pv end,
		check_player_privs = function(name_or_player, required)
			local name = type(name_or_player) == "string" and name_or_player or name_or_player:get_player_name()
			local pv = srv.privs[name] or {}
			if type(required) == "string" then return pv[required] == true end
			for k, v in pairs(required or {}) do
				if v and not pv[k] then return false end
			end
			return true
		end,
	}

	local function connect_player(name, pos, is_teacher)
		local p = pos and { x = pos.x, y = pos.y, z = pos.z } or { x = 0, y = 1, z = -44 }
		local huds, next_hud = {}, 0
		local inv_items = {}
		srv.privs[name] = { interact = true, shout = true, fly = true, fast = true, teacher = is_teacher == true or nil }
		local player = {
			is_player = function() return true end,
			get_player_name = function() return name end,
			get_pos = function() return { x = p.x, y = p.y, z = p.z } end,
			set_pos = function(_, np) p = { x = np.x, y = np.y, z = np.z } end,
			get_look_dir = function() return { x = 0, y = 0, z = 1 } end,
			set_look_horizontal = function() end,
			set_look_vertical = function() end,
			get_properties = function() return { eye_height = 1.625 } end,
			get_hp = function() return 20 end,
			set_armor_groups = function() end,
			hud_set_flags = function() end,
			set_inventory_formspec = function() end,
			hud_add = function(_, def)
				next_hud = next_hud + 1
				huds[next_hud] = def
				return next_hud
			end,
			hud_change = function(_, id, field, val)
				if huds[id] then huds[id][field] = val end
			end,
			hud_remove = function(_, id) huds[id] = nil end,
			get_inventory = function()
				return {
					set_size = function() end,
					contains_item = function(_, _, item) return inv_items[item] == true end,
					add_item = function(_, _, item) inv_items[item:match("^%S+")] = true end,
				}
			end,
			_huds = huds,
		}
		srv.players[name] = player
		for _, cb in ipairs(srv.on_joinplayers) do cb(player) end
		if pos then player:set_pos(pos) end
		return player
	end

	local function disconnect_player(name)
		local pl = srv.players[name]
		if not pl then return end
		for _, cb in ipairs(srv.on_leaveplayers) do cb(pl, false) end
		srv.players[name] = nil
	end

	local function tick(dt)
		for _, cb in ipairs(srv.globalsteps) do cb(dt or 0.6) end
	end

	local function flush_after(max_delay)
		local q = srv.after_queue
		srv.after_queue = {}
		local kept = {}
		for _, job in ipairs(q) do
			if not max_delay or job.delay <= max_delay then
				job.fn(unpack(job.args, 1, job.n))
			else
				kept[#kept + 1] = job
			end
		end
		for _, job in ipairs(kept) do srv.after_queue[#srv.after_queue + 1] = job end
	end

	local function submit_form(who, formname, fields)
		local pl = srv.players[who]
		for _, cb in ipairs(srv.on_receive_fields) do
			if cb(pl, formname, fields) then return true end
		end
		return false
	end

	local function place_node(placer, pos, nodename)
		local old = core_mock.get_node(pos)
		local node = { name = nodename }
		core_mock.set_node(pos, node)
		for _, cb in ipairs(srv.on_placenodes) do
			cb(pos, node, placer, old, { get_name = function() return nodename end }, nil)
		end
	end

	local function teardown()
		rawset(_G, "core", saved_core)
		rawset(_G, "vector", saved_vec)
		rawset(_G, "VoxelArea", saved_va)
		rawset(_G, "ItemStack", saved_is)
		rawset(_G, "PcgRandom", saved_pcg)
		rawset(_G, "crystalminer", saved_cm)
		string.trim = saved_trim
		os.execute("rm -rf " .. string.format("%q", world_dir))
	end

	local ok, err = pcall(function()
		rawset(_G, "core", core_mock)
		rawset(_G, "vector", vector_lib)
		rawset(_G, "VoxelArea", VoxelAreaClass)
		rawset(_G, "ItemStack", function(name) return { get_name = function() return name end } end)
		rawset(_G, "PcgRandom", function(seed)
			local s = math.abs(tonumber(seed) or 1) % 2147483647
			if s == 0 then s = 1 end
			return {
				next = function(_, lo, hi)
					s = (s * 48271) % 2147483647
					return lo + (s % (hi - lo + 1))
				end,
			}
		end)
		assert(loadfile("mods/crystalminer/init.lua"))()
		for _, cb in ipairs(srv.on_mods_loaded) do cb() end
		local cm = rawget(_G, "crystalminer")
		if opts.before_ready_flush then opts.before_ready_flush(cm, core_mock, srv) end
		flush_after(0)
		fn({
			cm = cm, core = core_mock, srv = srv, storage = storage_obj, world_dir = world_dir,
			connect = connect_player, disconnect = disconnect_player, tick = tick,
			flush_after = flush_after, submit = submit_form, place = place_node,
		})
	end)
	teardown()
	if not ok then error(err) end
end

T.run("BUG-02: underground Pyrite Striation Chamber and mine depths do not trigger near_gate, near_pad, or region_near", function()
	with_server(function(env)
		local cm = env.cm
		-- 1. Pyrite Striation Chamber floor (16, -18, -28) & ceiling (16, -7, -28) below Gallery 1.
		local miner = env.connect("miner1", { x = 16, y = -18, z = -28 })
		cm.progress("miner1").tier = 1
		cm.save_progress("miner1")
		env.tick(0.6)
		T.eq(cm.zone_at(miner:get_pos()).id, "geode_pyrite", "underground mine zone detected")
		T.eq(cm.current_area["miner1"], "", "underground Pyrite chamber must not trigger symmetry_gate")
		local opened = cm.show_quiz("miner1")
		T.eq(opened, false, "/quiz underground must not open Gate review quiz")
		T.eq(miner:get_pos().x, 16, "player stays in mine x")
		T.eq(miner:get_pos().y, -18, "player stays in mine y")
		T.eq(miner:get_pos().z, -28, "player stays in mine z")

		miner:set_pos({ x = 16, y = -7, z = -28 })
		env.tick(0.6)
		T.eq(cm.current_area["miner1"], "", "underground mine ceiling (y=-7) must not trigger symmetry_gate")

		-- Above museum roof (y=25) also stays out of near_gate.
		miner:set_pos({ x = 0, y = 25, z = -12 })
		env.tick(0.6)
		T.eq(cm.current_area["miner1"], "", "above museum roof (y=25) must not trigger symmetry_gate")

		-- Inside Gallery 1 on surface (y=1) still triggers symmetry_gate cleanly.
		miner:set_pos({ x = 0, y = 1, z = -12 })
		env.tick(0.6)
		T.eq(cm.current_area["miner1"], "symmetry_gate", "surface Gallery 1 still detects symmetry_gate")

		-- 2. Underground beneath Try-it Pad does not trigger near_pad; surface Workshop still does.
		local p2 = env.connect("padunder", { x = cm.PAD_RESULT.x + 2, y = -18, z = cm.PAD_RESULT.z + 2 })
		env.tick(0.6)
		T.eq(cm.current_area["padunder"], "", "underground below Try-it Pad must not trigger tryit_pad")
		p2:set_pos({ x = cm.PAD_RESULT.x + 2, y = 1, z = cm.PAD_RESULT.z + 2 })
		env.tick(0.6)
		T.eq(cm.current_area["padunder"], "tryit_pad", "surface Workshop still detects tryit_pad")

		-- 3. Unbounded region_near excludes subterranean cave depths while keeping surface & sky flight.
		local mp = cm.live_by_id("mirror_plaza")
		local mx, mz = mp.region.min[1] + 5, mp.region.min[3] + 5
		T.eq(cm.region_near({ x = mx, y = -18, z = mz }), nil, "deep underground below Mirror Plaza excluded from region_near")
		T.eq(cm.region_near({ x = mx, y = 1, z = mz }), mp, "surface Mirror Plaza still detected by region_near")
		T.eq(cm.region_near({ x = mx, y = 25, z = mz }), mp, "flying above Mirror Plaza still detected by region_near")
	end)
end)

T.run("BUG-01: Gallery 3 clue discoveries persist stable participant IDs and export for offline players", function()
	with_server(function(env)
		local cm = env.cm
		local function read_all(path)
			local f = assert(io.open(path, "r"))
			local s = f:read("*a")
			f:close()
			return s
		end

		-- 1. Discovery-only student (no pretest, no predictions) solves 2 Gallery 3 clues and leaves.
		env.connect("bob", { x = 22, y = 1, z = 0 })
		T.eq(cm.answer_clue("bob", "copper", 2), true, "bob solved copper clue")
		T.eq(cm.answer_clue("bob", "iron", 1), true, "bob solved iron clue")
		local id1 = cm.record("bob").id
		T.ok(type(id1) == "string" and #id1 >= 8, "bob has participant id")
		env.disconnect("bob")

		-- Export while bob is offline: discoveries must be exported under id1, with zero player names.
		local s1, fnames1 = cm.export(env.world_dir, "b01_off")
		T.ok(s1 ~= nil, "export succeeded")
		local disc1 = read_all(env.world_dir .. "/" .. fnames1.discoveries)
		T.ok(disc1:find(id1 .. ",copper\n", 1, true) ~= nil, "offline bob copper exported: " .. disc1)
		T.ok(disc1:find(id1 .. ",iron\n", 1, true) ~= nil, "offline bob iron exported: " .. disc1)
		T.ok(disc1:find("bob", 1, true) == nil, "player name never leaks into CSV")

		-- Reconnecting bob must retain the exact same participant ID (no rotation).
		env.connect("bob", { x = 22, y = 1, z = 0 })
		T.eq(cm.record("bob").id, id1, "reconnected bob keeps stable participant id")
		env.disconnect("bob")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })

	-- 2. Legacy world: offline student carol already has saved progress with discoveries but no assess:carol.
	with_server(function(env)
		local cm = env.cm
		local function read_all(path)
			local f = assert(io.open(path, "r"))
			local s = f:read("*a")
			f:close()
			return s
		end
		local s1, fnames1 = cm.export(env.world_dir, "b01_leg1")
		T.ok(s1 ~= nil, "legacy export 1 succeeded")
		local disc1 = read_all(env.world_dir .. "/" .. fnames1.discoveries)
		local cid1 = disc1:match("([%x]+),diamond\n")
		T.ok(cid1 ~= nil and #cid1 >= 8, "legacy offline carol discovery exported: " .. disc1)
		T.ok(disc1:find("carol", 1, true) == nil, "carol name never leaks into CSV")
		local _, fnames2 = cm.export(env.world_dir, "b01_leg2")
		local disc2 = read_all(env.world_dir .. "/" .. fnames2.discoveries)
		local cid2 = disc2:match("([%x]+),diamond\n")
		T.eq(cid2, cid1, "legacy offline carol gets stable persisted participant ID across exports")
	end, {
		storage = {
			["progress:carol"] = 'return {["tier"]=0,["answered"]={},["challenge"]=1,["discoveries"]={["diamond"]=true}}',
			["progress_index"] = 'return {["carol"]=true}',
		},
	})
end)

T.run("BUG-05: offline pretest-only learners appear in /class and /exportdata does not leak progress_cache", function()
	with_server(function(env)
		local cm = env.cm
		local items = cm.content.assessment.items

		-- 1. alice joins, completes only /pretest (no save_progress), then leaves.
		env.connect("alice", { x = 0, y = 1, z = -44 })
		cm.offer_test("alice", "pre", "full")
		env.submit("alice", "crystalminer:test", { start = "Start" })
		for _, it in ipairs(items) do
			env.submit("alice", "crystalminer:test", { ["opt_" .. it.answer] = "x" })
		end
		env.disconnect("alice")

		-- 2. Offline alice must appear in class_rows() and /class table matching the footer.
		local rows = cm.class_rows()
		local recs = cm.all_records()
		local found_row = nil
		for _, r in ipairs(rows) do
			if r.name == "alice" then found_row = r end
		end
		T.ok(found_row ~= nil and found_row.online == false and found_row.tier == 0,
			"offline pretest-only alice appears in cm.class_rows()")

		local fs = cm.class_formspec(rows, recs, "all")
		T.ok(fs:find(",alice,", 1, true) ~= nil, "alice appears in /class table")
		T.ok(fs:find("Pre: 1 done", 1, true) ~= nil, "footer counts alice pre-test")

		-- Even when class_formspec is called with empty rows, it unions recs cleanly.
		local fs_union = cm.class_formspec({}, recs, "all")
		T.ok(fs_union:find(",alice,", 1, true) ~= nil and fs_union:find("1 player(s)", 1, true) ~= nil,
			"class_formspec unions assessment records into student table")

		-- 3. Running /class and /exportdata while alice is offline must NOT leak into progress_cache.
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.srv.commands.class.func("teacher1", "all")
		local s = cm.export(env.world_dir, "b05")
		T.ok(s ~= nil and s.n_pre == 1, "export includes alice pre-test")

		-- Black-box proof that progress_cache["alice"] remained nil:
		-- If /class or /exportdata leaked a cached tier-0 table for offline alice,
		-- updating persisted storage to tier=2 would be shadowed by the stale cache.
		env.srv.storage_data["progress:alice"] = 'return {["tier"]=2,["answered"]={},["challenge"]=1}'
		T.eq(cm.progress("alice").tier, 2, "/class and /exportdata did not leak offline alice into progress_cache")
	end)
end)

T.run("BUG-07: teleport(name, 'tryit_pad') fires cm.on_area (guide, visited, /step flush, /tour exit)", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("padtester", { x = 0, y = 1, z = -44 })
		env.srv.commands.tour.func("padtester", "")
		T.ok(cm.tour_state["padtester"] ~= nil, "tour started on stop 1")

		T.eq(cm.teleport("padtester", "tryit_pad"), true, "teleport to tryit_pad succeeded")
		env.tick(0.6)
		T.eq(cm.current_area["padtester"], "tryit_pad", "current_area updated to tryit_pad")
		T.eq((cm.progress("padtester").visited or {}).tryit_pad, true, "next_hint marked tryit_pad visited")
		T.eq((cm.progress("padtester").guided or {}).tryit_pad, true, "guide_window marked tryit_pad guided")
		T.eq(cm.tour_state["padtester"], nil, "manual warp away from tour stop 1 ended /tour")

		-- Advancing /tour to its own Stop 2 (tryit_pad) must keep tour active while still marking visited/guided.
		env.connect("tour2", { x = 0, y = 1, z = -44 })
		env.srv.commands.tour.func("tour2", "")
		env.srv.commands.tour.func("tour2", "next")
		T.ok(cm.tour_state["tour2"] ~= nil and cm.tour_state["tour2"].i == 2, "tour stays active at stop 2")
		T.eq((cm.progress("tour2").visited or {}).tryit_pad, true, "tour stop 2 marked tryit_pad visited")
		T.eq((cm.progress("tour2").guided or {}).tryit_pad, true, "tour stop 2 marked tryit_pad guided")

		-- Warping to tryit_pad from mirror_plaza flushes pending /step copies via modes.lua on_area.
		local mp = cm.live_by_id("mirror_plaza").region
		local stepper = env.connect("stepper", { x = mp.min[1] + 4, y = mp.min[2], z = mp.min[3] + 4 })
		cm.progress("stepper").tier = 1
		env.srv.commands.predict.func("stepper", "off")
		env.srv.commands.step.func("stepper", "on")
		local seed = { x = mp.min[1] + 2, y = mp.min[2], z = mp.min[3] + 4 }
		local img = { x = mp.min[1] + 22, y = mp.min[2], z = mp.min[3] + 4 }
		env.place(stepper, seed, "crystalminer:red")
		T.eq(env.core.get_node(img).name, "air", "/step holds mirror copy before timer")
		cm.teleport("stepper", "tryit_pad")
		T.eq(env.core.get_node(img).name, "crystalminer:red", "teleport to tryit_pad flushed pending /step copy")
	end)
end)

T.run("BUG-08: /clearlab, /showcase clear, and /symmetry clear /byhand and cancel in-flight /step jobs", function()
	with_server(function(env)
		local cm = env.cm
		local fl = cm.live_by_id("free_lab")
		local lab_pos = { x = fl.region.min[1] + 5, y = fl.region.min[2], z = fl.region.min[3] + 5 }
		local p = env.connect("labber", lab_pos)
		local teacher = env.connect("teach", { x = 0, y = 1, z = -44 }, true)
		cm.progress("labber").tier = 4
		cm.apply_symmetry("labber", fl, "4mm")

		-- 1. /clearlab ends active /byhand in free_lab.
		env.srv.commands.byhand.func("labber", "")
		local sp = { x = fl.region.min[1] + 1, y = fl.region.min[2] + 1, z = fl.region.min[3] + 1 }
		env.place(p, sp, "crystalminer:red")
		T.ok(cm.byhand["labber"] and cm.byhand["labber"].seed ~= nil, "byhand seeded before /clearlab")
		env.srv.commands.clearlab.func("labber", "")
		T.eq(cm.byhand["labber"], nil, "/clearlab ended stale /byhand session")

		-- 2. /symmetry ends active /byhand in free_lab.
		env.srv.commands.byhand.func("labber", "")
		env.place(p, sp, "crystalminer:red")
		T.ok(cm.byhand["labber"] and cm.byhand["labber"].seed ~= nil, "byhand seeded before /symmetry")
		cm.apply_symmetry("labber", fl, "2")
		T.eq(cm.byhand["labber"], nil, "/symmetry ended stale /byhand session")

		-- 3. /showcase clear ends active /byhand in a showcase region (twin_mirrors).
		local tm = cm.live_by_id("twin_mirrors")
		local tsp = { x = tm.region.min[1] + 2, y = tm.region.min[2] + 1, z = tm.region.min[3] + 3 }
		p:set_pos(tsp)
		env.srv.commands.byhand.func("labber", "")
		env.place(p, tsp, "crystalminer:green")
		T.ok(cm.byhand["labber"] and cm.byhand["labber"].seed ~= nil, "byhand seeded before /showcase clear")
		env.srv.commands.showcase.func("teach", "clear")
		T.eq(cm.byhand["labber"], nil, "/showcase clear ended stale /byhand session")

		-- 4. /symmetry cancels in-flight /step jobs so old m-3m copies are NOT stamped into a lab switched to 2.
		p:set_pos(lab_pos)
		cm.apply_symmetry("labber", fl, "m-3m")
		env.srv.commands.clearlab.func("labber", "")
		env.srv.commands.step.func("labber", "on")
		local p0 = { x = fl.region.min[1] + 1, y = fl.region.min[2] + 2, z = fl.region.min[3] + 4 }
		env.place(p, p0, "crystalminer:blue")
		cm.apply_symmetry("labber", fl, "2")
		env.flush_after()
		env.srv.commands.step.func("labber", "off")
		local _, _, coords = cm.analyse(fl)
		T.eq(coords and #coords or 0, 1, "/symmetry cancelled in-flight m-3m /step job (only seed remains, not 48 blocks)")
		T.ok(teacher ~= nil)
	end)
end)

T.run("BUG-09: cm.unlocked and explain() respect /tour unlock_override for Tier-0 visitors", function()
	with_server(function(env)
		local cm = env.cm
		local tv = env.connect("tourvis", { x = 0, y = 1, z = -44 })
		cm.progress("tourvis").tier = 0
		env.srv.commands.tour.func("tourvis", "")
		env.srv.commands.tour.func("tourvis", "next") -- stop 2: tryit_pad

		local stops = {
			{ id = "mirror_plaza", name = "Mirror Plaza" },
			{ id = "kaleidoscope", name = "Kaleidoscope" },
			{ id = "impossible_room", name = "Impossible Room" },
		}
		for _, stop in ipairs(stops) do
			env.srv.chats["tourvis"] = {}
			for k in pairs(tv._huds) do tv._huds[k] = nil end
			env.srv.commands.tour.func("tourvis", "next")
			local live = cm.live_by_id(stop.id)
			T.eq(cm.unlocked("tourvis", live), true, stop.id .. " unlocked(name, live) during /tour")
			local title_text = ""
			for _, h in pairs(tv._huds) do
				if h.text and h.text:find(stop.name, 1, true) then title_text = h.text end
			end
			T.ok(title_text ~= "" and title_text:find("locked", 1, true) == nil,
				stop.id .. " arrival title omits locked: " .. title_text)
			local chat = table.concat(env.srv.chats["tourvis"] or {}, " || ")
			T.ok(chat:find("unlocks at tier", 1, true) == nil,
				stop.id .. " arrival chat omits locked message: " .. chat)
			T.ok(chat:find("/explain", 1, true) ~= nil or chat:find(stop.name, 1, true) ~= nil,
				stop.id .. " arrival chat explains the region")
			T.eq(cm.unlocked("tourvis", live.area), true, stop.id .. " unlocked(name, area) during /tour")
		end

		-- Stop 5 (impossible_room) must NOT unlock mirror_plaza.
		local mp = cm.live_by_id("mirror_plaza")
		T.eq(cm.unlocked("tourvis", mp), false, "other tour stop remains locked")
		T.eq(cm.unlocked("tourvis", mp.area), false, "other tour stop area remains locked")
		T.eq(cm.unlocked("tourvis", nil), false, "nil target returns false safely")

		-- Regular Tier-0 visitor NOT on /tour still sees locked title and chat.
		local plain = env.connect("plain_t0", { x = 0, y = 1, z = -44 })
		cm.progress("plain_t0").tier = 0
		env.srv.chats["plain_t0"] = {}
		cm.explain("plain_t0", mp, true)
		local ptitle = ""
		for _, h in pairs(plain._huds) do
			if h.text and h.text:find("Mirror Plaza", 1, true) then ptitle = h.text end
		end
		local pchat = table.concat(env.srv.chats["plain_t0"] or {}, " || ")
		T.ok(ptitle:find("locked: tier 1", 1, true) ~= nil, "non-tour Tier-0 title still says locked")
		T.ok(pchat:find("unlocks at tier 1", 1, true) ~= nil, "non-tour Tier-0 chat still says locked")
	end)
end)

T.run("BUG-22: /settier closes active quiz modal and stale quiz clicks do not grade correct answers wrong", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("qstud", { x = 0, y = 1, z = -12 })
		cm.progress("qstud").tier = 0
		cm.save_progress("qstud")
		cm.show_quiz("qstud")
		local st0 = cm.pending_question["qstud"]
		T.ok(st0 ~= nil and env.srv.forms["qstud"] and env.srv.forms["qstud"].name == "crystalminer:quiz",
			"quiz opened before /settier")
		local qobj = cm.L.question(cm.content, st0.id)

		env.srv.sounds = {}
		local ok_st = env.srv.commands.settier.func("teacher1", "1 qstud")
		T.eq(ok_st, true, "/settier succeeded")
		T.eq(cm.pending_question["qstud"], nil, "/settier cleared pending_question")
		T.eq(env.srv.forms["qstud"], nil, "/settier closed crystalminer:quiz formspec")

		-- Even if an in-flight click on the correct option arrives right after /settier,
		-- it must not play crystalminer_wrong or re-open an unsolvable quiz.
		env.submit("qstud", "crystalminer:quiz", { ["opt_" .. qobj.answer] = "x" })
		T.eq(cm.pending_question["qstud"], nil, "no unsolvable quiz re-opened")
		T.eq(env.srv.forms["qstud"], nil, "quiz stays closed")
		T.eq(#env.srv.sounds, 0, "no wrong-answer sound played")

		-- Defensive guard: if tier changed directly while quiz is open, submitting closes cleanly.
		env.connect("qstud2", { x = 0, y = 1, z = -12 })
		cm.progress("qstud2").tier = 0
		cm.show_quiz("qstud2")
		local q2 = cm.L.question(cm.content, cm.pending_question["qstud2"].id)
		cm.progress("qstud2").tier = 1
		env.srv.sounds = {}
		env.submit("qstud2", "crystalminer:quiz", { ["opt_" .. q2.answer] = "x" })
		T.eq(cm.pending_question["qstud2"], nil, "stale quiz cleared on submit")
		T.eq(env.srv.forms["qstud2"], nil, "stale quiz closed on submit")
		T.eq(#env.srv.sounds, 0, "no wrong sound for stale quiz")
	end)
end)

T.run("BUG-24: apply_lever frees players trapped by solid blocks placed in protected PAD_RESULT", function()
	with_server(function(env)
		local cm = env.cm
		local pr, pb = cm.PAD_RESULT, cm.PAD_BUILD
		local target = { x = pr.x + 2, y = pr.y, z = pr.z + 2 }
		local victim = env.connect("padvictim", target)
		env.core.set_node({ x = pb.x + 2, y = pb.y, z = pb.z + 2 }, { name = "crystalminer:red" })
		env.core.set_node({ x = pb.x + 2, y = pb.y + 1, z = pb.z + 2 }, { name = "crystalminer:red" })

		local empty, matches = cm.apply_lever(cm.LEVERS[1])
		T.eq(empty, false, "build was not empty")
		T.eq(matches, true, "translation lever matches")
		T.eq(env.core.get_node(target).name, "crystalminer:red", "block placed in PAD_RESULT")
		T.eq(env.core.is_protected(target, "padvictim"), true, "PAD_RESULT stays protected for students")

		local vp = victim:get_pos()
		T.eq(vp.y, pr.y + 1.5, "trapped player feet placed flush on top of highest placed block (y=" .. tostring(vp.y) .. ")")
		local foot_node_y = math.floor(vp.y + 0.5001)
		T.eq(env.core.get_node({ x = vp.x, y = foot_node_y, z = vp.z }).name, "air", "player feet in air after apply_lever")
		T.eq(env.core.get_node({ x = vp.x, y = foot_node_y + 1, z = vp.z }).name, "air", "player head in air after apply_lever")
	end)
end)

T.run("BUG-27: on_leaveplayer preserves unexpired AI tutor cooldown across reconnects and prunes expired entries", function()
	with_server(function(env)
		local cm = env.cm
		local lim = cm.tutor.limits
		local Tutor = cm.tutor.T
		env.connect("bob", { x = 0, y = 1, z = -44 })
		local ok1 = Tutor.try_start(lim, "bob", cm.tutor.now())
		T.eq(ok1, true, "bob initial tutor request permitted")
		Tutor.finish(lim, "bob")

		-- Disconnect 1 second later and reconnect 1 second later -> cooldown MUST still apply!
		env.srv.us_time = env.srv.us_time + 1000000
		env.disconnect("bob")
		env.srv.us_time = env.srv.us_time + 1000000
		env.connect("bob", { x = 0, y = 1, z = -44 })
		local ok2, msg2 = Tutor.try_start(lim, "bob", cm.tutor.now())
		T.eq(ok2, false, "reconnect cannot bypass unexpired tutor cooldown")
		T.ok(type(msg2) == "string" and msg2:find("ask again", 1, true) ~= nil, "cooldown wait message shown")

		-- After cooldown expires, leaving (or another player leaving) prunes expired entries so memory stays bounded.
		env.srv.us_time = env.srv.us_time + (Tutor.COOLDOWN + 5) * 1000000
		env.disconnect("bob")
		T.eq(lim.last["bob"], nil, "expired cooldown timestamp pruned on leave")
	end)
end)

T.run("R2-02: /exportdata does not resurrect /cleardata-deleted records for students with Gallery 3 discoveries", function()
	local function read_all(path)
		local f = assert(io.open(path, "r"))
		local s = f:read("*a")
		f:close()
		return s
	end

	local persisted_storage = {}
	-- 1. Single-student /cleardata alice confirm -> /exportdata must not resurrect assess:alice.
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("alice", { x = 22, y = 1, z = 0 })
		T.eq(cm.answer_clue("alice", "copper", 2), true, "alice solved copper clue")
		T.ok(env.srv.storage_data["assess:alice"] ~= nil, "assess:alice persisted on clue discovery")
		env.disconnect("alice")

		local ok_clr = env.srv.commands.cleardata.func("teacher1", "alice confirm")
		T.eq(ok_clr, true, "/cleardata alice confirm succeeded")
		T.eq(env.srv.storage_data["assess:alice"], nil, "assess:alice deleted")
		T.eq(cm.all_records()["alice"], nil, "all_records[alice] is nil after /cleardata")

		local _, fnames = cm.export(env.world_dir, "r2_02_single")
		local dcsv = read_all(env.world_dir .. "/" .. fnames.discoveries)
		T.eq(env.srv.storage_data["assess:alice"], nil, "/exportdata must not resurrect assess:alice in mod_storage")
		T.eq(cm.all_records()["alice"], nil, "/exportdata must not resurrect all_records[alice]")
		T.eq(dcsv, "participant,discovery\n", "discoveries CSV omits cleared student alice")

		for k, v in pairs(env.srv.storage_data) do persisted_storage[k] = v end
	end, { settings_bool = { ["crystalminer.pretest"] = false } })

	-- 2. Across server restart (and even if alice rejoins without recording anything new), tombstone persists.
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("alice", { x = 0, y = 1, z = -44 })
		env.flush_after()
		local _, fnames = cm.export(env.world_dir, "r2_02_restart")
		local dcsv = read_all(env.world_dir .. "/" .. fnames.discoveries)
		T.eq(env.srv.storage_data["assess:alice"], nil, "persisted tombstone survives restart and passive reconnect")
		T.eq(dcsv, "participant,discovery\n", "discoveries CSV still omits cleared alice after restart")

		-- 3. Explicitly recording a new clue discovery clears the tombstone and allows export again.
		T.eq(cm.answer_clue("alice", "iron", 1), true, "alice solves new iron clue")
		local new_pid = cm.record("alice").id
		local _, fnames2 = cm.export(env.world_dir, "r2_02_reoptin")
		local dcsv2 = read_all(env.world_dir .. "/" .. fnames2.discoveries)
		T.ok(env.srv.storage_data["assess:alice"] ~= nil, "new clue re-creates assess:alice")
		T.ok(dcsv2:find(new_pid .. ",iron\n", 1, true) ~= nil, "new discovery exports cleanly after re-opt-in")
	end, { storage = persisted_storage, settings_bool = { ["crystalminer.pretest"] = false } })

	-- 4. Full-class /cleardata confirm also prevents resurrection (including legacy discovery-only players).
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("bob", { x = 22, y = 1, z = 0 })
		T.eq(cm.answer_clue("bob", "copper", 2), true, "bob solved copper clue")
		env.disconnect("bob")

		local ok_all = env.srv.commands.cleardata.func("teacher1", "confirm")
		T.eq(ok_all, true, "/cleardata confirm succeeded")
		local _, fnames = cm.export(env.world_dir, "r2_02_all")
		local dcsv = read_all(env.world_dir .. "/" .. fnames.discoveries)
		T.eq(env.srv.storage_data["assess:bob"], nil, "global /cleardata prevents bob resurrection")
		T.eq(env.srv.storage_data["assess:legacy_carol"], nil, "global /cleardata prevents legacy_carol resurrection")
		T.eq(dcsv, "participant,discovery\n", "discoveries CSV empty after global /cleardata confirm")
	end, {
		storage = {
			["progress:legacy_carol"] = 'return {["tier"]=0,["answered"]={},["challenge"]=1,["discoveries"]={["diamond"]=true}}',
			["progress_index"] = 'return {["legacy_carol"]=true}',
		},
		settings_bool = { ["crystalminer.pretest"] = false },
	})
end)

T.run("R2-03: double placement before crystalminer:predict_count reverts second block and keeps symmetry intact", function()
	with_server(function(env)
		local cm = env.cm
		local sc = cm.live_by_id("square_court")
		local r = sc.region
		local alice = env.connect("alice", { x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 2 })
		cm.progress("alice").tier = 2
		cm.save_progress("alice")

		local function count_node(nodename)
			local n = 0
			for x = r.min[1], r.min[1] + r.size[1] - 1 do
				for y = r.min[2], r.min[2] + r.size[2] - 1 do
					for z = r.min[3], r.min[3] + r.size[3] - 1 do
						if env.core.get_node({ x = x, y = y, z = z }).name == nodename then n = n + 1 end
					end
				end
			end
			return n
		end

		local sp1 = { x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 4 }
		local sp2 = { x = r.min[1] + 3, y = r.min[2], z = r.min[3] + 6 }
		env.place(alice, sp1, "crystalminer:red")
		T.ok(env.srv.forms["alice"] and env.srv.forms["alice"].name == "crystalminer:predict_count",
			"first placement opened crystalminer:predict_count")

		-- Second placement arrives before client receives/submits predict_count.
		env.srv.forms["alice"] = nil
		env.place(alice, sp2, "crystalminer:blue")
		T.eq(env.core.get_node(sp2).name, "air", "extra placement reverted to air while prediction pending")
		T.eq(env.core.get_node(sp1).name, "crystalminer:red", "original seed preserved")
		T.ok(env.srv.forms["alice"] and env.srv.forms["alice"].name == "crystalminer:predict_count",
			"predict_count re-shown on extra placement")

		env.submit("alice", "crystalminer:predict_count", { n_8 = "8" })
		T.eq(count_node("crystalminer:red"), 8, "original seed copied to all 8 symmetry images")
		T.eq(count_node("crystalminer:blue"), 0, "no stranded asymmetric blue block")
		local _, det = cm.analyse(sc)
		T.eq(det and det.symbol, "4/mmm", "single-layer 4mm orbit has full 4/mmm point symmetry (no asymmetric drop to 1/m)")

		-- Disconnect case after double-click leaves zero orphan blocks.
		local mp = cm.live_by_id("mirror_plaza")
		local mr = mp.region
		local mp1 = { x = mr.min[1] + 2, y = mr.min[2], z = mr.min[3] + 4 }
		local mp2 = { x = mr.min[1] + 3, y = mr.min[2], z = mr.min[3] + 5 }
		env.place(alice, mp1, "crystalminer:green")
		env.place(alice, mp2, "crystalminer:yellow")
		env.disconnect("alice")
		T.eq(env.core.get_node(mp1).name, "air", "disconnect removes original pending seed")
		T.eq(env.core.get_node(mp2).name, "air", "reverted second block remains air on disconnect")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-04: /cleardata closes active crystalminer:test formspec and defensive close clears orphaned clicks", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("alice", { x = 0, y = 1, z = -44 })
		env.connect("bob", { x = 0, y = 1, z = -44 })

		-- 1. Single-student /cleardata while alice is on Q1 of /pretest.
		T.eq(env.srv.commands.pretest.func("alice", ""), true, "alice started /pretest")
		env.submit("alice", "crystalminer:test", { start = "Start" })
		T.eq(cm.window_open("alice"), "crystalminer:test", "crystalminer:test open before /cleardata")

		local ok_c = env.srv.commands.cleardata.func("teacher1", "alice confirm")
		T.eq(ok_c, true, "/cleardata alice confirm succeeded")
		T.eq(env.srv.forms["alice"], nil, "/cleardata closed alice crystalminer:test formspec")
		T.eq(cm.window_open("alice"), nil, "window_open cleared so protected dialog no longer blocks commands")

		local ok_map = env.srv.commands.map.func("alice", "")
		T.eq(ok_map, true, "/map works immediately after /cleardata")
		env.core.close_formspec("alice", "")
		local ok_books = env.srv.commands.books.func("alice", "")
		T.eq(ok_books, true, "/books works immediately after /cleardata")
		env.core.close_formspec("alice", "")

		-- 2. Full-class /cleardata confirm closes active crystalminer:test for all online students.
		T.eq(env.srv.commands.pretest.func("bob", ""), true, "bob started /pretest")
		env.submit("bob", "crystalminer:test", { start = "Start" })
		T.eq(cm.window_open("bob"), "crystalminer:test", "bob test open before global /cleardata")
		T.eq(env.srv.commands.cleardata.func("teacher1", "confirm"), true, "global /cleardata confirm succeeded")
		T.eq(env.srv.forms["bob"], nil, "global /cleardata closed bob crystalminer:test")
		T.eq(cm.window_open("bob"), nil, "bob window_open cleared")

		-- 3. Defensive close: non-quit fields arriving for crystalminer:test when st == nil close the dialog.
		env.core.show_formspec("alice", "crystalminer:test", "size[4,4]")
		T.eq(cm.window_open("alice"), "crystalminer:test", "simulated orphaned crystalminer:test")
		env.submit("alice", "crystalminer:test", { opt_0 = "1" })
		T.eq(env.srv.forms["alice"], nil, "stale non-quit click closed orphaned crystalminer:test")
		T.eq(env.cm.window_open("alice"), nil, "stale non-quit click cleared window_open")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-05: /showcase clears pre-existing region blocks and resets /byhand and in-flight /step modes", function()
	with_server(function(env)
		local cm = env.cm
		local mp = cm.live_by_id("mirror_plaza")
		local r = mp.region
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		local s1 = env.connect("stud1", { x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 2 })
		local s2 = env.connect("stud2", { x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 4 })
		cm.progress("stud1").tier = 1
		cm.progress("stud2").tier = 1
		env.srv.commands.predict.func("stud1", "off")
		env.srv.commands.predict.func("stud2", "off")

		-- Seed an uncopied asymmetric block via /byhand and an in-flight /step job in mirror_plaza.
		local stray = { x = r.min[1] + 1, y = r.min[2] + 4, z = r.min[3] + 1 }
		env.srv.commands.byhand.func("stud1", "")
		env.place(s1, stray, "crystalminer:cyan")
		T.ok(cm.byhand["stud1"] and cm.byhand["stud1"].seed ~= nil, "stud1 /byhand active before /showcase")

		local step_seed = { x = r.min[1] + 2, y = r.min[2] + 5, z = r.min[3] + 2 }
		local step_img = { x = r.min[1] + 22, y = r.min[2] + 5, z = r.min[3] + 2 }
		env.srv.commands.step.func("stud2", "on")
		env.place(s2, step_seed, "crystalminer:pink")
		T.eq(env.core.get_node(step_img).name, "air", "/step copy pending before /showcase")

		local ok_sc = env.srv.commands.showcase.func("teacher1", "mirror_plaza")
		T.eq(ok_sc, true, "/showcase mirror_plaza succeeded")
		T.eq(env.core.get_node(stray).name, "air", "pre-existing stray block cleared before stamping showcase")
		T.eq(cm.byhand["stud1"], nil, "/showcase ended active /byhand session in region")

		env.flush_after()
		env.srv.commands.step.func("stud2", "off")
		T.eq(env.core.get_node(step_img).name, "air", "cancelled /step job did not stamp over showcase")

		local _, det = cm.analyse(mp)
		T.eq(det and det.symbol, "m", "Mirror Plaza showcase has exact symmetry m (not 1)")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-08: guided tour Stop 6 (crystal_museum) stays active inside Gallery 3 and ends when leaving it", function()
	with_server(function(env)
		local cm = env.cm
		local function start_stop6(name)
			local pl = env.connect(name, { x = 0, y = 1, z = -44 })
			env.srv.commands.tour.func(name, "")
			for _ = 1, 5 do env.srv.commands.tour.func(name, "next") end
			T.ok(cm.tour_state[name] ~= nil and cm.tour_state[name].i == 6, name .. " reached tour Stop 6")
			return pl
		end

		-- 1. Staying inside Gallery 3 (including walking to all 6 clue crystals and solving one) keeps Stop 6 active.
		local g3 = start_stop6("g3_stay")
		env.tick(0.6)
		T.ok(cm.tour_state["g3_stay"] ~= nil and cm.tour_state["g3_stay"].i == 6, "Stop 6 active at Gallery 3 arrival")
		for _, ex in ipairs(cm.museum_layout) do
			g3:set_pos({ x = ex.clue.x, y = ex.clue.y, z = ex.clue.z })
			env.tick(0.6)
			T.ok(cm.tour_state["g3_stay"] ~= nil and cm.tour_state["g3_stay"].i == 6,
				"Stop 6 stays active at clue crystal " .. ex.ex.id)
		end
		local c1 = cm.museum_layout[1]
		env.core.get_meta(c1.clue):set_string("exhibit", c1.ex.id)
		env.srv.nodes["crystalminer:clue"].on_punch(c1.clue, { name = "crystalminer:clue" }, g3)
		env.submit("g3_stay", "crystalminer:clue", { ["c_" .. c1.ex.clue.answer] = "x" })
		env.tick(0.6)
		T.eq(cm.discoveries("g3_stay"), 1, "clue crystal solved during Stop 6")
		T.ok(cm.tour_state["g3_stay"] ~= nil and cm.tour_state["g3_stay"].i == 6,
			"Stop 6 remains active after solving a Gallery 3 clue crystal")

		-- 2. Walking out of Gallery 3 into Portal Hall, Gallery 2, Foyer, Campus, Exhibit Room, or Mine ends Stop 6.
		local outside_spots = {
			{ "Portal Hall", { x = 0, y = 1, z = 70 } },
			{ "Gallery 2", { x = -30, y = 1, z = 20 } },
			{ "Foyer", { x = 0, y = 1, z = -44 } },
			{ "South Park", { x = 0, y = 1, z = -90 } },
			{ "Exhibit Room 1", { x = -263, y = 1, z = -10 } },
			{ "Underground Mine", { x = 16, y = -18, z = -28 } },
		}
		for idx, spot in ipairs(outside_spots) do
			local pname = "g3_walk_" .. idx
			local pl = start_stop6(pname)
			pl:set_pos(spot[2])
			env.tick(0.6)
			T.eq(cm.tour_state[pname], nil, "walking from Gallery 3 to " .. spot[1] .. " ended Stop 6")
		end

		-- 3. Teleporting out of Gallery 3 via /spawn, /goto portal_hall, /goto park, /goto market, /goto mine, or exhibit_1 ends Stop 6.
		for idx, dest in ipairs({ "foyer", "portal_hall", "park", "market", "mine", "exhibit_1" }) do
			local pname = "g3_tp_" .. idx
			start_stop6(pname)
			T.eq(cm.teleport(pname, dest), true, "teleport from Stop 6 to " .. dest)
			T.eq(cm.tour_state[pname], nil, "teleporting from Stop 6 to " .. dest .. " ended Stop 6 synchronously")
		end

		-- 4. Pure helper checks (preserving 3-arg compatibility while 5-arg checks Gallery 3 bounds).
		local stops = cm.content.tour
		T.eq(cm.tour.should_end_on_area(stops, { i = 6 }, ""), false, "3-arg backward compatibility preserved")
		T.eq(cm.tour.should_end_on_area(stops, { i = 6 }, "", { x = 22, y = 1, z = 12 }, cm.content.museum), false,
			"5-arg inside Gallery 3 stays active")
		T.eq(cm.tour.should_end_on_area(stops, { i = 6 }, "", { x = 0, y = 1, z = 70 }, cm.content.museum), true,
			"5-arg in Portal Hall ends Stop 6")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-10: teleport(name, 'symmetry_gate') synchronously updates current_area and fires cm.on_area", function()
	with_server(function(env)
		local cm = env.cm
		-- 1. Direct teleport to symmetry_gate sets current_area immediately and triggers guide_window on_area.
		env.connect("g1_fast", { x = 0, y = 1, z = -44 })
		cm.progress("g1_fast").tier = 1
		T.eq(cm.teleport("g1_fast", "symmetry_gate"), true, "teleport to symmetry_gate succeeded")
		T.eq(cm.current_area["g1_fast"], "symmetry_gate", "current_area updated synchronously without waiting for globalstep")
		T.eq((cm.progress("g1_fast").guided or {}).symmetry_gate, true, "on_area marked symmetry_gate guided synchronously")
		-- Immediate /quiz (<0.5s) opens a Gate review quiz using the freshly updated current_area.
		T.eq(cm.show_quiz("g1_fast"), true, "immediate /quiz opens Gate review quiz")

		-- 2. Manual teleport to symmetry_gate while on /tour Stop 2 ends /tour synchronously.
		env.connect("g1_tour", { x = 0, y = 1, z = -44 })
		env.srv.commands.tour.func("g1_tour", "")
		T.eq(cm.current_area["g1_tour"], "symmetry_gate", "/tour stop 1 updated current_area synchronously")
		env.srv.commands.tour.func("g1_tour", "next") -- stop 2: tryit_pad
		T.ok(cm.tour_state["g1_tour"] ~= nil and cm.tour_state["g1_tour"].i == 2, "at tour stop 2")
		cm.teleport("g1_tour", "symmetry_gate")
		T.eq(cm.tour_state["g1_tour"], nil, "manual teleport to symmetry_gate ended stop 2 tour synchronously")

		-- 3. Warping from mirror_plaza to symmetry_gate flushes pending /step copies synchronously.
		local mp = cm.live_by_id("mirror_plaza").region
		local st = env.connect("g1_step", { x = mp.min[1] + 4, y = mp.min[2], z = mp.min[3] + 4 })
		cm.progress("g1_step").tier = 1
		env.srv.commands.predict.func("g1_step", "off")
		env.srv.commands.step.func("g1_step", "on")
		local seed = { x = mp.min[1] + 2, y = mp.min[2], z = mp.min[3] + 4 }
		local img = { x = mp.min[1] + 22, y = mp.min[2], z = mp.min[3] + 4 }
		env.place(st, seed, "crystalminer:red")
		T.eq(env.core.get_node(img).name, "air", "/step holds copy before teleport")
		cm.teleport("g1_step", "symmetry_gate")
		T.eq(env.core.get_node(img).name, "crystalminer:red", "teleport to symmetry_gate flushed pending /step copy")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-16: offline /settier evicts progress_cache and on_levelled leaves no records entry for offline targets", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)

		-- 1. Offline student with no assessment record: raising tier via /settier must evict progress_cache and not populate records.
		env.connect("off_stud", { x = 0, y = 1, z = -44 })
		cm.save_progress("off_stud")
		env.disconnect("off_stud")

		local ok1 = env.srv.commands.settier.func("teacher1", "4 off_stud")
		T.eq(ok1, true, "offline /settier 4 off_stud succeeded")
		T.eq(cm.all_records()["off_stud"], nil, "offline on_levelled must not allocate an in-memory records[who] entry")

		-- Black-box check that progress_cache["off_stud"] was evicted:
		env.srv.storage_data["progress:off_stud"] = 'return {["tier"]=2,["answered"]={},["challenge"]=1}'
		T.eq(cm.progress("off_stud").tier, 2, "offline /settier evicted progress_cache[off_stud]")

		-- 2. Offline student who completed pre-test: /settier 4 must not retain records[who] or schedule offline post-test.
		env.connect("off_pre", { x = 0, y = 1, z = -44 })
		cm.offer_test("off_pre", "pre", "full")
		env.submit("off_pre", "crystalminer:test", { start = "Start" })
		for _, it in ipairs(cm.content.assessment.items) do
			env.submit("off_pre", "crystalminer:test", { ["opt_" .. it.answer] = "x" })
		end
		cm.save_progress("off_pre")
		env.disconnect("off_pre")

		local ok2 = env.srv.commands.settier.func("teacher1", "4 off_pre")
		T.eq(ok2, true, "offline /settier 4 off_pre succeeded")
		T.eq(cm.posttest_state.scheduled["off_pre"], nil, "offline on_levelled does not schedule post-test for offline player")

		-- Black-box check that records["off_pre"] was not retained in memory:
		env.srv.storage_data["assess:off_pre"] = 'return {["id"]="deadbeef",["pre"]={},["post"]={},["pre_intro"]={},["post_intro"]={},["predictions"]={}}'
		local rec_after = cm.all_records()["off_pre"]
		T.eq(rec_after and rec_after.id, "deadbeef", "offline on_levelled did not retain stale records[off_pre] in memory")
	end)
end)

T.run("R3-01: /cleardata preserves online Tier-0 offered flag so guides never deadlock, and offer_test('pre') marks offered", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)
		env.connect("alice", { x = 0, y = 1, z = -44 })
		-- Simulate pre-test already offered during join.
		cm.offer_test("alice", "pre", "full")
		T.eq(cm.pretest_due("alice"), false, "offer_test('pre') marks offered so pretest_due becomes false")
		env.submit("alice", "crystalminer:test", { later = "Not now" })
		T.eq(cm.pretest_due("alice"), false, "after dismissing pretest, pretest_due stays false")

		-- Single-player /cleardata on online Tier-0 learner must not re-deadlock pretest_due.
		env.srv.commands.cleardata.func("teacher1", "alice confirm")
		T.eq(cm.pretest_due("alice"), false, "single /cleardata keeps online learner pretest_due=false")

		-- Global /cleardata confirm must likewise keep online learners unblocked.
		env.srv.commands.cleardata.func("teacher1", "confirm")
		T.eq(cm.pretest_due("alice"), false, "global /cleardata keeps online learner pretest_due=false")
	end)
end)

T.run("R3-02: /step -> /byhand flushes pending step timers and monotonic sequence stops reconnect HUD deletion", function()
	with_server(function(env)
		local cm = env.cm
		local live = cm.live_by_id("mirror_plaza")
		local r = live.region
		local p = { x = r.min[1] + 2, y = r.min[2], z = r.min[3] + 2 }
		env.connect("alice", { x = p.x, y = p.y + 1, z = p.z }, true)
		env.srv.commands.step.func("alice", "on")

		-- Place a block in Mirror Plaza under /step on, queueing timed step callbacks + 2.5s HUD cleanup.
		local seed_node = { name = "crystalminer:block_red" }
		env.srv.nodes[p.x .. "," .. p.y .. "," .. p.z] = { name = seed_node.name, param2 = 0 }
		for _, fn in ipairs(cm.on_place) do fn("alice", p, seed_node) end

		-- Switch to /byhand before step timers fire.
		local ok_bh = env.srv.commands.byhand.func("alice", "")
		T.eq(ok_bh, true, "/byhand started cleanly")
		local pl = env.srv.players["alice"]
		local bh_hud_id
		for id, def in pairs(pl._huds) do
			if type(def.text) == "string" and def.text:find("By hand", 1, true) then bh_hud_id = id end
		end
		T.ok(bh_hud_id ~= nil, "/byhand HUD created")

		-- Drain all queued core.after timers (step copies + 2.5s cleanup).
		env.flush_after(100)
		T.ok(pl._huds[bh_hud_id] ~= nil, "stale /step cleanup timer did not delete active /byhand HUD")
		T.ok(pl._huds[bh_hud_id].text:find("By hand", 1, true) ~= nil, "stale /step tick did not overwrite /byhand HUD text")

		-- Reconnect sequence collision test: leave while a /step timer is queued, reconnect, start new /step.
		env.srv.commands.byhand.func("alice", "off")
		env.srv.commands.step.func("alice", "on")
		local p2 = { x = r.min[1] + 3, y = r.min[2], z = r.min[3] + 2 }
		env.srv.nodes[p2.x .. "," .. p2.y .. "," .. p2.z] = { name = seed_node.name, param2 = 0 }
		for _, fn in ipairs(cm.on_place) do fn("alice", p2, seed_node) end
		local stale_after = {}
		while #env.srv.after_queue > 0 do
			stale_after[#stale_after + 1] = table.remove(env.srv.after_queue, 1)
		end

		env.disconnect("alice")
		env.connect("alice", { x = p2.x, y = p2.y + 1, z = p2.z }, true)
		env.srv.commands.step.func("alice", "on")
		local p3 = { x = r.min[1] + 4, y = r.min[2], z = r.min[3] + 2 }
		env.srv.nodes[p3.x .. "," .. p3.y .. "," .. p3.z] = { name = seed_node.name, param2 = 0 }
		for _, fn in ipairs(cm.on_place) do fn("alice", p3, seed_node) end
		local pl_new = env.srv.players["alice"]
		local new_hud_id
		for id, def in pairs(pl_new._huds) do
			if type(def.text) == "string" and def.text:find("Copy 0 of", 1, true) then new_hud_id = id end
		end
		T.ok(new_hud_id ~= nil, "post-reconnect /step HUD created")
		-- Fire the pre-disconnect timers now: monotonic sequence must keep the new session's HUD intact.
		for _, job in ipairs(stale_after) do job.fn(unpack(job.args or {}, 1, job.n or #(job.args or {}))) end
		T.ok(pl_new._huds[new_hud_id] ~= nil, "pre-disconnect /step cleanup timer did not delete post-reconnect HUD")
	end)
end)

T.run("R3-03: delayed auto-posttest cancels when /settier downgrades learner below trigger tier", function()
	local M = require("learning")
	local A = require("assess")
	local content = require("content")
	local items = content.assessment.items
	local rec = A.new("demo")
	for _, it in ipairs(items) do rec.pre[it.id] = { choice = it.answer, correct = true, t = 1 } end
	local st = M.new_posttest_state()
	st.scheduled["alice"] = "post"
	local action = M.step_posttest_offer(st, "alice", "post", "full", rec, items, {
		online = true, enabled = true, testing = false, window_open = false, tier = 1, max_tier = 4,
	})
	T.eq(action, "cancel", "downgraded Tier-1 learner cancels scheduled full post-test")
	T.eq(st.scheduled["alice"], nil, "scheduled state cleared on cancel")
	T.eq(st.offered["alice"], nil, "offered not marked when cancelled")
end)

T.run("R3-05: invalid /goto preserves active stereogram HUD and go_* inventory fields respect protected forms", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("alice", { x = 0, y = 1, z = -44 }, true)
		env.srv.commands.settier.func("alice", "1 alice")
		local ok_go = cm.teleport("alice", "mirror_plaza")
		T.eq(ok_go, true, "teleported to mirror_plaza")
		local pl = env.srv.players["alice"]
		local function has_stereo()
			for _, def in pairs(pl._huds) do
				if type(def.text) == "string" and def.text:find("crystalminer_st_", 1, true) then return true end
			end
			return false
		end
		T.eq(has_stereo(), true, "stereogram HUD visible in mirror_plaza")
		local bad_ok = cm.teleport("alice", "does_not_exist_anywhere")
		T.eq(bad_ok, false, "unknown teleport destination fails")
		T.eq(has_stereo(), true, "failed teleport preserves active stereogram HUD")

		-- Protected form blocks inventory go_* teleport packets.
		cm.note_window("alice", "crystalminer:quiz", "quiz_fs")
		local before_pos = pl:get_pos()
		env.submit("alice", "", { go_foyer = "1" })
		T.eq(pl:get_pos().x, before_pos.x, "inventory go_foyer blocked while crystalminer:quiz is active")
		T.eq(cm.window_open("alice"), "crystalminer:quiz", "protected form remains active")
		cm.note_window_closed("alice", "crystalminer:quiz")
	end)
end)

T.run("R3-06 & R3-07: hologram_logic.thin terminates when atoms > cap and /tour checks teleport failure & clears locked stereogram", function()
	local HL = loadfile("mods/crystalminer/hologram_logic.lua")(require("elements"), require("gallery2_layout"))
	local pts = {}
	for i = 1, 10 do pts[i] = { x = i, y = 0, z = 0, kind = "atoms", element = "C" } end
	local thinned = HL.thin(pts, 3)
	T.eq(#thinned, 10, "HL.thin terminates cleanly without infinite loop when atoms > cap")

	with_server(function(env)
		local cm = env.cm
		env.connect("bob", { x = 0, y = 1, z = -44 })
		-- Force cm.teleport to fail (as when world_ready == false) and ensure /tour rolls back state.
		local orig_tp = cm.teleport
		cm.teleport = function() return false, "The museum is still building." end
		local ok_fail, err_fail = env.srv.commands.tour.func("bob", "")
		cm.teleport = orig_tp
		T.eq(ok_fail, false, "/tour fails cleanly when teleport fails")
		T.ok(type(err_fail) == "string" and err_fail:find("building", 1, true) ~= nil, "returns teleport error")
		T.eq(cm.tour_state["bob"], nil, "failed /tour leaves no dangling tour_state")

		-- Start tour, advance to Stop 3 (Mirror Plaza, locked for Tier-0 outside tour), then /tour end.
		T.eq(env.srv.commands.tour.func("bob", ""), true, "/tour start succeeds")
		env.srv.commands.tour.func("bob", "next")
		env.srv.commands.tour.func("bob", "next")
		local pl = env.srv.players["bob"]
		local function has_stereo()
			for _, def in pairs(pl._huds) do
				if type(def.text) == "string" and def.text:find("crystalminer_st_", 1, true) then return true end
			end
			return false
		end
		T.eq(has_stereo(), true, "Tier-0 visitor sees stereogram during Stop 3 of /tour")
		env.srv.commands.tour.func("bob", "end")
		T.eq(has_stereo(), false, "/tour end immediately clears stereogram for locked Tier-0 visitor")
	end)
end)

T.run("Stage2 core: free_trapped_players AABB + ceiling clearance, command normalization, rate-limited hints, guide queue & tour guard, HUD plates, hologram cache, Mystery Lab /whatsymmetry guard, concise /guide & /regions, and Gallery 3 ion-colour hints", function()
	with_server(function(env)
		local cm = env.cm
		local teacher = env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)

		-- 1. free_trapped_players checks full [pos.x+/-0.3, pos.y..pos.y+1.7, pos.z+/-0.3] and places feet at y - 0.5 without ceiling jam.
		local edge_p = env.connect("edgep", { x = 10.35, y = 0.5, z = 10 }) -- overlaps x=11!
		env.core.set_node({ x = 11, y = 1, z = 10 }, { name = "crystalminer:red" })
		env.core.set_node({ x = 11, y = 4, z = 10 }, { name = "crystalminer:slate" }) -- ceiling at y=4 ([3.5, 4.5])
		cm.free_trapped_players({ ["11,1,10"] = true })
		T.eq(edge_p:get_pos().y, 1.5, "AABB edge overlap detected and feet placed at y=2-0.5=1.5 (head at 3.2 < ceiling 3.5)")

		-- 2. Command case/trim normalization & invalid-token rejection (/predict, /tour, /hint, /settier).
		local alice = env.connect("alice", { x = 0, y = 1, z = -44 })
		T.eq(env.srv.commands.predict.func("alice", " OFF "), true, "/predict ' OFF ' succeeds")
		T.eq(env.srv.commands.predict.func("alice", "bogus"), false, "/predict bogus rejected")
		T.eq(env.srv.commands.predict.func("alice", " ON "), true, "/predict ' ON ' succeeds")
		T.eq(env.srv.commands.hint.func("alice", " OFF "), true, "/hint ' OFF ' succeeds")
		T.eq(env.srv.commands.hint.func("alice", " ON "), true, "/hint ' ON ' succeeds")
		T.eq(env.srv.commands.tour.func("alice", " START "), true, "/tour ' START ' succeeds")
		T.eq(env.srv.commands.tour.func("alice", " END "), true, "/tour ' END ' succeeds")
		T.eq(env.srv.commands.settier.func("teacher1", "  4  alice "), true, "/settier with whitespace trims cleanly and preserves name")
		T.eq(cm.progress("alice").tier, 4, "alice promoted to tier 4")

		-- 3. Rate-limited hints on border/museum protection violations and air-place misses.
		local mp = cm.live_by_id("mirror_plaza")
		env.srv.chats["alice"] = {}
		env.core.record_protection_violation({ x = mp.region.min[1] - 1, y = 0, z = mp.region.min[3] }, "alice")
		T.eq(#env.srv.chats["alice"], 1, "border click sends helpful hint")
		T.ok(env.srv.chats["alice"][1]:find("border", 1, true) ~= nil, "hint mentions region border")
		-- Immediate repeat within 3s is rate-limited.
		env.core.record_protection_violation({ x = 0, y = 0, z = -44 }, "alice")
		T.eq(#env.srv.chats["alice"], 1, "second violation within 3s rate-limited")
		env.srv.us_time = env.srv.us_time + 4000000
		env.core.record_protection_violation({ x = 0, y = 0, z = -44 }, "alice")
		T.eq(#env.srv.chats["alice"], 2, "violation after 3s sends museum hint")
		T.ok(env.srv.chats["alice"][2]:find("Museum", 1, true) ~= nil, "hint mentions museum protection")

		-- 4. guide_window: tour counts as busy, stale queued guides discarded when player leaves, footer deduplicated, image centered.
		env.srv.commands.tour.func("alice", "")
		T.eq(cm.guide_busy("alice"), true, "guide_busy returns true during active /tour")
		env.srv.commands.tour.func("alice", "end")
		cm.progress("alice").guided = { mirror_plaza = true }
		cm.guide_enqueue("alice", "mirror_plaza", 0)
		local shown_calls = 0
		local picked, why = cm.guide_flush("alice", "", 100, function() shown_calls = shown_calls + 1 end)
		T.eq(picked, nil, "guide_flush returns nil when player already left queued area")
		T.eq(why, "left", "guide_flush reason is 'left'")
		T.eq(shown_calls, 0, "stale queued guide not shown")
		T.eq(cm.progress("alice").guided.mirror_plaza, nil, "discarded guide unmarked so next arrival shows it")
		local gfs = cm.guide_formspec("mirror_plaza")
		T.ok(gfs:find("image[0.50,2.58;5.60,5.60;", 1, true) ~= nil, "guide left diagram vertically centered at y=2.58")
		T.ok(gfs:find("/step", 1, true) ~= nil and gfs:find("Type <b>/explain</b> to see this again", 1, true) == nil,
			"duplicate /explain footer replaced with /step & /quiz tip")

		-- 5. Stereogram offset.y=-86 + hud_bg backing plates on stereogram & next_hint.
		cm.teleport("alice", "mirror_plaza")
		local st_img_y, st_bg_found = nil, false
		for _, h in pairs(alice._huds) do
			if type(h.text) == "string" and h.text:find("crystalminer_st_", 1, true) then st_img_y = h.offset and h.offset.y end
			if h.text == "crystalminer_hud_bg.png" and h.z_index == 49 then st_bg_found = true end
		end
		T.eq(st_img_y, -86, "stereogram image moved up to offset.y=-86 clear of 2-line caption")
		T.eq(st_bg_found, true, "stereogram caption has crystalminer_hud_bg.png backing plate")
		cm.update_hint("alice")
		local hint_bg_found = false
		for _, h in pairs(alice._huds) do
			if h.text == "crystalminer_hud_bg.png" and h.z_index == 19 then hint_bg_found = true end
		end
		T.eq(hint_bg_found, true, "next_hint has crystalminer_hud_bg.png backing plate")

		-- 6. Mystery Lab /whatsymmetry withholds symbol before mystery_lab.4.0 is solved, and unlocks afterward!
		local ml = cm.live_by_id("mystery_lab")
		local r = ml.region
		alice:set_pos({ x = r.min[1] + 5, y = r.min[2], z = r.min[3] + 5 })
		env.srv.commands.predict.func("alice", "off")
		local ml_seed = { x = r.min[1] + 10 + 3, y = r.min[2] + 10 + 2, z = r.min[3] + 10 + 1 }
		env.place(alice, ml_seed, "crystalminer:red")
		env.srv.chats["alice"] = {}
		env.srv.commands.whatsymmetry.func("alice", "")
		local ml_chat = table.concat(env.srv.chats["alice"] or {}, "\n")
		T.eq(ml_chat:find("4" .. "/m", 1, true), nil, "unsolved Mystery Lab /whatsymmetry leaks ZERO 4/m")
		T.eq(ml_chat:find("m-3m", 1, true), nil, "unsolved Mystery Lab /whatsymmetry leaks ZERO false holohedry")
		T.ok(ml_chat:find("/quiz", 1, true) ~= nil, "unsolved Mystery Lab /whatsymmetry prompts /quiz")
		-- Solve mystery_lab.4.0 -> /whatsymmetry unlocks!
		cm.progress("alice").answered["mystery_lab.4.0"] = true
		env.srv.chats["alice"] = {}
		env.srv.commands.whatsymmetry.func("alice", "")
		local ml_solved = table.concat(env.srv.chats["alice"] or {}, "\n")
		T.ok(ml_solved:find("4" .. "/m", 1, true) ~= nil, "solved Mystery Lab unlocks full /whatsymmetry verification")

		-- 7. Concise /guide and /regions (<= 8 chat lines each, pointing to /support and /map).
		env.srv.chats["alice"] = {}
		env.srv.commands.guide.func("alice", "")
		T.ok(#env.srv.chats["alice"] <= 8, "/guide stays concise (<= 8 lines, got " .. #env.srv.chats["alice"] .. ")")
		local g_txt = table.concat(env.srv.chats["alice"], "\n")
		T.ok(g_txt:find("/support", 1, true) ~= nil and g_txt:find("/map", 1, true) ~= nil, "/guide points to /support and /map")

		env.srv.chats["alice"] = {}
		env.srv.commands.regions.func("alice", "")
		T.ok(#env.srv.chats["alice"] <= 8, "/regions stays concise (<= 8 lines, got " .. #env.srv.chats["alice"] .. ")")
		T.ok(table.concat(env.srv.chats["alice"], "\n"):find("/map", 1, true) ~= nil, "/regions points to /map")

		-- 8. Gallery 3 wrong clue guess shows target ion-colour hint; Try-it Pad & /predict play sounds.
		local rs = cm.museum_layout[3] -- rocksalt
		env.core.get_meta(rs.clue):set_string("exhibit", "rocksalt")
		env.srv.nodes["crystalminer:clue"].on_punch(rs.clue, { name = "crystalminer:clue" }, alice)
		env.submit("alice", "crystalminer:clue", { c_0 = "x" }) -- wrong answer
		T.ok(env.srv.forms["alice"] and env.srv.forms["alice"].fs:find("purple sodium", 1, true) ~= nil
			and env.srv.forms["alice"].fs:find("green chloride", 1, true) ~= nil,
			"Gallery 3 rocksalt wrong clue shows purple Na / green Cl hint")

		-- Try-it Pad lever prediction plays sound.
		local pb = cm.PAD_BUILD
		env.core.set_node({ x = pb.x + 2, y = pb.y, z = pb.z + 2 }, { name = "crystalminer:red" })
		env.srv.nodes["crystalminer:lever_T"].on_punch({ x = 0, y = 0, z = 0 }, { name = "crystalminer:lever_T" }, alice)
		local snd_before_pad = #env.srv.sounds
		env.submit("alice", "crystalminer:predict", { yes = "x" })
		T.ok(#env.srv.sounds > snd_before_pad and env.srv.sounds[#env.srv.sounds].spec == "crystalminer_right",
			"Try-it Pad correct prediction plays crystalminer_right")

		-- /predict count prediction plays sound.
		env.srv.commands.predict.func("alice", "on")
		cm.progress("alice").predicted = {}
		local mpr = mp.region
		env.place(alice, { x = mpr.min[1] + 2, y = mpr.min[2], z = mpr.min[3] + 2 }, "crystalminer:red")
		local snd_before_pred = #env.srv.sounds
		env.submit("alice", "crystalminer:predict_count", { n_2 = "2" })
		T.ok(#env.srv.sounds > snd_before_pred and env.srv.sounds[#env.srv.sounds].spec == "crystalminer_right",
			"correct /predict plays crystalminer_right")

		-- 9. Hologram points cache reuses cached points across multiple viewers and invalidates on exhibit_changed.
		local orig_points = cm.hologram_logic.points
		local points_calls = 0
		cm.hologram_logic.points = function(...)
			points_calls = points_calls + 1
			return orig_points(...)
		end
		cm.exhibit_dynamic_records[1].record = cm.exhibit_data[1]
		local g2_a = env.connect("g2_a", { x = -38, y = 1, z = 28 })
		local g2_b = env.connect("g2_b", { x = -38, y = 1, z = 28 })
		cm.hologram_step_player(g2_a)
		local calls_after_a = points_calls
		cm.hologram_step_player(g2_b)
		T.eq(points_calls, calls_after_a, "second viewer in Gallery 2 hits cached logic.points (0 extra calls)")
		cm.exhibit_changed[#cm.exhibit_changed](1, cm.exhibit_data[2])
		cm.exhibit_dynamic_records[1].record = cm.exhibit_data[2]
		cm.hologram_step_player(g2_a)
		T.ok(points_calls > calls_after_a, "exhibit_changed invalidated hologram points cache cleanly")
		cm.hologram_logic.points = orig_points
		T.ok(teacher ~= nil)
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-213 #1, #4, #5, #7: show_title HUD seq, place_in_air rescue, join_seq reconnect, /settier & /tour end cleanup", function()
	with_server(function(env)
		local cm = env.cm
		env.connect("teacher1", { x = 0, y = 1, z = -44 }, true)

		-- 1. show_title removes previous active title (no stacking) and guards 3.5s timer across fast reconnects!
		local p1 = env.connect("reconn", { x = 0, y = 1, z = -44 })
		env.flush_after(20)
		cm.show_title(p1, "First Title", "Sub 1")
		cm.show_title(p1, "Second Title", "Sub 2")
		local title_cnt = 0
		for _, h in pairs(p1._huds) do
			if type(h.text) == "string" and (h.text:find("First Title", 1, true) or h.text:find("Second Title", 1, true)) then
				title_cnt = title_cnt + 1
			end
		end
		T.eq(title_cnt, 1, "rapid show_title replaces prior title instead of stacking")
		-- Save pending 3.5s timers, disconnect, and reconnect (fresh HUD IDs starting from 1!).
		local stale_title_timers = {}
		while #env.srv.after_queue > 0 do
			stale_title_timers[#stale_title_timers + 1] = table.remove(env.srv.after_queue, 1)
		end
		env.disconnect("reconn")
		local p2 = env.connect("reconn", { x = 0, y = 1, z = -44 })
		local perm_ids = {}
		for id in pairs(p2._huds) do perm_ids[id] = true end
		-- Fire pre-disconnect show_title timers: must NOT delete any HUD ID of the reconnected session!
		for _, job in ipairs(stale_title_timers) do
			job.fn(unpack(job.args or {}, 1, job.n or #(job.args or {})))
		end
		for id in pairs(perm_ids) do
			T.ok(p2._huds[id] ~= nil, "stale show_title timer did not delete reconnected player's permanent HUD id=" .. tostring(id))
		end

		-- 2. place_in_air calls free_trapped_players for p (even in PAD_BUILD / impossible_room where copy_to_images skips).
		local pb = cm.PAD_BUILD
		local placer = env.connect("air_placer", { x = pb.x + 2, y = pb.y, z = pb.z - 1 })
		-- Eye at (pb.x + 2, pb.y + 1.625, pb.z - 1), look_dir = (0, 0, 1) -> p = round(eye + 3*dir) = (pb.x+2, pb.y+2, pb.z+2).
		local target_p = { x = pb.x + 2, y = pb.y + 2, z = pb.z + 2 }
		local bystander = env.connect("air_victim", { x = target_p.x, y = target_p.y - 0.5, z = target_p.z })
		local stack = { get_name = function() return "crystalminer:red" end }
		cm.place_in_air(stack, placer)
		T.eq(env.core.get_node(target_p).name, "crystalminer:red", "place_in_air placed block inside PAD_BUILD")
		T.ok(bystander:get_pos().y > target_p.y, "place_in_air rescued player hovering at placed node p")

		-- 3. join_seq guards rapid reconnect against duplicate welcome/on_join and Session-1 pretest ambush.
		local join_calls = 0
		table.insert(cm.on_join, function(who)
			if who == "fastjoin" then join_calls = join_calls + 1 end
		end)
		env.srv.after_queue = {}
		env.connect("fastjoin", { x = 0, y = 1, z = -44 })
		local seq1 = cm.join_seq("fastjoin")
		T.ok(type(seq1) == "number", "join_seq assigned on join")
		env.disconnect("fastjoin")
		T.eq(cm.join_seq("fastjoin"), nil, "join_seq cleared on leave")
		env.connect("fastjoin", { x = 0, y = 1, z = -44 })
		local seq2 = cm.join_seq("fastjoin")
		T.ok(seq2 > seq1, "join_seq monotonically increased on reconnect")
		env.srv.chats["fastjoin"] = {}
		env.flush_after(20)
		T.eq(join_calls, 1, "rapid reconnect fired on_join exactly ONCE (no duplicate)")
		local welcome_headers = 0
		for _, line in ipairs(env.srv.chats["fastjoin"] or {}) do
			if line == "crystalminer" then welcome_headers = welcome_headers + 1 end
		end
		T.eq(welcome_headers, 1, "rapid reconnect fired welcome() exactly ONCE")

		-- 4. /settier demotion updates Next Hint HUD, closes crystalminer:test, and ends locked /byhand.
		local stud = env.connect("demote_s", { x = 0, y = 1, z = -44 })
		env.flush_after(20)
		env.srv.commands.settier.func("teacher1", "4 demote_s")
		local rec = cm.record("demote_s")
		for i, it in ipairs(cm.content.assessment.items) do
			cm.A.answer(rec, "pre", cm.content.assessment.items, it.id, it.answer, i)
		end
		cm.offer_test("demote_s", "post", "full")
		T.ok(env.srv.forms["demote_s"] and env.srv.forms["demote_s"].name == "crystalminer:test", "post-test opened at Tier 4")
		-- Also start /byhand inside Mirror Plaza (Tier 1) with a pending wrong block.
		local mp = cm.live_by_id("mirror_plaza")
		local mpr = mp.region
		stud:set_pos({ x = mpr.min[1] + 2, y = mpr.min[2], z = mpr.min[3] + 2 })
		env.srv.commands.byhand.func("demote_s", "")
		local bh_seed = { x = mpr.min[1] + 2, y = mpr.min[2], z = mpr.min[3] + 2 }
		local bh_wrong = { x = mpr.min[1] + 3, y = mpr.min[2], z = mpr.min[3] + 2 }
		env.place(stud, bh_seed, "crystalminer:blue")
		env.place(stud, bh_wrong, "crystalminer:blue")
		T.ok(cm.byhand["demote_s"] ~= nil and cm.byhand["demote_s"].live == mp, "/byhand active in mirror_plaza")
		-- Demote to Tier 0:
		env.srv.commands.settier.func("teacher1", "0 demote_s")
		T.eq(env.srv.forms["demote_s"], nil, "/settier demotion closed crystalminer:test")
		T.eq(cm.byhand["demote_s"], nil, "/settier demotion ended locked /byhand session")
		T.eq(env.core.get_node(bh_wrong).name, "air", "/settier demotion cleaned pending wrong block")
		local hint_text
		for _, h in pairs(stud._huds) do
			if h.z_index == 20 and type(h.text) == "string" then hint_text = h.text end
		end
		T.eq(hint_text, cm.next_hint.GATE_GO, "/settier demotion immediately refreshed Next Hint HUD to Tier 0")

		-- 5. /tour end on Stop 3 (Mirror Plaza, locked for Tier-0) clears symmetry markers and ends /byhand!
		local tv = env.connect("tour_v", { x = 0, y = 1, z = -44 })
		env.srv.commands.tour.func("tour_v", "")
		env.srv.commands.tour.func("tour_v", "next")
		env.srv.commands.tour.func("tour_v", "next") -- Stop 3: mirror_plaza
		cm.sync_markers("tour_v", mp)
		local spawners_before = 0
		for _ in pairs(env.srv.live_spawners) do spawners_before = spawners_before + 1 end
		T.ok(spawners_before > 0, "tour Stop 3 shows symmetry markers to Tier-0 visitor")
		env.srv.commands.byhand.func("tour_v", "")
		env.place(tv, bh_seed, "crystalminer:green")
		T.ok(cm.byhand["tour_v"] ~= nil, "/byhand active during tour Stop 3")
		env.srv.commands.tour.func("tour_v", "end")
		T.eq(cm.byhand["tour_v"], nil, "/tour end ended /byhand in now-locked mirror_plaza")
		local spawners_after = 0
		for _ in pairs(env.srv.live_spawners) do spawners_after = spawners_after + 1 end
		T.eq(spawners_after, 0, "/tour end immediately deleted symmetry markers via sync_markers")
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-212/216/213: /symmetry offline desc, per-place guide tips, doors OPEN & transformFX, live._world_extras, VoxelManip build & plan.nodes release", function()
	with_server(function(env)
		local cm = env.cm

		-- 1. /symmetry command description leads with offline-ready symbol.
		local sym_desc = env.srv.commands.symmetry.description
		T.ok(sym_desc:find("/symmetry 4mm", 1, true) ~= nil, "/symmetry desc leads with offline symbol 4mm")
		T.ok(sym_desc:find("-4", 1, true) ~= nil and sym_desc:find("m-3m", 1, true) ~= nil, "/symmetry desc lists -4 and m-3m")

		-- 2. Per-place guide_window footer tips.
		T.ok(cm.guide_formspec("tryit_pad"):find("punch levers", 1, true) ~= nil, "tryit_pad tailored footer tip")
		T.eq(cm.guide_formspec("tryit_pad"):find("/step", 1, true), nil, "tryit_pad omits /step tip")
		T.ok(cm.guide_formspec("symmetry_gate"):find("Displays A–D", 1, true) ~= nil, "symmetry_gate tailored footer tip")
		T.ok(cm.guide_formspec("free_lab"):find("/symmetry 4mm", 1, true) ~= nil, "free_lab tailored footer tip")
		local ml_g = cm.guide_formspec("mystery_lab")
		T.ok(ml_g:find("Detective's Notebook", 1, true) ~= nil, "mystery_lab tailored footer tip")
		T.eq(ml_g:lower():find("4" .. "/m", 1, true), nil, "mystery_lab guide footer has zero 4/m spoiler")
		T.ok(cm.guide_formspec("impossible_room"):find("0 extra copies", 1, true) ~= nil, "impossible_room tailored footer tip")
		T.ok(cm.guide_formspec("mirror_plaza"):find("/step", 1, true) ~= nil, "normal world keeps /step & /quiz footer tip")

		-- 3. doors.lua OPEN broad-face tiles (+X/-X) and closed double-door ^[transformFX on opposite face.
		local db_closed = env.srv.nodes["crystalminer:door_bottom"]
		local dt_closed = env.srv.nodes["crystalminer:door_top"]
		local db_open = env.srv.nodes["crystalminer:door_bottom_open"]
		local dt_open = env.srv.nodes["crystalminer:door_top_open"]
		T.eq(db_closed.tiles[5], "crystalminer_door_bottom.png^[transformFX", "closed door_bottom +Z flips knob")
		T.eq(db_closed.tiles[6], "crystalminer_door_bottom.png", "closed door_bottom -Z normal")
		T.eq(db_closed.tiles[3], "crystalminer_planks.png", "closed door_bottom +X edge planks")
		T.eq(dt_closed.tiles[5], "crystalminer_door_top.png^[transformFX", "closed door_top +Z flips")
		T.eq(db_open.tiles[3], "crystalminer_door_bottom.png", "open door_bottom +X broad face uses door_bottom")
		T.eq(db_open.tiles[4], "crystalminer_door_bottom.png^[transformFX", "open door_bottom -X broad face flips")
		T.eq(db_open.tiles[5], "crystalminer_planks.png", "open door_bottom +Z thin edge uses planks")
		T.eq(db_open.tiles[6], "crystalminer_planks.png", "open door_bottom -Z thin edge uses planks")
		T.eq(dt_open.tiles[3], "crystalminer_door_top.png", "open door_top +X broad face uses door_top")
		T.eq(dt_open.tiles[4], "crystalminer_door_top.png^[transformFX", "open door_top -X broad face flips")

		-- 4. campus.lua and town.lua release plan.nodes = nil immediately at the end of before_build.
		for _, fn in ipairs(cm.before_build) do fn() end
		T.eq(cm.campus_layout.build_plan().nodes, nil, "campus before_build released plan.nodes = nil")
		T.eq(cm.town_layout.build_plan().nodes, nil, "town before_build released plan.nodes = nil")
		-- Calling on_build afterwards succeeds without plan.nodes and clears cache cleanly.
		for _, fn in ipairs(cm.on_build) do fn() end
	end, { settings_bool = { ["crystalminer.pretest"] = false } })
end)

T.run("R2-213 #15 & #16: full_build populates live._world_extras during on_build, clears afterward, and batches build_region/gate/pad/museum/hologram via VoxelManip", function()
	local extras_seen = {}
	local set_node_before_on_build = 0
	local set_node_count = 0
	with_server(function(env)
		local cm = env.cm
		T.eq(set_node_before_on_build, 0, "build_decor + build_gate + build_pad + build_region made ZERO core.set_node calls (100% VoxelManip)")
		for _, live in ipairs(cm.regions) do
			local seen = extras_seen[live.area.id]
			T.ok(seen ~= nil and type(seen.signs) == "table" and type(seen.lecterns) == "table" and type(seen.meta) == "table",
				live.area.id .. ": live._world_extras populated with signs/lecterns/meta during on_build")
			T.eq(live._world_extras, nil, live.area.id .. ": live._world_extras cleared after build_world")
			local r = live.region
			local bnode = env.core.get_node({ x = r.min[1] - 1, y = cm.GROUND_Y, z = r.min[3] - 1 }).name
			T.eq(bnode, "crystalminer:border_" .. math.min(live.area.tier, 4), live.area.id .. " border built via VoxelManip")
			local fnode = env.core.get_node({ x = r.min[1], y = cm.GROUND_Y, z = r.min[3] }).name
			T.eq(fnode, "crystalminer:floor", live.area.id .. " floor built via VoxelManip")
		end
		-- Gate displays & Try-it Pad levers built via fill_fast + write_batch.
		local at = cm.content.gate.at
		for _, d in ipairs(cm.G.displays(at)) do
			T.eq(env.core.get_node(d.original[1]).name, "crystalminer:" .. d.colour, "Gate display " .. d.letter .. " built")
			T.eq(env.core.get_node(d.copy[1]).name, "crystalminer:" .. d.colour, "Gate display copy " .. d.letter .. " built")
		end
		for _, lever in ipairs(cm.LEVERS) do
			T.eq(env.core.get_node({ x = lever.x, y = cm.GROUND_Y + 1, z = cm.LEVER_Z }).name,
				"crystalminer:lever_" .. lever.letter, "Try-it Pad lever " .. lever.letter .. " built")
		end
		-- Gallery 2 hologram pedestals built via VoxelManip batch.
		for n, c in ipairs(cm.hologram_centres) do
			T.eq(env.core.get_node({ x = c.x, y = 2, z = c.z }).name, "crystalminer:lamp", "hologram pedestal " .. n .. " center lamp")
			T.eq(env.core.get_node({ x = c.x - 2, y = 1, z = c.z - 2 }).name, "crystalminer:slate", "hologram pedestal " .. n .. " slate base")
		end
	end, {
		full_build = true,
		sparse_vm = true,
		settings_bool = { ["crystalminer.pretest"] = false },
		before_ready_flush = function(cm, core_mock)
			-- Skip heavy campus/town clear/before_build (tested separately above) and count set_node calls.
			for i = #cm.on_clear, 1, -1 do cm.on_clear[i] = nil end
			for i = #cm.before_build, 1, -1 do cm.before_build[i] = nil end
			local raw_sn = core_mock.set_node
			core_mock.set_node = function(...)
				set_node_count = set_node_count + 1
				return raw_sn(...)
			end
			table.insert(cm.on_build, 1, function()
				set_node_before_on_build = set_node_count
				for _, live in ipairs(cm.regions) do
					extras_seen[live.area.id] = live._world_extras
				end
			end)
		end,
	})
end)

T.finish()
