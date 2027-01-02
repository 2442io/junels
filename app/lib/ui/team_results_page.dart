// Ein Auftrag ans Team: links das Team-Rad mit dem gewählten Mitglied, rechts Ergebnis, Berichte, Prüfung und Ablauf –
// während das Team arbeitet und danach, mit allen Versionen.

import 'package:flutter/material.dart';

import '../data/agent_face.dart';
import '../data/models.dart' show formatDuration;
import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/changes.dart' show DiffKind;
import '../state/standup.dart';
import '../state/step_help.dart';
import '../state/team_check.dart';
import '../state/team_reports.dart';
import 'agent_team_page.dart' show TeamAreaPage, openTeamOrder;
import 'markdown_lite.dart';
import 'quick_menu.dart' show areaVoice, onArea;
import 'quick_nav.dart';
import 'standup_page.dart';
import 'step_help_sheet.dart';
import 'team_report_page.dart';
import 'team_wheel.dart';
import 'theme.dart';

Future<void> openTeamResults(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamAreaPage()));

/// Ein Auftrag mit seinen Versionen; [runId] = diese Version zuerst, [tab] 0 Ergebnis, 1 Berichte, 2 Prüfung, 3 Ablauf.
Future<void> openTeamTopic(BuildContext context, {required String teamId, required String rootId, String? runId, int tab = 0, int? seat}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamTopicPage(teamId: teamId, rootId: rootId, runId: runId, tab: tab, seat: seat)));

/// Plätze im Rad für einen Lauf: Name und Gesicht des Agents, auch wenn er seither umbesetzt oder gelöscht wurde.
List<WheelSeat> seatsOfRun(AppController app, TeamRun run) {
  final faces = suggestFaces([for (final s in run.seats) (s.profileId, s.name)], app.agentFaces, teams: [[for (final s in run.seats) s.profileId]]);
  return [
    for (final s in run.seats)
      WheelSeat(name: s.skill ? teamRoleName(s.name) : (faces[s.profileId]?.name ?? s.name), role: s.skill ? tr('Skill') : teamRoleName(s.name), face: s.skill ? null : faces[s.profileId], skill: s.skill, state: s.state),
  ];
}

/// Umschalter mit zwei bis vier Reitern; der gewählte ist weiß.
class PillTabs extends StatelessWidget {
  const PillTabs({super.key, required this.names, required this.at, required this.onPick, this.color});
  final List<String> names;
  final int at;
  final ValueChanged<int> onPick;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: color ?? c.well, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == at,
              child: Material(
                color: i == at ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  key: ValueKey('tab-${names[i]}'),
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => onPick(i),
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(names[i], maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: i == at ? AppColors.onCall : Theme.of(context).colorScheme.onSurface)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

Color scoreTone(AppColors c, int? score) => score == null
    ? c.muted
    : score >= 75
        ? c.mint
        : score >= 50
            ? c.amber
            : c.red;

/// Punkte als Ring mit Zahl; „–“, solange nichts geprüft ist.
class ScoreRing extends StatelessWidget {
  const ScoreRing(this.score, {super.key, this.size = 46});
  final int? score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tone = scoreTone(c, score);
    return Semantics(
      label: score == null ? tr('noch ohne Punkte') : '$score ${tr('von 100 Punkten')}',
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(
              child: CircularProgressIndicator(
                value: (score ?? 0) / 100,
                strokeWidth: size / 11,
                strokeCap: StrokeCap.round,
                color: tone,
                backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
              ),
            ),
            Text(score == null ? '–' : '$score', style: TextStyle(fontSize: size * 0.33, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

String runWhen(DateTime d) {
  final n = DateTime.now();
  final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return d.year == n.year && d.month == n.month && d.day == n.day ? '${tr('heute')} $time' : '${d.day}.${d.month}.${d.year == n.year ? '' : d.year} $time';
}

DateTime _runAt(Map<String, dynamic> r) => DateTime.tryParse('${r['finished'] ?? r['started']}') ?? DateTime(2000);

class TeamTopicRow extends StatelessWidget {
  const TeamTopicRow({super.key, required this.topic, required this.selected, required this.onTap, this.showTeam = false});

  /// Steht die Zeile unter „Alle Teams“, gehört der Name dazu
  final bool showTeam;
  final TeamTopic topic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final end = TeamEnd.of(topic.latest['end']);
    final n = topic.runs.length;
    final before = n < 2 ? null : scoreOf(topic.runs[n - 2]);
    final now = topic.score;
    final change = before == null || now == null ? null : now - before;
    final standup = Standup.fromJson(topic.latest['standup']);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      color: selected ? c.mint.withValues(alpha: 0.18) : null,
      onTap: onTap,
      child: Row(children: [
        if (standup == null)
          ScoreRing(now)
        else
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(shape: BoxShape.circle, color: standup.voice ? areaVoice : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.16)),
            child: Icon(standup.voice ? Icons.graphic_eq : Icons.article_outlined, size: 23, color: standup.voice ? onArea : null),
          ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(standup == null ? topic.task : standupTitle(standup), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 3),
            Text(
              [
                if (showTeam) topic.team.name,
                runWhen(topic.at),
                if (n > 1) '$n ${tr('Versionen')}',
                if (change != null && change != 0) '${change > 0 ? '+' : ''}$change ${tr('Punkte')}',
                if (standup != null && end == TeamEnd.ok)
                  if (standup.voice && (standup.orders.isNotEmpty || standup.decided.isNotEmpty))
                    [if (standup.orders.isNotEmpty) standup.orders.length == 1 ? tr('1 Auftrag') : '${standup.orders.length} ${tr('Aufträge')}', if (standup.decided.isNotEmpty) standup.decided.length == 1 ? tr('1 Entscheidung') : '${standup.decided.length} ${tr('Entscheidungen')}'].join(', ')
                  else
                    standupSummary(standup),
                if (end != TeamEnd.ok) end == TeamEnd.stopped ? tr('gestoppt') : tr('abgebrochen'),
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.bodySmall,
            ),
          ]),
        ),
        if (standup?.voice ?? false) const Padding(padding: EdgeInsets.only(left: 8), child: VoiceBadge()),
      ]),
    );
  }
}

class TeamTopicPage extends StatelessWidget {
  const TeamTopicPage({super.key, required this.teamId, required this.rootId, this.runId, this.compare = false, this.tab = 0, this.seat});
  final String teamId, rootId;
  final String? runId;
  final bool compare;
  final int tab;
  final int? seat;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: JAppBar(title: Text(app.teams.byId(teamId)?.name ?? tr('Ergebnis'))),
      body: TeamTopicView(teamId: teamId, rootId: rootId, runId: runId, compare: compare, tab: tab, seat: seat),
    );
  }
}

/// Ergebnis mit Rad, Versionen, Punkten, Prüfung und Vergleich.
class TeamTopicView extends StatefulWidget {
  const TeamTopicView({super.key, required this.teamId, required this.rootId, this.runId, this.compare = false, this.tab = 0, this.seat, this.embedded = false});
  final String teamId, rootId;
  final String? runId;
  final bool compare;
  final int tab;
  final int? seat;

  /// Als Lesefläche neben der Liste im Teambereich: das Rad gibt es dort nur, solange gearbeitet wird
  final bool embedded;

  @override
  State<TeamTopicView> createState() => _TeamTopicViewState();
}

class _TeamTopicViewState extends State<TeamTopicView> {
  late String? _runId = widget.runId;
  late bool _compare = widget.compare;
  late int _tab = widget.compare ? 2 : widget.tab;
  late int? _seat = widget.seat;
  String? _otherId;
  bool _marksOpen = false, _taskOpen = false;
  String? _error;

  Future<void> _run(Future<String?> Function() job) async {
    setState(() => _error = null);
    final e = await job();
    if (mounted) setState(() => _error = e);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.teams, app.teamBusy, app.teamBoard]),
      builder: (context, _) {
        final team = app.teams.byId(widget.teamId);
        final board = app.teamBoard.run;
        final runs = team?.versionsOf(widget.rootId) ?? const <Map<String, dynamic>>[];
        // läuft gerade eine Version dieses Auftrags?
        final working = board != null && board.teamId == widget.teamId && board.phase != TeamPhase.done && (board.rootId.isEmpty ? board.id : board.rootId) == widget.rootId ? board : null;
        final live = working != null && (_runId == null || _runId == working.id) ? working : null;
        if (team == null || (runs.isEmpty && live == null)) return Center(child: Text(tr('Diesen Auftrag gibt es nicht mehr.')));
        final h = live?.toJson() ?? runs.where((r) => r['id'] == _runId).firstOrNull ?? runs.last;
        final run = live ?? TeamRun.fromJson(team.id, h)!;
        if (live == null) {
          // ältere Aufträge: Zwischenberichte aus dem Chat des Auftrags ergänzen
          final chat = app.conversations.where((x) => x.id == run.chatId).firstOrNull;
          if (chat != null) fillTeamReports(run, chat.entries);
        }
        if (live == null && run.standup != null && run.end == TeamEnd.ok) return StandupReadView(key: ValueKey('standup-${run.id}'), team: team, run: run, embedded: widget.embedded);
        final seats = seatsOfRun(app, run);
        final at = (_seat ?? [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].state == 'arbeitet') i].firstOrNull ?? [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].hasReport) i].firstOrNull ?? 0)
            .clamp(0, run.seats.isEmpty ? 0 : run.seats.length - 1);
        final names = [tr('Ergebnis'), tr('Berichte'), tr('Prüfung'), tr('Ablauf')];
        final content = [
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: AppColors.of(context).red))),
          ...switch (_tab) {
            1 => [TeamReportCard(run: run, seats: seats, at: at, onShow: (i) => setState(() => _seat = i))],
            2 => _review(context, app, team, run, h, runs, live != null),
            3 => _course(context, app, run, seats),
            _ => _result(context, app, team, run, h, live != null),
          },
        ];
        final wheel = run.seats.isEmpty
            ? null
            : TeamWheel(
                seats: seats,
                lead: _leadFace(app, team, run),
                leadName: _leadName(app, team, run),
                phase: live == null ? null : run.phase,
                paused: run.paused,
                selected: at,
                onSelect: (i) => setState(() => _seat = i),
              );
        final who = run.seats.isEmpty ? null : _who(context, app, team, run, seats, at);
        Widget head({bool wide = false}) => _head(context, app, team, run, h, runs, working, live != null, wide: wide);
        final tabs = PillTabs(names: names, at: _tab, onPick: (i) => setState(() => _tab = i), color: AppColors.of(context).canvas);
        final well = BoxDecoration(color: AppColors.of(context).well, borderRadius: BorderRadius.circular(28));
        return LayoutBuilder(builder: (context, box) {
          final edge = widget.embedded ? 20.0 : Ui.edge(context);
          if (!widget.embedded && box.maxWidth >= 900) {
            return Padding(
              padding: EdgeInsets.fromLTRB(edge, 8, edge, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                head(wide: true),
                const SizedBox(height: 16),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: (box.maxWidth * 0.38).clamp(380.0, 520.0),
                      child: LayoutBuilder(
                        builder: (context, left) => SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 72), // dort sitzt Belvin
                          child: Column(children: [
                            // das Rad so groß, dass die Karte darunter ohne Rollen zu sehen ist
                            if (wheel != null) SizedBox(width: (left.maxHeight - 262).clamp(320.0, left.maxWidth), child: wheel),
                            if (who != null) ...[const SizedBox(height: 14), who],
                            if (team.review && live == null && run.end == TeamEnd.ok) ...[const SizedBox(height: 10), _verdict(context, app, run, h)],
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: well,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: tabs),
                          Expanded(child: ListView(key: ValueKey('inhalt-$_tab-${run.id}-${_tab == 1 ? at : ''}'), padding: const EdgeInsets.fromLTRB(20, 20, 20, 96), children: content)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ]),
            );
          }
          if (widget.embedded) {
            return Container(
              clipBehavior: Clip.antiAlias,
              decoration: well,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 96), children: [
                head(),
                if (live != null && wheel != null) ...[
                  Center(child: SizedBox(width: box.maxWidth.clamp(280.0, 440.0), child: wheel)),
                  if (who != null) who,
                ],
                const SizedBox(height: 16),
                tabs,
                const SizedBox(height: 18),
                ...content,
              ]),
            );
          }
          return ListView(padding: const EdgeInsets.only(top: 8), children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: edge),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                head(),
                const SizedBox(height: 8),
                if (wheel != null) Center(child: SizedBox(width: (box.maxWidth - 2 * edge).clamp(200.0, 460.0), child: wheel)),
                const SizedBox(height: 8),
                if (who != null) who,
              ]),
            ),
            const SizedBox(height: 14),
            Container(
              constraints: BoxConstraints(minHeight: box.maxHeight * 0.55),
              padding: EdgeInsets.fromLTRB(edge, 14, edge, 110),
              decoration: BoxDecoration(color: AppColors.of(context).well, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tabs, const SizedBox(height: 18), ...content]),
            ),
          ]);
        });
      },
    );
  }

  AgentFace? _leadFace(AppController app, AgentTeam team, TeamRun run) => run.lead.isEmpty ? null : app.agentFaces[team.leadId];
  String _leadName(AppController app, AgentTeam team, TeamRun run) => _leadFace(app, team, run)?.name ?? (run.lead.isEmpty ? 'Belvin' : run.lead);

  /// Auftrag, Stand in einer Zeile, Versionen und was du tun kannst.
  Widget _head(BuildContext context, AppController app, AgentTeam team, TeamRun run, Map<String, dynamic> h, List<Map<String, dynamic>> runs, TeamRun? working, bool live, {bool wide = false}) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final used = [for (final s in run.seats) if (s.task.isNotEmpty) s];
    final done = used.where((s) => s.state == 'fertig').length;
    final min = (run.finished ?? DateTime.now()).difference(run.started);
    final state = live
        ? (run.paused ? tr('Pausiert – „Weiter“ setzt an derselben Stelle fort') : (app.statusMessage ?? tr('Team arbeitet …')))
        : [
            if (run.end != TeamEnd.ok)
              '${run.end == TeamEnd.stopped ? tr('Gestoppt') : tr('Abgebrochen')}${run.reason.isEmpty ? '' : ': ${run.reason}'}'
            else if (used.isNotEmpty)
              '$done ${tr('von')} ${used.length} ${tr('fertig')}${h['cleared'] == true ? '' : ' ${tr('nach')} ${min.inMinutes < 1 ? formatDuration(min.inMilliseconds) : '${min.inMinutes} min'}'}',
            if (run.finished != null) runWhen(run.finished!),
            if (run.device.isNotEmpty) run.device,
          ].join(', ');
    final busy = app.teamBusy.value;
    final version = h['v'] ?? 1;
    final title = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _taskOpen = !_taskOpen),
          child: Text(run.task.replaceAll(RegExp(r'\*\*|^#+\s*', multiLine: true), '').trim(), maxLines: _taskOpen ? null : 2, overflow: _taskOpen ? null : TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w600)),
        ),
      ),
      const SizedBox(height: 3),
      Text(state, style: t.bodyMedium?.copyWith(color: run.end == TeamEnd.failed ? c.red : null)),
    ]);
    final actions = Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (live) ...[
          // Pause: wer gerade arbeitet, macht fertig – der nächste Schritt wartet auf „Weiter“
          if (run.paused)
            FilledButton.icon(onPressed: app.resumeTeam, icon: const Icon(Icons.play_arrow_rounded, size: 20), label: Text(tr('Weiter')))
          else
            OutlinedButton.icon(onPressed: app.pauseTeam, icon: const Icon(Icons.pause, size: 19), label: Text(tr('Pause'))),
          OutlinedButton.icon(onPressed: app.stop, icon: const Icon(Icons.stop, size: 19), label: Text(tr('Stopp'))),
        ] else
          OutlinedButton.icon(
            onPressed: app.running ? null : () => openTeamOrder(context, team.id, basedOnId: run.id),
            icon: const Icon(Icons.replay, size: 19),
            label: Text(tr('Neue Version')),
          ),
        if (!live && run.end == TeamEnd.ok && run.seats.any((s) => s.hasReport))
          OutlinedButton.icon(
            onPressed: app.running ? null : () => openStandupVoice(context, team.id, run.id),
            icon: const Icon(Icons.graphic_eq, size: 19),
            label: Text(tr('Mit Stimme durchgehen')),
          ),
        if (widget.embedded && !live)
          OutlinedButton.icon(
            onPressed: () => openTeamTopic(context, teamId: team.id, rootId: widget.rootId, runId: run.id, tab: _tab, seat: _seat),
            icon: const Icon(Icons.hub_outlined, size: 19),
            label: Text(tr('Mit Team-Rad öffnen')),
          ),
        if (runs.length > 1 || (working != null && runs.isNotEmpty))
          for (final r in runs) _VersionPill(run: r, selected: !live && r['v'] == version && r['id'] == h['id'], onTap: () => setState(() => _runId = '${r['id']}')),
        if (working != null && runs.isNotEmpty) ChoiceChip(label: Text('v${working.version} ${tr('läuft')}'), selected: live, onSelected: (_) => setState(() => _runId = working.id)),
      ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: title), const SizedBox(width: 20), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: actions)])
      else ...[title, const SizedBox(height: 12), actions],
      if (busy != null && runs.any((r) => r['id'] == busy.$1))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(switch (busy.$2) {
              'check' => tr('Der Prüfer sucht selbst nach und bewertet neu …'),
              'clear' => tr('Die Leitung klärt den Widerspruch …'),
              _ => tr('Die Versionen werden verglichen …'),
            })),
            TextButton(onPressed: app.stop, child: Text(tr('Stopp'))),
          ]),
        ),
    ]);
  }

  /// Karte zum gewählten Mitglied – eine statt acht.
  Widget _who(BuildContext context, AppController app, AgentTeam team, TeamRun run, List<WheelSeat> seats, int at) {
    final s = run.seats[at], who = seats[at];
    final t = Theme.of(context).textTheme;
    final member = team.members.where((m) => m.profileId == s.profileId).firstOrNull;
    final duty = member == null ? '' : app.teamDuty(member);
    final (label, _) = teamSeatLabel(s.state, AppColors.of(context));
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      radius: 26,
      child: Row(children: [
        AgentFigure(key: ValueKey('figur-$at'), face: who.face, skill: who.skill, state: s.state == 'frei' ? '' : s.state, size: 58, playful: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(who.skill || who.name == who.role ? who.name : '${who.name}, ${who.role}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(s.task.isNotEmpty ? s.task : (duty.isNotEmpty ? duty : label), maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
          ]),
        ),
        if (s.hasReport || s.state == 'fehler') ...[
          const SizedBox(width: 10),
          FilledButton(
              onPressed: () => setState(() {
                    _seat = at;
                    _tab = 1;
                  }),
              child: Text(s.hasReport ? tr('Bericht') : tr('Warum?'))),
        ],
      ]),
    );
  }

  /// Was die Prüfung ergab, in einer Zeile.
  Widget _verdict(BuildContext context, AppController app, TeamRun run, Map<String, dynamic> h) {
    final clash = h['clashOk'] == true ? 0 : teamContradictions(app.teamResultText(h)).length;
    final n = run.issues.length;
    final text = [
      if (h['cleared'] == true) tr('Widerspruch geklärt') else if (n == 0) tr('Keine Mängel gefunden') else '$n ${n == 1 ? tr('Mangel') : tr('Mängel')} ${run.fixed ? tr('nachgebessert') : tr('offen')}',
      if (clash > 0) '$clash ${clash == 1 ? tr('Widerspruch offen') : tr('Widersprüche offen')}',
    ].join(', ');
    return Material(
      color: AppColors.of(context).well,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _tab = clash > 0 ? 0 : 2),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            ScoreRing(scoreOf(h), size: 40),
            const SizedBox(width: 14),
            Expanded(child: Text('${tr('Prüfung')}: $text', style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600))),
            const Icon(Icons.chevron_right, size: 20),
          ]),
        ),
      ),
    );
  }

  List<Widget> _result(BuildContext context, AppController app, AgentTeam team, TeamRun run, Map<String, dynamic> h, bool live) {
    final t = Theme.of(context).textTheme;
    if (live) {
      final n = run.seats.where((s) => s.hasReport).length;
      return [
        Text(tr('Noch kein Ergebnis'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
            n == 0
                ? tr('Sobald das erste Mitglied fertig ist, kannst du seinen Bericht schon lesen. Du kannst die Seite schließen, das Team arbeitet weiter.')
                : '$n ${tr('Berichte liegen schon vor. Tippe im Rad auf ein Mitglied oder öffne „Berichte“.')}',
            style: t.bodyMedium),
      ];
    }
    final text = app.teamResultText(h);
    final clash = run.end != TeamEnd.ok || h['clashOk'] == true ? const <(String, String, String)>[] : teamContradictions(text);
    final free = app.teamBusy.value == null && !app.running;
    return [
      if (clash.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Hier passt etwas nicht zusammen'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.onCall)),
            const SizedBox(height: 4),
            for (final (name, good, bad) in clash)
              Text('„$name“ ${tr('steht unter')} „$good“ ${tr('und zugleich unter')} „$bad“.', style: const TextStyle(fontSize: 15, height: 1.45, color: AppColors.onCall)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.onCall, foregroundColor: Colors.white, disabledBackgroundColor: AppColors.onCall.withValues(alpha: 0.45), disabledForegroundColor: Colors.white),
                onPressed: free
                    ? () => _run(() async {
                          final (id, e) = await app.clarifyTeamRun(team, run.id);
                          if (id != null && mounted) setState(() => _runId = id);
                          return e;
                        })
                    : null,
                child: Text(tr('Klären lassen')),
              ),
              TextButton(
                style: TextButton.styleFrom(backgroundColor: AppColors.onCall.withValues(alpha: 0.13), foregroundColor: AppColors.onCall),
                onPressed: () => app.keepContradiction(team, run.id),
                child: Text(tr('So lassen')),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 18),
      ],
      MarkdownLite(text),
      // Anleitung: beim Umsetzen helfen, im Chat dieses Auftrags
      if (run.end == TeamEnd.ok)
        if (helpStepsIn(text, task: run.task) case final steps when steps.isNotEmpty) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () async {
                final chat = app.conversations.where((x) => x.id == run.chatId).firstOrNull;
                final s = await pickHelpStep(context, steps, done: chat == null ? const {} : app.helpedSteps(chat));
                if (s == null || !context.mounted) return;
                Navigator.of(context).popUntil((r) => r.isFirst);
                app.helpFromTeam(chatId: run.chatId, teamName: team.name, task: run.task, result: text, step: s);
              },
              icon: const Icon(Icons.explore_outlined, size: 19),
              label: Text(tr('Hilf mir beim Umsetzen')),
            ),
          ),
          const SizedBox(height: 4),
          Text(tr('Belvin sucht die passende Seite und geht sie mit dir durch.'), style: t.bodySmall),
        ],
      if (run.sources.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text(tr('Vor der Arbeit nachgelesen'), style: t.titleSmall),
        const SizedBox(height: 4),
        MarkdownLite([for (final s in run.sources) if (s.length > 1) '- [${s[0].replaceAll(RegExp(r'[\[\]]'), '')}](${s[1]})'].join('\n')),
      ],
      if (app.conversations.any((x) => x.id == run.chatId)) ...[
        const SizedBox(height: 20),
        Text(tr('Entwürfe zum Freigeben und erstellte Dateien findest du im Chat dieses Auftrags.'), style: t.bodySmall),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              app.openConversationById(run.chatId);
            },
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(tr('Im Chat öffnen')),
          ),
        ),
      ],
    ];
  }

  List<Widget> _review(BuildContext context, AppController app, AgentTeam team, TeamRun run, Map<String, dynamic> h, List<Map<String, dynamic>> runs, bool live) {
    final t = Theme.of(context).textTheme;
    if (live) return [Text(tr('Geprüft wird am Ende, ohne Vorwissen: Der Prüfer sieht nur Auftrag und Ergebnis.'), style: t.bodyMedium)];
    final checks = checksOf(h);
    final others = [for (final r in runs) if (r['id'] != h['id']) r];
    final other = others.where((r) => r['id'] == _otherId).firstOrNull ?? others.where((r) => _runAt(r).isBefore(_runAt(h))).lastOrNull ?? others.firstOrNull;
    final free = app.teamBusy.value == null && !app.running;
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: free ? () => _run(() => app.recheckTeamRun(team, '${h['id']}')) : null,
          icon: const Icon(Icons.fact_check_outlined, size: 19),
          label: Text(checks.isEmpty ? tr('Prüfen') : tr('Nochmal prüfen')),
        ),
        if (other != null)
          OutlinedButton.icon(
            onPressed: () => setState(() => _compare = !_compare),
            icon: Icon(_compare ? Icons.fact_check_outlined : Icons.compare_arrows, size: 19),
            label: Text(_compare ? tr('Prüfung zeigen') : tr('Versionen vergleichen')),
          ),
      ]),
      const SizedBox(height: 16),
      if (_compare && other != null)
        ..._comparison(context, app, team, runs, _runAt(other).isBefore(_runAt(h)) ? other : h, _runAt(other).isBefore(_runAt(h)) ? h : other, others, free)
      else ...[
        _checkCard(context, checks),
        if (run.understood.isNotEmpty || run.issues.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(tr('Vor dem Abgeben geprüft'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          if (run.understood.isNotEmpty) ...[const SizedBox(height: 6), Text('${tr('So hat er es verstanden')}: ${run.understood}', style: t.bodyMedium)],
          if (run.issues.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(run.fixed ? tr('Diese Mängel gingen an die Leitung, sie hat nachgebessert:') : tr('Diese Mängel sind offen:'), style: t.bodyMedium),
            const SizedBox(height: 4),
            MarkdownLite([for (final i in run.issues) '- $i'].join('\n')),
          ],
        ],
      ],
    ];
  }

  /// Ablauf: wer was getan hat, womit und wie lange.
  List<Widget> _course(BuildContext context, AppController app, TeamRun run, List<WheelSeat> seats) {
    final t = Theme.of(context).textTheme;
    final team = app.teams.byId(run.teamId)!;
    final lead = _leadFace(app, team, run), name = _leadName(app, team, run);
    final order = [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].task.isNotEmpty) i]
      ..sort((a, b) => (run.seats[a].order == 0 ? 99 : run.seats[a].order).compareTo(run.seats[b].order == 0 ? 99 : run.seats[b].order));
    final idle = [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].task.isEmpty) seats[i].name];
    Widget step(Widget figure, String title, String text, {String? note, VoidCallback? onTap}) => InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              figure,
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)),
                  Text(text, style: t.bodyMedium),
                  if (note != null && note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note, style: t.bodySmall)),
                ]),
              ),
              if (onTap != null) const Padding(padding: EdgeInsets.only(top: 10), child: Icon(Icons.chevron_right, size: 20)),
            ]),
          ),
        );
    Widget boss(String text, {String? note, bool busy = false}) => step(AgentFigure(face: lead, state: busy ? 'arbeitet' : '', size: 42), name, text, note: note);
    bool past(TeamPhase p) => run.phase.index > p.index;
    return [
      if (run.phase == TeamPhase.look || run.sources.isNotEmpty) boss(tr('Hat nachgesehen, was es schon gibt'), busy: run.phase == TeamPhase.look),
      if (run.phase != TeamPhase.look)
        boss(run.phase == TeamPhase.plan ? tr('Verteilt den Auftrag') : tr('Hat den Auftrag verteilt'),
            busy: run.phase == TeamPhase.plan, note: [if (run.why.isNotEmpty) run.why, '${tr(run.way.label)}${run.place.isEmpty ? '' : ', ${tr('gerechnet')}: ${run.place}'}'].join('\n')),
      for (final i in order)
        step(
          AgentFigure(face: seats[i].face, skill: seats[i].skill, state: run.seats[i].state, size: 42),
          seats[i].skill || seats[i].name == seats[i].role ? seats[i].name : '${seats[i].name}, ${seats[i].role}',
          run.seats[i].task,
          note: [
            teamSeatLabel(run.seats[i].state, AppColors.of(context)).$1,
            if (run.seats[i].ms > 0) formatDuration(run.seats[i].ms),
            for (final u in run.seats[i].used) '${tr('Anleitung')}: ${tr(u)}',
            for (final e in run.seats[i].tools.entries) '${tr(e.key)}${e.value > 1 ? ' ${e.value}×' : ''}',
          ].join(', '),
          onTap: () => setState(() {
            _seat = i;
            _tab = 1;
          }),
        ),
      if (idle.isNotEmpty && past(TeamPhase.plan)) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${tr('Nicht gebraucht')}: ${idle.join(', ')}', style: t.bodySmall)),
      if (run.phase.index >= TeamPhase.merge.index) boss(run.phase == TeamPhase.merge ? tr('Fügt die Beiträge zusammen') : tr('Hat die Beiträge zusammengefügt'), busy: run.phase == TeamPhase.merge),
      if (run.phase == TeamPhase.review) boss(tr('Der Prüfer liest ohne Vorwissen'), busy: true),
      if (run.phase == TeamPhase.revise || run.fixed) boss(run.phase == TeamPhase.revise ? tr('Bessert nach der Prüfung nach') : tr('Hat nach der Prüfung nachgebessert'), busy: run.phase == TeamPhase.revise),
      if (run.end != TeamEnd.ok && run.reason.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(run.reason, style: t.bodyMedium)),
    ];
  }

  Widget _marks(BuildContext context, TeamCheck k, {TeamCheck? before}) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Column(children: [
      for (final (id, label, _) in teamMarks)
        if (k.marks[id] ?? before?.marks[id] case final _?)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(tr(label), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5))),
                if (before != null) Text('${before.marks[id]?.$1 ?? '–'}  →  ', style: TextStyle(color: c.muted, fontSize: 14.5)),
                Text('${k.marks[id]?.$1 ?? '–'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                Text(' /10', style: TextStyle(color: c.muted, fontSize: 13)),
              ]),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    minHeight: 7, value: (k.marks[id]?.$1 ?? 0) / 10, color: scoreTone(c, (k.marks[id]?.$1 ?? 0) * 10), backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.10)),
              ),
              if (before == null && _marksOpen && (k.marks[id]?.$2 ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(k.marks[id]!.$2, style: t.bodySmall)),
            ]),
          ),
    ]);
  }

  Widget _checkCard(BuildContext context, List<TeamCheck> checks) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final k = checks.lastOrNull;
    if (k == null) {
      return Panel(child: Text(tr('Dieses Ergebnis hat noch keine Punkte. „Prüfen“ liest es unabhängig, sucht im Web nach, was es schon gibt, und bewertet es.'), style: t.bodyMedium));
    }
    Widget list(IconData icon, Color tone, String title, List<String> items) => items.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Icon(icon, size: 18, color: tone), const SizedBox(width: 8), Text(title, style: const TextStyle(fontWeight: FontWeight.w700))]),
              const SizedBox(height: 4),
              MarkdownLite(items.map((x) => '- $x').join('\n')),
            ]),
          );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ScoreRing(k.score, size: 62),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Unabhängige Prüfung'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                [
                  runWhen(k.at),
                  k.looked.isEmpty ? tr('ohne Internet geprüft') : '${k.looked.length} ${tr('Quellen gelesen')}',
                  if (k.claims > 0) '${k.proven} ${tr('von')} ${k.claims} ${tr('Angaben belegt')}',
                ].join(' · '),
                style: t.bodySmall,
              ),
              // frühere Prüfungen derselben Version
              if (checks.length > 1) Text('${tr('Prüfungen')}: ${[for (final x in checks) '${x.score ?? '–'} (${x.at.day}.${x.at.month}.)'].join('  →  ')}', style: t.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 4),
        _marks(context, k),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => setState(() => _marksOpen = !_marksOpen), child: Text(_marksOpen ? tr('Begründung ausblenden') : tr('Warum diese Punkte?'))),
        ),
        list(Icons.content_copy_outlined, c.amber, tr('Gibt es schon'), k.exists),
        list(Icons.lightbulb_outline, c.violet, tr('Von anderen lernen'), k.learn),
        list(Icons.error_outline, c.red, tr('Offene Mängel'), k.issues),
        const SizedBox(height: 10),
        Text(tr('Die Punkte sind die Einschätzung des Modells nach festen Kriterien, kein Messwert.'), style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
    );
  }

  List<Widget> _comparison(BuildContext context, AppController app, AgentTeam team, List<Map<String, dynamic>> runs, Map<String, dynamic> a, Map<String, dynamic> b, List<Map<String, dynamic>> others, bool free) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final ka = checksOf(a).lastOrNull, kb = checksOf(b).lastOrNull;
    final na = 'v${a['v'] ?? 1}', nb = 'v${b['v'] ?? 1}';
    final verdict = '${(b['cmp'] as Map?)?[a['id']] ?? ''}';
    final diff = lineDiff(app.teamResultText(a), app.teamResultText(b));
    return [
      if (others.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(tr('Vergleichen mit'), style: t.bodyMedium),
            for (final o in others) ChoiceChip(label: Text('v${o['v'] ?? 1}'), selected: o['id'] == a['id'] || o['id'] == b['id'], onSelected: (_) => setState(() => _otherId = '${o['id']}')),
          ]),
        ),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Column(children: [ScoreRing(ka?.score, size: 62), const SizedBox(height: 6), Text(na, style: const TextStyle(fontWeight: FontWeight.w700)), Text(runWhen(_runAt(a)), style: t.bodySmall)]),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: Icon(Icons.arrow_forward, color: c.muted)),
            Column(children: [ScoreRing(kb?.score, size: 62), const SizedBox(height: 6), Text(nb, style: const TextStyle(fontWeight: FontWeight.w700)), Text(runWhen(_runAt(b)), style: t.bodySmall)]),
          ]),
          if (ka != null && kb != null) _marks(context, kb, before: ka),
          if (ka == null || kb == null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('${ka == null && kb == null ? '$na, $nb' : ka == null ? na : nb}: ${tr('noch nicht geprüft – wähle die Version oben und tippe auf „Prüfen“.')}', style: t.bodySmall),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Was ist besser?'), style: t.titleSmall),
          const SizedBox(height: 8),
          if (verdict.isNotEmpty) MarkdownLite(verdict) else Text(tr('Belvin liest beide Versionen und sagt, was neu ist, was fehlt und welche besser ist.'), style: t.bodyMedium),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: free ? () => _run(() => app.compareTeamRuns(team, '${a['id']}', '${b['id']}')) : null,
              icon: const Icon(Icons.compare_arrows, size: 19),
              label: Text(verdict.isEmpty ? tr('Vergleichen lassen') : tr('Neu vergleichen')),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${tr('Text im Vergleich')}: $na → $nb', style: t.titleSmall),
          const SizedBox(height: 4),
          Text(tr('Grün ist neu, durchgestrichen ist weggefallen.'), style: t.bodySmall),
          const SizedBox(height: 10),
          for (final (k, line) in diff)
            Container(
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: k == DiffKind.added ? c.mintSoft : null, borderRadius: BorderRadius.circular(8)),
              child: Text(line.replaceAll(RegExp(r'\*\*|^#+\s*'), ''),
                  style: t.bodyMedium?.copyWith(color: k == DiffKind.removed ? c.muted : null, decoration: k == DiffKind.removed ? TextDecoration.lineThrough : null, fontWeight: line.startsWith('#') ? FontWeight.w700 : null)),
            ),
        ]),
      ),
    ];
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({required this.run, required this.selected, required this.onTap});
  final Map<String, dynamic> run;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final score = scoreOf(run);
    return Material(
      color: selected ? c.mint.withValues(alpha: 0.24) : scheme.surface,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('v${run['v'] ?? 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Text(runWhen(_runAt(run)), style: const TextStyle(fontSize: 13)),
            if (score != null) ...[
              const SizedBox(width: 10),
              Container(width: 8, height: 8, decoration: BoxDecoration(color: scoreTone(c, score), shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('$score', style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
    );
  }
}
