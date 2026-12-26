# Weiche 1.5.2 – Versionsverwaltung für blastified, snaff und Junels

**Ein Paket für beide Apps.** Der Code ist identisch; worin sich die Apps unterscheiden (Name, Präfix
der Konstanten und Cookies, Health-Pfad, Asset-Ordner, Kanal-Pfade, Versionserkennung), steht im
App-Profil `weiche/app.php`:

| App | `weiche/app.php` | Konfiguration je Kanal |
|---|---|---|
| **blastified** | **keine** anlegen (Standardwerte = blastified) | `env/beispiel-blastified/*.env.example` |
| **snaff** | `weiche/app.snaff.php` → als `weiche/app.php` speichern | `env/beispiel-snaff/*.env.example` |

Die Vorlagen nach `env/prod.env`, `env/q.env`, `env/t.env` kopieren und ausfüllen
(Kommentare immer in eigene Zeilen, nie hinter einen Wert).

```
<app>/                     ← alle Domains der App zeigen hierher
├─ index.php  cron.php     Einstieg (bindet die Version global ein)
├─ .htaccess  .user.ini    alles an die Weiche, interne Ordner gesperrt
├─ weiche/                 Weiche, Versionsverwaltung (/control), SSO-Client, app.php (nur snaff)
├─ data/                   channels.json, Verlauf, Zugang (legt die Weiche selbst an)
├─ env/                    prod.env, q.env, t.env
├─ shared/<kanal>/         storage/ und sso/ je Kanal
└─ versions/vNN/           reiner Code – nach dem Hochladen unverändert
```

| | blastified | snaff |
|---|---|---|
| Kanal-Pfade | `/_q/`, `/_t/` | `/q/`, `/t/` (und `/_q/`, `/_t/`) |
| Health der App | `/_b2s/health` | `/_snaff/health` |
| Versions-ZIP | `brand2social-vNN.zip` (Nummer aus `B2S_VERSION`) | `snaff_vNNN.zip` (Nummer aus `SNAFF_CODE_VERSION`) |
| Datenbank je Kanal | eigene Datenbank | eine Datenbank, `DB_PREFIX` geo_ / q_geo_ / t_geo_ |
| Notzugang im Passwort-Manager | `notzugang@blastified.ai` | `notzugang@snaff.ai` |

## Neu in 1.5.2 – Update-Quelle umgezogen

- Updates für die Belvin-Installation kommen aus dem öffentlichen Repo `2442io/belvin`. Nennt `data/app.php` noch die alte Adresse, lenkt `updates_moved` in `weiche/app.junels.php` um – von Hand ist nichts zu ändern.
- blastified, snaff: unverändert.

## Neu in 1.5.1 – SSO-Client 1.3.1

- `sso-client.php` auf **1.3.1**: Server-zu-Server-Aufrufe (Token, Schlüssel, Kopplung) gehen zuerst über **IPv4**
  und erst bei einem Verbindungsfehler noch einmal über IPv6 – viele Hoster (u. a. easyname) erreichen die
  eigene IPv6-Adresse nicht, dann scheiterte die Anmeldung mit „Anmeldung gerade nicht möglich“.
- Fehlermeldungen im Server-Log nennen jetzt den genauen cURL-Fehler.
- Update: in /control → „Weiche aktualisieren“ (oder per FTP nur `weiche/sso-client.php` ersetzen).
  Kopplung, Anmeldungen und `data/` bleiben unverändert.

## Neu in 1.5.0 – Updates direkt aus /control holen

- Neuer Bereich **„Updates von GitHub“** über „Neue Version hochladen“. Er zeigt die neueste App-Version und Weiche aus der Update-Liste und holt sie mit einem Klick („Holen“, optional direkt auf T; „Weiche aktualisieren“).
- **Quelle fest im App-Profil:** `'updates' => 'https://github.com/…/releases/download/aktuell/updates.json'`. Fehlt der Eintrag in `data/app.php`, liest die Weiche ihn aus `weiche/app.<name>.php`. Ohne Eintrag gibt es den Bereich nicht (blastified, snaff unverändert).
- **Sicherheit:** nur https, nur github.com und dessen Download-Server, nur Dateien aus demselben Release-Ordner wie die Liste, jede Datei mit SHA-256. Holen und Weiche-Update zählen wie Hochladen (bei „2FA nötig“ nur mit zweitem Faktor) und stehen im Verlauf.
- **Weiche-Update:** Getauscht wird nur `weiche/`; `data/`, `env/`, `versions/`, `shared/` bleiben. Die alte Weiche wird nach `data/weiche-alt-…` gesichert (die letzten drei bleiben). Danach ein Selbsttest: `/_weiche/health` muss die neue Nummer melden und `/control` ohne PHP-Fehler antworten. Sonst springt die Weiche sofort zurück. „Zurück auf …“ holt die letzte Sicherung.
- **Notfall per FTP:** Ordner `weiche/` löschen und den neuesten `data/weiche-alt-…` in `weiche/` umbenennen.
- Voraussetzung: PHP-Erweiterungen `curl` und `zip`; der Server muss github.com erreichen dürfen.

## Neu in 1.4.1 – App-Profil geht beim Update nicht mehr verloren

Bis 1.4.0 lag das App-Profil nur in `weiche/app.php`. Wurde beim Update der ganze Ordner `weiche/` ersetzt,
fehlte es – die Weiche fiel still auf blastified zurück (Titel „blastified“, CSS aus `assets/` statt `app/assets/`
→ Seiten ohne Layout, falscher Health-Pfad, andere Cookies).

- Die Weiche sucht das Profil jetzt zuerst in **`data/app.php`** (bleibt beim Ersetzen von `weiche/` erhalten), dann in `weiche/app.php`.
- Fehlt beides, aber die Versionen sind snaff-Versionen, nimmt sie automatisch `weiche/app.snaff.php` und zeigt in /control einen Hinweis.
- **snaff:** `weiche/app.snaff.php` einmal nach `data/app.php` kopieren. blastified: weiterhin keine Profil-Datei.

## Neu in 1.4.0 – Abnahme-Tests

Jede Version bekommt eine **Abnahme-Ampel** (grün ✓ · gelb ! · rot ✕), sichtbar unter „Versionen“ und in den Kanal-Karten.

**Code-Prüfung (statisch)** – automatisch nach dem Hochladen, erneut mit „Prüfen“. Die Version wird dabei nicht ausgeführt.
- Syntax aller PHP-Dateien (rot bei Fehlern)
- verbotene Dateien in der Version: `.env`, `.git/`, `*.sql`, Backups, Schlüsseldateien (rot)
- Zugangsdaten im Code: Anthropic/OpenAI/AWS/Google/GitHub/Slack/Stripe-Schlüssel, private Keys (rot)
- gefährliche Aufrufe **neu gegenüber der Vorversion**: `eval`, `exec`, `shell_exec`, `system`, `unserialize`, `$_GET` in SQL/echo … (gelb – ansehen)
- app-eigene Muster aus `weiche/app.php` → `audit_patterns` (snaff: `onclick` mit `esc()` statt `jsAttr()`)
- Versionsnummer im Code = Ordnername; Hinweis, ob ein `SECURITY-REVIEW.md` beiliegt

**Live-Test** – automatisch nach jedem Umschalten, erneut mit „Live-Test“ in der Kanal-Karte. Prüft den Kanal über HTTP wie ein Besucher (T/Q über den Zugangs-Link):
- Startseite: HTTP 200, Antwortzeit (Server-Timing), keine PHP-Meldungen in der Ausgabe
- Sicherheits-Header: nosniff, Clickjacking-Schutz, Referrer-Policy, COOP, HSTS (unter HTTPS); kein `X-Powered-By`
- 15 interne Pfade gesperrt (`.env`, `env/`, `data/`, `versions/`, `weiche/`, `shared/`, `.git` …)
- Health der App
- app-eigene Proben aus `weiche/app.php` → `live_probes` (snaff: JSON-Endpunkte gültig, Sandbox und Moderation lehnen fremde Anfragen ab …)

**Sperren:** Rot bei der Code-Prüfung sperrt das Umschalten auf Q und Prod. Für Prod braucht die Version
außerdem einen Live-Test auf Q, der nicht rot ist. Beides lässt sich bewusst mit „trotzdem“ übergehen –
das steht dann im Verlauf. Zurückschalten (Rollback) ist nie gesperrt. Ergebnisse: `data/abnahme/vNN.json`.

Außerdem entfernt die Weiche ab 1.4.0 den Header `X-Powered-By`.

**Update auf 1.4.0:** `weiche/` ersetzen (neu: `Abnahme.php`). Bei snaff `weiche/app.php` durch die neue
`app.snaff.php` ersetzen (enthält `audit_patterns` und `live_probes`), bei blastified weiterhin keine `app.php`.

## Update einer bestehenden Installation (1.2.4 / 1.3.x / 1.4.0 → 1.4.1)

`index.php`, `cron.php` und `weiche/` (Weiche.php, Control.php, control.js, control.css,
sso-client.php) ersetzen. `data/`, `env/`, `shared/`, `versions/` nicht anfassen. Bei snaff
`weiche/app.php` behalten bzw. aus `app.snaff.php` anlegen; bei blastified **keine** `app.php`.

## Ersteinrichtung

1. Datenbank sichern. Paket in einen neuen Ordner hochladen.
2. `weiche/app.php` (nur snaff) und `env/<kanal>.env` anlegen (siehe oben).
3. Domains (Prod, www., q., t.) mit SSL auf den Ordner zeigen lassen.
4. `/control` öffnen → Ersteinrichtung mit dem Schlüssel aus `data/install-key.txt`.
5. /control → Domains zuordnen; erste Version als ZIP hochladen und zuweisen.
6. SSO einmal je Domain koppeln: `https://<domain>/sso.php` (Rücksprung fest `…/sso.php?sso=callback`).
7. Cron: `php /pfad/zu/<app>/cron.php prod` (alle 5 Min.; q/t nur bei Bedarf).
8. Prüfen: `/_weiche/health` und der Health-Pfad der App.

**snaff zusätzlich:** Google-OAuth-Rücksprünge `https://q.snaff.ai/oauth/gsc/callback` und
`https://t.snaff.ai/oauth/gsc/callback` ergänzen. Beim Umzug werden angemeldete Nutzer einmal
abgemeldet (Sitzungen liegen jetzt in `shared/prod/storage`).
**blastified zusätzlich:** Inhalt von `storage/` der bisherigen Version nach `shared/prod/storage/`.

## Neue Version ausrollen

1. /control → **Neue Version hochladen** → `<app>-vNN.zip` wählen (so wie geliefert, Ordner `vNNN/`).
   Die Weiche prüft Pfade und Inhalt, liest die Versionsnummer aus `app/index.php`
   (`SNAFF_CODE_VERSION`) und entpackt nach `versions/vNNN`. `.env`, `.sso`, `storage/`,
   `app/lang/cache/` und Datenbank-Dateien werden ausgelassen.
   Mit „danach direkt auf T aktivieren“ läuft sie sofort auf T.
2. Auf `t.<domain>` testen. Passt alles: **T → Q**, abnehmen, dann **Q → Prod**.
3. Probleme? **„Zurück auf vNNN“** – sofort, ohne Datenverlust.

Jedes Aktivieren prüft vorher die Version mit Konfiguration und Datenbank des Ziel-Kanals
(`app/health.php`): Syntax aller PHP-Dateien, PHP-Version und Erweiterungen, Speicher beschreibbar,
Datenbank erreichbar – und führt offene Migrationen aus. Schlägt etwas fehl, wird **nicht** umgeschaltet.
Auf Prod geht nur, was vorher auf Q war (bewusst übergehbar mit Rückfrage).

**Vorschau:** In der Versionsliste „Vorschau“ wählen → nur du siehst 2 Stunden lang auf der echten
Domain eine andere Version; unten links steht „Vorschau vNNN · beenden“.

**Löschen:** Aktive Versionen und die letzten zwei Rückfall-Ziele je Kanal sind gesperrt.
## T und Q vor Suchmaschinen verstecken

- **Zugangsschutz (Standard):** T und Q sehen nur Admins (nach dem Öffnen von /control, 12 Std.) und wer
  den **Zugangs-Link** der Kanal-Karte öffnet (`…/?zugang=…`). Alle anderen – auch Bots – bekommen 403.
- **Immer, auch wenn öffentlich:** `X-Robots-Tag: noindex`, `<meta name="robots" content="noindex">`,
  eigene `robots.txt` mit `Disallow: /`. snaff liefert auf T/Q kein `sitemap.xml`, `llms.txt`, `ai.txt`
  und keinen IndexNow-Schlüssel aus.
- **Prod:** `robots.txt` (von snaff) sperrt zusätzlich `/q/`, `/t/`, `/_q/`, `/_t/` und `/control`.
- Erreichbar bleiben `/_snaff/health` (Monitoring), Favicons und `/assets/…`.
## Wartungsmodus

Pro Kanal in /control (Kanal-Karte → „Wartungsmodus“): Wartungsseite (HTTP 503, DE/EN), Hinweis und
voraussichtliches Ende frei wählbar, Admins und Tester-Link (`…/?wartung=…`) kommen durch, Cron pausiert
(Standard). Notfall per FTP: in `data/channels.json` beim Kanal `"maintenance": {"on": false}` setzen.
snaffs eigener Wartungsschalter im Admin (Datenbank) funktioniert weiterhin – je Kanal getrennt.
## Zugang

- Anmeldung mit dem SSO der Domain. Zugriff haben Konten mit der SSO-Rolle `admin` und die E-Mails unter
  „Zugang“. Im snaff-Admin führt der Reiter **Versions** direkt hierher.
- Optional: Umschalten/Hochladen/Löschen nur mit zweitem Faktor.
- **Notzugang**, falls das SSO nicht erreichbar ist: Passwort aus der Einrichtung, max. 5 Versuche je
  15 Minuten, gilt 30 Minuten. Zurücksetzen: `data/control.json` per FTP löschen.
## Für Notfälle per FTP

- Version eines Kanals hart umstellen: `data/channels.json` bearbeiten (`"prod": {"version": "v566"}`).
- Fehler der Weiche bzw. abgestürzter Versionen: `data/weiche.log`. Verlauf: `data/history.jsonl`.

## Für App-Entwicklung

- **Datenbank nur erweitern** (Migrationen `app/migrations/NNNN_name.php`), nie umbenennen/löschen in
  derselben Version – sonst funktioniert der Rollback nicht.
- **Dateien nur in den Kanal-Speicher** schreiben (`<PRÄFIX>_STORAGE`), nie in den Versionsordner.
- **Keine `.env`** im ZIP. Versionsnotizen als `## Neu in vNN` in `README.md` der Version.
- Die Weiche setzt `<PRÄFIX>_CHANNEL`, `_STORAGE`, `_ENV_FILE`, `_BASE`, `_SSO_FILE`, `_SSO_STATE`,
  `_SSO_URL`, `_CONTROL_URL`, `_CRON_CLI`, `_WEICHE`, `_ACTIVE_VERSION`, `_NOINDEX` (Präfix aus `app.php`).
- Neue App anbinden: eigenes `weiche/app.php` nach dem Muster von `app.snaff.php`.

## Änderungen

- **1.3.2:** Version wird im **globalen** Bereich eingebunden (`Weiche::route()`, `Weiche::cliFile()`)
  – nötig für Apps mit globalen Variablen (snaff zeigte vorher rohe Übersetzungsschlüssel).
  `Weiche::run()`/`cli()` bleiben für alte Einstiege. Ein Paket für blastified und snaff.
- **1.3.1:** Festes Benutzerfeld je App beim Notzugang (Passwort-Manager trennt die Einträge).
- **1.3.0:** App-Profil `weiche/app.php`, Kanal-Pfade `/q/`, `/t/`.
