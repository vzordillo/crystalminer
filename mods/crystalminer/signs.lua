-- Signs with real lettering. Luanti has no text on nodes, so a sign is a flat entity whose
-- texture is assembled from glyph images ([combine), rendered from DejaVu Sans, Sans Bold and
-- Sans Condensed Bold by tools/make_glyphs.py, which also writes the width of every glyph to
-- sign_metrics.lua.
--
-- Text: a first line starting with "# " is the title; lines right after it starting with "## " are
-- meta lines (small, bold, in the accent colour); the rest is body text, an empty line a paragraph
-- break. On a banner or a label, everything after the title is a centred subtitle.
--
-- Every format has a fixed width; its height is chosen from the text, in steps of 32 px (a quarter
-- node at 128 px per node), up to the size the format had before (so a sign never grows). A long
-- text falls back to a smaller body size.
--
-- The layout part is pure Lua (tested in tests/test_signs.lua); the entity is registered only
-- when running inside Luanti.

local SG = {}

local M
if core then
	M = (crystalminer and crystalminer.load and crystalminer.load("sign_metrics"))
		or dofile(core.get_modpath("crystalminer") .. "/sign_metrics.lua")
else
	M = require("sign_metrics")
end
SG.METRICS = M

SG.PX = 128   -- texture px per node
SG.STEP = 32  -- heights are multiples of this

-- x0: left edge of the text; pr: right padding; top/bottom: padding (top includes a top bar);
-- after: space between the title block and the body; pgap: extra space for an empty line.
SG.FORMATS = {
	board = { w = 768, minh = 256, maxh = 576, title = "b34", meta = "b17", body = { "r20", "r18", "r16" },
		x0 = 48, pr = 48, top = 40, bottom = 38, rule = { w = 72, h = 4, above = 10, below = 16 }, pgap = 12 },
	panel = { w = 576, minh = 192, maxh = 384, title = "b26", meta = "b17", body = { "r20", "r18" },
		x0 = 40, pr = 32, top = 26, bottom = 28, after = 8, pgap = 10, bar = "left" },
	plaque = { w = 384, minh = 128, maxh = 192, title = "b26", meta = "b17", body = { "r18", "r16" },
		x0 = 30, pr = 22, top = 16, bottom = 18, after = 4, pgap = 6, bar = "left" },
	banner = { w = 768, minh = 160, maxh = 192, title = { "b52", "c44" }, sub = "r24", pad = 40, vpad = 24, bar = 8, centred = true },
	label = { w = 192, minh = 96, maxh = 96, title = { "b34" }, sub = "r16", pad = 8, vpad = 4, bar = 6, centred = true },
}

local KNOWN = M.r20.adv

--- UTF-8 string to a list of code points; unknown or malformed bytes become "?".
function SG.codepoints(s)
	if type(s) ~= "string" then return {} end
	local out, i, len = {}, 1, #s
	while i <= len do
		local b = s:byte(i)
		local c, n
		if b < 0x80 then
			c, n = b, 1
		elseif b < 0xC0 then
			c, n = 63, 1
		elseif b < 0xE0 then
			local b2 = s:byte(i + 1)
			if b2 and b2 >= 0x80 and b2 < 0xC0 then
				c, n = (b % 0x20) * 64 + (b2 % 64), 2
			else
				c, n = 63, 1
			end
		elseif b < 0xF0 then
			local b2, b3 = s:byte(i + 1), s:byte(i + 2)
			if b2 and b2 >= 0x80 and b2 < 0xC0 and b3 and b3 >= 0x80 and b3 < 0xC0 then
				c, n = (b % 0x10) * 4096 + (b2 % 64) * 64 + (b3 % 64), 3
			else
				c, n = 63, 1
			end
		elseif b < 0xF8 then
			local b2, b3, b4 = s:byte(i + 1), s:byte(i + 2), s:byte(i + 3)
			if b2 and b2 >= 0x80 and b2 < 0xC0 and b3 and b3 >= 0x80 and b3 < 0xC0
				and b4 and b4 >= 0x80 and b4 < 0xC0 then
				c, n = 63, 4
			else
				c, n = 63, 1
			end
		else
			c, n = 63, 1
		end
		out[#out + 1] = KNOWN[c] and c or 63
		i = i + n
	end
	return out
end

--- Code points of one word, with typography: ' becomes an opening or closing quote, and a hyphen
-- before a digit (m-3m, -4) a minus sign.
local function word_cps(word)
	local cps = SG.codepoints(word)
	for i, c in ipairs(cps) do
		if c == 39 then
			cps[i] = (i == 1 or cps[i - 1] == 40) and 8216 or 8217
		elseif c == 45 and cps[i + 1] and cps[i + 1] >= 48 and cps[i + 1] <= 57 then
			cps[i] = 8722
		end
	end
	return cps
end

--- Width in px of a run of code points in a glyph set.
function SG.measure(set, cps)
	local m, w = M[set], 0
	for i, c in ipairs(cps) do
		w = w + m.adv[c] + (i > 1 and m.track or 0)
	end
	return w
end

--- Wraps a paragraph into lines no wider than maxw px. Returns a list of { cps, width }.
local function wrap(set, para, maxw)
	local m = M[set]
	local space = m.adv[32] + m.track
	local lines, line, w = {}, {}, 0
	for word in para:gmatch("%S+") do
		local cps = word_cps(word)
		local ww = SG.measure(set, cps)
		if #line > 0 and w + space + m.track + ww > maxw then
			lines[#lines + 1] = { cps = line, w = w }
			line, w = {}, 0
		end
		if #line > 0 then
			line[#line + 1] = 32
			w = w + space + m.track
		end
		for _, c in ipairs(cps) do line[#line + 1] = c end
		w = w + ww
	end
	if #line > 0 then lines[#lines + 1] = { cps = line, w = w } end
	return lines
end
SG.wrap = wrap

--- Wraps a sign title and rebalances 2-line wraps when line 2 is a single short word (< 35% of maxw),
-- splitting closer to the midpoint without increasing the line count.
local function wrap_title(set, title, maxw)
	local lines = wrap(set, title, maxw)
	if #lines ~= 2 or math.floor(lines[2].w) >= 0.35 * maxw then return lines end
	for _, c in ipairs(lines[2].cps) do
		if c == 32 then return lines end
	end
	local words = {}
	for word in title:gmatch("%S+") do
		words[#words + 1] = word_cps(word)
	end
	if #words < 3 then return lines end
	local function build_line(a, b)
		local cps = {}
		for i = a, b do
			if i > a then cps[#cps + 1] = 32 end
			for _, c in ipairs(words[i]) do cps[#cps + 1] = c end
		end
		return { cps = cps, w = SG.measure(set, cps) }
	end
	local best, best_diff = lines, math.abs(lines[1].w - lines[2].w)
	for k = 1, #words - 1 do
		local l1, l2 = build_line(1, k), build_line(k + 1, #words)
		if l1.w <= maxw and l2.w <= maxw then
			local diff = math.abs(l1.w - l2.w)
			if diff < best_diff then
				best, best_diff = { l1, l2 }, diff
			end
		end
	end
	return best
end
SG.wrap_title = wrap_title

--- Splits sign text into title, meta lines and body paragraphs ("" = an empty line).
local function parse(text)
	local title, meta, paras = nil, {}, {}
	local stage = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		if stage == 0 and line:sub(1, 2) == "# " then
			title, stage = line:sub(3), 1
		elseif stage <= 1 and line:sub(1, 3) == "## " then
			meta[#meta + 1], stage = line:sub(4), 1
		else
			stage = 2
			if line:sub(1, 3) == "## " then line = line:sub(4) elseif line:sub(1, 2) == "# " then line = line:sub(3) end
			paras[#paras + 1] = line
		end
	end
	while paras[#paras] == "" do paras[#paras] = nil end
	return title, meta, paras
end
SG.parse = parse

local function snap(h) return math.ceil(h / SG.STEP) * SG.STEP end

-- Adds the glyphs of one line to parts (and optionally to a secondary bucket). y is the top of the line box.
local function draw_line(parts, set, cps, x, y, bucket)
	local m = M[set]
	local gy = y + math.floor((m.lh - m.h) / 2)
	local pen = x
	for _, c in ipairs(cps) do
		local xo = m.xoff[c]
		if xo then
			local entry = (math.floor(pen + 0.5) + xo) .. "," .. gy .. "=crystalminer_" .. set .. "_" .. c .. ".png"
			parts[#parts + 1] = entry
			if bucket then bucket[#bucket + 1] = entry end
		end
		pen = pen + m.adv[c] + m.track
	end
end

-- Layout of a board, panel or plaque with one body set. Returns parts (without the background),
-- the height, whether the text fits, optional rule coordinates, non-meta glyph parts, and meta glyph parts.
local function layout_block(f, text, body)
	local title, meta, paras = parse(text)
	local maxw = f.w - f.x0 - f.pr
	local plan, y, fits = {}, f.top, true
	local function add(set, lines)
		for _, l in ipairs(lines) do
			if l.w > maxw then fits = false end
			plan[#plan + 1] = { set, l.cps, y }
			y = y + M[set].lh
		end
	end
	if title then add(f.title, wrap_title(f.title, title, maxw)) end
	if #meta > 0 then y = y + 2 end
	for _, m in ipairs(meta) do add(f.meta, wrap(f.meta, m, maxw)) end
	local rule_y
	if f.rule and title then
		y = y + f.rule.above
		rule_y = y
		y = y + f.rule.h + f.rule.below
	elseif title or #meta > 0 then
		y = y + f.after
	end
	for _, p in ipairs(paras) do
		if p == "" then y = y + f.pgap else add(body, wrap(body, p, maxw)) end
	end
	local content = y + f.bottom
	local h = math.max(f.minh, snap(content))
	if h > f.maxh then fits = false end
	local shift = math.floor((math.min(h, f.maxh) - content) / 2)
	if shift < 0 then shift = 0 end
	local parts, text_parts, meta_parts = {}, {}, {}
	local rule_pos
	if rule_y then
		rule_pos = f.x0 .. "," .. (rule_y + shift)
		parts[#parts + 1] = rule_pos .. "=crystalminer_sign_rule.png"
	end
	for _, p in ipairs(plan) do
		draw_line(parts, p[1], p[2], f.x0, p[3] + shift, p[1] == f.meta and meta_parts or text_parts)
	end
	return parts, math.min(h, f.maxh), fits, rule_pos, text_parts, meta_parts
end

-- Layout of a banner or a label: a centred title (in the first set it fits in, else wrapped in
-- the last) and a centred subtitle.
local function layout_centred(f, text)
	local title, meta, paras = parse(text)
	local sub = {}
	for _, m in ipairs(meta) do sub[#sub + 1] = m end
	for _, p in ipairs(paras) do if p ~= "" then sub[#sub + 1] = p end end
	local maxw = f.w - 2 * f.pad
	local tset, tlines = f.title[#f.title], nil
	for _, set in ipairs(f.title) do
		local cps = {}
		for _, l in ipairs(wrap(set, title or "", 1e9)) do cps = l.cps end
		if SG.measure(set, cps) <= maxw then
			tset, tlines = set, { { cps = cps, w = SG.measure(set, cps) } }
			break
		end
	end
	tlines = tlines or wrap_title(tset, title or "", maxw)
	local slines = #sub > 0 and wrap(f.sub, table.concat(sub, " "), maxw) or {}
	local gap = #slines > 0 and 6 or 0
	local content = #tlines * M[tset].lh + gap + #slines * M[f.sub].lh
	local h = f.minh
	if content > h - f.bar - 2 * f.vpad then h = snap(content + f.bar + 2 * f.vpad) end
	local fits = h <= f.maxh
	h = math.min(h, f.maxh)
	local y = math.floor((h - f.bar - content) / 2)
	if f.minh == f.maxh then y = math.max(0, y) end
	local parts, title_parts, sub_parts = {}, {}, {}
	for _, l in ipairs(tlines) do
		if l.w > maxw then fits = false end
		draw_line(parts, tset, l.cps, (f.w - l.w) / 2, y, title_parts)
		y = y + M[tset].lh
	end
	y = y + gap
	for _, l in ipairs(slines) do
		if l.w > maxw then fits = false end
		draw_line(parts, f.sub, l.cps, (f.w - l.w) / 2, y, sub_parts)
		y = y + M[f.sub].lh
	end
	if y + f.bar > h then fits = false end
	return parts, h, fits, title_parts, sub_parts
end

SG.GLOW = { day = 5, night = 9, picture_day = 4, picture_night = 7 }

--- Resolves the adaptive sign theme ("night" or "day") for a Luanti time-of-day in [0, 1].
function SG.theme_for_time(tod)
	if type(tod) == "number" and (tod < 0.21 or tod > 0.79) then
		return "night"
	end
	return "day"
end

--- Computes glyph layout for a sign format and text without theme/tier decoration.
function SG.layout(format, text)
	local f = SG.FORMATS[format]
	local parts, h, fits, rule_pos, text_parts, meta_parts, sub_parts
	if f.centred then
		parts, h, fits, text_parts, sub_parts = layout_centred(f, text)
		meta_parts = {}
	else
		for _, body in ipairs(f.body) do
			parts, h, fits, rule_pos, text_parts, meta_parts = layout_block(f, text, body)
			if fits then break end
		end
	end
	return parts, h, fits, rule_pos, text_parts, meta_parts, sub_parts
end

--- Texture string for a sign, whether the text fitted, and the size in px.
-- opts.tier (1 to 4) colours the side bar of a panel or plaque (or bottom bar of a banner).
-- opts.theme == "night" builds a Luanti-native adaptive obsidian-navy night texture with
-- luminous champagne-ivory body/title text, warm champagne-gold centred subtitles, and glowing
-- cyan meta lines (zero extra glyph PNGs).
-- Daylight (default) always returns a pure [combine:... recipe for web/cmdump compatibility.
function SG.texture(format, text, opts)
	local f = SG.FORMATS[format]
	local parts, h, fits, rule_pos, text_parts, meta_parts, sub_parts = SG.layout(format, text)
	local tier_parts = {}
	if opts and opts.tier and f.bar == "left" then
		local t = math.min(opts.tier, 4)
		for y = 0, h - 1, SG.STEP do
			tier_parts[#tier_parts + 1] = "0," .. y .. "=crystalminer_sign_bar_" .. t .. ".png"
		end
	elseif opts and opts.tier and f.centred and f.bar == 8 then
		local t = math.min(opts.tier, 4)
		for x = 0, f.w - 1, SG.STEP do
			tier_parts[#tier_parts + 1] = x .. "," .. (h - f.bar) .. "=crystalminer_sign_hbar_" .. t .. ".png"
		end
	end
	if opts and opts.theme == "night" then
		local size = f.w .. "x" .. h
		local layers = { "crystalminer_nsign_" .. format .. "_" .. h .. ".png" }
		if #tier_parts > 0 then
			layers[#layers + 1] = "([combine:" .. size .. ":" .. table.concat(tier_parts, ":") .. ")"
		end
		if rule_pos then
			layers[#layers + 1] = "([combine:" .. size .. ":" .. rule_pos .. "=crystalminer_nsign_rule.png)"
		end
		if #text_parts > 0 then
			layers[#layers + 1] = "([combine:" .. size .. ":" .. table.concat(text_parts, ":") .. "^[colorize:#F5F0E4:255)"
		end
		if sub_parts and #sub_parts > 0 then
			layers[#layers + 1] = "([combine:" .. size .. ":" .. table.concat(sub_parts, ":") .. "^[colorize:#D8C49A:255)"
		end
		if #meta_parts > 0 then
			layers[#layers + 1] = "([combine:" .. size .. ":" .. table.concat(meta_parts, ":") .. "^[colorize:#7ADCE6:255)"
		end
		return table.concat(layers, "^"), fits, f.w, h
	end
	local head = { "[combine:" .. f.w .. "x" .. h .. ":0,0=crystalminer_sign_" .. format .. "_" .. h .. ".png" }
	for _, p in ipairs(tier_parts) do head[#head + 1] = p end
	for _, p in ipairs(parts) do head[#head + 1] = p end
	return table.concat(head, ":"), fits, f.w, h
end

-- Yaw that makes a sign face each direction (towards the reader).
SG.YAW = { n = 0, w = math.pi / 2, s = math.pi, e = 3 * math.pi / 2 }
SG.DIR = { n = { x = 0, z = 1 }, s = { x = 0, z = -1 }, e = { x = 1, z = 0 }, w = { x = -1, z = 0 } }

if not core then return SG end

---------------------------------------------------------------------------- the entity

crystalminer.sign_validators = crystalminer.sign_validators or {}

local active_signs = setmetatable({}, { __mode = "k" })
local theme_override = "auto"
local last_theme = nil

--- Returns the active sign theme ("day" or "night"), respecting any /signtheme override.
function SG.current_theme()
	if theme_override == "day" or theme_override == "night" then
		return theme_override
	end
	if core.get_timeofday then
		return SG.theme_for_time(core.get_timeofday())
	end
	return "day"
end

local function apply_sign_visual(self, theme)
	local d = self.data
	if not d or not self.object then return end
	theme = theme or SG.current_theme()
	if d.picture then
		local glow = (theme == "night") and SG.GLOW.picture_night or SG.GLOW.picture_day
		self.object:set_properties({
			textures = { d.picture, "crystalminer_sign_back.png" },
			visual_size = { x = d.w, y = d.h },
			glow = glow,
		})
		self._theme = theme
		return
	end
	local opts = { theme = theme }
	if type(d.opts) == "table" then
		for k, v in pairs(d.opts) do
			if k ~= "theme" then opts[k] = v end
		end
	end
	local tex, _, w, h = SG.texture(d.format, type(d.text) == "string" and d.text or "", opts)
	local glow = (theme == "night") and SG.GLOW.night or SG.GLOW.day
	self.object:set_properties({
		textures = { tex, "crystalminer_sign_back.png" },
		visual_size = { x = w / SG.PX, y = h / SG.PX },
		glow = glow,
	})
	self._theme = theme
end

--- Refreshes all tracked active signs to match SG.current_theme() and prunes removed signs.
function SG.refresh_all_signs(force)
	local theme = SG.current_theme()
	last_theme = theme
	local updated = 0
	for e in pairs(active_signs) do
		local obj = e.object
		if not obj or not e.data or (obj.get_pos and not obj:get_pos()) then
			active_signs[e] = nil
		elseif force or e._theme ~= theme then
			apply_sign_visual(e, theme)
			updated = updated + 1
		end
	end
	return updated, theme
end

--- Sets the theme override ("auto", "day", or "night") and refreshes active signs immediately.
function SG.set_theme_override(mode)
	local m = type(mode) == "string" and mode:match("^%s*(.-)%s*$"):lower() or ""
	if m ~= "auto" and m ~= "day" and m ~= "night" then
		return false, "Usage: /signtheme [auto|day|night]"
	end
	theme_override = m
	local _, active = SG.refresh_all_signs(false)
	return true, theme_override, active
end

core.register_entity("crystalminer:sign", {
	initial_properties = {
		visual = "upright_sprite", textures = { "crystalminer_blank.png", "crystalminer_blank.png" },
		physical = false, pointable = false, static_save = true, visual_size = { x = 1, y = 1 },
		glow = SG.GLOW.day,
	},
	on_activate = function(self, staticdata)
		local d = (type(staticdata) == "string" and staticdata ~= "") and core.deserialize(staticdata, true) or nil
		-- A sign from an earlier build of the world removes itself: signs far from players are
		-- stored, not active, so a rebuild cannot find them to replace them.
		local known = type(d) == "table" and (SG.FORMATS[d.format] or (type(d.picture) == "string" and type(d.w) == "number" and type(d.h) == "number"))
		if not known or d.v ~= crystalminer.WORLD_VERSION then
			self.object:remove()
			return
		end
		if type(d.opts) == "table" and d.opts.holo_pedestal then
			local generation = crystalminer.hologram_generations and crystalminer.hologram_generations[d.opts.holo_pedestal]
			if generation ~= d.opts.holo_gen then self.object:remove(); return end
		end
		for _, validator in ipairs(crystalminer.sign_validators or {}) do
			if validator(self, d) == false then
				self.object:remove()
				return
			end
		end
		self.data = d
		local theme = SG.current_theme()
		if last_theme == nil then last_theme = theme end
		active_signs[self] = true
		apply_sign_visual(self, theme)
	end,
	on_deactivate = function(self)
		active_signs[self] = nil
	end,
	get_staticdata = function(self) return core.serialize(self.data) end,
})

if core.register_globalstep then
	local theme_timer = 0
	core.register_globalstep(function(dtime)
		theme_timer = theme_timer + (dtime or 0)
		if theme_timer < 2.0 then return end
		theme_timer = 0
		local theme = SG.current_theme()
		if theme ~= last_theme then
			SG.refresh_all_signs(false)
		end
	end)
end

if core.register_chatcommand then
	core.register_chatcommand("signtheme", {
		params = "[auto | day | night]",
		description = "Inspect or switch adaptive day/night signage theme (teachers to change)",
		func = function(name, param)
			local mode = ((type(param) == "string" and param or ""):match("^%s*(.-)%s*$") or ""):lower()
			if mode == "" then
				return true, "Sign theme: " .. theme_override .. " (active: " .. SG.current_theme() .. "). Use /signtheme auto|day|night."
			end
			local allowed = true
			if crystalminer and crystalminer.is_teacher then
				allowed = crystalminer.is_teacher(name)
			elseif core.check_player_privs then
				allowed = core.check_player_privs(name, { teacher = true })
			end
			if not allowed then
				return false, "Only teachers can change the server sign theme."
			end
			local ok, a, b = SG.set_theme_override(mode)
			if not ok then
				return false, a
			end
			return true, "Sign theme set to " .. a .. " (active: " .. b .. ")."
		end,
	})
end

--- Places a sign whose centre is at pos, facing dir ("n", "e", "s" or "w"). Removes any sign
-- already within half a node of that spot, so rebuilding never doubles them. opts: see SG.texture.
function SG.place(pos, dir, format, text, opts)
	for _, obj in ipairs(core.get_objects_inside_radius(pos, 0.6)) do
		local e = obj:get_luaentity()
		if e and e.name == "crystalminer:sign" then obj:remove() end
	end
	local obj = core.add_entity(pos, "crystalminer:sign",
		core.serialize({ format = format, text = text, opts = opts, v = crystalminer.WORLD_VERSION }))
	if obj then obj:set_yaw(SG.YAW[dir]) end
	return obj
end

--- A framed picture (a texture) whose centre is at pos, facing dir, w by h nodes.
function SG.place_picture(pos, dir, texture, w, h)
	for _, obj in ipairs(core.get_objects_inside_radius(pos, 0.6)) do
		local e = obj:get_luaentity()
		if e and e.name == "crystalminer:sign" then obj:remove() end
	end
	local obj = core.add_entity(pos, "crystalminer:sign",
		core.serialize({ picture = texture, w = w, h = h, v = crystalminer.WORLD_VERSION }))
	if obj then obj:set_yaw(SG.YAW[dir]) end
	return obj
end

--- A sign on the face of a wall node: wall is the node, dir the side it faces.
function SG.on_wall(wall, dir, format, text, dy, opts)
	local d = SG.DIR[dir]
	local p = { x = wall.x + d.x * 0.52, y = wall.y + (dy or 0), z = wall.z + d.z * 0.52 }
	return SG.place(p, dir, format, text, opts)
end

return SG
