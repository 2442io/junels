<?php
/**
 * Belvin – Webseite: kleine Vorschauen je Funktion (Mini-Oberflächen, Animationen, echte Bildschirmfotos),
 * damit man sich vorstellen kann, wie es aussieht. Reines HTML/CSS/SVG, kein JavaScript.
 */
declare(strict_types=1);

final class Vis
{
    private static bool $en = false;
    private static string $base = '';

    private static function e(string $s): string { return htmlspecialchars($s, ENT_QUOTES); }
    private static function t(string $de, string $en): string { return self::e(self::$en ? $en : $de); }

    /** Vorschau zur Funktion (Schlüssel = deutscher Titel); leer = keine */
    public static function for(string $key, bool $en, string $base): string
    {
        self::$en = $en; self::$base = $base;
        $t = fn($d, $e) => self::t($d, $e);
        return match ($key) {
            // ---------------- Verstehen & antworten
            'Lokale KI' => self::device(['Gemma 4', 'Qwen 4'], $t('offline ✓', 'offline ✓')),
            'Hermes 4.3 am Mac' => self::rows([['Hermes 4.3 36B', $t('lokal · Mac', 'local · Mac'), 'on'], ['Hermes 4 70B', 'Nous Portal', ''], ['Hermes 4 405B', 'Nous Portal', '']]),
            'Gerät, Cloud oder Hybrid' => self::segment([$t('Gerät', 'Device'), 'Hybrid', 'Cloud'], 1, $t('Großes Modell nur, wenn nötig', 'Big model only when needed')),
            'Web-Recherche mit Quellen' => self::chat($t('Was kostet ein gutes E-Bike?', 'How much is a good e-bike?'), $t('Ab ca. 1.900 € – drei Angebote im Vergleich …', 'From about €1,900 – three offers compared …'), ['geizhals.at', 'test.de', 'willhaben.at']),
            'Wetter als Karte' => self::shot('m_weather', 0.22),
            'Code scannen & Zutaten-Check' => self::scan(),
            'Wissensbasis & Gedächtnis' => self::chat($t('Ich esse kein Fleisch.', 'I don’t eat meat.'), '👍', [$t('gemerkt', 'remembered')], true),
            'Wissensnetz mit deinen Quellen' => self::graph(),
            'Fragen ans Wissensnetz' => self::chat('/netz ' . $t('Was haben Belvin und Mindboard gemeinsam?', 'What do Belvin and Mindboard share?'), $t('Login (SSO), Abgleich, PHP-Server', 'Login (SSO), sync, PHP server'), [$t('3 Verbindungen', '3 links')]),
            'Dubletten zusammenführen' => self::merge($t('Rechnung', 'Invoice'), $t('Rechnungen', 'Invoices')),
            'Was hast du heute gelernt?' => self::rows([['🧠', $t('Du fährst gern Rad', 'You like cycling'), 'on'], ['🕸', $t('Geobob ↔ Snaff verbunden', 'Geobob ↔ Snaff linked'), ''], ['🧭', $t('Neuer Weg: wien.gv.at', 'New way: wien.gv.at'), '']]),
            // ---------------- Team
            'Kontrolle prüft jedes Ergebnis' => self::review(),
            'Fachrollen, die Belvin selbst wählt' => self::roles([$t('Büro', 'Office'), $t('Finanzen', 'Finance'), $t('Übersetzung', 'Translation'), $t('Recherche', 'Research'), $t('Texte', 'Writing')]),
            'Rückfragen gesammelt' => self::form([[$t('An wen soll die Mail?', 'Who gets the mail?'), 'office@maier.at'], [$t('Welcher Termin passt?', 'Which slot works?'), $t('Di 10 Uhr', 'Tue 10 am')]], $t('Antworten', 'Answer')),
            'Team & Freigaben' => self::approve($t('E-Mail an Firma Maier', 'Email to Maier Ltd'), $t('Angebot Relaunch – 4.800 € netto', 'Relaunch quote – €4,800 net'), $t('Freigeben', 'Approve')),
            // ---------------- Im Web
            'Web-Jobs' => self::steps([$t('Plan erstellt', 'Plan made'), $t('5 Shops durchsucht', '5 shops searched'), $t('Preise verglichen', 'Prices compared'), $t('Nachweis gespeichert', 'Proof saved')]),
            'Vormachen' => self::record(),
            'Begleiten – selbstständig auf jeder Seite' => self::shot('m_guide', 0.02),
            'Gelernte Wege & Fehlerberichte' => self::shot('m_way', 0.2),
            'Anmelden mit Fingerabdruck' => self::finger(),
            'Rückfrage & Bericht' => self::shot('m_pilot_report', 0.18),
            'Nichts doppelt' => self::rows([[$t('Rechnung an Maier', 'Invoice to Maier'), $t('gesendet ✓', 'sent ✓'), 'on'], [$t('Mail an Sarah', 'Email to Sarah'), $t('unklar', 'not sure'), ''], ['→', $t('Belvin fragt dich', 'Belvin asks you'), '']]),
            'Erledigt nur mit Beleg' => self::rows([[$t('Termin gewählt', 'Slot chosen'), $t('Mo, 17:20', 'Mon, 17:20'), 'on'], [$t('Gebucht', 'Booked'), $t('Nr. SH-4821', 'No. SH-4821'), 'on'], [$t('Mail erhalten', 'Email received'), $t('nicht bestätigt', 'not confirmed'), '']]),
            'Preis-Scout & Inserate-Wächter' => self::prices(),
            // ---------------- Sprechen
            'Gesprächsmodus' => self::wave($t('„Hey Belvin, was steht heute an?“', '“Hey Belvin, what’s on today?”')),
            'Mitschrift' => self::transcript(),
            'Belvin am ganzen Gerät' => self::shot('m_over', 1),
            'Mac steuern (Beta)' => self::steps([$t('Fenster gelesen', 'Window read'), $t('Ziel geprüft', 'Target checked'), $t('Geklickt – Wirkung gesehen', 'Clicked – effect seen')]),
            'Punkte, Versionen, Vergleich' => self::shot('m_team', 0.72),
            'Prüfer, der selbst nachsucht' => self::steps([$t('Auftrag und Ergebnis gelesen', 'Task and result read'), $t('Im Web nachgesucht', 'Searched the web'), $t('Gibt es schon: Punkt 2', 'Already exists: item 2'), $t('77 von 100 Punkten', '77 out of 100')], true),
            '„Zeig Nummern“, „Klick 2“' => self::rows([['1', $t('Neu', 'New'), ''], ['2', $t('Sichern', 'Save'), 'on'], ['3', $t('Suchen', 'Search'), '']]),
            'Schnellmenü' => self::shot('m_quick', 0.1),
            'Reden wie am Telefon (Mac)' => self::shot('m_talk', 0.05),
            // ---------------- Erstellen
            'Word, Excel, PDF & PowerPoint' => self::files(),
            'Gadget-Bauer: Werkzeuge per Satz' => self::steps([$t('Plan', 'Plan'), $t('Seite geschrieben', 'Page written'), $t('Selbsttest: 1 Fehler', 'Self-test: 1 error'), $t('Nachgebessert ✓', 'Fixed ✓')], true),
            'Gadgets mit Bausteinen' => self::bars(),
            'Touren-Karte (GPX)' => self::map(),
            'Darstellung nach Wahl' => self::shot('m_cards', 0.3),
            'Bilder & Designs' => self::images(),
            // ---------------- Zukunft
            'Szenarien' => self::quadrant(),
            'Trendradar & schwache Signale' => self::radar(),
            'Zukunftsrad, Backcasting, Drei Horizonte' => self::horizons(),
            'Delphi-Runde' => self::delphi(),
            // ---------------- Automatisieren
            'Skills mit Eingaben' => self::form([[$t('Webseite', 'Website'), 'https://meinshop.at']], '▶ ' . $t('Los', 'Go'), 'Webseiten-Check (UX)'),
            'Ein Skill für alles' => self::chipsRow([$t('Mit Eingaben', 'With inputs'), $t('Geplant', 'Scheduled'), $t('Beobachtet', 'Watching'), $t('Abläufe', 'Flows')]),
            'Geplante Aufgaben' => self::shot('m_tasks', 0.2),
            'Abläufe' => self::shot('m_flow', 0.2),
            'Beobachten' => self::shot('m_watch', 0.2),
            'Ziele mit Plan' => self::goal(),
            'Modelle zuweisen' => self::rows([['/szenarien', 'Qwen 4 35B', 'on'], [$t('Morgen-Übersicht', 'Morning brief'), 'Gemma 4 E2B', ''], ['/begleiten', 'Cloud', '']]),
            'Teilaufgaben' => self::fanout(),
            'Zeitlauf' => self::shot('m_results', 0.2),
            'Wiederkehrendes gebündelt' => self::rows([[$t('Tech-News', 'Tech news'), '7 ×', 'on'], [$t('Wetter', 'Weather'), '7 ×', ''], [$t('Preis-Wächter', 'Price watch'), '2 ×', '']]),
            // ---------------- Arbeitsplatz
            'Drei Bereiche' => self::rows([['Chat', $t('Fragen, Wissen', 'Ask, knowledge'), ''], ['Voice', $t('Reden, Mitschrift', 'Talk, notes'), ''], ['Agent', $t('Mac, Web, Team', 'Mac, web, team'), 'on']]),
            'Startseite' => self::shot('m_start', 0.06),
            'Eine Eingabe für alles' => self::tiles([['📎', $t('Datei', 'File')], ['🧩', 'Skill'], ['🎙️', $t('Mitschrift', 'Notes')], ['👥', 'Team']]),
            'Verlauf über alles & Glocke' => self::bell(),
            'Geführte Tour & Kostüme' => self::costumes(),
            // ---------------- Datenschutz
            'Abgleich Mac ↔ Android' => self::sync(),
            'Datenschutz-Stufen & 2-Faktor' => self::toggles([[$t('Chats sichern', 'Back up chats'), true], [$t('Gedächtnis', 'Memory'), true], [$t('Meine Daten', 'My data'), false]]),
            'Freigaben je Website' => self::rows([['amazon.at', $t('fragen', 'ask'), 'warn'], ['wien.gv.at', $t('frei', 'allowed'), 'on'], ['bank.at', $t('nie', 'never'), 'off']]),
            'Meine Daten in Profilen' => self::profiles(),
            'MCP in beide Richtungen' => self::mcp(),
            'Belvin-Rechner: dein Mac mini rechnet' => self::sync(true),
            'Rückgängig' => self::undo(),
            'Systemcheck & Geräte-Setups' => self::gauge(),
            default => '',
        };
    }

    // ============================================================ Bausteine

    private static function shot(string $img, float $pos): string
    {
        // App-Bilder gibt es je Sprache (m_…_de, m_…_en)
        $img .= self::$en ? '_en' : '_de';
        foreach (['webp', 'jpg', 'png'] as $ext) {
            if (is_file(__DIR__ . "/img/$img.$ext")) {
                return '<div class="v v-shot"><img src="' . self::e(self::$base . "/img/$img.$ext") . '" alt="" loading="lazy" decoding="async" style="object-position:50% ' . round($pos * 100) . '%"></div>';
            }
        }
        return '';
    }

    private static function chat(string $q, string $a, array $chips, bool $reaction = false): string
    {
        $c = '';
        foreach ($chips as $x) $c .= '<span class="src">' . $x . '</span>';
        return '<div class="v v-chat"><div class="bq">' . $q . '</div>'
            . ($reaction ? '<div class="ba re">' . $a . '</div>' : '<div class="ba"><i class="vdots"><b></b><b></b><b></b></i><span>' . $a . '</span></div>')
            . '<div class="srcs">' . $c . '</div></div>';
    }

    private static function rows(array $rows): string
    {
        $o = '';
        foreach ($rows as [$a, $b, $s]) $o .= '<div class="r ' . $s . '"><b>' . $a . '</b><span>' . $b . '</span></div>';
        return '<div class="v v-rows">' . $o . '</div>';
    }

    private static function steps(array $steps, bool $warnThird = false): string
    {
        $o = '';
        foreach ($steps as $i => $s) $o .= '<li class="' . ($warnThird && $i === 2 ? 'w' : '') . '" style="--i:' . $i . '"><i></i>' . $s . '</li>';
        return '<div class="v v-steps"><ul>' . $o . '</ul></div>';
    }

    private static function form(array $fields, string $btn, string $title = ''): string
    {
        $o = $title !== '' ? '<div class="ft">' . self::e($title) . '</div>' : '';
        foreach ($fields as [$l, $v]) $o .= '<label>' . $l . '<span class="in">' . $v . '<i class="caret"></i></span></label>';
        return '<div class="v v-form">' . $o . '<span class="vbtn">' . $btn . '</span></div>';
    }

    private static function segment(array $opts, int $on, string $note): string
    {
        $o = '';
        foreach ($opts as $i => $x) $o .= '<span class="' . ($i === $on ? 'on' : '') . '">' . $x . '</span>';
        return '<div class="v v-seg"><div class="seg">' . $o . '<i class="knob"></i></div><small>' . $note . '</small></div>';
    }

    private static function chipsRow(array $c): string
    {
        $o = '';
        foreach ($c as $i => $x) $o .= '<span style="--i:' . $i . '">' . $x . '</span>';
        return '<div class="v v-chips">' . $o . '</div>';
    }

    private static function tiles(array $t): string
    {
        $o = '';
        foreach ($t as $i => [$ic, $l]) $o .= '<div style="--i:' . $i . '"><b>' . $ic . '</b><span>' . $l . '</span></div>';
        return '<div class="v v-tiles">' . $o . '</div>';
    }

    private static function roles(array $r): string
    {
        $o = '';
        $pos = [[50, 8], [86, 34], [76, 86], [24, 86], [14, 34]];
        foreach ($r as $i => $x) $o .= '<span style="--i:' . $i . ';left:' . $pos[$i % 5][0] . '%;top:' . $pos[$i % 5][1] . '%">' . $x . '</span>';
        return '<div class="v v-roles"><div class="ring">' . $o . '<div class="me">J</div></div></div>';
    }

    private static function device(array $models, string $badge): string
    {
        $m = '';
        foreach ($models as $x) $m .= '<span>' . self::e($x) . '</span>';
        return '<div class="v v-device"><div class="vph"><div class="vchip"><i></i></div>' . $m . '</div><span class="vbadge">' . $badge . '</span></div>';
    }

    private static function scan(): string
    {
        $bars = '';
        foreach ([3, 1, 2, 1, 3, 2, 1, 1, 3, 1, 2, 3, 1, 2, 1, 3, 1, 2] as $w) $bars .= '<i style="width:' . $w . 'px"></i>';
        return '<div class="v v-scan"><div class="code">' . $bars . '<b class="laser"></b></div><div class="warn">⚠ ' . self::t('Enthält Magermilchpulver', 'Contains skimmed milk powder') . '</div></div>';
    }

    private static function graph(): string
    {
        $pts = [[30, 40], [80, 22], [130, 50], [70, 80], [160, 92], [200, 36], [240, 70], [115, 110], [190, 125], [40, 112]];
        $ed = [[0, 1], [1, 2], [0, 3], [2, 3], [2, 5], [5, 6], [4, 6], [3, 7], [7, 4], [4, 8], [3, 9], [7, 9]];
        $s = '';
        foreach ($ed as $k => [$a, $b]) $s .= '<line x1="' . $pts[$a][0] . '" y1="' . $pts[$a][1] . '" x2="' . $pts[$b][0] . '" y2="' . $pts[$b][1] . '" style="--i:' . $k . '"/>';
        foreach ($pts as $k => [$x, $y]) $s .= '<circle cx="' . $x . '" cy="' . $y . '" r="' . ($k % 3 === 0 ? 7 : 4.5) . '" style="--i:' . $k . '"/>';
        return '<div class="v v-graph"><svg viewBox="0 0 270 140">' . $s . '</svg></div>';
    }

    private static function merge(string $a, string $b): string
    {
        return '<div class="v v-merge"><span class="va">' . $a . '</span><span class="b">' . $b . '</span><span class="vmm">' . $a . ' <i>×2</i></span></div>';
    }

    private static function review(): string
    {
        return '<div class="v v-review"><div class="doc"><i></i><i></i><i class="x"></i><i></i><i class="s"></i></div>'
            . '<ul><li>✓ ' . self::t('Preise wie in der Quelle', 'Prices match the source') . '</li><li>✓ ' . self::t('Frist genannt', 'Deadline included') . '</li><li class="f">↺ ' . self::t('Platzhalter [Name] ersetzt', 'Placeholder [Name] replaced') . '</li></ul>'
            . '<span class="ok">' . self::t('geprüft', 'checked') . '</span></div>';
    }

    private static function approve(string $title, string $sub, string $btn): string
    {
        return '<div class="v v-approve"><div class="ap"><b>✉ ' . $title . '</b><span>' . $sub . '</span><small>✓ ' . self::t('Kontrolle: in Ordnung', 'Review: all good') . '</small>'
            . '<div class="bt"><span class="gh">' . self::t('Ansehen', 'View') . '</span><span class="go">' . $btn . '</span></div></div></div>';
    }

    private static function record(): string
    {
        return '<div class="v v-rec"><div class="vwin"><i></i><i></i><i class="vhl"></i><i></i></div><svg class="path" viewBox="0 0 220 110"><path d="M20 90 C 60 20, 110 100, 160 40 S 200 30, 205 25"/></svg>'
            . '<span class="cur">➤</span><span class="recb">● REC</span></div>';
    }

    private static function finger(): string
    {
        $arcs = '';
        foreach ([10, 16, 22, 28, 34] as $i => $r) $arcs .= '<path d="M' . (60 - $r) . ' 60 a' . $r . ' ' . $r . ' 0 0 1 ' . (2 * $r) . ' 0 v' . (8 + $i * 2) . '" style="--i:' . $i . '"/>';
        return '<div class="v v-finger"><svg viewBox="0 0 120 110">' . $arcs . '</svg><span>🔒 ' . self::t('Angemeldet – Passwort nie im Modell', 'Signed in – password never in the model') . '</span></div>';
    }

    private static function prices(): string
    {
        return '<div class="v v-prices"><div class="r best"><b>geizhals.at</b><span>1.899 €</span></div><div class="r"><b>shop-a.at</b><span>2.049 €</span></div><div class="r"><b>willhaben</b><span>1.650 € ' . self::t('neu', 'new') . '</span></div>'
            . '<svg viewBox="0 0 200 40"><polyline points="0,30 30,26 60,28 90,18 120,22 150,12 200,8"/></svg></div>';
    }

    private static function wave(string $say): string
    {
        $b = '';
        for ($i = 0; $i < 22; $i++) $b .= '<i style="--i:' . $i . '"></i>';
        return '<div class="v v-wave"><div class="bars">' . $b . '</div><span>' . $say . '</span></div>';
    }

    private static function transcript(): string
    {
        $l = self::$en ? [['00:12', 'We start the relaunch in February.'], ['00:31', 'Anna takes the copy, Max the design.']] : [['00:12', 'Wir starten den Relaunch im Februar.'], ['00:31', 'Anna übernimmt die Texte, Max das Design.']];
        $o = '';
        foreach ($l as $i => [$a, $b]) $o .= '<div style="--i:' . $i . '"><b>' . $a . '</b>' . self::e($b) . '</div>';
        return '<div class="v v-trans"><span class="recb">● ' . self::t('Mitschrift', 'Recording') . '</span>' . $o . '<div class="j" style="--i:2">✓ ' . self::t('Todo: Texte bis Freitag', 'Todo: copy by Friday') . '</div></div>';
    }

    private static function files(): string
    {
        $o = '';
        foreach ([['W', '#2b579a'], ['X', '#217346'], ['PDF', '#d64545'], ['P', '#c43e1c']] as $i => [$l, $c]) $o .= '<div style="--c:' . $c . ';--i:' . $i . '"><b>' . $l . '</b></div>';
        return '<div class="v v-files">' . $o . '</div>';
    }

    private static function bars(): string
    {
        $o = '';
        foreach ([40, 65, 30, 85, 55, 72, 95] as $i => $h) $o .= '<i style="--h:' . $h . '%;--i:' . $i . '"></i>';
        return '<div class="v v-bars"><div class="ch">' . $o . '</div><div class="tb"><span>Mo · 5,2 km</span><span>Mi · 8,0 km</span></div></div>';
    }

    private static function map(): string
    {
        $grid = '';
        for ($i = 1; $i < 6; $i++) $grid .= '<line x1="' . ($i * 50) . '" y1="0" x2="' . ($i * 50) . '" y2="160"/><line x1="0" y1="' . ($i * 30) . '" x2="300" y2="' . ($i * 30) . '"/>';
        return '<div class="v v-map"><svg viewBox="0 0 300 160"><g class="g">' . $grid . '</g><path class="lake" d="M200 20 q40 -10 60 20 q10 30 -30 35 q-40 0 -30 -55z"/>'
            . '<path class="rt" d="M30 130 C 70 120, 80 70, 120 80 S 170 120, 200 90 S 250 60, 270 40"/><circle class="vpt s" cx="30" cy="130" r="7"/><circle class="vpt e" cx="270" cy="40" r="7"/></svg>'
            . '<div class="vst"><span>12,4 km</span><span>↗ 640 m</span><span>3:40 h</span></div></div>';
    }

    private static function images(): string
    {
        return '<div class="v v-imgs"><div class="i1"></div><div class="i2"></div><div class="i3"><span>KI</span></div></div>';
    }

    private static function quadrant(): string
    {
        $q = self::$en ? ['Boom', 'Fragmented', 'Slow lane', 'Leap'] : ['Aufbruch', 'Zersplittert', 'Stillstand', 'Sprung'];
        $o = '';
        foreach ($q as $i => $x) $o .= '<div style="--i:' . $i . '">' . $x . '</div>';
        return '<div class="v v-quad"><div class="qg">' . $o . '</div><i class="ax x"></i><i class="ax y"></i></div>';
    }

    private static function radar(): string
    {
        $d = '';
        foreach ([[60, 50], [95, 75], [140, 40], [120, 100], [70, 95], [160, 80]] as $i => [$x, $y]) $d .= '<circle cx="' . $x . '" cy="' . $y . '" r="5" style="--i:' . $i . '"/>';
        return '<div class="v v-radar"><svg viewBox="0 0 220 140"><circle cx="110" cy="70" r="65" class="c"/><circle cx="110" cy="70" r="44" class="c"/><circle cx="110" cy="70" r="22" class="c"/>'
            . '<g class="sw"><path d="M110 70 L175 70 A65 65 0 0 0 156 24 Z"/></g>' . $d . '</svg></div>';
    }

    private static function horizons(): string
    {
        return '<div class="v v-hor"><svg viewBox="0 0 260 130"><path class="h1" d="M10 30 C 80 30, 150 60, 250 120"/><path class="h2" d="M10 110 C 80 100, 140 60, 250 50"/><path class="h3" d="M10 125 C 120 125, 180 100, 250 15"/></svg>'
            . '<div class="lb"><span>' . self::t('heute', 'today') . '</span><span>' . self::t('morgen', 'tomorrow') . '</span><span>' . self::t('übermorgen', 'beyond') . '</span></div></div>';
    }

    private static function delphi(): string
    {
        $o = '';
        foreach ([[62, '🧑‍🔬'], [48, '👩‍💼'], [70, '👨‍🏭'], [55, '👩‍⚖️'], [66, '🧑‍💻']] as $i => [$v, $a]) $o .= '<div style="--v:' . $v . '%;--i:' . $i . '"><b>' . $a . '</b><i></i><span>' . $v . ' %</span></div>';
        return '<div class="v v-delphi">' . $o . '</div>';
    }

    private static function goal(): string
    {
        return '<div class="v v-goal"><b>🎯 ' . self::t('Neues Auto bis März', 'New car by March') . '</b><div class="pb"><i></i></div><ul><li class="d">' . self::t('Budget festlegen', 'Set budget') . '</li><li class="d">' . self::t('3 Modelle vergleichen', 'Compare 3 models') . '</li><li>' . self::t('Probefahrt buchen – Fr', 'Book test drive – Fri') . '</li></ul></div>';
    }

    private static function fanout(): string
    {
        return '<div class="v v-fan"><svg viewBox="0 0 260 130"><path d="M40 65 C 90 65, 90 25, 130 25 M40 65 L130 65 M40 65 C 90 65, 90 105, 130 105 M130 25 C 170 25, 170 65, 220 65 M130 65 L220 65 M130 105 C 170 105, 170 65, 220 65"/>'
            . '<circle cx="40" cy="65" r="10"/><circle cx="130" cy="25" r="8" class="vpt"/><circle cx="130" cy="65" r="8" class="vpt"/><circle cx="130" cy="105" r="8" class="vpt"/><circle cx="220" cy="65" r="10"/></svg></div>';
    }

    private static function bell(): string
    {
        return '<div class="v v-bell"><div class="b">🔔<i>3</i></div><div class="ls"><span>☀ ' . self::t('Morgen-Übersicht ist da', 'Morning brief is ready') . '</span><span>🏷 ' . self::t('Preis gesunken: 1.650 €', 'Price dropped: €1,650') . '</span><span>✉ ' . self::t('Wartet auf dich: Mail', 'Waiting for you: mail') . '</span></div></div>';
    }

    private static function costumes(): string
    {
        $o = '';
        foreach (['🎩', '🧙', '🕵️', '🛡️', '🎅', '☂️'] as $i => $c) $o .= '<span style="--i:' . $i . '">' . $c . '</span>';
        return '<div class="v v-cos">' . $o . '</div>';
    }

    private static function sync(bool $rechner = false): string
    {
        return '<div class="v v-sync"><div class="dv vmac">' . ($rechner ? 'Mac mini' : 'Mac') . '</div><div class="vln"><b>🔒</b></div><div class="dv vph">' . ($rechner ? 'QR' : 'Android') . '</div></div>';
    }

    private static function toggles(array $t): string
    {
        $o = '';
        foreach ($t as [$l, $on]) $o .= '<div class="tg"><span>' . $l . '</span><i class="' . ($on ? 'on' : '') . '"></i></div>';
        return '<div class="v v-tog">' . $o . '<small>2FA · SSO + E-Mail</small></div>';
    }

    private static function profiles(): string
    {
        return '<div class="v v-prof"><div class="pc"><b>' . self::t('Privat', 'Private') . '</b><span>Ad••••• 12</span><span>+43 •••• 48</span></div><div class="pc b"><b>' . self::t('Firma', 'Work') . '</b><span>GmbH ••••</span><span>ATU •••••</span></div><small>' . self::t('Welches Profil?', 'Which profile?') . '</small></div>';
    }

    private static function mcp(): string
    {
        return '<div class="v v-mcp"><div class="n">Belvin</div><div class="ar"><i></i><i class="b"></i></div><div class="n o">MCP</div></div>';
    }

    private static function undo(): string
    {
        return '<div class="v v-undo"><div class="tl"><i></i><i></i><i class="c"></i><i></i></div><span>↶ ' . self::t('Zurück zu 10:42', 'Back to 10:42') . '</span></div>';
    }

    private static function gauge(): string
    {
        return '<div class="v v-gauge"><div class="g"><span>RAM</span><i style="--v:72%"></i></div><div class="g"><span>GPU</span><i style="--v:58%"></i></div><b>✓ Qwen 4 35B · Whisper · Pocket TTS</b></div>';
    }

    /** Stile der Vorschauen */
    public static function css(): string
    {
        return <<<'CSS'
.vis-wrap{position:relative;margin:-24px -24px 18px;height:168px;overflow:hidden;border-bottom:1px solid color-mix(in srgb,var(--c) 14%,var(--line));
  background:radial-gradient(260px 160px at 80% 0%,color-mix(in srgb,var(--c) 22%,transparent),transparent 70%),linear-gradient(160deg,var(--c2),color-mix(in srgb,var(--c2) 40%,#fff))}
.b-hero .vis-wrap{height:250px;margin:-124px -34px 22px}
.b-hero .v{zoom:1.3}.b-hero .v-shot,.b-hero .v-map,.b-hero .v-graph{zoom:1}
.feat.dk .vis-wrap{background:radial-gradient(260px 160px at 80% 0%,color-mix(in srgb,var(--c) 30%,transparent),transparent 70%),linear-gradient(160deg,#1d232d,#161a22);border-color:rgba(255,255,255,.07)}
.card.hasvis .wm,.card.hasvis.b-hero::after{display:none}
@media(max-width:760px){.b-hero .vis-wrap{margin:-124px -26px 18px;height:220px}}
.card.hasvis p{display:-webkit-box;-webkit-line-clamp:4;-webkit-box-orient:vertical;overflow:hidden}.card.hasvis.b-hero p{-webkit-line-clamp:5}
.b-hero.hasvis{padding-top:124px}
.b-hero.hasvis .ctop{top:auto;bottom:auto;position:static;margin-bottom:10px}
.v{position:absolute;inset:0;display:flex;flex-direction:column;justify-content:center;align-items:center;gap:8px;padding:16px 18px;font-size:12.5px;color:var(--ink)}
.feat.dk .v{color:#e8ecf2}
.v .src,.v .vbadge,.v small{font-size:11px}
/* Bildschirmfoto im Handyrahmen */
.v-shot{padding:0;justify-content:flex-start}.v-shot img{width:62%;max-width:240px;height:290px;object-fit:cover;border-radius:22px 22px 0 0;border:6px solid #1c2129;border-bottom:0;margin-top:22px;box-shadow:0 18px 40px -16px rgba(0,0,0,.45);transition:transform .6s cubic-bezier(.2,.7,.2,1)}
.b-hero .v-shot img{height:330px;max-width:260px}.card:hover .v-shot img{transform:translateY(-10px)}
/* Chat */
.v-chat{align-items:stretch}.v-chat .bq{align-self:flex-end;max-width:85%;background:var(--c);color:#fff;padding:7px 11px;border-radius:14px 14px 4px 14px;font-weight:600;animation:vpop .5s both}
.v-chat .ba{align-self:flex-start;max-width:88%;background:#fff;border:1px solid var(--line);padding:7px 11px;border-radius:14px 14px 14px 4px;position:relative;min-height:30px;color:#2b303b}
.v-chat .ba span{animation:vfadein .4s 1.4s both}.v-chat .ba .vdots{position:absolute;left:12px;top:11px;display:flex;gap:3px;animation:vfadeout .2s 1.3s both}
.v-chat .ba .vdots b{width:5px;height:5px;border-radius:50%;background:var(--c);animation:vblink 1s infinite}.v-chat .ba .vdots b:nth-child(2){animation-delay:.15s}.v-chat .ba .vdots b:nth-child(3){animation-delay:.3s}
.v-chat .ba.re{font-size:22px;padding:2px 10px;animation:vpop .5s .8s both}
.v-chat .srcs{display:flex;gap:5px;flex-wrap:wrap;animation:vfadein .4s 1.8s both}.v-chat .src{background:#fff;border:1px solid var(--line);border-radius:99px;padding:2px 8px;color:var(--mut)}
.feat.dk .v-chat .src{background:#232a35;border-color:rgba(255,255,255,.1);color:#c3cad6}
/* Zeilen */
.v-rows{align-items:stretch;gap:5px}.v-rows .r{display:flex;justify-content:space-between;gap:10px;align-items:center;background:#fff;border:1px solid var(--line);border-radius:12px;padding:8px 11px;color:#2b303b;animation:vslidein .5s both}
.v-rows .r:nth-child(2){animation-delay:.12s}.v-rows .r:nth-child(3){animation-delay:.24s}
.v-rows .r span{color:var(--mut);font-size:11.5px}.v-rows .r.on{border-color:var(--c);box-shadow:0 0 0 3px color-mix(in srgb,var(--c) 18%,transparent)}.v-rows .r.on span{color:var(--c);font-weight:700}
.v-rows .r.warn span{color:#c27a00;font-weight:700}.v-rows .r.off span{color:#d64545;font-weight:700}
/* Schritte */
.v-steps ul{list-style:none;margin:0;padding:0;display:grid;gap:7px;width:100%}.v-steps li{display:flex;gap:9px;align-items:center;background:#fff;border:1px solid var(--line);border-radius:12px;padding:7px 10px;color:#2b303b;animation:vslidein .45s calc(var(--i)*.35s) both}
.v-steps li i{width:16px;height:16px;border-radius:50%;background:var(--c);flex:none;position:relative}.v-steps li i::after{content:"✓";position:absolute;inset:0;color:#fff;font-size:10px;font-style:normal;display:grid;place-items:center}
.v-steps li.w i{background:#f2a541}.v-steps li.w i::after{content:"!"}
/* Formular */
.v-form{align-items:stretch;gap:5px}.v-form .ft{font-weight:800;font-size:13px}.v-form label{display:grid;gap:2px;font-size:10.5px;color:var(--mut)}
.v-form .in{background:#fff;border:1px solid var(--line);border-radius:10px;padding:5px 10px;color:#2b303b;font-size:12.5px;display:flex;align-items:center;overflow:hidden;white-space:nowrap}
.v-form .caret{display:inline-block;width:1.5px;height:14px;background:var(--c);margin-left:2px;animation:vblink 1s steps(1) infinite}
.v-form .vbtn{align-self:flex-end;background:var(--c);color:#fff;border-radius:10px;padding:6px 14px;font-weight:700;animation:vpulse 2.4s infinite}
/* Umschalter */
.v-seg .seg{position:relative;display:grid;grid-template-columns:repeat(3,1fr);background:#fff;border:1px solid var(--line);border-radius:14px;padding:4px;width:90%}
.v-seg .seg span{position:relative;z-index:1;text-align:center;padding:8px 0;font-weight:700;color:#2b303b}
.v-seg .knob{position:absolute;top:4px;bottom:4px;left:4px;width:calc((100% - 8px)/3);border-radius:10px;background:color-mix(in srgb,var(--c) 22%,#fff);border:1.5px solid var(--c);animation:knob 6s infinite}
@keyframes knob{0%,25%{transform:translateX(100%)}33%,58%{transform:translateX(0)}66%,92%{transform:translateX(200%)}100%{transform:translateX(100%)}}
.v-seg small{color:var(--mut)}
/* Chips */
.v-chips{flex-direction:row;flex-wrap:wrap;justify-content:center}.v-chips span{background:#fff;border:1px solid var(--line);border-radius:99px;padding:6px 12px;font-weight:700;color:#2b303b;animation:chipon 4s calc(var(--i)*1s) infinite}
@keyframes chipon{0%,20%{background:var(--c);color:#fff;border-color:var(--c)}25%,100%{}}
/* Kacheln */
.v-tiles{display:grid;grid-template-columns:repeat(2,1fr);gap:8px;width:100%}.v-tiles div{background:#fff;border:1px solid var(--line);border-radius:14px;padding:10px;display:flex;gap:8px;align-items:center;color:#2b303b;font-weight:700;animation:vpop .45s calc(var(--i)*.12s) both}.v-tiles b{font-size:18px}
/* Rollen */
.v-roles .ring{position:relative;width:260px;height:136px}.v-roles .ring span{position:absolute;background:#fff;border:1px solid var(--line);border-radius:99px;padding:4px 10px;font-weight:700;color:#2b303b;white-space:nowrap;
  transform:translate(-50%,-50%);animation:roleon 5s calc(var(--i)*1s) infinite}
.v-roles .me{position:absolute;left:50%;top:52%;transform:translate(-50%,-50%);width:44px;height:44px;border-radius:14px;background:var(--c);color:#fff;font-weight:900;display:grid;place-items:center;box-shadow:0 8px 20px -8px var(--c)}
@keyframes roleon{0%,18%{background:var(--c);color:#fff;border-color:var(--c)}22%,100%{}}
/* Gerät */
.v-device .vph{width:96px;height:130px;border-radius:20px;border:5px solid #1c2129;background:#fff;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px;box-shadow:0 16px 30px -14px rgba(0,0,0,.4)}
.v-device .vchip{width:34px;height:34px;border-radius:9px;background:var(--c);position:relative;animation:vpulse 2.4s infinite}.v-device .vchip i{position:absolute;inset:9px;border:2px solid #fff;border-radius:4px}
.v-device .vph span{font-size:10px;font-weight:700;background:var(--c2);color:var(--c);border-radius:99px;padding:1px 7px}
.v-device .vbadge{position:absolute;right:16%;top:22%;background:#fff;border:1px solid var(--line);border-radius:99px;padding:4px 10px;font-weight:800;color:var(--c);animation:vpop .5s .6s both}
/* Scan */
.v-scan .code{position:relative;display:flex;gap:3px;height:70px;background:#fff;padding:10px 14px;border-radius:10px;border:1px solid var(--line)}.v-scan .code i{background:#1c2129;display:block}
.v-scan .laser{position:absolute;left:4px;right:4px;height:2px;background:#ff3b30;box-shadow:0 0 10px #ff3b30;top:10px;animation:laser 2s ease-in-out infinite alternate}
@keyframes laser{to{top:76px}}
.v-scan .warn{background:#fdecea;color:#c0392b;border:1px solid #f5c2bc;font-weight:800;border-radius:10px;padding:5px 10px;animation:vpop .5s 1.2s both}
/* Wissensnetz */
.v-graph svg{width:100%;height:100%}.v-graph line{stroke:var(--c);stroke-opacity:.35;stroke-width:1.5;stroke-dasharray:200;stroke-dashoffset:200;animation:vdraw 1.2s calc(var(--i)*.12s) forwards}
.v-graph circle{fill:var(--c);animation:vglow 3s calc(var(--i)*.3s) infinite}
@keyframes vglow{0%,100%{opacity:.55}50%{opacity:1}}
/* Zusammenführen */
.v-merge{flex-direction:row;gap:10px}.v-merge span{background:#fff;border:1px solid var(--line);border-radius:99px;padding:6px 12px;font-weight:700;color:#2b303b}
.v-merge .va{animation:mergeL 4s infinite}.v-merge .b{animation:mergeR 4s infinite}.v-merge .vmm{position:absolute;background:var(--c);color:#fff;border-color:var(--c);opacity:0;animation:mergeM 4s infinite}.v-merge .vmm i{font-style:normal;opacity:.8}
@keyframes mergeL{0%,30%{transform:none;opacity:1}55%,100%{transform:translateX(50%);opacity:0}}@keyframes mergeR{0%,30%{transform:none;opacity:1}55%,100%{transform:translateX(-50%);opacity:0}}
@keyframes mergeM{0%,50%{opacity:0;transform:scale(.8)}60%,90%{opacity:1;transform:scale(1)}100%{opacity:0}}
/* Kontrolle */
.v-review{flex-direction:row;gap:14px}.v-review .doc{width:70px;height:92px;background:#fff;border:1px solid var(--line);border-radius:8px;padding:10px 8px;display:grid;gap:6px;align-content:start}
.v-review .doc i{display:block;height:5px;border-radius:3px;background:#dfe3ea}.v-review .doc i.x{background:#f5b7b1;animation:fixit 3s 1s infinite}.v-review .doc i.s{width:60%}
@keyframes fixit{0%,40%{background:#f5b7b1}55%,100%{background:color-mix(in srgb,var(--c) 45%,#fff)}}
.v-review ul{list-style:none;margin:0;padding:0;display:grid;gap:5px}.v-review li{background:#fff;border:1px solid var(--line);border-radius:9px;padding:4px 8px;color:#2b303b;animation:vslidein .4s both}
.v-review li:nth-child(2){animation-delay:.3s}.v-review li.f{animation-delay:.6s;color:#c27a00}
.v-review .ok{position:absolute;right:14px;top:12px;background:var(--c);color:#fff;border-radius:99px;padding:3px 10px;font-weight:800;animation:vpop .5s 1.2s both}
/* Freigabe */
.v-approve .ap{width:92%;background:#fff;border:1px solid var(--line);border-radius:14px;padding:10px 12px;display:grid;gap:3px;color:#2b303b;box-shadow:0 12px 26px -16px rgba(0,0,0,.35)}
.v-approve .ap span{color:var(--mut)}.v-approve small{color:var(--c);font-weight:700}
.v-approve .bt{display:flex;justify-content:flex-end;gap:6px;margin-top:4px}.v-approve .gh{padding:5px 10px;color:var(--mut);font-weight:700}.v-approve .go{background:var(--c);color:#fff;border-radius:9px;padding:5px 12px;font-weight:800;animation:vpulse 2.4s infinite}
/* Vormachen */
.v-rec .vwin{width:80%;height:100px;background:#fff;border:1px solid var(--line);border-radius:12px;padding:12px;display:grid;gap:8px;align-content:start}.v-rec .vwin i{height:9px;border-radius:5px;background:#e6e9ef}.v-rec .vwin i.vhl{background:color-mix(in srgb,var(--c) 40%,#fff);width:55%}
.v-rec .path{position:absolute;inset:20px 30px;width:calc(100% - 60px);height:calc(100% - 40px)}.v-rec .path path{fill:none;stroke:var(--c);stroke-width:2;stroke-dasharray:4 5;opacity:.7}
.v-rec .cur{position:absolute;font-size:18px;color:#1c2129;offset-path:path("M50 110 C 90 40, 140 120, 190 60");animation:cur 4s ease-in-out infinite}
@keyframes cur{from{offset-distance:0%}to{offset-distance:100%}}
.recb{position:absolute;left:14px;top:12px;background:#fdecea;color:#d64545;border-radius:99px;padding:2px 9px;font-weight:800;font-size:11px;animation:vblink 1.4s infinite}
/* Fingerabdruck */
.v-finger svg{width:110px;height:100px}.v-finger path{fill:none;stroke:var(--c);stroke-width:3;stroke-linecap:round;stroke-dasharray:120;stroke-dashoffset:120;animation:vdraw 1.6s calc(var(--i)*.18s) infinite alternate}
.v-finger span{font-weight:700;background:#fff;border:1px solid var(--line);border-radius:99px;padding:4px 10px;color:#2b303b}
/* Preise */
.v-prices{align-items:stretch;gap:5px}.v-prices .r{display:flex;justify-content:space-between;background:#fff;border:1px solid var(--line);border-radius:10px;padding:6px 10px;color:#2b303b;animation:vslidein .4s both}
.v-prices .r.best{border-color:var(--c);color:var(--c);font-weight:800}.v-prices .r:nth-child(3){animation-delay:.6s}.v-prices svg{height:34px;width:100%}.v-prices polyline{fill:none;stroke:var(--c);stroke-width:2.5;stroke-dasharray:300;stroke-dashoffset:300;animation:vdraw 2s .4s forwards}
/* Sprechen */
.v-wave .bars{display:flex;gap:4px;align-items:center;height:70px}.v-wave .bars i{width:5px;border-radius:3px;background:var(--c);height:20%;animation:vwv 1.1s calc(var(--i)*-.09s) ease-in-out infinite}
@keyframes vwv{0%,100%{height:15%}50%{height:90%}}.v-wave span{font-weight:700;background:#fff;border:1px solid var(--line);border-radius:14px;padding:5px 11px;color:#2b303b}
.v-trans{align-items:stretch;gap:6px}.v-trans div{background:#fff;border:1px solid var(--line);border-radius:10px;padding:6px 10px;color:#2b303b;animation:vslidein .45s calc(var(--i)*.7s + .3s) both}.v-trans div b{color:var(--c);margin-right:8px;font-family:ui-monospace,monospace}
.v-trans .j{background:var(--c);color:#fff;border-color:var(--c);font-weight:700}.v-trans .recb{position:static;align-self:flex-start}
/* Dateien */
.v-files{flex-direction:row;gap:10px}.v-files div{width:56px;height:72px;border-radius:9px;background:#fff;border:1px solid var(--line);position:relative;box-shadow:0 10px 20px -14px rgba(0,0,0,.4);animation:vpop .5s calc(var(--i)*.15s) both}
.v-files div b{position:absolute;left:-6px;bottom:10px;background:var(--c);color:#fff;font-size:11px;padding:2px 6px;border-radius:5px}
.v-files div::before{content:"";position:absolute;left:10px;right:10px;top:12px;height:30px;background:repeating-linear-gradient(#e2e5eb 0 4px,transparent 4px 9px)}
/* Diagramm */
.v-bars .ch{display:flex;gap:7px;align-items:flex-end;height:80px;width:80%}.v-bars .ch i{flex:1;border-radius:6px 6px 2px 2px;background:linear-gradient(var(--c),color-mix(in srgb,var(--c) 55%,#fff));height:var(--h);transform-origin:bottom;animation:vgrow .7s calc(var(--i)*.1s) both}
@keyframes vgrow{from{transform:scaleY(0)}}.v-bars .tb{display:flex;gap:6px}.v-bars .tb span{background:#fff;border:1px solid var(--line);border-radius:8px;padding:2px 8px;color:#2b303b}
/* Karte */
.v-map{padding:0}.v-map svg{position:absolute;inset:0;width:100%;height:100%}.v-map .g line{stroke:color-mix(in srgb,var(--c) 18%,transparent);stroke-width:1}
.v-map .lake{fill:color-mix(in srgb,#3b82f6 25%,transparent)}.v-map .rt{fill:none;stroke:#e4572e;stroke-width:4;stroke-linecap:round;stroke-dasharray:420;stroke-dashoffset:420;animation:vdraw 2.4s .3s forwards}
.v-map .vpt{stroke:#fff;stroke-width:3}.v-map .s{fill:#2e9d5b}.v-map .e{fill:#d64545;animation:vpop .4s 2.6s both}
.v-map .vst{position:absolute;left:12px;bottom:10px;display:flex;gap:6px}.v-map .vst span{background:#fff;border:1px solid var(--line);border-radius:8px;padding:3px 8px;font-weight:800;color:#2b303b;animation:vpop .4s 2.4s both}
/* Bilder */
.v-imgs{flex-direction:row;gap:10px}.v-imgs div{width:78px;height:96px;border-radius:14px;box-shadow:0 12px 24px -14px rgba(0,0,0,.45);animation:vpop .5s both}
.v-imgs .i1{background:linear-gradient(160deg,#ffd29d,#ff7a59 60%,#6c4ab6);transform:rotate(-6deg)}.v-imgs .i2{background:radial-gradient(circle at 30% 30%,#c6f1e0,#3f8f6b);animation-delay:.15s}
.v-imgs .i3{position:relative;background:linear-gradient(200deg,#9ad0ff,#3b5bdb);transform:rotate(6deg);animation-delay:.3s}.v-imgs .i3 span{position:absolute;right:6px;bottom:6px;background:#fff;color:#1c2129;font-weight:900;font-size:10px;padding:1px 5px;border-radius:4px}
/* Zukunft */
.v-quad .qg{display:grid;grid-template-columns:1fr 1fr;gap:6px;width:80%}.v-quad .qg div{background:#fff;border:1px solid var(--line);border-radius:10px;padding:10px 6px;text-align:center;font-weight:800;color:#2b303b;animation:vpop .45s calc(var(--i)*.15s) both}
.v-quad .qg div:nth-child(4){background:var(--c);color:#fff;border-color:var(--c)}.v-quad .ax{display:none}
.v-radar svg{width:100%;height:100%}.v-radar .c{fill:none;stroke:var(--c);stroke-opacity:.3}.v-radar .sw{transform-origin:110px 70px;animation:vspin 4s linear infinite}.v-radar .sw path{fill:color-mix(in srgb,var(--c) 25%,transparent)}
.v-radar circle:not(.c){fill:var(--c);animation:vglow 2s calc(var(--i)*.4s) infinite}
.v-hor svg{width:100%;height:110px}.v-hor path{fill:none;stroke-width:4;stroke-linecap:round;stroke-dasharray:300;stroke-dashoffset:300;animation:vdraw 2s forwards}.v-hor .h1{stroke:#9aa3b2}.v-hor .h2{stroke:var(--c);animation-delay:.4s}.v-hor .h3{stroke:#e4572e;animation-delay:.8s}
.v-hor .lb{display:flex;justify-content:space-between;width:90%;font-weight:700;color:var(--mut)}
.v-delphi{align-items:stretch;gap:5px}.v-delphi div{display:grid;grid-template-columns:22px 1fr 40px;align-items:center;gap:8px}.v-delphi div i{height:8px;border-radius:5px;background:linear-gradient(90deg,var(--c) var(--v),#e6e9ef var(--v));animation:vslidein .5s calc(var(--i)*.12s) both}.v-delphi span{font-weight:800;color:var(--mut)}
/* Ziele, Teilaufgaben */
.v-goal{align-items:stretch;gap:7px}.v-goal b{font-size:13.5px}.v-goal .pb{height:10px;border-radius:6px;background:#e6e9ef;overflow:hidden}.v-goal .pb i{display:block;height:100%;width:66%;background:var(--c);border-radius:6px;animation:vfill 1.6s both}
@keyframes vfill{from{width:0}}.v-goal ul{list-style:none;margin:0;padding:0;display:grid;gap:4px}.v-goal li{background:#fff;border:1px solid var(--line);border-radius:9px;padding:4px 9px;color:#2b303b}.v-goal li.d{text-decoration:line-through;color:var(--mut)}
.v-fan svg{width:100%;height:110px}.v-fan path{fill:none;stroke:var(--c);stroke-width:2;stroke-opacity:.6;stroke-dasharray:500;stroke-dashoffset:500;animation:vdraw 2s forwards}.v-fan circle{fill:var(--c)}.v-fan circle.vpt{animation:vglow 1.4s infinite}
/* Glocke, Kostüme */
.v-bell{flex-direction:row;gap:12px}.v-bell .b{position:relative;font-size:34px;animation:ring2 3s infinite}.v-bell .b i{position:absolute;right:-6px;top:-2px;background:#e4572e;color:#fff;font-size:10px;font-style:normal;font-weight:800;border-radius:99px;padding:1px 5px}
@keyframes ring2{0%,80%,100%{transform:rotate(0)}84%{transform:rotate(14deg)}88%{transform:rotate(-12deg)}92%{transform:rotate(8deg)}}
.v-bell .ls{display:grid;gap:5px}.v-bell .ls span{background:#fff;border:1px solid var(--line);border-radius:10px;padding:5px 9px;color:#2b303b;animation:vslidein .4s both}.v-bell .ls span:nth-child(2){animation-delay:.2s}.v-bell .ls span:nth-child(3){animation-delay:.4s}
.v-cos{flex-direction:row;flex-wrap:wrap;gap:8px}.v-cos span{width:46px;height:46px;border-radius:14px;background:#fff;border:1px solid var(--line);display:grid;place-items:center;font-size:24px;animation:vbob 2.4s calc(var(--i)*.2s) ease-in-out infinite}
@keyframes vbob{50%{transform:translateY(-6px)}}
/* Geräte, Schalter, Profile */
.v-sync{flex-direction:row;gap:0}.v-sync .dv{background:#fff;border:1px solid var(--line);border-radius:14px;display:grid;place-items:center;font-weight:800;color:#2b303b;box-shadow:0 12px 24px -16px rgba(0,0,0,.4)}
.v-sync .vmac{width:110px;height:72px}.v-sync .vph{width:58px;height:96px;border-radius:14px;font-size:10px;letter-spacing:.02em}.v-sync .vln{width:80px;height:3px;background:repeating-linear-gradient(90deg,var(--c) 0 8px,transparent 8px 16px);background-size:32px 3px;animation:vdash 1s linear infinite;position:relative}
.v-sync .vln b{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);background:#fff;border:1px solid var(--line);border-radius:50%;width:30px;height:30px;display:grid;place-items:center;font-size:13px}
.v-tog{align-items:stretch;gap:6px}.v-tog .tg{display:flex;justify-content:space-between;align-items:center;background:#fff;border:1px solid var(--line);border-radius:10px;padding:6px 10px;color:#2b303b}
.v-tog .tg i{width:30px;height:17px;border-radius:99px;background:#d5d9e0;position:relative}.v-tog .tg i::after{content:"";position:absolute;left:2px;top:2px;width:13px;height:13px;border-radius:50%;background:#fff;transition:left .3s}
.v-tog .tg i.on{background:var(--c)}.v-tog .tg i.on::after{left:15px}.v-tog small{color:var(--mut);text-align:right}
.v-prof{flex-direction:row;gap:10px;flex-wrap:wrap}.v-prof .pc{background:#fff;border:1px solid var(--line);border-radius:14px;padding:9px 11px;display:grid;gap:2px;color:#2b303b;width:42%;animation:vpop .45s both}
.v-prof .pc.b{animation-delay:.2s}.v-prof .pc span{color:var(--mut);font-family:ui-monospace,monospace;font-size:11px}.v-prof small{width:100%;text-align:center;font-weight:700;color:var(--c)}
.v-mcp{flex-direction:row;gap:0}.v-mcp .n{background:var(--c);color:#fff;font-weight:900;border-radius:14px;padding:14px 16px}.v-mcp .n.o{background:#1c2129}
.v-mcp .ar{width:90px;display:grid;gap:10px}.v-mcp .ar i{height:3px;background:repeating-linear-gradient(90deg,var(--c) 0 8px,transparent 8px 16px);background-size:32px 3px;animation:vdash 1s linear infinite}.v-mcp .ar i.b{animation-direction:reverse;background-image:repeating-linear-gradient(90deg,#1c2129 0 8px,transparent 8px 16px)}
.v-undo .tl{display:flex;gap:18px;align-items:center;position:relative}.v-undo .tl::before{content:"";position:absolute;left:0;right:0;height:3px;background:#d5d9e0}.v-undo .tl i{position:relative;width:14px;height:14px;border-radius:50%;background:#fff;border:3px solid #b8bfcb}
.v-undo .tl i.c{border-color:var(--c);background:var(--c);box-shadow:0 0 0 5px color-mix(in srgb,var(--c) 22%,transparent);animation:vpulse 2s infinite}.v-undo span{font-weight:800;color:var(--c);background:#fff;border:1px solid var(--line);border-radius:99px;padding:4px 11px}
.v-gauge{align-items:stretch;gap:7px}.v-gauge .g{display:grid;grid-template-columns:36px 1fr;align-items:center;gap:8px;font-weight:800;color:var(--mut)}
.v-gauge .g i{height:10px;border-radius:6px;background:linear-gradient(90deg,var(--c) var(--v),#e6e9ef var(--v));animation:vslidein .6s both}.v-gauge b{background:#fff;border:1px solid var(--line);border-radius:10px;padding:6px 9px;color:#2b303b;font-size:11.5px}
/* gemeinsame Animationen */
@keyframes vpop{from{opacity:0;transform:scale(.85)}}@keyframes vfadein{from{opacity:0}}@keyframes vfadeout{to{opacity:0}}@keyframes vslidein{from{opacity:0;transform:translateY(8px)}}
@keyframes vblink{50%{opacity:.25}}@keyframes vspin{to{transform:rotate(360deg)}}@keyframes vdraw{to{stroke-dashoffset:0}}@keyframes vpulse{0%,100%{box-shadow:0 0 0 0 color-mix(in srgb,var(--c) 45%,transparent)}50%{box-shadow:0 0 0 7px transparent}}
@keyframes vdash{to{background-position:32px 0}}
.feat.dk .v-rows .r,.feat.dk .v-steps li,.feat.dk .v-form .in,.feat.dk .v-seg .seg,.feat.dk .v-chips span,.feat.dk .v-tiles div,.feat.dk .v-roles .ring span,.feat.dk .v-review li,.feat.dk .v-review .doc,.feat.dk .v-approve .ap,
.feat.dk .v-rec .vwin,.feat.dk .v-finger span,.feat.dk .v-prices .r,.feat.dk .v-wave span,.feat.dk .v-trans div:not(.j),.feat.dk .v-files div,.feat.dk .v-bars .tb span,.feat.dk .v-map .vst span,.feat.dk .v-quad .qg div:not(:nth-child(4)),
.feat.dk .v-goal li,.feat.dk .v-bell .ls span,.feat.dk .v-cos span,.feat.dk .v-sync .dv,.feat.dk .v-tog .tg,.feat.dk .v-prof .pc,.feat.dk .v-undo span,.feat.dk .v-gauge b,.feat.dk .v-merge span:not(.vmm),.feat.dk .v-chat .ba:not(.re),.feat.dk .v-device .vbadge,.feat.dk .v-scan .code{
  background:#222935;border-color:rgba(255,255,255,.1);color:#e8ecf2}
.feat.dk .v-scan .code i{background:#e8ecf2}
@media(prefers-reduced-motion:reduce){.v *{animation:none!important}}
CSS;
    }
}
