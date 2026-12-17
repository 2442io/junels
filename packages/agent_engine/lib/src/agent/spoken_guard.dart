// Schutz für gesprochene Antworten: kleine Modelle denken im Gespräch gern laut über ihre Anweisungen nach
// („Ich muss mich an die neuen Rollenanweisungen halten …“), lesen Teile des Systemprompts vor oder wiederholen,
// was der Nutzer gerade gesagt hat. Solche Sätze werden vor dem Vorlesen entfernt.

import 'product_tools.dart' show foldText;

final _meta = RegExp(
    r'system ?prompt|system-prompt|systembeschreibung|systemanweisung|systemnachricht|rollenanweisung|'
    r'\b(meine|meinen|meiner) (anweisungen|vorgaben|instruktionen)\b|an (die|meine) (neuen )?(anweisungen|vorgaben) (zu )?halten|'
    r'\bich muss (nun |jetzt |mich )?(die neue rolle|an die (neuen )?(anweisungen|vorgaben|regeln)|mich an die)|neue rolle annehmen|'
    r'die (letzte|vorige) eingabe (war|ist)|\bder (nutzer|benutzer|user|anwender) (will|möchte|moechte|hat|fragt|sagt|meint|bittet|wünscht)|'
    r'gesprächsmodus|gespraechsmodus|\[gespr|ohne markdown|nicht über (meine|deine) anweisungen|'
    r'\bmy instructions\b|\bthe system (message|prompt)\b|\bthe user (wants|asks|said|is asking|has asked)\b|as an ai language model',
    caseSensitive: false);

List<String> _words(String s) => foldText(s).split(' ').where((w) => w.isNotEmpty).toList();

/// Gesprochene Antwort säubern: Sätze über Anweisungen/Systemprompt, wörtliche Teile von [hidden] (Systemprompt,
/// Gesprächs-Hinweis) und die Wiederholung von [userInput] fallen weg. Der Rest bleibt unverändert.
String cleanSpokenAnswer(String answer, {String userInput = '', List<String> hidden = const []}) {
  if (answer.trim().isEmpty) return answer;
  final hid = [for (final h in hidden) if (h.trim().isNotEmpty) ' ${_words(h).join(' ')} '];
  final user = _words(userInput);
  final userSet = user.toSet();
  final userText = ' ${user.join(' ')} ';
  final parts = RegExp(r'[^.!?…\n]+(?:[.!?…]+|\n|$)\s*').allMatches(answer).map((m) => m.group(0)!).toList();
  final out = StringBuffer();
  for (final p in parts) {
    final s = p.trim();
    if (s.isEmpty) {
      out.write(p);
      continue;
    }
    if (s.startsWith('[') || _meta.hasMatch(s)) continue;
    final w = _words(s);
    // wörtlich aus dem Systemprompt / dem Hinweis (8 Wörter am Stück – kürzere Übereinstimmungen sind meist Zufall
    // oder ein gemerkter Fakt, den die Antwort ruhig nennen darf)
    var leaked = false;
    for (var i = 0; i + 8 <= w.length && !leaked; i++) {
      final win = ' ${w.sublist(i, i + 8).join(' ')} ';
      if (hid.any((h) => h.contains(win))) leaked = true;
    }
    if (leaked) continue;
    // die Frage/Aussage des Nutzers nur nachgesprochen
    if (w.length >= 3 && user.length >= 3) {
      final ws = w.toSet();
      final common = ws.intersection(userSet).length;
      final echo = common / ws.union(userSet).length >= 0.7 || (user.length >= 4 && ' ${w.join(' ')} '.contains(userText));
      if (echo) continue;
    }
    out.write(p);
  }
  final r = out.toString().trim();
  // Nie alles wegfiltern: Bestätigungen („Ich erinnere dich morgen, bei Fressnapf anzurufen“) wiederholen
  // naturgemäß die Worte des Nutzers – dann lieber die Antwort ohne Meta-Sätze sprechen als gar nichts
  if (r.isEmpty) {
    final keep = [for (final p in parts) if (!p.trim().startsWith('[') && !_meta.hasMatch(p)) p].join().trim();
    return keep;
  }
  return r;
}
