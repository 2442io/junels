// UX-Bilder aller Seiten in Handy-Größe (test/ux/*.png) – zum Prüfen von Aufbau und Bedienbarkeit.
// Läuft im Build: flutter test test/help_screenshots_test.dart --update-goldens

// ignore_for_file: depend_on_referenced_packages

import 'package:offline_agent/l10n.dart';
import 'package:offline_agent/state/agent_maker.dart';
import 'package:offline_agent/state/standup.dart';
import 'package:offline_agent/state/standup_talk.dart';
import 'package:offline_agent/ui/standup_page.dart';
import 'package:offline_agent/ui/agent_maker_sheet.dart';
import 'package:offline_agent/ui/day_thread.dart';
import 'package:offline_agent/ui/agent_team_page.dart';
import 'package:offline_agent/data/agent_face.dart';
import 'package:offline_agent/ui/team_wheel.dart';
import 'package:offline_agent/ui/markdown_lite.dart';
import 'package:offline_agent/state/agent_teams.dart';
import 'dart:async';
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/painting.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_agent/ui/conversation_page.dart';
import 'package:offline_agent/state/conversation_mode.dart';
import 'package:offline_agent/state/guide.dart';
import 'package:offline_agent/ui/team_page.dart';
import 'package:offline_agent/ui/browser_panel.dart' show SoftBrowserBar;
import 'package:offline_agent/ui/quick_menu.dart' show menuGroups;
import 'package:offline_agent/ui/quick_nav.dart' show QuickFabLayer;
import 'package:offline_agent/ui/quick_sheet.dart' show QuickSheet, nextThings;
import 'package:offline_agent/ui/next_card.dart' show showUpdateNotice;
import 'package:offline_agent/ui/nav.dart' show ShellControls, ShellObserver;
import 'package:offline_agent/data/models.dart';
import 'package:offline_agent/state/app_controller.dart';
import 'package:offline_agent/state/duplex_voice.dart';
import 'package:offline_agent/state/menu_hint.dart';
import 'package:offline_agent/state/app_scope.dart';
import 'package:offline_agent/state/notifications.dart';
import 'package:offline_agent/ui/change_view.dart';
import 'package:offline_agent/ui/job_panel.dart';
import 'package:offline_agent/ui/first_task.dart';
import 'package:offline_agent/state/update_service.dart';
import 'package:offline_agent/state/meeting_notes.dart';
import 'package:offline_agent/ui/timeline_page.dart';
import 'package:offline_agent/ui/sidebar.dart';
import 'package:offline_agent/ui/documents_page.dart';
import 'package:offline_agent/ui/skills_page.dart';
import 'package:offline_agent/ui/chat_view.dart' show ChatView, runReportExpanded;
import 'package:offline_agent/state/skills.dart';
import 'package:offline_agent/ui/device_page.dart';
import 'package:offline_agent/ui/sync_page.dart';
import 'package:offline_agent/ui/notify_settings_page.dart';
import 'package:offline_agent/ui/mcp_page.dart';
import 'package:offline_agent/ui/mcp_serve_page.dart';
import 'package:offline_agent/ui/connections_page.dart';
import 'package:offline_agent/ui/apps_page.dart';
import 'package:offline_agent/ui/designs_page.dart';
import 'package:offline_agent/ui/backup_page.dart';
import 'package:offline_agent/ui/setups_page.dart';
import 'package:offline_agent/ui/update_page.dart';
import 'package:offline_agent/ui/self_test_page.dart';
import 'package:offline_agent/ui/monitor_page.dart';
import 'package:offline_agent/ui/flows_page.dart';
import 'package:offline_agent/ui/help_page.dart';
import 'package:offline_agent/ui/junels_figure.dart';
import 'package:offline_agent/ui/home_shell.dart';
import 'package:offline_agent/ui/team_results_page.dart';
import 'package:offline_agent/state/team_check.dart';
import 'package:offline_agent/ui/mac_sidebar.dart';
import 'package:offline_agent/state/app_control.dart' show AllowedApp;
import 'package:offline_agent/ui/area_page.dart';
import 'package:offline_agent/ui/device_control_page.dart';
import 'package:offline_agent/ui/mac_control_page.dart';
import 'package:offline_agent/ui/guide_stage.dart';
import 'package:offline_agent/ui/board_view.dart';
import 'package:offline_agent/ui/today_view.dart';
import 'package:offline_agent/ui/internet_menu.dart';
import 'package:offline_agent/ui/profile_picker.dart';
import 'package:offline_agent/ui/top_notice.dart';
import 'package:offline_agent/ui/knowledge_page.dart';
import 'package:offline_agent/ui/settings_page.dart';
import 'package:offline_agent/ui/system_check.dart';
import 'package:offline_agent/ui/tasks_page.dart';
import 'package:offline_agent/ui/theme.dart';
import 'package:offline_agent/ui/watchlist_page.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'demo_en.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => '$dir/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$dir/docs';
  @override
  Future<String?> getTemporaryPath() async => '$dir/tmp';
  @override
  Future<String?> getApplicationCachePath() async => '$dir/cache';
  @override
  Future<String?> getLibraryPath() async => '$dir/lib';
  @override
  Future<String?> getDownloadsPath() async => '$dir/dl';
}

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (!File(f).existsSync()) {
      // ignore: avoid_print
      print('Schrift fehlt: $f');
      continue;
    }
    l.addFont(File(f).readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await l.load();
}

String? _flutterRoot() {
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null && env.isNotEmpty) return env;
  // flutter test läuft mit dem Dart aus <flutter>/bin/cache/dart-sdk
  final exe = Platform.resolvedExecutable;
  final i = exe.indexOf('/bin/cache/');
  return i > 0 ? exe.substring(0, i) : null;
}

late AppController app;

/// Beispieltext in der eingestellten Sprache (Bilder für die Webseite gibt es auf Deutsch und Englisch)
String _t(String de) => appLang == 'en' ? (demoEn[de] ?? de) : de;

/// Beispielbilder für Karten (test/assets/demo/*.jpg)
String _img(String n) => '${Directory.current.path}/test/assets/demo/$n.jpg';

ChatEntry _a(String text, {List<StepLog>? steps, String? via, int ms = 4200, List<Map<String, String>>? cards}) =>
    ChatEntry(role: 'assistant', text: text, steps: steps, via: via, durationMs: ms, tokensPerSecond: 38.4, cards: cards);

const _demoAgents = [
  ('shot-a', 'Recherche', 'Sucht Quellen und vergleicht'),
  ('shot-b', 'Markt', 'Prüft, wofür Familien zahlen'),
  ('shot-c', 'Technik', 'Schätzt Aufwand und Risiken'),
  ('shot-d', 'Texte', 'Schreibt das Ergebnis verständlich'),
  ('shot-e', 'Alltag', 'Denkt aus Sicht einer Familie'),
  ('shot-f', 'Gegenprobe', 'Sucht Schwächen im Vorschlag'),
  ('shot-g', 'Delphi-Methode', 'Sammelt Einschätzungen, bis sie sich annähern'),
];

/// Auftrag wie im echten Leben: acht Mitglieder, eine Tabelle und ein Widerspruch
void _futureDemo({bool running = false}) {
  const who = [('fu-1', 'Technik-Scout', 'Bewertet den technologischen Reifegrad'), ('fu-2', 'Markt', 'Prüft Zahlungsbereitschaft und Kostenkurven'), ('fu-3', 'Regulierung', 'Findet rechtliche Hürden'),
    ('fu-4', 'Wettbewerb', 'Schaut, wer weltweit daran forscht'), ('fu-5', 'Zweitrundeneffekte', 'Denkt 10 bis 15 Jahre voraus'), ('fu-6', 'Red Team', 'Sucht Hype-Signale und gescheiterte Vorläufer'),
    ('fu-7', 'Delphi-Methode', 'Sammelt Einschätzungen, bis sie sich annähern'), ('fu-8', 'Zukunftsrad', 'Leitet Folgen aus Folgen ab')];
  final t = AgentTeam(id: 'future', name: '2442_Future_Team')..way = TeamWay.mixed;
  for (final (id, name, duty) in who) {
    if (!app.profiles.any((p) => p.id == id)) app.profiles.add(AgentProfile(id: id, name: name, systemPrompt: 'Du bist $name.'));
    t.add(id, duty: duty);
  }
  t.members[6].asSkill = t.members[7].asSkill = true;
  TeamRun run(String id) {
    final r = TeamRun('future', 'Nenne mir deine Top 3 Favoriten der Zukunftstechnologien und die größte Enttäuschung', [for (final (id, name, _) in who) TeamSeat(id, name, skill: id == 'fu-7' || id == 'fu-8')], id: id)..way = TeamWay.mixed;
    for (var i = 0; i < 8; i++) {
      final done = !running || i < 2;
      r.seats[i]
        ..task = '${who[i].$3} der genannten Technologien.'
        ..state = done ? 'fertig' : (i == 2 ? 'arbeitet' : 'wartet')
        ..order = i + 1
        ..ms = done ? 480000 : 0
        ..result = done ? 'Mein Beitrag zu den drei Technologien.\n\n- Punkt eins\n- Punkt zwei' : '';
    }
    return r..started = DateTime.now().subtract(const Duration(minutes: 81));
  }

  if (running) {
    app.teamBoard.run = run('fu-live')..phase = TeamPhase.work;
  } else {
    t.addRun((run('fu-run')
          ..finished = DateTime.now()
          ..phase = TeamPhase.done
          ..fixed = true
          ..understood = 'Drei Technologien mit Reife und Markt, dazu eine Enttäuschung.'
          ..issues = ['Reifegrad ohne Quelle', 'Markt für Kernfusion nur geschätzt']
          ..result = '### Top 3 Favoriten\n\n| | Technologie | Reifegrad (TRL 1–9) | Markt (1–10) |\n|---|---|---|---|\n| 1 | **Künstliche Intelligenz** | 8 bis 9 | 9 |\n| 2 | **Kernfusion** | 6 bis 7 | 7 |\n| 3 | **Krebsforschung** | 7 bis 8 | 8 |\n\n'
              '**Künstliche Intelligenz**\nBereits weit verbreitet, in Forschung und Industrie im Einsatz.\n\n### Größte Enttäuschung: Kernfusion\nSeit Jahrzehnten angekündigt, noch kein Kraftwerk am Netz.')
        .toJson());
  }
  app.teams.teams
    ..removeWhere((x) => x.id == 'future')
    ..add(t);
}

/// Ein Team mit Ziel und zwei Standups: eines mit Stimme, eines still (von heute früh)
AgentTeam _standupDemo() {
  const who = [('su-1', 'Recherche', 'Sucht und vergleicht'), ('su-2', 'Texte', 'Schreibt, was Kunden lesen'), ('su-3', 'Technik', 'Baut die App'), ('su-4', 'Prüfung', 'Prüft ohne Vorwissen')];
  final faces = [for (final v in ['anna', 'paul', 'vera', 'george']) agentPeople.firstWhere((p) => p.voice == v, orElse: () => agentPeople.first)];
  final t = AgentTeam(id: 'su', name: _t('Produkt-Team'))..goal = TeamGoal(what: _t('Die Rezept-App ist fertig und in beiden Stores veröffentlicht.'), done: _t('100 Familien nutzen sie jede Woche.'), until: DateTime(DateTime.now().year, 12, 28));
  for (final (i, (id, name, duty)) in who.indexed) {
    app.profiles
      ..removeWhere((p) => p.id == id)
      ..add(AgentProfile(id: id, name: _t(name), systemPrompt: 'Du bist $name.')
        ..face = faces[i]
        ..faceOk = true);
    t.add(id, duty: _t(duty));
  }
  final now = DateTime.now();
  TeamRun run(String id, Standup s, DateTime at) => TeamRun('su', 'Standup', [for (final (id, name, _) in who) TeamSeat(id, _t(name))..state = 'fertig'..result = 'x'], id: id)
    ..standup = s
    ..started = at
    ..finished = at
    ..phase = TeamPhase.done;
  Map<String, StandupReport> reports() => {
        'su-1': StandupReport(say: _t('Ich habe drei Rezept-Apps verglichen. Nur eine kann Einkaufslisten teilen. Heute sehe ich mir die Preise an.'), done: [_t('Vergleich von drei Rezept-Apps')], today: [_t('Preise vergleichen')]),
        'su-2': StandupReport(say: _t('Der Text für die Startseite ist fertig, in zwei Fassungen. Ich mache weiter, sobald du eine auswählst.'), question: _t('Welche Fassung nehmen wir?'), options: [_t('Kurz und direkt'), _t('Mit Geschichte')]),
        'su-3': StandupReport(say: _t('Seit gestern gab es für mich keinen Auftrag.')),
        'su-4': StandupReport(say: _t('Beim Vergleich fehlte für einen Preis die Quelle.'), need: _t('Link zur Preisliste')),
      };
  final voice = Standup(voice: true, goal: t.goal.what)
    ..ms = 184000
    ..seen = true
    ..reports.addAll(reports())
    ..stand = _t('Die App ist zur Hälfte fertig. Es fehlen noch die Preise und die Startseite.')
    ..decided.add((_t('Welche Fassung nehmen wir?'), _t('Kurz und direkt'), 'su-2'))
    ..orders.addAll([StandupItem(_t('Nutzung ohne Internet prüfen'), who: 'su-1'), StandupItem(_t('Startseite fertigstellen'), who: 'su-2')])
    ..todos.add(StandupItem(_t('Link zur Preisliste'), who: 'su-4'));
  final r = reports();
  voice.talk.addAll([
    StandupLine('su-1', r['su-1']!.say),
    StandupLine('du', _t('Anna, schau auch, ob man die Apps ohne Internet nutzen kann.'), mark: _t('Auftrag für Anna notiert')),
    StandupLine('su-1', _t('Mach ich. Ist notiert.')),
    StandupLine('su-2', r['su-2']!.say),
    StandupLine('du', _t('Die kurze, bitte.'), mark: _t('Entschieden: Kurz und direkt')),
    StandupLine('su-3', r['su-3']!.say),
    StandupLine('su-4', '${r['su-4']!.say} ${_t('Schick mir bitte den Link zur Preisliste.')}'),
    StandupLine('lead', voice.stand),
  ]);
  t
    ..addRun(run('su-voice', voice, now.subtract(const Duration(days: 1, hours: 1))).toJson())
    ..addRun(run('su-still', Standup(goal: t.goal.what)..reports.addAll(reports())..stand = voice.stand, DateTime(now.year, now.month, now.day, 0, 1)).toJson());
  app.teams.teams
    ..removeWhere((x) => x.id == 'su')
    ..add(t);
  app.teamBoard.run = null;
  return t;
}

StandupTalk? _suTalk;

/// Gespräch ohne Ton, an einer bestimmten Stelle
StandupTalk _suAt(String where) {
  final t = _standupDemo();
  final h = t.history.firstWhere((h) => h['id'] == (where == 'fertig' ? 'su-voice' : 'su-still'));
  final k = StandupTalk(app, t, run: TeamRun.fromJson('su', h), sound: false);
  final r = k.run!.standup!.reports;
  switch (where) {
    case 'spricht':
      k
        ..phase = TalkPhase.speak
        ..cur = 0
        ..text = r['su-1']!.say
        ..spoken = 88;
    case 'notiert':
      k
        ..phase = TalkPhase.noted
        ..cur = 0
        ..notes = 1
        ..you = _t('Schau auch, ob man die Apps ohne Internet nutzen kann.')
        ..text = _t('Mach ich. Ist notiert.')
        ..note = _t('Auftrag für Anna notiert');
      k.standup.orders.add(StandupItem(_t('Nutzung ohne Internet prüfen'), who: 'su-1'));
    case 'wahl':
      k
        ..phase = TalkPhase.decide
        ..cur = 1
        ..notes = 1
        ..heard.add(0)
        ..text = r['su-2']!.say;
    case 'ziel':
      k
        ..phase = TalkPhase.goalCheck
        ..draft = TeamGoal(what: _t('Die Rezept-App ist bis Ende Februar im Store.'))
        ..text = _t('Ich habe verstanden: Die Rezept-App ist bis Ende Februar im Store. Soll ich das als Ziel speichern?');
    default:
      k.phase = TalkPhase.done;
  }
  return _suTalk = k;
}

/// Ergebnisse eines Teams: zwei Versionen mit Punkten und ein ungeprüfter Auftrag
void _teamDemo({List<String> why = const [
  'Alle drei Vorschläge gehen auf Familien ein.',
  'Zwei Zahlen haben keine Fundstelle.',
  'Der Wochenplan steht schon auf der eigenen Seite.',
  'Schritte und Aufwand sind genannt.',
  'Kurz und ohne Fachwörter.',
]}) {
  TeamCheck k(int day, List<int> n, {List<String>? ex, List<String>? le, List<String>? iss}) => TeamCheck(
      at: DateTime(2026, 12, day, 18, 20),
      marks: {for (var i = 0; i < 5; i++) teamMarks[i].$1: (n[i], _t(why[i]))},
      exists: [for (final x in ex ?? const <String>[]) _t(x)], learn: [for (final x in le ?? const <String>[]) _t(x)], issues: [for (final x in iss ?? const <String>[]) _t(x)], looked: ['https://example.com/a', 'https://example.com/b', 'https://example.org/c'], claims: 12, proven: 9);
  Map<String, dynamic> r(String id, String root, int v, int day, String task, String res, [TeamCheck? c]) => {
        'id': id, 'root': root, 'v': v, 'task': _t(task), 'result': _t(res), 'started': DateTime(2026, 12, day, 18).toIso8601String(), 'finished': DateTime(2026, 12, day, 18, 9).toIso8601String(),
        'seats': [
          for (final (i, (id, name, task)) in _demoAgents.indexed)
            {'p': id, 'n': _t(name), 's': 'fertig', if (id == 'shot-g') 'k': true, 't': _t(task), 'r': _t('Bericht'), 'o': i + 1, 'ms': 41000 + 9000 * i},
        ],
        'sources': [['example.com', 'https://example.com/a']],
        if (c != null) 'checks': [c.toJson()],
      };
  const task = 'Welche neuen Funktionen braucht unser Rezept-Planer, damit Familien ihn täglich nutzen?';
  final t = AgentTeam(id: 'shot-team', name: _t('Produkt'))..way = TeamWay.mixed;
  for (final (id, name, duty) in _demoAgents) {
    if (!app.profiles.any((p) => p.id == id)) app.profiles.add(AgentProfile(id: id, name: _t(name), systemPrompt: 'Du bist $name.'));
    t.add(id, duty: _t(duty));
  }
  t.members.last.asSkill = true;
  t
    ..addRun(r('s1', 's1', 1, 27, task, '## Empfehlung\n1. Einkaufsliste aus Rezepten\n2. Wochenplan mit Vorschlägen\n3. Bewertung nach jedem Essen', k(27, [6, 5, 2, 7, 8], ex: ['Einkaufsliste aus Rezepten – schon auf example.com/a'], iss: ['Preise der Mitbewerber fehlen'])))
    ..addRun(r('s3', 's3', 1, 28, 'Name und Slogan für die Rezept-App', '## Vorschlag\nDrei Namen mit Begründung.'))
    ..addRun(r('s2', 's1', 2, 29, task, '## Empfehlung\n1. Resteplaner: Was heute weg muss\n2. Wochenplan mit Vorschlägen\n3. Kinder stimmen über das Essen ab', k(29, [8, 7, 7, 8, 9], ex: ['Wochenplan mit Vorschlägen – schon auf example.com/a'], le: ['Beispiel-Anbieter: teilt den Plan mit der ganzen Familie (https://example.org/c)'], iss: ['Aufwand für den Resteplaner ist nur geschätzt'])));
  app.teams.teams.add(t);
}

/// Webseite für die Bilder vom Begleiten: ein erfundener Ticket-Shop. Belvin hat das Formular ausgefüllt und wählt gerade
/// eine Verbindung. Umrandung und Zeiger sehen aus wie in der App (browserPointJs).
Widget _ticketPage() {
  const ink = Color(0xFF1C2430), soft = Color(0xFF566170), line = Color(0xFFD5DAE1), brand = Color(0xFF1F5FA8), mark = Color(0xFF34D399);
  Text t(String s, double size, {FontWeight w = FontWeight.w400, Color c = ink}) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: size, fontWeight: w, color: c));
  Widget field(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          t(_t(label), 12.5, c: soft),
          const SizedBox(height: 5),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: line, width: 1.5)),
            child: t(_t(value), 15, w: FontWeight.w500),
          ),
        ]),
      );
  Widget trip(String from, String to, String note, String price, {bool on = false}) => Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.fromLTRB(18, 11, 14, 11),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              t('$from – $to', 19, w: FontWeight.w700),
              const SizedBox(height: 3),
              t(_t(note), 13.5, c: soft),
            ]),
          ),
          t(_t(price), 19, w: FontWeight.w700),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? mark : Colors.transparent, width: 3)),
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(8)),
                child: t(_t('Auswählen'), 14.5, w: FontWeight.w600, c: Colors.white),
              ),
              if (on) const Positioned(left: 58, top: 22, child: SizedBox(width: 34, height: 34, child: CustomPaint(painter: _CursorPainter()))),
            ]),
          ),
        ]),
      );
  return ColoredBox(
    color: const Color(0xFFF1F4F8),
    child: Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: brand,
          padding: const EdgeInsets.fromLTRB(28, 15, 28, 15),
          child: Row(children: [
            const Icon(Icons.train, color: Colors.white, size: 24),
            const SizedBox(width: 10),
            t('Talbahn', 20, w: FontWeight.w700, c: Colors.white),
            const Spacer(),
            for (final m in const ['Tickets', 'Fahrplan', 'Angebote', 'Anmelden']) Padding(padding: const EdgeInsets.only(left: 22), child: t(_t(m), 14, w: FontWeight.w500, c: Colors.white)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            t(_t('Tickets suchen'), 25, w: FontWeight.w700),
            const SizedBox(height: 14),
            Row(children: [field('Von', 'Wien'), const SizedBox(width: 14), field('Nach', 'Salzburg')]),
            const SizedBox(height: 12),
            Row(children: [field('Hinfahrt', 'Fr, 8. Jänner, ab 7:00'), const SizedBox(width: 14), field('Reisende', '2 Erwachsene')]),
            const SizedBox(height: 24),
            t(_t('3 Verbindungen am Freitag'), 17, w: FontWeight.w700),
            const SizedBox(height: 12),
            trip('7:30', '9:52', 'direkt, 2 Std 22 Min', '59,80 €'),
            trip('8:08', '10:44', 'direkt, 2 Std 36 Min', '39,80 €', on: true),
            trip('8:30', '10:52', 'direkt, 2 Std 22 Min', '59,80 €'),
          ]),
        ),
      ]),
      Positioned(
        left: 0,
        right: 0,
        bottom: 16,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(color: const Color(0xE0111827), borderRadius: BorderRadius.circular(99)),
            child: t('Belvin · ${_t('wählt die günstigste Verbindung')}', 13, w: FontWeight.w600, c: Colors.white),
          ),
        ),
      ),
    ]),
  );
}

/// Belvins Zeiger im Browser (gleiche Form wie in browser_visual.dart)
class _CursorPainter extends CustomPainter {
  const _CursorPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Path()
      ..moveTo(4, 2)
      ..relativeLineTo(15, 9.5)
      ..relativeLineTo(-6.6, 1.2)
      ..relativeLineTo(3.9, 7.3)
      ..relativeLineTo(-2.9, 1.5)
      ..relativeLineTo(-3.9, -7.3)
      ..lineTo(4, 19)
      ..close();
    canvas
      ..drawShadow(p, const Color(0xFF000000), 2, true)
      ..drawPath(p, Paint()..color = const Color(0xFF111827))
      ..drawPath(p, Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.6);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => false;
}

/// Laufende Begleitung für die Bilder der Webseite
void _guideChat() {
  if (app.conversations.any((c) => c.id == 'c8g')) return;
  app.conversations.removeWhere((c) => c.id == 'c8');
  app.conversations.insert(
      0,
      Conversation(id: 'c8g', title: _t('Zugtickets'))
        ..updated = DateTime.now()
        ..guide = _guideDemo().toJson()
        ..entries.addAll([
          ChatEntry(role: 'user', text: _t('/begleiten Such mir zwei Zugtickets nach Salzburg, Freitag um 8, möglichst günstig')),
          ChatEntry(role: 'assistant', text: _t('Um 8:08 Uhr kosten zwei Tickets 39,80 €, das ist 20 € günstiger als die anderen. Ich wähle sie aus und frage dich, bevor ich buche.')),
        ]));
  app.running = true;
  app.runningConvId = 'c8g';
}

/// Ein Jahr voller Sachen für den Zeitlauf
void _timelineDemo() {
  if (app.feed.entries.any((e) => e.originId == 'flow:tn')) return;
  final n = DateTime.now();
  DateTime day(int back, int h, [int m = 0]) => DateTime(n.year, n.month, n.day - back, h, m);
  app.feed.entries.removeWhere((e) => e.originId != 'job:demo-job');
  app.webJobs.jobs.removeWhere((j) => j.id == 'demo-job');
  app.feed.entries.clear();
  void run(String origin, String id, DateTime t, String text, int sources) => app.feed.entries.add(ChatEntry(role: 'assistant', origin: origin, originId: id, time: t, text: _t(text),
      sources: [for (final u in ['derstandard.at', 'heise.de', 'orf.at', 'theverge.com'].take(sources)) SourceRef('web', u, 'https://$u/artikel')]));
  for (var d = 40; d >= 0; d--) {
    run(_t('⚙ Tägliche Tech-News'), 'flow:tn', d == 0 ? n.subtract(const Duration(minutes: 40)) : day(d, 7),
        d == 0 ? '1. **Neue Regeln für KI-Chips** in der EU\n2. Browser bekommt eingebauten Assistenten\n3. Akkus laden in zehn Minuten\n4. Freies Sprachmodell für Handys\n5. Update schließt Lücke in Routern' : 'Fünf Meldungen aus der Technik.', 4);
    if (d % 3 == 1) run(_t('⚙ nvidia Aktien'), 'flow:nv', day(d, 16, 46), 'Kurs unter Druck nach neuem Ranking der KI-Aktien.', 3);
  }
  run(_t('👁 Preis-Wächter: Fernseher'), 'watch:tv', n.subtract(const Duration(minutes: 70)), 'Das Modell mit 55 Zoll ist um 40 € günstiger.', 1);
  app.feed.entries.sort((a, b) => a.time.compareTo(b.time));
  app.settings
    ..feedSeen = day(1, 8)
    ..feedRead = {};
  // Die übrigen Beispiel-Chats über die letzten Stunden verteilen
  for (final (i, c) in app.conversations.where((c) => c.id != AppController.feedId).toList().indexed) {
    if (n.difference(c.updated) < const Duration(hours: 1)) c.updated = n.subtract(Duration(minutes: 25 + i * 34));
    final seen = c.seen;
    if (seen != null && seen.isBefore(c.updated)) c.seen = c.updated;
  }
  void chat(String id, String title, String text, DateTime t) => app.conversations.add(Conversation(id: id, title: _t(title), updated: t, seen: t)
    ..entries.addAll([ChatEntry(role: 'user', text: _t(title), time: t), ChatEntry(role: 'assistant', text: _t(text), time: t)]));
  chat('z1', 'Öffnungszeiten zu Silvester', 'Hofer schließt heute um 14:00, Billa um 15:00.', n.subtract(const Duration(minutes: 12)));
  chat('z2', 'Reise nach Lissabon', 'Drei Flüge verglichen, der günstigste geht am Freitag.', day(2, 19, 40));
  chat('z3', 'Weihnachtsessen planen', 'Vier Gänge, Einkaufsliste ist fertig.', day(9, 18));
  chat('z4', 'Steuer 2025', 'Diese Belege fehlen noch.', day(60, 10));
  chat('z5', 'Umzug nach Hernals', 'Checkliste mit zwölf Punkten.', day(430, 10));
  app.notifier.items.insertAll(0, [
    InboxItem(id: 'z-r1', kind: NotifyKind.erinnerung, title: _t('Zahnarzt'), body: '', at: day(-1, 9), due: day(-1, 9)),
    InboxItem(id: 'z-r2', kind: NotifyKind.erinnerung, title: _t('Müll rausstellen'), body: '', at: day(-1, 18), due: day(-1, 18)),
    InboxItem(id: 'z-r3', kind: NotifyKind.erinnerung, title: _t('Pickerl erneuern'), body: '', at: day(-12, 9), due: day(-12, 9)),
  ]);
}

void _meetingDemo() {
  if (app.conversations.any((c) => c.id == 'ms')) return;
  final t = DateTime.now();
  final original = [
    '[00:05] **Anna**: ${_t('Dann legen wir los. Heute geht es um den Relaunch der Webseite und den Folder für die Messe.')}',
    '[00:31] **Max**: ${_t('Die Texte sind fast fertig. Ich schick dir das Angebot an die Druckerei bis Freitag.')}',
    '[01:12] **Anna**: ${_t('Gut. Start ist am 15. Februar, das Budget bleibt bei 4.800 Euro.')}',
    '[02:40] **Lena**: ${_t('Ich buche nächste Woche den Fotografen. Wer kümmert sich um den Newsletter?')}',
    '[03:15] **Anna**: ${_t('Das klären wir noch.')}',
    '[04:02] **Max**: ${_t('Letzter Satz: Bitte prüft bis morgen das Logo.')}',
  ].join('\n\n');
  final n = MeetingNotes(
    summary: _t('Anna, Max und Lena planen den Relaunch der Webseite und den Folder für die Messe. Die Texte sind fast fertig.\n\n- Start am **15. Februar**\n- Budget bleibt bei **4.800 Euro**\n- Fotos macht ein externer Fotograf'),
    todos: [
      MeetingTodo(id: 'd1', text: _t('Angebot an die Druckerei schicken'), who: 'Max', when: _t('bis Freitag'), due: DateTime(t.year, t.month, t.day + 1, 9), stamp: '00:31'),
      MeetingTodo(id: 'd2', text: _t('Fotografen buchen'), who: 'Lena', when: _t('nächste Woche'), due: DateTime(t.year, t.month, t.day + 5, 9), stamp: '02:40'),
      MeetingTodo(id: 'd3', text: _t('Logo prüfen'), who: _t('alle'), when: _t('bis morgen'), stamp: '04:02'),
    ],
    questions: [_t('Wer kümmert sich um den Newsletter?')],
  );
  final head = '📝 **Jour fixe Relaunch** · 04:20 · 68 ${_t('Wörter')} · 3 ${_t('Sprecher')}';
  app.conversations.addAll([
    Conversation(id: 'ms', title: 'Jour fixe Relaunch', icon: 'post', updated: t, seen: t)
      ..entries.add(ChatEntry(role: 'assistant', skill: 'Mitschrift', time: t, text: composeMeeting(head, n, original), files: ['/tmp/x.mitschrift.json'])..meeting = n.toJson()),
    Conversation(id: 'ms0', title: 'Mitschrift 3.12.', icon: 'post', updated: t, seen: t)
      ..entries.add(ChatEntry(role: 'assistant', skill: 'Mitschrift', time: t, text: '$head\n\n$original', files: ['/tmp/x.mitschrift.json'])),
  ]);
}

Guide _guideDemo() => Guide(goal: _t('Zwei Zugtickets nach Salzburg'), url: 'https://talbahn.example')
  ..setPlan(_t('Talbahn öffnen\nStrecke und Tag eintragen\nGünstigste Verbindung wählen\nNamen eintragen\nBezahlen (du)'))
  ..steps[0].status = 'erledigt'
  ..steps[1].status = 'erledigt'
  ..steps[2].status = 'aktiv'
  ..log.addAll([
    {'n': '1', 'was': _t('Formular ausgefüllt'), 'warum': _t('Wien, Salzburg, Freitag, 2 Personen'), 'ergebnis': _t('3 Verbindungen'), 'art': 'schritt'},
    {'n': '2', 'was': _t('Verbindungen verglichen'), 'warum': _t('8:08 Uhr ist 20 € günstiger'), 'ergebnis': _t('Nur 14 Minuten länger'), 'art': 'wahl'},
  ]);

Future<void> _demo() async {
  app.settings
    ..systemCheckSeen = true
    ..homeCity = _t('Wien')
    ..routing = 'hybrid'
    ..hybridFirst = 'local';
  app.loadedModel = StoredModel(
      id: 'm', fileName: 'qwen.gguf', path: '/x', sizeBytes: 2600000000, displayName: 'Qwen3.5 4B', architecture: 'qwen', quantization: 'Q4_K_M');
  app.status = EngineStatus.ready;
  app.settings.providers = [
    ProviderConfig(id: 'p1', kind: ProviderKind.anthropic, name: 'Claude', baseUrl: ProviderKind.anthropic.defaultUrl, model: 'claude-sonnet-5-5').toJson(),
    ProviderConfig(id: 'p2', kind: ProviderKind.ollama, name: _t('Büro-Server'), baseUrl: 'http://10.0.0.20:11434/v1', model: 'qwen3:32b').toJson(),
    ProviderConfig(id: 'p3', kind: ProviderKind.openai, name: 'OpenAI', baseUrl: ProviderKind.openai.defaultUrl, model: 'gpt-5-mini').toJson(),
  ];
  app.settings.cloudId = 'p1';
  app.settings.onPremId = 'p2';

  final now = DateTime.now();
  final c1 = Conversation(id: 'c1', title: _t('Tech-News & Wetter für morgen'))
    ..updated = now
    ..entries.addAll([
      ChatEntry(role: 'user', text: _t('Wie wird das Wetter morgen in Wien – brauche ich einen Schirm?')),
      _a(_t('**Morgen in Wien:** bewölkt, ab Mittag Regen (80 %), 6–9 °C, Wind aus West.\n\n'
          'Ja – nimm einen **Schirm** mit, vor allem für den Heimweg ab 16 Uhr. Am Donnerstag wird es wieder trocken und sonnig.'),
          steps: [
            StepLog(step: 1, tool: 'weather', thought: _t('Ich frage das Wetter direkt ab.'), args: {'location': _t('Wien')}, observation: _t('Wien: Mi 6–9 °C, Regen 80 % …'), durationMs: 640),
          ],
          ms: 3100),
      ChatEntry(role: 'user', text: _t('Und was sind die wichtigsten KI-News heute?')),
      _a(_t('Die drei wichtigsten Meldungen heute:\n\n'
          '1. **Neues Open-Source-Modell** schlägt größere Modelle bei Code-Aufgaben – läuft auch auf Laptops.\n'
          '2. **EU AI Act:** Leitlinien für Hochrisiko-Systeme veröffentlicht, Übergangsfrist bis 2027.\n'
          '3. **Lokale KI auf Smartphones** wird schneller: neue Chips verdoppeln die Tokens pro Sekunde.'),
          steps: [
            StepLog(step: 1, tool: 'news', thought: _t('Ich suche aktuelle KI-Nachrichten.'), args: {'query': _t('KI')}, observation: _t('12 Meldungen gefunden'), durationMs: 1800),
            StepLog(step: 2, thought: _t('Ich fasse die wichtigsten drei zusammen.')),
          ],
          ms: 9400,
          cards: [
            {'title': _t('Offenes Modell schlägt Größere bei Code'), 'link': 'https://futurezone.at/a', 'note': 'futurezone.at', 'image': _img('news1')},
            {'title': _t('AI Act: Leitlinien für Hochrisiko-KI'), 'link': 'https://derstandard.at/b', 'note': 'derstandard.at', 'image': _img('news2')},
            {'title': _t('Smartphone-Chips verdoppeln KI-Tempo'), 'link': 'https://heise.de/c', 'note': 'heise.de', 'image': _img('news3')},
          ]),
    ]);
  final c2 = Conversation(id: 'c2', title: _t('Präsentation: Lokale KI im Unternehmen'))..updated = now.subtract(const Duration(hours: 3));
  final c3 = Conversation(id: 'c3', title: _t('Angebote Staubsauger-Roboter'))..updated = now.subtract(const Duration(days: 1));
  final c4 = Conversation(id: 'c4', title: _t('Mail an Sarah wegen Workshop'))..updated = now.subtract(const Duration(days: 2));
  app.conversations = [c1, c2, c3, c4];
  // Angeheftet: Ordner und Chat mit Symbol & Farbe
  c1
    ..pinned = true
    ..icon = 'stern'
    ..color = 'gelb';
  c2
    ..folder = 'Belvin'
    ..color = 'blau';
  c3.folder = _t('Steuer 2026');
  app.settings.folderMeta = {
    'Belvin': {'pinned': true, 'icon': 'rakete', 'color': 'lila'},
    _t('Steuer 2026'): {'color': 'gruen'},
  };
  app.current = c1;

  app.prompts = [
    SavedPrompt(title: 'Morgen-Übersicht', text: _t('Termine, Wetter, News'), schedule: ScheduleKind.daily, hour: 7, minute: 0)
      ..lastRun = now.subtract(const Duration(hours: 5)),
    SavedPrompt(title: 'Morning Briefing News', text: _t('Tech-News zusammenfassen'), schedule: ScheduleKind.weekdays, hour: 8, minute: 15),
    SavedPrompt(title: _t('Wochenrückblick'), text: _t('Woche zusammenfassen'), schedule: ScheduleKind.weekly, hour: 16, minute: 0, weekday: DateTime.friday)
      ..enabled = false,
    SavedPrompt(title: _t('E-Mail freundlich umformulieren'), text: _t('Formuliere freundlich: ')),
    SavedPrompt(title: _t('Protokoll aus Notizen'), text: _t('Mach aus diesen Notizen ein Protokoll: ')),
  ];
  // Geplante Aufgaben werden zu Skills mit Zeitplan
  await app.adoptScheduledPrompts();
  // Sammlung „Ergebnisse“
  final f = app.feed;
  app.webJobs.jobs.add(WebJob(id: 'demo-job', title: _t('Preis-Scout'), goal: _t('RTX 4070 Super unter 550 €'), status: 'läuft', current: 2, steps: [
    JobStep(_t('geizhals.at öffnen und nach „RTX 4070 Super“ suchen'), status: 'ok', note: _t('38 Treffer')),
    JobStep(_t('Angebote über 2 Seiten sammeln'), status: 'ok', note: _t('24 Angebote')),
    JobStep(_t('willhaben.at nach gebrauchten Karten durchsuchen'), status: 'läuft'),
    JobStep(_t('Ergebnis als Tabelle zusammenstellen')),
  ]));
  f.entries.addAll([
    ChatEntry(role: 'assistant', origin: _t('🧭 Preis-Scout'), originId: 'job:demo-job', time: now.subtract(const Duration(minutes: 2))),
    ChatEntry(role: 'assistant', text: _t('## KI-News\n- OpenAI stellt neues Modell vor\n- EU AI Act: neue Leitlinien\n- Anthropic veröffentlicht Studie zu Agenten\n- Google zeigt Gemini-Update\n- Microsoft investiert in Rechenzentren in Österreich'),
        origin: '⏱ Morning Briefing News', originId: 'prompt:${app.prompts[1].id}', time: now.subtract(const Duration(hours: 3))),
    ChatEntry(role: 'user', text: _t('Wie wird das Wetter morgen in Wien?'), origin: _t('🎙 Gespräch 17:40'), originId: 'voice:1', viaVoice: true, time: now.subtract(const Duration(hours: 2))),
    ChatEntry(role: 'assistant', text: _t('Morgen wird es in Wien bewölkt bei 6 Grad, am Nachmittag kann es regnen.'), origin: _t('🎙 Gespräch 17:40'), originId: 'voice:1', time: now.subtract(const Duration(hours: 2))),
    ChatEntry(role: 'assistant', error: _t('Webseite nicht erreichbar (Zeitüberschreitung)'), origin: _t('⚙ Tech-News am Morgen'), originId: 'flow:f1', time: now.subtract(const Duration(days: 1, hours: 2))),
  ]);
  app.skills.forPrompt(app.prompts[1].id)?.output = 'table';

  app.watchlist.items.addAll([
    WatchItem(id: 'w1', kind: WatchKind.page, title: _t('Karriere – Beispiel GmbH'), target: _t('https://beispiel.at/karriere'), intervalMinutes: 360, lastCheck: now.subtract(const Duration(minutes: 42)), fingerprint: 'x', events: [
      WatchEvent(time: now.subtract(const Duration(minutes: 42)), title: _t('2 neue Einträge auf Karriere – Beispiel GmbH'), detail: _t('Neu: „Senior Data Scientist (m/w/d)“ und „AI Solution Manager“.'), links: [
        {'title': _t('Senior Data Scientist (m/w/d)'), 'link': _t('https://beispiel.at/karriere/1')},
        {'title': 'AI Solution Manager', 'link': _t('https://beispiel.at/karriere/2')},
      ]),
    ]),
    WatchItem(id: 'w2', kind: WatchKind.topic, title: 'Anthropic', target: 'Anthropic Claude', intervalMinutes: 180, lastCheck: now.subtract(const Duration(hours: 1)), fingerprint: 'topic'),
    WatchItem(id: 'w3', kind: WatchKind.page, title: _t('geizhals.at – Roboter'), target: 'https://geizhals.at/?cat=hhstsaug', intervalMinutes: 1440, lastCheck: now.subtract(const Duration(hours: 9)), fingerprint: 'y'),
  ]);

  final wf = Workflow(id: 'f1', name: _t('Tech-News am Morgen'), description: _t('Jeden Morgen Tech-News suchen, zusammenfassen und schicken'));
  wf.nodes.addAll([
    FlowNode(id: 'n1', type: FlowNodeType.trigger, title: _t('Jeden Morgen'), config: {'mode': 'schedule', 'hour': 7, 'minute': 0, 'days': 'weekdays'}),
    FlowNode(id: 'n2', type: FlowNodeType.tool, title: _t('Nachrichten holen'), config: {'tool': 'news', 'args': {'query': _t('KI')}}),
    FlowNode(id: 'n3', type: FlowNodeType.agent, title: _t('Zusammenfassen'), config: {'prompt': _t('Fasse {{vorher}} in 5 Punkten zusammen.')}),
    FlowNode(id: 'n4', type: FlowNodeType.condition, title: _t('Wichtig?'), config: {'contains': _t('KI')}),
    FlowNode(id: 'n5', type: FlowNodeType.notify, title: _t('Push-Nachricht'), config: {'title': _t('Tech-News'), 'text': '{{vorher}}'}),
    FlowNode(id: 'n6', type: FlowNodeType.save, title: _t('Als Notiz'), config: {'mode': 'memory'}),
  ]);
  wf.connect('n1', 'n2');
  wf.connect('n2', 'n3');
  wf.connect('n3', 'n4');
  wf.connect('n4', 'n5');
  wf.connect('n3', 'n6');
  wf.layout(dx: 300, dy: 150);
  wf.lastRun = now.subtract(const Duration(hours: 2));
  wf.lastStatus = _t('Erfolgreich');
  final wf2 = Workflow(id: 'f2', name: _t('Schirm-Erinnerung'))
    ..nodes.addAll([
      FlowNode(id: 'n1', type: FlowNodeType.trigger, title: _t('Mo–Fr 17:00'), config: {'mode': 'schedule', 'hour': 17, 'minute': 0, 'days': 'weekdays'}),
      FlowNode(id: 'n2', type: FlowNodeType.tool, title: _t('Wetter morgen'), config: {'tool': 'weather', 'args': {'location': _t('Wien')}}),
      FlowNode(id: 'n3', type: FlowNodeType.condition, title: _t('Regen?'), config: {'contains': _t('Regen')}),
      FlowNode(id: 'n4', type: FlowNodeType.notify, title: _t('Erinnern')),
    ]);
  wf2.connect('n1', 'n2');
  wf2.connect('n2', 'n3');
  wf2.connect('n3', 'n4');
  app.flows.flows.addAll([wf, wf2]);
  for (final f in [wf, wf2]) {
    app.skills.syncFlow(f.id, f.name, f.description);
  }
  app.skills.upsert(Skill(
      id: 'u-amazon',
      name: _t('Amazon Suche'),
      when: _t('Produkte auf Amazon suchen und vergleichen'),
      instructions: _t('1. Auf amazon.de suchen\n2. Die besten 5 mit Preis und Link nennen'),
      tools: ['site_search', 'web_search'],
      icon: 'shopping',
      internet: 'allow',
      output: 'cards'));
  final views = Conversation(id: 'c5', title: _t('Ansichten'))
    ..updated = now
    ..entries.addAll([
      ChatEntry(role: 'user', text: _t('/amazon ski unterwäsche merino für männer')),
      ChatEntry(role: 'assistant', skill: _t('Amazon Suche'), view: 'cards', durationMs: 35000, via: 'Lokal · Gemma 4 12B',
          text: _t('Drei gute Merino-Sets für den Skitag:\n\n- **Merino-tech Set** – 49,99 € – warm, weich – https://www.amazon.de/dp/B01\n'
              '- **DANISH ENDURANCE Thermo** – 39,95 € – mit Reißverschluss – https://www.amazon.de/dp/B02\n- **Icebreaker 200 Oasis** – 89,90 € – sehr langlebig – https://www.amazon.de/dp/B03'),
          cards: [
            {'title': 'Merino-tech Set', 'link': 'https://www.amazon.de/dp/B01', 'note': _t('49,99 € · warm, weich'), 'tag': _t('Preistipp'), 'image': _img('merino1')},
            {'title': 'DANISH ENDURANCE Thermo', 'link': 'https://www.amazon.de/dp/B02', 'note': _t('39,95 € · mit Reißverschluss'), 'image': _img('merino2')},
            {'title': 'Icebreaker 200 Oasis', 'link': 'https://www.amazon.de/dp/B03', 'note': _t('89,90 € · sehr langlebig'), 'image': _img('merino3')},
          ]),
      ChatEntry(role: 'user', text: _t('Vergleich die drei als Tabelle')),
      ChatEntry(role: 'assistant', view: 'table', durationMs: 4000,
          text: _t('Im Vergleich:\n\n| Set | Preis | Merino | Besonderheit |\n|---|---|---|---|\n| Merino-tech | 49,99 € | 100 % | weich |\n'
              '| DANISH ENDURANCE | 39,95 € | 80 % | Reißverschluss |\n| Icebreaker 200 | 89,90 € | 100 % | langlebig |')),
      ChatEntry(role: 'user', text: _t('Was muss ich für den Skiurlaub packen? Als Checkliste')),
      ChatEntry(role: 'assistant', view: 'list', checked: [0, 2], durationMs: 3000,
          text: _t('Deine Packliste:\n\n- [ ] Skipass und Ausweis\n- [ ] Helm und Brille\n- [ ] Merino-Unterwäsche\n- [ ] Sonnencreme\n- [ ] Ladegerät')),
      ChatEntry(role: 'user', text: _t('Wie wachse ich meine Ski? Schritt für Schritt')),
      ChatEntry(role: 'assistant', view: 'steps', durationMs: 3500,
          text: _t('So geht es:\n\n1. **Reinigen** – Belag mit Base Cleaner säubern\n2. **Wachs auftragen** – Bügeleisen auf 120 °C, Wachs auftropfen\n'
              '3. **Abkühlen** – mindestens 30 Minuten\n4. **Abziehen** – mit der Plexiklinge von vorne nach hinten\n5. **Ausbürsten** – Struktur freilegen')),
    ]);
  app.conversations.add(views);
  // Für die Webseite: Web-Job mit Karten
  final bikes = Conversation(id: 'c6', title: _t('E-Bikes unter 2.000 €'))
    ..updated = now
    ..pinned = true
    ..icon = 'rakete'
    ..color = 'gruen'
    ..entries.addAll([
      ChatEntry(role: 'user', text: _t('Finde die 3 günstigsten E-Bikes unter 2.000 € – Lieferung bis Weihnachten')),
      ChatEntry(role: 'assistant', view: 'cards', durationMs: 48000, via: 'Lokal · Qwen3.5 4B', tokensPerSecond: 41.2,
          steps: [
            StepLog(step: 1, tool: 'web_search', thought: _t('Ich suche aktuelle Angebote.'), args: {'query': _t('E-Bike unter 2000 Euro lieferbar')}, observation: _t('24 Angebote'), durationMs: 2100),
            StepLog(step: 2, tool: 'browse', thought: _t('Ich vergleiche Preise auf geizhals.at.'), args: {'url': 'https://geizhals.at'}, observation: _t('3 Shops verglichen'), durationMs: 5200),
            StepLog(step: 3, thought: _t('Ich prüfe Lieferzeiten und fasse zusammen.')),
          ],
          text: _t('Hier sind die drei günstigsten – alle **vor Weihnachten lieferbar**:\n\n'
              '1. **City E1** – 1.499 € – 500 Wh, bis 90 km\n2. **Urban 7** – 1.689 € – leicht, Riemenantrieb\n3. **Trek Go** – 1.899 € – Federgabel, 625 Wh'),
          cards: [
            {'title': 'City E1', 'link': 'https://geizhals.at/1', 'note': _t('1.499 € · 500 Wh · bis 90 km'), 'tag': _t('Günstigster'), 'image': _img('bike1')},
            {'title': 'Urban 7', 'link': 'https://geizhals.at/2', 'note': _t('1.689 € · leicht · Riemen'), 'image': _img('bike2')},
            {'title': 'Trek Go', 'link': 'https://geizhals.at/3', 'note': _t('1.899 € · Federgabel · 625 Wh'), 'image': _img('bike3')},
          ]),
      ChatEntry(role: 'user', text: _t('Merk dir das City E1 – ich schau es mir am Samstag an')),
      ChatEntry(role: 'assistant', text: _t('Gemerkt! Soll ich dich am Samstag um 9 Uhr erinnern?'), durationMs: 900),
    ]);
  app.conversations.insert(0, bikes);
  // Für die Webseite: Wetterkarte
  String iso(int plus) => now.add(Duration(days: plus)).toIso8601String().substring(0, 10);
  final wetter = Conversation(id: 'c7', title: _t('Wetter in Wien'))
    ..updated = now
    ..entries.addAll([
      ChatEntry(role: 'user', text: _t('Wie wird das Wetter am Wochenende in Wien?')),
      ChatEntry(
          role: 'assistant',
          durationMs: 1200,
          via: 'Lokal · Qwen3.5 4B',
          text: _t('In **Wien** bleibt es am Wochenende winterlich: Samstag leichter Schneefall bei −1 bis 3 °C, '
              'Sonntag lockert es auf, 0 bis 4 °C. Für den Christkindlmarkt am Sonntagnachmittag passt es gut.'),
          weather: weatherCardData({
            'name': _t('Wien')
          }, {
            'current': {'temperature_2m': 2.4, 'weather_code': 71},
            'daily': {
              'time': [for (var i = 0; i < 7; i++) iso(i)],
              'weather_code': [71, 73, 3, 2, 61, 3, 0],
              'temperature_2m_min': [-1, -2, 0, 1, 2, 0, -3],
              'temperature_2m_max': [3, 2, 4, 6, 5, 4, 2],
              'precipitation_probability_max': [70, 80, 20, 10, 60, 25, 5],
            },
          }, 0, english: appLang == 'en').cast<String, dynamic>()),
    ]);
  app.conversations.insert(1, wetter);
  // Für die Webseite: Begleiten mit Bericht
  final termin = Conversation(id: 'c8', title: _t('Friseurtermin buchen'))
    ..updated = now
    ..entries.addAll([
      ChatEntry(role: 'user', text: _t('/begleiten Buche mir einen Friseurtermin am Montag zwischen 17 und 18 Uhr in 1170 Wien')),
      ChatEntry(
          role: 'assistant',
          durationMs: 94000,
          via: 'Lokal · Qwen3.5 4B',
          text: _t('Erledigt: **Montag, 17:20 Uhr** – Haarschnitt im Studio Hernals (1170 Wien), 29 €.\n\n'
              'Vor dem Buchen habe ich dich gefragt – du hast „Termin buchen“ freigegeben. '
              'Die Seite zeigt die Bestätigung, eine E-Mail ist unterwegs.'),
          report: [
            {'n': '1', 'was': _t('Seite geöffnet'), 'warum': _t('Start der Terminbuchung'), 'ergebnis': _t('Auswahl der Leistung'), 'art': 'schritt'},
            {'n': '2', 'was': _t('„Friseurservice“ gewählt'), 'warum': _t('Du möchtest einen Haarschnitt, nicht Styling'), 'ergebnis': _t('weiter zur Filialsuche'), 'art': 'wahl'},
            {'n': '3', 'was': _t('Ort „1170 Wien“ eingetragen'), 'warum': _t('Steht in deinem Auftrag'), 'ergebnis': _t('3 Studios gefunden'), 'art': 'wahl'},
            {'n': '4', 'was': _t('Montag, 17:20 Uhr gewählt'), 'warum': _t('Einziger freier Termin im Zeitfenster 17–18 Uhr'), 'ergebnis': _t('Termin vorgemerkt'), 'art': 'wahl'},
            {'n': '', 'was': _t('Welches Profil aus „Meine Daten“?'), 'warum': _t('Deine Antwort'), 'ergebnis': _t('Privat – nur Name und E-Mail'), 'art': 'du'},
            {'n': '5', 'was': _t('Kontaktdaten ausgefüllt'), 'warum': _t('Aus dem Profil „Privat“'), 'ergebnis': _t('Formular ohne Fehler'), 'art': 'schritt'},
            {'n': '', 'was': _t('„Termin buchen“ – deine Entscheidung'), 'warum': _t('Mo., 17:20 Uhr · Haarschnitt · 29 €'), 'ergebnis': _t('von dir freigegeben'), 'art': 'du'},
            {'n': '6', 'was': _t('Bestätigung der Seite geprüft'), 'warum': _t('Erst dann gilt der Auftrag als erledigt'), 'ergebnis': _t('„Ihr Termin ist gebucht“'), 'art': 'schritt'},
          ]),
    ]);
  app.conversations.insert(2, termin);
  app.flows.state['f1'] = {'n1': 'done', 'n2': 'done', 'n3': 'done', 'n4': 'running', 'n5': 'pending', 'n6': 'done'};

  await app.memory.add(_t('Arbeitet in Wien als Solution Manager für KI.'), category: 'person');
  await app.memory.add(_t('Mag kurze Antworten mit Stichpunkten.'), category: 'vorliebe');
  await app.memory.add(_t('Montags um 9 Uhr Team-Meeting.'), category: 'routine', confirmed: false);
}

/// Im Test gibt es keine System-Emojis – als Ersatzschrift mitgeben, sonst stehen leere Kästchen da.
ThemeData _withEmoji(ThemeData t) => t.copyWith(
      textTheme: t.textTheme.apply(fontFamilyFallback: const ['NotoColorEmoji']),
      chipTheme: t.chipTheme.copyWith(labelStyle: t.chipTheme.labelStyle?.copyWith(fontFamilyFallback: const ['NotoColorEmoji'])),
    );

Future<void> _shot(WidgetTester tester, String name, Size size, Widget home, {bool warm = false, bool slate = false, double dpr = 1.0, Future<void> Function()? after}) async {
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  await tester.pumpWidget(AppScope(
    controller: app,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _withEmoji(slate ? buildTheme(Brightness.dark, slate: true) : buildTheme(Brightness.light, warm: warm)),
      darkTheme: _withEmoji(slate ? buildTheme(Brightness.dark, slate: true) : buildTheme(Brightness.dark)),
      themeMode: warm ? ThemeMode.light : ThemeMode.dark,
      navigatorKey: slate ? ShellControls.navigatorKey : null,
      // blendet wie in der App die schwebende Figur aus, solange ein Blatt offen ist
      navigatorObservers: [if (slate) ShellObserver()],
      // wie in der App: Seitenleiste (Mac) und schwebende Figur liegen über dem Navigator
      builder: slate ? (context, child) => SoftLook(on: true, child: QuickFabLayer(child: child ?? const SizedBox())) : null,
      home: KeyedSubtree(key: ValueKey(name), child: home),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
  // Bilder aus Dateien laden lassen (echte Zeit für Lesen und Dekodieren)
  if (warm || dpr > 1) {
    for (var k = 0; k < 3; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
  if (after != null) {
    await after();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('ux/$name.png'));
  if (after != null) {
    // geöffnete Blätter wieder schließen – sonst liegen sie über den nächsten Bildern
    tester.state<NavigatorState>(find.byType(Navigator).first).popUntil((r) => r.isFirst);
    // Meldungen des vorigen Bildes nicht mitnehmen
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).clearSnackBars();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final tmp = Directory.systemTemp.createTempSync('junels_shots');
    for (final d in ['support', 'docs', 'tmp', 'cache']) {
      Directory('${tmp.path}/$d').createSync(recursive: true);
    }
    PathProviderPlatform.instance = _Paths(tmp.path);
    // Plugins ohne Test-Implementierung stumm schalten
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
      'junels/background',
      'junels/files',
      'junels/device',
      'flutter_tts',
      'com.llfbandit.record/messages',
      'dev.fluttercommunity.plus/wakelock',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
    await _font('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$w.ttf']);
    await _font('JetBrainsMono', ['assets/fonts/JetBrainsMono-Regular.ttf', 'assets/fonts/JetBrainsMono-Medium.ttf']);
    const emoji = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';
    if (File(emoji).existsSync()) await _font('NotoColorEmoji', [emoji]);
    final root = _flutterRoot();
    await _font('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });

  // Bilder für die Webseite: hell & warm (Farbstil „Belvin“), doppelte Auflösung
  // Je Sprache ein Satz: m_…_de.png und m_…_en.png
  for (final lang in ['de', 'en']) testWidgets('Marketing-Bilder $lang', (tester) async {
    // eigener leerer Speicher je Sprache, Sprache schon beim Start gesetzt
    final tmp = Directory.systemTemp.createTempSync('belvin_shots_$lang');
    for (final d in ['support', 'docs', 'tmp', 'cache']) {
      Directory('${tmp.path}/$d').createSync(recursive: true);
    }
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(tmp.path);
    addTearDown(() {
      PathProviderPlatform.instance = paths;
      appLang = 'de';
      runReportExpanded = false;
    });
    runReportExpanded = false;
    app = AppController()..headless = true;
    await tester.runAsync(() async {
      await app.init();
      await app.setLanguage(lang);
      await _demo();
    });
    app.settings
      ..uiStyle = 'begleiter'
      ..tipsDismissed = 'start'; // Einstiegskarte ausblenden – die App ist eingerichtet
    // zeitlose Figur (ohne Weihnachtsmütze & Co.) und echte, weiche Schatten statt der schwarzen Test-Umrisse
    JunelsLook.seasonal = false;
    debugDisableShadows = false;
    final onError = FlutterError.onError;
    // Ein Morgen, wie ihn das Startbild zeigt: Regen (Figur mit Schirm), nächster Termin, Morgen-Übersicht,
    // eine Freigabe, eine laufende Sache und etwas Neues
    final today = DateTime.now();
    DateTime at(int h, int m) => DateTime(today.year, today.month, today.day, h, m);
    TodayPanel.clock = () => at(8, 10);
    String day(int i) => at(12, 0).add(Duration(days: i)).toIso8601String().substring(0, 10);
    app.conversations.add(Conversation(id: 'c-himmel', title: _t('Wetter heute'))
      ..updated = at(7, 2)
      ..seen = at(7, 30)
      ..entries.add(ChatEntry(
          role: 'assistant',
          text: _t('Wetter für Wien.'),
          time: at(8, 5),
          weather: weatherCardData({
            'name': _t('Wien')
          }, {
            'current': {'temperature_2m': 6.2, 'weather_code': 61, 'wind_speed_10m': 14},
            'daily': {
              'time': [for (var i = 0; i < 7; i++) day(i)],
              'weather_code': [61, 3, 3, 2, 61, 3, 0],
              'temperature_2m_min': [4, 2, 0, 1, 2, 0, -3],
              'temperature_2m_max': [8, 6, 4, 6, 5, 4, 2],
              'precipitation_probability_max': [70, 80, 20, 10, 60, 25, 5],
            },
          }, 0, english: appLang == 'en').cast<String, dynamic>())));
    app.prompts.removeWhere((x) => x.title == 'Morgen-Übersicht');
    app.prompts.add(SavedPrompt(id: 'p-morgen', title: 'Morgen-Übersicht', text: _t('Termine, Wetter, Nachrichten'), schedule: ScheduleKind.daily, hour: 7, minute: 0, lastRun: at(7, 0)));
    app.feed.entries.add(ChatEntry(
        role: 'assistant',
        time: at(7, 1),
        originId: 'prompt:p-morgen',
        text: _t('Heute zwei Termine: 14:00 Zahnarzt Dr. Huber, 18:30 Elternabend. Regen bis mittags, 4 bis 8 °C – Schirm einpacken.')));
    app.settings.feedSeen = at(7, 5);
    app.nextEvent = CalendarEvent(_t('Zahnarzt Dr. Huber'), at(14, 0), at(14, 45));
    final mail = app.conversations.firstWhere((c) => c.id == 'c4')
      ..updated = at(7, 40)
      ..seen = at(7, 41)
      ..entries.addAll([
        ChatEntry(role: 'user', text: _t('Schreib Sarah, dass der Workshop am Donnerstag um 10 Uhr startet.'), time: at(7, 39)),
        ChatEntry(role: 'assistant', text: _t('Die Mail an Sarah ist fertig. Soll ich sie senden?'), time: at(7, 40)),
      ]);
    mail.entries.last.actions.add({'status': 'pending', 'name': 'Sarah Berger', 'subject': _t('Workshop am Donnerstag, 10 Uhr')});
    final busy = app.conversations.firstWhere((c) => c.id == 'c3')
      ..updated = at(8, 8)
      ..seen = at(8, 9)
      ..entries.addAll([
        ChatEntry(role: 'user', text: _t('Such mir die drei besten Staubsauger-Roboter unter 400 € und prüf, wann ich Zeit für die Abholung habe.'), time: at(8, 7)),
        ChatEntry(role: 'assistant', text: '', time: at(8, 8)),
      ]);
    busy.entries.last.steps.addAll([
      StepLog(step: 1, tool: 'web_search'),
      StepLog(step: 2, tool: 'open_page', args: {'url': 'https://geizhals.at/staubsauger-roboter'}),
      StepLog(step: 3, tool: 'calendar_list', thought: _t('Zwei Angebote passen. Ich gleiche das mit deinem Kalender ab.')),
    ]);
    app.running = true;
    app.runningConvId = busy.id;
    final fresh = app.conversations.firstWhere((c) => c.id == 'c8');
    fresh.seen = fresh.updated.subtract(const Duration(minutes: 1));
    Widget chat(String id) => Builder(builder: (_) {
          app.current = app.conversations.firstWhere((c) => c.id == id);
          return const JunelsStage(child: HomeShell());
        });
    Widget start() => Builder(builder: (_) {
          app.current = null;
          return const JunelsStage(child: HomeShell());
        });
    final shots = <String, (Size, Widget)>{
      'm_start': (const Size(400, 860), start()),
      'm_quick': (const Size(400, 860), start()),
      'm_desktop_start': (const Size(1440, 900), start()),
      'm_way': (const Size(400, 860), chat('c3')),
      'm_desktop_way': (const Size(1440, 900), chat('c3')),
      'm_chat': (const Size(400, 860), chat('c6')),
      'm_news': (const Size(400, 860), chat('c1')),
      'm_cards': (const Size(400, 860), chat('c5')),
      'm_skills': (const Size(400, 860), const SkillsPage()),
      'm_tasks': (const Size(400, 860), const SkillsPage(filter: 'schedule')),
      'm_flow': (const Size(400, 860), const FlowEditor(id: 'f1')),
      'm_watch': (const Size(400, 860), const WatchDetailPage(id: 'w1')),
      'm_menu': (const Size(400, 860), const Scaffold(body: Sidebar())),
      'm_weather': (const Size(400, 860), chat('c7')),
      'm_pilot': (const Size(400, 860), chat('c8')),
      'm_pilot_report': (const Size(400, 1280), Builder(builder: (_) {
        runReportExpanded = true;
        app.current = app.conversations.firstWhere((c) => c.id == 'c8');
        return const HomeShell();
      })),
      'm_setup': (const Size(400, 860), const SystemCheckPage()),
      'm_desktop_pilot': (const Size(1440, 900), chat('c8')),
      'm_desktop': (const Size(1440, 900), chat('c6')),
      'm_desktop_cards': (const Size(1440, 900), chat('c5')),
      'm_talk': (const Size(400, 860), const ConversationPage(preview: true)),
      'm_guide': (const Size(400, 860), Builder(builder: (_) {
        _guideChat();
        app.browser.expanded = false;
        return chat('c8g');
      })),
      'm_desktop_agent': (const Size(1440, 900), Builder(builder: (_) {
        MacControlPage.preview = true;
        MacSidebar.active.value = tr('Agent');
        app.settings.allowedApps
          ..clear()
          ..addAll([for (final (n, id) in [('Notizen', 'com.apple.Notes'), ('Kalender', 'com.apple.iCal'), ('Finder', 'com.apple.finder')]) AllowedApp(name: n, id: id, computer: true).toJson()]);
        return const AreaPage(area: 'agent');
      })),
      'm_desktop_guide': (const Size(1440, 900), Builder(builder: (_) {
        _guideChat();
        GuideStage.pageForShots = _ticketPage();
        app.browser
          ..expanded = true
          ..activity = _t('wählt die günstigste Verbindung')
          ..title = 'talbahn.example';
        return chat('c8g');
      })),
      'm_standup': (const Size(400, 860), Builder(builder: (_) => StandupPage(teamId: 'su', talk: _suAt('wahl')))),
      'm_team': (const Size(400, 860), Builder(builder: (_) {
        if (!app.teams.teams.any((t) => t.id == 'shot-team')) _teamDemo();
        return const TeamTopicPage(teamId: 'shot-team', rootId: 's1');
      })),
      // zuletzt: die Beispieldaten des Zeitlaufs ersetzen andere
      'm_results': (const Size(400, 860), Builder(builder: (_) {
        _timelineDemo();
        return const TimelinePage();
      })),
    };
    // Vorwärmen: Kartenbilder einmal laden, damit sie in allen Bildern sichtbar sind
    for (final id in ['c6', 'c5', 'c1']) {
      try {
        await _shot(tester, 'warmup_$id', const Size(1440, 900), chat(id), slate: true, dpr: 2);
        for (var k = 0; k < 6; k++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
          await tester.pump(const Duration(milliseconds: 50));
        }
      } catch (_) {}
      FlutterError.onError = FlutterError.presentError;
    }
    for (final e in shots.entries) {
      try {
        MacControlPage.preview = false;
        MacSidebar.active.value = null;
        ShellControls.pages.value = 1;
        await _shot(tester, '${e.key}_$lang', e.value.$1, e.value.$2, slate: true, dpr: 2, after: switch (e.key) {
          'm_quick' => () async {
            await tester.tap(find.byTooltip(tr('Schnellmenü – ziehen zum Verschieben')).first);
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            await tester.tap(find.descendant(of: find.byType(QuickSheet), matching: find.text(tr('Agent'))).first);
          },
          // Im echten Fenster liegt die Seite über dem Startbild: „Agent“ ist dann der offene Bereich
          'm_desktop_agent' => () async {
            ShellControls.pages.value = 2;
            JunelsSeat.pageDepth = 2;
          },
          'm_talk' => () async => app.conversation
            ..state.value = ConvState.speaking
            ..turns.value = [
              VoiceTurn(user: true, text: _t('Bereite den Workshop am Donnerstag vor. Nimm die Notizen vom letzten Mal.')),
              VoiceTurn(user: false, text: _t('Hab sie gefunden. Letztes Mal kamen die Fragen zu kurz. Soll ich diesmal mehr Zeit einplanen?')),
            ],
          _ => null,
        });
        // ignore: avoid_print
        print('Bild: ${e.key}_$lang');
      } catch (err) {
        // ignore: avoid_print
        print('Bild ${e.key} fehlgeschlagen: $err');
      }
      FlutterError.onError = FlutterError.presentError;
    }
    GuideStage.pageForShots = null;
    app.browser.expanded = false;
    app.conversation.state.value = ConvState.off;
    TodayPanel.clock = DateTime.now;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpWidget(const SizedBox());
    JunelsLook.seasonal = true;
    debugDisableShadows = true;
    FlutterError.onError = onError;
  });

  // Design „Begleiter“: die neuen Ansichten am Handy und am Mac, zum Ansehen nach jedem Umbau
  testWidgets('Begleiter-Bilder', (tester) async {
    app = AppController()..headless = true;
    await tester.runAsync(() async {
      await app.init();
      await _demo();
    });
    app.settings.uiStyle = 'begleiter';
    // Zustände fürs Startbild: eine Freigabe, ein Hinweis, eine neue Antwort
    final demo = [for (final c in app.conversations) if (c.entries.isNotEmpty && c.entries.last.role == 'assistant' && c.id != 'c5') c];
    app.conversations.add(Conversation(id: 'anl', title: 'Team Bürgerbot: Umzug nach Salzburg')
      ..entries.addAll([
        ChatEntry(role: 'user', text: 'Schrittweise Anleitung für den Umzug von Wien nach Salzburg'),
        ChatEntry(
            role: 'assistant',
            skill: 'Team Bürgerbot',
            text: 'Hier ist eure Anleitung:\n\n${[
              'Mietvertrag in Wien kündigen',
              'Halteverbot für den Umzugstag beantragen',
              'Internet und Strom ummelden',
              for (var i = 4; i < 10; i++) 'Kisten packen, Raum $i',
              'Schlüsselübergabe dokumentieren und Zählerstände fotografieren',
              'Eine Woche nach dem Umzug: Ummeldung am Gemeindeamt in Salzburg innerhalb der Frist vornehmen',
              'Tierarzt in Salzburg suchen und Hundesteuer anmelden',
            ].indexed.map((x) => '${x.$1 + 1}. ${x.$2}').join('\n')}'),
      ])
      ..updated = DateTime.now().subtract(const Duration(days: 3))
      ..seen = DateTime.now());
    // Team bei der Arbeit (zum Anhalten) und ein überarbeiteter Entwurf
    app.conversations.add(Conversation(id: 'umz', title: 'Team Umzug: Angebote vergleichen')
      ..entries.addAll([ChatEntry(role: 'user', text: 'Vergleicht drei Umzugsfirmen in Salzburg'), ChatEntry(role: 'assistant', skill: 'Team Umzug')])
      ..updated = DateTime.now().subtract(const Duration(days: 4))
      ..seen = DateTime.now());
    app.teamBoard.show(TeamRun('t-umz', 'Vergleicht drei Umzugsfirmen in Salzburg', const [])
      ..chatId = 'umz'
      ..phase = TeamPhase.work);
    app.conversations.add(Conversation(id: 'ent', title: 'Nachricht an Lisa')
      ..entries.addAll([
        ChatEntry(role: 'user', text: 'Schreib Lisa, dass ich heute um 18 Uhr komme'),
        ChatEntry(role: 'assistant', text: 'Hier ist der Entwurf.')
          ..actions.add({'status': 'discarded', 'type': 'whatsapp', 'name': 'Lisa', 'body': 'Hallo Lisa, ich komme heute um 18 Uhr zu dir. Bis dann!'}),
        ChatEntry(role: 'user', text: 'Doch erst um 19 Uhr, und frag, ob ich Wein mitbringen soll'),
        ChatEntry(role: 'assistant', text: 'Ich habe den Entwurf geändert.')
          ..actions.add({'status': 'pending', 'type': 'whatsapp', 'name': 'Lisa', 'body': 'Hallo Lisa, ich komme heute erst um 19 Uhr zu dir. Soll ich Wein mitbringen? Bis dann!'}),
      ])
      ..updated = DateTime.now().subtract(const Duration(days: 5))
      ..seen = DateTime.now());
    if (demo.length >= 3) {
      demo[0].entries.last.actions.add({'status': 'pending', 'name': 'Studio Hernals', 'subject': 'Termin am Montag 17:20'});
      demo[1]
        ..entries.last.error = 'Die Seite war nicht erreichbar.'
        ..seen = demo[1].updated.subtract(const Duration(minutes: 1));
      demo[2].seen = demo[2].updated.subtract(const Duration(minutes: 1));
    }
    // und eine Sache, an der Belvin gerade arbeitet (dorthin läuft die Figur)
    final busy = app.conversations.where((c) => c.entries.isNotEmpty && c.id != 'c5' && !demo.take(3).contains(c) && !AppController.isRoutineChat(c)).firstOrNull;
    if (busy != null) {
      busy.entries.last.steps.addAll([
        StepLog(step: 1, tool: 'web_search'),
        StepLog(step: 2, tool: 'open_page', args: {'url': 'https://geizhals.at/e-bikes'}),
        StepLog(step: 3, tool: 'calendar_list', thought: 'Zwei Angebote passen. Ich gleiche das mit deinem Kalender ab.'),
      ]);
      // noch keine Antwort: nur Belvin' Satz und der Weg sind zu sehen
      busy.entries.last
        ..text = ''
        ..cards.clear();
      app.running = true;
      app.runningConvId = busy.id;
    }
    _teamDemo();
    Widget home({String? chat}) => Builder(builder: (_) {
          app.current = chat == null ? null : app.conversations.firstWhere((c) => c.id == chat);
          return const JunelsStage(child: HomeShell());
        });
    final shots = <String, (Size, Widget)>{
      'b1_start': (const Size(412, 900), home()),
      'b1b_faden': (const Size(412, 1900), home()),
      'b98_agent': (const Size(412, 900), const Scaffold(body: AgentMakerSheet())),
      'b98b_entwurf': (const Size(412, 900), Scaffold(body: AgentMakerSheet(drafts: [
        AgentDraft(name: 'Förder-Scout', duty: 'Findet Förderungen in Österreich und prüft die Fristen.', prompt: 'Du bist Förderberater für Österreich.', tools: ['web_search', 'web_fetch', 'calculator']),
        AgentDraft(name: 'Antrags-Prüfer', duty: 'Liest den Antrag gegen und sagt, was fehlt.', prompt: 'Du prüfst Anträge.', tools: ['read_file']),
      ]))),
      for (final k in ['b94_mac_zu', 'b94b_mac_plus', 'b94c_mac_wahl', 'b94d_mac_mehr', 'b94e_mac_bereich', 'b94f_mac_suche']) k: (const Size(1440, 900), home()),
      for (final k in ['b95_tag_zu', 'b95b_plus', 'b95c_wahl']) k: (const Size(412, 900), home()),
      'b95d_klein': (const Size(320, 640), home()),
      'b8_skills_seite': (const Size(412, 900), home()),
      for (final k in ['b50_neuer_chat', 'b51_antworten', 'b52_freigeben', 'b53_spaeter', 'b54_erledigt']) k: (Size(412, k == 'b50_neuer_chat' ? 900 : 1300), home()),
      'b55_mac_neu': (const Size(1440, 900), home()),
      'b56_mac_dashboard': (const Size(1440, 1500), home()),
      'b2_alle': (const Size(412, 2200), home()), // ganzes Startbild: Karten, Suche, Themen-Reiter, Liste
      'b3_menue': (const Size(412, 900), home()),
      for (final (k, size) in [('b71_hinweis', const Size(412, 900)), ('b71b_hinweis_wartet', const Size(360, 700)), ('b72_mac_hinweis', const Size(1440, 900)), ('b72b_mac_belvin', const Size(1440, 900))])
        k: (size, home()),
      'b3b_menue_offen': (const Size(412, 900), home()),
      'b3c_menue_spaeter': (const Size(412, 900), home()),
      'b3d_menue_suche': (const Size(412, 900), home()),
      'b3g_menue_wann': (const Size(412, 900), home()),
      'b3h_menue_verschoben': (const Size(412, 900), home()),
      'b3i_menue_weg': (const Size(412, 900), home()),
      'b33_anleitung': (const Size(412, 900), home(chat: 'anl')),
      'b33b_schritte': (const Size(412, 900), home(chat: 'anl')),
      'b3e_menue_klein': (const Size(320, 568), home()),
      'b3f_menue_tablet': (const Size(900, 1000), home()),
      'b4_sache': (const Size(412, 900), home(chat: 'c5')),
      'b97_internet': (const Size(412, 900), home(chat: 'c5')),
      'b4a_freigabe': (const Size(412, 900), home(chat: demo[0].id)),
      'b1b_start_klein': (const Size(320, 640), home()),
      'b4b_tippen': (const Size(412, 900), home()),
      'b4c_suchen': (const Size(412, 900), home()),
      'b20_gespraech': (const Size(412, 900), const ConversationPage(preview: true)),
      'b20b_gespraech_leer': (const Size(412, 900), const ConversationPage(preview: true)),
      'b20c_gespraech_klein': (const Size(320, 640), const ConversationPage(preview: true)),
      'b21_begleiten': (const Size(412, 900), home(chat: 'c8')),
      'b21b_begleiten_klein': (const Size(320, 640), home(chat: 'c8')),
      'b21c_du_bist_dran': (const Size(360, 420), Scaffold(body: SafeArea(child: Builder(builder: (_) {
            app.browser
              ..activity = 'füllt das Formular aus'
              ..handOverMessage = 'Bitte melde dich an. Passwörter gibst nur du ein.';
            return SoftBrowserBar(browser: app.browser, title: 'Studio Hernals – Termin buchen');
          })))),
      'b22_inbox': (const Size(412, 1000), const TimelinePage()),
      for (final k in ['b22b_erinnerung', 'b22c_erledigt', 'b22d_spaeter']) k: (const Size(412, 1100), const TimelinePage()),
      'b23_team_freigaben': (const Size(412, 1000), const TeamPage()),
      'b24_wissen': (const Size(412, 1000), const KnowledgePage()),
      'b25_ablaeufe': (const Size(412, 1000), const FlowsPage()),
      'b26_ablauf': (const Size(412, 1000), const FlowEditor(id: 'f1')),
      'b70_haru': (const Size(860, 1500), Builder(builder: (_) {
            DuplexVoice.forShots = true;
            return const SystemCheckPage();
          })),
      'b27_modelle': (const Size(412, 1000), const SettingsPage(initial: 'models')),
      'b28_skill': (const Size(412, 1000), SkillEditor(skill: app.skills.byId('u-amazon'))),
      'b29_updates': (const Size(412, 1000), const UpdatePage()),
      'b30_hilfe': (const Size(412, 1000), const HelpPage()),
      'b31_tresor': (const Size(412, 1000), const VaultPage()),
      'b32_team_handy': (const Size(412, 900), Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(14), child: TeamWheel(selected: 0, seats: [for (final p in agentPeople.take(3)) WheelSeat(name: p.name, face: p)])))),
      'b5_einstellungen': (const Size(412, 1100), const SettingsPage()),
      'b7_skills': (const Size(412, 1100), const SkillsPage()),
      'b7b_routines': (const Size(412, 1100), const SkillsPage(filter: 'routine')),
      'b7c_interactives': (const Size(412, 1100), const SkillsPage(filter: 'interactive')),
      if (busy != null) 'b6_arbeitet': (const Size(412, 900), home(chat: busy.id)),
      'b43_link': (const Size(412, 260), const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(16), child: Column(children: [VoiceLinkRow(label: 'Pflanzen | BAUHAUS Österreich', url: 'https://www.bauhaus.at/pflanzen/c/10001095')]))))),
      'b22e_update': (const Size(412, 1000), const TimelinePage()),
      'b3i_menue_update': (const Size(412, 900), home()),
      'b40b_team_laeuft': (const Size(412, 900), home(chat: 'umz')),
      'b40_angehalten': (const Size(412, 900), home(chat: 'umz')),
      'b40c_mac_angehalten': (const Size(1440, 900), home(chat: 'umz')),
      'b41_vorher': (const Size(412, 700), home()),
      'b41b_entwurf': (const Size(412, 900), home(chat: 'ent')),
      'b42_erster': (const Size(412, 900), home()),
      'b42b_begleitet': (const Size(412, 900), home(chat: 'ent')),
      'b9_mac': (const Size(1440, 900), home()),
      for (final a in ['chat', 'voice', 'agent', 'mehr']) 'b90_mac_$a': (const Size(1440, 940), AreaPage(area: a)),
      'b90e_schmal': (const Size(1120, 700), const AreaPage(area: 'agent')),
      'b91_mac_steuern': (const Size(1440, 900), const MacControlPage()),
      'b91b_mac_einrichten': (const Size(1440, 940), const MacControlPage()),
      'b91c_mac_zusatz': (const Size(1440, 1040), const MacControlPage()),
      'b96_geraet': (const Size(400, 1060), const DeviceControlPage()),
      'b96b_einrichten': (const Size(400, 900), const DeviceControlPage()),
      'b96c_gesperrt': (const Size(400, 900), const DeviceControlPage()),
      'b96d_freigeben': (const Size(400, 1060), const DeviceControlPage()),
      'b96e_ein': (const Size(400, 900), const DeviceControlPage()),
      'b92_menue_voice': (const Size(412, 900), home()),
      'b93_mac_klick': (const Size(1440, 900), home()),
      'b92b_menue_mehr': (const Size(412, 900), home()),
      'b9b_mac_menue': (const Size(1440, 900), home()),
      'b9c_mac_inbox': (const Size(1440, 900), const TimelinePage()),
      'b9d_mac_freigabe': (const Size(1440, 900), home(chat: demo[0].id)),
      'b9e_mac_einstellungen': (const Size(1440, 900), const SettingsPage()),
      'b9f_mac_skills': (const Size(1440, 900), const SkillsPage()),
      'b9g_mac_gespraech': (const Size(1440, 900), const ConversationPage(preview: true)),
      'b9h_mac_begleiten': (const Size(1440, 900), home(chat: 'c8')),
      'b60_team': (const Size(412, 1000), const TeamAreaPage()),
      'b61_team_ergebnis': (const Size(412, 1500), const TeamTopicPage(teamId: 'shot-team', rootId: 's1')),
      'b62_team_vergleich': (const Size(412, 1300), const TeamTopicPage(teamId: 'shot-team', rootId: 's1', compare: true)),
      'b63_mac_team': (const Size(1440, 1000), const TeamAreaPage()),
      'b64_mac_leiste': (const Size(1440, 900), home()),
      'b21c_begleiten_seite': (const Size(412, 900), home(chat: 'c8')),
      'b21d_begleiten_du': (const Size(412, 900), home(chat: 'c8')),
      'b9m_mac_begleiten_seite': (const Size(1440, 900), home(chat: 'c8')),
      'b9n_mac_begleiten_plan': (const Size(1440, 900), home(chat: 'c8')),
      'b9i_mac_team': (const Size(1440, 900), const TeamPage()),
      'b9j_mac_wissen': (const Size(1440, 900), const KnowledgePage()),
      if (busy != null) 'b9k_mac_arbeitet': (const Size(1440, 900), home(chat: busy.id)),
      'b9l_mac_wetter': (const Size(1440, 900), home(chat: 'c7')),
      'b10_mac_sache': (const Size(1440, 900), home(chat: 'c5')),
      // Startbild nach Tageszeit: morgens (Regen, Termin, Morgen-Übersicht), abends (Schnee, Rückblick), mittags (Sonne)
      'b11_morgen': (const Size(412, 1000), home()),
      'b12_abend': (const Size(412, 1200), home()),
      'b13_sonne': (const Size(412, 600), home()),
      'b14_mac_morgen': (const Size(1440, 900), home()),
      // Meldung oben im Kopf statt unten über dem Eingabefeld
      'b16_meldung': (const Size(412, 700), Stack(fit: StackFit.expand, children: [home(chat: 'c5'), const TopNoticeLayer()])),
      // Gesten als Filmstreifen: je Zeile eine Geste in fünf Standbildern
      'b17_gesten': (
        const Size(620, 900),
        Scaffold(
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (name, mood, gesture) in [
                ('Winken', JunelsMood.ask, JunelsGesture.wave),
                ('Ball blinkt', JunelsMood.info, JunelsGesture.blinkDot),
                ('Ball kreist', JunelsMood.idle, JunelsGesture.orbit),
                ('Hüpfer', JunelsMood.idle, JunelsGesture.hop),
                ('Umsehen', JunelsMood.idle, JunelsGesture.look),
                ('Drehung', JunelsMood.idle, JunelsGesture.spin),
                ('Nicken', JunelsMood.idle, JunelsGesture.nod),
                ('Arbeiten', JunelsMood.working, null),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 110, child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    for (final g in [0.1, 0.3, 0.5, 0.7, 0.9])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: JunelsPose(mood: mood, gesture: gesture, g: g, t: gesture == null ? g * 1.8 : 0.1, size: 64),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ),
      // Jede Stimme hat ihre Figur; darunter dieselben Figuren in allen Zuständen
      'b102_agents': (
        const Size(1100, 760),
        Scaffold(
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(alignment: WrapAlignment.center, spacing: 18, runSpacing: 14, children: [
                for (final p in agentPeople) SizedBox(width: 92, child: Column(children: [JunelsPose(face: p, size: 78), Text(p.name, style: const TextStyle(fontSize: 13))])),
              ]),
              const SizedBox(height: 20),
              Wrap(spacing: 14, children: [
                for (final (m, g, k) in [(JunelsMood.listening, null, 0.0), (JunelsMood.working, null, 0.0), (JunelsMood.ask, null, 0.0), (JunelsMood.warn, null, 0.0), (JunelsMood.idle, JunelsGesture.wave, 0.5), (JunelsMood.idle, JunelsGesture.spin, 0.3)])
                  for (final p in [agentPeople[0], agentPeople[5]]) JunelsPose(face: p, mood: m, gesture: g, g: k, size: 70),
              ]),
            ]),
          ),
        ),
      ),
      for (final (k, size, page) in [
        ('b102b_mac_ergebnis', const Size(1440, 900), const TeamTopicPage(teamId: 'future', rootId: 'fu-run')),
        ('b102c_ergebnis', const Size(412, 1500), const TeamTopicPage(teamId: 'future', rootId: 'fu-run')),
        ('b102d_mac_laeuft', const Size(1440, 900), const TeamTopicPage(teamId: 'future', rootId: 'fu-live', tab: 3)),
        ('b102e_mac_bereich', const Size(1440, 900), const TeamAreaPage(teamId: 'shot-team')),
        ('b102f_bereich', const Size(412, 1000), const TeamAreaPage(teamId: 'shot-team')),
        ('b102g_mitglieder', const Size(412, 1400), const TeamAreaPage(teamId: 'shot-team', tab: 1)),
        ('b102h_regeln', const Size(412, 1700), const TeamAreaPage(teamId: 'shot-team', tab: 2)),
        ('b102i_auftrag', const Size(412, 900), const TeamOrderPage(teamId: 'shot-team', basedOnId: 's2')),
        ('b102j_bericht', const Size(412, 1300), const TeamTopicPage(teamId: 'future', rootId: 'fu-run', tab: 1)),
        ('b102k_tablet', const Size(1280, 800), const TeamTopicPage(teamId: 'future', rootId: 'fu-run', tab: 2)),
        ('b103_leitung', const Size(412, 1000), const TeamMemberPage(teamId: 'shot-team', profileId: '', lead: true)),
        ('b103b_mac_leitung', const Size(1440, 1000), const TeamMemberPage(teamId: 'future', profileId: 'shot-b', lead: true)),
        ('b103c_menue', const Size(412, 1000), const TeamAreaPage(teamId: 'shot-team', tab: 1)),
        ('b103d_tauschen', const Size(412, 1000), const TeamAreaPage(teamId: 'shot-team', tab: 1)),
        ('b103e_mac_tauschen', const Size(1440, 900), const TeamAreaPage(teamId: 'shot-team', tab: 1)),
        ('b102l_laeuft', const Size(412, 1100), const TeamTopicPage(teamId: 'future', rootId: 'fu-live')),
      ])
        k: (size, page),
      // alle Aufmachungen der Figur nebeneinander
      'b15_figuren': (
        const Size(900, 300),
        Scaffold(
          backgroundColor: const Color(0xFF3F5468),
          body: Center(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final (name, look) in [
                ('Regen', JunelsLook.of('rain', DateTime(2026, 5, 20))),
                ('Regen + Wind', JunelsLook.of('rain', DateTime(2026, 5, 20), wind: 45)),
                ('Wind', JunelsLook.of('cloud', DateTime(2026, 5, 20), wind: 45)),
                ('Sonne', JunelsLook.of('sun', DateTime(2026, 7, 10))),
                ('Winter', JunelsLook.of('cloud', DateTime(2027, 1, 15))),
                ('Wintersonne', JunelsLook.of('sun', DateTime(2027, 1, 15))),
                ('Ostern', JunelsLook.of('cloud', DateTime(2026, 4, 5))),
                ('Weihnachten', JunelsLook.of('cloud', DateTime(2026, 12, 24))),
              ])
                Column(mainAxisSize: MainAxisSize.min, children: [
                  JunelsFigure(mood: JunelsMood.idle, size: 92, look: look),
                  const SizedBox(height: 10),
                  Text(name, style: const TextStyle(fontSize: 12, color: Colors.white)),
                ]),
            ]),
          ),
        ),
      ),
      // alle Kostüme
      'b18_kostueme': (
        const Size(1000, 460),
        Scaffold(
          backgroundColor: const Color(0xFF3F5468),
          body: Center(
            child: Wrap(spacing: 14, runSpacing: 14, alignment: WrapAlignment.center, children: [
              for (final e in junelsCostumes.entries)
                SizedBox(
                  width: 100,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    JunelsFigure(mood: JunelsMood.idle, size: 84, look: JunelsLook(wear: e.value.$2)),
                    const SizedBox(height: 6),
                    Text(e.value.$1, style: const TextStyle(fontSize: 12, color: Colors.white)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
      // Langer eingefügter Auftrag: eingeklappt, Antwort direkt darunter; auch nach dem Wechsel aus einem gescrollten Chat
      for (final k in ['b83_langer_auftrag', 'b83b_aufgeklappt', 'b83c_gewechselt']) k: (const Size(412, 860), home(chat: 'lang')),
      'b83d_mac': (const Size(1440, 900), home(chat: 'lang')),
      'b84_skill_whatsapp': (const Size(412, 860), home(chat: 'wa')),
      for (final k in ['b85_mitschrift', 'b85b_original']) k: (const Size(412, 1300), home(chat: 'ms')),
      'b85c_alt': (const Size(412, 860), home(chat: 'ms0')),
      'b85d_dialog': (const Size(412, 860), home(chat: 'ms')),
      'b85e_klein': (const Size(320, 1300), home(chat: 'ms')),
      'b85f_mac': (const Size(1440, 1000), home(chat: 'ms')),
      // Zeitlauf: zu, aufgeklappt, schmal, am Mac, Ergebnis
      for (final k in ['b80_zeitlauf', 'b80b_offen', 'b80c_monat', 'b80e_suche']) k: (const Size(412, 1100), const TimelinePage()),
      'b80d_klein': (const Size(320, 800), const TimelinePage()),
      'b81_mac_zeitlauf': (const Size(1440, 900), home(chat: AppController.feedId)),
      'b81b_mac_offen': (const Size(1440, 900), const TimelinePage()),
      'b82_ergebnis': (const Size(412, 1000), const TimelinePage()),
      // unklar, ob gesendet / gebucht; Schritte mit Beleg (zuletzt, weil sie den Bestand ändern)
      'b74_mail_unklar': (const Size(412, 900), home(chat: 'ent')),
      'b74b_mail_klein': (const Size(320, 760), home(chat: 'ent')),
      'b74c_mac_mail': (const Size(1440, 900), home(chat: 'ent')),
      'b75_job_unklar': (const Size(412, 700), const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(16), child: SingleChildScrollView(child: JobPanel(jobId: 'unklar')))))),
      'b76_beleg': (const Size(412, 900), home(chat: 'c8')),
      'b76b_nicht_bestaetigt': (const Size(412, 900), home(chat: 'c8')),
      'b76c_mac_beleg': (const Size(1440, 900), home(chat: 'c8')),
      'b99_team_mitglied': (const Size(412, 1900), const TeamMemberPage(teamId: 'shot-team', profileId: 'shot-a')),
      'b99b_mac_mitglied': (const Size(1440, 1000), const TeamMemberPage(teamId: 'shot-team', profileId: 'shot-a')),
      'b99c_skill_wahl': (const Size(1440, 1000), const TeamMemberPage(teamId: 'shot-team', profileId: 'shot-a')),
      // Tablet quer: überall derselbe Rand und die volle Breite
      for (final k in ['b100_tablet_start', 'b100f_wechsel']) k: (const Size(1480, 924), home()),
      'b100b_tablet_chat': (const Size(1480, 924), home(chat: 'c5')),
      'b100c_tablet_dokumente': (const Size(1480, 924), const DocumentsPage()),
      for (final k in ['b101_hinweis', 'b101b_hinweis_spaeter']) k: (const Size(412, 900), Stack(fit: StackFit.expand, children: [home(), const TopNoticeLayer()])),
      'b101c_wartung': (const Size(412, 500), const SettingsPage(initial: 'maint')),
      for (final (k, w, size) in const [
        ('b105_spricht', 'spricht', Size(412, 860)),
        ('b105b_notiert', 'notiert', Size(412, 860)),
        ('b105c_wahl', 'wahl', Size(412, 860)),
        ('b105d_fertig', 'fertig', Size(412, 860)),
        ('b105e_ziel_frage', 'ziel', Size(412, 860)),
        ('b105f_mac_spricht', 'spricht', Size(1440, 900)),
        ('b105g_mac_wahl', 'wahl', Size(1440, 900)),
        ('b105s_klein', 'wahl', Size(360, 660)),
      ])
        k: (size, Builder(builder: (_) => StandupPage(teamId: 'su', talk: _suTalk))),
      'b105h_start': (const Size(412, 900), const StandupStartPage(teamId: 'su')),
      'b105i_start_thema': (const Size(412, 900), const StandupStartPage(teamId: 'su', pick: 2)),
      'b105j_ziel': (const Size(412, 1000), const TeamGoalPage(teamId: 'su')),
      'b105k_zeit': (const Size(412, 860), const StandupPlanPage(teamId: 'su')),
      'b105l_team': (const Size(412, 1000), const TeamAreaPage(teamId: 'su')),
      'b105m_regeln': (const Size(412, 1000), const TeamAreaPage(teamId: 'su', tab: 2)),
      'b105n_lesen': (const Size(412, 1400), const TeamTopicPage(teamId: 'su', rootId: 'su-voice')),
      'b105o_still': (const Size(412, 1100), const TeamTopicPage(teamId: 'su', rootId: 'su-still')),
      'b105p_mac_team': (const Size(1440, 900), const TeamAreaPage(teamId: 'su')),
      'b105q_start_handy': (const Size(412, 1000), home()),
      'b105r_ablauf': (const Size(412, 860), Builder(builder: (_) => StandupPage(teamId: 'su', talk: _suTalk))),
      'b104_ablauf': (const Size(412, 800), Builder(builder: (_) {
        if (!app.flows.flows.any((f) => f.id == 'f9')) {
          final w = Workflow(id: 'f9', name: 'Tägliche Tech-News Zusammenfassung');
          w.nodes.addAll([
            FlowNode(id: 'a', type: FlowNodeType.trigger, title: 'Tägliche Zeitplanung', config: {'mode': 'schedule', 'hour': 7, 'minute': 0, 'days': 'daily'}),
            FlowNode(id: 'b', type: FlowNodeType.agent, title: 'Tech-News Suchen'),
            FlowNode(id: 'c', type: FlowNodeType.notify, title: 'Push-Benachrichtigung', config: {'title': 'News', 'text': '{{vorher}}'}),
          ]);
          w.connect('a', 'b');
          w.connect('b', 'c');
          app.flows.flows.add(w);
          app.flows.state['f9'] = {'a': 'done', 'b': 'done', 'c': 'done'};
        }
        return const FlowEditor(id: 'f9');
      })),
      'b101d_mac_wartung': (const Size(1440, 800), const SettingsPage(initial: 'maint')),
      'b100d_tablet_skills': (const Size(1480, 924), const SkillsPage()),
      'b100e_tablet_einstellungen': (const Size(1480, 924), const SettingsPage()),
      'b100g_tablet_hoch': (const Size(924, 1480), home()),
    };
    final today = DateTime.now();
    DateTime at(int h, int m) => DateTime(today.year, today.month, today.day, h, m);
    String iso(int i) => at(12, 0).add(Duration(days: i)).toIso8601String().substring(0, 10);
    ChatEntry wx(int code, double temp, DateTime time) => ChatEntry(
        role: 'assistant',
        text: 'Wetter für Wien.',
        time: time,
        weather: weatherCardData({
          'name': 'Wien'
        }, {
          'current': {'temperature_2m': temp, 'weather_code': code, 'wind_speed_10m': code == 61 ? 42 : 8},
          'daily': {
            'time': [for (var i = 0; i < 7; i++) iso(i)],
            'weather_code': [code, 3, 3, 2, 61, 3, 0],
            'temperature_2m_min': [temp - 3, -2, 0, 1, 2, 0, -3],
            'temperature_2m_max': [temp + 2, 2, 4, 6, 5, 4, 2],
            'precipitation_probability_max': [70, 80, 20, 10, 60, 25, 5],
          },
        }, 0, english: appLang == 'en').cast<String, dynamic>());
    final sky = Conversation(id: 'c-himmel', title: 'Wetter heute');
    app.conversations.add(sky);
    final prep = <String, void Function()>{
      for (final k in ['b33_anleitung', 'b33b_schritte'])
        k: () {
          app.settings.snoozed = {};
        },
      for (final (k, st, full) in [('b20_gespraech', ConvState.speaking, true), ('b20b_gespraech_leer', ConvState.listening, false), ('b20c_gespraech_klein', ConvState.hearing, true)])
        k: () {
          final v = app.conversation;
          v.state.value = st;
          v.turns.value = !full
              ? const []
              : const [
                  VoiceTurn(user: true, text: 'Bereite den Workshop am Donnerstag vor. Nimm die Notizen vom letzten Mal.'),
                  VoiceTurn(user: false, text: 'Hab sie gefunden. Letztes Mal kamen die Fragen zu kurz. Soll ich diesmal mehr Zeit einplanen?'),
                ];
          v.consentPrompt.value = k == 'b20c_gespraech_klein' ? 'Wetter für Donnerstag nachsehen' : null;
        },
      for (final k in ['b21_begleiten', 'b21b_begleiten_klein', 'b21c_begleiten_seite', 'b21d_begleiten_du', 'b9m_mac_begleiten_seite', 'b9n_mac_begleiten_plan'])
        k: () {
          final page = k == 'b21c_begleiten_seite' || k == 'b9m_mac_begleiten_seite';
          GuideStage.pageForShots = Container(
              color: const Color(0xFFF3F4F6),
              alignment: Alignment.center,
              child: const Text('Webseite', style: TextStyle(color: Color(0xFF3A4150), fontSize: 24)));
          app.browser
            ..expanded = page
            ..title = 'Termin buchen – Studio Hernals';
          app.conversations.firstWhere((c) => c.id == 'c8').updated = DateTime.now();
          app.conversations.firstWhere((c) => c.id == 'c8').guide = (Guide(goal: 'Friseurtermin am Montag zwischen 17 und 18 Uhr', url: 'https://example.com')
                ..setPlan('Drei Studios vergleichen\nHaarschnitt wählen\nMontag, 17:20 wählen\nKontaktdaten eintragen\nTermin bestätigen (du)')
                ..steps[0].status = 'erledigt'
                ..steps[1].status = 'erledigt'
                ..steps[2].status = k == 'b21d_begleiten_du' ? 'erledigt' : 'aktiv'
                ..steps[3].status = k == 'b21d_begleiten_du' ? 'erledigt' : 'offen'
                ..steps[4].status = k == 'b21d_begleiten_du' ? 'aktiv' : 'offen'
                ..log.addAll([
                  {'n': '1', 'was': '„Haarschnitt“ gewählt', 'warum': 'Steht in deinem Auftrag', 'ergebnis': '3 Studios gefunden', 'art': 'wahl'},
                  {'n': '2', 'was': 'Studio Hernals geöffnet', 'warum': 'Einziges mit freiem Termin um 17 Uhr', 'ergebnis': 'Kalender ist offen', 'art': 'schritt'},
                ]))
              .toJson();
        },
      for (final k in ['b74_mail_unklar', 'b74b_mail_klein', 'b74c_mac_mail'])
        k: () => app.conversations.firstWhere((c) => c.id == 'ent').entries.last
          ..text = 'Die E-Mail an Sarah ist fertig.'
          ..actions[0] = {'status': 'unklar', 'type': 'email', 'name': 'Sarah Berger', 'to': 'sarah@example.com', 'subject': 'Workshop am Donnerstag, 10 Uhr', 'body': 'Hallo Sarah, der Workshop startet am Donnerstag um 10 Uhr. Passt das für dich?'},
      'b75_job_unklar': () => app.webJobs.jobs.add(WebJob(id: 'unklar', title: 'Friseurtermin', goal: 'Termin am Montag buchen', status: 'problem', current: 2,
          problem: '„Termin buchen“ wurde gedrückt, aber die Seite zeigt keine Bestätigung. Damit nichts doppelt passiert, drückt Belvin nicht noch einmal. Schau bitte nach.', steps: [
            JobStep('Studio Hernals öffnen', status: 'ok', note: 'Kalender ist offen'),
            JobStep('Montag, 17:20 wählen', status: 'ok', note: 'Haarschnitt, € 38,90'),
            JobStep('Termin absenden', status: 'unklar', note: 'Die Startseite ist offen', pressed: 'Termin buchen', pressedAt: DateTime(2026, 12, 30, 9, 5)),
            JobStep('Bestätigung zusammenfassen'),
          ])),
      for (final k in ['b76_beleg', 'b76b_nicht_bestaetigt', 'b76c_mac_beleg'])
        k: () {
          final g = Guide(goal: 'Friseurtermin am Montag zwischen 17 und 18 Uhr', url: 'https://example.com')..setPlan('Drei Studios vergleichen\nHaarschnitt wählen\nMontag, 17:20 wählen\nKontaktdaten eintragen\nTermin absenden');
          g
            ..complete(1, proof: 'Studio Hernals: Montag frei')
            ..complete(2)
            ..complete(3, proof: 'Montag, 4. Jänner, 17:20 Uhr')
            ..complete(4, proof: 'alle Pflichtfelder ausgefüllt')
            ..complete(5, proof: k == 'b76b_nicht_bestaetigt' ? '' : 'Vielen Dank! Ihre Buchungsnummer lautet SH-4821.');
          app.browser
            ..expanded = false
            ..handOverMessage = null;
          app.running = false;
          app.conversations.firstWhere((c) => c.id == 'c8')
            ..updated = DateTime.now()
            ..guide = g.toJson();
        },
      for (final k in ['b85_mitschrift', 'b85b_original', 'b85c_alt', 'b85d_dialog', 'b85e_klein', 'b85f_mac']) k: _meetingDemo,
      'b97_internet': () {
        app.pendingDecision.value = ChatDecision('internet', 'Websuche nach „besten fernseher helles wohnzimmer“', why: tr('Dafür ist mein eingebautes Wissen zu alt. Mit dem Internet bekommst du den heutigen Stand.'));
      },
      for (final k in ['b40_angehalten', 'b40c_mac_angehalten']) k: () => app.pendingDecision.value = null,
      for (final k in ['b100_tablet_start', 'b100g_tablet_hoch', 'b100f_wechsel']) k: () => TodayPanel.threadOnWide = true,
      'b100b_tablet_chat': () => TodayPanel.threadOnWide = false,
      for (final (k, w) in const [('b105_spricht', 'spricht'), ('b105b_notiert', 'notiert'), ('b105c_wahl', 'wahl'), ('b105d_fertig', 'fertig'), ('b105e_ziel_frage', 'ziel'), ('b105f_mac_spricht', 'spricht'), ('b105g_mac_wahl', 'wahl'), ('b105s_klein', 'wahl')])
        k: () => _suAt(w),
      for (final k in ['b105h_start', 'b105i_start_thema', 'b105j_ziel', 'b105k_zeit', 'b105l_team', 'b105m_regeln', 'b105n_lesen', 'b105o_still', 'b105p_mac_team', 'b105q_start_handy']) k: () => _standupDemo(),
      'b105r_ablauf': () {
        final t = _standupDemo();
        _suTalk = StandupTalk(app, t, run: TeamRun.fromJson('su', t.history.firstWhere((h) => h['id'] == 'su-still')), sound: false);
      },
      for (final k in ['b102b_mac_ergebnis', 'b102c_ergebnis', 'b102j_bericht', 'b102k_tablet']) k: () => _futureDemo(),
      for (final k in ['b102d_mac_laeuft', 'b102l_laeuft']) k: () => _futureDemo(running: true),
      for (final k in ['b102e_mac_bereich', 'b102f_bereich', 'b102g_mitglieder', 'b103_leitung', 'b103c_menue', 'b103d_tauschen', 'b103e_mac_tauschen']) k: () => app.teamBoard.run = null,
      'b103b_mac_leitung': () {
        _futureDemo();
        app.teams.byId('future')!.leadId = 'shot-b';
      },
      for (final k in ['b96_geraet', 'b96b_einrichten', 'b96c_gesperrt', 'b96d_freigeben', 'b96e_ein'])
        k: () {
          DeviceControlPage.preview = (k == 'b96_geraet', k != 'b96b_einrichten' && k != 'b96_geraet');
          DeviceControlPage.previewStep = k == 'b96d_freigeben' ? 1 : k == 'b96e_ein' ? 2 : 0;
          app.settings.floatBelvin = true;
          app.settings.allowedApps
            ..clear()
            ..addAll([for (final (n, id) in [('Spotify', 'com.spotify.music'), ('Notizen', 'com.google.android.keep')]) AllowedApp(name: n, id: id, computer: true).toJson()]);
        },
      for (final k in ['b90_mac_agent', 'b90e_schmal', 'b91_mac_steuern', 'b91b_mac_einrichten', 'b91c_mac_zusatz'])
        k: () {
          MacControlPage.preview = true;
          MacControlPage.previewState = (helper: true, click: k != 'b91b_mac_einrichten', screen: k != 'b91b_mac_einrichten' && k != 'b91c_mac_zusatz');
          app.settings.allowedApps
            ..clear()
            ..addAll([
              if (k != 'b91b_mac_einrichten')
                for (final (n, id, on) in [('Notizen', 'com.apple.Notes', true), ('Kalender', 'com.apple.iCal', true), ('Finder', 'com.apple.finder', true), ('Musik', 'com.apple.Music', false)])
                  AllowedApp(name: n, id: id, computer: on).toJson(),
            ]);
        },
      'b84_skill_whatsapp': () {
        final t = DateTime.now();
        const msg = 'Guten Morgen! Draußen ist es heute ganz schön kalt mit -4 Grad. Ich hoffe, dein Arbeitstag vergeht schnell. Schönen Tag!';
        app.conversations.add(Conversation(id: 'wa', title: '/daily-whatsapp', updated: t, seen: t)
          ..entries.addAll([
            ChatEntry(role: 'user', text: '/daily-whatsapp', time: t),
            ChatEntry(role: 'assistant', skill: 'Tägliche WhatsApp', time: t, text: draftNote('Lisa'), steps: [StepLog(step: 1)..tool = 'weather', StepLog(step: 2)..tool = 'compose_whatsapp'],
                sources: const [SourceRef('web', 'open-meteo.com', 'https://open-meteo.com')])
              ..actions.add({'type': 'whatsapp', 'to': '436641234567', 'name': 'Lisa', 'body': msg, 'status': 'pending'}),
          ]));
      },
      for (final k in ['b83_langer_auftrag', 'b83b_aufgeklappt', 'b83c_gewechselt', 'b83d_mac'])
        k: () {
          if (app.conversations.any((c) => c.id == 'lang')) return;
          const law = 'Die angebotenen Vorsorgewohnungen können ausschließlich zum Bruttokaufpreis für Eigennutzer erworben werden. Ein Ankauf zu einem Vorsorgekaufpreis netto mit gesondert ausgewiesener Umsatzsteuer ist nicht vorgesehen.';
          final t = DateTime.now();
          app.conversations.add(Conversation(id: 'lang', title: 'erkläre: Zusätzliche Informationen', updated: t, seen: t)
            ..entries.addAll([
              for (var i = 0; i < 12; i++) ...[
                ChatEntry(role: 'user', text: 'Frage $i', time: t),
                ChatEntry(role: 'assistant', text: 'Antwort $i', time: t, steps: [StepLog(step: 1)..tool = 'web_search']),
              ],
              ChatEntry(role: 'user', text: 'erkläre:\nZusätzliche Informationen:\n${List.filled(6, law).join('\n')}', time: t),
              ChatEntry(role: 'assistant', text: 'Kurz gesagt: Du zahlst den **Bruttopreis**, die Umsatzsteuer steckt schon drin.\n\n${List.generate(14, (i) => '- Punkt ${i + 1}: Erklärung in einem Satz').join('\n')}', time: t, steps: [StepLog(step: 1)..tool = 'web_search']),
            ]));
        },
      for (final k in ['b80_zeitlauf', 'b80b_offen', 'b80c_monat', 'b80d_klein', 'b80e_suche', 'b81_mac_zeitlauf', 'b81b_mac_offen', 'b82_ergebnis']) k: _timelineDemo,
      'b11_morgen': () {
        TodayPanel.clock = () => at(8, 10);
        // nur noch das Wetter dieser Bilder zählt
        for (final c in app.conversations) {
          for (final e in c.entries) {
            e.weather = null;
          }
        }
        sky.entries.add(wx(61, 6.2, at(7, 2)));
        final p = SavedPrompt(id: 'p-morgen', title: 'Morgen-Übersicht', text: 'Termine, Wetter, Nachrichten', schedule: ScheduleKind.daily, hour: 7, minute: 0, lastRun: at(7, 0));
        app.prompts.removeWhere((x) => x.title == 'Morgen-Übersicht');
        app.prompts.add(p);
        app.feed.entries.add(ChatEntry(
            role: 'assistant',
            time: at(7, 1),
            originId: 'prompt:p-morgen',
            text: 'Heute zwei Termine: 14:00 Zahnarzt Dr. Huber, 18:30 Elternabend. Regen bis mittags, 4 bis 8 °C – Schirm einpacken.'));
        app.settings.feedSeen = at(7, 5);
        app.nextEvent = CalendarEvent('Zahnarzt Dr. Huber', at(14, 0), at(14, 45));
      },
      'b12_abend': () {
        TodayPanel.clock = () => at(19, 40);
        sky.entries.add(wx(71, -0.6, at(17, 30)));
        app.nextEvent = null;
        for (final c in app.conversations.where((c) => c.id == 'c5' || c.id == 'c7')) {
          c.entries.add(ChatEntry(role: 'assistant', text: 'Erledigt.', time: at(16, 20)));
          c.seen = at(19, 0);
        }
      },
      'b13_sonne': () {
        TodayPanel.clock = () => at(13, 0);
        sky.entries.add(wx(0, 21.4, at(12, 10)));
        app.nextEvent = CalendarEvent('Team-Meeting', at(15, 30), at(16, 0));
      },
      'b16_meldung': () => TopNotice.show(const Text('Danke für die Bewertung.'), action: SnackBarAction(label: 'Kommentar', onPressed: () {})),
      'b15_figuren': TopNotice.hide,
      'b14_mac_morgen': () {
        TodayPanel.clock = () => at(8, 10);
        sky.entries.add(wx(61, 6.2, at(7, 2)));
        app.nextEvent = CalendarEvent('Zahnarzt Dr. Huber', at(14, 0), at(14, 45));
      },
    };
    final steps = <String, Future<void> Function()>{
      'b21_begleiten': () async {
        final n = find.byType(GuideSteps).evaluate().length;
        await tester.tap(find.descendant(of: find.byType(GuideHeader), matching: find.text('Chat')));
        await tester.pump(const Duration(milliseconds: 400));
        final chat = find.byType(GuideSteps).evaluate().isEmpty;
        await tester.tap(find.descendant(of: find.byType(GuideHeader), matching: find.text('Schritte')));
        await tester.pump(const Duration(milliseconds: 400));
        // ignore: avoid_print
        print('Bild-Begleiten: Schritte $n, Chat $chat ${n == 1 && chat && find.byType(GuideSteps).evaluate().length == 1 ? 'ok' : 'FEHLT error'}');
      },
      for (final k in ['b40_angehalten', 'b40c_mac_angehalten'])
        k: () async {
          if (!app.pausedHere) await tester.tap(find.text('Anhalten'));
          await tester.pump(const Duration(milliseconds: 200));
          final shown = find.text('Umlenken').evaluate().isNotEmpty && app.pausedHere;
          // eine neue Vorgabe lässt das Team weiterarbeiten und steht im Verlauf
          await tester.runAsync(() => app.send('Doch lieber nach Graz'));
          await tester.pump(const Duration(milliseconds: 200));
          final on = !app.pausedHere && app.teamHere!.notes.contains('Doch lieber nach Graz') && app.current!.entries.any((e) => e.role == 'user' && e.text == 'Doch lieber nach Graz');
          // ignore: avoid_print
          print('Bild-Umlenken: angehalten $shown, weiter $on ${shown && on ? 'ok' : 'FEHLT error'}');
          app.current!.entries.removeWhere((e) => e.text == 'Doch lieber nach Graz');
          app.teamHere!.notes.clear();
          app.pauseHere();
          await tester.pump(const Duration(milliseconds: 200));
        },
      'b41_vorher': () async {
        final ctx = ShellControls.navigatorKey.currentState!.overlay!.context;
        confirmChange(ctx, '2 Termine ändern?', '→ Mo 4.1. 14:00–15:00 Team-Meeting  ⇒  Mo 4.1. 15:00–16:00 Team-Meeting\n✕ Fr 8.1. 19:00–21:00 Abendessen – absagen').ignore();
        await tester.pump();
      },
      'b41b_entwurf': () async {
        await tester.ensureVisible(find.text('Was ist anders?').last);
        await tester.tap(find.text('Was ist anders?').last);
        await tester.pump();
      },
      'b42_erster': () async {
        openFirstTask(ShellControls.navigatorKey.currentState!.overlay!.context).ignore();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.tap(find.text('Etwas vorbereiten'));
      },
      'b42b_begleitet': () async {
        app.settings.firstTask = 'ent';
        app.refreshUi();
        await tester.pump();
      },
      for (final k in ['b101_hinweis', 'b101b_hinweis_spaeter'])
        k: () async {
          app.updates.available.value = UpdateInfo('1.300.0', 999, '1.300.0: Mac im neuen Design, Benachrichtigungen zeigen Updates', '2027-01-02 10:00', '', '', 0);
          showUpdateNotice(app);
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }
          final card = find.descendant(of: find.byType(TopNoticeLayer), matching: find.text('Zum Update')).evaluate().length == 1;
          // ignore: avoid_print
          print('Bild-Hinweis: gelbe Karte ${card ? 'ok' : 'FEHLT error'}');
          if (k == 'b101b_hinweis_spaeter') await tester.tap(find.descendant(of: find.byType(TopNoticeLayer), matching: find.text('Später')));
        },
      // ganzes Standup ohne Ton durchspielen: Auftrag, Entscheidung, Abschluss, gespeichert mit Voice
      'b105r_ablauf': () async {
        final k = _suTalk!;
        unawaited(k.start());
        await tester.pump(const Duration(milliseconds: 50));
        k.say('Anna, schau auch, ob man die Apps ohne Internet nutzen kann.', typed: true);
        await tester.pump(const Duration(milliseconds: 50));
        k.next();
        await tester.pump(const Duration(milliseconds: 50));
        final paul = k.cur == 1 && k.phase == TalkPhase.decide;
        k.say('Die kurze, bitte.', typed: true);
        await tester.pump(const Duration(milliseconds: 50));
        for (var i = 0; i < 4; i++) {
          k.next();
          await tester.pump(const Duration(milliseconds: 50));
        }
        final s = k.standup;
        final saved = app.teams.byId('su')!.history.firstWhere((h) => h['id'] == 'su-still')['standup'] as Map;
        final ok = paul && k.phase == TalkPhase.done && s.orders.length == 1 && s.orders.single.who == 'su-1' && s.decided.length == 1 && saved['voice'] == true && (saved['talk'] as List).length >= 7;
        print('Bild-Standup: Paul fragt $paul, Ende ${k.phase.name}, Aufträge ${s.orders.length}, entschieden ${s.decided.map((d) => d.$2).join()}, Zeilen ${(saved['talk'] as List?)?.length} ${ok ? 'ok' : 'FEHLT error'}');
      },
      'b101c_wartung': () async {
        TopNotice.hide();
        app.refreshUi();
      },
      'b22e_update': () async {
        app.updates.available.value = UpdateInfo('1.300.0', 999, '1.300.0: Mac im neuen Design, Benachrichtigungen zeigen Updates', '2027-01-02 10:00', '', '', 0);
        await tester.pump();
      },
      for (final k in ['b3i_menue_update', 'b9b_mac_menue']) k: () => tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first),
      for (final (k, taps) in [('b80b_offen', ['Kommt noch']), ('b80c_monat', ['Letzte Woche', 'November']), ('b81b_mac_offen', ['Gestern', 'Letzte Woche']), ('b82_ergebnis', ['Tägliche Tech-News'])])
        k: () async {
          for (final x in taps) {
            final f = find.textContaining(x);
            final list = find.descendant(of: find.byType(TimelineBody), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)).first;
            for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
              await tester.drag(list, const Offset(0, -300), warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 50));
            }
            if (f.evaluate().isEmpty) continue; // Monat hängt vom Tag des Laufs ab
            await tester.ensureVisible(f.first);
            await tester.pump(const Duration(milliseconds: 100));
            await tester.tap(f.first);
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
          if (k == 'b82_ergebnis') {
            // ignore: avoid_print
            print('Bild-Zeitlauf: gelesen ${app.settings.feedRead.isNotEmpty && find.text('Andere Ausgaben').evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}'.replaceAll('\n', ' '));
          }
        },
      'b83_langer_auftrag': () async {
        // ignore: avoid_print
        print('Bild-Langer Auftrag: ${find.textContaining('Kurz gesagt', findRichText: true).hitTestable().evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
      },
      'b85b_original': () async {
        Future<void> go(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(f);
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }
        }

        await go(find.text('Übernehmen').first);
        final conv = app.conversations.firstWhere((c) => c.id == 'ms');
        final t = MeetingNotes.fromJson(conv.entries.first.meeting).todos.first;
        final took = t.added && app.notifier.todo(t.id)?.title == t.text;
        await go(find.byType(Checkbox).first);
        final done = app.notifier.todo(t.id)?.done == true;
        await go(find.byIcon(Icons.format_quote).last);
        // ignore: avoid_print
        print('Bild-Mitschrift: übernommen $took, abgehakt $done, Original ${find.textContaining('Letzter Satz').evaluate().isNotEmpty} ${took && done && find.textContaining('Letzter Satz').evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
      },
      'b85d_dialog': () async {
        await tester.tap(find.textContaining('Angebot an die Druckerei').hitTestable().last);
        await tester.pump(const Duration(milliseconds: 400));
      },
      'b83b_aufgeklappt': () => tester.tap(find.text('Ganz anzeigen').hitTestable().first),
      'b83c_gewechselt': () async {
        Future<void> go() async {
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }
        }

        app.selectConversation(app.conversations.firstWhere((c) => c.id == 'c1'));
        await go();
        app.selectConversation(app.conversations.firstWhere((c) => c.id == 'lang'));
        await go();
        // ignore: avoid_print
        print('Bild-Chat gewechselt: ${find.textContaining('Kurz gesagt', findRichText: true).hitTestable().evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
      },
      'b80e_suche': () async {
        await tester.tap(find.byTooltip('Suchen').first);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.enterText(find.byType(TextField).first, 'lissabon');
        await tester.pump(const Duration(milliseconds: 300));
      },
      for (final k in ['b76_beleg', 'b76b_nicht_bestaetigt'])
        k: () async {
          await tester.tap(find.text('Schritte').hitTestable().first);
          await tester.pump(const Duration(milliseconds: 300));
        },
      'b71_hinweis': () async => MenuHint.phase.value = HintPhase.text,
      'b71b_hinweis_wartet': () async {
        MenuHint.kind = HintKind.waiting;
        MenuHint.waiting = 2;
        MenuHint.phase.value = HintPhase.text;
      },
      'b72_mac_hinweis': () async {
        MenuHint.kind = HintKind.menu;
        MenuHint.phase.value = HintPhase.text;
      },
      'b72b_mac_belvin': () async {
        await tester.tap(find.descendant(of: find.byType(MacSidebar), matching: find.byTooltip('Schnellmenü')).first);
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        // ignore: avoid_print
        print('Bild-Belvin: Leiste öffnet Schnellmenü ${find.byType(QuickSheet).evaluate().isNotEmpty && !MenuHint.visible ? 'ok' : 'FEHLT error'}');
      },
      'b3_menue': () => tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first),
      for (final (k, st) in [('b20_gespraech', ConvState.speaking), ('b20b_gespraech_leer', ConvState.listening), ('b20c_gespraech_klein', ConvState.hearing)])
        k: () async => app.conversation.state.value = st,
      'b3e_menue_klein': () => tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first),
      'b3f_menue_tablet': () => tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first),
      'b3c_menue_spaeter': () async {
        await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        // jedes Ziel des Menüs muss über eine Kachel erreichbar sein
        Finder sheet(String t) => find.descendant(of: find.byType(QuickSheet), matching: find.text(t));
        final groups = menuGroups(app);
        for (final g in groups) {
          final more = g.key == 'mehr';
          if (!more) await tester.ensureVisible(sheet(g.title).first);
          await tester.tap(more ? find.descendant(of: find.byType(QuickSheet), matching: find.byTooltip('Mehr')) : sheet(g.title).first);
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          for (final t in g.targets) {
            // ignore: avoid_print
            print('Bild-Ziel ${g.title} / ${t.title}: ${sheet(t.title).evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
          }
          if (more) await tester.tap(find.byTooltip('Schnellmenü schließen'));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        final once = {for (final g in groups) for (final t in g.targets) t.title}.length == groups.fold<int>(0, (a, g) => a + g.targets.length);
        // ignore: avoid_print
        print('Bild-Menü: jedes Ziel einmal ${once ? 'ok' : 'FEHLT error'}');
        await tester.ensureVisible(sheet('Chat').first);
        await tester.tap(sheet('Chat').first);
        await tester.pump(const Duration(milliseconds: 200));
        // ignore: avoid_print
        print('Bild-Wartend: ${nextThings(app, AppColors.slate).map((x) => '${x.kind} | ${x.title} | ${x.action}').join(' ;; ')}');
        final later = find.descendant(of: find.byType(QuickSheet), matching: find.text('Später'));
        await tester.ensureVisible(later);
        await tester.tap(later);
      },
      for (final k in ['b22b_erinnerung', 'b22c_erledigt', 'b22d_spaeter'])
        k: () async {
          Future<void> go() async {
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          final n = app.notifier;
          n.items.removeWhere((i) => i.id.startsWith('shot-'));
          final a = InboxItem(id: 'shot-1', kind: NotifyKind.aktion, title: 'Termine überschneiden sich', body: '„Zahnarzt“ und „Team-Meeting“ um 14:00. Vorschlag: Team-Meeting auf 15:00.', at: DateTime.now());
          final b = InboxItem(id: 'shot-2', kind: NotifyKind.erinnerung, title: 'Schirm einpacken', body: 'Ab 17 Uhr Regen in Wien.', at: DateTime.now());
          n.items.insertAll(0, [a, b]);
          n.markRead(b);
          await go();
          if (k == 'b22b_erinnerung') return;
          await tester.tap(find.textContaining('weitere Sache').hitTestable().first);
          await go();
          final target = k == 'b22c_erledigt' ? find.widgetWithText(FilledButton, 'Erledigt').first : find.text('Später').hitTestable().first;
          await tester.ensureVisible(target);
          await go();
          await tester.tap(target);
          await go();
          if (k == 'b22d_spaeter') return;
          final done = a.done || b.done;
          await tester.tap(find.text('Rückgängig'));
          await go();
          // ignore: avoid_print
          print('Bild-Erledigt: getippt $done, zurück ${!a.done && !b.done} ${done && !a.done && !b.done ? 'ok' : 'FEHLT error'}');
          await tester.tap(find.widgetWithText(FilledButton, 'Erledigt').first);
          await go();
          addTearDown(() => n.items.removeWhere((i) => i.id.startsWith('shot-')));
        },
      for (final k in ['b50_neuer_chat', 'b55_mac_neu'])
        k: () async {
          app.newConversation();
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final n = find.byType(BoardCard).evaluate().length;
          // ignore: avoid_print
          print('Bild-Neu: Karten im neuen Chat $n ${n == 0 && find.textContaining('Weiter in').evaluate().isEmpty && find.text('Was kann ich für dich tun?').evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
        },
      for (final (k, what, then) in [('b51_antworten', 'Antworten', 'Deine Antwort'), ('b52_freigeben', 'Freigeben', 'Bearbeiten'), ('b53_spaeter', 'Später', '1 Std'), ('b54_erledigt', 'Gelesen', 'Rückgängig')])
        k: () async {
          final q = app.conversations.firstWhere((c) => c.id == 'umz');
          if (k == 'b51_antworten') {
            q.entries.last.text = 'Drei Firmen haben geantwortet. Für welchen Tag soll ich anfragen?';
            q.updated = DateTime.now();
            q.seen = DateTime.now().subtract(const Duration(hours: 1));
            app.refreshUi();
          }
          Future<void> go() async {
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          await go();
          final before = find.byType(BoardCard).evaluate().length;
          final btn = find.descendant(of: find.byType(BoardCard), matching: find.text(what)).first;
          await tester.ensureVisible(btn);
          await go();
          await tester.tap(btn);
          await go();
          final after = find.byType(BoardCard).evaluate().length;
          // ignore: avoid_print
          print('Bild-Dashboard: $what → $then, Karten $before→$after ${find.text(then).evaluate().isNotEmpty ? 'ok' : 'FEHLT error'}');
          if (k == 'b54_erledigt') await tester.tap(find.text('Rückgängig'));
          if (k == 'b54_erledigt') q.seen = DateTime.now();
        },
      for (final k in ['b103c_menue', 'b103d_tauschen', 'b103e_mac_tauschen'])
        k: () async {
          Future<void> go(Finder f) async {
            await tester.ensureVisible(f);
            await tester.pump(const Duration(milliseconds: 100));
            await tester.tap(f);
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          final menus = find.byTooltip(tr('Austauschen, bearbeiten, klonen'));
          // Leitung und Mitglieder haben dasselbe Menü
          await go(menus.at(k == 'b103e_mac_tauschen' ? 0 : 1));
          if (k == 'b103c_menue') return;
          await go(find.text(tr('Austauschen')).last);
          final ok = find.byType(AgentPicker).evaluate().length == 1;
          // ignore: avoid_print
          print('Bild-Tauschen: Auswahl offen ${ok ? 'ok' : 'FEHLT error'}');
        },
      for (final k in ['b99b_mac_mitglied', 'b99c_skill_wahl'])
        k: () async {
          Future<void> go(Finder f) async {
            await tester.ensureVisible(f);
            await tester.pump(const Duration(milliseconds: 100));
            await tester.tap(f);
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          if (k == 'b99c_skill_wahl') return go(find.byTooltip(tr('Skill mit Anleitung und Vorlage fest zuteilen')).first);
          final team = app.teams.byId('shot-team')!;
          final before = team.members.length, profiles = app.profiles.length;
          // gespeichert wird wirklich auf die Platte – dafür echte Zeit
          await tester.runAsync(() async {
            await tester.tap(find.byTooltip(tr('Klonen')).first);
            await Future<void>.delayed(const Duration(milliseconds: 600));
          });
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final names = {for (final m in team.members) app.agentFaces[m.profileId]!.name};
          final added = team.members.length == before + 1 && app.profiles.length == profiles + 1 && team.members[1].duty == team.members[0].duty && names.length == before + 1;
          await go(find.byTooltip(tr('Löschen')).first);
          final asked = find.text(tr('Aus dem Team nehmen')).evaluate().isNotEmpty && team.members.length == before + 1;
          // ignore: avoid_print
          print('Bild-Mitglied: dupliziert $added, gefragt $asked ${added && asked ? 'ok' : 'FEHLT error'}');
        },
      'b1b_faden': () async {
        for (final t in ['Kommt noch', 'Vergangen']) {
          await tester.tap(find.text(tr(t)).first);
          await tester.pump(const Duration(milliseconds: 300));
        }
      },
      for (final k in ['b94_mac_zu', 'b94b_mac_plus', 'b94c_mac_wahl', 'b94d_mac_mehr', 'b94e_mac_bereich', 'b94f_mac_suche', 'b95_tag_zu', 'b95b_plus', 'b95c_wahl', 'b95d_klein'])
        k: () async {
          Future<void> go([Finder? f]) async {
            if (f != null) {
              await tester.ensureVisible(f.first);
              await tester.pump(const Duration(milliseconds: 100));
              await tester.tap(f.first);
            }
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          app.settings.dayClosed = false;
          app.refreshUi();
          await go();
          var ok = true;
          switch (k) {
            case 'b95_tag_zu':
              // Tagesfaden: nur Agent zeigen, dann „Neu“ antippen
              await go(find.descendant(of: find.byType(DayThread), matching: find.text('Agent')));
              ok = DayThread.only == ThreadCat.agent && find.text(tr('Jetzt')).evaluate().length == 1;
              addTearDown(() => DayThread.only = null);
            case 'b94_mac_zu':
              await go(find.byTooltip(tr('Dein Tag einklappen')));
              ok = app.settings.dayClosed && find.byTooltip(tr('Dein Tag aufklappen')).evaluate().isNotEmpty;
            case 'b94b_mac_plus':
              await tester.longPress(find.byTooltip(tr('Mitschrift starten')).first);
              await go();
              ok = find.text(tr('Mitschrift starten')).evaluate().isNotEmpty;
            case 'b94c_mac_wahl':
              await go(find.byTooltip(tr('Vorlagen und gespeicherte Prompts')));
              ok = find.byType(BottomSheet).evaluate().isNotEmpty && find.byType(ProfileChip).evaluate().length == 1;
            case 'b94d_mac_mehr':
              await go(find.byTooltip(tr('Antworten, später, beenden')));
              ok = find.descendant(of: find.byType(BottomSheet), matching: find.byType(BoardCard)).evaluate().length == 1;
            case 'b94e_mac_bereich':
              await go(find.descendant(of: find.byType(MacSidebar), matching: find.text('Agent')));
              await tester.enterText(find.descendant(of: find.byType(AreaPage), matching: find.byType(TextField)), 'Such mir einen Tisch');
              await go();
              ok = app.current == null && find.byTooltip(tr('Senden')).evaluate().isNotEmpty;
            case 'b94f_mac_suche':
              await go(find.byTooltip(tr('Sachen durchsuchen …')));
              await tester.enterText(find.byType(HomeSearchField), 'wetter');
              await go();
              ok = find.byTooltip(tr('Suche schließen')).evaluate().isNotEmpty;
              addTearDown(SachenBrowser.search.clear);
            case _:
              await go(find.text('Schreib oder sprich …'));
              if (k == 'b95c_wahl') await go(find.byTooltip(tr('Skill einsetzen (oder / tippen)')));
              ok = find.byType(InternetMenu).evaluate().length == 1;
          }
          // ignore: avoid_print
          print('Bild-Start: $k ${ok ? 'ok' : 'FEHLT error'}');
        },
      'b91c_mac_zusatz': () async {
        await tester.tap(find.text(tr('Stand prüfen')).first);
      },
      'b100f_wechsel': () async {
        // schnell zwischen den Bereichen wechseln: Belvin bleibt im Eingabefeld
        for (final t in ['Voice', 'Agent', 'Chat', 'Voice', 'Chat']) {
          await tester.tap(find.descendant(of: find.byType(MacSidebar), matching: find.text(t)));
          await tester.pump(const Duration(milliseconds: 16));
          app.refreshUi();
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 40));
          }
        }
        final seat = JunelsSeat.page?.currentContext != null && JunelsSeat.pageDepth == ShellControls.pages.value;
        final one = find.byType(AreaPage).evaluate().length == 1;
        // ignore: avoid_print
        print('Bild-Wechsel: Sitz $seat, eine Seite $one ${seat && one ? 'ok' : 'FEHLT error'}');
      },
      'b93_mac_klick': () async {
        Finder rail(String t) => find.descendant(of: find.byType(MacSidebar), matching: find.text(t));
        Future<void> go(Finder f) async {
          await tester.tap(f);
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        await go(rail('Voice'));
        final voice = find.byType(AreaPage).evaluate().length == 1 && MacSidebar.active.value == 'Voice';
        await go(rail('Mehr'));
        await go(find.text('Alle Einstellungen'));
        final set = find.byType(SettingsPage).evaluate().isNotEmpty;
        await go(rail('Start'));
        final start = find.byType(AreaPage).evaluate().isEmpty && find.byType(SettingsPage).evaluate().isEmpty;
        await go(rail('Agent'));
        // ignore: avoid_print
        print('Bild-Leiste: Voice $voice, Einstellungen $set, Start $start ${voice && set && start ? 'ok' : 'FEHLT error'}');
      },
      'b64_mac_leiste': () async {
        await tester.tap(find.descendant(of: find.byType(MacSidebar), matching: find.text('Agent')));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.text('Team beauftragen'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final open = find.byType(TeamAreaPage).evaluate().isNotEmpty;
        // ignore: avoid_print
        print('Bild-Team: Punkt in der Leiste öffnet Ergebnisse ${open ? 'ok' : 'FEHLT error'}');
      },
      'b3i_menue_weg': () async {
        Future<void> go() async {
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
        await go();
        Finder inSheet(String t) => find.descendant(of: find.byType(QuickSheet), matching: find.text(t));
        final first = nextThings(app, AppColors.slate).first;
        final before = nextThings(app, AppColors.slate).length;
        await tester.tap(inSheet(first.drop!.$1));
        await go();
        final after = nextThings(app, AppColors.slate).length;
        await tester.tap(inSheet('Rückgängig'));
        await go();
        final undone = nextThings(app, AppColors.slate).length;
        // Begleitungen: beenden, zurückholen, ruhen lassen
        final conv = app.conversations.firstWhere((c) => c.id == 'c8');
        final old = conv.guide;
        conv.guide = Guide(goal: 'Rentenrechner ausfüllen', url: 'https://example.com').toJson();
        final kept = conv.guide!, stamp = conv.updated, n = app.activeGuides.length;
        await tester.runAsync(() => app.endGuide(conv));
        final ended = app.activeGuides.length;
        await tester.runAsync(() => app.restoreGuide(conv, kept));
        final back = app.activeGuides.length;
        conv.updated = DateTime.now().subtract(const Duration(days: 2));
        final resting = app.activeGuides.length;
        conv.updated = stamp;
        app.refreshUi();
        await go();
        final ok = undone == before && after == before - 1 && ended == n - 1 && back == n && resting == n - 1;
        // ignore: avoid_print
        print('Bild-Loswerden: ${first.drop!.$1} $before→$after→$undone, Begleitung $n→$ended→$back, ruht $resting ${ok ? 'ok' : 'FEHLT error'}');
        addTearDown(() => conv.guide = old);
      },
      for (final k in ['b3g_menue_wann', 'b3h_menue_verschoben'])
        k: () async {
          await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
          Future<void> go() async {
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          Finder inSheet(String t) => find.descendant(of: find.byType(QuickSheet), matching: find.text(t));
          await go();
          final before = (nextThings(app, AppColors.slate).length, app.todoCount);
          await tester.tap(inSheet('Später'));
          await go();
          if (k == 'b3g_menue_wann') return;
          await tester.tap(inSheet('1 Std'));
          await go();
          final after = (nextThings(app, AppColors.slate).length, app.todoCount);
          // ignore: avoid_print
          print('Bild-Später: vorher $before, verschoben $after, gespeichert ${app.settings.snoozed.keys.toList()} ${after.$1 == before.$1 - 1 ? 'ok' : 'FEHLT error'}');
          await tester.tap(inSheet('Rückgängig'));
          await go();
          final back = nextThings(app, AppColors.slate).length;
          // ignore: avoid_print
          print('Bild-Später zurück: $back ${back == before.$1 ? 'ok' : 'FEHLT error'}');
          await tester.tap(inSheet('Später'));
          await go();
          await tester.tap(inSheet('1 Woche'));
        },
      'b33b_schritte': () => tester.tap(find.text('Hilf mir beim Umsetzen')),
      'b3d_menue_suche': () async {
        await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.enterText(find.descendant(of: find.byType(QuickSheet), matching: find.byType(TextField)), 'team');
      },
      'b3b_menue_offen': () async {
        await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.tap(find.descendant(of: find.byType(QuickSheet), matching: find.text('Agent')).first);
      },
      for (final (k, what) in [('b92_menue_voice', 'Voice'), ('b92b_menue_mehr', 'Mehr')])
        k: () async {
          await tester.tap(find.byTooltip('Schnellmenü – ziehen zum Verschieben').first);
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 120));
          }
          await tester.tap(find.descendant(of: find.byType(QuickSheet), matching: what == 'Mehr' ? find.byTooltip(what) : find.text(what)).first);
        },
      'b4b_tippen': () => tester.tap(find.text('Schreib oder sprich …')),
      'b8_skills_seite': () async {
        tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute(builder: (_) => const SkillsPage()));
      },
      'b4c_suchen': () async {
        await tester.tap(find.text('Schreib oder sprich …'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.enterText(find.byType(TextField).last, 'wet');
      },
    };
    final failed = <String>[];
    for (final e in shots.entries) {
      try {
        GuideStage.pageForShots = null;
        app.browser.expanded = false;
        prep[e.key]?.call();
        await _shot(tester, e.key, e.value.$1, e.value.$2, slate: true, after: steps[e.key]);
        // ignore: avoid_print
        print('Bild: ${e.key}');
      } catch (err) {
        failed.add(e.key);
        // ignore: avoid_print
        print('Bild ${e.key} fehlgeschlagen: $err');
      }
      FlutterError.onError = FlutterError.presentError;
    }
    TopNotice.hide();
    GuideStage.pageForShots = null;
    app.browser.expanded = false;
    app.conversation.state.value = ConvState.off;
    TodayPanel.clock = DateTime.now;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpWidget(const SizedBox());
    // ignore: avoid_print
    print('Fertig, fehlgeschlagen: $failed');
  });

  testWidgets('UX-Bilder', (tester) async {
    app = AppController()..headless = true;
    await tester.runAsync(() async {
      await app.init();
      if (app.initError != null) {
        // ignore: avoid_print
        print('init-Fehler: ${app.initError}');
      }
      await _demo();
    });
    final shots = <String, (Size, Widget)>{
      'menu': (const Size(412, 1700), const Scaffold(body: Sidebar())),
      'inbox': (const Size(412, 1700), const TimelinePage()),
      'tasks': (const Size(412, 1700), const SkillsPage(filter: 'schedule')),
      'job_editor': (const Size(412, 2200), SkillEditor(skill: app.skills.byId('b-preis-scout'))),
      'results': (const Size(412, 1600), Builder(builder: (_) {
        app.current = app.feed;
        return const Scaffold(body: ChatView());
      })),
      'plan_editor': (const Size(412, 2000), SkillEditor(
          draft: Skill(id: 'u-new', name: 'News: KI', instructions: 'Die wichtigsten KI-News in 5 Punkten', auto: false, output: 'cards'),
          plan: (kind: ScheduleKind.weekdays, hour: 7, minute: 30, weekday: 1))),
      'flows': (const Size(412, 1700), const FlowsPage()),
      'flow_editor': (const Size(412, 1700), const FlowEditor(id: 'f1')),
      'watch': (const Size(412, 1700), const WatchlistPage()),
      'watch_detail': (const Size(412, 1700), const WatchDetailPage(id: 'w1')),
      'skills': (const Size(412, 1700), const SkillsPage()),
      'prompts': (const Size(412, 1700), const PromptsPage()),
      'knowledge': (const Size(412, 1700), const KnowledgePage()),
      'activity': (const Size(412, 1700), const ActivityPage()),
      'monitor': (const Size(412, 1700), const MonitorPage()),
      'settings': (const Size(412, 1700), const SettingsPage()),
      's_models': (const Size(412, 1700), const SettingsPage(initial: 'models')),
      's_providers': (const Size(412, 1700), const SettingsPage(initial: 'providers')),
      's_agent': (const Size(412, 1700), const SettingsPage(initial: 'agent')),
      's_voice': (const Size(412, 1700), const SettingsPage(initial: 'voice')),
      's_ext': (const Size(412, 1700), const SettingsPage(initial: 'ext')),
      's_app': (const Size(412, 1700), const SettingsPage(initial: 'app')),
      's_data': (const Size(412, 1700), const SettingsPage(initial: 'data')),
      'device': (const Size(412, 1700), const DevicePage()),
      'vault': (const Size(412, 1700), const VaultPage()),
      'notify': (const Size(412, 1700), const NotifySettingsPage()),
      'sync': (const Size(412, 1700), const SyncPage()),
      'mcp': (const Size(412, 1700), const McpPage()),
      'mcp_serve': (const Size(412, 1700), const McpServePage()),
      'connections': (const Size(412, 1700), const ConnectionsPage()),
      'apps': (const Size(412, 1700), const AppsPage()),
      'designs': (const Size(412, 1700), const DesignsPage()),
      'backup': (const Size(412, 1700), const BackupPage()),
      'setups': (const Size(412, 1700), const SetupsPage()),
      'updates': (const Size(412, 1700), const UpdatePage()),
      'selftest': (const Size(412, 1700), const SelfTestPage()),
      'help': (const Size(412, 1700), const HelpPage()),
      'home_phone': (const Size(412, 900), const HomeShell()),
      'desktop': (const Size(1440, 900), const HomeShell()),
      'desktop_settings': (const Size(1280, 900), const SettingsPage()),
      'skill_editor': (const Size(412, 2200), SkillEditor(skill: app.skills.byId('u-amazon'))),
      'views': (const Size(412, 2400), Builder(builder: (_) {
        app.current = app.conversations.firstWhere((c) => c.id == 'c5');
        return const HomeShell();
      })),
    };
    final failed = <String>[];
    for (final e in shots.entries) {
      try {
        await _shot(tester, e.key, e.value.$1, e.value.$2);
        // ignore: avoid_print
        print('Bild: ${e.key}');
      } catch (err) {
        failed.add(e.key);
        // ignore: avoid_print
        print('Bild ${e.key} fehlgeschlagen: $err');
      }
      // Fehler eines Bilds nicht ins nächste tragen
      FlutterError.onError = FlutterError.presentError;
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpWidget(const SizedBox());
    // ignore: avoid_print
    print('Fertig, fehlgeschlagen: $failed');
  });
}
