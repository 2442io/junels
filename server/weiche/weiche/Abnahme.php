<?php
declare(strict_types=1);

/**
 * Abnahme (ab Weiche 1.4.0): Sicherheits- und Abnahme-Tests je Version.
 *
 *  1. Statisch – beim Hochladen und auf Knopfdruck, ohne die Version auszuführen:
 *     Syntax, verbotene Dateien, Zugangsdaten im Code, gefährliche PHP-Aufrufe NEU gegenüber der
 *     Vorversion (wie Claude Code /security-review: nur die Änderungen, wenige, belegbare Treffer),
 *     app-eigene Muster aus weiche/app.php ('audit_patterns').
 *  2. Live – gegen den laufenden Kanal über HTTP (wie ein Besucher): Startseite, Sicherheits-Header,
 *     PHP-Fehlermeldungen in der Ausgabe, interne Dateien gesperrt, Health, app-eigene Proben aus
 *     weiche/app.php ('live_probes'), z. B. „POST ohne CSRF wird abgelehnt“.
 *
 * Ergebnis je Version in data/abnahme/vNN.json. Ampel: ok (grün), warn (gelb), fail (rot).
 * Rot sperrt das Umschalten auf Q/Prod (bewusst „trotzdem“ möglich, wird protokolliert).
 */
final class Abnahme
{
    // ─────────────────────────────── Ablage

    private static function file(string $v): string
    {
        $d = Weiche::data('abnahme');
        if (!is_dir($d)) @mkdir($d, 0775, true);
        return $d . '/' . $v . '.json';
    }
    public static function get(string $v): array
    {
        $r = json_decode((string)@file_get_contents(self::file($v)), true);
        return is_array($r) ? $r : [];
    }
    private static function put(string $v, string $key, array $res): void
    {
        $all = self::get($v);
        $all[$key] = $res;
        Weiche::writeJson(self::file($v), $all);
    }
    /** Kurzfassung für die Versionsliste: Ampel statisch + Live je Kanal. */
    public static function summary(string $v): array
    {
        $a = self::get($v);
        $out = ['static' => isset($a['static']) ? ['status' => $a['static']['status'], 't' => $a['static']['t']] : null, 'live' => []];
        foreach ($a as $k => $r) if (str_starts_with($k, 'live_') && is_array($r)) $out['live'][substr($k, 5)] = ['status' => $r['status'], 't' => $r['t']];
        return $out;
    }
    private static function status(array $items): string
    {
        $s = 'ok';
        foreach ($items as $i) { if ($i['level'] === 'fail') return 'fail'; if ($i['level'] === 'warn') $s = 'warn'; }
        return $s;
    }
    private static function item(array &$items, string $level, string $test, string $msg): void
    {
        $items[] = ['level' => $level, 'test' => $test, 'msg' => $msg];
    }

    // ─────────────────────────────── 1. Statisch

    /** Muster für gefährliche PHP-Aufrufe – gezählt je Datei, gemeldet wird nur, was NEU dazukommt. */
    private const RISKY = [
        'eval'            => '/\beval\s*\(/i',
        'exec'            => '/(?<![\w>:$])exec\s*\(/i',
        'shell_exec'      => '/\bshell_exec\s*\(/i',
        'system'          => '/(?<![\w>:$])system\s*\(/i',
        'passthru'        => '/\bpassthru\s*\(/i',
        'proc_open/popen' => '/\b(proc_open|popen)\s*\(/i',
        'unserialize'     => '/\bunserialize\s*\(/i',
        'assert'          => '/(?<![\w>:$])assert\s*\(\s*\$/i',
        'create_function' => '/\bcreate_function\s*\(/i',
        'preg_replace /e' => '/preg_replace\s*\(\s*([\'"])(.).*\2[a-z]*e[a-z]*\1/i',
        'include $var'    => '/\b(include|require)(_once)?\s*\(?\s*\$_(GET|POST|REQUEST|COOKIE)/i',
        'SQL mit $_GET/$_POST' => '/(query|exec)\s*\(\s*["\'][^"\']*\b(SELECT|INSERT|UPDATE|DELETE)\b[^;]*\$_(GET|POST|REQUEST|COOKIE)/i',
        'echo $_GET/$_POST' => '/\b(echo|print)\s+\$_(GET|POST|REQUEST|COOKIE)\b/i',
    ];

    /** Zugangsdaten, die nie im Code stehen dürfen (rot). */
    private const SECRETS = [
        'Anthropic-Schlüssel' => '/sk-ant-[A-Za-z0-9_\-]{20,}/',
        'OpenAI-Schlüssel'    => '/\bsk-(proj-)?[A-Za-z0-9]{32,}/',
        'AWS-Schlüssel'       => '/\bAKIA[0-9A-Z]{16}\b/',
        'Google-API-Schlüssel' => '/\bAIza[0-9A-Za-z_\-]{35}\b/',
        'GitHub-Token'        => '/\bgh[pousr]_[A-Za-z0-9]{36,}\b/',
        'Slack-Token'         => '/\bxox[abpr]-[A-Za-z0-9\-]{10,}/',
        'Stripe-Schlüssel'    => '/\b(sk|rk)_live_[A-Za-z0-9]{20,}/',
        'Privater Schlüssel'  => '/-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----/',
    ];

    /** Dateien, die nie in einer Version liegen dürfen (rot). */
    private const BAD_FILES = '#(^|/)(\.env(\..+)?|\.git/|\.svn/|\.idea/|.+\.(sql|sql\.gz|bak|old|orig|swp|pem|key|p12|log)|.+~|id_rsa.*|auth\.json|phpinfo\.php)$#i';

    private static function scanDir(string $dir): array
    {
        $files = [];
        if (!is_dir($dir)) return $files;
        $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS));
        foreach ($it as $f) {
            if (!$f->isFile()) continue;
            $rel = substr($f->getPathname(), strlen($dir) + 1);
            if (str_starts_with($rel, 'storage/')) continue;
            $files[$rel] = $f->getPathname();
        }
        ksort($files);
        return $files;
    }
    private static function isText(string $rel): bool
    {
        return (bool)preg_match('/\.(php|phtml|inc|js|mjs|json|css|html?|md|txt|ini|ya?ml|xml|sh|env|example|conf|htaccess)$/i', $rel) || basename($rel) === '.htaccess';
    }
    private static function counts(string $code): array
    {
        $c = [];
        foreach (self::RISKY as $name => $re) { $n = preg_match_all($re, $code); if ($n) $c[$name] = $n; }
        foreach ((array)(Weiche::app()['audit_patterns'] ?? []) as $name => $p) {
            $re = is_array($p) ? (string)($p['re'] ?? '') : (string)$p;
            if ($re !== '' && @preg_match($re, '') !== false) { $n = preg_match_all($re, $code); if ($n) $c['app:' . $name] = $n; }
        }
        return $c;
    }
    private static function previousVersion(string $v): ?string
    {
        $prev = null;
        foreach (Weiche::versions() as $x) if ((int)substr($x, 1) < (int)substr($v, 1)) $prev = $x;
        return $prev;
    }

    public static function static(string $v, array $lintErrors = []): array
    {
        $t0 = microtime(true);
        $root = Weiche::root();
        $dir = "$root/versions/$v";
        $items = [];
        foreach ($lintErrors as $e) self::item($items, 'fail', 'Syntax', $e);

        // Versionsnummer im Code = Ordnername
        $A = Weiche::app();
        $boot = (string)@file_get_contents($dir . '/' . $A['version_file'], false, null, 0, 65536);
        if (preg_match((string)$A['version_regex'], $boot, $m) && 'v' . (int)$m[1] !== $v) self::item($items, 'fail', 'Versionsnummer', "Code meldet v{$m[1]}, Ordner heißt $v.");

        $prev = self::previousVersion($v);
        $files = self::scanDir($dir);
        $prevFiles = $prev ? self::scanDir("$root/versions/$prev") : [];
        $secretsHit = 0; $newRisky = [];
        foreach ($files as $rel => $path) {
            if (preg_match(self::BAD_FILES, $rel)) { self::item($items, 'fail', 'Verbotene Datei', "$rel gehört nicht in eine Version (Zugangsdaten, Backup oder Entwicklerdatei)."); continue; }
            if (!self::isText($rel) || filesize($path) > 8 * 1048576) continue;
            $code = (string)file_get_contents($path);
            foreach (self::SECRETS as $name => $re) {
                if (preg_match($re, $code, $mm, PREG_OFFSET_CAPTURE)) {
                    $line = substr_count(substr($code, 0, $mm[0][1]), "\n") + 1;
                    self::item($items, 'fail', 'Zugangsdaten im Code', "$name in $rel Zeile $line (" . substr($mm[0][0], 0, 8) . '…)');
                    if (++$secretsHit >= 10) break 2;
                }
            }
            if (!preg_match('/\.(php|phtml|inc|js|mjs|html?)$/i', $rel)) continue;
            $now = self::counts($code);
            $before = isset($prevFiles[$rel]) && is_file($prevFiles[$rel]) ? self::counts((string)file_get_contents($prevFiles[$rel])) : [];
            foreach ($now as $name => $n) {
                $d = $n - ($before[$name] ?? 0);
                if ($d > 0) $newRisky[] = [$rel, $name, $d];
            }
        }
        foreach (array_slice($newRisky, 0, 30) as [$rel, $name, $d]) {
            $label = str_starts_with($name, 'app:') ? substr($name, 4) : $name;
            $hint = str_starts_with($name, 'app:') ? (string)((Weiche::app()['audit_patterns'][$label]['hint'] ?? '')) : '';
            self::item($items, 'warn', 'Neu: ' . $label, "$rel: +$d gegenüber " . ($prev ?: 'leer') . ($hint !== '' ? " – $hint" : '') . ' · bitte ansehen');
        }
        if (!is_file($dir . '/SECURITY-REVIEW.md')) self::item($items, 'info', 'Prüfbericht', 'Kein SECURITY-REVIEW.md in der Version.');
        else self::item($items, 'info', 'Prüfbericht', 'SECURITY-REVIEW.md vorhanden.');

        $res = ['t' => date('c'), 'version' => $v, 'compared_to' => $prev, 'files' => count($files),
            'status' => self::status($items), 'items' => $items, 'ms' => (int)round((microtime(true) - $t0) * 1000)];
        self::put($v, 'static', $res);
        return $res;
    }

    // ─────────────────────────────── 2. Live

    private static function http(string $method, string $url, array $opt = []): array
    {
        $ch = curl_init($url);
        $hdr = [];
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true, CURLOPT_FOLLOWLOCATION => false, CURLOPT_TIMEOUT => 15, CURLOPT_CONNECTTIMEOUT => 6,
            CURLOPT_USERAGENT => 'Weiche-Abnahme/' . Weiche::VERSION, CURLOPT_CUSTOMREQUEST => $method, CURLOPT_ENCODING => '',
            CURLOPT_HEADERFUNCTION => function ($c, $line) use (&$hdr) { $p = strpos($line, ':'); if ($p) $hdr[strtolower(trim(substr($line, 0, $p)))] = trim(substr($line, $p + 1)); return strlen($line); },
            CURLOPT_COOKIEFILE => $opt['jar'] ?? '', CURLOPT_COOKIEJAR => $opt['jar'] ?? '',
        ]);
        if ($method === 'POST') curl_setopt($ch, CURLOPT_POSTFIELDS, http_build_query((array)($opt['post'] ?? [])));
        $t = microtime(true);
        $body = curl_exec($ch);
        $r = ['status' => (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE), 'body' => is_string($body) ? $body : '', 'h' => $hdr,
            'ms' => (int)round((microtime(true) - $t) * 1000), 'err' => $body === false ? curl_error($ch) : ''];
        curl_close($ch);
        return $r;
    }

    /** Sucht Spuren von PHP-Fehlern in einer Antwort (gehören nie zu Besuchern). */
    private static function phpNoise(string $body): ?string
    {
        if (preg_match('/(<b>)?(Fatal error|Parse error|Warning|Notice|Deprecated)(<\/b>)?:\s.{0,140}? in (<b>)?\/[^\s<]+/s', $body, $m)) return trim(strip_tags($m[0]));
        if (preg_match('/Stack trace:\s*#0/', $body)) return 'Stack trace in der Ausgabe';
        return null;
    }

    public static function live(string $ch, string $baseUrl, ?string $accessToken, string $v): array
    {
        $t0 = microtime(true);
        $items = [];
        if (!function_exists('curl_init')) {
            self::item($items, 'fail', 'Live-Test', 'PHP-Erweiterung curl fehlt auf dem Server.');
            $res = ['t' => date('c'), 'channel' => $ch, 'version' => $v, 'url' => $baseUrl, 'status' => 'fail', 'items' => $items, 'ms' => 0];
            self::put($v, 'live_' . $ch, $res);
            return $res;
        }
        $base = rtrim($baseUrl, '/');
        $jar = tempnam(sys_get_temp_dir(), 'wab');
        $https = str_starts_with($base, 'https://');
        try {
            // Geschützter Kanal (T/Q): mit dem Zugangs-Link freischalten, Cookie für die weiteren Anfragen merken
            if ($accessToken) self::http('GET', $base . '/?zugang=' . rawurlencode($accessToken), ['jar' => $jar]);

            // Startseite
            $home = self::http('GET', $base . '/', ['jar' => $jar]);
            if ($home['err'] !== '') self::item($items, 'fail', 'Startseite', 'Nicht erreichbar: ' . $home['err']);
            elseif ($home['status'] !== 200) self::item($items, 'fail', 'Startseite', 'HTTP ' . $home['status'] . ($home['status'] === 403 ? ' (Zugang gesperrt?)' : ''));
            else {
                $dur = preg_match('/dur=([\d.]+)/', (string)($home['h']['server-timing'] ?? ''), $sm) ? (float)$sm[1] : null;
                $lim = (int)(Weiche::app()['live_max_ms'] ?? 1500);
                $msg = 'HTTP 200 · ' . $home['ms'] . ' ms gesamt' . ($dur !== null ? ' · PHP ' . round($dur) . ' ms' : '') . ' · ' . round(strlen($home['body']) / 1024) . ' KB';
                self::item($items, ($dur ?? $home['ms']) > $lim ? 'warn' : 'ok', 'Startseite', $msg . (($dur ?? $home['ms']) > $lim ? " – langsamer als $lim ms" : ''));
                if ($n = self::phpNoise($home['body'])) self::item($items, 'fail', 'PHP-Meldung sichtbar', $n);
                if (stripos($home['body'], '<title>Nicht öffentlich') !== false) self::item($items, 'fail', 'Startseite', 'Zeigt die Seite „Nicht öffentlich“ – Zugangs-Link fehlt oder ist ungültig.');
            }

            // Sicherheits-Header der App
            $h = $home['h'];
            $need = [
                'x-content-type-options' => ['fail', 'nosniff fehlt'],
                'referrer-policy' => ['warn', 'Referrer-Policy fehlt'],
                'cross-origin-opener-policy' => ['warn', 'COOP fehlt'],
            ];
            foreach ($need as $k => [$lvl, $msg]) if (empty($h[$k])) self::item($items, $lvl, 'Header', $msg);
            $csp = (string)($h['content-security-policy'] ?? '');
            if (empty($h['x-frame-options']) && stripos($csp, 'frame-ancestors') === false) self::item($items, 'fail', 'Header', 'Kein Schutz vor Clickjacking (X-Frame-Options oder CSP frame-ancestors).');
            if ($https && empty($h['strict-transport-security'])) self::item($items, 'warn', 'Header', 'HSTS fehlt.');
            if ($csp !== '' && stripos($csp, 'script-src') === false) self::item($items, 'info', 'Header', 'CSP ohne script-src (Skripte nicht eingeschränkt).');
            if (!empty($h['x-powered-by'])) self::item($items, 'warn', 'Header', 'X-Powered-By verrät die Server-Software: ' . $h['x-powered-by']);
            if (preg_match('/desc="[^"]*v\d+/i', (string)($h['server-timing'] ?? ''))) self::item($items, 'warn', 'Header', 'Server-Timing verrät die Versionsnummer.');
            if (!array_filter($items, fn($i) => $i['test'] === 'Header' && $i['level'] !== 'info')) self::item($items, 'ok', 'Header', 'Sicherheits-Header vorhanden.');

            // Interne Dateien dürfen nie ausgeliefert werden
            $bad = [];
            foreach (['/.env', '/env/prod.env', '/env/' . $ch . '.env', '/data/channels.json', '/data/history.jsonl', '/weiche/Weiche.php', '/weiche/app.php',
                      '/versions/', "/versions/$v/index.php", "/versions/$v/README.md", '/shared/' . $ch . '/storage/', '/.git/config', '/cron.php', '/.user.ini', '/.htaccess'] as $p) {
                $r = self::http('GET', $base . $p, ['jar' => $jar]);
                if ($r['status'] === 200 && trim($r['body']) !== '' && stripos($r['body'], '<html') === false) $bad[] = "$p (HTTP 200, " . strlen($r['body']) . ' B)';
                elseif ($r['status'] === 200 && preg_match('/DB_PASS|DB_PASSWORD|"channels"\s*:|<\?php/i', $r['body'])) $bad[] = "$p (Inhalt sichtbar)";
            }
            if ($bad) self::item($items, 'fail', 'Interne Dateien', 'Erreichbar: ' . implode(', ', $bad));
            else self::item($items, 'ok', 'Interne Dateien', '15 interne Pfade gesperrt (.env, data/, versions/, weiche/ …).');

            // Health der App
            $hp = self::http('GET', $base . Weiche::healthPath(), ['jar' => $jar]);
            $hj = json_decode($hp['body'], true);
            if ($hp['status'] !== 200 || !is_array($hj)) self::item($items, 'fail', 'Health', 'HTTP ' . $hp['status'] . ($hj === null ? ', keine JSON-Antwort' : ''));
            elseif (isset($hj['ok']) && !$hj['ok']) self::item($items, 'fail', 'Health', 'meldet nicht ok: ' . mb_substr(json_encode($hj['errors'] ?? $hj, JSON_UNESCAPED_UNICODE), 0, 200));
            else self::item($items, 'ok', 'Health', 'ok · ' . $hp['ms'] . ' ms');

            // App-eigene Proben aus weiche/app.php
            foreach ((array)(Weiche::app()['live_probes'] ?? []) as $pr) {
                $name = (string)($pr['name'] ?? $pr['path'] ?? 'Probe');
                $r = self::http(strtoupper((string)($pr['method'] ?? 'GET')), $base . (string)($pr['path'] ?? '/'), ['jar' => $pr['anon'] ?? false ? '' : $jar, 'post' => $pr['post'] ?? []]);
                $lvl = (string)($pr['level'] ?? 'fail');
                $fail = null;
                if ($r['err'] !== '') $fail = $r['err'];
                if (!$fail && isset($pr['status']) && !in_array($r['status'], (array)$pr['status'], true)) $fail = 'HTTP ' . $r['status'];
                $j = json_decode(ltrim($r['body']), true);
                if (!$fail && !empty($pr['json'])) {
                    if ($j === null && trim($r['body']) !== '') $fail = 'keine gültige JSON-Antwort (Anfang: ' . mb_substr(preg_replace('/\s+/', ' ', strip_tags($r['body'])), 0, 60) . ')';
                    elseif (strlen($r['body']) > 0 && $r['body'][0] !== '{' && $r['body'][0] !== '[') $fail = 'Zeichen vor dem JSON (' . bin2hex(substr($r['body'], 0, 6)) . ')';
                }
                if (!$fail && isset($pr['deny'])) {   // Aktion muss abgelehnt werden (z. B. ohne CSRF/Anmeldung)
                    $ok = is_array($j) && (!empty($j['ok']) || !empty($j['success'])) && empty($j['error']);
                    if ($ok) $fail = 'wurde NICHT abgelehnt';
                }
                if (!$fail && isset($pr['contains']) && stripos($r['body'], (string)$pr['contains']) === false) $fail = 'erwarteter Inhalt fehlt';
                if (!$fail && ($n = self::phpNoise($r['body']))) $fail = 'PHP-Meldung: ' . $n;
                self::item($items, $fail ? $lvl : 'ok', $name, $fail ?: ('ok · HTTP ' . $r['status'] . ' · ' . $r['ms'] . ' ms'));
            }
        } finally {
            @unlink($jar);
        }
        $res = ['t' => date('c'), 'channel' => $ch, 'version' => $v, 'url' => $baseUrl, 'status' => self::status($items), 'items' => $items,
            'ms' => (int)round((microtime(true) - $t0) * 1000)];
        self::put($v, 'live_' . $ch, $res);
        return $res;
    }
}
