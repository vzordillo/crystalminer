package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local content = require("content")
local B = loadfile("mods/crystalminer/billboard.lua")()
local T = require("testlib")
local WORDS = content.tutor.board

-- The longest texture an entity can carry (object properties are sent with serializeString16); keep a margin, as test_signs.lua does.
local MAX_TEXTURE = 60000

print("billboard")

local function text_of(line)
	local s = {}
	for _, ch in ipairs(line) do s[#s + 1] = string.char(ch[1] < 128 and ch[1] or 63) end
	return table.concat(s)
end

local function exists(path)
	local f = io.open(path, "rb")
	if f then f:close() end
	return f ~= nil
end

T.run("the screen has room for a full answer", function()
	T.ok(B.COLS >= 60, tostring(B.COLS)); T.ok(B.ROWS >= 15, tostring(B.ROWS))
	T.eq(B.FONT.screen.w / 128, B.SIZE.w); T.eq(B.FONT.screen.h / 128, B.SIZE.h)
end)

T.run("lines never pass the edge, and words are not split when they fit", function()
	local lines = B.lines(string.rep("crystallography symmetry ", 20), "w")
	for _, l in ipairs(lines) do T.ok(#l <= B.COLS, tostring(#l)) end
	for _, l in ipairs(lines) do T.ok(text_of(l):match("^%a") and text_of(l):match("%a$"), text_of(l)) end
	local long = B.lines(string.rep("x", B.COLS * 2 + 5), "w")
	T.eq(#long, 3); T.eq(#long[1], B.COLS)
end)

T.run("bold words are highlighted, unknown characters become ?", function()
	local chars = B.inked("A **mirror** here", "w")
	T.eq(chars[1][2], "w"); T.eq(chars[3][2], "y"); T.eq(chars[3][1], string.byte("m")); T.eq(chars[#chars][2], "w")
	T.eq(#chars, #"A mirror here")
	local cps = B.codepoints("4₁ ’x’ 好")
	T.eq(cps[2], 8321)            -- the subscript is in the font
	T.ok(cps[4] == 8217 or cps[4] == 39, tostring(cps[4]))   -- a curly quote stays, or becomes straight if the font lacks it
	T.eq(cps[#cps], 63)
end)

T.run("every glyph the screen can draw exists, in every ink", function()
	for code in pairs(B.FONT.have) do
		if code ~= 32 then
			for _, ink in ipairs(B.FONT.inks) do
				T.ok(exists("mods/crystalminer/textures/crystalminer_px_" .. ink .. "_" .. code .. ".png"), ink .. " " .. code)
			end
		end
	end
	T.ok(exists("mods/crystalminer/textures/crystalminer_billboard_screen.png"))
end)

T.run("idle: the welcome, how to ask, and a word to know", function()
	local rows = B.rows({ mode = "idle", fact = content.glossary[1] }, WORDS)
	T.ok(#rows <= B.ROWS)
	local all = {}
	for _, r in ipairs(rows) do all[#all + 1] = text_of(r) end
	all = table.concat(all, " ")
	T.ok(all:find("Prism", 1, true) and all:find("/ask", 1, true) and all:find("WORDS TO KNOW", 1, true), all)
end)

T.run("an answer renders completely in a single frame without line-by-line typing", function()
	T.eq(B.TYPE_STEP, nil, "line-by-line typing timer removed")
	T.eq(B.TEX_W, 768); T.eq(B.TEX_H, 448)
	T.eq(B.TEX_W * B.TEX_H * 4, 1376256, "halved resolution is 1.31 MB RGBA")
	local st = { mode = "answer", q = "What is a mirror?", a = "A **mirror** plane reflects. " .. string.rep("More words here. ", 12) }
	local rows, done = B.rows(st, WORDS)
	T.ok(done)
	T.ok(#rows >= 6, tostring(#rows))
	T.eq(text_of(rows[1]), WORDS.asked)
end)

T.run("a very long answer ends with where to read the rest, and fits the texture limit", function()
	local long = string.rep("Symmetry operations map a crystal onto itself, with **many** words. ", 40)
	local q = string.rep("Why? ", 60)
	local rows = B.rows({ mode = "answer", q = q, a = long }, WORDS)
	T.eq(#rows, B.ROWS)
	T.ok(text_of(rows[#rows]):find("the rest", 1, true), text_of(rows[#rows]))
	local tex = B.texture(rows, WORDS)
	T.ok(#tex < MAX_TEXTURE, tostring(#tex))
	T.ok(tex:match("^%[combine:1536x896:0,0=crystalminer_billboard_screen%.png:.*%^%[resize:768x448$"), tex:sub(1, 80) .. " ... " .. tex:sub(-30))
	-- Every glyph row y coordinate and header start x coordinate are snapped to even 2-px boundaries for crisp 0.5x resize.
	T.eq(B.MARGIN % 2, 0, "B.MARGIN is even")
	T.eq(B.BODY_TOP % 2, 0, "B.BODY_TOP is even")
	local first_hint_x
	for gx, gy, ink in tex:gmatch(":(%d+),(%d+)=crystalminer_px_([a-z])_%d+%.png") do
		T.eq(tonumber(gy) % 2, 0, "glyph y snapped to 2-px grid: " .. gy)
		if tonumber(gy) < B.BODY_TOP and ink == "g" and not first_hint_x then
			first_hint_x = tonumber(gx)
		end
	end
	T.ok(first_hint_x ~= nil and first_hint_x % 2 == 0, "header hint hx snapped to 2-px grid")
end)

T.run("malformed or truncated UTF-8 never crashes B.codepoints", function()
	for _, bad in ipairs({ "\195", "\226\130", "\240\159\152", "\128\191", "A\255B", "x\195y\128z" }) do
		local cps = B.codepoints(bad)
		T.ok(type(cps) == "table" and #cps >= 1)
	end
	local cps = B.codepoints("A\195B")
	T.eq(cps[1], 65); T.eq(cps[2], 63); T.eq(cps[3], 66)
end)

T.run("billboard_broadcast defaults off, refuses unmoderated prompts, and /clearbillboard resets", function()
	local broadcast = false
	local store = {}
	local mock_storage = {
		get_string = function(_, k) return store[k] or "" end,
		set_string = function(_, k, v) store[k] = v end,
	}
	local cmds, entities, globalsteps = {}, {}, {}
	local cm = {
		content = content,
		GROUND_Y = 0,
		WORLD_VERSION = "26",
		on_build = {},
		SG = { YAW = { n = 0 }, DIR = { n = { x = 0, z = 1 } } },
		node_sounds = function() return {} end,
		load = function(name) return require(name) end,
	}
	local env = setmetatable({ crystalminer = cm, core = {
		get_modpath = function() return "mods/crystalminer" end,
		settings = { get_bool = function(_, k, def)
			if k == "crystalminer.billboard_broadcast" then return broadcast end
			return def
		end },
		deserialize = function(s, safe)
			assert(safe == true, "deserialize must pass safe=true")
			if s == "" then return nil end
			return loadstring(s)()
		end,
		serialize = function(t) return "return { q = " .. string.format("%q", t.q) .. ", a = " .. string.format("%q", t.a) .. " }" end,
		register_chatcommand = function(name, def) cmds[name] = def end,
		register_globalstep = function(fn) globalsteps[#globalsteps + 1] = fn end,
		register_entity = function(name, def) entities[name] = def end,
		register_node = function() end,
		register_lbm = function() end,
	} }, { __index = _G })
	setfenv(assert(loadfile("mods/crystalminer/billboard.lua")), env)({ storage = mock_storage })

	T.eq(cm.storage, nil, "storage stays private")
	cm.billboard_asked("raw secret prompt")
	T.eq(cm.billboard_state().mode, "idle", "off by default")
	cm.billboard_answered("raw secret prompt", "A mirror plane.")
	T.eq(cm.billboard_state().mode, "idle", "still idle when broadcast is off")
	T.eq(store.billboard, nil, "nothing persisted when broadcast is off")

	broadcast = true
	cm.billboard_asked(nil)
	T.eq(cm.billboard_state().mode, "thinking")
	T.eq(cm.billboard_state().q, nil, "unmoderated prompt is not shown while thinking")
	cm.billboard_answered("bad prompt", "I can only help with symmetry, crystals or this world.")
	T.eq(cm.billboard_state().mode, "idle", "off-topic refusal does not pin prompt")
	T.eq(store.billboard, nil)

	cm.billboard_answered("What is m?", "A mirror plane.")
	T.eq(cm.billboard_state().mode, "answer")
	T.eq(cm.billboard_state().reveal, nil, "rendered in one frame")
	T.ok(store.billboard and store.billboard:find("What is m?", 1, true))

	T.ok(cmds.clearbillboard and cmds.clearbillboard.privs.teacher == true, "/clearbillboard requires teacher priv")
	local ok = cmds.clearbillboard.func("teacher")
	T.ok(ok)
	T.eq(cm.billboard_state().mode, "idle")
	T.eq(store.billboard, "")
end)

T.run("a blank line between paragraphs stays a blank line", function()
	local lines = B.lines("First paragraph.\n\nSecond one.", "w")
	T.eq(#lines, 3); T.eq(text_of(lines[1]), "First paragraph."); T.eq(#lines[2], 0); T.eq(text_of(lines[3]), "Second one.")
end)

T.run("thinking: the question and Prism thinking", function()
	local rows = B.rows({ mode = "thinking", q = "What is a glide plane?" }, WORDS)
	T.eq(text_of(rows[2]), "What is a glide plane?")
	T.eq(text_of(rows[#rows]), WORDS.thinking)
end)

T.finish()
