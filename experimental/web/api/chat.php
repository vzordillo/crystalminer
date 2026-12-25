<?php
// Prism's chat for the web version. The browser sends a question, the conversation so far, the player's tier and place; this script adds Prism's grounding text (prompt.txt, made by tools/export_web.lua from the game's tutor.lua) and the API key, asks the model, and returns its answer. The key and the grounding text never reach the browser.
//
// The model is named as in LiteLLM, "provider/model", with the same providers and key variables as the game (tutor.lua). The settings (common.php) are in crystalminer-config.php or a .env file above public_html; see config.example.php.
declare(strict_types=1);
require __DIR__ . '/common.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

// ------------------------------------------------------------------ settings

const PROVIDERS = [
    'deepseek' => ['name' => 'DeepSeek', 'base' => 'https://api.deepseek.com', 'env' => 'DEEPSEEK_API_KEY', 'env_base' => 'DEEPSEEK_API_BASE', 'model' => 'deepseek-flash'],
    'anthropic' => ['name' => 'Claude', 'anthropic' => true, 'env' => 'ANTHROPIC_API_KEY', 'model' => 'claude-opus-5-5'],
    'openai' => ['name' => 'OpenAI', 'base' => 'https://api.openai.com/v1', 'env' => 'OPENAI_API_KEY', 'env_base' => 'OPENAI_API_BASE'],
    'gemini' => ['name' => 'Google Gemini', 'base' => 'https://generativelanguage.googleapis.com/v1beta/openai', 'env' => 'GEMINI_API_KEY'],
    'groq' => ['name' => 'Groq', 'base' => 'https://api.groq.com/openai/v1', 'env' => 'GROQ_API_KEY'],
    'mistral' => ['name' => 'Mistral', 'base' => 'https://api.mistral.ai/v1', 'env' => 'MISTRAL_API_KEY'],
    'openrouter' => ['name' => 'OpenRouter', 'base' => 'https://openrouter.ai/api/v1', 'env' => 'OPENROUTER_API_KEY'],
    'together_ai' => ['name' => 'Together AI', 'base' => 'https://api.together.xyz/v1', 'env' => 'TOGETHERAI_API_KEY'],
    'xai' => ['name' => 'xAI', 'base' => 'https://api.x.ai/v1', 'env' => 'XAI_API_KEY'],
    'fireworks_ai' => ['name' => 'Fireworks AI', 'base' => 'https://api.fireworks.ai/inference/v1', 'env' => 'FIREWORKS_AI_API_KEY'],
    'perplexity' => ['name' => 'Perplexity', 'base' => 'https://api.perplexity.ai', 'env' => 'PERPLEXITYAI_API_KEY'],
    'cerebras' => ['name' => 'Cerebras', 'base' => 'https://api.cerebras.ai/v1', 'env' => 'CEREBRAS_API_KEY'],
    'ollama' => ['name' => 'Ollama', 'base' => 'http://localhost:11434/v1', 'env_base' => 'OLLAMA_API_BASE', 'keyless' => true],
    'ollama_chat' => ['name' => 'Ollama', 'base' => 'http://localhost:11434/v1', 'env_base' => 'OLLAMA_API_BASE', 'keyless' => true],
    'lm_studio' => ['name' => 'LM Studio', 'base' => 'http://localhost:1234/v1', 'env' => 'LM_STUDIO_API_KEY', 'env_base' => 'LM_STUDIO_API_BASE', 'keyless' => true],
    'llamacpp' => ['name' => 'llama.cpp', 'base' => 'http://127.0.0.1:8080/v1', 'env' => 'LLAMACPP_API_KEY', 'env_base' => 'LLAMACPP_API_BASE', 'keyless' => true, 'model' => 'local'],
    'local_bridge' => ['name' => 'Local AI Bridge', 'base' => 'http://127.0.0.1:8787/v1', 'env' => 'CRYSTALMINER_BRIDGE_TOKEN', 'env_base' => 'CRYSTALMINER_BRIDGE_URL', 'keyless' => true, 'model' => 'claude'],
    'hosted_vllm' => ['name' => 'vLLM', 'base' => '', 'env' => 'HOSTED_VLLM_API_KEY', 'env_base' => 'HOSTED_VLLM_API_BASE', 'keyless' => true],
    'litellm_proxy' => ['name' => 'a LiteLLM proxy', 'base' => 'http://localhost:4000/v1', 'env' => 'LITELLM_PROXY_API_KEY', 'env_base' => 'LITELLM_PROXY_API_BASE', 'keyless' => true],
];

const DEFAULTS = [
    'model' => '',                // "provider/model"; empty: CRYSTALMINER_TUTOR_MODEL, else deepseek/deepseek-flash
    'api_key' => '',              // empty: the provider's variable (DEEPSEEK_API_KEY, ...)
    'base_url' => '',             // empty: the provider's usual address
    'max_tokens' => 1500,
    'timeout' => 60,
    'seconds_between' => 4,       // per visitor
    'per_hour' => 60,             // per visitor
    'per_day' => 2000,            // for the whole site: a ceiling on what the API can cost in a day
];

const WEB_PROMPT_ADDENDUM = "\nTHIS IS THE WEB VERSION, in a browser. There is no chat command line: the game's commands /step, /byhand, /tour, /hunt, /elements, /stereogram, /showcase and /challenge do not exist here, so never suggest them. The keys are: G the guide to this place, Q the quiz, I the progress board (with Go there buttons), B the 14-book library and help, P this chat, H back to the Portal Hall, M the symmetry markers, K fly, J fast, X works out the symmetry of a build in any symmetry world (the game's /whatsymmetry); in the Free Lab, L chooses its symmetry or clears the lab (the game's /symmetry and /clearlab). Point to these keys instead.\n";

// Builds the system prompt for Web Prism; on small-context retry, truncates ONLY the base prompt (prompt.txt) and always re-appends the web rules.
function build_web_prompt(string $base_prompt, ?int $max_base_chars = null): string {
    $base = ($max_base_chars !== null && mb_strlen($base_prompt) > $max_base_chars)
        ? rtrim(mb_substr($base_prompt, 0, $max_base_chars))
        : $base_prompt;
    return $base . WEB_PROMPT_ADDENDUM;
}

// The model, its provider and how to reach it, as tutor.lua's T.config does.
function resolve(array $config): array {
    $spec = trim((string) $config['model']);
    if ($spec === '') $spec = setting($config, 'CRYSTALMINER_TUTOR_MODEL');
    if ($spec === '') $spec = 'deepseek/deepseek-flash';
    if (!preg_match('~^([A-Za-z0-9_]+)/(.*)$~', $spec, $m) || !isset(PROVIDERS[strtolower($m[1])])) {
        return ['error' => "the model must be provider/model, as in deepseek/deepseek-flash"];
    }
    $prefix = strtolower($m[1]);
    $p = PROVIDERS[$prefix];
    $model = trim($m[2]);
    if ($model === '') $model = trim((string) ($p['model'] ?? ''));
    if ($model === '' || preg_match('/[\x00-\x1F\x7F]/', $model)) {
        return ['error' => "the model must be provider/model, as in deepseek/deepseek-flash"];
    }
    $key = trim((string) $config['api_key']);
    if ($key === '' && isset($p['env'])) $key = setting($config, $p['env']);
    if ($key === '') $key = setting($config, 'CRYSTALMINER_TUTOR_API_KEY');
    if ($key !== '' && preg_match('/[\x00-\x1F\x7F]/', $key)) {
        return ['error' => 'invalid API key for ' . $p['name']];
    }
    if (!empty($p['anthropic'])) {
        if ($key === '') $key = trim(setting($config, 'ANTHROPIC_API_KEY'));
        if ($key !== '' && preg_match('/[\x00-\x1F\x7F]/', $key)) {
            return ['error' => 'invalid API key for Claude'];
        }
        return $key === '' ? ['error' => 'no API key for Claude'] : ['anthropic' => true, 'url' => 'https://api.anthropic.com/v1/messages', 'model' => $model, 'key' => $key, 'name' => $p['name']];
    }
    $base = trim((string) $config['base_url']);
    if ($base === '' && isset($p['env_base'])) {
        $base = trim(setting($config, $p['env_base']));
        if ($base !== '' && !preg_match('~/v1/?$~', $base)) $base = rtrim($base, '/') . '/v1';
    }
    if ($base === '') $base = $p['base'];
    $base = rtrim($base, '/');
    if (!preg_match('~^https?://[^\s\x00-\x1F\x7F]+$~', $base)) return ['error' => 'no address for ' . $p['name']];
    if ($key === '' && empty($p['keyless'])) return ['error' => 'no API key for ' . $p['name'] . ' (' . $p['env'] . ')'];
    return ['anthropic' => false, 'url' => $base . '/chat/completions', 'model' => $model, 'key' => $key, 'name' => $p['name']];
}

// ------------------------------------------------------------------ limits

// A few questions per visitor (one every few seconds, so many an hour), and a ceiling for the whole site per day (common.php keeps the counters and fails closed on unwritable storage).
function within_limits(array $config): ?string {
    $dir = require_cache_dir();
    $now = time();
    $refusal = counter($dir . '/v_' . visitor() . '.php', function (?array $s) use ($now, $config) {
        $s = $s ?: ['last' => 0, 'hour' => $now, 'n' => 0];
        if ($now - $s['hour'] >= 3600) { $s['hour'] = $now; $s['n'] = 0; }
        if ($now - $s['last'] < $config['seconds_between']) return [$s, 'Give Prism a moment: you can ask again in a few seconds.'];
        if ($s['n'] >= $config['per_hour']) return [$s, 'That is a lot of questions for one hour. Try again later, or ask your teacher.'];
        $s['last'] = $now;
        $s['n']++;
        return [$s, null];
    });
    if ($refusal !== null) return $refusal;
    return per_day('day', (int) $config['per_day'], 'Prism has answered all the questions it can for today. Try again tomorrow.');
}

// Extracts the model's answer or a safe player-facing error, matching tutor.lua's refusal, cut-off, and <think>-stripping rules.
function extract_chat_answer(bool $anthropic, array $out): array {
    if ($anthropic) {
        $stop = (string) ($out['stop_reason'] ?? '');
        if ($stop === 'refusal') return ['error' => "Prism can't answer that one. Try asking about symmetry or crystals."];
        if ($stop === 'max_tokens' || $stop === 'model_context_window_exceeded') {
            return ['error' => "Prism's answer was cut off. Try a shorter or simpler question."];
        }
        $parts = [];
        foreach (is_array($out['content'] ?? null) ? $out['content'] : [] as $b) {
            if (is_array($b) && ($b['type'] ?? '') === 'text') $parts[] = (string) ($b['text'] ?? '');
        }
        $text = implode('', $parts);
    } else {
        $choice = is_array($out['choices'][0] ?? null) ? $out['choices'][0] : null;
        if ($choice === null) return ['error' => 'Prism sent an unreadable reply.'];
        $finish = (string) ($choice['finish_reason'] ?? '');
        if ($finish === 'length') return ['error' => "Prism's answer was cut off. Try a shorter or simpler question."];
        if ($finish === 'content_filter') return ['error' => "Prism can't answer that one. Try asking about symmetry or crystals."];
        $msg = is_array($choice['message'] ?? null) ? $choice['message'] : [];
        $content = $msg['content'] ?? '';
        if (is_array($content)) {
            $parts = [];
            foreach ($content as $p) {
                if (is_array($p) && is_string($p['text'] ?? null)) $parts[] = $p['text'];
            }
            $text = implode('', $parts);
        } else {
            $text = is_string($content) ? $content : '';
        }
        // Strip both closed <think>...</think> blocks and any unclosed <think> tail so raw chain-of-thought never leaks.
        $text = preg_replace('~<think>.*?</think>~is', '', $text) ?? $text;
        $text = preg_replace('~<think>.*\z~is', '', $text) ?? $text;
        if (trim($text) === '' && is_string($msg['refusal'] ?? null) && trim($msg['refusal']) !== '') {
            return ['error' => "Prism can't answer that one. Try asking about symmetry or crystals."];
        }
    }
    $text = trim(preg_replace('/^\s*(Prism|Tutor)\s*:\s*/i', '', $text) ?? $text);
    if ($text === '') return ['error' => 'Prism had nothing to say. Try rephrasing your question.'];
    return ['answer' => $text];
}

function post_upstream(string $url, array $body, array $headers, int $timeout): array {
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => json_encode($body, JSON_UNESCAPED_UNICODE),
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => $timeout,
        CURLOPT_CONNECTTIMEOUT => 10,
    ]);
    $res = curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err = curl_errno($ch);
    unset($ch);
    return [$res, $code, $err];
}

// ------------------------------------------------------------------ the request

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') reply(405, ['error' => 'Use POST.']);
same_site_only(true);
require_json_post();

$raw = file_get_contents(PHP_SAPI === 'cli' ? 'php://stdin' : 'php://input', false, null, 0, 65536);
$in = json_decode((string) $raw, true);
if (!is_array($in)) reply(400, ['error' => 'The question could not be read.']);

$clean = fn($s, int $max) => is_string($s)
    ? mb_substr(trim(preg_replace('/[\x00-\x08\x0B-\x1F\x7F]/u', '', $s) ?? ''), 0, $max)
    : '';
if (!isset($in['question']) || !is_string($in['question'])) reply(400, ['error' => 'Ask a question first.']);
$question = $clean($in['question'], 1000);
if ($question === '') reply(400, ['error' => 'Ask a question first.']);
if (mb_strlen($question) > 300) reply(400, ['error' => 'That is too long for the tutor. Please keep it under 300 characters.']);
$raw_tier = $in['tier'] ?? 0;
if (is_int($raw_tier)) {
    $tier = max(0, min(5, $raw_tier));
} elseif ((is_float($raw_tier) || is_string($raw_tier)) && is_numeric($raw_tier) && is_finite((float) $raw_tier)) {
    $tier = (int) max(0.0, min(5.0, floor((float) $raw_tier)));
} else {
    $tier = 0;
}
$place = $clean($in['place'] ?? '', 100) ?: 'the museum';

// Earlier turns: only questions with their answers, alternating, the last twelve messages (capped at 300 user / 900 assistant chars).
$turns = [];
$h = is_array($in['history'] ?? null) ? array_values($in['history']) : [];
for ($i = 0; $i + 1 < count($h); $i++) {
    $q = $h[$i]; $a = $h[$i + 1];
    if (is_array($q) && is_array($a) && ($q['role'] ?? '') === 'user' && ($a['role'] ?? '') === 'assistant') {
        $qt = $clean($q['text'] ?? '', 300);
        $at = $clean($a['text'] ?? '', 900);
        if ($qt !== '' && $at !== '') {
            $turns[] = ['role' => 'user', 'content' => $qt];
            $turns[] = ['role' => 'assistant', 'content' => $at];
        }
        $i++;
    }
}
$turns = array_slice($turns, -12);
$latest_turn = ['role' => 'user', 'content' => "Student tier: $tier\nStudent is in: $place\nQuestion: $question"];
$turns[] = $latest_turn;

$config = settings(DEFAULTS);
$target = resolve($config);
if (isset($target['error'])) {
    error_log('crystalminer chat: ' . $target['error']);
    reply(503, ['error' => 'Prism is not set up on this site yet.']);
}
$limited = within_limits($config);
if ($limited !== null) reply(429, ['error' => $limited]);

$base_prompt = (string) @file_get_contents(__DIR__ . '/prompt.txt');
if ($base_prompt === '') {
    error_log('crystalminer chat: prompt.txt is missing or empty');
    reply(503, ['error' => 'Prism is not set up on this site yet.']);
}
// The grounding text is the game's; the web version has keys where the game has commands.
$prompt = build_web_prompt($base_prompt);

if ($target['anthropic']) {
    $body = [
        'model' => $target['model'],
        'max_tokens' => 4096,
        'output_config' => ['effort' => 'low'],
        'system' => [['type' => 'text', 'text' => $prompt, 'cache_control' => ['type' => 'ephemeral']]],
        'messages' => $turns,
    ];
    $headers = ['Content-Type: application/json', 'x-api-key: ' . $target['key'], 'anthropic-version: 2023-06-01'];
} else {
    $body = ['model' => $target['model'], 'messages' => array_merge([['role' => 'system', 'content' => $prompt]], $turns),
        'max_tokens' => (int) $config['max_tokens'], 'temperature' => 0.2];
    $headers = ['Content-Type: application/json'];
    if ($target['key'] !== '') $headers[] = 'Authorization: Bearer ' . $target['key'];
}

[$res, $code, $err] = post_upstream($target['url'], $body, $headers, (int) $config['timeout']);
// Small-context local servers (e.g. 4096-token Ollama/vLLM) may reject long prompts or chat histories; retry once compactly without history while preserving the web addendum.
if (!$target['anthropic'] && $res !== false && $code >= 400 && $code < 500 && !in_array($code, [401, 403, 404, 429], true)
    && (count($turns) > 1 || mb_strlen($base_prompt) > 8000) && stripos((string) $res, 'context') !== false) {
    $short_prompt = build_web_prompt($base_prompt, 8000);
    $short_body = $body;
    $short_body['messages'] = [['role' => 'system', 'content' => $short_prompt], $latest_turn];
    $short_body['max_tokens'] = min((int) $config['max_tokens'], 400);
    [$res, $code, $err] = post_upstream($target['url'], $short_body, $headers, (int) $config['timeout']);
}

if ($res === false) reply(502, ['error' => $err === CURLE_OPERATION_TIMEDOUT ? 'Prism took too long to answer. Try a simpler question.' : 'Prism could not be reached.']);
if ($code >= 400) {
    error_log("crystalminer chat: {$target['name']} answered HTTP $code");
    $msg = $code === 429 ? 'Prism is busy right now. Try again in a minute.'
        : ($code === 401 || $code === 403 ? 'Prism is unavailable: the AI service refused the API key.'
        : ($code === 404 ? 'Prism is unavailable: the AI service does not know that model.' : "Prism is unavailable (error $code)."));
    reply(502, ['error' => $msg]);
}
$out = json_decode($res, true);
if (!is_array($out)) reply(502, ['error' => 'Prism sent an unreadable reply.']);

$parsed = extract_chat_answer((bool) $target['anthropic'], $out);
if (isset($parsed['error'])) reply(502, ['error' => $parsed['error']]);
reply(200, ['answer' => $parsed['answer'], 'service' => $target['name'] . ' (' . $target['model'] . ')']);
