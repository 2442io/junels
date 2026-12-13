# Junels Agent-API hinter der Weiche 1.5.0

Speicher und SSO-Anmeldung für die Junels-App (Abgleich, Datenschutz-Stufen) – mit Kanälen Prod/Q/T,
Verwaltung unter /control, Abnahme-Tests und Rollback. Nur Klar-URLs, keine Parameter in Adressen.

## Ersteinrichtung
1. Diesen Ordner auf den Webspace laden (z. B. `agent.2442.io` → Ordner `junels-agent-api/`), SSL an.
   Optional `q.`/`t.`-Subdomains auf denselben Ordner (sonst `/q/`, `/t/`).
2. `data/app.php` ist schon das Junels-Profil (Präfix JUNELS, Health `/_junels/health`).
   Sollte es fehlen: `weiche/app.junels.php` nach `data/app.php` kopieren.
3. Optional `env/prod.env` aus `env/beispiel-junels/prod.env.example` anlegen (nur für SSO per Zugangsdaten).
4. `https://<domain>/control` öffnen → Ersteinrichtung mit dem Schlüssel aus `data/install-key.txt`.
5. /control → Domain zuordnen → **Updates von GitHub → Holen** (oder `junels-api.zip` hochladen) → über Q nach Prod.
6. SSO koppeln: `https://<domain>/login` öffnen → „Mit SSO verbinden“ → in sso.2442.io bestätigen.
7. In Junels: Einstellungen → Konto, Daten & Abgleich → Adresse `https://<domain>` → „Mit SSO anmelden“.
8. Optional Cron (räumt alte Anmeldungen auf): `php /pfad/junels-agent-api/cron.php prod` täglich.

## Updates
Ab Weiche 1.5.0 holt /control neue API-Versionen und die Weiche selbst aus dem Release „aktuell“
(`updates.json` mit SHA-256). Von 1.4.1 auf 1.5.0 einmalig per FTP: den Ordner `weiche/` durch den aus
`junels-weiche.zip` ersetzen (`data/`, `env/`, `versions/`, `shared/` nicht anfassen). Danach geht alles in /control.

## Adressen der API
`GET /` Info · `GET /_junels/health` · `GET /login` · `GET /login/<port>` (App-Anmeldung, Rücksprung an
`http://127.0.0.1:<port>/sso/<token>`) · `POST /sync` · `POST /whoami` · `POST /logout` · `POST /wipe`

Daten: `shared/<kanal>/storage/junels/` (je Person ein Ordner, Inhalte Ende-zu-Ende verschlüsselt).
