// Interactive-Bauer: aus einem Satz ein Interactive mit eigener Oberfläche – Plan, Seite schreiben, unsichtbar testen, selbst
// nachbessern (bis zu 3×). Ändern im Gespräch ersetzt nur die betroffenen Stellen; eine kaputte neue Fassung wird nie
// gespeichert, die alte bleibt. Hier stehen nur Texte und reine Logik (testbar), der Ablauf steht im AppController.

import 'mini_apps.dart' show looksLikeApp;

/// Name des „Skills“ an Antworten des Interactive-Bauers (daran erkennt Belvin Folge-Änderungen im selben Chat)
const gadgetBuilderName = 'Interactive-Bauer';

/// Höchstzahl der Nachbesserungen nach einem fehlgeschlagenen Selbsttest
const gadgetMaxFixes = 3;

/// Soll ein Interactive mit eigener Oberfläche gebaut werden? Einfache Tracker/Listen übernimmt weiter das Werkzeug mini_app
/// (Felder statt Code – klappt auch mit kleinen Modellen), außer es kommen Sonderwünsche wie Karte oder Datei dazu.
bool wantsGadgetBuild(String s) {
  final t = s.toLowerCase();
  if (t.contains('prompt')) return false; // „schreib mir einen Prompt für ein Interactive“ – Text, kein Bau
  final verb = RegExp(r'\b(bau|baue|erstell|erstelle|mach|programmier|entwickle|entwirf)\w*\b').hasMatch(t);
  final noun = RegExp(r'gadget|interactive|mini-?app|\bwerkzeug\b|\btool\b|kleine app|eigene app|web-?app|tracker|rechner|kalkulator|dashboard').hasMatch(t);
  if (!verb || !noun) return false;
  final simple = RegExp(r'tracker|protokoll|tagebuch|haushaltsbuch|zähler|einkaufsliste|\bliste\b|\blog\b').hasMatch(t);
  if (!simple) return true;
  return looksLikeApp(t.replaceAll(RegExp(r'tracker|\bliste\b|mini-?app|gadget|werkzeug|tool'), ''));
}

/// „Ändere das Interactive „Touren-Karte“: Linie blau“ → (Name, Änderung)
(String, String)? gadgetChangeByName(String s) {
  final m = RegExp(r'^\s*(?:ändere?|änder|pass)\w*\s+(?:das\s+|mein\s+)?(?:gadget|interactive|mini-?app)\s+[„"“]?([^“”":]{2,60})[“”"]?\s*[:,–-]\s*(.+)$',
          caseSensitive: false, dotAll: true)
      .firstMatch(s);
  if (m == null) return null;
  return (m.group(1)!.trim(), m.group(2)!.trim());
}

/// Ist die Nachricht im Chat eines gerade gebauten Interactives ein Änderungswunsch? Im Chat des Interactives ist fast alles
/// eine Änderung („Nein, ich will eine Strichliste“, „größer“) – außer Fragen, Dank und kurzen Bestätigungen.
/// Neue, andere Aufträge (Mail schreiben, suchen …) erkennt der AppController zusätzlich.
bool looksLikeGadgetChange(String s) {
  final t = s.trim();
  if (t.length < 3 || t.length > 1500 || t.endsWith('?')) return false;
  if (RegExp(r'^(danke|vielen dank|super|passt|ok|okay|perfekt|cool|toll|gut|genau|ja|jep|nice|schön)\b[\s!.,a-zäöüß]{0,20}$', caseSensitive: false)
      .hasMatch(t)) {
    return false;
  }
  if (RegExp(r'^(wie|wo|was|warum|wieso|weshalb|wann|welche[rsmn]?|kann ich|kannst du mir erklären|erklär)\b', caseSensitive: false).hasMatch(t)) {
    return false;
  }
  return true;
}

/// Frage nach Code/Bearbeiten/Fassungen eines Interactives („wo kann ich den Code ansehen?“)
bool isGadgetHowToQuestion(String s) {
  final t = s.toLowerCase();
  if (!RegExp(r'\b(wo|wie|kann ich|können|lässt sich)\b').hasMatch(t) && !t.trim().endsWith('?')) return false;
  return RegExp(r'\b(code|quelltext|html|bearbeit\w*|fassung\w*|version\w*|zurückhol\w*|editier\w*)\b').hasMatch(t);
}

/// Antwort auf [isGadgetHowToQuestion]
String gadgetHowToAnswer(String title, {bool en = false}) => en
    ? 'Open **$title** and tap ✏️ **Edit** at the top:\n'
        '- **Change** – describe the change in a sentence, Belvin rewrites and tests it\n'
        '- **Code** – the complete page (HTML/CSS/JavaScript) to view and edit; saving tests it first\n'
        '- **Versions** – every version with date and note; view or restore any of them (nothing gets lost)'
    : 'Öffne **$title** und tippe oben auf ✏️ **Bearbeiten**:\n'
        '- **Ändern** – Änderung in einem Satz beschreiben, Belvin baut und testet sie\n'
        '- **Code** – die ganze Seite (HTML/CSS/JavaScript) ansehen und selbst bearbeiten; beim Speichern wird sie zuerst getestet\n'
        '- **Fassungen** – jede Fassung mit Datum und Notiz; ansehen oder zurückholen (es geht nichts verloren)';

/// Was Interactive-Seiten können – für alle Prompts des Bauers gleich
const gadgetRules = '''
Ein Interactive ist EINE vollständige HTML-Seite (<!doctype html> … </html>) in einer abgeschotteten WebView der App Belvin.
REGELN:
- Nur eigenes HTML, CSS und JavaScript inline. KEINE externen Skripte, Stylesheets, Schriften oder CDNs (Leaflet, Chart.js … werden blockiert).
- Kein localStorage, keine Cookies, kein fetch(), keine Formular-Sendungen. Daten speichern: const d = await Junels.load(); … Junels.save(objekt) (JSON, max. 1 MB). Junels.load() liefert null, wenn noch nichts gespeichert ist.
- Fertige BAUSTEINE (nutzen statt selbst bauen):
  • await Junels.pickFile(['gpx']) → {name, text} oder null – Datei einlesen
  • Junels.open(url) – Link nach außen (Google Maps: https://www.google.com/maps/search/?api=1&query=LAT,LON)
  • Junels.map(element, {lines: [[[lat, lon], …]], markers: [{lat, lon, label, color}], height}) – OpenStreetMap-Karte
  • Junels.chart(element, {labels: […], series: [{name, values: […]}], type: 'line' oder 'bar', unit}) – Diagramm
  • Junels.table(element, [{Spalte: Wert}, …], ['Spalte', …]) – Tabelle
  • await Junels.fetch(url) → {status, text} – NUR für Adressen, die unter INTERNET stehen (der Nutzer gibt sie frei)
  • await Junels.confirm('Wirklich löschen?') → true/false (confirm/alert/prompt gibt es NICHT), Junels.toast('Gespeichert'), Junels.tap() (kurz vibrieren)
- DESIGN-KIT (schon geladen, hell/dunkel automatisch – NUTZEN, nicht nachbauen):
  • Farben NUR als Variablen: var(--bg) var(--card) var(--ink) var(--muted) var(--acc) var(--acc2) var(--on-acc) var(--line) var(--ok) var(--warn) var(--bad); Radius var(--r), Schatten var(--sh). KEINE eigenen Farbcodes (#…, rgb), KEINE eigene Schrift.
  • Kopf: <header class="top"><div><h1>Titel</h1><div class="sub">ein Satz</div></div><span class="badge">…</span></header>
  • Bereiche: div.card · große Zahl: div.hero > b + span · Kennzahlen: div.stats > div.stat > b + span · Liste: div.list > div.item (div.main + small)
  • Knöpfe: button (Hauptaktion), button.ghost, button.soft, button.danger, button.big (ganze Breite), button.icon (rund); Leiste unten: div.actions
  • Auswahl: div.chips > button.chip(.on) · Umschalter: div.seg > button(.on) · leer: div.empty > b(Emoji) + Text · zwei Spalten: div.grid2 · Klasse pop für kurze Animation
  • Eigenes CSS nur für das, was es im Kit nicht gibt (z. B. eine Zeichnung als SVG) – und auch dort nur die Farb-Variablen.
- Gutes Design: klare Kopfzeile, EINE Hauptaktion groß und gut erreichbar, viel Luft, große Tippflächen (mind. 44 px), Zahlen groß, sinnvolle leere Ansicht, Rückmeldung beim Tippen (pop/toast). Zeichnungen (Striche, Balken, Symbole) mit inline-SVG statt mit Buchstaben oder Kreisen.
- Deutsch, mobil zuerst, alles funktioniert auch ohne Internet. Fehler freundlich auf der Seite anzeigen statt abzustürzen; Code in try/catch, wo Daten von außen kommen.
- Beim Öffnen sofort etwas Sinnvolles zeigen.
- Nimm Wörter in ihrer üblichen Bedeutung und denk an Tippfehler (z. B. „wie mit Kreise“ = „wie mit Kreide“): eine Strichliste zeigt Striche, keine Kreise.''';

/// Schritt 1: kurzer Plan
String gadgetPlanPrompt(String request) => '''Du planst ein Interactive für die App Belvin.
$gadgetRules

WUNSCH: $request

Plane kurz – NUR diese 7 Zeilen, KEIN Code:
TITEL: (2–4 Wörter)
ZEIGT: …
AUFBAU: (von oben nach unten, mit den Klassen aus dem Design-Kit)
EINGABEN: …
BAUSTEINE: (welche von pickFile, open, map, chart, table, fetch, confirm, toast, load/save)
SPEICHERT: …
INTERNET: (Hosts, nur wenn nötig – die Karte braucht tile.openstreetmap.org – sonst „keins“)''';

/// Schritt 2: Seite schreiben
String gadgetWritePrompt(String request, String plan) => '''Du schreibst ein Interactive für die App Belvin.
$gadgetRules

WUNSCH: $request

PLAN:
$plan

Antworte NUR mit der vollständigen Seite in einem Block ```html … ```. Danach genau eine Zeile „INTERNET: host1, host2“ oder „INTERNET: keins“.''';

/// Schritt 3: nach fehlgeschlagenem Selbsttest nachbessern
String gadgetFixPrompt(String request, String html, List<String> errors) => '''Du hast ein Interactive für die App Belvin geschrieben. Der Selbsttest hat Fehler gefunden.
$gadgetRules

WUNSCH: $request

FEHLER IM SELBSTTEST:
${errors.map((e) => '- $e').join('\n')}

DEINE SEITE:
```html
$html
```

Behebe die Fehler. Antworte NUR mit der vollständigen korrigierten Seite in ```html … ```, danach „INTERNET: …“.''';

/// Ändern: nur die betroffenen Stellen (Blöcke SUCHEN/ERSETZEN), bei großen Änderungen die ganze Seite
String gadgetChangePrompt(String title, String html, String change, {String request = ''}) => '''Ändere das Interactive „$title“ der App Belvin.
$gadgetRules
${request.isEmpty ? '' : '\nURSPRÜNGLICHER WUNSCH: $request\n'}
ÄNDERUNG: $change
(Ist die Änderung eine Ablehnung wie „Nein, ich will …“ oder passt das Interactive gar nicht zum Wunsch, schreib die ganze Seite neu.)

AKTUELLE SEITE:
```html
$html
```

Ändere nur, was für die Änderung nötig ist. Antworte mit einem oder mehreren Blöcken in genau diesem Format:
<<<<<<< SUCHEN
(exakter, eindeutiger Ausschnitt aus der aktuellen Seite)
=======
(neuer Text an dieser Stelle)
>>>>>>> ERSETZEN
Ist die Änderung zu groß dafür, gib stattdessen die ganze neue Seite in ```html … ```. Keine Erklärung.''';

/// Seite aus der Modellantwort holen (```html-Block oder rohes <html>)
String? extractGadgetHtml(String reply) {
  final fence = RegExp(r'```(?:html)?\s*\n([\s\S]*?)```', caseSensitive: false).allMatches(reply);
  for (final m in fence) {
    final h = m.group(1)!.trim();
    if (RegExp(r'<(html|body|div|script)', caseSensitive: false).hasMatch(h)) return h;
  }
  // Block nicht geschlossen (Antwort abgeschnitten) oder ohne Zaun
  final open = RegExp(r'```(?:html)?\s*\n([\s\S]*)$', caseSensitive: false).firstMatch(reply);
  final raw = (open?.group(1) ?? reply).trim();
  final start = raw.toLowerCase().indexOf(RegExp(r'<!doctype|<html'));
  if (start < 0) return null;
  final end = raw.toLowerCase().lastIndexOf('</html>');
  return end > start ? raw.substring(start, end + 7) : raw.substring(start);
}

/// „INTERNET: a.at, b.com“ → Hosts (ohne Schema/Pfad); „keins“ → leer
List<String> extractGadgetHosts(String reply) {
  final m = RegExp(r'^\s*INTERNET\s*:\s*(.+)$', caseSensitive: false, multiLine: true).allMatches(reply).lastOrNull;
  if (m == null) return const [];
  final v = m.group(1)!.trim();
  if (RegExp(r'^(keins?|keine|none|-|—)\b', caseSensitive: false).hasMatch(v)) return const [];
  return [
    for (final p in v.split(RegExp(r'[,;\s]+')))
      if (RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(p.replaceAll(RegExp(r'^https?://'), '').split('/').first.toLowerCase()))
        p.replaceAll(RegExp(r'^https?://'), '').split('/').first.toLowerCase()
  ];
}

/// Titel aus dem Plan („TITEL: Touren-Karte“)
String gadgetTitleFromPlan(String plan, String fallback) {
  final m = RegExp(r'^\s*TITEL\s*:\s*(.+)$', caseSensitive: false, multiLine: true).firstMatch(plan);
  final t = (m?.group(1) ?? '').replaceAll(RegExp(r'''[*"„“”]'''), '').trim();
  if (t.isNotEmpty && t.length <= 40) return t;
  final f = fallback.replaceAll(RegExp(r'^\s*(bau|baue|erstell|erstelle|mach)\w*\s+(mir\s+)?(ein(e|en)?\s+)?(gadget|interactive|mini-?app|tool|werkzeug)\s*(für|zum|zur|das|,|:)?\s*', caseSensitive: false), '').trim();
  final w = f.split(RegExp(r'\s+')).take(4).join(' ');
  return w.isEmpty ? 'Interactive' : '${w[0].toUpperCase()}${w.substring(1)}';
}

/// Blöcke SUCHEN/ERSETZEN anwenden. Liefert null, wenn ein Block nicht (eindeutig) passt oder keiner da ist.
String? applyGadgetEdits(String html, String reply) {
  final blocks = RegExp(r'<{5,}\s*SUCHEN\s*\n([\s\S]*?)\n={5,}\s*\n([\s\S]*?)\n?>{5,}\s*ERSETZEN', caseSensitive: false).allMatches(reply).toList();
  if (blocks.isEmpty) return null;
  var out = html;
  for (final b in blocks) {
    final find = b.group(1)!;
    final repl = b.group(2)!;
    var i = out.indexOf(find);
    var len = find.length;
    if (i < 0) {
      // Leerzeichen am Zeilenrand tolerieren
      final f2 = find.trim();
      if (f2.isEmpty) return null;
      i = out.indexOf(f2);
      len = f2.length;
      if (i < 0) return null;
    }
    if (out.indexOf(find.trim(), i + 1) >= 0 && find.trim().length < 12) return null; // zu kurz und mehrdeutig
    out = out.replaceRange(i, i + len, repl);
  }
  return out;
}

/// Grobe Prüfung vor dem Selbsttest (spart einen Testlauf)
List<String> gadgetStaticProblems(String html) {
  final p = <String>[];
  final l = html.toLowerCase();
  if (!l.contains('<body') && !l.contains('<div')) p.add('Die Seite hat keinen sichtbaren Inhalt (kein <body>/<div>).');
  if (RegExp(r'''<script[^>]+src\s*=\s*["']?https?:''', caseSensitive: false).hasMatch(html)) {
    p.add('Externe Skripte (<script src="https://…">) werden blockiert – nutze die Bausteine von Belvin oder schreib den Code selbst.');
  }
  if (RegExp(r'''<link[^>]+href\s*=\s*["']?https?:''', caseSensitive: false).hasMatch(html)) {
    p.add('Externe Stylesheets (<link href="https://…">) werden blockiert – Stile inline schreiben.');
  }
  if (l.contains('localstorage')) p.add('localStorage ist gesperrt – speichere mit Junels.save(daten) und lies mit await Junels.load().');
  if (RegExp(r'(^|[^.\w])fetch\s*\(').hasMatch(html)) p.add('fetch() ist gesperrt – nutze await Junels.fetch(url) für freigegebene Adressen.');
  if (html.length > 200000) p.add('Die Seite ist zu groß (über 200 000 Zeichen).');
  return p;
}

/// Plan säubern: nur die Planzeilen, kein angefangener Code (manche Modelle schreiben gleich weiter)
String cleanGadgetPlan(String plan) {
  var p = plan;
  final cut = RegExp(r'```|<!doctype|<html|<style|<script', caseSensitive: false).firstMatch(p);
  if (cut != null) p = p.substring(0, cut.start);
  final keys = RegExp(r'^\s*\**\s*(TITEL|ZEIGT|AUFBAU|EINGABEN|BAUSTEINE|SPEICHERT|INTERNET)\s*\**\s*:', caseSensitive: false);
  final lines = [for (final l in p.split('\n')) if (keys.hasMatch(l)) l.replaceAll('**', '').trim()];
  return lines.isEmpty ? p.trim() : lines.join('\n');
}

/// Kurze Beschreibung für den Chat aus dem Plan (was das Interactive zeigt und wie man es bedient)
String gadgetPlanSummary(String plan) {
  String? v(String k) => RegExp('^\\s*$k\\s*:\\s*(.+)\$', caseSensitive: false, multiLine: true).firstMatch(plan)?.group(1)?.trim();
  final zeigt = v('ZEIGT'), ein = v('EINGABEN');
  return [if (zeigt != null && zeigt.isNotEmpty) '**Zeigt:** $zeigt', if (ein != null && ein.isNotEmpty) '**Bedienung:** $ein'].join('\n');
}

/// Design-Hinweise (weich: einmal nachbessern, gespeichert wird trotzdem)
List<String> gadgetDesignProblems(String html) {
  final p = <String>[];
  final css = [
    for (final m in RegExp(r'<style[^>]*>([\s\S]*?)</style>', caseSensitive: false).allMatches(html)) m.group(1)!,
    for (final m in RegExp(r'''style\s*=\s*"([^"]*)"''', caseSensitive: false).allMatches(html)) m.group(1)!,
  ].join('\n');
  // Farben außerhalb von var(--x, Ersatz)
  final noVar = css.replaceAll(RegExp(r'var\([^)]*\)'), '');
  final colors = RegExp(r'#[0-9a-fA-F]{3,8}\b|rgba?\([^)]*\)|hsla?\([^)]*\)').allMatches(noVar).map((m) => m.group(0)!.toLowerCase().replaceAll(' ', '')).toSet();
  colors.removeAll(['#fff', '#ffffff', '#000', '#000000', 'rgba(0,0,0,0)']);
  if (colors.length > 3) {
    p.add('Eigene Farbcodes (${colors.take(4).join(', ')} …) – nimm die Farb-Variablen des Design-Kits (var(--acc), var(--card), var(--ink) …), sonst passt es nicht zu hell/dunkel.');
  }
  if (RegExp(r'font-family\s*:', caseSensitive: false).hasMatch(css)) p.add('Eigene Schrift (font-family) – lass die Schrift des Design-Kits.');
  if (RegExp(r'(^|[^.\w])(confirm|alert|prompt)\s*\(').hasMatch(html)) {
    p.add('confirm()/alert()/prompt() gibt es in der App nicht – nimm await Junels.confirm(text) bzw. Junels.toast(text).');
  }
  if (!RegExp(r'''<h1[\s>]|class\s*=\s*["'][^"']*\btop\b''', caseSensitive: false).hasMatch(html)) {
    p.add('Oben fehlt die Kopfzeile – <header class="top"><div><h1>…</h1><div class="sub">…</div></div></header>.');
  }
  return p;
}
