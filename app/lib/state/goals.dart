// Ziele: „Bis März ein neues Auto“ → Junels macht daraus einen Plan mit Schritten und Fristen,
// zeigt den Fortschritt und fasst regelmäßig nach (Standard: wöchentlich), solange das Ziel offen ist.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/models.dart' show newId;

class GoalStep {
  GoalStep(this.text, {this.due, this.done = false, this.doneAt});
  String text;
  DateTime? due;
  bool done;
  DateTime? doneAt;

  bool overdue(DateTime now) => !done && due != null && due!.isBefore(DateTime(now.year, now.month, now.day));

  Map<String, dynamic> toJson() => {
        't': text,
        if (due != null) 'due': due!.toIso8601String().substring(0, 10),
        if (done) 'done': true,
        if (doneAt != null) 'at': doneAt!.toIso8601String(),
      };
  factory GoalStep.fromJson(Map<String, dynamic> j) => GoalStep('${j['t'] ?? ''}',
      due: DateTime.tryParse('${j['due'] ?? ''}'), done: j['done'] == true, doneAt: DateTime.tryParse('${j['at'] ?? ''}'));
}

class Goal {
  Goal({String? id, required this.title, this.why = '', this.due, List<GoalStep>? steps, DateTime? created, this.checkDays = 7, this.lastCheck, this.state = 'offen'})
      : id = id ?? newId(),
        steps = steps ?? [],
        created = created ?? DateTime.now();
  final String id;
  String title;
  String why;
  DateTime? due;
  final List<GoalStep> steps;
  final DateTime created;
  int checkDays; // wie oft Junels nachfasst (0 = nie)
  DateTime? lastCheck;
  String state; // offen | erreicht | pausiert

  int get done => steps.where((s) => s.done).length;
  double get progress => steps.isEmpty ? 0 : done / steps.length;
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
    if (l.length < 3) continue;
    out.add(GoalStep(l.length > 140 ? '${l.substring(0, 137)}…' : l, due: due));
    if (out.length >= 10) break;
  }
  return out;
}

/// Fehlen Fristen, verteilt Junels die Schritte gleichmäßig bis zum Zieldatum.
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
    if (g.steps.isNotEmpty && g.steps.every((x) => x.done)) g.state = 'erreicht';
    if (!s.done && g.state == 'erreicht') g.state = 'offen';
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
