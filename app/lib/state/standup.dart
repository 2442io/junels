// Standup eines Teams: Ziel, Thema für heute, Berichte der Mitglieder, was entschieden und aufgetragen wurde.
// Reine Logik ohne Ton und ohne Modell – in Tests geprüft.

import '../l10n.dart' show isEnglish;
/// Was jeder im Standup beantwortet (Reihenfolge fest, einzeln abschaltbar)
const goalQuestions = ['Was ist seit dem letzten Mal neu?', 'Was kommt als Nächstes?', 'Was steht im Weg?', 'Was brauchst du von mir?'];

/// Ziel eines Teams: einmal festgelegt, gilt für jedes Standup.
class TeamGoal {
  TeamGoal({this.what = '', this.done = '', this.until, List<bool>? ask}) : ask = ask ?? [true, true, true, true];

  /// Was das Team erreichen soll, und woran man merkt, dass es geschafft ist
  String what, done;
  DateTime? until;
  List<bool> ask;

  bool get isSet => what.trim().isNotEmpty;
  List<String> get questions => [for (var i = 0; i < goalQuestions.length; i++) if (ask[i]) goalQuestions[i]];

  TeamGoal copy() => TeamGoal(what: what, done: done, until: until, ask: [...ask]);

  Map<String, Object> toJson() => {
        'w': what.trim(),
        if (done.trim().isNotEmpty) 'd': done.trim(),
        if (until != null) 'u': until!.toIso8601String().substring(0, 10),
        if (ask.contains(false)) 'q': ask,
      };

  factory TeamGoal.fromJson(Object? j) {
    if (j is! Map) return TeamGoal();
    final q = j['q'];
    return TeamGoal(
      what: '${j['w'] ?? ''}',
      done: '${j['d'] ?? ''}',
      until: DateTime.tryParse('${j['u'] ?? ''}'),
      ask: q is List && q.length == goalQuestions.length ? [for (final x in q) x != false] : null,
    );
  }

  /// Für die Mitglieder
  String get brief => !isSet
      ? ''
      : ['ZIEL DES TEAMS: ${what.trim()}', if (done.trim().isNotEmpty) 'GESCHAFFT, WENN: ${done.trim()}', if (until != null) 'BIS: ${until!.day}.${until!.month}.${until!.year}'].join('\n');
}

/// Bericht eines Mitglieds: was es sagt, was dazu zu sehen ist, und was es von dir braucht.
class StandupReport {
  StandupReport({this.say = '', this.done = const [], this.today = const [], this.question = '', this.options = const [], this.need = ''});
  final String say, question, need;
  final List<String> done, today, options;

  Map<String, Object> toJson() => {
        's': say,
        if (done.isNotEmpty) 'd': done,
        if (today.isNotEmpty) 't': today,
        if (question.isNotEmpty) 'q': question,
        if (options.isNotEmpty) 'o': options,
        if (need.isNotEmpty) 'n': need,
      };

  factory StandupReport.fromJson(Object? j) {
    if (j is! Map) return StandupReport();
    List<String> l(Object? x) => [for (final e in (x as List? ?? const [])) '$e'];
    return StandupReport(say: '${j['s'] ?? ''}', done: l(j['d']), today: l(j['t']), question: '${j['q'] ?? ''}', options: l(j['o']), need: '${j['n'] ?? ''}');
  }

  /// Zum Lesen und für die Leitung
  String get text => [
        say,
        for (final d in done) '- ${isEnglish ? 'Done' : 'Erledigt'}: $d',
        for (final t in today) '- ${isEnglish ? 'Next' : 'Als Nächstes'}: $t',
        if (question.isNotEmpty) '- ${isEnglish ? 'Question' : 'Frage'}: $question${options.isEmpty ? '' : ' (${options.join(' / ')})'}',
        if (need.isNotEmpty) '- ${isEnglish ? 'Needs from you' : 'Braucht von dir'}: $need',
      ].join('\n').trim();
}

/// Eine Zeile der Mitschrift. [who] = Kennung des Agents, 'du' oder 'lead'; [mark] = was daraus wurde („Auftrag an Anna“).
class StandupLine {
  StandupLine(this.who, this.text, {this.mark = ''});
  final String who;
  String text, mark;
  Map<String, Object> toJson() => {'w': who, 't': text, if (mark.isNotEmpty) 'm': mark};
  factory StandupLine.fromJson(Map j) => StandupLine('${j['w'] ?? ''}', '${j['t'] ?? ''}', mark: '${j['m'] ?? ''}');
}

/// Auftrag für ein Mitglied oder Todo für dich. [on] = nehmen wir mit.
class StandupItem {
  StandupItem(this.text, {this.who = '', this.on = true, this.started = false});
  String text;

  /// Kennung des Agents, der es übernimmt (Auftrag) bzw. braucht (Todo)
  final String who;
  bool on, started;
  Map<String, Object> toJson() => {'t': text, if (who.isNotEmpty) 'w': who, if (!on) 'x': true, if (started) 's': true};
  factory StandupItem.fromJson(Map j) => StandupItem('${j['t'] ?? ''}', who: '${j['w'] ?? ''}', on: j['x'] != true, started: j['s'] == true);
}

/// Ein Standup: hängt am Lauf des Teams und wird mit ihm gespeichert und abgeglichen.
class Standup {
  Standup({this.topic = '', this.goal = '', this.voice = false});

  /// Thema nur für dieses Mal; leer = Stand zum Ziel
  String topic;

  /// Ziel zum Zeitpunkt des Standups
  String goal;

  /// Mit Stimme geführt (sonst still als Bericht)
  bool voice;
  bool seen = false;

  /// Dauer des Gesprächs
  int ms = 0;
  final Map<String, StandupReport> reports = {};

  /// Was die Leitung am Ende sagt
  String stand = '';
  final List<StandupLine> talk = [];
  final List<(String question, String answer, String who)> decided = [];
  final List<StandupItem> orders = [], todos = [];

  /// Wer etwas von dir braucht
  List<String> get waiting => [for (final r in reports.entries) if (r.value.question.isNotEmpty && !decided.any((d) => d.$1 == r.value.question) || r.value.need.isNotEmpty) r.key];

  /// Lesbar auch ohne Gespräch: die Berichte der Reihe nach
  List<StandupLine> get lines => talk.isNotEmpty
      ? talk
      : [
          for (final r in reports.entries)
            StandupLine(r.key, [r.value.say, if (r.value.question.isNotEmpty) r.value.question, if (r.value.need.isNotEmpty && !r.value.say.contains(r.value.need)) '${isEnglish ? 'I need from you' : 'Von dir brauche ich'}: ${r.value.need}'].join('\n')),
          if (stand.isNotEmpty) StandupLine('lead', stand),
        ];

  Map<String, Object> toJson() => {
        if (topic.isNotEmpty) 'topic': topic,
        if (goal.isNotEmpty) 'goal': goal,
        if (voice) 'voice': true,
        if (seen) 'seen': true,
        if (ms > 0) 'ms': ms,
        'rep': {for (final r in reports.entries) r.key: r.value.toJson()},
        if (stand.isNotEmpty) 'stand': stand,
        if (talk.isNotEmpty) 'talk': [for (final l in talk) l.toJson()],
        if (decided.isNotEmpty) 'dec': [for (final d in decided) [d.$1, d.$2, d.$3]],
        if (orders.isNotEmpty) 'ord': [for (final o in orders) o.toJson()],
        if (todos.isNotEmpty) 'todo': [for (final o in todos) o.toJson()],
      };

  static Standup? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = Standup(topic: '${j['topic'] ?? ''}', goal: '${j['goal'] ?? ''}', voice: j['voice'] == true)
      ..seen = j['seen'] == true
      ..ms = (j['ms'] as num?)?.toInt() ?? 0
      ..stand = '${j['stand'] ?? ''}';
    for (final e in (j['rep'] as Map? ?? const {}).entries) {
      s.reports['${e.key}'] = StandupReport.fromJson(e.value);
    }
    s.talk.addAll([for (final l in (j['talk'] as List? ?? const [])) if (l is Map) StandupLine.fromJson(l)]);
    s.decided.addAll([for (final d in (j['dec'] as List? ?? const [])) if (d is List && d.length > 2) ('${d[0]}', '${d[1]}', '${d[2]}')]);
    s.orders.addAll([for (final o in (j['ord'] as List? ?? const [])) if (o is Map) StandupItem.fromJson(o)]);
    s.todos.addAll([for (final o in (j['todo'] as List? ?? const [])) if (o is Map) StandupItem.fromJson(o)]);
    return s;
  }

  /// Was vom letzten Mal offen ist – Thema „Offenes vom letzten Mal“
  List<String> get open => [
        for (final o in orders) if (!o.started) o.text,
        for (final t in todos) t.text,
        for (final r in reports.values) if (r.question.isNotEmpty && !decided.any((d) => d.$1 == r.question)) r.question,
      ];
}

// ------------------------------------------------------------------- Aufträge ans Modell

String _plain(String s) => s.replaceAll(RegExp(r'[*_`#>]+'), '').replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Was ein Mitglied fürs Standup vorbereitet. [before] = was seit dem letzten Mal war (Aufträge, Beiträge, Offenes).
String standupTask(TeamGoal goal, {String topic = '', String before = '', String role = ''}) => [
      'Ihr habt gleich Standup. Bereite deinen kurzen Bericht vor.',
      if (goal.isSet) goal.brief,
      if (topic.trim().isNotEmpty) 'THEMA HEUTE: ${topic.trim()}',
      '',
      before.trim().isEmpty ? 'BISHER: Es gab für dieses Team noch keine Aufträge.' : 'BISHER (nur das ist wirklich geschehen):\n${before.trim()}',
      '',
      'Sag nur, was ${topic.trim().isNotEmpty ? 'zum Thema von heute' : goal.isSet ? 'für das Ziel' : 'für das Team'} zählt, aus Sicht deiner Rolle${role.isEmpty ? '' : ' ($role)'}. Beantworte dabei:',
      for (final q in goal.questions) '- $q',
      '',
      'Regeln: Erfinde keinen Fortschritt. Was nicht unter BISHER steht und du nicht gerade nachgeschlagen hast, ist nicht geschehen. '
          'Gibt es nichts Neues, sag das in einem Satz und was du als Nächstes vorschlägst. '
          'Stell nur dann eine FRAGE, wenn du ohne eine Entscheidung des Nutzers nicht weiterkommst.',
      'Antworte NUR in diesen Zeilen, leere lässt du weg:',
      'SAGT: <was du im Standup laut sagst: zwei bis vier kurze Sätze in der Ich-Form, ohne Aufzählung>',
      'ERLEDIGT: <eine erledigte Sache in wenigen Wörtern>',
      'HEUTE: <was du als Nächstes machst, in wenigen Wörtern>',
      'FRAGE: <Entscheidung, die du brauchst> | <Möglichkeit 1> | <Möglichkeit 2>',
      'BRAUCHT: <was der Nutzer dir geben muss>',
    ].join('\n');

final _label = RegExp(r'^\W*(SAGT|SAG|BERICHT|SAYS?|ERLEDIGT|DONE|HEUTE|NÄCHSTES|TODAY|NEXT|FRAGE|QUESTION|BRAUCHT|NEEDS?)\W*[:：]\W*(.*)$', caseSensitive: false);
final _nothing = RegExp(r'^\W*(keine?|nichts|none|nothing|entfällt|n/a|leer|–|-)?\W*$', caseSensitive: false);

/// Bericht lesen. Hält sich das Modell nicht an die Zeilen, zählt der Anfang seines Texts als das Gesagte.
StandupReport parseStandupReport(String raw) {
  final say = <String>[], done = <String>[], today = <String>[];
  var question = '', need = '', mode = '';
  var options = const <String>[];
  for (final line in raw.split('\n')) {
    final m = _label.firstMatch(line);
    var body = line;
    if (m != null) {
      mode = switch (m.group(1)!.toUpperCase()) {
        'SAGT' || 'SAG' || 'BERICHT' || 'SAY' || 'SAYS' => 's',
        'ERLEDIGT' || 'DONE' => 'd',
        'HEUTE' || 'NÄCHSTES' || 'TODAY' || 'NEXT' => 't',
        'FRAGE' || 'QUESTION' => 'q',
        _ => 'n',
      };
      body = m.group(2)!;
    }
    if (mode != 'q') body = _plain(body);
    if (_nothing.hasMatch(body)) continue;
    switch (mode) {
      case 's':
        say.add(body);
      case 'd':
        if (done.length < 3) done.add(_plain(body));
      case 't':
        if (today.length < 3) today.add(_plain(body));
      case 'q' when question.isEmpty:
        final p = [for (final x in body.split('|')) if (_plain(x).isNotEmpty) _plain(x)];
        if (p.isEmpty) break;
        question = p.first;
        // eine einzige Möglichkeit ist keine Wahl
        options = p.length > 2 ? p.skip(1).take(4).toList() : const [];
      case 'n' when need.isEmpty:
        need = body;
    }
  }
  var said = say.join(' ');
  if (said.isEmpty) {
    said = shortSpoken(raw.split('\n').where((l) => !_label.hasMatch(l)).join('\n'));
    if (said.isEmpty) said = [...done, ...today].join('. ');
  }
  return StandupReport(say: shortSpoken(said, max: 620), done: done, today: today, question: question, options: options, need: need);
}

/// Die ersten ganzen Sätze eines Texts, zum Vorlesen (ohne Überschriften, Tabellen und Listenzeichen).
String shortSpoken(String md, {int max = 420}) {
  final t = _plain([
    for (final l in md.split('\n'))
      if (!RegExp(r'^\s*(#|\||```|---)').hasMatch(l) && l.trim().isNotEmpty) l.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s+'), '').trim()
  ].map((l) => RegExp(r'[.!?:;,]$').hasMatch(l) ? l : '$l.').join(' '));
  if (t.length <= max) return t;
  final cut = t.substring(0, max);
  final end = cut.lastIndexOf(RegExp(r'[.!?](?=\s)'));
  return end > max ~/ 4 ? cut.substring(0, end + 1) : '${cut.substring(0, cut.lastIndexOf(' ') > 0 ? cut.lastIndexOf(' ') : max)}…';
}

/// Die Leitung schließt das Standup ab.
String standupClosePrompt(TeamGoal goal, List<(String name, String report)> reports, {String topic = ''}) => [
      'Du leitest das Standup. Alle haben berichtet. Fass ab, wie weit das Team ist.',
      if (goal.isSet) goal.brief,
      if (topic.trim().isNotEmpty) 'THEMA HEUTE: ${topic.trim()}',
      '',
      for (final r in reports) '${r.$1.toUpperCase()}:\n${r.$2}\n',
      'Regeln: Stütz dich nur auf die Berichte, erfinde keinen Fortschritt und keine Prozentzahlen. Höchstens vier Aufträge, und nur solche, die '
          '${goal.isSet ? 'dem Ziel' : 'dem Team'} wirklich weiterhelfen. Der Nutzer entscheidet, ob sie starten.',
      'Antworte NUR in diesen Zeilen, leere lässt du weg:',
      'STAND: <was du laut sagst: ein bis drei kurze Sätze, ${goal.isSet ? 'wie weit ihr beim Ziel seid und was noch fehlt' : 'was das Wichtigste ist'}>',
      'AUFTRAG <Name>: <was dieses Mitglied bis zum nächsten Mal tut, für sich verständlich>',
      'FÜR DICH: <was der Nutzer selbst tun muss>',
    ].join('\n');

({String stand, List<(String name, String task)> orders, List<String> todos}) parseStandupClose(String raw) {
  final stand = <String>[], orders = <(String, String)>[], todos = <String>[];
  var mode = 's';
  for (final line in raw.split('\n')) {
    final l = _plain(line.replaceFirst(RegExp(r'^\s*([-•]|\d+[.)])\s+'), ''));
    if (l.isEmpty) continue;
    final a = RegExp(r'^(?:AUFTRAG|TASK|ORDER)\s*:?\s*(?:(?:FÜR|AN|FOR)\s+)?([^:]{2,60}):\s*(.+)$', caseSensitive: false).firstMatch(l);
    final d = RegExp(r'^(?:FÜR DICH|FOR YOU)\s*:\s*(.*)$', caseSensitive: false).firstMatch(l);
    final s = RegExp(r'^(?:STAND|STATUS)\s*:\s*(.*)$', caseSensitive: false).firstMatch(l);
    if (a != null) {
      mode = '';
      if (!_nothing.hasMatch(a.group(2)!) && orders.length < 4) orders.add((a.group(1)!.trim(), a.group(2)!.trim()));
    } else if (d != null) {
      mode = '';
      if (!_nothing.hasMatch(d.group(1)!) && todos.length < 4) todos.add(d.group(1)!.trim());
    } else if (s != null) {
      mode = 's';
      if (s.group(1)!.trim().isNotEmpty) stand.add(s.group(1)!.trim());
    } else if (mode == 's') {
      stand.add(l);
    }
  }
  return (stand: shortSpoken(stand.join(' '), max: 500), orders: orders, todos: todos);
}

/// Antwort eines Mitglieds auf eine Zwischenfrage im Standup.
String standupAskPrompt(String question, {required String report, String goal = '', String before = ''}) => [
      'Ihr seid im Standup. Der Nutzer unterbricht dich mit einer Frage.',
      if (goal.isNotEmpty) goal,
      if (before.isNotEmpty) 'BISHER:\n$before',
      'DEIN BERICHT:\n$report',
      '',
      'FRAGE DES NUTZERS: $question',
      '',
      'Antworte so, wie du es laut sagst: ein bis drei kurze Sätze, ohne Aufzählung und ohne Markdown. Weißt du es nicht, sag das und biete an, es als Auftrag mitzunehmen.',
    ].join('\n');

// ------------------------------------------------------------------- Was du im Standup sagst

enum HeardKind { next, finish, yes, no, pick, question, order, name, none }

typedef StandupHeard = ({HeardKind kind, int who, String text, int option});

final _question = RegExp(
    r'\?\s*$|^(was|wer|wie|wo|wann|warum|wieso|weshalb|wozu|welche[rsnm]?|wohin|woher|womit|wofür|wieviel|wie viel|gibt es|hast du|habt ihr|ist das|sind das|kannst du mir sagen|what|who|how|where|when|why|which|is there|do you|did you|are there)\b',
    caseSensitive: false);

/// Deutet, was du gesagt hast. [strip] sucht einen Namen im Text und liefert den Rest (null = kommt nicht vor).
/// [speaker] = wer gerade dran ist, [options] = Möglichkeiten, wenn eine Entscheidung offen ist.
StandupHeard standupHeard(String said, List<String> names, {int speaker = -1, List<String> options = const [], bool deciding = false, String? Function(String text, String name)? strip}) {
  var t = said.trim();
  StandupHeard out(HeardKind k, {int? who, String? text, int option = -1}) => (kind: k, who: who ?? speaker, text: text ?? t, option: option);
  if (t.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 2) return out(HeardKind.none);
  final cut = strip ?? _stripName;
  var who = -1;
  for (var i = 0; i < names.length; i++) {
    final rest = cut(t, names[i]);
    if (rest == null) continue;
    who = i;
    t = rest;
    break;
  }
  final low = t.toLowerCase().replaceAll(RegExp(r'[.!,…]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (who >= 0 && low.isEmpty) return out(HeardKind.name, who: who, text: '');
  if (RegExp(r'^(ok(ay)? |gut |danke )*(das )?(standup|meeting) (bitte )?(beenden|abbrechen|aus)$|^(beende|stopp|stoppe|schließ|end|stop) (bitte )?(das |the )?(standup|meeting)\b|^(das war.?s|wir sind fertig|feierabend)$').hasMatch(low)) {
    return out(HeardKind.finish, who: who >= 0 ? who : null);
  }
  if (RegExp(r'^(ok(ay)? |gut |danke |ja |passt )*(weiter( bitte| geht.?s)?|bitte weiter|mach weiter|nächster?( bitte)?|der nächste( bitte)?|die nächste( bitte)?|next|go on|continue)$').hasMatch(low)) {
    return out(HeardKind.next, who: who >= 0 ? who : null);
  }
  if (deciding) {
    final i = pickOption(low, options);
    if (i >= 0) return out(HeardKind.pick, who: who >= 0 ? who : null, text: options[i], option: i);
  }
  if (RegExp(r'^(ja|jo|jup|genau|passt|stimmt|richtig|ok|okay|gerne|bitte|mach das|so ist es|yes|yep|sure)( (ja|genau|bitte|gerne|so|das|passt|speichern|mach|stimmt|please))*$').hasMatch(low)) return out(HeardKind.yes, who: who >= 0 ? who : null);
  if (RegExp(r'^(nein|ne|nö|nicht|lieber nicht|no|nope)( (danke|bitte|nicht|so|das|thanks))*$').hasMatch(low)) return out(HeardKind.no, who: who >= 0 ? who : null);
  if (_question.hasMatch(t)) return out(HeardKind.question, who: who >= 0 ? who : null);
  if (deciding) return out(HeardKind.pick, who: who >= 0 ? who : null);
  return out(HeardKind.order, who: who >= 0 ? who : null);
}

String? _stripName(String text, String name) {
  final m = RegExp('(^|[\\s,])${RegExp.escape(name)}(?=[\\s,.!?:]|\$)', caseSensitive: false).firstMatch(text);
  if (m == null) return null;
  return '${text.substring(0, m.start)} ${text.substring(m.end)}'.replaceFirst(RegExp(r'^[\s,.!?:;–-]+'), '').trim();
}

/// Welche Möglichkeit gemeint ist: „die erste“, „zwei“, oder Wörter daraus. -1 = keine eindeutig.
int pickOption(String said, List<String> options) {
  if (options.isEmpty) return -1;
  final low = said.toLowerCase();
  const nth = [
    r'\b(erste[nrs]?|eins|eine eins|1|first|one)\b',
    r'\b(zweite[nrs]?|zwei|2|second|two)\b',
    r'\b(dritte[nrs]?|drei|3|third|three)\b',
    r'\b(vierte[nrs]?|vier|4|fourth|four)\b',
  ];
  List<String> words(String s) => [for (final w in s.toLowerCase().split(RegExp(r'[^a-zäöüß0-9]+'))) if (w.length >= 3) w.length > 5 ? w.substring(0, 5) : w];
  final said0 = words(low);
  final hits = [
    for (final o in options)
      words(o).where((w) => said0.any((s) => s == w || (w.length >= 4 && s.length >= 4 && (s.startsWith(w) || w.startsWith(s))))).toSet().length
  ];
  final best = hits.reduce((a, b) => a > b ? a : b);
  if (best > 0 && hits.where((h) => h == best).length == 1) return hits.indexOf(best);
  if (RegExp(r'\b(letzte[nrs]?|last)\b').hasMatch(low)) return options.length - 1;
  final n = [for (var i = 0; i < options.length && i < nth.length; i++) if (RegExp(nth[i]).hasMatch(low)) i];
  return n.length == 1 ? n.single : -1;
}

/// „Starte das Standup (vom Produkt-Team) (zum Thema Preise)“ – null = kein solcher Wunsch. Auch hinter dem Team-Befehl.
({String topic, String team})? standupWish(String said) {
  final t = said.trim().replaceAll(RegExp(r'[.!?]+$'), '').trim();
  final m = RegExp(
          r'^(?:(?:hey |hallo )?\p{L}+[, ]+)?(?:bitte )?(?:(?:starte?|beginne?|öffne|mach(?:en wir)?|lass uns|start|begin|open)\s+(?:bitte\s+)?(?:(?:das|ein|unser|the|our|a|jetzt)\s+)*)?(?:daily[- ]?)?stand[- ]?up(?:[- ]meeting)?\b(.*)$',
          caseSensitive: false, unicode: true)
      .firstMatch(t);
  if (m == null) return null;
  var rest = m.group(1)!.trim();
  final starts = RegExp(r'\b(starte?|beginne?|öffne|mach|lass uns|start|begin|open|starten)\b', caseSensitive: false).hasMatch(t);
  if (rest.isEmpty) return (topic: '', team: '');
  final topic = RegExp(r'\b(?:zum thema|thema|zu den|zu|über|about|on)\b[:\s]+(.+)$', caseSensitive: false).firstMatch(rest);
  final head = topic == null ? rest : rest.substring(0, topic.start).trim();
  final team = RegExp(r'^(?:starten\s+)?(?:vom|von|mit dem|mit|für|beim|im|of|with|for)\s+(?:team\s+|the\s+)?(.+?)(?:\s+starten)?$', caseSensitive: false).firstMatch(head)?.group(1) ?? '';
  if (team.isEmpty && topic == null && !RegExp(r'^(jetzt|bitte|starten|now|please)( bitte| jetzt)?$', caseSensitive: false).hasMatch(rest)) return null;
  if (!starts && topic == null) return null;
  return (topic: (topic?.group(1) ?? '').replaceFirst(RegExp(r'\s+starten$', caseSensitive: false), '').trim(), team: team.trim());
}

/// Überschrift in Listen
String standupTitle(Standup s, {String fallback = 'Standup'}) => s.topic.isEmpty ? fallback : '$fallback: ${s.topic.split('\n').first}';

/// Eine Zeile für Mitteilung und Startseite
String standupSummary(Standup s, {String Function(String id)? nameOf}) {
  final n = s.reports.length;
  final w = [for (final id in s.waiting) nameOf?.call(id) ?? ''].where((x) => x.isNotEmpty).toList();
  final head = isEnglish ? '$n ${n == 1 ? 'report' : 'reports'}' : '$n ${n == 1 ? 'Bericht' : 'Berichte'}';
  if (s.waiting.isEmpty) return head;
  return isEnglish
      ? '$head, ${w.isEmpty ? 'the team needs you' : '${w.join(' and ')} ${w.length == 1 ? 'needs' : 'need'} you'}'
      : '$head, ${w.isEmpty ? 'das Team braucht dich' : '${w.join(' und ')} ${w.length == 1 ? 'braucht' : 'brauchen'} dich'}';
}

/// Das Standup als Text (Ergebnis im Chat und zum Suchen)
String standupText(Standup s, String Function(String id) nameOf) => [
      if (s.goal.isNotEmpty) '**${isEnglish ? 'Goal' : 'Ziel'}:** ${s.goal}\n',
      if (s.topic.isNotEmpty) '**${isEnglish ? 'Topic' : 'Thema'}:** ${s.topic}\n',
      for (final r in s.reports.entries) '**${nameOf(r.key)}:** ${r.value.text}\n',
      if (s.stand.isNotEmpty) '**${isEnglish ? 'Where we stand' : 'Stand'}:** ${s.stand}\n',
      if (s.decided.isNotEmpty) '**${isEnglish ? 'Decided' : 'Entschieden'}**\n${[for (final d in s.decided) '- ${d.$1} ${d.$2}'].join('\n')}\n',
      if (s.orders.isNotEmpty) '**${isEnglish ? 'Orders' : 'Aufträge'}**\n${[for (final o in s.orders) '- ${nameOf(o.who)}: ${o.text}'].join('\n')}\n',
      if (s.todos.isNotEmpty) '**${isEnglish ? 'For you' : 'Für dich'}**\n${[for (final t in s.todos) '- ${t.text}'].join('\n')}\n',
    ].join('\n').trim();
