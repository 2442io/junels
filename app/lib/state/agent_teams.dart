// Agent-Teams: bis zu acht Agent-Profile arbeiten gemeinsam an einem Auftrag.
// Ablauf: Die Leitung (kennt den ganzen Auftrag – der „Elefant“) verteilt Teilaufträge, jedes Mitglied arbeitet für
// sich mit seinem eigenen Profil, die Leitung fügt zusammen. Zum Schluss liest ein Prüfer ohne Vorwissen (der
// „Goldfisch“: nur Auftrag und Ergebnis, kein Gespräch, keine Zwischenschritte) – versteht er es nicht oder findet
// er Mängel, bessert die Leitung einmal nach.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'standup.dart';

import 'package:flutter/foundation.dart';

/// Mitglied eines Teams: ein Agent-Profil mit Zuständigkeit und Kostüm (für die Team-Runde).
/// Was ein Mitglied über das Nachschlagen hinaus tun darf – je Mitglied einzeln freigeschaltet.
/// Senden heißt immer: Entwurf, der erst nach deiner Freigabe rausgeht. Kaufen und Bezahlen gibt es im Team nicht.
class TeamRight {
  const TeamRight(this.id, this.label, this.what, this.tools);
  final String id;
  final String label;

  /// Für den Auftrag ans Modell („darf: E-Mails entwerfen“)
  final String what;
  final Set<String> tools;

  static const all = [
    TeamRight('mail', 'E-Mail', 'E-Mails entwerfen', {'compose_email', 'contacts_search'}),
    TeamRight('whatsapp', 'WhatsApp', 'WhatsApp-Nachrichten entwerfen', {'compose_whatsapp', 'contacts_search'}),
    TeamRight('calendar', 'Kalender', 'Termine eintragen', {'calendar_add'}),
    TeamRight('files', 'Dateien', 'Dateien erstellen (PDF, Word, Excel, Präsentation, Diagramm)',
        {'create_document', 'create_word', 'create_text', 'create_excel', 'create_presentation', 'create_chart'}),
  ];

  static TeamRight? byId(String id) => all.where((r) => r.id == id).firstOrNull;

  /// Werkzeuge, die diese Rechte freischalten
  static Set<String> toolsFor(Iterable<String> ids) => {for (final id in ids) ...?byId(id)?.tools};

  /// „E-Mails entwerfen, Termine eintragen“ – leer, wenn nichts freigeschaltet ist
  static String describe(Iterable<String> ids) => [for (final r in all) if (ids.contains(r.id)) r.what].join(', ');
}

/// Arbeitsweise eines Teams.
enum TeamWay {
  /// Mehrere Agenten: jeder arbeitet mit eigenem Profil und eigenem Kontext, die Leitung verteilt und fügt zusammen.
  agents('Agenten', 'Mehrere Agenten', 'Jede Rolle arbeitet als eigener Agent mit eigenem Kontext. Gründlich bei großen Aufträgen, braucht aber mehr Zeit und Modellaufrufe.'),

  /// Ein Agent mit Skills: die Leitung macht alles selbst und lädt je nach Bedarf die Anleitung einer Rolle.
  skills('Skills', 'Ein Agent mit Skills', 'Die Leitung arbeitet allein in einem durchgehenden Gespräch und holt sich nur die Rollen, die der Auftrag braucht – jede als Skill mit Anleitung, Werkzeugen und Checkliste. Schneller, nichts geht zwischen Agenten verloren.'),

  /// Je Rolle wählbar: eigener Agent oder Skill der Leitung.
  mixed('Gemischt', 'Agenten mit Skills', 'Du legst je Rolle fest, ob sie ein eigener Agent ist oder ein Skill der Leitung. Die Leitung holt nur, wen der Auftrag braucht.');

  const TeamWay(this.short, this.label, this.what);
  final String short, label, what;
  static TeamWay of(Object? id) => values.where((w) => w.name == id).firstOrNull ?? agents;
}

class TeamMember {
  TeamMember({required this.profileId, this.duty = '', this.costume = '', List<String>? can, this.asSkill = false, this.skillId = '', this.checklist = ''}) : can = can ?? [];

  /// Nur bei „Agenten mit Skills“: Diese Rolle ist ein Skill der Leitung statt ein eigener Agent.
  bool asSkill;

  /// Fest zugeteilter Skill aus der Skill-Liste (Anleitung, Vorlage, Dateien) – leer = Belvin wählt passende selbst.
  String skillId;

  /// Checkliste dieser Rolle, ein Punkt je Zeile – wird vor dem Abgeben durchgegangen.
  String checklist;
  List<String> get checks => [
        for (final l in checklist.split('\n'))
          if (l.replaceFirst(RegExp(r'^\s*(?:[-*•]\s*)?(?:\[[ xX]?\]\s*)?'), '').trim() case final t when t.isNotEmpty) t,
      ];

  TeamMember clone() => cloneFor(profileId);
  TeamMember cloneFor(String profileId) => TeamMember(profileId: profileId, duty: duty, costume: costume, can: [...can], asSkill: asSkill, skillId: skillId, checklist: checklist);
  final String profileId;

  /// Freigeschaltete Rechte (TeamRight.id): mail, whatsapp, calendar, files. Leer = nur nachschlagen.
  final List<String> can;

  /// Wofür dieses Mitglied im Team zuständig ist (eine Zeile) – danach verteilt die Leitung.
  String duty;

  /// Kostüm der Figur (Schlüssel aus junelsCostumes); leer = eines nach der Reihenfolge.
  String costume;

  Map<String, Object> toJson() =>
      {'profile': profileId, if (duty.isNotEmpty) 'duty': duty, if (costume.isNotEmpty) 'costume': costume, if (can.isNotEmpty) 'can': can,
       if (asSkill) 'asSkill': true, if (skillId.isNotEmpty) 'skill': skillId, if (checklist.trim().isNotEmpty) 'checklist': checklist.trim()};
  factory TeamMember.fromJson(Map<String, dynamic> j) => TeamMember(
        profileId: '${j['profile'] ?? ''}',
        duty: '${j['duty'] ?? ''}',
        costume: '${j['costume'] ?? ''}',
        can: [for (final x in (j['can'] as List? ?? const [])) if (TeamRight.byId('$x') != null) '$x'],
        asSkill: j['asSkill'] == true,
        skillId: '${j['skill'] ?? ''}',
        checklist: '${j['checklist'] ?? ''}',
      );
}

class AgentTeam {
  AgentTeam({required this.id, required this.name, this.slug = '', List<TeamMember>? members, this.review = true, this.lastRun, this.lastTask = '', this.leadId = ''})
      : members = members ?? [];

  /// Wer leitet: Kennung eines Agent-Profils – sein System-Prompt gilt beim Verteilen, Zusammenfügen und Nachbessern.
  /// Leer = Belvin selbst (ohne eigenes Profil).
  String leadId;

  /// Wie dieses Team geleitet werden soll – gilt zusätzlich zur Anleitung des leitenden Agents und auch für Belvin.
  String leadNote = '';

  /// Kopie mit neuem Namen: gleiche Mitglieder, Zuständigkeiten, Rechte und Leitung – ohne den letzten Lauf.
  AgentTeam clone(String id, String name) => AgentTeam(
        id: id,
        name: name,
        members: [for (final m in members) m.clone()],
        review: review,
        leadId: leadId,
      )
        ..way = way
        ..chain = chain
        ..leadNote = leadNote
        ..briefing = briefing
        ..goal = goal.copy()
        ..outcome = outcome;

  static const maxMembers = 8;

  /// Arbeitsweise: mehrere Agenten, ein Agent mit Skills, oder gemischt
  TeamWay way = TeamWay.agents;

  /// Arbeitet diese Rolle als Skill der Leitung?
  bool usesAsSkill(TeamMember m) => way == TeamWay.skills || (way == TeamWay.mixed && m.asSkill);

  final String id;
  String name;

  /// Befehl im Chat: /slug Auftrag
  String slug;
  final List<TeamMember> members;

  /// Prüfer ohne Vorwissen liest das Ergebnis, bevor du es siehst.
  bool review;

  /// Aufeinander aufbauen: Die Mitglieder arbeiten der Reihe nach, jedes sieht die Beiträge davor
  /// (der ETF-Analyst kennt dann das Mandat und die Marktlage). Aus: jedes für sich – schneller, aber ohne Bezug.
  bool chain = true;

  /// Briefing: deine Eckdaten, die jeder im Team kennen soll (Horizont, Budget, Land, Vorlieben) – niemand muss nachfragen.
  String briefing = '';

  /// Ziel des Teams: dazu berichtet jeder im Standup
  TeamGoal goal = TeamGoal();

  /// Gewünschtes Ergebnis: was am Ende herauskommen soll („fünf Titel mit ISIN, Begründung, Risiko, Kosten“).
  String outcome = '';
  DateTime? lastRun;
  String lastTask;

  /// Verlauf der Aufträge, neuester zuerst (höchstens [maxHistory]) – wird mit dem Team abgeglichen, damit Team-Karte
  /// und Verlauf auf allen Geräten denselben Stand zeigen. Das volle Ergebnis steht jeweils im Chat des Auftrags.
  final List<Map<String, dynamic>> history = [];
  static const maxHistory = 40;

  /// Der letzte Lauf
  Map<String, dynamic>? get last => history.firstOrNull;
  set last(Map<String, dynamic>? j) {
    if (j == null) {
      history.clear();
    } else {
      addRun(j);
    }
  }

  /// Lauf festhalten: derselbe Lauf (gleiche Kennung) wird ersetzt, ein neuer kommt nach vorn.
  void addRun(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    if (id.isNotEmpty) history.removeWhere((x) => x['id'] == id);
    history.insert(0, j);
    if (history.length > maxHistory) history.removeRange(maxHistory, history.length);
  }

  static String _runKey(Map<String, dynamic> h) => '${h['id'] ?? h['finished'] ?? h['started'] ?? h['task']}';

  /// Aufträge eines anderen Stands dazunehmen: Keiner geht verloren, von demselben gilt die ausführlichere Fassung.
  void mergeRuns(Iterable<Map<String, dynamic>> more) {
    final all = {for (final h in history) _runKey(h): h};
    for (final h in more) {
      final own = all[_runKey(h)];
      if (own == null || jsonEncode(h).length > jsonEncode(own).length) all[_runKey(h)] = h;
    }
    String at(Map<String, dynamic> h) => '${h['finished'] ?? h['started'] ?? ''}';
    final list = all.values.toList()..sort((a, b) => at(b).compareTo(at(a)));
    history
      ..clear()
      ..addAll(list.take(maxHistory));
  }

  /// Mitglied an derselben Stelle gegen einen anderen Agent tauschen. Aufgabe, Skill, Checkliste und Rechte gehörten zum
  /// bisherigen und gehen mit ihm; der neue bringt seine eigene Aufgabe mit. null = nicht möglich (schon im Team).
  TeamMember? swap(TeamMember old, String profileId) {
    final i = members.indexOf(old);
    if (i < 0 || members.any((m) => m.profileId == profileId)) return null;
    return members[i] = TeamMember(profileId: profileId, asSkill: old.asSkill);
  }

  /// Alle Versionen eines Auftrags (gleiche Wurzel), älteste zuerst.
  List<Map<String, dynamic>> versionsOf(String rootId) =>
      [for (final h in history) if ('${h['root'] ?? h['id'] ?? ''}' == rootId && rootId.isNotEmpty) h]..sort((a, b) => ((a['v'] ?? 1) as num).compareTo((b['v'] ?? 1) as num));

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
        'chain': chain,
        if (way != TeamWay.agents) 'way': way.name,
        if (briefing.trim().isNotEmpty) 'briefing': briefing.trim(),
        if (goal.isSet || goal.ask.contains(false)) 'goal': goal.toJson(),
        if (outcome.trim().isNotEmpty) 'outcome': outcome.trim(),
        if (leadId.isNotEmpty) 'lead': leadId,
        if (leadNote.trim().isNotEmpty) 'leadNote': leadNote.trim(),
        // ältere Fassungen der App lesen nur „last“
        if (history.isNotEmpty) 'last': _withReports(history.first, 0),
        if (history.isNotEmpty)
          'history': [
            for (var i = 0; i < history.length; i++)
              // Ergebnisse bleiben lesbar und vergleichbar (sehr lange stehen ganz im Chat)
              // Zwischenberichte: bei den letzten drei Aufträgen voll, davor gekürzt
              i == 0 ? history[i] : {..._withReports(history[i], i < 3 ? 6000 : 1200), 'result': TeamRun.cut('${history[i]['result'] ?? ''}', 8000)},
          ],
      };

  /// Lauf mit Zwischenberichten bis [max] Zeichen (0 = ohne)
  static Map<String, dynamic> _withReports(Map<String, dynamic> run, int max) => {
        ...run,
        if (run['seats'] is List)
          'seats': [
            for (final s in run['seats'] as List)
              {
                for (final e in (s as Map).entries)
                  if (e.key != 'r') '${e.key}': e.value else if (max > 0) 'r': TeamRun.cut('${e.value}', max),
              },
          ],
      };

  factory AgentTeam.fromJson(Map<String, dynamic> j) => AgentTeam(
        id: '${j['id']}',
        name: '${j['name'] ?? 'Team'}',
        slug: '${j['slug'] ?? ''}',
        members: [for (final m in (j['members'] as List? ?? const []).take(maxMembers)) TeamMember.fromJson((m as Map).cast())],
        review: j['review'] != false,
        leadId: '${j['lead'] ?? ''}',
      )
        ..way = TeamWay.of(j['way'])
        ..chain = j['chain'] != false
        ..briefing = '${j['briefing'] ?? ''}'
        ..outcome = '${j['outcome'] ?? ''}'
        ..goal = TeamGoal.fromJson(j['goal'])
        ..leadNote = '${j['leadNote'] ?? ''}'
        ..history.addAll([
          if (j['history'] is List)
            for (final h in (j['history'] as List).take(maxHistory)) (h as Map).cast<String, dynamic>()
          else if (j['last'] is Map)
            (j['last'] as Map).cast<String, dynamic>(),
        ]);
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
      // anderer Stand desselben Teams (Abgleich): fertige Aufträge bleiben erhalten
      if (!identical(teams[i], t)) t.mergeRuns(teams[i].history);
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

enum TeamPhase { look, plan, work, merge, review, revise, done }

/// Wie ein Lauf geendet hat
enum TeamEnd {
  ok('fertig'),
  stopped('gestoppt'),
  failed('abgebrochen');

  const TeamEnd(this.id);
  final String id;
  static TeamEnd of(Object? id) => values.where((e) => e.id == id).firstOrNull ?? ok;
}

/// Was ein Mitglied gerade tut (für die Übersicht).
class TeamSeat {
  TeamSeat(this.profileId, this.name, {this.skill = false});

  /// Lief als Skill der Leitung (nicht als eigener Agent)
  final bool skill;
  final String profileId;
  final String name;

  /// wartet | arbeitet | fertig | frei (hat diesmal keinen Teilauftrag) | fehler
  String state = 'wartet';
  String task = '';

  /// Zwischenbericht: der Beitrag dieses Mitglieds, sobald es fertig ist
  String result = '';

  /// Anleitungen (Skills), nach denen gearbeitet wurde, und benutzte Werkzeuge mit Anzahl – für die Ansicht im Chat
  final List<String> used = [];
  final Map<String, int> tools = {};

  /// Der wievielte war dran (1 = zuerst, 0 = noch nicht), und wie lange
  int order = 0, ms = 0;

  /// Warum es keinen Beitrag gibt (nur bei „fehler“)
  String note = '';

  bool get hasReport => result.trim().isNotEmpty;
}

class TeamRun {
  TeamRun(this.teamId, this.task, this.seats, {String? id}) : id = id ?? 'r${DateTime.now().microsecondsSinceEpoch}';

  /// Kennung dieses Laufs
  final String id;

  /// Versionen eines Auftrags hängen zusammen: [rootId] ist der erste Lauf, [version] zählt hoch, [parentId] ist der
  /// Lauf, aus dem diese Version beauftragt wurde.
  String rootId = '';
  String parentId = '';
  int version = 1;

  /// Wie der Lauf endete – und, wenn nicht fertig, warum (für den Bericht)
  TeamEnd end = TeamEnd.ok;
  String reason = '';

  /// Angehalten: läuft nach „Weiter“ an derselben Stelle fort
  bool paused = false;

  /// Neue Vorgaben von dir während der Arbeit
  final notes = <String>[];

  /// Welches Land gilt (nur bei Recht, Pension, Steuer …)
  String land = '';
  String get extraText => '${land.isEmpty || phase == TeamPhase.done ? '' : '\n\n$land'}$notesText';
  String get notesText => notes.isEmpty || phase == TeamPhase.done
      ? ''
      : '\n\n[WICHTIG – neue Vorgabe des Nutzers während der Arbeit, sie geht dem ursprünglichen Auftrag vor: ${notes.map((n) => '„$n“').join(' · ')}]';
  final String teamId;
  final String task;
  final List<TeamSeat> seats;
  TeamPhase phase = TeamPhase.plan;

  /// Ist dieser Lauf ein Standup? Dann mit Berichten, Mitschrift und Beschlüssen
  Standup? standup;

  /// Urteil des Prüfers ohne Vorwissen
  String understood = '';
  List<String> issues = const [];
  bool fixed = false;
  String result = '';

  /// Prüfungen mit Punkten (TeamCheck.toJson), älteste zuerst – „Nochmal prüfen“ hängt eine an
  List<Map<String, dynamic>> checks = [];

  /// Bestandsaufnahme vor der Arbeit: gelesene Seiten [Titel, Adresse]
  List<List<String>> sources = [];
  DateTime started = DateTime.now();
  DateTime? finished;

  /// Arbeitsweise dieses Laufs, wer leitete ('' = Belvin), wo gerechnet wurde und warum die Leitung so entschieden hat
  TeamWay way = TeamWay.agents;
  String lead = '', place = '', why = '';

  /// Für die Antwort im Chat: ohne lange Texte (Berichte stehen in den Schritten der Antwort)
  Map<String, dynamic> toChatJson() => AgentTeam._withReports(toJson(), 0)
    ..remove('result')
    ..remove('standup');

  /// Wo der Lauf stattfand (Gerätename) und in welchem Chat das Ergebnis steht
  String device = '';
  String chatId = '';

  static String cut(String s, int n) => s.length > n ? '${s.substring(0, n)}…' : s;
  static String _cut(String s, int n) => cut(s, n);

  /// Abgeschlossener Lauf zum Speichern und Abgleichen (lange Texte gekürzt – das ganze Ergebnis steht im Chat).
  Map<String, dynamic> toJson() => {
        'id': id,
        'root': rootId.isEmpty ? id : rootId,
        if (parentId.isNotEmpty) 'parent': parentId,
        'v': version,
        'end': end.id,
        if (reason.isNotEmpty) 'reason': _cut(reason, 500),
        'task': _cut(task, 1200),
        'seats': [
          for (final s in seats) {'p': s.profileId, 'n': s.name, if (s.skill) 'k': true, 's': s.state == 'arbeitet' || s.state == 'wartet' ? 'fehler' : s.state, if (s.task.isNotEmpty) 't': _cut(s.task, 400), if (s.hasReport) 'r': _cut(s.result.trim(), 6000), if (s.note.isNotEmpty) 'e': _cut(s.note, 300),
             if (s.used.isNotEmpty) 'u': s.used, if (s.tools.isNotEmpty) 'w': s.tools, if (s.order > 0) 'o': s.order, if (s.ms > 0) 'ms': s.ms}
        ],
        if (understood.isNotEmpty) 'understood': _cut(understood, 600),
        if (issues.isNotEmpty) 'issues': [for (final i in issues) _cut(i, 300)],
        if (fixed) 'fixed': true,
        'result': _cut(result, 16000),
        if (checks.isNotEmpty) 'checks': checks,
        if (sources.isNotEmpty) 'sources': sources,
        'started': started.toIso8601String(),
        'finished': (finished ?? DateTime.now()).toIso8601String(),
        if (device.isNotEmpty) 'device': device,
        if (chatId.isNotEmpty) 'chat': chatId,
        if (way != TeamWay.agents) 'way': way.name,
        if (lead.isNotEmpty) 'lead': lead,
        if (place.isNotEmpty) 'place': place,
        if (why.isNotEmpty) 'why': _cut(why, 600),
        if (standup != null) 'standup': standup!.toJson(),
      };

  static TeamRun? fromJson(String teamId, Map<String, dynamic>? j) {
    if (j == null) return null;
    final r = TeamRun(
        teamId,
        '${j['task'] ?? ''}',
        [
          for (final s in (j['seats'] as List? ?? const []))
            TeamSeat('${(s as Map)['p'] ?? ''}', '${s['n'] ?? ''}', skill: s['k'] == true)
              ..state = '${s['s'] ?? 'frei'}'
              ..task = '${s['t'] ?? ''}'
              ..result = '${s['r'] ?? ''}'
              ..note = '${s['e'] ?? ''}'
              ..used.addAll([for (final u in (s['u'] as List? ?? const [])) '$u'])
              ..tools.addAll({for (final w in (s['w'] as Map? ?? const {}).entries) '${w.key}': (w.value as num?)?.toInt() ?? 1})
              ..order = (s['o'] as num?)?.toInt() ?? 0
              ..ms = (s['ms'] as num?)?.toInt() ?? 0,
        ],
        id: j['id'] == null ? null : '${j['id']}')
      ..rootId = '${j['root'] ?? j['id'] ?? ''}'
      ..parentId = '${j['parent'] ?? ''}'
      ..version = (j['v'] as num?)?.toInt() ?? 1
      ..end = TeamEnd.of(j['end'])
      ..reason = '${j['reason'] ?? ''}'
      ..phase = TeamPhase.done
      ..understood = '${j['understood'] ?? ''}'
      ..issues = [for (final i in (j['issues'] as List? ?? const [])) '$i']
      ..fixed = j['fixed'] == true
      ..result = '${j['result'] ?? ''}'
      ..checks = [for (final x in (j['checks'] as List? ?? const [])) (x as Map).cast<String, dynamic>()]
      ..sources = [for (final x in (j['sources'] as List? ?? const [])) if (x is List) [for (final y in x) '$y']]
      ..device = '${j['device'] ?? ''}'
      ..chatId = '${j['chat'] ?? ''}'
      ..way = TeamWay.of(j['way'])
      ..lead = '${j['lead'] ?? ''}'
      ..place = '${j['place'] ?? ''}'
      ..why = '${j['why'] ?? ''}'
      ..standup = Standup.fromJson(j['standup']);
    r.started = DateTime.tryParse('${j['started']}') ?? r.started;
    r.finished = DateTime.tryParse('${j['finished']}') ?? r.started;
    return r;
  }
}

/// Bericht, wenn ein Lauf nicht fertig wurde: warum, wie weit er kam, wer was geliefert hat – und was schon vorliegt.
String teamStopReport(TeamRun run, {required bool stopped, required String reason, bool english = false}) {
  final phase = switch (run.phase) {
    TeamPhase.look => english ? 'while checking what already exists' : 'bei der Bestandsaufnahme',
    TeamPhase.plan => english ? 'assigning the task' : 'beim Verteilen des Auftrags',
    TeamPhase.work => english ? 'while the members were working' : 'während die Mitglieder arbeiteten',
    TeamPhase.merge => english ? 'while combining the contributions' : 'beim Zusammenfügen der Beiträge',
    TeamPhase.review => english ? 'during the review' : 'bei der Prüfung',
    TeamPhase.revise => english ? 'while revising' : 'beim Nachbessern',
    TeamPhase.done => english ? 'at the end' : 'am Ende',
  };
  String state(TeamSeat s) => switch (s.state) {
        'fertig' => english ? 'done' : 'fertig',
        'frei' => english ? 'not needed' : 'nicht beteiligt',
        'fehler' => english ? 'no contribution' : 'kein Beitrag',
        'arbeitet' => english ? 'was working (not finished)' : 'war mitten in der Arbeit (nicht fertig)',
        _ => english ? 'had not started' : 'noch nicht begonnen',
      };
  final parts = [for (final s in run.seats) if (s.result.trim().isNotEmpty) s];
  return [
    '## ${stopped ? (english ? 'Stopped' : 'Gestoppt') : (english ? 'Aborted' : 'Abgebrochen')} – ${english ? 'report' : 'Bericht'}',
    '',
    '**${english ? 'Why' : 'Warum'}:** ${reason.trim().isEmpty ? (english ? 'unknown' : 'unbekannt') : reason.trim()}',
    '**${english ? 'Where' : 'Wo'}:** $phase',
    '',
    '**${english ? 'Status of the members' : 'Stand der Mitglieder'}:**',
    for (final s in run.seats) '- ${s.name}: ${state(s)}',
    '',
    if (parts.isEmpty)
      (english ? 'Nothing usable was delivered before that.' : 'Bis dahin lag noch nichts Verwertbares vor.')
    else ...[
      '**${english ? 'What was delivered so far (not combined, not reviewed)' : 'Was bis dahin vorlag (nicht zusammengefügt, nicht geprüft)'}:**',
      '',
      for (final s in parts) '### ${s.name}\n${s.result.trim()}\n',
    ],
    english
        ? 'You can commission the task again as a new version from the team’s history.'
        : 'Du kannst den Auftrag im Verlauf des Teams als neue Version noch einmal beauftragen.',
  ].join('\n');
}

/// Zusatz für die Leitung, wenn ein Auftrag als neue Version läuft: das Ergebnis der vorigen Version.
String teamVersionContext(int version, String previousResult, {TeamEnd previousEnd = TeamEnd.ok}) => previousResult.trim().isEmpty
    ? '\n\nDies ist Version $version dieses Auftrags. Die vorige Version hat kein Ergebnis geliefert.'
    : '\n\nDies ist Version $version dieses Auftrags. Ergebnis der vorigen Version${previousEnd == TeamEnd.ok ? '' : ' (nicht fertig geworden)'} – '
        'verbessere es, wiederhole es nicht nur:\n${TeamRun.cut(previousResult.trim(), 2500)}';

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
String teamPlanPrompt(String teamName, List<(String name, String duty)> members, String task, {Map<String, String> rights = const {}}) => [
      'Du leitest das Team „$teamName“. Verteile den Auftrag an die Mitglieder.',
      'MITGLIEDER:',
      for (final m in members)
        '- ${m.$1}${m.$2.trim().isEmpty ? '' : ' – zuständig für: ${m.$2.trim()}'}${(rights[m.$1] ?? '').isEmpty ? '' : ' – darf: ${rights[m.$1]}'}',
      '',
      'AUFTRAG: ${task.trim()}',
      '',
      'Regeln: Jedes Mitglied arbeitet für sich und sieht nur seinen Teilauftrag – schreib ihn deshalb vollständig und '
          'für sich verständlich (mit allen Angaben aus dem Auftrag, die es braucht). Nur Mitglieder, die wirklich etwas beitragen. '
          'Keine Überschneidungen. Soll etwas gesendet, eingetragen oder als Datei erstellt werden, gib das nur einem Mitglied, das es darf – '
          'darf es keines, lass es weg (der Nutzer erfährt dann, dass im Team niemand dafür freigeschaltet ist).',
      'Löse den Auftrag nicht selbst und triff keine Annahmen über Kurse, Zinsen oder Daten – das schlagen die Mitglieder nach.',
      'Antworte NUR mit einer Zeile je Mitglied: sein Name, Doppelpunkt, sein Teilauftrag in ein bis drei Sätzen. Sonst nichts. So sieht das aus:',
      for (final m in members.take(2)) '${m.$1}: <was dieses Mitglied tun soll>',
    ].join('\n');

/// Verteilung der Leitung lesen. Verstanden werden „Name: Teilauftrag“ in einer Zeile ebenso wie ein Name als
/// Überschrift mit dem Teilauftrag in den Zeilen darunter – auch nummeriert, fett oder als „## Name“, und bei
/// Namen mit Sonderzeichen („UX/UI & Design“). Nur bekannte Mitglieder; Zeilen fremder Namen fallen weg.
Map<String, String> parseTeamPlan(String reply, List<String> names) {
  final lead = RegExp(r'^(#{1,6}\s*|\d+[.)]\s*|[-*•]\s+)+');
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
  // Namen ohne führende Zeichen und Nummern („## 2. Makro-Agent“ → „makro agent“) und ohne Klammerzusatz – so wie die Zeilen unten
  String key(String n) => norm(n.trim().replaceFirst(lead, '').replaceAll(RegExp(r'\s*\(.*$'), ''));
  final known = [for (final n in names) if (key(n).isNotEmpty) (n, key(n))]..sort((a, b) => b.$2.length.compareTo(a.$2.length));
  final out = <String, String>{};
  String? cur;
  var inline = false; // der laufende Block begann als „Name: Auftrag“ in einer Zeile
  final sep = RegExp(r'[:：]|\s[–—-]\s');
  // Kleine Modelle schreiben die Vorlage wörtlich mit: „Name: 2. Makro-Agent“ und darunter „Teilauftrag: …“
  final label = RegExp(r'^(?:name|mitglied|agent|member|teilauftrag|auftrag|aufgabe|task|assignment)\s*[:：]\s*', caseSensitive: false);
  for (final raw in _planLines(reply)) {
    final line = raw.trim().replaceAll('**', '').replaceAll('__', '').replaceFirst(lead, '').replaceFirst(label, '').replaceFirst(lead, '').trim();
    if (line.isEmpty) continue;
    // Beginnt die Zeile mit dem ganzen Namen, gilt er auch dann, wenn er selbst Doppelpunkt oder Strich enthält
    // („Trend-Scout – Technik: …“) – sonst endete der Name am ersten Trenner und niemand wäre gemeint.
    final whole = known.map((k) => (k.$1, _afterName(line, k.$2))).where((x) => x.$2 != null).firstOrNull;
    if (whole != null) {
      cur = whole.$1;
      final rest = whole.$2!;
      inline = rest.isNotEmpty;
      if (rest.isNotEmpty) out[cur] = out.containsKey(cur) ? '${out[cur]} $rest' : rest;
      continue;
    }
    final m = sep.firstMatch(line);
    final head = norm((m == null ? line : line.substring(0, m.start)).replaceAll(RegExp(r'\s*\(.*$'), ''));
    final rest = m == null ? '' : line.substring(m.end).trim();
    // beginnt die Zeile mit dem Namen eines Mitglieds (höchstens zwei Wörter Beiwerk wie „Agent“)?
    final hit = known
        .where((k) =>
            head == k.$2 ||
            (head.startsWith('${k.$2} ') && head.substring(k.$2.length).trim().split(' ').length <= 2) ||
            // lange Namen kürzt die Leitung gern ab: der Anfang des Namens reicht, wenn er eindeutig lang ist
            (head.length >= 10 && k.$2.startsWith('$head ')))
        .firstOrNull;
    if (hit != null) {
      cur = hit.$1;
      inline = rest.isNotEmpty;
      if (rest.isNotEmpty) out[cur] = out.containsKey(cur) ? '${out[cur]} $rest' : rest;
      continue;
    }
    // Einzeilige Verteilung („Name: Auftrag“): eine weitere Zeile „Fremder Name: …“ gehört niemandem im Team
    if (inline && m != null && line[m.start] != ' ' && rest.isNotEmpty && head.split(' ').length <= 3 && RegExp(r'^[A-ZÄÖÜ]').hasMatch(line) && !raw.startsWith(' ')) {
      cur = null;
      continue;
    }
    if (cur != null) out[cur] = out.containsKey(cur) ? '${out[cur]}\n$line' : line;
  }
  out.removeWhere((_, v) => v.trim().length < 4);
  if (out.isNotEmpty) return out;
  // Kein Name erkannt: Viele Modelle nummerieren einfach durch („1. …“, „2) …“) – dann gilt die Reihenfolge der Mitglieder
  final num = RegExp(r'^\s*(?:#{1,6}\s*)?(?:\*\*)?(?:Mitglied\s+|Agent\s+|Member\s+)?(\d{1,2})\s*[.):]\s*(.*)$', caseSensitive: false);
  int? at;
  final byNo = <int, String>{};
  for (final raw in reply.split('\n')) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    final m = num.firstMatch(t);
    final n = m == null ? null : int.tryParse(m.group(1)!);
    if (n != null && n >= 1 && n <= names.length && !byNo.containsKey(n - 1)) {
      at = n - 1;
      var rest = m!.group(2)!.replaceAll('**', '').trim();
      // „Name: Auftrag“ – der Teil vor dem Trenner ist der (nicht erkannte) Name
      final cut = RegExp(r'[:：]\s|\s[–—]\s').firstMatch(rest);
      if (cut != null && cut.start <= 70) rest = rest.substring(cut.end).trim();
      byNo[at] = rest;
    } else if (at != null) {
      byNo[at] = '${byNo[at]}\n${t.replaceAll('**', '')}'.trim();
    }
  }
  byNo.removeWhere((_, v) => v.trim().length < 4);
  // nur glauben, wenn die Nummern wirklich eine Verteilung sind (mindestens zwei Mitglieder)
  if (byNo.length >= 2) return {for (final e in byNo.entries) names[e.key]: e.value};
  return out;
}

/// Antwort der Leitung als Zeilen „Name: Auftrag“ – auch wenn sie eine Tabelle oder JSON geschrieben hat.
List<String> _planLines(String reply) {
  final cut = reply.indexOf(RegExp(r'[\[{]')), end = reply.lastIndexOf(RegExp(r'[\]}]'));
  if (cut >= 0 && end > cut && reply.contains('"')) {
    try {
      final out = <String>[];
      void walk(Object? j) {
        if (j is List) return j.forEach(walk);
        if (j is! Map) return;
        final text = [for (final v in j.values) if (v is String) v];
        final named = j.entries.where((e) => e.value is String && RegExp(r'^(name|mitglied|agent|member|rolle|role)$', caseSensitive: false).hasMatch('${e.key}')).firstOrNull;
        if (named != null) {
          out.add('${named.value}: ${text.where((t) => t != named.value).join(' ')}');
          return;
        }
        for (final e in j.entries) {
          e.value is String ? out.add('${e.key}: ${'${e.value}'.replaceAll('\n', ' ')}') : walk(e.value);
        }
      }

      walk(jsonDecode(reply.substring(cut, end + 1)));
      if (out.isNotEmpty) return out;
    } catch (_) {}
  }
  String row(String l) {
    if (!l.trimLeft().startsWith('|')) return l;
    if (RegExp(r'^[\s|:-]+$').hasMatch(l)) return '';
    final cells = [for (final x in l.trim().split('|')) if (x.trim().isNotEmpty && !RegExp(r'^\d+\.?$').hasMatch(x.trim())) x.trim()];
    return cells.length < 2 ? '' : '${cells.first}: ${cells.skip(1).join(' ')}';
  }

  return [for (final l in reply.split('\n')) row(l)];
}

/// Rest der Zeile, wenn sie mit dem Namen [key] (kleingeschrieben, ohne Sonderzeichen) und einem Trenner beginnt – sonst null.
String? _afterName(String line, String key) {
  var k = 0;
  final low = line.toLowerCase();
  for (var i = 0; i < low.length; i++) {
    final ch = low[i];
    final letter = RegExp(r'[a-z0-9äöüß]').hasMatch(ch);
    if (k == key.length) {
      if (letter) return null;
      // „(Systems Thinker)“ hinter dem Namen gehört dazu
      final m = RegExp(r'^(?:\s*\([^)]*\))?[\s")\]“”„»«]*(?:[:：]|\s?[–—-]\s)\s*').firstMatch(line.substring(i));
      return m == null ? null : line.substring(i + m.end).trim();
    }
    if (letter) {
      if (ch != key[k]) return null;
      k++;
    } else {
      if (k == 0) continue;
      // Sonderzeichen im Namen stehen im Schlüssel als ein Leerzeichen
      if (key[k] == ' ') k++;
    }
  }
  return null;
}

/// Zweiter Anlauf, wenn die Leitung jemanden ausgelassen hat oder seine Zeile nicht lesbar war: nur die Fehlenden,
/// durchnummeriert – Nummern verwechselt kein Modell.
String teamPlanAgainPrompt(List<(String name, String duty)> missing, String task, Map<String, String> given) => [
      'Du leitest ein Team. Diese Mitglieder haben noch keinen Teilauftrag:',
      for (var i = 0; i < missing.length; i++) '${i + 1}. ${missing[i].$1}${missing[i].$2.trim().isEmpty ? '' : ' – zuständig für: ${missing[i].$2.trim()}'}',
      '',
      'AUFTRAG AN DAS TEAM: ${task.trim()}',
      if (given.isNotEmpty) ...['', 'SCHON VERTEILT (nicht noch einmal vergeben):', for (final e in given.entries) '- ${e.key}: ${TeamRun.cut(e.value.replaceAll('\n', ' '), 160)}'],
      '',
      'Gib jedem einen eigenen, kleinen Teil des Auftrags, der zu seiner Zuständigkeit passt – nie den ganzen Auftrag. Ein bis zwei Sätze, für sich verständlich.',
      'Antworte NUR mit ${missing.length} nummerierten Zeile${missing.length == 1 ? '' : 'n'}, in dieser Reihenfolge, ohne Namen:',
      for (var i = 0; i < missing.length; i++) '${i + 1}. <Teilauftrag>',
    ].join('\n');

/// Antwort auf [teamPlanAgainPrompt]: je Nummer ein Teilauftrag. Stehen Namen davor, gelten die.
Map<String, String> parseTeamPlanAgain(String reply, List<String> missing) {
  final named = parseTeamPlan(reply, missing);
  final out = <String, String>{};
  int? at;
  for (final raw in reply.split('\n')) {
    final t = raw.trim().replaceAll('**', '');
    final m = RegExp(r'^(?:#+\s*)?(\d{1,2})\s*[.):]\s*(.*)$').firstMatch(t);
    final n = m == null ? null : int.parse(m.group(1)!);
    if (n != null && n >= 1 && n <= missing.length) {
      at = n - 1;
      out[missing[at]] = m!.group(2)!.trim();
    } else if (at != null && t.isNotEmpty) {
      out[missing[at]] = '${out[missing[at]]} $t'.trim();
    }
  }
  out.removeWhere((_, v) => v.length < 12);
  if (out.isEmpty && named.isEmpty && missing.length == 1 && reply.trim().length >= 20 && !reply.trim().contains('\n\n')) return {missing.first: reply.trim()};
  return {...out, ...named};
}

// ------------------------------------------------------------------- Widersprüche im fertigen Ergebnis

final _praise = RegExp(r'top[\s-]*\d|\bfavorit|\bempfehl|\bgewinner|\bsieger|\bbeste[nrs]?\b|\bvielversprechend|\bfavou?rite|\brecommend|\bwinner|\bbest\b', caseSensitive: false);
final _reject = RegExp(r'enttäuschung|\bflops?\b|\bverlierer|\babraten|\babzuraten|nicht\s+(?:zu\s+)?empf|\büberschätzt|finger\s+weg|\bstreichen\b|disappoint|\bloser|not\s+recommend|overrated|overhyped', caseSensitive: false);

/// Steht dasselbe unter den Empfehlungen und zugleich unter den Enttäuschungen? Das lässt sich ohne Modell finden, und
/// der Prüfer übersieht es leicht. Liefert je Fund (Name, Überschrift oben, Überschrift unten).
List<(String name, String good, String bad)> teamContradictions(String result) {
  String plain(String s) => s.replaceAll(RegExp(r'[*_`#|]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  String key(String s) => plain(s).toLowerCase().replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
  bool isHead(String l) =>
      l.startsWith('#') || RegExp(r'^\*\*[^*]+\*\*:?$').hasMatch(l) || (l.endsWith(':') && l.length < 80 && !l.startsWith(RegExp(r'[-*•|]\s')));
  // Namen in einer Zeile: „1. **Kernfusion** – …“, „| Kernfusion | 6 |“, „Kernfusion: …“
  String? item(String l) {
    var t = l.trim();
    if (RegExp(r'^[\s|:-]+$').hasMatch(t)) return null;
    final listed = RegExp(r'^(?:\||[-*•]\s|\d+[.)]\s)').hasMatch(t);
    if (!listed) return null;
    if (t.startsWith('|')) {
      final cells = [for (final x in t.split('|')) if (x.trim().isNotEmpty) x.trim()];
      t = cells.where((x) => RegExp(r'[A-Za-zÄÖÜäöü]{3}').hasMatch(x)).firstOrNull ?? '';
    }
    t = t.replaceFirst(RegExp(r'^(?:[-*•]\s+|\*\*(?=\d)|\d+[.)]\s*|\*\*)+'), '');
    final name = plain(t.split(RegExp(r'\*\*|[:：]|\s[–—-]\s|\s\(')).first).replaceFirst(RegExp(r'^\d+[.)]\s*'), '');
    return name.length >= 4 && name.split(' ').length <= 6 ? name : null;
  }

  final good = <String, (String, String)>{}; // Schlüssel → (Name, Überschrift)
  final bad = <(String, String)>[]; // (Text, in dem der Name stehen müsste; Überschrift)
  var head = '', mode = 0, since = 0;
  for (final raw in result.split('\n')) {
    final l = raw.trim();
    if (l.isEmpty) continue;
    final r = _reject.firstMatch(l);
    if (isHead(l)) {
      head = plain(l).replaceFirst(RegExp(r':$'), '');
      mode = r != null ? -1 : _praise.hasMatch(l) ? 1 : 0;
      since = 0;
      // „Größte Enttäuschung: Kernfusion“ steht ganz in der Überschrift
      if (mode == -1) bad.add((l, head));
      continue;
    }
    since++;
    if (mode == 1) {
      // „Top 3 und größte Enttäuschung: …“ in einer Zeile der Empfehlungen
      if (r != null) {
        bad.add((l.substring(r.start), plain(l.substring(0, r.end)).split(RegExp(r'[.:]')).last.trim()));
        continue;
      }
      final n = item(l);
      if (n != null && !_notAName.hasMatch(n)) good.putIfAbsent(key(n), () => (n, head));
    } else if (mode == -1 && since <= 2) {
      // im Fließtext zählt nur, womit er beginnt – „Der Resteplaner reicht dafür“ ist eine Erwähnung
      bad.add((item(l) ?? key(l).split(' ').take(4).join(' '), head));
    } else if (mode == 0 && r != null && l.length < 220) {
      final m = RegExp(r'[:：]').firstMatch(l.substring(r.start));
      if (m != null) bad.add((l.substring(r.start + m.end), plain(l.substring(0, r.start + m.start))));
    }
  }
  final out = <(String, String, String)>[];
  for (final e in good.entries) {
    if (e.key.length < 4) continue;
    final hit = bad.where((b) => ' ${key(b.$1)} '.contains(' ${e.key} ')).firstOrNull;
    if (hit != null) out.add((e.value.$1, TeamRun.cut(e.value.$2, 60), TeamRun.cut(hit.$2, 60)));
  }
  return out;
}

/// Spaltentitel und Merkmale, die keine Sache benennen
final _notAName = RegExp(r'^(technologie|technology|name|titel|thema|nr|platz|rang|rank|produkt|option|vorschlag|begründung|reife|risiko|urteil|fazit|grund|warum|quelle|kosten|preis|stand|hinweis|nächste schritte)\b', caseSensitive: false);

/// Als Mangel für die Leitung
List<String> contradictionIssues(String result) => [
      for (final (name, good, bad) in teamContradictions(result))
        '„$name“ steht unter „$good“ und zugleich unter „$bad“. Beides kann nicht stimmen: Entscheide dich nach den Beiträgen für eines und begründe es in einem Satz.',
    ];

/// Geht es im Auftrag um die eigenen Projekte? Nur dann hilft das Wissensnetz.
bool teamNeedsGraph(String text) => RegExp(
        r'wissensnetz|knowledge web|\b(?:mein|unser|my|our)\w*\s+(?:\w+\s+)?(?:projekt|produkt|app|feature|funktion|repo|webseite|website|project|product)|projekte\b|projects\b|doppelentwicklung|joint venture|github',
        caseSensitive: false)
    .hasMatch(text);

/// Was die Mitglieder davor schon erarbeitet haben – für Teams, die aufeinander aufbauen.
String teamPriorContext(List<(String name, String part)> prior, {int each = 1200}) {
  final have = [for (final p in prior) if (p.$2.trim().isNotEmpty) p];
  if (have.isEmpty) return '';
  return [
    '',
    '',
    'BISHER IM TEAM ERARBEITET (bau darauf auf und wiederhole es nicht; was dir daraus fehlt, ersetzt du durch eine Annahme):',
    for (final p in have) '### ${p.$1}\n${TeamRun.cut(p.$2.trim(), each)}',
  ].join('\n');
}

/// Name eines Mitglieds für die Anzeige: ohne führende Markdown-Zeichen („## 2. Makro“ → „2. Makro“).
String teamShownName(String name) {
  final t = name.trim().replaceFirst(RegExp(r'^[#*\s]+'), '').trim();
  return t.isEmpty ? name.trim() : t;
}

/// Rolle neben einem Namen: ohne Nummerierung („Agent 4 – Wettbewerb“ und „3. UX/UI“ → „Wettbewerb“, „UX/UI“).
String teamRoleName(String name) {
  final t = teamShownName(name);
  final r = t.replaceFirst(RegExp(r'^(?:(?:agent|skill)\s+)?\d{1,2}\s*[.:)–—-]\s*|^skill\s+', caseSensitive: false), '').trim();
  return r.length < 3 ? t : r;
}

/// Name für ein Duplikat: „Texter Kopie“, „Texter Kopie 2“ … – nie einer, den es schon gibt.
String agentCopyName(String name, Iterable<String> taken, {String word = 'Kopie'}) {
  final base = name.trim().replaceFirst(RegExp(' $word( \\d+)?\$'), '');
  final used = {for (final t in taken) t.trim().toLowerCase()};
  var out = '$base $word';
  for (var n = 2; used.contains(out.toLowerCase()); n++) {
    out = '$base $word $n';
  }
  return out;
}

/// Heutiges Datum für alle im Team – das Modell kennt von sich aus nur den Stand seines Trainings.
/// [canLookUp]: Das Mitglied hat die Websuche und soll Veränderliches damit nachschlagen.
String teamToday(DateTime now, {bool canLookUp = false, bool english = false}) {
  final d = '${now.day}.${now.month}.${now.year}';
  if (english) {
    return 'Today is $d. Your training knowledge is older than that. '
        '${canLookUp ? 'Anything that changes (market situation, prices, rates, interest, laws, products, people in office) you look up with the web search before you state it, and you give the date of the figure and the source. If the search finds nothing, say so.' : 'You cannot look anything up here.'} '
        'Never present a state from an earlier year as current: if a figure is not from a current source, write clearly from when it is and that it may be outdated.';
  }
  return 'Heute ist der $d. Dein Wissen aus dem Training ist älter. '
      '${canLookUp ? 'Alles, was sich ändert (Marktlage, Kurse, Preise, Zinsen, Gesetze, Produkte, Amtsinhaber), schlägst du mit der Websuche nach, bevor du es nennst, und gibst Stand und Quelle an. Findet die Suche nichts, sagst du das.' : 'Nachschlagen kannst du hier nicht.'} '
      'Gib nie einen Stand aus einem früheren Jahr als aktuell aus: Stammt eine Angabe nicht aus einer aktuellen Quelle, schreib deutlich dazu, von wann sie ist und dass sie veraltet sein kann.';
}

/// Briefing für ein Mitglied: die festen Eckdaten des Nutzers.
String teamBriefing(String briefing) => briefing.trim().isEmpty
    ? ''
    : '\n\nBRIEFING DES NUTZERS (gilt für jeden Auftrag an dieses Team – nutze diese Angaben, statt zu fragen oder anderes anzunehmen):\n${briefing.trim()}';

/// Rahmen für die Leitung: Briefing und gewünschtes Ergebnis – hängt am Auftrag.
String teamFrame(String briefing, String outcome) => [
      teamBriefing(briefing),
      if (outcome.trim().isNotEmpty)
        '\n\nGEWÜNSCHTES ERGEBNIS (so soll die Antwort am Ende aussehen – verteile und schreibe darauf hin; fehlt ein Teil davon, sag offen, welcher und warum):\n${outcome.trim()}',
    ].join();

/// Hat die Leitung nichts Lesbares verteilt, nimmt jedes Mitglied den ganzen Auftrag aus Sicht seiner Zuständigkeit.
/// Liefert (Kurzform für die Anzeige, voller Auftrag für das Mitglied).
(String shown, String full) teamFallbackTask(String task, String name, String duty) {
  final view = duty.trim().isEmpty ? name : duty.trim();
  return (
    'Ganzer Auftrag aus Sicht: $view',
    '${task.trim()}\n\nDein Beitrag: Was kannst du aus deiner Zuständigkeit ($view) zur Antwort auf diesen Auftrag beitragen? '
        'Liefere genau das – konkret, mit Namen und Zahlen. Was nicht zu deiner Zuständigkeit gehört, lässt du weg.'
  );
}

/// Was ein Mitglied zusätzlich zu seinem eigenen System-Prompt erfährt.
String teamMemberBrief(String teamName, String memberName, String duty, {String rights = ''}) =>
    'Du arbeitest im Team „$teamName“ als „$memberName“${duty.trim().isEmpty ? '' : ' – zuständig für: ${duty.trim()}'}. '
    'Erledige nur deinen Teilauftrag, knapp und konkret. '
    // Mitglieder können nicht nachfragen – ohne diese Zeilen kommen Rückfragen und „nicht meine Aufgabe“ statt Ergebnissen
    'Du kannst nicht nachfragen – niemand antwortet dir. Fehlen dir Angaben, triffst du vernünftige Annahmen, nennst sie in einer Zeile '
    'und lieferst trotzdem ein Ergebnis: konkrete Namen, Zahlen und eine klare Empfehlung mit Begründung. '
    'Schreib nie nur, etwas sei nicht deine Aufgabe, und verweise nicht auf andere Stellen, statt selbst zu antworten. '
    'Rate dem Nutzer nie, selbst auf einer Webseite zu suchen, zu filtern oder nachzusehen: Öffne sie mit deinen Werkzeugen und bring das Ergebnis mit. '
    'Nenne Zahlen und – wenn du etwas nachgeschlagen hast – die Quellen '
    'mit der vollständigen Adresse der genauen Seite. Was du nicht weißt oder nicht prüfen konntest, sagst du offen.'
    '${rights.isEmpty ? ' Du darfst nur nachschlagen, auch auf Webseiten – nichts senden, eintragen oder erstellen.' : ' Du darfst: $rights. Nachrichten bereitest du nur als Entwurf vor – raus gehen sie erst, wenn der Nutzer sie freigibt. Schreib in deiner Antwort, was du vorbereitet hast.'}';

/// Leitung fügt die Beiträge zu einer Antwort zusammen.
String teamMergePrompt(String task, List<(String name, String part)> parts) => [
      'Du leitest ein Team. Füge die Beiträge zu EINER Antwort für den Nutzer zusammen.',
      'AUFTRAG: ${task.trim()}',
      '',
      for (final p in parts) '### Beitrag von ${p.$1}\n${p.$2.trim().isEmpty ? '(kein Beitrag)' : p.$2.trim()}\n',
      'Der Nutzer will klare Antworten und Vorschläge. Beginne mit der Empfehlung: die konkreten Namen, Zahlen und nächsten Schritte aus den '
          'Beiträgen, danach kurz die Begründung. Rückfragen der Mitglieder reichst du nicht weiter – nenne stattdessen die Annahmen, unter denen '
          'die Empfehlung gilt, und am Ende höchstens drei Angaben, mit denen sie genauer würde. Sätze wie „konnte nichts finden“ oder '
          '„nicht meine Aufgabe“ gehören nicht in die Antwort; fehlt wirklich Entscheidendes, sag in einem Satz, was fehlt.',
      'Regeln: Beantworte den Auftrag direkt, in der Sprache des Auftrags, Du-Form, Markdown erlaubt. Nichts erfinden – nur, was in den '
          'Beiträgen steht. Widersprechen sich Beiträge, sag es und nenne beide Seiten. Doppeltes nur einmal. Quellen der Beiträge '
          'bleiben mit vollständiger Adresse erhalten. Schreib die Antwort so, dass jemand sie ohne Vorwissen versteht. '
          'Keine Einleitung über das Team.',
    ].join('\n');

/// Prüfer ohne Vorwissen: bekommt NUR Auftrag und Ergebnis – nie das Gespräch, den Plan oder die Beiträge.
String goldfishPrompt(String task, String result, {String drafts = '', DateTime? today, String wanted = ''}) => [
      'Du siehst diesen Auftrag und dieses Ergebnis zum ersten Mal. Du kennst nichts außer dem, was hier steht.',
      if (today != null)
        'Heute ist der ${today.day}.${today.month}.${today.year}. Nennt das Ergebnis einen Stand aus einem früheren Jahr als aktuell '
            '(etwa „Stand Juni ${today.year - 2}“ bei Marktlage, Kursen, Zinsen), ist das ein Mangel.',
      'AUFTRAG: ${task.trim()}',
      if (wanted.trim().isNotEmpty) 'GEWÜNSCHTES ERGEBNIS (der Nutzer erwartet genau das – jeder fehlende Teil ist ein Mangel):\n${wanted.trim()}',
      '',
      'ERGEBNIS:',
      result.trim(),
      '',
      if (drafts.trim().isNotEmpty) ...[
        'ENTWÜRFE, DIE AUF FREIGABE WARTEN (prüfe sie mit: richtiger Empfänger, Ton, vergessene Platzhalter, passt der Inhalt zum Auftrag):',
        drafts.trim(),
        '',
      ],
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
String teamRevisePrompt(String task, String result, List<String> issues, List<(String name, String part)> parts, {String found = ''}) => [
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
      if (found.isNotEmpty) 'VOM PRÜFER SELBST NACHGELESEN (daraus darfst du auch ergänzen, mit Adresse):\n$found\n',
      'Regeln: Behebe genau diese Mängel. Was die Beiträge nicht hergeben, erfindest du nicht – sag stattdessen offen, dass es offen ist. '
          'Gib NUR die verbesserte Antwort aus: kein Wort über Prüfer, Mängel, Entwurf oder was du geändert hast, und nichts über dein Training.',
    ].join('\n');

/// Zuständigkeit aus dem System-Prompt eines Agents ableiten, solange du keine eigene Zeile geschrieben hast:
/// der erste Satz ohne „Du bist ein …“, gekürzt. Leer, wenn der Prompt nichts hergibt.
String dutyFromPrompt(String systemPrompt, {int max = 90}) {
  var t = systemPrompt.replaceAll(RegExp(r'[#*_`>]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return '';
  // erster Satz
  final end = RegExp(r'[.!?](\s|$)').firstMatch(t);
  if (end != null && end.start > 12) t = t.substring(0, end.start);
  t = t
      .replaceFirst(RegExp(r'^(du bist|you are|sie sind|ich bin|rolle\s*:|role\s*:)\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^(ein|eine|einer|der|die|das|an|a|the)\s+', caseSensitive: false), '')
      .trim();
  if (t.length > max) {
    final cut = t.substring(0, max);
    final sp = cut.lastIndexOf(' ');
    t = '${sp > max * 0.6 ? cut.substring(0, sp) : cut}…';
  }
  return t.isEmpty ? '' : '${t[0].toUpperCase()}${t.substring(1)}';
}

/// „/befehl Auftrag“ zerlegen (null = kein Befehl).
(String command, String task)? teamCommandOf(String input) {
  final m = RegExp(r'^/([a-z0-9][a-z0-9-]*)\b[ \t]*([\s\S]*)$', caseSensitive: false).firstMatch(input.trim());
  return m == null ? null : (m.group(1)!.toLowerCase(), m.group(2)!.trim());
}


// ------------------------------------------------------------------- Ein Agent mit Skills (Leitung holt Rollen nach Bedarf)

/// Die Leitung entscheidet, welche Rollen dieser Auftrag wirklich braucht, und in welcher Reihenfolge.
String teamHubPrompt(String teamName, List<(String name, String duty, bool skill)> roles, String task, {Map<String, String> rights = const {}}) => [
      'Du leitest „$teamName“ und erledigst den Auftrag. Dafür kannst du Rollen heranziehen: '
          'SKILL = du arbeitest den Teil selbst nach der Anleitung dieser Rolle; AGENT = ein eigener Agent arbeitet dir zu.',
      'ROLLEN:',
      for (final r in roles)
        '- ${r.$1} (${r.$3 ? 'SKILL' : 'AGENT'})${r.$2.trim().isEmpty ? '' : ' – ${r.$2.trim()}'}${(rights[r.$1] ?? '').isEmpty ? '' : ' – darf: ${rights[r.$1]}'}',
      '',
      'AUFTRAG: ${task.trim()}',
      '',
      'Regeln: Nimm nur Rollen, ohne die das Ergebnis schlechter wäre – oft reichen ein bis drei. Reihenfolge = Reihenfolge der Arbeit; '
          'wer auf etwas aufbaut, kommt danach. Schreib je Rolle, was sie liefern soll, mit allen Angaben, die sie braucht. '
          'Soll etwas gesendet, eingetragen oder als Datei erstellt werden, gib das nur einer Rolle, die es darf.',
      'Löse den Auftrag hier noch nicht.',
      'Erste Zeile: „WARUM: “ und in einem Satz, warum du genau diese Rollen nimmst (oder keine). '
          'Danach NUR eine Zeile je Rolle: ihr Name, Doppelpunkt, was sie tun soll. Brauchst du keine Rolle, schreib statt der Rollen: KEINE',
    ].join('\n');

/// Begründung („WARUM: …“) von der Verteilung trennen.
({String why, String plan}) teamPlanReason(String reply) {
  final m = RegExp(r'^\W*(?:WARUM|WHY|BEGRÜNDUNG)\W*[:：]\W*(.+)$', caseSensitive: false, multiLine: true).firstMatch(reply);
  if (m == null) return (why: '', plan: reply);
  return (why: m.group(1)!.replaceAll('**', '').trim(), plan: reply.replaceRange(m.start, m.end, '').trim());
}

/// Leitung braucht keine Rolle („KEINE“)
bool teamNeedsNoRole(String reply) => RegExp(r'^\W*(keine( rollen?)?|none|no roles?)\W*$', caseSensitive: false).hasMatch(reply.trim());

/// Ersatz, wenn die Auswahl der Leitung nicht lesbar war: Rollen, deren Name oder Zuständigkeit zum Auftrag passt
/// (höchstens drei, die passendste zuerst). Leer = die Leitung macht es allein.
List<int> teamRolesFor(String task, List<(String name, String duty)> roles) {
  Set<String> stems(String t) => {
        for (final w in t.toLowerCase().split(RegExp(r'[^\p{L}\d]+', unicode: true)))
          if (w.length >= 5) w.substring(0, 5)
      };
  final want = stems(task);
  final hit = [
    for (var i = 0; i < roles.length; i++)
      if (stems('${roles[i].$1} ${roles[i].$2}').intersection(want).length case final n when n > 0) (i, n)
  ]..sort((a, b) => b.$2 != a.$2 ? b.$2 - a.$2 : a.$1 - b.$1);
  return [for (final h in hit.take(3)) h.$1];
}

/// Checkliste als Teil der Anleitung
String teamChecklist(List<String> checks) => checks.isEmpty
    ? ''
    : '\n\nCHECKLISTE (geh sie durch, bevor du abgibst; was nicht erfüllt ist, besserst du nach. Bleibt ein Punkt offen, sag in einer Zeile, welcher und warum):\n'
        '${[for (final c in checks) '- [ ] $c'].join('\n')}';

/// Anleitung einer Rolle, wenn die Leitung sie als Skill nutzt: derselbe Agent, dasselbe Gespräch, andere Arbeitsanweisung.
String teamRoleSkill(String name, String duty, String instructions, {String rights = ''}) => [
      '[SKILL „$name“ – für den nächsten Teil arbeitest du nach dieser Anleitung]',
      if (duty.trim().isNotEmpty) 'Wofür: ${duty.trim()}',
      if (instructions.trim().isNotEmpty) 'Anleitung:\n${instructions.trim()}',
      '',
      'Du bist weiterhin dieselbe Leitung und kennst alles, was in diesem Gespräch schon erarbeitet wurde – nutze es und wiederhole es nicht. '
          'Erledige jetzt nur den genannten Teil, konkret, mit Namen, Zahlen und (wenn nachgeschlagen) Quellen mit vollständiger Adresse. '
          'Frag nicht nach: Fehlt eine Angabe, triff eine vernünftige Annahme und nenne sie. Was du nicht prüfen konntest, sagst du offen. '
          'Schick den Nutzer nie selbst auf eine Webseite zum Suchen.',
      rights.isEmpty
          ? 'Du darfst dabei nur nachschlagen – nichts senden, eintragen oder erstellen.'
          : 'Du darfst dabei: $rights. Nachrichten sind Entwürfe – sie gehen erst raus, wenn der Nutzer sie freigibt.',
    ].join('\n');

/// Durchgehendes Gespräch der Leitung: Auftrag, dann jeder fertige Teil. Ältere Teile werden gekürzt, wenn es zu lang wird.
List<(bool user, String text)> teamHubHistory(String task, Iterable<TeamSeat> done, {int maxChars = 14000}) {
  final parts = [for (final s in done) if (s.hasReport) s];
  if (parts.isEmpty) return const [];
  final last = parts.length - 1;
  final total = parts.fold<int>(0, (n, s) => n + s.result.length);
  final each = total <= maxChars ? maxChars : (maxChars * 0.6 / parts.length).floor();
  return [
    (true, 'AUFTRAG (gesamt): ${task.trim()}'),
    (false, 'Verstanden. Ich arbeite ihn Schritt für Schritt ab.'),
    for (var i = 0; i < parts.length; i++) ...[
      (true, '${parts[i].skill ? 'Nächster Teil' : 'Zuarbeit von Agent'} „${parts[i].name}“: ${parts[i].task}'),
      // der letzte Teil darf länger bleiben – darauf wird meist aufgebaut
      (false, TeamRun.cut(parts[i].result.trim(), i == last ? each * 2 : each)),
    ],
  ];
}
