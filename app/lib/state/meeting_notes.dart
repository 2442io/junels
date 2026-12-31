// Auswertung einer Mitschrift: Zusammenfassung oben, Todos dazu, das Original bleibt darunter zum Nachlesen.
// Reine Logik (Prompts, Lesen der Antwort, Fristen, Text für den Chat) – das Modell ruft der AppController auf.

/// Ein Todo aus der Mitschrift.
class MeetingTodo {
  MeetingTodo({required this.id, required this.text, this.who = '', this.when = '', this.due, this.stamp = '', this.added = false});
  final String id;
  String text;
  String who; // Zuständig, wie im Gespräch genannt
  String when; // Frist im Wortlaut („bis Freitag“)
  DateTime? due; // daraus errechnet oder selbst gewählt
  String stamp; // Zeitmarke im Original („03:12“)
  bool added; // übernommen: steht als Aufgabe im Zeitlauf

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        if (who.isNotEmpty) 'who': who,
        if (when.isNotEmpty) 'when': when,
        if (due != null) 'due': due!.toIso8601String(),
        if (stamp.isNotEmpty) 'at': stamp,
        if (added) 'added': true,
      };

  factory MeetingTodo.fromJson(Map<String, dynamic> j) => MeetingTodo(
        id: '${j['id']}',
        text: '${j['text'] ?? ''}',
        who: '${j['who'] ?? ''}',
        when: '${j['when'] ?? ''}',
        due: DateTime.tryParse('${j['due'] ?? ''}'),
        stamp: '${j['at'] ?? ''}',
        added: j['added'] == true,
      );
}

class MeetingNotes {
  MeetingNotes({this.summary = '', List<MeetingTodo>? todos, List<String>? questions, this.extra = '', this.error = ''})
      : todos = todos ?? [],
        questions = questions ?? [];
  String summary;
  final List<MeetingTodo> todos;
  final List<String> questions; // was im Gespräch offen blieb
  String extra; // Ergänzungen des Nutzers („Sprecher 1 ist Anna“)
  String error;

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'todos': [for (final t in todos) t.toJson()],
        if (questions.isNotEmpty) 'questions': questions,
        if (extra.isNotEmpty) 'extra': extra,
        if (error.isNotEmpty) 'error': error,
      };

  static MeetingNotes fromJson(Map<String, dynamic>? j) => j == null
      ? MeetingNotes()
      : MeetingNotes(
          summary: '${j['summary'] ?? ''}',
          todos: [for (final t in (j['todos'] as List? ?? const [])) if (t is Map) MeetingTodo.fromJson(t.cast())],
          questions: [for (final q in (j['questions'] as List? ?? const [])) '$q'],
          extra: '${j['extra'] ?? ''}',
          error: '${j['error'] ?? ''}',
        );
}

/// Ein Absatz des Originals.
typedef OriginalBlock = ({String stamp, String who, String text});

const _mark = '## Original';

/// Kopfzeile („📝 **Titel** · 12:30 · 900 Wörter“) der Nachricht.
String meetingHead(String text) => text.split('\n').first.trim();

/// Das Original aus der Nachricht – alte Mitschriften haben noch keine Zusammenfassung davor.
String meetingOriginal(String text) {
  final i = text.indexOf('\n$_mark\n');
  if (i >= 0) return text.substring(i + _mark.length + 2).trim();
  final n = text.indexOf('\n');
  return n < 0 ? '' : text.substring(n).trim();
}

List<OriginalBlock> originalBlocks(String original) => [
      for (final p in original.split(RegExp(r'\n{2,}')))
        if (RegExp(r'^\[((?:\d+:)?\d{1,2}:\d{2})\]\s*(?:\*\*(.+?)\*\*:\s*)?([\s\S]*)$').firstMatch(p.trim()) case final m?)
          (stamp: m[1]!, who: m[2] ?? '', text: m[3]!.trim())
        else if (p.trim().isNotEmpty)
          (stamp: '', who: '', text: p.trim()),
    ];

/// Nachricht im Chat: erst die Zusammenfassung, dann Todos, darunter das Original. So liest auch das Modell sie.
String composeMeeting(String head, MeetingNotes n, String original) => [
      head,
      if (n.summary.isNotEmpty) '## Zusammenfassung\n${n.summary}',
      if (n.todos.isNotEmpty)
        '## Todos\n${[for (final t in n.todos) '- ${[t.text, if (t.who.isNotEmpty) t.who, if (t.when.isNotEmpty) t.when else if (t.due != null) _date(t.due!)].join(' · ')}'].join('\n')}',
      '$_mark\n$original',
    ].join('\n\n');

String _date(DateTime d) => '${d.day}.${d.month}.${d.year}';

/// Lange Gespräche in Teile schneiden, immer an Absätzen; ein einzelner Riesen-Absatz an Wortgrenzen.
List<String> meetingChunks(String original, int maxChars) {
  final out = <String>[];
  final b = StringBuffer();
  void flush() {
    if (b.isNotEmpty) out.add(b.toString().trim());
    b.clear();
  }

  for (var p in original.split(RegExp(r'\n{2,}'))) {
    while (p.length > maxChars) {
      flush();
      var cut = p.lastIndexOf(' ', maxChars);
      if (cut < maxChars ~/ 2) cut = maxChars;
      out.add(p.substring(0, cut).trim());
      p = p.substring(cut).trim();
    }
    if (b.length + p.length + 2 > maxChars) flush();
    b.write('$p\n\n');
  }
  flush();
  return out;
}

const _todoRule = 'AUFGABEN:\n'
    '- Was zu tun ist | Wer | Bis wann | Zeitmarke\n'
    '(eine Zeile je Aufgabe. Nur, was im Gespräch wirklich vereinbart, zugesagt oder verlangt wurde. „Was“ ist ein kurzer Satz, der allein verständlich ist. '
    '„Bis wann“ wörtlich wie gesagt, z. B. „bis Freitag“. Unbekanntes bleibt leer. Zeitmarke = die Zahl in eckigen Klammern davor. Keine Aufgaben: „- keine“)';

String _extra(String extra) => extra.trim().isEmpty ? '' : '\n\nAngaben des Nutzers, sie gelten:\n${extra.trim()}';

/// Ein Durchgang über das ganze Gespräch.
String meetingPrompt(String original, {String extra = ''}) =>
    'Hier ist die automatische Mitschrift eines Gesprächs. Werte sie aus, in der Sprache des Gesprächs. Erfinde nichts dazu.\n'
    'Antworte genau in diesem Aufbau, ohne Einleitung:\n\n'
    'ZUSAMMENFASSUNG:\n'
    '(zuerst zwei bis drei Sätze, worum es ging. Danach Stichpunkte mit „- “ zu den wichtigsten Punkten und Entscheidungen, mit Namen und Zahlen)\n\n'
    '$_todoRule\n\n'
    'FRAGEN:\n- (höchstens drei Dinge, die offen blieben, z. B. wer etwas übernimmt; sonst „- keine“)'
    '${_extra(extra)}\n\nMITSCHRIFT:\n$original';

/// Langes Gespräch: Notizen zu einem Teil.
String meetingPartPrompt(String part, int nr, int of, {String extra = ''}) =>
    'Teil $nr von $of einer automatischen Gesprächs-Mitschrift. Mach Notizen, in der Sprache des Gesprächs. Erfinde nichts dazu.\n'
    'Antworte genau so, ohne Einleitung:\n\n'
    'ZUSAMMENFASSUNG:\n- (Stichpunkte: Wichtiges, Entscheidungen, Namen, Zahlen)\n\n$_todoRule'
    '${_extra(extra)}\n\nMITSCHRIFT (Teil $nr):\n$part';

/// Langes Gespräch: aus den Notizen eine Zusammenfassung.
String meetingJoinPrompt(String notes, {String extra = ''}) =>
    'Das sind Notizen zu allen Teilen eines Gesprächs, der Reihe nach. Schreib daraus eine Zusammenfassung in derselben Sprache. Erfinde nichts dazu.\n'
    'Antworte genau so, ohne Einleitung:\n\n'
    'ZUSAMMENFASSUNG:\n(zuerst zwei bis drei Sätze, worum es ging. Danach höchstens zehn Stichpunkte mit „- “ zu den wichtigsten Punkten und Entscheidungen)\n\n'
    'FRAGEN:\n- (höchstens drei Dinge, die offen blieben; sonst „- keine“)'
    '${_extra(extra)}\n\nNOTIZEN:\n$notes';

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
final _nothing = RegExp(r'^(keine?|none|nichts|n/?a|leer|unbekannt|unklar|offen|-+|–|—)?[.\s]*$', caseSensitive: false);

/// Liest die Antwort des Modells. [stamps]: Zeitmarken, die es im Original gibt – andere hat das Modell erfunden.
MeetingNotes parseMeeting(String out, {required DateTime recorded, Set<String> stamps = const {}, String Function()? newId}) {
  final parts = <String, StringBuffer>{};
  var at = 'Z';
  for (final line in out.split('\n')) {
    final h = RegExp(r'^[\s#*]*(ZUSAMMENFASSUNG|SUMMARY|AUFGABEN|TODOS?|TASKS|FRAGEN|OFFENE FRAGEN|QUESTIONS)\s*\**\s*(?::\s*\**\s*(.*))?$', caseSensitive: false).firstMatch(line);
    if (h != null) {
      final w = h[1]!.toUpperCase();
      at = w.startsWith('Z') || w.startsWith('S') ? 'Z' : (w.contains('FRAGEN') || w.startsWith('Q') ? 'F' : 'A');
      (parts[at] ??= StringBuffer()).writeln(h[2] ?? '');
      continue;
    }
    (parts[at] ??= StringBuffer()).writeln(line);
  }
  Iterable<String> items(String k) => (parts[k]?.toString() ?? '')
      .split('\n')
      .where((l) => RegExp(r'^\s*([-*•]|\d+[.)])\s+').hasMatch(l))
      .map((l) => l.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s+(\[[ x]?\]\s*)?'), '').trim());
  final todos = <MeetingTodo>[];
  var n = 0;
  for (final l in items('A')) {
    final f = [for (final x in l.split('|')) x.replaceAll('**', '').trim()];
    String cell(int i) => i < f.length && !_nothing.hasMatch(f[i]) ? f[i] : '';
    final text = cell(0);
    if (text.length < 3 || RegExp(r'^keine (aufgabe|weitere)', caseSensitive: false).hasMatch(text) || _norm(text) == 'was zu tun ist') continue;
    if (todos.any((t) => _norm(t.text) == _norm(text))) continue;
    final stamp = RegExp(r'(?:\d+:)?\d{1,2}:\d{2}').firstMatch(cell(3))?[0] ?? '';
    todos.add(MeetingTodo(
      id: newId?.call() ?? '${recorded.microsecondsSinceEpoch}-${n++}',
      text: text,
      who: cell(1),
      when: cell(2),
      due: spokenDue(cell(2), recorded),
      stamp: stamps.contains(stamp) ? stamp : '',
    ));
  }
  return MeetingNotes(
    summary: (parts['Z']?.toString() ?? '').trim(),
    todos: todos,
    questions: [for (final q in items('F')) if (!_nothing.hasMatch(q) && !RegExp(r'^keine\b', caseSensitive: false).hasMatch(q)) q].take(3).toList(),
  );
}

/// Neu ausgewertet: Übernommene und selbst angelegte Todos bleiben, neue Vorschläge kommen dazu.
List<MeetingTodo> mergeTodos(List<MeetingTodo> kept, List<MeetingTodo> found) {
  final keep = [for (final t in kept) if (t.added || t.id.startsWith('own-')) t];
  return [...keep, for (final t in found) if (!keep.any((k) => _norm(k.text) == _norm(t.text))) t];
}

/// Frist aus dem Wortlaut, gerechnet ab dem Gespräch: „bis Freitag“, „morgen um 14 Uhr“, „nächste Woche“, „15. Jänner“ …
/// Ohne Uhrzeit gilt 9:00. Unbestimmtes („bald“) bleibt ohne Datum.
DateTime? spokenDue(String raw, DateTime from) {
  final t = raw.toLowerCase().trim();
  if (t.isEmpty) return null;
  final clock = RegExp(r'\b(\d{1,2})[:.](\d{2})\s*(?:uhr)?(?![.\d])').firstMatch(t.replaceAll(RegExp(r'\d{4}-\d{2}-\d{2}|\d{1,2}\.\s?\d{1,2}\.(\d{2,4})?'), ' ')) ??
      RegExp(r'\b(\d{1,2})()\s*uhr\b').firstMatch(t);
  final h = int.tryParse(clock?[1] ?? '') ?? 9, m = int.tryParse(clock?[2] ?? '') ?? 0;
  DateTime? on(int y, int mo, int d) => mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || m > 59 ? null : DateTime(y, mo, d, h, m);
  DateTime? plus(int days) => on(from.year, from.month, 1) == null ? null : DateTime(from.year, from.month, from.day + days, h, m);
  if (RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(t) case final x?) return on(int.parse(x[1]!), int.parse(x[2]!), int.parse(x[3]!));
  DateTime? yearly(int mo, int d, String? year) {
    var y = year == null ? from.year : int.parse(year);
    if (y < 100) y += 2000;
    final r = on(y, mo, d);
    return year == null && r != null && r.isBefore(DateTime(from.year, from.month, from.day)) ? on(y + 1, mo, d) : r;
  }

  if (RegExp(r'\b(\d{1,2})\.\s?(\d{1,2})\.(\d{4}|\d{2}\b)?').firstMatch(t) case final x?) return yearly(int.parse(x[2]!), int.parse(x[1]!), x[3]);
  const months = ['jän|jan', 'feb', 'mär|mar', 'apr', 'mai|may', 'jun', 'jul', 'aug', 'sep', 'okt|oct', 'nov', 'dez|dec'];
  for (final (i, name) in months.indexed) {
    if (RegExp('\\b(\\d{1,2})\\.?\\s+(?:$name)[a-zä]*(?:\\s+(\\d{4}))?').firstMatch(t) case final x?) return yearly(i + 1, int.parse(x[1]!), x[2]);
  }
  if (RegExp(r'übermorgen|day after tomorrow').hasMatch(t)) return plus(2);
  const days = ['montag|monday', 'dienstag|tuesday', 'mittwoch|wednesday', 'donnerstag|thursday', 'freitag|friday', 'samstag|sonnabend|saturday', 'sonntag|sunday'];
  for (final (i, name) in days.indexed) {
    if (!RegExp('\\b(?:$name)').hasMatch(t)) continue;
    var d = (i + 1 - from.weekday) % 7;
    if (d == 0) d = 7;
    // „Freitag nächster Woche“: in der Kalenderwoche danach
    if (RegExp(r'(nächste[rn]?|kommende[rn]?) woche|next week').hasMatch(t)) d = 7 - from.weekday + i + 1;
    return plus(d);
  }
  if (RegExp(r'\b(heute|today|tonight)\b').hasMatch(t)) return plus(0);
  if (RegExp(r'\b(morgen|tomorrow)\b').hasMatch(t)) return plus(1);
  const words = {'einem': 1, 'einer': 1, 'ein': 1, 'eine': 1, 'zwei': 2, 'drei': 3, 'vier': 4, 'fünf': 5, 'sechs': 6, 'one': 1, 'two': 2, 'three': 3};
  if (RegExp(r'\bin(?:nerhalb von)?\s+(\d+|[a-zäöüß]+)\s+(tag|woche|monat|day|week|month)').firstMatch(t) case final x?) {
    final n = int.tryParse(x[1]!) ?? words[x[1]];
    if (n == null) return null;
    return switch (x[2]!) { 'tag' || 'day' => plus(n), 'woche' || 'week' => plus(7 * n), _ => DateTime(from.year, from.month + n, from.day, h, m) };
  }
  if (RegExp(r'ende (der|dieser) woche|wochenende|end of the week').hasMatch(t)) return plus((5 - from.weekday) % 7);
  if (RegExp(r'(nächste|kommende)[rn]? woche|next week').hasMatch(t)) return plus(8 - from.weekday);
  if (RegExp(r'ende (des|dieses) monats|monatsende|end of the month').hasMatch(t)) return DateTime(from.year, from.month + 1, 0, h, m);
  return null;
}
