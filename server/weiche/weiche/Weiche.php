<?php
declare(strict_types=1);

/**
 * Weiche: ordnet jede Anfrage einem Kanal (prod, q, t) zu und lädt die Version, die diesem Kanal
 * gerade zugewiesen ist. Gemeinsame Daten (Speicher, Konfiguration, SSO-Kopplung) gehören dem Kanal,
 * nicht der Version – so überlebt alles einen Versionswechsel, und Zurückschalten ist ein Klick.
 *
 *   data/channels.json   Zuordnung Kanal → Version, Domain → Kanal
 *   env/<kanal>.env      Konfiguration je Kanal (Datenbank, Schlüssel …)
 *   shared/<kanal>/      storage/ und sso/ je Kanal
 *   versions/vNN/        reiner Code, wird nach dem Hochladen nicht mehr verändert
 */
date_default_timezone_set('Europe/Vienna');   // Zeiten in Verlauf, Wartungsseite und Formularen

final class Weiche
{
    const VERSION = '1.5.1';

    /**
     * App-Profil (weiche/app.php, ab 1.3.0): Name, Präfix, Health-Pfad, Asset-Ordner, Kanal-Pfade,
     * Versionserkennung. Ohne Datei: die Werte von blastified – 1.3.0 verhält sich dann wie 1.2.4.
     */
    public static function app(): array
    {
        static $a = null;
        if ($a !== null) return $a;
        $def = [
            'name' => 'blastified', 'domain' => 'blastified.ai', 'prefix' => 'B2S', 'health_path' => '/_b2s/health',
            'assets_dir' => 'assets', 'path_style' => 'underscore',
            'version_file' => 'app/bootstrap.php', 'version_regex' => "/define\\('B2S_VERSION',\\s*'(\\d+)\\.\\d+\\.\\d+'\\)/",
            'zip_example' => 'brand2social-v50.zip',
            'health_file' => 'app/Health.php', 'health_boot' => 'app/bootstrap.php', 'migrations' => 'app/migrations/[0-9][0-9][0-9][0-9]_*.php',
            'zip_skip' => '#^(\\.env$|\\.sso/|storage/.+)#',
            'maintenance_de' => 'Wir machen gerade ein Update. Deine Kampagnen und Daten sind sicher.',
            'maintenance_en' => 'We are rolling out an update. Your campaigns and data are safe.',
        ];
        // Ab 1.4.1: Profil-Datei suchen – data/app.php (überlebt das Ersetzen von weiche/), dann weiche/app.php.
        // Fehlt beides, aber die Versionen sind snaff-Versionen: snaff-Profil aus weiche/app.snaff.php nehmen,
        // statt still auf blastified zurückzufallen (CSS-Pfad, Präfix, Health wären sonst falsch).
        $c = [];
        self::$appSource = 'standard';
        foreach ([self::root() . '/data/app.php' => 'data/app.php', __DIR__ . '/app.php' => 'weiche/app.php'] as $f => $label) {
            if (is_file($f)) { $c = include $f; self::$appSource = $label; break; }
        }
        if (self::$appSource === 'standard' && is_file(__DIR__ . '/app.snaff.php')) {
            foreach (array_reverse(glob(self::root() . '/versions/v*/app/index.php') ?: []) as $vf) {
                if (str_contains((string)@file_get_contents($vf, false, null, 0, 65536), "SNAFF_CODE_VERSION")) {
                    $c = include __DIR__ . '/app.snaff.php'; self::$appSource = 'erkannt: snaff (app.snaff.php)'; break;
                }
            }
        }
        $a = (is_array($c) ? $c : []) + $def;
        if (!preg_match('/^[A-Z][A-Z0-9]{1,15}$/', (string)$a['prefix'])) $a['prefix'] = 'B2S';
        if (!preg_match('#^/[A-Za-z0-9_/.\\-]+$#', (string)$a['health_path'])) $a['health_path'] = $def['health_path'];
        if (!preg_match('#^[A-Za-z0-9_\\-]+(/[A-Za-z0-9_\\-]+)*$#', (string)$a['assets_dir'])) $a['assets_dir'] = 'assets';
        return $a;
    }
    /** Woher das App-Profil kommt: data/app.php, weiche/app.php, „erkannt: …“ oder „standard“ (blastified). */
    public static string $appSource = '';
    public static function prefix(): string { return (string)self::app()['prefix']; }
    /** Cookie-Name mit App-Präfix: cookie('pv') → snaff_pv (Weiche und Verwaltung gleich). */
    public static function cookie(string $name): string { return strtolower(self::prefix()) . '_' . $name; }
    public static function healthPath(): string { return (string)self::app()['health_path']; }
    public static function plainPaths(): bool { return self::app()['path_style'] === 'plain'; }
    /** Pfad-Präfix eines Kanals für Links: /_t (Standard) oder /t (path_style plain). */
    public static function pathPrefix(string $ch): string { return ($ch !== 'prod' && self::plainPaths() ? '/' : '/_') . $ch; }

    /** Favicon-Pfade, die Browser, Lesezeichen und Link-Vorschauen direkt abfragen – nie sperren. */
    public static function isIcon(string $p): bool
    {
        return in_array($p, ['/favicon.ico', '/favicon.svg', '/apple-touch-icon.png', '/apple-touch-icon-precomposed.png'], true);
    }

    /** <link>-Tags fürs Favicon auf Seiten der Weiche (Wartung, „nicht öffentlich“, /control). */
    public static function iconTags(): string
    {
        return '<link rel="icon" href="/favicon.ico" sizes="any"><link rel="apple-touch-icon" href="/apple-touch-icon.png">';
    }
    const CHANNELS = ['prod' => 'Produktion', 'q' => 'Q (Abnahme)', 't' => 'T (Test)'];

    public static function root(): string { return dirname(__DIR__); }
    public static function data(string $f = ''): string { return self::root() . '/data' . ($f !== '' ? '/' . $f : ''); }

    // ───────────────────────────── Konfiguration ─────────────────────────────

    public static function config(bool $reload = false): array
    {
        static $cfg = null;
        if ($cfg !== null && !$reload) return $cfg;
        $f = self::data('channels.json');
        $c = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
        if (!is_array($c)) {
            // Erststart: höchste vorhandene Version überall zuweisen
            $v = self::versions();
            $top = $v ? end($v) : null;
            $c = [
                'channels' => ['prod' => ['version' => $top], 'q' => ['version' => $top], 't' => ['version' => $top]],
                'hosts' => [],
                'default' => 'prod',
                'paths' => true,
            ];
            self::writeJson($f, $c);
        }
        foreach (array_keys(self::CHANNELS) as $ch) $c['channels'][$ch] = ($c['channels'][$ch] ?? []) + ['version' => null];
        $c += ['hosts' => [], 'default' => 'prod', 'paths' => true];
        return $cfg = $c;
    }

    /** Alle Versionsordner (natürlich sortiert: v9 < v10 < v49). */
    public static function versions(): array
    {
        $out = [];
        foreach (glob(self::root() . '/versions/v*', GLOB_ONLYDIR) ?: [] as $d) {
            $n = basename($d);
            if (preg_match('/^v\d+$/', $n) && is_file($d . '/index.php')) $out[] = $n;
        }
        natsort($out);
        return array_values($out);
    }

    public static function writeJson(string $file, array $data): void
    {
        $dir = dirname($file);
        if (!is_dir($dir)) @mkdir($dir, 0775, true);
        $tmp = $dir . '/.' . bin2hex(random_bytes(6)) . '.tmp';
        file_put_contents($tmp, json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), LOCK_EX);
        rename($tmp, $file);   // atomar: keine Anfrage sieht eine halbe Datei
    }

    public static function secret(): string
    {
        $f = self::data('secret.key');
        if (!is_file($f)) {
            if (!is_dir(self::data())) @mkdir(self::data(), 0775, true);
            file_put_contents($f, bin2hex(random_bytes(32)), LOCK_EX);
            @chmod($f, 0600);
        }
        return trim((string)file_get_contents($f));
    }

    public static function sign(string $payload): string { return $payload . '.' . substr(hash_hmac('sha256', $payload, self::secret()), 0, 32); }
    public static function unsign(string $signed): ?string
    {
        $p = strrpos($signed, '.');
        if ($p === false) return null;
        $payload = substr($signed, 0, $p);
        return hash_equals(self::sign($payload), $signed) ? $payload : null;
    }

    public static function log(string $msg): void
    {
        @file_put_contents(self::data('weiche.log'), date('c') . ' ' . $msg . "\n", FILE_APPEND | LOCK_EX);
    }

    // ───────────────────────────── Anfrage zuordnen ─────────────────────────

    public static function https(): bool
    {
        return (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off')
            || strtolower((string)($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')) === 'https'
            || (string)($_SERVER['SERVER_PORT'] ?? '') === '443';
    }

    /** @return array{channel:string, host:string, origin:string, dir:string, base:string, path:string} */
    public static function context(): array
    {
        $cfg = self::config();
        $hostPort = strtolower((string)($_SERVER['HTTP_HOST'] ?? 'localhost'));
        if (!preg_match('/^[a-z0-9.\-]+(:\d+)?$/', $hostPort)) $hostPort = 'localhost';
        $host = preg_replace('/:\d+$/', '', $hostPort);
        $dir = rtrim(str_replace('\\', '/', dirname((string)($_SERVER['SCRIPT_NAME'] ?? '/index.php'))), '/.');
        $uri = (string)parse_url((string)($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH);
        $path = substr($uri, 0, strlen($dir)) === $dir ? substr($uri, strlen($dir)) : $uri;
        if ($path === '' || $path[0] !== '/') $path = '/' . $path;
        $ch = $cfg['hosts'][$host] ?? $cfg['hosts'][preg_replace('/^www\./', '', $host)] ?? $cfg['default'];
        if (!isset(self::CHANNELS[$ch])) $ch = 'prod';
        $base = $dir;
        // Kanal über den Pfad: /_q/…, /_t/… (z. B. ohne eigene Subdomain oder lokal)
        if (!empty($cfg['paths']) && (preg_match('#^/(_)(prod|q|t)(/.*|)$#', $path, $m)
            || (self::plainPaths() && preg_match('#^/()(q|t)(/.*|)$#', $path, $m)))) {
            $ch = $m[2];
            $base = $dir . '/' . $m[1] . $m[2];
            $path = $m[3] === '' ? '/' : $m[3];
        }
        return ['channel' => $ch, 'host' => $host, 'origin' => (self::https() ? 'https' : 'http') . '://' . $hostPort, 'dir' => $dir, 'base' => $base, 'path' => $path];
    }

    public static function channelDirs(string $ch): array
    {
        $root = self::root();
        $storage = $root . '/shared/' . $ch . '/storage';
        $sso = $root . '/shared/' . $ch . '/sso';
        foreach ([$storage, $sso] as $d) if (!is_dir($d)) @mkdir($d, 0775, true);
        return ['storage' => $storage, 'sso' => $sso, 'env' => $root . '/env/' . $ch . '.env'];
    }

    /** Vorschau: Admin sieht auf einer Domain eine andere Version (signiertes Cookie aus der Verwaltung). */
    public static function preview(string $ch): ?string
    {
        $raw = (string)($_COOKIE[self::cookie('pv')] ?? '');
        if ($raw === '' || !($p = self::unsign($raw))) return null;
        [$pch, $ver, $exp] = array_pad(explode('|', $p), 3, '');
        if ($pch !== $ch || (int)$exp < time() || !preg_match('/^v\d+$/', $ver) || !is_file(self::root() . "/versions/$ver/index.php")) return null;
        return $ver;
    }

    /** Konstanten für die Version setzen (Vertrag: siehe app/bootstrap.php der Version). */
    public static function defineFor(string $ch, string $ver, array $ctx): void
    {
        $d = self::channelDirs($ch);
        $P = self::prefix();
        define($P . '_CHANNEL', $ch);
        define($P . '_STORAGE', $d['storage']);
        define($P . '_ENV_FILE', $d['env']);
        define($P . '_BASE', $ctx['base']);
        define($P . '_SSO_FILE', __DIR__ . '/sso-client.php');
        define($P . '_SSO_STATE', $d['sso']);
        define($P . '_SSO_URL', $ctx['origin'] . $ctx['base'] . '/sso.php');
        define($P . '_CONTROL_URL', $ctx['dir'] . '/control');
        define($P . '_CRON_CLI', 'php ' . self::root() . '/cron.php ' . $ch);
        define($P . '_WEICHE', self::VERSION);
        define($P . '_ACTIVE_VERSION', $ver);
        if ($ch !== 'prod') define($P . '_NOINDEX', true);   // App meldet dann nichts an Suchmaschinen (IndexNow)
    }

    // ───────────────────────────── Ablauf ────────────────────────────────────

    /** Für Apps mit eigener index.php-Logik (alter Einstieg, z. B. blastified): lädt die Version innerhalb dieser Methode. */
    public static function run(): void
    {
        if (($f = self::route()) === null) return;
        try { require $f; } catch (Throwable $e) { self::crash($e); }
    }

    /**
     * Ab 1.3.2: entscheidet alles für die Anfrage und liefert die zu ladende Datei der Version (oder null,
     * wenn die Weiche schon geantwortet hat). Die Wurzel-index.php bindet sie im GLOBALEN Bereich ein –
     * wichtig für Apps mit globalen Variablen (snaff: $texts, $baseTexts …), die innerhalb einer Methode
     * nur lokal wären.
     */
    public static function route(): ?string
    {
        $ctx = self::context();
        $p = $ctx['path'];
        if (!headers_sent()) header_remove('X-Powered-By');   // ab 1.4.0: Server-Software nicht verraten

        if ($p === '/control' || str_starts_with($p, '/control/')) {
            require __DIR__ . '/Control.php';
            Control::run($ctx);
            return null;
        }
        if ($p === '/sso.php') { self::ssoEndpoint($ctx); return null; }
        if ($p === '/_weiche/health') { self::selfHealth($ctx); return null; }

        $ch = $ctx['channel'];
        $hidden = $ch !== 'prod';
        if ($hidden) {
            // T und Q: nie in Suchmaschinen – Kopfzeile auf jeder Antwort (auch wenn die App eigene setzt)
            header_register_callback(function () { header('X-Robots-Tag: noindex, nofollow, noarchive, nosnippet', true); });
            if ($p === '/robots.txt') { header('Content-Type: text/plain; charset=utf-8'); echo "User-agent: *\nDisallow: /\n"; return null; }
            // Zugangsschutz: nur Admins (aus /control) und Inhaber des Zugangs-Links
            $acc = self::access($ch);
            if (isset($_GET['zugang']) && !empty($acc['token']) && hash_equals((string)$acc['token'], (string)$_GET['zugang'])) {
                self::setBypass('tester');
                header('Location: ' . strtok((string)($_SERVER['REQUEST_URI'] ?? '/'), '?'), true, 302);
                return null;
            }
            // CSS/JS/Bilder sind nicht geheim (identisch mit Prod) – nie sperren, sonst fehlt freigeschalteten Besuchern das Layout
            $open = $p === self::healthPath() || str_starts_with($p, '/cron/') || str_starts_with($p, '/assets/') || self::isIcon($p);
            if (empty($acc['public']) && !$open && !self::bypass()) { self::privatePage($ctx); return null; }
        }
        // Wartungsmodus: Besucher sehen die Wartungsseite; Admins (aus /control) und Tester-Link kommen durch
        if ($m = self::maintenance($ch)) {
            if (isset($_GET['wartung']) && !empty($m['token']) && hash_equals((string)$m['token'], (string)$_GET['wartung'])) {
                self::setBypass('tester');
                header('Location: ' . strtok((string)($_SERVER['REQUEST_URI'] ?? '/'), '?'), true, 302);
                return null;
            }
            if ($p === self::healthPath()) { /* Monitoring sieht weiter den Zustand der App */ }
            elseif (str_starts_with($p, '/cron/') && empty($m['pause_cron'])) { /* Web-Cron läuft weiter, wenn nicht pausiert */ }
            elseif (str_starts_with($p, '/assets/') || self::isIcon($p)) { /* Layout-Dateien und Favicon immer ausliefern */ }
            elseif (!self::bypass()) { self::maintenancePage($m, $ctx); return null; }
        }
        $pv = self::preview($ch);
        $ver = $pv ?? (self::config()['channels'][$ch]['version'] ?? null);
        $vdir = $ver ? self::root() . '/versions/' . $ver : '';
        if (!$ver || !is_file($vdir . '/index.php')) {
            self::page(503, 'Gleich wieder da', '<p>Für diesen Bereich ist gerade keine Version aktiv.</p>');
            return null;
        }
        if (str_starts_with($p, '/assets/')) { self::asset($vdir, $p); return null; }

        self::defineFor($ch, $ver, $ctx);
        if ($pv) ob_start(fn(string $buf) => self::previewBanner($buf, $ctx, $pv));
        elseif (!empty($m)) ob_start(fn(string $buf) => self::banner($buf, 'Wartungsmodus aktiv – nur für dich sichtbar', $ctx['dir'] . '/control', 'Verwaltung'));
        if ($hidden) ob_start(fn(string $buf) => self::noindexMeta($buf));
        elseif ($p === '/robots.txt') ob_start(fn(string $buf) => self::robotsProd($buf, $ctx));
        chdir($vdir);
        self::$current = "[$ch/$ver]";
        return $vdir . '/index.php';
    }

    /** Was gerade läuft (für das Fehlerprotokoll). */
    public static string $current = '';

    /** Absturz der Version: protokollieren, Besucher sieht eine ruhige Fehlerseite. */
    public static function crash(Throwable $e): void
    {
        self::log(self::$current . ' ' . get_class($e) . ': ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
        if (!headers_sent()) self::page(500, 'Da ist etwas schiefgelaufen', '<p>Bitte versuche es in einem Moment noch einmal.</p>');
    }

    /** Assets der aktiven Version (CSS, JS, Bilder) – lange cachebar, Adressen tragen ?v=Version. */
    private static function asset(string $vdir, string $p): void
    {
        // Version im Pfad (/assets/52.0.0/css/app.css) – ab App v52; alte Form mit ?v= geht weiter
        $versioned = (bool)preg_match('#^/assets/[0-9][0-9.]*/#', $p);
        if ($versioned) $p = (string)preg_replace('#^/assets/[0-9][0-9.]*/#', '/assets/', $p);
        $ad = (string)self::app()['assets_dir'];
        $base = realpath($vdir . '/' . $ad);
        $f = realpath($vdir . '/' . $ad . substr($p, strlen('/assets')));
        if (!$base || !$f || !str_starts_with($f, $base . DIRECTORY_SEPARATOR) || !is_file($f) || preg_match('/\.php\d?$/i', $f)) {
            http_response_code(404); header('Content-Type: text/plain'); echo 'Not found'; return;
        }
        $types = ['css' => 'text/css; charset=utf-8', 'js' => 'application/javascript; charset=utf-8', 'mjs' => 'application/javascript; charset=utf-8', 'json' => 'application/json',
            'svg' => 'image/svg+xml', 'png' => 'image/png', 'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'webp' => 'image/webp', 'gif' => 'image/gif', 'ico' => 'image/x-icon',
            'woff2' => 'font/woff2', 'woff' => 'font/woff', 'ttf' => 'font/ttf', 'mp4' => 'video/mp4', 'wasm' => 'application/wasm', 'txt' => 'text/plain; charset=utf-8', 'map' => 'application/json'];
        $ext = strtolower(pathinfo($f, PATHINFO_EXTENSION));
        $etag = '"' . substr(md5($f . filemtime($f) . filesize($f)), 0, 16) . '"';
        header('Content-Type: ' . ($types[$ext] ?? 'application/octet-stream'));
        header('X-Content-Type-Options: nosniff');
        header('Cache-Control: public, max-age=' . ($versioned || isset($_GET['v']) ? '31536000, immutable' : '86400'));
        header('ETag: ' . $etag);
        if (trim((string)($_SERVER['HTTP_IF_NONE_MATCH'] ?? '')) === $etag) { http_response_code(304); return; }
        // keine eigene Content-Length: verträgt sich so mit serverseitiger Komprimierung (gzip)
        if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'HEAD') readfile($f);
    }

    /** SSO-Endpunkt mit fester Adresse pro Domain (Rücksprung, Kopplung, Abmeldung). */
    private static function ssoEndpoint(array $ctx): void
    {
        self::useSso($ctx);
        Sso::endpoint();
    }

    /** SSO-Client für den Kanal dieser Anfrage vorbereiten (auch für die Verwaltung). */
    public static function useSso(array $ctx): void
    {
        $d = self::channelDirs($ctx['channel']);
        // SSO_* aus der Kanal-Konfiguration bereitstellen (falls dort statt Kopplung eingetragen)
        if (is_file($d['env'])) {
            foreach (file($d['env'], FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [] as $line) {
                if (!preg_match('/^\s*(SSO_[A-Z_]+)\s*=\s*(.*)$/', $line, $m)) continue;
                $v = trim($m[2]);
                if (strlen($v) >= 2 && ($v[0] === '"' || $v[0] === "'") && $v[-1] === $v[0]) $v = substr($v, 1, -1);
                $_ENV[$m[1]] = $v;
                putenv($m[1] . '=' . $v);   // der SSO-Client liest die SSO-Adresse beim Koppeln über getenv()
            }
        }
        require_once __DIR__ . '/sso-client.php';
        Sso::$stateDir = $d['sso'];
        Sso::$kitUrl = $ctx['origin'] . $ctx['base'] . '/sso.php';
    }

    /** Läuft die Weiche selbst? (ohne App – für Monitoring) */
    private static function selfHealth(array $ctx): void
    {
        $cfg = self::config();
        header('Content-Type: application/json');
        header('Cache-Control: no-store');
        echo json_encode(['ok' => true, 'weiche' => self::VERSION, 'channel' => $ctx['channel'], 'version' => $cfg['channels'][$ctx['channel']]['version'] ?? null,
            'maintenance' => (bool)self::maintenance($ctx['channel'])]);
    }

    private static function previewBanner(string $buf, array $ctx, string $ver): string
    {
        return self::banner($buf, 'Vorschau ' . $ver . ' · ' . strtoupper($ctx['channel']), $ctx['dir'] . '/control/preview-end?back=1', 'beenden');
    }

    /** Kleiner Hinweis unten links in HTML-Seiten (Vorschau, Wartung für Admins). */
    private static function banner(string $buf, string $text, string $href, string $link): string
    {
        $html = false;
        foreach (headers_list() as $h) if (stripos($h, 'content-type:') === 0) $html = stripos($h, 'text/html') !== false;
        if (!$html && !headers_sent()) $html = stripos($buf, '<html') !== false;
        if (!$html || stripos($buf, '</body>') === false) return $buf;
        $bar = '<div role="status" style="position:fixed;left:12px;bottom:12px;z-index:2147483647;display:flex;gap:10px;align-items:center;padding:8px 12px;border-radius:10px;'
            . 'background:#050314;color:#fff;font:600 13px/1.2 system-ui,sans-serif;box-shadow:0 6px 24px rgba(0,0,0,.25)">' . htmlspecialchars($text)
            . ' <a href="' . htmlspecialchars($href) . '" style="color:#62C8CC">' . htmlspecialchars($link) . '</a></div>';
        return substr_replace($buf, $bar, (int)strripos($buf, '</body>'), 0);
    }

    // ───────────────────────────── T/Q verstecken ─────────────────────────────

    /** Zugang zu T/Q: standardmäßig nur Admins + Zugangs-Link; „öffentlich“ heißt erreichbar, aber weiter noindex. */
    public static function access(string $ch): array
    {
        $a = self::config()['channels'][$ch]['access'] ?? [];
        return is_array($a) ? $a + ['public' => false, 'token' => ''] : ['public' => false, 'token' => ''];
    }

    private static function noindexMeta(string $buf): string
    {
        if (stripos($buf, '<head') === false) return $buf;
        $buf = preg_replace('/<meta\s+name=["\']robots["\'][^>]*>/i', '', $buf) ?? $buf;
        return preg_replace('/<head(\s[^>]*)?>/i', '$0<meta name="robots" content="noindex, nofollow">', $buf, 1) ?? $buf;
    }

    /** Prod: Kanal-Pfade und Verwaltung für alle Crawler sperren (auch in den Gruppen einzelner KI-Bots). */
    private static function robotsProd(string $buf, array $ctx): string
    {
        $extra = '';
        $paths = ['/_q/', '/_t/', '/control'];
        if (self::plainPaths()) array_push($paths, '/q/', '/t/');
        foreach ($paths as $x) $extra .= "\nDisallow: " . $ctx['dir'] . $x;
        return preg_replace('/^(Allow: [^\n]*)$/m', '$1' . $extra, $buf) ?? $buf;
    }

    private static function privatePage(array $ctx): void
    {
        http_response_code(403);
        header('Cache-Control: no-store');
        $de = !preg_match('/^en\b/i', (string)($_SERVER['HTTP_ACCEPT_LANGUAGE'] ?? '')) || str_starts_with($ctx['path'], '/de');
        $label = ['q' => $de ? 'Abnahme-Umgebung' : 'Staging', 't' => $de ? 'Test-Umgebung' : 'Test environment'][$ctx['channel']] ?? 'Intern';
        self::page(403, $label, $de
            ? '<p>Dieser Bereich ist nicht öffentlich. Du brauchst einen Zugangs-Link oder ein Admin-Konto.</p><p><a href="' . htmlspecialchars($ctx['dir'] . '/control') . '">Als Admin anmelden</a></p>'
            : '<p>This area is not public. You need an access link or an admin account.</p><p><a href="' . htmlspecialchars($ctx['dir'] . '/control') . '">Sign in as admin</a></p>');
    }

    // ───────────────────────────── Wartungsmodus ─────────────────────────────

    /** Aktiver Wartungsmodus des Kanals oder null (mit „automatisch beenden“ endet er zur angegebenen Zeit). */
    public static function maintenance(string $ch): ?array
    {
        $m = self::config()['channels'][$ch]['maintenance'] ?? null;
        if (!is_array($m) || empty($m['on'])) return null;
        if (!empty($m['auto_end']) && !empty($m['until']) && strtotime((string)$m['until']) <= time()) return null;
        return $m;
    }

    /** Admins (beim Öffnen von /control) und Tester (über den Link) sehen trotz Wartung die Seite. */
    public static function setBypass(string $who): void
    {
        $exp = time() + 12 * 3600;
        setcookie(self::cookie('mbp'), self::sign("$who|$exp"), ['expires' => $exp, 'path' => '/', 'secure' => self::https(), 'httponly' => true, 'samesite' => 'Lax']);
        $_COOKIE[self::cookie('mbp')] = self::sign("$who|$exp");
    }
    private static function bypass(): bool
    {
        $p = self::unsign((string)($_COOKIE[self::cookie('mbp')] ?? ''));
        if (!$p) return false;
        [, $exp] = array_pad(explode('|', $p), 2, '0');
        return (int)$exp > time();
    }

    public static function maintenancePage(array $m, array $ctx, int $status = 503): void
    {
        $until = !empty($m['until']) ? strtotime((string)$m['until']) : 0;
        $retry = $until > time() ? $until - time() : 1800;
        $isApi = str_starts_with($ctx['path'], '/api/') || str_contains((string)($_SERVER['HTTP_ACCEPT'] ?? ''), 'application/json');
        http_response_code($status);
        header('Retry-After: ' . max(60, min($retry, 86400)));
        header('Cache-Control: no-store');
        header('X-Robots-Tag: noindex');
        $de = str_starts_with($ctx['path'], '/de') || (!str_starts_with($ctx['path'], '/en') && preg_match('/^de\b/i', (string)($_SERVER['HTTP_ACCEPT_LANGUAGE'] ?? '')));
        $tz = new DateTimeZone('Europe/Vienna');
        $when = $until > time() ? (new DateTime('@' . $until))->setTimezone($tz) : null;
        $sameDay = $when && $when->format('Y-m-d') === (new DateTime('now', $tz))->format('Y-m-d');
        $endTxt = $when ? ($de ? 'Voraussichtlich wieder da ' . ($sameDay ? 'heute um ' . $when->format('H:i') . ' Uhr' : 'am ' . $when->format('d.m.Y') . ' um ' . $when->format('H:i') . ' Uhr')
            : 'Expected back ' . ($sameDay ? 'today at ' . $when->format('H:i') : 'on ' . $when->format('d M Y') . ' at ' . $when->format('H:i')) . ' (Vienna time)') : '';
        $title = $de ? 'Wir sind gleich wieder da' : 'Back in a moment';
        $msg = trim((string)($m['message'] ?? '')) ?: (string)self::app()[$de ? 'maintenance_de' : 'maintenance_en'];
        if ($isApi) {
            header('Content-Type: application/json; charset=utf-8');
            echo json_encode(['ok' => false, 'error' => $msg, 'maintenance' => true, 'until' => $m['until'] ?? null], JSON_UNESCAPED_UNICODE);
            return;
        }
        $name = htmlspecialchars((string)($m['name'] ?? '') ?: preg_replace('/^(www|q|t)\./', '', $ctx['host']));
        header('Content-Type: text/html; charset=utf-8');
        echo '<!doctype html><html lang="' . ($de ? 'de' : 'en') . '"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">' . self::iconTags()
            . '<title>' . htmlspecialchars($title) . ' · ' . $name . '</title><style>'
            . '*{box-sizing:border-box}body{margin:0;min-height:100vh;display:grid;place-items:center;background:#050314;color:#fff;font:17px/1.55 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;padding:24px}'
            . 'main{max-width:520px}.brand{font-weight:800;letter-spacing:-.01em;color:#62C8CC;margin:0 0 40px}'
            . 'h1{font-size:clamp(32px,6vw,48px);line-height:1.05;letter-spacing:-.03em;margin:0 0 16px}p{margin:0 0 12px;color:#C9C6F7}'
            . '.when{display:inline-block;margin-top:14px;padding:8px 14px;border:1px solid rgba(98,200,204,.45);border-radius:999px;color:#fff;font-weight:600;font-size:15px}'
            . '.pulse{display:inline-block;width:10px;height:10px;border-radius:50%;background:#62C8CC;margin-right:10px;vertical-align:1px;animation:p 1.6s ease-in-out infinite}'
            . '@keyframes p{50%{opacity:.25}}@media(prefers-reduced-motion:reduce){.pulse{animation:none}}</style></head><body><main>'
            . '<p class="brand"><span class="pulse" aria-hidden="true"></span>' . $name . '</p><h1>' . htmlspecialchars($title) . '</h1>'
            . '<p>' . nl2br(htmlspecialchars($msg)) . '</p>'
            . ($endTxt ? '<p class="when">' . htmlspecialchars($endTxt) . '</p>' : '')
            . '</main></body></html>';
    }

    public static function page(int $status, string $title, string $body): void
    {
        http_response_code($status);
        header('Content-Type: text/html; charset=utf-8');
        header('X-Robots-Tag: noindex');
        header('Cache-Control: no-store');
        echo '<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">' . self::iconTags()
            . '<title>' . htmlspecialchars($title) . '</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#F4F3FB;color:#050314;font:16px/1.5 system-ui,sans-serif}'
            . 'main{max-width:440px;margin:16px;background:#fff;border:1px solid #E3E2EE;border-radius:16px;padding:28px}h1{font-size:22px;margin:0 0 8px}</style></head>'
            . '<body><main><h1>' . htmlspecialchars($title) . '</h1>' . $body . '</main></body></html>';
    }

    // ───────────────────────────── Cron ──────────────────────────────────────

    /** Ab 1.3.2: Cron-Datei der aktiven Version des Kanals (global einbinden, siehe route()). */
    public static function cliFile(string $ch): string
    {
        if (!isset(self::CHANNELS[$ch])) { fwrite(STDERR, "Unbekannter Kanal: $ch (prod, q, t)\n"); exit(2); }
        $ver = self::config()['channels'][$ch]['version'] ?? null;
        $vdir = $ver ? self::root() . '/versions/' . $ver : '';
        if (!$ver || !is_file($vdir . '/cron.php')) { fwrite(STDERR, "Kanal $ch: keine Version aktiv\n"); exit(1); }
        if (($m = self::maintenance($ch)) && ($m['pause_cron'] ?? true)) { fwrite(STDOUT, "Kanal $ch: Wartungsmodus – Automationen pausiert\n"); exit(0); }
        $host = array_search($ch, self::config()['hosts'], true) ?: 'localhost';
        $_SERVER['HTTP_HOST'] = $_SERVER['HTTP_HOST'] ?? $host;
        $_SERVER['HTTPS'] = 'on';
        self::defineFor($ch, $ver, ['base' => '', 'dir' => '', 'origin' => 'https://' . $host]);
        chdir($vdir);
        return $vdir . '/cron.php';
    }

    /** Alter Cron-Einstieg (≤ 1.3.1): bindet innerhalb der Methode ein. */
    public static function cli(string $ch): void
    {
        require self::cliFile($ch);
    }
}
