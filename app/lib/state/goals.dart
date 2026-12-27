// Ziele: „Bis März ein neues Auto“ → Belvin macht daraus einen Plan mit Schritten und Fristen,
// zeigt den Fortschritt und fasst regelmäßig nach (Standard: wöchentlich), solange das Ziel offen ist.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/models.dart' show newId;

class GoalStep {
  GoalStep(this.text, {this.due, this.done = false, this.doneAt, this.note = '', this.chatId, this.agent = false});
  String text;

  /// Belvin kann hier vorarbeiten (Recherche, Vergleich, Entwurf, Liste)
  bool agent;
  DateTime? due;
  bool done;
  DateTime? doneAt;

  /// Was Belvin für diesen Schritt schon vorbereitet hat (Recherche, Entwurf, Vergleich) – und der Chat dazu.
  String note;
  String? chatId;

  bool overdue(DateTime now) => !done && due != null && due!.isBefore(DateTime(now.year, now.month, now.day));

  Map<String, dynamic> toJson() => {
        't': text,
        if (due != null) 'due': due!.toIso8601String().substring(0, 10),
        if (done) 'done': true,
        if (doneAt != null) 'at': doneAt!.toIso8601String(),
        if (note.isNotEmpty) 'note': note,
        if (chatId != null) 'chat': chatId,
        if (agent) 'ag': true,
      };
  factory GoalStep.fromJson(Map<String, dynamic> j) => GoalStep('${j['t'] ?? ''}',
      due: DateTime.tryParse('${j['due'] ?? ''}'),
      done: j['done'] == true,
      doneAt: DateTime.tryParse('${j['at'] ?? ''}'),
      note: '${j['note'] ?? ''}',
      chatId: j['chat'] as String?,
      agent: j['ag'] == true);
}

/// Eintrag im Ziel-Tagebuch: was passiert ist, was hakt, ein neuer Messwert.
class GoalNote {
  GoalNote(this.text, {DateTime? at, this.value}) : at = at ?? DateTime.now();
  final String text;
  final DateTime at;
  final double? value;
  Map<String, dynamic> toJson() => {'t': text, 'at': at.toIso8601String(), if (value != null) 'v': value};
  factory GoalNote.fromJson(Map<String, dynamic> j) =>
      GoalNote('${j['t'] ?? ''}', at: DateTime.tryParse('${j['at'] ?? ''}'), value: (j['v'] as num?)?.toDouble());
}

/// Messbares Ziel aus dem Satz: „5000 € sparen“, „100 km laufen“, „20 Kunden gewinnen“ → (Einheit, Zielwert).
(String, double)? metricFromText(String text) {
  final m = RegExp(r'(\d{1,3}(?:[.\s]\d{3})+|\d+(?:,\d+)?)\s*(€|eur|euro|\$|km|kg|kunden|seiten|bücher|follower|abonnenten|nutzer|stunden|h|termine|bewerbungen|artikel|videos|posts|%|prozent)(?![a-zäöüß])',
          caseSensitive: false)
      .firstMatch(text);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!.replaceAll(RegExp(r'[.\s]'), '').replaceAll(',', '.'));
  if (n == null || n <= 0) return null;
  var unit = m.group(2)!;
  if (RegExp(r'^(eur|euro)$', caseSensitive: false).hasMatch(unit)) unit = '€';
  if (unit.toLowerCase() == 'prozent') unit = '%';
  if (unit.toLowerCase() == 'h') unit = 'Stunden';
  return (unit, n);
}

class Goal {
  Goal(
      {String? id,
      required this.title,
      this.why = '',
      this.due,
      List<GoalStep>? steps,
      DateTime? created,
      this.checkDays = 7,
      this.lastCheck,
      this.state = 'offen',
      this.unit = '',
      this.start = 0,
      this.current = 0,
      this.target = 0,
      List<GoalNote>? log,
      this.chatId,
      this.teamId,
      this.tip = ''})
      : id = id ?? newId(),
        steps = steps ?? [],
        log = log ?? [],
        created = created ?? DateTime.now();
  final String id;
  String title;
  String why;
  DateTime? due;
  final List<GoalStep> steps;
  final DateTime created;
  int checkDays; // wie oft Belvin nachfasst (0 = nie)
  DateTime? lastCheck;
  String state; // offen | erreicht | pausiert

  /// Messbar: Einheit, Startwert, aktueller Wert, Zielwert (target 0 = nicht messbar)
  String unit;
  double start, current, target;

  /// Tagebuch: Fortschritt, Hindernisse, Messwerte
  final List<GoalNote> log;

  /// Gespräch zum Ziel (Coaching)
  String? chatId;

  /// Team, das die Vorarbeit an den Schritten übernimmt (null = Belvin allein)
  String? teamId;

  /// Belvin' letzter konkreter Tipp für den nächsten Schritt
  String tip;

  bool get measurable => target > 0 && target != start;
  double get metricProgress => !measurable ? 0 : ((current - start) / (target - start)).clamp(0.0, 1.0);
  int get done => steps.where((s) => s.done).length;
  double get stepProgress => steps.isEmpty ? 0 : done / steps.length;

  /// Messbare Ziele zählen den Wert, sonst die Schritte
  double get progress => measurable ? metricProgress : stepProgress;

  /// Liegt das Ziel im Zeitplan? Vergleicht Fortschritt mit der verstrichenen Zeit (null ohne Zieldatum).
  double? pace(DateTime now) {
    if (due == null || !open) return null;
    final total = due!.difference(created).inHours;
    if (total <= 0) return null;
    final passed = (now.difference(created).inHours / total).clamp(0.0, 1.0);
    if (passed < 0.05) return null;
    return progress - passed; // < -0.15: hinten dran
  }
  GoalStep? get next => steps.where((s) => !s.done).firstOrNull;
  List<GoalStep> overdue(DateTime now) => [for (final s in steps) if (s.overdue(now)) s];
  bool get open => state == 'offen';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (why.isNotEmpty) 'why': why,
        if (due != null) 'due': due!.toIso8601String().substring(0, 10),
        'steps': [for (final s in steps) s.toJson()],
        'created': created.toIso8601String(),
        'check': checkDays,
        if (lastCheck != null) 'last': lastCheck!.toIso8601String(),
        'state': state,
        if (target > 0) 'unit': unit,
        if (target > 0) 'start': start,
        if (target > 0) 'cur': current,
        if (target > 0) 'target': target,
        if (log.isNotEmpty) 'log': [for (final n in log) n.toJson()],
        if (chatId != null) 'chat': chatId,
        if (teamId != null) 'team': teamId,
        if (tip.isNotEmpty) 'tip': tip,
      };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: '${j['id']}',
        title: '${j['title'] ?? ''}',
        why: '${j['why'] ?? ''}',
        due: DateTime.tryParse('${j['due'] ?? ''}'),
        steps: [for (final s in (j['steps'] as List? ?? const [])) GoalStep.fromJson((s as Map).cast())],
        created: DateTime.tryParse('${j['created'] ?? ''}'),
        checkDays: (j['check'] as num?)?.toInt() ?? 7,
        lastCheck: DateTime.tryParse('${j['last'] ?? ''}'),
        state: '${j['state'] ?? 'offen'}',
        unit: '${j['unit'] ?? ''}',
        start: (j['start'] as num?)?.toDouble() ?? 0,
        current: (j['cur'] as num?)?.toDouble() ?? 0,
        target: (j['target'] as num?)?.toDouble() ?? 0,
        log: [for (final n in (j['log'] as List? ?? const [])) GoalNote.fromJson((n as Map).cast())],
        chatId: j['chat'] as String?,
        teamId: j['team'] as String?,
        tip: '${j['tip'] ?? ''}',
      );
}

/// Schritte aus der Antwort des Modells: „- Schritt | 2027-01-15“ oder „1. Schritt (bis 15.01.)“.
List<GoalStep> parseGoalSteps(String text, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final out = <GoalStep>[];
  for (final raw in text.split('\n')) {
    var l = raw.trim();
    if (!RegExp(r'^(\d+[.)]|[-*•])\s+').hasMatch(l)) continue;
    l = l.replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s+'), '').replaceAll('**', '').trim();
    DateTime? due;
    final iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(l);
    final de = RegExp(r'\b(\d{1,2})\.(\d{1,2})\.(\d{2,4})?').firstMatch(l);
    if (iso != null) {
      due = DateTime(int.parse(iso.group(1)!), int.parse(iso.group(2)!), int.parse(iso.group(3)!));
    } else if (de != null) {
      var y = de.group(3) == null ? today.year : int.parse(de.group(3)!);
      if (y < 100) y += 2000;
      due = DateTime(y, int.parse(de.group(2)!), int.parse(de.group(1)!));
      if (de.group(3) == null && due.isBefore(today)) due = DateTime(y + 1, due.month, due.day);
    }
    l = l
        .replaceAll(RegExp(r'\s*[|–—-]\s*(bis\s*)?(\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.(\d{2,4})?)\s*$'), '')
        .replaceAll(RegExp(r'\s*\((bis\s*)?(\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.(\d{2,4})?)\)\s*$'), '')
        .trim();
    final agent = RegExp(r'^\[(belvin|junels|ki|ai)\]\s*', caseSensitive: false).hasMatch(l);
    if (agent) l = l.replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '');
    if (l.length < 3) continue;
    out.add(GoalStep(l.length > 140 ? '${l.substring(0, 137)}…' : l, due: due, agent: agent));
    if (out.length >= 10) break;
  }
  return out;
}

/// Fehlen Fristen, verteilt Belvin die Schritte gleichmäßig bis zum Zieldatum.
void spreadDueDates(Goal g, {DateTime? now}) {
  final start = now ?? DateTime.now();
  if (g.due == null || g.steps.isEmpty) return;
  final days = g.due!.difference(start).inDays;
  if (days <= 0) return;
  for (var i = 0; i < g.steps.length; i++) {
    g.steps[i].due ??= start.add(Duration(days: (days * (i + 1) / g.steps.length).round()));
  }
}

/// Zieldatum aus einem Satz („bis März“, „bis Ende Juni“, „bis 15.3.“, „in 3 Monaten“).
DateTime? dueFromText(String text, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final t = text.toLowerCase();
  const months = ['jänner', 'februar', 'märz', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'dezember'];
  final d = RegExp(r'\b(\d{1,2})\.(\d{1,2})\.(\d{2,4})?').firstMatch(t);
  if (d != null) {
    var y = d.group(3) == null ? today.year : int.parse(d.group(3)!);
    if (y < 100) y += 2000;
    var r = DateTime(y, int.parse(d.group(2)!), int.parse(d.group(1)!));
    if (d.group(3) == null && r.isBefore(today)) r = DateTime(y + 1, r.month, r.day);
    return r;
  }
  final inN = RegExp(r'in (\d+|einem|einer|zwei|drei|vier|sechs) (woche|wochen|monat|monaten|jahr|jahren)').firstMatch(t);
  if (inN != null) {
    const words = {'einem': 1, 'einer': 1, 'zwei': 2, 'drei': 3, 'vier': 4, 'sechs': 6};
    final n = int.tryParse(inN.group(1)!) ?? words[inN.group(1)] ?? 1;
    final u = inN.group(2)!;
    return u.startsWith('woche')
        ? today.add(Duration(days: 7 * n))
        : u.startsWith('monat')
            ? DateTime(today.year, today.month + n, today.day)
            : DateTime(today.year + n, today.month, today.day);
  }
  for (var i = 0; i < 12; i++) {
    final name = months[i];
    if (t.contains(name) || (i == 0 && t.contains('januar'))) {
      var y = today.year;
      if (i + 1 < today.month || (i + 1 == today.month && today.day > 20)) y++;
      return DateTime(y, i + 2, 0); // „bis März“ = bis Ende März
    }
  }
  if (t.contains('ende des jahres') || t.contains('jahresende')) return DateTime(today.year, 12, 31);
  return null;
}

/// „Mein Ziel: …“, „Ich will bis März …“, „/ziel …“ → Ziel anlegen?
String? goalFromInput(String input) {
  final t = input.trim();
  final m = RegExp(r'^(/ziel\s+|neues ziel:?\s+|mein ziel:?\s+|ziel:\s+)(.{4,300})$', caseSensitive: false).firstMatch(t);
  if (m != null) return m.group(2)!.trim();
  return null;
}

class GoalStore extends ChangeNotifier {
  GoalStore([this.file]);
  File? file;
  final List<Goal> goals = [];

  List<Goal> get open => [for (final g in goals) if (g.open) g];

  Future<void> load() async {
    final f = file;
    if (f == null) return;
    try {
      if (await f.exists()) {
        goals
          ..clear()
          ..addAll([for (final j in (jsonDecode(await f.readAsString()) as List)) Goal.fromJson((j as Map).cast())]);
      }
    } catch (_) {}
  }

  Future<void> save() async {
    await file?.writeAsString(jsonEncode([for (final g in goals) g.toJson()]));
    notifyListeners();
  }

  Future<void> add(Goal g) async {
    goals.insert(0, g);
    await save();
  }

  Future<void> remove(Goal g) async {
    goals.removeWhere((x) => x.id == g.id);
    await save();
  }

  Future<void> toggle(Goal g, GoalStep s) async {
    s.done = !s.done;
    s.doneAt = s.done ? DateTime.now() : null;
    if (s.done) g.log.insert(0, GoalNote('✓ ${s.text}'));
    _checkReached(g);
    if (!s.done && g.state == 'erreicht' && !(g.measurable && g.current >= g.target)) g.state = 'offen';
    await save();
  }

  void _checkReached(Goal g) {
    final valueOk = g.measurable && (g.target > g.start ? g.current >= g.target : g.current <= g.target);
    if (valueOk || (!g.measurable && g.steps.isNotEmpty && g.steps.every((x) => x.done))) g.state = 'erreicht';
  }

  /// Fortschritt notieren – mit oder ohne neuen Messwert.
  Future<void> note(Goal g, String text, {double? value}) async {
    if (value != null) g.current = value;
    final t = text.trim();
    if (t.isEmpty && value == null) return;
    g.log.insert(0, GoalNote(t.isEmpty ? '${_num(value!)} ${g.unit}' : t, value: value));
    if (g.log.length > 60) g.log.removeRange(60, g.log.length);
    _checkReached(g);
    await save();
  }

  /// Schritte, die überfällig sind (über alle offenen Ziele).
  int overdueCount([DateTime? now]) => open.fold(0, (a, g) => a + g.overdue(now ?? DateTime.now()).length);

  /// Ziele, bei denen es Zeit zum Nachfassen ist.
  List<Goal> dueForCheck([DateTime? now]) {
    final n = now ?? DateTime.now();
    return [
      for (final g in open)
        if (g.checkDays > 0 && n.difference(g.lastCheck ?? g.created).inDays >= g.checkDays) g,
    ];
  }
}

String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');

/// Zahl für Anzeige: 5000 → „5000“, 2.5 → „2,5“
String goalNum(double v) => _num(v);

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Stand des Ziels in wenigen Zeilen – Grundlage für Coaching, Vorarbeit und neuen Plan.
String goalSummary(Goal g, DateTime now) {
  final pace = g.pace(now);
  return [
    'Ziel: ${g.title}',
    if (g.why.isNotEmpty) 'Warum: ${g.why}',
    if (g.due != null) 'Zieldatum: ${_ymd(g.due!)} (heute ${_ymd(now)})',
    if (g.measurable) 'Stand: ${goalNum(g.current)} von ${goalNum(g.target)} ${g.unit}',
    'Schritte: ${g.done} von ${g.steps.length} erledigt',
    for (final s in g.steps) '${s.done ? '[x]' : '[ ]'} ${s.text}${s.due == null ? '' : ' (bis ${_ymd(s.due!)})'}${s.overdue(now) ? ' – überfällig' : ''}',
    if (pace != null) pace < -0.15 ? 'Im Verzug gegenüber dem Zeitplan.' : (pace > 0.1 ? 'Vor dem Zeitplan.' : 'Im Zeitplan.'),
    if (g.log.isNotEmpty) 'Tagebuch: ${g.log.take(5).map((n) => '${_ymd(n.at)} ${n.text}').join(' | ')}',
  ].join('\n');
}

/// Wöchentliches Nachfassen: ein konkreter Mini-Schritt statt nur „x von y erledigt“.
String goalCoachPrompt(Goal g, DateTime now) => '${goalSummary(g, now)}\n\n'
    'Du bist ein freundlicher, konkreter Coach. Schlag EINEN kleinen Schritt vor, den der Nutzer heute oder morgen in '
    'höchstens 30 Minuten erledigen kann und der ihn beim nächsten offenen Schritt weiterbringt. '
    'Höchstens zwei Sätze, Du-Form, keine Einleitung, keine Aufzählung.';

/// Belvin arbeitet einen Schritt vor – im Chat sichtbar, mit Werkzeugen.
String goalStepPrompt(Goal g, GoalStep s, DateTime now) => 'Ich arbeite an meinem Ziel „${g.title}“'
    '${g.due == null ? '' : ' (bis ${g.due!.day}.${g.due!.month}.${g.due!.year})'}${g.why.isEmpty ? '' : ' – warum: ${g.why}'}.\n'
    'Nimm mir diesen Schritt so weit wie möglich ab: „${s.text}“.\n'
    'Erledige alles, was du mit deinen Werkzeugen selbst tun kannst, gleich hier: recherchieren, eingrenzen, vergleichen, '
    'rechnen, Listen und Entwürfe schreiben – mit konkreten Zahlen, Namen und Quellen statt allgemeiner Ratschläge. '
    'Gib mir nichts als Aufgabe zurück, was du selbst erledigen könntest. Schick mich nie selbst auf eine Webseite zum Suchen oder Filtern – '
    'öffne sie im Browser, such dort und nenn mir die gefundenen Einträge mit Link. '
    'Zum Schluss „Nur du kannst“: höchstens drei Punkte, die wirklich nur ich tun kann (entscheiden, unterschreiben, '
    'besichtigen, anrufen, bezahlen) – jeweils mit dem, was du dafür schon vorbereitet hast.';

/// Coaching-Gespräch zum Ziel.
String goalTalkPrompt(Goal g, DateTime now) => 'Lass uns über mein Ziel sprechen.\n\n${goalSummary(g, now)}\n\n'
    'Fass in zwei Sätzen zusammen, wo ich stehe, und frag mich dann, was mich gerade aufhält. '
    'Hilf mir danach, den nächsten Schritt konkret und machbar zu machen, und biete an, was du davon sofort selbst '
    'übernimmst (recherchieren, vergleichen, Entwürfe schreiben, Termine vorschlagen).';

/// Coaching mitten im Ziel-Chat: Hindernis finden, Mini-Schritt für heute, Belvin übernimmt den Rest.
String goalCoachChatPrompt(Goal g, DateTime now) => '${goalSummary(g, now)}\n\n'
    'Sei mein Coach: Frag mich in einem Satz, was mich beim nächsten Schritt gerade aufhält. '
    'Schlag dann einen Mini-Schritt vor, den ich heute in 15 Minuten schaffe, und sag, welchen Teil du sofort selbst übernimmst – '
    'und fang mit diesem Teil gleich an.';

/// Plan anpassen: offene Schritte neu, mit dem, was bisher passiert ist.
String goalReplanPrompt(Goal g, DateTime now) => '${goalSummary(g, now)}\n\n'
    'Der Plan passt nicht mehr. Plane die noch offenen Schritte neu: realistisch ab heute bis zum Zieldatum, '
    'berücksichtige das Tagebuch und Überfälliges, erledigte Schritte nicht wiederholen. 3 bis 7 Schritte. '
    'Schritte, bei denen du als KI vorarbeiten kannst, beginnen mit [Belvin]. '
    'Jede Zeile: „- Schritt | JJJJ-MM-TT“. Nur die Liste, keine Einleitung.';
