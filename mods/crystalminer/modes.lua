-- Two ways to slow the symmetry down so it can be seen and done, not just watched:
--   /step   : copies appear one at a time, each named ("a quarter turn about the vertical axis").
--   /byhand : the region makes no copies; the player places them and the game checks each one.
-- Students find screw axes and glide planes hardest; both modes work in every region, including
-- the screw and glide halls.

local cm = crystalminer
local S = cm.S
local say = cm.say

local step_on, byhand, huds = {}, {}, {}
local step_seq, step_jobs = {}, {}
local next_step_seq = 0

local function key(p) return p.x .. "," .. p.y .. "," .. p.z end

local function hud(name, text)
	local player = core.get_player_by_name(name)
	if not player then
		if not text then huds[name] = nil end
		return
	end
	if huds[name] then
		if text then player:hud_change(huds[name], "text", text) return end
		player:hud_remove(huds[name])
		huds[name] = nil
		return
	end
	if not text then return end
	huds[name] = player:hud_add({
		hud_elem_type = "text", type = "text", position = { x = 0.5, y = 0.12 }, alignment = { x = 0, y = 0 },
		text = text, number = 0xFFFFFF, size = { x = 1.4, y = 0 }, z_index = 90,
	})
end

--- Moves any connected player whose feet or head overlap newly placed blocks up to the first free space.
local function relocate_trapped(changed)
	if cm.free_trapped_players then
		cm.free_trapped_players(changed)
		return
	end
	for _, player in ipairs(core.get_connected_players and core.get_connected_players() or {}) do
		local raw = player:get_pos()
		if raw then
			local p = vector.round(raw)
			if changed[key(p)] or changed[key({ x = p.x, y = p.y + 1, z = p.z })] then
				for y = p.y + 1, p.y + 40 do
					local a = core.get_node({ x = p.x, y = y, z = p.z }).name
					local b = core.get_node({ x = p.x, y = y + 1, z = p.z }).name
					if a == "air" and b == "air" then
						player:set_pos({ x = raw.x, y = y, z = raw.z })
						break
					end
				end
			end
		end
	end
end

local function prune_step_jobs(name)
	local jobs = step_jobs[name]
	if not jobs then return end
	local remaining = {}
	for _, j in ipairs(jobs) do
		if not j.done then remaining[#remaining + 1] = j end
	end
	step_jobs[name] = #remaining > 0 and remaining or nil
end

--- Completes pending /step copies immediately so leaving a region or disconnecting never leaves
-- half-copied asymmetric blocks or dangling HUD updates.
local function flush_step_jobs(name, keep_live)
	local jobs = step_jobs[name]
	if not jobs then return end
	local remaining = {}
	local cleared_latest = false
	for _, job in ipairs(jobs) do
		if not job.done and (keep_live == nil or job.live ~= keep_live) then
			job.done = true
			if step_seq[name] == job.seq then cleared_latest = true end
			if cm.load_region and job.live and job.live.region then cm.load_region(job.live.region) end
			if core.get_node(job.pos).name == job.node.name then
				local changed = {}
				for i = job.placed + 1, #job.ims do
					local im = job.ims[i]
					local p = { x = im.x, y = im.y, z = im.z }
					core.set_node(p, job.node)
					changed[key(p)] = true
				end
				job.placed = #job.ims
				if next(changed) ~= nil then relocate_trapped(changed) end
			end
		elseif not job.done then
			remaining[#remaining + 1] = job
		end
	end
	step_jobs[name] = #remaining > 0 and remaining or nil
	if cleared_latest then
		step_seq[name] = (step_seq[name] or 0) + 1
		hud(name, nil)
	end
end
cm.flush_step_jobs = flush_step_jobs

--- Images of a node with plain-words descriptions, the seed's own image first.
local function described_images(live, pos)
	local r = live.region
	local periods = r.cell and { 2 * r.cell[1], 2 * r.cell[2], 2 * r.cell[3] } or nil
	local function cell_of(p)
		if not r.cell then return "" end
		return math.floor((p.x - r.min[1]) / r.cell[1]) .. "," .. math.floor((p.y - r.min[2]) / r.cell[2]) .. ","
			.. math.floor((p.z - r.min[3]) / r.cell[3])
	end
	local seed_cell = cell_of(pos)
	local out = {}
	for _, im in ipairs(S.images(r, pos.x, pos.y, pos.z)) do
		if not (im.x == pos.x and im.y == pos.y and im.z == pos.z) then
			local d = S.describe_op(im.op, periods)
			if r.cell and cell_of(im) ~= seed_cell then
				d = (d == "the block you placed") and "a lattice translation into another unit cell"
					or (d .. ", in another unit cell")
			end
			out[#out + 1] = { x = im.x, y = im.y, z = im.z, text = d }
		end
	end
	return out
end
cm.described_images = described_images

---------------------------------------------------------------------------- step mode

table.insert(cm.on_place, function(name, pos, node)
	if not step_on[name] or byhand[name] then return false end
	local live = cm.region_at(pos)
	if not live then return false end
	local ims = described_images(live, pos)
	local dt = #ims > 12 and 0.25 or 0.7
	next_step_seq = next_step_seq + 1
	local seq = next_step_seq
	step_seq[name] = seq
	local job = { seq = seq, live = live, pos = { x = pos.x, y = pos.y, z = pos.z }, node = { name = node.name },
		ims = ims, placed = 0, done = false }
	step_jobs[name] = step_jobs[name] or {}
	step_jobs[name][#step_jobs[name] + 1] = job
	hud(name, "Copy 0 of " .. #ims .. ": the block you placed")
	for i, im in ipairs(ims) do
		core.after(i * dt, function()
			if job.done then return end
			if not core.get_player_by_name(name) then flush_step_jobs(name); return end
			-- Stop if the seed was removed meanwhile.
			if cm.load_region and live.region then cm.load_region(live.region) end
			if core.get_node(job.pos).name ~= job.node.name then
				job.done = true
				prune_step_jobs(name)
				if step_seq[name] == seq then hud(name, nil) end
				return
			end
			local p = { x = im.x, y = im.y, z = im.z }
			core.set_node(p, job.node)
			job.placed = math.max(job.placed, i)
			relocate_trapped({ [key(p)] = true })
			if step_seq[name] == seq then
				hud(name, "Copy " .. i .. " of " .. #ims .. ": " .. im.text)
			end
			if i == #ims then
				job.done = true
				prune_step_jobs(name)
			end
		end)
	end
	core.after(#ims * dt + 2.5, function()
		job.done = true
		prune_step_jobs(name)
		if step_seq[name] == seq and not byhand[name] then hud(name, nil) end
	end)
	return true
end)

table.insert(cm.on_area, function(name, _, live)
	if step_jobs[name] then flush_step_jobs(name, live) end
end)

core.register_chatcommand("step", {
	params = "[on|off]",
	description = "Make copies appear one at a time, each with the operation that made it",
	func = function(name, param)
		param = param:trim()
		if param == "" then param = step_on[name] and "off" or "on" end
		step_on[name] = param == "on" or nil
		if not step_on[name] then flush_step_jobs(name) end
		return true, step_on[name] and "Step mode on: place a block in a region and watch each copy appear, with its name."
			or "Step mode off: copies appear all at once."
	end,
})

---------------------------------------------------------------------------- by-hand mode

local function finish(name, text, colour)
	byhand[name] = nil
	hud(name, nil)
	if text then say(name, text, colour) end
end

local function progress_text(st)
	return "By hand in " .. st.live.area.name .. ": " .. st.found .. " of " .. st.total .. " copies placed"
end

-- First in the list, so a by-hand seed is not taken for a block to predict.
table.insert(cm.on_place, 1, function(name, pos, node)
	local st = byhand[name]
	if not st then return false end
	local live = cm.region_at(pos)
	if not live then return false end
	if not st.seed then
		local ims = described_images(live, pos)
		if #ims == 0 then
			say(name, "This spot is fixed by every operation: there are no copies to place. Try another spot.", "#FFFF60")
			return true
		end
		st.live, st.seed, st.node, st.expected, st.found, st.total = live, pos, node, {}, 0, #ims
		for _, im in ipairs(ims) do st.expected[key(im)] = { pos = { x = im.x, y = im.y, z = im.z }, text = im.text } end
		say(name, "Seed placed. " .. live.area.name .. " (" .. live.symbol .. ") would make " .. #ims
			.. " copies of it. Place them yourself, with the same block. /byhand hint shows one.", "#40C0FF")
		hud(name, progress_text(st))
		return true
	end
	if live ~= st.live then return false end
	local e = st.expected[key(pos)]
	if e and not e.done and node.name == st.node.name then
		e.done = true
		st.found = st.found + 1
		say(name, core.colorize("#60FF60", "Yes: ") .. e.text .. ".")
		if st.found == st.total then
			finish(name, "All " .. st.total .. " copies are in place: you have done what the symmetry " .. st.live.symbol
				.. " does. /byhand starts another.", "#60FF60")
		else
			hud(name, progress_text(st))
		end
	else
		say(name, e and "That is a copy position, but use the same block as your seed." or "No copy belongs there.", "#FF9060")
		core.after(0.8, function()
			if core.get_node(pos).name == node.name then core.remove_node(pos) end
		end)
	end
	return true
end)

table.insert(cm.on_dig, function(name, pos)
	local live = cm.region_at(pos)
	if not live then return false end
	local st = byhand[name]
	local own_byhand = st ~= nil and st.seed ~= nil and live == st.live
	local affected = { [key(pos)] = true }
	-- When the digger is not in by-hand mode for this region, copy_to_images will erase the entire orbit.
	if not own_byhand then
		for _, im in ipairs(S.images(live.region, pos.x, pos.y, pos.z)) do
			affected[key(im)] = true
		end
	end
	local owners = {}
	for owner, ost in pairs(byhand) do
		if ost.seed and ost.live == live then owners[#owners + 1] = owner end
	end
	for _, owner in ipairs(owners) do
		local ost = byhand[owner]
		if ost and ost.seed then
			if affected[key(ost.seed)] then
				if owner == name then
					finish(owner, "You removed the seed, so by-hand mode has ended.", "#A0A0A0")
				else
					finish(owner, name .. " removed the seed, so by-hand mode has ended.", "#A0A0A0")
				end
			else
				local changed = false
				for k, e in pairs(ost.expected) do
					if e.done and affected[k] then
						e.done = false
						ost.found = math.max(0, ost.found - 1)
						changed = true
					end
				end
				if changed then hud(owner, progress_text(ost)) end
			end
		end
	end
	if not own_byhand then return false end
	return true
end)

core.register_chatcommand("byhand", {
	params = "[hint|off]",
	description = "Place the copies yourself instead of the region, and have each one checked",
	func = function(name, param)
		param = param:trim()
		if param == "off" then finish(name) return true, "By-hand mode off." end
		if param == "hint" then
			local st = byhand[name]
			if not st or not st.seed then return false, "Start with /byhand, then place a seed block in a region." end
			for _, e in pairs(st.expected) do
				if not e.done then
					core.add_particlespawner({
						amount = 40, time = 3, minpos = vector.subtract(e.pos, 0.4), maxpos = vector.add(e.pos, 0.4),
						minexptime = 0.5, maxexptime = 1, minsize = 2, maxsize = 3, glow = 14,
						texture = "crystalminer_dot.png^[colorize:#FFD700:255", playername = name,
					})
					return true, "One missing copy is sparkling. It comes from " .. e.text .. "."
				end
			end
			return true
		end
		flush_step_jobs(name)
		next_step_seq = next_step_seq + 1
		step_seq[name] = next_step_seq
		byhand[name] = {}
		hud(name, "By hand: place one seed block in a region")
		return true, "By-hand mode: the next block you place in a region is the seed. Then place its copies yourself."
	end,
})

--- Cancels in-flight /step jobs (without stamping remaining copies) and ends seeded /byhand
--- sessions in `live` when a region is cleared or its symmetry changes.
local function reset_region_modes(live, reason)
	if not live then return end
	local step_names = {}
	for pname in pairs(step_jobs) do step_names[#step_names + 1] = pname end
	for _, pname in ipairs(step_names) do
		local jobs = step_jobs[pname]
		if jobs then
			local remaining, cleared_latest = {}, false
			for _, job in ipairs(jobs) do
				if not job.done and job.live == live then
					job.done = true
					if step_seq[pname] == job.seq then cleared_latest = true end
				elseif not job.done then
					remaining[#remaining + 1] = job
				end
			end
			step_jobs[pname] = #remaining > 0 and remaining or nil
			if cleared_latest then
				next_step_seq = next_step_seq + 1
				step_seq[pname] = next_step_seq
				hud(pname, nil)
			end
		end
	end
	local owners = {}
	for owner, st in pairs(byhand) do
		if st.seed and st.live == live then owners[#owners + 1] = owner end
	end
	local msg = reason or (live.area.name .. " changed, so by-hand mode has ended.")
	for _, owner in ipairs(owners) do
		finish(owner, msg, "#A0A0A0")
	end
end
cm.reset_region_modes = reset_region_modes

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	flush_step_jobs(name)
	step_on[name], byhand[name], huds[name], step_seq[name], step_jobs[name] = nil, nil, nil, nil, nil
end)

cm.byhand, cm.step_on = byhand, step_on
