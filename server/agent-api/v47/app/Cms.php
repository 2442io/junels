<?php
/**
 * Mini-CMS der Webseite: Texte der Startseite, Footer und Rechtsseiten (Impressum, Datenschutz, Nutzungsbedingungen)
 * im Browser bearbeiten – unter /admin/cms, nur für Admins (dieselben wie in der Weiche unter /control).
 * Gespeichert wird im Speicher der App (site.json), nie im Versionsordner; leere Felder zeigen den Standardtext.
 */
final class Cms
{
    /** Rechtsseiten: Kennung => [Pfad de, Pfad en, Titel de, Titel en] */
    public const PAGES = [
        'imprint' => ['/impressum', '/en/imprint', 'Impressum', 'Imprint'],
        'privacy' => ['/datenschutz', '/en/privacy', 'Datenschutzerklärung', 'Privacy Policy'],
        'terms' => ['/nutzungsbedingungen', '/en/terms', 'Nutzungsbedingungen', 'Terms of Service'],
    ];

    /** Felder der Startseite, die das CMS überschreiben darf: Schlüssel => [Bezeichnung, mehrzeilig?, wird roh ausgegeben?] */
    public const FIELDS = [
        'title' => ['Seitentitel (Browser-Tab, Suchergebnis)', false, false],
        'desc' => ['Meta-Beschreibung (80–160 Zeichen)', true, false],
        'h1a' => ['Überschrift, Zeile 1', false, true],
        'h1b' => ['Überschrift, Zeile 2 (farbig)', false, true],
        'lead' => ['Einleitung unter der Überschrift', true, true],
        'pill' => ['„Neu“-Zeile', false, true],
        'about_def' => ['„Was ist Belvin?“ – Definitionssatz', true, false],
        'about_name' => ['„Was ist Belvin?“ – Satz zum Namen', false, false],
        'foot' => ['Footer: Kurzbeschreibung', false, false],
        'copyright' => ['Footer: Copyright-Zeile (%s = Jahr)', false, false],
        'contact' => ['Footer: Kontakt-E-Mail (leer = nicht anzeigen)', false, false],
    ];

    /**
     * Stammdaten: einmal eintragen, überall einsetzen – im Text als {{name}}.
     * Schlüssel => [Bezeichnung, Beispiel, Pflicht?, je Sprache?]. Leere Pflichtangaben erscheinen als [Platzhalter],
     * Zeilen mit einer leeren freiwilligen Angabe entfallen.
     */
    public const VARS = [
        'firma' => ['Firma / Name mit Rechtsform', 'Muster GmbH', true, false],
        'strasse' => ['Straße und Hausnummer', 'Mustergasse 1', true, false],
        'ort' => ['PLZ und Ort', '1010 Wien', true, false],
        'email' => ['E-Mail-Adresse', 'hallo@belvin.ai', true, false],
        'telefon' => ['Telefon', '+43 1 234 56 78', false, false],
        'uid' => ['UID-Nummer', 'ATU12345678', false, false],
        'firmenbuch' => ['Firmenbuchnummer und -gericht', 'FN 123456a, Handelsgericht Wien', false, false],
        'gegenstand' => ['Unternehmensgegenstand', 'Entwicklung von Software', false, true],
        'behoerde' => ['Aufsichtsbehörde / Kammer', 'Magistratisches Bezirksamt …, Wirtschaftskammer Wien', false, true],
        'hosting' => ['Hosting-Anbieter mit Sitz', 'Beispiel Hosting GmbH, Wien', true, false],
        'logdauer' => ['Speicherdauer der Server-Protokolle', 'höchstens 14 Tage', true, true],
    ];

    private static ?array $data = null;

    /** Wert einer Stammdaten-Angabe ('' = nicht eingetragen). Angaben je Sprache fallen auf Deutsch zurück. */
    public static function v(string $key, string $lang = 'de'): string
    {
        $x = self::data()['vars'][$key] ?? '';
        if (is_array($x)) $x = (string)($x[$lang] ?? '') !== '' ? $x[$lang] : ($x['de'] ?? '');
        return is_string($x) ? trim($x) : '';
    }

    /** Setzt {{name}} ein. Leere Pflichtangabe → [Bezeichnung]; Zeile mit leerer freiwilliger Angabe und leer gewordene Abschnitte entfallen. */
    public static function fill(string $text, string $lang): string
    {
        $out = [];
        foreach (explode("\n", str_replace(["\r\n", "\r"], "\n", $text)) as $line) {
            if (!str_contains($line, '{{')) { $out[] = $line; continue; }
            $drop = false;
            $line = preg_replace_callback('/\{\{\s*([a-z_]+)\s*\}\}/', function ($m) use ($lang, &$drop) {
                $def = self::VARS[$m[1]] ?? null;
                if ($def === null) return $m[0];
                $val = self::v($m[1], $lang);
                if ($val !== '') return $val;
                if (!$def[2]) { $drop = true; return ''; }
                return '[' . $def[0] . ']';
            }, $line);
            if (!$drop) $out[] = $line;
        }
        // Überschrift, unter der nichts mehr steht, fällt weg
        $res = [];
        $n = count($out);
        for ($i = 0; $i < $n; $i++) {
            if (preg_match('/^#{2,3}\s/', $out[$i])) {
                $j = $i + 1;
                while ($j < $n && trim($out[$j]) === '') $j++;
                if ($j >= $n || preg_match('/^#{2,3}\s/', $out[$j])) continue;
            }
            $res[] = $out[$i];
        }
        return implode("\n", $res);
    }

    /** Rechtstext, wie er angezeigt wird: Text aus dem CMS (oder Standard) mit eingesetzten Stammdaten. */
    public static function legalShown(string $page, string $lang): string
    {
        return self::fill(self::legalText($page, $lang), $lang);
    }

    public static function data(): array
    {
        if (self::$data !== null) return self::$data;
        $f = Api::storage() . '/site.json';
        $j = is_file($f) ? json_decode((string)@file_get_contents($f), true) : null;
        return self::$data = is_array($j) ? $j : [];
    }

    /** Gespeicherter Text oder null (leer = Standard). */
    public static function get(string $key, string $lang): ?string
    {
        $v = self::data()['texts'][$key][$lang] ?? null;
        return is_string($v) && trim($v) !== '' ? $v : null;
    }

    /** Zeitpunkt der letzten Änderung im CMS (0 = nie). */
    public static function updated(): int { return (int)(self::data()['updated'] ?? 0); }

    /** Überschreibt die Standardtexte der Startseite mit dem, was im CMS steht. */
    public static function apply(array $L, string $lang): array
    {
        foreach (self::FIELDS as $k => [, , $raw]) {
            $v = self::get($k, $lang);
            if ($v === null) continue;
            $L[$k] = $raw ? htmlspecialchars($v, ENT_QUOTES) : $v;
        }
        return $L;
    }

    /** Darf diese Person die Webseite bearbeiten? Rolle „admin“ im SSO oder als Admin der Weiche eingetragen. */
    public static function isAdmin(array $u): bool
    {
        $roles = array_map('strtolower', array_map('strval', (array)($u['app_roles'] ?? [])));
        if (in_array('admin', $roles, true)) return true;
        $email = strtolower((string)($u['email'] ?? ''));
        if ($email === '' || !class_exists('Weiche')) return false;
        try {
            $f = Weiche::data('control.json');
            $c = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
            return is_array($c) && in_array($email, array_map('strtolower', (array)($c['admins'] ?? [])), true);
        } catch (Throwable $e) {
            return false;
        }
    }

    // ───────────────────────── Formatierung ─────────────────────────

    /** Fett, kursiv und Links in einer Zeile – alles andere wird maskiert. */
    public static function inline(string $s): string
    {
        $s = htmlspecialchars($s, ENT_QUOTES);
        $s = preg_replace_callback('#\[([^\]\n]+)\]\(((?:https?://|mailto:|/)[^\s)]*)\)#u', function ($m) {
            $ext = str_starts_with($m[2], 'http');
            return '<a href="' . $m[2] . '"' . ($ext ? ' rel="noopener"' : '') . '>' . $m[1] . '</a>';
        }, $s);
        $s = preg_replace('#\*\*(.+?)\*\*#su', '<strong>$1</strong>', $s);
        $s = preg_replace('#(?<![\w*])\*(\S[^*\n]*?)\*(?![\w*])#u', '<em>$1</em>', $s);
        // nackte Adressen und E-Mail-Adressen anklickbar
        $s = preg_replace('#(?<![">=/\w@])(https?://[^\s<]+[^\s<.,;:!?)])#u', '<a href="$1" rel="noopener">$1</a>', $s);
        $s = preg_replace('#(?<![\w.:/>"])([\w.+-]+@[\w-]+(?:\.[\w-]+)+)#u', '<a href="mailto:$1">$1</a>', $s);
        return nl2br($s, false);
    }

    /** Absätze, „## Überschrift“, Listen mit „- “ oder „1. “. */
    public static function block(string $s): string
    {
        $s = trim(str_replace(["\r\n", "\r"], "\n", $s), "\n");
        $out = '';
        foreach (preg_split("#\n\s*\n#", $s) as $para) {
            $lines = explode("\n", $para);
            if (preg_match('/^(#{2,3})\s+(.+)$/', $lines[0], $m)) {
                $out .= (strlen($m[1]) === 2 ? '<h2>' : '<h3>') . self::inline($m[2]) . (strlen($m[1]) === 2 ? '</h2>' : '</h3>');
                array_shift($lines);
                if (!$lines) continue;
            }
            $ul = $lines && count(array_filter($lines, fn($l) => preg_match('#^\s*[-•*]\s+#u', $l))) === count($lines);
            $ol = $lines && count(array_filter($lines, fn($l) => preg_match('#^\s*\d+[.)]\s+#', $l))) === count($lines);
            if ($ul || $ol) {
                $tag = $ul ? 'ul' : 'ol';
                $out .= "<$tag>";
                foreach ($lines as $l) $out .= '<li>' . self::inline(preg_replace('#^\s*(?:[-•*]|\d+[.)])\s+#u', '', $l)) . '</li>';
                $out .= "</$tag>";
            } else {
                $out .= '<p>' . self::inline(implode("\n", $lines)) . '</p>';
            }
        }
        return $out;
    }

    /** Stehen im Text noch Platzhalter in eckigen Klammern („[Adresse]“)? Solche Seiten bleiben aus Suchmaschinen heraus. */
    public static function hasPlaceholder(string $s): bool
    {
        return (bool)preg_match('/\[[^\]\n]{2,}\](?!\()/u', $s);
    }

    // ───────────────────────── Standardtexte der Rechtsseiten ─────────────────────────

    public static function legalText(string $page, string $lang): string
    {
        return self::get($page, $lang) ?? self::legalDefault($page, $lang);
    }

    public static function legalDefault(string $page, string $lang): string
    {
        $en = $lang === 'en';
        if ($page === 'imprint') return $en ? <<<'T'
## Media owner and publisher
Belvin is a brand of 2442.io.
{{firma}}
{{strasse}}
{{ort}}, Austria

## Contact
E-mail: {{email}}
Phone: {{telefon}}

## Company details
VAT number: {{uid}}
Company register: {{firmenbuch}}
Object of the business: {{gegenstand}}
Supervisory authority / chamber: {{behoerde}}

## Disclosure pursuant to § 25 Austrian Media Act
Basic orientation: information about the Belvin app and its features.

## Liability for content and links
We compile the content of this website with care, but cannot guarantee that it is complete, correct and up to date. This website links to external sites; their operators alone are responsible for their content.

## Copyright
Texts, graphics and the Belvin figure are protected by copyright. Use beyond private purposes requires our consent.
T : <<<'T'
## Medieninhaber und Herausgeber
Belvin ist eine Marke der 2442.io.
{{firma}}
{{strasse}}
{{ort}}, Österreich

## Kontakt
E-Mail: {{email}}
Telefon: {{telefon}}

## Unternehmensdaten
UID-Nummer: {{uid}}
Firmenbuch: {{firmenbuch}}
Unternehmensgegenstand: {{gegenstand}}
Aufsichtsbehörde / Kammer: {{behoerde}}

## Offenlegung gemäß § 25 MedienG
Grundlegende Richtung: Informationen über die App Belvin und ihre Funktionen.

## Haftung für Inhalte und Links
Die Inhalte dieser Webseite werden mit Sorgfalt erstellt. Für Vollständigkeit, Richtigkeit und Aktualität übernehmen wir keine Gewähr. Diese Webseite verweist auf externe Seiten; für deren Inhalte sind ausschließlich die jeweiligen Betreiber verantwortlich.

## Urheberrecht
Texte, Grafiken und die Belvin-Figur sind urheberrechtlich geschützt. Eine Nutzung über den privaten Gebrauch hinaus braucht unsere Zustimmung.
T;
        if ($page === 'privacy') return $en ? <<<'T'
## Who is responsible
Belvin is a brand of 2442.io.
{{firma}}, {{strasse}}, {{ort}}, Austria · E-mail: {{email}}

## The short version
- The Belvin app runs on your device. Chats, documents, memory and settings stay there.
- This website uses no tracking, no advertising and no analytics cookies.
- Data only reaches our server if you sign in and switch on sync – and then encrypted with a password only you know.

## Visiting this website
When you open the site, our hosting provider processes technical data needed to deliver it: IP address, time, requested page, browser identifier. Legal basis: our legitimate interest in secure and stable operation (Art. 6 (1) (f) GDPR).
Hosting provider: {{hosting}}. Server logs are kept for {{logdauer}}.
The site loads no fonts, scripts or images from third parties.

## The app
The language model, speech recognition and voice run on your device. Belvin only goes online when you allow it – for web research, web tasks or a cloud model.
If you use a cloud model or your own server, your request goes directly from your device to that provider, with the key you entered yourself. The provider's privacy terms apply there.
Downloads of the app come from GitHub (GitHub, Inc., USA); GitHub processes your IP address when you download.

## Account and sync (optional)
If you sign in, we process the data of your sign-in: your user ID, e-mail address and name from the single sign-on, plus the devices you connected and the time of the last sync. Legal basis: performance of the contract (Art. 6 (1) (b) GDPR).
Synced content (chats, settings, knowledge) is encrypted on your device before upload. We cannot read it.
Your signed-in devices send usage figures such as the number of chats and tokens used; they are shown only to you in your account. You can switch this off in the app settings.
A cookie is set only when you sign in. It keeps you signed in and is not used for tracking.

## Shared chats and feedback
A chat you share is encrypted in your browser or app; the key is in the part of the link after “#” and never reaches our server. Feedback you send from the app is stored in your account until you delete it.

## How long we keep data
Account and sync data are kept until you delete them in your account (“Reset”) or ask us to.

## Your rights
You have the right to access, rectification, erasure, restriction, data portability and objection. Write to {{email}}. You can also lodge a complaint with the Austrian Data Protection Authority (dsb.gv.at).
T : <<<'T'
## Verantwortlicher
Belvin ist eine Marke der 2442.io.
{{firma}}, {{strasse}}, {{ort}}, Österreich · E-Mail: {{email}}

## Das Wichtigste in Kürze
- Die Belvin-App läuft auf deinem Gerät. Chats, Dokumente, Gedächtnis und Einstellungen bleiben dort.
- Diese Webseite nutzt kein Tracking, keine Werbung und keine Analyse-Cookies.
- Auf unseren Server kommen Daten nur, wenn du dich anmeldest und den Abgleich einschaltest – und dann verschlüsselt mit einem Passwort, das nur du kennst.

## Besuch dieser Webseite
Beim Aufruf verarbeitet unser Hosting-Anbieter technische Daten, die für die Auslieferung nötig sind: IP-Adresse, Zeitpunkt, aufgerufene Seite, Browser-Kennung. Rechtsgrundlage ist unser berechtigtes Interesse an einem sicheren und stabilen Betrieb (Art. 6 Abs. 1 lit. f DSGVO).
Hosting-Anbieter: {{hosting}}. Server-Protokolle werden {{logdauer}} gespeichert.
Die Seite lädt keine Schriften, Skripte oder Bilder von Dritten.

## Die App
Sprachmodell, Spracherkennung und Stimme laufen auf deinem Gerät. Ins Internet geht Belvin nur mit deiner Freigabe – für Web-Recherche, Web-Aufgaben oder ein Cloud-Modell.
Nutzt du ein Cloud-Modell oder einen eigenen Server, geht deine Anfrage direkt von deinem Gerät an diesen Anbieter, mit dem Schlüssel, den du selbst eingetragen hast. Dort gelten die Datenschutzbestimmungen des Anbieters.
Die Downloads der App kommen von GitHub (GitHub, Inc., USA); beim Herunterladen verarbeitet GitHub deine IP-Adresse.

## Konto und Abgleich (freiwillig)
Meldest du dich an, verarbeiten wir die Daten deiner Anmeldung: Benutzerkennung, E-Mail-Adresse und Name aus dem Single Sign-on, dazu die verbundenen Geräte und den Zeitpunkt des letzten Abgleichs. Rechtsgrundlage ist die Vertragserfüllung (Art. 6 Abs. 1 lit. b DSGVO).
Abgeglichene Inhalte (Chats, Einstellungen, Wissen) werden vor dem Hochladen auf deinem Gerät verschlüsselt. Wir können sie nicht lesen.
Deine angemeldeten Geräte senden Nutzungskennzahlen wie Anzahl der Chats und verbrauchte Tokens; sie werden nur dir in deinem Konto angezeigt. Du kannst das in den Einstellungen der App abschalten.
Ein Cookie wird nur bei der Anmeldung gesetzt. Es hält dich angemeldet und dient nicht dem Tracking.

## Geteilte Chats und Feedback
Ein geteilter Chat wird in deinem Browser bzw. in der App verschlüsselt; der Schlüssel steht im Teil des Links hinter „#“ und erreicht unseren Server nie. Feedback, das du aus der App sendest, liegt in deinem Konto, bis du es löschst.

## Speicherdauer
Konto- und Abgleichsdaten bleiben gespeichert, bis du sie in deinem Konto löschst („Zurücksetzen“) oder uns dazu aufforderst.

## Deine Rechte
Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung, Datenübertragbarkeit und Widerspruch. Schreib an {{email}}. Außerdem kannst du dich bei der österreichischen Datenschutzbehörde beschweren (dsb.gv.at).
T;
        return $en ? <<<'T'
## Scope
These terms apply to the use of the Belvin app and this website. Provider: Belvin, a brand of 2442.io, {{firma}}, {{strasse}}, {{ort}}, Austria.

## What Belvin is
Belvin is an AI agent that runs language models on your device and, with your permission, works on the web, in files and in your calendar. The app is free of charge. Cloud models and your own servers are optional; you use them with your own access and at your own cost.

## Your responsibility
- Answers come from AI models and can be wrong or out of date. Check important results – especially on health, law, taxes and money. Belvin does not replace professional advice.
- Binding actions such as sending, booking or paying only happen after you confirm them. You are responsible for what you confirm.
- Use Belvin only within the law and do not infringe the rights of others.
- Keep your sync password safe. We cannot restore encrypted data without it.

## Availability
We aim to keep the website, sign-in and sync available, but do not promise uninterrupted operation. We may develop the app further, change or discontinue features.

## Liability
We are liable without limitation for intent and gross negligence and for personal injury. For slight negligence we are liable only for breaches of essential obligations and limited to the foreseeable damage. Mandatory consumer rights remain unaffected.

## Rights
The app, its texts, graphics and the Belvin figure remain with us. You receive a simple, non-transferable right to use the app. Your content belongs to you.

## Changes and applicable law
We may adapt these terms; the current version is on this page. Austrian law applies, excluding its conflict-of-law rules. For consumers, the mandatory provisions of their country of residence remain in force. Place of jurisdiction for businesses is Vienna.
T : <<<'T'
## Geltungsbereich
Diese Bedingungen gelten für die Nutzung der Belvin-App und dieser Webseite. Anbieter: Belvin, eine Marke der 2442.io, {{firma}}, {{strasse}}, {{ort}}, Österreich.

## Was Belvin ist
Belvin ist ein KI-Agent, der Sprachmodelle auf deinem Gerät ausführt und mit deiner Freigabe im Web, in Dateien und im Kalender arbeitet. Die App ist kostenlos. Cloud-Modelle und eigene Server sind freiwillig; du nutzt sie mit deinem eigenen Zugang und auf eigene Kosten.

## Deine Verantwortung
- Antworten stammen von KI-Modellen und können falsch oder veraltet sein. Prüfe wichtige Ergebnisse – besonders bei Gesundheit, Recht, Steuern und Geld. Belvin ersetzt keine fachliche Beratung.
- Verbindliche Aktionen wie Senden, Buchen oder Bezahlen passieren erst nach deiner Bestätigung. Für das, was du bestätigst, bist du verantwortlich.
- Nutze Belvin nur im Rahmen der Gesetze und verletze keine Rechte anderer.
- Bewahre dein Sync-Passwort sicher auf. Ohne es können wir verschlüsselte Daten nicht wiederherstellen.

## Verfügbarkeit
Wir bemühen uns, Webseite, Anmeldung und Abgleich verfügbar zu halten, sagen aber keinen unterbrechungsfreien Betrieb zu. Wir dürfen die App weiterentwickeln, Funktionen ändern oder einstellen.

## Haftung
Wir haften unbeschränkt für Vorsatz und grobe Fahrlässigkeit sowie für Personenschäden. Bei leichter Fahrlässigkeit haften wir nur für die Verletzung wesentlicher Pflichten und begrenzt auf den vorhersehbaren Schaden. Zwingende Verbraucherrechte bleiben unberührt.

## Rechte
Die App, ihre Texte, Grafiken und die Belvin-Figur bleiben bei uns. Du erhältst ein einfaches, nicht übertragbares Recht, die App zu nutzen. Deine Inhalte gehören dir.

## Änderungen und anwendbares Recht
Wir dürfen diese Bedingungen anpassen; die aktuelle Fassung steht auf dieser Seite. Es gilt österreichisches Recht unter Ausschluss der Verweisungsnormen. Für Verbraucher bleiben die zwingenden Bestimmungen ihres Wohnsitzstaates bestehen. Gerichtsstand für Unternehmer ist Wien.
T;
    }

    // ───────────────────────── Bearbeiten im Browser ─────────────────────────

    private static function guard(string $here): array
    {
        Api::ssoInit();
        $u = Sso::guard($here);
        if (!self::isAdmin($u)) {
            http_response_code(403);
            Api::page('Kein Zugriff', '<p>Die Webseite dürfen nur Admins bearbeiten – dieselben, die unter <code>/control</code> eingetragen sind.</p>'
                . '<p class="muted">Angemeldet als ' . htmlspecialchars((string)($u['email'] ?? '')) . '.</p>');
        }
        return $u;
    }

    public static function adminPage(string $here, string $base, bool $saved = false): never
    {
        $u = self::guard($here);
        $h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES);
        $csrf = Api::csrfFor((string)$u['sub']);
        $de = Site::defaults('de'); $en = Site::defaults('en');
        $field = function (string $key, string $label, bool $multi, string $defDe, string $defEn, int $rows = 3) use ($h) {
            $o = '<div class="cf"><label>' . $h($label) . '</label><div class="cols">';
            foreach (['de' => $defDe, 'en' => $defEn] as $l => $def) {
                $val = self::get($key, $l) ?? '';
                $name = 't[' . $key . '][' . $l . ']';
                $ph = $h(mb_substr($def, 0, 4000));
                $o .= '<div><span class="lg">' . strtoupper($l) . '</span>' . ($multi
                    ? '<textarea name="' . $name . '" rows="' . $rows . '" placeholder="' . $ph . '">' . $h($val) . '</textarea>'
                    : '<input name="' . $name . '" value="' . $h($val) . '" placeholder="' . $ph . '">') . '</div>';
            }
            return $o . '</div></div>';
        };
        $home = '';
        foreach (self::FIELDS as $k => [$label, $multi]) {
            $home .= $field($k, $label, $multi, html_entity_decode((string)($de[$k] ?? ''), ENT_QUOTES), html_entity_decode((string)($en[$k] ?? ''), ENT_QUOTES));
        }
        $legal = '';
        foreach (self::PAGES as $k => [$pde, $pen, $tde]) {
            $open = [];
            foreach (['de', 'en'] as $l) if (self::hasPlaceholder(self::legalShown($k, $l))) $open[] = strtoupper($l);
            $legal .= '<div class="cf"><label>' . $h($tde) . ' <a class="small" href="' . $h($base . $pde) . '" target="_blank" rel="noopener">ansehen</a>'
                . ($open ? ' <span class="warn">Es fehlen noch Stammdaten oder es stehen Platzhalter in [eckigen Klammern] im Text (' . implode(', ', $open) . ') – solange steht die Seite auf „noindex“</span>' : '') . '</label><div class="cols">';
            foreach (['de', 'en'] as $l) {
                $legal .= '<div><span class="lg">' . strtoupper($l) . '</span><textarea name="t[' . $k . '][' . $l . ']" rows="18">' . $h(self::legalText($k, $l)) . '</textarea></div>';
            }
            $legal .= '</div></div>';
        }
        $vars = '';
        foreach (self::VARS as $k => [$label, $ex, $must, $perLang]) {
            $raw = self::data()['vars'][$k] ?? '';
            $head = '<label>' . $h($label) . ($must ? '' : ' <span class="opt">freiwillig</span>') . ' <code>{{' . $k . '}}</code></label>';
            if ($perLang) {
                $vars .= '<div class="cf">' . $head . '<div class="cols">';
                foreach (['de', 'en'] as $l) {
                    $val = is_array($raw) ? (string)($raw[$l] ?? '') : ($l === 'de' ? (string)$raw : '');
                    $vars .= '<div><span class="lg">' . strtoupper($l) . '</span><input name="v[' . $k . '][' . $l . ']" value="' . $h($val) . '" placeholder="' . $h($l === 'de' ? $ex : '') . '"></div>';
                }
                $vars .= '</div></div>';
            } else {
                $vars .= '<div class="cf">' . $head . '<div class="cols one"><div><input name="v[' . $k . ']" value="' . $h(is_string($raw) ? $raw : '') . '" placeholder="' . $h($ex) . '"></div></div></div>';
            }
        }
        $upd = self::updated();
        $body = '<div class="hello"><span class="eyebrow">Webseite</span><h1>Inhalte bearbeiten</h1>'
            . '<p class="muted">Leere Felder zeigen den Standardtext (grau im Feld). Formatierung in den Rechtstexten: <code>{{name}}</code> für Stammdaten, <code>## Überschrift</code>, Listen mit <code>- </code>, '
            . '<code>**fett**</code>, <code>[Linktext](https://…)</code>. '
            . ($upd ? 'Zuletzt gespeichert: ' . date('d.m.Y H:i', $upd) . '.' : 'Noch nichts gespeichert.') . '</p></div>'
            . ($saved ? '<p class="ok">Gespeichert – die Webseite zeigt die neuen Texte sofort.</p>' : '')
            . '<form method="post" action="' . $h($base . '/admin/cms') . '"><input type="hidden" name="csrf" value="' . $csrf . '">'
            . '<div class="sec"><div class="sh"><h2>Stammdaten</h2><span class="muted small">Einmal eintragen – alle Rechtsseiten, der Footer und die strukturierten Daten setzen sie ein. '
            . 'Im Text steht dafür z. B. <code>{{email}}</code>. Zeilen mit einer leeren freiwilligen Angabe entfallen.</span></div><div class="card">' . $vars . '</div></div>'
            . '<div class="sec"><div class="sh"><h2>Rechtsseiten</h2></div><div class="card">' . $legal . '</div></div>'
            . '<div class="sec"><div class="sh"><h2>Startseite und Footer</h2></div><div class="card">' . $home . '</div></div>'
            . '<p class="savebar"><button>Speichern</button> <a href="' . $h($base . '/admin') . '">Zurück zum Konto</a> · <a href="' . $h($base . '/de') . '" target="_blank" rel="noopener">Webseite ansehen</a></p></form>'
            . '<style>.cf{padding:14px 0;border-top:1px solid var(--line)}.cf:first-child{border-top:0;padding-top:0}.cf>label{display:block;font-weight:650;margin-bottom:8px}'
            . '.cols{display:grid;grid-template-columns:1fr 1fr;gap:12px}.cols>div{position:relative}.lg{position:absolute;right:10px;top:8px;font-size:11px;font-weight:700;color:var(--mut)}'
            . '.cols input,.cols textarea{width:100%;font:15px/1.5 inherit;padding:10px 12px;border:1px solid var(--line);border-radius:12px;background:#fff;color:var(--ink);resize:vertical}'
            . '.cols textarea{font-family:ui-monospace,Menlo,monospace;font-size:13.5px}.warn{display:block;font-weight:500;font-size:13px;color:#b45309;margin-top:4px}'
            . '.ok{background:var(--mint2);color:#0b6b4f;padding:10px 14px;border-radius:12px;font-weight:600}.savebar{position:sticky;bottom:0;background:rgba(255,250,243,.94);padding:14px 0;margin:0}'
            . '.savebar button{background:var(--ink);color:#fff;border:0;border-radius:12px;padding:12px 22px;font:600 15px/1 inherit;cursor:pointer}'
            . '.cols.one{grid-template-columns:1fr}.opt{font-weight:500;font-size:12px;color:var(--mut);border:1px solid var(--line);border-radius:99px;padding:1px 8px}.cf>label code{font-weight:500;font-size:12.5px;color:var(--mut)}'
            . '@media(max-width:760px){.cols{grid-template-columns:1fr}}</style>';
        Api::page('Webseite bearbeiten', $body, true, true);
    }

    public static function save(string $here, string $base): never
    {
        $u = self::guard($here);
        if (!hash_equals(Api::csrfFor((string)$u['sub']), (string)($_POST['csrf'] ?? ''))) Api::fail(403, 'Ungültiges Formular – Seite neu laden');
        $in = is_array($_POST['t'] ?? null) ? $_POST['t'] : [];
        $vin = is_array($_POST['v'] ?? null) ? $_POST['v'] : [];
        $clean = fn($v) => is_string($v) ? mb_substr(trim(preg_replace('/\s+/u', ' ', $v)), 0, 300) : '';
        $keys = array_merge(array_keys(self::FIELDS), array_keys(self::PAGES));
        $who = (string)($u['email'] ?? $u['sub']);
        Api::store('site.json', function (array $all) use ($in, $vin, $clean, $keys, $who) {
            foreach (self::VARS as $k => [, , , $perLang]) {
                if ($perLang) {
                    $val = array_filter(['de' => $clean($vin[$k]['de'] ?? ''), 'en' => $clean($vin[$k]['en'] ?? '')], fn($x) => $x !== '');
                } else {
                    $val = $clean($vin[$k] ?? '');
                }
                if ($val === '' || $val === []) unset($all['vars'][$k]); else $all['vars'][$k] = $val;
            }
            foreach ($keys as $k) {
                foreach (['de', 'en'] as $l) {
                    $v = $in[$k][$l] ?? '';
                    $v = is_string($v) ? trim(str_replace(["\r\n", "\r"], "\n", $v)) : '';
                    if (strlen($v) > 60000) $v = substr($v, 0, 60000);
                    // Rechtstext, der dem Standard entspricht, wird nicht gespeichert – so kommen Verbesserungen des Standards weiter an
                    if (isset(self::PAGES[$k]) && $v === trim(self::legalDefault($k, $l))) $v = '';
                    if ($v === '') unset($all['texts'][$k][$l]); else $all['texts'][$k][$l] = $v;
                }
                if (empty($all['texts'][$k])) unset($all['texts'][$k]);
            }
            $all['updated'] = time();
            $all['by'] = $who;
            return $all;
        });
        header('Location: ' . $base . '/admin/cms?ok=1', true, 303);
        exit;
    }
}
