# Belvin Agent-API (v28: Webseite – Funktionen als Bento-Raster, dunkle Abschnitte, Wischen am Handy)

Speicher für die Belvin-App (Abgleich zwischen Geräten) hinter der Weiche 1.4.x – mit SSO-Anmeldung,
eigenem Bereich je Person und Datenschutz-Stufen in der App. Alles, was gespeichert wird, verschlüsselt
die App vorher auf dem Gerät (Sync-Passwort); Server und SSO sehen nur unlesbare Blöcke.

Nur Klar-URLs, keine Parameter in Adressen:

| Adresse | Zweck |
|---|---|
| `GET /` | Info (JSON): Version, SSO an/aus – im Browser eine Startseite mit Link zum Konto |
| `GET /_junels/health` | Gesundheits-Check (Monitoring, Weiche) |
| `GET /login` | Anmelde-Seite im Browser (zeigt den SSO-Status) |
| `GET /login/app/<prüfwert>` | App-Anmeldung: SSO → zurück in die App per `junels://sso/<code>` |
| `POST /token` | Einmal-Code + geheimer Prüfwert → Zugangs-Token (JSON: `code`, `verifier`) |
| `GET /login/<port>` | Ältere Apps: SSO → `http://127.0.0.1:<port>/sso/<token>` |
| `POST /sync` | Abgleich (JSON: `token`, `account`, `since`, `items`) |
| `POST /whoami` | Name und E-Mail zum Token |
| `POST /logout` | Token ungültig machen |
| `POST /library` | Team-Bibliothek (ab v24): Skills/Plugins teilen – `op` = list, publish (name, description, kind, zip Base64), get (id), remove (id, nur eigene) |
| `POST /wipe` | Zurücksetzen anfordern: schickt einen Bestätigungslink per E-Mail (ab v5) |
| `GET/POST /admin/bestaetigen/<code>` | Link aus der E-Mail: mit SSO derselben Person öffnen, dann „Jetzt zurücksetzen“ |
| `POST /status` | Konto-Übersicht für die App (JSON): Geräte, Daten je Kategorie, Anmeldungen |
| `GET /admin` | Konto-Übersicht im Browser (SSO): Geräte, Daten, Anmeldungen, Abmelden, alles löschen |
| `POST /admin/…` | Aktionen der Konto-Seite (mit Formular-Schutz): `loeschen`, `abmelden/<id>`, `geraet-entfernen/<id>` |

Daten liegen im Kanal-Speicher (`shared/<kanal>/storage/junels/`), nie im Versionsordner.

## Neu in v63

- Startseite: Standup mit dem Team (Ziel, eigene Stimmen, Entscheidungen, Nachlesen), neues Bild

## Neu in v62

- Startseite: Agents austauschen, bearbeiten und klonen, auch die Leitung

## Neu in v61

- Startseite: In der Team-Grafik sitzen die Figuren der Agents statt Nummern, neue Punkte „Jeder Agent hat ein Gesicht“ und „Findet Widersprüche“, neues Bild vom Team-Ergebnis

## Neu in v60

Neue Bilder: Die Seiten am Mac und Tablet nutzen die volle Breite.

## Neu in v59

Agents duplizieren und Rückfrage vor dem Löschen in den Texten.

## Neu in v58

Dashboard umgedreht (Text und Bilder), neue Karte „Agents anlegen lassen“.

## Neu in v57

Neue Karte „Fragt, wenn Wissen veraltet ist“.

## Neu in v56

Neue Karte „Versteht Nachsätze“.

## Neu in v55

Neues Dashboard auf Android (Tagesfaden) in Text und Bildern.

## Neu in v54

- **Skills, Routines, Interactives (App 1.270)**: neue Karte statt „Ein Skill für alles“ und „Geplante Aufgaben“, Gadgets heißen Interactives, Frage und Antwort.

## Neu in v53

- **Belvin am ganzen Gerät (App 1.269)**: neue Karte, Bild vom Symbol über einer App, Text zu „Mac steuern“, Frage und Antwort.

## Neu in v52

- **Neue Startseite (App 1.267)**: Karten „Startseite“ und „Eine Eingabe für alles“, neue Bilder.

## Neu in v51

- **Neues Menü (App 1.266)**: Chat, Voice, Agent; Karten „Drei Bereiche“ und „Mac steuern“, neue Bilder, ein drittes Mac-Bild (Bereich Agent).

## Neu in v50

- **Bild zum Begleiten**: Belvin sucht Zugtickets auf einer Webseite (ausgefülltes Formular, Zeiger, Auswahl) statt einer fast leeren Terminseite.

## Neu in v49

- **Mitschrift (App 1.265)**: Zusammenfassung, Todos und Original; Karte, Abschnitt und Bild angepasst.

## Neu in v48

- **Zeitlauf (App 1.264)**: neue Karte und neues Bild; ersetzt „Ergebnisse“ und „Verlauf über alles & Glocke“.

## Neu in v47

- **Webseite auf Stand der App 1.262**: neue Karten „Nichts doppelt“ und „Erledigt nur mit Beleg“, „Rückfrage & Bericht“ ergänzt: Das Ja gilt nur für das, was du gesehen hast.

## Neu in v46

- **Schnellmenü auf Stand der App 1.261**: neue Bilder (Verlauf neben den Benachrichtigungen), Hinweis von Belvin auf sein Menü beschrieben.

## Neu in v45

- **Webseite auf Stand der App 1.260**: Bilder im neuen Design (Dashboard, Schnellmenü, Gespräch, Begleiten, Team-Ergebnis; Mac: Dashboard und Begleiten), neue Funktionen (Haru-4B, Mac bedienen, „Zeig Nummern“, Team-Punkte und Vergleich, Endkontrolle, Anhalten & Umlenken, Antworten fürs eigene Land).

## Neu in v44

- **Downloads aus dem öffentlichen Repo `2442io/belvin`** (`Belvin.dmg`, `Belvin.apk`) – der Code liegt im privaten Repo.

## Neu in v43

- **Englisch ist Standardsprache**: `/` ist die englische Startseite, Deutsch liegt unter `/de` (`/en` leitet dauerhaft auf `/` weiter).
- **App-Bilder je Sprache**: `img/m_…_en.webp` und `img/m_…_de.webp` – die Seite zeigt immer die passende Fassung. Neu erzeugen: Workflow „Marketing-Bilder“, dann `scripts/marketing_images.py`.

## Neu in v25

- `POST /claim`: Geräte sprechen ab, wer eine geplante Aufgabe ausführt (`key`, `device`, `ttl`; `op: done` = erledigt). Ablage `claims.json` je Konto.
- Team-Bibliothek: Art `app` (Mini-Apps) und Fassungsnummer je Paket.

## Neu in v24

- Team-Bibliothek: Wer mit dem SSO dieses Servers angemeldet ist, kann Skills und Plugins (ZIP) veröffentlichen; alle im Team sehen und übernehmen sie, entfernen kann nur, wer sie geteilt hat. Ablage: `storage/junels/library/`.

## Neu in v19

- Website: Die Figur hat Gesten – sie winkt zum „Hallo“, der Ball kreist beim Arbeiten und blinkt, wenn es etwas Neues gibt.

## Neu in v18

- Website: Die Belvin-Figur ist der Ausgangspunkt – groß im Kopf der Seite, sie spricht und wechselt die Farbe; eigener Abschnitt direkt danach, dazu ihre Aufmachungen nach Wetter und Festtag.
- Alle App-Bilder neu (Stand App 1.139): Startbild mit Himmel und Figur, laufende Sache mit Weg, Mac-Startbild.

## Neu in v17

- Handy: Die Seite lässt sich nicht mehr nach rechts wischen (Hintergrundflächen ragten über den Rand).

## Neu in v16
- Inhaltlich gleich wie v15 (Webseite mit der Figur). Eigene Nummer, damit sich das Paket hochladen lässt, wenn auf dem Server schon eine v15 liegt.

## Neu in v15
- **Webseite mit der Figur** (ab Belvin 1.131): Logo und Browser-Symbol zeigen die Belvin-Figur statt des „J“, neuer Abschnitt
  „Belvin zeigt dir, was los ist“ mit den vier Farben (Grün, Violett, Gelb, Rot), alle App-Bilder neu mit Figur und Karten.
  An der API ändert sich nichts.

## Neu in v14
- **Webseite im neuen Design „Begleiter“** (ab Belvin 1.126): Texte auf „Begleiter“ umgestellt (Startbild mit „Wartet auf dich“ und „Zuletzt“,
  Schnellmenü), alle App-Bilder neu im Schiefer-Design, dazu Startbild, Schnellmenü und Mac-Ansicht. Farben der Seite ruhiger
  (Schiefer und gedämpftes Grün statt Regenbogen-Verlauf). An der API ändert sich nichts.

## Neu in v13
- **Feedback im Admin-Bereich** (ab Belvin 1.114): `POST /feedback` (mit Zugangs-Token) ersetzt den Feedback-Stand eines Geräts –
  Daumen hoch/runter, Gründe, Kommentar, Frage und Antwort-Auszug. **Enthält Inhalte** (unverschlüsselt) und wird von der App nur
  gesendet, wenn der Nutzer es einschaltet (Standard: aus). Leere Liste löscht den Stand des Geräts.
- Admin-Bereich: neuer Abschnitt „Feedback“ mit Zahlen, Tabelle der neuesten 200 Bewertungen, Export als CSV
  (`GET /admin/feedback.csv`) und Markdown (`/admin/feedback.md`, als Vorlage für Tickets) sowie „Feedback am Server löschen“.

## Neu in v12
- **Geteilte Chats** (ab Belvin 1.110): `POST /share` (mit Zugangs-Token; `op` = `create` | `list` | `delete`), `GET /s/<id>` (Seite) und
  `GET /s/<id>/data` (verschlüsselter Block). Die App verschlüsselt auf dem Gerät; der Schlüssel entsteht aus dem Link-Anhang hinter `#`
  (erreicht den Server nie) **und** einem Code, den der Empfänger eintippt. Der Server speichert nur unlesbare Daten, mit Ablaufdatum
  (1, 7, 30 oder 365 Tage), höchstens 100 je Person, je 2 MB. Abgelaufenes löscht der Cron bzw. der nächste Aufruf.
- Die Seite `/s/<id>` ist die einzige mit JavaScript (eigene, strenge Content-Security-Policy mit Nonce), `noindex`.
- Webseite wie v11.

## Neu in v11
- **Webseite überarbeitet** (DE/EN): neue Funktionen seit Belvin 1.104 – Begleiten (selbstständig im Web) mit Rückfrage und Bericht,
  „Meine Daten“ in Profilen, Wetterkarte, MCP in beide Richtungen, Systemcheck & Geräte-Setups; zwei neue Fragen in „Gut zu wissen“.
- **Neue App-Bilder**: Begleiten, Bericht, Wetterkarte, Systemcheck (Galerie und Abschnitt „Begleiten & Web-Jobs“).
- API unverändert gegenüber v10.

## Neu in v10
- Auswertung **je Gerät** gespeichert (`stats/<gerät>.json`); Admin-Bereich und App zeigen die **Summe aller Geräte** plus eine Zeile je Gerät.
- Neu im Analytics-Bereich: **Gedächtnis** (Erinnerungen, im Systemprompt, angeheftet, nachgeschlagen, gesparte Tokens) und
  **Schnellantworten** (Wetter, Börsenkurse, direkte Websuche, Wissensfragen – Anzahl und Durchschnittszeit, ab Belvin 1.88).
- `POST /status` liefert die zusammengerechnete Auswertung mit (`stats`) – die App zeigt sie unter Auswertung → „Alle Geräte“.

## Neu in v9
- Begrenzung beim Zurücksetzen zählt nur E-Mails, die wirklich verschickt wurden (fehlgeschlagene Versuche sperren nicht mehr).
- Übersicht liefert leere Daten als Objekt (behebt den grauen Block in der App).

## Neu in v8
- **Admin-Bereich** im neuen Belvin-Design: Übersicht, **Analytics** (Nutzung, Themen, Funktionen, Tokens, Nutzungszeit,
  geschätzte Ersparnis an Arbeitsstunden), Geräte, Daten, Sicherheit. Die Zahlen berechnet die App (ab Belvin 1.74) und
  schickt sie per `POST /api/stats` – keine Inhalte, keine Chat-Titel.
- E-Mail: liest `MAIL_*` auch direkt aus `.env` / `env/<kanal>.env`, zeigt bei Fehlern den Grund (ohne Passwort);
  „Test-E-Mail an mich senden“ unter Admin → Sicherheit.

## Neu in v7
- Webseite auf Deutsch (`/`) und Englisch (`/en`), mit echten App-Bildern (`app/img`, ausgeliefert unter `/img/…`)
- Webseite im hellen, freundlichen Belvin-Design mit Animationen (Handy-Vorschau, Lauftext, bewegte Bilder, Fragen & Antworten)
- E-Mail per SMTP aus der env (`MAIL_HOST`, `MAIL_PORT`, `MAIL_USER`, `MAIL_PASS`, `MAIL_FROM`, `MAIL_FROM_NAME`, `MAIL_ENCRYPTION`)

## Neu in v6
- **Webseite** unter `/`: im Browser eine richtige Seite mit allen Funktionen von Belvin (Download, Mein Konto) –
  Apps bekommen dort weiterhin JSON.
- **API unter `/api`** (z. B. `/api/sync`, `/api/login/app/…`); `/api` im Browser zeigt eine Übersicht der Schnittstelle.
  Die bisherigen Adressen ohne `/api` funktionieren weiter. Konto-Seite: `/admin`.

## Neu in v5
- **Sync-Passwort zurücksetzen mit zwei Faktoren:** angemeldet per SSO **und** Bestätigungslink per E-Mail
  (30 Minuten, einmal gültig, nur für dieselbe Person, höchstens 3 Anfragen pro Stunde). Erst nach Klick auf
  „Jetzt zurücksetzen“ werden die Serverdaten gelöscht und das Passwort freigegeben – auch `POST /wipe` aus der App
  verschickt nur noch die E-Mail.
- E-Mail wie in den anderen Projekten per SMTP aus der env (`env/prod.env`):
  `MAIL_HOST`, `MAIL_PORT` (465 = SSL, 587 = STARTTLS), `MAIL_USER`, `MAIL_PASS`, `MAIL_FROM`, `MAIL_FROM_NAME`, `MAIL_ENCRYPTION`.
  Ohne `MAIL_HOST` wird PHP `mail()` verwendet. Fehler stehen im Log („E-Mail fehlgeschlagen: …“, ohne Passwort).
- Der Abgleich liefert `epoch` (Kennung des Datenbestands): nach einem Zurücksetzen lädt die App alles neu hoch.

## Neu in v4
- `agent.2442.io` im Browser zeigt eine Startseite mit „Mein Konto: Geräte & Daten“ (die App bekommt weiter JSON).

## Neu in v3
- **Konto-Übersicht** unter `/admin` (Anmeldung per SSO): welche Geräte abgleichen (Name, System, App-Version,
  letzter Abgleich), welche Daten gespeichert sind (Anzahl und Größe je Kategorie – Inhalte bleiben verschlüsselt),
  angemeldete Apps (einzeln abmelden), „Alle Daten auf dem Server löschen“ (z. B. bei anderem Sync-Passwort).
- `POST /status` liefert dieselbe Übersicht als JSON für die App.
- Die App meldet beim Abgleich ihr Gerät (Kennung, Name, System, Version) – nur Metadaten.

## Neu in v2
- Anmeldung springt per App-Link (`junels://sso/<code>`) direkt zurück in die App – kein Hängen mehr,
  wenn das Handy die App im Hintergrund pausiert. Der Code ist 10 Minuten und nur einmal gültig und
  funktioniert nur zusammen mit dem geheimen Prüfwert der App (wie PKCE).
- `/login/<port>` bleibt für ältere App-Versionen.

## Neu in v1
- Erste Version hinter der Weiche: SSO-Anmeldung über `/sso.php` der Domain, eigener Speicher je Person,
  Klar-URLs für alle Aufrufe, Health für Abnahme und Monitoring.
