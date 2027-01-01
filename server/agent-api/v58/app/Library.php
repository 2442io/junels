<?php
declare(strict_types=1);

/**
 * Team-Bibliothek (ab v24): Skills, Plugins und (ab v25) Mini-Apps im Team teilen, mit Fassungsnummer.
 * Wer mit dem SSO dieses Servers angemeldet ist, gehört zum Team: kann Pakete (ZIP im Agent-Skills-/Plugin-Format)
 * veröffentlichen, alle sehen und übernehmen, aber nur eigene wieder entfernen. Es wird nichts ausgeführt.
 */
final class Library
{
    const MAX_ZIP = 2 * 1024 * 1024;     // Base64 des Pakets
    const MAX_PER_USER = 200;

    private static function dir(): string
    {
        $d = Api::storage() . '/library';
        Api::dir($d);
        return $d;
    }

    private static function file(string $id): string { return self::dir() . '/' . $id . '.json'; }

    private static function read(string $id): ?array
    {
        if (!preg_match('/^[0-9a-f]{24}$/', $id)) return null;
        $f = self::file($id);
        if (!is_file($f)) return null;
        $j = json_decode((string)@file_get_contents($f), true);
        return is_array($j) ? $j : null;
    }

    private static function clean(string $s, int $max): string
    {
        $s = trim(preg_replace('/[\x00-\x1F\x7F]+/u', ' ', $s) ?? '');
        return mb_substr($s, 0, $max);
    }

    /** Übersicht ohne Inhalt; mine = eigene markiert. */
    private static function all(string $sub): array
    {
        $out = [];
        foreach (glob(self::dir() . '/*.json') ?: [] as $f) {
            $id = basename($f, '.json');
            $j = self::read($id);
            if ($j === null) continue;
            $out[] = [
                'id' => $id,
                'name' => (string)$j['name'],
                'description' => (string)$j['description'],
                'kind' => (string)$j['kind'],
                'by' => (string)$j['by'],
                't' => (int)$j['t'],
                'bytes' => (int)floor(strlen((string)$j['zip']) * 3 / 4),
                'mine' => hash_equals((string)$j['sub'], $sub),
                'uses' => (int)($j['uses'] ?? 0),
                'version' => (int)($j['version'] ?? 1),
            ];
        }
        usort($out, fn($a, $b) => $b['t'] <=> $a['t']);
        return $out;
    }

    /** POST /library (mit Zugangs-Token): op = list | publish | get | remove */
    public static function api(array $who, array $req): never
    {
        $sub = (string)$who['sub'];
        $op = (string)($req['op'] ?? 'list');
        if ($op === 'list') Api::json(['ok' => true, 'items' => self::all($sub)]);
        if ($op === 'get') {
            $id = (string)($req['id'] ?? '');
            $j = self::read($id);
            if ($j === null) Api::fail(404, 'Dieses Paket gibt es nicht (mehr).');
            $j['uses'] = (int)($j['uses'] ?? 0) + 1;
            @file_put_contents(self::file($id), json_encode($j), LOCK_EX);
            Api::json(['ok' => true, 'name' => $j['name'], 'kind' => $j['kind'], 'zip' => $j['zip'], 'version' => (int)($j['version'] ?? 1)]);
        }
        if ($op === 'remove') {
            $id = (string)($req['id'] ?? '');
            $j = self::read($id);
            if ($j !== null && hash_equals((string)$j['sub'], $sub)) @unlink(self::file($id));
            Api::json(['ok' => true, 'items' => self::all($sub)]);
        }
        if ($op !== 'publish') Api::fail(400, 'Unbekannte Aktion');
        $name = self::clean((string)($req['name'] ?? ''), 80);
        $desc = self::clean((string)($req['description'] ?? ''), 400);
        $kind = in_array($req['kind'] ?? '', ['skill', 'plugin', 'app'], true) ? (string)$req['kind'] : 'skill';
        $zip = (string)($req['zip'] ?? '');
        if ($name === '') Api::fail(400, 'Name fehlt');
        if ($zip === '' || strlen($zip) > self::MAX_ZIP || !preg_match('#^[A-Za-z0-9+/]+={0,2}$#', $zip)) Api::fail(400, 'Paket fehlt oder ist zu groß (max. 1,5 MB)');
        $raw = base64_decode($zip, true);
        if ($raw === false || substr($raw, 0, 2) !== 'PK') Api::fail(400, 'Kein ZIP-Paket');
        $mine = array_filter(self::all($sub), fn($x) => $x['mine']);
        // Gleicher Name von derselben Person: ersetzen (neue Fassung) statt doppelt
        $id = null;
        foreach ($mine as $x) if (mb_strtolower($x['name']) === mb_strtolower($name)) { $id = $x['id']; break; }
        if ($id === null && count($mine) >= self::MAX_PER_USER) Api::fail(409, 'Zu viele geteilte Pakete – bitte erst alte entfernen');
        $id ??= bin2hex(random_bytes(12));
        $by = self::clean((string)($who['name'] ?? '') ?: (string)($who['email'] ?? ''), 80);
        $prev = self::read($id);
        $ver = (int)($prev['version'] ?? 0) + 1;
        $ok = @file_put_contents(self::file($id), json_encode([
            'sub' => $sub, 'by' => $by, 't' => time(), 'name' => $name, 'description' => $desc, 'kind' => $kind, 'zip' => $zip,
            'version' => $ver, 'uses' => (int)($prev['uses'] ?? 0),
        ]), LOCK_EX);
        if ($ok === false) Api::fail(500, 'Speichern fehlgeschlagen');
        Api::json(['ok' => true, 'id' => $id, 'items' => self::all($sub)]);
    }
}
