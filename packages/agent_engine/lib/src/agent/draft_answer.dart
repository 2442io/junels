// Nachrichten als Entwurf (WhatsApp, E-Mail): Die Nachricht steht auf der Karte. In der Antwort haben weder ihr Text
// noch Ankündigungen („Ich werde WhatsApp öffnen …“) oder Zwischenschritte („Ich habe die Wetterdaten abgerufen“) etwas verloren.

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();

final _process = RegExp(
    r'\bich (habe|hab)\b[^.!?\n]*\b(abgerufen|abgefragt|nachgesehen|nachgeschaut|geholt|vorbereitet|erstellt|verfasst|formuliert|geöffnet|gefunden)\b|'
    r'\bich (bereite|öffne|erstelle|verfasse|formuliere|rufe|nutze|verwende|werde)\b|'
    r"\bi('ll| will| have|'ve| am)\b[^.!?\n]*\b(open|prepare|prepared|preparing|fetched|retrieved|draft|drafted|write|created)\b|"
    r'mit (dem )?folgende[nm] text|wie in der anleitung',
    caseSensitive: false);

/// Kurzer Satz zur Karte.
String draftNote(String who, {bool mail = false, bool english = false}) {
  final to = who.trim();
  if (english) return '${mail ? 'The email' : 'The message'}${to.isEmpty ? '' : ' to $to'} is ready. Have a look before it goes out.';
  return '${mail ? 'Die E-Mail' : 'Die Nachricht'}${to.isEmpty ? '' : ' an $to'} ist fertig. Schau kurz drüber, bevor sie hinausgeht.';
}

/// [answer] ohne den Text der Nachricht [body] und ohne Ankündigungen. Bleibt nichts übrig, steht dort ein kurzer Satz.
String tidyDraftAnswer(String answer, {required String body, String who = '', bool mail = false}) {
  final b = _plain(body);
  final english = RegExp(r"\b(the|your|i'll|is ready|message to)\b", caseSensitive: false).hasMatch(answer) && !RegExp(r'\b(ich|die|der|das|ist)\b', caseSensitive: false).hasMatch(answer);
  final keep = <String>[];
  for (final p in answer.split(RegExp(r'\n+'))) {
    final t = _plain(p);
    if (t.isEmpty) continue;
    if (b.length >= 12 && (t.contains(b.length > 40 ? b.substring(0, 40) : b) || t.length >= 12 && b.contains(t))) continue;
    if (_process.hasMatch(p)) continue;
    // Überschrift über dem gestrichenen Text („Nachricht:“)
    if (p.trim().replaceAll(RegExp(r'[*_#]'), '').endsWith(':') && t.length < 60) continue;
    keep.add(p.trim());
  }
  return keep.isEmpty ? draftNote(who, mail: mail, english: english) : keep.join('\n\n');
}

/// Nachricht und Empfänger aus einer Antwort, die sie nur beschreibt (längster Text in Anführungszeichen).
({String text, String to})? draftFromAnswer(String answer) {
  String best = '';
  for (final m in RegExp(r'„([^“”"]{15,})[“”"]|“([^”"]{15,})”|"([^"]{15,})"|«([^»]{15,})»').allMatches(answer)) {
    final t = (m[1] ?? m[2] ?? m[3] ?? m[4] ?? '').trim();
    if (t.length > best.length) best = t;
  }
  if (best.isEmpty) return null;
  final rest = answer.replaceAll(best, ' ');
  final to = RegExp(r'(?:[Nn]achricht|WhatsApp|E-?Mail|Mail|[Mm]essage)[\wäöüß-]*\s+(?:für|an|to|for)\s+([A-ZÄÖÜ][\wäöüß-]+)').firstMatch(rest)?[1] ?? '';
  return (text: best, to: const {'Dich', 'Sie', 'Dein', 'Deine', 'Ihre', 'Den', 'Die', 'Der'}.contains(to) ? '' : to);
}
