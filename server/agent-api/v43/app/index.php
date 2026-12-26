<?php
/**
 * Belvin Agent-API – Router (nur Klar-URLs, keine Parameter).
 */
declare(strict_types=1);
define('JUNELS_API_VERSION', '43');

require __DIR__ . '/Api.php';
require __DIR__ . '/Site.php';
require __DIR__ . '/Cms.php';
require __DIR__ . '/Visuals.php';
require __DIR__ . '/Mailer.php';
require __DIR__ . '/Share.php';
require __DIR__ . '/Feedback.php';
require __DIR__ . '/Library.php';

$base = defined('JUNELS_BASE') ? (string)JUNELS_BASE : '';
$uri = (string)parse_url((string)($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH);
$path = ($base !== '' && str_starts_with($uri, $base)) ? substr($uri, strlen($base)) : $uri;
if ($path === '' || $path[0] !== '/') $path = '/' . $path;
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
// Die API liegt unter /api – die bisherigen Adressen ohne /api funktionieren weiter (ältere Apps)
$isApi = $path === '/api' || str_starts_with($path, '/api/');
if ($isApi) $path = substr($path, 4) ?: '/';
$accept = (string)($_SERVER['HTTP_ACCEPT'] ?? '');
$html = str_contains($accept, 'text/html');
// Die Webseite bekommen Browser (text/html) und Suchmaschinen/KI-Suchen, die oft kein „text/html“ schicken – erkannt am
// Namen des Abrufers. Alles andere (die App, Prüfungen wie die Abnahme der Weiche, Skripte) bekommt wie bisher JSON.
if (!$isApi && !$html && !str_contains($accept, 'application/json')) {
    $ua = (string)($_SERVER['HTTP_USER_AGENT'] ?? '');
    $html = (bool)preg_match('/bot\b|bot\/|crawl|spider|slurp|GPT|OpenAI|OAI-|Claude|Anthropic|Perplexity|Google|bing|DuckDuck|Applebot|facebookexternalhit|meta-external|Mistral|Amazonbot|YouBot|cohere|Bytespider|snaff|Mozilla\//i', $ua);
}

Api::headers();
try {
    if ($path === '/_junels/health') {
        require __DIR__ . '/health.php';
        Api::json(Health::check(false, false));
    } elseif (!$isApi && $method === 'GET' && $path === '/robots.txt') {
        Site::robots($base);
    } elseif (!$isApi && $method === 'GET' && $path === '/sitemap.xml') {
        Site::sitemap($base);
    } elseif (!$isApi && $method === 'GET' && ($path === '/llms.txt' || $path === '/llms-full.txt')) {
        Site::llms($base, $path === '/llms-full.txt');
    } elseif (!$isApi && $method === 'GET' && in_array(rtrim($path, '/'), ['/medien', '/media', '/presse', '/press', '/en/media', '/en/press'], true)) {
        Site::media($base, str_starts_with($path, '/en/') || in_array(rtrim($path, '/'), ['/media', '/press'], true) ? 'en' : 'de');
    } elseif (!$isApi && $method === 'GET' && ($lp = Site::legalRoute($path)) !== null) {
        Site::legal($base, $lp[1], $lp[0]);
    } elseif (!$isApi && $path === '/admin/cms' && $method === 'GET') {
        Cms::adminPage($base . $path, $base, isset($_GET['ok']));
    } elseif (!$isApi && $path === '/admin/cms' && $method === 'POST') {
        Cms::save($base . $path, $base);
    } elseif ($path === '/' && $method === 'GET' && $html) {
        // im Browser: Webseite mit allen Funktionen bzw. unter /api die Übersicht der Schnittstelle (Apps bekommen JSON)
        if ($isApi) Site::api($base);
        Site::home($base, 'en');
    } elseif (!$isApi && $method === 'GET' && ($path === '/de' || $path === '/de/')) {
        Site::home($base, 'de');
    } elseif (!$isApi && $method === 'GET' && ($path === '/en' || $path === '/en/')) {
        // bis v42 lag Englisch unter /en – jetzt ist es die Startseite
        header('Location: ' . $base . '/', true, 301);
        exit;
    } elseif (!$isApi && $method === 'GET' && preg_match('#^/img/([a-z0-9_-]+\.(webp|jpg|png|svg|zip))$#', $path, $m)) {
        Site::asset($m[1]);
    } elseif ($path === '/' && $method === 'GET') {
        Api::json(['ok' => true, 'app' => 'junels-api', 'v' => (int)JUNELS_API_VERSION, 'sso' => Api::ssoReady()]);
    } elseif ($path === '/login' && $method === 'GET') {
        Api::loginInfo();
    } elseif (preg_match('#^/login/app/([0-9a-f]{64})$#', $path, $m) && $method === 'GET') {
        Api::loginApp($m[1], $base . $path);
    } elseif ($path === '/token') {
        if ($method !== 'POST') Api::fail(405, 'nur POST');
        Api::token();
    } elseif (preg_match('#^/login/(\d{4,5})$#', $path, $m) && $method === 'GET') {
        Api::login((int)$m[1], $base . $path);
    } elseif (preg_match('#^/s/([0-9a-f]{32})$#', $path, $m) && $method === 'GET') {
        // geteilter Chat: Seite entschlüsselt im Browser (Schlüssel steht hinter # und erreicht den Server nie)
        Share::page($m[1], $base);
    } elseif (preg_match('#^/s/([0-9a-f]{32})/data$#', $path, $m) && $method === 'GET') {
        Share::data($m[1]);
    } elseif (in_array($path, ['/sync', '/whoami', '/logout', '/wipe', '/status', '/stats', '/share', '/feedback', '/library', '/claim'], true)) {
        if ($method !== 'POST') Api::fail(405, 'nur POST');
        Api::post(substr($path, 1));
    } elseif ($path === '/konto' && $method === 'GET') {
        // früher /konto (v3/v4) – jetzt /admin
        header('Location: ' . $base . '/admin', true, 301);
        exit;
    } elseif (preg_match('#^/admin/feedback\.(csv|md)$#', $path, $m) && $method === 'GET') {
        Api::feedbackExport($m[1], $base . $path);
    } elseif ($path === '/admin' && $method === 'GET') {
        Api::account($base . $path);
    } elseif (preg_match('#^/admin/bestaetigen/([0-9a-f]{64})$#', $path, $m)) {
        // Link aus der E-Mail: nur mit SSO-Anmeldung derselben Person; Zurücksetzen erst nach Klick (POST)
        Api::confirmReset($m[1], $base . $path, $method === 'POST');
    } elseif (preg_match('#^/admin/(zuruecksetzen|testmail|feedback-loeschen|abmelden/[0-9a-f]{16}|geraet-entfernen/[0-9a-f]{8,64})$#', $path, $m) && $method === 'POST') {
        Api::accountAction($m[1], $base . '/admin');
    } else {
        Api::fail(404, 'Nicht gefunden');
    }
} catch (Throwable $e) {
    if (class_exists('Weiche')) Weiche::log('[junels-api] ' . $e->getMessage());
    Api::fail(500, 'Interner Fehler');
}
