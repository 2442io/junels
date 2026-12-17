<?php
/**
 * sso-client.php – Anbindung einer Webseite an das SSO.
 *
 * So geht's:
 *   1. Diese Datei in den Webordner der Webseite legen (z. B. neben index.php).
 *   2. Auf jeder Seite, die eine Anmeldung braucht:
 *          require __DIR__ . '/sso-client.php';
 *          $user = Sso::guard();          // ['sub', 'email', 'name', 'app_roles', ...]
 *   3. Seite öffnen, „Mit SSO verbinden“ klicken, im SSO bestätigen. Fertig.
 *
 * Weitere Helfer:
 *   Sso::user()                  angemeldete Person oder null (ohne Weiterleitung)
 *   Sso::loginUrl()              Link „Anmelden“
 *   Sso::logoutUrl()             Link „Abmelden“ – nur auf dieser Webseite
 *   Sso::logoutEverywhereUrl()   Link „Von allen Webseiten abmelden“
 *   Sso::accountUrl()            Link zum Konto-Center
 *   Sso::button()                Trennstrich „oder“ + Knopf „Mit SSO anmelden“ – dort ausgeben, wo er stehen soll,
 *                                z. B. unter dem eigenen Login-Formular:  <?= Sso::button() ?>
 *
 * Diese Datei ist gleichzeitig der Endpunkt für den Rücksprung vom Login, fürs Abmelden und für den
 * Abmelde-Aufruf des SSO. Zugangsdaten liegen nach der Kopplung im Ordner .sso/ daneben (PHP-Dateien,
 * im Browser nicht lesbar). Für automatische Deployments gehen stattdessen die Umgebungsvariablen
 * SSO_URL, SSO_CLIENT_ID, SSO_CLIENT_SECRET.
 *
 * Keine Abhängigkeiten: PHP 8.0+, ext-openssl, ext-json, ext-curl oder allow_url_fopen.
 * Version 1.2.0
 */
declare(strict_types=1);

final class Sso
{
    const SSO_ISSUER = 'https://sso.2442.io';               // wird beim Download aus dem SSO eingetragen
    const SSO_NAME = 'SSO';                 // Name des SSO (APP_NAME), wird beim Download eingetragen
    const VERSION = '1.3.1';
    const LIFETIME = 43200;              // Anmeldung auf dieser Webseite: 12 h, danach unsichtbar erneuert
    const LEEWAY = 60;

    /** Optional: URL dieser Datei, falls sie nicht automatisch ermittelt werden kann. */
    public static ?string $kitUrl = null;
    /** Optional: Ordner für Zugangsdaten (Standard: .sso/ neben dieser Datei). */
    public static ?string $stateDir = null;
    /** Optional: Scopes. offline_access nur, wenn die Webseite selbst APIs mit Tokens aufruft. */
    public static string $scope = 'openid profile email';
    /** Sso::button(): kleines eingebautes CSS ausgeben (false, wenn die Seite selbst gestaltet oder eine strenge CSP hat). */
    public static bool $buttonCss = true;
    /** Sso::button(): Text im Trennstrich. */
    public static string $buttonDivider = 'oder';
    private static bool $buttonCssSent = false;

    private static ?array $cfg = null;
    private static ?array $current = null;

    // ═══════════════════════════ öffentliche Helfer ═══════════════════════════

    /** Angemeldete Person – oder Weiterleitung zum Login (kehrt dann nicht zurück). */
    public static function guard(?string $returnTo = null): array
    {
        if (self::isEndpointRequest()) { self::endpoint(); exit; }
        if (!self::config()) { self::setupPage(); exit; }
        $u = self::user();
        if ($u !== null) return $u;
        if (isset($_COOKIE[self::cookieName() . '_lo'])) { self::loggedOutPage(); exit; }   // bewusst abgemeldet: nicht still neu anmelden
        self::redirect(self::loginUrl($returnTo ?? self::currentPath()));
    }

    /** Angemeldete Person oder null. Leitet nie weiter. */
    public static function user(): ?array
    {
        if (self::$current !== null) return self::$current;
        if (!self::config()) return null;
        $data = self::readCookie(self::cookieName(), 'u');
        if (!$data || ($data['exp'] ?? 0) < time() || self::isRevoked((string) ($data['sid'] ?? ''))) {
            if (isset($_COOKIE[self::cookieName()])) self::clearCookie(self::cookieName());
            return null;
        }
        return self::$current = $data['user'];
    }

    public static function loginUrl(?string $returnTo = null): string
    {
        return self::kitUrl() . '?' . http_build_query(['sso' => 'login', 'to' => self::safePath($returnTo ?? self::currentPath())]);
    }

    /** Abmelden nur hier. Ohne Ziel zeigt die Datei selbst „Abgemeldet“ mit „Wieder anmelden“. */
    public static function logoutUrl(?string $returnTo = null): string
    {
        return self::kitUrl() . '?' . http_build_query(array_filter(['sso' => 'logout', 'to' => $returnTo !== null ? self::safePath($returnTo) : null]));
    }

    public static function logoutEverywhereUrl(): string
    {
        $c = self::config();
        if (!$c) return '/';
        // keine URL als Parameter: Hosting-Firewalls (z. B. easyname) blockieren das; das SSO kennt die Rücksprung-Adresse
        return $c['issuer'] . '/logout?' . http_build_query(['client_id' => $c['client_id'], 'back' => 'kit']);
    }

    public static function accountUrl(): string
    {
        return (self::config()['issuer'] ?? self::issuerHint()) . '/account';
    }

    /**
     * Knopf „Mit SSO anmelden“ mit Trennstrich darüber – erscheint genau dort, wo du ihn ausgibst:
     *
     *     <form …> … dein Login … </form>
     *     <?= Sso::button() ?>
     *
     * $label     Beschriftung (Standard: „Mit <Name des SSO> anmelden“)
     * $returnTo  Pfad nach der Anmeldung auf dieser Webseite (Standard: /)
     * $divider   Trennstrich mit „oder“ darüber anzeigen
     *
     * Gestaltung: Klassen .sso-login, .sso-or, .sso-btn; Farbe über die CSS-Variable --sso-accent.
     * Ist die Webseite noch nicht mit dem SSO gekoppelt, gibt die Funktion nichts aus.
     * Danach ist die Person über Sso::user() bekannt – die eigene Anmeldung der Webseite prüft das zusätzlich.
     */
    public static function button(?string $label = null, ?string $returnTo = null, bool $divider = true): string
    {
        if (!self::config()) return '';
        $name = self::SSO_NAME !== '' ? self::SSO_NAME : 'SSO';
        $label ??= 'Mit ' . $name . ' anmelden';
        $h = static fn(string $s) => htmlspecialchars($s, ENT_QUOTES, 'UTF-8');
        $css = '';
        if (self::$buttonCss && !self::$buttonCssSent) {
            self::$buttonCssSent = true;
            $css = '<style>'
                . ':where(.sso-login){--sso-accent:#1f4fd8;--sso-ink:#fff;--sso-line:#d9d7d0;--sso-muted:#6b6963;margin:16px 0;font:inherit}'
                . ':where(.sso-or){display:flex;align-items:center;gap:12px;margin:0 0 16px;color:var(--sso-muted);font-size:.875em}'
                . ':where(.sso-or)::before,:where(.sso-or)::after{content:"";flex:1;height:1px;background:var(--sso-line)}'
                . ':where(.sso-btn){display:flex;align-items:center;justify-content:center;gap:10px;width:100%;box-sizing:border-box;min-height:48px;padding:12px 18px;'
                . 'border-radius:10px;border:1px solid var(--sso-accent);background:transparent;color:var(--sso-accent);font:inherit;font-weight:600;text-decoration:none;cursor:pointer}'
                . ':where(.sso-btn):hover{background:var(--sso-accent);color:var(--sso-ink)}'
                . ':where(.sso-btn):focus-visible{outline:3px solid color-mix(in srgb,var(--sso-accent) 40%,transparent);outline-offset:2px}'
                . ':where(.sso-btn) svg{flex:none}'
                . '@media(prefers-color-scheme:dark){:where(.sso-login){--sso-accent:#7c9cff;--sso-ink:#0d1430;--sso-line:#3a3934;--sso-muted:#a29f97}}'
                . '</style>';
        }
        $icon = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            . '<circle cx="8" cy="15" r="4"/><path d="M10.85 12.15 19 4"/><path d="m18 5 2 2"/><path d="m15 8 2 2"/></svg>';
        return $css . '<div class="sso-login">'
            . ($divider ? '<div class="sso-or" role="separator"><span>' . $h(self::$buttonDivider) . '</span></div>' : '')
            . '<a class="sso-btn" href="' . $h(self::loginUrl($returnTo ?? self::basePath() . '/')) . '">' . $icon . '<span>' . $h($label) . '</span></a>'
            . '</div>';
    }

    // ═══════════════════════════ Endpunkt (diese Datei direkt aufgerufen) ═════

    private static function isEndpointRequest(): bool
    {
        return isset($_GET['sso']) && realpath((string) ($_SERVER['SCRIPT_FILENAME'] ?? '')) === __FILE__;
    }

    public static function endpoint(): void
    {
        header('Cache-Control: no-store');
        header('X-Content-Type-Options: nosniff');
        header('Referrer-Policy: no-referrer');
        $action = (string) ($_GET['sso'] ?? '');
        try {
            switch ($action) {
                case 'login':       self::startLogin(self::safePath((string) ($_GET['to'] ?? self::basePath() . '/'))); break;
                case 'callback':    self::callback(); break;
                case '':            self::view(); break;
                case 'logout':      self::localLogout(self::safePath((string) ($_GET['to'] ?? ''))); break;
                case 'backchannel': self::backchannel(); break;
                case 'pair':        self::pairStart(); break;
                case 'pairproof':   self::pairProof(); break;
                case 'paired':      self::pairFinish(); break;
                case 'pair_rejected': self::deleteState('pairing'); self::show('rejected'); break;
                default:            http_response_code(404); echo 'Not found';
            }
        } catch (Throwable $e) {
            error_log('[sso-client] ' . $e->getMessage());
            if (!headers_sent() && $action !== 'backchannel' && $action !== 'pairproof') self::show('error');
            http_response_code(500);
            self::page('Anmeldung gerade nicht möglich', '<p>Bitte versuche es in einem Moment noch einmal.</p>' . self::btnHtml('/', 'Zur Startseite'));
        }
    }

    /**
     * Abmelden nur auf dieser Webseite. Damit geschützte Seiten danach nicht sofort unsichtbar wieder
     * anmelden (die SSO-Session besteht ja weiter), merkt sich ein Cookie "abgemeldet" bis zum nächsten Klick auf Anmelden.
     */
    private static function localLogout(string $to): void
    {
        self::clearCookie(self::cookieName());
        setcookie(self::cookieName() . '_lo', '1', ['expires' => 0, 'path' => '/', 'secure' => self::https(), 'httponly' => true, 'samesite' => 'Lax']);
        if ($to !== '' && $to !== '/') self::redirect(self::origin() . $to);
        self::show(isset($_GET['all']) ? 'loggedout_all' : 'loggedout');
    }

    /**
     * Klar-URLs: Aktionen (…?sso=…) leiten am Ende immer auf die Adresse dieser Datei ohne Parameter um.
     * Was dort angezeigt wird, merkt sich ein kurzer Cookie (nur ein Stichwort, nichts Geheimes).
     */
    private static function show(string $view): never
    {
        setcookie(self::cookieName() . '_v', $view, ['expires' => 0, 'path' => '/', 'secure' => self::https(), 'httponly' => true, 'samesite' => 'Lax']);
        self::redirect(self::kitUrl());
    }

    private static function view(): void
    {
        $v = (string) ($_COOKIE[self::cookieName() . '_v'] ?? '');
        if ($v !== '') self::clearCookie(self::cookieName() . '_v');
        $again = self::btnHtml(self::kitUrl() . '?sso=pair', 'Erneut verbinden');
        switch ($v) {
            case 'loggedout':     self::loggedOutPage(false); return;
            case 'loggedout_all': self::loggedOutPage(true); return;
            case 'paired':        self::page('Verbunden', '<p>Diese Webseite ist jetzt mit dem SSO verbunden. Besucher melden sich ab sofort darüber an.</p>' . self::btnHtml(self::home(), 'Zur Webseite')); return;
            case 'pair_failed':   self::page('Kopplung fehlgeschlagen', '<p>Die Zugangsdaten konnten nicht abgeholt werden. Bitte erneut verbinden.</p>' . $again); return;
            case 'pair_expired':  self::page('Kopplung abgelaufen', '<p>Bitte starte die Verbindung noch einmal.</p>' . $again); return;
            case 'rejected':      self::page('Kopplung abgelehnt', '<p>Die Verbindung wurde im SSO abgelehnt. Du kannst es jederzeit erneut versuchen.</p>' . $again); return;
            case 'error':         self::page('Anmeldung gerade nicht möglich', '<p>Bitte versuche es in einem Moment noch einmal.</p>' . self::btnHtml('/', 'Zur Startseite'), 500); return;
        }
        $c = self::config();
        if (!$c) {
            $p = self::readState('pairing');
            if ($p && ($p['t'] ?? 0) >= time() - 1800) { self::pairPage($p); return; }
            self::setupPage();
            return;
        }
        self::page('Mit dem SSO verbunden', '<p>Diese Webseite ist mit <strong>' . htmlspecialchars(preg_replace('#^https?://#', '', $c['issuer'])) . '</strong> verbunden.</p>'
            . self::btnHtml(self::home(), 'Zur Webseite'));
    }

    private static function loggedOutPage(bool $everywhere = false): void
    {
        $host = htmlspecialchars((string) parse_url(self::origin(), PHP_URL_HOST));
        if ($everywhere) {
            self::page('Abgemeldet', '<p>Du bist von allen Webseiten abgemeldet.</p>' . self::btnHtml(self::loginUrl('/'), 'Wieder anmelden')
                . '<p class="small"><a href="/">Zur Startseite</a></p>');
            return;
        }
        self::page('Abgemeldet', '<p>Du bist von <strong>' . $host . '</strong> abgemeldet. Bei anderen Webseiten bleibst du angemeldet.</p>'
            . self::btnHtml(self::loginUrl('/'), 'Wieder anmelden')
            . '<p class="small"><a href="' . htmlspecialchars(self::logoutEverywhereUrl(), ENT_QUOTES) . '">Von allen Webseiten abmelden</a> · <a href="/">Zur Startseite</a></p>');
    }

    private static function startLogin(string $to): void
    {
        if (isset($_COOKIE[self::cookieName() . '_lo'])) self::clearCookie(self::cookieName() . '_lo');
        $c = self::config();
        if (!$c) { self::setupPage(); return; }
        $state = self::b64u(random_bytes(24));
        $nonce = self::b64u(random_bytes(24));
        $verifier = self::b64u(random_bytes(48));
        self::writeCookie(self::cookieName() . '_f', ['s' => $state, 'n' => $nonce, 'v' => $verifier, 'to' => $to], 'f', 900);
        self::redirect($c['issuer'] . '/authorize?' . http_build_query([
            'response_type' => 'code', 'client_id' => $c['client_id'],   // redirect_uri: die registrierte (keine URL als Parameter)
            'scope' => self::$scope, 'state' => $state, 'nonce' => $nonce,
            'code_challenge' => self::b64u(hash('sha256', $verifier, true)), 'code_challenge_method' => 'S256',
        ], '', '&', PHP_QUERY_RFC3986));
    }

    private static function callback(): void
    {
        $c = self::config();
        if (!$c) { self::setupPage(); return; }
        $flow = self::readCookie(self::cookieName() . '_f', 'f');
        self::clearCookie(self::cookieName() . '_f');
        $to = $flow['to'] ?? self::basePath() . '/';

        if (isset($_GET['error'])) {
            // abgebrochen oder kein Zugang: zurück zur Webseite, ohne Fehlerjargon
            self::redirect(self::origin() . ($to === '/' ? '/' : $to));
        }
        $state = (string) ($_GET['state'] ?? '');
        $code = (string) ($_GET['code'] ?? '');
        if (!$flow || $code === '' || !hash_equals((string) $flow['s'], $state)) {
            // abgelaufen / anderer Tab: einfach neu starten
            self::startLogin($to);
            return;
        }

        [$status, $tok] = self::post($c['issuer'] . '/token', [
            'grant_type' => 'authorization_code', 'code' => $code, 'code_verifier' => $flow['v'],
        ], ['Authorization: Basic ' . base64_encode(rawurlencode($c['client_id']) . ':' . rawurlencode($c['client_secret']))]);

        if ($status === 401 && ($tok['error'] ?? '') === 'invalid_client') {
            // Kopplung im SSO zurückgesetzt → neu koppeln
            self::deleteState('config');
            self::$cfg = null;
            self::setupPage();
            return;
        }
        if ($status !== 200 || empty($tok['id_token'])) throw new RuntimeException('token request failed: HTTP ' . $status . ' ' . ($tok['error'] ?? ''));

        $claims = self::verifyJwt((string) $tok['id_token']);
        $now = time();
        if (($claims['aud'] ?? null) !== $c['client_id'] && !(is_array($claims['aud'] ?? null) && in_array($c['client_id'], $claims['aud'], true))) throw new RuntimeException('aud');
        if (isset($claims['azp']) && $claims['azp'] !== $c['client_id']) throw new RuntimeException('azp');
        if (($claims['exp'] ?? 0) < $now - self::LEEWAY || ($claims['iat'] ?? 0) > $now + self::LEEWAY) throw new RuntimeException('exp/iat');
        if (!isset($claims['nonce']) || !hash_equals((string) $flow['n'], (string) $claims['nonce'])) throw new RuntimeException('nonce');
        if (isset($claims['at_hash']) && !hash_equals(self::b64u(substr(hash('sha256', (string) $tok['access_token'], true), 0, 16)), (string) $claims['at_hash'])) throw new RuntimeException('at_hash');

        $user = array_intersect_key($claims, array_flip(['sub', 'email', 'email_verified', 'name', 'locale', 'app_roles', 'amr', 'auth_time']));
        $user['app_roles'] = $user['app_roles'] ?? [];
        self::writeCookie(self::cookieName(), ['user' => $user, 'sid' => (string) ($claims['sid'] ?? ''), 'exp' => $now + self::LIFETIME], 'u', 0);
        self::redirect(self::origin() . $to);
    }

    /** OIDC Back-Channel-Logout: das SSO meldet "diese Session ist beendet". */
    private static function backchannel(): void
    {
        $c = self::config();
        if (!$c || ($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') { http_response_code(400); return; }
        try {
            $claims = self::verifyJwt((string) ($_POST['logout_token'] ?? ''));
            $now = time();
            if (($claims['aud'] ?? null) !== $c['client_id']) throw new RuntimeException('aud');
            if (($claims['iat'] ?? 0) < $now - 300 || ($claims['exp'] ?? 0) < $now - self::LEEWAY) throw new RuntimeException('time');
            if (!isset($claims['events']['http://schemas.openid.net/event/backchannel-logout']) || isset($claims['nonce'])) throw new RuntimeException('events');
            if (empty($claims['sid'])) throw new RuntimeException('sid');
            self::revoke((string) $claims['sid']);
            http_response_code(200);
        } catch (Throwable $e) {
            error_log('[sso-client] backchannel: ' . $e->getMessage());
            http_response_code(400);
        }
    }

    // ═══════════════════════════ Kopplung ═════════════════════════════════════

    private static function setupPage(): void
    {
        $issuer = self::issuerHint();
        if ($issuer === '') {
            self::page('SSO nicht eingerichtet', '<p>Diese Datei kennt die Adresse des SSO nicht. Lade <code>sso-client.php</code> direkt aus der SSO-Verwaltung herunter.</p>', 503);
            return;
        }
        if (!self::ensureStateDir()) {
            self::page('Ordner nicht beschreibbar', '<p>Lege neben <code>' . htmlspecialchars(basename(__FILE__)) . '</code> einen Ordner <code>.sso</code> an und mache ihn für PHP beschreibbar. Danach diese Seite neu laden.</p>', 503);
            return;
        }
        self::page('Noch nicht mit dem SSO verbunden',
            '<p>Diese Webseite ist noch nicht mit <strong>' . htmlspecialchars(preg_replace('#^https?://#', '', $issuer)) . '</strong> verbunden. '
            . 'Das dauert einen Klick – ein Admin des SSO bestätigt die Verbindung.</p>'
            . self::btnHtml(self::kitUrl() . '?sso=pair', 'Mit SSO verbinden'), 503);
    }

    private static function pairStart(): void
    {
        if (self::config()) { self::redirect(self::home()); }
        $issuer = self::issuerHint();
        if ($issuer === '' || !self::ensureStateDir()) { self::setupPage(); return; }
        $secret = self::b64u(random_bytes(32));
        $ph = self::b64u(hash('sha256', $secret, true));
        self::writeState('pairing', ['secret' => $secret, 'ph' => $ph, 'issuer' => $issuer, 't' => time()]);
        self::redirect(self::kitUrl());
    }

    /** Prüfcode anzeigen; „Weiter zum SSO“ schickt die Daten per POST (nichts davon steht in einer Adresse). */
    private static function pairPage(array $p): void
    {
        $code = str_pad((string) (hexdec(substr(hash('sha256', $p['ph']), 0, 8)) % 10000), 4, '0', STR_PAD_LEFT);
        // Adresse dieser Datei als Hex: Hosting-Firewalls (easyname) blocken URLs als Parameter, auch Base64-kodiert
        self::page('Mit SSO verbinden',
            '<p>Prüfcode für diese Verbindung:</p><p class="code">' . $code . '</p>'
            . '<p>Im SSO muss genau dieser Code angezeigt werden. Melde dich dort als Admin an und bestätige.</p>'
            . '<form method="post" action="' . htmlspecialchars($p['issuer'] . '/connect', ENT_QUOTES) . '">'
            . '<input type="hidden" name="h" value="' . bin2hex(self::kitUrl()) . '">'
            . '<input type="hidden" name="ph" value="' . htmlspecialchars($p['ph'], ENT_QUOTES) . '">'
            . '<p><button class="btn" type="submit">Weiter zum SSO</button></p></form>');
    }

    /** Das SSO fragt direkt nach: Läuft hier wirklich eine Kopplung mit diesem Prüfwert? (öffentlich, kein Geheimnis) */
    private static function pairProof(): void
    {
        $p = self::readState('pairing');
        header('Content-Type: application/json');
        if (!$p || ($p['t'] ?? 0) < time() - 1800) { http_response_code(404); echo '{}'; return; }
        echo json_encode(['ph' => $p['ph']]);
    }

    private static function pairFinish(): void
    {
        $p = self::readState('pairing');
        if (!$p || ($p['t'] ?? 0) < time() - 1800) self::show('pair_expired');
        [$status, $r] = self::post($p['issuer'] . '/connect/collect', [
            'id' => (string) ($_GET['p'] ?? ''), 'secret' => $p['secret'], 'x' => (string) ($_GET['x'] ?? ''),
        ]);
        if ($status !== 200 || empty($r['client_id']) || empty($r['client_secret']) || ($r['issuer'] ?? '') !== $p['issuer']) {
            self::show('pair_failed');
        }
        self::writeState('config', ['issuer' => $r['issuer'], 'client_id' => $r['client_id'], 'client_secret' => $r['client_secret'], 'paired_at' => time()]);
        self::deleteState('pairing');
        self::$cfg = null;
        self::show('paired');
    }

    // ═══════════════════════════ Konfiguration & Zustand ══════════════════════

    private static function config(): ?array
    {
        if (self::$cfg !== null) return self::$cfg ?: null;
        $env = static fn(string $k) => (string) (getenv($k) ?: ($_ENV[$k] ?? $_SERVER[$k] ?? ''));
        if ($env('SSO_CLIENT_ID') !== '' && $env('SSO_CLIENT_SECRET') !== '' && $env('SSO_URL') !== '') {
            self::$cfg = ['issuer' => rtrim($env('SSO_URL'), '/'), 'client_id' => $env('SSO_CLIENT_ID'), 'client_secret' => $env('SSO_CLIENT_SECRET')];
        } else {
            $c = self::readState('config');
            self::$cfg = (is_array($c) && !empty($c['client_id']) && !empty($c['client_secret'])) ? $c : [];
        }
        return self::$cfg ?: null;
    }

    private static function issuerHint(): string
    {
        $env = (string) (getenv('SSO_URL') ?: '');
        return rtrim($env !== '' ? $env : self::SSO_ISSUER, '/');
    }

    private static function stateDir(): string { return self::$stateDir ?? (__DIR__ . '/.sso'); }

    private static function ensureStateDir(): bool
    {
        $d = self::stateDir();
        if (!is_dir($d) && !@mkdir($d, 0700, true)) return false;
        if (!is_file($d . '/.htaccess')) @file_put_contents($d . '/.htaccess', "<IfModule mod_authz_core.c>\n    Require all denied\n</IfModule>\n<IfModule !mod_authz_core.c>\n    Order deny,allow\n    Deny from all\n</IfModule>\n");
        if (!is_file($d . '/index.php')) @file_put_contents($d . '/index.php', "<?php http_response_code(404);\n");
        return is_writable($d);
    }

    private static function readState(string $name): ?array
    {
        $f = self::stateDir() . '/' . $name . '.php';
        if (!is_file($f)) return null;
        $v = include $f;
        return is_array($v) ? $v : null;
    }

    private static function writeState(string $name, array $data): void
    {
        if (!self::ensureStateDir()) throw new RuntimeException('state dir not writable');
        $f = self::stateDir() . '/' . $name . '.php';
        $tmp = self::stateDir() . '/.' . bin2hex(random_bytes(6)) . '.tmp.php';   // endet auf .php: nie als Text auslieferbar
        file_put_contents($tmp, "<?php\n// sso-client – nicht bearbeiten, nicht weitergeben\nreturn " . var_export($data, true) . ";\n", LOCK_EX);
        @chmod($tmp, 0600);
        rename($tmp, $f);
        if (function_exists('opcache_invalidate')) @opcache_invalidate($f, true);
    }

    private static function deleteState(string $name): void
    {
        $f = self::stateDir() . '/' . $name . '.php';
        if (is_file($f)) { @unlink($f); if (function_exists('opcache_invalidate')) @opcache_invalidate($f, true); }
    }

    private static function revoke(string $sid): void
    {
        $f = self::stateDir() . '/revoked.lock';
        $h = fopen($f, 'c');
        flock($h, LOCK_EX);
        $list = self::readState('revoked') ?? [];
        $cut = time() - self::LIFETIME - 3600;
        $list = array_filter($list, static fn($t) => $t > $cut);
        $list[hash('sha256', $sid)] = time();
        self::writeState('revoked', $list);
        flock($h, LOCK_UN);
        fclose($h);
    }

    private static function isRevoked(string $sid): bool
    {
        if ($sid === '') return false;
        $list = self::readState('revoked');
        return $list !== null && isset($list[hash('sha256', $sid)]);
    }

    // ═══════════════════════════ Cookies (verschlüsselt, AES-256-GCM) ═════════

    private static function https(): bool
    {
        // auch hinter Proxys/Load-Balancern (easyname & Co. setzen nicht immer HTTPS)
        return (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off')
            || strtolower((string) ($_SERVER['REQUEST_SCHEME'] ?? '')) === 'https'
            || str_contains(strtolower((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')), 'https')
            || strtolower((string) ($_SERVER['HTTP_X_FORWARDED_SSL'] ?? '')) === 'on'
            || (string) ($_SERVER['HTTP_X_FORWARDED_PORT'] ?? '') === '443'
            || str_contains((string) ($_SERVER['HTTP_CF_VISITOR'] ?? ''), 'https')
            || (string) ($_SERVER['SERVER_PORT'] ?? '') === '443'
            || (self::SSO_ISSUER !== '' && str_starts_with(self::SSO_ISSUER, 'https://') && !in_array(strtok((string) ($_SERVER['HTTP_HOST'] ?? ''), ':'), ['localhost', '127.0.0.1'], true));
    }

    /**
     * Eigener Cookie-Name je Installation: Liegen mehrere Seiten unter einer Domain in Unterordnern
     * (z. B. t24.2442.io/rtb/v5/ und /rtb/v6/), überschreiben sie sich sonst gegenseitig die Anmeldung.
     * Eine Seite direkt im Domain-Stamm behält den bisherigen Namen (keine erneute Anmeldung nach dem Update).
     */
    private static function cookieName(): string
    {
        $base = self::https() ? '__Host-sso' : 'sso_app';
        $dir = self::basePath();
        return $dir === '' ? $base : $base . '-' . substr(hash('sha256', $dir), 0, 10);
    }

    /** Ordner, in dem sso-client.php liegt, z. B. "/rtb/v6" – leer im Domain-Stamm. */
    private static function basePath(): string
    {
        $path = (string) parse_url(self::kitUrl(), PHP_URL_PATH);
        return rtrim(str_replace('\\', '/', dirname($path)), '/.');
    }

    /** Startseite dieser Installation (nicht der Domain): https://t24.2442.io/rtb/v6/ */
    private static function home(): string { return self::origin() . self::basePath() . '/'; }

    private static function cookieKey(string $purpose): string
    {
        $c = self::config();
        $secret = $c['client_secret'] ?? (self::readState('pairing')['secret'] ?? '');
        return hash_hmac('sha256', 'sso-client-cookie:' . $purpose, (string) $secret, true);
    }

    private static function writeCookie(string $name, array $data, string $purpose, int $ttl): void
    {
        $iv = random_bytes(12);
        $ct = openssl_encrypt(json_encode($data), 'aes-256-gcm', self::cookieKey($purpose), OPENSSL_RAW_DATA, $iv, $tag, $name);
        $value = self::b64u($iv . $tag . $ct);
        setcookie($name, $value, ['expires' => $ttl > 0 ? time() + $ttl : 0, 'path' => '/', 'secure' => self::https(), 'httponly' => true, 'samesite' => 'Lax']);
        $_COOKIE[$name] = $value;
    }

    private static function readCookie(string $name, string $purpose): ?array
    {
        $raw = self::b64uDecode((string) ($_COOKIE[$name] ?? ''));
        if (strlen($raw) < 29) return null;
        $pt = openssl_decrypt(substr($raw, 28), 'aes-256-gcm', self::cookieKey($purpose), OPENSSL_RAW_DATA, substr($raw, 0, 12), substr($raw, 12, 16), $name);
        if ($pt === false) return null;
        $d = json_decode($pt, true);
        return is_array($d) ? $d : null;
    }

    private static function clearCookie(string $name): void
    {
        setcookie($name, '', ['expires' => time() - 3600, 'path' => '/', 'secure' => self::https(), 'httponly' => true, 'samesite' => 'Lax']);
        unset($_COOKIE[$name]);
    }

    // ═══════════════════════════ JWT (nur RS256, Schlüssel vom SSO) ═══════════

    private static function verifyJwt(string $jwt): array
    {
        $c = self::config();
        $parts = explode('.', $jwt);
        if (count($parts) !== 3) throw new RuntimeException('jwt format');
        $h = json_decode(self::b64uDecode($parts[0]), true);
        $claims = json_decode(self::b64uDecode($parts[1]), true);
        if (!is_array($h) || !is_array($claims) || ($h['alg'] ?? '') !== 'RS256' || empty($h['kid'])) throw new RuntimeException('jwt header');
        $pem = self::publicKey((string) $h['kid']);
        if (openssl_verify($parts[0] . '.' . $parts[1], self::b64uDecode($parts[2]), $pem, OPENSSL_ALGO_SHA256) !== 1) throw new RuntimeException('jwt signature');
        if (($claims['iss'] ?? '') !== $c['issuer']) throw new RuntimeException('iss');
        return $claims;
    }

    private static function publicKey(string $kid): string
    {
        $jwks = self::readState('jwks');
        $stale = !$jwks || ($jwks['t'] ?? 0) < time() - 3600;
        $unknownKid = $jwks && !isset($jwks['keys'][$kid]) && ($jwks['t'] ?? 0) < time() - 60;   // höchstens 1× pro Minute neu laden
        if ($stale || $unknownKid) {
            [$status, $r] = self::get(self::config()['issuer'] . '/jwks');
            if ($status !== 200 || empty($r['keys'])) throw new RuntimeException('jwks');
            $keys = [];
            foreach ($r['keys'] as $k) {
                if (($k['kty'] ?? '') === 'RSA' && !empty($k['kid']) && !empty($k['n']) && !empty($k['e'])) $keys[$k['kid']] = self::jwkToPem($k['n'], $k['e']);
            }
            $jwks = ['t' => time(), 'keys' => $keys];
            self::writeState('jwks', $jwks);
        }
        if (!isset($jwks['keys'][$kid])) throw new RuntimeException('unknown kid');
        return $jwks['keys'][$kid];
    }

    private static function jwkToPem(string $n, string $e): string
    {
        $len = static function (int $l): string {
            if ($l < 128) return chr($l);
            $b = ltrim(pack('N', $l), "\0");
            return chr(0x80 | strlen($b)) . $b;
        };
        $int = static function (string $bin) use ($len): string {
            if (ord($bin[0]) > 0x7f) $bin = "\0" . $bin;
            return "\x02" . $len(strlen($bin)) . $bin;
        };
        $rsa = $int(self::b64uDecode($n)) . $int(self::b64uDecode($e));
        $rsa = "\x30" . $len(strlen($rsa)) . $rsa;
        $bitString = "\x03" . $len(strlen($rsa) + 1) . "\0" . $rsa;
        $algo = "\x30\x0d\x06\x09\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01\x05\x00";
        $der = "\x30" . $len(strlen($algo . $bitString)) . $algo . $bitString;
        return "-----BEGIN PUBLIC KEY-----\n" . chunk_split(base64_encode($der), 64, "\n") . "-----END PUBLIC KEY-----\n";
    }

    // ═══════════════════════════ HTTP ═════════════════════════════════════════

    private static function post(string $url, array $form, array $headers = []): array
    {
        return self::http('POST', $url, array_merge(['Content-Type: application/x-www-form-urlencoded', 'Accept: application/json'], $headers), http_build_query($form));
    }

    private static function get(string $url): array { return self::http('GET', $url, ['Accept: application/json'], null); }

    private static function http(string $method, string $url, array $headers, ?string $body): array
    {
        if (!preg_match('#^https://#i', $url) && !preg_match('#^http://(localhost|127\.0\.0\.1)[:/]#i', $url)) throw new RuntimeException('insecure url');
        if (function_exists('curl_init')) {
            $ch = curl_init($url);
            curl_setopt_array($ch, [CURLOPT_CUSTOMREQUEST => $method, CURLOPT_HTTPHEADER => $headers, CURLOPT_RETURNTRANSFER => true,
                CURLOPT_FOLLOWLOCATION => false, CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 10, CURLOPT_USERAGENT => 'sso-client/' . self::VERSION]);
            if ($body !== null) curl_setopt($ch, CURLOPT_POSTFIELDS, $body);
            // Zuerst IPv4: Viele Hoster lassen einen Server nicht die eigene IPv6-Adresse erreichen
            // (AAAA-Eintrag auf denselben Server). Bei Verbindungsfehler noch einmal automatisch (IPv6).
            if (defined('CURLOPT_IPRESOLVE')) curl_setopt($ch, CURLOPT_IPRESOLVE, CURL_IPRESOLVE_V4);
            $res = curl_exec($ch);
            if ($res === false && in_array(curl_errno($ch), [6, 7, 28], true) && (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE) === 0) {
                if (defined('CURLOPT_IPRESOLVE')) curl_setopt($ch, CURLOPT_IPRESOLVE, CURL_IPRESOLVE_WHATEVER);
                $res = curl_exec($ch);
            }
            $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            if ($res === false) throw new RuntimeException('http request failed: ' . curl_error($ch));
        } else {
            $ctx = stream_context_create(['http' => ['method' => $method, 'header' => implode("\r\n", $headers), 'content' => (string) $body,
                'timeout' => 10, 'ignore_errors' => true, 'follow_location' => 0]]);
            $res = @file_get_contents($url, false, $ctx);
            $status = isset($http_response_header[0]) && preg_match('#\s(\d{3})\s#', $http_response_header[0], $m) ? (int) $m[1] : 0;
            if ($res === false) throw new RuntimeException('http request failed');
        }
        $json = json_decode((string) $res, true);
        return [$status, is_array($json) ? $json : []];
    }

    // ═══════════════════════════ kleine Helfer ════════════════════════════════

    private static function origin(): string
    {
        $host = (string) ($_SERVER['HTTP_HOST'] ?? 'localhost');
        if (!preg_match('/^[A-Za-z0-9.\-]+(:\d+)?$/', $host)) $host = 'localhost';
        return (self::https() ? 'https' : 'http') . '://' . strtolower($host);
    }

    private static function kitUrl(): string
    {
        if (self::$kitUrl) return self::$kitUrl;
        $script = (string) ($_SERVER['SCRIPT_FILENAME'] ?? '');
        if (realpath($script) === __FILE__) return self::origin() . (string) $_SERVER['SCRIPT_NAME'];
        $docroot = realpath((string) ($_SERVER['DOCUMENT_ROOT'] ?? ''));
        if ($docroot && str_starts_with(__FILE__, $docroot . DIRECTORY_SEPARATOR)) {
            return self::origin() . str_replace(DIRECTORY_SEPARATOR, '/', substr(__FILE__, strlen($docroot)));
        }
        // gleiche Ebene wie das aufrufende Script
        return self::origin() . rtrim(str_replace('\\', '/', dirname((string) ($_SERVER['SCRIPT_NAME'] ?? '/'))), '/') . '/' . basename(__FILE__);
    }


    private static function currentPath(): string { return self::safePath((string) ($_SERVER['REQUEST_URI'] ?? '/')); }

    private static function safePath(string $p): string
    {
        if ($p === '' || $p[0] !== '/' || str_starts_with($p, '//') || str_contains($p, '\\') || preg_match('/[\r\n]/', $p)) return self::basePath() . '/';
        return $p;
    }

    private static function redirect(string $url): never
    {
        header('Location: ' . $url, true, 302);
        exit;
    }

    private static function b64u(string $bin): string { return rtrim(strtr(base64_encode($bin), '+/', '-_'), '='); }

    private static function b64uDecode(string $s): string
    {
        $r = base64_decode(strtr($s, '-_', '+/') . str_repeat('=', (4 - strlen($s) % 4) % 4), true);
        return $r === false ? '' : $r;
    }

    private static function btnHtml(string $href, string $label): string
    {
        return '<p><a class="btn" href="' . htmlspecialchars($href, ENT_QUOTES) . '">' . htmlspecialchars($label) . '</a></p>';
    }

    private static function page(string $title, string $body, int $status = 200): void
    {
        if (!headers_sent()) {
            http_response_code($status);
            header('Content-Type: text/html; charset=utf-8');
            header("Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'");
        }
        echo '<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">'
            . '<title>' . htmlspecialchars($title) . '</title><style>'
            . 'body{margin:0;min-height:100vh;display:grid;place-items:center;background:#f6f5f2;color:#1c1c1a;font:16px/1.5 -apple-system,Segoe UI,Roboto,Arial,sans-serif}'
            . 'main{max-width:420px;margin:16px;background:#fff;border:1px solid #e3e1db;border-radius:12px;padding:28px}'
            . 'h1{font-size:22px;margin:0 0 8px}.btn{display:block;width:100%;box-sizing:border-box;border:0;cursor:pointer;font:inherit;text-align:center;background:#1f4fd8;color:#fff;text-decoration:none;font-weight:600;padding:13px;border-radius:10px}'
            . '.small{font-size:14px;text-align:center}.small a{color:inherit}.code{font:700 40px/1 ui-monospace,Menlo,monospace;letter-spacing:.12em;text-align:center;margin:8px 0}code{background:#eef;padding:1px 4px;border-radius:4px}'
            . '@media(prefers-color-scheme:dark){body{background:#141413;color:#eee}main{background:#1e1e1c;border-color:#34332f}code{background:#223}}'
            . '</style></head><body><main><h1>' . htmlspecialchars($title) . '</h1>' . $body . '</main></body></html>';
    }
}

// Direkt aufgerufen (Rücksprung, Abmelden, Kopplung): Endpunkt bedienen.
if (realpath((string) ($_SERVER['SCRIPT_FILENAME'] ?? '')) === __FILE__ && PHP_SAPI !== 'cli') {
    Sso::endpoint();
}
