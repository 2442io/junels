<?php
declare(strict_types=1);

/**
 * Updates aus /control holen (ab Weiche 1.5.0): neue App-Versionen und die Weiche selbst.
 *
 * Woher: eine feste Manifest-Adresse im App-Profil ('updates' => 'https://…/updates.json'), nie eine frei
 * eingegebene URL. Das Manifest nennt je Paket Version, Adresse und SHA-256. Geladen wird nur über https,
 * nur von github.com bzw. dessen Download-Servern, nur aus demselben Ordner wie das Manifest – und jede Datei
 * muss zur Prüfsumme passen, sonst wird sie verworfen.
 *
 * Die Weiche ersetzt sich nur mit Sicherung (data/weiche-alt-*) und Selbsttest; schlägt der fehl, springt sie
 * sofort zurück. Notfalls per FTP: weiche/ löschen und den neuesten Ordner data/weiche-alt-* in weiche/ umbenennen.
 */
final class Updates
{
    /** Hosts, von denen geladen werden darf (Release-Dateien leiten auf die Download-Server um). */
    private const HOSTS = ['github.com', 'objects.githubusercontent.com', 'release-assets.githubusercontent.com'];
    private const MAX_BYTES = 200 << 20;
    private const KEEP_BACKUPS = 3;

    /** Manifest-Adresse aus dem App-Profil (data/app.php), sonst aus weiche/app.<name>.php – z. B. nach dem Ersetzen von weiche/. */
    public static function manifestUrl(): ?string
    {
        $A = Weiche::app();
        $u = $A['updates'] ?? null;
        if (preg_match('/^[a-z0-9_\-]+$/', (string)$A['name']) && is_file($f = __DIR__ . '/app.' . $A['name'] . '.php')) {
            $c = include $f;
            if (!$u) $u = is_array($c) ? ($c['updates'] ?? null) : null;
            // Quelle umgezogen: data/app.php bleibt beim Weiche-Update unangetastet, darum hier umlenken (ab 1.5.2)
            if (is_string($u) && is_array($c) && isset($c['updates_moved'][$u])) $u = $c['updates_moved'][$u];
        }
        return is_string($u) && self::allowed($u) ? $u : null;
    }

    private static function allowed(string $url): bool
    {
        $p = parse_url($url);
        return ($p['scheme'] ?? '') === 'https' && in_array(strtolower((string)($p['host'] ?? '')), self::HOSTS, true) && empty($p['user']) && empty($p['port']);
    }

    /**
     * GET mit Umleitungen von Hand (jede Station muss erlaubt sein). Mit $file wird in die Datei geschrieben.
     * @return array{status:int,body:string}
     */
    private static function get(string $url, ?string $file = null, int $max = self::MAX_BYTES): array
    {
        if (!function_exists('curl_init')) throw new RuntimeException('Auf dem Server fehlt die PHP-Erweiterung „curl“ – Updates nur per Hochladen.');
        for ($hop = 0; $hop < 6; $hop++) {
            if (!self::allowed($url)) throw new RuntimeException('Adresse nicht erlaubt: ' . (parse_url($url, PHP_URL_HOST) ?: $url));
            $fh = $file ? fopen($file, 'wb') : null;
            $loc = null;
            $ch = curl_init($url);
            curl_setopt_array($ch, [
                CURLOPT_FOLLOWLOCATION => false, CURLOPT_TIMEOUT => 180, CURLOPT_CONNECTTIMEOUT => 10,
                CURLOPT_USERAGENT => 'Weiche/' . Weiche::VERSION, CURLOPT_PROTOCOLS => CURLPROTO_HTTPS,
                CURLOPT_SSL_VERIFYPEER => true, CURLOPT_SSL_VERIFYHOST => 2, CURLOPT_NOPROGRESS => false,
                CURLOPT_PROGRESSFUNCTION => fn($c, $dlTotal, $dl) => $dl > $max ? 1 : 0,
                CURLOPT_HEADERFUNCTION => function ($c, $line) use (&$loc) {
                    if (stripos($line, 'location:') === 0) $loc = trim(substr($line, 9));
                    return strlen($line);
                },
            ]);
            if ($fh) curl_setopt($ch, CURLOPT_FILE, $fh); else curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
            $body = curl_exec($ch);
            $status = (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            $err = $body === false ? curl_error($ch) : '';
            curl_close($ch);
            if ($fh) fclose($fh);
            if ($err !== '') throw new RuntimeException('GitHub nicht erreichbar: ' . $err);
            if ($status >= 300 && $status < 400 && $loc) {
                $url = str_starts_with($loc, '/') ? 'https://' . parse_url($url, PHP_URL_HOST) . $loc : $loc;
                continue;
            }
            if ($status !== 200) throw new RuntimeException("GitHub antwortet mit HTTP $status.");
            return ['status' => $status, 'body' => $fh ? '' : (string)$body];
        }
        throw new RuntimeException('Zu viele Umleitungen.');
    }

    /** Manifest laden und prüfen. Pakete: 'web' (App-Version), 'weiche'. */
    public static function manifest(): array
    {
        $url = self::manifestUrl();
        if (!$url) throw new RuntimeException('Für diese App ist keine Update-Quelle eingetragen (App-Profil: updates).');
        $m = json_decode(self::get($url, null, 1 << 20)['body'], true);
        if (!is_array($m)) throw new RuntimeException('Update-Liste unlesbar.');
        $base = substr($url, 0, strrpos($url, '/') + 1);
        $out = ['url' => $url, 'built' => (string)($m['built'] ?? '')];
        foreach (['web', 'weiche'] as $k) {
            $p = $m[$k] ?? null;
            if (!is_array($p)) continue;
            $u = (string)($p['url'] ?? '');
            $sha = strtolower((string)($p['sha256'] ?? ''));
            // nur Dateien aus demselben Release-Ordner wie das Manifest, mit gültiger Prüfsumme
            if (!str_starts_with($u, $base) || !preg_match('/^[a-f0-9]{64}$/', $sha) || !preg_match('/^[A-Za-z0-9._\-]+$/', (string)($p['version'] ?? ''))) continue;
            $out[$k] = ['version' => (string)$p['version'], 'url' => $u, 'sha256' => $sha, 'size' => (int)($p['size'] ?? 0), 'file' => basename($u)];
        }
        return $out;
    }

    /** Paket laden und Prüfsumme prüfen. Gibt die temporäre Datei zurück (Aufrufer löscht sie). */
    public static function download(array $pkg): string
    {
        $tmp = tempnam(sys_get_temp_dir(), 'wup');
        try {
            self::get($pkg['url'], $tmp);
            if (!hash_equals($pkg['sha256'], hash_file('sha256', $tmp))) throw new RuntimeException('Prüfsumme stimmt nicht – Download verworfen.');
        } catch (Throwable $e) {
            @unlink($tmp);
            throw $e;
        }
        return $tmp;
    }

    // ═══════════════════════════ Weiche selbst ═══════════════════════════════

    /** Sicherungen früherer Weichen, neueste zuerst: [['dir' => 'weiche-alt-…', 'version' => '1.4.1', 't' => …]]. */
    public static function backups(): array
    {
        $out = [];
        foreach (glob(Weiche::data('weiche-alt-*'), GLOB_ONLYDIR) ?: [] as $d) {
            $v = preg_match("/const VERSION = '([^']+)'/", (string)@file_get_contents($d . '/Weiche.php', false, null, 0, 4096), $m) ? $m[1] : '?';
            $out[] = ['dir' => basename($d), 'version' => $v, 't' => date('c', (int)filemtime($d))];
        }
        usort($out, fn($a, $b) => strcmp($b['dir'], $a['dir']));
        return $out;
    }

    /**
     * Weiche aus einem Paket ersetzen: nur der Ordner weiche/ wird getauscht (data/, env/, versions/, shared/ bleiben).
     * $siteUrl = Adresse der Installation (Origin + Ordner) für den Selbsttest danach.
     */
    public static function replaceWeiche(string $zipFile, string $expectVersion, string $siteUrl): array
    {
        if (!class_exists('ZipArchive')) throw new RuntimeException('Auf dem Server fehlt die PHP-Erweiterung „zip“.');
        $zip = new ZipArchive();
        if ($zip->open($zipFile) !== true) throw new RuntimeException('Keine gültige ZIP-Datei.');
        $root = Weiche::root();
        $new = Weiche::data('weiche-neu-' . bin2hex(random_bytes(4)));   // in data/: von außen gesperrt
        $files = 0;
        try {
            $prefix = null;
            for ($i = 0; $i < $zip->numFiles; $i++) {
                $n = (string)$zip->getNameIndex($i);
                if ($n === '' || str_contains($n, "\0") || str_contains($n, '\\') || $n[0] === '/' || preg_match('#(^|/)\.\.(/|$)#', $n) || preg_match('/^[a-z]:/i', $n)) {
                    throw new RuntimeException('Ungültiger Pfad in der ZIP: ' . $n);
                }
                if ($prefix === null && preg_match('#^((?:[^/]+/)?weiche/)Weiche\.php$#', $n, $m)) $prefix = $m[1];
            }
            if ($prefix === null) throw new RuntimeException('Im Paket fehlt weiche/Weiche.php.');
            @mkdir($new, 0775, true);
            for ($i = 0; $i < $zip->numFiles; $i++) {
                $n = (string)$zip->getNameIndex($i);
                if (!str_starts_with($n, $prefix) || str_ends_with($n, '/') || basename($n) === '.DS_Store') continue;
                $rel = substr($n, strlen($prefix));
                $target = $new . '/' . $rel;
                if (!is_dir(dirname($target))) @mkdir(dirname($target), 0775, true);
                $in = $zip->getStream($n);
                if (!$in) throw new RuntimeException('Konnte ' . $rel . ' nicht lesen.');
                $out = fopen($target, 'wb');
                stream_copy_to_stream($in, $out);
                fclose($out); fclose($in);
                $files++;
            }
            $zip->close();
            foreach (['Weiche.php', 'Control.php', 'control.js', 'Updates.php', '.htaccess'] as $must) {
                if (!is_file("$new/$must")) throw new RuntimeException("Paket unvollständig: weiche/$must fehlt.");
            }
            if (!str_contains((string)file_get_contents("$new/Weiche.php"), "const VERSION = '$expectVersion'")) throw new RuntimeException('Versionsnummer im Paket passt nicht zur Update-Liste.');
            // App-Profil, das nur in weiche/ liegt (ältere Installationen), mitnehmen
            if (is_file("$root/weiche/app.php") && !is_file("$new/app.php")) copy("$root/weiche/app.php", "$new/app.php");
        } catch (Throwable $e) {
            @$zip->close();
            self::rrmdir($new);
            throw $e;
        }

        // Tauschen: alte Weiche nach data/ sichern (dort von außen gesperrt), neue an ihren Platz
        $backup = self::backupName();
        if (!@rename("$root/weiche", $backup)) { self::rrmdir($new); throw new RuntimeException('Konnte die alte Weiche nicht sichern (Schreibrechte?).'); }
        if (!@rename($new, "$root/weiche")) { @rename($backup, "$root/weiche"); self::rrmdir($new); throw new RuntimeException('Konnte die neue Weiche nicht einsetzen – alte bleibt aktiv.'); }
        if (function_exists('opcache_reset')) @opcache_reset();

        // Selbsttest: /control muss mit der neuen Weiche antworten, ohne PHP-Fehler
        $test = self::selfTest($siteUrl, $expectVersion);
        if ($test['ok'] === false) {
            $bad = Weiche::data('weiche-kaputt-' . date('Ymd-His') . '-' . bin2hex(random_bytes(3)));
            $ok = @rename("$root/weiche", $bad) && @rename($backup, "$root/weiche");
            if (function_exists('opcache_reset')) @opcache_reset();
            if (!$ok) throw new RuntimeException('Neue Weiche hat den Selbsttest nicht bestanden (' . $test['msg'] . ') und das Zurückspringen ist fehlgeschlagen. Per FTP: Ordner weiche/ löschen und data/' . basename($backup) . ' in weiche/ umbenennen.');
            throw new RuntimeException('Neue Weiche hat den Selbsttest nicht bestanden (' . $test['msg'] . ') – die alte ist wieder aktiv.');
        }
        self::prune();
        return ['files' => $files, 'backup' => basename($backup), 'selftest' => $test];
    }

    /** Neueste Sicherung zurückholen (die aktuelle wird ihrerseits gesichert). */
    public static function restoreLatest(): array
    {
        $b = self::backups()[0] ?? null;
        if (!$b) throw new RuntimeException('Keine Sicherung einer früheren Weiche vorhanden.');
        $root = Weiche::root();
        $cur = self::backupName();
        if (!@rename("$root/weiche", $cur)) throw new RuntimeException('Konnte die aktuelle Weiche nicht sichern.');
        if (!@rename(Weiche::data($b['dir']), "$root/weiche")) { @rename($cur, "$root/weiche"); throw new RuntimeException('Zurückholen fehlgeschlagen – aktuelle bleibt aktiv.'); }
        if (function_exists('opcache_reset')) @opcache_reset();
        return ['version' => $b['version']];
    }

    /** data/weiche-alt-<Zeit>-<Version>-<Zufall>: sortiert nach Zeit, nie doppelt. */
    private static function backupName(): string
    {
        return Weiche::data('weiche-alt-' . date('Ymd-His') . '-' . preg_replace('/[^0-9.]/', '', Weiche::VERSION) . '-' . bin2hex(random_bytes(2)));
    }

    /**
     * Fragt die eigene Installation: /_weiche/health muss die neue Versionsnummer melden, /control ohne PHP-Fehler antworten.
     * @return array{ok:?bool,msg:string} ok=null: Test nicht möglich (Server erreicht sich selbst nicht)
     */
    private static function selfTest(string $site, string $expect): array
    {
        if (!function_exists('curl_init')) return ['ok' => null, 'msg' => 'curl fehlt'];
        $get = function (string $u): array {
            $ch = curl_init($u);
            curl_setopt_array($ch, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 15, CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_USERAGENT => 'Weiche-Selbsttest']);
            $b = curl_exec($ch);
            $r = ['s' => (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE), 'b' => (string)$b, 'e' => $b === false ? curl_error($ch) : ''];
            curl_close($ch);
            return $r;
        };
        $h = $get($site . '/_weiche/health');
        if ($h['e'] !== '') return ['ok' => null, 'msg' => 'Server erreicht sich selbst nicht: ' . $h['e']];
        $j = json_decode($h['b'], true);
        if ($h['s'] !== 200 || !is_array($j)) return ['ok' => false, 'msg' => 'Weiche-Health HTTP ' . $h['s']];
        if (($j['weiche'] ?? '') !== $expect) return ['ok' => false, 'msg' => 'Health meldet Weiche ' . ($j['weiche'] ?? '?') . ' statt ' . $expect];
        $c = $get($site . '/control');
        if ($c['s'] !== 200) return ['ok' => false, 'msg' => '/control HTTP ' . $c['s']];
        if (preg_match('/(Fatal error|Parse error|Uncaught)/', $c['b'])) return ['ok' => false, 'msg' => 'PHP-Fehler auf /control'];
        return ['ok' => true, 'msg' => 'Health ' . $expect . ' · /control antwortet'];
    }

    private static function prune(): void
    {
        foreach (array_slice(self::backups(), self::KEEP_BACKUPS) as $b) self::rrmdir(Weiche::data($b['dir']));
        foreach (array_merge(glob(Weiche::data('weiche-kaputt-*'), GLOB_ONLYDIR) ?: [], glob(Weiche::data('weiche-neu-*'), GLOB_ONLYDIR) ?: []) as $d) if (filemtime($d) < time() - 30 * 86400) self::rrmdir($d);
    }

    private static function rrmdir(string $d): void
    {
        if (!is_dir($d)) return;
        $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($d, FilesystemIterator::SKIP_DOTS), RecursiveIteratorIterator::CHILD_FIRST);
        foreach ($it as $f) $f->isDir() && !$f->isLink() ? @rmdir($f->getPathname()) : @unlink($f->getPathname());
        @rmdir($d);
    }
}
