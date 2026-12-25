-- The guide window: what to do in a place, in numbered steps, with a picture. Shown the first time
-- a player arrives somewhere (the Gate, the Try-it Pad, each world), and again with /explain.

local cm = crystalminer
local UI = cm.load("ui_theme")
local GD = cm.GUIDES
local L = cm.L
local modpath = core.get_modpath(core.get_current_modname())

-- Pictures exist for some places (tools/make_figures.py); the window works without one.
-- Memoized on first lookup to avoid repeated synchronous disk probes.
local pic_cache = {}
local function picture(id)
	local cached = pic_cache[id]
	if cached ~= nil then return cached or nil end
	local f = io.open(modpath .. "/textures/crystalminer_guide_" .. id .. ".png", "rb")
	if not f then
		pic_cache[id] = false
		return nil
	end
	f:close()
	local name = "crystalminer_guide_" .. id .. ".png"
	pic_cache[id] = name
	return name
end

local function esc(t)
	-- hypertext markup: escape the formspec, then the markup characters.
	return core.formspec_escape((t:gsub("\\", "\\\\"):gsub("<", "\\<")))
end

local FOOTER_TIPS = {
	tryit_pad = "Tip: build in YOUR SHAPE, then punch levers <b>T</b>, <b>R</b>, <b>M</b>, or <b>I</b> — every block is free!",
	symmetry_gate = "Tip: inspect Displays A–D, then type <b>/quiz</b> to unlock Tier 1!",
	free_lab = "Tip: try <b>/symmetry 4mm</b>, <b>/whatsymmetry</b>, or <b>/challenge</b>!",
	mystery_lab = "Tip: log clues in the Detective's Notebook on the desk, then <b>/quiz</b> when ready!",
	impossible_room = "Tip: build freely here (symmetry 1 makes 0 extra copies), then type <b>/quiz</b> when ready!",
}
local DEFAULT_FOOTER_TIP = "Tip: try <b>/step</b> to watch copies appear one by one, or <b>/quiz</b> when you're ready!"

--- Formspec for a place's guide. extra: further lines (for a higher tier), locked: a note.
function cm.guide_formspec(id, extra, locked)
	local g = GD[id]
	local pic = picture(id)
	local parts = { "<global size=16 color=" .. UI.TEXT .. ">",
		locked and ("<style color=" .. UI.WARN_TEXT .. "><b>" .. esc(locked) .. "</b></style>\n\n") or "",
		esc(g.what), "\n\n", "<style color=" .. UI.INFO_TEXT .. "><b>What to do</b></style>\n" }
	for i, s in ipairs(g.steps) do parts[#parts + 1] = "<b>" .. i .. ".</b> " .. esc(s) .. "\n" end
	parts[#parts + 1] = "\n<style color=" .. UI.INFO_TEXT .. "><b>What you will see</b></style>\n" .. esc(g.see) .. "\n\n"
	if g.example then
		parts[#parts + 1] = "<style color=" .. UI.INFO_TEXT .. "><b>In the real world</b></style>\n" .. esc(g.example) .. "\n\n"
	end
	parts[#parts + 1] = "<style color=" .. UI.INFO_TEXT .. "><b>The word for it</b></style>\n" .. esc(g.word) .. "\n"
	if extra and #extra > 0 then
		parts[#parts + 1] = "\n<style color=" .. UI.INFO_TEXT .. "><b>More, for your tier</b></style>\n"
		for _, l in ipairs(extra) do parts[#parts + 1] = esc(l) .. "\n" end
	end
	local fs = {
		UI.preamble(17.0, 10.4),
		UI.header(17.0, g.title, "Field Guide  ·  Type /explain anytime to view these steps again", { close_name = "close" }),
		UI.style_primary("ok"),
	}
	if pic then
		fs[#fs + 1] = "box[0.35,1.68;5.90,7.40;" .. UI.PANEL .. "]"
		fs[#fs + 1] = "image[0.50,2.58;5.60,5.60;" .. pic .. "]"
		fs[#fs + 1] = "box[6.45,1.68;10.20,7.40;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[6.70,1.90;9.70,6.96;guide;" .. table.concat(parts) .. "]"
	else
		fs[#fs + 1] = "box[0.35,1.68;16.30,7.40;" .. UI.WELL .. "]"
		fs[#fs + 1] = "hypertext[0.65,1.90;15.70,6.96;guide;" .. table.concat(parts) .. "]"
	end
	local tip = FOOTER_TIPS[id] or DEFAULT_FOOTER_TIP
	fs[#fs + 1] = "hypertext[0.45,9.50;10.80,0.48;gfoot;<global size=13 color=" .. UI.MUTED .. ">" .. tip .. "]"
	fs[#fs + 1] = "button_exit[11.65,9.28;5.00,0.78;ok;OK, let's go]"
	return table.concat(fs)
end

local last_guide = {}    -- name -> { id = guide id, since = seconds }

-- Active assessment, prediction, quiz, and clue dialogs that must never be overwritten.
local PROTECTED_FORMS = {
	["crystalminer:quiz"] = true,
	["crystalminer:test"] = true,
	["crystalminer:predict"] = true,
	["crystalminer:predict_count"] = true,
	["crystalminer:clue"] = true,
}

function cm.is_protected_form(formname)
	return type(formname) == "string" and PROTECTED_FORMS[formname] == true
end

--- Shows the guide for a place; returns false if it has none or a protected dialog is open.
function cm.show_guide(name, id)
	if not GD[id] then return false end
	local cur = cm.window_open and cm.window_open(name) or nil
	if cm.is_protected_form(cur) then return false end
	local extra, locked = nil, nil
	local live = cm.live_by_id and cm.live_by_id(id)
	if live then
		local a, p = live.area, cm.progress(name)
		local is_unlocked
		if type(cm.unlocked) == "function" then
			is_unlocked = cm.unlocked(name, live)
		else
			is_unlocked = p.tier >= a.tier
		end
		if not is_unlocked then
			locked = "You can look around now. Building here opens at tier " .. a.tier
				.. ": answer the /quiz questions of the places you have already unlocked."
		else
			extra = {}
			for t = a.tier + 1, p.tier do
				for _, l in ipairs((a.explain or {})[t] or {}) do extra[#extra + 1] = l end
			end
		end
	end
	last_guide[name] = { id = id, since = core.get_us_time() / 1e6 }
	core.show_formspec(name, "crystalminer:guide", cm.guide_formspec(id, extra, locked))
	return true
end

---------------------------------------------------------------------------- one window at a time

-- Which crystalminer window each player has open, as far as the server can know: set when one is
-- shown, cleared when it is closed by the server (close_formspec, or show_formspec with "") or by
-- the player (the engine then sends fields.quit = "true"). Windows of other mods are not tracked.
local open_window = {}   -- name -> { form = formname, since = seconds }
local STALE = 600        -- a window "open" this long is assumed lost (e.g. a missed quit)

local function now() return core.get_us_time() / 1e6 end

local function check_guide_overwritten(name, new_formname)
	local g = last_guide[name]
	if not g or new_formname == "crystalminer:guide" then return end
	last_guide[name] = nil
	if now() - g.since < 1.0 then
		local p = cm.progress(name)
		if p and p.guided and p.guided[g.id] then
			p.guided[g.id] = nil
			cm.save_progress(name)
		end
	end
end

function cm.note_window(name, formname, formspec)
	if type(formname) ~= "string" then return end
	if formname:sub(1, 13) ~= "crystalminer:" then
		-- A non-crystalminer formspec replaces any open crystalminer window on the client.
		if formspec ~= "" or formname == "" then
			if formspec ~= "" then check_guide_overwritten(name, formname) end
			open_window[name] = nil
		end
		return
	end
	if formspec == "" then
		if open_window[name] and open_window[name].form == formname then open_window[name] = nil end
		if formname == "crystalminer:guide" then last_guide[name] = nil end
	else
		check_guide_overwritten(name, formname)
		open_window[name] = { form = formname, since = now() }
	end
end

function cm.note_window_closed(name, formname)
	if formname == "" then
		open_window[name] = nil
		last_guide[name] = nil
	elseif open_window[name] and open_window[name].form == formname then
		open_window[name] = nil
		if formname == "crystalminer:guide" then last_guide[name] = nil end
	end
end

--- The crystalminer window the player has open, or nil.
function cm.window_open(name)
	local w = open_window[name]
	if w and now() - w.since > STALE then open_window[name] = nil w = nil end
	return w and w.form or nil
end

-- core.show_formspec and core.close_formspec are looked up at call time everywhere, so wrapping
-- them here sees every window the game opens or closes.
local raw_show, raw_close = core.show_formspec, core.close_formspec
core.show_formspec = function(name, formname, formspec)
	cm.note_window(name, formname, formspec)
	return raw_show(name, formname, formspec)
end
core.close_formspec = function(name, formname)
	cm.note_window_closed(name, formname)
	return raw_close(name, formname)
end

-- Callbacks run newest first and stop at the first that returns true, so this one is registered
-- last of all (after every mod has loaded) to see each quit before a handler swallows it.
core.register_on_mods_loaded(function()
	core.register_on_player_receive_fields(function(player, formname, fields)
		if fields.quit and formname ~= "" then
			cm.note_window_closed(player:get_player_name(), formname)
		end
		return false
	end)
end)

--- True while a guide must wait: a crystalminer window is open, a guided /tour is running,
-- or the pre-test is about to be offered (learning.lua sets cm.pretest_due).
function cm.guide_busy(name)
	if cm.window_open(name) then return true end
	if cm.tour_state and cm.tour_state[name] then return true end
	return cm.pretest_due ~= nil and cm.pretest_due(name) == true
end

---------------------------------------------------------------------------- guide queue

-- First arrival in a place with a guide: the guide is queued and shown once nothing else is open.
-- If the player passed through several places meanwhile, only the guide for where they are now is
-- shown; if they already left all queued places, stale guides are discarded and marked unseen
-- again so they show on the next arrival there.
local queue = {}   -- name -> { ids = { id, ... }, ready = seconds }
local DELAY = 1.5  -- so the arrival title shows first
cm.guide_queue = queue

function cm.guide_enqueue(name, id, t)
	local q = queue[name] or { ids = {} }
	queue[name] = q
	for i, x in ipairs(q.ids) do if x == id then table.remove(q.ids, i) break end end
	q.ids[#q.ids + 1] = id
	q.ready = (t or now()) + DELAY
end

--- Pure choice: which queued id to show for a player standing in `here`, or nil if they left.
function cm.guide_pick(ids, here)
	if not here or here == "" then return nil end
	for _, x in ipairs(ids) do if x == here then return x end end
	return nil
end

--- Shows the queued guide if nothing is in the way. Returns the id shown, or nil and a reason.
--- `show` (default cm.show_guide) and `t` are for tests.
function cm.guide_flush(name, here, t, show)
	local q = queue[name]
	if not q or #q.ids == 0 then return nil, "empty" end
	if (t or now()) < q.ready then return nil, "wait" end
	if cm.guide_busy(name) then return nil, "busy" end
	local id = cm.guide_pick(q.ids, here)
	local p = cm.progress(name)
	p.guided = p.guided or {}
	for _, x in ipairs(q.ids) do if x ~= id then p.guided[x] = nil end end
	queue[name] = nil
	cm.save_progress(name)
	if not id then return nil, "left" end
	;(show or cm.show_guide)(name, id)
	return id
end

table.insert(cm.on_area, function(name, id)
	if not id or not GD[id] then return end
	local p = cm.progress(name)
	p.guided = p.guided or {}
	if p.guided[id] then return end
	p.guided[id] = true
	cm.save_progress(name)
	cm.guide_enqueue(name, id)
end)

local flush_timer = 0
core.register_globalstep(function(dtime)
	flush_timer = flush_timer + dtime
	if flush_timer < 0.5 then return end
	flush_timer = 0
	for name in pairs(queue) do
		if core.get_player_by_name(name) then
			cm.guide_flush(name, cm.current_area[name])
		end
	end
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	-- A guide that never showed is shown on the next arrival instead.
	local q = queue[name]
	if q then
		local p = cm.progress(name)
		for _, x in ipairs(q.ids) do if p.guided then p.guided[x] = nil end end
		cm.save_progress(name)
	end
	queue[name], open_window[name], last_guide[name] = nil, nil, nil
end)

core.register_on_player_receive_fields(function(_, formname)
	return formname == "crystalminer:guide"
end)
