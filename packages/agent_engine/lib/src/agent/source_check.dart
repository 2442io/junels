// Quellen prüfen, bevor sie genannt werden: Ein Modell nennt gern Links und „Quelle: …“, die es nie gesehen hat
// (z. B. „brz.bund.de“). Eine Quelle bleibt nur stehen, wenn sie in diesem Auftrag wirklich vorkam – in Such- und
// Seitenergebnissen, im Wissen, in deiner Nachricht oder in den Dokumenten. Alles andere wird entfernt.

final _url = RegExp(r'''https?://[^\s<>"')\]]+''', caseSensitive: false);
final _mdLink = RegExp(r'\[([^\]]+)\]\((https?://[^)\s]+)\)', caseSensitive: false);
final _bareDomain = RegExp(r'(?<![@\w./-])((?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:at|de|ch|com|org|net|io|gov|gv\.at|bund\.de|eu|info|edu|uk|fr|it)(?:/[^\s)]*)?)(?![\w-])',
    caseSensitive: false);
final _sourceLine = RegExp(r'^\s*[-*•]?\s*\(?(quellen?|sources?|siehe|mehr unter|laut)\b', caseSensitive: false);

String _host(String u) {
  var h = u.toLowerCase().replaceFirst(RegExp(r'^https?://'), '');
  h = h.split(RegExp(r'[/?#:]')).first;
  return h.replaceFirst(RegExp(r'^www\.'), '');
}

/// Ist [host] in [evidence] belegt? (gleiche Domain oder deren Hauptdomain, z. B. „bmf.gv.at“ für „www.bmf.gv.at/x“)
bool _known(String host, String evidence) {
  if (host.isEmpty) return true;
  if (evidence.contains(host)) return true;
  final parts = host.split('.');
  return parts.length > 2 && evidence.contains(parts.sublist(parts.length - 3).join('.')) && parts.last.length == 2 && parts[parts.length - 2].length <= 3;
}

/// Entfernt Quellen/Links aus [answer], die nicht in [evidence] vorkommen (Werkzeug-Ergebnisse, Wissen, Nutzer-Text).
/// Gibt den bereinigten Text und die entfernten Domains zurück.
({String text, List<String> removed}) stripUnverifiedSources(String answer, String evidence) {
  if (answer.isEmpty) return (text: answer, removed: const <String>[]);
  final ev = evidence.toLowerCase();
  final removed = <String>{};
  var t = answer.replaceAllMapped(_mdLink, (m) {
    final h = _host(m.group(2)!);
    if (_known(h, ev)) return m.group(0)!;
    removed.add(h);
    return m.group(1)!;
  });
  t = t.replaceAllMapped(_url, (m) {
    final h = _host(m.group(0)!);
    if (_known(h, ev)) return m.group(0)!;
    removed.add(h);
    return '';
  });
  // Domains ohne http nur in Quellen-Angaben („Quelle: brz.bund.de“, „(siehe orf.at)“) prüfen
  final lines = t.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (!RegExp(r'quelle|source|siehe|laut|website|webseite', caseSensitive: false).hasMatch(l)) continue;
    lines[i] = l.replaceAllMapped(_bareDomain, (m) {
      final h = _host(m.group(1)!);
      if (_known(h, ev)) return m.group(0)!;
      removed.add(h);
      return '';
    });
  }
  t = lines.join('\n');
  if (removed.isEmpty) return (text: answer, removed: const <String>[]);
  // Reste aufräumen: „Quelle: offizielle Website des … ()“ → Satz ohne erfundene Quelle
  t = t
      .replaceAll(RegExp(r'\(\s*\)'), '')
      .replaceAllMapped(RegExp(r'[ \t]+([.,;:!?])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  final out = <String>[];
  for (final l in t.split('\n')) {
    // Quellen-Zeile, in der nur noch die Ankündigung steht → weg
    if (_sourceLine.hasMatch(l) && l.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 40 &&
        !RegExp(r'https?://', caseSensitive: false).hasMatch(l)) {
      continue;
    }
    out.add(l);
  }
  // Satz „Quelle: offizielle Website des Bundesrechenzentrums.“ ohne Link mitten im Text
  t = out.join('\n').replaceAll(RegExp(r'\s*(Quelle|Source)n?:\s*[^.\n]{0,80}\.(?=\s|$)', caseSensitive: false), '').trim();
  return (text: t, removed: removed.toList());
}
