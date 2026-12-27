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

class TeamMember {
  TeamMember({required this.profileId, this.duty = '', this.costume = '', List<String>? can}) : can = can ?? [];
  final String profileId;

  /// Freigeschaltete Rechte (TeamRight.id): mail, whatsapp, calendar, files. Leer = nur nachschlagen.
  final List<String> can;

  /// Wofür dieses Mitglied im Team zuständig ist (eine Zeile) – danach verteilt die Leitung.
  String duty;

  /// Kostüm der Figur (Schlüssel aus junelsCostumes); leer = eines nach der Reihenfolge.
  String costume;

  Map<String, Object> toJson() =>
      {'profile': profileId, if (duty.isNotEmpty) 'duty': duty, if (costume.isNotEmpty) 'costume': costume, if (can.isNotEmpty) 'can': can};
  factory TeamMember.fromJson(Map<String, dynamic> j) => TeamMember(
        profileId: '${j['profile'] ?? ''}',
        duty: '${j['duty'] ?? ''}',
        costume: '${j['costume'] ?? ''}',
        can: [for (final x in (j['can'] as List? ?? const [])) if (TeamRight.byId('$x') != null) '$x'],
      );
}

class AgentTeam {
  AgentTeam({required this.id, required this.name, this.slug = '', List<TeamMember>? members, this.review = true, this.lastRun, this.lastTask = '', this.leadId = ''})
      : members = members ?? [];

  /// Wer leitet: Kennung eines Agent-Profils – sein System-Prompt gilt beim Verteilen, Zusammenfügen und Nachbessern.
  /// Leer = Belvin selbst (ohne eigenes Profil).
  String leadId;

  /// Kopie mit neuem Namen: gleiche Mitglieder, Zuständigkeiten, Rechte und Leitung – ohne den letzten Lauf.
  AgentTeam clone(String id, String name) => AgentTeam(
        id: id,
        name: name,
        members: [for (final m in members) TeamMember(profileId: m.profileId, duty: m.duty, costume: m.costume, can: [...m.can])],
        review: review,
        leadId: leadId,
      )
        ..chain = chain
        ..briefing = briefing
        ..outcome = outcome;

  static const maxMembers = 8;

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

  /// Gewünschtes Ergebnis: was am Ende herauskommen soll („fünf Titel mit ISIN, Begründung, Risiko, Kosten“).
  String outcome = '';
  DateTime? lastRun;
  String lastTask;

  /// Verlauf der Aufträge, neuester zuerst (höchstens [maxHistory]) – wird mit dem Team abgeglichen, damit Team-Karte
  /// und Verlauf auf allen Geräten denselben Stand zeigen. Das volle Ergebnis steht jeweils im Chat des Auftrags.
  final List<Map<String, dynamic>> history = [];
  static const maxHistory = 20;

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
        if (briefing.trim().isNotEmpty) 'briefing': briefing.trim(),
        if (outcome.trim().isNotEmpty) 'outcome': outcome.trim(),
        if (leadId.isNotEmpty) 'lead': leadId,
        // ältere Fassungen der App lesen nur „last“
        if (history.isNotEmpty) 'last': _withReports(history.first, 0),
        if (history.isNotEmpty)
          'history': [
            for (var i = 0; i < history.length; i++)
              // nur der neueste Lauf trägt das lange Ergebnis mit – die älteren gekürzt (voll im Chat)
              // Zwischenberichte: bei den letzten drei Aufträgen voll, davor gekürzt
              i == 0 ? history[i] : {..._withReports(history[i], i < 3 ? 6000 : 1200), 'result': TeamRun.cut('${history[i]['result'] ?? ''}', 1500)},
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
        ..chain = j['chain'] != false
        ..briefing = '${j['briefing'] ?? ''}'
        ..outcome = '${j['outcome'] ?? ''}'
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
  TeamSeat(this.profileId, this.name);
  final String profileId;
  final String name;

  /// wartet | arbeitet | fertig | frei (hat diesmal keinen Teilauftrag) | fehler
  String state = 'wartet';
  String task = '';

  /// Zwischenbericht: der Beitrag dieses Mitglieds, sobald es fertig ist
  String result = '';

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
  final String teamId;
  final String task;
  final List<TeamSeat> seats;
  TeamPhase phase = TeamPhase.plan;

  /// Urteil des Prüfers ohne Vorwissen
  String understood = '';
  List<String> issues = const [];
  bool fixed = false;
  String result = '';
  DateTime started = DateTime.now();
  DateTime? finished;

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
          for (final s in seats) {'p': s.profileId, 'n': s.name, 's': s.state == 'arbeitet' || s.state == 'wartet' ? 'fehler' : s.state, if (s.task.isNotEmpty) 't': _cut(s.task, 400), if (s.hasReport) 'r': _cut(s.result.trim(), 6000), if (s.note.isNotEmpty) 'e': _cut(s.note, 300)}
        ],
        if (understood.isNotEmpty) 'understood': _cut(understood, 600),
        if (issues.isNotEmpty) 'issues': [for (final i in issues) _cut(i, 300)],
        if (fixed) 'fixed': true,
        'result': _cut(result, 6000),
        'started': started.toIso8601String(),
        'finished': (finished ?? DateTime.now()).toIso8601String(),
        if (device.isNotEmpty) 'device': device,
        if (chatId.isNotEmpty) 'chat': chatId,
      };

  static TeamRun? fromJson(String teamId, Map<String, dynamic>? j) {
    if (j == null) return null;
    final r = TeamRun(
        teamId,
        '${j['task'] ?? ''}',
        [
          for (final s in (j['seats'] as List? ?? const []))
            TeamSeat('${(s as Map)['p'] ?? ''}', '${s['n'] ?? ''}')
              ..state = '${s['s'] ?? 'frei'}'
              ..task = '${s['t'] ?? ''}'
              ..result = '${s['r'] ?? ''}'
              ..note = '${s['e'] ?? ''}',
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
      ..device = '${j['device'] ?? ''}'
      ..chatId = '${j['chat'] ?? ''}';
    r.started = DateTime.tryParse('${j['started']}') ?? r.started;
    r.finished = DateTime.tryParse('${j['finished']}') ?? r.started;
    return r;
  }
}

/// Bericht, wenn ein Lauf nicht fertig wurde: warum, wie weit er kam, wer was geliefert hat – und was schon vorliegt.
String teamStopReport(TeamRun run, {required bool stopped, required String reason, bool english = false}) {
  final phase = switch (run.phase) {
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
  for (final raw in reply.split('\n')) {
    final line = raw.trim().replaceAll('**', '').replaceAll('__', '').replaceFirst(lead, '').replaceFirst(label, '').replaceFirst(lead, '').trim();
    if (line.isEmpty) continue;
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
