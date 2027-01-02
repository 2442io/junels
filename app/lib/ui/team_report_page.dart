// Zwischenbericht eines Mitglieds: Teilauftrag, Bericht und der Weg zum nächsten. Läuft das Team noch, erscheinen neue
// Berichte von selbst.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_scope.dart';
import 'markdown_lite.dart';
import 'team_results_page.dart' show openTeamTopic;
import 'team_wheel.dart';
import 'theme.dart';

/// Bericht im Ergebnis des Auftrags öffnen.
Future<void> openTeamReport(BuildContext context, {required String teamId, required String runId, int? seat}) {
  final app = AppScope.read(context);
  final live = app.teamBoard.run;
  final root = live != null && live.id == runId
      ? (live.rootId.isEmpty ? live.id : live.rootId)
      : '${app.teams.byId(teamId)?.history.where((h) => h['id'] == runId).firstOrNull?['root'] ?? runId}';
  return openTeamTopic(context, teamId: teamId, rootId: root, runId: runId, tab: 1, seat: seat);
}

class TeamReportCard extends StatelessWidget {
  const TeamReportCard({super.key, required this.run, required this.seats, required this.at, required this.onShow});
  final TeamRun run;

  /// dieselben Plätze wie im Rad
  final List<WheelSeat> seats;
  final int at;
  final ValueChanged<int> onShow;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    if (run.seats.isEmpty) return Text(tr('Zu diesem Auftrag gibt es keine Zwischenberichte.'), style: t.bodyMedium);
    final s = run.seats[at], who = seats[at];
    final ready = [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].hasReport) i];
    final next = ready.where((i) => i > at).firstOrNull, prev = ready.where((i) => i < at).lastOrNull;
    final (label, tone) = teamSeatLabel(s.state, c);
    final empty = switch (s.state) {
      'arbeitet' => tr('Arbeitet gerade – der Bericht erscheint hier, sobald er fertig ist.'),
      'wartet' => tr('Noch nicht an der Reihe – der Bericht erscheint hier, sobald er fertig ist.'),
      'frei' => tr('Hatte bei diesem Auftrag keinen Teilauftrag.'),
      'fehler' => s.note.isEmpty ? tr('Hat keinen Beitrag geliefert.') : '${tr('Hat keinen Beitrag geliefert.')} ${tr('Grund')}: ${s.note}',
      _ => tr('Für diesen älteren Auftrag ist der Zwischenbericht nicht mehr vorhanden.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        AgentFigure(face: who.face, skill: who.skill, state: s.state == 'frei' ? '' : s.state, size: 60, playful: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(who.name, style: const TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w600)),
            Text([if (who.role.isNotEmpty && who.role != who.name) who.role, if (label.isNotEmpty) label].join(', '), style: t.bodyMedium?.copyWith(color: s.state == 'fehler' ? tone : null)),
          ]),
        ),
        if (s.hasReport)
          IconButton(tooltip: tr('Kopieren'), icon: const Icon(Icons.copy_outlined, size: 20), onPressed: () => Clipboard.setData(ClipboardData(text: s.result))),
      ]),
      if (s.task.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(tr('Teilauftrag'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(s.task, style: t.bodyMedium),
      ],
      const SizedBox(height: 14),
      if (s.hasReport) ...[
        Panel(child: MarkdownLite(s.result)),
        const SizedBox(height: 8),
        Text(
            s.result.endsWith('…')
                ? tr('Gekürzt gespeichert – vollständig steht der Bericht im Chat dieses Auftrags.')
                : tr('Beitrag dieses Mitglieds, so wie er vor dem Zusammenfügen und Prüfen vorlag.'),
            style: t.bodySmall),
      ] else
        Text(empty, style: t.bodyMedium),
      if (prev != null || next != null) ...[
        const SizedBox(height: 10),
        Row(children: [
          if (prev != null)
            Flexible(child: TextButton.icon(onPressed: () => onShow(prev), icon: const Icon(Icons.chevron_left, size: 20), label: Text(seats[prev].name, maxLines: 1, overflow: TextOverflow.ellipsis))),
          const Spacer(),
          if (next != null)
            Flexible(
                child: TextButton.icon(
                    onPressed: () => onShow(next), iconAlignment: IconAlignment.end, icon: const Icon(Icons.chevron_right, size: 20), label: Text(seats[next].name, maxLines: 1, overflow: TextOverflow.ellipsis))),
        ]),
      ],
    ]);
  }
}
