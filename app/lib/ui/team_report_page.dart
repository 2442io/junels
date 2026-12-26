// Zwischenberichte eines Team-Auftrags: oben alle Mitglieder mit Stand, darunter der Bericht des gewählten.
// Läuft das Team noch, erscheinen neue Berichte von selbst.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_scope.dart';
import '../state/team_reports.dart';
import 'agent_team_page.dart' show teamColor, teamSeatLabel;
import 'markdown_lite.dart';
import 'quick_nav.dart';
import 'theme.dart';

Future<void> openTeamReport(BuildContext context, {required String teamId, required String runId, int? seat}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamReportPage(teamId: teamId, runId: runId, seat: seat)));

class TeamReportPage extends StatelessWidget {
  const TeamReportPage({super.key, required this.teamId, required this.runId, this.seat});
  final String teamId, runId;
  final int? seat;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.teams, app.teamBoard]),
      builder: (context, _) {
        final live = app.teamBoard.run;
        final TeamRun? run;
        if (live != null && live.id == runId) {
          run = live;
        } else {
          run = TeamRun.fromJson(teamId, app.teams.byId(teamId)?.history.where((h) => h['id'] == runId).firstOrNull);
          final chat = run == null ? null : app.conversations.where((x) => x.id == run!.chatId).firstOrNull;
          if (run != null && chat != null) fillTeamReports(run, chat.entries);
        }
        return Scaffold(
          appBar: JAppBar(title: Text(tr('Zwischenberichte'))),
          body: run == null ? Center(child: Text(tr('Diesen Auftrag gibt es nicht mehr.'))) : TeamReportView(run: run, initial: seat),
        );
      },
    );
  }
}

class TeamReportView extends StatefulWidget {
  const TeamReportView({super.key, required this.run, this.initial});
  final TeamRun run;

  /// Platz des Mitglieds, das zuerst zu sehen ist (null = der erste fertige Bericht)
  final int? initial;

  @override
  State<TeamReportView> createState() => _TeamReportViewState();
}

class _TeamReportViewState extends State<TeamReportView> {
  late int? _at = widget.initial;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(int i) {
    setState(() => _at = i);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final run = widget.run;
    final seats = run.seats;
    if (seats.isEmpty) return Center(child: Text(tr('Zu diesem Auftrag gibt es keine Zwischenberichte.')));
    final ready = [for (var i = 0; i < seats.length; i++) if (seats[i].hasReport) i];
    final at = (_at ?? ready.firstOrNull ?? 0).clamp(0, seats.length - 1);
    final s = seats[at];
    final (label, tone) = teamSeatLabel(s.state, c);
    final next = ready.where((i) => i > at).firstOrNull;
    final prev = ready.where((i) => i < at).lastOrNull;
    final running = run.phase != TeamPhase.done;
    final empty = switch (s.state) {
      'arbeitet' => tr('Arbeitet gerade – der Bericht erscheint hier, sobald er fertig ist.'),
      'wartet' => tr('Noch nicht an der Reihe – der Bericht erscheint hier, sobald er fertig ist.'),
      'frei' => tr('Hatte bei diesem Auftrag keinen Teilauftrag.'),
      'fehler' => s.note.isEmpty ? tr('Hat keinen Beitrag geliefert.') : '${tr('Hat keinen Beitrag geliefert.')} ${tr('Grund')}: ${s.note}',
      _ => tr('Für diesen älteren Auftrag ist der Zwischenbericht nicht mehr vorhanden.'),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 10, 16, 96), children: [
          Text(run.task, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('${ready.length} ${tr('von')} ${seats.where((x) => x.state != 'frei').length} ${tr('Berichten liegen vor')}${running ? ' · ${tr('das Team arbeitet noch')}' : ''}',
              style: t.bodySmall?.copyWith(color: c.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var i = 0; i < seats.length; i++)
              ChoiceChip(
                avatar: seats[i].hasReport
                    ? Icon(Icons.check_circle, size: 16, color: teamColor(context, i))
                    : Icon(seats[i].state == 'arbeitet' ? Icons.more_horiz : (seats[i].state == 'fehler' ? Icons.error_outline : Icons.circle_outlined),
                        size: 16, color: teamSeatLabel(seats[i].state, c).$2),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                label: Text('${i + 1} ${seats[i].name}', style: TextStyle(fontSize: 12.5, color: seats[i].hasReport ? null : c.muted)),
                selected: i == at,
                onSelected: (_) => _show(i),
              ),
          ]),
          const SizedBox(height: 12),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: teamColor(context, at), shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Text(s.name, style: t.titleSmall)),
                if (label.isNotEmpty) Text(label, style: t.labelSmall?.copyWith(color: tone, fontWeight: FontWeight.w600)),
                if (s.hasReport)
                  IconButton(
                    tooltip: tr('Kopieren'),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    onPressed: () => Clipboard.setData(ClipboardData(text: s.result)),
                  ),
              ]),
              if (s.task.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(8)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Teilauftrag'), style: t.labelSmall?.copyWith(color: c.muted, fontSize: 10.5)),
                    const SizedBox(height: 2),
                    Text(s.task, style: t.bodySmall),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              if (s.hasReport) ...[
                MarkdownLite(s.result),
                if (s.result.endsWith('…'))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(tr('Gekürzt gespeichert – vollständig steht der Bericht im Chat dieses Auftrags.'), style: t.bodySmall?.copyWith(color: c.muted)),
                  ),
                const SizedBox(height: 10),
                Text(tr('Zwischenstand eines Mitglieds – von der Leitung noch nicht zusammengefügt und nicht geprüft.'), style: t.bodySmall?.copyWith(color: c.muted)),
              ] else
                Text(empty, style: t.bodyMedium?.copyWith(color: c.muted)),
            ]),
          ),
          if (prev != null || next != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              if (prev != null)
                Flexible(
                  child: TextButton.icon(
                      onPressed: () => _show(prev), icon: const Icon(Icons.chevron_left, size: 18), label: Text(seats[prev].name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ),
              const Spacer(),
              if (next != null)
                Flexible(
                  child: TextButton.icon(
                      onPressed: () => _show(next),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right, size: 18),
                      label: Text(seats[next].name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
