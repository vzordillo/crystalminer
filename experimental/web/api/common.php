<?php
// What chat.php (Prism) and mp.php (the crystal exhibits) share: replies, settings with their keys, the same-site check and the counters behind the rate limits. Not reachable from the web (api/.htaccess).
//
// Settings come from crystalminer-config.php or a .env file above DOCUMENT_ROOT (put them above public_html, where the web server cannot hand them out), else from the server's environment. See config.example.php.
declare(strict_types=1);

@ini_set('display_errors', '0');
@ini_set('display_startup_errors', '0');

function reply(int $code, array $body): void {
    http_response_code($code);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

// KEY=VALUE lines, as in the game's .env (tools/luanti_with_env.cmd); # starts a comment.
function read_env_file(string $path): array {
    $out = [];
    foreach (file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [] as $line) {
        $line = trim($line);
        if ($line === '' || $line[0] === '#' || strpos($line, '=') === false) continue;
        [$k, $v] = array_map('trim', explode('=', $line, 2));
        $out[$k] = trim($v, "\"'");
    }
    return $out;
}

// True when $dir lies inside the served web tree (experimental/web, experimental/web/api, or DOCUMENT_ROOT).
function is_webroot_dir(string $dir): bool {
    $real = realpath($dir);
    if ($real === false) return false;
    $api_dir = realpath(__DIR__);
    $web_dir = realpath(dirname(__DIR__));
    if (($api_dir !== false && $real === $api_dir) || ($web_dir !== false && $real === $web_dir)) return true;
    $doc_raw = trim((string) ($_SERVER['DOCUMENT_ROOT'] ?? ''));
    if ($doc_raw === '') return false;
    $doc = realpath($doc_raw);
    if ($doc === false || $doc === '') return false;
    return $real === $doc || strpos($real . DIRECTORY_SEPARATOR, $doc . DIRECTORY_SEPARATOR) === 0;
}

// The settings: defaults, then every crystalminer-config.php found above the webroot, the nearest one winning, plus .env variables (nearest first) in 'env'.
function settings(array $defaults): array {
    $configs = [];
    $env = [];
    $dir = __DIR__;
    $allow_webroot_env = getenv('CRYSTALMINER_ALLOW_WEBROOT_ENV') === '1';
    for ($i = 0; $i < 5; $i++) {
        $in_webroot = is_webroot_dir($dir);
        if (is_file($dir . '/crystalminer-config.php')) {
            if ($in_webroot) error_log("crystalminer security warning: {$dir}/crystalminer-config.php is inside the webroot; move it above DOCUMENT_ROOT.");
            $configs[] = (array) require $dir . '/crystalminer-config.php';
        }
        if (is_file($dir . '/.env')) {
            if ($in_webroot && !$allow_webroot_env) {
                error_log("crystalminer security warning: ignoring {$dir}/.env because it lies inside the webroot; move .env above DOCUMENT_ROOT.");
            } else {
                $env = array_replace(read_env_file($dir . '/.env'), $env);
            }
        }
        $parent = dirname($dir);
        if ($parent === $dir) break;
        $dir = $parent;
    }
    $config = $defaults;
    foreach (array_reverse($configs) as $c) $config = array_replace($config, $c);
    $config['env'] = $env;
    return $config;
}

function setting(array $config, string $name): string {
    $v = $config['env'][$name] ?? getenv($name);
    return is_string($v) ? trim($v) : '';
}

// Normalised host from HTTP_HOST, preserving bracketed IPv6 literals such as [::1] when [::1]:8080 is sent.
function request_host(): string {
    $raw = trim((string) ($_SERVER['HTTP_HOST'] ?? ''));
    if ($raw === '') return '';
    $h = parse_url('http://' . $raw, PHP_URL_HOST);
    return is_string($h) ? strtolower($h) : '';
}

function request_scheme(): string {
    $https = strtolower(trim((string) ($_SERVER['HTTPS'] ?? '')));
    if ($https !== '' && $https !== 'off' && $https !== '0') return 'https';
    $xfp = strtolower(trim(explode(',', (string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? ''), 2)[0]));
    if ($xfp === 'https' || $xfp === 'http') return $xfp;
    $rs = strtolower(trim((string) ($_SERVER['REQUEST_SCHEME'] ?? '')));
    if ($rs === 'https' || $rs === 'http') return $rs;
    if ((string) ($_SERVER['SERVER_PORT'] ?? '') === '443') return 'https';
    return 'http';
}

function normalize_origin(string $url, bool $allow_path = false): string {
    $parts = @parse_url($url);
    if (!is_array($parts)) return '';
    if (isset($parts['user']) || isset($parts['pass'])) return '';
    if (!$allow_path && (isset($parts['path']) || isset($parts['query']) || isset($parts['fragment']))) return '';
    $scheme = strtolower((string) ($parts['scheme'] ?? ''));
    if ($scheme !== 'http' && $scheme !== 'https') return '';
    $host = strtolower((string) ($parts['host'] ?? ''));
    if ($host === '') return '';
    $default_port = $scheme === 'https' ? 443 : 80;
    $port = isset($parts['port']) ? (int) $parts['port'] : $default_port;
    if ($port < 1 || $port > 65535) return '';
    return $scheme . '://' . $host . ':' . $port;
}

function request_origin(): string {
    $raw = trim((string) ($_SERVER['HTTP_HOST'] ?? ''));
    if ($raw === '') return '';
    return normalize_origin(request_scheme() . '://' . $raw, false);
}

// Only this site's own pages (matching scheme, host and port) may use the API from a browser. POST endpoints require a non-empty matching Origin or Referer.
function same_site_only(bool $require_origin = false): void {
    $fetch_site = strtolower(trim((string) ($_SERVER['HTTP_SEC_FETCH_SITE'] ?? '')));
    if ($fetch_site !== '' && $fetch_site !== 'same-origin' && $fetch_site !== 'none') {
        reply(403, ['error' => 'Not allowed from another site.']);
    }
    $require_origin = $require_origin || (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST');
    $self = request_origin();
    $origin = trim((string) ($_SERVER['HTTP_ORIGIN'] ?? ''));
    if ($origin !== '') {
        $oo = normalize_origin($origin, false);
        if ($self === '' || $oo === '' || $oo !== $self) reply(403, ['error' => 'Not allowed from another site.']);
        return;
    }
    $referer = trim((string) ($_SERVER['HTTP_REFERER'] ?? ''));
    if ($referer !== '') {
        $ro = normalize_origin($referer, true);
        if ($self === '' || $ro === '' || $ro !== $self) reply(403, ['error' => 'Not allowed from another site.']);
        return;
    }
    if ($require_origin) reply(403, ['error' => 'Not allowed from another site.']);
}

function require_json_post(): void {
    $ct = (string) ($_SERVER['CONTENT_TYPE'] ?? $_SERVER['HTTP_CONTENT_TYPE'] ?? '');
    $media = strtolower(trim(explode(';', $ct, 2)[0]));
    if ($media !== 'application/json') {
        reply(415, ['error' => 'Use Content-Type: application/json.']);
    }
}

// Counters and caches live in cache/. .htaccess denies them to the web; they are also .php files that begin by exiting, so a server that ignores .htaccess shows nothing of them either. Visitors are stored as a hash of their address (IPv6 masked to /64), never the raw address.
const GUARD = "<?php exit; ?>\n";

function cache_dir(): ?string {
    $override = getenv('CRYSTALMINER_CACHE_DIR');
    $dir = (is_string($override) && $override !== '') ? $override : (__DIR__ . '/cache');
    if (!is_dir($dir) && !@mkdir($dir, 0700, true)) return null;
    if (!is_writable($dir)) return null;
    return $dir;
}

// Evicts expired visitor (v_*, mpv_*) and daily (day_*, mpday_*) counter files so cache/ cannot accumulate unbounded inodes.
function maybe_cleanup_counters(string $dir, bool $force = false): void {
    if (!$force && random_int(1, 50) !== 1) return;
    $entries = @scandir($dir);
    if (!is_array($entries)) return;
    $now = time();
    foreach ($entries as $entry) {
        if (preg_match('/\A(?:v|mpv)_[0-9a-f]{64}\.php\z/', $entry)) {
            $path = $dir . '/' . $entry;
            $mtime = @filemtime($path);
            if ($mtime !== false && $now - $mtime > 7200) @unlink($path);
        } elseif (preg_match('/\A(?:day|mpday)_\d{4}-\d{2}-\d{2}\.php\z/', $entry)) {
            $path = $dir . '/' . $entry;
            $mtime = @filemtime($path);
            if ($mtime !== false && $now - $mtime > 172800) @unlink($path);
        } elseif (preg_match('/\Amp_[0-9a-f]{64}\.php\z/', $entry)) {
            $path = $dir . '/' . $entry;
            $mtime = @filemtime($path);
            if ($mtime !== false && $now - $mtime > 2678400) @unlink($path);
        }
    }
}

function require_cache_dir(): string {
    $dir = cache_dir();
    if ($dir === null) {
        error_log('crystalminer api: cache directory is unavailable or not writable');
        reply(503, ['error' => 'Service rate-limit storage is temporarily unavailable.']);
    }
    maybe_cleanup_counters($dir);
    return $dir;
}

// Normalises an IP address for rate-limit bucketing: unwraps IPv4-mapped IPv6, and masks native IPv6 to its /64 subnet prefix.
function visitor_ip(string $addr): string {
    $bin = @inet_pton($addr);
    if ($bin === false) return $addr;
    if (strlen($bin) === 16) {
        if (substr($bin, 0, 12) === "\0\0\0\0\0\0\0\0\0\0\xff\xff") {
            $v4 = inet_ntop(substr($bin, 12, 4));
            return is_string($v4) ? $v4 : $addr;
        }
        $prefix = inet_ntop(substr($bin, 0, 8) . "\0\0\0\0\0\0\0\0");
        return (is_string($prefix) ? $prefix : $addr) . '/64';
    }
    $v4 = inet_ntop($bin);
    return is_string($v4) ? $v4 : $addr;
}

function visitor(): string {
    return hash('sha256', visitor_ip((string) ($_SERVER['REMOTE_ADDR'] ?? 'unknown')) . '|crystalminer');
}

// Reads and updates one counter file under an exclusive lock; fails closed (HTTP 503) if the file cannot be locked or written.
function counter(string $file, callable $update): ?string {
    $fh = @fopen($file, 'c+');
    if ($fh === false) {
        error_log('crystalminer api: could not open counter file ' . basename($file));
        reply(503, ['error' => 'Service rate-limit storage is temporarily unavailable.']);
    }
    if (!flock($fh, LOCK_EX)) {
        fclose($fh);
        error_log('crystalminer api: could not lock counter file ' . basename($file));
        reply(503, ['error' => 'Service rate-limit storage is temporarily unavailable.']);
    }
    $raw = (string) stream_get_contents($fh);
    $payload = strncmp($raw, GUARD, strlen(GUARD)) === 0 ? substr($raw, strlen(GUARD)) : '';
    $state = $payload !== '' ? json_decode($payload, true) : null;
    [$state, $refusal] = $update(is_array($state) ? $state : null);
    $ok = true;
    if ($refusal === null) {
        $encoded = GUARD . json_encode($state);
        $ok = ftruncate($fh, 0) && rewind($fh) && fwrite($fh, $encoded) === strlen($encoded) && fflush($fh);
    }
    flock($fh, LOCK_UN);
    fclose($fh);
    if (!$ok) {
        error_log('crystalminer api: could not write counter file ' . basename($file));
        reply(503, ['error' => 'Service rate-limit storage is temporarily unavailable.']);
    }
    return $refusal;
}

// At most $max uses in an hour by one visitor, in the counter named $name; a refusal message, or null.
function per_visitor_hour(string $name, int $max, string $message): ?string {
    $dir = require_cache_dir();
    $now = time();
    return counter($dir . '/' . $name . '_' . visitor() . '.php', function (?array $s) use ($now, $max, $message) {
        $s = $s ?: ['hour' => $now, 'n' => 0];
        if ($now - $s['hour'] >= 3600) { $s['hour'] = $now; $s['n'] = 0; }
        if ($s['n'] >= $max) return [$s, $message];
        $s['n']++;
        return [$s, null];
    });
}

// At most $max uses a day for the whole site, in the counter named $name.
function per_day(string $name, int $max, string $message): ?string {
    $dir = require_cache_dir();
    return counter($dir . '/' . $name . '_' . gmdate('Y-m-d') . '.php', function (?array $s) use ($max, $message) {
        $n = (int) ($s['n'] ?? 0);
        if ($n >= $max) return [['n' => $n], $message];
        return [['n' => $n + 1], null];
    });
}
