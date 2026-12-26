// Skills: eigene Fähigkeiten entwerfen, Basis-Skills anpassen, im Agent-Skills-Standard (SKILL.md) importieren und teilen.

import 'screen_watch_section.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_scope.dart';
import '../state/native_files.dart';
import '../state/skill_import.dart';
import '../state/skills.dart';
import 'nav.dart' show ShellNav, AppSection;
import 'browser_panel.dart' show RecordPage;
import 'quick_nav.dart';
import 'skill_run_page.dart' show startSkill, createSkillQuick;
import 'theme.dart';
import 'welcome_view.dart' show WelcomeView;
import 'answer_views.dart' show OutputViewField, outputViewIcon;
import 'package:agent_engine/agent_engine.dart' show OutputView, Workflow;
import '../data/models.dart' show ScheduleKind, SavedPrompt, newId;
import '../state/app_controller.dart';
import 'flows_page.dart' show FlowCard, describeNewFlow, newEmptyFlow, FlowEditor, flowSummary;
import 'monitor_page.dart';
import 'tasks_page.dart' show TemplateCard;
import 'prompt_editor.dart' show editPrompt, runSavedPrompt;
import 'device_page.dart' show setupMorningBriefing;
import 'watchlist_page.dart' show showWatchDialog, WatchlistPage;
import '../l10n.dart';
import 'model_assign_page.dart';

const skillIcons = <String, IconData>{
  'auto_awesome': Icons.auto_awesome,
  'slideshow': Icons.slideshow,
  'description': Icons.description_outlined,
  'alarm': Icons.alarm,
  'wb_sunny': Icons.wb_sunny_outlined,
  'travel_explore': Icons.travel_explore,
  'explore': Icons.explore_outlined,
  'account_balance': Icons.account_balance_outlined,
  'checklist': Icons.checklist,
  'music_note': Icons.music_note_outlined,
  'mail': Icons.mail_outline,
  'receipt': Icons.receipt_long_outlined,
  'flight': Icons.flight_takeoff,
  'shopping': Icons.shopping_bag_outlined,
  'school': Icons.school_outlined,
  'work': Icons.work_outline,
  'favorite': Icons.favorite_border,
  'code': Icons.code,
  'chart': Icons.insert_chart_outlined,
  'flow': Icons.account_tree_outlined,
  'sell': Icons.sell_outlined,
  'radar': Icons.radar,
  'business': Icons.business_outlined,
  'edit_note': Icons.edit_note,
  'receipt_long': Icons.receipt_long_outlined,
  'gavel': Icons.gavel_outlined,
  'event_available': Icons.event_available_outlined,
  'insights': Icons.insights,
  'sensors': Icons.sensors,
  'hub': Icons.hub_outlined,
  'flag': Icons.flag_outlined,
  'groups': Icons.groups_outlined,
  'timeline': Icons.timeline,
};

IconData skillIcon(String name) => skillIcons[name] ?? Icons.auto_awesome;

class SkillsPage extends StatefulWidget {
  const SkillsPage({super.key, this.filter = 'all'});

  /// Start-Tab: all | schedule | skill | flow | watch (problem → Alle mit Problemen oben)
  final String filter;

  @override
  State<SkillsPage> createState() => _SkillsPageState();
}

/// Art eines Eintrags – bestimmt den Tab. Reihenfolge: geplant > beobachtet > Ablauf > Skill
String skillKind(AppController app, Skill s) {
  final wf = s.flowId == null ? null : app.flows.flows.where((f) => f.id == s.flowId).firstOrNull;
  final mode = wf?.trigger?.str('mode', 'manual');
  if (app.planOf(s) != null || mode == 'schedule') return 'schedule';
  if (mode == 'watch') return 'watch';
  if (s.runsFlow) return 'flow';
  return 'skill';
}

bool skillHasProblem(AppController app, Skill s) {
  final wf = s.flowId == null ? null : app.flows.flows.where((f) => f.id == s.flowId).firstOrNull;
  return wf != null && !app.flows.isRunning(wf.id) && (wf.lastStatus == 'Fehler' || app.flows.interrupted.containsKey(wf.id));
}

String _two(int v) => v.toString().padLeft(2, '0');

/// „heute 07:30“, „morgen 07:30“, „Mo 07:30“, „3.12. 07:30“
String whenLabel(DateTime d) {
  final now = DateTime.now();
  final day = DateTime(d.year, d.month, d.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  final t = '${_two(d.hour)}:${_two(d.minute)}';
  if (diff == 0) return '${tr('heute')} $t';
  if (diff == 1) return '${tr('morgen')} $t';
  if (diff == -1) return '${tr('gestern')} $t';
  if (diff > 1 && diff < 7) return '${tr(const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][d.weekday - 1])} $t';
  return '${d.day}.${d.month}. $t';
}

class _SkillsPageState extends State<SkillsPage> {
  // nicht zwischenspeichern: die Sprache kann sich zur Laufzeit ändern
  static List<(String, String, IconData)> get _tabs => [
    ('all', tr('Alle'), Icons.dashboard_outlined),
    ('schedule', tr('Geplant'), Icons.schedule),
    ('skill', 'Skills', Icons.auto_awesome),
    ('flow', tr('Abläufe'), Icons.account_tree_outlined),
    ('watch', tr('Beobachtet'), Icons.radar),
    ('ideas', tr('Ideen'), Icons.lightbulb_outline),
  ];
  bool _showBasis = false;
  bool _onlyProblems = false;

  @override
  void initState() {
    super.initState();
    _onlyProblems = widget.filter == 'problem';
  }

  int get _initialTab {
    final i = _tabs.indexWhere((t) => t.$1 == widget.filter);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final lib = app.skills;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        final own = lib.own;
        int count(String k) => k == 'ideas' ? 0 : k == 'all' ? own.length : own.where((s) => skillKind(app, s) == k).length;
        final legacyPlans = [
          for (final p in app.prompts)
            if (p.schedule != ScheduleKind.off && lib.forPrompt(p.id) == null) p
        ];
        return DefaultTabController(
          length: _tabs.length,
          initialIndex: _initialTab,
          child: Scaffold(
            appBar: JAppBar(
              title: Text(tr('Skills')),
              actions: [
                IconButton(tooltip: tr('Modelle & Wissen zuweisen'), icon: const Icon(Icons.alt_route), onPressed: () => openModelAssign(context)),
                PopupMenuButton<String>(
                  tooltip: tr('Mehr'),
                  onSelected: (v) async {
                    switch (v) {
                      case 'import':
                        await showSkillImport(context);
                      case 'export':
                        final list = [...lib.own, ...lib.basis.where((b) => b.edited)];
                        if (list.isEmpty) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(tr('Noch keine eigenen oder angepassten Skills'))));
                          return;
                        }
                        await shareSkillZip(list, 'junels-skills', flows: app.flows.flows);
                      case 'team':
                        await showSkillImport(context, team: true);
                      case 'monitor':
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MonitorPage(source: 'flow')));
                      case 'results':
                        app.openFeed();
                        goHome(context);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'results', child: ListTile(leading: Icon(Icons.inbox_outlined), title: Text(tr('Ergebnisse ansehen')))),
                    PopupMenuItem(value: 'monitor', child: ListTile(leading: Icon(Icons.insights_outlined), title: Text(tr('Überwachung')))),
                    PopupMenuItem(value: 'import', child: ListTile(leading: Icon(Icons.download_outlined), title: Text(tr('Importieren')))),
                    PopupMenuItem(value: 'export', child: ListTile(leading: Icon(Icons.ios_share), title: Text(tr('Exportieren (ZIP)')))),
                    PopupMenuItem(value: 'team', child: ListTile(leading: Icon(Icons.groups_outlined), title: Text(tr('Team-Bibliothek')))),
                  ],
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  for (final t in _tabs)
                    Tab(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(t.$3, size: 18),
                        const SizedBox(width: 6),
                        Text(t.$2),
                        if (count(t.$1) + (t.$1 == 'schedule' ? legacyPlans.length : 0) > 0) ...[
                          const SizedBox(width: 6),
                          Text('${count(t.$1) + (t.$1 == 'schedule' || t.$1 == 'all' ? legacyPlans.length : 0)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400)),
                        ],
                      ]),
                    ),
                ],
              ),
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
            floatingActionButton: Builder(
              builder: (context) => PageFab(
                icon: Icons.add,
                label: tr('Neu'),
                onPressed: () {
                  final k = _tabs[DefaultTabController.of(context).index].$1;
                  showCreateSheet(context, preferred: k == 'ideas' ? 'all' : k);
                },
              ),
            ),
            body: TabBarView(children: [
              for (final t in _tabs)
                // Ideen zum Ausprobieren gehören zu den Skills: ein Tipp setzt den Text ins Eingabefeld
                t.$1 == 'ideas' ? WelcomeView(app: app, ideas: true, onlyIdeas: true) : _tabBody(context, app, t.$1, legacyPlans),
            ]),
          ),
        );
      },
    );
  }

  Widget _tabBody(BuildContext context, AppController app, String tab, List<SavedPrompt> legacyPlans) {
    final lib = app.skills;
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final own = lib.own;
    final problems = own.where((s) => skillHasProblem(app, s)).toList();
    List<Skill> of(String k) => [
          for (final s in own)
            if (skillKind(app, s) == k && (!_onlyProblems || problems.contains(s))) s
        ];
    final intro = switch (tab) {
      'schedule' => tr('Laufen von selbst zur eingestellten Zeit. Die Ergebnisse findest du gesammelt unter „Ergebnisse“.'),
      'skill' => tr('Anleitungen für wiederkehrende Aufgaben – im Chat mit /befehl aufrufen oder automatisch erkennen lassen.'),
      'flow' => tr('Mehrere Schritte hintereinander (z. B. suchen → zusammenfassen → als Word speichern → Push).'),
      'watch' => tr('Belvin meldet sich, wenn sich auf einer Webseite oder zu einem Thema etwas ändert.'),
      _ => tr('Alles, was Belvin für dich kann und von selbst erledigt – an einem Ort.'),
    };
    Widget section(String title, List<Widget> children, {Widget? trailing}) => children.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionLabel(title, padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), trailing: trailing),
            ...children,
          ]);
    List<Widget> cards(List<Skill> list) => [for (final s in list) SkillCard(skill: s)];
    final legacyWatch = [for (final w in app.watchlist.items) if (w.flowId == null) w];
    Widget legacyWatchCard() => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WatchlistPage())),
            child: Row(children: [
              const Icon(Icons.radar),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${legacyWatch.length} ${tr(legacyWatch.length == 1 ? 'ältere Beobachtung' : 'ältere Beobachtungen')}: '
                    '${legacyWatch.map((w) => w.title).take(3).join(' · ')}', maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        );
    final children = <Widget>[
      Text(intro, style: t.bodySmall?.copyWith(color: c.muted)),
      if (problems.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Panel(
            color: c.redSoft,
            borderColor: c.red.withValues(alpha: 0.3),
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            onTap: () => setState(() => _onlyProblems = !_onlyProblems),
            child: Row(children: [
              Icon(Icons.error_outline, color: c.red),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_onlyProblems
                    ? tr('Nur Einträge mit Problemen – tippen für alle')
                    : '${problems.length} ${problems.length == 1 ? 'braucht' : 'brauchen'} Aufmerksamkeit (Fehler oder unterbrochen)'),
              ),
              Icon(_onlyProblems ? Icons.close : Icons.filter_list, size: 20),
            ]),
          ),
        ),
    ];
    switch (tab) {
      case 'all':
        final groups = [('schedule', tr('Geplant')), ('watch', tr('Beobachtet')), ('flow', tr('Abläufe')), ('skill', 'Skills')];
        final any = own.isNotEmpty || legacyPlans.isNotEmpty;
        if (!any) children.add(_welcome(context));
        for (final g in groups) {
          children.add(section(g.$2, [
            ...cards(of(g.$1)),
            if (g.$1 == 'schedule' && !_onlyProblems) for (final p in legacyPlans) _PlanPromptCard(prompt: p),
            if (g.$1 == 'watch' && legacyWatch.isNotEmpty && !_onlyProblems) legacyWatchCard(),
          ]));
          if (g.$1 == 'watch' && !_onlyProblems && app.screenWatch.watches.isNotEmpty) children.add(const ScreenWatchSection());
        }
      case 'schedule':
        final list = of('schedule');
        if (list.isEmpty && legacyPlans.isEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Panel(
              child: EmptyHint(
                icon: Icons.alarm_add_outlined,
                title: tr('Noch nichts geplant'),
                text: tr('Eine geplante Aufgabe ist ein Skill mit Uhrzeit – z. B. jeden Morgen die wichtigsten News als Tabelle.'),
                action: FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(tr('Geplante Aufgabe anlegen')),
                  onPressed: () => openPlanEditor(context),
                ),
              ),
            ),
          ));
        }
        children.add(section(tr('Geplant'), [
          ...cards(list),
          if (!_onlyProblems) for (final p in legacyPlans) _PlanPromptCard(prompt: p),
        ]));
        children.add(_quickSetup(context, app));
      case 'skill':
        final list = of('skill');
        if (list.isEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Panel(
              child: EmptyHint(
                icon: Icons.auto_awesome,
                title: tr('Noch keine eigenen Skills'),
                text: tr('Beschreib einmal, wie eine Aufgabe geht – danach reicht /befehl im Chat.'),
                action: FilledButton.icon(
                    icon: const Icon(Icons.add), label: Text(tr('Skill entwerfen')), onPressed: () => openSkillEditor(context, null)),
              ),
            ),
          ));
        }
        children.add(section(tr('Meine Skills'), cards(list)));
        children.add(InkWell(
          onTap: () => setState(() => _showBasis = !_showBasis),
          child: SectionLabel('Basis-Skills (${lib.basis.length})',
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
              trailing: Icon(_showBasis ? Icons.expand_less : Icons.expand_more, size: 20, color: c.muted)),
        ));
        if (_showBasis) children.addAll([for (final s in lib.basis) SkillCard(skill: s)]);
      case 'flow':
        final list = of('flow');
        if (list.isEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Panel(
              child: EmptyHint(
                icon: Icons.account_tree_outlined,
                title: tr('Noch keine Abläufe'),
                text: tr('Beschreib in einem Satz, was nacheinander passieren soll – Belvin baut die Schritte.'),
                action: FilledButton.icon(
                    icon: const Icon(Icons.auto_fix_high),
                    label: Text(tr('Ablauf beschreiben')),
                    onPressed: () => describeNewFlow(context)),
              ),
            ),
          ));
        }
        children.add(section(tr('Abläufe'), cards(list)));
      case 'watch':
        final list = of('watch');
        if (list.isEmpty && legacyWatch.isEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Panel(
              child: EmptyHint(
                icon: Icons.radar,
                title: tr('Noch keine Beobachtungen'),
                text: tr('Preis, Termin, Webseite oder Thema – Belvin schaut regelmäßig nach und meldet sich bei Änderungen.'),
                action: FilledButton.icon(
                    icon: const Icon(Icons.add), label: Text(tr('Etwas beobachten')), onPressed: () => showWatchDialog(context)),
              ),
            ),
          ));
        }
        children.add(section(tr('Beobachtet'), [...cards(list), if (legacyWatch.isNotEmpty) legacyWatchCard()]));
        children.add(const ScreenWatchSection());
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
  }

  Widget _welcome(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget option(IconData icon, String title, String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            onTap: onTap,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(icon, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: t.titleSmall),
                  const SizedBox(height: 2),
                  Text(text, style: t.bodySmall),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Womit fangen wir an?'), style: t.titleMedium),
        const SizedBox(height: 10),
        option(Icons.schedule, tr('Etwas regelmäßig erledigen'), tr('z. B. jeden Morgen News, Wetter und Termine'), () => openPlanEditor(context)),
        option(Icons.auto_awesome, tr('Eine Aufgabe beibringen'), tr('Anweisung einmal einfügen – beim Start fragt der Skill nach Webseite, Text …'),
            () => createSkillQuick(context)),
        option(Icons.radar, tr('Etwas beobachten'), tr('Melden, wenn sich Preis, Seite oder Thema ändert'), () => showWatchDialog(context)),
        option(Icons.account_tree_outlined, tr('Mehrere Schritte verbinden'), tr('Ablauf beschreiben – Belvin baut ihn'),
            () => describeNewFlow(context)),
      ]),
    );
  }

  Widget _quickSetup(BuildContext context, AppController app) {
    final hasPrep = app.prompts.any((p) => p.id == AppController.meetingPrepId);
    final hasMorning = app.prompts.any((p) => p.title == 'Morgen-Übersicht') || app.skills.own.any((s) => s.name == 'Morgen-Übersicht');
    final cards = <Widget>[
      TemplateCard(
        icon: Icons.wb_twilight,
        title: tr('Morgen-Übersicht'),
        text: tr('Termine, Wetter und Nachrichten jeden Morgen.'),
        done: hasMorning,
        onTap: () => setupMorningBriefing(context),
      ),
      TemplateCard(
        icon: Icons.event_note_outlined,
        title: tr('Termine vorbereiten'),
        text: tr('Mo–Fr 7:30: pro Termin eine Notiz mit Firma, Webseite, Fragen und Zielen.'),
        done: hasPrep,
        onTap: () async {
          await app.createMeetingPrep();
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(tr('„Termine vorbereiten“ angelegt – läuft Mo–Fr um 7:30'))));
          }
        },
      ),
      TemplateCard(
        icon: Icons.newspaper,
        title: tr('News zu einem Thema'),
        text: tr('Täglich die wichtigsten Meldungen zu deinem Thema – z. B. als Karten.'),
        onTap: () => openPlanEditor(context,
            name: 'News: …',
            task: tr('Suche die wichtigsten aktuellen Nachrichten zum Thema „…“ und fasse sie in 5 Punkten zusammen.'),
            output: OutputView.cards),
      ),
      TemplateCard(
        icon: Icons.summarize_outlined,
        title: tr('Wochenrückblick'),
        text: tr('Freitags: woran du diese Woche gearbeitet hast und was offen ist.'),
        onTap: () => openPlanEditor(context,
            name: tr('Wochenrückblick'),
            task: tr('Fasse zusammen, woran ich diese Woche gearbeitet habe (Chats und Aktivitäten), und nenne offene Punkte.'),
            kind: ScheduleKind.weekly,
            weekday: DateTime.friday,
            hour: 16,
            output: OutputView.list),
      ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(tr('Schnell einrichten'), padding: EdgeInsets.fromLTRB(4, 22, 4, 8)),
      LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 640 ? 2 : 1;
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final c in cards) SizedBox(width: w, child: c)]);
      }),
      const SizedBox(height: 10),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: SwitchListTile(
          title: Text(tr('Nach Terminen Folgemail vorschlagen')),
          subtitle: Text(tr('Push-Nachricht, sobald ein Termin vorbei ist – ein Tipp öffnet den Entwurf.')),
          value: app.settings.meetingFollowUp,
          onChanged: (v) => app.setMeetingFollowUp(v),
        ),
      ),
    ]);
  }
}

/// „Neu“: was möchtest du anlegen?
Future<void> showCreateSheet(BuildContext context, {String preferred = 'all'}) async {
  final picked = await showSheet<String>(
    context: context,
    title: tr('Neu anlegen'),
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      Widget option(String v, IconData icon, String title, String text) => ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(text, style: t.bodySmall),
            selected: v == preferred || (preferred == 'all' && v == 'schedule'),
            onTap: () => Navigator.pop(ctx, v),
          );
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          option('job', Icons.explore_outlined, tr('Einmal im Web erledigen'),
              tr('Auftrag in einem Satz – Belvin macht es jetzt selbst im Browser (ohne Skill anzulegen)')),
          option('schedule', Icons.schedule, tr('Geplante Aufgabe'), tr('Läuft von selbst zu einer Uhrzeit – Ergebnis unter „Ergebnisse“')),
          option('skill', Icons.auto_awesome, 'Skill', tr('Anleitung für eine wiederkehrende Aufgabe, Aufruf per /befehl')),
          option('flow', Icons.account_tree_outlined, tr('Ablauf'), tr('Mehrere Schritte – beschreiben, Belvin baut ihn')),
          option('watch', Icons.radar, tr('Beobachtung'), tr('Melden, wenn sich etwas ändert')),
          option('empty', Icons.add_box_outlined, tr('Leerer Ablauf'), tr('Selbst aus Bausteinen bauen')),
          option('import', Icons.download_outlined, tr('Importieren'), tr('SKILL.md, ZIP oder Link')),
        ]),
      );
    },
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case 'job':
      await startJobDialog(context);
    case 'schedule':
      openPlanEditor(context);
    case 'skill':
      await createSkillQuick(context);
    case 'flow':
      describeNewFlow(context);
    case 'watch':
      showWatchDialog(context);
    case 'empty':
      newEmptyFlow(context);
    case 'import':
      showSkillImport(context);
  }
}

/// Web-Job starten: Auftrag eingeben → läuft, Karte in „Ergebnisse“
Future<void> startJobDialog(BuildContext context) async {
  final ctl = TextEditingController();
  final goal = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.explore_outlined),
      title: Text(tr('Was soll Belvin im Web erledigen?')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: ctl,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(hintText: tr('z. B. Finde die 5 günstigsten E-Bikes unter 2.000 € auf geizhals.at und mach eine Tabelle')),
        ),
        const SizedBox(height: 8),
        Text((tr('Belvin plant die Schritte, arbeitet im eingebauten Browser und prüft jeden Schritt. ') + tr('Anmelden, CAPTCHA und Bezahlen machst du selbst – Belvin wartet dann.')),
            style: Theme.of(ctx).textTheme.bodySmall),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(tr('Starten'))),
      ],
    ),
  );
  if (goal == null || goal.trim().isEmpty || !context.mounted) return;
  final app = AppScope.read(context);
  app.webJobs.start(goal: goal.trim());
  app.openFeed('job:');
  context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  goHome(context);
}

/// Neue geplante Aufgabe = Skill mit Zeitplan (derselbe Editor, Zeitplan schon eingeschaltet)
void openPlanEditor(BuildContext context,
    {String name = '', String task = '', String output = '', ScheduleKind kind = ScheduleKind.daily, int weekday = DateTime.monday, int hour = 8}) {
  final draft = Skill(id: 'u-${DateTime.now().microsecondsSinceEpoch}', name: name, instructions: task, icon: 'alarm', auto: false, output: output);
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SkillEditor(draft: draft, plan: (kind: kind, hour: hour, minute: 0, weekday: weekday))));
}

/// Karte für einen Skill, Ablauf, eine geplante Aufgabe oder Beobachtung
class SkillCard extends StatelessWidget {
  const SkillCard({super.key, required this.skill});
  final Skill skill;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = skill;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final wf = s.flowId == null ? null : app.flows.flows.where((f) => f.id == s.flowId).firstOrNull;
    // reiner Ablauf: Karte des Ablaufs (Status, Stoppen, Fortsetzen, Ein/Aus)
    if (s.runsFlow && wf != null) {
      return Padding(padding: const EdgeInsets.only(bottom: 8), child: FlowCard(app: app, wf: wf, command: s.command));
    }
    final plan = app.planOf(s);
    final now = DateTime.now();
    final running = wf != null && app.flows.isRunning(wf.id);
    final problem = skillHasProblem(app, s);
    final on = plan != null ? plan.enabled : s.enabled;
    final next = plan != null && plan.enabled ? plan.nextAfter(now) : null;
    final chips = <Widget>[
      if (plan != null) StatusChip(plan.scheduleLabel, color: on ? c.mint : c.muted, soft: on ? c.mintSoft : c.raised, icon: Icons.schedule, dense: true),
      if (wf?.trigger != null) StatusChip(flowSummary(wf!.trigger!), color: c.violet, icon: Icons.bolt, dense: true),
      if (s.macro.isNotEmpty)
        StatusChip('vorgemacht · ${s.macro.length} Schritte', color: c.violet, icon: Icons.play_circle_outline, dense: true)
      else if (s.job)
        StatusChip(tr('Web-Job'), color: c.violet, icon: Icons.explore_outlined, dense: true),
      if (s.output.isNotEmpty) StatusChip(tr(OutputView.labels[s.output] ?? s.output), color: c.blue, icon: outputViewIcon(s.output), dense: true),
      if (running) StatusChip(tr('Läuft'), color: c.amber, soft: c.amberSoft, dense: true),
      if (problem) StatusChip(tr('Fehler'), color: c.red, soft: c.redSoft, dense: true),
      if (s.edited) StatusChip(tr('angepasst'), color: c.amber, dense: true),
      if (plan != null && !on) StatusChip(tr('Pausiert'), color: c.muted, soft: c.raised, dense: true),
    ];
    final line = [
      if (next != null) '${tr('nächster Lauf')} ${whenLabel(next)}',
      if (plan?.lastRun != null) '${tr('zuletzt')} ${whenLabel(plan!.lastRun!)}${plan.lastDevice == null ? '' : ' (${tr('auf')} ${plan.lastDevice})'}',
      if (plan == null) s.when.isNotEmpty ? s.when : (s.instructions.split('\n').first),
    ].where((x) => x.trim().isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        onTap: () => openSkillEditor(context, s),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: s.builtin ? c.raised : (plan != null ? (on ? c.mintSoft : c.raised) : c.amberSoft),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(skillIcon(s.icon), color: s.builtin ? c.muted : (plan != null ? (on ? c.mint : c.faint) : c.amber)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                MonoText('/${s.command}', color: c.faint),
              ]),
              if (line.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: chips),
              ],
            ]),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Switch(
              value: on,
              onChanged: (v) async {
                if (plan != null) {
                  plan.enabled = v;
                  await app.savePrompt(plan);
                } else {
                  app.skills.setEnabled(s, v);
                }
              },
            ),
            IconButton(
              tooltip: plan != null ? tr('Jetzt ausführen') : tr('Im Chat starten'),
              icon: const Icon(Icons.play_arrow_rounded),
              onPressed: app.running
                  ? null
                  : () {
                      if (plan != null) {
                        app.runPrompt(plan);
                        goHome(context);
                      } else {
                        startSkill(context, s);
                      }
                    },
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Geplanter Eintrag ohne Skill (z. B. „Termine vorbereiten“)
class _PlanPromptCard extends StatelessWidget {
  const _PlanPromptCard({required this.prompt});
  final SavedPrompt prompt;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final p = prompt;
    final next = p.enabled ? p.nextAfter(DateTime.now()) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        onTap: () => editPrompt(context, prompt: p),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: p.enabled ? c.mintSoft : c.raised, borderRadius: BorderRadius.circular(12)),
            child: Icon(p.id == AppController.meetingPrepId ? Icons.event_note_outlined : Icons.alarm, color: p.enabled ? c.mint : c.faint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(p.title), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 3),
              Text([
                p.scheduleLabel,
                if (next != null) '${tr('nächster Lauf')} ${whenLabel(next)}',
                if (p.lastRun != null) '${tr('zuletzt')} ${whenLabel(p.lastRun!)}${p.lastDevice == null ? '' : ' (${tr('auf')} ${p.lastDevice})'}',
              ].join(' · '), style: t.bodySmall?.copyWith(color: c.muted)),
            ]),
          ),
          Switch(
            value: p.enabled,
            onChanged: (v) {
              p.enabled = v;
              app.savePrompt(p);
            },
          ),
          IconButton(
            tooltip: tr('Jetzt ausführen'),
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: app.running ? null : () => runSavedPrompt(context, app, p),
          ),
        ]),
      ),
    );
  }
}

/// Skills als Standard-Paket (ZIP mit <name>/SKILL.md + Dateien) teilen
Future<void> shareSkillZip(List<Skill> skills, String fileName, {List<Workflow> flows = const []}) async {
  final f = File('${Directory.systemTemp.path}/$fileName.zip');
  await f.writeAsBytes(SkillImport.toZip(skills, flows: flows));
  await NativeFiles.share(f.path);
}

void openSkillEditor(BuildContext context, Skill? skill, {Skill? draft}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillEditor(skill: skill, draft: draft)));

/// Skills importieren: Datei(en), Link oder Text. Ein Skill → Editor zum Prüfen; mehrere → Auswahl.
Future<void> showSkillImport(BuildContext context, {bool team = false, Uint8List? preset}) async {
  final app = AppScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final linkCtrl = TextEditingController();
  final textCtrl = TextEditingController();
  final tools = app.activeTools;
  if (preset != null) SkillImport.lastPlugin = null;
  final result = preset != null ? SkillImport.fromZip(preset, available: tools) : await showSheet<List<Skill>>(
    context: context,
    isScrollControlled: true,
    title: tr('Skills importieren'),
    builder: (ctx) {
      var busy = false;
      String? err;
      return StatefulBuilder(builder: (ctx, set) {
        final t = Theme.of(ctx).textTheme;
        Future<void> run(Future<List<Skill>> Function() f) async {
          set(() {
            busy = true;
            err = null;
          });
          try {
            SkillImport.lastPlugin = null;
            final list = await f();
            final plug = SkillImport.lastPlugin;
            final onlyConnections = plug != null && (plug.servers.isNotEmpty || plug.skipped.isNotEmpty);
            if (list.isEmpty && !onlyConnections) throw Exception(tr('Keine gültige SKILL.md gefunden'));
            if (ctx.mounted) Navigator.pop(ctx, list);
          } catch (e) {
            set(() {
              busy = false;
              err = '$e'.replaceFirst('Exception: ', '');
            });
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text((tr('Auch Plugins aus Claude Code / Claude Cowork (.plugin, .zip oder GitHub-Link): Skills, Befehle und Verbindungen werden übernommen. ') +
                  tr('SKILL.md nach dem Agent-Skills-Standard (Claude, Codex, Cursor, Gemini CLI …), auch als ZIP/.skill mit ') + tr('mehreren Skills. Werkzeugnamen werden übersetzt; references/ & Co. bleiben als Dateien erhalten. ') + tr('Skripte werden nur als Text übernommen und nie ausgeführt.')),
                  style: t.bodySmall),
              const SizedBox(height: 14),
              FilledButton.icon(
                icon: const Icon(Icons.folder_open),
                label: Text(tr('Datei(en) wählen – .md, .zip, .skill, .plugin')),
                onPressed: busy
                    ? null
                    : () => run(() async {
                          final pick = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any, withData: true);
                          if (pick == null) return const <Skill>[];
                          final out = <Skill>[];
                          for (final f in pick.files) {
                            final bytes = f.bytes ?? await File(f.path!).readAsBytes();
                            out.addAll(SkillImport.fromFile(f.name, bytes, available: tools));
                          }
                          return out;
                        }),
              ),
              const SizedBox(height: 10),
              // Team-Bibliothek: von Kolleg:innen geteilt (eigener Server, SSO)
              OutlinedButton.icon(
                icon: const Icon(Icons.groups_outlined),
                label: Text(tr('Aus der Team-Bibliothek')),
                onPressed: busy
                    ? null
                    : () => run(() async {
                          final bytes = await pickFromTeam(ctx);
                          if (bytes == null) return const <Skill>[];
                          return SkillImport.fromZip(bytes, available: tools);
                        }),
              ),
              const SizedBox(height: 18),
              Text(tr('Von einem Link'), style: t.titleSmall),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: linkCtrl,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(isDense: true, hintText: tr('github.com/…/SKILL.md, Ordner oder .zip')),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: busy ? null : () => run(() => SkillImport.fromLink(linkCtrl.text, available: tools)),
                  child: Text(tr('Laden')),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(tr('Lädt nur diese eine Adresse aus dem Internet.'), style: t.bodySmall),
              ),
              const SizedBox(height: 18),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(tr('Text einfügen')),
                children: [
                  TextField(
                    controller: textCtrl,
                    minLines: 4,
                    maxLines: 10,
                    decoration: const InputDecoration(hintText: '---\nname: …\ndescription: …\n---\nAnleitung …', alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: busy
                          ? null
                          : () => run(() async => [
                                if (SkillImport.fromText(textCtrl.text, available: tools) case final s?) s,
                              ]),
                      child: Text(tr('Übernehmen')),
                    ),
                  ),
                ],
              ),
              if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
              if (err != null)
                Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: t.bodySmall?.copyWith(color: Theme.of(ctx).colorScheme.error))),
            ]),
          ),
        );
      });
    },
  );
  linkCtrl.dispose();
  textCtrl.dispose();
  // Plugin (Claude/Cowork): mitgebrachte Verbindungen (MCP) nur nach Bestätigung anlegen
  final plug = SkillImport.lastPlugin;
  SkillImport.lastPlugin = null;
  if (result != null && plug != null && (plug.servers.isNotEmpty || plug.skipped.isNotEmpty) && context.mounted) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(plug.name.isEmpty ? tr('Plugin übernehmen') : '${tr('Plugin')}: ${plug.name}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (plug.description.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(plug.description)),
            Text('${result.length} ${tr('Skills')}${plug.commands.isEmpty ? '' : ' (${tr('davon')} ${plug.commands.length} ${tr('Befehle')})'}'),
            if (plug.servers.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(tr('Verbindungen (MCP), die das Plugin mitbringt:'), style: const TextStyle(fontWeight: FontWeight.w600)),
              for (final s in plug.servers) Text('• ${s.name} – ${Uri.tryParse(s.url)?.host ?? s.url}'),
              const SizedBox(height: 6),
              Text(tr('Sie werden angelegt, fragen vor jeder Nutzung nach Internet-Freigabe; Schlüssel trägst du unter Verbindungen ein.'),
                  style: Theme.of(ctx).textTheme.bodySmall),
            ],
            if (plug.skipped.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('${tr('Nicht übernommen (lokale Programme laufen in Belvin nicht)')}: ${plug.skipped.join(', ')}',
                  style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(plug.servers.isEmpty ? tr('OK') : tr('Nur Skills'))),
          if (plug.servers.isNotEmpty) FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Mit Verbindungen'))),
        ],
      ),
    );
    if (ok == true) {
      for (final srv in plug.servers) {
        if (app.mcpServers.any((x) => x.url == srv.url)) continue;
        await app.saveMcpServer(srv);
      }
    }
  }
  if (result == null || result.isEmpty) return;
  // Befehle eindeutig machen
  for (final s in result) {
    final base = s.command;
    for (var i = 2; app.skills.all.any((o) => o.command == s.command) || result.any((o) => o != s && o.command == s.command && result.indexOf(o) < result.indexOf(s)); i++) {
      s.slug = '$base-$i';
    }
  }
  // Mitgelieferte Abläufe (aus Belvin exportiert) wieder aufbauen – pausiert, bis du sie geprüft hast
  final withFlow = <Skill>{};
  for (final s in result) {
    final wf = SkillImport.flowFromSkill(s, newId());
    if (wf == null) continue;
    app.skills.upsert(s);
    await app.flows.upsert(wf);
    withFlow.add(s);
  }
  if (result.length == 1) {
    // einzeln: im Editor prüfen (Werkzeuge, Internet, Modell) und dann speichern
    final one = result.first;
    if (withFlow.contains(one) && one.runsFlow) {
      await nav.push(MaterialPageRoute(builder: (_) => FlowEditor(id: one.flowId!)));
    } else {
      await nav.push(MaterialPageRoute(builder: (_) => withFlow.contains(one) ? SkillEditor(skill: one) : SkillEditor(draft: one)));
    }
    if (withFlow.isNotEmpty) m.showSnackBar(SnackBar(content: Text(tr('Ablauf übernommen – pausiert, bis du ihn einschaltest'))));
    return;
  }
  for (final s in result) {
    app.skills.upsert(s);
  }
  m.showSnackBar(SnackBar(content: Text('${result.length} Skills importiert – Werkzeuge bitte kurz prüfen')));
}

class SkillEditor extends StatefulWidget {
  const SkillEditor({super.key, this.skill, this.draft, this.plan});
  final Skill? skill; // bearbeiten
  final Skill? draft; // neuer Skill mit Vorbelegung (z. B. aus einem Chat)
  /// Neue geplante Aufgabe: Zeitplan schon eingeschaltet
  final ({ScheduleKind kind, int hour, int minute, int weekday})? plan;

  @override
  State<SkillEditor> createState() => _SkillEditorState();
}

class _SkillEditorState extends State<SkillEditor> {
  late Skill s;
  late final TextEditingController _name, _slug, _when, _steps, _inputs, _knowledge;
  bool _isNew = false;

  // Zeitplan (geplante Aufgabe = Skill mit Zeitplan)
  bool _planOn = false;
  ScheduleKind _kind = ScheduleKind.daily;
  int _hour = 8, _minute = 0, _weekday = DateTime.monday;
  bool _notify = true;
  bool _planEnabled = true;

  @override
  void initState() {
    super.initState();
    _isNew = widget.skill == null;
    s = (widget.skill ?? widget.draft)?.copy() ?? Skill(id: 'u-${DateTime.now().microsecondsSinceEpoch}', name: '');
    final existing = AppScope.read(context).planOf(s);
    if (existing != null) {
      _planOn = true;
      _kind = existing.schedule;
      _hour = existing.hour;
      _minute = existing.minute;
      _weekday = existing.weekday;
      _notify = existing.notify;
      _planEnabled = existing.enabled;
    } else if (widget.plan case final p?) {
      _planOn = true;
      _kind = p.kind;
      _hour = p.hour;
      _minute = p.minute;
      _weekday = p.weekday;
    }
    _name = TextEditingController(text: s.name);
    _slug = TextEditingController(text: s.slug);
    _when = TextEditingController(text: s.when);
    _steps = TextEditingController(text: s.instructions);
    _inputs = TextEditingController(text: s.inputs);
    _knowledge = TextEditingController(text: s.knowledge);
  }

  /// Gespeicherten Stand neu laden (z. B. nach dem Vormachen: Anleitung, Name, Befehl wurden geschrieben)
  void _reload(AppController app) {
    s = (app.skills.byId(s.id) ?? s).copy();
    _name.text = s.name;
    _slug.text = s.command;
    _when.text = s.when;
    _steps.text = s.instructions;
    _inputs.text = s.inputs;
    _isNew = false;
  }

  void _apply() {
    s
      ..name = _name.text.trim()
      ..slug = Skill.slugify(_slug.text.trim().isEmpty ? _name.text : _slug.text)
      ..when = _when.text.trim()
      ..instructions = _steps.text.trim()
      ..inputs = _inputs.text.trim()
      ..knowledge = _knowledge.text.trim();
  }

  bool _save({bool forRecording = false}) {
    _apply();
    if (forRecording && s.name.isEmpty) {
      // Vormachen ohne Namen: vorläufiger Name, der Befehl wird daraus gebildet
      s.name = tr('Vorgemachter Ablauf');
      s.slug = AppScope.read(context).skills.uniqueSlug(s.name, exceptId: s.id);
      _name.text = s.name;
      _slug.text = s.slug;
    }
    // Anleitung oder vorgemachter Ablauf – eins von beiden reicht (aus dem Vormachen wird die Anleitung geschrieben)
    if (s.name.isEmpty || (s.instructions.isEmpty && s.macro.isEmpty && !forRecording)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Name und „Was soll Belvin tun?“ ausfüllen – oder vormachen'))));
      return false;
    }
    final clash = AppScope.read(context).skills.all.where((o) => o.id != s.id && o.command == s.command).firstOrNull;
    if (clash != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('/${s.command} gibt es schon („${clash.name}“) – anderen Befehl wählen')));
      return false;
    }
    final app = AppScope.read(context);
    app.skills.upsert(s);
    // Zeitplan speichern (an, geändert oder entfernt)
    if (_planOn || app.planOf(s) != null) {
      unawaited(app.setSkillPlan(s,
        kind: _planOn ? _kind : ScheduleKind.off,
        hour: _hour,
        minute: _minute,
        weekday: _weekday,
        notify: _notify,
        enabled: _planEnabled));
    }
    return true;
  }

  /// Web-Job & Vormachen
  Widget _jobSection(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final params = s.macroParams.keys.toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(Icons.explore_outlined, color: s.job ? c.violet : c.muted),
          title: Text(tr('Als Web-Job ausführen')),
          subtitle: Text((tr('Belvin plant, erledigt es selbstständig im Browser und prüft jeden Schritt. ') + tr('Läuft im Hintergrund weiter – Fortschritt in „Ergebnisse“.'))),
          value: s.job || s.macro.isNotEmpty,
          onChanged: (v) => setState(() => s.job = v),
        ),
        const Divider(height: 16),
        Row(children: [
          Icon(Icons.play_circle_outline, color: s.macro.isEmpty ? c.muted : c.blue),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.macro.isEmpty ? tr('Vormachen') : '${s.macro.length} Schritte vorgemacht', style: t.titleSmall),
              Text(
                  s.macro.isEmpty
                      ? tr('Einmal selbst im Browser zeigen – Belvin schreibt daraus die Anleitung und spielt es danach ab.')
                      : params.isEmpty
                          ? tr('Wird genauso abgespielt.')
                          : 'Platzhalter: ${params.map((p) => '{$p}').join(', ')} – z. B. /${s.command} ${s.macroParams[params.first]}',
                  style: t.bodySmall?.copyWith(color: c.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(
            icon: const Icon(Icons.fiber_manual_record, size: 18),
            label: Text(s.macro.isEmpty ? tr('Vormachen') : tr('Neu vormachen')),
            onPressed: () => _record(context),
          ),
          if (s.macro.isNotEmpty) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.list_alt, size: 18),
              label: Text(tr('Schritte')),
              onPressed: () async {
                if (!_save()) return;
                final app = AppScope.read(context);
                await openMacroReview(context, app.skills.byId(s.id) ?? s);
                if (mounted) setState(() => _reload(app));
              },
            ),
            TextButton(
              onPressed: () => setState(() {
                s.macro = [];
                s.macroParams = {};
              }),
              child: Text(tr('Entfernen')),
            ),
          ],
        ]),
      ]),
    );
  }

  Future<void> _record(BuildContext context) async {
    final ctl = TextEditingController(text: RegExp(r'https?://\S+|\b[a-z0-9-]+\.(at|de|com|ch|eu|net|org)\b').firstMatch(s.instructions)?.group(0) ?? '');
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Wo fängt es an?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((tr('Belvin öffnet die Seite im eingebauten Browser. Mach den Ablauf einfach vor – suchen, filtern, ausfüllen. ') + tr('Mit „Fertig“ oben im Browser speicherst du ihn. Passwörter und andere 🔒-Felder werden nie aufgezeichnet.'))),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: tr('Startseite'), hintText: tr('z. B. geizhals.at')),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(tr('Aufnahme starten'))),
        ],
      ),
    );
    if (url == null || url.trim().isEmpty || !context.mounted) return;
    s.job = true;
    if (!_save(forRecording: true)) return;
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    // Eigene Seite „Vormachen“ (gehört zum Einrichten des Skills) – danach zurück hierher
    final done = Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecordPage(skillName: s.name)));
    try {
      await app.startRecording(app.skills.byId(s.id) ?? s, url);
    } catch (e) {
      app.browser.stopRecording();
      app.recordingSkillId = null;
      messenger.showSnackBar(SnackBar(content: Text('Aufnahme ging nicht: $e')));
    }
    await done;
    if (mounted) setState(() => _reload(app));
  }

  Widget _planSection(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    String two(int v) => v.toString().padLeft(2, '0');
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(Icons.schedule, color: _planOn ? c.mint : c.muted),
          title: Text(tr('Automatisch ausführen')),
          subtitle: Text(_planOn ? tr('Geplante Aufgabe – Ergebnis kommt in „Ergebnisse“') : tr('Nur wenn du es startest (/befehl oder ▶)')),
          value: _planOn,
          onChanged: (v) => setState(() => _planOn = v),
        ),
        if (_planOn) ...[
          const SizedBox(height: 4),
          SegmentedButton<ScheduleKind>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: ScheduleKind.daily, label: Text(tr('Täglich'))),
              ButtonSegment(value: ScheduleKind.weekdays, label: Text('Mo–Fr')),
              ButtonSegment(value: ScheduleKind.weekly, label: Text(tr('Wöchentlich'))),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          const SizedBox(height: 10),
          Row(children: [
            if (_kind == ScheduleKind.weekly) ...[
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _weekday,
                  isDense: true,
                  decoration: InputDecoration(labelText: tr('Tag'), isDense: true),
                  items: [
                    for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text(SavedPrompt.weekdayNames[i - 1])),
                  ],
                  onChanged: (v) => setState(() => _weekday = v ?? _weekday),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.access_time, size: 18),
                label: Text('${two(_hour)}:${two(_minute)} Uhr'),
                onPressed: () async {
                  final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: _hour, minute: _minute));
                  if (r != null) {
                    setState(() {
                      _hour = r.hour;
                      _minute = r.minute;
                    });
                  }
                },
              ),
            ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Push-Nachricht, wenn fertig')),
            value: _notify,
            onChanged: (v) => setState(() => _notify = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Internet ohne Rückfrage')),
            subtitle: Text(tr('Beim geplanten Lauf ist niemand da, der „Ja“ sagt'), style: t.bodySmall),
            value: s.internet == 'allow',
            onChanged: (v) => setState(() => s.internet = v ? 'allow' : 'ask'),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final tools = [for (final x in app.tools) if (x.name != 'skill_erstellen' && x.name != 'skill') x];
    final known = {for (final x in tools) x.name};
    return Scaffold(
      appBar: JAppBar(
        title: Text(_isNew ? (_planOn ? tr('Neue geplante Aufgabe') : tr('Neuer Skill')) : s.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              final nav = Navigator.of(context);
              final m = ScaffoldMessenger.of(context);
              switch (v) {
                case 'copy':
                  _apply();
                  await Clipboard.setData(ClipboardData(text: s.toMarkdown()));
                  m.showSnackBar(SnackBar(content: Text(tr('SKILL.md kopiert'))));
                case 'share':
                  _apply();
                  await shareSkillZip([s], s.specName, flows: AppScope.read(context).flows.flows);
                case 'check':
                  _apply();
                  final probs = SkillImport.validate(s.toMarkdown());
                  m.showSnackBar(SnackBar(
                      content: Text(probs.isEmpty
                          ? 'Entspricht dem Agent-Skills-Standard (Name: ${s.specName})'
                          : 'Nicht standardkonform: ${probs.join('; ')}')));
                case 'team':
                  _apply();
                  await publishToTeam(context, [s], s.name, s.when);
                case 'dup':
                  _apply();
                  final d = s.copy(id: 'u-${DateTime.now().microsecondsSinceEpoch}', builtin: false)
                    ..name = '${s.name} (Kopie)'
                    ..slug = ''
                    ..edited = false
                    ..flowId = null;
                  nav.pushReplacement(MaterialPageRoute(builder: (_) => SkillEditor(draft: d)));
                case 'reset':
                  app.skills.reset(s);
                  nav.pop();
                case 'delete':
                  final wf = s.flowId == null ? null : app.flows.flows.where((f) => f.id == s.flowId).firstOrNull;
                  if (wf != null) {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('„${s.name}“ löschen?'),
                        content: Text(tr('Der Skill und sein Ablauf (Auslöser, Schritte, Verlauf) werden gelöscht.')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await app.flows.remove(wf);
                  }
                  await app.removeSkillPlan(s);
                  app.skills.remove(s);
                  nav.pop();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy), title: Text(tr('Als SKILL.md kopieren')))),
              PopupMenuItem(value: 'share', child: ListTile(leading: Icon(Icons.ios_share), title: Text(tr('Teilen (Skill-Paket .zip)')))),
              PopupMenuItem(value: 'team', child: ListTile(leading: Icon(Icons.groups_outlined), title: Text(tr('Im Team teilen')))),
              PopupMenuItem(value: 'check', child: ListTile(leading: Icon(Icons.verified_outlined), title: Text(tr('Standard prüfen')))),
              PopupMenuItem(value: 'dup', child: ListTile(leading: Icon(Icons.copy_all_outlined), title: Text(tr('Duplizieren')))),
              if (s.builtin && s.edited)
                PopupMenuItem(value: 'reset', child: ListTile(leading: Icon(Icons.restart_alt), title: Text(tr('Zurücksetzen')))),
              if (!s.builtin && !_isNew)
                PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text(tr('Löschen')))),
            ],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
        Row(children: [
          PopupMenuButton<String>(
            tooltip: tr('Symbol'),
            onSelected: (v) => setState(() => s.icon = v),
            itemBuilder: (_) => [
              for (final e in skillIcons.entries) PopupMenuItem(value: e.key, child: Icon(e.value)),
            ],
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(skillIcon(s.icon), color: c.amber),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _name,
              decoration: InputDecoration(labelText: tr('Name'), hintText: tr('z. B. Rechnungen sammeln')),
              onChanged: (v) => setState(() {}),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        TextField(
          controller: _steps,
          minLines: 5,
          maxLines: 14,
          decoration: InputDecoration(
            labelText: tr('Was soll Belvin tun?'),
            helperText: tr('In eigenen Worten – oder unten bei „Im Web erledigen“ vormachen, dann schreibt Belvin das hier'),
            helperMaxLines: 2,
            alignLabelWithHint: true,
            hintText: '1. Suche im Postfach nach Rechnungen dieses Monats\n2. Liste Betrag, Absender, Datum\n3. Erstelle ein Dokument „Rechnungen <Monat>“',
          ),
        ),
        const SizedBox(height: 18),
        Text(tr('Wann'), style: t.titleSmall),
        const SizedBox(height: 8),
        _planSection(context),
        const SizedBox(height: 18),
        Text(tr('Darstellung'), style: t.titleSmall),
        const SizedBox(height: 8),
        OutputViewField(
          value: s.output,
          label: tr('So soll das Ergebnis aussehen'),
          onChanged: (v) => setState(() {
            s.output = v;
            // Datei-Format: passendes Werkzeug gleich mit auswählen
            final tool = OutputView.requiredTool(v);
            if (tool != null && !s.tools.contains(tool)) s.tools.add(tool);
          }),
        ),
        const SizedBox(height: 18),
        Text(tr('Im Web erledigen'), style: t.titleSmall),
        const SizedBox(height: 8),
        _jobSection(context),
        const SizedBox(height: 12),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          initiallyExpanded: _isNew && !_planOn,
          title: Text(tr('Aufruf im Chat')),
          subtitle: Text('/${s.command}${s.auto ? ' · erkennt passende Nachrichten' : ''}'),
          children: [
        const SizedBox(height: 10),
        TextField(
          controller: _slug,
          decoration: InputDecoration(
            labelText: tr('Befehl im Chat'),
            prefixText: '/',
            hintText: Skill.slugify(_name.text),
            helperText: tr('Leer = aus dem Namen · auch der Name im Standard (a-z, 0-9, -)'),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _when,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
              labelText: tr('Wann nutzen'), hintText: tr('z. B. Wenn ich meine Rechnungen vom Monat zusammenstellen will')),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Automatisch erkennen')),
          subtitle: Text(tr('Belvin nutzt den Skill, wenn deine Nachricht zur Beschreibung passt – sonst nur per /befehl')),
          value: s.auto,
          onChanged: (v) => setState(() => s.auto = v),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _inputs,
          decoration: InputDecoration(labelText: tr('Angaben, nach denen gefragt wird'), hintText: tr('z. B. Monat, Konto')),
        ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          initiallyExpanded: false,
          title: Text(tr('Werkzeuge, Internet & Modell')),
          subtitle: Text(s.tools.isEmpty ? tr('Werkzeuge automatisch wie im Chat') : '${s.tools.length} Werkzeuge'),
          children: [
        const SizedBox(height: 16),
        Text(tr('Werkzeuge'), style: t.titleSmall),
        const SizedBox(height: 2),
        Text(tr('Keins gewählt = automatisch wie im Chat. Gewählt = nur diese (verlässlicher).'), style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final x in tools)
            FilterChip(
              label: Text(x.title),
              avatar: x.requiresNetwork ? Icon(Icons.public, size: 14, color: c.blue) : null,
              selected: s.tools.contains(x.name),
              onSelected: (v) => setState(() {
                if (v) {
                  s.tools.add(x.name);
                } else {
                  s.tools.remove(x.name);
                  if (s.requiredTool == x.name) s.requiredTool = '';
                }
              }),
            ),
          for (final unknown in s.tools.where((n) => !known.contains(n)))
            Chip(label: Text('$unknown (nicht verfügbar)'), backgroundColor: c.redSoft),
        ]),
        if (s.unmapped.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Aus dem Original nicht übertragbar: ${s.unmapped.join(', ')} – dafür hat Belvin kein Werkzeug.',
                style: t.bodySmall?.copyWith(color: c.muted)),
          ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: s.tools.contains(s.requiredTool) ? s.requiredTool : '',
          decoration: InputDecoration(labelText: tr('Ergebnis muss entstehen mit')),
          items: [
            DropdownMenuItem(value: '', child: Text(tr('Frei – Antwort im Chat'))),
            for (final n in s.tools.where(known.contains))
              DropdownMenuItem(value: n, child: Text(tools.firstWhere((x) => x.name == n).title)),
          ],
          onChanged: (v) => setState(() => s.requiredTool = v ?? ''),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: s.internet,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Internet'), helperText: tr('Gilt nur, wenn dieser Skill läuft')),
          items: [
            for (final e in Skill.internetLabels.entries)
              DropdownMenuItem(
                value: e.key,
                child: Row(children: [
                  Icon(e.key == 'allow' ? Icons.public : (e.key == 'block' ? Icons.public_off : Icons.help_outline), size: 18),
                  const SizedBox(width: 8),
                  Flexible(child: Text(e.value, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: (v) => setState(() => s.internet = v ?? 'ask'),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: s.model,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: tr('Modell (KI-Weiche)'),
            helperText: s.model == 'cloud' || s.model == 'hybrid-cloud'
                ? 'Cloud: Inhalte gehen an ${AppScope.read(context).cloudProvider?.name ?? 'den Cloud-Anbieter (noch nicht eingerichtet)'}'
                : (s.model == 'onprem' || s.model == 'hybrid-onprem')
                    ? 'Eigener Server: ${AppScope.read(context).onPremProvider?.name ?? 'noch nicht eingerichtet'}'
                    : tr('Wie im Chat eingestellt oder fest für diesen Skill'),
          ),
          items: [
            for (final (v, label) in AppScope.read(context).modelChoices(current: s.model))
              DropdownMenuItem(value: v, child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => s.model = v ?? ''),
        ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          initiallyExpanded: false,
          title: Text(tr('Auslöser & weitere Schritte')),
          subtitle: Text(s.flowId == null ? tr('z. B. bei Änderung, danach als Word speichern') : tr('Ablauf verbunden')),
          children: [
        const SizedBox(height: 4),
        Text(tr('Soll der Skill auch von selbst laufen – nach Zeitplan, wenn sich etwas ändert, oder mit weiteren Schritten danach?'),
            style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 8),
        Builder(builder: (context) {
          final wf = s.flowId == null ? null : app.flows.flows.where((f) => f.id == s.flowId).firstOrNull;
          if (wf == null) {
            return Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: Text(tr('Auslöser oder Schritte hinzufügen')),
                onPressed: s.builtin
                    ? null
                    : () async {
                        if (!_save()) return;
                        final made = await newEmptyFlow(context, skill: s);
                        if (mounted) setState(() => s.flowId = made.id);
                      },
              ),
            );
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FlowCard(app: app, wf: wf),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.link_off, size: 18),
                label: Text(tr('Ablauf entfernen')),
                onPressed: () async {
                  await app.flows.remove(wf);
                  if (mounted) setState(() => s.flowId = null);
                },
              ),
            ),
          ]);
        }),
          ],
        ),
        const SizedBox(height: 6),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(tr('Wissen & Beispiele (optional)')),
          children: [
            TextField(
              controller: _knowledge,
              minLines: 3,
              maxLines: 12,
              decoration: InputDecoration(
                hintText: tr('Fakten, Formulierungen, ein Beispiel-Ergebnis – wird bei jeder Nutzung mitgegeben'),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Dateien (${s.files.length})'),
          subtitle: Text(tr('templates/ = Vorlagen für das Ergebnis (verbindlich) · references/, scripts/, assets/ liest Belvin nur bei Bedarf')),
          children: [
            for (final f in s.files.keys.toList()..sort())
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(f.startsWith('scripts/') ? Icons.code : (Skill.isTemplatePath(f) ? Icons.dashboard_customize_outlined : Icons.article_outlined), size: 20),
                title: MonoText(f),
                subtitle: Text('${(s.files[f]!.length / 1000).ceil()} KB${f.startsWith('scripts/') ? ' · wird nie ausgeführt' : ''}${Skill.isTemplatePath(f) ? ' · ${_tplKind(f)}' : ''}'),
                onTap: () => Skill.isTemplatePath(f)
                    ? _editTemplate(context, s, f).then((_) => setState(() {}))
                    : showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(f),
                    content: SizedBox(width: 560, child: SingleChildScrollView(child: SelectableText(s.files[f]!))),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Schließen')))],
                  ),
                ),
                trailing: IconButton(
                  tooltip: tr('Entfernen'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => s.files.remove(f)),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.dashboard_customize_outlined),
                label: Text(tr('Ergebnis-Vorlage schreiben')),
                onPressed: () => _editTemplate(context, s, null).then((_) => setState(() {})),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(tr('Datei hinzufügen')),
                onPressed: () async {
                  final m = ScaffoldMessenger.of(context);
                  final pick = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any, withData: true);
                  if (pick == null) return;
                  var skipped = 0;
                  for (final f in pick.files) {
                    final bytes = f.bytes ?? await File(f.path!).readAsBytes();
                    final low = f.name.toLowerCase();
                    final dir = RegExp(r'\.(py|sh|bash|js|mjs|ts|rb|ps1)$').hasMatch(low)
                        ? 'scripts'
                        : (RegExp(r'vorlage|template').hasMatch(low) || Skill.templateTool(low).isNotEmpty ? 'templates' : 'references');
                    if (!s.addFile('$dir/${f.name}', utf8.decode(bytes, allowMalformed: true))) skipped++;
                  }
                  setState(() {});
                  if (skipped > 0) m.showSnackBar(SnackBar(content: Text('$skipped Datei(en) zu groß (max. 200 KB je Datei, 1 MB gesamt)')));
                },
              ),
            ),
          ],
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(tr('Testen')),
                onPressed: () {
                  if (!_save()) return;
                  final app = AppScope.read(context);
                  goHome(context);
                  app.newConversation();
                  app.pendingInput.value = '/${s.command} ';
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.check),
                label: Text(tr('Speichern')),
                onPressed: () {
                  if (_save()) Navigator.of(context).pop();
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Vorgemachter Ablauf

/// Aufgenommene Schritte ansehen, Werte/Platzhalter anpassen, Schritte entfernen
Future<void> openMacroReview(BuildContext context, Skill skill) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MacroReviewPage(skillId: skill.id)));

class MacroReviewPage extends StatefulWidget {
  const MacroReviewPage({super.key, required this.skillId});
  final String skillId;

  @override
  State<MacroReviewPage> createState() => _MacroReviewPageState();
}

class _MacroReviewPageState extends State<MacroReviewPage> {
  late Skill s;

  @override
  void initState() {
    super.initState();
    s = (AppScope.read(context).skills.byId(widget.skillId) ?? Skill(id: widget.skillId, name: '')).copy();
  }

  void _syncParams() {
    final used = <String>{for (final m in s.macro) ...m.placeholders};
    s.macroParams = {for (final p in used) p: s.macroParams[p] ?? ''};
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return Scaffold(
      appBar: JAppBar(
        title: Text('Vorgemacht: ${s.name.isEmpty ? 'Ablauf' : s.name}'),
        actions: [
          TextButton(
            onPressed: () {
              _syncParams();
              AppScope.read(context).skills.upsert(s);
              Navigator.pop(context);
            },
            child: Text(tr('Speichern')),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 60), children: [
        Text(
            isEnglish
                ? 'This is how Belvin replays the flow. Inputs in {curly braces} are placeholders – you fill them when calling it, '
                    'e.g. “/${s.command} ${s.macroParams.values.firstOrNull ?? 'value'}”. If Belvin can\'t find a button anymore, the model steps in for this step.'
                : 'So spielt Belvin den Ablauf ab. Eingaben in {geschweiften Klammern} sind Platzhalter – '
                    'die füllst du beim Aufruf, z. B. „/${s.command} ${s.macroParams.values.firstOrNull ?? 'Wert'}“. '
                    'Findet Belvin einen Knopf nicht mehr, springt das Modell für diesen Schritt ein.',
            style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 12),
        for (var i = 0; i < s.macro.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 13, backgroundColor: c.raised, child: Text('${i + 1}', style: t.labelSmall)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(s.macro[i].describe, style: t.bodyMedium),
                    if ((s.macro[i].kind == 'type' || s.macro[i].kind == 'select') && !s.macro[i].secret)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: TextFormField(
                          initialValue: s.macro[i].value,
                          decoration: InputDecoration(isDense: true, labelText: tr('Wert'), helperText: tr('z. B. {suchbegriff} für einen Platzhalter')),
                          onChanged: (v) => setState(() {
                            s.macro[i].value = v;
                            _syncParams();
                          }),
                        ),
                      ),
                  ]),
                ),
                if (i > 0)
                  IconButton(
                    tooltip: tr('Schritt entfernen'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() {
                      s.macro.removeAt(i);
                      _syncParams();
                    }),
                  ),
              ]),
            ),
          ),
        if (s.macroParams.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('Platzhalter (Standardwerte)'), style: t.titleSmall),
          const SizedBox(height: 8),
          for (final p in s.macroParams.keys.toList())
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextFormField(
                initialValue: s.macroParams[p],
                decoration: InputDecoration(labelText: '{$p}', isDense: true),
                onChanged: (v) => s.macroParams[p] = v,
              ),
            ),
        ],
      ]),
    );
  }
}


String _tplKind(String path) => switch (Skill.templateTool(path)) {
      'create_word' => tr('Ergebnis als Word'),
      'create_document' => tr('Ergebnis als PDF'),
      'create_presentation' => tr('Ergebnis als Präsentation'),
      _ => tr('Ergebnis im Chat'),
    };

/// Ergebnis-Vorlage anlegen oder ändern: Name, Ausgabe-Art und Text mit {{Platzhaltern}}.
Future<void> _editTemplate(BuildContext context, Skill s, String? path) async {
  const kinds = {'': '.md', 'create_word': '.word.md', 'create_document': '.pdf.md', 'create_presentation': '.pptx.md'};
  final base = path == null ? '' : path.split('/').last.replaceFirst(RegExp(r'(\.(word|docx|pdf|pptx|folien|slides))?\.[a-z0-9]+$', caseSensitive: false), '');
  final name = TextEditingController(text: base);
  final text = TextEditingController(
      text: path == null ? '# {{Titel}}\n\n**Datum:** {{Datum}}\n\n## Zusammenfassung\n{{Zusammenfassung in 3 Sätzen}}\n\n## Details\n{{Details}}\n\n## Nächste Schritte\n- {{Schritt}}\n' : s.files[path] ?? '');
  var kind = path == null ? '' : Skill.templateTool(path);
  String? error;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(path == null ? tr('Ergebnis-Vorlage schreiben') : tr('Ergebnis-Vorlage ändern')),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Belvin hält sich beim Ergebnis genau an diesen Aufbau und ersetzt jeden {{Platzhalter}}. Geschrieben wird in Markdown (# Überschrift, - Liste, | Tabelle |).'),
                  style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextField(controller: name, decoration: InputDecoration(labelText: tr('Name der Vorlage'), border: const OutlineInputBorder(), isDense: true)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: InputDecoration(labelText: tr('Ergebnis ausgeben als'), border: const OutlineInputBorder(), isDense: true),
                items: [
                  DropdownMenuItem(value: '', child: Text(tr('Antwort im Chat'))),
                  DropdownMenuItem(value: 'create_word', child: Text(tr('Word-Dokument'))),
                  DropdownMenuItem(value: 'create_document', child: Text(tr('PDF-Dokument'))),
                  DropdownMenuItem(value: 'create_presentation', child: Text(tr('Präsentation'))),
                ],
                onChanged: (v) => setState(() => kind = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: text,
                minLines: 8,
                maxLines: 18,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: InputDecoration(labelText: tr('Vorlage'), alignLabelWithHint: true, border: const OutlineInputBorder(), errorText: error),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(
            onPressed: () {
              final n = name.text.trim().replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
              if (n.isEmpty || text.text.trim().isEmpty) {
                setState(() => error = tr('Name und Text der Vorlage fehlen.'));
                return;
              }
              final target = 'templates/$n${kinds[kind]}';
              final old = path == null ? null : s.files.remove(path);
              if (!s.addFile(target, text.text)) {
                if (path != null && old != null) s.files[path] = old;
                setState(() => error = tr('Zu groß (max. 200 KB je Datei, 1 MB gesamt).'));
                return;
              }
              Navigator.pop(ctx);
            },
            child: Text(tr('Speichern')),
          ),
        ],
      ),
    ),
  );
}


/// Skill(s) als Paket in die Team-Bibliothek stellen (eigener Server mit SSO). Gleicher Name ersetzt die eigene ältere Fassung.
Future<void> publishToTeam(BuildContext context, List<Skill> skills, String name, String description, {String kind = 'skill'}) async {
  final app = AppScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Im Team teilen')),
      content: Text('„$name“ ${tr('wird für alle sichtbar, die mit eurem SSO bei diesem Server angemeldet sind. Mitgelieferte Dateien (references/, scripts/) gehen mit – keine Passwörter oder privaten Daten in den Skill schreiben.')}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Teilen'))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final zip = SkillImport.toZip(skills, flows: app.flows.flows);
    await app.sync.libraryApi({'op': 'publish', 'name': name, 'description': description, 'kind': kind, 'zip': base64Encode(zip)});
    m.showSnackBar(SnackBar(content: Text('„$name“ ${tr('ist jetzt in der Team-Bibliothek')}')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('$e')));
  }
}

/// Liste der Team-Bibliothek; gibt das gewählte Paket (ZIP) zurück.
Future<Uint8List?> pickFromTeam(BuildContext context) async {
  final app = AppScope.read(context);
  if (!app.sync.canShare) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Team-Bibliothek: zuerst mit SSO anmelden (Einstellungen → Konto, Daten & Abgleich).'))));
    return null;
  }
  return showSheet<Uint8List>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _TeamLibrary(app: app),
  );
}

class _TeamLibrary extends StatefulWidget {
  const _TeamLibrary({required this.app});
  final AppController app;
  @override
  State<_TeamLibrary> createState() => _TeamLibraryState();
}

class _TeamLibraryState extends State<_TeamLibrary> {
  List<Map<String, dynamic>>? _items;
  String? _err;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load({'op': 'list'});
  }

  Future<void> _load(Map<String, dynamic> body) async {
    try {
      final r = await widget.app.sync.libraryApi(body);
      if (!mounted) return;
      setState(() {
        _items = [for (final x in (r['items'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
        _err = null;
      });
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  Future<void> _take(Map<String, dynamic> it) async {
    setState(() => _busy = '${it['id']}');
    try {
      final r = await widget.app.sync.libraryApi({'op': 'get', 'id': it['id']});
      if (mounted) Navigator.pop(context, base64Decode('${r['zip']}'));
    } catch (e) {
      if (mounted) setState(() {
        _busy = null;
        _err = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final items = _items;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(tr('Team-Bibliothek'), style: t.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(tr('Skills und Plugins, die dein Team über euren Server (SSO) teilt. Übernehmen legt eine eigene Kopie an – du prüfst sie vor dem Speichern.'),
                style: t.bodySmall),
          ),
          if (_err != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(_err!, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error))),
          Expanded(
            child: items == null
                ? (_err == null ? const Center(child: CircularProgressIndicator()) : const SizedBox.shrink())
                : items.isEmpty
                    ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('Noch nichts geteilt. Im Skill-Editor: ⋮ → „Im Team teilen“.'), textAlign: TextAlign.center)))
                    : ListView(children: [
                        for (final it in items)
                          ListTile(
                            leading: Icon(it['kind'] == 'plugin' ? Icons.extension_outlined : Icons.auto_awesome),
                            title: Text('${it['name']}'),
                            subtitle: Text([
                              if ('${it['description']}'.isNotEmpty) '${it['description']}',
                              '${it['mine'] == true ? tr('von dir') : '${tr('von')} ${it['by']}'} · ${_date(it['t'])}${(it['uses'] ?? 0) > 0 ? ' · ${it['uses']}× ${tr('übernommen')}' : ''}',
                            ].join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
                            isThreeLine: '${it['description']}'.isNotEmpty,
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (it['mine'] == true)
                                IconButton(
                                  tooltip: tr('Aus der Bibliothek entfernen'),
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _load({'op': 'remove', 'id': it['id']}),
                                ),
                              _busy == '${it['id']}'
                                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                  : FilledButton.tonal(onPressed: _busy != null ? null : () => _take(it), child: Text(tr('Übernehmen'))),
                            ]),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }

  static String _date(Object? t) {
    final d = DateTime.fromMillisecondsSinceEpoch(((t as num?)?.toInt() ?? 0) * 1000);
    return '${d.day}.${d.month}.${d.year}';
  }
}
