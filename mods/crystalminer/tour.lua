-- The visitor tour: about ten minutes through the ideas that matter most, for open days, museums
-- and anyone without a teacher. /tour starts it, /tour next and /tour back move between stops, and
-- /tour end stops it. During the tour, visitors may build only in the stop they are currently
-- visiting; leaving that stop ends the tour automatically.
--
-- Pure helpers (T.can_build, T.should_end_on_area, T.wrap) run without Luanti so unit tests can
-- check them directly.

local T = {}

function T.wrap(text, width)
	local lines, line = {}, ""
	for word in text:gmatch("%S+") do
		if #line + #word + 1 > width and line ~= "" then
			lines[#lines + 1] = line
			line = word
		else
			line = line == "" and word or (line .. " " .. word)
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return table.concat(lines, "\n")
end

--- Whether a player with tour state `st` may build in region `area_id`: only at their active stop.
function T.can_build(stops, st, area_id)
	if not st or not stops or not area_id then return false end
	local stop = stops[st.i]
	return stop ~= nil and stop.at == area_id
end

--- Whether `pos` lies inside Gallery 3 (the Crystal Museum), using `museum = { at, size }`.
--- Matches Gallery 3's interior walls (west x = at[1] - 2 = -16, south z = at[3] - 1 = -4,
--- east x = at[1] + size[1] = 60, north z = at[3] + size[3] + 1 = 60, y in [at[2] - 1, at[2] + size[2])).
function T.in_museum(pos, museum)
	if type(pos) ~= "table" or type(museum) ~= "table" then return false end
	local at, size = museum.at, museum.size
	if type(at) ~= "table" or type(size) ~= "table" then return false end
	local x, y, z = tonumber(pos.x), tonumber(pos.y), tonumber(pos.z)
	if not x or not y or not z then return false end
	return x > at[1] - 2 and x < at[1] + size[1]
		and y >= at[2] - 1 and y < at[2] + size[2]
		and z > at[3] - 1 and z < at[3] + size[3] + 1
end

--- Whether moving into `new_area_id` (optionally at world `pos` with `museum` bounds) means the
--- player has left their current tour stop.
--- Note: init.lua's area_id_at() returns "" inside crystal_museum as well as Foyer, Portal Hall,
--- Campus, Town, Exhibits, and Mine. When `pos` and `museum` are provided, leaving Gallery 3 ends
--- the crystal_museum stop; without `pos`, "" keeps crystal_museum active for 3-arg callers.
function T.should_end_on_area(stops, st, new_area_id, pos, museum)
	if not st or not stops then return false end
	local stop = stops[st.i]
	if not stop then return true end
	if new_area_id == stop.at then return false end
	if stop.at == "crystal_museum" and (new_area_id == "" or new_area_id == nil) then
		if pos ~= nil and museum ~= nil then
			return not T.in_museum(pos, museum)
		end
		return false
	end
	return true
end

if not (rawget(_G, "core") and rawget(_G, "crystalminer")) then return T end

---------------------------------------------------------------------------- in the game

local cm = crystalminer
local STOPS = cm.content.tour
cm.tour = T
cm.wrap = T.wrap

local state = {}         -- per player: { i = stop index, hud = { bg, text } }
local teleporting = {}   -- per player: true while show_stop is teleporting them

local function clear_hud(name)
	local st = state[name]
	local player = core.get_player_by_name(name)
	if st and st.hud and player then
		player:hud_remove(st.hud.bg)
		player:hud_remove(st.hud.text)
	end
	if st then st.hud = nil end
end

local function end_tour(name, quiet)
	clear_hud(name)
	state[name] = nil
	teleporting[name] = nil
	local player = core.get_player_by_name(name)
	if player then
		local pos = player:get_pos()
		local live = cm.region_near and cm.region_near(pos) or nil
		if cm.update_stereogram then
			cm.update_stereogram(player, live)
		end
		if cm.sync_markers then
			cm.sync_markers(name, live or (cm.exhibit_live_at and cm.exhibit_live_at(pos)))
		end
	end
	if cm.check_byhand_access then
		cm.check_byhand_access(name)
	end
	if cm.update_hint then cm.update_hint(name) end
	if not quiet and cm.say then
		cm.say(name, "You wandered off the tour stop, so the tour wrapped up. Type /tour anytime to start again!", "#A0A0A0")
	end
end

local function show_stop(name)
	local st = state[name]
	local player = core.get_player_by_name(name)
	if not st or not player then return false, "Not in game." end
	local stop = STOPS[st.i]
	teleporting[name] = true
	local ok, err = cm.teleport(name, stop.at)
	teleporting[name] = nil
	if ok == false then
		return false, err
	end
	clear_hud(name)
	local nav = st.i < #STOPS and "/tour next · next stop    |    /tour back · previous    |    /tour end · finish"
		or "Final stop!    /tour back · previous    |    /tour end · finish the tour"
	st.hud = {
		bg = player:hud_add({
			hud_elem_type = "image", type = "image", position = { x = 0.5, y = 0.8 }, alignment = { x = 0, y = 0 },
			scale = { x = -46, y = -13 }, text = "crystalminer_hud_bg.png", z_index = 80,
		}),
		text = player:hud_add({
			hud_elem_type = "text", type = "text", position = { x = 0.5, y = 0.8 }, alignment = { x = 0, y = 0 },
			number = 0xFFFFFF, z_index = 81,
			text = "Tour, stop " .. st.i .. " of " .. #STOPS .. ": " .. stop.title .. "\n\n" .. T.wrap(stop.text, 70) .. "\n\n" .. nav,
		}),
	}
	if cm.update_hint then cm.update_hint(name) end
	return true
end

table.insert(cm.unlock_override, function(name, live)
	return live ~= nil and live.area ~= nil and T.can_build(STOPS, state[name], live.area.id)
end)

table.insert(cm.on_area, function(name, id)
	if teleporting[name] then return end
	local st = state[name]
	if not st then return end
	local player = core.get_player_by_name(name)
	if T.should_end_on_area(STOPS, st, id, player and player:get_pos(), cm.content.museum) then
		end_tour(name)
	end
end)

local museum_check_timer = 0
core.register_globalstep(function(dtime)
	museum_check_timer = museum_check_timer + (dtime or 0)
	if museum_check_timer < 0.5 then return end
	museum_check_timer = 0
	local to_end
	for name, st in pairs(state) do
		if not teleporting[name] then
			local stop = STOPS[st.i]
			if stop and stop.at == "crystal_museum" then
				local player = core.get_player_by_name(name)
				if player and not T.in_museum(player:get_pos(), cm.content.museum) then
					to_end = to_end or {}
					to_end[#to_end + 1] = name
				end
			end
		end
	end
	if to_end then
		for _, name in ipairs(to_end) do end_tour(name) end
	end
end)

core.register_chatcommand("tour", {
	params = "[next|back|end]",
	description = "A ten-minute guided tour for visitors",
	func = function(name, param)
		param = param:trim():lower()
		if param == "" or param == "start" then
			local prev = state[name]
			local prev_i = prev and prev.i
			state[name] = prev or {}
			state[name].i = 1
			local ok, err = show_stop(name)
			if not ok then
				if prev then prev.i = prev_i else state[name] = nil end
				return false, err
			end
			return true
		end
		local st = state[name]
		if not st then return false, "Type /tour to start the guided tour!" end
		local prev_i = st.i
		if param == "next" then
			if st.i >= #STOPS then return true, "You're on the final stop! Type /tour end when you're ready to explore freely." end
			st.i = st.i + 1
		elseif param == "back" then
			st.i = math.max(1, st.i - 1)
		elseif param == "end" then
			end_tour(name, true)
			return true, "Thanks for taking the tour! Press I for your progress board, open /map to travel anywhere, or type /guide."
		else
			return false, "Usage: /tour, /tour next, /tour back or /tour end"
		end
		local ok, err = show_stop(name)
		if not ok then
			st.i = prev_i
			return false, err
		end
		return true
	end,
})

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	state[name], teleporting[name] = nil, nil
end)
cm.tour_state = state

return T
