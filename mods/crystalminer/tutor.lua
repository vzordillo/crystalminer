-- The in-game tutor, over raw HTTP: the Claude API (default) or any OpenAI-compatible server, such
-- as Ollama running a free open-source model locally (see "Providers" below).
--
-- The model only explains and translates. /ask answers from the reviewed text in content.lua;
-- /symmetry only picks a point-group symbol, which the symmetry engine then checks.
--
-- Loaded with loadfile(...)(symmetry, content[, guides, sculptures]).

local S, content, guides, sculptures = ...
if not guides then
	local ok, g = pcall(require, "guides")
	if ok and type(g) == "table" then guides = g end
end
if not sculptures then
	local ok, sc = pcall(require, "sculptures")
	if ok and type(sc) == "table" then sculptures = sc end
end

local T = {}

-- Verified against https://platform.claude.com/docs/en/models/overview (October 2026).
T.MODEL = "claude-opus-5-5"
T.URL = "https://api.anthropic.com/v1/messages"
-- Hard cap on output per request (thinking plus reply). Opus 5.5 always thinks a little, even at
-- low effort; 4096 leaves ample room for an 80-word answer while bounding the cost of one request.
T.MAX_TOKENS = 4096

-- Cost and abuse limits.
T.COOLDOWN = 20        -- seconds between requests from one player
T.MAX_IN_FLIGHT = 6    -- default requests waiting for the API at once, across the whole server
T.MAX_CHARS = 300      -- longest question or description a player may send
T.RETRY_BUDGET = 90    -- maximum wall-clock seconds across retry attempts inside one limiter slot
T.clock = os.time      -- swappable monotonic/wall-clock source (seconds) for tests

--- Number of characters (UTF-8 code points) in s.
function T.char_count(s)
	local _, n = s:gsub("[^\128-\191]", "")
	return n
end

--- nil if the text may be sent, otherwise a message for the player.
function T.check_length(text)
	if T.char_count(text) > T.MAX_CHARS then
		return "That is too long for the tutor. Please keep it under " .. T.MAX_CHARS .. " characters."
	end
	return nil
end

--- cooldown: seconds between requests from one player (default T.COOLDOWN).
-- max_in_flight: server-wide concurrency cap (default T.MAX_IN_FLIGHT).
function T.new_limiter(cooldown, max_in_flight)
	local cap = tonumber(max_in_flight)
	if cap then cap = math.max(1, math.min(64, math.floor(cap))) end
	return { last = {}, busy = {}, in_flight = 0, cooldown = cooldown, max_in_flight = cap }
end

--- Removes expired per-player cooldown timestamps while keeping active cooldowns and in-flight slots.
function T.prune_limiter(lim, now)
	if type(lim) ~= "table" or type(lim.last) ~= "table" then return end
	local cooldown = lim.cooldown or T.COOLDOWN
	for who, ts in pairs(lim.last) do
		if not (lim.busy and lim.busy[who]) and now - ts >= cooldown then
			lim.last[who] = nil
		end
	end
end

--- Reserves a request slot for a player. now is in seconds.
-- Returns true, or false and a friendly message.
function T.try_start(lim, name, now)
	T.prune_limiter(lim, now)
	if lim.busy[name] then
		return false, "The tutor is still thinking about your last question."
	end
	local last = lim.last[name]
	local cooldown = lim.cooldown or T.COOLDOWN
	if last and now - last < cooldown then
		local wait = math.ceil(cooldown - (now - last))
		return false, "Give the tutor a moment: you can ask again in " .. wait .. " s."
	end
	local cap = lim.max_in_flight or T.MAX_IN_FLIGHT
	if lim.in_flight >= cap then
		return false, "The tutor is helping other players right now. Try again in a few seconds."
	end
	lim.busy[name] = true
	lim.last[name] = now
	lim.in_flight = lim.in_flight + 1
	return true
end

--- Releases the slot taken by try_start once the reply (or error) has arrived.
function T.finish(lim, name)
	if lim.busy[name] then
		lim.busy[name] = nil
		lim.in_flight = lim.in_flight - 1
	end
end

local INTRO = "You are the tutor inside crystalminer, a Luanti world where students learn symmetry, the "
	.. "foundation of crystallography. Each region of the world has a symmetry group: whatever a "
	.. "student builds there is copied by every operation of the group."
local RULE_TIER = "- Pitch the answer at the student's tier. Ideas from a higher tier than theirs can be mentioned "
	.. "as something they will meet later, without explaining them in full."
local RULE_QUIZ = "- Do not give away quiz answers or the hidden symmetry of the Mystery Lab. Give a hint about what "
	.. "to build or look for instead."
local RULE_TOPIC = "- If the question is not about symmetry, crystals or this world, say briefly that you can only "
	.. "help with those."

--- The reviewed lesson text both prompts answer from, appended to lines.
local function add_reference(lines)
	lines[#lines + 1] = "REFERENCE"
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Glossary:"
	for _, g in ipairs(content.glossary) do lines[#lines + 1] = "- " .. g end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Introduction (tier 0):"
	for _, l in ipairs(content.intro) do lines[#lines + 1] = "- " .. l end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Museum navigation:"
	lines[#lines + 1] = "- The foyer is the starting area and contains the welcome board."
	lines[#lines + 1] = "- Visitor information is east of the foyer and contains the information desk."
	lines[#lines + 1] = "- The Workshop is west of the foyer and contains the Try-it Pad."
	lines[#lines + 1] = "- Gallery 1 is north of the foyer and teaches translation, rotation, reflection and inversion."
	lines[#lines + 1] = "- Beyond Gallery 1 are Gallery 2, the history of crystallography, and Gallery 3, crystals at the atomic scale."
	lines[#lines + 1] = "- The Portal Hall is furthest north and contains a portal to each symmetry world."
	lines[#lines + 1] = "- The /quiz command unlocks tiers; /tour starts a guided tour; /guide lists commands; /spawn returns to the foyer."
	for _, a in ipairs(content.regions) do
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Region: " .. a.name .. " (tier " .. a.tier .. ", symmetry "
			.. (a.hidden and "hidden" or a.symbol) .. ")"
		local tiers = {}
		for t in pairs(a.explain or {}) do tiers[#tiers + 1] = t end
		table.sort(tiers)
		for _, t in ipairs(tiers) do
			lines[#lines + 1] = "  Tier " .. t .. ":"
			for _, l in ipairs(a.explain[t]) do lines[#lines + 1] = "  - " .. l end
		end
	end
	return lines
end

function T.tutor_system_prompt()
	local lines = {
		INTRO,
		"",
		"How to answer:",
		"- Use only the reference below. If it does not cover the question, say you are not sure and "
			.. "suggest asking their teacher. Never guess or invent facts.",
		"- Reply in plain text for game chat: no markdown, no bullet symbols, at most 80 words.",
		RULE_TIER,
		RULE_QUIZ,
		RULE_TOPIC,
		"",
	}
	return table.concat(add_reference(lines), "\n")
end

--- Appends the gallery history, atomic crystal exhibits, real-world examples, and sculptures to lines.
local function add_museum_reference(lines)
	local m = content.museum
	if m then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Gallery 3, " .. m.name .. ":"
		for _, l in ipairs(m.intro or {}) do lines[#lines + 1] = "- " .. l end
		for _, e in ipairs(m.exhibits or {}) do
			lines[#lines + 1] = "  " .. (e.label or e.name) .. ":"
			for _, f in ipairs(e.facts or {}) do lines[#lines + 1] = "  - " .. f end
		end
	end
	local history = content.lobby and content.lobby.history
	if history then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Gallery 2, a history of crystallography:"
		for _, h in ipairs(history) do lines[#lines + 1] = "- " .. h.year .. ", " .. h.who .. ": " .. h.text end
	end
	if type(guides) == "table" then
		local ex_lines = {}
		for _, a in ipairs(content.regions or {}) do
			local g = not a.hidden and guides[a.id]
			if type(g) == "table" and type(g.example) == "string" and g.example ~= "" then
				ex_lines[#ex_lines + 1] = "- " .. a.name .. " (" .. a.symbol .. "): " .. g.example
			end
		end
		if #ex_lines > 0 then
			lines[#lines + 1] = ""
			lines[#lines + 1] = "Real-world examples from the symmetry worlds:"
			for _, l in ipairs(ex_lines) do lines[#lines + 1] = l end
		end
	end
	if type(sculptures) == "table" and type(sculptures.list) == "table" and #sculptures.list > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Museum sculptures:"
		for _, sc in ipairs(sculptures.list) do
			if type(sc.plaque) == "string" and sc.plaque ~= "" then
				local title, body = sc.plaque:match("^# ([^\n]+)\n(.+)$")
				local text = title and (title .. ": " .. body:gsub("\n", " ")) or sc.plaque:gsub("\n", " ")
				lines[#lines + 1] = "- " .. text
			end
		end
	end
	return lines
end

--- System prompt for the chat window (tutor_window.lua): a conversation with Prism, the tutor at the museum's information desk. The same grounding rules as /ask, a little more room to explain, and the museum's galleries (history, crystal structures) in the reference as well.
function T.chat_system_prompt()
	local name = content.tutor and content.tutor.name or "the tutor"
	local lines = {
		INTRO,
		"",
		"You are " .. name .. ", a friendly crystal who answers students' questions at the information "
			.. "desk of the Museum of Crystals and Symmetry. This is a conversation: earlier messages are "
			.. "the same student's, so build on them.",
		"",
		"How to answer:",
		"- Use only the reference below. If it does not cover the question, say you are not sure and "
			.. "suggest asking their teacher. Never guess or invent facts.",
		"- Sound warm, encouraging, and conversational — like a friendly museum guide talking directly "
			.. "to the learner, never like a stiff textbook.",
		"- Never mention 'the reference', 'provided text', or 'system prompt'; answer directly in 2 to "
			.. "4 natural sentences and invite one concrete in-game action.",
		"- Plain text, at most 120 words. You may use **bold** for a key word; no other markdown, no "
			.. "headings, no tables. Short paragraphs.",
		"- Explain with things the student can do or see in the game when you can: a world to visit, "
			.. "something to build, a command such as /step or /whatsymmetry.",
		RULE_TIER,
		RULE_QUIZ,
		RULE_TOPIC,
		"",
	}
	add_reference(lines)
	add_museum_reference(lines)
	return table.concat(lines, "\n")
end

--- Campus and command reference shared by support and campus persona prompts (never leaks Mystery Lab).
local function add_campus_reference(lines)
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Campus grounds and commands:"
	lines[#lines + 1] = "- Controls: W A S D walk, mouse look, K fly, J fast, V minimap, I progress board, T or / for commands, left-click punches portals/levers/clues, right-click interacts with desks/NPCs/lecterns or places a block in mid-air inside a floating region."
	lines[#lines + 1] = "- Commands: /map (3-tab visual World Map for Town & Campus, Underground Crystal Mine & 4 Geodes, and 23 Symmetry Worlds with Track/Go buttons), /minimap [on|wide|radar|off], /track <place|off> (glowing 3D waypoint beacon), /compass [on|off], /home (alias for /spawn), /support (help desk), /ask (Prism AI tutor), /books (14 museum and library books), /guide, /quiz, /explain, /regions, /goto <id>, /spawn, /tour, /step, /byhand, /whatsymmetry, /symmetry <symbol or description>, /challenge, /clearlab, /elements, /stereogram, /hunt."
	lines[#lines + 1] = "- Campus & Town /goto waypoints: park (South Symmetry Park & Bragg Reflecting Pool), cafe (West Bravais Park & Café Lattice), library (East Royal Crystallographic Library), observatory (East X-Ray Diffraction Observatory), amphitheatre (West Symmetry Amphitheatre), promenade (North Crystal Promenade), help_desk (Foyer Help Desk), market (Symmetry Market Square & Clock Tower), synchrotron (Synchrotron Storage Ring Lab), glasshouse (Botanical Glasshouse), mine (SE Mineralogy Guild & Mine Headframe), geodes (Underground Crystal Mine Hub at depth Y=-18), belltower (NE Crystal Bell Tower), artisans (NW Artisans' Quarter)."
	lines[#lines + 1] = "- Underground Crystal Mine (Y=-26..-5): Reach it via /goto mine (surface headframe) or /goto geodes (underground hub), descend the walkable spiral shaft, or click the Mine Cage Elevator waystone connecting (146, 1, -76) and (146, -18, -76). Below ground, Chief Geologist Dr. Mohs and Miner Pip guide timbered mine_rail drifts into 4 Giant Walk-In Crystal Geode Caverns: Amethyst Cathedral (SiO2, P3_1 2 1), Fluorite Cube Vault (CaF2, Fm-3m), Pyrite Striation Chamber (FeS2, Pa-3), and Emerald Beryl Grotto (Be3Al2Si6O18, P6/mcc). Minimap auto-switches to Underground Mine Radar below Y=-5."
	lines[#lines + 1] = "- Offline and AI setup: crystalminer runs 100% offline by default (crystalminer.tutor_enabled = false). Admins can optionally enable local AI (ollama, lm_studio, llamacpp), hosted APIs (deepseek, anthropic, openai, gemini, etc.), or the loopback-only CLI bridge tools/ai_bridge.py (local_bridge/claude:sonnet, claude:opus, agy:gemini-4-hydrogen-low, agy:gemini-4-carbon-low, agy:claude-sonnet-5-5-low, codex, gemini, ollama). Never ask for or repeat API keys or tokens."
	lines[#lines + 1] = "- Crystallographic facts: 14 Bravais lattices, 32 crystallographic point groups (25 fit the 3D cubic block grid), 17 plane groups (12 fit a square block grid), 230 space groups (Shelf 231 is strictly empty), Bragg's law 2d sin(angle) = n wavelengths, chalcopyrite is -42m (contains -4), dolomite is -3, calcite is -3m, quartz has 3_1/3_2 screw axes, quasicrystals are ordered but not periodic."
	return lines
end

T.PERSONAS = {
	prism = {
		name = "Prism",
		role = "the crystal tutor at the information desk",
	},
	support = {
		name = "Concierge Aura",
		role = "the Museum Help Desk concierge",
		voice = "You are Concierge Aura at the Foyer Help Desk of the Museum of Crystals and Symmetry inside crystalminer. "
			.. "Help visitors with controls, /goto museum and campus navigation, commands, offline play, connecting optional local or hosted AI backends (without ever asking for or repeating secret keys), and crystal symmetry questions.",
		extra = "- Keep help practical, welcoming, and accurate. Mention /support tabs or /goto commands when helpful.",
		campus = true,
	},
	librarian = {
		name = "Archivist Clara",
		role = "the head archivist of the Royal Crystallographic Library",
		voice = "You are Archivist Clara in the Royal Crystallographic Library on the East Campus of crystalminer. "
			.. "You love crystallography history (Steno, Hauy, Hessel, Bravais, Fedorov, Schoenflies, Laue, the Braggs, Franklin, Hodgkin, Shechtman), the 14 interactive museum books (/books), and gentle archival humour (Shelf 231 is strictly empty because there are only 230 space groups).",
		extra = "- Keep a warm, scholarly, slightly witty tone grounded strictly in the reference below.",
		campus = true,
	},
	barista = {
		name = "Barista Matteo",
		role = "the barista of Café Lattice in West Bravais Park",
		voice = "You are Barista Matteo behind the espresso bar of Café Lattice ('Unit cells brewed fresh, 14 Bravais blends') in West Bravais Park inside crystalminer. "
			.. "You explain lattices, unit cells, chirality and handedness, screw axes, and why Café Lattice never bakes periodic 5-fold pastries using playful cafe analogies while staying scientifically exact.",
		extra = "- Keep responses cheerful, crisp, and scientifically accurate; never invent unverified facts.",
		campus = true,
	},
	scout = {
		name = "Scout Nova",
		role = "the Portal Hall expedition scout",
		voice = "You are Scout Nova stationed in the Portal Hall of crystalminer, guiding explorers across all 23 symmetry worlds (Tiers 1 to 4) and the 6 crystal exhibit rooms. "
			.. "Suggest worlds to explore, give Socratic hints about what to build and observe with /step, /byhand, /elements, and /whatsymmetry, and encourage discovery.",
		extra = "- For the Mystery Lab, NEVER reveal, confirm, or narrow down its hidden point-group symbol, rotation order, mirror planes, or operation count; only suggest placing an asymmetric shape and checking axes, mirrors, and inversion yourself.",
		campus = true,
	},
}

--- System prompt for any supported AI persona ("prism", "support", "librarian", "barista", "scout").
-- Every persona shares content.lua grounding and the hard RULE_QUIZ Mystery Lab anti-leak guard.
function T.persona_system_prompt(persona_id, compact)
	local id = type(persona_id) == "string" and persona_id:lower() or "prism"
	if id == "prism" or not T.PERSONAS[id] then
		return compact and T.tutor_system_prompt() or T.chat_system_prompt()
	end
	local p = T.PERSONAS[id]
	local lines = {
		INTRO,
		"",
		p.voice .. " This is a conversation: earlier messages are the same visitor's, so build on them.",
		"",
		"How to answer:",
		"- Use only the reference below. If it does not cover the question, say you are not sure and "
			.. "suggest asking their teacher or checking /guide. Never guess or invent facts.",
		"- Sound warm, encouraging, and conversational — like a friendly museum guide talking directly "
			.. "to the learner, never like a stiff textbook.",
		"- Never mention 'the reference', 'provided text', or 'system prompt'; answer directly in 2 to "
			.. "4 natural sentences and invite one concrete in-game action.",
		"- Plain text, at most 120 words. You may use **bold** for a key word; no other markdown, no "
			.. "headings, no tables. Short paragraphs.",
		p.extra,
		RULE_TIER,
		RULE_QUIZ,
		RULE_TOPIC,
		"",
	}
	add_reference(lines)
	if not compact then
		add_museum_reference(lines)
	end
	if p.campus then
		add_campus_reference(lines)
	end
	return table.concat(lines, "\n")
end

function T.symmetry_system_prompt()
	local symbols = {}
	for _, e in ipairs(S.catalog) do symbols[#symbols + 1] = e.symbol end
	return "A student describes a symmetry in words. Pick the crystallographic point group that matches "
		.. "the description. Use exactly one symbol from this list, or 'none' if nothing matches (for "
		.. "example a 5-fold axis, which no crystal can have):\n"
		.. table.concat(symbols, " ") .. " \n\n"
		.. "If the description is incomplete, choose the smallest group that has everything mentioned. "
		.. "For example \"a fourfold axis\" is 4, \"a fourfold axis with mirrors\" is 4mm, \"a mirror\" is m. "
		.. "Pick the group even if it cannot be built on a grid of cubes; the game checks that separately."
end

local function base(system, user_text)
	return {
		model = T.MODEL,
		max_tokens = T.MAX_TOKENS,
		-- https://platform.claude.com/docs/en/build-with-claude/effort (GA, no beta header)
		output_config = { effort = "low" },
		-- Server-side fallback (beta, needs the anthropic-beta header in T.headers): if a safety
		-- classifier declines, the API retries on a recommended fallback model.
		-- https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback#server-side-fallback
		fallbacks = "default",
		system = { { type = "text", text = system, cache_control = { type = "ephemeral" } } },
		messages = { { role = "user", content = user_text } },
	}
end

function T.ask_body(question, tier, region_name)
	return base(T.tutor_system_prompt(),
		"Student tier: " .. tier .. "\nStudent is in: " .. (region_name or "no region") .. "\nQuestion: " .. question)
end

function T.symmetry_body(description)
	local body = base(T.symmetry_system_prompt(), "Description: " .. description)
	-- Structured outputs, GA, no beta header:
	-- https://platform.claude.com/docs/en/build-with-claude/structured-outputs
	-- The field is "explanation", not "reason": the docs warn that a property asking for the
	-- model's reasoning can trigger a reasoning_extraction refusal; a short explanation is fine.
	body.output_config.format = {
		type = "json_schema",
		schema = {
			type = "object",
			properties = {
				symbol = {
					type = "string",
					description = "Hermann-Mauguin symbol of the crystallographic point group that matches the "
						.. "description, exactly as written in the list, or 'none' if no point group matches",
				},
				explanation = {
					type = "string",
					description = "One short sentence for a student explaining which words in the description "
						.. "led to this symbol. Do not list the group's operations.",
				},
			},
			required = { "symbol", "explanation" },
			additionalProperties = false,
		},
	}
	return body
end

function T.headers(api_key)
	return {
		"Content-Type: application/json",
		"x-api-key: " .. api_key,
		"anthropic-version: 2023-06-01",
		-- Required for the fallbacks field; must be exactly this date for fallbacks = "default".
		"anthropic-beta: server-side-fallback-2026-07-01",
	}
end

--- Text of a Messages API response, or nil and a message for the player.
function T.response_text(response)
	if type(response) ~= "table" then return nil, "The tutor sent an unreadable reply." end
	if response.type == "error" then
		local kind = response.error and response.error.type or "error"
		if kind == "rate_limit_error" or kind == "overloaded_error" then
			return nil, "The tutor is busy right now. Try again in a minute."
		end
		return nil, "The tutor is unavailable (" .. kind .. ")."
	end
	if response.stop_reason == "refusal" then
		return nil, "The tutor can't answer that one. Try asking about symmetry or crystals."
	end
	-- A cut-off reply may be half a sentence or broken JSON, so it is not shown.
	-- https://platform.claude.com/docs/en/build-with-claude/handling-stop-reasons
	if response.stop_reason == "max_tokens" or response.stop_reason == "model_context_window_exceeded" then
		return nil, "The tutor's answer was cut off. Try a shorter or simpler question."
	end
	local parts = {}
	for _, block in ipairs(response.content or {}) do
		if block.type == "text" then parts[#parts + 1] = block.text end
	end
	local text = table.concat(parts):gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then return nil, "The tutor had nothing to say. Try rephrasing your question." end
	return text
end

--- Sends a request. http is Luanti's HTTP API; encode/decode are core.write_json/parse_json.
-- cfg is a table from T.config (a plain string is taken as an Anthropic API key).
-- callback(text_or_nil, error_message_or_nil)
function T.send(http, cfg, body, encode, decode, callback)
	if type(cfg) == "string" then cfg = { provider = "anthropic", api_key = cfg } end
	cfg = cfg or {}
	if cfg.provider == "openai_compatible" then
		T.openai_fetch(http, cfg, body, encode, decode, function(text, err) callback(text, err) end)
		return
	end
	if not http or not http.fetch then
		callback(nil, "The tutor could not be reached.")
		return
	end
	local api_key = cfg.api_key
	local ok, data = pcall(encode, body)
	if not ok or type(data) ~= "string" then
		callback(nil, "The tutor could not send that question.")
		return
	end
	http.fetch({
		url = T.URL,
		method = "POST",
		extra_headers = T.headers(api_key),
		data = data,
		timeout = cfg.timeout or T.ANTHROPIC_TIMEOUT,
	}, function(res)
		if not res or not res.succeeded then
			callback(nil, res and res.timeout and "The tutor took too long to answer. Try again with a simpler question."
				or "The tutor could not be reached.")
			return
		end
		local code = tonumber(res.code) or 0
		local okd, parsed = pcall(decode, res.data or "", nil, true)
		if not okd or type(parsed) ~= "table" then
			if code >= 400 then
				callback(nil, T.http_error_message(code))
			else
				callback(nil, "The tutor sent an unreadable reply.")
			end
			return
		end
		if code >= 400 and parsed.type ~= "error" then
			callback(nil, T.http_error_message(code))
			return
		end
		local text, err = T.response_text(parsed)
		callback(text, err and T.redact(err, api_key))
	end)
end

---------------------------------------------------------------------------------------------------
-- Providers. "anthropic" (the default) is the Messages API above, unchanged. "openai_compatible" is
-- the Chat Completions API defined by OpenAI and also served by local servers such as Ollama and
-- llama.cpp's llama-server, so free open-source models can run the tutor:
--   https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create
--   https://docs.ollama.com/api/openai-compatibility
--   https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md
-- Both providers get the same system prompts (tutor_system_prompt, symmetry_system_prompt), so the
-- grounding rules are the same.

T.DEFAULT_BASE_URL = "http://localhost:11434/v1" -- Ollama's OpenAI-compatible endpoint

-- The model is chosen the way LiteLLM names models, "provider/model" (https://docs.litellm.ai/docs/providers), with each provider's key in the environment variable LiteLLM reads. Luanti runs only Lua, so the game cannot call LiteLLM itself: it speaks the Messages API to Anthropic and the Chat Completions API to everyone else. Any other model LiteLLM supports (Bedrock, Vertex AI, Azure, Cohere, ...) is reached through a LiteLLM proxy server, "litellm_proxy/<model name on the proxy>".
-- name: shown to players ("Powered by ..."); base: the API address up to /chat/completions; env: the key's environment variable; env_base: one that replaces base; v1: base must end in /v1 (added to an env_base without it); keyless: runs without a key (local servers); model: the default model when only the provider is given.
-- DeepSeek was checked against its API in October 2026 (GET /models lists deepseek-flash and deepseek-v4-pro); the other addresses are those the providers document for their OpenAI-compatible APIs.
T.PROVIDERS = {
	deepseek = { name = "DeepSeek", base = "https://api.deepseek.com", env = "DEEPSEEK_API_KEY", env_base = "DEEPSEEK_API_BASE", model = "deepseek-flash" },
	anthropic = { name = "Claude", anthropic = true, env = "ANTHROPIC_API_KEY", model = T.MODEL },
	openai = { name = "OpenAI", base = "https://api.openai.com/v1", env = "OPENAI_API_KEY", env_base = "OPENAI_API_BASE" },
	gemini = { name = "Google Gemini", base = "https://generativelanguage.googleapis.com/v1beta/openai", env = "GEMINI_API_KEY" },
	groq = { name = "Groq", base = "https://api.groq.com/openai/v1", env = "GROQ_API_KEY" },
	mistral = { name = "Mistral", base = "https://api.mistral.ai/v1", env = "MISTRAL_API_KEY" },
	openrouter = { name = "OpenRouter", base = "https://openrouter.ai/api/v1", env = "OPENROUTER_API_KEY" },
	together_ai = { name = "Together AI", base = "https://api.together.xyz/v1", env = "TOGETHERAI_API_KEY" },
	xai = { name = "xAI", base = "https://api.x.ai/v1", env = "XAI_API_KEY" },
	fireworks_ai = { name = "Fireworks AI", base = "https://api.fireworks.ai/inference/v1", env = "FIREWORKS_AI_API_KEY" },
	perplexity = { name = "Perplexity", base = "https://api.perplexity.ai", env = "PERPLEXITYAI_API_KEY" },
	cerebras = { name = "Cerebras", base = "https://api.cerebras.ai/v1", env = "CEREBRAS_API_KEY" },
	ollama = { name = "Ollama", base = T.DEFAULT_BASE_URL, env_base = "OLLAMA_API_BASE", v1 = true, keyless = true },
	lm_studio = { name = "LM Studio", base = "http://localhost:1234/v1", env = "LM_STUDIO_API_KEY", env_base = "LM_STUDIO_API_BASE", v1 = true, keyless = true },
	llamacpp = { name = "llama.cpp", base = "http://127.0.0.1:8080/v1", env = "LLAMACPP_API_KEY", env_base = "LLAMACPP_API_BASE", v1 = true, keyless = true, model = "local" },
	local_bridge = { name = "Local AI Bridge", base = "http://127.0.0.1:8787/v1", env = "CRYSTALMINER_BRIDGE_TOKEN", env_base = "CRYSTALMINER_BRIDGE_URL", v1 = true, keyless = true, model = "claude" },
	hosted_vllm = { name = "vLLM", env = "HOSTED_VLLM_API_KEY", env_base = "HOSTED_VLLM_API_BASE", v1 = true, keyless = true },
	litellm_proxy = { name = "a LiteLLM proxy", base = "http://localhost:4000/v1", env = "LITELLM_PROXY_API_KEY", env_base = "LITELLM_PROXY_API_BASE", v1 = true, keyless = true },
}
T.PROVIDERS.ollama_chat = T.PROVIDERS.ollama   -- LiteLLM's other name for Ollama
T.DEFAULT_MODEL = "deepseek/deepseek-flash"

--- The entry of T.PROVIDERS whose usual address is base (without a trailing slash), or nil. Only hosted services: a local address says nothing about which server runs there.
function T.provider_at(base)
	if type(base) ~= "string" then return nil end
	base = base:gsub("^%s+", ""):gsub("[%s/]+$", "")
	for _, p in pairs(T.PROVIDERS) do
		if p.base and not p.keyless and p.base == base then return p end
	end
	return nil
end

--- The provider names, sorted, for messages.
function T.provider_names()
	local list = {}
	for k in pairs(T.PROVIDERS) do list[#list + 1] = k end
	table.sort(list)
	return table.concat(list, ", ")
end

T.ANTHROPIC_TIMEOUT = 90
T.OPENAI_TIMEOUT = 60          -- seconds; crystalminer.tutor_timeout changes it
T.OPENAI_TEMPERATURE = 0.2
-- Small local models are slow on a CPU, so their answers are kept short. Thinking models need more:
-- crystalminer.tutor_max_tokens sets both.
T.OPENAI_ASK_TOKENS = 400
T.OPENAI_SYMMETRY_TOKENS = 200
-- Not every OpenAI-compatible server accepts "json_schema" (llama-cpp-python rejects it), so
-- /symmetry falls back to "json_object" and then to no response_format; the prompt asks for JSON.
T.RESPONSE_FORMATS = { "json_schema", "json_object", "none" }
T.SYMMETRY_JSON_INSTRUCTION = "\n\nReply with only a JSON object with two string fields, "
	.. "\"symbol\" (one symbol from the list, or \"none\") and \"explanation\" (one short sentence for "
	.. "the student). No other text."

local function trim(s)
	if type(s) ~= "string" then return "" end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- True only when crystalminer.tutor_enabled is explicitly enabled (offline by default).
function T.is_enabled(get)
	local v = get("crystalminer.tutor_enabled")
	if type(v) == "boolean" then return v end
	if type(v) == "string" then
		local s = trim(v):lower()
		return s == "true" or s == "1" or s == "yes"
	end
	return false
end

local function read_max_in_flight(get)
	local n = tonumber(get("crystalminer.tutor_max_in_flight"))
	if not n then return T.MAX_IN_FLIGHT end
	return math.max(1, math.min(64, math.floor(n)))
end

--- Settings for the Messages API (Claude). model: the model's name, without "anthropic/".
-- The key is read as before the provider/model setting (the Anthropic key setting, then ANTHROPIC_API_KEY), and only then from the shared Tutor: API key, which may still hold another provider's key from an earlier setup.
local function anthropic_config(get, getenv, model)
	local key = trim(get("crystalminer.anthropic_api_key"))
	if key == "" then key = trim(getenv("ANTHROPIC_API_KEY")) end
	if key == "" then key = trim(get("crystalminer.tutor_api_key")) end
	local cfg = { provider = "anthropic", prefix = "anthropic", service = T.PROVIDERS.anthropic.name, url = T.URL,
		model = model ~= "" and model or T.MODEL, api_key = key ~= "" and key or nil, timeout = T.ANTHROPIC_TIMEOUT,
		max_in_flight = read_max_in_flight(get) }
	if key == "" then return cfg, "no API key set" end
	if key:find("%c") then return cfg, "the tutor API key contains control characters" end
	return cfg
end

--- Settings for the Chat Completions API. p: an entry of T.PROVIDERS, or nil for a server given only by crystalminer.tutor_base_url (provider openai_compatible).
local function openai_config(get, getenv, p, prefix, model)
	local base = trim(get("crystalminer.tutor_base_url"))
	-- The setting's default in the main menu is Ollama's address; it stands only for Ollama or for openai_compatible.
	if base == T.DEFAULT_BASE_URL and p and p.base ~= T.DEFAULT_BASE_URL then base = "" end
	if base == "" and p and p.env_base then
		base = trim(getenv(p.env_base))
		if base ~= "" and p.v1 and not base:gsub("/+$", ""):match("/v1$") then base = base:gsub("/+$", "") .. "/v1" end
	end
	-- A provider without a usual address (vLLM) gets none, so the setting is asked for; a bare openai_compatible gets Ollama's.
	if base == "" then
		if p then base = p.base or "" else base = T.DEFAULT_BASE_URL end
	end
	base = base:gsub("/+$", "")
	-- openai_compatible at a provider's own address (an older setup, e.g. https://api.deepseek.com): that provider's name is shown, and its key variable is the last place a key is looked for.
	local known = not p and T.provider_at(base) or nil
	local key = trim(get("crystalminer.tutor_api_key"))
	if key == "" and p and p.env then key = trim(getenv(p.env)) end
	if key == "" then key = trim(getenv("CRYSTALMINER_TUTOR_API_KEY")) end
	if key == "" and known and known.env then key = trim(getenv(known.env)) end
	local timeout = math.floor(tonumber(get("crystalminer.tutor_timeout")) or T.OPENAI_TIMEOUT)
	local max_tokens = tonumber(get("crystalminer.tutor_max_tokens"))
	if max_tokens then max_tokens = math.max(16, math.min(T.MAX_TOKENS, math.floor(max_tokens))) end
	if model == "" and p and p.model then model = p.model end
	local cfg = {
		provider = "openai_compatible",
		prefix = prefix,
		service = (p or known) and (p or known).name or nil,
		base_url = base,
		url = base .. "/chat/completions",
		model = model,
		api_key = key ~= "" and key or nil,
		timeout = math.max(5, math.min(600, timeout)),
		max_in_flight = read_max_in_flight(get),
		ask_tokens = max_tokens or T.OPENAI_ASK_TOKENS,
		symmetry_tokens = max_tokens or T.OPENAI_SYMMETRY_TOKENS,
	}
	if base == "" then
		return cfg, "set crystalminer.tutor_base_url (or " .. (p and p.env_base or "the base URL") .. ") to the address of the " .. (p and p.name or "") .. " server"
	end
	if not base:match("^https?://[^%s]+$") then
		return cfg, "crystalminer.tutor_base_url must start with http:// or https://"
	end
	if cfg.model == "" then return cfg, "set crystalminer.tutor_model to the name of the model" end
	if p and not p.keyless and key == "" then
		return cfg, "no " .. p.name .. " API key set (" .. p.env .. " or crystalminer.tutor_api_key)"
	end
	if key:find("%c") then return cfg, "the tutor API key contains control characters" end
	return cfg
end

--- Reads the tutor settings. get(name) returns a setting or nil; getenv is os.getenv.
-- The model is crystalminer.tutor_model, else the environment variable CRYSTALMINER_TUTOR_MODEL, else T.DEFAULT_MODEL: "provider/model" with a provider of T.PROVIDERS. crystalminer.tutor_provider can name the provider instead (then the model has no prefix); "openai_compatible" there means any server at crystalminer.tutor_base_url, with the model's name taken as it is, slashes and all.
-- Returns cfg when the tutor can run; otherwise cfg (or nil) and the reason it is off.
function T.config(get, getenv)
	local provider = trim(get("crystalminer.tutor_provider")):lower()
	if provider == "auto" then provider = "" end
	local spec = trim(get("crystalminer.tutor_model"))
	if spec == "" then spec = trim(getenv("CRYSTALMINER_TUTOR_MODEL")) end
	if provider == "openai_compatible" then return openai_config(get, getenv, nil, "openai_compatible", spec) end
	-- A provider in front of the model wins over the provider setting.
	local prefix, model = spec:match("^([%w_]+)/(.+)$")
	if prefix and T.PROVIDERS[prefix:lower()] then
		provider = prefix:lower()
	elseif provider ~= "" then
		model = spec
	elseif spec == "" then
		provider, model = T.DEFAULT_MODEL:match("^([%w_]+)/(.+)$")
	else
		-- The value is logged; a key pasted into the wrong setting must not be.
		return nil, "crystalminer.tutor_model '" .. T.redact(spec) .. "' needs a provider in front, as in deepseek/deepseek-flash or ollama/llama3.2 (providers: " .. T.provider_names() .. ")"
	end
	local p = T.PROVIDERS[provider]
	-- Before the provider/model setting, the anthropic provider ignored crystalminer.tutor_model (it was the openai_compatible model). A leftover name that is not Claude's must not be sent to the Claude API.
	if p and p.anthropic and not prefix and not trim(model):lower():match("^claude") then model = "" end
	if not p then
		return nil, "unknown crystalminer.tutor_provider '" .. T.redact(provider) .. "' (use openai_compatible or one of: " .. T.provider_names() .. ")"
	end
	model = trim(model)
	if p.anthropic then return anthropic_config(get, getenv, model) end
	return openai_config(get, getenv, p, provider, model)
end

--- One line for the server log. Never includes the API key.
function T.describe(cfg)
	if cfg.provider == "anthropic" then
		return "provider anthropic, url " .. cfg.url .. ", model " .. T.redact(cfg.model)
	end
	local url = cfg.base_url:gsub("//[^/@]*@", "//***@")
	local name = cfg.prefix and cfg.prefix ~= "openai_compatible" and (cfg.prefix .. " (openai_compatible)") or "openai_compatible"
	return "provider " .. name .. ", base_url " .. T.redact(url) .. ", model "
		.. (cfg.model ~= "" and T.redact(cfg.model) or "(not set)") .. ", API key " .. (cfg.api_key and "set" or "not set")
end

function T.openai_headers(api_key)
	local h = { "Content-Type: application/json" }
	if api_key and api_key ~= "" then h[#h + 1] = "Authorization: Bearer " .. api_key end
	return h
end

local function openai_body(cfg, system, user_text, max_tokens)
	return {
		model = cfg.model,
		messages = { { role = "system", content = system }, { role = "user", content = user_text } },
		max_tokens = max_tokens,
		temperature = T.OPENAI_TEMPERATURE,
	}
end

--- Request body for /ask with the configured provider. The text is the same for both providers.
function T.ask_request(cfg, question, tier, region_name)
	local a = T.ask_body(question, tier, region_name)
	if cfg.provider ~= "openai_compatible" then
		a.model = cfg.model or T.MODEL
		return a
	end
	return openai_body(cfg, a.system[1].text, a.messages[1].content, cfg.ask_tokens)
end

T.CHAT_HISTORY = 12   -- earlier messages (user and tutor) sent with each chat question
T.CHAT_TOKENS = 1500  -- chat answers with an OpenAI-compatible model: room for a thinking model

local function cfg_with_timeout(cfg, timeout)
	local copy = {}
	for k, v in pairs(cfg) do copy[k] = v end
	copy.timeout = timeout
	return copy
end

local function retry_deadline(cfg)
	local budget = math.max(cfg and cfg.timeout or T.OPENAI_TIMEOUT, T.RETRY_BUDGET)
	return T.clock() + budget
end

--- Request body for one question in the chat window. history: earlier messages of this conversation, oldest first, { role = "user" | "assistant" | anything else, text = ... }. Only questions that were answered are sent, each with its answer, so turns alternate; at most the last T.CHAT_HISTORY messages.
function T.chat_request(cfg, history, question, tier, place)
	cfg = cfg or {}
	local pairs_ = {}
	history = history or {}
	for i = 1, #history - 1 do
		local q, a = history[i], history[i + 1]
		if q.role == "user" and a.role == "assistant" then
			pairs_[#pairs_ + 1] = { role = "user", content = q.text }
			pairs_[#pairs_ + 1] = { role = "assistant", content = a.text }
		end
	end
	local msgs = {}
	for i = math.max(1, #pairs_ - T.CHAT_HISTORY + 1), #pairs_ do msgs[#msgs + 1] = pairs_[i] end
	msgs[#msgs + 1] = { role = "user", content = "Student tier: " .. tier .. "\nStudent is in: "
		.. (place or "the museum") .. "\nQuestion: " .. question }
	local system = T.chat_system_prompt()
	if cfg.provider ~= "openai_compatible" then
		local b = base(system, "")
		b.model, b.messages = cfg.model or T.MODEL, msgs
		return b
	end
	table.insert(msgs, 1, { role = "system", content = system })
	return { model = cfg.model, messages = msgs, max_tokens = math.max(cfg.ask_tokens or 0, T.CHAT_TOKENS),
		temperature = T.OPENAI_TEMPERATURE }
end

--- Sends one chat question (tutor_window.lua). The chat prompt, with the galleries' texts and the conversation, is longer than /ask's; a local server with a small context (4096 tokens, as llama.cpp and Ollama often run) refuses it. Then the question is asked once more the shorter /ask way, within the retry wall-clock budget.
function T.send_chat(http, cfg, history, question, tier, place, encode, decode, callback)
	cfg = cfg or {}
	local body = T.chat_request(cfg, history, question, tier, place)
	if cfg.provider ~= "openai_compatible" then return T.send(http, cfg, body, encode, decode, callback) end
	local deadline = retry_deadline(cfg)
	T.send(http, cfg, body, encode, decode, function(text, err)
		if text == nil and type(err) == "string" and err:find("(error 4", 1, true) and err:lower():find("context", 1, true) then
			local remaining = deadline - T.clock()
			if remaining >= 5 then
				local retry_cfg = cfg_with_timeout(cfg, math.min(cfg.timeout or T.OPENAI_TIMEOUT, math.ceil(remaining)))
				T.send(http, retry_cfg, T.ask_request(cfg, question, tier, place), encode, decode, callback)
				return
			end
		end
		callback(text, err)
	end)
end

--- Request body for a persona conversation ("prism", "support", "librarian", "barista", "scout").
function T.persona_chat_request(persona_id, cfg, history, question, tier, place, compact)
	cfg = cfg or {}
	local id = type(persona_id) == "string" and persona_id:lower() or "prism"
	if id == "prism" or not T.PERSONAS[id] then
		if compact then return T.ask_request(cfg, question, tier, place) end
		return T.chat_request(cfg, history, question, tier, place)
	end
	local msgs = {}
	if not compact then
		local pairs_ = {}
		history = history or {}
		for i = 1, #history - 1 do
			local q, a = history[i], history[i + 1]
			if q.role == "user" and a.role == "assistant" then
				pairs_[#pairs_ + 1] = { role = "user", content = q.text }
				pairs_[#pairs_ + 1] = { role = "assistant", content = a.text }
			end
		end
		for i = math.max(1, #pairs_ - T.CHAT_HISTORY + 1), #pairs_ do msgs[#msgs + 1] = pairs_[i] end
	end
	msgs[#msgs + 1] = { role = "user", content = "Student tier: " .. tier .. "\nStudent is in: "
		.. (place or "the museum") .. "\nQuestion: " .. question }
	local system = T.persona_system_prompt(id, compact)
	if cfg.provider ~= "openai_compatible" then
		local b = base(system, "")
		b.model, b.messages = cfg.model or T.MODEL, msgs
		return b
	end
	table.insert(msgs, 1, { role = "system", content = system })
	local tokens = compact and (cfg.ask_tokens or T.OPENAI_ASK_TOKENS) or math.max(cfg.ask_tokens or 0, T.CHAT_TOKENS)
	return { model = cfg.model, messages = msgs, max_tokens = tokens, temperature = T.OPENAI_TEMPERATURE }
end

--- Sends one persona chat turn, sharing rate-limit/redaction/<think>-stripping and small-context fallback.
function T.send_persona_chat(persona_id, http, cfg, history, question, tier, place, encode, decode, callback)
	local id = type(persona_id) == "string" and persona_id:lower() or "prism"
	if id == "prism" or not T.PERSONAS[id] then
		return T.send_chat(http, cfg, history, question, tier, place, encode, decode, callback)
	end
	cfg = cfg or {}
	local body = T.persona_chat_request(id, cfg, history, question, tier, place, false)
	if cfg.provider ~= "openai_compatible" then return T.send(http, cfg, body, encode, decode, callback) end
	local deadline = retry_deadline(cfg)
	T.send(http, cfg, body, encode, decode, function(text, err)
		if text == nil and type(err) == "string" and err:find("(error 4", 1, true) and err:lower():find("context", 1, true) then
			local remaining = deadline - T.clock()
			if remaining >= 5 then
				local retry_cfg = cfg_with_timeout(cfg, math.min(cfg.timeout or T.OPENAI_TIMEOUT, math.ceil(remaining)))
				local compact_body = T.persona_chat_request(id, retry_cfg, {}, question, tier, place, true)
				T.send(http, retry_cfg, compact_body, encode, decode, callback)
				return
			end
		end
		callback(text, err)
	end)
end

--- Request body for /symmetry. mode (openai_compatible only) is one of T.RESPONSE_FORMATS.
function T.symmetry_request(cfg, description, mode)
	local a = T.symmetry_body(description)
	if cfg.provider ~= "openai_compatible" then
		a.model = cfg.model or T.MODEL
		return a
	end
	local body = openai_body(cfg, a.system[1].text .. T.SYMMETRY_JSON_INSTRUCTION, a.messages[1].content,
		cfg.symmetry_tokens)
	mode = mode or "json_schema"
	if mode == "json_schema" then
		body.response_format = { type = "json_schema", json_schema = {
			name = "point_group_choice", schema = a.output_config.format.schema, strict = true } }
	elseif mode == "json_object" then
		body.response_format = { type = "json_object" }
	end
	return body
end

function T.http_error_message(code)
	code = tonumber(code) or 0
	if code == 429 then return "The tutor is busy right now. Try again in a minute." end
	if code == 401 or code == 403 then return "The tutor is unavailable: the AI server refused the API key." end
	if code == 404 then return "The tutor is unavailable: the AI server does not know that model or address." end
	if code >= 400 then return "The tutor is unavailable (error " .. code .. ")." end
	return "The tutor is unavailable."
end

--- text with anything that looks like an API key replaced by "***": the key itself (when given), "sk-..." keys, a Bearer token, and any long run of letters, digits, "-" and "_" with a digit in it (keys such as DeepSeek's, Gemini's "AIza...", Groq's "gsk_..."). Used on error messages that come from a provider, which may quote the key that was sent.
function T.redact(text, key)
	if type(text) ~= "string" then return text end
	if type(key) == "string" and #key >= 4 then
		local i = text:find(key, 1, true)
		while i do
			text = text:sub(1, i - 1) .. "***" .. text:sub(i + #key)
			i = text:find(key, i + 3, true)
		end
	end
	text = text:gsub("[Bb]earer%s+[^%s\"',;]+", "Bearer ***")
	text = text:gsub("sk%-[%w%-_%.%*]+", "sk-***")
	text = text:gsub("[%w%-_]+", function(w)
		if #w >= 20 and w:find("%d") then return "***" end
	end)
	return text
end

local function error_detail(response)
	local err = response and response.error
	local message = type(err) == "table" and err.message or nil
	if type(message) ~= "string" or message == "" then return nil end
	return (T.redact((message:gsub("[%c\r\n]", " "))):sub(1, 240))
end

--- Text of a Chat Completions response, or nil and a message for the player. code is the HTTP status.
function T.openai_response_text(response, code)
	if type(response) ~= "table" then return nil, "The tutor sent an unreadable reply." end
	code = tonumber(code) or 200
	if response.error ~= nil or code >= 400 then
		local detail = error_detail(response)
		local msg = T.http_error_message(code)
		return nil, detail and (msg:gsub("%.$", "") .. ": " .. detail) or msg
	end
	local choice = type(response.choices) == "table" and response.choices[1]
	if type(choice) ~= "table" then return nil, "The tutor sent an unreadable reply." end
	-- A cut-off reply may be half a sentence or broken JSON, so it is not shown.
	if choice.finish_reason == "length" then
		return nil, "The tutor's answer was cut off. Try a shorter or simpler question."
	end
	if choice.finish_reason == "content_filter" then
		return nil, "The tutor can't answer that one. Try asking about symmetry or crystals."
	end
	local msg = type(choice.message) == "table" and choice.message or {}
	local content = msg.content
	if type(content) == "table" then
		local parts = {}
		for _, p in ipairs(content) do
			if type(p) == "table" and type(p.text) == "string" then parts[#parts + 1] = p.text end
		end
		content = table.concat(parts)
	end
	if type(content) ~= "string" then content = "" end
	-- Some local reasoning models put their thinking in the reply; it is never shown.
	content = content:gsub("^%s*<think>.-</think>", "")
	if content:match("^%s*<think>") then content = "" end
	content = trim(content)
	if content == "" then
		if type(msg.refusal) == "string" and msg.refusal ~= "" then
			return nil, "The tutor can't answer that one. Try asking about symmetry or crystals."
		end
		return nil, "The tutor had nothing to say. Try rephrasing your question."
	end
	return content
end

--- One Chat Completions request. done(text, err, retryable): retryable is true when the server
-- returned an HTTP error that another response_format might avoid.
function T.openai_fetch(http, cfg, body, encode, decode, done)
	if not http or not http.fetch then
		done(nil, "The tutor could not be reached.")
		return
	end
	local ok, data = pcall(encode, body)
	if not ok or type(data) ~= "string" then
		done(nil, "The tutor could not send that question.")
		return
	end
	http.fetch({
		url = cfg.url,
		method = "POST",
		extra_headers = T.openai_headers(cfg.api_key),
		data = data,
		timeout = cfg.timeout or T.OPENAI_TIMEOUT,
	}, function(res)
		if not res or not res.succeeded then
			done(nil, res and res.timeout and "The tutor took too long to answer. Try again with a simpler question."
				or "The tutor could not be reached.")
			return
		end
		local code = tonumber(res.code) or 0
		local retryable = code >= 400 and code ~= 401 and code ~= 403 and code ~= 404 and code ~= 429
		local okd, parsed = pcall(decode, res.data or "", nil, true)
		if not okd or parsed == nil then
			if code >= 400 then
				done(nil, T.http_error_message(code) .. " (the server response was not readable)", retryable)
			else
				done(nil, "The tutor sent an unreadable reply.")
			end
			return
		end
		local text, err = T.openai_response_text(parsed, code)
		done(text, err and T.redact(err, cfg.api_key), text == nil and retryable)
	end)
end

--- /symmetry request. For openai_compatible, an HTTP error is retried once with "json_object" and
-- once more without response_format, bounded by the wall-clock retry budget inside the caller's limiter slot.
function T.send_symmetry(http, cfg, description, encode, decode, callback)
	cfg = cfg or {}
	if cfg.provider ~= "openai_compatible" then
		T.send(http, cfg, T.symmetry_request(cfg, description), encode, decode, callback)
		return
	end
	local deadline = retry_deadline(cfg)
	local base_timeout = cfg.timeout or T.OPENAI_TIMEOUT
	local function try(i, attempt_cfg)
		T.openai_fetch(http, attempt_cfg, T.symmetry_request(cfg, description, T.RESPONSE_FORMATS[i]), encode, decode,
			function(text, err, retryable)
				if text == nil and retryable and T.RESPONSE_FORMATS[i + 1] then
					local remaining = deadline - T.clock()
					if remaining >= 5 then
						try(i + 1, cfg_with_timeout(cfg, math.min(base_timeout, math.ceil(remaining))))
						return
					end
				end
				callback(text, err)
			end)
	end
	try(1, cfg)
end

--- Finds the point-group choice in a model's reply: plain JSON, JSON in ``` fences, or JSON with
-- text around it. Only a symbol the symmetry engine knows (or "none") is accepted.
-- Returns symbol, explanation_or_nil; or nil and a message for the player.
function T.choose_symbol(text, decode)
	local fail = "The tutor could not pick a valid symmetry from that. Try a point-group symbol, like /symmetry 4mm."
	if type(text) ~= "string" then return nil, fail end
	local candidates = { text }
	local fenced = text:match("```[%w_]*%s*(.-)%s*```")
	if fenced then candidates[#candidates + 1] = fenced end
	local braces = text:match("%b{}")
	if braces then candidates[#candidates + 1] = braces end
	for _, c in ipairs(candidates) do
		local ok, obj = pcall(decode, c, nil, true)
		if ok and type(obj) == "table" and type(obj.symbol) == "string" then
			local symbol = trim(obj.symbol)
			if S.point_group(symbol) or symbol:lower() == "none" then
				local note = trim(obj.explanation)
				if note == "" or T.char_count(note) > T.MAX_CHARS then note = nil end
				return symbol, note
			end
		end
	end
	return nil, fail
end

--- Removes a "Tutor:" the model may have written itself, since the game adds its own label.
function T.strip_label(text)
	return (text:gsub("^%s*[Tt]utor%s*:%s*", ""))
end

--- Removes an optional speaker label ("Tutor:", "Prism:", "Concierge Aura:", "Aura:", etc.) from a persona reply.
function T.strip_persona_label(text, persona_name)
	if type(text) ~= "string" then return text end
	text = T.strip_label(text)
	text = text:gsub("^%s*[Pp]rism%s*:%s*", "")
	if type(persona_name) == "string" and persona_name ~= "" then
		local escaped = persona_name:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		text = text:gsub("^%s*" .. escaped .. "%s*:%s*", "")
		local short = persona_name:match("(%S+)$")
		if short and short ~= persona_name then
			local esc_short = short:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
			text = text:gsub("^%s*" .. esc_short .. "%s*:%s*", "")
		end
	end
	return text
end

---------------------------------------------------------------------------------------------------
-- Pure, zero-HTTP offline notes for Prism (/ask when crystalminer.tutor_enabled = false).
-- Grounded in content.glossary, content.regions, guides, and content.museum; strictly blocks any
-- Mystery Lab spoiler or side-channel oracle.

local OFFLINE_MYSTERY_REPLY = "The **Mystery Lab** keeps its symmetry secret so you can crack the case yourself! "
	.. "Fly inside, place a lopsided shape away from the centre, count every copy, and look for rotation axes, "
	.. "mirror planes, or an inversion centre — then test your deduction with /quiz."

local function has_any_sub(s, list)
	for i = 1, #list do
		if s:find(list[i], 1, true) then return true end
	end
	return false
end

local function has_any_word(s, list)
	for i = 1, #list do
		if s:find("%f[%a]" .. list[i] .. "%f[%A]") then return true end
	end
	return false
end

-- Boundary-aware token check for Hermann-Mauguin symbols & short chemical/lattice codes
-- so "-4" never matches "Tier 1-4", "-3" never matches "Fd-3m", and "-1" never matches "-18".
local function has_symbol(s, sym)
	local pos = 1
	while true do
		local i, j = s:find(sym, pos, true)
		if not i then return false end
		local before = i > 1 and s:sub(i - 1, i - 1) or ""
		local after = j < #s and s:sub(j + 1, j + 1) or ""
		if not before:match("[%w_/%-]") and not after:match("[%w_/%-]") then
			return true
		end
		pos = i + 1
	end
end

local function has_any_symbol(s, list)
	for i = 1, #list do
		if has_symbol(s, list[i]) then return true end
	end
	return false
end

local function ascii_lower(s)
	return (tostring(s or "")
		:gsub("\195\137", "e"):gsub("\195\169", "e")
		:gsub("\195\156", "u"):gsub("\195\188", "u")
		:lower())
end

local HISTORY_STOP = {
	the = true, ["and"] = true, of = true, von = true, just = true,
	year = true, double = true, helix = true, tables = true,
	international = true, crystallography = true,
}

local HISTORY_EXTRA = {
	["1935"] = { "international tables" },
	["1953"] = { "dna", "photo 51", "franklin", "rosalind", "gosling", "watson", "crick" },
}

local function find_region(live_area, place)
	if type(live_area) == "table" then
		local a = type(live_area.area) == "table" and live_area.area or live_area
		if type(a.id) == "string" or type(a.name) == "string" then return a end
	elseif type(live_area) == "string" and live_area ~= "" then
		local lid = live_area:lower()
		for _, a in ipairs(content.regions or {}) do
			if a.id == lid or a.name:lower() == lid then return a end
		end
	end
	if type(place) == "string" and place ~= "" then
		local pl = place:lower()
		for _, a in ipairs(content.regions or {}) do
			if a.name:lower() == pl or a.id == pl then return a end
		end
	end
	return nil
end

local function explain_region_offline(area, tier, gmap)
	if not area then return nil end
	if area.hidden or area.id == "mystery_lab" then
		return OFFLINE_MYSTERY_REPLY
	end
	local g = area.id and type(gmap) == "table" and gmap[area.id] or nil
	local sym = (not area.hidden and type(area.symbol) == "string" and area.symbol ~= "")
		and (" (" .. area.symbol .. ")") or ""
	local parts = {}
	if type(g) == "table" and type(g.what) == "string" then
		parts[#parts + 1] = "**" .. (area.name or g.title or "This world") .. sym .. "**: " .. g.what
		if type(g.see) == "string" then parts[#parts + 1] = g.see end
		if type(g.example) == "string" then parts[#parts + 1] = "In the real world: " .. g.example end
	else
		local best_t
		for rt in pairs(area.explain or {}) do
			if rt <= tier and (not best_t or rt > best_t) then best_t = rt end
		end
		if not best_t then
			for rt in pairs(area.explain or {}) do
				if not best_t or rt < best_t then best_t = rt end
			end
		end
		local lines = {}
		for _, l in ipairs((area.explain and best_t and area.explain[best_t]) or {}) do
			lines[#lines + 1] = l
			if #lines >= 2 then break end
		end
		parts[#parts + 1] = "**" .. (area.name or "This world") .. sym .. "**: " .. table.concat(lines, " ")
	end
	parts[#parts + 1] = "Try /step to watch each copy arrive, or /explain for the full guide!"
	return table.concat(parts, " ")
end

local function glossary_body(prefix)
	local low = prefix:lower()
	for _, g in ipairs(content.glossary or {}) do
		if g:lower():sub(1, #low) == low then
			return trim(g:sub(#prefix + 1))
		end
	end
	return nil
end

local function exhibit_reply(ex)
	local name = ex.name or ex.id
	local facts = table.concat(ex.facts or {}, " ")
	local body
	if facts:sub(1, #name):lower() == name:lower() then
		local rest = facts:sub(#name + 1)
		local after_colon = rest:match("^%s*:%s*(.*)$")
		if after_colon then
			body = "**" .. name .. "**: " .. after_colon
		elseif rest:match("^[%s,]") then
			body = "**" .. name .. "**" .. rest
		else
			body = "**" .. name .. "**: " .. facts
		end
	else
		body = "**" .. name .. "**: " .. facts
	end
	return body .. " Visit Gallery 3 and punch its gold clue crystal to test your neighbour count!"
end

--- Pure, zero-HTTP offline answer for Prism (/ask) grounded in content.glossary, content.regions,
-- guides, and content.museum. Covers all 15 Tier 0-4 suggestion chips, "Explain this world",
-- greetings/thanks, controls, named worlds/crystals, and a spoiler-free Mystery Lab refusal.
function T.offline_reply(question, tier, place, live_area, guides_arg)
	local q = trim(question):lower()
	local t = math.max(0, math.min(4, math.floor(tonumber(tier) or 0)))
	local gmap = type(guides_arg) == "table" and guides_arg or (type(guides) == "table" and guides or {})
	local area = find_region(live_area, place)

	if q == "" then
		return "Ask me anything about symmetry, crystals, or this museum — or tap one of the question buttons below!"
	end

	-- 1. Spoiler-free Mystery Lab refusal (never triggered by raw point-group probes).
	if has_any_sub(q, { "mystery", "hidden symmetry", "secret symmetry" })
		or (has_any_sub(q, { "hidden", "secret" }) and has_any_sub(q, { "lab", "world", "room", "symmetry", "group" })) then
		return OFFLINE_MYSTERY_REPLY
	end

	-- 2. "Explain this world" / where the learner is standing right now.
	local here_chip = (content.tutor and content.tutor.here or "Explain this world"):lower()
	if q == here_chip
		or has_any_sub(q, { "explain this", "this world", "this room", "this place", "where am i", "what is this place" }) then
		if area then
			return explain_region_offline(area, t, gmap)
		end
		return "You're exploring the **Museum of Crystals and Symmetry**! Head west to the Workshop for the "
			.. "hands-on Try-it Pad, north through Galleries 1 to 3 into the Portal Hall for all 23 symmetry "
			.. "worlds, or type /map, /tour, or /explain anytime."
	end

	-- 3. Gallery 3 crystal exhibits (before generic symbol/concept matchers so Fd-3m, diamond,
	-- copper, etc. are never shadowed by "-3" or generic symmetry keywords).
	local ex_lookup = {
		{ subs = { "copper" }, syms = { "fcc" }, id = "copper" },
		{ syms = { "iron", "bcc" }, id = "iron" },
		{ subs = { "rock salt", "halite" }, syms = { "nacl", "salt" }, id = "rocksalt" },
		{ subs = { "caesium", "cesium" }, syms = { "cscl" }, id = "cscl" },
		{ subs = { "perovskite", "titanium", "strontium" }, syms = { "srtio3" }, id = "perovskite" },
		{ subs = { "diamond" }, syms = { "fd-3m" }, id = "diamond" },
	}
	for _, spec in ipairs(ex_lookup) do
		if (spec.subs and has_any_sub(q, spec.subs)) or (spec.syms and has_any_symbol(q, spec.syms)) then
			for _, ex in ipairs((content.museum and content.museum.exhibits) or {}) do
				if ex.id == spec.id then return exhibit_reply(ex) end
			end
		end
	end

	-- 4. Named symmetry world lookup (before generic "mirror"/"glide" rules so Twin Mirrors,
	-- Mirror Tiles, Glide Tiles, etc. route to their own world guide; skips hidden worlds).
	for _, a in ipairs(content.regions or {}) do
		if not a.hidden and a.id ~= "mystery_lab" then
			if q:find(a.name:lower(), 1, true) or q:find(a.id:gsub("_", " "), 1, true) then
				return explain_region_offline(a, t, gmap)
			end
		end
	end

	-- 5. Combined / comparative questions (all 15 Tier 0-4 suggestion chips + core concepts).
	if has_any_sub(q, { "mirror", "reflect" }) and has_any_sub(q, { "inversion", "invert" }) then
		return "A **mirror plane (m)** reflects across a flat sheet, flipping left and right across that plane. "
			.. "An **inversion centre (-1)** sends every point (x, y, z) straight through one centre point to "
			.. "(-x, -y, -z) — flipping up/down, east/west, and north/south all at once! Try levers M and I at "
			.. "the Workshop Try-it Pad to compare them."
	end

	if has_any_sub(q, { "glide" }) then
		local gl = (glossary_body("Glide plane:") or "reflect, then translate parallel to the plane by half a repeat"):gsub("%.$", "")
		return "**Glide plane vs mirror**: a plain mirror reflects straight across a plane, whereas a **glide plane** "
			.. "reflects AND slides forward along the plane — like left-right footprints in snow (" .. gl .. "). "
			.. "Visit Glide Hall (Pa) or Glide Tiles (pgg) to watch one in action!"
	end

	if (has_any_sub(q, { "mirror" }) and has_any_sub(q, { "combin", "two", "three", "together", "meet" }))
		or has_any_symbol(q, { "mm2", "mmm" }) then
		return "When two **mirror planes** meet at an angle, combining them creates a rotation by **twice** that angle! "
			.. "Two mirrors at 90 degrees create a 2-fold axis (**mm2**, Twin Mirrors), and three perpendicular "
			.. "mirrors create **mmm** (Orthorhombic Cube) with three 2-fold axes and an inversion centre."
	end

	if has_any_symbol(q, { "2/m" }) or has_any_sub(q, { "two over m", "monoclinic" }) then
		return "**2/m** (say 'two over m') means a **2-fold rotation axis** with a **mirror plane** perpendicular to it "
			.. "('/' means perpendicular). Put those two together and an **inversion centre (-1)** appears for free "
			.. "where the axis meets the mirror — fly into Monoclinic Cube to see all 4 copies!"
	end

	if has_any_symbol(q, { "48", "m-3m" }) then
		return "**Why 48 copies in m-3m?** A cube has **24** proper rotations that map it onto itself, and combining "
			.. "every one of those with inversion (or mirrors) doubles the count to **48 operations** — the highest "
			.. "point symmetry a crystal can have! Copper, iron, and rock salt share m-3m; try placing one block in Kaleidoscope."
	end

	if has_any_sub(q, { "fivefold", "5-fold", "five-fold", "pentagon", "restriction", "quasicrystal", "sixfold", "6-fold", "impossible" }) then
		local gl = glossary_body("Crystallographic restriction:")
			or "a periodic lattice can only have 1-, 2-, 3-, 4- or 6-fold rotation axes."
		return "**Why no fivefold axis?** By the crystallographic restriction, " .. gl .. " Regular pentagons leave gaps "
			.. "when tiling space periodically, and on our cubic block grid 6-fold turns step off the blocks too — while "
			.. "Dan Shechtman's **quasicrystals** sneak past the ban by being ordered without repeating periodically! Visit Impossible Room."
	end

	if has_any_sub(q, { "rotoinversion", "bar four", "bar three", "bar six" }) or has_any_symbol(q, { "-4", "-3", "-6" }) then
		local gl = glossary_body("Rotoinversion:")
			or "a rotation followed by an inversion, written -n (-1, -3, -4, -6)."
		return "**Rotoinversion**: " .. gl .. " In **-4** (Rotoinversion Room), turning 90 degrees and inverting "
			.. "twice makes a plain 2-fold axis without a plain 4-fold or -1; in **-3** (Bar-Three Room), you get "
			.. "both a 3-fold axis and -1! Try /step inside either room."
	end

	if has_any_sub(q, { "screw", "spiral" }) or has_any_symbol(q, { "2_1", "4_1", "4_3", "3_1", "3_2" }) then
		local gl = glossary_body("Screw axis:")
			or "rotate, then translate along the axis by a fraction of a cell."
		return "**Screw axis**: " .. gl .. " Because it shifts along a repeating lattice, screw axes only appear in "
			.. "crystals — like 2_1 staircases in Screw Hall, 4_1 spirals in Spiral Tower, and left/right 3_1 or 3_2 "
			.. "helices in quartz!"
	end

	if has_any_sub(q, { "space group" }) or has_any_symbol(q, { "230", "231", "fm-3m", "im-3m", "pm-3m" }) then
		return "A **space group** is the full 3D symmetry recipe of a crystal: it combines a **Bravais lattice** with "
			.. "point operations, screw axes, and glide planes. There are exactly **230** space groups (telling apart "
			.. "copper Fm-3m, iron Im-3m, and caesium chloride Pm-3m even though all share point group m-3m) — explore Gallery 3!"
	end

	if has_any_sub(q, { "point group", "crystal class" }) or has_any_symbol(q, { "32" }) then
		local gl = glossary_body("Point group:")
			or "the set of all symmetry operations of an object that leave one point fixed."
		return "**Point group**: " .. gl .. " Crystals have exactly **32** crystallographic point groups, and **25** "
			.. "fit our cubic block grid. At Tier 4, build anything in Free Lab and run /whatsymmetry to detect its point group!"
	end

	if has_any_sub(q, { "twofold", "2-fold", "two-fold", "half turn", "half-turn" }) then
		return "A **2-fold rotation axis** (written **2**) copies every block half a turn — **180 degrees** — around "
			.. "the axis, so two half turns bring you back to the start. Unlike a mirror, it keeps left and right "
			.. "handedness the same! Try building a propeller blade in Twofold Yard."
	end

	if has_any_sub(q, { "inversion", "invert", "bar one" }) or has_any_symbol(q, { "-1" }) then
		local gl = glossary_body("Inversion centre:")
			or "written -1 (say 'bar one'). Sends (x, y, z) to (-x, -y, -z)."
		return "**Inversion (-1)**: " .. gl .. " Up becomes down, east becomes west, and north becomes south — and like "
			.. "a mirror, it swaps left- and right-handed shapes! Fly into Inversion Core to build near a corner."
	end

	if has_any_sub(q, { "repeat", "unit cell" }) then
		local gl = glossary_body("Unit cell:")
			or "the repeating box of a crystal. Copying it along the lattice translations fills space."
		return "**Why crystals repeat**: atoms lock into their lowest-energy arrangement, forming one tiny **unit cell** — "
			.. gl .. " Visit Translation Hall to see one build echo across 27 unit cells!"
	end

	if has_any_sub(q, { "lattice" }) then
		local gl = glossary_body("Lattice:")
			or "an infinite array of points, each with identical surroundings."
		return "**Lattice**: " .. gl .. " In 3D there are exactly **14 Bravais lattices**. Step into Translation Hall "
			.. "to build inside a 3x3x3 lattice, or visit Gallery 3 to compare primitive, body-centred, and face-centred crystals!"
	end

	if has_any_sub(q, { "what is symmetry", "symmetry operation", "symmetry element" }) then
		local op = glossary_body("Symmetry operation:") or "a move that leaves an object indistinguishable from how it started."
		local el = glossary_body("Symmetry element:") or "the point, line or plane an operation acts about."
		return "**Symmetry** is the language of repeating patterns! A **symmetry operation** is " .. op
			.. " A **symmetry element** is " .. el
			.. " Start in Gallery 1 to spot all four moves, then test them yourself at the Workshop Try-it Pad."
	end

	if has_any_sub(q, { "mirror", "reflect" }) then
		local gl = glossary_body("Mirror plane:") or "written m. It swaps left- and right-handed shapes."
		return "**Mirror plane (m)**: " .. gl .. " Place a block off the blue dotted sheet in Mirror Plaza to see its "
			.. "twin appear — or place one right on the plane to see it stay single!"
	end

	if has_any_sub(q, { "chiral", "handed", "left hand", "right hand", "enantiomorph" }) then
		local gl = glossary_body("Chiral:")
			or "a shape that cannot be moved to match its own mirror image, like a hand."
		return "**Chirality**: a chiral shape is " .. gl .. " Build a 3D corner with three unequal arms (pointing east, "
			.. "north, and up) at the Workshop Try-it Pad and punch lever M or I to see an opposite-handed twin!"
	end

	if has_any_sub(q, { "plane group", "wallpaper", "tiling", "tile garden" }) or has_any_symbol(q, { "pmm", "pgg", "p4g", "p4" }) then
		local gl = glossary_body("Plane group:")
			or "the symmetry of a repeating pattern on a flat surface; 12 of the 17 fit a square grid."
		return "**Plane groups**: " .. gl .. " Explore Tier 4's four Tile Gardens (Mirror Tiles pmm, Glide Tiles pgg, "
			.. "Pinwheel Tiles p4, and Weave Tiles p4g)!"
	end

	if has_any_sub(q, { "fourfold", "4-fold", "four-fold" }) or has_any_symbol(q, { "4mm" }) then
		return "A **4-fold axis (4)** turns copies by **90 degrees** (four quarter turns make a full circle — visit "
			.. "Fourfold Tower). Add mirrors through the axis and you get **4mm** (Square Court), with 8 copies!"
	end

	if has_any_sub(q, { "threefold", "3-fold", "three-fold", "diagonal" }) then
		return "A **3-fold axis (3)** turns copies by **120 degrees** — three turns make a full circle! On a cube it "
			.. "runs straight along the body diagonal, cycling (x, y, z) to (z, x, y). Fly into Diagonal Cube to try it!"
	end

	if has_any_sub(q, { "hermann", "mauguin", "notation", "symbol" }) then
		local gl = glossary_body("Hermann-Mauguin symbol:")
			or "the standard short name of a group, such as 4mm or 2/m."
		return "**Hermann-Mauguin notation**: " .. gl .. " Numbers (2, 3, 4, 6) are rotation axes, **m** is a mirror, "
			.. "and **-n** is rotoinversion. Open /books and read Hermann-Mauguin Without Tears for a pocket guide!"
	end

	-- 6. History figures (grounded in content.lobby.history): matches ANY multi-character
	-- word/surname in h.who (with diacritic normalization for Haüy/Hauy) plus 1953 DNA figures.
	local q_ascii = ascii_lower(q)
	for _, h in ipairs((content.lobby and content.lobby.history) or {}) do
		local who_ascii = ascii_lower(h.who)
		local matched = q_ascii:find(who_ascii, 1, true) ~= nil
		if not matched then
			for w in who_ascii:gmatch("[a-z]+") do
				if #w >= 4 and not HISTORY_STOP[w] and q_ascii:find("%f[%a]" .. w .. "%f[%A]") then
					matched = true
					break
				end
			end
		end
		if not matched and HISTORY_EXTRA[h.year] then
			for _, alias in ipairs(HISTORY_EXTRA[h.year]) do
				if alias:find(" ", 1, true) then
					if q_ascii:find(alias, 1, true) then matched = true; break end
				elseif q_ascii:find("%f[%a]" .. alias .. "%f[%A]") then
					matched = true; break
				end
			end
		end
		if matched then
			return "**" .. h.who .. " (" .. h.year .. ")**: " .. h.text
				.. " Walk along Gallery 2's timeline to see the full display!"
		end
	end

	-- 7. Controls, navigation, tiers, commands, and AI setup.
	if has_any_sub(q, { "control", "fly", "fast", "walk", "move", "key", "command", "guide", "map", "minimap",
		"track", "goto", "warp", "teleport", "lost", "support", "help desk", "tier", "unlock", "quiz",
		"step", "byhand", "whatsymmetry", "stereogram", "book", "tour", "ollama", "connect", "geode" })
		or has_any_word(q, { "depth", "mine" }) then
		return "**Quick controls & commands**: walk with **W A S D**, press **K** to fly, **J** for fast, **V** for "
			.. "minimap, and **I** for your progress board. Type **/quiz** to unlock tiers, **/map** for clickable "
			.. "travel, **/explain** for where you are, **/books** for 14 field guides, or open **Help Desk (/support)**!"
	end

	if has_any_sub(q, { "rotation", "axis", "axes" }) then
		local gl = glossary_body("n-fold rotation axis:")
			or "rotating by 360/n degrees leaves the object unchanged."
		return "**Rotation axes**: " .. gl .. " Rotations are proper symmetries — they never flip left and right! "
			.. "Visit Twofold Yard (2), Fourfold Tower (4), or Diagonal Cube (3) to try them."
	end

	-- 8. Warm greetings & thanks (whole-word matching so words like "which" never trigger "hi").
	if has_any_word(q, { "hi", "hello", "hey", "ciao", "greetings", "howdy" }) then
		return "Hi there! I'm **Prism** — even in offline mode my crystal notes are wide open. Tap one of the "
			.. "question buttons below, or ask me about mirrors, inversion, lattices, any symmetry world, or controls!"
	end
	if has_any_word(q, { "thanks", "thank", "thx", "cheers" }) then
		return "You're very welcome! Keep experimenting in the galleries and worlds — type /ask anytime you want "
			.. "a quick crystal note."
	end

	-- 9. Warm, helpful offline fallback (never repeats content.tutor.off or leaks Mystery Lab).
	return "My offline notes cover **symmetry operations** (mirrors, rotations, inversion, rotoinversion), "
		.. "**lattices, screw axes, glides, point & space groups**, all **Gallery 3 crystals**, any named world, "
		.. "and **controls**! Tap a question below, type /explain where you are, or open **Help Desk (/support)**."
end

return T
