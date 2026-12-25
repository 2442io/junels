// Nächste Schritte unter einer Antwort: Was kann Belvin davon selbst übernehmen?
// Listet eine Antwort Aufgaben für dich auf („Was du noch tun musst“, „Nächste Schritte“), werden daraus
// Angebote „Übernimm: …“ – Belvin erledigt sie mit seinen Werkzeugen, statt sie dir zurückzugeben.

/// Eine Aufgabe aus der Antwort: kurzer Titel für den Knopf und der ganze Punkt für den Auftrag.
class OffloadItem {
  const OffloadItem(this.title, this.detail);
  final String title;
  final String detail;
}

final _heading = RegExp(
    r'(nächste[n]? schritte|was du (selbst |jetzt |noch )*(tun|machen|erledigen)|deine (nächsten )?(aufgaben|schritte)|to-?do|empfehlung|vorgehen|next steps|what you (still )?need to do|action items)',
    caseSensitive: false);
final _item = RegExp(r'^\s*(?:\d+[.)]|[-*•])\s+(.+)$');

/// Tätigkeiten, die ein Agent mit Websuche, Rechnen und Entwürfen selbst erledigen kann.
final _agentVerb = RegExp(
    r'^(recherchier|such|prüf|vergleich|definier|identifizier|ermittl|sammel|erstell|entwirf|entwerf|schreib|berechn|rechne|analysier|finde|informier|liste|plane|kläre ab|bewerte|research|compare|check|find|list|draft|write|calculate|analy[sz]e|identify|define|create)',
    caseSensitive: false);

String _clean(String s) => s.replaceAll(RegExp(r'\*\*|__|`'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Aufgaben aus der Antwort, die Belvin übernehmen könnte (höchstens [max]).
List<OffloadItem> offloadItems(String text, {int max = 2}) {
  final lines = text.split('\n');
  final out = <OffloadItem>[];
  OffloadItem? parse(String raw) {
    final bold = RegExp(r'^\*\*(.+?)\*\*[:.]?\s*(.*)$').firstMatch(raw.trim());
    String title;
    String rest;
    if (bold != null) {
      title = _clean(bold.group(1)!).replaceAll(RegExp(r'[:.]$'), '');
      rest = _clean(bold.group(2)!);
    } else {
      final t = _clean(raw);
      final cut = t.indexOf(RegExp(r'[:.]'));
      title = cut > 8 && cut < 70 ? t.substring(0, cut) : t;
      rest = cut > 8 && cut < 70 ? t.substring(cut + 1).trim() : '';
    }
    if (title.length < 4) return null;
    if (title.length > 60) title = '${title.substring(0, 57).trimRight()}…';
    return OffloadItem(title, rest.isEmpty ? title : '$title: $rest');
  }

  // 1) Punkte unter einer Überschrift wie „Was du selbst noch tun musst“ / „Nächste Schritte“
  for (var i = 0; i < lines.length && out.length < max; i++) {
    final l = lines[i];
    if (_item.hasMatch(l) || !_heading.hasMatch(l)) continue;
    for (var j = i + 1; j < lines.length && out.length < max; j++) {
      final m = _item.firstMatch(lines[j]);
      if (m == null) {
        if (lines[j].trim().isEmpty) continue;
        if (j > i + 1) break; // Ende der Liste
        continue;
      }
      final it = parse(m.group(1)!);
      if (it != null) out.add(it);
    }
  }
  if (out.isNotEmpty) return out;
  // 2) Sonst: Listenpunkte, die mit einer Tätigkeit beginnen, die Belvin selbst kann
  for (final l in lines) {
    if (out.length >= max) break;
    final m = _item.firstMatch(l);
    if (m == null) continue;
    final it = parse(m.group(1)!);
    if (it == null) continue;
    final verbAt = _clean(m.group(1)!).replaceFirst(RegExp(r'^[^:]{0,40}:\s*'), '');
    if (_agentVerb.hasMatch(verbAt) || _agentVerb.hasMatch(it.title)) out.add(it);
  }
  return out;
}

/// Auftrag, wenn du auf „Übernimm: …“ tippst.
String offloadPrompt(OffloadItem it, {bool english = false}) => english
    ? 'Take this over yourself: "${it.detail}". Use your tools (web search, comparing, calculating, drafting) and give me '
        'the finished result – not a to-do for me. Only ask if you need something only I know.'
    : 'Übernimm das bitte selbst: „${it.detail}“. Nutze deine Werkzeuge (Websuche, Vergleichen, Rechnen, Entwürfe) und '
        'liefere mir das fertige Ergebnis – keine Aufgabe für mich. Frag nur nach, wenn du etwas brauchst, das nur ich weiß.';
