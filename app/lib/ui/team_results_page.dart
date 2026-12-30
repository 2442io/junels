// Agent-Team: alle Ergebnisse aller Teams an einem Ort – ansehen, nochmal prüfen, als neue Version beauftragen,
// Versionen mit Punkten vergleichen. Breite Fenster zeigen Liste und Ergebnis nebeneinander.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/changes.dart' show DiffKind;
import '../state/team_check.dart';
import 'agent_team_page.dart' show AgentTeamPage, createAgentTeam, openAgentTeam;
import 'h_scroll.dart';
import 'markdown_lite.dart';
import 'quick_nav.dart';
import 'team_report_page.dart';
import 'theme.dart';

Future<void> openTeamResults(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamResultsPage()));

/// Ein Auftrag mit seinen Versionen; [runId] = diese Version zuerst.
Future<void> openTeamTopic(BuildContext context, {required String teamId, required String rootId, String? runId}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamTopicPage(teamId: teamId, rootId: rootId, runId: runId)));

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

String _when(DateTime d) {
  final n = DateTime.now();
  final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return d.year == n.year && d.month == n.month && d.day == n.day ? '${tr('heute')} $time' : '${d.day}.${d.month}.${d.year == n.year ? '' : d.year} $time';
}

DateTime _runAt(Map<String, dynamic> r) => DateTime.tryParse('${r['finished'] ?? r['started']}') ?? DateTime(2000);

class TeamResultsPage extends StatefulWidget {
  const TeamResultsPage({super.key});

  @override
  State<TeamResultsPage> createState() => _TeamResultsPageState();
}

class _TeamResultsPageState extends State<TeamResultsPage> {
  String _q = '';
  String? _team, _picked;
  bool _best = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Agent-Team')), actions: [
        TextButton.icon(onPressed: () => createAgentTeam(context), icon: const Icon(Icons.group_add_outlined, size: 19), label: Text(tr('Neues Team'))),
        const SizedBox(width: 8),
      ]),
      body: ListenableBuilder(
        listenable: Listenable.merge([app.teams, app.teamBoard, app.teamBusy]),
        builder: (context, _) {
          final teams = app.teams.teams;
          final live = app.teamBoard.run;
          final running = live != null && live.phase != TeamPhase.done ? live : null;
          var topics = teamTopics(teams);
          final any = topics.isNotEmpty;
          if (_team != null) topics = [for (final x in topics) if (x.team.id == _team) x];
          final q = _q.trim().toLowerCase();
          if (q.isNotEmpty) topics = [for (final x in topics) if (x.task.toLowerCase().contains(q) || x.team.name.toLowerCase().contains(q) || '${x.latest['result']}'.toLowerCase().contains(q)) x];
          if (_best) topics.sort((a, b) => (b.score ?? -1).compareTo(a.score ?? -1));
          return LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 1000;
            final picked = topics.where((x) => x.rootId == _picked).firstOrNull ?? topics.firstOrNull;
            final list = ListView(padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 8, wide ? 12 : 16, 96), children: [
              // ---- Teams
              if (teams.isEmpty)
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Noch kein Team'), style: t.titleSmall),
                    const SizedBox(height: 4),
                    Text(tr('Ein Team besteht aus mehreren Agents. Es sieht erst nach, was es schon gibt, arbeitet den Auftrag aus und lässt ihn unabhängig prüfen.'), style: t.bodyMedium),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => createAgentTeam(context), child: Text(tr('Team anlegen'))),
                  ]),
                )
              else ...[
                SizedBox(
                  height: 56,
                  child: HScroll(
                    children: [
                      for (final x in teams)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: Icon(Icons.groups_outlined, size: 18, color: c.mint),
                            label: Text(x.name),
                            tooltip: tr('Team öffnen und beauftragen'),
                            onPressed: () => openAgentTeam(context, x.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              // ---- Läuft gerade
              if (running != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Panel(
                    onTap: () => openAgentTeam(context, running.teamId),
                    child: Row(children: [
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(app.statusMessage ?? tr('Team arbeitet …'), style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(running.task, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                        ]),
                      ),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
                ),
              // ---- Ergebnisse
              if (any) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
                  child: Row(children: [
                    Expanded(child: Text('${tr('Ergebnisse')} · ${topics.length}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                    TextButton.icon(
                      onPressed: () => setState(() => _best = !_best),
                      icon: const Icon(Icons.swap_vert, size: 18),
                      label: Text(_best ? tr('Beste zuerst') : tr('Neueste zuerst')),
                    ),
                  ]),
                ),
                TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: tr('Ergebnisse durchsuchen')),
                ),
                if (teams.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      ChoiceChip(label: Text(tr('Alle')), selected: _team == null, onSelected: (_) => setState(() => _team = null)),
                      for (final x in teams)
                        if (x.history.isNotEmpty) ChoiceChip(label: Text(x.name), selected: _team == x.id, onSelected: (_) => setState(() => _team = x.id)),
                    ]),
                  ),
                const SizedBox(height: 12),
                for (final x in topics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TopicRow(
                      topic: x,
                      selected: wide && x.rootId == picked?.rootId,
                      onTap: () => wide ? setState(() => _picked = x.rootId) : openTeamTopic(context, teamId: x.team.id, rootId: x.rootId),
                    ),
                  ),
                if (topics.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(tr('Nichts gefunden.'), style: t.bodyMedium)),
              ] else if (teams.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
                  child: Text(tr('Noch keine Ergebnisse. Öffne ein Team und gib ihm einen Auftrag.'), style: t.bodyMedium),
                ),
            ]);
            if (!wide || picked == null) return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: list));
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: (box.maxWidth * 0.36).clamp(360, 520), child: list),
              Expanded(child: TeamTopicView(key: ValueKey(picked.rootId), teamId: picked.team.id, rootId: picked.rootId)),
            ]);
          });
        },
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.topic, required this.selected, required this.onTap});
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
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      color: selected ? c.mint.withValues(alpha: 0.18) : null,
      onTap: onTap,
      child: Row(children: [
        ScoreRing(now),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(topic.task, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 3),
            Text(
              [
                topic.team.name,
                _when(topic.at),
                if (n > 1) '$n ${tr('Versionen')}',
                if (change != null && change != 0) '${change > 0 ? '+' : ''}$change ${tr('Punkte')}',
                if (end != TeamEnd.ok) end == TeamEnd.stopped ? tr('gestoppt') : tr('abgebrochen'),
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.bodySmall,
            ),
          ]),
        ),
      ]),
    );
  }
}

class TeamTopicPage extends StatelessWidget {
  const TeamTopicPage({super.key, required this.teamId, required this.rootId, this.runId, this.compare = false});
  final String teamId, rootId;
  final String? runId;
  final bool compare;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: JAppBar(title: Text(app.teams.byId(teamId)?.name ?? tr('Ergebnis'))),
      body: TeamTopicView(teamId: teamId, rootId: rootId, runId: runId, compare: compare),
    );
  }
}

/// Ergebnis mit Versionen, Punkten, Prüfung und Vergleich.
class TeamTopicView extends StatefulWidget {
  const TeamTopicView({super.key, required this.teamId, required this.rootId, this.runId, this.compare = false});
  final String teamId, rootId;
  final String? runId;
  final bool compare;

  @override
  State<TeamTopicView> createState() => _TeamTopicViewState();
}

class _TeamTopicViewState extends State<TeamTopicView> {
  late String? _runId = widget.runId;
  late bool _compare = widget.compare;
  String? _otherId;
  bool _marksOpen = false;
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
      listenable: Listenable.merge([app.teams, app.teamBusy]),
      builder: (context, _) {
        final team = app.teams.byId(widget.teamId);
        final runs = team?.versionsOf(widget.rootId) ?? const <Map<String, dynamic>>[];
        if (team == null || runs.isEmpty) return Center(child: Text(tr('Diesen Auftrag gibt es nicht mehr.')));
        final run = runs.where((r) => r['id'] == _runId).firstOrNull ?? runs.last;
        final others = [for (final r in runs) if (r['id'] != run['id']) r];
        final other = others.where((r) => r['id'] == _otherId).firstOrNull ?? others.where((r) => _runAt(r).isBefore(_runAt(run))).lastOrNull ?? others.firstOrNull;
        final t = Theme.of(context).textTheme;
        final c = AppColors.of(context);
        final checks = checksOf(run);
        final check = checks.lastOrNull;
        final busy = app.teamBusy.value;
        final free = busy == null && !app.running;
        final comparing = _compare && other != null;
        final reports = (run['seats'] as List? ?? const []).any((s) => (s as Map)['s'] == 'fertig');
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 110), children: [
              Text(TeamTopic(team, widget.rootId, runs).task, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.3)),
              const SizedBox(height: 14),
              // ---- Versionen auf der Zeitachse
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in runs)
                  _VersionPill(run: r, selected: r['id'] == run['id'], onTap: () => setState(() => _runId = '${r['id']}')),
              ]),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: free ? () => _run(() => app.recheckTeamRun(team, '${run['id']}')) : null,
                  icon: const Icon(Icons.fact_check_outlined, size: 19),
                  label: Text(check == null ? tr('Prüfen') : tr('Nochmal prüfen')),
                ),
                OutlinedButton.icon(
                  onPressed: app.running ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AgentTeamPage(teamId: team.id, viewId: '${run['id']}', againId: '${run['id']}'))),
                  icon: const Icon(Icons.replay, size: 19),
                  label: Text(tr('Neue Version')),
                ),
                if (other != null)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _compare = !_compare),
                    icon: Icon(_compare ? Icons.article_outlined : Icons.compare_arrows, size: 19),
                    label: Text(_compare ? tr('Ergebnis zeigen') : tr('Vergleichen')),
                  ),
                if (reports)
                  TextButton.icon(
                    onPressed: () => openTeamReport(context, teamId: team.id, runId: '${run['id']}'),
                    icon: const Icon(Icons.groups_outlined, size: 19),
                    label: Text(tr('Zwischenberichte')),
                  ),
                if (app.conversations.any((x) => x.id == run['chat']))
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      app.openConversationById('${run['chat']}');
                    },
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: Text(tr('Im Chat öffnen')),
                  ),
              ]),
              if (busy != null && runs.any((r) => r['id'] == busy.$1))
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(children: [
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(busy.$2 == 'check' ? tr('Der Prüfer sucht selbst nach und bewertet neu …') : tr('Die Versionen werden verglichen …'))),
                    TextButton(onPressed: app.stop, child: Text(tr('Stopp'))),
                  ]),
                ),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: c.red))),
              const SizedBox(height: 16),
              if (comparing)
                ..._comparison(context, app, team, runs, _runAt(other).isBefore(_runAt(run)) ? other : run, _runAt(other).isBefore(_runAt(run)) ? run : other, others, free)
              else ...[
                _checkCard(context, checks),
                const SizedBox(height: 12),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(TeamEnd.of(run['end']) == TeamEnd.ok ? '${tr('Ergebnis')} v${run['v'] ?? 1}' : '${tr('Bericht')} v${run['v'] ?? 1}', style: t.titleSmall),
                    const SizedBox(height: 10),
                    MarkdownLite(app.teamResultText(run)),
                    if ((run['sources'] as List? ?? const []).isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(tr('Vor der Arbeit nachgelesen'), style: t.titleSmall),
                      const SizedBox(height: 4),
                      MarkdownLite([for (final s in run['sources'] as List) if (s is List && s.length > 1) '- [${'${s[0]}'.replaceAll(RegExp(r'[\[\]]'), '')}](${s[1]})'].join('\n')),
                    ],
                  ]),
                ),
              ],
            ]),
          ),
        );
      },
    );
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
                  _when(k.at),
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
            Column(children: [ScoreRing(ka?.score, size: 62), const SizedBox(height: 6), Text(na, style: const TextStyle(fontWeight: FontWeight.w700)), Text(_when(_runAt(a)), style: t.bodySmall)]),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: Icon(Icons.arrow_forward, color: c.muted)),
            Column(children: [ScoreRing(kb?.score, size: 62), const SizedBox(height: 6), Text(nb, style: const TextStyle(fontWeight: FontWeight.w700)), Text(_when(_runAt(b)), style: t.bodySmall)]),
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
            Text(_when(_runAt(run)), style: const TextStyle(fontSize: 13)),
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
