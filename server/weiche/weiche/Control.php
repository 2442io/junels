<?php
declare(strict_types=1);

/**
 * Versionsverwaltung unter /control – gehört zur Weiche, nicht zu einer Version.
 * So bleibt sie erreichbar, auch wenn eine Version kaputt ist (Zurückschalten geht immer).
 *
 * Anmeldung: SSO (gleiche Anmeldung wie die App auf dieser Domain) mit Rolle „admin“ oder freigegebener
 * E-Mail – oder Notzugang (Passwort + Einmal-Code), falls das SSO nicht erreichbar ist.
 */
final class Control
{
    private static array $ctx;
    private static ?array $me = null;

    private static function cfgFile(): string { return Weiche::data('control.json'); }
    private static function cfg(): array
    {
        $f = self::cfgFile();
        $c = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
        return is_array($c) ? $c + ['admins' => [], 'require_mfa' => false] : [];
    }
    private static function h(?string $s): string { return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8'); }
    private static function url(string $p = ''): string { return self::$ctx['dir'] . '/control' . $p; }

    public static function run(array $ctx): void
    {
        self::$ctx = $ctx;
        header('Cache-Control: no-store');
        header('X-Frame-Options: DENY');
        header('Referrer-Policy: same-origin');
        header('X-Robots-Tag: noindex, nofollow');
        $p = substr($ctx['path'], strlen('/control')) ?: '/';
        $m = $_SERVER['REQUEST_METHOD'] ?? 'GET';

        if ($p === '/app.js' || $p === '/app.css') { self::static(substr($p, 1)); return; }
        if ($p === '/preview-end') { self::previewEnd(); return; }
        if (!self::cfg()) { $m === 'POST' && $p === '/setup' ? self::setupSave() : self::setupPage(); return; }
        if ($p === '/login') { self::ssoLogin(); return; }
        if ($p === '/logout') { self::logout(); return; }
        if ($p === '/emergency' && $m === 'POST') { self::emergency(); return; }

        $me = self::me();
        if (!$me) { str_starts_with($p, '/api/') ? self::json(['ok' => false, 'error' => 'Bitte anmelden.'], 401) : self::loginPage(); return; }
        if (!$me['admin']) { str_starts_with($p, '/api/') ? self::json(['ok' => false, 'error' => 'Kein Zugriff.'], 403) : self::denied($me); return; }

        if (str_starts_with($p, '/api/') && $m === 'POST') { self::api(substr($p, 5)); return; }
        Weiche::setBypass('admin');   // Admins sehen die Seite trotz Wartungsmodus
        if ($p === '/maintenance-preview') {
            $ch = (string)($_GET['ch'] ?? 'prod');
            $m = Weiche::config()['channels'][$ch]['maintenance'] ?? [];
            Weiche::maintenancePage(is_array($m) ? $m : [], self::$ctx, 200);
            return;
        }
        if ($p === '/' || $p === '') { self::ui($me); return; }
        http_response_code(404); echo 'Not found';
    }

    // ═══════════════════════════ Anmeldung ═══════════════════════════════════

    /** @return array{id:string,name:string,email:string,admin:bool,mfa:bool,via:string}|null */
    private static function me(): ?array
    {
        if (self::$me !== null) return self::$me ?: null;
        // Notzugang
        $raw = (string)($_COOKIE[Weiche::cookie('ctl')] ?? '');
        if ($raw !== '' && ($p = Weiche::unsign($raw))) {
            [$kind, $exp] = array_pad(explode('|', $p), 2, '0');
            if ($kind === 'emergency' && (int)$exp > time()) {
                return self::$me = ['id' => 'notzugang', 'name' => 'Notzugang', 'email' => '', 'admin' => true, 'mfa' => true, 'via' => 'emergency'];
            }
        }
        // SSO (gleiche Anmeldung wie die App auf dieser Domain)
        try {
            Weiche::useSso(self::$ctx);
            $u = Sso::user();
        } catch (Throwable $e) { $u = null; Weiche::log('control sso: ' . $e->getMessage()); }
        if (!$u || empty($u['sub'])) { self::$me = []; return null; }
        $cfg = self::cfg();
        $email = strtolower((string)($u['email'] ?? ''));
        $roles = array_map('strtolower', array_map('strval', (array)($u['app_roles'] ?? [])));
        $admins = array_map('strtolower', (array)$cfg['admins']);
        $amr = array_map('strtolower', array_map('strval', (array)($u['amr'] ?? [])));
        return self::$me = [
            'id' => 'sso:' . $u['sub'], 'name' => (string)($u['name'] ?? $email), 'email' => $email,
            'admin' => in_array('admin', $roles, true) || ($email !== '' && in_array($email, $admins, true)),
            'mfa' => (bool)array_intersect($amr, ['mfa', 'otp', 'totp', 'hwk', 'swk', 'webauthn', 'passkey']),
            'via' => 'sso',
        ];
    }

    private static function ssoLogin(): void
    {
        try {
            Weiche::useSso(self::$ctx);
            header('Location: ' . Sso::loginUrl(self::url()), true, 302);
        } catch (Throwable $e) {
            Weiche::page(503, 'SSO nicht erreichbar', '<p>Nutze den Notzugang.</p><p><a href="' . self::h(self::url()) . '">Zurück</a></p>');
        }
    }

    private static function logout(): void
    {
        setcookie(Weiche::cookie('ctl'), '', ['expires' => time() - 3600, 'path' => self::url(), 'secure' => Weiche::https(), 'httponly' => true, 'samesite' => 'Strict']);
        header('Location: ' . self::url(), true, 302);
    }

    private static function emergency(): void
    {
        $cfg = self::cfg();
        $ipKey = substr(hash('sha256', (string)($_SERVER['REMOTE_ADDR'] ?? '') . Weiche::secret()), 0, 16);
        $failsF = Weiche::data('emergency-fails.json');
        $fails = is_file($failsF) ? (json_decode((string)file_get_contents($failsF), true) ?: []) : [];
        $fails = array_filter($fails, fn($t) => is_array($t)) ;
        $mine = array_values(array_filter($fails[$ipKey] ?? [], fn($t) => $t > time() - 900));
        if (count($mine) >= 5) { self::loginPage('Zu viele Versuche – bitte 15 Minuten warten.'); return; }
        $pw = (string)($_POST['password'] ?? '');
        $code = preg_replace('/\D/', '', (string)($_POST['code'] ?? ''));
        $totp = (string)($cfg['emergency']['totp'] ?? '');
        $ok = !empty($cfg['emergency']['hash']) && password_verify($pw, $cfg['emergency']['hash']) && ($totp === '' || self::totpCheck($totp, $code));
        if (!$ok) {
            $mine[] = time();
            $fails[$ipKey] = $mine;
            Weiche::writeJson($failsF, $fails);
            self::history(['action' => 'emergency_failed', 'user' => 'unbekannt']);
            self::loginPage($totp === '' ? 'Passwort falsch.' : 'Passwort oder Code falsch.');
            return;
        }
        setcookie(Weiche::cookie('ctl'), Weiche::sign('emergency|' . (time() + 1800)), ['expires' => 0, 'path' => self::url(), 'secure' => Weiche::https(), 'httponly' => true, 'samesite' => 'Strict']);
        self::history(['action' => 'emergency_login', 'user' => 'Notzugang']);
        header('Location: ' . self::url(), true, 303);
    }

    // ═══════════════════════════ Einmal-Codes (TOTP, RFC 6238) ═════════════════

    private static function b32enc(string $bin): string
    {
        $a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; $bits = ''; $out = '';
        foreach (str_split($bin) as $c) $bits .= str_pad(decbin(ord($c)), 8, '0', STR_PAD_LEFT);
        foreach (str_split($bits, 5) as $chunk) $out .= $a[bindec(str_pad($chunk, 5, '0'))];
        return $out;
    }
    private static function b32dec(string $s): string
    {
        $a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; $bits = ''; $out = '';
        foreach (str_split(strtoupper((string)preg_replace('/[^A-Za-z2-7]/', '', $s))) as $c) $bits .= str_pad(decbin(strpos($a, $c)), 5, '0', STR_PAD_LEFT);
        foreach (str_split($bits, 8) as $b) if (strlen($b) === 8) $out .= chr(bindec($b));
        return $out;
    }
    public static function totp(string $secret, int $step): string
    {
        $h = hash_hmac('sha1', pack('J', $step), self::b32dec($secret), true);
        $o = ord($h[19]) & 15;
        return str_pad((string)((unpack('N', substr($h, $o, 4))[1] & 0x7fffffff) % 1000000), 6, '0', STR_PAD_LEFT);
    }
    private static function totpCheck(string $secret, string $code): bool
    {
        if ($secret === '' || strlen($code) !== 6) return false;
        $t = intdiv(time(), 30);
        foreach ([-1, 0, 1] as $d) if (hash_equals(self::totp($secret, $t + $d), $code)) return true;
        return false;
    }

    // ═══════════════════════════ Ersteinrichtung ═════════════════════════════

    private static function installKey(): string
    {
        $f = Weiche::data('install-key.txt');
        if (!is_file($f)) { file_put_contents($f, strtoupper(bin2hex(random_bytes(8))) . "\n"); @chmod($f, 0600); }
        return trim((string)file_get_contents($f));
    }

    private static function setupPage(string $err = '', array $old = []): void
    {
        self::installKey();
        self::shell('Ersteinrichtung', '
<section class="card narrow">
  <h1>Versionsverwaltung einrichten</h1>
  <p>Einmalig: Wer darf Versionen umschalten, und wie kommst du rein, falls das SSO ausfällt?</p>
  ' . ($err ? '<p class="err">' . self::h($err) . '</p>' : '') . '
  <form method="post" action="' . self::h(self::url('/setup')) . '" class="stack">
    <label>Installationsschlüssel<span class="hint">steht in <code>data/install-key.txt</code> auf dem Server (per FTP öffnen) – beweist, dass du Zugriff auf den Server hast</span>
      <input name="key" required autocomplete="off" value="' . self::h($old['key'] ?? '') . '"></label>
    <label>Admins (E-Mail-Adressen aus dem SSO)<span class="hint">mehrere mit Komma; Konten mit der SSO-Rolle „admin“ dürfen immer</span>
      <input name="admins" required value="' . self::h($old['admins'] ?? '') . '" placeholder="du@beispiel.at"></label>
    <fieldset><legend>Notzugang</legend>
      <p class="hint">Falls das SSO einmal nicht erreichbar ist, kommst du mit diesem Passwort trotzdem rein, um z. B. zurückzuschalten. Am besten im Passwort-Manager speichern.</p>
      ' . self::pmUser() . '
      <label>Passwort (mind. 12 Zeichen)<input type="password" name="password" minlength="12" required autocomplete="new-password"></label>
      <label>Passwort wiederholen<input type="password" name="password2" minlength="12" required autocomplete="new-password"></label>
    </fieldset>
    <button class="btn primary" type="submit">Einrichten</button>
  </form>
</section>');
    }

    private static function setupSave(): void
    {
        $old = ['key' => trim((string)($_POST['key'] ?? '')), 'admins' => trim((string)($_POST['admins'] ?? ''))];
        if (!hash_equals(self::installKey(), strtoupper($old['key']))) { self::setupPage('Installationsschlüssel stimmt nicht.', $old); return; }
        $admins = array_values(array_filter(array_map(fn($e) => strtolower(trim($e)), explode(',', $old['admins'])), fn($e) => filter_var($e, FILTER_VALIDATE_EMAIL)));
        if (!$admins) { self::setupPage('Bitte mindestens eine gültige E-Mail-Adresse angeben.', $old); return; }
        $pw = (string)($_POST['password'] ?? '');
        if (mb_strlen($pw) < 12) { self::setupPage('Das Passwort braucht mindestens 12 Zeichen.', $old); return; }
        if (!hash_equals($pw, (string)($_POST['password2'] ?? ''))) { self::setupPage('Die beiden Passwörter sind nicht gleich.', $old); return; }
        Weiche::writeJson(self::cfgFile(), [
            'admins' => $admins, 'require_mfa' => false,
            'emergency' => ['hash' => password_hash($pw, PASSWORD_DEFAULT), 'totp' => ''],
            'created' => date('c'),
        ]);
        @chmod(self::cfgFile(), 0600);
        @unlink(Weiche::data('install-key.txt'));
        setcookie(Weiche::cookie('ctl'), Weiche::sign('emergency|' . (time() + 1800)), ['expires' => 0, 'path' => self::url(), 'secure' => Weiche::https(), 'httponly' => true, 'samesite' => 'Strict']);
        self::history(['action' => 'setup', 'user' => 'Einrichtung', 'note' => 'Admins: ' . implode(', ', $admins)]);
        header('Location: ' . self::url(), true, 303);
    }

    // ═══════════════════════════ Seiten ══════════════════════════════════════

    private static function loginPage(string $err = ''): void
    {
        $paired = is_file(Weiche::channelDirs(self::$ctx['channel'])['sso'] . '/config.php') || self::envHas(self::$ctx['channel'], 'SSO_CLIENT_ID');
        $sso = $paired
            ? '<a class="btn primary" href="' . self::h(self::url('/login')) . '">Mit SSO anmelden</a>'
            : '<p class="hint">Diese Domain ist noch nicht mit dem SSO gekoppelt.</p><a class="btn" href="' . self::h(self::$ctx['origin'] . self::$ctx['base'] . '/sso.php?sso=pair') . '">Jetzt mit SSO koppeln</a>';
        self::shell('Anmelden', '
<section class="card narrow">
  <h1>Versionen</h1>
  <p>Anmeldung mit deinem Admin-Konto.</p>
  ' . ($err ? '<p class="err">' . self::h($err) . '</p>' : '') . $sso . '
  <details class="emergency"' . ($err ? ' open' : '') . '><summary>Notzugang (SSO nicht erreichbar)</summary>
    <form method="post" action="' . self::h(self::url('/emergency')) . '" class="stack">
      ' . self::pmUser() . '
      <label>Passwort<input type="password" name="password" required autocomplete="current-password"></label>
      ' . (!empty(self::cfg()['emergency']['totp']) ? '<label>Code aus der Authenticator-App<input name="code" inputmode="numeric" maxlength="6" required autocomplete="one-time-code"></label>' : '') . '
      <button class="btn" type="submit">Anmelden</button>
    </form>
  </details>
</section>');
    }

    private static function denied(array $me): void
    {
        self::shell('Kein Zugriff', '<section class="card narrow"><h1>Kein Zugriff</h1><p>Angemeldet als <strong>' . self::h($me['email'] ?: $me['name']) . '</strong>. '
            . 'Dieses Konto hat keine Admin-Rolle im SSO und steht nicht auf der Admin-Liste.</p><a class="btn" href="' . self::h(self::url('/logout')) . '">Abmelden</a></section>');
    }

    private static function ui(array $me): void
    {
        $csrf = self::csrf($me);
        $boot = ['csrf' => $csrf, 'base' => self::url(), 'dir' => self::$ctx['dir'], 'host' => self::$ctx['host'], 'me' => $me,
            'channels' => Weiche::CHANNELS, 'maxUpload' => self::maxUpload(),
            'app' => ['name' => Weiche::app()['name'], 'domain' => Weiche::app()['domain'], 'zip' => Weiche::app()['zip_example'],
                'maintenance' => Weiche::app()['maintenance_de'], 'paths' => Weiche::plainPaths() ? ['/q/', '/t/'] : ['/_q/', '/_t/']]];
        self::shell('Versionen', '<div id="app" data-boot="' . self::h(json_encode($boot, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES)) . '"><p class="loading">Lädt…</p></div>'
            . '<script src="' . self::h(self::url('/app.js')) . '?v=' . Weiche::VERSION . '" defer></script>');
    }

    /**
     * Benutzername für Passwort-Manager (ab 1.3.1): ohne ihn speichern Browser/Manager den Notzugang
     * als „Passwort ohne Namen“ und überschreiben dabei den Eintrag einer anderen App. Fester Name je
     * App – wird vom Server nicht ausgewertet.
     */
    private static function pmUser(): string
    {
        $u = 'notzugang@' . preg_replace('/[^a-z0-9.\-]/', '', strtolower((string)Weiche::app()['domain']));
        return '<label>Benutzer<span class="hint">für deinen Passwort-Manager – getrennt je App</span>'
            . '<input type="text" name="username" value="' . self::h($u) . '" readonly autocomplete="username"></label>';
    }

    private static function shell(string $title, string $body): void
    {
        header('Content-Type: text/html; charset=utf-8');
        header("Content-Security-Policy: default-src 'self'; style-src 'self'; script-src 'self'; img-src 'self' data:; form-action 'self'; frame-ancestors 'none'; base-uri 'none'");
        echo '<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">' . Weiche::iconTags()
            . '<title>' . self::h($title) . ' · ' . self::h((string)Weiche::app()['name']) . '</title><link rel="stylesheet" href="' . self::h(self::url('/app.css')) . '?v=' . Weiche::VERSION . '"></head><body>' . $body . '</body></html>';
    }

    private static function static(string $f): void
    {
        $file = __DIR__ . '/control.' . ($f === 'app.js' ? 'js' : 'css');
        header('Content-Type: ' . ($f === 'app.js' ? 'application/javascript' : 'text/css') . '; charset=utf-8');
        header('Cache-Control: public, max-age=86400');
        readfile($file);
    }

    private static function previewEnd(): void
    {
        setcookie(Weiche::cookie('pv'), '', ['expires' => time() - 3600, 'path' => '/', 'secure' => Weiche::https(), 'httponly' => true, 'samesite' => 'Lax']);
        header('Location: ' . (isset($_GET['back']) ? self::$ctx['dir'] . '/' : self::url()), true, 302);
    }

    // ═══════════════════════════ API ═════════════════════════════════════════

    private static function csrf(array $me): string { return substr(hash_hmac('sha256', 'csrf|' . $me['id'], Weiche::secret()), 0, 32); }

    private static function json(array $d, int $status = 200): void
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode($d, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }

    private static function api(string $action): void
    {
        require_once __DIR__ . '/Abnahme.php';
        require_once __DIR__ . '/Updates.php';
        $me = self::me();
        if (!hash_equals(self::csrf($me), (string)($_SERVER['HTTP_X_CSRF'] ?? ''))) { self::json(['ok' => false, 'error' => 'Sitzung abgelaufen – Seite neu laden.'], 403); return; }
        $in = json_decode((string)file_get_contents('php://input'), true) ?: [];
        $risky = in_array($action, ['assign', 'promote', 'rollback', 'upload', 'pull', 'weiche_update', 'weiche_restore', 'delete', 'hosts', 'settings', 'maintenance', 'access'], true);
        if ($risky && !empty(self::cfg()['require_mfa']) && !$me['mfa']) {
            self::json(['ok' => false, 'error' => 'Für diese Aktion ist eine Anmeldung mit zweitem Faktor nötig (oder der Notzugang).'], 403); return;
        }
        try {
            $r = match ($action) {
                'state' => self::state() + ['updates' => Updates::manifestUrl() !== null, 'weiche_backups' => Updates::backups()],
                'check' => self::check((string)($in['channel'] ?? ''), (string)($in['version'] ?? ''), false),
                'audit' => self::audit((string)($in['version'] ?? '')),
                'live' => self::liveTest((string)($in['channel'] ?? '')),
                'assign' => self::assign((string)($in['channel'] ?? ''), (string)($in['version'] ?? ''), !empty($in['force']), 'assign'),
                'promote' => self::promote((string)($in['from'] ?? ''), (string)($in['to'] ?? ''), !empty($in['force'])),
                'rollback' => self::rollback((string)($in['channel'] ?? '')),
                'upload' => self::upload(),
                'remote' => self::remote(),
                'pull' => self::pull(!empty($in['to_t'])),
                'weiche_update' => self::weicheUpdate(),
                'weiche_restore' => self::weicheRestore(),
                'delete' => self::delete((string)($in['version'] ?? '')),
                'preview' => self::preview((string)($in['channel'] ?? ''), (string)($in['version'] ?? '')),
                'maintenance' => self::maintenance($in),
                'access' => self::access($in),
                'hosts' => self::saveHosts($in),
                'settings' => self::saveSettings($in),
                default => throw new RuntimeException('Unbekannte Aktion.'),
            };
            self::json(['ok' => true] + $r);
        } catch (Throwable $e) {
            self::json(['ok' => false, 'error' => $e->getMessage()], 422);
        }
    }

    private static function envHas(string $ch, string $key): bool
    {
        $f = Weiche::channelDirs($ch)['env'];
        return is_file($f) && preg_match('/^\s*' . preg_quote($key, '/') . '\s*=\s*\S/m', (string)file_get_contents($f)) === 1;
    }

    private static function versionInfo(string $v): array
    {
        $d = Weiche::root() . '/versions/' . $v;
        $A = Weiche::app();
        $boot = (string)@file_get_contents($d . '/' . $A['version_file'], false, null, 0, 65536);
        $full = preg_match((string)$A['version_regex'], $boot, $m) ? $m[1] : '';
        $notes = '';
        $readme = (string)@file_get_contents($d . '/README.md', false, null, 0, 20000);
        if (preg_match('/^## Neu in ' . preg_quote($v, '/') . '\s*\n(.*?)(?=^## |\z)/ms', $readme, $mm)) {
            $notes = trim(preg_replace(['/\*\*(.+?)\*\*/', '/`([^`]+)`/', '/\[(.+?)\]\(.+?\)/'], '$1', $mm[1]));
        }
        return [
            'name' => $v, 'full' => $full, 'mtime' => @filemtime($d . '/index.php') ?: 0,
            'migrations' => count(glob($d . '/' . $A['migrations']) ?: []),
            'health' => is_file($d . '/' . $A['health_file']), 'notes' => mb_substr($notes, 0, 1500),
            'abnahme' => class_exists('Abnahme') ? Abnahme::get($v) : [],
        ];
    }

    private static function state(): array
    {
        // Zugangs-Links für T/Q beim ersten Öffnen anlegen
        $raw = json_decode((string)@file_get_contents(Weiche::data('channels.json')), true);
        if (is_array($raw)) {
            $dirty = false;
            foreach (['q', 't'] as $c) if (empty($raw['channels'][$c]['access']['token'])) { $raw['channels'][$c]['access'] = ['public' => !empty($raw['channels'][$c]['access']['public']), 'token' => bin2hex(random_bytes(12))]; $dirty = true; }
            if ($dirty) Weiche::writeJson(Weiche::data('channels.json'), $raw);
        }
        $cfg = Weiche::config(true);
        $hist = self::historyRead(60);
        $chs = [];
        foreach (Weiche::CHANNELS as $ch => $label) {
            $since = null; $prev = null;
            foreach ($hist as $h) {
                if (($h['channel'] ?? '') === $ch && in_array($h['action'] ?? '', ['assign', 'promote', 'rollback'], true)) { $since = $h['t']; $prev = $h['from'] ?? null; break; }
            }
            $dirs = Weiche::channelDirs($ch);
            $mt = $cfg['channels'][$ch]['maintenance'] ?? [];
            $mt = is_array($mt) ? $mt : [];
            $active = (bool)Weiche::maintenance($ch);
            $chs[$ch] = ['label' => $label, 'version' => $cfg['channels'][$ch]['version'], 'since' => $since, 'previous' => $prev,
                'maintenance' => ['on' => $active, 'expired' => !empty($mt['on']) && !$active, 'message' => (string)($mt['message'] ?? ''), 'until' => $mt['until'] ?? null,
                    'auto_end' => !empty($mt['auto_end']), 'pause_cron' => $mt['pause_cron'] ?? true, 'since' => $mt['since'] ?? null, 'by' => $mt['by'] ?? '',
                    'link' => !empty($mt['token']) ? self::channelUrl($ch) . '?wartung=' . $mt['token'] : ''],
                'access' => $ch === 'prod' ? null : (function () use ($ch) {
                    $a = Weiche::access($ch);
                    return ['public' => !empty($a['public']), 'link' => !empty($a['token']) ? self::channelUrl($ch) . '?zugang=' . $a['token'] : ''];
                })(),
                'env' => is_file($dirs['env']), 'sso' => is_file($dirs['sso'] . '/config.php') || self::envHas($ch, 'SSO_CLIENT_ID'),
                'hosts' => array_keys(array_filter($cfg['hosts'], fn($c) => $c === $ch)),
                'url' => self::channelUrl($ch)];
        }
        $vers = array_map([self::class, 'versionInfo'], array_reverse(Weiche::versions()));
        $c = self::cfg();
        return ['channels' => $chs, 'versions' => $vers, 'history' => $hist, 'hosts' => $cfg['hosts'], 'default' => $cfg['default'], 'paths' => (bool)$cfg['paths'],
            'settings' => ['admins' => $c['admins'], 'require_mfa' => (bool)$c['require_mfa']], 'protected' => self::protectedVersions(), 'weiche' => Weiche::VERSION, 'app_source' => (Weiche::app() ? Weiche::$appSource : '')];
    }

    /** Wo ist ein Kanal erreichbar? Eigene Domain, sonst Pfad auf dieser Domain. */
    private static function channelUrl(string $ch): string
    {
        $cfg = Weiche::config();
        $host = array_search($ch, $cfg['hosts'], true);
        if ($host) return (Weiche::https() ? 'https' : 'http') . '://' . $host . '/';
        if ($ch === $cfg['default']) return self::$ctx['origin'] . self::$ctx['dir'] . '/';
        return self::$ctx['origin'] . self::$ctx['dir'] . Weiche::pathPrefix($ch) . '/';
    }

    private static function needVersion(string $v): void
    {
        if (!preg_match('/^v\d+$/', $v) || !is_file(Weiche::root() . "/versions/$v/index.php")) throw new RuntimeException("Version $v gibt es nicht.");
    }
    private static function needChannel(string $ch): void
    {
        if (!isset(Weiche::CHANNELS[$ch])) throw new RuntimeException('Unbekannter Kanal.');
    }

    /**
     * Gesundheits-Check der Version mit der Konfiguration und Datenbank des Kanals – in dieser Anfrage
     * (deshalb immer nur eine Version pro Aufruf). Mit $migrate werden offene Migrationen ausgeführt.
     */
    private static function check(string $ch, string $v, bool $migrate): array
    {
        self::needChannel($ch); self::needVersion($v);
        $d = Weiche::root() . "/versions/$v";
        // Syntax aller PHP-Dateien prüfen (wie php -l, ohne Kommandozeile) – eine kaputte Datei würde sonst erst live auffallen
        $bad = self::lint($d);
        if ($bad) return ['health' => ['ok' => false, 'version' => $v, 'errors' => array_map(fn($b) => 'Syntaxfehler: ' . $b, $bad), 'warnings' => []]];
        $A = Weiche::app();
        if (!is_file($d . '/' . $A['health_file'])) {
            return ['health' => ['ok' => true, 'version' => $v, 'legacy' => true, 'errors' => [], 'warnings' => ['Diese Version hat noch keinen Gesundheits-Check (vor v49) – nur Dateien geprüft.']]];
        }
        $ctx = self::$ctx; $ctx['base'] = $ctx['dir'] . ($ch === Weiche::config()['default'] ? '' : Weiche::pathPrefix($ch));
        Weiche::defineFor($ch, $v, $ctx);
        if (!$migrate) define(Weiche::prefix() . '_NO_AUTOMIGRATE', true);   // nur prüfen: Datenbank nicht verändern
        $cwd = getcwd();
        chdir($d);
        ob_start();
        try {
            require $d . '/' . $A['health_boot'];
            $h = Health::check(true, $migrate);
        } finally {
            ob_end_clean();
            chdir($cwd);
        }
        return ['health' => $h];
    }

    private static function lint(string $dir): array
    {
        $bad = [];
        $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS));
        foreach ($it as $f) {
            if (!$f->isFile() || strtolower($f->getExtension()) !== 'php' || str_contains($f->getPathname(), '/storage/')) continue;
            try { token_get_all((string)file_get_contents($f->getPathname()), TOKEN_PARSE); }
            catch (ParseError $e) { $bad[] = substr($f->getPathname(), strlen($dir) + 1) . ' Zeile ' . $e->getLine() . ': ' . $e->getMessage(); }
            if (count($bad) >= 5) break;
        }
        return $bad;
    }

    private static function assign(string $ch, string $v, bool $force, string $action, string $note = ''): array
    {
        self::needChannel($ch); self::needVersion($v);
        $cfg = Weiche::config();
        $from = $cfg['channels'][$ch]['version'];
        if ($from === $v) throw new RuntimeException("$v ist auf " . strtoupper($ch) . ' bereits aktiv.');
        if ($ch === 'prod' && !$force && $action !== 'rollback' && !self::wasOn('q', $v)) {
            throw new RuntimeException("$v war noch nicht auf Q. Erst auf Q abnehmen – oder bewusst „trotzdem“ wählen.");
        }
        // Ab 1.4.0: Abnahme-Ampel. Rot sperrt Q und Prod (Rollback ist immer erlaubt).
        $gateNote = '';
        if (in_array($ch, ['q', 'prod'], true) && $action !== 'rollback' && class_exists('Abnahme')) {
            $ab = Abnahme::get($v);
            $st = $ab['static'] ?? self::audit($v)['audit'];
            if (($st['status'] ?? '') === 'fail') {
                if (!$force) throw new RuntimeException("Abnahme: statische Prüfung von $v ist rot (" . self::firstFail($st) . '). Details unter „Versionen“ – oder bewusst „trotzdem“ wählen.');
                $gateNote = ' (trotz roter Abnahme)';
            }
            if ($ch === 'prod') {
                $lq = $ab['live_q'] ?? null;
                if (!$lq || ($lq['version'] ?? '') !== $v) {
                    if (!$force) throw new RuntimeException("Abnahme: Für $v gibt es noch keinen Live-Test auf Q. Auf Q „Live-Test“ ausführen – oder bewusst „trotzdem“ wählen.");
                    $gateNote .= ' (ohne Live-Test auf Q)';
                } elseif ($lq['status'] === 'fail') {
                    if (!$force) throw new RuntimeException("Abnahme: Live-Test von $v auf Q ist rot (" . self::firstFail($lq) . '). Erst beheben – oder bewusst „trotzdem“ wählen.');
                    $gateNote .= ' (trotz rotem Live-Test)';
                }
            }
        }
        $lock = fopen(Weiche::data('.lock'), 'c');
        flock($lock, LOCK_EX);
        try {
            $r = self::check($ch, $v, true);   // inkl. Migrationen der Kanal-Datenbank
            if (empty($r['health']['ok'])) {
                self::history(['action' => 'check_failed', 'channel' => $ch, 'to' => $v, 'note' => implode('; ', $r['health']['errors'] ?? [])]);
                return ['switched' => false] + $r;
            }
            $fresh = json_decode((string)file_get_contents(Weiche::data('channels.json')), true) ?: $cfg;
            $fresh['channels'][$ch]['version'] = $v;
            Weiche::writeJson(Weiche::data('channels.json'), $fresh);
            $ran = $r['health']['schema']['ran'] ?? [];
            self::history(['action' => $action, 'channel' => $ch, 'from' => $from, 'to' => $v,
                'note' => trim($note . ($ran ? ' Migrationen: ' . implode(', ', $ran) : '') . ($force && $action !== 'rollback' ? ($gateNote !== '' ? $gateNote : ' (ohne Q-Abnahme)') : ''))]);
        } finally {
            flock($lock, LOCK_UN); fclose($lock);
        }
        // Ab 1.4.0: nach dem Umschalten gleich live prüfen (wie ein Besucher, über HTTP)
        $live = null;
        if (class_exists('Abnahme')) { try { $live = self::liveTest($ch)['live']; } catch (Throwable $e) { $live = ['status' => 'fail', 'items' => [['level' => 'fail', 'test' => 'Live-Test', 'msg' => $e->getMessage()]]]; } }
        return ['switched' => true, 'from' => $from, 'to' => $v, 'live' => $live] + $r;
    }

    private static function promote(string $from, string $to, bool $force): array
    {
        self::needChannel($from); self::needChannel($to);
        if (!in_array("$from>$to", ['t>q', 'q>prod'], true)) throw new RuntimeException('Befördern geht nur T → Q und Q → Prod.');
        $v = Weiche::config()['channels'][$from]['version'];
        if (!$v) throw new RuntimeException(strtoupper($from) . ' hat keine Version.');
        return self::assign($to, $v, $force, 'promote', strtoupper($from) . ' → ' . strtoupper($to));
    }

    /** Statische Abnahme einer Version (Syntax, Dateien, Zugangsdaten, neue riskante Aufrufe). */
    private static function audit(string $v): array
    {
        self::needVersion($v);
        require_once __DIR__ . '/Abnahme.php';
        $r = Abnahme::static($v, self::lint(Weiche::root() . "/versions/$v"));
        return ['audit' => $r];
    }

    /** Live-Abnahme des Kanals über HTTP (Startseite, Header, interne Dateien, Health, App-Proben). */
    private static function liveTest(string $ch): array
    {
        self::needChannel($ch);
        require_once __DIR__ . '/Abnahme.php';
        $v = (string)(Weiche::config(true)['channels'][$ch]['version'] ?? '');
        if ($v === '') throw new RuntimeException(strtoupper($ch) . ' hat keine Version.');
        $acc = $ch === 'prod' ? [] : Weiche::access($ch);
        $token = (!empty($acc['token']) && empty($acc['public'])) ? (string)$acc['token'] : null;
        @set_time_limit(120);
        $r = Abnahme::live($ch, self::channelUrl($ch), $token, $v);
        if ($r['status'] === 'fail') self::history(['action' => 'live_failed', 'channel' => $ch, 'to' => $v, 'note' => self::firstFail($r)]);
        return ['live' => $r];
    }

    private static function firstFail(array $r): string
    {
        foreach (($r['items'] ?? []) as $i) if (($i['level'] ?? '') === 'fail') return $i['test'] . ': ' . mb_substr((string)$i['msg'], 0, 120);
        return 'siehe Details';
    }

    private static function rollback(string $ch): array
    {
        self::needChannel($ch);
        foreach (self::historyRead(500) as $h) {
            if (($h['channel'] ?? '') === $ch && in_array($h['action'] ?? '', ['assign', 'promote', 'rollback'], true)) {
                $prev = $h['from'] ?? null;
                if (!$prev || !is_file(Weiche::root() . "/versions/$prev/index.php")) throw new RuntimeException('Keine vorherige Version zum Zurückschalten vorhanden.');
                return self::assign($ch, $prev, true, 'rollback');
            }
        }
        throw new RuntimeException('Für diesen Kanal gibt es noch keinen Verlauf.');
    }

    private static function wasOn(string $ch, string $v): bool
    {
        if ((Weiche::config()['channels'][$ch]['version'] ?? null) === $v) return true;
        foreach (self::historyRead(2000) as $h) if (($h['channel'] ?? '') === $ch && ($h['to'] ?? '') === $v && in_array($h['action'] ?? '', ['assign', 'promote', 'rollback'], true)) return true;
        return false;
    }

    /** Geschützt: aktive Versionen + die letzten zwei Vorgänger je Kanal (Rollback-Ziele). */
    private static function protectedVersions(): array
    {
        $p = [];
        foreach (Weiche::config()['channels'] as $c) if ($c['version']) $p[$c['version']] = true;
        $seen = [];
        foreach (self::historyRead(500) as $h) {
            $ch = $h['channel'] ?? ''; $f = $h['from'] ?? '';
            if ($ch === '' || $f === '' || !in_array($h['action'] ?? '', ['assign', 'promote', 'rollback'], true)) continue;
            $seen[$ch] = $seen[$ch] ?? [];
            if (count($seen[$ch]) < 2 && !in_array($f, $seen[$ch], true)) { $seen[$ch][] = $f; $p[$f] = true; }
        }
        return array_keys($p);
    }

    private static function delete(string $v): array
    {
        self::needVersion($v);
        if (in_array($v, self::protectedVersions(), true)) throw new RuntimeException("$v ist aktiv oder ein Rückfall-Ziel und kann nicht gelöscht werden.");
        $dir = Weiche::root() . "/versions/$v";
        $trash = Weiche::root() . '/versions/.del-' . $v . '-' . bin2hex(random_bytes(3));
        rename($dir, $trash);   // erst weg aus der Liste, dann in Ruhe löschen
        self::rrmdir($trash);
        self::history(['action' => 'delete', 'to' => $v]);
        return ['deleted' => $v];
    }

    private static function preview(string $ch, string $v): array
    {
        self::needChannel($ch); self::needVersion($v);
        $exp = time() + 7200;
        setcookie(Weiche::cookie('pv'), Weiche::sign("$ch|$v|$exp"), ['expires' => $exp, 'path' => '/', 'secure' => Weiche::https(), 'httponly' => true, 'samesite' => 'Lax']);
        $cfg = Weiche::config();
        // Vorschau gilt für diese Domain: Kanal über den Pfad öffnen, wenn er hier nicht der Standard ist
        $here = $cfg['hosts'][self::$ctx['host']] ?? $cfg['default'];
        $url = self::$ctx['dir'] . ($ch === $here ? '' : Weiche::pathPrefix($ch)) . '/';
        if ($ch !== $here && empty($cfg['paths'])) throw new RuntimeException('Vorschau für ' . strtoupper($ch) . ' auf dieser Domain braucht Kanal-Pfade (/_q/, /_t/) – unter „Domains“ einschalten.');
        self::history(['action' => 'preview', 'channel' => $ch, 'to' => $v]);
        return ['url' => $url, 'until' => $exp];
    }

    /** Wartungsmodus je Kanal an/aus, Text, voraussichtliches Ende, Tester-Link. */
    private static function maintenance(array $in): array
    {
        $ch = (string)($in['channel'] ?? '');
        self::needChannel($ch);
        $cfg = json_decode((string)file_get_contents(Weiche::data('channels.json')), true) ?: Weiche::config();
        $old = $cfg['channels'][$ch]['maintenance'] ?? [];
        $old = is_array($old) ? $old : [];
        $on = !empty($in['on']);
        $until = trim((string)($in['until'] ?? ''));
        $ts = $until !== '' ? strtotime($until) : false;     // datetime-local in Wiener Zeit
        if ($until !== '' && $ts === false) throw new RuntimeException('Ungültige Zeitangabe.');
        if ($on && $ts !== false && $ts <= time() && !empty($in['auto_end'])) throw new RuntimeException('Das Ende liegt in der Vergangenheit.');
        $me = self::me();
        $m = [
            'on' => $on,
            'message' => mb_substr(trim((string)($in['message'] ?? '')), 0, 600),
            'until' => $ts !== false ? date('c', $ts) : null,
            'auto_end' => !empty($in['auto_end']) && $ts !== false,
            'pause_cron' => !array_key_exists('pause_cron', $in) || !empty($in['pause_cron']),
            'token' => !empty($in['new_link']) || empty($old['token']) ? bin2hex(random_bytes(12)) : $old['token'],
            'since' => $on ? (!empty($old['on']) && !empty($old['since']) ? $old['since'] : date('c')) : null,
            'by' => $on ? ($me['email'] ?: $me['name']) : '',
        ];
        $cfg['channels'][$ch]['maintenance'] = $m;
        Weiche::writeJson(Weiche::data('channels.json'), $cfg);
        $wasOn = !empty($old['on']);
        if ($on !== $wasOn) self::history(['action' => $on ? 'maintenance_on' : 'maintenance_off', 'channel' => $ch, 'note' => $on ? trim(($m['until'] ? 'bis ' . date('d.m. H:i', $ts) : '') . ($m['message'] ? ' · ' . mb_substr($m['message'], 0, 60) : '')) : '']);
        return [];
    }

    /** T/Q: geschützt (nur Admins + Zugangs-Link) oder öffentlich erreichbar – Suchmaschinen sind dort immer ausgesperrt. */
    private static function access(array $in): array
    {
        $ch = (string)($in['channel'] ?? '');
        self::needChannel($ch);
        if ($ch === 'prod') throw new RuntimeException('Prod ist immer öffentlich.');
        $cfg = json_decode((string)file_get_contents(Weiche::data('channels.json')), true) ?: Weiche::config();
        $old = Weiche::access($ch);
        $a = ['public' => !empty($in['public']), 'token' => !empty($in['new_link']) || empty($old['token']) ? bin2hex(random_bytes(12)) : $old['token']];
        $cfg['channels'][$ch]['access'] = $a;
        Weiche::writeJson(Weiche::data('channels.json'), $cfg);
        if ($a['public'] !== !empty($old['public'])) self::history(['action' => 'access', 'channel' => $ch, 'note' => $a['public'] ? 'öffentlich erreichbar (noindex)' : 'nur Admins + Zugangs-Link']);
        elseif (!empty($in['new_link'])) self::history(['action' => 'access', 'channel' => $ch, 'note' => 'neuer Zugangs-Link']);
        return [];
    }

    private static function saveHosts(array $in): array
    {
        $hosts = [];
        foreach ((array)($in['hosts'] ?? []) as $h => $ch) {
            $h = strtolower(trim((string)$h));
            if ($h === '' || !preg_match('/^[a-z0-9.\-]+$/', $h) || !isset(Weiche::CHANNELS[$ch])) continue;
            $hosts[$h] = $ch;
        }
        $def = (string)($in['default'] ?? 'prod');
        if (!isset(Weiche::CHANNELS[$def])) $def = 'prod';
        $cfg = json_decode((string)file_get_contents(Weiche::data('channels.json')), true) ?: Weiche::config();
        $cfg['hosts'] = $hosts; $cfg['default'] = $def; $cfg['paths'] = !empty($in['paths']);
        Weiche::writeJson(Weiche::data('channels.json'), $cfg);
        self::history(['action' => 'hosts', 'note' => implode(', ', array_map(fn($h, $c) => "{$h} → {$c}", array_keys($hosts), $hosts)) . " · Standard $def"]);
        return [];
    }

    private static function saveSettings(array $in): array
    {
        $c = self::cfg();
        $admins = array_values(array_filter(array_map(fn($e) => strtolower(trim((string)$e)), (array)($in['admins'] ?? [])), fn($e) => filter_var($e, FILTER_VALIDATE_EMAIL)));
        $me = self::me();
        // sich nicht selbst aussperren
        if ($me['via'] === 'sso' && $me['email'] !== '' && !in_array($me['email'], $admins, true)) $admins[] = $me['email'];
        $c['admins'] = array_values(array_unique($admins));
        $c['require_mfa'] = !empty($in['require_mfa']);
        Weiche::writeJson(self::cfgFile(), $c);
        @chmod(self::cfgFile(), 0600);
        self::history(['action' => 'settings', 'note' => 'Admins: ' . implode(', ', $c['admins']) . ' · 2FA nötig: ' . ($c['require_mfa'] ? 'ja' : 'nein')]);
        return [];
    }

    // ═══════════════════════════ Hochladen ═══════════════════════════════════

    private static function maxUpload(): int
    {
        $conv = function (string $v): int { $n = (int)$v; $s = strtolower(substr(trim($v), -1)); return $s === 'g' ? $n << 30 : ($s === 'm' ? $n << 20 : ($s === 'k' ? $n << 10 : $n)); };
        return min($conv((string)ini_get('upload_max_filesize')), $conv((string)ini_get('post_max_size')));
    }

    /**
     * ZIP einer Version (wie geliefert, z. B. snaff_vNNN.zip bzw. brand2social-vNN.zip mit Ordner vNN/) prüfen und nach versions/vNN entpacken.
     * Ausgelassen werden Dinge, die dem Kanal gehören: .env, .sso, storage-Inhalte, Datenbank-Dateien.
     */
    private static function upload(): array
    {
        if (!class_exists('ZipArchive')) throw new RuntimeException('Auf dem Server fehlt die PHP-Erweiterung „zip“.');
        $f = $_FILES['zip'] ?? null;
        if (!$f || ($f['error'] ?? 1) !== UPLOAD_ERR_OK) throw new RuntimeException('Hochladen fehlgeschlagen' . (($f['error'] ?? 0) === UPLOAD_ERR_INI_SIZE ? ' – Datei größer als upload_max_filesize.' : '.'));
        $hash = hash_file('sha256', $f['tmp_name']);
        $expect = strtolower(trim((string)($_POST['sha256'] ?? '')));
        if ($expect !== '' && !hash_equals($expect, $hash)) throw new RuntimeException('Prüfsumme stimmt nicht – Datei nicht verwenden.');
        return self::installZip($f['tmp_name'], $hash, !empty($_POST['to_t']), 'upload', '');
    }

    /** Versions-ZIP prüfen und nach versions/vNN entpacken – fürs Hochladen und fürs Holen von GitHub (ab 1.5.0). */
    private static function installZip(string $file, string $hash, bool $toT, string $action, string $src): array
    {
        if (!class_exists('ZipArchive')) throw new RuntimeException('Auf dem Server fehlt die PHP-Erweiterung „zip“.');
        $zip = new ZipArchive();
        if ($zip->open($file) !== true) throw new RuntimeException('Keine gültige ZIP-Datei.');

        // Namen prüfen, gemeinsamen Ordner (vNN/) erkennen
        $names = [];
        for ($i = 0; $i < $zip->numFiles; $i++) {
            $n = (string)$zip->getNameIndex($i);
            if ($n === '' || str_contains($n, "\0") || str_contains($n, '\\') || $n[0] === '/' || preg_match('#(^|/)\.\.(/|$)#', $n) || preg_match('/^[a-z]:/i', $n)) {
                $zip->close(); throw new RuntimeException('Ungültiger Pfad in der ZIP: ' . $n);
            }
            if (str_starts_with($n, '__MACOSX/') || basename($n) === '.DS_Store') continue;
            $names[$i] = $n;
        }
        $prefix = '';
        $first = explode('/', (string)reset($names))[0] . '/';
        if (count(array_filter($names, fn($n) => str_starts_with($n, $first))) === count($names)) $prefix = $first;
        $A = Weiche::app();
        $boot = $zip->getFromName($prefix . $A['version_file']);
        if ($boot === false || $zip->locateName($prefix . 'index.php') === false) { $zip->close(); throw new RuntimeException('Das ist keine ' . $A['name'] . '-Version (index.php oder ' . $A['version_file'] . ' fehlt).'); }
        if (!preg_match((string)$A['version_regex'], $boot, $m)) { $zip->close(); throw new RuntimeException('Versionsnummer in ' . $A['version_file'] . ' nicht gefunden.'); }
        $v = 'v' . (int)$m[1];
        $dest = Weiche::root() . '/versions/' . $v;
        if (is_dir($dest)) { $zip->close(); throw new RuntimeException("$v ist schon vorhanden. Zum Ersetzen erst löschen (nur wenn nicht aktiv)."); }

        $tmp = Weiche::root() . '/versions/.up-' . bin2hex(random_bytes(4));
        @mkdir($tmp, 0775, true);
        $skipped = 0; $files = 0;
        try {
            foreach ($names as $i => $n) {
                $rel = substr($n, strlen($prefix));
                if ($rel === '' || str_ends_with($rel, '/')) continue;
                if (preg_match((string)$A['zip_skip'], $rel) && !preg_match('#^storage/([^/]+/)?\.(keep|htaccess)$#', $rel)) { $skipped++; continue; }
                if (preg_match('/\.(sqlite|sqlite3|db)$/i', $rel)) { $skipped++; continue; }
                $target = $tmp . '/' . $rel;
                if (!is_dir(dirname($target))) @mkdir(dirname($target), 0775, true);
                $in = $zip->getStream($n);
                if (!$in) throw new RuntimeException('Konnte ' . $rel . ' nicht lesen.');
                $out = fopen($target, 'wb');
                stream_copy_to_stream($in, $out);
                fclose($out); fclose($in);
                $files++;
            }
            $zip->close();
            if (!is_file($tmp . '/index.php')) throw new RuntimeException('Entpacken unvollständig.');
            rename($tmp, $dest);   // erst ganz fertig, dann sichtbar
        } catch (Throwable $e) {
            self::rrmdir($tmp);
            throw $e;
        }
        self::history(['action' => $action, 'to' => $v, 'note' => ($src !== '' ? "$src · " : '') . "$files Dateien, SHA-256 " . substr($hash, 0, 16) . '…' . ($skipped ? ", $skipped kanal-eigene Dateien ausgelassen" : '')]);
        $out = ['version' => $v, 'sha256' => $hash, 'files' => $files, 'skipped' => $skipped];
        try { $out['audit'] = self::audit($v)['audit']; } catch (Throwable $e) { $out['audit'] = ['status' => 'fail', 'items' => [['level' => 'fail', 'test' => 'Abnahme', 'msg' => $e->getMessage()]]]; }
        if ($toT) {
            try { $out['assign'] = self::assign('t', $v, false, 'assign', $action === 'pull' ? 'nach dem Holen' : 'nach dem Hochladen'); }
            catch (Throwable $e) { $out['assign'] = ['switched' => false, 'error' => $e->getMessage()]; }
        }
        return $out;
    }

    // ═══════════════════════════ Von GitHub holen (ab 1.5.0) ═════════════════

    /** Was gibt es neu? Vergleicht die Update-Liste mit dem, was hier liegt. */
    private static function remote(): array
    {
        $m = Updates::manifest();
        $web = $m['web'] ?? null;
        if ($web) {
            $web['have'] = is_dir(Weiche::root() . '/versions/' . $web['version']);
            $nums = array_map(fn($d) => (int)substr(basename($d), 1), glob(Weiche::root() . '/versions/v[0-9]*', GLOB_ONLYDIR) ?: []);
            $web['newer'] = !$web['have'] && (int)preg_replace('/\D/', '', $web['version']) > ($nums ? max($nums) : 0);
        }
        $w = $m['weiche'] ?? null;
        if ($w) $w['newer'] = version_compare($w['version'], Weiche::VERSION, '>');
        return ['remote' => ['web' => $web, 'weiche' => $w, 'built' => $m['built'], 'local' => Weiche::VERSION]];
    }

    /** Neueste App-Version laden, prüfen und wie ein Hochladen einspielen. */
    private static function pull(bool $toT): array
    {
        $web = Updates::manifest()['web'] ?? null;
        if (!$web) throw new RuntimeException('In der Update-Liste ist keine App-Version.');
        if (is_dir(Weiche::root() . '/versions/' . $web['version'])) throw new RuntimeException($web['version'] . ' ist schon vorhanden.');
        $tmp = Updates::download($web);
        try { return self::installZip($tmp, $web['sha256'], $toT, 'pull', 'von GitHub ' . $web['file']); }
        finally { @unlink($tmp); }
    }

    private static function weicheUpdate(): array
    {
        $w = Updates::manifest()['weiche'] ?? null;
        if (!$w) throw new RuntimeException('In der Update-Liste ist keine Weiche.');
        if (!version_compare($w['version'], Weiche::VERSION, '>')) throw new RuntimeException('Weiche ' . Weiche::VERSION . ' ist schon aktuell.');
        $tmp = Updates::download($w);
        try {
            $siteUrl = self::$ctx['origin'] . self::$ctx['dir'];
            $r = Updates::replaceWeiche($tmp, $w['version'], $siteUrl);
        } catch (Throwable $e) {
            self::history(['action' => 'weiche_failed', 'to' => $w['version'], 'note' => $e->getMessage()]);
            throw $e;
        } finally { @unlink($tmp); }
        self::history(['action' => 'weiche_update', 'from' => Weiche::VERSION, 'to' => $w['version'], 'note' => "Sicherung {$r['backup']} · Selbsttest: {$r['selftest']['msg']}"]);
        return ['weiche' => $w['version'], 'from' => Weiche::VERSION] + $r;
    }

    private static function weicheRestore(): array
    {
        $r = Updates::restoreLatest();
        self::history(['action' => 'weiche_restore', 'from' => Weiche::VERSION, 'to' => $r['version']]);
        return $r;
    }

    private static function rrmdir(string $d): void
    {
        if (!is_dir($d)) return;
        $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($d, FilesystemIterator::SKIP_DOTS), RecursiveIteratorIterator::CHILD_FIRST);
        foreach ($it as $f) $f->isDir() && !$f->isLink() ? @rmdir($f->getPathname()) : @unlink($f->getPathname());
        @rmdir($d);
    }

    // ═══════════════════════════ Verlauf ═════════════════════════════════════

    private static function history(array $e): void
    {
        $me = self::$me ?: null;
        $e = ['t' => date('c'), 'user' => $e['user'] ?? ($me ? ($me['email'] ?: $me['name']) : '')] + $e;
        @file_put_contents(Weiche::data('history.jsonl'), json_encode($e, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) . "\n", FILE_APPEND | LOCK_EX);
    }

    /** Neueste zuerst. */
    private static function historyRead(int $max): array
    {
        $f = Weiche::data('history.jsonl');
        if (!is_file($f)) return [];
        $lines = array_slice(file($f, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [], -$max);
        return array_values(array_filter(array_map(fn($l) => json_decode($l, true), array_reverse($lines))));
    }
}
