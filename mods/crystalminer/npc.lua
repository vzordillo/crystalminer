-- Museum, campus, and symmetry-world NPCs for crystalminer.
-- Preserves 1x crystalminer:guide_npc and 8x crystalminer:museum_visitor for selftest.lua parity,
-- and adds 4 AI-connected persona NPCs + 14 deterministic character NPCs from npc_roster.lua.

local cm = crystalminer
local modpath = core.get_modpath("crystalminer")
local R
do
	local ok, loaded = pcall(function()
		return cm.load and cm.load("npc_roster")
	end)
	if ok and type(loaded) == "table" then
		R = loaded
	else
		R = assert(loadfile(modpath .. "/npc_roster.lua"))()
	end
end

local INFO_NAME = "crystalminer:guide_npc"
local VISITOR_NAME = "crystalminer:museum_visitor"
local SUPPORT_NAME = "crystalminer:support_npc"
local PERSONA_NAME = "crystalminer:ai_persona_npc"
local CHARACTER_NAME = "crystalminer:character_npc"

local MANAGED_ENTITIES = {
	[INFO_NAME] = true,
	[VISITOR_NAME] = true,
	[SUPPORT_NAME] = true,
	[PERSONA_NAME] = true,
	[CHARACTER_NAME] = true,
}

local WALK_SPEED = 0.6
local STEP_INTERVAL = 0.25
local DESK_GREETING = "I can help you find your way around the museum. Ask Prism, the AI tutor, anything."

-- The NPCs are not saved in the map (static_save = false): they exist only while a player is near
-- and are added again when one comes back. Saved NPCs from earlier versions remove themselves.
local spawning = false     -- true only while this file adds an NPC; anything else activating is removed
local live = {}            -- npc id -> ObjectRef
local line_cursor = {}     -- player_name -> { [npc_id] = next_index }
local world_built = false

local VISITOR_BY_SLOT = {}
for _, spec in ipairs(R.list) do
	if spec.slot then VISITOR_BY_SLOT[spec.slot] = spec end
end

local function next_line(player_name, spec)
	local lines = spec and spec.lines
	if not lines or #lines == 0 then return "Welcome to crystalminer!" end
	if #lines == 1 then return lines[1] end
	local bag = line_cursor[player_name]
	if not bag then
		bag = {}
		line_cursor[player_name] = bag
	end
	local idx = bag[spec.id] or 1
	local msg = lines[idx] or lines[1]
	bag[spec.id] = (idx % #lines) + 1
	return msg
end

local function choose_wander_target(self)
	local radius = self.wander_radius or 0
	if radius <= 0 then
		self.target = nil
		return
	end
	local angle = math.random() * math.pi * 2
	local distance = math.random() * radius
	self.target = {
		x = self.home.x + math.cos(angle) * distance,
		y = self.home.y,
		z = self.home.z + math.sin(angle) * distance,
	}
	self.target_time = 3 + math.random() * 5
end

local function step_wander(self, dtime)
	local radius = self.wander_radius or 0
	if radius <= 0 then return end
	self.step_timer = (self.step_timer or 0) + dtime
	if self.step_timer < STEP_INTERVAL then return end
	local dt = self.step_timer
	self.step_timer = 0
	self.target_time = (self.target_time or 0) - dt
	local pos = self.object:get_pos()
	if not pos then return end
	local changed = false
	if not self.target or self.target_time <= 0 or vector.distance(pos, self.target) < 0.4 then
		choose_wander_target(self)
		changed = true
	end
	if not self.target then return end

	local dx = self.target.x - pos.x
	local dz = self.target.z - pos.z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < 0.1 then
		if self.moving then
			self.object:set_velocity({ x = 0, y = 0, z = 0 })
			self.moving = false
		end
		return
	end

	-- Front face is +X, so atan2(dz, dx) rotates +X directly along (dx, dz).
	local yaw = math.atan2(dz, dx)
	if changed or not self.moving or not self.last_yaw or math.abs(yaw - self.last_yaw) > 0.05 then
		self.object:set_velocity({
			x = dx / distance * WALK_SPEED,
			y = 0,
			z = dz / distance * WALK_SPEED,
		})
		self.object:set_yaw(yaw)
		self.moving = true
		self.last_yaw = yaw
	end
end

local function spec_at_pos(pos, entity_name)
	local best, best_d = nil, 2.0
	for _, spec in ipairs(R.list) do
		if spec.entity == entity_name then
			local d = vector.distance(pos, { x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z })
			if d < best_d then best, best_d = spec, d end
		end
	end
	return best
end

local function parse_static(staticdata)
	if type(staticdata) ~= "string" or staticdata == "" then return nil end
	local raw = core.deserialize(staticdata, true)
	return type(raw) == "table" and raw or nil
end

local function apply_spec(self, spec, data)
	local pos = self.object:get_pos()
	local h = data and type(data.home) == "table"
		and type(data.home.x) == "number" and type(data.home.y) == "number" and type(data.home.z) == "number"
		and data.home or nil
	self.spec_id = spec and spec.id or (data and data.id) or nil
	self.home = h or { x = pos.x, y = pos.y, z = pos.z }
	self.wander_radius = spec and spec.wander_radius or 0
	self.spawn_yaw = spec and spec.yaw or 0
	self.target = nil
	self.target_time = 0
	self.step_timer = STEP_INTERVAL
	self.moving = false
	self.last_yaw = nil
	if spec then
		self.object:set_properties({
			textures = spec.textures,
			infotext = spec.infotext,
		})
		if spec.yaw then self.object:set_yaw(spec.yaw) end
	end
end

---------------------------------------------------------------------------- interactions

local function interact_desk(clicker)
	if not clicker or not clicker:is_player() then return end
	local name = clicker:get_player_name()
	core.chat_send_player(name, "[Information desk]: " .. DESK_GREETING)
	if cm.open_tutor then cm.open_tutor(name) end
end

local function interact_visitor(self, clicker)
	if not clicker or not clicker:is_player() then return end
	local name = clicker:get_player_name()
	local spec = (self.slot and VISITOR_BY_SLOT[self.slot])
		or (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), VISITOR_NAME)
	local message = spec and next_line(name, spec) or "Have you visited the Workshop yet?"
	core.chat_send_player(name, "[Visitor]: " .. message)
end

local function interact_support(self, clicker)
	if not clicker or not clicker:is_player() then return end
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id)) or R.by_id("concierge_aura")
	if cm.open_support then
		cm.open_support(name)
	else
		core.chat_send_player(name, "[" .. (spec and spec.name or "Concierge Aura") .. "]: " .. next_line(name, spec))
	end
end

local function interact_persona(self, clicker)
	if not clicker or not clicker:is_player() then return end
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), PERSONA_NAME)
	if spec and cm.open_persona_chat then
		cm.open_persona_chat(name, spec.persona, spec.name)
	elseif spec then
		core.chat_send_player(name, "[" .. spec.name .. "]: " .. next_line(name, spec))
	end
end

local function interact_character(self, clicker)
	if not clicker or not clicker:is_player() then return end
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), CHARACTER_NAME)
	if not spec then return end
	core.chat_send_player(name, "[" .. spec.name .. "]: " .. next_line(name, spec))
end

---------------------------------------------------------------------------- entities

core.register_entity(INFO_NAME, {
	initial_properties = {
		physical = true,
		static_save = false,
		collisionbox = { -0.3, 0, -0.3, 0.3, 1.8, 0.3 },
		visual = "cube",
		textures = R.textures("npc_desk"),
		visual_size = { x = 1, y = 2, z = 1 },
		infotext = "Information desk: click or punch to ask Prism",
	},
	on_activate = function(self)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
	end,
	on_rightclick = function(_, clicker) interact_desk(clicker) end,
	on_punch = function(_, puncher)
		interact_desk(puncher)
		return true
	end,
})

core.register_entity(VISITOR_NAME, {
	initial_properties = {
		physical = true,
		static_save = false,
		collisionbox = { -0.3, 0, -0.3, 0.3, 1.8, 0.3 },
		visual = "cube",
		textures = R.textures("npc_visitor"),
		visual_size = { x = 1, y = 2, z = 1 },
		infotext = "Museum visitor: click or punch to talk",
	},
	on_activate = function(self, staticdata)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
		self.object:set_acceleration({ x = 0, y = 0, z = 0 })
		local data = parse_static(staticdata)
		local spec = (data and data.slot and VISITOR_BY_SLOT[data.slot])
			or (data and data.id and R.by_id(data.id))
			or spec_at_pos(self.object:get_pos(), VISITOR_NAME)
		self.slot = spec and spec.slot or (data and data.slot) or nil
		apply_spec(self, spec, data)
		self.message = spec and spec.message or "Have you visited the Workshop yet?"
	end,
	get_staticdata = function(self)
		return core.serialize({ id = self.spec_id, slot = self.slot, home = self.home })
	end,
	on_step = step_wander,
	on_rightclick = function(self, clicker) interact_visitor(self, clicker) end,
	on_punch = function(self, puncher)
		interact_visitor(self, puncher)
		return true
	end,
})

core.register_entity(SUPPORT_NAME, {
	initial_properties = {
		physical = true,
		static_save = false,
		collisionbox = { -0.3, 0, -0.3, 0.3, 1.8, 0.3 },
		visual = "cube",
		textures = R.textures("npc_support"),
		visual_size = { x = 1, y = 2, z = 1 },
		infotext = "Concierge Aura (Help Desk): click or punch for /support",
	},
	on_activate = function(self, staticdata)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
		self.object:set_acceleration({ x = 0, y = 0, z = 0 })
		local data = parse_static(staticdata)
		local spec = (data and data.id and R.by_id(data.id)) or R.by_id("concierge_aura")
		apply_spec(self, spec, data)
	end,
	get_staticdata = function(self)
		return core.serialize({ id = self.spec_id, home = self.home })
	end,
	on_rightclick = function(self, clicker) interact_support(self, clicker) end,
	on_punch = function(self, puncher)
		interact_support(self, puncher)
		return true
	end,
})

core.register_entity(PERSONA_NAME, {
	initial_properties = {
		physical = true,
		static_save = false,
		collisionbox = { -0.3, 0, -0.3, 0.3, 1.8, 0.3 },
		visual = "cube",
		textures = R.textures("npc_librarian"),
		visual_size = { x = 1, y = 2, z = 1 },
		infotext = "Museum specialist: click or punch to chat",
	},
	on_activate = function(self, staticdata)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
		self.object:set_acceleration({ x = 0, y = 0, z = 0 })
		local data = parse_static(staticdata)
		local spec = (data and data.id and R.by_id(data.id))
			or spec_at_pos(self.object:get_pos(), PERSONA_NAME)
		apply_spec(self, spec, data)
	end,
	get_staticdata = function(self)
		return core.serialize({ id = self.spec_id, home = self.home })
	end,
	on_step = step_wander,
	on_rightclick = function(self, clicker) interact_persona(self, clicker) end,
	on_punch = function(self, puncher)
		interact_persona(self, puncher)
		return true
	end,
})

core.register_entity(CHARACTER_NAME, {
	initial_properties = {
		physical = true,
		static_save = false,
		collisionbox = { -0.3, 0, -0.3, 0.3, 1.8, 0.3 },
		visual = "cube",
		textures = R.textures("npc_curator"),
		visual_size = { x = 1, y = 2, z = 1 },
		infotext = "Campus character: click or punch to talk",
	},
	on_activate = function(self, staticdata)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
		self.object:set_acceleration({ x = 0, y = 0, z = 0 })
		local data = parse_static(staticdata)
		local spec = (data and data.id and R.by_id(data.id))
			or spec_at_pos(self.object:get_pos(), CHARACTER_NAME)
		apply_spec(self, spec, data)
	end,
	get_staticdata = function(self)
		return core.serialize({ id = self.spec_id, home = self.home })
	end,
	on_step = step_wander,
	on_rightclick = function(self, clicker) interact_character(self, clicker) end,
	on_punch = function(self, puncher)
		interact_character(self, puncher)
		return true
	end,
})

---------------------------------------------------------------------------- lifecycle

local function remove_in_radius(center, radius)
	for _, object in ipairs(core.get_objects_inside_radius(center, radius)) do
		local entity = object:get_luaentity()
		if entity and MANAGED_ENTITIES[entity.name] then object:remove() end
	end
end

local function remove_npcs()
	-- Sweep full Museum + all 4 Campus wings (X=-128..128, Z=-122..142; max dist from (0,10,10) < 190).
	remove_in_radius({ x = 0, y = 10, z = 10 }, 210)
	-- Sweep each symmetry-world NPC spot so world rebuilds/restarts never duplicate world NPCs.
	for _, spec in ipairs(R.world_npcs()) do
		remove_in_radius({ x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }, 32)
	end
	live = {}
end

local function alive(object) return object ~= nil and object:get_pos() ~= nil end

local NEAR = math.max(8, ((tonumber(core.settings:get("active_block_range")) or 4) - 2) * 16)
local function player_near(pos)
	for _, player in ipairs(core.get_connected_players()) do
		local p = player:get_pos()
		if p and vector.distance(p, pos) <= NEAR then return true end
	end
	return false
end

local function spawn(spec)
	local home = { x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }
	local payload = core.serialize({ id = spec.id, slot = spec.slot, home = home })
	spawning = true
	local object = core.add_entity(home, spec.entity, payload)
	spawning = false
	if object and spec.yaw then object:set_yaw(spec.yaw) end
	live[spec.id] = object
end

--- Adds each NPC that is missing and has a player near its place (or every missing one with always).
local function ensure_npcs(always)
	if not world_built then return end
	for _, spec in ipairs(R.list) do
		local home = { x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }
		if not alive(live[spec.id]) and (always or player_near(home)) then
			spawn(spec)
		end
	end
end

cm.npc_roster = R
cm.npc_refresh = ensure_npcs
cm.npc_places = {}
for i, spec in ipairs(R.list) do
	cm.npc_places[i] = {
		x = spec.x,
		y = cm.GROUND_Y + spec.y,
		z = spec.z,
		yaw = spec.yaw,
		id = spec.id,
		entity = spec.entity,
		kind = spec.kind,
		role = spec.role,
		persona = spec.persona,
		skin = spec.skin,
		name = spec.name,
		world_id = spec.world_id,
		zone = spec.zone,
		wander_radius = spec.wander_radius,
		lines = spec.lines,
		message = spec.message,
		textures = spec.textures,
	}
end

table.insert(cm.on_clear, remove_npcs)
table.insert(cm.on_build, function() world_built = true; ensure_npcs() end)
cm.when_ready(function() world_built = true end)

core.register_on_leaveplayer(function(player)
	line_cursor[player:get_player_name()] = nil
end)

local npc_timer = 0
core.register_globalstep(function(dtime)
	npc_timer = npc_timer + dtime
	if npc_timer < 2 then return end
	npc_timer = 0
	ensure_npcs()
end)
