// Gadget-Bauer: aus einem Satz ein Gadget mit eigener Oberfläche – Plan, Seite schreiben, unsichtbar testen, selbst
// nachbessern (bis zu 3×). Ändern im Gespräch ersetzt nur die betroffenen Stellen; eine kaputte neue Fassung wird nie
// gespeichert, die alte bleibt. Hier stehen nur Texte und reine Logik (testbar), der Ablauf steht im AppController.

import 'mini_apps.dart' show looksLikeApp;

/// Name des „Skills“ an Antworten des Gadget-Bauers (daran erkennt Junels Folge-Änderungen im selben Chat)
const gadgetBuilderName = 'Gadget-Bauer';

/// Höchstzahl der Nachbesserungen nach einem fehlgeschlagenen Selbsttest
const gadgetMaxFixes = 3;

/// Soll ein Gadget mit eigener Oberfläche gebaut werden? Einfache Tracker/Listen übernimmt weiter das Werkzeug mini_app
/// (Felder statt Code – klappt auch mit kleinen Modellen), außer es kommen Sonderwünsche wie Karte oder Datei dazu.
bool wantsGadgetBuild(String s) {
  final t = s.toLowerCase();
  if (t.contains('prompt')) return false; // „schreib mir einen Prompt für ein Gadget“ – Text, kein Bau
  final verb = RegExp(r'\b(bau|baue|erstell|erstelle|mach|programmier|entwickle|entwirf)\w*\b').hasMatch(t);
  final noun = RegExp(r'gadget|mini-?app|\bwerkzeug\b|\btool\b|kleine app|eigene app|web-?app|tracker|rechner|kalkulator|dashboard').hasMatch(t);
  if (!verb || !noun) return false;
  final simple = RegExp(r'tracker|protokoll|tagebuch|haushaltsbuch|zähler|einkaufsliste|\bliste\b|\blog\b').hasMatch(t);
  if (!simple) return true;
  return looksLikeApp(t.replaceAll(RegExp(r'tracker|\bliste\b|mini-?app|gadget|werkzeug|tool'), ''));
}

/// „Ändere das Gadget „Touren-Karte“: Linie blau“ → (Name, Änderung)
(String, String)? gadgetChangeByName(String s) {
  final m = RegExp(r'^\s*(?:ändere?|änder|pass)\w*\s+(?:das\s+|mein\s+)?(?:gadget|mini-?app)\s+[„"“]?([^“”":]{2,60})[“”"]?\s*[:,–-]\s*(.+)$',
          caseSensitive: false, dotAll: true)
      .firstMatch(s);
  if (m == null) return null;
  return (m.group(1)!.trim(), m.group(2)!.trim());
}

/// Ist die Nachricht im Chat eines gerade gebauten Gadgets ein Änderungswunsch (keine Frage, kein neues Thema)?
bool looksLikeGadgetChange(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > 600 || t.endsWith('?')) return false;
  if (RegExp(r'^(danke|super|passt|ok|okay|perfekt|cool|toll|gut)\b[\s!.]*$', caseSensitive: false).hasMatch(t)) return false;
  return RegExp(
          r'\b(mach|mache|ändere?|zeig|zeige|füg|füge|nimm|setz|setze|entfern|lösch|verschieb|größer|kleiner|farbe|blau|rot|grün|gelb|'
          r'schwarz|weiß|dunkel|hell|statt|ohne|auch|zusätzlich|button|knopf|feld|spalte|diagramm|karte|liste|sortier|filter|anzeige|text|titel)\b',
          caseSensitive: false)
      .hasMatch(t);
}

/// Was Gadget-Seiten können – für alle Prompts des Bauers gleich
const gadgetRules = '''
Ein Gadget ist EINE vollständige HTML-Seite (<!doctype html> … </html>) in einer abgeschotteten WebView der App Junels.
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
  • Fertige Stile: Klassen card, row, stats (mit div.stat > b + span), muted; button (Klasse ghost = zweitrangig), input, select, textarea sind schon gestaltet, hell/dunkel automatisch. Eigene Stile nur, wenn nötig.
- Deutsch, mobil zuerst (schmal, große Tippflächen), alles funktioniert auch ohne Internet. Fehler freundlich auf der Seite anzeigen statt abzustürzen; Code in try/catch, wo Daten von außen kommen.
- Beim Öffnen sofort etwas Sinnvolles zeigen (Überschrift, Erklärung in einem Satz, Eingabe bzw. Knopf).''';

/// Schritt 1: kurzer Plan
String gadgetPlanPrompt(String request) => '''Du planst ein Gadget für die App Junels.
$gadgetRules

WUNSCH: $request

Plane kurz, höchstens 8 Zeilen, genau in diesem Format:
TITEL: (2–4 Wörter)
ZEIGT: …
EINGABEN: …
BAUSTEINE: (welche von pickFile, open, map, chart, table, fetch, load/save)
SPEICHERT: …
INTERNET: (Hosts, nur wenn nötig – die Karte braucht tile.openstreetmap.org – sonst „keins“)''';

/// Schritt 2: Seite schreiben
String gadgetWritePrompt(String request, String plan) => '''Du schreibst ein Gadget für die App Junels.
$gadgetRules

WUNSCH: $request

PLAN:
$plan

Antworte NUR mit der vollständigen Seite in einem Block ```html … ```. Danach genau eine Zeile „INTERNET: host1, host2“ oder „INTERNET: keins“.''';

/// Schritt 3: nach fehlgeschlagenem Selbsttest nachbessern
String gadgetFixPrompt(String request, String html, List<String> errors) => '''Du hast ein Gadget für die App Junels geschrieben. Der Selbsttest hat Fehler gefunden.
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
String gadgetChangePrompt(String title, String html, String change) => '''Ändere das Gadget „$title“ der App Junels.
$gadgetRules

ÄNDERUNG: $change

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
  final f = fallback.replaceAll(RegExp(r'^\s*(bau|baue|erstell|erstelle|mach)\w*\s+(mir\s+)?(ein(e|en)?\s+)?(gadget|mini-?app|tool|werkzeug)\s*(für|zum|zur|das|,|:)?\s*', caseSensitive: false), '').trim();
  final w = f.split(RegExp(r'\s+')).take(4).join(' ');
  return w.isEmpty ? 'Gadget' : '${w[0].toUpperCase()}${w.substring(1)}';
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
    p.add('Externe Skripte (<script src="https://…">) werden blockiert – nutze die Bausteine von Junels oder schreib den Code selbst.');
  }
  if (RegExp(r'''<link[^>]+href\s*=\s*["']?https?:''', caseSensitive: false).hasMatch(html)) {
    p.add('Externe Stylesheets (<link href="https://…">) werden blockiert – Stile inline schreiben.');
  }
  if (l.contains('localstorage')) p.add('localStorage ist gesperrt – speichere mit Junels.save(daten) und lies mit await Junels.load().');
  if (RegExp(r'(^|[^.\w])fetch\s*\(').hasMatch(html)) p.add('fetch() ist gesperrt – nutze await Junels.fetch(url) für freigegebene Adressen.');
  if (html.length > 200000) p.add('Die Seite ist zu groß (über 200 000 Zeichen).');
  return p;
}
