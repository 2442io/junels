<?php
/**
 * Feedback aus der App (Daumen hoch/runter mit Gründen, Kommentar, Frage und Antwort-Auszug).
 * Anders als die Auswertung enthält das Inhalte – die App schickt es nur, wenn der Nutzer es eingeschaltet hat.
 * Gespeichert je Person und Gerät; im Admin-Bereich lesbar und exportierbar.
 */
declare(strict_types=1);

final class Feedback
{
    const MAX_ITEMS = 1000;
    const FIELDS = ['id' => 40, 'datum' => 20, 'wertung' => 10, 'gruende' => 200, 'kommentar' => 2000, 'chat' => 120,
        'frage' => 500, 'antwort' => 800, 'modell' => 120, 'werkzeuge' => 300, 'dauer_s' => 12, 'version' => 20, 'geraet' => 30];

    private static function dir(string $userDir): string
    {
        $d = $userDir . '/feedback';
        if (!is_dir($d)) @mkdir($d, 0700, true);
        return $d;
    }

    private static function clean(array $it): ?array
    {
        $o = [];
        foreach (self::FIELDS as $k => $max) {
            $v = $it[$k] ?? '';
            if (!is_scalar($v)) $v = '';
            $v = preg_replace('/[\x00-\x08\x0B\x0C\x0E-\x1F]/u', '', (string)$v) ?? '';
            $o[$k] = mb_substr($v, 0, $max);
        }
        if (!in_array($o['wertung'], ['gut', 'schlecht'], true)) return null;
        if (!preg_match('/^[0-9a-f]{8,40}$/', $o['id'])) return null;
        return $o;
    }

    /** POST /feedback (mit Zugangs-Token): ersetzt den Stand dieses Geräts. Leere Liste = löschen. */
    public static function api(string $userDir, array $req): never
    {
        $items = $req['items'] ?? null;
        if (!is_array($items)) Api::fail(400, 'items fehlt');
        $slug = substr(preg_replace('/[^a-z0-9]+/', '-', strtolower((string)($req['device'] ?? 'geraet'))) ?? '', 0, 40) ?: 'geraet';
        $out = [];
        foreach (array_slice($items, 0, self::MAX_ITEMS) as $it) {
            if (is_array($it) && ($c = self::clean($it)) !== null) $out[$c['id']] = $c;
        }
        $f = self::dir($userDir) . '/' . $slug . '.json';
        if (!$out) @unlink($f);
        else @file_put_contents($f, json_encode(['t' => time(), 'device' => $slug, 'items' => array_values($out)]), LOCK_EX);
        Api::json(['ok' => true, 'stored' => count($out)]);
    }

    /** Alle Bewertungen einer Person (alle Geräte), neueste zuerst. */
    public static function all(string $userDir): array
    {
        $out = [];
        foreach (glob(self::dir($userDir) . '/*.json') ?: [] as $f) {
            $j = json_decode((string)@file_get_contents($f), true);
            foreach ((is_array($j) ? ($j['items'] ?? []) : []) as $it) {
                if (is_array($it)) $out[(string)($it['id'] ?? '')] = $it;
            }
        }
        $out = array_values($out);
        usort($out, fn($a, $b) => strcmp((string)($b['datum'] ?? ''), (string)($a['datum'] ?? '')));
        return $out;
    }

    public static function wipe(string $userDir): void
    {
        foreach (glob(self::dir($userDir) . '/*.json') ?: [] as $f) @unlink($f);
    }

    /** Abschnitt für den Admin-Bereich. */
    public static function section(string $userDir, callable $h, callable $form, string $base): string
    {
        $items = self::all($userDir);
        $b = '<section id="feedback" class="sec"><div class="sh"><h2>Feedback</h2>';
        if (!$items) {
            return $b . '</div><div class="card empty"><p class="muted">Noch kein Feedback am Server. In Junels unter Auswertung → Feedback '
                . '„Mit Inhalt an den Admin-Bereich senden“ einschalten – standardmäßig bleibt Feedback auf dem Gerät.</p></div></section>';
        }
        $up = count(array_filter($items, fn($i) => ($i['wertung'] ?? '') === 'gut'));
        $down = count($items) - $up;
        $reasons = [];
        foreach ($items as $i) {
            if (($i['wertung'] ?? '') !== 'schlecht') continue;
            foreach (array_filter(array_map('trim', explode(',', (string)($i['gruende'] ?? '')))) as $g) $reasons[$g] = ($reasons[$g] ?? 0) + 1;
        }
        arsort($reasons);
        $b .= '<span class="muted small">' . count($items) . ' Bewertungen · ' . (int)round($up * 100 / max(1, count($items))) . ' % positiv</span></div>';
        $b .= '<div class="kpis"><div class="kpi t-mint"><span>Daumen hoch</span><b>' . $up . '</b></div>'
            . '<div class="kpi t-coral"><span>Daumen runter</span><b>' . $down . '</b></div>';
        $k = 0;
        foreach ($reasons as $g => $c) {
            if ($k++ >= 2) break;
            $b .= '<div class="kpi t-sun"><span>' . $h($g) . '</span><b>' . (int)$c . '</b></div>';
        }
        $b .= '</div><div class="card" style="margin-top:14px"><div style="overflow-x:auto"><table class="fb"><thead><tr>'
            . '<th>Datum</th><th></th><th>Gründe / Kommentar</th><th>Frage</th><th>Antwort (Auszug)</th><th>Modell</th></tr></thead><tbody>';
        foreach (array_slice($items, 0, 200) as $i) {
            $good = ($i['wertung'] ?? '') === 'gut';
            $b .= '<tr><td class="small muted" style="white-space:nowrap">' . $h($i['datum'] ?? '') . '<br>' . $h($i['geraet'] ?? '') . ' ' . $h($i['version'] ?? '') . '</td>'
                . '<td>' . ($good ? '👍' : '👎') . '</td>'
                . '<td>' . (($i['gruende'] ?? '') !== '' ? '<strong>' . $h($i['gruende']) . '</strong><br>' : '') . $h($i['kommentar'] ?? '') . '</td>'
                . '<td class="small">' . $h($i['frage'] ?? '') . '</td><td class="small muted">' . $h($i['antwort'] ?? '') . '</td>'
                . '<td class="small muted">' . $h($i['modell'] ?? '') . (($i['werkzeuge'] ?? '') !== '' ? '<br>' . $h($i['werkzeuge']) : '') . '</td></tr>';
        }
        $b .= '</tbody></table></div>'
            . (count($items) > 200 ? '<p class="muted small">Gezeigt werden die neuesten 200 – der Export enthält alle.</p>' : '')
            . '<p style="margin:14px 0 0"><a class="btn" href="' . $h($base . '/admin/feedback.csv') . '">Als CSV laden</a> '
            . '<a class="btn" href="' . $h($base . '/admin/feedback.md') . '">Als Markdown (für Tickets)</a></p>'
            . '<div style="margin-top:12px">' . $form('feedback-loeschen', 'Feedback am Server löschen', 'danger', 'Ja, alles Feedback am Server löschen') . '</div>'
            . '<p class="muted small">Enthält Inhalte aus Chats (Frage, Antwort-Auszug, Kommentar). Auf den Geräten bleibt das Feedback erhalten.</p>'
            . '</div></section>';
        return $b;
    }

    /** GET /admin/feedback.csv bzw. .md (SSO). */
    public static function export(string $userDir, string $fmt): never
    {
        $items = self::all($userDir);
        $cols = array_slice(array_keys(self::FIELDS), 1);
        $stamp = date('Y-m-d');
        header('Cache-Control: no-store');
        header('X-Robots-Tag: noindex');
        if ($fmt === 'md') {
            header('Content-Type: text/markdown; charset=utf-8');
            header('Content-Disposition: attachment; filename="junels-feedback-' . $stamp . '.md"');
            echo "# Junels – Feedback ($stamp)\n\n" . count($items) . " Bewertungen\n";
            foreach ($items as $i) {
                echo "\n## " . (($i['wertung'] ?? '') === 'gut' ? '👍' : '👎') . ' ' . ($i['chat'] ?? '') . ' – ' . ($i['datum'] ?? '') . "\n";
                foreach (['gruende' => 'Gründe', 'kommentar' => 'Kommentar', 'modell' => 'Modell', 'werkzeuge' => 'Werkzeuge', 'version' => 'Version', 'frage' => 'Frage', 'antwort' => 'Antwort'] as $k => $l) {
                    $v = trim(str_replace(["\r", "\n"], ' ', (string)($i[$k] ?? '')));
                    if ($v !== '') echo "- **$l:** $v\n";
                }
            }
            exit;
        }
        header('Content-Type: text/csv; charset=utf-8');
        header('Content-Disposition: attachment; filename="junels-feedback-' . $stamp . '.csv"');
        // Zellen, die mit = + - @ beginnen, würde eine Tabellenkalkulation als Formel ausführen → entschärfen
        $cell = function (string $v): string {
            if ($v !== '' && strpbrk($v[0], "=+-@\t\r") !== false) $v = "'" . $v;
            return '"' . str_replace('"', '""', $v) . '"';
        };
        echo "\xEF\xBB\xBF" . implode(';', $cols) . "\r\n";
        foreach ($items as $i) echo implode(';', array_map(fn($k) => $cell((string)($i[$k] ?? '')), $cols)) . "\r\n";
        exit;
    }
}
