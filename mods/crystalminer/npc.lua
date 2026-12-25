-- Museum, campus, town, mine, and symmetry-continent NPCs for crystalminer.
-- Preserves 1x crystalminer:guide_npc and 8x crystalminer:museum_visitor for selftest.lua parity,
-- adds floating nametags, turn-toward-player, centered visual dialogue cards (`crystalminer:npc_dialog`)
-- for all 24 non-AI characters and 8 museum visitors, and connects 4 AI persona NPCs (37 total).

local cm = crystalminer
local modpath = core.get_modpath("crystalminer")
local UI
do
	local ok_u, loaded_u = pcall(function() return cm.load and cm.load("ui_theme") end)
	if ok_u and type(loaded_u) == "table" then
		UI = loaded_u
	else
		UI = assert(loadfile(modpath .. "/ui_theme.lua"))()
	end
end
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
local DIALOG_FORM = "crystalminer:npc_dialog"

local MANAGED_ENTITIES = {
	[INFO_NAME] = true,
	[VISITOR_NAME] = true,
	[SUPPORT_NAME] = true,
	[PERSONA_NAME] = true,
	[CHARACTER_NAME] = true,
}

-- Active assessment, prediction, quiz, and clue dialogs that must never be overwritten.
local PROTECTED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

local WALK_SPEED = 0.6
local STEP_INTERVAL = 0.25
local DESK_GREETING = (R.by_id("guide_desk") and R.by_id("guide_desk").lines[1])
	or "Need a crystal clue or a quick map? Ask Prism anything about symmetry or crystals — instant offline notes are always ready!"

-- The NPCs are not saved in the map (static_save = false): they exist only while a player is near
-- and are added again when one comes back. Saved NPCs from earlier versions remove themselves.
local spawning = false     -- true only while this file adds an NPC; anything else activating is removed
local live = {}            -- npc id -> ObjectRef
local line_cursor = {}     -- player_name -> { [npc_id] = next_index }
local dialog_state = {}    -- player_name -> { npc_id = str, idx = int }
local world_built = false

local VISITOR_BY_SLOT = {}
for _, spec in ipairs(R.list) do
	if spec.slot then VISITOR_BY_SLOT[spec.slot] = spec end
end

local function esc_ht(t)
	return core.formspec_escape((tostring(t or ""):gsub("\\", "\\\\"):gsub("<", "\\<"):gsub(">", "\\>")))
end

local function rich_speech(t)
	return (esc_ht(t):gsub("%*%*(.-)%*%*", "<b>%1</b>"))
end

local function plain_speech(t)
	return (tostring(t or ""):gsub("%*%*(.-)%*%*", "%1"))
end

local function next_line_with_index(player_name, spec)
	local lines = spec and spec.lines
	if not lines or #lines == 0 then return "Welcome to crystalminer!", 1 end
	if #lines == 1 then return lines[1], 1 end
	local bag = line_cursor[player_name]
	if not bag then
		bag = {}
		line_cursor[player_name] = bag
	end
	local idx = bag[spec.id] or 1
	if idx < 1 or idx > #lines then idx = 1 end
	local msg = lines[idx] or lines[1]
	bag[spec.id] = (idx % #lines) + 1
	return msg, idx
end

local function next_line(player_name, spec)
	local msg = next_line_with_index(player_name, spec)
	return msg
end

local function can_open_dialog(name)
	local cur = cm.window_open and cm.window_open(name) or nil
	if cur and PROTECTED_FORMS[cur] then
		return false
	end
	return true
end

--- Turns an NPC gently to face the interacting player and pauses wandering briefly.
local function turn_toward(self, clicker)
	if not self or not self.object or not self.object.get_pos then return end
	if not clicker or not clicker.get_pos then return end
	local npos = self.object:get_pos()
	local ppos = clicker:get_pos()
	if not npos or not ppos then return end
	local dx = ppos.x - npos.x
	local dz = ppos.z - npos.z
	if dx * dx + dz * dz < 1e-6 then return end
	local yaw = math.atan2(dz, dx)
	-- npc_desk face texture sits on -X (index 4); all other NPC skins face +X (index 3).
	if self.spec_id == "guide_desk" then
		yaw = yaw + math.pi
	end
	self.object:set_yaw(yaw)
	self.last_yaw = yaw
	if self.moving then
		self.object:set_velocity({ x = 0, y = 0, z = 0 })
		self.moving = false
	end
	if (self.wander_radius or 0) > 0 then
		self.target_time = 6
	end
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
	self.home = h or (pos and { x = pos.x, y = pos.y, z = pos.z }) or { x = 0, y = 1, z = 0 }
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
			nametag = spec.nametag or spec.name,
			nametag_color = spec.nametag_color or R.NAMETAG_COLORS[spec.kind] or "#F4EFE2",
			nametag_bgcolor = R.NAMETAG_BGCOLOR,
		})
		if spec.yaw then self.object:set_yaw(spec.yaw) end
	end
end

---------------------------------------------------------------------------- centered NPC dialogue card

--- Builds the centered `crystalminer:npc_dialog` formspec for a character or visitor NPC.
function cm.npc_dialog_formspec(spec, line_idx)
	local lines = (spec and spec.lines) or { "Welcome to crystalminer!" }
	local total = #lines
	local idx = math.max(1, math.min(total, tonumber(line_idx) or 1))
	local text = lines[idx] or lines[1]
	local title = spec.kind == "visitor" and "Museum Visitor" or (spec.name or "Guide")
	local accent = spec.nametag_color or R.NAMETAG_COLORS[spec.kind] or UI.TITLE
	local sub = spec.role_label or ""
	if sub == title then sub = "" end
	if spec.location and spec.location ~= "" then
		sub = (sub ~= "" and (sub .. "  ·  ") or "") .. spec.location
	end
	local portrait = spec.portrait or R.portrait(spec.skin or "npc_visitor")
	local is_square = (spec.skin == "npc_visitor" or spec.skin == "npc_desk")
	local img_elem = is_square
		and ("image[0.52,2.53;2.00,2.00;" .. core.formspec_escape(portrait) .. "]")
		or ("image[0.72,1.93;1.60,3.20;" .. core.formspec_escape(portrait) .. "]")

	local fs = {
		UI.preamble(14.2, 7.1),
		UI.header(14.2, title, sub, {
			title_color = accent, close_name = "npc_close", reserve_right = 2.25, hdr_id = "npc_hdr",
		}),
		"hypertext[9.55,0.76;2.05,0.55;npc_pg;<global halign=right size=14 color=" .. UI.MUTED .. ">"
			.. esc_ht("Tip " .. idx .. " / " .. total) .. "]",
		"box[0.35,1.68;2.35,3.70;" .. UI.PANEL .. "]",
		img_elem,
		"box[2.88,1.68;10.97,3.70;" .. UI.WELL .. "]",
		"hypertext[3.18,1.95;10.37,3.15;npc_speech;<global size=17 color=" .. UI.TEXT .. ">" .. rich_speech(text) .. "]",
	}

	if spec.action and spec.action.label then
		fs[#fs + 1] = UI.style_primary("npc_action")
		fs[#fs + 1] = UI.style_accent("npc_next")
		fs[#fs + 1] = "button[0.35,5.65;6.90,0.90;npc_action;" .. core.formspec_escape(spec.action.label) .. "]"
		fs[#fs + 1] = "button[7.45,5.65;2.60,0.90;npc_prev;" .. core.formspec_escape("< Back") .. "]"
		fs[#fs + 1] = "button[10.25,5.65;3.60,0.90;npc_next;" .. core.formspec_escape("Next Tip >") .. "]"
	else
		fs[#fs + 1] = UI.style_primary("npc_next")
		fs[#fs + 1] = "hypertext[0.45,5.92;6.80,0.55;npc_hint;<global size=13 color=" .. UI.MUTED
			.. ">Browse tips with Back or Next Tip, or Close above to keep exploring.]"
		fs[#fs + 1] = "button[7.45,5.65;2.60,0.90;npc_prev;" .. core.formspec_escape("< Back") .. "]"
		fs[#fs + 1] = "button[10.25,5.65;3.60,0.90;npc_next;" .. core.formspec_escape("Next Tip >") .. "]"
	end

	return table.concat(fs)
end

--- Opens the centered NPC dialogue card for `spec_id`, respecting protected assessment/quiz dialogs.
function cm.open_npc_dialog(name, spec_id, line_idx)
	local spec = type(spec_id) == "table" and spec_id or R.by_id(spec_id)
	if not spec or not can_open_dialog(name) then return false end
	if not core.get_player_by_name(name) then return false end
	local lines = spec.lines or { "Welcome to crystalminer!" }
	local idx = math.max(1, math.min(#lines, tonumber(line_idx) or 1))
	dialog_state[name] = { npc_id = spec.id, idx = idx }
	core.show_formspec(name, DIALOG_FORM, cm.npc_dialog_formspec(spec, idx))
	return true
end

---------------------------------------------------------------------------- interactions

local function interact_desk(self, clicker)
	if not clicker or not clicker:is_player() then return end
	turn_toward(self, clicker)
	local name = clicker:get_player_name()
	core.chat_send_player(name, "[Information desk]: " .. DESK_GREETING)
	if cm.open_tutor then cm.open_tutor(name) end
end

local function interact_visitor(self, clicker)
	if not clicker or not clicker:is_player() then return end
	turn_toward(self, clicker)
	local name = clicker:get_player_name()
	local spec = (self.slot and VISITOR_BY_SLOT[self.slot])
		or (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), VISITOR_NAME)
	local message, idx = next_line_with_index(name, spec)
	if not spec then message = "Have you visited the Workshop yet?" end
	core.chat_send_player(name, "[Visitor]: " .. plain_speech(message))
	if spec then cm.open_npc_dialog(name, spec, idx) end
end

local function interact_support(self, clicker)
	if not clicker or not clicker:is_player() then return end
	turn_toward(self, clicker)
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id)) or R.by_id("concierge_aura")
	if cm.open_support then
		cm.open_support(name)
	else
		core.chat_send_player(name, "[" .. (spec and spec.name or "Concierge Aura") .. "]: " .. plain_speech(next_line(name, spec)))
	end
end

local function interact_persona(self, clicker)
	if not clicker or not clicker:is_player() then return end
	turn_toward(self, clicker)
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), PERSONA_NAME)
	if spec and cm.open_persona_chat then
		cm.open_persona_chat(name, spec.persona, spec.name)
	elseif spec then
		core.chat_send_player(name, "[" .. spec.name .. "]: " .. plain_speech(next_line(name, spec)))
	end
end

local function interact_character(self, clicker)
	if not clicker or not clicker:is_player() then return end
	turn_toward(self, clicker)
	local name = clicker:get_player_name()
	local spec = (self.spec_id and R.by_id(self.spec_id))
		or spec_at_pos(self.object:get_pos(), CHARACTER_NAME)
	if not spec then return end
	local message, idx = next_line_with_index(name, spec)
	core.chat_send_player(name, "[" .. spec.name .. "]: " .. plain_speech(message))
	cm.open_npc_dialog(name, spec, idx)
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
		nametag = "Information Desk · Prism",
		nametag_color = R.NAMETAG_COLORS.desk,
		nametag_bgcolor = R.NAMETAG_BGCOLOR,
	},
	on_activate = function(self, staticdata)
		if not spawning then self.object:remove(); return end
		self.object:set_armor_groups({ immortal = 1 })
		local data = parse_static(staticdata)
		local spec = (data and data.id and R.by_id(data.id)) or R.by_id("guide_desk")
		apply_spec(self, spec, data)
	end,
	on_rightclick = function(self, clicker) interact_desk(self, clicker) end,
	on_punch = function(self, puncher)
		interact_desk(self, puncher)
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
		nametag = "Museum Visitor",
		nametag_color = R.NAMETAG_COLORS.visitor,
		nametag_bgcolor = R.NAMETAG_BGCOLOR,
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
		nametag = "Concierge Aura · Support",
		nametag_color = R.NAMETAG_COLORS.support,
		nametag_bgcolor = R.NAMETAG_BGCOLOR,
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
		nametag = "Museum Specialist · AI",
		nametag_color = R.NAMETAG_COLORS.ai_persona,
		nametag_bgcolor = R.NAMETAG_BGCOLOR,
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
		nametag = "Campus Character",
		nametag_color = R.NAMETAG_COLORS.character,
		nametag_bgcolor = R.NAMETAG_BGCOLOR,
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

---------------------------------------------------------------------------- dialog field callbacks

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= DIALOG_FORM then return false end
	local name = player:get_player_name()
	local st = dialog_state[name]
	if fields.quit then
		dialog_state[name] = nil
		return true
	end
	if not st then return true end
	local spec = R.by_id(st.npc_id)
	if not spec then
		dialog_state[name] = nil
		return true
	end

	if fields.npc_prev then
		local lines = spec.lines or { "Welcome to crystalminer!" }
		local prev_idx = (((st.idx or 1) - 2) % #lines) + 1
		local bag = line_cursor[name]
		if not bag then
			bag = {}
			line_cursor[name] = bag
		end
		bag[spec.id] = (prev_idx % #lines) + 1
		local prefix = spec.kind == "visitor" and "Visitor" or spec.name
		core.chat_send_player(name, "[" .. prefix .. "]: " .. plain_speech(lines[prev_idx] or lines[1]))
		cm.open_npc_dialog(name, spec, prev_idx)
		return true
	end

	if fields.npc_next then
		local lines = spec.lines or { "Welcome to crystalminer!" }
		local next_idx = ((st.idx or 1) % #lines) + 1
		local bag = line_cursor[name]
		if not bag then
			bag = {}
			line_cursor[name] = bag
		end
		bag[spec.id] = (next_idx % #lines) + 1
		local prefix = spec.kind == "visitor" and "Visitor" or spec.name
		core.chat_send_player(name, "[" .. prefix .. "]: " .. plain_speech(lines[next_idx] or lines[1]))
		cm.open_npc_dialog(name, spec, next_idx)
		return true
	end

	if fields.npc_action and spec.action then
		local act = spec.action
		dialog_state[name] = nil
		local fn_name = act.fn
		local fn = fn_name and cm[fn_name] or nil
		if fn_name == "start_maze_run" or fn_name == "use_mine_elevator" then
			core.close_formspec(name, DIALOG_FORM)
			if type(fn) == "function" then
				fn(name)
			else
				core.chat_send_player(name, "[" .. (spec.name or "Guide") .. "]: Step right over to the nearby marker to get started!")
			end
		elseif fn_name == "open_synchrotron" or fn_name == "open_geode_lab"
			or fn_name == "open_glasshouse" or fn_name == "open_continent_atlas" then
			if type(fn) == "function" then
				fn(name)
			else
				core.close_formspec(name, DIALOG_FORM)
				core.chat_send_player(name, "[" .. (spec.name or "Guide") .. "]: The lab console is right nearby — click it whenever you're ready!")
			end
		elseif type(fn) == "function" then
			if act.arg ~= nil then
				fn(name, act.arg)
			else
				fn(name)
			end
		else
			core.close_formspec(name, DIALOG_FORM)
			core.chat_send_player(name, "[" .. (spec.name or "Guide") .. "]: That activity is right nearby — have a look around!")
		end
		return true
	end

	return true
end)

---------------------------------------------------------------------------- lifecycle

local function remove_in_radius(center, radius)
	for _, object in ipairs(core.get_objects_inside_radius(center, radius)) do
		local entity = object:get_luaentity()
		if entity and MANAGED_ENTITIES[entity.name] then object:remove() end
	end
end

local function remove_npcs()
	-- Sweep full Museum + Campus + Symmetry Town + Underground Mine
	-- (X = -166..166, Y = -26..30, Z = -216..228; max dist from (0,10,10) < 285).
	remove_in_radius({ x = 0, y = 10, z = 10 }, 320)
	-- Sweep every Symmetry World and Symmetry Continent NPC spot so rebuilds never duplicate them.
	for _, spec in ipairs(R.world_npcs()) do
		remove_in_radius({ x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }, 32)
	end
	if R.continent_npcs then
		for _, spec in ipairs(R.continent_npcs()) do
			remove_in_radius({ x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }, 32)
		end
	end
	live = {}
end

local function alive(object) return object ~= nil and object:get_pos() ~= nil end

local NEAR = math.max(8, ((tonumber(core.settings:get("active_block_range")) or 4) - 2) * 16)
local NPC_HOMES = {}
for _, spec in ipairs(R.list) do
	NPC_HOMES[spec.id] = { x = spec.x, y = cm.GROUND_Y + spec.y, z = spec.z }
end

local function spawn(spec)
	local h = NPC_HOMES[spec.id]
	local home = { x = h.x, y = h.y, z = h.z }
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
	local player_positions
	if not always then
		local players = core.get_connected_players()
		if #players == 0 then return end
		player_positions = {}
		for i = 1, #players do
			local p = players[i]:get_pos()
			if p then player_positions[#player_positions + 1] = p end
		end
		if #player_positions == 0 then return end
	end
	for _, spec in ipairs(R.list) do
		if not alive(live[spec.id]) then
			if always then
				spawn(spec)
			else
				local home = NPC_HOMES[spec.id]
				for i = 1, #player_positions do
					if vector.distance(player_positions[i], home) <= NEAR then
						spawn(spec)
						break
					end
				end
			end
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
		nametag = spec.nametag,
		nametag_color = spec.nametag_color,
		portrait = spec.portrait,
		action = spec.action,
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
	local pname = player:get_player_name()
	line_cursor[pname] = nil
	dialog_state[pname] = nil
end)

local npc_timer = 0
core.register_globalstep(function(dtime)
	npc_timer = npc_timer + dtime
	if npc_timer < 2 then return end
	npc_timer = 0
	ensure_npcs()
end)
