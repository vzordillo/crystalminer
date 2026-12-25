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
local next_wrong_seq = 0

local function key(p) return p.x .. "," .. p.y .. "," .. p.z end

local function plural(n, one, many)
	return n .. " " .. (n == 1 and one or (many or (one .. "s")))
end

local function is_hidden_unsolved(name, live)
	if cm.is_hidden_unsolved then return cm.is_hidden_unsolved(name, live) end
	if not live or not live.area or not live.area.hidden then return false end
	local p = cm.progress and cm.progress(name) or nil
	local qid = (live.area.id or "mystery_lab") .. "." .. tostring(live.area.tier or 4) .. ".0"
	return not (p and p.answered and p.answered[qid])
end

local function hud_bg_scale(text)
	local max_len, lines = 0, 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		lines = lines + 1
		if #line > max_len then max_len = #line end
	end
	return {
		x = math.max(18, math.min(54, math.ceil((max_len * 10 + 36) / 16))),
		y = math.max(2.5, lines * 1.8 + 1.0),
	}
end

local function hud(name, text)
	local player = core.get_player_by_name(name)
	if not player then
		if not text then huds[name] = nil end
		return
	end
	local cur = huds[name]
	if cur then
		if text then
			if cur.bg then player:hud_change(cur.bg, "scale", hud_bg_scale(text)) end
			player:hud_change(cur.text, "text", text)
			return
		end
		if cur.bg then player:hud_remove(cur.bg) end
		player:hud_remove(cur.text)
		huds[name] = nil
		return
	end
	if not text then return end
	local bg_id = player:hud_add({
		hud_elem_type = "image", type = "image", position = { x = 0.5, y = 0.12 }, alignment = { x = 0, y = 0 },
		scale = hud_bg_scale(text), text = "crystalminer_hud_bg.png", z_index = 89,
	})
	local text_id = player:hud_add({
		hud_elem_type = "text", type = "text", position = { x = 0.5, y = 0.12 }, alignment = { x = 0, y = 0 },
		text = text, number = 0xFFFFFF, size = { x = 1.4, y = 0 }, z_index = 90,
	})
	huds[name] = { bg = bg_id, text = text_id }
end

local function is_solid_node(name)
	if name == "air" or name == "ignore" then return false end
	local reg = core.registered_nodes
	local def = reg and reg[name]
	return not def or def.walkable ~= false
end

--- Moves any connected player whose hitbox overlaps newly placed blocks up to the first free space,
--- placing feet flush at y - 0.5 so heads never jam into ceilings.
local function relocate_trapped(changed)
	if cm.free_trapped_players then
		cm.free_trapped_players(changed)
		return
	end
	local eps = 1e-4
	for _, player in ipairs(core.get_connected_players and core.get_connected_players() or {}) do
		local raw = player:get_pos()
		if raw then
			local x0 = math.floor(raw.x - 0.3 + eps + 0.5)
			local x1 = math.floor(raw.x + 0.3 - eps + 0.5)
			local y0 = math.floor(raw.y + eps + 0.5)
			local y1 = math.floor(raw.y + 1.7 - eps + 0.5)
			local z0 = math.floor(raw.z - 0.3 + eps + 0.5)
			local z1 = math.floor(raw.z + 0.3 - eps + 0.5)
			local hit = false
			for x = x0, x1 do
				for y = y0, y1 do
					for z = z0, z1 do
						if changed[x .. "," .. y .. "," .. z] then hit = true; break end
					end
					if hit then break end
				end
				if hit then break end
			end
			if hit then
				for y = y0, y0 + 40 do
					local clear = true
					for x = x0, x1 do
						for z = z0, z1 do
							if is_solid_node(core.get_node({ x = x, y = y, z = z }).name)
								or is_solid_node(core.get_node({ x = x, y = y + 1, z = z }).name) then
								clear = false; break
							end
						end
						if not clear then break end
					end
					if clear then
						player:set_pos({ x = raw.x, y = y - 0.5, z = raw.z })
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
	next_step_seq = next_step_seq + 1
	local seq = next_step_seq
	step_seq[name] = seq
	if #ims == 0 then
		hud(name, "Fixed point: every symmetry move maps this block onto itself (0 extra copies)")
		say(name, "This block sits on every symmetry element here, so all moves map it right back onto itself — try placing a block off-centre to see copies appear!", "#80E0FF")
		core.after(3.5, function()
			if step_seq[name] == seq and not byhand[name] then hud(name, nil) end
		end)
		return true
	end
	local hide_ops = is_hidden_unsolved(name, live)
	local dt = #ims > 12 and 0.25 or 0.7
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
			if cm.sound then cm.sound("crystalminer_copy", name) end
			job.placed = math.max(job.placed, i)
			relocate_trapped({ [key(p)] = true })
			if step_seq[name] == seq then
				local label = hide_ops and "a hidden symmetry move (watch how it moved!)" or im.text
				hud(name, "Copy " .. i .. " of " .. #ims .. ": " .. label)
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

local function clear_pending_wrong(st, remove_nodes)
	if not st or not st.pending_wrong then return end
	local pw = st.pending_wrong
	st.pending_wrong = nil
	if not remove_nodes then return end
	if cm.load_region and st.live and st.live.region then cm.load_region(st.live.region) end
	for _, entry in pairs(pw) do
		if core.get_node(entry.pos).name == entry.name then
			core.remove_node(entry.pos)
		end
	end
end

local function cancel_pending_wrong_in(live, affected)
	if not live then return end
	for _, ost in pairs(byhand) do
		if ost.live == live and ost.pending_wrong then
			for k in pairs(affected) do
				ost.pending_wrong[k] = nil
			end
		end
	end
end

local function finish(name, text, colour)
	local st = byhand[name]
	byhand[name] = nil
	clear_pending_wrong(st, true)
	hud(name, nil)
	if text then say(name, text, colour) end
end

local function check_byhand_access(name)
	local st = byhand[name]
	if not st or not st.live then return end
	if cm.unlocked and not cm.unlocked(name, st.live) then
		finish(name, st.live.area.name .. " is locked now, so by-hand mode has ended.", "#A0A0A0")
	end
end
cm.check_byhand_access = check_byhand_access

if cm.on_tier_changed then
	table.insert(cm.on_tier_changed, function(name)
		check_byhand_access(name)
	end)
end

table.insert(cm.on_area, function(name, _, live)
	if step_jobs[name] then flush_step_jobs(name, live) end
	local st = byhand[name]
	if st and st.seed and st.live ~= live then
		finish(name, "You left " .. st.live.area.name .. ", so by-hand mode has ended. Type /byhand whenever you want to try again.", "#A0A0A0")
	end
end)

core.register_chatcommand("step", {
	params = "[on|off]",
	description = "Make copies appear one at a time, each with the operation that made it",
	func = function(name, param)
		param = param:trim():lower()
		if param == "" then
			param = step_on[name] and "off" or "on"
		elseif param ~= "on" and param ~= "off" then
			return false, "Usage: /step [on|off]"
		end
		step_on[name] = param == "on" or nil
		if not step_on[name] then flush_step_jobs(name) end
		return true, step_on[name] and "Step mode is on — place a block in any region to watch each copy appear one by one with its symmetry move!"
			or "Step mode is off — copies will appear all at once again."
	end,
})

---------------------------------------------------------------------------- by-hand mode

local function progress_text(st)
	return "By hand in " .. st.live.area.name .. ": " .. st.found .. " of " .. st.total .. " copies placed"
end

-- First in the list, so a by-hand seed is not taken for a block to predict.
table.insert(cm.on_place, 1, function(name, pos, node)
	local live = cm.region_at(pos)
	local st = byhand[name]
	if live then
		-- Cancel any pending wrong-block removal timers whose coordinates overlap this placement
		-- (or its full symmetric orbit when a non-/byhand player places here), preventing a
		-- delayed timer from punching a hole in another player's valid orbit.
		local has_pending = false
		for _, ost in pairs(byhand) do
			if ost.live == live and ost.pending_wrong and next(ost.pending_wrong) ~= nil then
				has_pending = true
				break
			end
		end
		if has_pending then
			local affected = { [key(pos)] = true }
			if not st or (st.seed and st.live ~= live) then
				for _, im in ipairs(S.images(live.region, pos.x, pos.y, pos.z)) do
					affected[key(im)] = true
				end
			end
			cancel_pending_wrong_in(live, affected)
		end
	end
	if not st then return false end
	if not live then return false end
	if not st.seed then
		local ims = described_images(live, pos)
		if #ims == 0 then
			say(name, "That spot is fixed by every symmetry move here, so it makes no extra copies. Try placing your seed slightly off-centre!", "#FFFF60")
			return true
		end
		st.live, st.seed, st.node, st.expected, st.found, st.total = live, pos, node, {}, 0, #ims
		for _, im in ipairs(ims) do st.expected[key(im)] = { pos = { x = im.x, y = im.y, z = im.z }, text = im.text } end
		if cm.sound then cm.sound("crystalminer_copy", name) end
		say(name, "Seed placed! " .. live.area.name .. " (" .. live.symbol .. ") makes " .. plural(#ims, "copy", "copies")
			.. " of it — try placing them yourself with the same block. Type /byhand hint anytime for a sparkle!", "#40C0FF")
		hud(name, progress_text(st))
		return true
	end
	if live ~= st.live then return false end
	local e = st.expected[key(pos)]
	local hide_ops = is_hidden_unsolved(name, st.live)
	if e and not e.done and node.name == st.node.name then
		e.done = true
		st.found = st.found + 1
		if cm.sound then cm.sound("crystalminer_right", name) end
		if hide_ops then
			say(name, core.colorize("#60FF60", "Nice! ") .. "That copy belongs right there — watch how it relates to your seed.")
		else
			say(name, core.colorize("#60FF60", "Spot on: ") .. e.text .. ".")
		end
		if st.found == st.total then
			local done_msg = hide_ops
				and ("All " .. st.total .. " copies are in place! You matched every move of this hidden symmetry. Ready to test your guess with /quiz?")
				or ("All " .. st.total .. " copies are in place! You matched every move of " .. st.live.symbol .. ". Type /byhand to try another seed.")
			finish(name, done_msg, "#60FF60")
		else
			hud(name, progress_text(st))
		end
	else
		if cm.sound then cm.sound("crystalminer_wrong", name) end
		say(name, e and "Right spot! Swap to the same block colour as your seed to lock it in."
			or "Not quite — no copy lands there. Follow the glowing symmetry markers, or type /byhand hint for a sparkle!", "#FF9060")
		local p = { x = pos.x, y = pos.y, z = pos.z }
		local pk = key(p)
		local nname = node.name
		next_wrong_seq = next_wrong_seq + 1
		local wtok = next_wrong_seq
		st.pending_wrong = st.pending_wrong or {}
		st.pending_wrong[pk] = { pos = p, name = nname, token = wtok }
		core.after(0.8, function()
			if byhand[name] ~= st or not st.pending_wrong then return end
			local entry = st.pending_wrong[pk]
			if not entry or entry.token ~= wtok then return end
			st.pending_wrong[pk] = nil
			if core.get_node(p).name == nname then core.remove_node(p) end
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
	-- Cancel any in-flight /step jobs whose orbit intersects the dug block(s) so digging and
	-- quickly replacing the same colour never lets an old job stamp out-of-order copies.
	local step_names = {}
	for pname in pairs(step_jobs) do step_names[#step_names + 1] = pname end
	for _, pname in ipairs(step_names) do
		local jobs = step_jobs[pname]
		if jobs then
			local cleared_latest = false
			for _, job in ipairs(jobs) do
				if not job.done and job.live == live then
					local hit = affected[key(job.pos)] == true
					if not hit then
						for _, im in ipairs(job.ims) do
							if affected[key(im)] then hit = true; break end
						end
					end
					if hit then
						job.done = true
						if step_seq[pname] == job.seq then cleared_latest = true end
					end
				end
			end
			prune_step_jobs(pname)
			if cleared_latest then
				next_step_seq = next_step_seq + 1
				step_seq[pname] = next_step_seq
				if not byhand[pname] then hud(pname, nil) end
			end
		end
	end
	cancel_pending_wrong_in(live, affected)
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
		param = param:trim():lower()
		if param == "off" then finish(name) return true, "By-hand mode is off." end
		if param == "hint" then
			local st = byhand[name]
			if not st or not st.seed then return false, "Start with /byhand, then place a seed block in a region first!" end
			for _, e in pairs(st.expected) do
				if not e.done then
					core.add_particlespawner({
						amount = 40, time = 3, minpos = vector.subtract(e.pos, 0.4), maxpos = vector.add(e.pos, 0.4),
						minexptime = 0.5, maxexptime = 1, minsize = 2, maxsize = 3, glow = 14,
						texture = "crystalminer_dot.png^[colorize:#FFD700:255", playername = name,
					})
					if is_hidden_unsolved(name, st.live) then
						return true, "Look for the gold sparkles! One missing copy sits right there — watch how it relates to your seed."
					end
					return true, "Look for the gold sparkles! That missing copy comes from " .. e.text .. "."
				end
			end
			return true
		end
		if param ~= "" and param ~= "on" and param ~= "start" then
			return false, "Usage: /byhand [hint|off]"
		end
		flush_step_jobs(name)
		next_step_seq = next_step_seq + 1
		step_seq[name] = next_step_seq
		clear_pending_wrong(byhand[name], true)
		byhand[name] = {}
		hud(name, "By hand: place one seed block in a region")
		return true, "By-hand mode is ready! Place one seed block in a region, then try placing its symmetry copies yourself."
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
	clear_pending_wrong(byhand[name], true)
	step_on[name], byhand[name], huds[name], step_seq[name], step_jobs[name] = nil, nil, nil, nil, nil
end)

cm.byhand, cm.step_on = byhand, step_on
