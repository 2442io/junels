// Zwischenberichte: was jedes Team-Mitglied zu einem Auftrag geliefert hat – während des Laufs und im Verlauf.

import '../data/models.dart';
import 'agent_teams.dart';

/// Teil des gespeicherten Texts, mit dem verglichen werden kann (gekürzte Texte enden mit „…“).
String _stem(String s) => (s.endsWith('…') ? s.substring(0, s.length - 1) : s).trim();

/// Fehlende oder gekürzte Zwischenberichte aus dem Chat des Auftrags ergänzen: Dort steht jeder Beitrag vollständig im
/// Schritt-Protokoll – auch von Läufen, die vor dieser Funktion entstanden sind.
/// Passen mehrere Antworten und ist nicht klar, welche zu diesem Lauf gehört, bleibt es dabei: lieber keiner als der falsche.
void fillTeamReports(TeamRun run, Iterable<ChatEntry> entries) {
  final open = [for (final s in run.seats) if (s.state == 'fertig' && s.task.isNotEmpty && (s.result.isEmpty || s.result.endsWith('…'))) s];
  if (open.isEmpty) return;
  StepLog? stepOf(ChatEntry e, TeamSeat s) => e.steps
      .where((x) => !x.isError && x.thought.startsWith('${s.name}: ${_stem(s.task)}') && (x.observation ?? '').trim().isNotEmpty)
      .firstOrNull;
  var hits = [for (final e in entries) if (open.every((s) => stepOf(e, s) != null)) e];
  if (hits.length > 1) {
    final want = _stem(run.result);
    final head = want.length > 200 ? want.substring(0, 200) : want;
    hits = [for (final e in hits) if (head.isNotEmpty && e.text.trim().startsWith(head)) e];
  }
  if (hits.length != 1) return;
  for (final s in open) {
    s.result = stepOf(hits.single, s)!.observation!.trim();
  }
}

/// Aufträge, die im Chat stehen, im Verlauf ihres Teams aber fehlen (ein Abgleich hatte den Stand des Teams ersetzt).
List<Map<String, dynamic>> lostRuns(AgentTeam team, Iterable<Conversation> chats) => [
      for (final c in chats)
        for (final e in c.entries)
          if (e.team?['id'] == team.id && e.text.trim().isNotEmpty)
            if (e.team?['data'] case final Map data when data['id'] != null && data['finished'] != null)
              if (!team.history.any((h) => h['id'] == data['id'])) {...data.cast<String, dynamic>(), 'result': TeamRun.cut(e.text, 16000)},
    ];
