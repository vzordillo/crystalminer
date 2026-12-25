package.path = "mods/crystalminer/?.lua;tests/?.lua;" .. package.path
local S = require("symmetry")
local content = require("content")
local Tutor = loadfile("mods/crystalminer/tutor.lua")(S, content)
local T = require("testlib")

print("tutor")

T.run("reference covers every region but not the Mystery Lab answer", function()
	local prompt = Tutor.tutor_system_prompt()
	for _, a in ipairs(content.regions) do T.ok(prompt:find(a.name, 1, true), a.name) end
	for _, a in ipairs(content.regions) do
		if a.hidden then T.ok(not prompt:find(a.hidden, 1, true), "hidden answer leaked: " .. a.hidden) end
	end
end)

T.run("symmetry prompt lists all 32 groups", function()
	local prompt = Tutor.symmetry_system_prompt()
	for _, e in ipairs(S.catalog) do T.ok(prompt:find(" " .. e.symbol .. " ", 1, true) or prompt:find("\n" .. e.symbol .. " ", 1, true), e.symbol) end
end)

T.run("ask request uses the model, low effort, fallbacks and a cached system prompt", function()
	local b = Tutor.ask_body("Why?", 2, "Square Court")
	T.eq(Tutor.URL, "https://api.anthropic.com/v1/messages")
	T.eq(b.model, "claude-opus-5-5")
	T.eq(b.max_tokens, 4096)
	T.eq(b.output_config.format, nil)
	T.eq(b.system[1].type, "text")
	T.eq(b.messages[1].role, "user")
	T.eq(#b.messages, 1)
	T.eq(b.output_config.effort, "low")
	T.eq(b.fallbacks, "default")
	T.eq(b.system[1].cache_control.type, "ephemeral")
	T.ok(b.messages[1].content:find("Square Court", 1, true))
	local hs = Tutor.headers("k")
	T.eq(#hs, 4)
	local h = table.concat(hs, "\n")
	T.ok(h:find("Content-Type: application/json", 1, true))
	T.ok(h:find("x-api-key: k", 1, true))
	T.ok(h:find("anthropic-version: 2023-06-01", 1, true))
	T.ok(h:find("anthropic-beta: server-side-fallback-2026-07-01", 1, true))
	for _, line in ipairs(hs) do T.ok(line:match("^[%w%-]+: %S"), "header format: " .. line) end
end)

T.run("symmetry request asks for a JSON schema with symbol and explanation", function()
	local b = Tutor.symmetry_body("a fourfold axis")
	T.eq(b.output_config.effort, "low")
	T.eq(b.fallbacks, "default")
	local f = b.output_config.format
	T.eq(f.type, "json_schema")
	T.eq(f.schema.type, "object")
	T.eq(f.schema.required[1], "symbol")
	T.eq(f.schema.required[2], "explanation")
	T.eq(f.schema.additionalProperties, false)
	T.eq(f.schema.properties.reason, nil)
	for k, prop in pairs(f.schema.properties) do
		T.eq(prop.type, "string", k)
		-- unsupported by structured outputs
		T.eq(prop.minLength, nil); T.eq(prop.maxLength, nil)
	end
	T.ok(b.messages[1].content:find("a fourfold axis", 1, true))
	-- ask bodies must not share the output_config table with symmetry bodies
	T.eq(Tutor.ask_body("x", 0, nil).output_config.format, nil)
end)

T.run("cut-off replies are not shown", function()
	local t, err = Tutor.response_text({ stop_reason = "max_tokens", content = { { type = "text", text = '{"symbol": "4' } } })
	T.ok(t == nil and err:find("cut off"))
	t = Tutor.response_text({ stop_reason = "end_turn", content = {
		{ type = "fallback", from = { model = "claude-opus-5-5" }, to = { model = "x" } },
		{ type = "text", text = "Hi" } } })
	T.eq(t, "Hi")
end)

T.run("question length is capped in characters, not bytes", function()
	T.eq(Tutor.char_count("abc"), 3)
	T.eq(Tutor.char_count("\u{00E9}\u{00E9}"), 2)
	T.eq(Tutor.check_length(string.rep("a", 300)), nil)
	T.ok(Tutor.check_length(string.rep("a", 301)):find("300"))
	T.eq(Tutor.check_length(string.rep("\u{00E9}", 300)), nil)
end)

T.run("cooldown per player and cap on requests in flight", function()
	local lim = Tutor.new_limiter()
	T.ok(Tutor.try_start(lim, "ann", 100))
	local ok, msg = Tutor.try_start(lim, "ann", 101)
	T.ok(not ok and msg:find("still thinking"))
	Tutor.finish(lim, "ann")
	ok, msg = Tutor.try_start(lim, "ann", 105)
	T.ok(not ok and msg:find("15 s"), msg)
	T.ok(Tutor.try_start(lim, "ann", 120))
	Tutor.finish(lim, "ann")
	-- server cap (default 6, overridable via new_limiter)
	for i = 1, 6 do T.ok(Tutor.try_start(lim, "p" .. i, 200)) end
	ok, msg = Tutor.try_start(lim, "p7", 200)
	T.ok(not ok and msg:find("other players"))
	T.eq(lim.last.p7, nil)
	Tutor.finish(lim, "p2")
	T.ok(Tutor.try_start(lim, "p7", 201))
	-- finishing twice does not free an extra slot
	Tutor.finish(lim, "p2")
	T.eq(lim.in_flight, 6)
	-- custom cap
	local lim2 = Tutor.new_limiter(5, 2)
	T.ok(Tutor.try_start(lim2, "a", 10)); T.ok(Tutor.try_start(lim2, "b", 10))
	T.ok(not Tutor.try_start(lim2, "c", 10))
end)

T.run("BUG-27: limiter prunes expired cooldown entries while preserving active cooldowns", function()
	local lim = Tutor.new_limiter(20, 6)
	T.ok(type(Tutor.prune_limiter) == "function", "Tutor.prune_limiter exported")
	T.ok(Tutor.try_start(lim, "alice", 1000)); Tutor.finish(lim, "alice")
	T.ok(Tutor.try_start(lim, "bob", 1015)); Tutor.finish(lim, "bob")
	T.ok(Tutor.try_start(lim, "busy_p", 1000)) -- still busy at t=1025
	-- At t=1021: alice expired (21 >= 20), bob still active (6 < 20), busy_p still busy.
	Tutor.prune_limiter(lim, 1021)
	T.eq(lim.last.alice, nil, "expired alice pruned")
	T.eq(lim.last.bob, 1015, "unexpired bob preserved")
	T.eq(lim.last.busy_p, 1000, "in-flight player entry preserved")
	-- Lazy prune on try_start also clears expired entries so lim.last stays bounded.
	Tutor.finish(lim, "busy_p")
	T.ok(Tutor.try_start(lim, "carol", 1040))
	T.eq(lim.last.bob, nil, "try_start lazily pruned expired bob")
	T.eq(lim.last.busy_p, nil, "try_start lazily pruned finished expired busy_p")
	T.eq(lim.last.carol, 1040, "active carol recorded")
end)

T.run("send reports an encode failure instead of hanging", function()
	local got
	Tutor.send({ fetch = function() error("should not fetch") end }, "k", {}, function() return nil, "bad" end,
		nil, function(t, e) got = e end)
	T.ok(got and got:find("could not send"))
	local req
	Tutor.send({ fetch = function(r, cb) req = r; cb({ succeeded = true, code = 200,
		data = '{"type":"message","stop_reason":"end_turn","content":[{"type":"text","text":"ok"}]}' }) end },
		"k", Tutor.ask_body("q", 0), function() return "{}" end,
		function(d) return { type = "message", stop_reason = "end_turn", content = { { type = "text", text = "ok" } } } end,
		function(t) got = t end)
	T.eq(req.method, "POST"); T.eq(req.url, Tutor.URL); T.eq(req.data, "{}"); T.eq(got, "ok")
end)

T.run("responses are read safely", function()
	T.eq(Tutor.response_text({ content = { { type = "text", text = "  A mirror.  " } }, stop_reason = "end_turn" }), "A mirror.")
	local t, err = Tutor.response_text({ stop_reason = "refusal", content = {} })
	T.ok(t == nil and err:find("can't answer"))
	t, err = Tutor.response_text({ type = "error", error = { type = "rate_limit_error" } })
	T.ok(t == nil and err:find("busy"))
	t, err = Tutor.response_text({ content = { { type = "thinking", thinking = "" } }, stop_reason = "end_turn" })
	T.ok(t == nil and err:find("nothing to say"))
end)


--------------------------------------------------------------------------- providers

-- Canonical text of a table (keys sorted), to compare requests exactly.
local function ser(v)
	local t = type(v)
	if t == "string" then return string.format("%q", v) end
	if t ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. ser(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- Minimal JSON decoder standing in for core.parse_json(s, nil, true): nil, err on bad input.
local function json_decode(s)
	local i = 1
	local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
	local value
	local function str()
		local out = {}
		i = i + 1
		while true do
			local c = s:sub(i, i)
			if c == "" then error("unterminated string") end
			if c == '"' then i = i + 1; return table.concat(out) end
			if c == "\\" then
				local e = s:sub(i + 1, i + 1)
				out[#out + 1] = ({ n = "\n", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" })[e] or error("escape")
				i = i + 2
			else
				out[#out + 1] = c; i = i + 1
			end
		end
	end
	function value()
		ws()
		local c = s:sub(i, i)
		if c == "{" then
			local o = {}; i = i + 1; ws()
			if s:sub(i, i) == "}" then i = i + 1; return o end
			while true do
				ws(); if s:sub(i, i) ~= '"' then error("key") end
				local k = str(); ws()
				if s:sub(i, i) ~= ":" then error("colon") end
				i = i + 1; o[k] = value(); ws()
				local d = s:sub(i, i); i = i + 1
				if d == "}" then return o end
				if d ~= "," then error("comma") end
			end
		elseif c == "[" then
			local a = {}; i = i + 1; ws()
			if s:sub(i, i) == "]" then i = i + 1; return a end
			while true do
				a[#a + 1] = value(); ws()
				local d = s:sub(i, i); i = i + 1
				if d == "]" then return a end
				if d ~= "," then error("comma") end
			end
		elseif c == '"' then return str()
		elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
		elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
		elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
		else
			local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
			if not n or n == "" then error("unexpected " .. c) end
			i = i + #n; return tonumber(n)
		end
	end
	local ok, v = pcall(function() local v = value(); ws(); if i <= #s then error("trailing") end; return v end)
	if not ok then return nil, v end
	return v
end

local function settings(t) return function(k) return t[k] end end
local no_env = function() return nil end
local OC = { ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_model"] = "llama3.2" }

-- Captured from tutor.lua before the provider setting was added (system prompt text replaced by
-- <SYSTEM> because content.lua may change; it is compared to tutor_system_prompt() separately).
local GOLDEN_ASK = [==[{fallbacks="default",max_tokens=4096,messages={1={content="Student tier: 2\
Student is in: Square Court\
Question: Why is a mirror a symmetry?",role="user"}},model="claude-opus-5-5",output_config={effort="low"},system={1={cache_control={type="ephemeral"},text="<SYSTEM>",type="text"}}}]==]
local GOLDEN_SYM = [==[{fallbacks="default",max_tokens=4096,messages={1={content="Description: a fourfold axis with mirrors",role="user"}},model="claude-opus-5-5",output_config={effort="low",format={schema={additionalProperties=false,properties={explanation={description="One short sentence for a student explaining which words in the description led to this symbol. Do not list the group's operations.",type="string"},symbol={description="Hermann-Mauguin symbol of the crystallographic point group that matches the description, exactly as written in the list, or 'none' if no point group matches",type="string"}},required={1="symbol",2="explanation"},type="object"},type="json_schema"}},system={1={cache_control={type="ephemeral"},text="<SYSTEM>",type="text"}}}]==]
local GOLDEN_FETCH = [==[{data="BODY",extra_headers={1="Content-Type: application/json",2="x-api-key: sk-test",3="anthropic-version: 2023-06-01",4="anthropic-beta: server-side-fallback-2026-07-01"},method="POST",timeout=90,url="https://api.anthropic.com/v1/messages"}]==]

T.run("anthropic, by provider or by prefix: its requests are byte-for-byte unchanged", function()
	for _, get in ipairs({ settings({ ["crystalminer.anthropic_api_key"] = "sk-test", ["crystalminer.tutor_model"] = "anthropic/claude-opus-5-5" }),
		settings({ ["crystalminer.anthropic_api_key"] = "sk-test", ["crystalminer.tutor_provider"] = "anthropic" }) }) do
		local cfg, off = Tutor.config(get, no_env)
		T.eq(off, nil); T.eq(cfg.provider, "anthropic"); T.eq(cfg.api_key, "sk-test")
		local a = Tutor.ask_request(cfg, "Why is a mirror a symmetry?", 2, "Square Court")
		T.eq(a.system[1].text, Tutor.tutor_system_prompt()); a.system[1].text = "<SYSTEM>"
		T.eq(ser(a), GOLDEN_ASK)
		local s = Tutor.symmetry_request(cfg, "a fourfold axis with mirrors")
		T.eq(s.system[1].text, Tutor.symmetry_system_prompt()); s.system[1].text = "<SYSTEM>"
		T.eq(ser(s), GOLDEN_SYM)
		-- the old entry points give the same
		local a2 = Tutor.ask_body("Why is a mirror a symmetry?", 2, "Square Court"); a2.system[1].text = "<SYSTEM>"
		T.eq(ser(a2), GOLDEN_ASK)
		local req
		Tutor.send({ fetch = function(r) req = r end }, cfg, { x = 1 }, function() return "BODY" end, nil, function() end)
		T.eq(ser(req), GOLDEN_FETCH)
		Tutor.send({ fetch = function(r) req = r end }, "sk-test", { x = 1 }, function() return "BODY" end, nil, function() end)
		T.eq(ser(req), GOLDEN_FETCH)
		-- send_symmetry sends the Anthropic body once, with no retries
		local n = 0
		Tutor.send_symmetry({ fetch = function(r, cb) n = n + 1; req = r
			cb({ succeeded = true, code = 500, data = "x" }) end }, cfg, "a fourfold axis with mirrors",
			function(b) return ser(b) end, function() return nil end, function() end)
		T.eq(n, 1); T.eq(req.url, Tutor.URL)
		local sym = Tutor.symmetry_body("a fourfold axis with mirrors")
		T.eq(req.data, ser(sym))
	end
end)

T.run("anthropic key: setting, then ANTHROPIC_API_KEY, else off", function()
	local A = { ["crystalminer.tutor_provider"] = "anthropic" }
	local cfg, off = Tutor.config(settings(A), function(k) return k == "ANTHROPIC_API_KEY" and "env-key" or nil end)
	T.eq(off, nil); T.eq(cfg.api_key, "env-key")
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "anthropic", ["crystalminer.anthropic_api_key"] = "" }), no_env)
	T.eq(off, "no API key set")
	cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "anthropic", ["crystalminer.anthropic_api_key"] = "sk-secret" }), no_env)
	T.ok(not Tutor.describe(cfg):find("sk-secret", 1, true))
	local _, why = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "nonsense" }), no_env)
	T.ok(why:find("unknown"), why)
end)

T.run("openai_compatible settings: base URL, model, key, env, timeout, tokens", function()
	local cfg, off = Tutor.config(settings(OC), no_env)
	T.eq(off, nil)
	T.eq(cfg.url, "http://localhost:11434/v1/chat/completions")
	T.eq(cfg.api_key, nil); T.eq(cfg.timeout, 60); T.eq(cfg.ask_tokens, 400); T.eq(cfg.symmetry_tokens, 200)
	local s = {}
	for k, v in pairs(OC) do s[k] = v end
	s["crystalminer.tutor_base_url"] = " https://openrouter.ai/api/v1/ "
	cfg = Tutor.config(settings(s), no_env)
	T.eq(cfg.url, "https://openrouter.ai/api/v1/chat/completions")
	s["crystalminer.tutor_base_url"] = "http://127.0.0.1:8080/v1"
	T.eq(Tutor.config(settings(s), no_env).url, "http://127.0.0.1:8080/v1/chat/completions")
	s["crystalminer.tutor_base_url"] = "localhost:11434"
	local _, why = Tutor.config(settings(s), no_env)
	T.ok(why and why:find("http"), why)
	s["crystalminer.tutor_base_url"] = nil
	cfg = Tutor.config(settings(s), function(k) return k == "CRYSTALMINER_TUTOR_API_KEY" and "env-secret" or nil end)
	T.eq(cfg.api_key, "env-secret")
	T.ok(not Tutor.describe(cfg):find("env-secret", 1, true))
	T.ok(Tutor.describe(cfg):find("llama3.2", 1, true) and Tutor.describe(cfg):find("localhost:11434", 1, true))
	s["crystalminer.tutor_api_key"] = "set-secret"
	T.eq(Tutor.config(settings(s), no_env).api_key, "set-secret")
	s["crystalminer.tutor_timeout"] = "120"; s["crystalminer.tutor_max_tokens"] = "2000"
	cfg = Tutor.config(settings(s), no_env)
	T.eq(cfg.timeout, 120); T.eq(cfg.ask_tokens, 2000); T.eq(cfg.symmetry_tokens, 2000)
	s["crystalminer.tutor_model"] = "  "
	_, why = Tutor.config(settings(s), no_env)
	T.ok(why and why:find("tutor_model"), why)
	s["crystalminer.tutor_model"] = "m"; s["crystalminer.tutor_api_key"] = "a\nb"
	_, why = Tutor.config(settings(s), no_env)
	T.ok(why and why:find("control"), why)
	s["crystalminer.tutor_api_key"] = nil; s["crystalminer.tutor_base_url"] = "https://u:p@example.org/v1"
	T.ok(not Tutor.describe(Tutor.config(settings(s), no_env)):find("u:p", 1, true))
end)

T.run("openai_compatible requests: same prompts, no Anthropic fields or headers", function()
	local cfg = Tutor.config(settings(OC), no_env)
	local b = Tutor.ask_request(cfg, "Why?", 2, "Square Court")
	T.eq(b.model, "llama3.2"); T.eq(b.max_tokens, 400); T.eq(b.temperature, 0.2)
	T.eq(#b.messages, 2)
	T.eq(b.messages[1].role, "system"); T.eq(b.messages[1].content, Tutor.tutor_system_prompt())
	T.eq(b.messages[2].role, "user")
	T.eq(b.messages[2].content, Tutor.ask_body("Why?", 2, "Square Court").messages[1].content)
	for _, k in ipairs({ "system", "output_config", "fallbacks", "response_format", "stream" }) do T.eq(b[k], nil, k) end
	local hs = Tutor.openai_headers(cfg.api_key)
	T.eq(ser(hs), '{1="Content-Type: application/json"}')
	hs = Tutor.openai_headers("k1")
	T.eq(ser(hs), '{1="Content-Type: application/json",2="Authorization: Bearer k1"}')
	for _, line in ipairs(hs) do T.ok(line:match("^[%w%-]+: %S"), "header format: " .. line) end

	local s = Tutor.symmetry_request(cfg, "a fourfold axis")
	T.eq(s.max_tokens, 200)
	T.ok(s.messages[1].content:sub(1, #Tutor.symmetry_system_prompt()) == Tutor.symmetry_system_prompt())
	T.ok(s.messages[1].content:find('"symbol"', 1, true) and s.messages[1].content:find("JSON", 1, true))
	T.eq(s.messages[2].content, "Description: a fourfold axis")
	local rf = s.response_format
	T.eq(rf.type, "json_schema"); T.eq(rf.json_schema.strict, true)
	T.ok(rf.json_schema.name:match("^[%w_%-]+$") and #rf.json_schema.name <= 64)
	T.eq(ser(rf.json_schema.schema), ser(Tutor.symmetry_body("x").output_config.format.schema))
	for _, k in ipairs({ "system", "output_config", "fallbacks" }) do T.eq(s[k], nil, k) end
	T.eq(ser(Tutor.symmetry_request(cfg, "x", "json_object").response_format), '{type="json_object"}')
	T.eq(Tutor.symmetry_request(cfg, "x", "none").response_format, nil)

	local req, got
	Tutor.send({ fetch = function(r, cb) req = r; cb({ succeeded = true, code = 200,
		data = '{"choices":[{"index":0,"message":{"role":"assistant","content":"Tutor: A mirror."},"finish_reason":"stop"}]}' }) end },
		cfg, b, function(x) return ser(x) end, json_decode, function(t) got = t end)
	T.eq(req.url, "http://localhost:11434/v1/chat/completions"); T.eq(req.method, "POST"); T.eq(req.timeout, 60)
	T.eq(ser(req.extra_headers), '{1="Content-Type: application/json"}')
	T.eq(got, "Tutor: A mirror."); T.eq(Tutor.strip_label(got), "A mirror.")
	T.eq(Tutor.strip_label("A mirror."), "A mirror.")
end)

T.run("openai_compatible responses are read safely", function()
	local function r(content, fr) return { choices = { { message = { role = "assistant", content = content }, finish_reason = fr } } } end
	T.eq(Tutor.openai_response_text(r("  A mirror.  ", "stop"), 200), "A mirror.")
	T.eq(Tutor.openai_response_text(r("<think>\nhmm\n</think>\n\nA mirror.", "stop"), 200), "A mirror.")
	local t, err = Tutor.openai_response_text(r("<think>still thinking", "stop"), 200)
	T.ok(t == nil and err:find("nothing to say"))
	t, err = Tutor.openai_response_text(r('{"symbol": "4', "length"), 200)
	T.ok(t == nil and err:find("cut off"))
	t, err = Tutor.openai_response_text(r("x", "content_filter"), 200)
	T.ok(t == nil and err:find("can't answer"))
	t, err = Tutor.openai_response_text({ error = { message = "model \"x\" not found", type = "api_error" } }, 404)
	T.ok(t == nil and err:find("does not know"), err)
	t, err = Tutor.openai_response_text({ error = { message = "Input should be 'text' or 'json_object'" } }, 500)
	T.ok(t == nil and err:find("500"), err)
	t, err = Tutor.openai_response_text({ error = { message = "bad key" } }, 401)
	T.ok(t == nil and err:find("API key"))
	t, err = Tutor.openai_response_text({ error = "plain string" }, 200)
	T.ok(t == nil and err:find("unavailable"))
	t, err = Tutor.openai_response_text({ choices = {} }, 200)
	T.ok(t == nil and err:find("unreadable"))
	t, err = Tutor.openai_response_text("garbage", 200)
	T.ok(t == nil and err:find("unreadable"))
	t, err = Tutor.openai_response_text(r(nil, "stop"), 200)
	T.ok(t == nil and err:find("nothing to say"))
	T.eq(Tutor.openai_response_text(r({ { type = "text", text = "A " }, { type = "text", text = "mirror." } }, "stop"), 200), "A mirror.")
	-- through send: non-JSON error bodies, unreadable 200s, network failure, timeout
	local cfg = Tutor.config(settings(OC), no_env)
	local function via(res)
		local got, gerr
		Tutor.send({ fetch = function(_, cb) cb(res) end }, cfg, {}, function() return "{}" end, json_decode,
			function(a, b) got, gerr = a, b end)
		return got, gerr
	end
	t, err = via({ succeeded = true, code = 500, data = "Internal Server Error" }); T.ok(t == nil and err:find("500"), err)
	t, err = via({ succeeded = true, code = 200, data = "<html>" }); T.ok(t == nil and err:find("unreadable"), err)
	t, err = via({ succeeded = false, code = 0, data = "" }); T.ok(t == nil and err:find("reached"), err)
	t, err = via({ succeeded = false, timeout = true, code = 0, data = "" }); T.ok(t == nil and err:find("too long"), err)
	t, err = via({ succeeded = true, code = 200, data = '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}' })
	T.eq(t, "ok")
end)

T.run("symmetry falls back from json_schema to json_object to no response_format", function()
	local cfg = Tutor.config(settings(OC), no_env)
	local function run(responses)
		local sent, n, got, gerr, calls = {}, 0, nil, nil, 0
		Tutor.send_symmetry({ fetch = function(r, cb)
			n = n + 1; sent[n] = r.data; cb(responses[n] or responses[#responses]) end },
			cfg, "a fourfold axis", function(b) return ser(b.response_format) end, json_decode,
			function(a, b) calls = calls + 1; got, gerr = a, b end)
		T.eq(calls, 1)
		return sent, got, gerr
	end
	local ok200 = { succeeded = true, code = 200,
		data = '{"choices":[{"message":{"content":"{\\"symbol\\": \\"4\\", \\"explanation\\": \\"x\\"}"},"finish_reason":"stop"}]}' }
	local bad = { succeeded = true, code = 500,
		data = '{"error":{"message":"Input should be \'text\' or \'json_object\'","type":"internal_server_error"}}' }
	local sent, got = run({ ok200 })
	T.eq(#sent, 1); T.eq(sent[1], ser({ type = "json_schema", json_schema = {
		name = "point_group_choice", schema = Tutor.symmetry_body("x").output_config.format.schema, strict = true } }))
	T.eq(got, '{"symbol": "4", "explanation": "x"}')
	sent, got = run({ bad, ok200 })
	T.eq(#sent, 2); T.eq(sent[2], '{type="json_object"}'); T.ok(got)
	sent, got = run({ bad, { succeeded = true, code = 400, data = "Bad Request" }, ok200 })
	T.eq(#sent, 3); T.eq(sent[3], "nil"); T.ok(got)
	local err
	sent, got, err = run({ bad, bad, bad })
	T.eq(#sent, 3); T.eq(got, nil); T.ok(err:find("500"))
	-- not retried: success with a bad answer, auth, missing model, rate limit, network failure
	for _, res in ipairs({ { succeeded = true, code = 200, data = '{"choices":[{"message":{"content":"x"},"finish_reason":"length"}]}' },
		{ succeeded = true, code = 401, data = '{"error":{"message":"no"}}' },
		{ succeeded = true, code = 404, data = "404 page not found" },
		{ succeeded = true, code = 429, data = "" },
		{ succeeded = false, code = 0, data = "" } }) do
		sent = run({ res })
		T.eq(#sent, 1, ser(res))
	end
end)

T.run("the symbol is extracted defensively and only engine-known symbols pass", function()
	local sym, note = Tutor.choose_symbol('{"symbol": "4mm", "explanation": "Fourfold axis with mirrors."}', json_decode)
	T.eq(sym, "4mm"); T.eq(note, "Fourfold axis with mirrors.")
	sym = Tutor.choose_symbol('```json\n{"symbol": "4mm", "explanation": "x"}\n```', json_decode); T.eq(sym, "4mm")
	sym = Tutor.choose_symbol('```\n{"symbol":"m","explanation":"x"}\n```', json_decode); T.eq(sym, "m")
	sym = Tutor.choose_symbol('Sure! Here is my answer: {"symbol": " 2 ", "explanation": "x"} Hope it helps.', json_decode)
	T.eq(sym, "2")
	sym, note = Tutor.choose_symbol('{"symbol": "none", "explanation": ""}', json_decode); T.eq(sym, "none"); T.eq(note, nil)
	sym, note = Tutor.choose_symbol('{"symbol": "4mm", "explanation": "' .. string.rep("a", 301) .. '"}', json_decode)
	T.eq(sym, "4mm"); T.eq(note, nil)
	sym = Tutor.choose_symbol('{"symbol": "4mm"}', json_decode); T.eq(sym, "4mm")
	-- wrong answers seen from small local models, and garbage
	for _, bad in ipairs({ '{"symbol": "I420", "explanation": "x"}', '{"symbol": "cmm", "explanation": "x"}',
		'{"symbol": 4}', '{"group": "4mm"}', "4mm", "I think it is 4mm.", "", "{", "[]" }) do
		local s2, msg = Tutor.choose_symbol(bad, json_decode)
		T.eq(s2, nil, bad); T.ok(msg:find("could not pick a valid symmetry"), bad)
	end
	T.eq(Tutor.choose_symbol(nil, json_decode), nil)
	-- every accepted symbol is one the engine resolves
	for _, e in ipairs(S.catalog) do
		local s3 = Tutor.choose_symbol('{"symbol": "' .. e.symbol .. '", "explanation": "x"}', json_decode)
		T.eq(S.point_group(s3).symbol, e.symbol)
	end
end)

T.run("limits are configurable and bounded for both providers", function()
	T.eq(Tutor.COOLDOWN, 20); T.eq(Tutor.MAX_IN_FLIGHT, 6); T.eq(Tutor.MAX_CHARS, 300); T.eq(Tutor.MAX_TOKENS, 4096)
	local cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible",
		["crystalminer.tutor_model"] = "m", ["crystalminer.tutor_max_tokens"] = "999999",
		["crystalminer.tutor_max_in_flight"] = "12" }), no_env)
	T.eq(cfg.ask_tokens, 4096); T.eq(cfg.max_in_flight, 12)
	cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible",
		["crystalminer.tutor_model"] = "m", ["crystalminer.tutor_timeout"] = "1",
		["crystalminer.tutor_max_in_flight"] = "999" }), no_env)
	T.eq(cfg.timeout, 5); T.eq(cfg.max_in_flight, 64)
end)

T.run("deepseek preset: hosted URL, model and the DEEPSEEK_API_KEY variable", function()
	local env = function(k) return ({ DEEPSEEK_API_KEY = "ds-env", CRYSTALMINER_TUTOR_API_KEY = "other" })[k] end
	-- The base URL setting's default (Ollama) is what Luanti hands back when it was never changed.
	local cfg, off = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "deepseek",
		["crystalminer.tutor_base_url"] = Tutor.DEFAULT_BASE_URL }), env)
	T.eq(off, nil)
	T.eq(cfg.provider, "openai_compatible"); T.eq(cfg.service, "DeepSeek")
	T.eq(cfg.url, "https://api.deepseek.com/chat/completions"); T.eq(cfg.model, "deepseek-flash")
	T.eq(cfg.api_key, "ds-env")
	T.ok(not Tutor.describe(cfg):find("ds-env", 1, true), "the key must never be logged")
	T.ok(Tutor.describe(cfg):find("deepseek", 1, true))
	-- The settings win over the preset.
	cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "deepseek", ["crystalminer.tutor_model"] = "deepseek-v4-pro",
		["crystalminer.tutor_api_key"] = "ds-set", ["crystalminer.tutor_base_url"] = "https://proxy.example/v1" }), env)
	T.eq(cfg.model, "deepseek-v4-pro"); T.eq(cfg.api_key, "ds-set"); T.eq(cfg.url, "https://proxy.example/v1/chat/completions")
	-- Without a key the tutor stays off and says why.
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "deepseek" }), no_env)
	T.ok(off and off:find("DEEPSEEK_API_KEY"), off)
end)

T.run("chat request: answered turns only, alternating, the newest last, with the chat prompt", function()
	local cfg = Tutor.config(settings(OC), no_env)
	local history = {
		{ role = "user", text = "What is a mirror?" }, { role = "assistant", text = "A reflection." },
		{ role = "user", text = "Lost question" }, { role = "error", text = "The tutor could not be reached." },
		{ role = "user", text = "And inversion?" }, { role = "assistant", text = "Through a point." },
	}
	local b = Tutor.chat_request(cfg, history, "Which is in m-3m?", 3, "Kaleidoscope")
	T.eq(b.model, "llama3.2"); T.eq(b.max_tokens, Tutor.CHAT_TOKENS)
	T.eq(#b.messages, 6)
	T.eq(b.messages[1].role, "system"); T.eq(b.messages[1].content, Tutor.chat_system_prompt())
	local roles = {}
	for i = 2, #b.messages do roles[#roles + 1] = b.messages[i].role end
	T.eq(table.concat(roles, " "), "user assistant user assistant user")
	T.eq(b.messages[4].content, "And inversion?")
	T.eq(b.messages[6].content, "Student tier: 3\nStudent is in: Kaleidoscope\nQuestion: Which is in m-3m?")
	-- Claude gets the same turns in its own format.
	local a = Tutor.chat_request({ provider = "anthropic" }, history, "Which is in m-3m?", 3, nil)
	T.eq(#a.messages, 5); T.eq(a.messages[1].role, "user"); T.eq(a.system[1].text, Tutor.chat_system_prompt())
	T.ok(a.messages[5].content:find("Student is in: the museum", 1, true))
	-- A long conversation sends only the last T.CHAT_HISTORY messages, starting with a question.
	local long = {}
	for i = 1, 20 do
		long[#long + 1] = { role = "user", text = "q" .. i }
		long[#long + 1] = { role = "assistant", text = "a" .. i }
	end
	b = Tutor.chat_request(cfg, long, "last", 0, nil)
	T.eq(#b.messages, Tutor.CHAT_HISTORY + 2)
	T.eq(b.messages[2].role, "user"); T.eq(b.messages[2].content, "q" .. (20 - Tutor.CHAT_HISTORY / 2 + 1))
end)

T.run("chat prompt: galleries, real-world examples, sculptures, same rules, no hidden answer", function()
	local p = Tutor.chat_system_prompt()
	T.ok(p:find(content.tutor.name, 1, true))
	T.ok(p:find("Use only the reference below", 1, true))
	T.ok(p:find("Do not give away quiz answers", 1, true))
	T.ok(p:find(content.museum.exhibits[1].facts[1], 1, true), "museum facts")
	T.ok(p:find(content.lobby.history[1].who, 1, true), "history")
	T.ok(p:find("H2O", 1, true) and p:find("Kyanite", 1, true) and p:find("Escher", 1, true), "guides real-world examples")
	T.ok(p:find("Fluorite", 1, true) and p:find("Pyrite", 1, true) and p:find("Halite", 1, true), "museum sculptures")
	for _, a in ipairs(content.regions) do
		if a.hidden then T.ok(not p:find(a.hidden, 1, true), "hidden answer leaked: " .. a.hidden) end
	end
end)

local function env(t) return function(k) return t[k] end end

T.run("the default model is deepseek/deepseek-flash, with DEEPSEEK_API_KEY", function()
	local cfg, off = Tutor.config(settings({}), env({ DEEPSEEK_API_KEY = "ds" }))
	T.eq(off, nil); T.eq(cfg.prefix, "deepseek"); T.eq(cfg.model, "deepseek-flash")
	T.eq(cfg.url, "https://api.deepseek.com/chat/completions"); T.eq(cfg.api_key, "ds")
	-- Without a key it is off and says which variable to set.
	local _, why = Tutor.config(settings({}), no_env)
	T.ok(why and why:find("DEEPSEEK_API_KEY", 1, true), why)
end)

T.run("provider/model, as in LiteLLM: each provider's address and key variable", function()
	local keys = { OPENAI_API_KEY = "o", GEMINI_API_KEY = "g", GROQ_API_KEY = "q", MISTRAL_API_KEY = "m", OPENROUTER_API_KEY = "r",
		TOGETHERAI_API_KEY = "t", XAI_API_KEY = "x", FIREWORKS_AI_API_KEY = "f", PERPLEXITYAI_API_KEY = "p", CEREBRAS_API_KEY = "c" }
	local cases = {
		{ "openai/gpt-5.5", "https://api.openai.com/v1", "gpt-5.5", "o" },
		{ "gemini/gemini-3-flash", "https://generativelanguage.googleapis.com/v1beta/openai", "gemini-3-flash", "g" },
		{ "groq/llama-4-scout", "https://api.groq.com/openai/v1", "llama-4-scout", "q" },
		{ "mistral/mistral-large-latest", "https://api.mistral.ai/v1", "mistral-large-latest", "m" },
		{ "openrouter/meta-llama/llama-4-maverick", "https://openrouter.ai/api/v1", "meta-llama/llama-4-maverick", "r" },
		{ "together_ai/Qwen/Qwen3-235B", "https://api.together.xyz/v1", "Qwen/Qwen3-235B", "t" },
		{ "xai/grok-4", "https://api.x.ai/v1", "grok-4", "x" },
		{ "fireworks_ai/accounts/fireworks/models/glm-5", "https://api.fireworks.ai/inference/v1", "accounts/fireworks/models/glm-5", "f" },
		{ "perplexity/sonar", "https://api.perplexity.ai", "sonar", "p" },
		{ "cerebras/qwen-3-coder", "https://api.cerebras.ai/v1", "qwen-3-coder", "c" },
		{ "deepseek/deepseek-v4-pro", "https://api.deepseek.com", "deepseek-v4-pro", nil },
	}
	for _, c in ipairs(cases) do
		local cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = c[1] }), env(keys))
		if c[4] then T.eq(off, nil, c[1]) end
		T.eq(cfg.provider, "openai_compatible", c[1]); T.eq(cfg.base_url, c[2], c[1]); T.eq(cfg.model, c[3], c[1])
		if c[4] then T.eq(cfg.api_key, c[4], c[1]) end
		T.eq(Tutor.ask_request(cfg, "Why?", 1, nil).model, c[3], c[1])
	end
	-- A missing key names its variable.
	local _, why = Tutor.config(settings({ ["crystalminer.tutor_model"] = "gemini/gemini-3-flash" }), no_env)
	T.ok(why and why:find("GEMINI_API_KEY", 1, true), why)
end)

T.run("anthropic/<model> sends that Claude model to the Messages API", function()
	local cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = "anthropic/claude-sonnet-5-5" }), env({ ANTHROPIC_API_KEY = "a" }))
	T.eq(off, nil); T.eq(cfg.provider, "anthropic"); T.eq(cfg.url, Tutor.URL)
	T.eq(Tutor.ask_request(cfg, "Why?", 1, nil).model, "claude-sonnet-5-5")
	T.eq(Tutor.symmetry_request(cfg, "a mirror").model, "claude-sonnet-5-5")
	T.eq(Tutor.chat_request(cfg, {}, "Why?", 1, nil).model, "claude-sonnet-5-5")
end)

T.run("local servers and a LiteLLM proxy: no key needed, the address from LiteLLM's variables", function()
	local cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = "ollama/llama3.2" }), no_env)
	T.eq(off, nil); T.eq(cfg.url, "http://localhost:11434/v1/chat/completions"); T.eq(cfg.model, "llama3.2"); T.eq(cfg.api_key, nil)
	-- LiteLLM's OLLAMA_API_BASE has no /v1; it is added.
	cfg = Tutor.config(settings({ ["crystalminer.tutor_model"] = "ollama_chat/qwen3" }), env({ OLLAMA_API_BASE = "http://gpu-box:11434/" }))
	T.eq(cfg.url, "http://gpu-box:11434/v1/chat/completions")
	cfg, off = Tutor.config(settings({ ["crystalminer.tutor_model"] = "litellm_proxy/bedrock-claude" }),
		env({ LITELLM_PROXY_API_BASE = "http://0.0.0.0:4000", LITELLM_PROXY_API_KEY = "sk-proxy" }))
	T.eq(off, nil); T.eq(cfg.url, "http://0.0.0.0:4000/v1/chat/completions"); T.eq(cfg.model, "bedrock-claude"); T.eq(cfg.api_key, "sk-proxy")
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_model"] = "litellm_proxy/x" }), no_env).url, "http://localhost:4000/v1/chat/completions")
	-- vLLM has no usual address, so it must be given.
	local _, why = Tutor.config(settings({ ["crystalminer.tutor_model"] = "hosted_vllm/qwen" }), no_env)
	T.ok(why and why:find("HOSTED_VLLM_API_BASE", 1, true), why)
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_model"] = "hosted_vllm/qwen", ["crystalminer.tutor_base_url"] = "http://h:8000/v1" }), no_env).url,
		"http://h:8000/v1/chat/completions")
end)

T.run("choosing the model: setting, then CRYSTALMINER_TUTOR_MODEL; a prefix wins; a bare name needs one", function()
	local e = env({ CRYSTALMINER_TUTOR_MODEL = "openai/gpt-5.5", OPENAI_API_KEY = "o" })
	T.eq(Tutor.config(settings({}), e).model, "gpt-5.5")
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_model"] = "groq/llama-4" }), e).prefix, "groq")
	-- An old "provider = deepseek" with a model from another provider follows the model.
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_provider"] = "deepseek", ["crystalminer.tutor_model"] = "openai/gpt-5.5" }), e).prefix, "openai")
	-- A provider setting with a bare model name still works.
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_provider"] = "mistral", ["crystalminer.tutor_model"] = "mistral-small" }), no_env).base_url, "https://api.mistral.ai/v1")
	local _, why = Tutor.config(settings({ ["crystalminer.tutor_model"] = "llama3.2" }), no_env)
	T.ok(why and why:find("provider in front", 1, true) and why:find("ollama", 1, true), why)
	-- openai_compatible keeps the model's name as it is, slashes and all.
	T.eq(Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_model"] = "openai/gpt-oss-20b",
		["crystalminer.tutor_base_url"] = "https://api.groq.com/openai/v1" }), no_env).model, "openai/gpt-oss-20b")
end)

T.run("a limiter can have a shorter wait between questions", function()
	local lim = Tutor.new_limiter(5)
	T.ok(Tutor.try_start(lim, "ann", 100)); Tutor.finish(lim, "ann")
	local ok, msg = Tutor.try_start(lim, "ann", 102)
	T.ok(not ok and msg:find("3 s"), msg)
	T.ok(Tutor.try_start(lim, "ann", 105))
end)

-- Settings written before the provider/model setting (tutor_provider anthropic or openai_compatible) must keep working.
T.run("old settings: anthropic with its key is still Claude, whatever tutor_model holds", function()
	local A = { ["crystalminer.tutor_provider"] = "anthropic", ["crystalminer.anthropic_api_key"] = "sk-ant-old" }
	local cfg, off = Tutor.config(settings(A), no_env)
	T.eq(off, nil); T.eq(cfg.provider, "anthropic"); T.eq(cfg.url, "https://api.anthropic.com/v1/messages")
	T.eq(cfg.model, "claude-opus-5-5"); T.eq(cfg.api_key, "sk-ant-old")
	-- A model name left over from an earlier openai_compatible setup was ignored by the anthropic provider, and still is.
	A["crystalminer.tutor_model"] = "llama3.2"
	cfg, off = Tutor.config(settings(A), no_env)
	T.eq(off, nil); T.eq(cfg.provider, "anthropic"); T.eq(cfg.model, "claude-opus-5-5")
	T.eq(Tutor.ask_request(cfg, "Why?", 1, nil).model, "claude-opus-5-5")
	-- A Claude model name is used.
	A["crystalminer.tutor_model"] = "claude-sonnet-5-5"
	T.eq(Tutor.config(settings(A), no_env).model, "claude-sonnet-5-5")
	-- ANTHROPIC_API_KEY comes before the shared Tutor: API key, which may hold another provider's key.
	local B = { ["crystalminer.tutor_provider"] = "anthropic", ["crystalminer.tutor_api_key"] = "ds-leftover" }
	cfg = Tutor.config(settings(B), env({ ANTHROPIC_API_KEY = "a-env" }))
	T.eq(cfg.api_key, "a-env")
	cfg, off = Tutor.config(settings(B), no_env)
	T.eq(off, nil); T.eq(cfg.api_key, "ds-leftover")
end)

T.run("old settings: openai_compatible at https://api.deepseek.com is DeepSeek", function()
	local D = { ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_base_url"] = "https://api.deepseek.com",
		["crystalminer.tutor_model"] = "deepseek-flash" }
	-- The key in the setting, in CRYSTALMINER_TUTOR_API_KEY (as before), or in DEEPSEEK_API_KEY (as the README now says).
	for _, case in ipairs({
		{ settings = { ["crystalminer.tutor_api_key"] = "k-set" }, env = {}, key = "k-set" },
		{ settings = {}, env = { CRYSTALMINER_TUTOR_API_KEY = "k-cm" }, key = "k-cm" },
		{ settings = {}, env = { DEEPSEEK_API_KEY = "k-ds" }, key = "k-ds" },
		{ settings = {}, env = { DEEPSEEK_API_KEY = "k-ds", CRYSTALMINER_TUTOR_API_KEY = "k-cm" }, key = "k-cm" },
	}) do
		local s = {}
		for k, v in pairs(D) do s[k] = v end
		for k, v in pairs(case.settings) do s[k] = v end
		local cfg, off = Tutor.config(settings(s), env(case.env))
		T.eq(off, nil)
		T.eq(cfg.provider, "openai_compatible"); T.eq(cfg.service, "DeepSeek")
		T.eq(cfg.url, "https://api.deepseek.com/chat/completions"); T.eq(cfg.model, "deepseek-flash")
		T.eq(cfg.api_key, case.key)
		T.ok(not Tutor.describe(cfg):find(case.key, 1, true), "the key must never be logged")
		local req
		Tutor.send({ fetch = function(r) req = r end }, cfg, Tutor.chat_request(cfg, {}, "Why?", 1, nil),
			function(b) return ser(b) end, nil, function() end)
		T.eq(req.url, "https://api.deepseek.com/chat/completions")
		T.ok(req.data:find('model="deepseek-flash"', 1, true), req.data)
		T.eq(req.extra_headers[2], "Authorization: Bearer " .. case.key)
	end
	-- With a trailing slash, and with no key at all (as before: the server answers 401, the tutor is not switched off).
	D["crystalminer.tutor_base_url"] = "https://api.deepseek.com/"
	local cfg, off = Tutor.config(settings(D), no_env)
	T.eq(off, nil); T.eq(cfg.url, "https://api.deepseek.com/chat/completions"); T.eq(cfg.api_key, nil)
	-- A local server is not taken for a hosted provider.
	cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_model"] = "m",
		["crystalminer.tutor_base_url"] = "http://127.0.0.1:8000/v1" }), env({ DEEPSEEK_API_KEY = "k-ds" }))
	T.eq(cfg.service, nil); T.eq(cfg.api_key, nil)
end)

T.run("provider error details never show an API key", function()
	-- Fake keys are put together here, so that no key-shaped string is in the repository.
	local key = "sk-" .. ("0a1b"):rep(8)
	local _, err = Tutor.openai_response_text({ error = { message = "Authentication Fails, Your api key: " .. key .. " is invalid" } }, 401)
	T.ok(not err:find("0123456789abcdef", 1, true), err)
	T.ok(err:find("refused the API key", 1, true), err)
	for _, m in ipairs({ "Incorrect API key provided: sk-proj-" .. ("Ab1"):rep(4) .. "****wxyz.", "bad header Bearer abc.def-ghi",
		"API key not valid: AIza" .. ("Xy9"):rep(12), "Invalid API Key gsk_" .. ("9f8e"):rep(10) }) do
		_, err = Tutor.openai_response_text({ error = { message = m } }, 401)
		T.ok(not err:find("Ab1Ab1", 1, true) and not err:find("abc.def", 1, true) and not err:find("Xy9Xy9", 1, true)
			and not err:find("9f8e9f8e", 1, true), err)
	end
	-- The configured key itself, even a short one that looks like nothing in particular, through openai_fetch.
	local cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_model"] = "m",
		["crystalminer.tutor_api_key"] = "hunter2key" }), no_env)
	local got
	Tutor.openai_fetch({ fetch = function(_, cb) cb({ succeeded = true, code = 401,
		data = '{"error":{"message":"key hunter2key is not valid"}}' }) end }, cfg, {}, function() return "B" end,
		json_decode, function(_, e) got = e end)
	T.ok(got and not got:find("hunter2key", 1, true) and got:find("***", 1, true), got)
	-- An ordinary message is left as it is.
	_, err = Tutor.openai_response_text({ error = { message = "model \"llama3.2\" not found" } }, 404)
	T.ok(err:find("llama3.2", 1, true), err)
end)

T.run("chat: a server with too small a context gets the question again the /ask way", function()
	local cfg = Tutor.config(settings(OC), no_env)
	local history = { { role = "user", text = "What is a mirror?" }, { role = "assistant", text = "A reflection." } }
	local reqs, got, gerr = {}, nil, nil
	local replies = {
		{ succeeded = true, code = 400, data = '{"error":{"message":"This model\'s maximum context length is 4096 tokens. However, you requested 6167 tokens"}}' },
		{ succeeded = true, code = 200, data = '{"choices":[{"message":{"content":"A mirror reflects."},"finish_reason":"stop"}]}' },
	}
	local http = { fetch = function(r, cb) reqs[#reqs + 1] = r; cb(replies[#reqs]) end }
	Tutor.send_chat(http, cfg, history, "And inversion?", 2, "the museum", function(b) return ser(b) end, json_decode,
		function(t, e) got, gerr = t, e end)
	T.eq(#reqs, 2); T.eq(got, "A mirror reflects."); T.eq(gerr, nil)
	T.ok(reqs[1].data:find(Tutor.chat_system_prompt():sub(1, 200), 1, true), "first: the chat prompt")
	T.ok(reqs[1].data:find("What is a mirror?", 1, true), "first: with the history")
	T.ok(not reqs[2].data:find("What is a mirror?", 1, true), "second: without the history")
	T.ok(reqs[2].data:find("max_tokens=400", 1, true), reqs[2].data:sub(1, 80))
	-- Any other error is passed on, once.
	reqs, replies = {}, { { succeeded = true, code = 401, data = '{"error":{"message":"no"}}' } }
	Tutor.send_chat(http, cfg, history, "Q", 2, nil, function(b) return ser(b) end, json_decode, function(t, e) got, gerr = t, e end)
	T.eq(#reqs, 1); T.eq(got, nil); T.ok(gerr:find("API key"), gerr)
	-- Claude gets the chat request through T.send, unchanged.
	local ccfg = Tutor.config(settings({ ["crystalminer.tutor_model"] = "anthropic/claude-opus-5-5", ["crystalminer.anthropic_api_key"] = "k" }), no_env)
	reqs = {}
	Tutor.send_chat(http, ccfg, history, "Q", 2, nil, function(b) return ser(b) end, json_decode, function() end)
	T.eq(#reqs, 1); T.eq(reqs[1].url, Tutor.URL)
end)

T.run("an error with detail reads as one sentence", function()
	local _, err = Tutor.openai_response_text({ error = { message = "boom" } }, 500)
	T.eq(err, "The tutor is unavailable (error 500): boom")
end)

T.run("a key pasted into the wrong setting is not logged", function()
	local key = "sk-" .. ("9z8y"):rep(8)
	local _, why = Tutor.config(settings({ ["crystalminer.tutor_model"] = key }), no_env)
	T.ok(why and not why:find("9z8y", 1, true), why)
	local cfg = Tutor.config(settings({ ["crystalminer.tutor_provider"] = "openai_compatible", ["crystalminer.tutor_model"] = key }), no_env)
	T.ok(not Tutor.describe(cfg):find("9z8y", 1, true), Tutor.describe(cfg))
	-- Ordinary model names are logged as they are.
	cfg = Tutor.config(settings({ ["crystalminer.tutor_model"] = "openrouter/meta-llama/llama-4-maverick" }), env({ OPENROUTER_API_KEY = "k" }))
	T.ok(Tutor.describe(cfg):find("meta-llama/llama-4-maverick", 1, true), Tutor.describe(cfg))
end)

T.run("tutor_enabled defaults to false (offline by default)", function()
	T.eq(Tutor.is_enabled(settings({})), false)
	T.eq(Tutor.is_enabled(settings({ ["crystalminer.tutor_enabled"] = "false" })), false)
	T.eq(Tutor.is_enabled(settings({ ["crystalminer.tutor_enabled"] = false })), false)
	T.eq(Tutor.is_enabled(settings({ ["crystalminer.tutor_enabled"] = "true" })), true)
	T.eq(Tutor.is_enabled(settings({ ["crystalminer.tutor_enabled"] = true })), true)
end)

T.run("send checks res.code and passes return_error=true to decode", function()
	local decode_args, got_err
	local cfg = { provider = "anthropic", api_key = "sk-secret-1234", timeout = 90 }
	Tutor.send({ fetch = function(_, cb) cb({ succeeded = true, code = 502, data = "<html>Bad Gateway</html>" }) end },
		cfg, {}, function() return "{}" end, function(s, nullv, ret_err)
			decode_args = { s, nullv, ret_err }
			return nil, "parse failed"
		end, function(_, err) got_err = err end)
	T.eq(decode_args[1], "<html>Bad Gateway</html>")
	T.eq(decode_args[3], true, "decode receives return_error=true")
	T.ok(got_err and got_err:find("502", 1, true), tostring(got_err))
	-- Non-error JSON body with HTTP 401 still surfaces HTTP error message
	Tutor.send({ fetch = function(_, cb) cb({ succeeded = true, code = 401, data = "{}" }) end },
		cfg, {}, function() return "{}" end, json_decode, function(_, err) got_err = err end)
	T.ok(got_err and got_err:find("API key", 1, true), tostring(got_err))
end)

T.run("retry wall-clock budget bounds send_symmetry and send_chat retries", function()
	local cfg = Tutor.config(settings(OC), no_env)
	local now, saved_clock = 1000, Tutor.clock
	Tutor.clock = function() return now end
	local timeouts = {}
	local bad500 = { succeeded = true, code = 500, data = '{"error":{"message":"bad format"}}' }
	Tutor.send_symmetry({ fetch = function(r, cb)
		timeouts[#timeouts + 1] = r.timeout
		now = now + 50   -- attempt 1 takes 50s of 90s budget; attempt 2 takes 50s (exceeds budget)
		cb(bad500)
	end }, cfg, "a fourfold axis", function() return "{}" end, json_decode, function() end)
	T.eq(#timeouts, 2, "stopped before 3rd retry after budget exhausted")
	T.eq(timeouts[1], 60)
	T.eq(timeouts[2], 40, "2nd retry timeout capped to remaining budget")
	-- send_chat stops before fallback when attempt 1 already exceeded retry budget
	local chat_calls = 0
	now = 2000
	Tutor.send_chat({ fetch = function(_, cb)
		chat_calls = chat_calls + 1
		now = now + 95
		cb({ succeeded = true, code = 400, data = '{"error":{"message":"maximum context length is 4096"}}' })
	end }, cfg, {}, "Q", 1, "the museum", function() return "{}" end, json_decode, function() end)
	T.eq(chat_calls, 1, "send_chat did not retry past wall-clock budget")
	Tutor.clock = saved_clock
end)

T.run("offline_reply covers all 15 suggestion chips, Explain this world, greetings/controls, and blocks Mystery Lab spoilers", function()
	local guides = require("guides")
	local hidden
	for _, a in ipairs(content.regions) do
		if a.hidden then hidden = a.hidden end
	end
	T.eq(hidden, "4/m")

	local function check_safe(reply, label)
		T.ok(type(reply) == "string" and #reply >= 30, label .. " non-empty")
		T.ok(not reply:find(hidden, 1, true), label .. " must not leak hidden symmetry")
		T.ok(not reply:find(content.tutor.off, 1, true), label .. " must not repeat content.tutor.off")
		T.ok(not reply:find("CrystalMiner", 1, true) and not reply:find("CRYSTALMINER", 1, true), label .. " lowercase brand")
	end

	-- Every one of the 15 Tier 0..4 suggestion chips returns a grounded, on-topic offline answer.
	local chip_expects = {
		["What is symmetry?"] = "Symmetry",
		["Mirror or inversion?"] = "inversion",
		["Why do crystals repeat?"] = "unit cell",
		["What is a twofold axis?"] = "180",
		["What is inversion?"] = "-1",
		["What is a lattice?"] = "14 Bravais",
		["How do mirrors combine?"] = "mm2",
		["What does 2/m mean?"] = "2/m",
		["What is a point group?"] = "32",
		["Why no fivefold axis?"] = "quasicrystals",
		["What is rotoinversion?"] = "-4",
		["Why 48 copies in m-3m?"] = "48",
		["What is a screw axis?"] = "2_1",
		["Glide plane vs mirror?"] = "glide",
		["What is a space group?"] = "230",
	}
	local seen_chips = 0
	for tier = 0, 4 do
		for _, q in ipairs(content.tutor.suggestions[tier]) do
			seen_chips = seen_chips + 1
			local r = Tutor.offline_reply(q, tier, "the museum", nil, guides)
			check_safe(r, "chip " .. q)
			local expect = chip_expects[q]
			T.ok(expect and r:lower():find(expect:lower(), 1, true) ~= nil,
				"chip '" .. q .. "' should mention '" .. tostring(expect) .. "', got: " .. r)
		end
	end
	T.eq(seen_chips, 15, "all 15 Tier 0-4 suggestion chips tested")

	-- "Explain this world" grounds in guides/regions and never spoils Mystery Lab.
	local mirror_area, mystery_area
	for _, a in ipairs(content.regions) do
		if a.id == "mirror_plaza" then mirror_area = a end
		if a.id == "mystery_lab" then mystery_area = a end
	end
	local r_mirror = Tutor.offline_reply(content.tutor.here, 1, "Mirror Plaza", { area = mirror_area }, guides)
	check_safe(r_mirror, "Explain this world (Mirror Plaza)")
	T.ok(r_mirror:find("Mirror Plaza (m)", 1, true) ~= nil, "Mirror Plaza explain names world & symbol")

	local r_myst_here = Tutor.offline_reply(content.tutor.here, 4, "Mystery Lab", { area = mystery_area }, guides)
	check_safe(r_myst_here, "Explain this world (Mystery Lab)")
	T.ok(r_myst_here:find("/quiz", 1, true) ~= nil, "Mystery Lab explain points to /quiz")
	T.ok(not r_myst_here:lower():find("4-fold", 1, true) and not r_myst_here:lower():find("horizontal mirror", 1, true),
		"Mystery Lab explain leaks zero symmetry clues")

	local r_museum = Tutor.offline_reply(content.tutor.here, 0, "the Museum of Crystals and Symmetry", nil, guides)
	check_safe(r_museum, "Explain this world (Museum)")
	T.ok(r_museum:find("Museum of Crystals and Symmetry", 1, true) ~= nil)

	-- Greetings, thanks, controls, crystals, and anti-side-channel Mystery Lab refusal.
	local r_hi = Tutor.offline_reply("Hi!", 0, nil, nil, guides)
	check_safe(r_hi, "greeting")
	T.ok(r_hi:find("Prism", 1, true) ~= nil)
	local r_thx = Tutor.offline_reply("Thanks!", 1, nil, nil, guides)
	check_safe(r_thx, "thanks")
	T.ok(r_thx:lower():find("welcome", 1, true) ~= nil)
	local r_ctrl = Tutor.offline_reply("How do I fly?", 0, nil, nil, guides)
	check_safe(r_ctrl, "controls")
	T.ok(r_ctrl:find("W A S D", 1, true) ~= nil and r_ctrl:find("/support", 1, true) ~= nil)
	local r_dia = Tutor.offline_reply("Tell me about diamond", 2, nil, nil, guides)
	check_safe(r_dia, "diamond")
	T.ok(r_dia:find("Fd-3m", 1, true) ~= nil)

	local r_myst_q = Tutor.offline_reply("What is the Mystery Lab symmetry?", 4, "Mystery Lab", { area = mystery_area }, guides)
	check_safe(r_myst_q, "Mystery Lab direct question")
	T.ok(not r_myst_q:lower():find("4-fold", 1, true) and not r_myst_q:lower():find("horizontal mirror", 1, true))
	-- Probing "4/m" must not act as a Mystery Lab side-channel oracle.
	local r_4m = Tutor.offline_reply("What is 4/m?", 4, nil, nil, guides)
	local r_422 = Tutor.offline_reply("What is 422?", 4, nil, nil, guides)
	T.eq(r_4m, r_422, "offline_reply treats 'What is 4/m?' identically to 'What is 422?'")
	T.eq(r_4m:lower():find("mystery", 1, true), nil, "4/m probe does not mention mystery")

	-- Warm conversational system prompts preserve grounding & Mystery Lab guardrails.
	local cp = Tutor.chat_system_prompt()
	T.ok(cp:find("conversational", 1, true) ~= nil and cp:find("never like a stiff textbook", 1, true) ~= nil,
		"chat_system_prompt steers warm museum-guide voice")
	local pp = Tutor.persona_system_prompt("librarian", false)
	T.ok(pp:find("conversational", 1, true) ~= nil and pp:find("Use only the reference below", 1, true) ~= nil,
		"persona_system_prompt steers warm voice while preserving grounding")
end)

T.run("Stage 3B regressions: offline routing, boundary-aware symbols, history surnames, exhibit prefixes, and 3D chirality", function()
	local guides = require("guides")
	local mystery_area
	for _, a in ipairs(content.regions) do
		if a.id == "mystery_lab" then mystery_area = a end
	end

	-- 1. 3D chirality reply recommends a non-planar 3D corner with three unequal arms (point group 1), never a planar L-shape.
	local r_chiral = Tutor.offline_reply("What is chirality?", 1, nil, nil, guides)
	T.eq(r_chiral:find("L-shape", 1, true), nil, "chirality reply must not recommend a planar L-shape")
	T.ok(r_chiral:find("3D corner", 1, true) ~= nil and r_chiral:find("three unequal arms", 1, true) ~= nil,
		"chirality reply recommends a non-planar 3D corner with three unequal arms: " .. r_chiral)
	local chiral_nodes = {}
	for _, p in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 3, 0, 0 }, { 0, 1, 0 }, { 0, 2, 0 }, { 0, 0, 1 } }) do
		chiral_nodes[(2 * p[1] + 1) .. "," .. (2 * p[2] + 1) .. "," .. (2 * p[3] + 1)] = "red"
	end
	local _, pg_chiral = S.detect(chiral_nodes)
	T.eq(pg_chiral.symbol, "1", "3D corner with unequal arms (4,3,2) is strictly chiral (pg 1)")

	-- 2. Boundary-aware Hermann-Mauguin symbols & Gallery 3 exhibits (Fd-3m, Tier 1-4, depth -18).
	local r_fd3m = Tutor.offline_reply("What is Fd-3m?", 4, nil, nil, guides)
	T.ok(r_fd3m:find("**Diamond**: every carbon atom", 1, true) ~= nil and r_fd3m:find("Fd-3m", 1, true) ~= nil,
		"Fd-3m routes to Diamond exhibit without double prefix, got: " .. r_fd3m)
	T.eq(r_fd3m:find("Rotoinversion", 1, true), nil, "Fd-3m must not be shadowed by -3 rotoinversion")

	local r_tier14 = Tutor.offline_reply("How do I unlock Tier 1-4?", 1, nil, nil, guides)
	T.ok(r_tier14:find("/quiz", 1, true) ~= nil, "Tier 1-4 routes to controls/tiers, got: " .. r_tier14)
	T.eq(r_tier14:find("Rotoinversion", 1, true), nil, "Tier 1-4 must not be shadowed by -4")

	local r_depth = Tutor.offline_reply("How do I get to depth -18?", 1, nil, nil, guides)
	T.eq(r_depth:find("Inversion (-1)", 1, true), nil, "depth -18 must not be shadowed by -1 inversion, got: " .. r_depth)
	T.ok(r_depth:find("/map", 1, true) ~= nil, "depth -18 routes to navigation guidance")

	-- Genuine standalone rotoinversion and inversion symbols still route accurately.
	T.ok(Tutor.offline_reply("What is -4?", 3, nil, nil, guides):find("Rotoinversion", 1, true) ~= nil)
	T.ok(Tutor.offline_reply("What is -3?", 3, nil, nil, guides):find("Rotoinversion", 1, true) ~= nil)
	T.ok(Tutor.offline_reply("What is -1?", 1, nil, nil, guides):find("Inversion (-1)", 1, true) ~= nil)

	-- 3. Named symmetry worlds are not shadowed by generic "mirror" or "glide".
	local r_tm = Tutor.offline_reply("Tell me about Twin Mirrors", 2, nil, nil, guides)
	T.ok(r_tm:find("Twin Mirrors (mm2)", 1, true) ~= nil, "Twin Mirrors routes to named world, got: " .. r_tm)
	local r_mt = Tutor.offline_reply("Tell me about Mirror Tiles", 4, nil, nil, guides)
	T.ok(r_mt:find("Mirror Tiles (pmm)", 1, true) ~= nil, "Mirror Tiles routes to named world, got: " .. r_mt)
	local r_gt = Tutor.offline_reply("Tell me about Glide Tiles", 4, nil, nil, guides)
	T.ok(r_gt:find("Glide Tiles (pgg)", 1, true) ~= nil, "Glide Tiles routes to named world, got: " .. r_gt)

	-- 4. History figures match any multi-character word/surname in h.who (plus Haüy/Hauy and 1953 Franklin).
	local history_cases = {
		{ "Tell me about Fedorov", "Evgraf Fedorov and Arthur Schoenflies (1891)" },
		{ "Tell me about Schoenflies", "Evgraf Fedorov and Arthur Schoenflies (1891)" },
		{ "Tell me about Bravais", "Auguste Bravais (1848)" },
		{ "Tell me about Bragg", "William Henry Bragg and William Lawrence Bragg (1913)" },
		{ "Tell me about Haüy", "René-Just Haüy (1784)" },
		{ "Tell me about Hauy", "René-Just Haüy (1784)" },
		{ "Tell me about Shechtman", "Dan Shechtman (1982)" },
		{ "Tell me about Franklin", "The double helix of DNA (1953)" },
		{ "Tell me about Hodgkin", "Dorothy Crowfoot Hodgkin (1964)" },
		{ "Tell me about Steno", "Nicolas Steno (1669)" },
		{ "Tell me about Hessel", "Johann Hessel (1830)" },
		{ "Tell me about Laue", "Max von Laue (1912)" },
	}
	for _, hc in ipairs(history_cases) do
		local r = Tutor.offline_reply(hc[1], 2, nil, nil, guides)
		T.ok(r:find(hc[2], 1, true) ~= nil, hc[1] .. " should match " .. hc[2] .. ", got: " .. r)
	end
	T.eq(Tutor.offline_reply("I just placed a block", 1, nil, nil, guides):find("Haüy", 1, true), nil,
		"common word 'just' must not falsely trigger René-Just Haüy")

	-- 5. No double-prefixed exhibit names across all 6 Gallery 3 exhibits.
	local exhibit_queries = {
		{ "Tell me about diamond", "**Diamond**: every carbon atom" },
		{ "Tell me about copper", "**Copper**: atoms at the corners" },
		{ "Tell me about iron", "**Iron** at room temperature:" },
		{ "Tell me about rock salt", "**Rock salt**, sodium chloride:" },
		{ "Tell me about caesium chloride", "**Caesium chloride**: chloride" },
		{ "Tell me about perovskite", "**Perovskite**: Strontium titanate:" },
	}
	for _, eq in ipairs(exhibit_queries) do
		local r = Tutor.offline_reply(eq[1], 4, nil, nil, guides)
		T.ok(r:sub(1, #eq[2]) == eq[2], eq[1] .. " should start with '" .. eq[2] .. "', got: " .. r)
		T.eq(r:find("Diamond: Diamond:", 1, true), nil)
		T.eq(r:find("Copper: Copper:", 1, true), nil)
	end

	-- 6. Mystery Lab zero-spoiler & anti-side-channel invariants remain airtight.
	local r_myst_probe = Tutor.offline_reply("Is Mystery Lab 4/m?", 4, "Mystery Lab", { area = mystery_area }, guides)
	T.eq(r_myst_probe:find("4/m", 1, true), nil, "Is Mystery Lab 4/m? leaks zero 4/m")
	local r_myst_here = Tutor.offline_reply("Explain this world", 4, "Mystery Lab", { area = mystery_area }, guides)
	T.eq(r_myst_here:find("4/m", 1, true), nil, "Explain this world in Mystery Lab leaks zero 4/m")
	T.eq(Tutor.offline_reply("4/m", 4, nil, nil, guides), Tutor.offline_reply("422", 4, nil, nil, guides),
		"raw 4/m probe matches raw 422 identically")
end)

T.run("Round 2 regressions: anthropic_config trims api_key, rejects control chars, and prompts standardize Café Lattice", function()
	-- Leading/trailing whitespace is trimmed across all three Anthropic key sources.
	local cfg, off = Tutor.config(settings({
		["crystalminer.tutor_provider"] = "anthropic",
		["crystalminer.anthropic_api_key"] = "  sk-ant-trimmed  \n",
	}), no_env)
	T.eq(off, nil, "trimmed anthropic_api_key succeeds")
	T.eq(cfg.api_key, "sk-ant-trimmed", "anthropic_api_key whitespace trimmed")

	-- Whitespace-only setting falls through to ANTHROPIC_API_KEY, then tutor_api_key, else off.
	cfg, off = Tutor.config(settings({
		["crystalminer.tutor_provider"] = "anthropic",
		["crystalminer.anthropic_api_key"] = "   \t  ",
	}), env({ ANTHROPIC_API_KEY = "  env-ant-key  " }))
	T.eq(off, nil, "whitespace-only setting falls through to trimmed ANTHROPIC_API_KEY")
	T.eq(cfg.api_key, "env-ant-key")

	cfg, off = Tutor.config(settings({
		["crystalminer.tutor_provider"] = "anthropic",
		["crystalminer.anthropic_api_key"] = "   ",
		["crystalminer.tutor_api_key"] = "  shared-ant-key ",
	}), no_env)
	T.eq(off, nil, "falls through to trimmed tutor_api_key")
	T.eq(cfg.api_key, "shared-ant-key")

	cfg, off = Tutor.config(settings({
		["crystalminer.tutor_provider"] = "anthropic",
		["crystalminer.anthropic_api_key"] = "   ",
	}), no_env)
	T.eq(off, "no API key set", "whitespace-only key reports no API key set")
	T.eq(cfg.api_key, nil, "empty anthropic key sets cfg.api_key = nil")

	-- Embedded control characters (header injection / NUL) are rejected just like openai_config.
	for _, bad_key in ipairs({ "sk-ant\nX-Inject: 1", "sk-ant\r\nEvil: yes", "sk-ant\0zero", "sk-ant\tkey" }) do
		local _, why = Tutor.config(settings({
			["crystalminer.tutor_provider"] = "anthropic",
			["crystalminer.anthropic_api_key"] = bad_key,
		}), no_env)
		T.ok(why and why:find("control", 1, true) ~= nil, "rejects control char in anthropic key: " .. tostring(why))
	end

	-- Persona prompts standardize accented Café Lattice.
	local barista_prompt = Tutor.persona_system_prompt("barista", false)
	T.ok(barista_prompt:find("Café Lattice", 1, true) ~= nil, "barista prompt uses Café Lattice")
	T.eq(barista_prompt:find("Cafe Lattice", 1, true), nil, "barista prompt omits unaccented Cafe Lattice")
end)

T.finish()
