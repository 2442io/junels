// Agent-Teams: bis zu acht Agent-Profile arbeiten gemeinsam an einem Auftrag.
// Ablauf: Die Leitung (kennt den ganzen Auftrag – der „Elefant“) verteilt Teilaufträge, jedes Mitglied arbeitet für
// sich mit seinem eigenen Profil, die Leitung fügt zusammen. Zum Schluss liest ein Prüfer ohne Vorwissen (der
// „Goldfisch“: nur Auftrag und Ergebnis, kein Gespräch, keine Zwischenschritte) – versteht er es nicht oder findet
// er Mängel, bessert die Leitung einmal nach.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Mitglied eines Teams: ein Agent-Profil mit Zuständigkeit und Kostüm (für die Team-Runde).
class TeamMember {
  TeamMember({required this.profileId, this.duty = '', this.costume = ''});
  final String profileId;

  /// Wofür dieses Mitglied im Team zuständig ist (eine Zeile) – danach verteilt die Leitung.
  String duty;

  /// Kostüm der Figur (Schlüssel aus junelsCostumes); leer = eines nach der Reihenfolge.
  String costume;

  Map<String, Object> toJson() => {'profile': profileId, if (duty.isNotEmpty) 'duty': duty, if (costume.isNotEmpty) 'costume': costume};
  factory TeamMember.fromJson(Map<String, dynamic> j) =>
      TeamMember(profileId: '${j['profile'] ?? ''}', duty: '${j['duty'] ?? ''}', costume: '${j['costume'] ?? ''}');
}

class AgentTeam {
  AgentTeam({required this.id, required this.name, this.slug = '', List<TeamMember>? members, this.review = true, this.lastRun, this.lastTask = ''})
      : members = members ?? [];

  static const maxMembers = 8;

  final String id;
  String name;

  /// Befehl im Chat: /slug Auftrag
  String slug;
  final List<TeamMember> members;

  /// Prüfer ohne Vorwissen liest das Ergebnis, bevor du es siehst.
  bool review;
  DateTime? lastRun;
  String lastTask;

  String get command => slug.isEmpty ? slugify(name) : slug;

  /// Mitglied hinzufügen: höchstens [maxMembers], jedes Profil nur einmal.
  bool add(String profileId, {String duty = '', String costume = ''}) {
    if (members.length >= maxMembers || members.any((m) => m.profileId == profileId)) return false;
    members.add(TeamMember(profileId: profileId, duty: duty, costume: costume));
    return true;
  }

  static String slugify(String s) {
    var t = s.toLowerCase().trim();
    const map = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss'};
    map.forEach((k, v) => t = t.replaceAll(k, v));
    t = t.replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return t.isEmpty ? 'team' : t;
  }

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'slug': command,
        'members': [for (final m in members) m.toJson()],
        'review': review,
      };

  factory AgentTeam.fromJson(Map<String, dynamic> j) => AgentTeam(
        id: '${j['id']}',
        name: '${j['name'] ?? 'Team'}',
        slug: '${j['slug'] ?? ''}',
        members: [for (final m in (j['members'] as List? ?? const []).take(maxMembers)) TeamMember.fromJson((m as Map).cast())],
        review: j['review'] != false,
      );
}

/// Alle Teams (teams.json im App-Ordner).
class TeamLibrary extends ChangeNotifier {
  TeamLibrary(this._file);
  final File _file;
  final List<AgentTeam> teams = [];

  AgentTeam? byId(String id) => teams.where((t) => t.id == id).firstOrNull;
  AgentTeam? byCommand(String cmd) {
    final c = cmd.toLowerCase();
    return teams.where((t) => t.command == c).firstOrNull;
  }

  /// Freier Befehl – [taken]: Befehle, die schon vergeben sind (Skills).
  String uniqueSlug(String name, {String? exceptId, bool Function(String)? taken}) {
    final base = AgentTeam.slugify(name);
    var slug = base;
    for (var i = 2; teams.any((t) => t.id != exceptId && t.command == slug) || (taken?.call(slug) ?? false); i++) {
      slug = '$base-$i';
    }
    return slug;
  }

  Future<void> load() async {
    try {
      if (!await _file.exists()) return;
      final list = jsonDecode(await _file.readAsString()) as List;
      teams
        ..clear()
        ..addAll([for (final j in list) AgentTeam.fromJson((j as Map).cast())]);
      notifyListeners();
    } catch (_) {}
  }

  Timer? _t;
  void _save() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 300), () async {
      try {
        final tmp = File('${_file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
        await tmp.writeAsString(jsonEncode([for (final t in teams) t.toJson()]));
        await tmp.rename(_file.path);
      } catch (_) {}
    });
    notifyListeners();
  }

  void upsert(AgentTeam t) {
    final i = teams.indexWhere((x) => x.id == t.id);
    if (i >= 0) {
      teams[i] = t;
    } else {
      teams.add(t);
    }
    _save();
  }

  void remove(String id) {
    teams.removeWhere((t) => t.id == id);
    _save();
  }

  /// Ein Agent-Profil wurde gelöscht: aus allen Teams nehmen.
  void dropProfile(String profileId) {
    var changed = false;
    for (final t in teams) {
      final n = t.members.length;
      t.members.removeWhere((m) => m.profileId == profileId);
      changed = changed || t.members.length != n;
    }
    if (changed) _save();
  }
}

// ------------------------------------------------------------------- Lauf: Stand für die Team-Runde

enum TeamPhase { plan, work, merge, review, revise, done }

/// Was ein Mitglied gerade tut (für die Übersicht).
class TeamSeat {
  TeamSeat(this.profileId, this.name);
  final String profileId;
  final String name;

  /// wartet | arbeitet | fertig | frei (hat diesmal keinen Teilauftrag) | fehler
  String state = 'wartet';
  String task = '';
  String result = '';
}

class TeamRun {
  TeamRun(this.teamId, this.task, this.seats);
  final String teamId;
  final String task;
  final List<TeamSeat> seats;
  TeamPhase phase = TeamPhase.plan;

  /// Urteil des Prüfers ohne Vorwissen
  String understood = '';
  List<String> issues = const [];
  bool fixed = false;
  String result = '';
  final DateTime started = DateTime.now();
  DateTime? finished;
}

/// Laufender bzw. letzter Team-Lauf – die Team-Runde hört darauf.
class TeamBoard extends ChangeNotifier {
  TeamRun? run;
  void show(TeamRun? r) {
    run = r;
    notifyListeners();
  }

  void touch() => notifyListeners();
}

// ------------------------------------------------------------------- Aufträge ans Modell (ohne Zustand, testbar)

/// Leitung verteilt: je Zeile „Name: Teilauftrag“. Wer nichts beitragen kann, bekommt keine Zeile.
String teamPlanPrompt(String teamName, List<(String name, String duty)> members, String task) => [
      'Du leitest das Team „$teamName“. Verteile den Auftrag an die Mitglieder.',
      'MITGLIEDER:',
      for (final m in members) '- ${m.$1}${m.$2.trim().isEmpty ? '' : ' – zuständig für: ${m.$2.trim()}'}',
      '',
      'AUFTRAG: ${task.trim()}',
      '',
      'Regeln: Jedes Mitglied arbeitet für sich und sieht nur seinen Teilauftrag – schreib ihn deshalb vollständig und '
          'für sich verständlich (mit allen Angaben aus dem Auftrag, die es braucht). Nur Mitglieder, die wirklich etwas beitragen. '
          'Keine Überschneidungen.',
      'Antworte NUR mit Zeilen in der Form',
      'Name: Teilauftrag',
      'und sonst nichts.',
    ].join('\n');

/// Zeilen „Name: Teilauftrag“ lesen; nur bekannte Mitglieder (Name ohne Groß/Klein, auch nummeriert oder fett).
Map<String, String> parseTeamPlan(String reply, List<String> names) {
  final out = <String, String>{};
  for (final raw in reply.split('\n')) {
    final line = raw.trim().replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s*'), '').replaceAll('**', '');
    final i = line.indexOf(':');
    if (i <= 0) continue;
    final who = line.substring(0, i).trim().toLowerCase();
    final what = line.substring(i + 1).trim();
    if (what.length < 4) continue;
    final name = names.where((n) => n.toLowerCase() == who).firstOrNull ?? names.where((n) => who.contains(n.toLowerCase())).firstOrNull;
    if (name == null) continue;
    out[name] = out.containsKey(name) ? '${out[name]} $what' : what;
  }
  return out;
}

/// Was ein Mitglied zusätzlich zu seinem eigenen System-Prompt erfährt.
String teamMemberBrief(String teamName, String memberName, String duty) =>
    'Du arbeitest im Team „$teamName“ als „$memberName“${duty.trim().isEmpty ? '' : ' – zuständig für: ${duty.trim()}'}. '
    'Erledige nur deinen Teilauftrag, knapp und konkret. Nenne Zahlen und – wenn du etwas nachgeschlagen hast – die Quellen '
    'mit der vollständigen Adresse der genauen Seite. Was du nicht weißt oder nicht prüfen konntest, sagst du offen.';

/// Leitung fügt die Beiträge zu einer Antwort zusammen.
String teamMergePrompt(String task, List<(String name, String part)> parts) => [
      'Du leitest ein Team. Füge die Beiträge zu EINER Antwort für den Nutzer zusammen.',
      'AUFTRAG: ${task.trim()}',
      '',
      for (final p in parts) '### Beitrag von ${p.$1}\n${p.$2.trim().isEmpty ? '(kein Beitrag)' : p.$2.trim()}\n',
      'Regeln: Beantworte den Auftrag direkt, in der Sprache des Auftrags, Du-Form, Markdown erlaubt. Nichts erfinden – nur, was in den '
          'Beiträgen steht. Widersprechen sich Beiträge, sag es und nenne beide Seiten. Doppeltes nur einmal. Quellen der Beiträge '
          'bleiben mit vollständiger Adresse erhalten. Schreib die Antwort so, dass jemand sie ohne Vorwissen versteht. '
          'Keine Einleitung über das Team.',
    ].join('\n');

/// Prüfer ohne Vorwissen: bekommt NUR Auftrag und Ergebnis – nie das Gespräch, den Plan oder die Beiträge.
String goldfishPrompt(String task, String result) => [
      'Du siehst diesen Auftrag und dieses Ergebnis zum ersten Mal. Du kennst nichts außer dem, was hier steht.',
      'AUFTRAG: ${task.trim()}',
      '',
      'ERGEBNIS:',
      result.trim(),
      '',
      'Prüfe in zwei Schritten:',
      '1. Erkläre in ein bis zwei eigenen Sätzen, was das Ergebnis sagt. Gelingt dir das nicht, ist es unklar.',
      '2. Suche Mängel: Teile des Auftrags, die nicht beantwortet sind; Aussagen, die sich widersprechen; Behauptungen ohne Beleg, '
          'wo einer nötig wäre; Stellen, die man ohne Vorwissen nicht versteht. Nur echte Mängel – keine Geschmacksfragen, höchstens vier.',
      'Antworte genau so:',
      'VERSTANDEN: <deine Erklärung>',
      'MÄNGEL:',
      '- <Mangel>',
      'Gibt es keinen Mangel, schreib „MÄNGEL: keine“.',
    ].join('\n');

/// Urteil des Prüfers lesen.
({String understood, List<String> issues}) parseGoldfish(String reply) {
  var understood = '';
  final issues = <String>[];
  var inIssues = false;
  for (final raw in reply.split('\n')) {
    final line = raw.trim().replaceAll('**', '');
    if (line.isEmpty) continue;
    final u = RegExp(r'^verstanden\s*:\s*(.*)$', caseSensitive: false).firstMatch(line);
    if (u != null) {
      understood = u.group(1)!.trim();
      inIssues = false;
      continue;
    }
    final m = RegExp(r'^m(ä|ae|a)ngel\s*:\s*(.*)$', caseSensitive: false).firstMatch(line);
    if (m != null) {
      inIssues = true;
      final rest = m.group(2)!.trim();
      if (rest.isNotEmpty && !_none.hasMatch(rest)) issues.add(rest);
      continue;
    }
    if (inIssues) {
      final t = line.replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s*'), '').trim();
      if (t.length > 3 && !_none.hasMatch(t)) issues.add(t);
    } else if (understood.isNotEmpty) {
      understood = '$understood $line';
    }
  }
  return (understood: understood, issues: issues.take(4).toList());
}

final _none = RegExp(r'^(keine?r?|nichts|none|no issues|–|-)\.?$', caseSensitive: false);

/// Leitung bessert nach den Mängeln des Prüfers nach.
String teamRevisePrompt(String task, String result, List<String> issues, List<(String name, String part)> parts) => [
      'Ein Prüfer ohne Vorwissen hat deine Antwort gelesen und Mängel gefunden. Bessere sie nach.',
      'AUFTRAG: ${task.trim()}',
      '',
      'DEINE ANTWORT:',
      result.trim(),
      '',
      'MÄNGEL:',
      for (final i in issues) '- $i',
      '',
      'BEITRÄGE DES TEAMS (nur daraus darfst du ergänzen):',
      for (final p in parts) '### ${p.$1}\n${p.$2.trim()}\n',
      'Regeln: Behebe genau diese Mängel. Was die Beiträge nicht hergeben, erfindest du nicht – sag stattdessen offen, dass es offen ist. '
          'Gib NUR die verbesserte Antwort aus.',
    ].join('\n');

/// „/befehl Auftrag“ zerlegen (null = kein Befehl).
(String command, String task)? teamCommandOf(String input) {
  final m = RegExp(r'^/([a-z0-9][a-z0-9-]*)\b[ \t]*([\s\S]*)$', caseSensitive: false).firstMatch(input.trim());
  return m == null ? null : (m.group(1)!.toLowerCase(), m.group(2)!.trim());
}
