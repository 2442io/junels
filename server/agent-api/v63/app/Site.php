<?php
/**
 * Belvin – Webseite (agent.2442.io): alle Funktionen des Agenten. Die API liegt unter /api.
 * Reines HTML/CSS, Symbole als Inline-SVG (keine externen Dateien, keine Cookies, kein Tracking).
 */
declare(strict_types=1);

final class Site
{
    /** Stand der Seite – bei jeder inhaltlichen Änderung der Webseite mitziehen. */
    const UPDATED = '2026-12-31';
    const PUBLISHED = '2026-12-14';
    const DL_MAC = 'https://github.com/2442io/belvin/releases/download/aktuell/Belvin.dmg';
    const DL_ANDROID = 'https://github.com/2442io/belvin/releases/download/aktuell/Belvin.apk';

    /** Symbole (Pfade im 24er-Raster, Strich) */
    const ICONS = [
        'chip' => '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
        'globe' => '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
        'cursor' => '<path d="M5 3l14 7-6 2-2 6z"/>',
        'record' => '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4" fill="currentColor"/>',
        'route' => '<circle cx="6" cy="19" r="2"/><circle cx="18" cy="5" r="2"/><path d="M8 19h7a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h7"/>',
        'mic' => '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
        'doc' => '<path d="M14 3H6v18h12V7z"/><path d="M14 3v4h4M9 13h6M9 17h6"/>',
        'clock' => '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
        'lock' => '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
        'sync' => '<path d="M20 11a8 8 0 0 0-14-5L4 8M4 13a8 8 0 0 0 14 5l2-2"/><path d="M4 4v4h4M20 20v-4h-4"/>',
        'spark' => '<path d="M12 3l2 5 5 2-5 2-2 5-2-5-5-2 5-2z"/>',
        'eye' => '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
        'inbox' => '<path d="M3 13l3-8h12l3 8v6H3z"/><path d="M3 13h5l1 3h6l1-3h5"/>',
        'tag' => '<path d="M3 12V3h9l9 9-9 9z"/><circle cx="7.5" cy="7.5" r="1.5"/>',
        'shield' => '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/>',
        'plug' => '<path d="M9 2v6M15 2v6M6 8h12v4a6 6 0 0 1-12 0zM12 18v4"/>',
        'chat' => '<path d="M4 5h16v11H9l-5 4z"/>',
        'table' => '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M3 15h18M9 4v16"/>',
        'hub' => '<circle cx="12" cy="12" r="2.5"/><circle cx="5" cy="6" r="1.8"/><circle cx="19" cy="6" r="1.8"/><circle cx="6" cy="19" r="1.8"/><circle cx="18" cy="18" r="1.8"/><path d="M6.4 7.2l3.8 3.2M17.6 7.2l-3.8 3.2M7.3 17.8l3-3.8M16.8 16.8l-3-3"/>',
        'book' => '<path d="M4 4h7a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4zM20 4h-5a3 3 0 0 0-3 3"/><path d="M20 4v14h-6"/>',
        'check' => '<path d="M5 12l5 5 9-10"/>',
        'sun' => '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M5 19l1.5-1.5M17.5 6.5L19 5"/>',
        'scan' => '<path d="M3 7V4h3M18 4h3v3M21 17v3h-3M6 20H3v-3"/><path d="M7 8v8M10 8v8M13 8v8M16 8v8"/>',
        'user' => '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
        'flag' => '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
        'server' => '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01M11 7.5h6M11 16.5h6"/>',
        'key' => '<circle cx="8" cy="15" r="4"/><path d="M11 12l9-9M17 6l3 3M15 8l2 2"/>',
        'undo' => '<path d="M9 14L4 9l5-5"/><path d="M4 9h11a5 5 0 0 1 0 10h-3"/>',
        'learn' => '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c3 2 9 2 12 0v-5"/>',
        'tabs' => '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M3 7l2-3h5l2 3M12 7l2-3h5l2 3"/>',
        'device' => '<rect x="3" y="4" width="13" height="10" rx="1"/><path d="M1 18h17"/><rect x="18" y="8" width="5" height="11" rx="1"/>',
    ];

    private static function icon(string $name, int $size = 22): string
    {
        // Jedes Symbol steht nur einmal im HTML; weitere Stellen verweisen darauf (hält die Seite unter 200 KB)
        static $seen = [];
        $body = isset($seen[$name]) ? '<use href="#i-' . $name . '"/>' : '<g id="i-' . $name . '">' . (self::ICONS[$name] ?? '') . '</g>';
        $seen[$name] = true;
        return '<svg width="' . $size . '" height="' . $size . '" viewBox="0 0 24 24" class="i" aria-hidden="true">' . $body . '</svg>';
    }

    /** Funktionen nach Bereichen: [id, [de, en] Titel, [de, en] Untertitel, [[Symbol, [de, en] Titel, [de, en] Text, neu?], …]] */
    private static function features(): array
    {
        return [
            ['verstehen', ['Verstehen & antworten', 'Understand & answer'], ['Ein KI-Agent, der auf deinem Gerät läuft – und nur nach Freigabe ins Internet geht.', 'An AI agent that runs on your device – and only goes online with your permission.'], [
                ['chip', ['Lokale KI', 'Local AI'], ['Sprachmodelle wie Gemma oder Qwen laufen direkt auf Mac und Android. Ohne Konto, ohne Cloud – auch offline.', 'Language models like Gemma or Qwen run right on your Mac and Android. No account, no cloud – even offline.']],
                ['chip', ['Hermes 4.3 am Mac', 'Hermes 4.3 on the Mac'], ['Das Modell hinter Hermes Agent von Nous Research läuft lokal auf dem Mac – oder über Nous Portal in der Cloud, zusammen mit Hermes 4 70B und 405B.', 'The model behind Nous Research’s Hermes Agent runs locally on your Mac – or in the cloud via Nous Portal, alongside Hermes 4 70B and 405B.']],
                ['route', ['Gerät, Cloud oder Hybrid', 'Device, cloud or hybrid'], ['Pro Chat wählbar: alles lokal, eigener On-Prem-Server oder ein Cloud-Modell. Hybrid beantwortet Einfaches am Gerät und gibt Aufwendiges – auch Team-Aufträge – gleich an Cloud oder eigenen Server; private Chats bleiben am Gerät.', 'Per chat: fully local, your own on-prem server or a cloud model. Hybrid answers simple things on the device and hands demanding work – team tasks too – straight to the cloud or your own server; private chats stay on the device.']],
                ['globe', ['Web-Recherche mit Quellen', 'Web research with sources'], ['Suchen, Seiten lesen, Nachrichten und Wetter – jede Antwort mit Quellen. Internet nur nach deinem Ja.', 'Search, read pages, news and weather – every answer with sources. Internet only after your yes.']],
                ['shield', ['Endkontrolle jeder Antwort', 'A final check on every answer'], ['Bevor du eine Antwort siehst, prüft Belvin Datumsangaben, Fristen, Rechnungen, Tabellensummen und Links. Eindeutige Fehler berichtigt er gleich. Was sich nicht belegen lässt, steht sichtbar darunter.', 'Before you see an answer, Belvin checks dates, deadlines, calculations, table totals and links. Clear mistakes are fixed right away. Anything it cannot prove is flagged underneath.'], true],
                ['chat', ['Versteht Nachsätze', 'Understands follow-ups'], ['„Wir haben 2027, nutze das Internet“ gilt für deine vorige Frage. Belvin sucht neu und antwortet mit Quellen.', '“It’s 2027, use the internet” applies to your previous question. Belvin searches again and answers with sources.'], true],
                ['clock', ['Merkt, wenn Wissen alt ist', 'Knows when it’s outdated'], ['Bei Preisen, Geräten oder Tarifen fragt Belvin von selbst, ob er im Internet nachsehen darf. Du entscheidest.', 'For prices, devices or plans, Belvin asks on its own whether it may look online. You decide.'], true],
                ['flag', ['Antworten für dein Land', 'Answers for your country'], ['Bei Pension, Steuer und Behörden schlägt Belvin bei den amtlichen Stellen deines Landes nach – etwa in Österreich – und mischt keine Regeln aus dem Nachbarland hinein.', 'For pensions, taxes and authorities Belvin looks things up with the official bodies of your country – Austria, for example – and doesn’t mix in the neighbour’s rules.'], true],
                ['sun', ['Wetter als Karte', 'Weather as a card'], ['Wetterfragen beantwortet Belvin sofort – mit animierter Karte, Regenwahrscheinlichkeit und 7-Tage-Leiste, ganz ohne Umweg über das Sprachmodell.', 'Weather questions get an instant answer – with an animated card, chance of rain and a 7-day strip, without a detour through the language model.']],
                ['scan', ['Code scannen & Zutaten-Check', 'Scan codes & check ingredients'], ['Kamera auf den Barcode – Belvin schlägt das Produkt bei Open Food Facts nach: Zutaten, Allergene, Spuren, Nutri-Score. Steht etwas von deiner Meide-Liste drin (z. B. Magermilchpulver), warnt er sofort und deutlich. QR-Codes liest er ebenso – Links, WLAN, Kontakte, Termine.', 'Point the camera at a barcode – Belvin looks the product up on Open Food Facts: ingredients, allergens, traces, Nutri-Score. If anything from your avoid list is in it (e.g. skimmed milk powder), it warns you right away. It reads QR codes too – links, Wi-Fi, contacts, events.']],
                ['book', ['Wissensbasis & Gedächtnis', 'Knowledge & memory'], ['Eigene Dokumente durchsuchbar machen; Belvin merkt sich, was du ihm sagst – und reagiert auf reine Infos einfach mit 👍.', 'Make your documents searchable; Belvin remembers what you tell it – and simply reacts with 👍 to plain info.']],
                ['hub', ['Wissensnetz mit deinen Quellen', 'Knowledge web with your sources'], ['Deine Projekte, Produkte, Funktionen und Ideen als 3D-Sternenhimmel – flüssig auch mit Tausenden Punkten. Anbinden lassen sich GitHub-Repos, ganze Ordner (Unterordner = Projekte), PDFs und Dateien sowie MCP-Server – etwa die Karten deines Kanban-Boards. Belvin rechnet selbst aus, was du doppelt baust, wo Lücken sind und was zusammenpasst; „Alle aktualisieren“ liest die Quellen neu ein.', 'Your projects, products, features and ideas as a 3D starfield – smooth even with thousands of points. Connect GitHub repos, whole folders (subfolders = projects), PDFs and files, and MCP servers – such as the cards on your Kanban board. Belvin works out what you build twice, where the gaps are and what fits together; “Refresh all” re-reads the sources.']],
                ['chat', ['Fragen ans Wissensnetz', 'Ask your knowledge web'], ['„Welche Funktionen hat Geobob?“, „Wo wird Login genutzt?“, „Was haben Belvin und Mindboard gemeinsam?“ – die Antwort kommt sofort aus den Verbindungen, ohne Sprachmodell, und die passenden Punkte leuchten auf. Im Chat mit /netz.', '“Which features does Geobob have?”, “Where is login used?”, “What do Belvin and Mindboard have in common?” – the answer comes straight from the connections, without the language model, and the matching points light up. In chat with /netz.']],
                ['check', ['Dubletten zusammenführen', 'Merge duplicates'], ['Belvin erkennt Einträge, die dasselbe meinen – gleicher Name, Mehrzahl, vertauschte Wörter – und führt sie auf Knopfdruck zusammen. Verbindungen und Quellen wandern mit, beim nächsten Einlesen entsteht nichts doppelt.', 'Belvin spots entries that mean the same thing – same name, plural, words swapped – and merges them in one tap. Connections and sources move along; nothing is duplicated on the next import.']],
                ['learn', ['Was hast du heute gelernt?', 'What did you learn today?'], ['Frag einfach – Belvin zeigt, was er heute, gestern oder diese Woche dazugelernt hat: über dich, im Wissensnetz, auf Websites, aus Quellen und bei deinen Zielen. Sofort, ohne Sprachmodell.', 'Just ask – Belvin shows what it learned today, yesterday or this week: about you, in the knowledge web, on websites, from sources and in your goals. Instantly, without the language model.']],
            ]],
            ['team', ['Dein Team', 'Your team'], ['Du sprichst nur mit Belvin – im Hintergrund arbeitet ein kleines Team. Nichts geht raus ohne dein OK.', 'You only talk to Belvin – a small team works in the background. Nothing goes out without your OK.'], [
                ['shield', ['Kontrolle prüft jedes Ergebnis', 'Review checks every result'], ['Bevor du ein Arbeitsergebnis siehst, prüft die Kontrolle Zahlen, Preise, Fristen und Namen gegen die Quellen, ob der Auftrag erfüllt ist, Ton und Anrede und vergessene Platzhalter. Texte mit Mängeln gehen einmal zurück und werden nachgebessert; bei Entwürfen steht das Urteil gleich daneben.', 'Before you see a result, the review checks numbers, prices, deadlines and names against the sources, whether the task is done, tone and form of address and forgotten placeholders. Texts with flaws go back once and get fixed; for drafts the verdict sits right next to them.']],
                ['user', ['Fachrollen, die Belvin selbst wählt', 'Specialist roles Belvin picks itself'], ['Büro (Mails, Antwortentwürfe, Protokolle), Finanzen (Rechnungen mit Pflichtangaben, Umsatzsteuer, Fristen), Übersetzung (auch österreichisch ↔ bundesdeutsch), Recherche (jede Angabe mit Quelle) und Texte – je Auftrag mit eigenen Arbeitsregeln. An der Antwort steht klein, wer gearbeitet hat.', 'Office (mails, reply drafts, minutes), finance (invoices with required details, VAT, deadlines), translation (also Austrian ↔ German German), research (every fact with a source) and writing – each with its own working rules. A small label on the answer shows who worked on it.']],
                ['chat', ['Rückfragen gesammelt', 'Questions in one go'], ['Fehlt etwas, fragt Belvin alles auf einmal statt Stück für Stück – darunter ein kleines Formular. Ausfüllen, „Antworten“; leere Felder entscheidet Belvin selbst. Was in „Meine Daten“ steht, fragt er gar nicht erst.', 'If something is missing, Belvin asks everything at once instead of bit by bit – with a small form underneath. Fill it in, “Answer”; Belvin decides empty fields itself. What’s in “My data” it doesn’t ask at all.']],
                ['undo', ['Anhalten & Umlenken', 'Pause & redirect'], ['Eine laufende Aufgabe hältst du an, schreibst, was sich ändert, und Belvin arbeitet damit weiter. Vor Änderungen an Terminen und Dateien siehst du Vorher und Nachher.', 'Pause a running task, write what should change, and Belvin carries on with that. Before changes to events and files you see before and after.'], true],
                ['inbox', ['Team & Freigaben', 'Team & approvals'], ['Eine Übersicht: was gerade läuft, was auf dein OK wartet – mit Entwurf, Urteil der Kontrolle und „Freigeben“ – und was in den letzten 7 Tagen fertig wurde.', 'One overview: what’s running, what waits for your OK – with the draft, the review’s verdict and “Approve” – and what got done in the last 7 days.']],
            ]],
            ['agentteams', ['Eigene Agent-Teams', 'Your own agent teams'], ['Stell dir aus deinen Agents ein Team zusammen – bis zu acht Fachleute, eine Leitung, ein Prüfer. Ein Auftrag, ein Ergebnis.', 'Build a team from your agents – up to eight specialists, a lead, a reviewer. One task, one result.'], [
                ['mic', ['Standup mit deinem Team', 'Standup with your team'], ['„Starte das Standup“: Jeder Agent berichtet mit eigener Stimme, was neu ist und was fehlt. Du redest dazwischen, sprichst Anna oder Paul beim Namen an, entscheidest und vergibst Aufträge. Danach steht alles zum Nachlesen im Teambereich.', '“Start the standup”: every agent reports in a voice of its own what is new and what is missing. You interrupt, call Anna or Paul by name, decide and hand out tasks. Afterwards you can read everything in the team area.'], true],
                ['flag', ['Ein Ziel, auf das alle hinarbeiten', 'One goal everyone works towards'], ['Du legst einmal fest, was das Team erreichen soll und bis wann. Im Standup zählt nur, was dafür wichtig ist. Auf Wunsch läuft es morgens still als Bericht.', 'You set once what the team should achieve and by when. In the standup only what matters for it counts. If you like, it runs silently as a report in the morning.'], true],
                ['user', ['Team aus deinen Agents', 'A team of your agents'], ['Bis zu acht Agent-Profile je Team, jedes mit eigener Zuständigkeit. Du bestimmst die Leitung, klonst Teams und rufst sie im Chat mit /teamname auf. Das Team-Rad zeigt live, wer gerade arbeitet.', 'Up to eight agent profiles per team, each with its own responsibility. You choose the lead, clone teams and call them in chat with /teamname. The team wheel shows live who is working.']],
                ['mic', ['Jeder Agent hat ein Gesicht', 'Every agent has a face'], ['Name, Stimme und Figur passen zusammen: Anna, Paul, Vera, George … Belvin schlägt vor, du änderst Farbe, Haare, Namen und Stimme.', 'Name, voice and figure match: Anna, Paul, Vera, George … Belvin suggests them, you change colour, hair, name and voice.'], true],
                ['eye', ['Findet Widersprüche', 'Finds contradictions'], ['Steht derselbe Punkt bei den Favoriten und bei den Enttäuschungen, meldet Belvin das. Ein Tipp, und die Leitung klärt es, ohne dass das ganze Team noch einmal arbeitet.', 'If the same item is among the favourites and the disappointments, Belvin tells you. One tap and the lead resolves it without the whole team working again.'], true],
                ['route', ['Aufeinander aufbauen', 'Building on each other'], ['Die Mitglieder arbeiten der Reihe nach und sehen die Beiträge davor – der ETF-Analyst kennt Mandat und Marktlage. Niemand stellt Rückfragen: Fehlt etwas, wird eine Annahme genannt und trotzdem konkret geliefert.', 'Members work one after another and see what came before – the ETF analyst knows the mandate and the market. Nobody asks back: if something is missing, an assumption is stated and a concrete result still delivered.']],
                ['doc', ['Briefing & gewünschtes Ergebnis', 'Briefing & desired result'], ['Je Team hinterlegst du deine Eckdaten und wie die Antwort aussehen soll. Alle im Team kennen das Briefing, die Leitung schreibt auf das Ergebnis hin.', 'Per team you store your key facts and what the answer should look like. Everyone on the team knows the briefing, the lead writes towards the result.']],
                ['shield', ['Prüfer, der selbst nachsucht', 'A reviewer who does its own research'], ['Der Prüfer kennt nur Auftrag und Ergebnis und sucht selbst im Web: Gibt es das schon? Was machen andere besser? Was fehlt? Danach bessert das Team nach.', 'The reviewer knows only the task and the result and searches the web itself: does this already exist? What do others do better? What is missing? Then the team revises.'], true],
                ['spark', ['Anlegen, austauschen, klonen', 'Create, swap, clone'], ['„Ein Agent, der Förderungen sucht“: Belvin schreibt Anleitung und wählt Werkzeuge. Jedes Mitglied und auch die Leitung tauschst, bearbeitest oder klonst du mit einem Tipp. Vor dem Löschen fragt Belvin immer.', '“An agent that finds grants”: Belvin writes the instructions and picks tools. Swap, edit or clone every member and even the lead with one tap. Belvin always asks before deleting.'], true],
                ['table', ['Punkte, Versionen, Vergleich', 'Score, versions, comparison'], ['Jedes Ergebnis bekommt Punkte von 0 bis 100 nach fünf festen Kriterien, jeweils mit Begründung. Frühere Ergebnisse lassen sich nochmals prüfen, als neue Version beauftragen und nebeneinander vergleichen.', 'Every result gets a score from 0 to 100 on five fixed criteria, each with a reason. Check earlier results again, commission a new version and compare them side by side.'], true],
                ['eye', ['Schaut zuerst, was es schon gibt', 'Looks at what already exists first'], ['Nennst du deine Webseite, liest das Team sie samt Funktions- und Preisseiten und sucht nach Anbietern am Markt. So schlägt es nicht vor, was du längst hast.', 'Name your website and the team reads it, including feature and pricing pages, and looks for providers on the market. So it won’t suggest what you already have.'], true],
                ['inbox', ['Verlauf, Versionen, Pause', 'History, versions, pause'], ['Die letzten Aufträge je Team mit Stand und Gerät. Ein Auftrag lässt sich als v2, v3 neu beauftragen – verknüpft mit dem Vorgänger. Teams laufen im Hintergrund, lassen sich pausieren und melden sich per Mitteilung; bei Stopp oder Abbruch gibt es einen Bericht.', 'The latest tasks per team with status and device. Re-commission a task as v2, v3 – linked to its predecessor. Teams run in the background, can be paused and notify you; on stop or abort you get a report.']],
                ['key', ['Rechte je Mitglied', 'Rights per member'], ['Nachschlagen darf jeder. E-Mail, WhatsApp, Kalender und Dateien schaltest du je Mitglied frei – Nachrichten bleiben Entwürfe, bis du sie freigibst. Kaufen und Bezahlen gibt es im Team nicht.', 'Everyone may look things up. You unlock e-mail, WhatsApp, calendar and files per member – messages stay drafts until you approve them. Teams cannot buy or pay.']],
                ['learn', ['Ziele mit Team', 'Goals with a team'], ['Bei jedem Ziel wählst du, wer an den Schritten vorarbeitet: Belvin allein oder eines deiner Teams – mit Briefing, Prüfer und Verlauf.', 'For each goal you choose who does the groundwork on the steps: Belvin alone or one of your teams – with briefing, reviewer and history.']],
            ]],
            ['web', ['Im Web erledigen', 'Get things done on the web'], ['Belvin arbeitet selbstständig im eingebauten Browser – plant, führt aus, prüft jeden Schritt.', 'Belvin works on its own in the built-in browser – plans, acts and checks every step.'], [
                ['cursor', ['Web-Jobs', 'Web jobs'], ['Ein Auftrag in einem Satz („Finde die 5 günstigsten E-Bikes …“): Plan, Ausführung im Browser, Prüfung nach jedem Schritt, Nachweis am Ende.', 'One sentence is enough (“Find the 5 cheapest e-bikes …”): plan, run in the browser, check after each step, proof at the end.']],
                ['spark', ['Belvin am ganzen Gerät', 'Belvin across your device'], ['Belvin schwebt über allen Apps. Tipp ihn an und frag, was du gerade siehst, oder gib ihm einen Auftrag. Du siehst jeden Schritt, mit Stopp.', 'Belvin floats over all apps. Tap to ask about what you see or give him a task. You see every step, with a stop button.'], true],
                ['cursor', ['Mac steuern (Beta)', 'Control your Mac (beta)'], ['Belvin klickt und tippt in Programmen, die du erlaubst. Senden, Kaufen und Löschen nur mit deinem Ja, Esc stoppt sofort.', 'Belvin clicks and types in the programs you allow. Sending, buying and deleting only with your yes; Esc stops it at once.'], true],
                ['tag', ['„Zeig Nummern“, „Klick 2“', '“Show numbers”, “click 2”'], ['Am Mac heften sich Nummern an die Knöpfe des Fensters. Du sagst oder schreibst „Klick 2“, und der Knopf wird gedrückt – ohne Sprachmodell.', 'On the Mac, numbers appear on the buttons of the window. Say or type “click 2” and the button is pressed – no language model needed.'], true],
                ['record', ['Vormachen', 'Show me once'], ['Ablauf einmal im Browser zeigen – Belvin zeichnet auf, schreibt die Anleitung und spielt es danach ab. Das Modell springt nur bei Änderungen ein.', 'Show a task once in the browser – Belvin records it, writes the instructions and replays it. The model only steps in when something changes.']],
                ['shield', ['Begleiten – selbstständig auf jeder Seite', 'Guide – on its own, on any site'], ['Mit /begleiten erledigt Belvin Vorgänge auf Websites selbst: Cookie-Hinweis auf „nur notwendige“, „Termin buchen“ öffnen, den frühesten freien Termin wählen, Formular mit deinen Daten füllen – ohne bei jedem Schritt zu fragen. Am Handy siehst du Ziel, Stand und Schritte, am Mac links den Plan und rechts die Webseite. Bist du dran, wird es gelb.', 'With /begleiten Belvin handles tasks on websites itself: cookie banner set to “necessary only”, open “Book appointment”, pick the earliest free slot, fill the form with your data – without asking at every step. On your phone you see goal, status and steps; on the Mac the plan on the left and the website on the right. When it’s your turn, it turns yellow.']],
                ['route', ['Gelernte Wege & Fehlerberichte', 'Learned ways & failure reports'], ['Hat Belvin etwas auf einer Seite geschafft, merkt er sich den Weg (ohne persönliche Angaben) und geht ihn beim nächsten Mal schneller. Ein Kurator räumt Ungenutztes auf; Gescheitertes kommt als Fehlerbericht, den du mit einem stärkeren Modell analysieren lässt.', 'Once Belvin has done something on a site it remembers the way (without personal data) and goes it faster next time. A curator tidies up unused ways; failures become a report you can hand to a stronger model.']],
                ['key', ['Anmelden mit Fingerabdruck', 'Sign in with your fingerprint'], ['Zugangsdaten je Website liegen verschlüsselt im Tresor. Beim Begleiten meldet Belvin dich selbst an – erst nach Fingerabdruck, Gesicht oder Gerätecode, direkt in die Felder. Das Sprachmodell sieht kein Passwort.', 'Logins per website are stored encrypted in the vault. While guiding, Belvin signs you in itself – only after fingerprint, face or device code, straight into the fields. The language model never sees a password.']],
                ['check', ['Rückfrage & Bericht', 'Confirmation & report'], ['Vor „Buchen“ oder „Absenden“ zeigt Belvin, was die Seite wirklich bucht – Datum, Uhrzeit, Preis – und wartet auf dein Ja. Ändert sich danach noch etwas, fragt er mit dem Unterschied neu. Bist du nicht in der App, kommt die Frage als Mitteilung mit „Ja“ und „Nein“. Danach gibt es einen Bericht: jeder Schritt mit Begründung und Ergebnis.', 'Before “Book” or “Submit” Belvin shows what the page will really book – date, time, price – and waits for your yes. If anything changes after that, it shows the difference and asks again. If you’re not in the app, the question arrives as a notification with “Yes” and “No”. Afterwards you get a report: every step with its reason and result.']],
                ['shield', ['Nichts doppelt', 'Nothing twice'], ['Bricht beim Senden oder Buchen die Verbindung ab, sieht Belvin nach und fragt dich, statt es zu wiederholen.', 'If the connection drops while sending or booking, Belvin checks and asks you instead of repeating it.'], true],
                ['check', ['Erledigt nur mit Beleg', 'Done only with proof'], ['Unter jedem Schritt steht, woran man es sieht, etwa die Buchungsnummer. Zeigt die Seite nichts, steht dort „nicht bestätigt“.', 'Under every step you see the proof, such as the booking number. If the page shows nothing, it says “not confirmed”.'], true],
                ['tag', ['Preis-Scout & Inserate-Wächter', 'Price scout & listing watcher'], ['Preise auf geizhals.at, willhaben und in Shops vergleichen; nur neue Inserate melden; Belege aus Portalen sammeln.', 'Compare prices across shops and marketplaces; get notified only about new listings; collect receipts from portals.']],
            ]],
            ['sprechen', ['Sprechen & mitschreiben', 'Talk & transcribe'], ['Freihändig reden – auf dem Gerät erkannt und gesprochen.', 'Hands-free – recognised and spoken on your device.'], [
                ['mic', ['Gesprächsmodus', 'Conversation mode'], ['Einfach reden, Belvin antwortet mit Stimme – Satz für Satz, sobald die ersten Worte da sind. Unterbrechen per Name oder Tipp verstummt sofort; „Denke nach …“ zeigt, wann er rechnet. Apps per Stimme steuern („Spiel Weihnachtslieder auf Spotify“).', 'Just talk and Belvin answers out loud – sentence by sentence as soon as the first words are ready. Interrupting by name or tap stops it at once; “Thinking …” shows when it’s working. Control apps by voice (“Play Christmas songs on Spotify”).']],
                ['chat', ['Reden wie am Telefon (Mac)', 'Talk like on the phone (Mac)'], ['Mit dem Modell Haru-4B hört und spricht Belvin gleichzeitig: Er plaudert ohne Pause mit, während dein Sprachmodell Fragen und Aufträge beantwortet. Läuft komplett am Mac mit Apple-Chip.', 'With the Haru-4B model Belvin listens and speaks at the same time: it chats along without pauses while your language model answers questions and requests. Runs entirely on Macs with Apple silicon.'], true],
                ['record', ['Mitschrift', 'Transcription'], ['Meetings und Telefonate mitschreiben, direkt am Gerät. Oben die Zusammenfassung, darunter das Original. Todos übernimmst du mit einem Tipp.', 'Transcribe meetings and calls on your device. Summary on top, the original below. Add todos with one tap.'], true],
            ]],
            ['erstellen', ['Erstellen', 'Create'], ['Ergebnisse so, wie du sie brauchst.', 'Results the way you need them.'], [
                ['doc', ['Word, Excel, PDF & PowerPoint', 'Word, Excel, PDF & PowerPoint'], ['Dokumente, Tabellen mit Formeln, Präsentationen und PDFs erstellen – und vorhandene Dateien bearbeiten.', 'Create documents, spreadsheets with formulas, presentations and PDFs – and edit existing files.']],
                ['spark', ['Interactives per Satz bauen', 'Build interactives from a sentence'], ['„Bau mir ein Interactive, das …“ – Belvin plant, schreibt die Seite, testet sie unsichtbar auf Fehler und bessert bis zu dreimal selbst nach. Du bekommst es erst, wenn der Selbsttest bestanden ist. Ändern im Gespräch: „Mach die Linie blau“ ändert nur die betroffene Stelle; klappt es nicht, bleibt die alte Fassung.', '“Build me an interactive that …” – Belvin plans, writes the page, tests it invisibly for errors and fixes it up to three times itself. You only get it once the self-test passes. Change it by talking: “make the line blue” changes just that spot; if it fails, the old version stays.']],
                ['table', ['Interactives mit Bausteinen', 'Interactives with building blocks'], ['Kleine Werkzeuge mit eigener Oberfläche – Tracker, Rechner, Listen. Fertige Bausteine machen sie stark: Karte mit OpenStreetMap, Datei einlesen, Diagramm, Tabelle, Links nach außen. Sie laufen offline und ohne Sprachmodell; ins Internet nur nach deiner Freigabe.', 'Small tools with their own interface – trackers, calculators, lists. Ready-made building blocks make them strong: OpenStreetMap map, file import, chart, table, outbound links. They run offline and without the language model; online only after your approval.']],
                ['route', ['Touren-Karte (GPX)', 'Tour map (GPX)'], ['GPX-Datei wählen – die Tour erscheint auf OpenStreetMap mit Kilometern, Höhenmetern bergauf und bergab, Dauer (aufgezeichnet oder Gehzeit nach DIN 33466) und Höhenprofil. Start und Ziel öffnest du in Google Maps, dazu die Anfahrt zum Start. Touren bleiben gespeichert.', 'Pick a GPX file – the tour appears on OpenStreetMap with kilometres, elevation gain and loss, duration (recorded or hiking time per DIN 33466) and an elevation profile. Open start and finish in Google Maps, plus directions to the start. Tours are saved.']],
                ['table', ['Darstellung nach Wahl', 'Your choice of view'], ['Text, Karten-Karussell mit Bildern und Links, Tabelle, Checkliste, Schritte oder Diagramm – je Chat, Skill oder Ablauf.', 'Text, card carousel with images and links, table, checklist, steps or chart – per chat, skill or flow.']],
                ['spark', ['Bilder & Designs', 'Images & designs'], ['Bilder erzeugen, eigene Designs für Dokumente und Folien.', 'Generate images, use your own designs for documents and slides.']],
            ]],
            ['zukunft', ['Zukunftsforschung', 'Futures research'], ['Bewährte Methoden der Zukunftsforschung als Skills – mit Quellen und deinem Wissensnetz.', 'Proven futures-research methods as skills – with sources and your knowledge web.'], [
                ['sun', ['Szenarien', 'Scenarios'], ['/szenarien: Einflussfaktoren sammeln, die zwei unsichersten als Szenariokreuz, vier Zukunftsbilder mit frühen Signalen und Schritten, die in jedem Fall helfen – als Word-Bericht.', '/szenarien: gather driving forces, turn the two most uncertain into a scenario cross, four futures with early signals and no-regret steps – as a Word report.']],
                ['eye', ['Trendradar & schwache Signale', 'Trend radar & weak signals'], ['/trendradar ordnet Trends nach Handeln, Vorbereiten, Beobachten; /signale sucht frühe Anzeichen und Wild Cards – jedes mit Quelle. Vierteljährlich eingeplant zeigt Belvin, was sich verschoben hat.', '/trendradar sorts trends into act, prepare, watch; /signale looks for early signs and wild cards – each with a source. Scheduled quarterly, Belvin shows what has shifted.']],
                ['hub', ['Zukunftsrad, Backcasting, Drei Horizonte', 'Futures wheel, backcasting, three horizons'], ['/zukunftsrad denkt Folgen bis zur dritten Ordnung durch, /backcasting geht vom Zielbild zurück bis zu den nächsten 90 Tagen – auf Wunsch als Ziel mit Plan –, /horizonte verbindet heute, morgen und übermorgen.', '/zukunftsrad works out consequences up to the third order, /backcasting goes back from the target picture to the next 90 days – optionally as a goal with a plan –, /horizonte connects today, tomorrow and the day after.']],
                ['user', ['Delphi-Runde', 'Delphi round'], ['/delphi lässt fünf Fachperspektiven in zwei Runden schätzen und zeigt, wo Einigkeit und wo Streit herrscht – klar gekennzeichnet als Simulation, kein Ersatz für echte Fachleute.', '/delphi has five expert perspectives estimate in two rounds and shows where they agree and disagree – clearly marked as a simulation, not a substitute for real experts.']],
            ]],
            ['automatisieren', ['Automatisieren', 'Automate'], ['Was regelmäßig anfällt, erledigt Belvin von selbst.', 'Whatever comes up regularly, Belvin handles on its own.'], [
                ['spark', ['Skills mit Eingaben', 'Skills with inputs'], ['Eine Anweisung, die du immer wieder brauchst, einmal einfügen – etwa „Analysiere die Webseite {{Webseite}} auf Usability“. Was sich ändert (Webseite, Text, Zielgruppe), fragt der Skill erst beim Start: ausfüllen, „Los“. Belvin wählt Skills auch selbst, aufrufbar mit /befehl – im offenen Agent-Skills-Standard.', 'Paste an instruction you need again and again once – like “Analyse the website {{Website}} for usability”. What changes (website, text, audience) the skill asks when you start it: fill in, “Go”. Belvin also picks skills itself, callable with /command – in the open Agent Skills standard.']],
                ['hub', ['Skills, Routines, Interactives', 'Skills, routines, interactives'], ['Skills rufst du auf, Routines laufen von selbst nach Zeit oder Auslöser, Interactives haben eine eigene Oberfläche. Alles auf einer Seite.', 'You call skills, routines run by themselves on time or a trigger, interactives have their own interface. All on one page.'], true],
                ['clock', ['Routines nach Zeit', 'Routines on time'], ['Skills mit Zeitplan: täglich, Mo–Fr oder wöchentlich – z. B. die Morgen-Übersicht. Jede Aufgabe schreibt in ihren eigenen, fortlaufenden Chat.', 'Skills on a schedule: daily, weekdays or weekly – e.g. a morning briefing. Each task writes to its own ongoing chat.']],
                ['route', ['Abläufe', 'Flows'], ['Mehrere Schritte verbinden: suchen → zusammenfassen → als Word speichern → Push. In einem Satz beschreiben, Belvin baut den Ablauf.', 'Chain steps: search → summarise → save as Word → push. Describe it in one sentence, Belvin builds the flow.']],
                ['eye', ['Beobachten', 'Watch'], ['Preis, Webseite oder Thema im Blick behalten – Belvin meldet sich nur bei Änderungen.', 'Keep an eye on a price, page or topic – Belvin only speaks up when something changes.']],
                ['flag', ['Ziele mit Plan', 'Goals with a plan'], ['„Mein Ziel: bis März ein neues Auto“ – Belvin macht daraus Schritte mit Fristen, zeigt den Fortschritt und fasst wöchentlich nach. Die Morgen-Übersicht nennt, was ansteht.', '“My goal: a new car by March” – Belvin turns it into steps with due dates, shows progress and checks in weekly. The morning briefing mentions what’s due.']],
                ['route', ['Modelle zuweisen', 'Assign models'], ['Für jeden Skill das passende Modell: lokal, das stärkste auf dem Gerät, ein bestimmtes Modell, dein Server, der Belvin-Rechner oder ein bestimmter Cloud-Anbieter. Dazu je ein Modell für Teilaufgaben und die Automatik.', 'The right model for each skill: local, the strongest on the device, a specific model, your server, the Belvin computer or a specific cloud provider. Plus a model each for subtasks and automation.']],
                ['spark', ['Teilaufgaben', 'Subtasks'], ['Für Vergleiche zerlegt Belvin einen Auftrag in mehrere Teile – mit Cloud oder eigenem Rechner gleichzeitig, sonst nacheinander – und fasst zusammen.', 'For comparisons Belvin splits a request into parts – in parallel with the cloud or your own computer, otherwise one after another – and sums up.']],
                ['inbox', ['Wiederkehrendes gebündelt', 'Repeats, bundled'], ['Was von selbst läuft, steht mit Quellen im Zeitlauf. Tägliche Nachrichten erscheinen je Woche nur einmal, die anderen Ausgaben liegen dahinter.', 'Whatever runs on its own shows up in the timeline with sources. Daily news appears once per week, with the other editions behind it.'], true],
            ]],
            ['ueberblick', ['Dein Arbeitsplatz', 'Your workspace'], ['Alles im Blick – am Mac wie ein Dashboard, am Handy mit einer Hand.', 'Everything at a glance – a dashboard on the Mac, one-handed on your phone.'], [
                ['spark', ['Drei Bereiche', 'Three areas'], ['Chat, Voice, Agent: Jede Funktion steht genau einmal da, mit einem Satz dazu. Am Mac hat jeder Bereich eine eigene Seite, am Handy schaltest du im Menü um.', 'Chat, voice, agent: every feature appears exactly once, with a line on what it does. On the Mac each area has its own page, on your phone you switch in the menu.'], true],
                ['tabs', ['Startseite', 'Home'], ['Oben, was auf dich wartet. Am Handy stehen oben, was noch kommt, darunter „Jetzt“ und unten, was war. Farben zeigen den Bereich.', 'What waits for you comes first. On the phone: what’s coming up, then “Now”, then what’s past. Colors show the area.'], true],
                ['chat', ['Eine Eingabe für alles', 'One input for everything'], ['Überall dasselbe flache Feld. Symbole hängen Dateien an oder starten Skill, Mitschrift und Team. Fahr darüber, dann steht da, was sie tun.', 'The same slim field everywhere. Icons attach files or start a skill, notes or a team. Hover to see what they do.'], true],
                ['inbox', ['Schnellmenü', 'Quick menu'], ['Oben steht in Gelb die eine Sache, die dich als Nächstes braucht. „Später“ verschiebt sie um 5 Minuten bis 1 Woche. Darunter die drei Bereiche, unten Zeitlauf und Suche.', 'At the top, in yellow, the one thing that needs you next. “Later” postpones it by 5 minutes up to a week. Below are the three areas, with timeline and search at the bottom.'], true],
                ['clock', ['Zeitlauf', 'Timeline'], ['Benachrichtigungen, Ergebnisse und Verlauf an einem Ort. Offen ist nur heute, der Rest ist eingeklappt. Gelesen gilt auf allen Geräten.', 'Notifications, results and history in one place. Only today is open, the rest is folded away. Read on one device means read on all.'], true],
                ['user', ['Geführte Tour & Kostüme', 'Guided tour & costumes'], ['Belvin führt dich selbst durch die App – nach Updates auf Wunsch nur durch das Neue. Dazu ein ganzer Faschingskoffer: Professor, Zauberer, Detektiv, Ritter … und passend zur Anfrage zieht er sich selbst um.', 'Belvin guides you through the app itself – after updates only through what’s new, if you like. Plus a whole dress-up box: professor, wizard, detective, knight … and it changes to match your request.']],
            ]],
            ['sicher', ['Datenschutz & Geräte', 'Privacy & devices'], ['Deine Daten gehören dir.', 'Your data belongs to you.'], [
                ['sync', ['Abgleich Mac ↔ Android', 'Sync Mac ↔ Android'], ['Chats, Skills, Wissen zwischen deinen Geräten – Ende-zu-Ende verschlüsselt, über den eigenen Server oder im WLAN.', 'Chats, skills and knowledge across your devices – end-to-end encrypted, via your own server or local Wi-Fi.']],
                ['lock', ['Datenschutz-Stufen & 2-Faktor', 'Privacy levels & 2FA'], ['Du bestimmst, was das Konto speichert. Zurücksetzen nur mit SSO und Bestätigung per E-Mail.', 'You decide what the account stores. Resets need SSO plus e-mail confirmation.']],
                ['shield', ['Freigaben je Website', 'Per-site permissions'], ['Ausfüllen und Absenden: frei, mit Rückfrage oder nie. Bezahlen und CAPTCHAs bleiben immer bei dir, Anmelden nur nach deinem Fingerabdruck.', 'Filling and submitting: allowed, ask first or never. Payments and CAPTCHAs always stay with you, signing in only after your fingerprint.']],
                ['user', ['Meine Daten in Profilen', 'My data in profiles'], ['Name, Adresse & Co. liegen verschlüsselt auf dem Gerät – in mehreren Profilen, etwa „Privat“ und „Firma“. Beim Ausfüllen fragt Belvin, welches Profil gilt; das Sprachmodell sieht die Werte nie.', 'Name, address and the like are stored encrypted on your device – in several profiles such as “Private” and “Work”. When filling in forms Belvin asks which profile to use; the language model never sees the values.']],
                ['plug', ['MCP in beide Richtungen', 'MCP both ways'], ['Eigene MCP-Server anbinden – und Belvin selbst als MCP-Server freigeben, damit andere Programme deine Skills und Abläufe nutzen. Aktionen warten dabei auf deine Freigabe.', 'Connect your own MCP servers – and offer Belvin itself as an MCP server so other programs can use your skills and flows. Actions still wait for your approval.']],
                ['server', ['Belvin-Rechner: dein Mac mini rechnet', 'Belvin computer: your Mac mini does the work'], ['Ein zweiter Rechner mit Belvin stellt sein großes Modell Handy und iPad bereit. QR-Code scannen, fertig – im eigenen Netz, jede Nachricht verschlüsselt, kein fremder Dienst. Unterwegs per VPN.', 'A second computer running Belvin offers its large model to your phone and iPad. Scan the QR code, done – in your own network, every message encrypted, no third-party service. On the go via VPN.']],
                ['undo', ['Rückgängig', 'Undo'], ['Vor jeder Änderung an Dokument, Präsentation oder Tabelle legt Belvin einen Schnappschuss an – unter Aktivität nimmst du sie zurück.', 'Before every change to a document, presentation or spreadsheet Belvin takes a snapshot – undo it under Activity.']],
                ['device', ['Systemcheck & Geräte-Setups', 'System check & device setups'], ['Der Systemcheck schlägt Sprachmodell, Spracherkennung und Stimme für dein Gerät vor. Du passt den Vorschlag an und speicherst ihn als Standard – jedes Gerät behält sein eigenes Setup.', 'The system check suggests a language model, speech recognition and voice for your device. Adjust the suggestion and save it as the default – each device keeps its own setup.']],
            ]],
        ];
    }

    /** Texte der Seite */
    /** Texte der Startseite: Standard aus dem Code, überschrieben mit dem, was im CMS steht. */
    private static function texts(string $l): array
    {
        return class_exists('Cms') ? Cms::apply(self::defaults($l), $l) : self::defaults($l);
    }

    /** Standardtexte (ohne CMS) – das CMS zeigt sie als Vorgabe. */
    public static function defaults(string $l): array
    {
        $de = [
            'title' => 'Belvin – dein KI-Begleiter auf dem eigenen Gerät',
            'desc' => 'Belvin ist ein KI-Agent für Mac und Android: läuft lokal auf deinem Gerät, recherchiert mit Quellen, erledigt Aufgaben im Web und arbeitet als Agent-Team.',
            'nav' => ['Funktionen', "So geht's", 'Fragen', 'Download'], 'account' => 'Mein Konto',
            'pill' => 'Belvin über allen Apps, Teams mit Punkten', 'new' => 'Neu',
            'h1a' => 'Dein Begleiter,', 'h1b' => 'der für dich anpackt.',
            'lead' => 'Kein leeres Chatfenster: Belvin zeigt dir beim Öffnen, was auf dich wartet und woran er gerade arbeitet. Schreib oder sprich – er recherchiert, schreibt Meetings mit und erledigt Aufgaben selbstständig im Web. Direkt auf deinem Mac und Android. Privat und immer mit deinem Okay.',
            'mac' => 'Für Mac laden', 'and' => 'Für Android laden', 'notes' => ['Kostenlos', 'Kein Konto nötig', 'Läuft offline'],
            'b1' => '100 % auf dem Gerät', 'b2' => '„Hey Belvin …“', 'b3' => 'Mit Quellen belegt',
            'prompts' => ['Fass mir dieses PDF in 5 Punkten zusammen', 'Finde die 5 günstigsten E-Bikes unter 2.000 €', 'Schreib das Meeting als Word-Protokoll', 'Jeden Montag 8 Uhr: Wochenübersicht', '/begleiten Buch mir einen Friseurtermin am Montag ab 17 Uhr', 'Füll den Antrag auf wien.gv.at mit mir aus', 'Melde neue Wohnungen auf willhaben', 'Mach daraus eine PowerPoint', 'Wie wird das Wetter am Wochenende?', 'Bau mir einen Skill: Analysiere die Webseite {{Webseite}} …', 'Bau mir ein Interactive, das Wechselkurse als Diagramm zeigt', 'Zeig meine Wandertour aus der GPX-Datei', 'Schreib eine Rechnung an die Firma Maier', 'Spiel Weihnachtslieder auf Spotify', 'Wichtig wäre im /dossier unter Personas …'],
            'stats' => [['100 %', 'offline nutzbar'], ['%n', 'Funktionen in 10 Bereichen'], ['E2E', 'verschlüsselter Abgleich'], ['0', 'Tracking, Werbung, Datenverkauf']],
            'fig_e' => 'Ein Gegenüber, kein Eingabefeld', 'fig_h' => 'Belvin zeigt dir, was los ist', 'fig_p' => 'Die kleine Figur ist Belvin. Sie sitzt im Eingabefeld, läuft selbst zur Aufgabe und wechselt die Farbe, wenn sie dich braucht.',
            'fig' => [['fw', '#b4d9c9', 'Grün', 'Bereit – oder gerade für dich bei der Arbeit.'], ['fi', '#d6c8fa', 'Violett', 'Es gibt etwas Neues: eine Antwort, ein Ergebnis, ein Vorschlag.'], ['fa', '#f2d595', 'Gelb', 'Belvin braucht dich kurz: eine Rückfrage oder Freigabe.'], ['fr', '#ffb4b4', 'Rot', 'Ein Hinweis: Etwas hat nicht geklappt.']],
            'say' => ['Hallo, ich bin Belvin.', 'Ich suche gerade drei Angebote für dich …', 'Soll ich den Termin am Montag buchen?', 'Fertig – dein Protokoll liegt bereit.'],
            'wear_h' => 'Und Belvin arbeitet im Team', 'wear_p' => 'Aus deinen Agents wird ein Team: eine Leitung, bis zu acht Fachleute, ein Prüfer. Du gibst einen Auftrag – so arbeiten sie zusammen.',
            'wear_more' => 'Mehr zu Agent-Teams',
            'tg_task' => 'Auftrag', 'tg_lead' => 'Leitung in der Mitte', 'tg_members' => 'bis zu 8 Fachleute, der Reihe nach',
            'tg_review' => 'Prüfer', 'tg_result' => 'Ergebnis', 'tg_done' => 'Fertig – ein geprüftes Ergebnis', 'tg_alt' => 'Ein Auftrag geht an die Leitung, acht Mitglieder arbeiten der Reihe nach, ein Prüfer liest das Ergebnis, dann bekommst du es.',
            'wear' => [
                ['Leitung verteilt', 'Sie liest Auftrag, Briefing und gewünschtes Ergebnis und gibt jedem Mitglied seinen Teil.'],
                ['Aufeinander aufbauen', 'Der Reihe nach: Jedes Mitglied sieht die Beiträge davor und liefert konkret – ohne Rückfragen.'],
                ['Nachschlagen mit Rechten', 'Web-Recherche mit heutigem Stand. E-Mail, Kalender oder Dateien nur, wo du es erlaubst.'],
                ['Leitung fügt zusammen', 'Ein Ergebnis mit der Empfehlung zuerst – nicht acht Einzelteile.'],
                ['Prüfer sucht selbst nach', 'Kennt nur Auftrag und Ergebnis, recherchiert im Web und vergibt Punkte. Fehlt etwas, bessert die Leitung nach.'],
            ],
            'end_say' => 'Bis gleich!',
            'gal_e' => 'So sieht Belvin aus', 'gal_h' => 'Echte Bilder aus der App', 'gal_p' => 'Dashboard, Schnellmenü, Gespräch, Begleiten, Team-Ergebnisse mit Punkten und Skills – auf Mac und Android.',
            'gal' => ['m_over' => 'Belvin über einer anderen App (Android)', 'm_way' => 'Belvin arbeitet: der Weg, Schritt für Schritt', 'm_start' => 'Dashboard: was auf dich wartet', 'm_quick' => 'Schnellmenü: die nächste Sache zuerst', 'm_talk' => 'Gespräch: groß und lesbar', 'm_agent' => 'Der Bereich Agent: Mac steuern, Web, Team', 'm_guide' => 'Belvin arbeitet auf einer Webseite, du schaust zu', 'm_team' => 'Team-Ergebnis mit Punkten', 'm_standup' => 'Standup: Paul braucht eine Entscheidung', 'm_pilot' => 'Begleiten: Termin gebucht', 'm_pilot_report' => 'Bericht: jeder Schritt begründet', 'm_weather' => 'Wetter als Karte', 'm_setup' => 'Systemcheck & Setup', 'm_chat' => 'Antworten mit Quellen', 'm_cards' => 'Karten, Tabelle, Checkliste', 'm_results' => 'Zeitlauf: was kommt, was war', 'm_tasks' => 'Geplante Aufgaben', 'm_flow' => 'Abläufe', 'm_watch' => 'Beobachten', 'm_skills' => 'Skills'],
            'hl' => [
                ['Begleiten &amp; Web-Jobs', 'Sag, was erledigt werden soll. Belvin klickt sich durch.', 'Ein Satz genügt: Belvin liest die Seite, entscheidet selbst über den nächsten Schritt und fragt nur, wenn es wirklich nötig ist. Vor dem Buchen oder Absenden siehst du, was passiert – und danach den Bericht mit jedem Schritt.', ['Arbeitet mit dem Sprachmodell statt nach festen Regeln', 'Rückfrage mit Datum, Uhrzeit und Preis vor jedem verbindlichen Klick', 'Bezahlen bleibt immer bei dir, Anmelden nur mit Fingerabdruck']],
                ['Sprechen &amp; Mitschrift', 'Einfach reden. Belvin hört zu und schreibt mit.', 'Im Gesprächsmodus antwortet Belvin mit Stimme. Die Mitschrift hält Meetings und Telefonate fest. Danach siehst du die Zusammenfassung, das Original zum Nachlesen und Todos mit Frist, die du in den Zeitlauf übernimmst.', ['Spracherkennung direkt auf dem Gerät', 'Am Mac hört und spricht er gleichzeitig, wie am Telefon', 'Protokoll als Word mit einem Satz']],
                ['Skills &amp; Team', 'Einmal einrichten. Ein Team erledigt es – geprüft.', 'Ein Skill ist eine Anweisung, die du immer wieder brauchst: mit Eingaben, die er beim Start abfragt, auf Wunsch geplant oder beobachtend. Fachrollen wie Büro, Finanzen oder Recherche arbeiten, die Kontrolle prüft jedes Ergebnis – und nichts geht raus ohne dein OK.', ['Anweisung einfügen, Eingaben wie Webseite oder Text kommen beim Start', 'Kontrolle prüft Fakten, Fristen, Beträge und Ton', 'Rückfragen gesammelt, Freigaben an einem Ort']],
                ['Datenschutz', 'Deine Daten bleiben bei dir. Punkt.', 'Die KI läuft auf deinem Gerät. Ins Internet geht Belvin nur mit deinem Ja, und der Abgleich zwischen Mac und Android ist Ende-zu-Ende verschlüsselt.', ['„Meine Daten“ verschlüsselt und in Profilen – das Modell sieht die Werte nie', 'Freigaben je Website: frei, mit Rückfrage oder nie', 'Kein Tracking, keine Werbung']],
            ],
            'tr' => [['00:12', 'Wir starten den Relaunch im Februar.'], ['00:31', 'Anna übernimmt die Texte, Max das Design.'], ['Belvin', 'Soll ich das Protokoll als Word ablegen?']],
            'how_e' => "So geht's", 'how_h' => 'In drei Schritten startklar',
            'steps' => [['Laden &amp; einrichten', 'App installieren – der Systemcheck schlägt Sprachmodell, Spracherkennung und Stimme für dein Gerät vor. Anpassen, als Standard speichern, fertig.'], ['Schreiben, sprechen, beauftragen', 'Unten tippen, rechts lossprechen oder links im Schnellmenü einen Skill wählen. Jede Sache bleibt mit ihrem Stand auf dem Dashboard.'], ['Zurücklehnen', 'Aufgaben einplanen und Web-Jobs starten – die Ergebnisse kommen zu dir.']],
            'faq_e' => 'Fragen', 'faq_h' => 'Gut zu wissen',
            'about_e' => 'Kurz erklärt', 'about_h' => 'Was ist Belvin?',
            'about_def' => 'Belvin ist ein KI-Agent für Mac und Android, der Sprachmodelle direkt auf deinem Gerät ausführt: Er beantwortet Fragen, recherchiert mit Quellen, schreibt Gespräche mit, erledigt Aufgaben selbstständig im Web und arbeitet auf Wunsch als Team aus mehreren Agents – ohne Konto, auch offline, und ins Internet nur nach deiner Freigabe.',
            'about_name' => 'Der Name steht für „Built to Execute Locally: Voice, Intelligence, Navigation“.',
            'about_facts' => [['Art', 'KI-Agent und Begleiter-App'], ['Läuft auf', 'macOS und Android'], ['Modelle', 'lokal am Gerät, eigener Server oder Cloud'], ['Preis', 'kostenlos'], ['Sprachen', 'Deutsch und Englisch'], ['Herkunft', 'Wien, Österreich']],
            'about_q' => [
                ['Für wen ist Belvin gemacht?', 'Für alle, die einen KI-Assistenten nutzen wollen, ohne ihre Daten aus der Hand zu geben: Selbstständige, Teams und Privatpersonen, die recherchieren, schreiben, planen und wiederkehrende Aufgaben abgeben möchten.'],
                ['Worin unterscheidet sich Belvin von ChatGPT & Co.?', 'Belvin rechnet zuerst auf deinem Gerät statt in einer fremden Cloud, zeigt beim Öffnen, was auf dich wartet, und handelt selbst – im Browser, in Dateien, im Kalender – immer erst nach deinem Okay.'],
                ['Was sind Agent-Teams in Belvin?', 'Ein Agent-Team besteht aus bis zu acht deiner Agents, einer Leitung und einem Prüfer. Die Leitung verteilt den Auftrag, die Mitglieder bauen aufeinander auf, der Prüfer kennt nur Auftrag und Ergebnis, sucht selbst im Web nach und vergibt Punkte von 0 bis 100.'],
                ['Funktioniert Belvin ohne Internet?', 'Ja. Sprachmodell, Spracherkennung und Stimme laufen auf dem Gerät. Internet braucht Belvin nur für Recherche, Web-Aufgaben und den Abgleich zwischen deinen Geräten.'],
            ],
            'updated' => 'Stand',
            'faq' => [
                ['Brauche ich Internet oder ein Konto?', 'Nein. Das Sprachmodell läuft auf deinem Gerät. Internet brauchst du nur für Recherche oder Web-Jobs – und auch dann fragt Belvin vorher.'],
                ['Was kostet Belvin?', 'Die App ist kostenlos. Wer ein Cloud-Modell nutzen möchte, trägt dafür seinen eigenen Schlüssel ein.'],
                ['Wie verlässlich ist der Zutaten-Check?', 'Die Produktdaten stammen von Open Food Facts, einer offenen Datenbank, die die Community pflegt. Den Abgleich mit deiner Meide-Liste macht Belvin fest nach Regeln, nicht nach Gefühl des Sprachmodells. Fehlt ein Produkt, liest Belvin die Zutatenliste vom Foto. Im Zweifel gilt immer die Packung.'],
                ['Kann Belvin in meinem Namen bezahlen oder sich anmelden?', 'Bezahlen und CAPTCHAs nie – das bleibt immer bei dir. Anmelden kann Belvin, wenn du Zugangsdaten im Tresor gespeichert hast, und nur nach deinem Fingerabdruck, Gesicht oder Gerätecode. Die Werte gehen direkt in die Felder; das Sprachmodell sieht sie nie.'],
                ['Kann Belvin meinen Mac und mein Handy steuern?', 'Ja, und auch dein Android-Gerät, als Beta und nur in Apps, die du einzeln freigibst. Bank-, Bezahl- und Shopping-Apps sind ausgenommen, Passwörter tippt Belvin nie. Vor Senden, Kaufen und Löschen fragt er, Esc oder „Stopp“ bricht sofort ab.'],
                ['Kann ich einen Mac mini als Rechenkraft nutzen?', 'Ja. Belvin auf dem Mac mini installieren, ein großes Modell laden und „Als Rechner bereitstellen“ einschalten. Am Handy den QR-Code scannen – ab dann rechnet der Mac mini. Die Verbindung läuft in deinem Netz, verschlüsselt mit einem Kopplungscode; unterwegs per VPN.'],
                ['Kann ich festlegen, welches Modell welche Aufgabe macht?', 'Ja. Unter Einstellungen › KI › Modelle zuweisen bekommt jeder Skill sein Modell – z. B. die Zukunftsforschung das stärkste, die Morgen-Übersicht ein schnelles lokales. Ein bestimmtes Gerätemodell wird bei Bedarf geladen und danach wieder gegen das gewohnte getauscht.'],
                ['Wie lernt Belvin dazu?', 'Er merkt sich, was du ihm über dich sagst, nimmt Projekte und Funktionen ins Wissensnetz auf und speichert die Wege, die auf Websites geklappt haben. Was er gelernt hat, zeigt er dir auf die Frage „Was hast du heute gelernt?“.'],
                ['Kann ich eigene Interactives einfach beschreiben?', 'Ja: „Bau mir ein Interactive, das …“. Belvin plant, schreibt und testet es selbst und bessert Fehler nach, bevor du es siehst. Am besten gelingt das mit einem großen Modell am Mac oder in der Cloud; am Handy eher einfache Interactives. Ändern geht im selben Chat mit einem Satz.'],
                ['Was ist der Unterschied zwischen Skill, Routine und Interactive?', 'Skill ist der Überbegriff. Einen klassischen Skill rufst du auf, im Chat mit /befehl. Eine Routine läuft von selbst, zu einer Uhrzeit oder wenn etwas passiert. Ein Interactive hat eine eigene Oberfläche wie eine kleine App, etwa ein Trainings-Tracker, und du bedienst es selbst.'],
                ['Prüft Belvin seine Ergebnisse?', 'Ja. Die Kontrolle schaut sich jedes Arbeitsergebnis an, bevor du es siehst: Zahlen, Fristen und Beträge gegen die Quellen, ob der Auftrag erfüllt ist, Ton und Platzhalter. Mängel in Texten bessert Belvin einmal nach; bei Entwürfen zum Senden steht das Urteil daneben, damit du es vor dem Freigeben siehst. Abschalten lässt sie sich in „Team & Freigaben“.'],
                ['Bucht Belvin etwas, ohne mich zu fragen?', 'Nein. Vor jedem verbindlichen Klick wie „Buchen“ oder „Absenden“ zeigt Belvin, was die Seite wirklich bucht, und wartet auf dein Ja. Erledigt meldet Belvin erst, wenn die Seite den Erfolg bestätigt.'],
                ['Was passiert mit meinen persönlichen Daten beim Ausfüllen?', 'Sie liegen verschlüsselt auf deinem Gerät, in so vielen Profilen, wie du möchtest. Belvin fragt, welches Profil gilt, und trägt die Werte selbst ein – das Sprachmodell bekommt sie nicht zu sehen.'],
                ['Wie kommen meine Chats auf das andere Gerät?', 'Über den Abgleich: Ende-zu-Ende verschlüsselt über deinen eigenen Server oder direkt im WLAN. Der Server sieht nur verschlüsselte Daten.'],
                ['Auf welchen Geräten läuft Belvin?', 'Auf Mac (Apple Silicon) und Android. Je mehr Arbeitsspeicher, desto größere Modelle sind möglich.'],
            ],
            'end_h' => 'Bereit für deinen eigenen Begleiter?', 'end_p' => 'Lade Belvin kostenlos für Mac oder Android – und lass ihn heute noch die erste Aufgabe erledigen.',
            'foot' => 'KI-Agent für Mac und Android. Läuft auf deinem Gerät.', 'copyright' => '© %s Belvin – eine Marke der 2442.io', 'contact' => '',
            'f_product' => 'Produkt', 'f_legal' => 'Rechtliches', 'f_net' => 'Netzwerk', 'f_more' => 'Konto & Technik', 'f_updated' => 'Zuletzt aktualisiert', 'f_made' => 'Entwickelt in Wien, Österreich',
            'f_links' => ['Funktionen', 'Agent-Teams', 'Was ist Belvin?', 'Fragen & Antworten', 'Für Mac laden', 'Für Android laden'], 'f_media' => 'Medien & Logo', 'f_back' => 'Zur Startseite', 'f_contact' => 'Kontakt',
        ];
        if ($l !== 'en') return $de;
        return [
            'title' => 'Belvin – your AI companion on your own device',
            'desc' => 'Belvin is an AI agent for Mac and Android: runs locally on your device, researches with sources, gets web tasks done and works as an agent team.',
            'nav' => ['Features', 'How it works', 'FAQ', 'Download'], 'account' => 'My account',
            'pill' => 'Belvin over all apps, scored teams', 'new' => 'New',
            'h1a' => 'Your companion', 'h1b' => 'that gets things done.',
            'lead' => 'No empty chat window: when you open Belvin it shows what is waiting for you and what it is working on. Type or talk – it researches, transcribes meetings and gets tasks done on the web on its own. Right on your Mac and Android. Private and always with your okay.',
            'mac' => 'Download for Mac', 'and' => 'Download for Android', 'notes' => ['Free', 'No account needed', 'Works offline'],
            'b1' => '100 % on your device', 'b2' => '“Hey Belvin …”', 'b3' => 'Backed by sources',
            'prompts' => ['Summarise this PDF in 5 bullet points', 'Find the 5 cheapest e-bikes under €2,000', 'Turn the meeting into Word minutes', 'Every Monday 8 am: weekly overview', '/begleiten Book me a haircut on Monday after 5 pm', 'Help me fill in this application form', 'Tell me about new flats on the market', 'Make a PowerPoint out of this', "What's the weather this weekend?", 'Play Christmas songs on Spotify', 'Important for /dossier under personas …'],
            'stats' => [['100 %', 'usable offline'], ['%n', 'features in 10 areas'], ['E2E', 'encrypted sync'], ['0', 'tracking, ads, data selling']],
            'fig_e' => 'A companion, not an input box', 'fig_h' => 'Belvin shows you what is going on', 'fig_p' => 'The little figure is Belvin. It sits in the input field, walks to the task itself and changes colour when it needs you.',
            'fig' => [['fw', '#b4d9c9', 'Green', 'Ready – or busy working for you.'], ['fi', '#d6c8fa', 'Violet', 'Something new: an answer, a result, a suggestion.'], ['fa', '#f2d595', 'Yellow', 'Belvin needs you briefly: a question or an approval.'], ['fr', '#ffb4b4', 'Red', 'A notice: something did not work.']],
            'say' => ['Hi, I’m Belvin.', 'I’m looking up three offers for you …', 'Shall I book the appointment on Monday?', 'Done – your minutes are ready.'],
            'wear_h' => 'And Belvin works as a team', 'wear_p' => 'Your agents become a team: a lead, up to eight specialists, a reviewer. You give one task – this is how they work together.',
            'wear_more' => 'More about agent teams',
            'tg_task' => 'Task', 'tg_lead' => 'The lead in the middle', 'tg_members' => 'up to 8 specialists, one after another',
            'tg_review' => 'Reviewer', 'tg_result' => 'Result', 'tg_done' => 'Done – one reviewed result', 'tg_alt' => 'A task goes to the lead, eight members work one after another, a reviewer reads the result, then you get it.',
            'wear' => [
                ['The lead assigns', 'It reads the task, the briefing and the desired result and gives each member its part.'],
                ['Building on each other', 'One after another: each member sees what came before and delivers concretely – no questions back.'],
                ['Look-ups with rights', 'Web research with today’s figures. E-mail, calendar or files only where you allow it.'],
                ['The lead merges', 'One result with the recommendation first – not eight separate pieces.'],
                ['The reviewer does its own research', 'Knows only the task and the result, searches the web and gives a score. If something is missing, the lead revises.'],
            ],
            'end_say' => 'See you in a moment!',
            'gal_e' => 'See it in action', 'gal_h' => 'Real screens from the app', 'gal_p' => 'Dashboard, quick menu, conversation, guide mode, scored team results and skills – on Mac and Android.',
            'gal' => ['m_over' => 'Belvin on top of another app (Android)', 'm_way' => 'Belvin at work: the way, step by step', 'm_start' => 'Dashboard: what is waiting for you', 'm_quick' => 'Quick menu: the next thing first', 'm_talk' => 'Conversation: large and readable', 'm_agent' => 'The agent area: Mac, web, team', 'm_guide' => 'Belvin works on a website while you watch', 'm_team' => 'Team result with a score', 'm_standup' => 'Standup: Paul needs a decision', 'm_pilot' => 'Guide mode: appointment booked', 'm_pilot_report' => 'Report: every step explained', 'm_weather' => 'Weather as a card', 'm_setup' => 'System check & setup', 'm_chat' => 'Answers with sources', 'm_cards' => 'Cards, tables, checklists', 'm_results' => 'Timeline: what’s next, what was', 'm_tasks' => 'Scheduled tasks', 'm_flow' => 'Flows', 'm_watch' => 'Watch', 'm_skills' => 'Skills'],
            'hl' => [
                ['Guide mode &amp; web jobs', 'Say what needs doing. Belvin clicks through.', 'One sentence is enough: Belvin reads the page, decides on the next step itself and only asks when it really has to. Before booking or submitting you see what will happen – and afterwards the report with every step.', ['Works with the language model instead of fixed rules', 'Confirmation with date, time and price before every binding click', 'Payments always stay with you, sign-in only with your fingerprint']],
                ['Talk &amp; transcribe', 'Just talk. Belvin listens and takes notes.', 'In conversation mode Belvin answers out loud. Transcription captures meetings and calls. You get a summary, the original to read back, and todos with due dates that you add to your timeline.', ['Speech recognition right on your device', 'On the Mac it listens and speaks at the same time, like on the phone', 'Minutes as Word in one sentence']],
                ['Skills &amp; team', 'Set it up once. A team does it – checked.', 'A skill is an instruction you need again and again: with inputs it asks for at start, scheduled or watching if you like. Specialist roles like office, finance or research do the work, the review checks every result – and nothing goes out without your OK.', ['Paste an instruction, inputs like website or text come at start', 'Review checks facts, deadlines, amounts and tone', 'Questions in one go, approvals in one place']],
                ['Privacy', 'Your data stays with you. Period.', 'The AI runs on your device. Belvin only goes online after your yes, and sync between Mac and Android is end-to-end encrypted.', ['“My data” encrypted and in profiles – the model never sees the values', 'Per-site permissions: allowed, ask first or never', 'No tracking, no ads']],
            ],
            'tr' => [['00:12', "We'll start the relaunch in February."], ['00:31', 'Anna takes the copy, Max the design.'], ['Belvin', 'Shall I save the minutes as Word?']],
            'how_e' => 'How it works', 'how_h' => 'Ready in three steps',
            'steps' => [['Download &amp; set up', 'Install the app – the system check suggests a language model, speech recognition and voice for your device. Adjust, save as default, done.'], ['Ask, talk, delegate', 'Type, just talk, or use a skill with /command.'], ['Sit back', 'Schedule tasks and start web jobs – the results come to you.']],
            'faq_e' => 'FAQ', 'faq_h' => 'Good to know',
            'about_e' => 'In short', 'about_h' => 'What is Belvin?',
            'about_def' => 'Belvin is an AI agent for Mac and Android that runs language models right on your device: it answers questions, researches with sources, transcribes conversations, gets tasks done on the web on its own and can work as a team of several agents – no account, even offline, and online only with your permission.',
            'about_name' => 'The name stands for “Built to Execute Locally: Voice, Intelligence, Navigation”.',
            'about_facts' => [['Type', 'AI agent and companion app'], ['Runs on', 'macOS and Android'], ['Models', 'on the device, your own server or the cloud'], ['Price', 'free'], ['Languages', 'German and English'], ['Made in', 'Vienna, Austria']],
            'about_q' => [
                ['Who is Belvin made for?', 'For everyone who wants an AI assistant without handing over their data: freelancers, teams and individuals who research, write, plan and want to delegate recurring tasks.'],
                ['How is Belvin different from ChatGPT and others?', 'Belvin computes on your device first instead of in someone else’s cloud, shows what is waiting for you when you open it, and acts itself – in the browser, in files, in the calendar – always only after your okay.'],
                ['What are agent teams in Belvin?', 'An agent team consists of up to eight of your agents, a lead and a reviewer. The lead assigns the task, the members build on each other, the reviewer knows only the task and the result, does its own web research and gives a score from 0 to 100.'],
                ['Does Belvin work without internet?', 'Yes. The language model, speech recognition and voice run on the device. Belvin needs the internet only for research, web tasks and syncing between your devices.'],
            ],
            'updated' => 'Last updated',
            'faq' => [
                ['Do I need internet or an account?', 'No. The language model runs on your device. You only need internet for research or web jobs – and even then Belvin asks first.'],
                ['What does Belvin cost?', 'The app is free. If you want to use a cloud model, you add your own key.'],
                ['How reliable is the ingredient check?', 'Product data comes from Open Food Facts, an open database maintained by its community. Belvin checks it against your avoid list with fixed rules, not the language model’s judgement. If a product is missing, Belvin reads the ingredient list from a photo. When in doubt, the package always wins.'],
                ['Can Belvin pay or sign in for me?', 'Payments and CAPTCHAs never – those always stay with you. Belvin can sign you in if you saved a login in the vault, and only after your fingerprint, face or device code. The values go straight into the fields; the language model never sees them.'],
                ['Can Belvin control my Mac and my phone?', 'Yes, both your Mac and your Android device, as a beta and only in apps you allow one by one. Banking, payment and shopping apps are excluded, and Belvin never types passwords. It asks before sending, buying or deleting, and Esc stops it at once.'],
                ['Can I use a Mac mini as compute?', 'Yes. Install Belvin on the Mac mini, load a large model and turn on “Offer as computer”. Scan the QR code on your phone – from then on the Mac mini does the work. The connection stays in your network, encrypted with a pairing code; on the go via VPN.'],
                ['Can I choose which model does which task?', 'Yes. Under Settings › AI › Assign models every skill gets its model – e.g. futures research the strongest, the morning briefing a fast local one. A specific on-device model is loaded when needed and swapped back afterwards.'],
                ['How does Belvin learn?', 'It remembers what you tell it about yourself, adds projects and features to the knowledge web and saves the ways that worked on websites. Ask “What did you learn today?” and it shows you.'],
                ['Can I just describe my own interactives?', 'Yes: “Build me an interactive that …”. Belvin plans, writes and tests it itself and fixes errors before you see it. It works best with a large model on the Mac or in the cloud; on the phone, simpler interactives. Change it in the same chat with one sentence.'],
                ['What is the difference between a skill, a routine and an interactive?', 'Skill is the umbrella term. You call a classic skill in the chat with /command. A routine runs by itself, at a set time or when something happens. An interactive has its own interface like a small app, such as a workout tracker, and you operate it yourself.'],
                ['Does Belvin check its results?', 'Yes. The review looks at every result before you see it: numbers, deadlines and amounts against the sources, whether the task is done, tone and placeholders. Belvin fixes flawed texts once; for drafts to send the verdict sits next to them so you see it before approving. You can switch it off under “Team & approvals”.'],
                ['Does Belvin book anything without asking me?', 'No. Before every binding click such as “Book” or “Submit” Belvin shows what the page will really book and waits for your yes. It only reports “done” once the page confirms it.'],
                ['What happens to my personal data when filling in forms?', 'It is stored encrypted on your device, in as many profiles as you like. Belvin asks which profile to use and enters the values itself – the language model never sees them.'],
                ['How do my chats get to my other device?', 'Via sync: end-to-end encrypted through your own server or directly over Wi-Fi. The server only sees encrypted data.'],
                ['Which devices does Belvin run on?', 'Mac (Apple Silicon) and Android. The more memory, the bigger the models you can run.'],
            ],
            'end_h' => 'Ready for your own companion?', 'end_p' => 'Download Belvin for free for Mac or Android – and let it handle its first task today.',
            'foot' => 'AI agent for Mac and Android. Runs on your device.', 'copyright' => '© %s Belvin – a brand of 2442.io', 'contact' => '',
            'f_product' => 'Product', 'f_legal' => 'Legal', 'f_net' => 'Network', 'f_more' => 'Account & tech', 'f_updated' => 'Last updated', 'f_made' => 'Built in Vienna, Austria',
            'f_links' => ['Features', 'Agent teams', 'What is Belvin?', 'Questions & answers', 'Download for Mac', 'Download for Android'], 'f_media' => 'Media & logo', 'f_back' => 'Back to the home page', 'f_contact' => 'Contact',
        ];
    }

    /** Die Belvin-Figur als SVG – optional mit dem, was sie im Himmel trägt (wie in der App gezeichnet) */
    /** Körper der Figur ohne svg-Hülle – für Grafiken, in denen Belvin als Leitung in der Mitte sitzt. */
    private static function figInner(): string
    {
        return '<path d="M9 51q-5-1-4-7" fill="none" stroke="currentColor" stroke-width="6" stroke-linecap="round"/><rect x="9" y="19" width="42" height="36" rx="15" fill="currentColor"/>'
            . '<ellipse cx="22.5" cy="36" rx="3.2" ry="5" fill="#16261F"/><ellipse cx="37.5" cy="36" rx="3.2" ry="5" fill="#16261F"/>'
            . '<circle cx="48" cy="13" r="6" fill="#ff6b5b"/>';
    }

    /** Team-Grafik: Auftrag → Leitung in der Mitte, acht Mitglieder im Kreis → Prüfer → Ergebnis. */
    private static function teamGraphic(array $L, callable $h): string
    {
        return '<svg class="tg" viewBox="0 0 660 372" role="img" aria-label="' . $h($L['tg_alt']) . '"><defs><linearGradient id="tg-bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#262b35"/><stop offset="1" stop-color="#39414f"/></linearGradient><pattern id="tg-dots" width="22" height="22" patternUnits="userSpaceOnUse"><circle cx="1.2" cy="1.2" r="1.2" fill="#ffffff" opacity=".055"/></pattern><g id="tg-ok"><circle r="7.5" fill="#b4d9c9" stroke="#2b303b" stroke-width="2"/><path d="M-3.2 0l2.2 2.3 4.2-4.6" fill="none" stroke="#16261F" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></g><g id="tg-web"><circle r="8" fill="#fff" stroke="#2b303b" stroke-width="2"/><g fill="none" stroke="#3b82f6" stroke-width="1.2"><circle r="4.2"/><path d="M-4.2 0h8.4M0-4.2c-2.6 2.6-2.6 5.8 0 8.4c2.6-2.6 2.6-5.8 0-8.4"/></g></g><radialGradient id="tg-glow"><stop offset="0" stop-color="#b4d9c9" stop-opacity=".95"/><stop offset=".45" stop-color="#b4d9c9" stop-opacity=".35"/><stop offset="1" stop-color="#b4d9c9" stop-opacity="0"/></radialGradient></defs><rect width="660" height="372" rx="26" fill="url(#tg-bg)"/><rect width="660" height="372" rx="26" fill="url(#tg-dots)"/><circle cx="292" cy="168" r="106" fill="none" stroke="#ffffff" stroke-opacity=".10" stroke-width="1.5"/><path class="tg-chain" pathLength="100" d="M332.6 70.1 A106 106 0 1 1 251.4 70.1" fill="none" stroke="#b4d9c9" stroke-width="2.5" stroke-linecap="round"/><line x1="124" y1="168" x2="248" y2="168" stroke="#ffffff" stroke-opacity=".16" stroke-width="1.5" stroke-dasharray="2 6" stroke-linecap="round"/><line x1="336" y1="168" x2="476" y2="168" stroke="#ffffff" stroke-opacity=".16" stroke-width="1.5" stroke-dasharray="2 6" stroke-linecap="round"/><line x1="532" y1="168" x2="544" y2="168" stroke="#ffffff" stroke-opacity=".16" stroke-width="1.5" stroke-dasharray="2 6" stroke-linecap="round"/><line x1="309" y1="127" x2="324" y2="90" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o0" x1="309" y1="127" x2="324" y2="90" stroke="#a8cdf2"/><line class="tg-in" x1="324" y1="90" x2="309" y2="127" stroke="#b4d9c9"/><line x1="333" y1="151" x2="370" y2="136" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o1" x1="333" y1="151" x2="370" y2="136" stroke="#f5b698"/><line class="tg-in" x1="370" y1="136" x2="333" y2="151" stroke="#b4d9c9"/><line x1="333" y1="185" x2="370" y2="200" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o2" x1="333" y1="185" x2="370" y2="200" stroke="#cfbcf7"/><line class="tg-in" x1="370" y1="200" x2="333" y2="185" stroke="#b4d9c9"/><line x1="309" y1="209" x2="324" y2="246" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o3" x1="309" y1="209" x2="324" y2="246" stroke="#9bd9dc"/><line class="tg-in" x1="324" y1="246" x2="309" y2="209" stroke="#b4d9c9"/><line x1="275" y1="209" x2="260" y2="246" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o4" x1="275" y1="209" x2="260" y2="246" stroke="#f2b8d0"/><line class="tg-in" x1="260" y1="246" x2="275" y2="209" stroke="#b4d9c9"/><line x1="251" y1="185" x2="214" y2="200" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o5" x1="251" y1="185" x2="214" y2="200" stroke="#c2d79a"/><line class="tg-in" x1="214" y1="200" x2="251" y2="185" stroke="#b4d9c9"/><line x1="251" y1="151" x2="214" y2="136" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o6" x1="251" y1="151" x2="214" y2="136" stroke="#b3c1da"/><line class="tg-in" x1="214" y1="136" x2="251" y2="151" stroke="#b4d9c9"/><line x1="275" y1="127" x2="260" y2="90" stroke="#ffffff" stroke-opacity=".09" stroke-width="1.5"/><line class="tg-out tg-o7" x1="275" y1="127" x2="260" y2="90" stroke="#e2cdb6"/><line class="tg-in" x1="260" y1="90" x2="275" y2="127" stroke="#b4d9c9"/><g class="tg-tok"><circle r="13" fill="url(#tg-glow)"/><circle r="4.5" fill="#fff"/></g><g class="tg-mem"><circle cx="333" cy="70" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f0" cx="333" cy="70" r="20" fill="#434956"/><circle cx="333" cy="70" r="20" fill="none" stroke="#a8cdf2" stroke-width="2"/><g transform="translate(317.4 53.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#a8cdf2" stroke-width="6" stroke-linecap="round"></path><rect x="9" y="18" width="42" height="37" rx="18.5" fill="#a8cdf2"></rect><path d="M6.5 41C4 24 14 14 30 14S56 24 53.5 41C53 45 47.5 45 47.5 40 47.5 32 44 27.5 38 25 32 29 20 30 14 29 12.800 32 12.500 36 12.500 40 12.500 45 7 45 6.500 41Z" fill="#2f5d92"></path><g><ellipse cx="22.5" cy="39" rx="3.2" ry="4.8" fill="#16221f"></ellipse><ellipse cx="37.5" cy="39" rx="3.2" ry="4.8" fill="#16221f"></ellipse></g><g><circle cx="40" cy="8" r="4.5" fill="#a8cdf2"></circle></g></g></g><use class="tg-d0" href="#tg-ok" x="348" y="55"/></g><g class="tg-mem"><circle cx="390" cy="127" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f1" cx="390" cy="127" r="20" fill="#434956"/><circle cx="390" cy="127" r="20" fill="none" stroke="#f5b698" stroke-width="2"/><g transform="translate(374.4 110.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#f5b698" stroke-width="6" stroke-linecap="round"></path><rect x="10" y="17" width="40" height="38" rx="13" fill="#f5b698"></rect><path d="M11 27C10 18 15 13 22 13 27 6 42 5 47 13 50 18 50 23 49 27 45 22 39 21 33 22 25 23 17 22 11 27Z" fill="#8f4526"></path><path d="M19 30.500h6.500M34.500 30.500h6.500" stroke="#8f4526" stroke-width="2.400" stroke-linecap="round" fill="none"></path><g><ellipse cx="22.5" cy="39" rx="3.2" ry="4.8" fill="#16221f"></ellipse><ellipse cx="37.5" cy="39" rx="3.2" ry="4.8" fill="#16221f"></ellipse></g><g><circle cx="40" cy="8" r="4.5" fill="#f5b698"></circle></g></g></g><use class="tg-d1" href="#tg-ok" x="405" y="112"/></g><g class="tg-mem"><circle cx="390" cy="209" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f2" cx="390" cy="209" r="20" fill="#434956"/><circle cx="390" cy="209" r="20" fill="none" stroke="#cfbcf7" stroke-width="2"/><g transform="translate(374.4 192.2) scale(.52)"><g><path d="M5 54C3 30 10 13 30 13S57 30 55 54C55 57 49 57 48 54L12 54C11 57 5 57 5 54Z" fill="#56409a"></path><path d="M9 51Q4 50 5 44" fill="none" stroke="#cfbcf7" stroke-width="6" stroke-linecap="round"></path><rect x="11" y="20" width="38" height="35" rx="15" fill="#cfbcf7"></rect><path d="M10 33C11 21 20 16 30 16S49 21 50 33C43 32 34 27 30 20 26 27 17 32 10 33Z" fill="#56409a"></path><g><ellipse cx="22.5" cy="40" rx="3.2" ry="4.8" fill="#16221f"></ellipse><ellipse cx="37.5" cy="40" rx="3.2" ry="4.8" fill="#16221f"></ellipse></g><g><circle cx="40" cy="8" r="4.5" fill="#cfbcf7"></circle></g></g></g><use class="tg-d2" href="#tg-ok" x="405" y="194"/></g><g class="tg-mem"><circle cx="333" cy="266" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f3" cx="333" cy="266" r="20" fill="#434956"/><circle cx="333" cy="266" r="20" fill="none" stroke="#9bd9dc" stroke-width="2"/><g transform="translate(317.4 249.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#9bd9dc" stroke-width="6" stroke-linecap="round"></path><rect x="9" y="18" width="42" height="37" rx="15" fill="#9bd9dc"></rect><path d="M9 26C8 15 17 11 30 11S52 15 51 26C48 21 45 20 41 21 34 22.500 24 17 17 20 13 21 11 23 9 26Z" fill="#1d5f68"></path><path d="M9 41C9.500 51 17 55.500 30 55.500S50.500 51 51 41C49 47 43 49.500 38 47.500 33 45.500 27 45.500 22 47.500 17 49.500 11 47 9 41Z" fill="#1d5f68"></path><g><ellipse cx="22.5" cy="33" rx="3.2" ry="4.6" fill="#16221f"></ellipse><ellipse cx="37.5" cy="33" rx="3.2" ry="4.6" fill="#16221f"></ellipse></g><g><circle cx="41" cy="7" r="4.5" fill="#9bd9dc"></circle></g></g></g><use class="tg-d3" href="#tg-ok" x="348" y="251"/></g><g class="tg-mem"><circle cx="251" cy="266" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f4" cx="251" cy="266" r="20" fill="#434956"/><circle cx="251" cy="266" r="20" fill="none" stroke="#f2b8d0" stroke-width="2"/><g transform="translate(235.4 249.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#f2b8d0" stroke-width="6" stroke-linecap="round"></path><rect x="10" y="19" width="40" height="36" rx="16" fill="#f2b8d0"></rect><circle cx="9" cy="31" r="5.5" fill="#93406a"></circle><circle cx="12" cy="22" r="7" fill="#93406a"></circle><circle cx="20" cy="16" r="7.5" fill="#93406a"></circle><circle cx="30" cy="14" r="8" fill="#93406a"></circle><circle cx="40" cy="16" r="7.5" fill="#93406a"></circle><circle cx="48" cy="22" r="7" fill="#93406a"></circle><circle cx="51" cy="31" r="5.5" fill="#93406a"></circle><g><ellipse cx="22.5" cy="38" rx="3.2" ry="4.6" fill="#16221f"></ellipse><ellipse cx="37.5" cy="38" rx="3.2" ry="4.6" fill="#16221f"></ellipse></g><g><circle cx="41" cy="7" r="4.5" fill="#f2b8d0"></circle></g></g></g><use class="tg-d4" href="#tg-ok" x="266" y="251"/><use class="tg-g4" href="#tg-web" x="266" y="281"/></g><g class="tg-mem"><circle cx="194" cy="209" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f5" cx="194" cy="209" r="20" fill="#434956"/><circle cx="194" cy="209" r="20" fill="none" stroke="#c2d79a" stroke-width="2"/><g transform="translate(178.4 192.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#c2d79a" stroke-width="6" stroke-linecap="round"></path><rect x="7" y="20" width="46" height="35" rx="13" fill="#c2d79a"></rect><path d="M7 33C5 23 10 20 15 20L15 24C12 26 10.500 29 10 34ZM53 33C55 23 50 20 45 20L45 24C48 26 49.500 29 50 34Z" fill="#f1f3ee"></path><g><ellipse cx="22.5" cy="35" rx="2.6" ry="3.6" fill="#16221f"></ellipse><ellipse cx="37.5" cy="35" rx="2.6" ry="3.6" fill="#16221f"></ellipse></g><g fill="none" stroke="#16221f" stroke-width="2"><circle cx="22.500" cy="35" r="7"></circle><circle cx="37.500" cy="35" r="7"></circle><path d="M29.500 34h1"></path></g><path d="M20 48C23 43.500 28 43.500 30 46 32 43.500 37 43.500 40 48 36 50 32 49.500 30 48 28 49.500 24 50 20 48Z" fill="#f1f3ee"></path><g><circle cx="40" cy="8" r="4.5" fill="#c2d79a"></circle></g></g></g><use class="tg-d5" href="#tg-ok" x="209" y="194"/><use class="tg-g5" href="#tg-web" x="209" y="224"/></g><g class="tg-mem"><circle cx="194" cy="127" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f6" cx="194" cy="127" r="20" fill="#434956"/><circle cx="194" cy="127" r="20" fill="none" stroke="#b3c1da" stroke-width="2"/><g transform="translate(178.4 110.2) scale(.52)"><g><circle cx="27" cy="11" r="7.500" fill="#f6f7fa"></circle><path d="M9 51Q4 50 5 44" fill="none" stroke="#b3c1da" stroke-width="6" stroke-linecap="round"></path><rect x="10" y="18" width="40" height="37" rx="16" fill="#b3c1da"></rect><path d="M9 35C7 21 17 15.500 30 15.500S53 21 51 35C48 29 45 25 40 24 32 30 18 27 9 35Z" fill="#f6f7fa"></path><g><ellipse cx="22.5" cy="39" rx="3.2" ry="4.6" fill="#16221f"></ellipse><ellipse cx="37.5" cy="39" rx="3.2" ry="4.6" fill="#16221f"></ellipse></g><g><circle cx="41" cy="7" r="4.5" fill="#b3c1da"></circle></g></g></g><use class="tg-d6" href="#tg-ok" x="209" y="112"/><use class="tg-g6" href="#tg-web" x="209" y="142"/></g><g class="tg-mem"><circle cx="251" cy="70" r="20" fill="#2e3440" stroke="#ffffff" stroke-opacity=".14" stroke-width="1.5"/><circle class="tg-f7" cx="251" cy="70" r="20" fill="#434956"/><circle cx="251" cy="70" r="20" fill="none" stroke="#e2cdb6" stroke-width="2"/><g transform="translate(235.4 53.2) scale(.52)"><g><path d="M9 51Q4 50 5 44" fill="none" stroke="#e2cdb6" stroke-width="6" stroke-linecap="round"></path><rect x="10" y="17" width="40" height="38" rx="14" fill="#e2cdb6"></rect><path d="M9.5 29C8 16 17 11 30 11S52 16 50.5 29C47.5 24.500 43 22.500 36 22.500C30 22.500 25 20.500 21 17C19 23 14 25.500 9.500 29Z" fill="#6b4630"></path><ellipse cx="22.5" cy="37" rx="2.600" ry="3.600" fill="#16221f"></ellipse><ellipse cx="37.5" cy="37" rx="2.600" ry="3.600" fill="#16221f"></ellipse><g fill="none" stroke="#16221f" stroke-width="2"><circle cx="22.5" cy="37" r="7"></circle><circle cx="37.5" cy="37" r="7"></circle></g><circle cx="41" cy="6" r="4.5" fill="#e2cdb6"></circle></g></g><use class="tg-d7" href="#tg-ok" x="266" y="55"/><use class="tg-g7" href="#tg-web" x="266" y="85"/></g><circle class="tg-lh" cx="292" cy="168" r="40" fill="none" stroke="#b4d9c9" stroke-width="2" style="transform-origin:292px 168px"/><circle cx="292" cy="168" r="40" fill="#1f242d" stroke="#b4d9c9" stroke-opacity=".55" stroke-width="1.5"/><g transform="translate(269 141) scale(.78)" style="color:#b4d9c9">' . self::figInner() . '</g><g class="tg-task"><rect x="20" y="145" width="104" height="46" rx="23" fill="#f5f6f8"/><text x="72" y="174" text-anchor="middle" class="tg-chip" style="fill:#2b303b">' . $h($L['tg_task']) . '</text></g><g transform="translate(504 168)"><circle class="tg-rvh" r="26" fill="none" stroke="#a78bfa" stroke-width="2"/><circle r="26" fill="#2e3440" stroke="#a78bfa" stroke-width="2"/><circle class="tg-rvf" r="26" fill="#8b5cf6"/><path d="M0 -13l11 4v8c0 6-4 11-11 14-7-3-11-8-11-14v-8z" fill="none" stroke="#fff" stroke-width="2" stroke-linejoin="round"/><path class="tg-chk" pathLength="10" d="M-5 0l3.5 3.5 6.5-7" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></g><text x="504" y="216" text-anchor="middle" class="tg-l">' . $h($L['tg_review']) . '</text><g class="tg-res" style="transform-origin:596px 168px"><rect class="tg-resg" x="538" y="139" width="116" height="58" rx="29" fill="#4f9a80" opacity=".35"/><rect x="544" y="145" width="104" height="46" rx="23" fill="#2e3440" stroke="#4f9a80" stroke-width="2"/><rect class="tg-resf" x="544" y="145" width="104" height="46" rx="23" fill="#4f9a80"/><text x="596" y="174" text-anchor="middle" class="tg-chip">' . $h($L['tg_result']) . '</text></g><line x1="40" y1="314" x2="620" y2="314" stroke="#fff" stroke-opacity=".08"/><g class="tg-cap tg-c0"><circle cx="180.0" cy="342" r="11" class="tg-capd"/><text x="180.0" y="346.5" text-anchor="middle" class="tg-capn">1</text><text x="200.0" y="347.5" class="tg-capt">' . $h($L['wear'][0][0]) . '</text></g><g class="tg-cap tg-c1"><circle cx="180.0" cy="342" r="11" class="tg-capd"/><text x="180.0" y="346.5" text-anchor="middle" class="tg-capn">2</text><text x="200.0" y="347.5" class="tg-capt">' . $h($L['wear'][1][0]) . '</text></g><g class="tg-cap tg-c2"><circle cx="180.0" cy="342" r="11" class="tg-capd"/><text x="180.0" y="346.5" text-anchor="middle" class="tg-capn">3</text><text x="200.0" y="347.5" class="tg-capt">' . $h($L['wear'][2][0]) . '</text></g><g class="tg-cap tg-c3"><circle cx="180.0" cy="342" r="11" class="tg-capd"/><text x="180.0" y="346.5" text-anchor="middle" class="tg-capn">4</text><text x="200.0" y="347.5" class="tg-capt">' . $h($L['wear'][3][0]) . '</text></g><g class="tg-cap tg-c4"><circle cx="180.0" cy="342" r="11" class="tg-capd"/><text x="180.0" y="346.5" text-anchor="middle" class="tg-capn">5</text><text x="200.0" y="347.5" class="tg-capt">' . $h($L['wear'][4][0]) . '</text></g><g class="tg-cap tg-c5"><circle cx="180.0" cy="342" r="11" fill="#4f9a80"/><path d="M175.0 342l3.5 3.6 6.6-7.2" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><text x="200.0" y="347.5" class="tg-capt">' . $h($L['tg_done']) . '</text></g></svg>';
    }

    private static function fig(string $wear = '', bool $shades = false): string
    {
        $k = ['umbrella' => .8, 'bunny' => .84, '' => 1][$wear] ?? .9;
        $body = '<path class="jh" d="M9 51q-5-1-4-7" fill="none" stroke="currentColor" stroke-width="6" stroke-linecap="round"/><rect x="9" y="19" width="42" height="36" rx="15" fill="currentColor"/>'
            . '<ellipse cx="22.5" cy="36" rx="3.2" ry="5" fill="#16261F"/><ellipse cx="37.5" cy="36" rx="3.2" ry="5" fill="#16261F"/>';
        if ($shades) $body .= '<rect x="15.5" y="31" width="13" height="9.5" rx="4" fill="#16261F"/><rect x="31.5" y="31" width="13" height="9.5" rx="4" fill="#16261F"/><path d="M28 34.5h4" stroke="#16261F" stroke-width="2"/>';
        $body .= match ($wear) {
            'umbrella' => '<path d="M30 19V4" stroke="#f5f6f8" stroke-width="2.4" stroke-linecap="round"/><path d="M2 8C2-14 58-14 58 8Q48.7 2 39.3 8Q30 2 20.7 8Q11.3 2 2 8Z" fill="#f2d595"/><circle cx="30" cy="-10" r="3.2" fill="currentColor"/>',
            'hat' => '<path d="M11 25C11 5 49 5 49 25Z" fill="#f5f6f8"/><rect x="8.5" y="20" width="43" height="8" rx="4" fill="#f2d595"/><circle cx="30" cy="8" r="5" fill="currentColor"/>',
            'santa' => '<path d="M11 23C12 3 34-3 44 7Q52 13 52 21Q48 14 45 15L48 23Z" fill="#d9423b"/><rect x="8" y="19.5" width="44" height="8.5" rx="4.2" fill="#f5f6f8"/><circle cx="52.5" cy="22.5" r="4.4" fill="#f5f6f8"/>',
            'bunny' => '<g transform="translate(20 21) rotate(-9)"><ellipse cy="-10.5" rx="5" ry="13.5" fill="currentColor"/><ellipse cy="-12" rx="2.3" ry="8" fill="#ffb4b4"/></g><g transform="translate(40 21) rotate(9)"><ellipse cy="-10.5" rx="5" ry="13.5" fill="currentColor"/><ellipse cy="-12" rx="2.3" ry="8" fill="#ffb4b4"/></g>',
            'straw' => '<rect x="17" y="8" width="26" height="14" rx="7" fill="#f2d595"/><rect x="17" y="15.5" width="26" height="3.4" fill="#e07a5f"/><ellipse cx="30" cy="21" rx="26" ry="4.5" fill="#f2d595"/>',
            default => '',
        };
        $dot = $wear === '' ? '<circle class="jp" cx="42" cy="8" r="4.5" fill="currentColor"/>' : '';
        $open = $k == 1 ? '' : '<g transform="translate(30 58) scale(' . $k . ') translate(-30 -58)">';
        return '<svg viewBox="0 0 60 60" aria-hidden="true">' . $open . '<g class="jb">' . $body . '</g>' . $dot . ($k == 1 ? '' : '</g>') . '</svg>';
    }

    /** Bild aus app/img (falls vorhanden) */
    private static function img(string $base, string $name, string $alt, string $cls = ''): string
    {
        foreach (['webp', 'jpg', 'png'] as $ext) {
            if (is_file(__DIR__ . "/img/$name.$ext")) {
                return '<img class="' . $cls . '" src="' . htmlspecialchars("$base/img/$name.$ext") . '" alt="' . htmlspecialchars($alt) . '" loading="lazy" decoding="async">';
            }
        }
        return '';
    }

    /** Startseite je Sprache: Englisch ist Standard (/), Deutsch liegt unter /de. */
    public static function homePath(string $lang): string
    {
        return $lang === 'de' ? '/de' : '/';
    }

    /** Liefert Bilder aus app/img aus (für /img/<name>) */
    /** Adresse der Seite (https://host) – aus der Anfrage, nur gültige Hostnamen. */
    public static function origin(): string
    {
        $host = strtolower((string)($_SERVER['HTTP_HOST'] ?? ''));
        if (!preg_match('/^[a-z0-9.-]+(:\d+)?$/', $host)) $host = 'www.belvin.ai';
        return 'https://' . $host;
    }

    /** Strukturierte Daten (schema.org): Organisation, Website, App und die Fragen & Antworten der Seite. */
    private static function jsonLd(array $L, string $origin, bool $en, int $v, string $updated): string
    {
        $x = $en ? 1 : 0;
        $url = $origin . self::homePath($en ? 'en' : 'de');
        // Funktionsbereiche statt aller Einzelfunktionen – hält die Seite schlank; die volle Liste steht in llms-full.txt
        $features = [];
        foreach (self::features() as [, $title]) $features[] = $title[$x];
        $qa = [];
        foreach (array_merge($L['about_q'], $L['faq']) as [$q, $a]) $qa[] = ['@type' => 'Question', 'name' => $q, 'acceptedAnswer' => ['@type' => 'Answer', 'text' => $a]];
        $org = ['@type' => 'Organization', '@id' => $origin . '/#org', 'name' => 'Belvin', 'url' => $origin . '/',
            'description' => $L['about_def'], 'slogan' => 'Built to Execute Locally: Voice, Intelligence, Navigation',
            'address' => ['@type' => 'PostalAddress', 'addressLocality' => 'Wien', 'addressCountry' => 'AT'],
            'logo' => ['@type' => 'ImageObject', 'url' => $origin . '/img/belvin-icon-512.png', 'width' => 512, 'height' => 512],
            'image' => $origin . '/img/belvin-logo.png',
            'foundingDate' => '2026', 'foundingLocation' => ['@type' => 'Place', 'name' => 'Wien'],
            'parentOrganization' => ['@type' => 'Organization', 'name' => '2442.io', 'url' => 'https://2442.io/'],
            'sameAs' => ['https://github.com/2442io/belvin', 'https://github.com/2442io', 'https://2442.io/']];
        // Stammdaten aus dem CMS: Anschrift und Kontakt der Organisation
        if (class_exists('Cms')) {
            $lang = $en ? 'en' : 'de';
            if (Cms::v('firma') !== '') $org['legalName'] = Cms::v('firma');
            if (Cms::v('strasse') !== '') $org['address']['streetAddress'] = Cms::v('strasse');
            if (preg_match('/^(\d{4,5})\s+(.+)$/u', Cms::v('ort'), $m)) { $org['address']['postalCode'] = $m[1]; $org['address']['addressLocality'] = $m[2]; }
            if (Cms::v('uid') !== '') $org['vatID'] = Cms::v('uid');
            if (filter_var(Cms::v('email'), FILTER_VALIDATE_EMAIL)) {
                $org['email'] = Cms::v('email');
                $org['contactPoint'] = ['@type' => 'ContactPoint', 'contactType' => 'customer service', 'email' => Cms::v('email'), 'availableLanguage' => ['de', 'en']]
                    + (Cms::v('telefon') !== '' ? ['telephone' => Cms::v('telefon')] : []);
            }
        }
        $crumbs = [['@type' => 'ListItem', 'position' => 1, 'name' => 'Belvin', 'item' => $origin . '/']];
        if (!$en) $crumbs[] = ['@type' => 'ListItem', 'position' => 2, 'name' => 'Deutsch', 'item' => $origin . '/de'];
        else $crumbs[] = ['@type' => 'ListItem', 'position' => 2, 'name' => $L['about_h'], 'item' => $origin . '/#was-ist-belvin'];
        $graph = [
            $org,
            ['@type' => 'WebSite', '@id' => $origin . '/#site', 'url' => $origin . '/', 'name' => 'Belvin', 'inLanguage' => ['de', 'en'], 'publisher' => ['@id' => $origin . '/#org']],
            ['@type' => 'WebPage', '@id' => $url . '#page', 'url' => $url, 'name' => $L['title'], 'description' => $L['desc'], 'inLanguage' => $en ? 'en' : 'de',
                'isPartOf' => ['@id' => $origin . '/#site'], 'about' => ['@id' => $origin . '/#app'], 'dateModified' => $updated,
                'author' => ['@id' => $origin . '/#org'], 'publisher' => ['@id' => $origin . '/#org'], 'datePublished' => self::PUBLISHED,
                'breadcrumb' => ['@id' => $url . '#crumbs'],
                'speakable' => ['@type' => 'SpeakableSpecification', 'cssSelector' => ['.about .def', '.about .aq p', 'h1', '.lead']]],
            ['@type' => 'BreadcrumbList', '@id' => $url . '#crumbs', 'itemListElement' => $crumbs],
            ['@type' => 'Article', '@id' => $url . '#article', 'headline' => $L['about_h'], 'name' => $L['title'], 'description' => $L['desc'],
                'articleBody' => $L['about_def'] . ' ' . $L['about_name'], 'inLanguage' => $en ? 'en' : 'de',
                'datePublished' => self::PUBLISHED, 'dateModified' => $updated, 'mainEntityOfPage' => ['@id' => $url . '#page'],
                'image' => $origin . '/img/m_desktop_start_' . ($en ? 'en' : 'de') . '.webp',
                'author' => ['@type' => 'Organization', '@id' => $origin . '/#org', 'name' => 'Belvin', 'url' => $origin . '/'], 'publisher' => ['@id' => $origin . '/#org']],
            ['@type' => 'SoftwareApplication', '@id' => $origin . '/#app', 'name' => 'Belvin', 'alternateName' => 'Belvin AI', 'url' => $origin . '/',
                'description' => $L['about_def'], 'applicationCategory' => 'ProductivityApplication', 'applicationSubCategory' => $en ? 'AI agent' : 'KI-Agent',
                'operatingSystem' => 'macOS, Android', 'inLanguage' => ['de', 'en'], 'isAccessibleForFree' => true,
                'offers' => ['@type' => 'Offer', 'price' => '0', 'priceCurrency' => 'EUR'],
                'downloadUrl' => [self::DL_MAC, self::DL_ANDROID], 'featureList' => $features, 'dateModified' => $updated,
                'publisher' => ['@id' => $origin . '/#org']],
            ['@type' => 'FAQPage', '@id' => $url . '#faq', 'inLanguage' => $en ? 'en' : 'de', 'mainEntity' => $qa],
        ];
        // </script> im Text kann nicht vorkommen: Schrägstriche und spitze Klammern werden maskiert
        return (string)json_encode(['@context' => 'https://schema.org', '@graph' => $graph], JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP);
    }

    private static function plain(string $body, string $type = 'text/plain; charset=utf-8'): never
    {
        header_remove('Cache-Control');
        header('Content-Type: ' . $type);
        header('Cache-Control: public, max-age=3600');
        echo $body;
        exit;
    }

    /** robots.txt: alles Öffentliche ist für Suchmaschinen und KI-Suchen frei, Konto und Schnittstelle nicht. */
    public static function robots(string $base): never
    {
        $o = self::origin() . $base;
        $bots = ['GPTBot', 'OAI-SearchBot', 'ChatGPT-User', 'ClaudeBot', 'Claude-SearchBot', 'Claude-User', 'PerplexityBot', 'Perplexity-User', 'Google-Extended', 'Applebot-Extended', 'Bingbot', 'CCBot', 'Amazonbot', 'meta-externalagent', 'MistralAI-User', 'DuckAssistBot'];
        $t = "User-agent: *\nAllow: /\nDisallow: /api\nDisallow: /admin\nDisallow: /konto\nDisallow: /login\nDisallow: /token\nDisallow: /control\n\n";
        foreach ($bots as $b) $t .= "User-agent: $b\nAllow: /\n\n";
        self::plain($t . "Sitemap: $o/sitemap.xml\n");
    }

    public static function sitemap(string $base): never
    {
        $o = htmlspecialchars(self::origin() . $base, ENT_XML1);
        $d = self::UPDATED;
        $x = '<?xml version="1.0" encoding="UTF-8"?>' . "\n" . '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">' . "\n";
        $d = self::updatedDate();
        foreach (['/', '/de'] as $p) {
            $x .= "<url><loc>$o$p</loc><lastmod>$d</lastmod><changefreq>weekly</changefreq>"
                . "<xhtml:link rel=\"alternate\" hreflang=\"en\" href=\"$o/\"/><xhtml:link rel=\"alternate\" hreflang=\"de\" href=\"$o/de\"/><xhtml:link rel=\"alternate\" hreflang=\"x-default\" href=\"$o/\"/></url>\n";
        }
        foreach (Cms::PAGES as $k => [$pde, $pen]) {
            foreach (['de' => $pde, 'en' => $pen] as $l => $p) {
                if (Cms::hasPlaceholder(Cms::legalShown($k, $l))) continue;   // unfertige Rechtsseiten stehen auf noindex
                $x .= "<url><loc>$o$p</loc><lastmod>$d</lastmod><changefreq>yearly</changefreq></url>\n";
            }
        }
        $x .= "<url><loc>$o/medien</loc><lastmod>$d</lastmod><changefreq>monthly</changefreq></url>\n<url><loc>$o/en/media</loc><lastmod>$d</lastmod><changefreq>monthly</changefreq></url>\n";
        self::plain($x . "</urlset>\n", 'application/xml; charset=utf-8');
    }

    /** llms.txt: die Seite als knapper Text für KI-Suchen – Definition, Eckdaten, alle Funktionen, Fragen & Antworten. */
    public static function llms(string $base, bool $full): never
    {
        $o = self::origin() . $base;
        $L = self::texts('de'); $E = self::texts('en');
        $t = "# Belvin\n\n> " . $E['about_def'] . ' ' . $E['about_name'] . "\n\n";
        foreach ($E['about_facts'] as [$k, $v]) $t .= "- $k: $v\n";
        $t .= "- Download (Mac): " . self::DL_MAC . "\n- Download (Android): " . self::DL_ANDROID . "\n- Last updated: " . self::UPDATED . "\n\n";
        $t .= "## Pages\n\n- [Belvin (English)]($o/): " . $E['desc'] . "\n- [Belvin (Deutsch)]($o/de): " . $L['desc'] . "\n"
            . "- [Media & logo]($o/en/media): logo files (SVG, PNG), colours and a short description for press and partners\n"
            . "- [Imprint]($o/en/imprint)\n- [Privacy Policy]($o/en/privacy)\n- [Terms of Service]($o/en/terms)\n\n";
        $t .= "## What is Belvin?\n\n";
        foreach ($E['about_q'] as [$q, $a]) $t .= "### $q\n$a\n\n";
        $t .= "## Features\n\n";
        foreach (self::features() as [, $title, $sub, $items]) {
            $t .= "### " . $title[1] . "\n" . $sub[1] . "\n\n";
            foreach ($items as $it) $t .= '- ' . $it[1][1] . ($full ? ': ' . $it[2][1] : '') . "\n";
            $t .= "\n";
        }
        $t .= "## FAQ\n\n";
        foreach ($E['faq'] as [$q, $a]) $t .= "### $q\n$a\n\n";
        if ($full) {
            $t .= "## Deutsch\n\n> " . $L['about_def'] . ' ' . $L['about_name'] . "\n\n";
            foreach ($L['about_q'] as [$q, $a]) $t .= "### $q\n$a\n\n";
            foreach ($L['faq'] as [$q, $a]) $t .= "### $q\n$a\n\n";
        } else {
            $t .= "## More\n\n- [Full text]($o/llms-full.txt)\n";
        }
        self::plain($t, 'text/markdown; charset=utf-8');
    }

    /** Datum des Stands: das jüngere aus dem Code-Stand und der letzten Änderung im CMS. */
    public static function updatedDate(): string
    {
        $cms = class_exists('Cms') ? Cms::updated() : 0;
        $d = $cms ? gmdate('Y-m-d', $cms) : '';
        return $d > self::UPDATED ? $d : self::UPDATED;
    }

    public static function humanDate(string $iso, bool $en): string
    {
        $t = strtotime($iso . ' 12:00:00 UTC');
        if ($en) return gmdate('F j, Y', $t);
        $m = ['Jänner', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
        return gmdate('j', $t) . '. ' . $m[(int)gmdate('n', $t) - 1] . ' ' . gmdate('Y', $t);
    }

    const FOOT_CSS = 'footer.ft{margin-top:90px;background:#0f172a;color:#cbd5e1;font-size:15px}footer.ft a{color:#cbd5e1;text-decoration:none}footer.ft a:hover{color:#fff;text-decoration:underline}'
        . '.ftg{max-width:1160px;margin:0 auto;padding:54px 24px 30px;display:grid;grid-template-columns:1.6fr repeat(4,1fr);gap:34px}'
        . '.ftb .fl{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:#fff}.ftb .fl svg{width:34px;height:34px;color:#b4d9c9;overflow:visible}.ftb p{margin:12px 0 0;color:#94a3b8;line-height:1.55;max-width:300px}.ftb .mot{color:#cbd5e1;font-size:13.5px}'
        . '.ftc h2{font-size:12px;letter-spacing:.09em;text-transform:uppercase;color:#94a3b8;margin:4px 0 14px;font-weight:700}.ftc ul{list-style:none;margin:0;padding:0;display:grid;gap:9px}'
        . '.ftl{max-width:1160px;margin:0 auto;padding:18px 24px 34px;border-top:1px solid rgba(148,163,184,.2);display:flex;gap:10px 24px;flex-wrap:wrap;justify-content:space-between;color:#94a3b8;font-size:13.5px}'
        . '@media(max-width:900px){.ftg{grid-template-columns:1fr 1fr;gap:28px 20px}.ftb{grid-column:1/-1}}';

    /** Footer mit Marke, Produkt-, Rechts- und Netzwerk-Links – für Startseite und Rechtsseiten. */
    public static function footer(array $L, string $base, string $lang): string
    {
        $en = $lang === 'en';
        $h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES);
        $home = $base . self::homePath($lang);
        $li = fn(string $href, string $text, bool $ext = false) => '<li><a href="' . $h($href) . '"' . ($ext ? ' rel="noopener"' : '') . '>' . $h($text) . '</a></li>';
        $f = $L['f_links'];
        $product = $li($home . '#funktionen', $f[0]) . $li($home . '#agentteams', $f[1]) . $li($home . '#was-ist-belvin', $f[2]) . $li($home . '#faq', $f[3])
            . $li(self::DL_MAC, $f[4], true) . $li(self::DL_ANDROID, $f[5], true);
        $legal = '';
        foreach (Cms::PAGES as [$pde, $pen, $tde, $ten]) $legal .= $li($base . ($en ? $pen : $pde), $en ? $ten : $tde);
        $contact = trim((string)($L['contact'] ?? ''));
        if ($contact === '') $contact = Cms::v('email');   // sonst die E-Mail aus den Stammdaten
        if ($contact !== '' && filter_var($contact, FILTER_VALIDATE_EMAIL)) $legal .= $li('mailto:' . $contact, $L['f_contact']);
        $net = $li('https://2442.io/', '2442.io', true) . $li('https://snaff.ai/', 'snaff.ai', true) . $li('https://returnbob.com/', 'returnbob.com', true) . $li('https://anyai.fyi/', 'anyai.fyi', true);
        $more = $li($base . ($en ? '/en/media' : '/medien'), $L['f_media']) . $li($base . '/admin', $L['account']) . $li($base . '/api', 'API') . $li($base . '/llms.txt', 'llms.txt')
            . $li($base . self::homePath($en ? 'de' : 'en'), $en ? 'Deutsch' : 'English');
        $upd = self::updatedDate();
        $col = fn(string $title, string $items) => '<nav class="ftc" aria-label="' . $h($title) . '"><h2>' . $h($title) . '</h2><ul>' . $items . '</ul></nav>';
        return '<footer class="ft"><div class="ftg"><div class="ftb"><a class="fl" href="' . $h($home) . '"><svg viewBox="0 0 60 60" aria-hidden="true">' . self::figInner() . '</svg>Belvin</a>'
            . '<p>' . $h($L['foot']) . '</p><p class="mot">Built to Execute Locally: Voice, Intelligence, Navigation.</p></div>'
            . $col($L['f_product'], $product) . $col($L['f_legal'], $legal) . $col($L['f_net'], $net) . $col($L['f_more'], $more) . '</div>'
            . '<div class="ftl"><span>' . $h(str_replace('%s', gmdate('Y'), (string)$L['copyright'])) . ' · ' . $h($L['f_made']) . '</span>'
            . '<span>' . $h($L['f_updated']) . ': <time datetime="' . $upd . '">' . self::humanDate($upd, $en) . '</time> · v' . (int)JUNELS_API_VERSION . '</span></div></footer>';
    }

    /** Pfad einer Rechtsseite → [Seite, Sprache] oder null. */
    public static function legalRoute(string $path): ?array
    {
        $p = rtrim($path, '/');
        foreach (Cms::PAGES as $k => [$de, $en]) {
            if ($p === $de) return [$k, 'de'];
            if ($p === $en) return [$k, 'en'];
        }
        // gängige englische Adressen ohne /en führen auf die deutsche Seite … bzw. die bekannten Kurzformen
        return ['/imprint' => ['imprint', 'en'], '/privacy' => ['privacy', 'en'], '/terms' => ['terms', 'en']][$p] ?? null;
    }

    /** Impressum, Datenschutz, Nutzungsbedingungen – Text aus dem CMS oder der Standardtext. */
    public static function legal(string $base, string $lang, string $page): never
    {
        $en = $lang === 'en';
        $L = self::texts($lang);
        $h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES);
        [$pde, $pen, $tde, $ten] = Cms::PAGES[$page];
        $title = $en ? $ten : $tde;
        $text = Cms::legalShown($page, $lang);
        $open = Cms::hasPlaceholder($text);
        $origin = self::origin() . $base;
        $url = $h($origin . ($en ? $pen : $pde));
        $home = $h($base . self::homePath($lang));
        $upd = self::updatedDate();
        $ld = (string)json_encode(['@context' => 'https://schema.org', '@graph' => [
            ['@type' => 'WebPage', 'url' => $origin . ($en ? $pen : $pde), 'name' => $title . ' – Belvin', 'inLanguage' => $lang, 'dateModified' => $upd,
                'isPartOf' => ['@id' => $origin . '/#site'], 'publisher' => ['@id' => $origin . '/#org']],
            ['@type' => 'BreadcrumbList', 'itemListElement' => [
                ['@type' => 'ListItem', 'position' => 1, 'name' => 'Belvin', 'item' => $origin . self::homePath($lang)],
                ['@type' => 'ListItem', 'position' => 2, 'name' => $title, 'item' => $origin . ($en ? $pen : $pde)]]],
        ]], JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP);
        header('Content-Type: text/html; charset=utf-8');
        header('Content-Language: ' . $lang);
        header("Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'");
        echo '<!doctype html><html lang="' . $lang . '"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            . '<title>' . $h($title) . ' – Belvin</title><meta name="description" content="' . $h($title . ' – Belvin, ' . ($en ? 'a brand of 2442.io' : 'eine Marke der 2442.io')) . '">'
            . '<link rel="canonical" href="' . $url . '"><link rel="alternate" hreflang="de" href="' . $h($origin . $pde) . '"><link rel="alternate" hreflang="en" href="' . $h($origin . $pen) . '">'
            . '<meta name="robots" content="' . ($open ? 'noindex,follow' : 'index,follow') . '"><meta name="theme-color" content="#f4f5f7">'
            . '<script type="application/ld+json">' . $ld . '</script><style>'
            . ':root{--bg:#f4f5f7;--ink:#2b303b;--mut:#5d6473;--line:#e1e4ea;--card:#fff;--mint:#4f9a80}*{box-sizing:border-box}'
            . 'body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI",Inter,Roboto,Arial,sans-serif}a{color:var(--mint)}'
            . 'header.lt{max-width:820px;margin:0 auto;padding:22px 24px 0;display:flex;align-items:center;justify-content:space-between}header.lt a.lg{display:flex;align-items:center;gap:9px;font-weight:800;font-size:19px;color:var(--ink);text-decoration:none}'
            . 'header.lt svg{width:30px;height:30px;color:var(--mint);overflow:visible}header.lt nav{font-size:14px}'
            . 'main{max-width:820px;margin:0 auto;padding:26px 24px 0}.crumbs{font-size:14px;color:var(--mut)}.crumbs a{color:var(--mut)}'
            . 'article{background:var(--card);border:1px solid var(--line);border-radius:24px;padding:34px 36px;margin-top:14px}article h1{font-size:clamp(28px,5vw,40px);letter-spacing:-.02em;margin:0 0 18px;line-height:1.15}'
            . 'article h2{font-size:20px;margin:28px 0 8px;letter-spacing:-.01em}article h3{font-size:17px;margin:20px 0 6px}article p{margin:0 0 12px}article ul,article ol{margin:0 0 12px;padding-left:22px}article li{margin:4px 0}'
            . '.upd{color:var(--mut);font-size:14px;margin-top:24px}.note{background:#fff7e6;border:1px solid #f5d79a;color:#7a4b00;border-radius:14px;padding:10px 14px;font-size:14.5px;margin:0 0 18px}'
            . '@media(max-width:600px){article{padding:24px 20px}}' . self::FOOT_CSS . '</style></head><body>'
            . '<header class="lt"><a class="lg" href="' . $home . '"><svg viewBox="0 0 60 60" aria-hidden="true">' . self::figInner() . '</svg>Belvin</a>'
            . '<nav><a href="' . $h($base . ($en ? $pde : $pen)) . '" hreflang="' . ($en ? 'de' : 'en') . '">' . ($en ? 'Deutsch' : 'English') . '</a></nav></header>'
            . '<main><nav class="crumbs" aria-label="Breadcrumb"><a href="' . $home . '">Belvin</a> › ' . $h($title) . '</nav><article><h1>' . $h($title) . '</h1>'
            . ($open ? '<p class="note">' . ($en ? 'This page is still being completed – details in [square brackets] will follow.' : 'Diese Seite wird noch ergänzt – Angaben in [eckigen Klammern] folgen.') . '</p>' : '')
            . Cms::block($text)
            . '<p class="upd">' . $h($L['f_updated']) . ': <time datetime="' . $upd . '">' . self::humanDate($upd, $en) . '</time></p>'
            . '<p><a href="' . $home . '">← ' . $h($L['f_back']) . '</a></p></article></main>' . self::footer($L, $base, $lang) . '</body></html>';
        exit;
    }

    /** Medienseite: Logo-Dateien zum Laden und Einbinden, Farben, Kurztext. */
    public static function media(string $base, string $lang): never
    {
        $en = $lang === 'en';
        $L = self::texts($lang);
        $h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES);
        $origin = self::origin() . $base;
        $path = $en ? '/en/media' : '/medien';
        $home = $h($base . self::homePath($lang));
        $upd = self::updatedDate();
        $title = $en ? 'Media & logo' : 'Medien & Logo';
        $desc = $en ? 'Belvin logo as SVG and PNG for light and dark backgrounds, colours and a short description – free to use when you write about Belvin.'
            : 'Belvin-Logo als SVG und PNG für helle und dunkle Hintergründe, Farben und Kurztext – frei nutzbar, wenn du über Belvin berichtest.';
        $t = $en ? ['Logo', 'for light backgrounds', 'for dark backgrounds', 'Mark only', 'App icon', 'Embed on your site', 'Copy this line – the logo then always loads from here in its current version.',
                'Colours', 'About Belvin', 'Use', ['Use the logo unchanged: do not recolour, distort or add effects.', 'Keep clear space around it – at least the height of the red dot.', 'Do not use it in a way that suggests we endorse or operate your product.', 'Belvin is a brand of 2442.io.'], 'All files as ZIP', 'Questions about use', 'with wordmark']
            : ['Logo', 'für helle Hintergründe', 'für dunkle Hintergründe', 'Nur Bildmarke', 'App-Symbol', 'Auf deiner Seite einbinden', 'Kopiere diese Zeile – das Logo lädt dann immer in der aktuellen Fassung von hier.',
                'Farben', 'Über Belvin', 'Verwendung', ['Nutze das Logo unverändert: nicht umfärben, verzerren oder mit Effekten versehen.', 'Lass rundherum Platz – mindestens die Höhe des roten Punkts.', 'Verwende es nicht so, als würden wir dein Produkt empfehlen oder betreiben.', 'Belvin ist eine Marke der 2442.io.'], 'Alle Dateien als ZIP', 'Fragen zur Verwendung', 'mit Schriftzug'];
        $img = fn(string $f) => $h($base . '/img/' . $f);
        $tile = function (string $name, string $sub, string $prev, bool $dark, array $files) use ($h, $img) {
            $links = '';
            foreach ($files as $f) $links .= '<a href="' . $img($f) . '" download>' . strtoupper(pathinfo($f, PATHINFO_EXTENSION)) . '</a>';
            return '<figure class="lt' . ($dark ? ' dk' : '') . '"><div class="pv"><img src="' . $img($prev) . '" alt="Belvin ' . $h($name) . '" loading="lazy"></div>'
                . '<figcaption><b>' . $h($name) . '</b><span>' . $h($sub) . '</span><span class="dl">' . $links . '</span></figcaption></figure>';
        };
        $tiles = $tile($t[0], $t[13] . ' · ' . $t[1], 'belvin-logo.svg', false, ['belvin-logo.svg', 'belvin-logo.png'])
            . $tile($t[0], $t[13] . ' · ' . $t[2], 'belvin-logo-white.svg', true, ['belvin-logo-white.svg', 'belvin-logo-white.png'])
            . $tile($t[3], $t[1], 'belvin-mark.svg', false, ['belvin-mark.svg', 'belvin-mark.png'])
            . $tile($t[3], $t[2], 'belvin-mark-light.svg', true, ['belvin-mark-light.svg', 'belvin-mark-light.png'])
            . $tile($t[4], '512 × 512', 'belvin-icon.svg', false, ['belvin-icon.svg', 'belvin-icon-512.png']);
        $snippet = '<a href="' . $origin . '/"><img src="' . $origin . '/img/belvin-logo.svg" alt="Belvin" height="40"></a>';
        $cols = '';
        foreach ([['#4F9A80', $en ? 'Mint (figure, light)' : 'Mint (Figur, hell)'], ['#B4D9C9', $en ? 'Mint light (figure, dark)' : 'Mint hell (Figur, dunkel)'], ['#FF6B5B', $en ? 'Coral (dot)' : 'Koralle (Punkt)'], ['#2B303B', $en ? 'Ink (text, icon)' : 'Tinte (Schrift, Symbol)'], ['#F4F5F7', $en ? 'Background' : 'Hintergrund']] as [$hex, $n]) {
            $cols .= '<div class="cl"><i style="background:' . $hex . '"></i><b>' . $hex . '</b><span>' . $h($n) . '</span></div>';
        }
        $rules = '';
        foreach ($t[10] as $r) $rules .= '<li>' . $h($r) . '</li>';
        $mail = Cms::v('email');
        $ld = (string)json_encode(['@context' => 'https://schema.org', '@graph' => [
            ['@type' => 'WebPage', 'url' => $origin . $path, 'name' => $title . ' – Belvin', 'description' => $desc, 'inLanguage' => $lang, 'dateModified' => $upd,
                'isPartOf' => ['@id' => $origin . '/#site'], 'publisher' => ['@id' => $origin . '/#org'],
                'primaryImageOfPage' => ['@type' => 'ImageObject', 'url' => $origin . '/img/belvin-logo.png', 'width' => 1600, 'height' => 585, 'caption' => 'Belvin Logo']],
            ['@type' => 'BreadcrumbList', 'itemListElement' => [
                ['@type' => 'ListItem', 'position' => 1, 'name' => 'Belvin', 'item' => $origin . self::homePath($lang)],
                ['@type' => 'ListItem', 'position' => 2, 'name' => $title, 'item' => $origin . $path]]],
        ]], JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP);
        header('Content-Type: text/html; charset=utf-8');
        header('Content-Language: ' . $lang);
        header("Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'");
        echo '<!doctype html><html lang="' . $lang . '"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            . '<title>' . $h($title) . ' – Belvin</title><meta name="description" content="' . $h($desc) . '">'
            . '<link rel="canonical" href="' . $h($origin . $path) . '"><link rel="alternate" hreflang="de" href="' . $h($origin . '/medien') . '"><link rel="alternate" hreflang="en" href="' . $h($origin . '/en/media') . '">'
            . '<meta name="robots" content="index,follow,max-image-preview:large"><meta property="og:title" content="' . $h($title) . ' – Belvin"><meta property="og:description" content="' . $h($desc) . '">'
            . '<meta property="og:image" content="' . $h($origin . '/img/belvin-logo.png') . '"><meta property="og:url" content="' . $h($origin . $path) . '"><meta name="theme-color" content="#f4f5f7">'
            . '<script type="application/ld+json">' . $ld . '</script><style>'
            . ':root{--bg:#f4f5f7;--ink:#2b303b;--mut:#5d6473;--line:#e1e4ea;--card:#fff;--mint:#4f9a80}*{box-sizing:border-box}'
            . 'body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Inter,Roboto,Arial,sans-serif}a{color:var(--mint)}'
            . 'header.lt0{max-width:1040px;margin:0 auto;padding:22px 24px 0;display:flex;align-items:center;justify-content:space-between}header.lt0 a.lg img{height:34px;display:block}header.lt0 nav{font-size:14px}'
            . 'main{max-width:1040px;margin:0 auto;padding:26px 24px 0}.crumbs{font-size:14px;color:var(--mut)}.crumbs a{color:var(--mut)}'
            . 'h1{font-size:clamp(30px,5vw,44px);letter-spacing:-.02em;margin:10px 0 8px;line-height:1.12}.lead{color:var(--mut);max-width:720px;margin:0 0 26px}h2{font-size:22px;margin:40px 0 14px;letter-spacing:-.01em}'
            . '.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:16px}figure.lt{margin:0;background:var(--card);border:1px solid var(--line);border-radius:22px;overflow:hidden}'
            . '.pv{display:grid;place-items:center;height:170px;padding:26px;background:#f4f5f7}.dk .pv{background:#0f172a}.pv img{max-height:76px;max-width:80%}figcaption{padding:14px 18px 16px;display:grid;gap:2px}'
            . 'figcaption span{color:var(--mut);font-size:14px}.dl{display:flex;gap:8px;margin-top:10px}.dl a,.zip{display:inline-block;background:var(--ink);color:#fff;text-decoration:none;font-weight:650;font-size:13.5px;padding:8px 14px;border-radius:10px}'
            . '.zip{margin-top:18px;font-size:15px;padding:11px 18px}pre{background:#0f172a;color:#e2e8f0;border-radius:16px;padding:16px 18px;overflow:auto;font:13.5px/1.6 ui-monospace,Menlo,monospace;white-space:pre-wrap;word-break:break-all;user-select:all;margin:8px 0 0}'
            . '.cls{display:grid;grid-template-columns:repeat(auto-fill,minmax(170px,1fr));gap:12px}.cl{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:12px;display:grid;gap:2px}.cl i{display:block;height:54px;border-radius:10px;border:1px solid var(--line);margin-bottom:8px}'
            . '.cl b{font:650 14px/1.2 ui-monospace,Menlo,monospace;user-select:all}.cl span{color:var(--mut);font-size:13.5px}.box{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:20px 24px}.box p{margin:0 0 8px;user-select:all}.box ul{margin:0;padding-left:20px}.box li{margin:5px 0}'
            . '.muted{color:var(--mut);font-size:14.5px}' . self::FOOT_CSS . '</style></head><body>'
            . '<header class="lt0"><a class="lg" href="' . $home . '"><img src="' . $img('belvin-logo.svg') . '" alt="Belvin"></a>'
            . '<nav><a href="' . $h($base . ($en ? '/medien' : '/en/media')) . '" hreflang="' . ($en ? 'de' : 'en') . '">' . ($en ? 'Deutsch' : 'English') . '</a></nav></header>'
            . '<main><nav class="crumbs" aria-label="Breadcrumb"><a href="' . $home . '">Belvin</a> › ' . $h($title) . '</nav><h1>' . $h($title) . '</h1><p class="lead">' . $h($desc) . '</p>'
            . '<div class="grid">' . $tiles . '</div><a class="zip" href="' . $img('belvin-media.zip') . '" download>' . $h($t[11]) . '</a>'
            . '<h2>' . $h($t[5]) . '</h2><p class="muted">' . $h($t[6]) . '</p><pre>' . $h($snippet) . '</pre>'
            . '<h2>' . $h($t[7]) . '</h2><div class="cls">' . $cols . '</div>'
            . '<h2>' . $h($t[8]) . '</h2><div class="box"><p>' . $h($L['about_def']) . '</p><p class="muted">' . $h($L['about_name']) . '</p></div>'
            . '<h2>' . $h($t[9]) . '</h2><div class="box"><ul>' . $rules . '</ul>'
            . (filter_var($mail, FILTER_VALIDATE_EMAIL) ? '<p class="muted" style="margin-top:12px;user-select:auto">' . $h($t[12]) . ': <a href="mailto:' . $h($mail) . '">' . $h($mail) . '</a></p>' : '') . '</div>'
            . '<p class="muted" style="margin-top:24px">' . $h($L['f_updated']) . ': <time datetime="' . $upd . '">' . self::humanDate($upd, $en) . '</time></p></main>'
            . self::footer($L, $base, $lang) . '</body></html>';
        exit;
    }

    public static function asset(string $file): never
    {
        $file = basename($file);
        // bis v42 gab es die App-Bilder nur auf Deutsch und ohne Sprachkürzel – alte Adressen zeigen die englische Fassung
        if (preg_match('/^(m_[a-z_]+)\.webp$/', $file, $m) && !is_file(__DIR__ . '/img/' . $file)) $file = $m[1] . '_en.webp';
        $f = __DIR__ . '/img/' . $file;
        $types = ['webp' => 'image/webp', 'jpg' => 'image/jpeg', 'png' => 'image/png', 'svg' => 'image/svg+xml', 'zip' => 'application/zip'];
        $ext = strtolower(pathinfo($f, PATHINFO_EXTENSION));
        if (!isset($types[$ext]) || !is_file($f)) { http_response_code(404); exit; }
        header_remove('Cache-Control');
        header('Content-Type: ' . $types[$ext]);
        header('Cache-Control: public, max-age=604800');
        // Logos dürfen auf anderen Seiten eingebunden werden
        header('Access-Control-Allow-Origin: *');
        header('Cross-Origin-Resource-Policy: cross-origin');
        if ($ext === 'svg') header("Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; sandbox");
        if ($ext === 'zip') header('Content-Disposition: attachment; filename="' . basename($f) . '"');
        header('Content-Length: ' . filesize($f));
        readfile($f);
        exit;
    }

    public static function home(string $base, string $lang = 'en'): never
    {
        $en = $lang === 'en';
        $L = self::texts($lang);
        $x = $en ? 1 : 0;
        $h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES);
        $v = (int)JUNELS_API_VERSION;
        $tones = ['agentteams' => 'vio', 'team' => 'coral', 'verstehen' => 'mint', 'web' => 'sky', 'sprechen' => 'coral', 'erstellen' => 'sun', 'automatisieren' => 'vio', 'ueberblick' => 'sky', 'zukunft' => 'vio', 'sicher' => 'mint'];
        $nav = ''; $sections = ''; $count = 0; $si = 0;
        foreach (self::features() as [$id, $title, $sub, $items]) {
            $si++;
            $nav .= '<a href="#' . $id . '">' . $h($title[$x]) . '</a>';
            $cards = '';
            // Bento: oben die Hauptkarte breit mit einer daneben, darunter Dreierreihen; der Rest füllt die letzte Reihe
            // Neues zuerst: die neueste Funktion wird zur großen Karte des Abschnitts
            usort($items, fn($a, $b) => (int)!empty($b[3]) <=> (int)!empty($a[3]));
            $n = count($items);
            $rest = max(0, $n - 2); $tail = $rest % 3; $tailStart = $rest - $tail;
            foreach ($items as $k => $it) {
                $count++;
                if ($n < 2) $size = 'b-full';
                elseif ($k === 0) $size = 'b-hero';
                elseif ($k === 1) $size = 'b-side';
                else {
                    $pos = $k - 2;
                    $size = $pos < $tailStart ? 'b-third' : ($tail === 1 ? 'b-full' : 'b-half');
                }
                $isNew = !empty($it[3]);
                $vis = class_exists('Vis') ? Vis::for($it[1][0], $en, $base) : '';
                $cards .= '<article class="card ' . $size . ($isNew ? ' isnew' : '') . ($vis !== '' ? ' hasvis' : '') . ' t-' . $tones[$id] . ' rv">'
                    . ($vis !== '' ? '<div class="vis-wrap" aria-hidden="true">' . $vis . '</div>' : '')
                    . '<div class="wm" aria-hidden="true">' . self::icon($it[0], 220) . '</div>'
                    . '<div class="ctop"><div class="ic">' . self::icon($it[0], $size === 'b-hero' ? 30 : 22) . '</div>'
                    . ($isNew ? '<span class="new">' . $L['new'] . '</span>' : '<span class="no">' . sprintf('%02d', $k + 1) . '</span>') . '</div>'
                    . '<h3>' . $h($it[1][$x]) . '</h3><p>' . $h($it[2][$x]) . '</p></article>';
            }
            $sections .= '<section id="' . $id . '" class="feat t-' . $tones[$id] . ($si % 2 === 0 ? ' dk' : '') . '">'
                . '<div class="sh rv"><span class="big">' . sprintf('%02d', $si) . '</span><span class="eyebrow t-' . $tones[$id] . '">' . $h($title[$x]) . '</span>'
                . '<h2>' . $h($sub[$x]) . '</h2><span class="cnt">' . $n . ' ' . ($en ? 'features' : 'Funktionen') . '<i> · ' . ($en ? 'swipe' : 'wischen') . ' →</i></span></div>'
                . '<div class="grid">' . $cards . '</div></section>';
        }
        $marq = '';
        foreach (array_merge($L['prompts'], $L['prompts']) as $k => $p) $marq .= '<span class="chip c' . ($k % 5) . '">' . ($en ? '“' : '„') . $h($p) . '“</span>';
        $stats = '';
        foreach ($L['stats'] as [$a, $b]) $stats .= '<div class="stat rv"><b>' . str_replace('%n', (string)$count, $a) . '</b><span>' . $h($b) . '</span></div>';
        $ic = fn($n, $s = 20) => self::icon($n, $s);
        $ticks = function (array $t) use ($ic) { $o = ''; foreach ($t as $li) $o .= '<li>' . $ic('check', 18) . ' ' . $li . '</li>'; return $o; };
        $hl = $L['hl'];
        $hlFig = '<i class="mini">' . self::fig() . '</i>';
        $hlT = fn($k, $tone, $rev, $vis) => '<section class="hl' . ($rev ? ' rev' : '') . ' t-' . $tone . '"><div class="txt rv"><span class="eyebrow">' . $hlFig . $hl[$k][0] . '</span><h2>' . $hl[$k][1] . '</h2><p>' . $hl[$k][2] . '</p><ul class="ticks">' . $ticks($hl[$k][3]) . '</ul></div>' . $vis . '</section>';
        // Bilder: echte App-Bilder in der Sprache der Seite (m_…_de / m_…_en), sonst gezeichnete Vorschau
        $shot = fn(string $n, string $alt, string $cls = '') => self::img($base, $n . '_' . $lang, $alt, $cls);
        $shotHero = $shot('m_start', $L['gal']['m_start'], 'shot');
        if ($shotHero === '') $shotHero = $shot('m_chat', $L['gal']['m_chat'], 'shot');
        $phoneInner = $shotHero !== '' ? $shotHero : '<div class="msgs"></div>';
        $shotRes = $shot('m_guide', $L['gal']['m_guide']);
        if ($shotRes === '') $shotRes = $shot('m_way', $L['gal']['m_way']);
        if ($shotRes === '') $shotRes = $shot('m_pilot', $L['gal']['m_pilot']);
        if ($shotRes === '') $shotRes = $shot('m_results', $L['gal']['m_results']);
        $shotTasks = $shot('m_tasks', $L['gal']['m_tasks']);
        $visWeb = $shotRes !== '' ? '<div class="vis shotvis rv"><div class="ph">' . $shotRes . '</div></div>'
            : '<div class="vis rv"><div class="win"><div class="wbar"><i></i><i></i><i></i><span>geizhals.at</span></div><div class="wbody"><div class="prog"><i></i></div></div></div></div>';
        $wave = '';
        foreach ([40, 70, 55, 85, 45, 75, 35, 65, 50, 80, 40] as $k => $hh) $wave .= '<i style="--hh:' . $hh . 'px;animation-delay:' . ($k / 10) . 's"></i>';
        $lines = '';
        foreach ($L['tr'] as [$a, $b]) $lines .= '<div class="ln"><small>' . $h($a) . '</small>' . $h($b) . '</div>';
        $shotTalk = $shot('m_talk', $L['gal']['m_talk']);
        $visTalk = $shotTalk !== '' ? '<div class="vis shotvis rv"><div class="ph">' . $shotTalk . '</div></div>' : '<div class="vis rv"><div class="wave">' . $wave . '</div><div class="lines">' . $lines . '</div></div>';
        $visSkills = $shotTasks !== '' ? '<div class="vis shotvis rv"><div class="ph">' . $shotTasks . '</div></div>' : '<div class="vis rv"></div>';
        $visSafe = '<div class="vis rv"><div class="devs"><div class="dev mac">' . $ic('device', 40) . '</div><div class="link"><div class="lock">' . $ic('lock', 26) . '</div></div><div class="dev and">' . $ic('device', 30) . '</div></div></div>';
        $highlights = $hlT(0, 'sky', false, $visWeb) . $hlT(1, 'coral', true, $visTalk) . $hlT(2, 'vio', false, $visSkills) . $hlT(3, 'mint', true, $visSafe);
        // Galerie
        $strip = '';
        foreach (['m_start', 'm_over', 'm_quick', 'm_guide', 'm_talk', 'm_standup', 'm_team', 'm_way', 'm_pilot_report', 'm_weather', 'm_chat', 'm_cards', 'm_results', 'm_tasks', 'm_flow', 'm_watch', 'm_skills'] as $n) {
            $im = $shot($n, $L['gal'][$n]);
            if ($im !== '') $strip .= '<figure class="rv"><div class="fr">' . $im . '</div><figcaption>' . $h($L['gal'][$n]) . '</figcaption></figure>';
        }
        $desk = $shot('m_desktop_start', 'Belvin – Mac');
        if ($desk === '') $desk = $shot('m_desktop', 'Belvin – Mac');
        $desk2 = $shot('m_desktop_guide', $L['gal']['m_guide']);
        $desk3 = $shot('m_desktop_agent', $L['gal']['m_agent']);
        $figSvg = self::fig();
        $figs = '';
        foreach ($L['fig'] as [$cls, $col, $name, $txt]) {
            $figs .= '<div class="figc ' . $cls . ' rv" style="color:' . $col . '">' . $figSvg . '<b style="color:#f5f6f8">' . $h($name) . '</b><span>' . $h($txt) . '</span></div>';
        }
        $wears = '';
        foreach ($L['wear'] as $i => [$name, $txt]) $wears .= '<div class="wearc"><i>' . ($i + 1) . '</i><b>' . $h($name) . '</b><span>' . $h($txt) . '</span></div>';
        $figures = '<section class="figs"><span class="eyebrow t-mint">' . $h($L['fig_e']) . '</span><h2>' . $h($L['fig_h']) . '</h2><p>' . $h($L['fig_p']) . '</p><div class="figrow">' . $figs . '</div>'
            . '<h3 class="wearh">' . $h($L['wear_h']) . '</h3><p>' . $h($L['wear_p']) . '</p><div class="tgwrap"><div class="tgbox">' . self::teamGraphic($L, $h) . '</div><div class="wearrow">' . $wears . '</div></div><p style="margin:22px auto 0"><a href="#agentteams">' . $h($L['wear_more']) . ' →</a></p></section>';
        $says = '';
        foreach ($L['say'] as $k => $t) $says .= '<span style="animation-delay:' . ($k * 4) . 's">' . $h($t) . '</span>';
        $hello = '<div class="hello"><div class="tile">' . $figSvg . '</div><div class="talk" aria-label="' . $h($L['say'][0]) . '">' . $says . '</div></div>';
        $gallery = $strip === '' ? '' : '<section class="gallery" id="bilder"><span class="eyebrow t-sun">' . $h($L['gal_e']) . '</span><h2>' . $h($L['gal_h']) . '</h2><p>' . $h($L['gal_p']) . '</p>'
            . ($desk !== '' ? '<div class="mac rv"><div class="wbar"><i></i><i></i><i></i><span>Belvin</span></div>' . $desk . '</div>' : '')
            . ($desk2 !== '' ? '<div class="mac rv"><div class="wbar"><i></i><i></i><i></i><span>' . $h($L['gal']['m_guide']) . '</span></div>' . $desk2 . '</div>' : '')
            . ($desk3 !== '' ? '<div class="mac rv"><div class="wbar"><i></i><i></i><i></i><span>' . $h($L['gal']['m_agent']) . '</span></div>' . $desk3 . '</div>' : '')
            . '</div><div class="strip">' . $strip . '</div><div class="wrap">' . '';
        $steps = '';
        foreach ($L['steps'] as $k => [$a, $b]) $steps .= '<div class="st rv t-' . ['mint', 'sky', 'vio'][$k] . '"><i>' . ($k + 1) . '</i><h3>' . $a . '</h3><p>' . $b . '</p></div>';
        $faq = '';
        foreach ($L['faq'] as [$q, $a]) $faq .= '<details><summary><h3>' . $h($q) . '</h3></summary><p>' . $h($a) . '</p></details>';
        $notes = '';
        foreach ($L['notes'] as $n) $notes .= '<span>' . $ic('check', 16) . ' ' . $h($n) . '</span>';
        [$n1, $n2, $n3, $n4] = $L['nav'];
        $mac = $h(self::DL_MAC); $and = $h(self::DL_ANDROID); $admin = $h($base . '/admin'); $api = $h($base . '/api');
        $origin = self::origin() . $base;
        $deUrl = $h($origin . '/de'); $enUrl = $h($origin . '/');
        $canon = $en ? $enUrl : $deUrl;
        $ogImg = $h($origin . '/img/m_desktop_start_' . $lang . '.webp');
        $updated = self::updatedDate(); $published = self::PUBLISHED;
        $ld = self::jsonLd($L, $origin, $en, $v, $updated);
        $footer = self::footer($L, $base, $lang);
        $footCss = self::FOOT_CSS;
        header('Last-Modified: ' . gmdate('D, d M Y H:i:s', strtotime($updated . ' 12:00:00 UTC')) . ' GMT');
        // „Was ist Belvin?“ – ein Definitionssatz, Eckdaten und Fragen als Überschriften (auch für KI-Suchen gut zitierbar)
        $facts = '';
        foreach ($L['about_facts'] as [$k, $val]) $facts .= '<div><dt>' . $h($k) . '</dt><dd>' . $h($val) . '</dd></div>';
        $aq = '';
        foreach ($L['about_q'] as [$q, $a]) $aq .= '<article><h3>' . $h($q) . '</h3><p>' . $h($a) . '</p></article>';
        $about = '<section class="about" id="was-ist-belvin"><span class="eyebrow t-mint">' . $h($L['about_e']) . '</span><h2>' . $h($L['about_h']) . '</h2>'
            . '<p class="def"><strong>' . $h($L['about_def']) . '</strong> ' . $h($L['about_name']) . '</p>'
            . '<dl class="facts">' . $facts . '</dl><div class="aq">' . $aq . '</div>'
            . '<p class="upd">' . ($en ? 'Published' : 'Veröffentlicht') . ': <time datetime="' . $published . '" itemprop="datePublished">' . ($en ? 'December 14, 2026' : '14. Dezember 2026') . '</time> · '
            . $h($L['updated']) . ': <time datetime="' . $updated . '" itemprop="dateModified">' . self::humanDate($updated, $en) . '</time> · ' . ($en ? 'By' : 'Von') . ' Belvin, ' . ($en ? 'Vienna' : 'Wien') . '</p></section>';
        $onDe = $en ? '' : ' class="on"'; $onEn = $en ? ' class="on"' : '';
        $htmlLang = $en ? 'en' : 'de';
        $icDev = $ic('device'); $icLock = $ic('lock', 18); $icMic = $ic('mic', 18); $icGlobe = $ic('globe', 18);
        $visCss = class_exists('Vis') ? Vis::css() : '';
        header('Content-Type: text/html; charset=utf-8');
        header('Content-Language: ' . $htmlLang);
        $ogLocale = $en ? 'en_US' : 'de_AT';
        header("Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'");
        echo <<<HTML
<!doctype html><html lang="{$htmlLang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{$h($L['title'])}</title>
<meta name="description" content="{$h($L['desc'])}">
<link rel="canonical" href="{$canon}">
<link rel="alternate" hreflang="de" href="{$deUrl}"><link rel="alternate" hreflang="en" href="{$enUrl}"><link rel="alternate" hreflang="x-default" href="{$enUrl}">
<meta name="robots" content="index,follow,max-snippet:-1,max-image-preview:large">
<meta name="date" content="{$updated}"><meta property="article:published_time" content="{$published}"><meta property="article:modified_time" content="{$updated}"><meta property="og:updated_time" content="{$updated}">
<meta name="author" content="Belvin"><meta name="application-name" content="Belvin">
<meta property="og:type" content="website"><meta property="og:site_name" content="Belvin"><meta property="og:title" content="{$h($L['title'])}"><meta property="og:description" content="{$h($L['desc'])}"><meta property="og:url" content="{$canon}"><meta property="og:locale" content="{$ogLocale}">
<meta property="og:image" content="{$ogImg}"><meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="{$ogImg}"><meta name="twitter:title" content="{$h($L['title'])}"><meta name="twitter:description" content="{$h($L['desc'])}">
<link rel="alternate" type="text/plain" title="llms.txt" href="{$h($origin)}/llms.txt">
<script type="application/ld+json">{$ld}</script>
<meta name="theme-color" content="#f4f5f7">
<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 60 60'%3E%3Crect width='60' height='60' rx='14' fill='%23565d6c'/%3E%3Cg transform='translate(12 12) scale(.6)' fill='%23b4d9c9'%3E%3Cpath d='M9 51q-5-1-4-7' fill='none' stroke='%23b4d9c9' stroke-width='6' stroke-linecap='round'/%3E%3Crect x='9' y='19' width='42' height='36' rx='15'/%3E%3Ccircle cx='42' cy='8' r='4.5'/%3E%3C/g%3E%3Cg transform='translate(12 12) scale(.6)' fill='%2316261f'%3E%3Cellipse cx='22.5' cy='36' rx='3.2' ry='5'/%3E%3Cellipse cx='37.5' cy='36' rx='3.2' ry='5'/%3E%3C/g%3E%3C/svg%3E">
<style>.i{fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
:root{--bg:#f4f5f7;--ink:#2b303b;--mut:#5d6473;--line:#e1e4ea;--card:#fff;--mint:#4f9a80;--mint2:#e3f1ec;--sky:#3b82f6;--sky2:#e6efff;--coral:#ff6b5b;--coral2:#ffe9e5;--sun:#f5a524;--sun2:#fff3dc;--vio:#8b5cf6;--vio2:#f0eaff;--sh:0 1px 2px rgba(29,36,51,.04),0 12px 32px -12px rgba(29,36,51,.14)}
*{box-sizing:border-box}html{scroll-behavior:smooth}
/* nichts darf die Seite breiter machen als das Fenster (Handy: kein Wischen nach rechts) */
html{overflow-x:hidden;overflow-x:clip;max-width:100%}.hero,.end{overflow-x:hidden;overflow-x:clip}
body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Inter,Roboto,Arial,sans-serif;overflow-x:hidden}
a{color:inherit}.wrap{max-width:1160px;margin:0 auto;padding:0 22px}
h1,h2,h3{letter-spacing:-.02em;line-height:1.12}
.t-mint{--c:var(--mint);--c2:var(--mint2)}.t-sky{--c:var(--sky);--c2:var(--sky2)}.t-coral{--c:var(--coral);--c2:var(--coral2)}.t-sun{--c:#d98a00;--c2:var(--sun2)}.t-vio{--c:var(--vio);--c2:var(--vio2)}
/* Kopf */
header.top{position:sticky;top:0;z-index:9;background:rgba(244,245,247,.82);backdrop-filter:saturate(1.4) blur(12px);border-bottom:1px solid transparent}
header.top .wrap{display:flex;align-items:center;gap:22px;height:66px}
.logo{display:flex;align-items:center;gap:10px;font-weight:800;font-size:21px;text-decoration:none}
.logo b{display:grid;place-items:center;width:36px;height:36px;border-radius:11px;background:#565d6c;color:#b4d9c9;box-shadow:0 6px 16px -8px rgba(43,48,59,.6)}.logo b svg{width:26px;height:26px;overflow:visible}
.jb{transform-box:fill-box;transform-origin:50% 100%;animation:jbr 3.4s ease-in-out infinite}.jp{transform-box:fill-box;animation:jpt 3.4s ease-in-out infinite}@keyframes jbr{50%{transform:scale(1.045,.96)}}@keyframes jpt{50%{transform:translateY(-3px)}}
.figs{padding:70px 0 10px;text-align:center}.figs h2{font-size:clamp(28px,4vw,40px);margin:10px 0 10px}.figs>p{color:var(--mut);max-width:640px;margin:0 auto 30px}
.figrow{display:grid;grid-template-columns:repeat(4,1fr);gap:16px;max-width:920px;margin:0 auto}.figc{background:#565d6c;border-radius:24px;padding:26px 14px 20px;color:#f5f6f8;box-shadow:var(--sh)}.figc svg{width:84px;height:84px;overflow:visible;display:block;margin:0 auto 12px}.figc b{display:block;font-size:16px}.figc span{display:block;font-size:13.5px;color:#c9ced8;margin-top:4px;line-height:1.4}
.figc.fw .jb{animation:jwk .45s ease-in-out infinite alternate}@keyframes jwk{from{transform:translate(-2px,0) rotate(-4deg)}to{transform:translate(2px,-4px) rotate(4deg)}}.figc.fa .jb{animation:jnd 1.2s ease-in-out infinite}@keyframes jnd{50%{transform:rotate(-7deg) translateY(-3px)}}.figc.fa .jp,.figc.fi .jp{animation:jup 1.2s ease-in-out infinite}@keyframes jup{50%{transform:translateY(-6px) scale(1.2)}}.figc.fr .jb{animation:jsh .5s linear infinite}@keyframes jsh{25%{transform:translateX(-2.5px)}75%{transform:translateX(2.5px)}}
@media(max-width:760px){.figrow{grid-template-columns:repeat(2,1fr)}}@media(prefers-reduced-motion:reduce){.jb,.jp{animation:none!important}}
/* Die Figur als Ausgangspunkt: groß im Kopf der Seite, sie spricht und wechselt dabei die Farbe */
.hello{display:flex;align-items:center;gap:18px;margin-bottom:6px}
.tile{flex:none;width:132px;height:132px;border-radius:38px;background:#565d6c;display:grid;place-items:center;box-shadow:0 30px 60px -28px rgba(43,48,59,.75),inset 0 1px 0 rgba(255,255,255,.12);color:#b4d9c9;animation:mood 16s steps(1) infinite}
.tile svg{width:96px;height:96px;overflow:visible}
@keyframes mood{0%{color:#b4d9c9}50%{color:#f2d595}75%{color:#d6c8fa}}
.talk{position:relative;flex:1;min-height:64px;max-width:330px}
.talk span{position:absolute;left:0;top:50%;translate:0 -50%;opacity:0;background:#fff;border:1px solid var(--line);border-radius:20px 20px 20px 6px;padding:12px 16px;font-weight:650;font-size:17px;line-height:1.3;box-shadow:var(--sh);animation:say 16s infinite}
@keyframes say{0%{opacity:0;transform:translateY(8px)}2.5%,22%{opacity:1;transform:none}25%,100%{opacity:0;transform:translateY(-6px)}}
.pill{margin:0 0 22px}
.eyebrow .mini{display:inline-block;width:17px;height:17px;vertical-align:-3px;margin-right:7px}.eyebrow .mini svg{width:17px;height:17px;overflow:visible}.eyebrow .mini .jb,.eyebrow .mini .jp{animation:none}
.wearh{font-size:clamp(22px,3vw,28px);margin:54px 0 8px}
.tgwrap{display:grid;grid-template-columns:minmax(0,1.05fr) minmax(0,1fr);gap:28px;align-items:center;max-width:1040px;margin:0 auto;text-align:left}
.tgbox{border-radius:28px;box-shadow:0 24px 60px -24px rgba(29,36,51,.45)}.tg{display:block;width:100%;height:auto;border-radius:26px}
.tg-chip{fill:#fff;font:700 17px/1 inherit}.tg-n{fill:#fff;font:700 13px/1 ui-monospace,Menlo,monospace}.tg-l{fill:#aab2c0;font:600 14px/1 inherit}
.tg-capd{fill:#b4d9c9}.tg-capn{fill:#16261F;font:700 12px/1 inherit}.tg-capt{fill:#f5f6f8;font:600 16px/1 inherit}
.tg [class],.wearc,.wearc i{animation-duration:16s;animation-timing-function:linear;animation-iteration-count:infinite}
.tg-chain{stroke-dasharray:100;stroke-dashoffset:0;animation-name:tgChain}
@keyframes tgChain{0%{stroke-dashoffset:100}16.2%{stroke-dashoffset:100}51.3%{stroke-dashoffset:0}96.9%{stroke-dashoffset:0}99.4%{stroke-dashoffset:100}100%{stroke-dashoffset:100}}
.tg .tg-o0{animation:tgDash .7s linear infinite,tgO0 16s linear infinite}
@keyframes tgO0{0%{opacity:0}5%{opacity:0}6.2%{opacity:1}11.2%{opacity:1}12.5%{opacity:0}100%{opacity:0}}
.tg .tg-o1{animation:tgDash .7s linear infinite,tgO1 16s linear infinite}
@keyframes tgO1{0%{opacity:0}5.6%{opacity:0}6.9%{opacity:1}11.9%{opacity:1}13.1%{opacity:0}100%{opacity:0}}
.tg .tg-o2{animation:tgDash .7s linear infinite,tgO2 16s linear infinite}
@keyframes tgO2{0%{opacity:0}6.2%{opacity:0}7.5%{opacity:1}12.5%{opacity:1}13.8%{opacity:0}100%{opacity:0}}
.tg .tg-o3{animation:tgDash .7s linear infinite,tgO3 16s linear infinite}
@keyframes tgO3{0%{opacity:0}6.9%{opacity:0}8.1%{opacity:1}13.1%{opacity:1}14.4%{opacity:0}100%{opacity:0}}
.tg .tg-o4{animation:tgDash .7s linear infinite,tgO4 16s linear infinite}
@keyframes tgO4{0%{opacity:0}7.5%{opacity:0}8.8%{opacity:1}13.8%{opacity:1}15%{opacity:0}100%{opacity:0}}
.tg .tg-o5{animation:tgDash .7s linear infinite,tgO5 16s linear infinite}
@keyframes tgO5{0%{opacity:0}8.1%{opacity:0}9.4%{opacity:1}14.4%{opacity:1}15.6%{opacity:0}100%{opacity:0}}
.tg .tg-o6{animation:tgDash .7s linear infinite,tgO6 16s linear infinite}
@keyframes tgO6{0%{opacity:0}8.8%{opacity:0}10%{opacity:1}15%{opacity:1}16.2%{opacity:0}100%{opacity:0}}
.tg .tg-o7{animation:tgDash .7s linear infinite,tgO7 16s linear infinite}
@keyframes tgO7{0%{opacity:0}9.4%{opacity:0}10.6%{opacity:1}15.6%{opacity:1}16.9%{opacity:0}100%{opacity:0}}
.tg-out,.tg-in{stroke-width:2.5;stroke-linecap:round;stroke-dasharray:3 7;opacity:0}.tg .tg-in{animation:tgDash .7s linear infinite,tgIn 16s linear infinite}
@keyframes tgDash{to{stroke-dashoffset:-20}}
@keyframes tgIn{0%{opacity:0}57.8%{opacity:0}59.4%{opacity:0.95}67.5%{opacity:0.95}69.1%{opacity:0}100%{opacity:0}}
.tg-tok{display:none}@supports (offset-path:path('M0 0L1 1')){.tg .tg-tok{display:block;offset-path:path('M124 168 L292 168 L332.6 70.1 A106 106 0 1 1 251.4 70.1 L292 168 L504 168 L596 168');offset-rotate:0deg;offset-distance:100%;opacity:0;animation:tgTok 16s linear infinite,tgTokO 16s linear infinite}}
@keyframes tgTok{0%{offset-distance:0.00%}1.6%{offset-distance:0.00%}6.2%{offset-distance:13.26%}13.4%{offset-distance:13.26%}16.2%{offset-distance:21.63%}21.3%{offset-distance:28.20%}26.2%{offset-distance:34.77%}31.2%{offset-distance:41.35%}36.3%{offset-distance:47.92%}41.2%{offset-distance:54.49%}46.2%{offset-distance:61.06%}51.3%{offset-distance:67.63%}56.3%{offset-distance:67.63%}60%{offset-distance:76.00%}67.5%{offset-distance:76.00%}72.5%{offset-distance:92.74%}80%{offset-distance:92.74%}83.1%{offset-distance:100.00%}100%{offset-distance:100.00%}}
@keyframes tgTokO{0%{opacity:0}1.2%{opacity:0}2.5%{opacity:1}83.1%{opacity:1}85%{opacity:0}100%{opacity:0}}
.tg-f0{opacity:.3;animation-name:tgF0}.tg-d0{animation-name:tgD0}
@keyframes tgF0{0%{opacity:0}15%{opacity:0}16.2%{opacity:1}21.3%{opacity:1}22.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD0{0%{opacity:0}21.3%{opacity:0}22.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-f1{opacity:.3;animation-name:tgF1}.tg-d1{animation-name:tgD1}
@keyframes tgF1{0%{opacity:0}20%{opacity:0}21.3%{opacity:1}26.2%{opacity:1}27.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD1{0%{opacity:0}26.2%{opacity:0}27.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-f2{opacity:.3;animation-name:tgF2}.tg-d2{animation-name:tgD2}
@keyframes tgF2{0%{opacity:0}25%{opacity:0}26.2%{opacity:1}31.2%{opacity:1}32.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD2{0%{opacity:0}31.2%{opacity:0}32.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-f3{opacity:.3;animation-name:tgF3}.tg-d3{animation-name:tgD3}
@keyframes tgF3{0%{opacity:0}30%{opacity:0}31.2%{opacity:1}36.2%{opacity:1}37.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD3{0%{opacity:0}36.2%{opacity:0}37.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-g4{opacity:0;animation-name:tgG4}
@keyframes tgG4{0%{opacity:0}35.3%{opacity:0}36.3%{opacity:1}41.2%{opacity:1}42.2%{opacity:0}100%{opacity:0}}
.tg-f4{opacity:.3;animation-name:tgF4}.tg-d4{animation-name:tgD4}
@keyframes tgF4{0%{opacity:0}35%{opacity:0}36.3%{opacity:1}41.2%{opacity:1}42.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD4{0%{opacity:0}41.2%{opacity:0}42.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-g5{opacity:0;animation-name:tgG5}
@keyframes tgG5{0%{opacity:0}40.3%{opacity:0}41.2%{opacity:1}46.2%{opacity:1}47.2%{opacity:0}100%{opacity:0}}
.tg-f5{opacity:.3;animation-name:tgF5}.tg-d5{animation-name:tgD5}
@keyframes tgF5{0%{opacity:0}40%{opacity:0}41.2%{opacity:1}46.2%{opacity:1}47.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD5{0%{opacity:0}46.2%{opacity:0}47.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-g6{opacity:0;animation-name:tgG6}
@keyframes tgG6{0%{opacity:0}45.3%{opacity:0}46.2%{opacity:1}51.3%{opacity:1}52.2%{opacity:0}100%{opacity:0}}
.tg-f6{opacity:.3;animation-name:tgF6}.tg-d6{animation-name:tgD6}
@keyframes tgF6{0%{opacity:0}45%{opacity:0}46.2%{opacity:1}51.3%{opacity:1}52.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD6{0%{opacity:0}51.3%{opacity:0}52.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-g7{opacity:0;animation-name:tgG7}
@keyframes tgG7{0%{opacity:0}50.3%{opacity:0}51.3%{opacity:1}56.3%{opacity:1}57.2%{opacity:0}100%{opacity:0}}
.tg-f7{opacity:.3;animation-name:tgF7}.tg-d7{animation-name:tgD7}
@keyframes tgF7{0%{opacity:0}50%{opacity:0}51.3%{opacity:1}56.3%{opacity:1}57.5%{opacity:0.3}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgD7{0%{opacity:0}56.3%{opacity:0}57.5%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.tg-lh{opacity:0;animation-name:tgLh}
@keyframes tgLh{0%{opacity:0;transform:scale(1)}6.2%{opacity:0;transform:scale(1)}10.3%{opacity:0;transform:scale(1.7)}10.6%{opacity:0;transform:scale(1)}14.7%{opacity:0;transform:scale(1.7)}59.9%{opacity:0;transform:scale(1)}60%{opacity:.85;transform:scale(1)}64%{opacity:0;transform:scale(1)}64.1%{opacity:.85;transform:scale(1)}68.1%{opacity:0;transform:scale(1.7)}100%{opacity:0;transform:scale(1.7)}}
.tg-rvf{opacity:.35;animation-name:tgRvf}.tg-chk{stroke-dasharray:10;stroke-dashoffset:0;animation-name:tgChk}.tg-rvh{opacity:0;animation-name:tgRvh}
@keyframes tgRvf{0%{opacity:0}70.9%{opacity:0}72.5%{opacity:1}80%{opacity:1}81.6%{opacity:0.35}96.9%{opacity:0.35}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgChk{0%{stroke-dashoffset:10}73.8%{stroke-dashoffset:10}77.5%{stroke-dashoffset:0}96.9%{stroke-dashoffset:0}99.4%{stroke-dashoffset:10}100%{stroke-dashoffset:10}}
@keyframes tgRvh{0%{opacity:0;transform:scale(1)}72.4%{opacity:0;transform:scale(1)}72.5%{opacity:.85;transform:scale(1)}76.2%{opacity:0;transform:scale(1)}76.6%{opacity:0;transform:scale(1.7)}80.3%{opacity:0;transform:scale(1.7)}100%{opacity:0;transform:scale(1.7)}}
.tg-resf{animation-name:tgResf}.tg-resg{animation-name:tgResg}.tg-res{animation-name:tgRes}
@keyframes tgResf{0%{opacity:0}82.5%{opacity:0}84.4%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgResg{0%{opacity:0}82.5%{opacity:0}85%{opacity:0.45}89.4%{opacity:0.15}93.8%{opacity:0.4}96.9%{opacity:0.3}99.4%{opacity:0}100%{opacity:0}}
@keyframes tgRes{0%{transform:scale(1)}82.8%{transform:scale(1)}84.4%{transform:scale(1.08)}86.9%{transform:scale(1)}100%{transform:scale(1)}}
.tg-c0{opacity:0;animation-name:tgC0}
@keyframes tgC0{0%{opacity:0}.9%{opacity:1}15.3%{opacity:1}16.2%{opacity:0}100%{opacity:0}}
.tg-c1{opacity:0;animation-name:tgC1}
@keyframes tgC1{0%{opacity:0}16.2%{opacity:0}17.2%{opacity:1}35.3%{opacity:1}36.2%{opacity:0}100%{opacity:0}}
.tg-c2{opacity:0;animation-name:tgC2}
@keyframes tgC2{0%{opacity:0}36.2%{opacity:0}37.2%{opacity:1}55.3%{opacity:1}56.2%{opacity:0}100%{opacity:0}}
.tg-c3{opacity:0;animation-name:tgC3}
@keyframes tgC3{0%{opacity:0}56.2%{opacity:0}57.2%{opacity:1}66.6%{opacity:1}67.5%{opacity:0}100%{opacity:0}}
.tg-c4{opacity:0;animation-name:tgC4}
@keyframes tgC4{0%{opacity:0}67.5%{opacity:0}68.4%{opacity:1}82.2%{opacity:1}83.1%{opacity:0}100%{opacity:0}}
.tg-c5{animation-name:tgC5}
@keyframes tgC5{0%{opacity:0}83.1%{opacity:0}84.4%{opacity:1}96.9%{opacity:1}99.4%{opacity:0}100%{opacity:0}}
.wearc:nth-child(1){animation-name:tgS0}.wearc:nth-child(1) i{animation-name:tgSi0}
@keyframes tgS0{0%{opacity:1}96.9%{opacity:1}98.4%{opacity:0.38}100%{opacity:1}}
@keyframes tgSi0{0%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}1.6%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}15.6%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}17.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}100%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}}
.wearc:nth-child(2){animation-name:tgS1}.wearc:nth-child(2) i{animation-name:tgSi1}
@keyframes tgS1{0%{opacity:0.38}16.2%{opacity:0.38}17.8%{opacity:1}96.9%{opacity:1}99.4%{opacity:0.38}100%{opacity:0.38}}
@keyframes tgSi1{0%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}16.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}17.8%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}35.6%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}37.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}100%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}}
.wearc:nth-child(3){animation-name:tgS2}.wearc:nth-child(3) i{animation-name:tgSi2}
@keyframes tgS2{0%{opacity:0.38}36.2%{opacity:0.38}37.8%{opacity:1}96.9%{opacity:1}99.4%{opacity:0.38}100%{opacity:0.38}}
@keyframes tgSi2{0%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}36.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}37.8%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}55.6%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}57.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}100%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}}
.wearc:nth-child(4){animation-name:tgS3}.wearc:nth-child(4) i{animation-name:tgSi3}
@keyframes tgS3{0%{opacity:0.38}56.2%{opacity:0.38}57.8%{opacity:1}96.9%{opacity:1}99.4%{opacity:0.38}100%{opacity:0.38}}
@keyframes tgSi3{0%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}56.2%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}57.8%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}66.9%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}68.4%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}100%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}}
.wearc:nth-child(5){animation-name:tgS4}.wearc:nth-child(5) i{animation-name:tgSi4}
@keyframes tgS4{0%{opacity:0.38}67.5%{opacity:0.38}69.1%{opacity:1}96.9%{opacity:1}99.4%{opacity:0.38}100%{opacity:0.38}}
@keyframes tgSi4{0%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}67.5%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}69.1%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}82.5%{transform:scale(1.16);box-shadow:0 0 0 5px var(--bg),0 0 0 9px rgba(79,154,128,.28)}84.1%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}100%{transform:scale(1);box-shadow:0 0 0 5px var(--bg)}}
.wearrow{position:relative;display:flex;flex-direction:column;gap:0}.wearrow:before{content:"";position:absolute;left:15px;top:16px;bottom:16px;width:2px;background:var(--line)}
.wearc{position:relative;display:grid;grid-template-columns:32px 1fr;column-gap:14px;padding:9px 0}.wearc i{grid-row:1/3;display:grid;place-items:center;width:32px;height:32px;border-radius:50%;color:#fff;font-style:normal;font-weight:700;font-size:14px;box-shadow:0 0 0 5px var(--bg)}
.wearc:nth-child(1) i{background:#2b303b}.wearc:nth-child(2) i{background:var(--mint)}.wearc:nth-child(3) i{background:var(--sky)}.wearc:nth-child(4) i{background:#2b303b}.wearc:nth-child(5) i{background:var(--vio)}
.wearc b{display:block;color:var(--ink);font-size:16px;line-height:1.3}.wearc span{display:block;color:var(--mut);font-size:14px;line-height:1.45;margin-top:2px}
@media(max-width:820px){.tgwrap{grid-template-columns:1fr;gap:18px}}@media(prefers-reduced-motion:reduce){.tg *,.wearc,.wearc i{animation:none!important}.tg-tok,.tg-cap{display:none!important}.tg-c5{display:block!important;opacity:1}}
.endfig{display:flex;align-items:center;justify-content:center;gap:12px;margin-bottom:18px;color:#b4d9c9}.endfig svg{width:74px;height:74px;overflow:visible}.endfig span{background:#fff;color:var(--ink);font-weight:650;border-radius:18px 18px 18px 6px;padding:9px 14px;font-size:16px}
@media(max-width:560px){.tile{width:104px;height:104px;border-radius:30px}.tile svg{width:76px;height:76px}.talk span{font-size:15px;padding:10px 13px}}
@media(prefers-reduced-motion:reduce){.talk span{opacity:0}.talk span:first-child{opacity:1}}
/* Gesten: Im Kopf winkt Belvin zum „Hallo“ und lässt den Ball blinken, wenn es etwas Neues gibt; beim Arbeiten kreist der Ball */
.jh,.jp{transform-box:view-box}
.tile .jh{transform-origin:9px 51px;animation:hi 16s ease-in-out infinite}
@keyframes hi{0%,.5%{transform:none}2%{transform:translateY(-8px) rotate(-30deg) scale(1.25)}3.5%{transform:translateY(-8px) rotate(20deg) scale(1.25)}5%{transform:translateY(-8px) rotate(-30deg) scale(1.25)}6.5%{transform:translateY(-8px) rotate(20deg) scale(1.25)}8%{transform:translateY(-8px) rotate(-30deg) scale(1.25)}9.5%{transform:translateY(-8px) rotate(20deg) scale(1.25)}12%,100%{transform:none}}
.tile .jp{transform-origin:30px 34px;animation:ball 16s ease-in-out infinite}
@keyframes ball{0%,25%{transform:none;opacity:1}47%{transform:rotate(1080deg);opacity:1}50%,75%{transform:rotate(1080deg);opacity:1}77%,81%,85%{opacity:.25}79%,83%,87%,100%{opacity:1;transform:rotate(1080deg)}}
.figc.fw .jp{transform-origin:30px 34px;animation:orb 1.8s linear infinite}@keyframes orb{to{transform:rotate(360deg)}}
.figc.fi .jp{animation:jup 1.2s ease-in-out infinite,twk 2.4s steps(1) infinite}@keyframes twk{0%,20%,40%{opacity:.3}10%,30%,50%,100%{opacity:1}}
.endfig .jh{transform-origin:9px 51px;animation:hi 9s ease-in-out infinite}
header.top nav{display:flex;gap:22px;margin-left:auto;font-size:15px;font-weight:500}header.top nav a{text-decoration:none;color:var(--mut)}header.top nav a:hover{color:var(--ink)}
.btn{white-space:nowrap;display:inline-flex;align-items:center;gap:9px;padding:14px 22px;border-radius:14px;font-weight:650;text-decoration:none;border:1px solid var(--line);background:#fff;transition:transform .15s,box-shadow .15s}
.btn:hover{transform:translateY(-2px);box-shadow:var(--sh)}.btn.p{background:var(--ink);color:#fff;border-color:var(--ink)}.btn.sm{padding:8px 15px;font-size:15px;border-radius:11px}
/* Hero */
.hero{position:relative;padding:72px 0 40px}
.blob{position:absolute;border-radius:50%;filter:blur(60px);opacity:.55;z-index:-1;animation:drift 16s ease-in-out infinite alternate}
.b1{width:420px;height:420px;background:#cfe6dc;left:-120px;top:-40px}.b2{width:380px;height:380px;background:#dde1ea;right:-80px;top:40px;animation-delay:-5s}.b3{width:300px;height:300px;background:#e6ebe9;left:40%;top:320px;animation-delay:-9s}
@keyframes drift{to{transform:translate(40px,30px) scale(1.08)}}
.hgrid{display:grid;grid-template-columns:1.05fr .95fr;gap:48px;align-items:center}
.pill{display:inline-flex;align-items:center;gap:8px;padding:6px 14px 6px 8px;background:#fff;border:1px solid var(--line);border-radius:999px;font-size:14px;font-weight:600;box-shadow:var(--sh)}
.pill i{font-style:normal;background:var(--mint);color:#fff;border-radius:999px;padding:2px 9px;font-size:12px}
.hero h1{font-size:clamp(40px,6vw,70px);margin:20px 0 18px;font-weight:800}
.grad{background:linear-gradient(90deg,#4f9a80,#565d6c,#4f9a80);background-size:300% 100%;-webkit-background-clip:text;background-clip:text;color:transparent;animation:shine 8s linear infinite}
@keyframes shine{to{background-position:300% 0}}
.lead{font-size:20px;color:var(--mut);margin:0 0 20px;max-width:560px}
.cta{display:flex;gap:12px;flex-wrap:wrap}.note{color:var(--mut);font-size:14px;margin-top:14px;display:flex;gap:16px;flex-wrap:wrap}.note span{display:inline-flex;gap:6px;align-items:center}.note svg{color:var(--mint)}
/* Handy-Mockup */
.stage{position:relative;height:600px}
.phone{position:absolute;right:60px;top:0;width:300px;height:590px;border-radius:44px;background:#2b303b;padding:12px;box-shadow:0 40px 80px -30px rgba(29,36,51,.45);animation:float 7s ease-in-out infinite}
@keyframes float{50%{transform:translateY(-12px)}}
.screen{height:100%;border-radius:34px;background:#565d6c;overflow:hidden;display:flex;flex-direction:column}
.sbar{display:flex;align-items:center;gap:8px;padding:18px 16px 10px;background:#fff;border-bottom:1px solid #eef0f4;font-weight:700;font-size:14px}.sbar b{width:24px;height:24px;border-radius:8px;background:linear-gradient(135deg,#12b886,#3b82f6);display:inline-block}
.sbar small{margin-left:auto;font-weight:600;color:var(--mint);font-size:11px;background:var(--mint2);padding:2px 8px;border-radius:99px}
.msgs{flex:1;padding:14px 12px;display:flex;flex-direction:column;gap:9px;font-size:13px;line-height:1.4}
.m{opacity:0;transform:translateY(10px);animation:pop .5s cubic-bezier(.2,.8,.2,1.2) forwards}
@keyframes pop{to{opacity:1;transform:none}}
.u{align-self:flex-end;background:#1d2433;color:#fff;padding:9px 12px;border-radius:16px 16px 4px 16px;max-width:85%}
.a{background:#fff;border:1px solid #eef0f4;padding:9px 12px;border-radius:16px 16px 16px 4px;max-width:92%}
.step{display:flex;gap:7px;align-items:center;color:var(--mut);font-size:12px}.step svg{color:var(--mint);flex:none}
.cards{display:flex;gap:8px;overflow:hidden}.mc{flex:none;width:118px;background:#fff;border:1px solid #eef0f4;border-radius:12px;overflow:hidden;font-size:11px}
.mc .im{height:62px}.mc div{padding:6px 8px}.mc strong{display:block;font-size:12px}.mc em{font-style:normal;color:var(--mint);font-weight:700}
.im1{background:linear-gradient(135deg,#c8f1e2,#7fd8b9)}.im2{background:linear-gradient(135deg,#dbe7ff,#93b4fb)}.im3{background:linear-gradient(135deg,#ffe1d9,#ffa894)}
.dots{display:inline-flex;gap:4px;padding:10px 12px;background:#fff;border:1px solid #eef0f4;border-radius:14px;align-self:flex-start}
.dots i{width:6px;height:6px;border-radius:50%;background:#aab;animation:blink 1.2s infinite}.dots i:nth-child(2){animation-delay:.2s}.dots i:nth-child(3){animation-delay:.4s}
@keyframes blink{50%{opacity:.25;transform:translateY(-2px)}}
.compose{margin:0 10px 12px;background:#fff;border:1px solid #eef0f4;border-radius:16px;padding:10px 12px;font-size:12px;color:#99a;display:flex;align-items:center;gap:8px}.compose span{margin-left:auto;width:26px;height:26px;border-radius:50%;background:var(--ink);display:grid;place-items:center;color:#fff}
.badge{position:absolute;background:#fff;border:1px solid var(--line);border-radius:16px;padding:10px 14px;box-shadow:var(--sh);font-size:14px;font-weight:650;display:flex;gap:10px;align-items:center;animation:float 6s ease-in-out infinite}
.badge .ic{width:34px;height:34px;margin:0;border-radius:10px}
.bd1{left:0;top:90px;animation-delay:-2s}.bd2{right:0;top:330px;animation-delay:-4s}.bd3{left:30px;bottom:40px}
/* Lauftext */
.marquee{margin:36px 0 10px;overflow:hidden;mask-image:linear-gradient(90deg,transparent,#000 10%,#000 90%,transparent)}
.track{display:flex;gap:12px;width:max-content;animation:run 60s linear infinite}.marquee:hover .track{animation-play-state:paused}
@keyframes run{to{transform:translateX(-50%)}}
.chip{white-space:nowrap;padding:10px 16px;border-radius:999px;background:#fff;border:1px solid var(--line);font-size:15px;color:var(--mut)}
.chip.c0{background:var(--mint2)}.chip.c1{background:var(--sky2)}.chip.c2{background:var(--coral2)}.chip.c3{background:var(--sun2)}.chip.c4{background:var(--vio2)}
/* Zahlen */
.stats{display:grid;grid-template-columns:repeat(4,1fr);gap:14px;margin:44px 0 0}
.stat{background:#fff;border:1px solid var(--line);border-radius:20px;padding:22px;box-shadow:var(--sh)}.stat b{display:block;font-size:34px;font-weight:800;letter-spacing:-.03em}.stat span{color:var(--mut);font-size:14px}
/* Highlights */
.hl{display:grid;grid-template-columns:1fr 1fr;gap:56px;align-items:center;padding:90px 0 10px}
.hl.rev .txt{order:2}
.eyebrow{display:inline-block;font-size:13px;font-weight:750;text-transform:uppercase;letter-spacing:.08em;color:var(--c);background:var(--c2);padding:5px 12px;border-radius:999px}
.hl h2{font-size:clamp(30px,4vw,44px);margin:16px 0 14px;font-weight:800}.hl p{color:var(--mut);font-size:18px;margin:0 0 18px}
.ticks{list-style:none;padding:0;margin:0;display:grid;gap:10px}.ticks li{display:flex;gap:10px;align-items:flex-start}.ticks svg{flex:none;color:var(--c);margin-top:3px}
.vis{position:relative;border-radius:28px;padding:28px;min-height:340px;background:var(--c2);overflow:hidden}
.win{background:#fff;border-radius:16px;box-shadow:var(--sh);overflow:hidden}
.wbar{display:flex;gap:6px;align-items:center;padding:10px 12px;border-bottom:1px solid #eef0f4}.wbar i{width:10px;height:10px;border-radius:50%;background:#ffb4a8}.wbar i+i{background:#ffd88a}.wbar i+i+i{background:#9ee6c6}
.wbar span{margin-left:10px;flex:1;background:#f3f4f7;border-radius:8px;padding:4px 10px;font-size:12px;color:var(--mut)}
.wbody{padding:16px;display:grid;gap:10px;font-size:14px}
.row{display:flex;gap:10px;align-items:center;padding:10px 12px;border:1px solid #eef0f4;border-radius:12px}.row b{margin-left:auto;color:var(--sky)}
.prog{height:8px;border-radius:9px;background:#eef0f4;overflow:hidden}.prog i{display:block;height:100%;width:0;background:linear-gradient(90deg,var(--sky),var(--vio));border-radius:9px;animation:fill 4s ease-in-out infinite}
@keyframes fill{0%{width:5%}70%,100%{width:100%}}
.cursor{position:absolute;width:26px;height:26px;color:var(--ink);animation:move 6s ease-in-out infinite;left:60%;top:55%}
@keyframes move{0%,100%{transform:translate(0,0)}30%{transform:translate(-120px,-60px)}60%{transform:translate(-40px,40px)}}
.wave{display:flex;gap:5px;align-items:center;height:90px;justify-content:center}
.wave i{width:7px;border-radius:9px;background:var(--coral);animation:wv 1.1s ease-in-out infinite}
@keyframes wv{0%,100%{height:14px}50%{height:var(--hh,70px)}}
.lines{display:grid;gap:8px;margin-top:16px}.ln{background:#fff;border-radius:12px;padding:10px 14px;font-size:14px;box-shadow:var(--sh)}.ln small{color:var(--coral);font-weight:700;margin-right:8px}
.input{background:#fff;border-radius:16px;padding:14px 16px;box-shadow:var(--sh);font-size:15px}.input mark{background:var(--vio2);color:var(--vio);font-weight:700;border-radius:6px;padding:1px 5px}
.sugg{display:flex;gap:8px;margin:12px 0 18px;flex-wrap:wrap}.sugg span{background:#fff;border:1px solid #e4dcff;border-radius:999px;padding:6px 12px;font-size:13px;color:var(--vio);font-weight:600}
.sched{display:grid;gap:10px}.sc{background:#fff;border-radius:14px;padding:12px 14px;display:flex;gap:12px;align-items:center;box-shadow:var(--sh);font-size:14px}.sc .ic{margin:0;width:36px;height:36px;border-radius:10px}.sc small{display:block;color:var(--mut)}
.sc em{margin-left:auto;font-style:normal;font-size:12px;font-weight:700;color:var(--mint);background:var(--mint2);padding:3px 9px;border-radius:99px}
.devs{display:flex;justify-content:space-between;align-items:center;height:260px;padding:0 10px}
.dev{background:#fff;border-radius:18px;box-shadow:var(--sh);display:grid;place-items:center;color:var(--mint)}.dev.mac{width:150px;height:100px}.dev.and{width:70px;height:130px;border-radius:16px}
.link{flex:1;height:4px;margin:0 14px;background:repeating-linear-gradient(90deg,var(--mint) 0 10px,transparent 10px 20px);background-size:40px 4px;animation:dash 1s linear infinite;position:relative}
@keyframes dash{to{background-position:40px 0}}
.lock{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);width:58px;height:58px;border-radius:50%;background:#fff;box-shadow:var(--sh);display:grid;place-items:center;color:var(--mint)}
/* Funktionsgitter */
.anchors{position:sticky;top:66px;z-index:8;background:rgba(255,250,243,.9);backdrop-filter:blur(10px);margin-top:90px;border-top:1px solid var(--line);border-bottom:1px solid var(--line)}
.anchors .wrap{display:flex;gap:8px;overflow-x:auto;padding:12px 22px;scrollbar-width:none}.anchors a{white-space:nowrap;text-decoration:none;font-size:14px;font-weight:600;padding:7px 14px;border-radius:999px;color:var(--mut);background:#fff;border:1px solid var(--line)}.anchors a:hover{color:var(--ink)}
.ic{width:48px;height:48px;border-radius:14px;display:grid;place-items:center;background:var(--c2);color:var(--c);margin-bottom:16px}
{$visCss}
/* Funktionen: Bento-Raster, Abschnittskopf links mitlaufend, jeder zweite Abschnitt dunkel über die volle Breite */
@property --ang{syntax:'<angle>';inherits:false;initial-value:0deg}
.feat{position:relative;padding:84px 0;scroll-margin-top:120px}
.feat.dk{--dk:#12161d;background:var(--dk);box-shadow:0 0 0 100vmax var(--dk);clip-path:inset(0 -100vmax);color:#eef1f6}
.feat.dk::before{content:"";position:absolute;inset:0 -30vw;pointer-events:none;background:radial-gradient(600px 380px at 85% 10%,color-mix(in srgb,var(--c) 22%,transparent),transparent 70%),radial-gradient(500px 360px at 5% 95%,color-mix(in srgb,var(--c) 14%,transparent),transparent 70%)}
.sh{position:relative;z-index:1;display:grid;grid-template-columns:auto 1fr auto;align-items:end;column-gap:26px;margin-bottom:30px}
.sh .big{grid-row:span 2;font-size:96px;line-height:.82;font-weight:850;letter-spacing:-.05em;color:transparent;-webkit-text-stroke:1.5px color-mix(in srgb,var(--c) 55%,transparent)}
.sh .eyebrow{justify-self:start}
.sh h2{grid-column:2;font-size:clamp(24px,2.8vw,36px);line-height:1.15;letter-spacing:-.02em;margin:12px 0 0;max-width:760px}
.sh .cnt{grid-column:3;grid-row:1 / span 2;align-self:end;font-size:14px;font-weight:650;color:var(--mut);white-space:nowrap}.sh .cnt i{display:none;font-style:normal}
.feat.dk .sh .cnt{color:#9aa3b2}
.grid{position:relative;z-index:1;display:grid;grid-template-columns:repeat(6,1fr);grid-auto-flow:dense;gap:14px}
.b-hero{grid-column:span 4}.b-side,.b-third{grid-column:span 2}.b-half{grid-column:span 3}.b-full{grid-column:span 6}
.b-third p,.b-side p{font-size:14.5px}
.card{position:relative;overflow:hidden;display:flex;flex-direction:column;border-radius:26px;padding:24px;
  background:linear-gradient(155deg,color-mix(in srgb,var(--c2) 90%,#fff) 0%,#fff 58%);border:1px solid color-mix(in srgb,var(--c) 16%,var(--line));
  transition:transform .35s cubic-bezier(.2,.7,.2,1),box-shadow .35s,border-color .35s}
.card:hover{transform:translateY(-6px);border-color:color-mix(in srgb,var(--c) 45%,transparent);box-shadow:0 28px 60px -28px color-mix(in srgb,var(--c) 60%,transparent)}
.card .wm{position:absolute;right:-48px;bottom:-56px;color:var(--c);opacity:.06;transform:rotate(-12deg);transition:transform .6s cubic-bezier(.2,.7,.2,1),opacity .6s;pointer-events:none}
.card:hover .wm{transform:rotate(0) scale(1.08);opacity:.12}
.ctop{display:flex;justify-content:space-between;align-items:flex-start;margin-bottom:18px}
.card .ic{width:48px;height:48px;margin:0;border-radius:15px;display:grid;place-items:center;color:#fff;background:linear-gradient(140deg,var(--c),color-mix(in srgb,var(--c) 60%,#000));box-shadow:0 10px 24px -10px var(--c)}
.card .no{font:700 12px/1 ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.06em;color:color-mix(in srgb,var(--c) 70%,var(--mut));opacity:.8}
.card h3{position:relative;font-size:19px;line-height:1.25;letter-spacing:-.01em;margin:0 0 8px}
.card p{position:relative;margin:0;color:var(--mut);font-size:15.5px;line-height:1.55}
.b-hero{padding:124px 34px 32px;justify-content:flex-end;min-height:320px;
  background:radial-gradient(420px 300px at 88% 8%,color-mix(in srgb,var(--c) 26%,transparent),transparent 70%),radial-gradient(360px 260px at 0% 100%,var(--c2),transparent 70%),#fff}
.b-hero .ctop{position:absolute;top:30px;left:34px;right:30px}
.b-hero .ic{width:68px;height:68px;border-radius:20px}
.b-hero h3{font-size:clamp(24px,2.4vw,30px);letter-spacing:-.02em;max-width:520px}.b-hero p{font-size:17px;max-width:560px}
.b-hero .wm{right:-30px;top:-40px;bottom:auto;opacity:.09}
.b-hero::after{content:"";position:absolute;width:120px;height:120px;right:22%;top:14%;border-radius:50%;border:1.5px dashed color-mix(in srgb,var(--c) 35%,transparent);animation:spin 40s linear infinite;pointer-events:none}
@keyframes spin{to{transform:rotate(360deg)}}
.new{font-size:11px;font-weight:800;letter-spacing:.04em;text-transform:uppercase;color:#fff;border-radius:999px;padding:5px 10px;
  background:linear-gradient(90deg,var(--coral),var(--sun),var(--vio),var(--coral));background-size:300% 100%;animation:shine 6s linear infinite;box-shadow:0 6px 16px -6px var(--coral)}
@keyframes shine{to{background-position:300% 0}}
.card.isnew{border:1.5px solid transparent;
  background:linear-gradient(155deg,color-mix(in srgb,var(--c2) 90%,#fff) 0%,#fff 58%) padding-box,conic-gradient(from var(--ang),var(--c),var(--coral),var(--sun),var(--c)) border-box;animation:ring 8s linear infinite}
.b-hero.isnew{background:radial-gradient(420px 300px at 88% 8%,color-mix(in srgb,var(--c) 26%,#fff),#fff 70%) padding-box,conic-gradient(from var(--ang),var(--c),var(--coral),var(--sun),var(--c)) border-box}
@keyframes ring{to{--ang:360deg}}
/* dunkle Abschnitte */
.feat.dk .card{background:linear-gradient(155deg,color-mix(in srgb,var(--c) 16%,#1a1f28) 0%,#171b23 60%);border-color:rgba(255,255,255,.08);color:#eef1f6}
.feat.dk .card p{color:#a9b1bf}.feat.dk .card .wm{opacity:.1}.feat.dk .card:hover .wm{opacity:.18}
.feat.dk .b-hero{background:radial-gradient(420px 300px at 88% 8%,color-mix(in srgb,var(--c) 34%,transparent),transparent 70%),radial-gradient(360px 260px at 0% 100%,color-mix(in srgb,var(--c) 14%,transparent),transparent 70%),#171b23}
.feat.dk .card.isnew{background:linear-gradient(155deg,color-mix(in srgb,var(--c) 16%,#1a1f28) 0%,#171b23 60%) padding-box,conic-gradient(from var(--ang),var(--c),var(--coral),var(--sun),var(--c)) border-box}
.feat.dk .card:hover{box-shadow:0 30px 70px -30px color-mix(in srgb,var(--c) 70%,transparent)}
@media(max-width:1060px){.feat{padding:64px 0}.sh .big{font-size:64px}}
@media(max-width:760px){.sh{grid-template-columns:auto 1fr;column-gap:16px}.sh .big{font-size:52px}.sh .cnt{grid-column:1 / -1;grid-row:auto;margin-top:10px}}
@media(max-width:760px){
  .grid{display:flex;overflow-x:auto;scroll-snap-type:x mandatory;gap:12px;margin:0 -22px;padding:6px 22px 20px;scrollbar-width:none}
  .grid::-webkit-scrollbar{display:none}
  .card{flex:0 0 84%;scroll-snap-align:center;min-height:300px}.b-hero{min-height:340px;padding:26px}.b-hero .ctop{top:24px;left:26px;right:22px}
  .sh .cnt i{display:inline}.feat{padding:54px 0}}
/* So geht's */
.how{padding:100px 0 0;text-align:center}.how h2{font-size:clamp(30px,4vw,44px);margin:14px 0 36px}
.steps{display:grid;grid-template-columns:repeat(3,1fr);gap:18px;text-align:left}.st{background:#fff;border:1px solid var(--line);border-radius:22px;padding:26px;position:relative}
.st i{font-style:normal;display:grid;place-items:center;width:40px;height:40px;border-radius:12px;background:var(--c2);color:var(--c);font-weight:800;font-size:18px;margin-bottom:14px}
.st h3{margin:0 0 8px}.st p{margin:0;color:var(--mut)}
/* FAQ */
.about{max-width:980px;margin:100px auto 0;text-align:center}.about h2{font-size:clamp(28px,4vw,40px);margin:10px 0 14px}.about .def{font-size:18px;line-height:1.6;color:var(--ink);max-width:820px;margin:0 auto 22px}.about .def strong{font-weight:600}
.facts{display:grid;grid-template-columns:repeat(3,1fr);gap:10px;margin:0 0 22px;text-align:left}.facts div{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:12px 14px}.facts dt{font-size:12px;letter-spacing:.04em;text-transform:uppercase;color:var(--mut)}.facts dd{margin:3px 0 0;font-weight:600}
.aq{display:grid;grid-template-columns:repeat(2,1fr);gap:12px;text-align:left}.aq article{background:var(--card);border:1px solid var(--line);border-radius:20px;padding:18px 20px;box-shadow:var(--sh)}.aq h3{font-size:17px;margin:0 0 6px}.aq p{margin:0;color:var(--mut);font-size:15px;line-height:1.55}.upd{color:var(--mut);font-size:13px;margin:16px 0 0}
@media(max-width:760px){.facts{grid-template-columns:repeat(2,1fr)}.aq{grid-template-columns:1fr}}
.faq summary h3{display:inline;font:inherit;margin:0}.faq{max-width:780px;margin:100px auto 0}.faq h2{text-align:center;font-size:clamp(28px,4vw,40px);margin:14px 0 26px}
details{background:#fff;border:1px solid var(--line);border-radius:16px;padding:18px 22px;margin-bottom:10px}summary{cursor:pointer;font-weight:650;list-style:none;display:flex;justify-content:space-between;gap:16px}summary::after{content:"+";color:var(--mint);font-size:22px;line-height:1}details[open] summary::after{content:"–"}
details p{color:var(--mut);margin:12px 0 0}
/* Abschluss */
.end{position:relative;overflow:hidden;margin:100px 0;padding:64px 28px;text-align:center;border-radius:32px;color:#f5f6f8;background:linear-gradient(135deg,#565d6c,#5d6473 55%,#4f7f6f)}
.end h2{font-size:clamp(30px,4.5vw,48px);margin:0 0 12px}.end p{opacity:.9;margin:0 auto 28px;max-width:560px;font-size:18px}.end .btn{border:0}.end .btn.p{background:#fff;color:var(--ink)}.end .btn:not(.p){background:rgba(255,255,255,.18);color:#fff}
.end .ring{position:absolute;border:2px solid rgba(255,255,255,.25);border-radius:50%;animation:pulse 6s ease-out infinite}.r1{width:300px;height:300px;left:-80px;top:-80px}.r2{width:420px;height:420px;right:-140px;bottom:-200px;animation-delay:-3s}
@keyframes pulse{50%{transform:scale(1.1);opacity:.5}}
{$footCss}
/* Einblenden beim Scrollen */
@supports (animation-timeline: view()){.rv{animation:rise both cubic-bezier(.2,.7,.2,1);animation-timeline:view();animation-range:entry 0% entry 60%}}
@keyframes rise{from{opacity:0;transform:translateY(28px)}}
@media(prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important;transition:none!important}.m{opacity:1;transform:none}}
@media(max-width:900px){.hgrid,.hl{grid-template-columns:1fr}.hl.rev .txt{order:0}.stage{height:560px}.phone{left:50%;right:auto;margin-left:-150px}.bd1{left:-6px}.bd2{right:-6px}.stats{grid-template-columns:repeat(2,1fr)}.steps{grid-template-columns:1fr}header.top nav{display:none}header.top .lang{margin-left:auto}header.top .btn.sm{padding:7px 11px;font-size:14px}.hl{padding-top:70px;gap:30px}}

.lang{display:flex;gap:2px;background:#fff;border:1px solid var(--line);border-radius:10px;padding:3px;font-size:13px;font-weight:700}.lang a{text-decoration:none;padding:4px 8px;border-radius:7px;color:var(--mut)}.lang a.on{background:var(--ink);color:#fff}
.screen img.shot{width:100%;height:100%;object-fit:cover;object-position:top;display:block}
.vis.shotvis{padding:28px 28px 0;display:flex;justify-content:center;align-items:flex-end}
.vis .ph{width:280px;border-radius:30px 30px 0 0;border:10px solid #2b303b;border-bottom:0;overflow:hidden;box-shadow:0 30px 60px -30px rgba(29,36,51,.5);background:#565d6c}.vis .ph img{display:block;width:100%;height:440px;object-fit:cover;object-position:top}
.gallery{padding:100px 0 0;text-align:center}.gallery h2{font-size:clamp(30px,4vw,44px);margin:14px 0 10px}.gallery>p{color:var(--mut);margin:0 auto 32px;max-width:640px;font-size:18px}
.mac{max-width:1000px;margin:0 auto 34px;border-radius:16px;overflow:hidden;background:#fff;box-shadow:0 40px 80px -40px rgba(29,36,51,.45);border:1px solid var(--line)}.mac img{display:block;width:100%}
.strip{display:flex;gap:20px;overflow-x:auto;padding:10px 22px 26px;scroll-snap-type:x mandatory;scrollbar-width:thin}
.strip figure{flex:none;width:230px;margin:0;scroll-snap-align:center}.strip .fr{border-radius:28px;border:8px solid #2b303b;overflow:hidden;background:#565d6c;box-shadow:var(--sh);transition:transform .25s}.strip figure:hover .fr{transform:translateY(-6px) rotate(-1deg)}
.strip img{display:block;width:100%;height:470px;object-fit:cover;object-position:top}.strip figcaption{margin-top:12px;font-weight:650;font-size:15px}
.small{color:var(--mut);font-size:13px}
</style></head><body>
<header class="top"><div class="wrap">
<a class="logo" href="{$canon}"><b>{$figSvg}</b>Belvin</a>
<nav><a href="#funktionen">{$n1}</a><a href="#wie">{$n2}</a><a href="#faq">{$n3}</a><a href="#download">{$n4}</a></nav>
<div class="lang"><a href="{$enUrl}" hreflang="en"{$onEn}>EN</a><a href="{$deUrl}" hreflang="de"{$onDe}>DE</a></div>
<a class="btn sm" href="{$admin}">{$L['account']}</a>
</div></header>

<main>
<section class="hero"><div class="blob b1"></div><div class="blob b2"></div><div class="blob b3"></div>
<div class="wrap hgrid">
<div>
{$hello}
<h1>{$L['h1a']}<br><span class="grad">{$L['h1b']}</span></h1>
<p class="lead">{$L['lead']}</p>
<p class="note" style="margin:0 0 14px"><b>BELVIN</b> – Built to Execute Locally: Voice, Intelligence, Navigation.</p>
<span class="pill"><i>{$L['new']}</i> {$L['pill']}</span>
<div class="cta"><a class="btn p" href="{$mac}">{$icDev} {$L['mac']}</a><a class="btn" href="{$and}">{$icDev} {$L['and']}</a></div>
<div class="note">{$notes}</div>
</div>
<div class="stage">
<div class="phone"><div class="screen">{$phoneInner}</div></div>
<div class="badge bd1"><div class="ic t-mint">{$icLock}</div>{$L['b1']}</div>
<div class="badge bd2"><div class="ic t-coral">{$icMic}</div>{$L['b2']}</div>
<div class="badge bd3"><div class="ic t-sky">{$icGlobe}</div>{$L['b3']}</div>
</div>
</div>
<div class="marquee"><div class="track">{$marq}</div></div>
<div class="wrap"><div class="stats">{$stats}</div></div>
</section>


<div class="wrap" id="funktionen">
{$figures}
{$highlights}
{$gallery}
</div>

<div class="anchors"><div class="wrap">{$nav}</div></div>
<div class="wrap">
{$sections}

<section class="how" id="wie"><span class="eyebrow t-sky">{$L['how_e']}</span><h2>{$L['how_h']}</h2>
<div class="steps">{$steps}</div></section>

<div class="wrap">{$about}</div>

<section class="faq" id="faq"><div style="text-align:center"><span class="eyebrow t-coral">{$L['faq_e']}</span></div><h2>{$L['faq_h']}</h2>
{$faq}
</section>

<section class="end" id="download"><div class="ring r1"></div><div class="ring r2"></div><div class="endfig">{$figSvg}<span>{$L['end_say']}</span></div><h2>{$L['end_h']}</h2><p>{$L['end_p']}</p>
<div class="cta" style="justify-content:center"><a class="btn p" href="{$mac}">{$L['mac']}</a><a class="btn" href="{$and}">{$L['and']}</a></div></section>
</div>
</main>

{$footer}
</body></html>
HTML;
        exit;
    }

    /** Übersicht der API im Browser */
    public static function api(string $base): never
    {
        $rows = [
            ['GET', '/api', 'Info (JSON): Version, SSO an/aus'],
            ['GET', '/api/login', 'Anmelde-Seite (SSO-Status)'],
            ['GET', '/api/login/app/<prüfwert>', 'App-Anmeldung per SSO → junels://sso/<code>'],
            ['POST', '/api/token', 'Einmal-Code + Prüfwert → Zugangs-Token'],
            ['POST', '/api/sync', 'Abgleich (verschlüsselte Elemente)'],
            ['POST', '/api/status', 'Konto-Übersicht (JSON)'],
            ['POST', '/api/whoami', 'Name und E-Mail zum Token'],
            ['POST', '/api/logout', 'Token ungültig machen'],
            ['POST', '/api/wipe', 'Zurücksetzen anfordern (Bestätigung per E-Mail)'],
            ['GET', '/admin', 'Konto im Browser: Geräte, Daten, Anmeldungen, Sync-Passwort zurücksetzen'],
        ];
        $b = '<p class="muted">Speicher und Anmeldung für die Belvin-App. Inhalte sind Ende-zu-Ende verschlüsselt. '
            . 'Die bisherigen Adressen ohne <code>/api</code> funktionieren weiter.</p><table>';
        foreach ($rows as [$m, $p, $d]) {
            $b .= '<tr><td><strong>' . $m . '</strong></td><td><code>' . htmlspecialchars($p) . '</code></td><td class="muted">' . htmlspecialchars($d) . '</td></tr>';
        }
        $b .= '</table><p><a href="' . htmlspecialchars($base . '/de') . '">← Zur Webseite</a></p>';
        Api::page('Belvin API v' . (int)JUNELS_API_VERSION, $b, true);
    }
}
