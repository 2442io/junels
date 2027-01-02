// Team-Ansicht direkt im Chat: Wer wurde wofür gerufen (Agent oder Skill), womit gearbeitet wurde, was der Prüfer sagt,
// und der Verlauf des Teams. Umschalten zwischen „Antwort“ und „Team“ an jeder Team-Antwort – auch während es läuft.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/team_reports.dart';
import 'agent_team_page.dart' show openAgentTeam;
import 'team_report_page.dart';
import 'team_results_page.dart' show openTeamTopic, seatsOfRun;
import 'team_wheel.dart';
import '../state/team_check.dart' show scoreOf;
import 'theme.dart';

/// Gewählte Ansicht je Antwort: true = Team, false = Antwort; ohne Wahl: Team, solange es läuft
final _teamTab = Expando<bool>();
final teamTabTick = ValueNotifier<int>(0);

bool showsTeam(ChatEntry e, {required bool live}) => _teamTab[e] ?? (live && e.text.isEmpty);

void showTeam(ChatEntry e, bool on) {
  _teamTab[e] = on;
  teamTabTick.value++;
}

/// Lauf zu einer Team-Antwort: der laufende, der aus dem Verlauf des Teams oder der an der Antwort gespeicherte.
({AgentTeam? team, TeamRun run})? teamRunOf(AppController app, Conversation? conv, ChatEntry e) {
  final name = e.skill ?? '';
  final t = e.team;
  if (t == null && !name.startsWith('Team ')) return null;
  final id = '${t?['id'] ?? ''}', runId = '${t?['run'] ?? ''}';
  final team = id.isNotEmpty ? app.teams.byId(id) : app.teams.teams.where((x) => 'Team ${x.name}' == name).firstOrNull;
  final live = app.teamBoard.run;
  if (live != null && runId.isNotEmpty && live.id == runId) return (team: team, run: live);
  Map<String, dynamic>? j;
  if (runId.isNotEmpty) {
    j = team?.history.where((h) => h['id'] == runId).firstOrNull ?? (t?['data'] as Map?)?.cast<String, dynamic>();
  } else if (team != null) {
    // Antworten aus älteren Versionen: Lauf aus demselben Chat, der zur selben Zeit begann
    int apart(Map<String, dynamic> h) => (DateTime.tryParse('${h['started']}') ?? DateTime(2000)).difference(e.time).inSeconds.abs();
    final same = [for (final h in team.history) if (h['chat'] == conv?.id && apart(h) < 120) h]..sort((a, b) => apart(a).compareTo(apart(b)));
    j = same.firstOrNull;
  }
  final run = TeamRun.fromJson(id.isNotEmpty ? id : (team?.id ?? ''), j);
  if (run == null) return null;
  fillTeamReports(run, [e]);
  return (team: team, run: run);
}

/// Umschalter „Antwort | Team“ mit einer Zeile, was passiert ist.
class TeamTabs extends StatelessWidget {
  const TeamTabs({super.key, required this.entry, required this.run, required this.live});
  final ChatEntry entry;
  final TeamRun run;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final team = showsTeam(entry, live: live);
    Widget tab(bool isTeam, IconData icon, String label) {
      final on = team == isTeam;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          key: ValueKey(isTeam ? 'tab-team' : 'tab-antwort'),
          borderRadius: BorderRadius.circular(9),
          onTap: () {
            showTeam(entry, isTeam);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: on ? c.violetSoft : null, borderRadius: BorderRadius.circular(9), border: Border.all(color: on ? c.violet : Colors.transparent)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: on ? c.violet : c.muted),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? c.violet : c.muted)),
            ]),
          ),
        ),
      );
    }

    final used = run.seats.where((s) => s.task.isNotEmpty).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            tab(false, Icons.notes, tr('Antwort')),
            tab(true, Icons.groups_outlined, tr('Team')),
          ]),
        ),
        Text(
          [
            tr(run.way.label),
            if (run.seats.isNotEmpty) '$used ${tr('von')} ${run.seats.length} ${tr('Rollen')}',
            if (run.finished != null) formatDuration(run.finished!.difference(run.started).inMilliseconds),
          ].join(' · '),
          style: TextStyle(fontSize: 12.5, color: c.muted),
        ),
      ]),
    );
  }
}

class TeamRunView extends StatefulWidget {
  const TeamRunView({super.key, required this.run, this.team, this.app});

  /// für Namen und Gesichter der Mitglieder; ohne steht nur die Rolle da
  final AppController? app;
  final TeamRun run;
  final AgentTeam? team;

  @override
  State<TeamRunView> createState() => _TeamRunViewState();
}

class _TeamRunViewState extends State<TeamRunView> {
  bool _history = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final run = widget.run, team = widget.team;
    final onDemand = run.way != TeamWay.agents;
    // in der Reihenfolge, in der gearbeitet wurde
    final used = [for (var i = 0; i < run.seats.length; i++) if (run.seats[i].task.isNotEmpty) i]
      ..sort((a, b) => (run.seats[a].order == 0 ? 99 : run.seats[a].order).compareTo(run.seats[b].order == 0 ? 99 : run.seats[b].order));
    final free = [for (final s in run.seats) if (s.task.isEmpty) s.name];
    final planning = run.phase == TeamPhase.plan || run.phase == TeamPhase.look;
    Widget head(String s) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(s.toUpperCase(), style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: c.muted)),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---------------------------------------------------- Entscheidung
        head(tr('Entscheidung der Leitung')),
        Text(
          planning
              ? tr('Die Leitung liest den Auftrag und entscheidet, wer gebraucht wird …')
              : run.why.isNotEmpty
                  ? run.why
                  : used.isEmpty
                      ? tr('Keine Rolle nötig – die Leitung hat es allein erledigt.')
                      : onDemand
                          ? tr('Die Leitung hat diese Rollen für den Auftrag ausgewählt.')
                          : tr('In dieser Arbeitsweise arbeitet jedes Mitglied mit – die Leitung hat die Teilaufträge verteilt.'),
          style: t.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          [
            '${tr('Leitung')}: ${run.lead.isEmpty ? 'Belvin' : run.lead}',
            if (run.place.isNotEmpty) '${tr('gerechnet')}: ${run.place}',
          ].join(' · '),
          style: t.bodySmall?.copyWith(color: c.muted),
        ),
        // ---------------------------------------------------- Wer hat was gemacht
        if (used.isNotEmpty) head(tr('Wer hat was gemacht')),
        for (final i in used) _seat(context, i),
        if (!planning && free.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${tr('Nicht gebraucht')}: ${free.join(', ')}', style: t.bodySmall?.copyWith(color: c.muted)),
          ),
        // ---------------------------------------------------- Prüfer
        if (run.understood.isNotEmpty || run.issues.isNotEmpty) ...[
          head(tr('Unabhängiger Prüfer')),
          if (run.understood.isNotEmpty) Text('${tr('So verstanden')}: ${run.understood}', style: t.bodySmall),
          if (run.issues.isEmpty)
            Text(tr('Keine Mängel gefunden.'), style: t.bodySmall?.copyWith(color: c.mint))
          else ...[
            for (final i in run.issues) Text('• $i', style: t.bodySmall),
            Text(run.fixed ? tr('Danach nachgebessert.') : tr('Nicht nachgebessert.'), style: t.bodySmall?.copyWith(color: run.fixed ? c.mint : c.amber)),
          ],
        ],
        if (run.end != TeamEnd.ok && run.reason.isNotEmpty) ...[
          head(run.end == TeamEnd.stopped ? tr('Gestoppt') : tr('Abgebrochen')),
          Text(run.reason, style: t.bodySmall?.copyWith(color: c.amber)),
        ],
        // ---------------------------------------------------- Verlauf
        const SizedBox(height: 10),
        if (team != null)
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (run.phase == TeamPhase.done && team.history.any((h) => h['id'] == run.id))
              FilledButton.icon(
                onPressed: () => openTeamTopic(context, teamId: team.id, rootId: run.rootId.isEmpty ? run.id : run.rootId, runId: run.id),
                icon: const Icon(Icons.fact_check_outlined, size: 17),
                label: Text([
                  tr('Prüfung & Versionen'),
                  if (scoreOf(team.history.firstWhere((h) => h['id'] == run.id)) case final p?) '$p/100',
                ].join(' · ')),
              ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _history = !_history),
              icon: Icon(_history ? Icons.expand_less : Icons.history, size: 17),
              label: Text('${tr('Team-Verlauf')} (${team.history.length})'),
            ),
            OutlinedButton.icon(
              onPressed: () => run.phase == TeamPhase.done ? openAgentTeam(context, team.id) : openTeamTopic(context, teamId: team.id, rootId: run.rootId.isEmpty ? run.id : run.rootId, runId: run.id),
              icon: const Icon(Icons.hub_outlined, size: 17),
              label: Text(tr('Team öffnen')),
            ),
          ])
        else
          Text(tr('Dieses Team gibt es nicht mehr.'), style: t.bodySmall?.copyWith(color: c.muted)),
        if (_history && team != null)
          if (team.history.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Noch keine abgeschlossenen Aufträge.'), style: t.bodySmall))
          else
            for (final h in team.history) _past(context, team, h),
      ]),
    );
  }

  Widget _seat(BuildContext context, int i) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final run = widget.run, s = run.seats[i];
    final (label, tone) = teamSeatLabel(s.state, c);
    final app = widget.app;
    final who = app == null ? WheelSeat(name: s.name, role: s.name, skill: s.skill, state: s.state) : seatsOfRun(app, run)[i];
    final color = wheelColor(who, c);
    final open = s.hasReport || s.state == 'fehler' ? () => openTeamReport(context, teamId: run.teamId, runId: run.id, seat: i) : null;
    Widget chip(IconData icon, String text, {bool strong = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: strong ? c.violetSoft : c.raised, borderRadius: BorderRadius.circular(7)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 12.5, color: strong ? c.violet : c.muted),
            const SizedBox(width: 4),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: strong ? c.violet : c.muted))),
          ]),
        );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: open,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: s.state == 'arbeitet' ? color : c.border)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AgentFigure(face: who.face, skill: who.skill, state: s.state, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(who.skill || who.name == s.name ? s.name : '${who.name}, ${s.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone)),
              ]),
              Text(s.task, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 5, runSpacing: 5, children: [
                chip(s.skill ? Icons.extension_outlined : Icons.smart_toy_outlined, s.skill ? tr('Skill der Leitung') : tr('Eigener Agent'), strong: true),
                for (final u in s.used) chip(Icons.description_outlined, '${tr('Anleitung')}: ${tr(u)}'),
                for (final e in s.tools.entries) chip(Icons.build_outlined, '${tr(e.key)}${e.value > 1 ? ' ${e.value}×' : ''}'),
                if (s.ms > 0) chip(Icons.timer_outlined, formatDuration(s.ms)),
              ]),
            ]),
          ),
          if (open != null) Icon(Icons.chevron_right, size: 18, color: c.muted),
        ]),
      ),
    );
  }

  Widget _past(BuildContext context, AgentTeam team, Map<String, dynamic> h) {
    final c = AppColors.of(context);
    final at = DateTime.tryParse('${h['finished']}');
    final seats = [for (final s in (h['seats'] as List? ?? const [])) if ('${(s as Map)['t'] ?? ''}'.isNotEmpty) '${s['n']}${s['k'] == true ? ' (${tr('Skill')})' : ''}'];
    final end = TeamEnd.of(h['end']);
    final here = h['id'] == widget.run.id;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => openTeamTopic(context, teamId: team.id, rootId: '${h['root'] ?? h['id']}', runId: '${h['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Icon(end == TeamEnd.ok ? Icons.check_circle_outline : Icons.error_outline, size: 16, color: end == TeamEnd.ok ? c.mint : c.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${h['task'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: here ? FontWeight.w700 : FontWeight.w500)),
              Text(
                [
                  if (at != null) '${at.day}.${at.month}. ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                  tr(TeamWay.of(h['way']).label),
                  if (seats.isNotEmpty) seats.join(', '),
                  if (here) tr('diese Antwort'),
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: c.muted),
              ),
            ]),
          ),
          Icon(Icons.chevron_right, size: 16, color: c.muted),
        ]),
      ),
    );
  }
}
