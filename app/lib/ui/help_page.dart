// Hilfe: alle Funktionen mit Erklärung, Bildschirmfoto und Suche.
// Die Bildschirmfotos entstehen beim Build automatisch (test/help_screenshots_test.dart)
// und liegen unter assets/help/<shot>.png – fehlt eines, wird es einfach weggelassen.

import 'package:flutter/material.dart';
import '../state/spell.dart' show editDistance;
import 'package:flutter/services.dart';

import 'markdown_lite.dart';
import 'nav.dart';
import 'settings_page.dart';
import 'system_check.dart';
import 'theme.dart';
import 'quick_nav.dart';
import 'targets.dart' show openTarget;

class HelpArticle {
  const HelpArticle({
    required this.id,
    required this.category,
    required this.icon,
    required this.title,
    required this.summary,
    required this.body,
    this.keywords = '',
    this.shot,
    this.open,
  });
  final String id;
  final String category;
  final IconData icon;
  final String title;
  final String summary;
  final String body;
  final String keywords;

  /// Name des Bildschirmfotos unter assets/help/ (ohne Endung).
  final String? shot;

  /// Ziel des Knopfs „Öffnen“.
  final String? open;
}

const helpCategories = ['Erste Schritte', 'Chat', 'Sprache', 'Automatik', 'Wissen', 'Modelle & Anbieter', 'Verbindungen', 'App & Sicherheit'];

const helpArticles = <HelpArticle>[
  // ------------------------------------------------------------ Neu (1.206–1.211)
  HelpArticle(
    id: 'menu',
    category: 'Erste Schritte',
    icon: Icons.menu_open,
    title: 'Das Menü: Chat, Voice, Agent',
    summary: 'Drei Bereiche, dazu Zeitlauf, Suche und „Mehr“.',
    keywords: 'menü navigation finden bereich leiste schnellmenü extensions teams einstellungen mehr',
    body: '''Alles in Belvin liegt in einem von drei Bereichen:

- **Chat**: Neuer Chat, Wissen, Dokumente, Vorlagen, Code scannen, Assistent wählen.
- **Voice**: Gespräch, Mitschrift, Anrufen lassen, Steuern per Stimme.
- **Agent**: Mac oder Apps steuern, im Web arbeiten, Agent-Team, Skills (mit Routines und Interactives), Ziele, Freigaben.

**Am Mac** stehen die Bereiche links in der Leiste. Jeder öffnet eine eigene Seite mit den wichtigsten Wegen oben und deinen letzten Sachen darunter.

**Am Handy** tippst du auf Belvin und schaltest oben zwischen den Bereichen um. Das Menü merkt sich, wo du zuletzt warst.

**Zeitlauf** und **Suchen** sind immer da. Unter **Mehr** (die drei Punkte) findest du Einstellungen, Updates, Aktivität, Auswertung, Hilfe und die Tour.''',
  ),
  HelpArticle(
    id: 'team',
    category: 'Chat',
    icon: Icons.groups_outlined,
    title: 'Team: Fachrollen, Kontrolle und Freigaben',
    summary: 'Du sprichst nur mit Belvin – Fachrollen arbeiten, die Kontrolle prüft, du gibst frei.',
    keywords: 'team kontrolle prüfung prüfer fachrolle rolle büro finanzen übersetzung recherche text freigabe freigeben rückfragen fragen cockpit wartet',
    open: 'team',
    body: '''Du gibst Belvin einen Auftrag in normaler Sprache – mehr nicht. Im Hintergrund arbeitet ein kleines Team:

**Fachrollen** – Belvin wählt je Auftrag selbst die passende:
- **Büro:** Mails, Antwortentwürfe, Nachfassen, Termine, Protokolle – Entwürfe immer zur Freigabe
- **Finanzen:** Angebote, Rechnungen mit Pflichtangaben, Mahnungen, Fristen, Umsatzsteuer
- **Übersetzung:** mit Ton und Anrede, österreichisch ↔ bundesdeutsch
- **Recherche:** Markt, Preise, Förderungen und Fristen – jede Angabe mit Quelle
- **Texte:** Artikel, Posts, Newsletter, Zusammenfassungen

An der Antwort steht klein, welche Rolle gearbeitet hat.

**Kontrolle** – prüft jedes Arbeitsergebnis, bevor du es siehst: Zahlen, Daten und Fristen gegen die Quellen, ob der Auftrag erfüllt ist, Ton und Anrede, vergessene Platzhalter. Bei Mängeln geht ein Text einmal zurück und wird nachgebessert („geprüft · 2 Punkte verbessert“ – antippen zeigt, was). Bei Entwürfen zum Senden und bei Dateien steht das Urteil gleich daneben, damit du es vor dem Freigeben siehst.

**Rückfragen gesammelt** – fehlt etwas, fragt Belvin alles auf einmal. Unter der Antwort steht dann ein kleines Formular: ausfüllen, „Antworten“ – leere Felder entscheidet Belvin selbst.

**Team & Freigaben** (im Menü unter **Agent**, oder in den Benachrichtigungen bei „Zu tun“): was gerade läuft, was auf dein OK wartet – mit dem Urteil der Kontrolle und dem Knopf **Ansehen** (freigegeben wird im Chat, wo der ganze Entwurf steht) –, und was in den letzten 7 Tagen fertig wurde. Nichts geht raus ohne dein OK.

Kontrolle und Fachrollen lassen sich dort oder unter Einstellungen → KI → Agent abschalten. Die Kontrolle braucht etwas Rechenzeit – am Handy prüft sie nur echte Arbeitsergebnisse (Entwürfe, Dateien, längere Ausarbeitungen), nicht Plaudern oder kurze Antworten.''',
  ),
  HelpArticle(
    id: 'mini-apps',
    category: 'Wissen',
    icon: Icons.widgets_outlined,
    title: 'Interactives (Mini-Apps): kleine Werkzeuge bauen lassen',
    summary: 'Tracker, Protokolle und Listen, die du selbst bedienst – Belvin baut sie auf Zuruf.',
    keywords: 'gadget gadgets neues app apps mini-app miniapp erstellen bauen neu anlegen tracker werkzeug tool trainings haushaltsbuch protokoll eintragen eintrag liste',
    open: 'gallery',
    body: '''Eine **Mini-App** ist ein kleines Werkzeug mit Eingabe, Liste, Überblick (gesamt, Schnitt, letzte 7 Tage) und Verlauf. Du bedienst sie selbst – sofort, ohne dass das Sprachmodell jedes Mal rechnet. Anders als ein **Skill**: Der ist eine Anleitung für Belvin; eine Mini-App ist ein fertiges Werkzeug für dich.

**Fertig dabei:** **Touren-Karte (GPX)** – GPX-Datei wählen, Tour auf OpenStreetMap mit Kilometern, Höhenmetern, Dauer und Höhenprofil; Start und Ziel in Google Maps. Beim ersten Öffnen die Kartenkacheln (tile.openstreetmap.org) freigeben.

**Interactive per Satz bauen:** „Bau mir ein Interactive, das …“ – Belvin plant kurz, schreibt die Seite, testet sie unsichtbar und bessert bis zu 3× selbst nach; du bekommst es erst nach bestandenem Selbsttest. Ändern: im selben Chat einfach schreiben („Mach die Linie blau“, auch „Nein, ich wollte …“) oder im Interactive oben ✏️ **Bearbeiten**. Belvin ändert nur die betroffenen Stellen; klappt es nicht, bleibt die alte Fassung. Gebaut wird mit einem Design-Kit (Kopfzeile, Karten, große Knöpfe, hell/dunkel) – ein Design-Check bessert eigene Farben und fehlende Kopfzeilen einmal nach. Am besten mit einem großen Modell am Mac oder in der Cloud – am Handy klappen eher einfache Interactives.

**Was Interactives können:** eigene Eingaben und Listen speichern, Dateien einlesen, Links nach außen öffnen (mit Rückfrage), Karten zeigen und – nach deiner Freigabe – bestimmte Adressen im Internet abfragen. Fremde Skripte (CDNs) laden sie nicht.

Eine Anweisung, die beim Start nach Webseite, Text … fragt, ist ein **Skill mit Eingaben** (siehe Hilfe „Skills“) – Interactives sind Werkzeuge mit eigener Oberfläche.

**So erstellst du eine Mini-App (ein Interactive)**
1. **Mit dem Knopf:** **Agent** → **Skills** → *Interactives* → **Neues Interactive**. Beschreib in einem Satz, was es können soll – Belvin baut es im Chat.
2. **Per Satz im Chat:** „Bau mir einen Tracker für mein Training mit Distanz in km, Dauer in Minuten und Gefühl gut/mittel/schwer.“ Belvin legt sie an; unter der Antwort erscheint die Karte **Öffnen**.
3. **Fertig übernehmen:** **Agent** → **Skills** → *Interactives* → *Fertig zum Übernehmen* → z. B. Strichliste, Trainings-Tracker, Haushaltsbuch, Gewicht, Leseliste, Einkaufsliste → **Übernehmen**.
4. **Aus dem Team:** *Interactives* → *Vom Team* (mit SSO-Anmeldung und Agent-API v25).

**Benutzen**
- Öffnen über die Karte im Chat, **Dokumente → Apps** oder Agent → Skills → *Interactives*.
- Eintragen direkt in der App – oder Belvin sagen: „Trag 5,5 km und 30 Minuten ein.“ Fragen gehen auch: „Wie viel bin ich diese Woche gelaufen?“
- **Bearbeiten:** im Interactive oben ✏️ (oder ✏️ an der Karte im Chat) – drei Bereiche:
  - **Ändern:** Änderung in einem Satz („Füg Gewicht in kg hinzu“, „Zahlen größer“), dazu Vorschläge zum Antippen; außerdem umbenennen.
  - **Code:** die ganze Seite (HTML/CSS/JavaScript) ansehen, kopieren und selbst bearbeiten – **Vorschau** zeigt sie mit deinen Daten, ohne etwas zu speichern; **Testen & speichern** prüft sie zuerst (Fehler, leere Seite, jeder Knopf einmal angetippt).
  - **Fassungen:** jede Fassung mit Nummer, Datum und wie sie entstand („Erstellt“, „Zahlen größer“, „Code von Hand bearbeitet“). Antippen = ansehen; ⋮ → **Zurückholen** oder Code in den Editor laden. Zurückholen legt eine neue Fassung an – es geht nichts verloren (die letzten 30 bleiben). Deine Einträge bleiben immer.
- **Teilen:** *Interactives* → Teilen-Symbol. Geteilt wird nur der Bauplan, nie deine Einträge.

**Sicherheit:** Mini-Apps laufen abgeschottet und offline – kein Internet, keine Seiten von außen, kein Zugriff auf andere Belvin-Daten.''',
  ),
  HelpArticle(
    id: 'gallery',
    category: 'Chat',
    icon: Icons.extension_outlined,
    title: 'Skills, Routines und Interactives',
    summary: 'Drei Arten von Skills an einem Ort: aufrufen, von selbst laufen lassen oder mit eigener Oberfläche bedienen.',
    keywords: 'skills routines routine interactives interactive gadgets gadget extensions erweiterungen galerie automatisch automatisierung geplant zeitplan beobachten auslöser team bibliothek übernehmen unterschied',
    open: 'skills',
    body: '''**Agent** → **Skills** hat drei Reiter:

- **Skills** rufst du auf, im Chat mit /befehl, oder Belvin erkennt sie von selbst. Auch Skills mit mehreren Schritten stehen hier.
- **Routines** laufen von selbst: **nach Zeit** (die Morgen-Übersicht jeden Tag um 7) oder **bei einem Auslöser** (ein Preis ändert sich, auf einer Seite steht etwas Neues).
- **Interactives** haben eine eigene Oberfläche, wie eine kleine App. Du bedienst sie selbst, zum Beispiel einen Trainings-Tracker. Früher hießen sie Gadgets.

**Aus einem Skill wird eine Routine:** Skill öffnen, unter „Wann“ **Automatisch ausführen** einschalten und die Uhrzeit wählen. Danach steht er bei den Routines. Schaltest du das wieder aus, wandert er zurück.

**Neu anlegen:** Knopf **Neu**, dann die Art wählen. Oder sag es im Chat: „Bau mir einen Skill, der jeden Montag …“, „Bau mir ein Interactive, das …“.

**Suchen:** Das Suchfeld oben geht über alle drei Reiter.

**Vom Team:** Unter Interactives ganz unten steht, was Kolleginnen und Kollegen auf eurem Server geteilt haben: Interactives, Skills und Plugins. Das braucht die SSO-Anmeldung (Einstellungen → Konto & Daten) und Agent-API v25. Vor dem Übernehmen zeigt Belvin, was etwas darf. Gibt es eine neue Fassung, behält **Aktualisieren** deine Einträge. Nur euer Team sieht, was geteilt wurde.''',
  ),
  HelpArticle(
    id: 'im-blick',
    category: 'Automatik',
    icon: Icons.visibility_outlined,
    title: 'Im Blick behalten (Mac)',
    summary: 'Belvin beobachtet das Fenster einer App und meldet sich, wenn etwas eintritt.',
    keywords: 'im blick beobachten fenster bildschirm build fertig download bescheid melden xcode warten',
    open: 'skills',
    body: '''Nur am Mac. Sag z. B. „Sag mir Bescheid, wenn der Build in Xcode fertig ist“ oder „Behalte das Terminal im Blick, bis ‚done‘ erscheint“.

- Die App muss unter **Einstellungen → Verbindungen & Web → Apps steuern** für „Bildschirm bedienen“ freigegeben sein.
- Belvin liest den Fenstertext, ohne das Fenster nach vorne zu holen, und fragt das Modell nur, wenn sich etwas ändert. Text in Anführungszeichen wird direkt verglichen. Ohne lesbaren Text vergleicht Belvin ein kleines Vorschaubild.
- Gemeldet wird per Benachrichtigung, im Gespräch auch per Stimme. Danach endet die Beobachtung.
- Übersicht und Stopp: **Skills & Abläufe → Beobachtet → Im Blick**, dort auch „Fenster beobachten“.
- Aufnahmen werden nicht gespeichert – nur das Foto eines Treffers. Beobachtungen gelten bis zum Neustart der App.''',
  ),
  HelpArticle(
    id: 'image-versions',
    category: 'Chat',
    icon: Icons.auto_fix_high_outlined,
    title: 'Bilder weiterbearbeiten',
    summary: 'Ein erzeugtes Bild im selben Chat per Satz ändern – mit Fassungen.',
    keywords: 'bild bilder ändern bearbeiten fassung fassungen himmel heller dunkler bild-zu-bild stable diffusion',
    open: 'documents',
    body: '''Nach einem erzeugten (oder angehängten PNG-)Bild sagst du einfach, was anders sein soll: „Mach den Himmel dunkler“, „etwas bunter“. Belvin erzeugt eine neue **Fassung** ausgehend vom letzten Bild.

- Stärke: „leicht“ bleibt nah am Original, „stark“ ändert mehr.
- Unter der Antwort stehen alle Fassungen als Reihe. **Tippen** wählt die Fassung, von der die nächste Änderung ausgeht; **lange drücken** öffnet sie.
- In **Dokumente** erscheint eine Reihe als ein Eintrag mit Anzahl der Fassungen.
- Das schnelle Bildmodell verändert meist das ganze Bild etwas mit – für feine Änderungen „leicht“ sagen.''',
  ),
  HelpArticle(
    id: 'devices',
    category: 'Automatik',
    icon: Icons.devices_outlined,
    title: 'Aufgaben über alle Geräte',
    summary: 'Geplante Aufgaben laufen dort, wo es am besten geht – Mac vor Handy.',
    keywords: 'geräte mac handy aufgaben geplant morgen übersicht abgleich doppelt läuft wo',
    open: 'tasks',
    body: '''Mit SSO-Anmeldung und Agent-API v25 sprechen sich deine Geräte ab: Ist der Mac an, führt er geplante Aufgaben (z. B. die Morgen-Übersicht) mit dem größeren Modell aus. Das Handy wartet nach der Fälligkeit 3 Minuten und übernimmt nur, wenn kein anderes Gerät die Aufgabe hat.

Das Ergebnis kommt über den Abgleich auf alle Geräte und in die Benachrichtigungen. Bei den Aufgaben steht, auf welchem Gerät sie zuletzt lief. Ohne Server-Anmeldung läuft alles wie bisher auf jedem Gerät selbst.''',
  ),
  HelpArticle(
    id: 'tour',
    category: 'Erste Schritte',
    icon: Icons.tour_outlined,
    title: 'Geführte Tour',
    summary: 'Belvin führt dich durch die App und springt dabei in die Bereiche.',
    keywords: 'tour führung rundgang neuigkeiten neu version was ist neu zeigen',
    body: '''**Mehr** → **Geführte Tour**: die ganze Tour, nur die Neuigkeiten der letzten Version oder alles seit deiner letzten Tour. Belvin öffnet dabei die echten Bereiche – du kannst dich dort umsehen, scrollen und antippen, die Sprechblase bleibt stehen. **Weiter** springt zum nächsten Bereich, **Beenden** bringt dich zur Startseite zurück.

Du kannst Belvin auch einfach fragen: „Zeig mir die Interactives“ oder „Wo finde ich die Dokumente?“ – dann öffnet Belvin den Bereich.''',
  ),
  // ------------------------------------------------------------ Erste Schritte
  HelpArticle(
    id: 'start',
    category: 'Erste Schritte',
    icon: Icons.waving_hand_outlined,
    title: 'Willkommen bei Belvin',
    summary: 'Ein KI-Agent, der auf deinem Gerät läuft – ins Internet nur mit deiner Freigabe.',
    shot: 'overview',
    keywords: 'einführung überblick start offline lokal datenschutz',
    body: '''Belvin ist ein persönlicher KI-Agent für Mac und Android. Das Sprachmodell läuft **auf deinem Gerät** – deine Fragen, Dateien und Notizen verlassen es nicht.

**So ist die App aufgebaut**
- **Links** die Seitenleiste: Modellstatus, Neuer Chat, Gesprächsmodus, Skills & Abläufe (Skills, Abläufe mit Zeitplan oder Beobachtung, Geplante Aufgaben und ihre Ergebnisse), Wissen & Vorlagen und deine Chats. Ganz unten Einstellungen und Hilfe.
- **In der Mitte** der Chat mit Eingabefeld.
- **Rechts** Artefakte (erzeugte Dokumente, Tabellen, Diagramme) und Metriken.

Am Handy öffnest du die Seitenleiste über ☰ oben links, die Artefakte über das Symbol oben rechts.

**Erste Schritte**
1. Systemcheck öffnen und „Handy-Set“ bzw. „Desktop-Set“ laden.
2. Einen neuen Chat beginnen und lostippen – oder den Gesprächsmodus starten.
3. Bei Bedarf das Internet für einen Chat freigeben.''',
  ),
  HelpArticle(
    id: 'systemcheck',
    category: 'Erste Schritte',
    icon: Icons.speed_outlined,
    title: 'Systemcheck & Modelle laden',
    summary: 'Prüft dein Gerät und lädt nur Modelle, die darauf auch laufen.',
    shot: 'systemcheck',
    open: 'systemcheck',
    keywords: 'modell download gguf ram speicher handy-set desktop-set context qwen gemma llama',
    body: '''Der Systemcheck misst Arbeitsspeicher, Prozessor und freien Platz und ordnet dein Gerät einer Klasse zu.

**Schnell einrichten**
- **Handy-Set** bzw. **Desktop-Set** lädt mit einem Tipp ein passendes Sprachmodell, eine Spracherkennung und eine Stimme.
- Es werden nur Modelle angeboten, die in den Arbeitsspeicher passen.
- **Anpassen …** öffnet den Vorschlag zum Bearbeiten: Sprachmodell, Spracherkennung und Stimme selbst wählen und auf Wunsch als Standard für dieses Gerät speichern (siehe Geräte-Setups).

**Einzeln laden**
Unter den Abschnitten Sprachmodelle, Spracherkennung, Stimmen und Bildmodelle kannst du jedes Modell einzeln laden, entfernen oder eine eigene Adresse (Hugging Face) angeben.

**Eigene Datei**
Unter Einstellungen → Lokale Modelle → „Eigene Datei laden“ wählst du eine .gguf-Datei vom Gerät.

**Context**
Bestimmt, wie viel Text das Modell auf einmal sieht. „Auto“ wählt den größten sinnvollen Wert für dein Gerät.''',
  ),
  HelpArticle(
    id: 'chat',
    category: 'Erste Schritte',
    icon: Icons.forum_outlined,
    title: 'Chatten',
    summary: 'Fragen stellen, bearbeiten, wiederholen und mehrere Chats parallel nutzen.',
    shot: 'chat',
    keywords: 'nachricht senden stopp bearbeiten wiederholen kopieren denkschritte dauer suche chats kommentar ergänzen nachschieben',
    body: '''Schreib deine Frage ins Feld unten und tippe auf den Pfeil. Während der Agent arbeitet, wird der Pfeil zum **Stopp**-Knopf.

**Unter deiner Nachricht**
- ✏️ bearbeiten und neu senden
- ↻ wiederholen
- Kopieren

**Denkschritte** – benutzt der Agent Werkzeuge, siehst du über der Antwort eine eingeklappte Liste der Schritte. Ein Tipp klappt sie auf.

**Kommentar während der Arbeit** – während der Agent noch arbeitet, kannst du im selben Chat weiterschreiben („bitte nur unter 150 €“, „kürzer“, „auf Englisch“). Der Pfeil wird dann zum Kommentar-Knopf: Der Agent übernimmt den Kommentar sofort in den laufenden Auftrag – eine Antwort, die gerade entsteht, wird mit dem Kommentar neu begonnen. Ist die Antwort schon fertig, wird der Kommentar danach normal beantwortet. Mit leerem Feld bleibt der Knopf der **Stopp**-Knopf.

**Mehrere Chats** – während eine Antwort entsteht, kannst du andere Chats öffnen. Nachrichten dort warten und werden danach beantwortet. Bist du nicht dabei, bekommst du eine Push-Nachricht, sobald der Agent fertig ist.

**Sachen finden** – auf der Startseite bei „Deine Sachen“ durchsucht die Lupe Titel und Inhalte; die Ordner daneben grenzen ein. Lange drücken öffnet das Menü einer Sache oder eines Ordners. Nach 30 Minuten ohne Nutzung startet die App mit einem neuen Chat.''',
  ),

  // ---------------------------------------------------------------------- Chat
  HelpArticle(
    id: 'attachments',
    category: 'Chat',
    icon: Icons.attach_file,
    title: 'Dateien, Fotos & Bilder',
    summary: 'PDFs, Texte, Tabellen und Bilder anhängen und auswerten lassen.',
    keywords: 'anhang pdf foto kamera bild kassenbon abschreiben vision csv json',
    body: '''Über 📎 hängst du Dateien an: PDF, TXT, MD, CSV, JSON und Bilder. Am Handy kannst du auch direkt ein **Foto aufnehmen**.

Bei Bildern schlägt Belvin passende Aufträge vor: **Zusammenfassen**, **Text abschreiben**, **Termin anlegen**, **Kassenbon** auslesen.

Damit der Agent Bilder sehen kann, braucht das Modell eine Bild-Erweiterung („Vision“). Fehlt sie, bietet Belvin den Download an.

Aus anderen Apps: **Teilen → Belvin** (Android) bzw. Dateien aufs Dock-Symbol ziehen (Mac). Am Mac geht auch: Text oder Link markieren → Rechtsklick → **Dienste → An Belvin senden**.''',
  ),
  HelpArticle(
    id: 'internet',
    category: 'Chat',
    icon: Icons.public,
    title: 'Internet-Freigabe',
    summary: 'Offline, Fragen oder Online – pro Chat einstellbar.',
    keywords: 'internet freigabe offline online fragen websuche einmal ganzer chat',
    body: '''Oben rechts im Chat zeigt der Schalter, ob der Agent ins Internet darf:

- **Offline** – keine Websuche, keine Webseiten.
- **Fragen** – vor jedem Zugriff kommt eine Rückfrage: „Nein“, „Einmal“ oder „Ganzer Chat“.
- **Online** – ohne Nachfrage für diesen Chat.

Gesendet werden nur Suchbegriffe bzw. Adressen. Das Sprachmodell läuft weiter lokal (außer du hast einen Cloud-Anbieter freigegeben, siehe „KI-Anbieter“).''',
  ),
  HelpArticle(
    id: 'browser',
    category: 'Chat',
    icon: Icons.travel_explore,
    title: 'Eingebauter Browser',
    summary: 'Der Agent öffnet Seiten, sucht, klickt und tippt – du schaust zu.',
    keywords: 'browser webseite amazon suche klicken captcha anmelden login privat',
    body: '''Sag zum Beispiel „Such auf amazon.de nach Brotdosen“ oder „Geh auf krone.at und zeig mir Sportnews“. Der Agent bedient dann den eingebauten Browser.

- Über dem Chat erscheint eine **farbige Leiste** – aufklappen zeigt die Seite live, schließen beendet den Browser für diesen Chat.
- Treffer (z. B. Produkte mit Bild und Preis) erscheinen als **Karussell**.
- Bei **Captcha oder Anmeldung** übernimmst du kurz selbst und tippst auf „Weiter“.
- **Privat anmelden**: Belvin liest Eingabefelder nie aus. Passwörter und Zahlungsdaten gibst nur du ein.
- Vor Kaufen, Bestellen, Absenden oder Löschen fragt der Agent nach.''',
  ),
  HelpArticle(
    id: 'cards',
    category: 'Chat',
    icon: Icons.view_carousel_outlined,
    title: 'Ergebnis-Karten & Links',
    summary: 'Web-Treffer als wischbare Karten mit Bild, Titel und Link.',
    keywords: 'karussell karten links weitere laden mehr suchen nachrichten produkte',
    body: '''Ergebnisse aus Websuche, Webseiten, Shops und Nachrichten erscheinen als Karten mit Bild, Titel, Text und Link.

- Am Ende des Karussells lädt **„Weitere laden“** zusätzliche Treffer (bis zu 60).
- **„Mehr suchen“** startet eine neue Suche zum selben Thema.
- Links im Text werden kurz und lesbar angezeigt, Werbe-Weiterleitungen werden aufgelöst.''',
  ),
  HelpArticle(
    id: 'artifacts',
    category: 'Chat',
    icon: Icons.dashboard_outlined,
    title: 'Artefakte & Metriken',
    summary: 'Erzeugte Dokumente, Präsentationen, Diagramme und Leistungswerte.',
    keywords: 'artefakt pdf präsentation pptx diagramm tabelle code metriken tokens geschwindigkeit inspector',
    body: '''Bittet man den Agenten um ein Dokument („Mach daraus ein PDF“, „Erstelle eine Präsentation“, „Zeichne ein Diagramm“), landet das Ergebnis rechts unter **Artefakte**. Von dort öffnen, teilen oder speichern.

Unter **Metriken** siehst du, wie schnell das Modell arbeitet (Tokens pro Sekunde, Zeit bis zum ersten Wort, Context-Auslastung).

Auf großen Bildschirmen blendest du den Bereich mit dem Symbol oben rechts ein und aus, am Handy öffnet er sich von rechts.''',
  ),
  HelpArticle(
    id: 'skills',
    category: 'Chat',
    icon: Icons.auto_awesome,
    title: 'Skills: eigene Fähigkeiten',
    summary: 'Anleitung + erlaubte Werkzeuge, aufrufbar mit /befehl – selbst entwerfen, aus einem Chat speichern oder von Belvin bauen lassen.',
    keywords: 'skill skills eingaben prompt anweisung formular automatisierung geplant zeitplan beobachten ablauf gadget fähigkeit befehl slash anleitung werkzeuge vorlage wiederverwenden skill.md claude',
    body: '''Ein **Skill** sagt Belvin, *wann* und *wie* es eine Aufgabe erledigt, und welche Werkzeuge es dafür nutzen darf.

**Nutzen:** Im Chat „/“ tippen – passende Skills erscheinen über dem Eingabefeld (oder das Puzzle-Symbol im Feld). Beispiel: „/praesentation Peru-Reise, 8 Folien“. Eigene Skills mit „Automatisch erkennen“ nutzt Belvin von selbst, wenn deine Nachricht zur Beschreibung passt. Unter der Antwort steht dann „Skill: …“.

**Ein Skill für alles:** Skills, geplante Aufgaben, Beobachtungen und Abläufe sind dasselbe – ein Skill. Er kann **Eingaben** haben (beim Start abgefragt), einen **Zeitplan**, etwas **beobachten** oder ein **Ablauf** sein. Läuft er von selbst, steht er in Agent → Skills unter *Routines*, sonst unter *Skills*.

**Skill mit Eingaben:** Agent → **Skills** → **Neuer Skill** → Anweisung einfügen (z. B. „Du bist UX-Experte, analysiere die Webseite {{Webseite}} …“). Name und Eingaben schlägt Belvin vor. Beim Start (▶) fragt der Skill nach Webseite, Text … – **Los**, und Belvin arbeitet im neuen Chat. Im Chat steht dann nur Skill-Name und deine Eingaben. Auch per Satz: „Bau mir einen Skill: <Anweisung>“. Fertig dabei: **Webseiten-Check (UX)** und **Text verbessern**.

**Entwerfen:** Bereich „Skills“ → „Eigenen Skill entwerfen“: Name, Befehl, Wann nutzen, Anleitung (Schritte), Werkzeuge ankreuzen, optional „Ergebnis muss entstehen mit“ (z. B. Präsentation), Angaben, Wissen & Beispiele. „Testen“ öffnet einen neuen Chat mit dem Befehl.

**Schneller:** „Bau mir einen Skill, der jeden Montag …“ – Belvin legt ihn an. Oder unter einer gelungenen Antwort ⋯ → „Als Skill speichern“: Frage, benutzte Werkzeuge und das Ergebnis werden zum Entwurf.

**Basis-Skills** kommen von Belvin (Präsentation, Dokument, Erinnerung, Tagesüberblick, Recherche, Begleiten, Liegengebliebenes, Musik & Apps). Du kannst sie anpassen und jederzeit zurücksetzen.

**Warum das hilft:** Ein Skill lädt nur seine Werkzeuge – gerade kleine Modelle am Gerät arbeiten damit viel verlässlicher.

**Ergebnis-Vorlagen:** Im Skill unter „Dateien“ → „Ergebnis-Vorlage schreiben“. Die Vorlage gibt den Aufbau vor (Markdown mit {{Platzhaltern}}); Belvin hält sich genau daran und gibt das Ergebnis im Chat, als Word, PDF oder Präsentation aus. Im Skill-Ordner liegen sie unter templates/ (z. B. protokoll.word.md).

**Teilen:** ⋮ → Als SKILL.md kopieren oder teilen; oben „Importieren“ liest SKILL.md-Dateien (auch Claude-Skills). Skills enthalten nur Text – nichts wird ausgeführt; Zahlen, Passwörter und Bestellungen bleiben bei dir.''',
  ),
  HelpArticle(
    id: 'mitteilungen',
    category: 'Einstellungen',
    icon: Icons.notifications_outlined,
    title: 'Benachrichtigungen & Mitteilungen',
    summary: 'Jede Meldung hat eine Art mit Farbe und Symbol – so siehst du sofort, ob du etwas tun musst.',
    keywords: 'benachrichtigung push mitteilung glocke aktion warnung erinnerung ergebnis info ruhezeit kanal ton farbe symbol',
    body: '''**Die Arten**
- **Aktion** (violett, Hand): Belvin wartet auf dich – z. B. Anmeldung, „Du bist dran“, Freigabe. Mit Ton.
- **Warnung** (rot, Dreieck): Fehler oder erreichter Grenzwert. Mit Ton.
- **Erinnerung** (bernstein, Wecker): ein Zeitpunkt, den du gesetzt hast. Mit Ton, auch in der Ruhezeit.
- **Ergebnis** (mint, Haken): etwas, das du gestartet hast, ist fertig. Ohne Ton.
- **Info** (blau, i): Neues ohne Handlungsbedarf, z. B. aus der Watchlist. Leise.

**Zeitlauf (Glocke oben oder Schnellmenü):** ein Ort für Benachrichtigungen, Ergebnisse und frühere Chats. Ganz oben steht gelb, was auf dich wartet. Darunter läuft ein Faden: blau kommt noch, weiß ist jetzt, grau war früher. Offen ist nur, was heute war; Früheres klappst du nach Tag, Woche, Monat oder Jahr auf. Mit der Lupe durchsuchst du alles.

**Benachrichtigungen:** Der Zeitlauf sammelt alles – auch weggewischte Pushes. Oben steht „Zu tun“: offene Freigaben aus allen Chats, laufende Begleitungen, Gedächtnis-Einträge zum Bestätigen, fällige Erinnerungen und Aktionen – jeweils mit Knopf. Darunter Geplant, Heute, Früher. Ein violetter Punkt an der Glocke heißt: etwas wartet auf dich; ein roter: eine Warnung.

**Einstellungen → Benachrichtigungen:** Arten ein/aus, Ruhezeit (Aktionen und Erinnerungen kommen trotzdem), Infos einmal täglich gesammelt. Ton und Vibration je Art stellst du in den Android-Einstellungen bei den Kanälen von Belvin ein.

**Erinnerungen:** „Erinnere mich morgen um 9 an den Anruf“ – mit „… und trag es in den Kalender ein“ zusätzlich als Termin. In der Meldung: Schlummern (10 Min, 1 Std) oder Erledigt. Unter Mitteilungen stehen geplante Erinnerungen unter „Geplant“; fällige bleiben unter „Wartet auf dich“, bis du den Regler „Erledigt“ schiebst.

**Art selbst wählen:** Im Baustein „Push-Nachricht“, im Watchlist-Dialog und bei geplanten Prompts wählst du die Art – oder „Automatisch“.''',
  ),
  HelpArticle(
    id: 'begleiten',
    category: 'Chat',
    icon: Icons.explore_outlined,
    title: 'Begleiten: gemeinsam durch Webseiten',
    summary: 'Link posten – Belvin führt dich Schritt für Schritt durch Amtswege, Tickets, Buchungen. Anmelden und Zahlen machst du.',
    keywords: 'begleiten amtsweg antrag urkunde formular ticket termin warteschlange buchen kaufen schritt für schritt id austria vorlage',
    body: '''Schreib z. B. „Mach das mit mir: https://www.oesterreich.gv.at/…“ oder „Begleite mich: <Link>“.

**So läuft es:** Belvin öffnet die Seite im eingebauten Browser (oben aufklappbar) und legt einen **Plan mit Häkchen** an. Über dem Chat siehst du immer, bei welchem Schritt ihr seid und was Belvin gerade tut („klickt [4]“, „füllt Feld aus“ …). Fehlende Angaben fragt Belvin nach; vor dem Absenden fragt es dich.

**Dein Ja gilt nur für das, was du gesehen hast:** Direkt vor dem verbindlichen Klick liest Belvin die Seite noch einmal. Hat sich Preis, Datum oder Uhrzeit geändert, zeigt es dir den Unterschied und fragt neu.

**Erledigt nur mit Beleg:** Unter jedem erledigten Schritt steht, woran man es sieht, z. B. die Buchungsnummer. Zeigt die Seite nichts, steht dort „nicht bestätigt“ – dann schau lieber selbst nach.

**Das machst immer du:** Anmelden (ID Austria, Passkey, Passwörter), Captchas, Unterschriften und **Zahlungen**. Belvin übergibt dann mit einem Hinweis – du erledigst es im Browser und tippst auf „Weiter“. Bezahl-Knöpfe drückt Belvin nie.

**Warten & melden:** In Warteschlangen (Tickets, Termine) sag „Sag mir, wenn ich dran bin“ – Belvin beobachtet die Seite und schickt eine Benachrichtigung. Belvin muss dafür geöffnet bleiben (Hintergrund geht). Telefon-Warteschleifen kann keine App übernehmen.

**Als Vorlage:** Geschafften Ablauf mit „Als Vorlage“ speichern – beim nächsten Mal geht es schneller.

**Modell:** Mit einem Cloud-Modell (Einstellungen → KI-Anbieter) klappt das deutlich zuverlässiger; Belvin fragt beim Start, ob es dafür genutzt werden darf. Prozesse laufen ohne dich – für Amtswege daher im Chat begleiten lassen.''',
  ),
  HelpArticle(
    id: 'apps',
    category: 'Chat',
    icon: Icons.apps,
    title: 'Apps öffnen & steuern',
    summary: 'Spotify & Co. per Sprache oder Chat – nur freigegebene Apps, ohne Kaufen oder Bezahlen.',
    keywords: 'app öffnen spotify musik abspielen pause weiter freigabe whitelist steuern',
    body: '''Unter Einstellungen → Agent → *Apps steuern* gibst du Apps frei. Danach z. B.: „Spiel Musik auf Spotify“, „Pause“, „Nächster Titel“, „Such auf Spotify nach Jazz“, „Spiel Jazz auf Spotify“ (spielt das Gesuchte direkt).

**Was Belvin darf:** App öffnen, Wiedergabe steuern (Abspielen, Pause, Weiter, Zurück) und – wenn du es erlaubst – eine Suche in der App öffnen.

**Was Belvin nie macht:** in fremden Apps tippen oder Eingaben machen, kaufen, bestellen, abonnieren oder bezahlen. Suchen mit Kauf- oder Zahlungsbezug werden abgelehnt; Bank-, Bezahl- und Shopping-Apps lassen sich nur öffnen.

Je App einstellbar: *Vor jeder Aktion fragen* und *Auch in Prozessen & geplanten Aufgaben* (sonst nur, wenn du selbst dabei bist). Am Mac fragt macOS beim ersten Steuern einmal nach (Automation).''',
  ),
  HelpArticle(
    id: 'setups',
    category: 'Einstellungen',
    icon: Icons.devices_outlined,
    title: 'Geräte-Setups',
    summary: 'Einstellungen als „Desktop“ und „Handy“ speichern.',
    keywords: 'setup gerät desktop handy profil einstellungen speichern anwenden',
    body: '''Ein Setup merkt sich, was zum Gerät gehört: Sprachmodell, Modellwahl, Stimme, Spracherkennung, Werkzeuge, KI-Modus, freigegebene Apps und Gesprächs-Einstellungen. Unter Einstellungen → App → *Geräte-Setups* speicherst du es („Jetzt speichern“) und wendest es auf einem anderen Gerät an. Nach einer Wiederherstellung aus einer Sicherung bekommt jedes Gerät automatisch wieder sein eigenes Setup. Fehlt ein Modell oder eine Stimme auf dem Gerät, bleibt die bisherige Einstellung.''',
  ),
  HelpArticle(
    id: 'privacy',
    category: 'Einstellungen',
    icon: Icons.shield_outlined,
    title: 'Datenschutz-Stufen & SSO',
    summary: 'Von „nur dieses Gerät“ bis „alles abgleichen“ – immer verschlüsselt.',
    keywords: 'datenschutz stufe sso konto anmelden 2442 speichern server abgleich löschen',
    body: '''Unter Einstellungen → *Konto, Daten & Abgleich* wählst du, wie viel gespeichert wird:

0 · **Nur dieses Gerät** – nichts verlässt das Gerät.
1 · **Konto ohne Daten** – mit SSO angemeldet, aber nichts gespeichert.
2 · **Einstellungen** – Geräte-Setups, Prompt-Vorlagen, Profile, Designs, MCP-Server.
3 · **+ Gedächtnis & Wissen**
4 · **Alles** – zusätzlich alle Chats.

Gespeichert wird auf **deinem eigenen Server** – immer auf dem Gerät mit deinem Sync-Passwort verschlüsselt, Server und SSO sehen nichts davon. Mit der **Belvin Agent-API** (hinter der Weiche, z. B. agent.2442.io) meldest du dich per **SSO** (sso.2442.io) an: nur dein Konto darf speichern, und jede Person hat einen eigenen Bereich. Einmal https://<domain>/login im Browser öffnen und verbinden, dann in Belvin die Adresse eintragen und „Mit SSO anmelden“. Ohne SSO geht weiterhin die einzelne Datei junels-sync.php. Senkst du die Stufe, kannst du die Daten auf dem Server mit einem Tipp löschen.''',
  ),
  HelpArticle(
    id: 'loose-ends',
    category: 'Chat',
    icon: Icons.pending_actions_outlined,
    title: 'Liegengebliebenes aufspüren',
    summary: 'Offene Rückfragen, Vorhaben, Fehler, Termine und Mails auf einen Blick.',
    keywords: 'liegengeblieben offen unerledigt vergessen nachfassen aufgaben mails tickets',
    body: '''Frag z. B. „Was ist bei mir liegengeblieben?“ oder nutze die Vorlage *Liegengebliebenes*. Belvin sammelt:

- **Rückfragen**, auf die der Agent noch auf deine Antwort wartet, und **abgebrochene Antworten**
- **Vorhaben** aus deinen Chats („muss noch …“, „bis Freitag …“)
- **Fehlgeschlagene Prozesse** und **Beobachtungen** mit Fehlern oder ungelesenen Meldungen
- **Termine** der nächsten 7 Tage, die Vorbereitung brauchen könnten
- **Unbeantwortete Mails** aus deinem Posteingang (ohne Newsletter) – dafür im Mail-Konto „Posteingang lesen“ einschalten (Einstellungen → Verbindungen → Tresor & Konten). Belvin liest nur Absender, Betreff und Datum und ändert nichts im Postfach.
- **Aufgaben, Tickets, weitere Postfächer** – wenn ein passendes Werkzeug verbunden ist (MCP-Store, z. B. Gmail, Slack, Jira, Notion)

Am Ende steht eine Liste, das Dringendste zuerst, mit je einem nächsten Schritt. Tipp: Als geplante Aufgabe jeden Freitag laufen lassen.''',
  ),
  HelpArticle(
    id: 'amtswege',
    category: 'Chat',
    icon: Icons.account_balance_outlined,
    title: 'Amtswege & Formulare',
    summary: 'Belvin erklärt Amtswege aus offiziellen Quellen und füllt Formulare gemeinsam mit dir aus.',
    keywords: 'amtsweg behörde formular antrag meldezettel reisepass lebenslage oesterreich.gv.at wien.gv.at begleiten ausfüllen id austria',
    body: '''**/begleiten** – ein Skill für beides (auch /amtsweg funktioniert):
- **Ohne Link**, z. B. „Ich ziehe um, was muss ich tun?“ (geht auch ohne Befehl): Belvin liest die offiziellen Seiten (oesterreich.gv.at, wien.gv.at) und antwortet mit einer Checkliste der Unterlagen, den Schritten, Kosten, Fristen, der zuständigen Stelle und dem Link zum Online-Formular – und bietet an, dich durchs Formular zu begleiten.
- **Mit Link**, z. B. „/begleiten https://… Meldezettel ausfüllen“:
- Belvin öffnet das Formular im Browser, liest alle Felder und erklärt sie in einfachen Worten – was gemeint ist und wo du die Angabe findest.
- Es fragt höchstens drei Angaben auf einmal und trägt sie ein; du siehst jeden Schritt.
- 🔒 Sozialversicherungs-, Pass- und Kontonummern, Passwörter: trägst du selbst ein – Belvin hebt das Feld violett hervor und liest den Wert nie.
- Anmeldung mit ID Austria, Unterschrift und Zahlung machst du selbst (Belvin übergibt).
- Vor dem Absenden prüft Belvin offene Pflichtfelder und Fehlermeldungen und fragt dich.

**Aus einer Anleitung heraus** (z. B. von deinem Team): Tipp darunter auf **Hilf mir beim Umsetzen** und wähle den Schritt – oder schreib „Hilf mir bei Schritt 3“. Belvin sucht die passende Seite selbst und geht sie mit dir durch. Geht ein Schritt nicht online, bekommst du etwas Fertiges dazu, etwa einen Entwurf oder eine Checkliste.''',
  ),
  HelpArticle(
    id: 'web-jobs',
    category: 'Chat',
    icon: Icons.explore_outlined,
    title: 'Web-Jobs & Vormachen',
    summary: 'Belvin erledigt Aufgaben selbstständig im Browser – geplant, geprüft, mit Nachweis.',
    keywords: 'web-job job browser selbstständig vormachen aufnahme makro freigabe meine daten ausfüllen sammeln preis inserate belege termin',
    body: '''**Starten:** „/job Finde die 5 günstigsten …“ im Chat, ein Skill mit „Als Web-Job ausführen“ (z. B. /preis, /inserate, /reise, /belege, /termin-suche) oder Skills & Abläufe → Neu → Web-Job jetzt. In Abläufen: Agent-Baustein mit „Als Web-Job im Browser“.

**So arbeitet Belvin:** Erst plant es die Schritte (mit dem Cloud-Modell, wenn KI-Modus Cloud/Hybrid → Cloud), dann erledigt es sie einzeln im eingebauten Browser und prüft nach jedem Schritt, ob es geklappt hat – sonst versucht es es anders. Der Fortschritt steht als Karte in „Ergebnisse“: Pause, Fortsetzen, Abbrechen, Zusehen. Am Ende gibt es einen Nachweis (Seite und Uhrzeit).

**Nichts doppelt:** Bricht ein Auftrag ab, nachdem Belvin schon auf „Buchen“ oder „Absenden“ gedrückt hat, sieht es zuerst nach, ob es geklappt hat. Findet es keine Bestätigung, hält der Auftrag an und du sagst „Hat geklappt, weiter“ oder „Hat nicht geklappt, nochmals“.

**Anmelden, CAPTCHA, Bezahlen:** macht immer du. Der Job hält an, schickt eine Push-Nachricht und macht nach „Weiter“ weiter.

**Vormachen:** Im Skill unter „Im Web erledigen“ → Vormachen. Du zeigst den Ablauf einmal im Browser, Belvin zeichnet Klicks, Eingaben und Auswahl auf (Passwörter und 🔒-Felder nie). Suchbegriffe und Daten werden zu Platzhaltern – beim Aufruf „/befehl neuer Suchbegriff“. Findet Belvin später einen Knopf nicht, springt das Modell für diesen Schritt ein.

**Freigaben je Website** (Einstellungen → Websites & Freigaben): Ausfüllen und Absenden jeweils frei, mit Rückfrage oder nie – Standard: Ausfüllen frei, Absenden mit Rückfrage. Bei einer Rückfrage kannst du „Hier immer“ wählen.

**Meine Daten** (Einstellungen): Name, Adresse, E-Mail, Kundennummern – Belvin trägt sie direkt ins Formular ein; das Modell sieht die Werte nicht. Absenden tust du. Mehrere Profile sind möglich (z. B. „Alles“ und „Nur das Nötigste“) – dann fragt Belvin vor dem Ausfüllen, welches es nehmen soll. Gespeichert wird verschlüsselt, nur auf dem Gerät.

Web-Jobs laufen, solange die App offen ist.''',
  ),
  HelpArticle(
    id: 'ergebnisse',
    category: 'Chat',
    icon: Icons.inbox_outlined,
    title: 'Ergebnisse & Reaktionen',
    summary: 'Alles, was von selbst läuft, an einem Ort – und 👍 statt langer Antworten auf Mitteilungen.',
    keywords: 'ergebnisse sammlung routine ablauf geplant gespräch voice verlauf reaktion daumen emoji mitteilung nachfragen',
    body: '''**Ergebnisse** (Seitenleiste, ganz oben): Abläufe, geplante Aufgaben, externe Aufrufe und Gespräche, die ohne offenen Chat beginnen, landen alle hier – statt in je einem eigenen Chat. Jeder Eintrag zeigt, woher er kommt (⚙ Ablauf, ⏱ Geplant, 🎙 Gespräch, 🔌 Extern). Oben filterst du nach Art oder nach einem einzelnen Ablauf. Die Zahl zeigt neue Ergebnisse.

Schreibst du in der Sammlung, startet ein eigener Chat mit dem zuletzt gezeigten Ergebnis als Zusammenhang („Nachfrage: …“).

**Reaktionen**: Erzählst du nur etwas („Ich bin morgen im Büro“, „Merk dir: Anna mag keine Pilze“), merkt sich der Agent das bei Bedarf und reagiert mit 👍 an deiner Nachricht – statt einer langen Antwort. Auf „Danke“ oder „passt“ reagiert er sofort mit 🙏/👍, ohne das Modell zu fragen. Nachgefragt wird nur, wenn wirklich etwas fehlt. Im Gespräch sagt er kurz „Alles klar.“''',
  ),
  HelpArticle(
    id: 'skills-ablaeufe',
    category: 'Chat',
    icon: Icons.account_tree_outlined,
    title: 'Skills & Abläufe',
    summary: 'Ein Ort für Skills, Abläufe, Zeitpläne und Beobachtungen – jeder Ablauf ist auch ein Skill mit /befehl.',
    keywords: 'skill ablauf prozess automatisierung routine zeitplan beobachtung auslöser workflow canvas befehl zusammengelegt',
    body: '''Skills und Automatisierungen sind eins:

- **Skill mit Anleitung**: Anleitung + Werkzeuge, im Chat per /befehl. Unter **Auslöser & Ablauf** bekommt er einen Zeitplan, eine Beobachtung oder weitere Schritte (z. B. danach Push-Nachricht, als Word speichern).
- **Ablauf**: mehrere Bausteine im Canvas (Agent, Skill, Team, Plattform, Web-API, Bedingung …). Jeder Ablauf ist automatisch auch ein Skill – „/name Eingabe“ im Chat startet ihn, das Ergebnis erscheint direkt im Chat.
- **Geplante Aufgaben** sind Skills mit Zeitplan: im Skill unter „Wann“ „Automatisch ausführen“ einschalten, Uhrzeit wählen – fertig. Die Darstellung (Karten, Tabelle, Word …) wählst du unter „Darstellung“. Ergebnisse landen in „Ergebnisse“.
- **Beobachtungen** sind Abläufe mit dem Auslöser „Beobachten“.

Was von selbst läuft, steht im Reiter **Routines**, alles andere unter **Skills**. Fehler oder Unterbrochenes meldet ein Hinweis oben. Überwachung, Fortsetzen nach Unterbrechung und alle Bausteine bleiben wie gewohnt.

**Teilen**: Ein Skill-Paket enthält den Ablauf als assets/junels-flow.json. Beim Import baut Belvin ihn wieder auf – pausiert, bis du ihn einschaltest. Andere Agents lesen die Schrittliste als Anleitung.''',
  ),
  HelpArticle(
    id: 'ausgabe',
    category: 'Chat',
    icon: Icons.auto_awesome_mosaic_outlined,
    title: 'Ausgabeformat: Karussell, Tabelle, Checkliste …',
    summary: 'Antworten als Karten, Tabelle, Checkliste, Ablauf, Diagramm oder Datei – im Chat, in Skills, Abläufen und Beobachtungen.',
    keywords: 'format ausgabe darstellung karussell karten tabelle checkliste abhaken ablauf zeitleiste workflow diagramm datei word excel pdf ansicht',
    body: '''**Im Chat**
- Knopf **Format** über der Eingabe: gilt für den ganzen Chat. Datei-Formate (PDF, Word, Excel, PowerPoint) gelten nur für die nächste Antwort.
- Oder einfach dazuschreiben: „… **als Tabelle**“, „… **als Checkliste**“, „… **Schritt für Schritt**“, „… **als Karussell**“.
- Eine fertige Antwort umstellen: ⋯ unter der Antwort → „Als Tabelle zeigen“ usw. Geht es ohne Modell (z. B. Karten → Tabelle), passiert es sofort; sonst fragt Belvin die Antwort im neuen Format an.

**Formate**
- **Karussell**: wischbare Karten mit Bild, Preis und Link – ideal für Produkte, Hotels, Nachrichten.
- **Tabelle**: zum Vergleichen; mit „Als Excel speichern“.
- **Checkliste**: Punkte zum Abhaken, der Fortschritt bleibt gespeichert.
- **Ablauf**: Schritte als Zeitleiste.
- **Diagramm** und **Dateien**: Belvin erstellt das Diagramm bzw. die Datei direkt.

**In Skills, Abläufen und Beobachtungen**
Im Skill-Editor, in den Bausteinen Agent und Skill sowie beim Beobachten gibt es das Feld **Ausgabe** bzw. **Darstellung**. Ein Skill wie „Amazon Suche“ liefert dann immer ein Karussell.

Karten und Tabellen baut Belvin aus den Suchergebnissen bzw. der Aufzählung in der Antwort – das klappt auch mit kleinen Modellen am Gerät.''',
  ),
  HelpArticle(
    id: 'word-excel',
    category: 'Chat',
    icon: Icons.table_chart_outlined,
    title: 'Word & Excel',
    summary: 'Word-Dokumente und Excel-Tabellen erstellen und bestehende Dateien gezielt ändern.',
    keywords: 'word docx excel xlsx tabelle tabellenkalkulation formel summe zelle blatt brief kündigung budget ändern bearbeiten',
    body: '''**Erstellen**
- „Schreib mir eine Kündigung als **Word**-Dokument“ – mit echten Formatvorlagen (Überschriften, Listen, Tabellen), in Word, Pages oder Google Docs weiter bearbeitbar.
- „Mach eine **Excel**-Tabelle für mein Monatsbudget“ – Zahlen, Datum, Prozent und Euro werden echte Werte, Summen echte Formeln. Mehrere Blätter gehen auch („je Monat ein Blatt“).

**Ändern statt neu machen**
- Excel: „Setz bei Essen 450 statt 400“, „Füg eine Zeile Strom 80 € an“, „Leg ein Blatt Auswertung an“. Formeln wie =SUMME(B2:B9) darfst du deutsch schreiben.
- Word: „Ersetze überall 31.12. durch 31.01.“, „Schreib den Abschnitt Fazit neu“, „Füg nach der Einleitung einen Absatz ein“.
- **Angehängte Dateien** ändert Belvin als Kopie („… (bearbeitet).docx“) – dein Original bleibt unverändert, Layout und Formatierung der übrigen Stellen auch.

Formeln rechnet Excel beim Öffnen neu; einfache Summen und Mittelwerte rechnet Belvin vor, damit auch Vorschauen gleich das Ergebnis zeigen.''',
  ),
  HelpArticle(
    id: 'designs',
    category: 'Chat',
    icon: Icons.palette_outlined,
    title: 'Designs & Vorlagen',
    summary: 'Präsentationen und Dokumente im passenden Look – oder nach deiner Vorlage.',
    keywords: 'folie ändern überarbeiten löschen vorschau durchblättern design vorlage template powerpoint pptx word docx excel xlsx folien farben schrift reise roter faden customer journey slidesgo',
    body: '''Der Agent wählt für Präsentationen automatisch einen Stil, der zum Thema passt (z. B. **Reise** – auch als Landschaft, Vintage oder Nacht –, Natur, Business, Technik, Bildung, Gesundheit). Eine Reise-Präsentation bekommt etwa eine Flugroute auf der Titelfolie, eine **Reiseroute** als Übersicht und unten eine Fortschrittsleiste – so entsteht ein **roter Faden**.

**Eigene Vorlagen nutzen**
- **PowerPoint anhängen** (.pptx/.potx): Folienmaster, Hintergründe, Farben und Schriften werden übernommen.
- **Word oder Excel anhängen**: Farben und Schriften des Dokuments werden übernommen.
- **Beispielbilder oder Links** (z. B. Vorlagen-Seiten wie slidesgo): Der Agent liest die Farben aus den Bildern. Für Links fragt er vorher nach der Internet-Freigabe.

Die Rückmeldung nach dem Erstellen sagt, welches Design verwendet wurde.

**Eigene Designs (z. B. Firmen-CI)**
Unter Einstellungen → Agent → *Eigene Designs* legst du Designs an – aus einer PowerPoint (inklusive Folienmaster), Word, Excel, einem Logo/Bild oder von Hand mit Farben und Schriften. Als *Standard* gilt es für alle neuen Präsentationen und PDFs; sonst nennst du es beim Namen („im Firmen-CI“).

**Gezielt ändern statt neu erstellen**
Sag z. B. „Überarbeite Folie 3: mehr zu Kulinarik“, „Lösche Folie 5“ oder „Ändere im Bericht den Abschnitt Fazit“. Der Agent ändert nur diese Stelle – Design und übrige Folien bleiben gleich. Die Nummern entsprechen PowerPoint (1 = Titelfolie).

**Vorschau**
Im Bereich *Artefakte* siehst du die Folien als kleine Bilder. Antippen öffnet sie groß zum Durchblättern (Pfeiltasten am Mac). Angehängte Office-Dateien kann der Agent außerdem lesen und als Inhaltsbasis verwenden.''',
  ),
  HelpArticle(
    id: 'approvals',
    category: 'Chat',
    icon: Icons.fact_check_outlined,
    title: 'Freigabe-Karten (E-Mail, WhatsApp)',
    summary: 'Entwürfe erscheinen als Karte – du entscheidest, ob gesendet wird.',
    keywords: 'email mail whatsapp senden entwurf freigabe karte smtp verwerfen bearbeiten',
    body: '''Bittest du den Agenten, eine E-Mail oder WhatsApp-Nachricht zu schreiben, erscheint eine Karte mit **Senden**, **Bearbeiten** und **Verwerfen**.

- Mit eingerichtetem Mail-Konto (Einstellungen → Tresor & Mail-Konto) sendet Belvin direkt.
- Sonst öffnet „Senden“ deine Mail- bzw. WhatsApp-App mit dem fertigen Text.
- Im Gesprächsmodus genügt ein gesprochenes „Ja“.
- **Unklar, ob gesendet:** Bricht die Verbindung mitten im Senden ab, weiß niemand, ob die Mail hinausging. Belvin sendet sie nicht nochmals, sondern fragt dich.

Jede gesendete Nachricht steht danach unter **Aktivitäten**.''',
  ),

  // -------------------------------------------------------------------- Sprache
  HelpArticle(
    id: 'voice-input',
    category: 'Sprache',
    icon: Icons.mic_none,
    title: 'Spracheingabe',
    summary: 'Diktieren statt tippen – erkannt wird lokal.',
    open: 'settings:voice',
    keywords: 'mikrofon diktieren spracheingabe whisper canary parakeet erkennung',
    body: '''Tippe auf das Mikrofon neben dem Eingabefeld, sprich, und tippe erneut. Der Text landet im Eingabefeld (oder wird sofort gesendet, wenn das eingestellt ist).

**Spracherkennung**
- **Canary** (146 MB) – sehr schnell, ideal fürs Handy.
- **Parakeet** (464 MB) – schnell und genau, ideal am Mac.
- **Whisper** – Rückfallebene, langsamer.

Auswahl und Optionen unter Einstellungen → Sprache.''',
  ),
  HelpArticle(
    id: 'instant',
    category: 'Sprache',
    icon: Icons.bolt,
    title: 'Sofortbefehle',
    summary: 'Timer, Uhrzeit, Musik, Apps und Termine – ohne Sprachmodell, auch während es noch lädt.',
    keywords: 'sofort timer erinnerung uhrzeit datum musik pause app öffnen rechnen termine schnell ohne modell',
    body: '''Kurze, eindeutige Bitten erledigt Belvin direkt – getippt oder gesprochen:

- **Zeit**: „Wie spät ist es?“, „Welcher Tag ist heute?“, „Welche Kalenderwoche haben wir?“
- **Timer und Erinnerung**: „Timer 10 Minuten“, „Erinnere mich in 20 Minuten an den Kuchen“, „Erinnere mich morgen um 9 an die Müllabfuhr“. Es kommt eine Mitteilung – kein Wecker, der dich weckt.
- **Musik und Apps**: „Musik aus“, „Nächstes Lied“, „Spiel Jazz auf Spotify“, „Öffne Spotify“ – nur Apps, die du freigegeben hast.
- **Belvin**: „Öffne die Einstellungen“, „Zeig mir die Skills“ (getippt).
- **Rechnen und Termine**: „Was ist 15 % von 80?“, „Was steht morgen an?“

Ist etwas nicht eindeutig, fragt oder entscheidet wie bisher das Sprachmodell.

**Schon beim Sprechen**: Im Gespräch holt Belvin Wetter, Börsenkurse, Nachrichten und Termine, während du noch redest. Er liest dabei nur, führt nie etwas aus und nutzt das Internet nur, wenn du es dafür schon freigegeben hast. Abschalten in den Gesprächs-Einstellungen.''',
  ),
  HelpArticle(
    id: 'heartbeat',
    category: 'Automatik',
    icon: Icons.monitor_heart_outlined,
    title: 'Aufpassen (Herzschlag) – Belvin schaut von selbst nach',
    summary: 'Ein Ablauf, der regelmäßig eine Prüfliste abarbeitet und sich nur meldet, wenn es etwas gibt.',
    keywords: 'herzschlag heartbeat aufpassen proaktiv von selbst prüfliste regelmäßig melden openclaw',
    body: '''**Prozesse & Beobachtungen → + → Aufpassen (Herzschlag)** legt einen fertigen Ablauf an:

1. **Auslöser „Regelmäßig“** – z. B. stündlich, nur zwischen 7 und 22 Uhr.
2. **Agent „Nachsehen“** mit deiner Prüfliste („Neue wichtige Mails?“, „Termin in den nächsten 2 Stunden?“, „Regen heute?“) und **„Nur melden, wenn es etwas gibt“**.
3. **Benachrichtigung**.

Gibt es nichts, endet der Ablauf still – keine Nachricht, kein Eintrag unter Ergebnisse. Schon Gemeldetes kommt 24 Stunden nicht noch einmal. Du kannst mehrere solcher Abläufe anlegen (z. B. „Firma“ stündlich, „Privat“ abends) und jeden Agent-Baustein auf „Nur melden, wenn es etwas gibt“ stellen.

Den Ablauf einschalten nicht vergessen. Belvin muss laufen – am Mac genügt es im Hintergrund.''',
  ),
  HelpArticle(
    id: 'device-control',
    category: 'Verbindungen',
    icon: Icons.smartphone,
    title: 'Belvin am ganzen Gerät',
    summary: 'Belvin schwebt über allen Apps, liest mit, wenn du ihn fragst, und erledigt Dinge in Apps, die du erlaubst.',
    keywords: 'gerät steuern symbol schweben überall apps bedienungshilfe android tablet handy overlay blase mac fenster menüleiste bildschirm lesen tippen stopp eingeschränkte einstellungen verweigert zugriff grau ausgegraut gesperrt freischalten',
    body: '''**Einschalten auf Android**
1. **Agent** öffnen, dann **Gerät steuern**.
2. „Zur Bedienungshilfe“, dort auf **Belvin** tippen und einschalten.
3. Ist Belvin dort grau oder meldet Android „Zugriff verweigert“, geh zurück zu **Gerät steuern**. Belvin führt dich mit Bildern durch drei Schritte: einmal antippen, in der **App-Info** über die drei Punkte **Eingeschränkte Einstellungen zulassen**, einschalten. Den Menüpunkt gibt es erst nach dem ersten Antippen. Android verlangt das bei Apps, die nicht aus dem Play Store kommen.

**Einschalten am Mac**
**Agent**, dann **Mac steuern**, dann den Schalter **Belvin über allen Fenstern**.

**So geht es**
- Tippe auf Belvin am Bildschirmrand. Er kennt, was du gerade siehst: „Fass zusammen, was hier steht“, „Mach daraus einen Termin“.
- Oder gib ihm einen Auftrag für eine andere App: „Schreib Milch auf meine Einkaufsliste in Notizen“.
- Braucht er eine App zum ersten Mal, fragt er dich einmal.
- Unten siehst du jeden Schritt. **Stopp** hält sofort an, am Mac auch **Esc**.
- Vor Senden, Kaufen und Löschen fragt er. Mit **Ändern** sagst du, was anders sein soll.

**Was er nie macht**
Passwörter tippen, Bank-, Bezahl- und Shopping-Apps bedienen, Einstellungen oder Berechtigungen ändern.

**Verschieben und ausblenden**
Zieh das Symbol, wohin du willst. Auf Android blendest du es aus, wenn du es nach unten ziehst, am Mac mit der rechten Maustaste.

**Gut zu wissen**
Den Bildschirm liest Belvin nur, wenn du auf das Symbol tippst oder ihm einen Auftrag gibst. Der Inhalt geht an das Sprachmodell, das du eingestellt hast: Läuft es am Gerät, bleibt er am Gerät. Ein großes Modell kommt bei längeren Aufträgen weiter als ein kleines.''',
  ),
  HelpArticle(
    id: 'computer-use',
    category: 'Verbindungen',
    icon: Icons.mouse_outlined,
    title: 'Mac steuern (Beta)',
    summary: 'Belvin liest Fenster freigegebener Apps, klickt und tippt – wie ein Assistent am Mac.',
    keywords: 'mac steuern computer use nummern zahlen bedienen klicken tippen fenster helfer bedienungshilfen bildschirmaufnahme automatisieren',
    body: '''**Einschalten (einmalig)**
1. Links auf **Agent**, dann **Mac steuern**.
2. In der gelben Karte auf **Einrichten**. Schalte „Belvin Helfer“ bei den **Bedienungshilfen** ein (klicken und tippen). „Dort öffnen“ bringt dich an die richtige Stelle der Systemeinstellungen. Die **Bildschirmaufnahme** ist ein Zusatz: Belvin braucht sie nur bei Programmen, die ihre Knöpfe nicht nennen. Bleibt sie nach dem Einschalten offen, drück „Stand prüfen“. Belvin startet dann den Helfer neu.
3. Komm zurück: Steht unten **Alles bereit**, kann es losgehen.

**Ausprobieren**
Auf derselben Seite starten drei Probeläufe: Nummern an die Knöpfe heften (geht ohne Sprachmodell), eine Notiz schreiben, die nächste Woche im Kalender zeigen. Ist das Programm noch nicht erlaubt, fragt Belvin dich vorher.

Danach startet der Helfer von selbst, sobald Belvin eine App bedienen soll – du musst ihn nicht jedes Mal starten. Er endet mit Belvin.

**So arbeitet Belvin**
- Es liest das Fenster als Liste von Knöpfen und Feldern mit Nummern und wählt dann gezielt „klick 12“ oder „tipp in 7“. Das ist schneller und genauer als Bildschirmfotos.
- Direkt vor jedem Klick prüft es das Ziel noch einmal, danach, ob sich etwas getan hat. Hat sich das Fenster geändert, klickt es nicht.
- Knöpfe drückt es möglichst ohne deine Maus. Der grüne Zeiger zeigt, wo es arbeitet. Braucht es die Maus doch kurz, stellt es sie danach zurück. Tippst du selbst, wartet es.
- Nur wenn eine App keine solche Liste liefert, macht es ein Bildschirmfoto und lässt das Bildmodell die Stelle suchen. Vor so einem Klick fragt es immer.
- Oben am Bildschirm steht „Belvin arbeitet hier“. **Esc bricht sofort ab.**

**Mit Nummern klicken**
Sag oder schreib „Zeig Nummern“: An den Knöpfen des vorderen Fensters stehen 30 Sekunden lang Nummern. „Klick 2“ drückt den Knopf, „Nummern ausblenden“ räumt auf. Das geht ohne Sprachmodell, die App muss freigegeben sein.

**Schutz**
- Nur Apps mit „Bildschirm bedienen“ – Bank-, Bezahl- und Shopping-Apps nie.
- Passwörter, PINs, TANs, Karten- und Kontonummern tippt Belvin nie.
- Vor Senden, Kaufen, Löschen, Bestätigen und der Eingabetaste fragt Belvin nach. Im Gespräch sagst du dazu die Zahl, die oben am Bildschirm steht, etwa „Erlauben 47“.
- Nicht in Prozessen oder geplanten Aufgaben – nur, wenn du selbst dabei bist.

**Warum ein eigener Helfer?**
Belvin selbst bleibt in Apples Sandbox. Klicken und Tippen übernimmt ein kleines Programm ohne Sandbox, das nur Belvin benutzen darf und das sich beendet, sobald Belvin endet. Die Freigaben kannst du in den Systemeinstellungen jederzeit entziehen.''',
  ),
  HelpArticle(
    id: 'private-chats',
    category: 'Chat',
    icon: Icons.lock_outline,
    title: 'Private Chats',
    summary: 'Chats, die sich nur mit Fingerabdruck oder Gerätecode öffnen lassen.',
    keywords: 'privat sperre fingerabdruck touch id passwort schützen geheim',
    body: '''Im Chat-Menü (··· neben dem Chat) „Privat machen“ wählen und bestätigen.

**So schützt Belvin private Chats**
- Öffnen und Weiterschreiben erst nach Fingerabdruck, Gesicht oder Gerätecode (Mac: Touch ID oder Passwort).
- Wechselst du in einen anderen Chat oder ist die App länger als 30 Sekunden im Hintergrund, ist der Chat wieder gesperrt.
- In der Seitenleiste steht nur „Privater Chat“ mit Schloss.
- Daraus kommt nichts ins Gedächtnis, und der Agent durchsucht private Chats nie.

**Verschlüsselt gespeichert**
- Titel, Verlauf und Ergebnisse privater Chats liegen verschlüsselt auf dem Gerät. Der Schlüssel steckt im Schlüsselbund (Mac) bzw. im Android-Keystore, nie in einer Datei.
- Eine Sicherung enthält sie verschlüsselt. Auf einem anderen Gerät lassen sie sich daraus nicht öffnen; dafür gibt es den Abgleich.

**Ohne Bildschirmsperre**
- Hat das Gerät keine Sperre (PIN, Muster, Passwort), legst du beim ersten Mal einen eigenen App-Code fest.
- Nach 5 falschen Versuchen musst du warten, jedes weitere Mal länger.
- Den Code nicht vergessen – ohne ihn lassen sich private Chats nicht mehr öffnen.''',
  ),
  HelpArticle(
    id: 'call-assistant',
    category: 'Sprache',
    icon: Icons.phone_forwarded_outlined,
    title: 'Anruf-Assistent',
    summary: 'Belvin telefoniert für dich und vereinbart einen Termin.',
    keywords: 'anruf anrufen telefonieren termin vereinbaren friseur arzt reservierung telefon',
    body: '''Sag zum Beispiel: „Ruf beim Friseur Haarmonie an und mach mir einen Termin für Dienstag ab 16 Uhr.“ Oder im Gespräch oben auf das Telefon-Symbol tippen.

**Ablauf**
1. Anliegen, Zeitfenster und deinen Namen prüfen. Die Nummer kommt aus dem Adressbuch oder du trägst sie ein.
2. Wählen: „Mit dem Handy wählen“ zeigt die Nummer als QR-Code – mit der Handy-Kamera scannen, anrufen, auf Lautsprecher schalten und das Handy neben das Gerät legen. Mit iPhone geht es am Mac auch über FaceTime.
3. Sobald jemand abhebt: „Abgehoben – Belvin spricht“.
4. Belvin stellt sich als KI-Assistent vor, bringt das Anliegen vor und sagt nur Termine in deinen Zeitfenstern zu. Belegte Zeiten aus deinem Kalender lässt es aus.
5. Danach: Ergebnis und Mitschrift als Chat, Termin mit einem Tipp in den Kalender.

**Vorlagen**
- „Als Vorlage speichern“ legt die ausgefüllten Angaben unter einem Namen ab. Ein Tipp auf die Vorlage setzt sie wieder ein, ✕ löscht sie.
- Nennst du beim Wunsch einen Namen, zu dem es eine Vorlage gibt („Ruf beim Friseur an …“), übernimmt Belvin Nummer, Name, Zeitfenster und Angaben automatisch.

**Gut zu wissen**
- Belvin gibt nur weiter, was du unter „Was darf Belvin angeben?“ einträgst, und stimmt keinen Kosten oder Verträgen zu.
- „Ich übernehme“ beendet die Ansage sofort – du redest selbst weiter.
- In ein Telefonat auf demselben Handy kann keine App hineinsprechen (Android und iOS sperren das). Ganz ohne zweites Gerät geht es erst mit Internet-Telefonie (geplant).
- Alles läuft mit dem Modell am Gerät.''',
  ),
  HelpArticle(
    id: 'conversation',
    category: 'Sprache',
    icon: Icons.graphic_eq,
    title: 'Gesprächsmodus',
    summary: 'Freihändig sprechen – der Agent antwortet mit Stimme.',
    shot: 'conversation',
    keywords: 'gespräch freihändig name weckwort unterbrechen kreis stimme pocket piper vorlesen',
    body: '''Starte das Gespräch über das Wellen-Symbol. Der Kreis in der Mitte zeigt den Zustand: Er pulsiert, während der Agent zuhört, denkt oder spricht.

- **Tipp auf den Kreis** = „Fertig – antworten“ bzw. Unterbrechen.
- **Name des Agenten**: In den Gesprächs-Einstellungen gibst du ihm einen Namen. Mit „Nur auf den Namen hören“ lösen Geräusche nichts mehr aus.
- Nach einer Antwort hast du **20 Sekunden** für Nachfragen ohne Namen.
- **Freigaben** (Internet, E-Mail senden) werden gesprochen gestellt und mit „Ja“ oder „Nein“ beantwortet.
- Deine Frage wird nur am Bildschirm gezeigt, nie vorgelesen.

**Stimmen**: Am Mac Pocket TTS (sehr natürlich, 27 Sprecher), am Handy Piper Thorsten (am schnellsten neben dem Sprachmodell) – im Systemcheck unter Stimmen laden. Unter Einstellungen → Sprache kannst du probehören.

**Schneller und flüssiger**: Die Stimme wird beim Start des Gesprächs geladen, die nächsten Sätze entstehen schon, während der vorige gesprochen wird. Braucht der Agent das Internet, sagt er kurz „Moment …“. Abkürzungen, Uhrzeiten, Grad, Prozent und Euro werden ausgesprochen. Mit Bluetooth-Kopfhörern oder im Auto bleibt die Wiedergabe in voller Qualität (kein Telefonmodus).''',
  ),

  // ------------------------------------------------------------------- Automatik
  HelpArticle(
    id: 'tasks',
    category: 'Automatik',
    icon: Icons.schedule,
    title: 'Geplante Aufgaben',
    summary: 'Aufträge, die der Agent selbständig zur eingestellten Zeit erledigt.',
    shot: 'tasks',
    open: 'tasks',
    keywords: 'zeitplan täglich morgen-übersicht morning briefing termine vorbereiten folgemail push automatisch',
    body: '''Unter **Agent → Skills → Routines** stehen alle Aufträge mit Zeitplan – mit Schalter, „Jetzt ausführen“ und nächstem Lauf.

**Vorlagen**
- **Morgen-Übersicht** – Termine, Wetter und Nachrichten jeden Morgen als Push-Nachricht.
- **Termine vorbereiten** (Mo–Fr 7:30) – pro Termin eine einseitige Notiz: Firma, Webseite, Fragen, Ziele.
- **Folgemail nach Terminen** – Push-Nachricht, sobald ein Termin vorbei ist.

**Eigene Aufgabe**: „Neue Aufgabe“, Text eingeben und einen Zeitplan wählen. Du kannst auch im Chat sagen: „Erinnere mich jeden Montag um 8 an …“.''',
  ),
  HelpArticle(
    id: 'flows',
    category: 'Automatik',
    icon: Icons.account_tree_outlined,
    title: 'Prozesse (Canvas)',
    summary: 'Abläufe aus Bausteinen bauen – oder per Prompt erzeugen lassen.',
    shot: 'flows',
    open: 'flows',
    keywords: 'prozess workflow canvas baustein knoten n8n automatisierung ablauf verbinden auslöser api rest mcp sso oauth google stopp fehler',
    body: '''Ein Prozess ist eine Kette von **Bausteinen**, die der Agent nacheinander ausführt – ähnlich wie bei n8n.

**Bausteine**
- **Auslöser** – manuell, nach Zeitplan oder **Beobachten** (Webseite oder Thema, bis zu minütlich).
- **Agent** – ein Auftrag an den Agenten mit allen Werkzeugen.
- **Werkzeug** – ein bestimmtes Werkzeug direkt aufrufen (Websuche, Wetter, Nachrichten …).
- **Web-API** – eine REST-Schnittstelle aufrufen (GET, POST …), optional mit **Zugang**: API-Schlüssel, Token, Benutzer/Passwort oder Anmeldung per **OAuth/SSO** (Google, Microsoft, GitHub, eigener OpenID-Anbieter). „Wert auslesen“ holt ein Feld aus der JSON-Antwort.
- **MCP-Server** – ein Tool eines verbundenen MCP-Servers, inklusive Anmeldung.
- **Bedingung** – weiter nur, wenn das vorige Ergebnis etwas enthält.
- **Benachrichtigung** – Push-Nachricht mit dem Ergebnis.
- **Notiz speichern** – Ergebnis ins Gedächtnis bzw. als Dokument.

**Bauen**: „+ Baustein“ in der Leiste unten hängt den neuen Baustein automatisch an den gewählten bzw. ans Ende der Kette. **Verbinden am Handy**: den Punkt rechts am Baustein antippen, dann den Ziel-Baustein antippen – oder im Baustein „Verbinden mit …“ wählen. Am Mac geht auch Ziehen. „Auto-verbinden“ verbindet lose Bausteine logisch von links nach rechts; ein Baustein, den du rechts neben einen anderen schiebst, wird ebenfalls verbunden. Mit {{vorher}} nutzt ein Baustein das Ergebnis des vorigen.

**Per Prompt erzeugen**: Beschreibe den Ablauf in einem Satz („Jeden Morgen Tech-News suchen, zusammenfassen und mir schicken“) – der Agent baut den Prozess.

**Ausführen**: ▶ prüft zuerst, ob alles bereit ist (Modell, Internet, Zugänge, Erreichbarkeit) und bietet Lösungen an. Während des Laufs zeigt der Canvas animiert, wo der Prozess gerade ist; **Stopp** bricht sofort ab.

**Fehler**: Bleibt ein Baustein hängen, steht dort, was schiefging, und ein Hinweis, was hilft. Du kannst ihn selbst ändern, den **Agenten beheben lassen** oder **ab hier erneut** starten – ohne die vorigen Schritte zu wiederholen.''',
  ),
  HelpArticle(
    id: 'watchlist',
    category: 'Automatik',
    icon: Icons.radar,
    title: 'Beobachtungen (Watchlist)',
    summary: 'Webseiten oder Themen beobachten und bei Änderungen benachrichtigt werden.',
    shot: 'watch',
    open: 'watch',
    keywords: 'watchlist beobachten überwachen webseite thema änderung preis neu benachrichtigung schwellenwert kurs aktie unter über wochenrückblick duplikate gelesen ungelesen',
    body: '''Die Watchlist prüft regelmäßig Webseiten oder Themen und meldet sich, wenn sich etwas ändert. Sie ist Teil der **Prozesse**: Jede Beobachtung ist ein Prozess mit dem Auslöser „Beobachten“, an den du im Canvas weitere Schritte hängen kannst.

- **Webseite** – z. B. eine Produktseite, ein Blog oder eine Stellenausschreibung. Belvin vergleicht den Inhalt mit dem letzten Stand.
- **Thema als Suchanfrage** – wie bei Google: "genaue Phrase", -ausschließen, site:orf.at, OR. Beispiel: "Wiener Linien" Störung -Wartung
- **Thema als Beschreibung** – in eigenen Worten („Neue Förderungen für E-Autos in Österreich, nur offizielle Stellen“). Belvin macht daraus eine Suche und der Agent prüft jeden neuen Treffer, ob er wirklich passt.
- **Nur Aktuelles** – nur Meldungen der letzten 24 Stunden.
- **Intervall** – von jeder Minute bis wöchentlich. Minütlich prüft Belvin, solange die App läuft; im Hintergrund lässt Android oft nur alle paar Minuten zu.
- **Jetzt testen** zeigt vor dem Speichern, was Belvin findet.
- Optional fasst der Agent die Änderung zusammen und schickt eine Push-Nachricht.
- **Schwellenwert** – „Melden: wenn ein Wert unter/über … liegt“. Bei Themen holt Belvin den Börsenkurs (Aktie, ETF, Index, Krypto, Währung), bei Webseiten die Zahl neben einer Beschriftung (z. B. „Preis“). Gemeldet wird nur beim Über- bzw. Unterschreiten, erst wieder nach einer Rückkehr über die Schwelle. Schnell geht's auch per Prompt: „Melde dich, wenn die Nvidia-Aktie unter 120 fällt“.
- **Wochenrückblick** – sonntags ein Absatz mit den wichtigsten Entwicklungen; wahlweise zusätzlich zu oder statt der Einzelmeldungen.
- **Doppelte Meldungen** – dieselbe Nachricht aus mehreren Quellen erscheint nur einmal („auch: finanzen.net, …“); schon Gemeldetes kommt nicht nochmal.
- **Gelesen/Neu** – im Verlauf zeigt „Neu“ nur, was seit deinem letzten Besuch dazukam. Über ⋮ markierst du einzelne Meldungen als ungelesen.

Neue Treffer sind in der Seitenleiste mit einem Punkt markiert. Beim Anlegen erlaubst du den Internetzugriff für genau diesen Eintrag.''',
  ),
  HelpArticle(
    id: 'prompts',
    category: 'Automatik',
    icon: Icons.bolt_outlined,
    title: 'Vorlagen',
    summary: 'Häufige Aufträge speichern und mit einem Tipp starten.',
    shot: 'prompts',
    open: 'prompts',
    keywords: 'prompt vorlage speichern starten blitz',
    body: '''Speichere Aufträge, die du öfter brauchst, als Vorlage – über das ⚡-Menü im Eingabefeld („Eingabe als Prompt speichern“) oder im Chat („Speichere als Prompt …“).

Vorlagen startest du über das ⚡-Menü oder unter **Prompt-Vorlagen** in der Seitenleiste. Bekommt eine Vorlage einen Zeitplan, wird sie zur **geplanten Aufgabe**.''',
  ),

  // --------------------------------------------------------------------- Wissen
  HelpArticle(
    id: 'knowledge',
    category: 'Wissen',
    icon: Icons.local_library_outlined,
    title: 'Wissen & Gedächtnis',
    summary: 'Eigene Dokumente als Wissensbasis und Notizen, die der Agent sich merkt.',
    shot: 'knowledge',
    open: 'knowledge',
    keywords: 'wissen gedächtnis merken notizen quellen pdf ordner vorlieben personen routinen bestätigen sensibel',
    body: '''**Wissensbasis** – Füge PDFs, Texte oder ganze Ordner hinzu. Der Agent durchsucht sie bei passenden Fragen und nennt die Quelle.

**Gedächtnis** – Der Agent merkt sich Dinge, die du ihm sagst („Merk dir, dass …“). Einträge sind nach Bereichen geordnet: Vorlieben, Personen, Routinen, Projekte.

- Neue Einträge gelten erst nach deiner **Bestätigung** (abschaltbar).
- **Sensible Themen** (Gesundheit, Finanzen …) werden standardmäßig nicht gespeichert.
- Jeden Eintrag kannst du bearbeiten oder löschen.''',
  ),
  HelpArticle(
    id: 'activity',
    category: 'Wissen',
    icon: Icons.history,
    title: 'Aktivitäten',
    summary: 'Was hat der Agent getan? Alle Aktionen mit Zeitpunkt.',
    open: 'activity',
    keywords: 'aktivitäten verlauf was hat der agent getan protokoll aktionen',
    body: '''Unter **Aktivitäten** stehen alle Aktionen, die der Agent mit deiner Freigabe ausgeführt hat: gesendete E-Mails, Kalendereinträge, Dateiaktionen, Internetzugriffe, Browser-Schritte, gemerkte Notizen.

Alles bleibt lokal auf dem Gerät.''',
  ),

  // --------------------------------------------------------- Modelle & Anbieter
  HelpArticle(
    id: 'providers',
    category: 'Modelle & Anbieter',
    icon: Icons.cloud_outlined,
    title: 'KI-Anbieter: Lokal, On-Prem & Cloud',
    summary: 'Neben lokalen Modellen auch eigene Server oder Cloud-APIs nutzen.',
    shot: 'providers',
    open: 'settings:providers',
    keywords: 'api openai anthropic claude gemini mistral openrouter ollama on-prem cloud schlüssel key freigabe routing',
    body: '''Unter Einstellungen → **KI-Anbieter** bindest du weitere Modelle an:

- **On-Prem** – ein eigener Server im Firmennetz oder zu Hause (Ollama, LM Studio, vLLM oder jeder OpenAI-kompatible Server).
- **Cloud** – OpenAI, Anthropic (Claude), Google Gemini, Mistral oder OpenRouter.

API-Schlüssel liegen im **Tresor**, nie in den App-Dateien.

**Wann wird was benutzt?**
- **Nur lokal** – alles bleibt auf dem Gerät (Standard).
- **Nur On-Prem** – dein Server antwortet, nichts geht in die Cloud.
- **Nur Cloud** – der gewählte Cloud-Anbieter antwortet.
- **Lokal zuerst, Cloud nach Freigabe** – zuerst antwortet das lokale Modell bzw. dein Server. Klappt es nicht oder tippst du auf „Mit Cloud beantworten“, fragt Belvin: **Nein / Einmal / Ganzer Chat**.

Welcher Anbieter geantwortet hat, steht unter jeder Antwort.''',
  ),
  HelpArticle(
    id: 'auto-model',
    category: 'Modelle & Anbieter',
    icon: Icons.alt_route,
    title: 'Automatische Modellwahl',
    summary: 'Schnelles Modell für den Alltag, starkes für komplexe Aufgaben – ohne Speicher zu verschwenden.',
    open: 'settings:models',
    keywords: 'modell wahl automatisch qwen gemma schnell stark komplex wechsel speicher vorladen ram',
    body: '''Sind zwei Sprachmodelle unterschiedlicher Größe installiert (z. B. **Qwen** klein und **Gemma** groß), wählt Belvin je Anfrage:

- **Schnell** – Grüße, Wetter, Fakten, Rechnen, kurze Fragen.
- **Stark** – Analysen, Vergleiche, Code, Präsentationen und Berichte, lange Texte, angehängte Dokumente, mehrteilige Aufträge. Nachfragen bleiben beim starken Modell.
- Klappt eine Antwort mit dem schnellen Modell nicht, übernimmt automatisch das starke.

Die Einschätzung braucht kein zusätzliches Modell und kostet praktisch nichts.

**Speicher schonen**
- **Genug Arbeitsspeicher** (meist am Mac): das große Modell wird bei der ersten komplexen Aufgabe dazugeladen (ca. 1 s) und bleibt dann neben dem schnellen geladen. Nach 10 Minuten Pause wird es freigegeben.
- **Wenig Arbeitsspeicher** (meist am Handy): es ist nur eines geladen. Erkennt Belvin schon **beim Tippen** eine komplexe Anfrage, lädt es das große Modell im Voraus – meist ist es fertig, bevor du sendest. Nach ein paar Minuten Pause geht es zurück zum schnellen Modell.

Unter jeder Antwort steht, welches Modell geantwortet hat. Einstellen und Modelle selbst festlegen: Einstellungen → Lokale Modelle → Automatische Modellwahl.''',
  ),
  HelpArticle(
    id: 'standup',
    category: 'Modelle & Anbieter',
    icon: Icons.graphic_eq,
    title: 'Standup mit dem Team',
    summary: 'Jeder berichtet mit eigener Stimme, du entscheidest und vergibst Aufträge.',
    open: 'team',
    keywords: 'standup daily besprechung meeting team ziel stimme voice berichten auftrag entscheiden',
    body: '''**Ziel festlegen:** Agent-Team → *Regeln* → *Ziel des Teams*. Was soll das Team erreichen, woran merkst du es, bis wann? Darunter wählst du, was jeder im Standup beantwortet.

**Starten:** im Team auf *Standup starten* tippen oder im Gespräch sagen: „Starte das Standup“, auch mit Thema: „Starte das Standup zum Thema Preise“. Vorher fragt Belvin, worum es heute geht: Stand zum Ziel, Offenes vom letzten Mal oder etwas anderes.

**Mitreden:** Sag einen Namen („Anna, schau auch …“), dann hört Anna dir zu. Fragen beantwortet sie, Aufträge notiert sie. „Weiter“ ruft den Nächsten auf, „Standup beenden“ hört auf. Ohne Spracherkennung tippst du.

**Danach:** Du siehst, was entschieden ist, welche Aufträge offen sind und was bei dir liegt. Aufträge starten erst, wenn du sie startest. Nachlesen und nochmal hören kannst du alles unter *Berichte*, mit dem Zeichen *Voice*.

**Feste Zeit:** *Regeln* → *Standup*. Dann läuft es still als Bericht, und du kannst ihn später mit Stimme durchgehen.

**Cloud:** In der Cloud oder am eigenen Server bereiten sich alle gleichzeitig vor, am Gerät einer nach dem anderen. Stimmen und Spracherkennung bleiben am Gerät.

**Skills:** Hat ein Mitglied einen Skill, berichtet es selbst. Arbeitet eine Rolle als Skill der Leitung, trägt die Leitung vor. Eigene Stimmen für jeden brauchen Pocket TTS (Einstellungen → Voice).''',
  ),
  HelpArticle(
    id: 'agent',
    category: 'Modelle & Anbieter',
    icon: Icons.smart_toy_outlined,
    title: 'Agent-Profile & Werkzeuge',
    summary: 'Verhalten des Agenten und seine Werkzeuge einstellen.',
    open: 'settings:agent',
    keywords: 'profil pro chat ordner system prompt werkzeuge tools temperatur schritte modell internet team teams agenten figur gesicht name stimme aussehen widerspruch gruppe leitung prüfer goldfisch elefant mitglieder',
    body: '''**Teams aus Agent-Profilen:** in der Eingabe auf das Ausweis-Symbol (**Assistent**) tippen → Abschnitt *Teams* (oder Einstellungen → KI: Chat, Voice & Agent → Reiter Agent → Profil → Teams) → *Neues Team* (oder das gewählte Profil mit *zu Team* in ein Team setzen). Höchstens 8 Agents je Team; schreib zu jedem, wofür es zuständig ist. Starten im Teambereich mit *Auftrag geben* oder im Chat mit **/teamname Auftrag** (so auch als geplante Aufgabe). **Teambereich:** drei Reiter, *Berichte* (alle Ergebnisse), *Mitglieder* und *Regeln* (Arbeitsweise, Briefing, Prüfer, klonen, umbenennen, löschen). **Ergebnis:** links das Team-Rad, rechts *Ergebnis*, *Berichte*, *Prüfung* und *Ablauf*. Tippe im Rad auf ein Mitglied und dann auf *Bericht*, auch während die übrigen noch arbeiten. **Widerspruch:** Steht dasselbe bei den Favoriten und bei den Enttäuschungen, meldet Belvin das; *Klären lassen* macht daraus eine neue Version. **Name, Stimme und Gesicht:** Jeder Agent hat eine eigene Figur. Belvin schlägt sie vor; unter *Mitglieder* übernimmst du sie oder änderst Name, Stimme, Farbe und Aussehen. Über **⋮** tauschst, bearbeitest oder klonst du jeden, auch die Leitung. Die Leitung verteilt, jedes Mitglied arbeitet mit seinem Profil, die Leitung fügt zusammen – am Ende liest ein **Prüfer ohne Vorwissen** nur Auftrag und Ergebnis und nennt Mängel, dann wird einmal nachgebessert. Mit **Darf** schaltest du je Mitglied frei: E-Mail und WhatsApp entwerfen (raus geht es erst mit deiner Freigabe im Chat), Termine eintragen, Dateien erstellen. Kaufen und Bezahlen gibt es im Team nicht.

**System-Prompt verbessern:** Im Agent-Profil unter dem System-Prompt *Mit KI verbessern* – mit Rückgängig.

Unter Einstellungen → **Agent & Werkzeuge**:

- **Profil** – System-Prompt, Temperatur und maximale Schritte. Mehrere Profile für unterschiedliche Aufgaben.
- **Werkzeuge** – einzeln ein- und ausschalten: Rechner, Websuche, Webseiten, Browser, Wetter, Nachrichten, Kalender, Kontakte, E-Mail, Dokumente, Diagramme, Bilder und mehr.

**Profil pro Chat**
Oben im Chat steht neben dem Modell das Profil (z. B. „Allgemeiner Assistent ▾“). Antippen → anderes Profil nur für diesen Chat wählen, bearbeiten oder ein neues anlegen.
- Liegt der Chat in einem **Ordner**, kannst du das Profil für alle Chats im Ordner festlegen – Chats mit eigenem Profil behalten ihres.
- Ein Profil kann zusätzlich ein **festes Modell**, **Internet erlaubt/aus** und eine **Auswahl an Werkzeugen** vorgeben. Weniger Werkzeuge = zuverlässigere Antworten bei kleinen Modellen.
- Reihenfolge: Chat-Profil → Ordner-Profil → Standard aus den Einstellungen.

Werkzeuge mit Internetzugriff fragen vorher nach (je nach Internet-Schalter des Chats).''',
  ),

  // --------------------------------------------------------------- Verbindungen
  HelpArticle(
    id: 'mcp',
    category: 'Verbindungen',
    icon: Icons.hub_outlined,
    title: 'MCP-Server & Store',
    summary: 'Weitere Werkzeuge wie GitHub, Notion, Slack oder Gmail anbinden.',
    keywords: 'mcp server store github notion slack gmail atlassian oauth anmeldung',
    body: '''Über **MCP** (Model Context Protocol) bekommt der Agent zusätzliche Werkzeuge.

- **MCP-Store**: empfohlene Server (GitHub, Notion, Atlassian, Microsoft, Stripe …) und Suche im offiziellen Verzeichnis – mit einem Tipp hinzufügen.
- **Anmeldung** im Browser (OAuth); Tokens werden automatisch erneuert und liegen im Tresor.

Zu finden unter Einstellungen → Erweiterungen → MCP-Store & Server.''',
  ),
  HelpArticle(
    id: 'vault',
    category: 'Verbindungen',
    icon: Icons.lock_outline,
    title: 'Tresor & Konten',
    summary: 'Passwörter, API-Schlüssel und Anmeldungen sicher ablegen.',
    keywords: 'tresor passwort schlüssel keychain keystore mail konto smtp app-passwort',
    body: '''Der Tresor speichert Geheimnisse im **macOS-Schlüsselbund** bzw. **Android-Keystore**. Der Agent hat kein Werkzeug, um sie zu lesen – sie werden nur für die jeweilige Verbindung benutzt.

Hier liegen: Mail-Konto (SMTP mit App-Passwort), API-Schlüssel der KI-Anbieter und MCP-Anmeldungen.

Zu finden unter Einstellungen → Tresor & Mail-Konto.''',
  ),
  HelpArticle(
    id: 'sync',
    category: 'Verbindungen',
    icon: Icons.sync,
    title: 'Abgleich Mac ↔ Handy',
    summary: 'Chats, Prompts und Notizen zwischen Geräten abgleichen.',
    keywords: 'abgleich sync synchronisieren server wlan verschlüsselt',
    body: '''Belvin gleicht Chats, Prompts, Aufgaben und Notizen zwischen Mac und Android ab – über deinen eigenen Server oder direkt im WLAN, **Ende-zu-Ende verschlüsselt**.

Einrichten unter Einstellungen → Konto, Datenschutz & Abgleich.''',
  ),
  HelpArticle(
    id: 'device',
    category: 'Verbindungen',
    icon: Icons.devices_other,
    title: 'Gerät, Kalender & Dateien',
    summary: 'Heimatort, Schnellstart, Kalender, Kontakte, Ordner.',
    keywords: 'heimatort schnellstart startbildschirm dock kalender kontakte anrufen ordner dateien umbenennen verschieben',
    body: '''Unter Einstellungen → **Kalender, Gerät & Ordner**:

- **Heimatort** für Wetter und Morgen-Übersicht.
- **Schnellstart**: Knöpfe auf dem Startbildschirm (Android) bzw. im Dock-Menü (Mac).
- **Widget (Android)**: „Frag Belvin …“ öffnet einen neuen Chat, das Mikrofon startet ein Gespräch – lange auf den Startbildschirm drücken → Widgets → Belvin.
- **Kurzbefehl (Mac)**: In der Kurzbefehle-App „URL öffnen“ mit `junels://frage?text=…` stellt sofort eine Frage, `junels://sprechen` startet ein Gespräch, `junels://neu` einen neuen Chat. Funktioniert auch aus Raycast, Alfred oder per Tastenkürzel.
- **Sicherung**: Einstellungen → App → Sicherung – alle Chats, Prozesse und Einstellungen als ZIP exportieren oder wiederherstellen (auch zum Umziehen auf ein anderes Gerät).
- **Beobachtete Ordner**: neue PDFs landen automatisch in der Wissensbasis.

Der Agent kann – jeweils mit Rückfrage – **Termine** abfragen und eintragen, **Kontakte** suchen, **anrufen** und am Mac **Dateien** suchen, umbenennen und verschieben.''',
  ),

  // ------------------------------------------------------------ App & Sicherheit
  HelpArticle(
    id: 'ai-label',
    category: 'App & Sicherheit',
    icon: Icons.auto_awesome_outlined,
    title: 'KI-Kennzeichnung',
    summary: 'Woran du erkennst, was die KI erzeugt hat – nach den EU-Vorgaben.',
    keywords: 'ki kennzeichnung ai generated eu ai act symbol hinweis fehler bild wasserzeichen transparenz',
    body: '''Belvin kennzeichnet KI-Inhalte nach dem **EU AI Act** (Art. 50) mit den offiziellen EU-Symbolen:

- **Bilder**, die der Agent erzeugt, tragen klein in der Ecke unten rechts das Symbol **„AI GENERATED“** – fest im Bild, damit es auch beim Teilen oder Herunterladen sichtbar bleibt. Zusätzlich steht die Kennzeichnung maschinenlesbar in der Bilddatei.
- **Antworten** im Chat und im Gesprächsmodus haben unten das Symbol **„AI“** mit dem Hinweis „Mit KI erzeugt · KI kann Fehler machen“.
- **Dokumente und Präsentationen** (PDF, PowerPoint) haben auf jeder Seite bzw. Folie eine Fußzeile mit demselben Hinweis.

Bitte prüfe wichtige Angaben – Zahlen, Termine, Namen, rechtliche oder medizinische Aussagen – bevor du sie weitergibst.''',
  ),
  HelpArticle(
    id: 'privacy',
    category: 'App & Sicherheit',
    icon: Icons.verified_user_outlined,
    title: 'Datenschutz & Sicherheit',
    summary: 'Was bleibt auf dem Gerät, was wird gesendet?',
    keywords: 'datenschutz sicherheit privat lokal cloud passwort zahlungsdaten freigabe',
    body: '''- Das lokale Sprachmodell läuft **auf dem Gerät**. Chats, Dateien und Notizen bleiben dort.
- **Internet** nur nach Freigabe – gesendet werden nur Suchbegriffe und Adressen.
- **Cloud-Anbieter** bekommen deine Nachricht nur, wenn du sie freigibst (siehe KI-Anbieter).
- **Passwörter und Zahlungsdaten** gibst nur du ein. Der Browser liest Eingabefelder nicht aus.
- Vor Senden, Kaufen, Löschen oder Termin-Eintragen fragt der Agent nach.
- Geheimnisse liegen im Tresor des Betriebssystems.''',
  ),
  HelpArticle(
    id: 'updates',
    category: 'App & Sicherheit',
    icon: Icons.system_update_outlined,
    title: 'Updates & Protokoll',
    summary: 'Neue Versionen installieren und Fehler nachvollziehen.',
    keywords: 'update version installieren protokoll log fehler versionsverlauf',
    body: '''**Updates**: Gibt es eine neue Version, erscheint oben in der Seitenleiste ein Hinweis. Ein Tipp lädt und installiert sie – deine Modelle und Chats bleiben erhalten.

**Am Mac**: „Jetzt aktualisieren“ lädt die neue Version, öffnet das Installationsfenster und beendet Belvin – eine geöffnete App kann macOS nicht ersetzen. Dann Belvin auf „Programme“ ziehen, „Ersetzen“ wählen und neu starten. Löschen ist nicht nötig.

**Versionsverlauf**: steht auf derselben Seite unter „Was ist neu“ (Einstellungen → Updates & Neuigkeiten).

**Protokoll**: Unter Einstellungen → Protokoll siehst du Fehler, Lade- und Antwortzeiten. Du kannst es kopieren und teilen.''',
  ),
  HelpArticle(
    id: 'appearance',
    category: 'App & Sicherheit',
    icon: Icons.contrast,
    title: 'Darstellung & Fokus',
    summary: 'Hell, Dunkel oder System – und der Fokus-Modus.',
    open: 'settings:app',
    keywords: 'dunkel hell design theme fokus vollbild',
    body: '''Unter Einstellungen → **Darstellung & Designs** wählst du Hell, Dunkel oder wie das System.

Der **Fokus-Modus** (Symbol oben rechts im Chat) blendet alle Leisten aus – nur der Chat bleibt.''',
  ),
  HelpArticle(
    id: 'selfcheck',
    category: 'App & Sicherheit',
    icon: Icons.health_and_safety_outlined,
    title: 'Selbstdiagnose & was Belvin lernt',
    summary: 'Einmal pro Woche prüft Belvin Chats und Protokoll, lernt daraus und schlägt Verbesserungen vor.',
    open: 'analytics',
    keywords: 'selbstdiagnose selbstanalyse analyse qualität qualitätsbericht bericht lernen gelernt erfahrungen verbessern fehler protokoll vorschläge feature',
    body: '''Die **Selbstdiagnose** läuft einmal pro Woche von selbst (oder sofort unter **Auswertung → Qualität der Antworten → Selbstdiagnose jetzt**).

**Was geprüft wird**
- Antworten der letzten 7 Tage: Absagen („kann ich nicht“), Fehler, abgebrochene oder abgeschnittene Antworten, Daumen runter, Unmut („Schwachsinn“, „nochmal“), wiederholte Fragen, sehr langsame Antworten.
- Modelle: wie oft sie scheitern, wie schnell sie sind. Werkzeuge: wie oft sie fehlschlagen. Das Protokoll: häufigste Fehler.

**Was daraus wird**
- Ein **Bericht** (Markdown) zum Teilen oder per Mail an dich – Passwörter und Kontonummern werden geschwärzt, private Chats bleiben außen vor.
- **Erfahrungen**: Belvin merkt sich, was schiefging (z. B. „zu Grundstücken nicht absagen, sondern suchen“) und beachtet das künftig. Du siehst sie unter „Was Belvin gelernt hat“ und kannst jede abschalten oder löschen.
- **Vorschläge**: wiederkehrende Fragen als Skill oder Automation, dazu Ideen für neue Funktionen.''',
  ),
  HelpArticle(
    id: 'magnitude',
    category: 'Modelle & Anbieter',
    icon: Icons.bolt,
    title: 'Magnitude & Belvin-Rechner',
    summary: 'Schnelle Engine am Mac, verschlüsselt fürs Handy nutzbar.',
    open: 'settings:providers',
    keywords: 'magnitude rechner mac schneller server verschlüsselt kopplung handy',
    body: '''Läuft **Magnitude** (magnitude.dev) auf deinem Mac, erkennt Belvin es und bindet es auf Wunsch ein (Einstellungen → KI → Anbieter → Magnitude).

Mit „Belvin-Rechner rechnet mit Magnitude“ nutzen Handy und iPad die schnelle Engine über deinen Mac – Ende-zu-Ende verschlüsselt mit dem Kopplungscode, nur im eigenen Netz oder per VPN. Magnitude selbst bleibt auf 127.0.0.1 und ist vom Netz aus nicht erreichbar.''',
  ),
  HelpArticle(
    id: 'typing',
    category: 'Chat',
    icon: Icons.spellcheck,
    title: 'Tippfehler & Senden während des Ladens',
    summary: 'Tippfehler werden beim Senden korrigiert; schreiben geht schon, während das Modell lädt.',
    open: 'settings:app',
    keywords: 'tippfehler rechtschreibung autokorrektur korrektur laden ladebalken warten senden',
    body: '''**Tippfehler**: Beim Tippen erscheinen Vorschläge unter dem Eingabefeld („eun → ein“), beim Senden wird korrigiert. ✕ setzt ein Wort auf „nie korrigieren“. Geprüft wird mit dem Wörterbuch des Geräts (Mac, Android, iPhone/iPad) – nichts verlässt das Gerät. Abschalten: Einstellungen → Darstellung → Eingabe.

**Während das Modell lädt** kannst du schon schreiben und senden: Ein Balken zeigt den Fortschritt, die Nachricht geht automatisch raus, sobald das Modell bereit ist.''',
  ),
];

// ------------------------------------------------------------ Hilfe für den Agenten

final _appQuestion = RegExp(
    r'\b(belvin|junels|die app|der app|in der app|deine? (funktion|einstellung)\w*|wie (funktioniert|geht|mache|kann|stelle|richte|finde|aktiviere|schalte|nutze|benutze) (ich|man|die|der|das|den)\b|'
    r'wo (finde|ist|sind|stelle)|was (kannst du|kann junels|ist (die|der|das))|was macht (die|der|das)|wofür ist|was bedeutet|einstellung\w*|funktion\w*|'
    r'wie (erstelle|baue|lege|teile|lösche|ändere|öffne|starte|stoppe|bekomme|installiere|aktualisiere|bearbeite) (ich|man)\b|'
    r'mini-?apps?|galerie|im blick|was ist neu|neu in (der )?version|geführte tour)',
    caseSensitive: false);

String _norm(String t) => t.toLowerCase().replaceAll(RegExp(r'[^a-zäöüß0-9 ]'), ' ');

/// Fragt der Nutzer nach Belvin selbst (Funktionen, Einstellungen, „wie funktioniert …“)?
bool isAppQuestion(String q) => q.length < 300 && _appQuestion.hasMatch(q);

/// Passende Hilfe-Artikel als Zusammenhang für die Antwort (leer = nichts Passendes).
/// Tippfehler-tolerant: Wortanfänge zählen („selbstsnalyze“ trifft „selbstanalyse“).
String helpContextFor(String q, {int max = 2, int maxChars = 2200}) {
  const generic = {
    'junels', 'funktioniert', 'funktion', 'funktionen', 'funktionieren', 'einstellung', 'einstellungen', 'machen', 'mache', 'kann', 'kannst',
    'geht', 'finde', 'finden', 'stelle', 'stellen', 'richte', 'nutze', 'nutzen', 'benutze', 'aktiviere', 'schalte', 'bitte', 'diese', 'dieser',
    'dieses', 'eine', 'einen', 'einem', 'wofür', 'bedeutet', 'macht', 'gibt', 'haben', 'habe', 'meine', 'mein', 'deine', 'dein', 'warum', 'wieso',
  };
  final words = {for (final w in _norm(q).split(' ')) if (w.length >= 4 && !generic.contains(w)) w};
  if (words.isEmpty) return '';
  // Wortanfang oder fast gleich geschrieben (Tippfehler wie „selbstsnalyze“)
  bool near(String w, String k) =>
      w == k ||
      (w.length >= 5 && k.startsWith(w)) ||
      (k.length >= 5 && w.startsWith(k)) ||
      (w.length >= 7 && k.length >= 7 && w.substring(0, 3) == k.substring(0, 3) && editDistance(w, k) <= (w.length >= 10 ? 3 : 2));
  final scored = <(int, HelpArticle)>[];
  for (final a in helpArticles) {
    final keys = {for (final k in _norm('${a.title} ${a.keywords}').split(' ')) if (k.length >= 4) k};
    final body = _norm('${a.summary} ${a.body}');
    var score = 0;
    for (final w in words) {
      if (keys.any((k) => near(w, k))) {
        score += 3;
      } else if (body.contains(w)) {
        score += 1;
      }
    }
    if (score >= 3) scored.add((score, a));
  }
  scored.sort((x, y) => y.$1.compareTo(x.$1));
  final b = StringBuffer();
  for (final (_, a) in scored.take(max)) {
    final part = '## ${a.title}\n${a.summary}\n${a.body}\n\n';
    if (b.length + part.length > maxChars) break;
    b.write(part);
  }
  return b.toString().trim();
}

Future<void> openHelp(BuildContext context, {String? article}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => HelpPage(initial: article)));

class HelpPage extends StatefulWidget {
  const HelpPage({super.key, this.initial});
  final String? initial;

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  final _search = TextEditingController();
  String _q = '';
  late String? _selected = widget.initial;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Treffer nach Relevanz: Titel > Stichworte > Zusammenfassung > Text.
  List<HelpArticle> get _results {
    final words = _q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length > 1).toList();
    if (words.isEmpty) return helpArticles;
    final scored = <(HelpArticle, int)>[];
    for (final a in helpArticles) {
      var score = 0;
      var all = true;
      for (final w in words) {
        var s = 0;
        if (a.title.toLowerCase().contains(w)) s += 8;
        if (a.keywords.contains(w)) s += 5;
        if (a.summary.toLowerCase().contains(w)) s += 3;
        if (a.body.toLowerCase().contains(w)) s += 1;
        if (s == 0) all = false;
        score += s;
      }
      if (all && score > 0) scored.add((a, score));
    }
    scored.sort((x, y) => y.$2.compareTo(x.$2));
    return [for (final s in scored) s.$1];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 860;
      final results = _results;
      final list = _ArticleList(
        search: _search,
        query: _q,
        onQuery: (v) => setState(() => _q = v),
        results: results,
        selected: wide ? (_selected ?? helpArticles.first.id) : null,
        onSelect: (a) {
          if (wide) {
            setState(() => _selected = a.id);
          } else {
            Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(appBar: JAppBar(title: Text(a.category)), body: HelpArticleView(article: a))));
          }
        },
      );
      if (!wide) {
        if (widget.initial != null) {
          final a = helpArticles.where((x) => x.id == widget.initial).firstOrNull;
          if (a != null) return Scaffold(appBar: JAppBar(title: Text(a.category)), body: HelpArticleView(article: a));
        }
        return Scaffold(appBar: JAppBar(title: const Text('Hilfe')), body: list);
      }
      final article = helpArticles.firstWhere((a) => a.id == (_selected ?? helpArticles.first.id),
          orElse: () => helpArticles.first);
      final c = AppColors.of(context);
      return Scaffold(
        appBar: JAppBar(title: const Text('Hilfe')),
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 330,
            decoration: BoxDecoration(color: c.panel, border: Border(right: BorderSide(color: c.border))),
            child: list,
          ),
          Expanded(
              child: HelpArticleView(
                  key: ValueKey(article.id), article: article, onSelect: (a) => setState(() => _selected = a.id))),
        ]),
      );
    });
  }
}

class _ArticleList extends StatelessWidget {
  const _ArticleList({
    required this.search,
    required this.query,
    required this.onQuery,
    required this.results,
    required this.selected,
    required this.onSelect,
  });
  final TextEditingController search;
  final String query;
  final ValueChanged<String> onQuery;
  final List<HelpArticle> results;
  final String? selected;
  final ValueChanged<HelpArticle> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final searching = query.trim().isNotEmpty;
    Widget tile(HelpArticle a) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: ListTile(
            dense: true,
            selected: a.id == selected,
            leading: Icon(a.icon, size: 20, color: a.id == selected ? c.mint : c.muted),
            title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w500)),
            subtitle: Text(a.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => onSelect(a),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        TextField(
          controller: search,
          onChanged: onQuery,
          autofocus: false,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, size: 20),
            hintText: 'Hilfe durchsuchen – z. B. „Beobachtung“, „Stimme“, „API“',
            suffixIcon: searching
                ? IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      search.clear();
                      onQuery('');
                    })
                : null,
          ),
        ),
        const SizedBox(height: 6),
        if (searching) ...[
          SectionLabel('${results.length} Treffer'),
          if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Nichts gefunden. Versuch ein anderes Wort.', style: t.bodySmall),
            ),
          for (final a in results) tile(a),
        ] else
          for (final cat in helpCategories) ...[
            SectionLabel(cat),
            for (final a in helpArticles.where((a) => a.category == cat)) tile(a),
          ],
      ],
    );
  }
}

class HelpArticleView extends StatelessWidget {
  const HelpArticleView({super.key, required this.article, this.onSelect});
  final HelpArticle article;

  /// Breite Ansicht: verwandten Artikel daneben öffnen statt neue Seite.
  final ValueChanged<HelpArticle>? onSelect;

  void _open(BuildContext context) {
    final o = article.open;
    if (o == null) return;
    if (o == 'systemcheck') {
      openSystemCheck(context);
    } else if (o.startsWith('settings:')) {
      openSettings(context, section: o.substring(9));
    } else {
      final s = AppSection.values.where((x) => x.name == o).firstOrNull;
      if (s != null) {
        final nav = ShellNav.maybeOf(context);
        if (nav != null && nav.embedded) {
          nav.go(s);
        } else {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => pageFor(s)));
        }
      } else {
        openTarget(o, context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final a = article;
    final related = helpArticles.where((x) => x.category == a.category && x.id != a.id).toList();
    return ListView(
      padding: Ui.page(context, 24, 48, narrow: 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: Ui.fill,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                StatusChip(a.category, color: c.mint, soft: c.mintSoft),
              ]),
              const SizedBox(height: 12),
              PageHeader(
                title: a.title,
                subtitle: a.summary,
                icon: a.icon,
                actions: [
                  if (a.open != null)
                    FilledButton.tonalIcon(
                      onPressed: () => _open(context),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Öffnen'),
                    ),
                ],
              ),
              if (a.shot != null) _Screenshot(name: a.shot!),
              MarkdownLite(a.body, selectable: true),
              if (related.isNotEmpty) ...[
                const SizedBox(height: 28),
                const SectionLabel('Mehr dazu', padding: EdgeInsets.fromLTRB(0, 0, 0, 8)),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final r in related)
                    ActionChip(
                      avatar: Icon(r.icon, size: 16),
                      label: Text(r.title),
                      onPressed: () {
                        if (onSelect != null) {
                          onSelect!(r);
                        } else {
                          Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => Scaffold(appBar: JAppBar(title: Text(r.category)), body: HelpArticleView(article: r))));
                        }
                      },
                    ),
                ]),
              ],
              const SizedBox(height: 12),
              Text('', style: t.bodySmall),
            ]),
          ),
        ),
      ],
    );
  }
}

/// Welche Hilfe-Bilder in der App stecken (einmal gelesen).
final Future<Set<String>> _helpAssets = AssetManifest.loadFromAssetBundle(rootBundle)
    .then((m) => m.listAssets().where((a) => a.startsWith('assets/help/')).toSet())
    .catchError((_) => <String>{});

class _Screenshot extends StatelessWidget {
  const _Screenshot({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => FutureBuilder<Set<String>>(
        future: _helpAssets,
        builder: (context, snap) {
          final have = snap.data ?? const {};
          if (!have.contains('assets/help/$name.png')) return const SizedBox.shrink();
          return _frame(context);
        },
      );

  Widget _frame(BuildContext context) {
    final c = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final file = 'assets/help/$name${dark ? '' : '_light'}.png';
    Widget img(String path, {ImageErrorWidgetBuilder? onError}) => Image.asset(path, fit: BoxFit.contain, errorBuilder: onError);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Ui.r),
          border: Border.all(color: c.border),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
              insetPadding: const EdgeInsets.all(16),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(maxScale: 4, child: img(file, onError: (_, __, ___) => img('assets/help/$name.png'))),
            ),
          ),
          // Fehlt die helle Variante, das dunkle Bild; fehlt beides, nichts.
          child: img(file,
              onError: (_, __, ___) => img('assets/help/$name.png', onError: (_, __, ___) => const SizedBox.shrink())),
        ),
      ),
    );
  }
}
