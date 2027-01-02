// Zwischenberichte: was jedes Team-Mitglied zu einem Auftrag geliefert hat – während des Laufs und im Verlauf.

import '../data/models.dart';
import '../l10n.dart' show isEnglish;
import 'agent_teams.dart';
import 'standup.dart';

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

/// Letztes Standup des Teams (neuestes zuerst im Verlauf)
Standup? lastStandup(AgentTeam team) {
  for (final h in team.history) {
    if (h['standup'] is Map) return Standup.fromJson(h['standup']);
  }
  return null;
}

/// Was seit dem letzten Standup wirklich geschah, aus Sicht eines Mitglieds: Aufträge, sein Beitrag, Beschlüsse, Offenes.
String standupBefore(AgentTeam team, String profileId, {String Function(String id)? nameOf, int max = 3200}) {
  final out = <String>[];
  Standup? last;
  for (final h in team.history.take(12)) {
    if (h['standup'] is Map) {
      last = Standup.fromJson(h['standup']);
      break;
    }
  }
  final since = [for (final h in team.history.takeWhile((h) => h['standup'] is! Map)) h];
  // noch nichts Neues seit dem letzten Mal: den letzten Auftrag trotzdem nennen, damit alle wissen, wo sie stehen
  final older = since.isEmpty ? [for (final h in team.history) if (h['standup'] is! Map) h].take(1).toList() : const <Map<String, dynamic>>[];
  String when(Map h) {
    final d = DateTime.tryParse('${h['finished'] ?? h['started']}');
    return d == null ? '' : ' (${d.day}.${d.month}. ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')})';
  }

  for (final (h, old) in [for (final h in since.take(4)) (h, false), for (final h in older) (h, true)]) {
    final own = [for (final s in (h['seats'] as List? ?? const [])) if (s is Map && s['p'] == profileId && '${s['r'] ?? ''}'.trim().isNotEmpty) '${s['r']}'].firstOrNull;
    out.add([
      '- ${old ? (isEnglish ? 'Nothing since the last standup. Last order' : 'Seit dem letzten Standup nichts Neues. Letzter Auftrag') : (isEnglish ? 'Order' : 'Auftrag')}${when(h)}: ${TeamRun.cut('${h['task']}'.replaceAll(RegExp(r'\s+'), ' '), 260)}',
      if (TeamEnd.of(h['end']) != TeamEnd.ok) '  ${isEnglish ? 'NOT finished' : 'NICHT fertig geworden'}: ${TeamRun.cut('${h['reason'] ?? ''}', 160)}' else '  ${isEnglish ? 'Result' : 'Ergebnis'}: ${shortSpoken('${h['result'] ?? ''}', max: 500)}',
      if (own != null) '  ${isEnglish ? 'Your part' : 'Dein Beitrag'}: ${shortSpoken(own, max: 500)}',
    ].join('\n'));
  }
  if (last != null) {
    for (final d in last.decided) {
      out.add('- ${isEnglish ? 'Decided by the user' : 'Vom Nutzer entschieden'}: ${d.$1} → ${d.$2}');
    }
    for (final o in last.orders) {
      final n = nameOf?.call(o.who) ?? '';
      out.add('- ${isEnglish ? 'Agreed last time' : 'Letztes Mal vereinbart'}${n.isEmpty ? '' : ' ($n${o.who == profileId ? (isEnglish ? ', you' : ', du') : ''})'}: ${o.text}${o.started ? '' : (isEnglish ? ' (not started)' : ' (nicht gestartet)')}');
    }
    for (final t in last.todos) {
      out.add('- ${isEnglish ? 'Waiting for the user' : 'Liegt beim Nutzer'}: ${t.text}');
    }
  }
  return TeamRun.cut(out.join('\n'), max);
}
