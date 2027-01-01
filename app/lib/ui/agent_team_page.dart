// Agent-Team: die Team-Karte (Knoten-Diagramm, Karten je Mitglied, Kennzahlen, Urteil des Prüfers, Protokoll),
// darunter Mitglieder verwalten (höchstens 8 Agent-Profile) und einen Auftrag starten.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/step_help.dart';
import '../state/agent_teams.dart';
import '../state/skills.dart' show Skill;
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/team_reports.dart';
import 'step_help_sheet.dart';
import 'markdown_lite.dart';
import 'profile_editor.dart';
import 'quick_nav.dart';
import 'agent_maker_sheet.dart';
import 'kind_mark.dart';
import 'team_report_page.dart';
import 'team_results_page.dart';
import '../state/team_check.dart' show scoreOf;
import 'theme.dart';

Future<void> openAgentTeam(BuildContext context, String teamId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AgentTeamPage(teamId: teamId)));

/// Neues Team anlegen (optional gleich mit einem Profil) und öffnen.
Future<void> createAgentTeam(BuildContext context, {String? withProfile}) async {
  final app = AppScope.read(context);
  final name = await _askName(context, tr('Neues Team'), '');
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final t = AgentTeam(id: newId(), name: name.trim());
  if (withProfile != null) t.add(withProfile);
  app.saveTeam(t);
  await openAgentTeam(context, t.id);
}

Future<String?> _askName(BuildContext context, String title, String initial) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(labelText: tr('Name des Teams'), hintText: tr('z. B. Finanzen')),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Speichern'))),
      ],
    ),
  );
}

class AgentTeamPage extends StatefulWidget {
  const AgentTeamPage({super.key, required this.teamId, this.viewId, this.againId});

  /// Lauf, der gleich als neue Version vorbereitet wird (Auftrag steht schon im Feld)
  final String? againId;

  /// Lauf aus dem Verlauf, der zuerst zu sehen ist (null = der letzte)
  final String? viewId;
  final String teamId;

  @override
  State<AgentTeamPage> createState() => _AgentTeamPageState();
}

class _AgentTeamPageState extends State<AgentTeamPage> {
  final _task = TextEditingController();
  /// Mitglieder aufgeklappt? (null = von selbst: nur solange das Team leer ist)
  bool? _membersOpen;

  /// Im Verlauf gewählter Lauf (null = der letzte)
  late String? _viewId = widget.viewId;

  /// Lauf, aus dem die nächste Beauftragung als neue Version entsteht
  late String? _basedOnId = widget.againId;
  bool _improving = false;
  String? _beforeImprove; // Auftrag vor „Mit KI verbessern“ – für Rückgängig
  String? _improveNote;

  /// Auftrag vom Modell schärfen lassen (Ergebnis, Angaben, worauf es ankommt) – nichts wird dazuerfunden.
  Future<void> _improve(AgentTeam team) async {
    final app = AppScope.read(context);
    final draft = _task.text;
    setState(() {
      _improving = true;
      _improveNote = null;
    });
    String? better;
    try {
      better = await app.improvePrompt(draft,
          request: AppController.improveTaskRequest(draft, team: team.name, members: [
            for (final m in team.members)
              if (app.profiles.any((p) => p.id == m.profileId)) (app.profiles.firstWhere((p) => p.id == m.profileId).name, m.duty),
          ]));
    } catch (e) {
      _improveNote = '$e';
    }
    if (!mounted) return;
    setState(() {
      _improving = false;
      if (better == null) {
        _improveNote ??= tr('Kein Modell erreichbar – lade ein Modell oder prüfe die Verbindung.');
      } else {
        _beforeImprove = draft;
        _task.text = better;
        _improveNote = tr('Verbessert – lies den Auftrag durch, bevor du auf „Los“ tippst.');
      }
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.againId != null) {
      final h = AppScope.read(context).teams.byId(widget.teamId)?.history.where((h) => h['id'] == widget.againId).firstOrNull;
      _task.text = '${h?['task'] ?? ''}';
    }
  }

  @override
  void dispose() {
    _task.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.teams, app.teamBoard]),
      builder: (context, _) {
        final team = app.teams.byId(widget.teamId);
        if (team == null) {
          return Scaffold(appBar: JAppBar(title: Text(tr('Team'))), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
        }
        final c = AppColors.of(context);
        final t = Theme.of(context).textTheme;
        // laufender Lauf auf diesem Gerät – sonst der letzte abgeschlossene (auch von einem anderen Gerät, über den Abgleich)
        final live = app.teamBoard.run?.teamId == team.id ? app.teamBoard.run : null;
        // sonst der im Verlauf gewählte Lauf, ohne Auswahl der letzte
        final picked = _viewId == null ? null : team.history.where((h) => h['id'] == _viewId).firstOrNull;
        final run = live != null && (live.phase != TeamPhase.done || team.history.isEmpty) ? live : (TeamRun.fromJson(team.id, picked ?? team.last) ?? live);
        // ältere Aufträge: Zwischenberichte aus dem Chat des Auftrags ergänzen
        if (run != null && !identical(run, live)) {
          final chat = app.conversations.where((x) => x.id == run.chatId).firstOrNull;
          if (chat != null) fillTeamReports(run, chat.entries);
        }
        void report([int? seat]) => openTeamReport(context, teamId: team.id, runId: run!.id, seat: seat);
        final reports = run == null ? 0 : run.seats.where((s) => s.hasReport).length;
        final active = run != null && run.phase != TeamPhase.done && app.running;
        final versions = run == null ? const <Map<String, dynamic>>[] : team.versionsOf(run.rootId.isEmpty ? run.id : run.rootId);
        final basedOn = _basedOnId == null ? null : team.history.where((h) => h['id'] == _basedOnId).firstOrNull;
        final members = [for (final m in team.members) if (app.profiles.any((p) => p.id == m.profileId)) m];
        // Mitglieder sind eingeklappt, sobald das Team steht – ein leeres Team zeigt sie offen
        final membersOpen = _membersOpen ?? members.isEmpty;
        String nameOf(TeamMember m) => app.profiles.firstWhere((p) => p.id == m.profileId).name;
        final free = [for (final p in app.profiles) if (!team.members.any((m) => m.profileId == p.id)) p];
        final full = team.members.length >= AgentTeam.maxMembers;
        return Scaffold(
          appBar: JAppBar(
            title: Text('Team ${team.name}'),
            actions: [
              IconButton(
                tooltip: tr('Team klonen'),
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: () {
                  final copy = app.cloneTeam(team);
                  Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => AgentTeamPage(teamId: copy.id)));
                },
              ),
              IconButton(
                tooltip: tr('Umbenennen'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final n = await _askName(context, tr('Team umbenennen'), team.name);
                  if (n == null || n.trim().isEmpty) return;
                  team.name = n.trim();
                  app.saveTeam(team);
                },
              ),
              IconButton(
                tooltip: tr('Team löschen'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('${tr('Team löschen')}: ${team.name}?'),
                      content: Text(tr('Die Agent-Profile bleiben erhalten.')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
                      ],
                    ),
                  );
                  if (ok != true || !context.mounted) return;
                  app.deleteTeam(team);
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
          // Breite Fenster nutzen den Platz: links die Team-Karte, rechts Auftrag, Ergebnis und Mitglieder
          body: LayoutBuilder(builder: (context, box) {
            final mapPart = <Widget>[
                // ------------------------------------------------------- Team-Karte
                TeamMap(
                  lead: app.profiles.where((p) => p.id == team.leadId).firstOrNull?.name ?? '',
                  members: [for (final m in members) (teamShownName(nameOf(m)), [app.teamDuty(m), if (m.can.isNotEmpty) '${tr('Darf')}: ${[for (final r in TeamRight.all) if (m.can.contains(r.id)) tr(r.label)].join(', ')}'].where((x) => x.isNotEmpty).join(' · '))],
                  run: run,
                  ids: [for (final m in members) m.profileId],
                  way: team.way,
                  asSkill: [for (final m in members) team.usesAsSkill(m)],
                  onReport: report,
                  review: team.review,
                  command: team.command,
                ),
                const SizedBox(height: 10),
                _PhaseStrip(run: run, review: team.review, active: active),
            ];
            final workPart = <Widget>[
                // ------------------------------------------------------- Auftrag
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text(tr('Auftrag ans Team'), style: t.titleSmall)),
                      StatusChip('/${team.command}', color: c.violet, soft: c.violetSoft, dense: true),
                    ]),
                    if (basedOn != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(children: [
                          Icon(Icons.call_split, size: 15, color: c.violet),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('${tr('Neue Version von')} v${basedOn['v'] ?? 1} – ${tr('die Leitung bekommt das vorige Ergebnis mit. Ändere den Auftrag, wenn du willst.')}',
                                style: t.bodySmall?.copyWith(color: c.violet)),
                          ),
                          IconButton(
                            tooltip: tr('Doch als neuer Auftrag'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () => setState(() => _basedOnId = null),
                          ),
                        ]),
                      ),
                    const SizedBox(height: 8),
                    _WayPicker(
                      way: team.way,
                      locked: active,
                      onChanged: (w) {
                        team.way = w;
                        // gemischt: ohne Auswahl wären alle Rollen Agenten – dann bliebe es beim Alten
                        if (w == TeamWay.mixed && !team.members.any((m) => m.asSkill)) setState(() => _membersOpen = true);
                        app.saveTeam(team);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _task,
                      minLines: 2,
                      maxLines: 6,
                      decoration: InputDecoration(
                        hintText: team.way == TeamWay.agents
                            ? tr('Was soll das Team erledigen? Die Leitung verteilt, jedes Mitglied arbeitet mit seinem Profil.')
                            : tr('Was soll erledigt werden? Die Leitung holt sich nur die Rollen, die der Auftrag braucht.'),
                      ),
                    ),
                    // Auftrag mit KI verbessern – mit Rückgängig
                    ListenableBuilder(
                      listenable: _task,
                      builder: (context, _) => Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        TextButton.icon(
                          onPressed: _improving || _task.text.trim().isEmpty || app.running ? null : () => _improve(team),
                          icon: _improving
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.auto_fix_high, size: 18),
                          label: Text(_improving ? tr('Belvin verbessert …') : tr('Mit KI verbessern')),
                        ),
                        if (_beforeImprove != null && !_improving)
                          TextButton.icon(
                            onPressed: () => setState(() {
                              _task.text = _beforeImprove!;
                              _beforeImprove = null;
                              _improveNote = null;
                            }),
                            icon: const Icon(Icons.undo, size: 18),
                            label: Text(tr('Rückgängig')),
                          ),
                        if (_improveNote != null) Text(_improveNote!, style: t.bodySmall),
                      ]),
                    ),
                    const SizedBox(height: 4),
                    Row(children: [
                      Expanded(
                        child: Text(
                          members.isEmpty
                              ? tr('Füge unten zuerst Mitglieder hinzu.')
                              : '${tr('Auch im Chat')}: /${team.command} <${tr('Auftrag')}> – ${tr('so auch als geplante Aufgabe.')}',
                          style: t.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (active) ...[
                        // Pause: wer gerade arbeitet, macht fertig – der nächste Schritt wartet auf „Weiter“
                        if (run?.paused ?? false)
                          FilledButton.icon(onPressed: app.resumeTeam, icon: const Icon(Icons.play_arrow_rounded, size: 18), label: Text(tr('Weiter')))
                        else
                          OutlinedButton.icon(onPressed: app.pauseTeam, icon: const Icon(Icons.pause, size: 18), label: Text(tr('Pause'))),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(onPressed: () => app.stop(), icon: const Icon(Icons.stop, size: 18), label: Text(tr('Stopp'))),
                      ] else
                        FilledButton.icon(
                          onPressed: members.isEmpty || app.running
                              ? null
                              : () {
                                  final task = _task.text.trim();
                                  if (task.isEmpty) return;
                                  setState(() {
                                    _viewId = null;
                                    _basedOnId = null;
                                  });
                                  app.runTeam(team, task, basedOn: basedOn);
                                },
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: Text(basedOn == null ? tr('Los') : '${tr('Als Version')} ${((team.versionsOf('${basedOn['root'] ?? basedOn['id']}').lastOrNull?['v'] as num?)?.toInt() ?? 1) + 1} ${tr('beauftragen')}'),
                        ),
                    ]),
                  ]),
                ),
                if (run != null && run.phase == TeamPhase.done && run.result.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                              run.end == TeamEnd.ok ? '${tr('Ergebnis')}${run.version > 1 || versions.length > 1 ? ' · v${run.version}' : ''}' : tr('Bericht'),
                              style: t.titleSmall),
                        ),
                        if (run.end != TeamEnd.ok)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: StatusChip(run.end == TeamEnd.stopped ? tr('gestoppt') : tr('abgebrochen'),
                                color: run.end == TeamEnd.stopped ? c.amber : c.red, soft: run.end == TeamEnd.stopped ? c.amberSoft : c.redSoft, dense: true),
                          ),
                        if (team.review && run.end == TeamEnd.ok)
                          StatusChip(
                            run.issues.isEmpty
                                ? tr('geprüft – keine Mängel')
                                : '${run.issues.length} ${run.issues.length == 1 ? tr('Mangel') : tr('Mängel')} · ${run.fixed ? tr('nachgebessert') : tr('offen')}',
                            color: run.issues.isEmpty || run.fixed ? c.mint : c.amber,
                            soft: run.issues.isEmpty || run.fixed ? c.mintSoft : c.amberSoft,
                            icon: Icons.verified_outlined,
                            dense: true,
                          ),
                      ]),
                      // Versionen dieses Auftrags hängen zusammen – hier zwischen ihnen wechseln
                      if (versions.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            Text(tr('Versionen:'), style: t.labelSmall?.copyWith(color: c.muted)),
                            for (final v in versions)
                              ChoiceChip(
                                label: Text('v${v['v'] ?? 1}', style: const TextStyle(fontSize: 11.5)),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                selected: v['id'] == run.id,
                                onSelected: (_) => setState(() => _viewId = '${v['id']}'),
                              ),
                          ]),
                        ),
                      const SizedBox(height: 8),
                      MarkdownLite(run.result),
                      const SizedBox(height: 6),
                      // Anleitung: beim Umsetzen helfen, im Chat dieses Auftrags
                      if (run.end == TeamEnd.ok)
                        if (helpStepsIn(run.result, task: run.task) case final steps when steps.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              FilledButton.icon(
                                onPressed: () async {
                                  final chat = app.conversations.where((x) => x.id == run.chatId).firstOrNull;
                                  final s = await pickHelpStep(context, steps, done: chat == null ? const {} : app.helpedSteps(chat));
                                  if (s == null || !context.mounted) return;
                                  Navigator.of(context).popUntil((r) => r.isFirst);
                                  app.helpFromTeam(chatId: run.chatId, teamName: team.name, task: run.task, result: run.result, step: s);
                                },
                                icon: const Icon(Icons.explore_outlined, size: 18),
                                label: Text(tr('Hilf mir beim Umsetzen')),
                              ),
                              const SizedBox(height: 4),
                              Text(tr('Belvin sucht die passende Seite und geht sie mit dir durch.'), style: t.bodySmall),
                            ]),
                          ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          ScoreRing(scoreOf(run.toJson()), size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: () => openTeamTopic(context, teamId: team.id, rootId: run.rootId.isEmpty ? run.id : run.rootId, runId: run.id),
                                icon: const Icon(Icons.fact_check_outlined, size: 18),
                                label: Text(tr('Prüfung, Versionen, Vergleich')),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      if (reports > 0)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: report,
                            icon: const Icon(Icons.article_outlined, size: 18),
                            label: Text('${tr('Zwischenberichte')} ($reports)'),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(tr('Entwürfe zum Freigeben und erstellte Dateien findest du im Chat dieses Auftrags.'), style: t.bodySmall?.copyWith(color: c.muted)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(
                          child: Text(
                            [
                              if (run.device.isNotEmpty) '${tr('Gelaufen auf')} ${run.device}',
                              if (run.finished != null) '${run.finished!.day}.${run.finished!.month}. ${run.finished!.hour.toString().padLeft(2, '0')}:${run.finished!.minute.toString().padLeft(2, '0')}',
                            ].join(' · '),
                            style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: c.muted),
                          ),
                        ),
                        if (run.chatId.isNotEmpty && app.conversations.any((x) => x.id == run.chatId))
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).popUntil((r) => r.isFirst);
                              app.openConversationById(run.chatId);
                            },
                            icon: const Icon(Icons.chat_bubble_outline, size: 16),
                            label: Text(tr('Im Chat öffnen')),
                          ),
                      ]),
                    ]),
                  ),
                ],
            ];
            final setupPart = <Widget>[
                // ------------------------------------------------------- Briefing & gewünschtes Ergebnis
                SectionLabel(tr('Briefing & Ergebnis'), padding: const EdgeInsets.fromLTRB(4, 20, 4, 8)),
                Panel(
                  child: _BriefFields(
                    key: ValueKey('brief-${team.id}'),
                    team: team,
                    locked: active,
                    onSave: () => app.saveTeam(team),
                  ),
                ),
                // ------------------------------------------------------- Verlauf
                if (team.history.isNotEmpty) ...[
                  SectionLabel('${tr('Verlauf')} (${team.history.length})', padding: const EdgeInsets.fromLTRB(4, 20, 4, 8)),
                  for (final h in team.history)
                    _HistoryRow(
                      run: h,
                      selected: run != null && h['id'] == run.id,
                      versions: team.versionsOf('${h['root'] ?? h['id'] ?? ''}').length,
                      hasChat: app.conversations.any((x) => x.id == h['chat']),
                      onTap: () => setState(() => _viewId = '${h['id']}'),
                      onReports: (h['seats'] as List? ?? const []).any((s) => (s as Map)['s'] == 'fertig')
                          ? () => openTeamReport(context, teamId: team.id, runId: '${h['id']}')
                          : null,
                      onAgain: active
                          ? null
                          : () => setState(() {
                                _basedOnId = '${h['id']}';
                                _task.text = '${h['task'] ?? ''}';
                                _beforeImprove = null;
                                _improveNote = null;
                              }),
                      onChat: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        app.openConversationById('${h['chat']}');
                      },
                    ),
                ],
                // ------------------------------------------------------- Mitglieder
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _membersOpen = !membersOpen),
                  child: SectionLabel('${membersOpen ? '▾' : '▸'} ${tr('Mitglieder')} (${team.members.length}/${AgentTeam.maxMembers})',
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                    trailing: PopupMenuButton<String>(
                      enabled: !full && !active,
                      tooltip: full ? tr('Höchstens 8 Agents je Team') : tr('Agent-Profil hinzufügen'),
                      onSelected: (id) {
                        if (id == '__make__') {
                          makeAgents(context, team: team);
                          return;
                        }
                        if (team.add(id)) app.saveTeam(team);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: '__make__',
                          child: Row(children: [
                            Icon(Icons.auto_awesome, size: 20, color: c.amber),
                            const SizedBox(width: 12),
                            Expanded(child: Text(tr('Neuen Agent anlegen lassen'), style: const TextStyle(fontWeight: FontWeight.w600))),
                          ]),
                        ),
                        if (free.isNotEmpty) const PopupMenuDivider(),
                        if (free.isNotEmpty) kindHeader(context, agent: true, title: tr('Agents'), sub: tr('Arbeiten selbst mit. Skills gibst du ihnen danach.')),
                        for (final p in free) kindItem(value: p.id, name: tr(p.name), agent: true),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.person_add_alt, size: 18, color: full ? c.faint : c.mint),
                          const SizedBox(width: 6),
                          Text(full ? tr('Team ist voll') : tr('Hinzufügen'), style: TextStyle(color: full ? c.faint : c.mint, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    )),
                ),
                if (!membersOpen)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _membersOpen = true),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                      child: Text(
                          [for (final m in members) teamShownName(nameOf(m))].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(color: c.muted)),
                    ),
                  ),
                if (membersOpen) ...[
                // Leitung: wer verteilt, zusammenfügt und nachbessert
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                    child: Row(children: [
                      Icon(Icons.hub_outlined, size: 18, color: c.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('Leitung'), style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            team.leadId.isEmpty || !app.profiles.any((p) => p.id == team.leadId)
                                ? tr('Belvin selbst – verteilt den Auftrag, fügt zusammen, bessert nach')
                                : '${app.profiles.firstWhere((p) => p.id == team.leadId).name} – ${tr('leitet mit seinem System-Prompt')}',
                            style: t.bodySmall?.copyWith(color: c.muted),
                          ),
                        ]),
                      ),
                      PopupMenuButton<String>(
                        enabled: !active,
                        tooltip: tr('Leitung wählen'),
                        onSelected: (id) {
                          team.leadId = id == '__junels__' ? '' : id;
                          app.saveTeam(team);
                        },
                        itemBuilder: (_) => [
                          CheckedPopupMenuItem(value: '__junels__', checked: team.leadId.isEmpty, child: Text(tr('Belvin selbst (Standard)'))),
                          const PopupMenuDivider(),
                          kindHeader(context, agent: true, title: tr('Agent als Leitung'), sub: tr('Verteilt den Auftrag und fügt zusammen')),
                          for (final p in app.profiles) kindItem(value: p.id, name: tr(p.name), agent: true, checked: team.leadId == p.id),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('Ändern'), style: TextStyle(color: active ? c.faint : c.mint, fontWeight: FontWeight.w600)),
                            Icon(Icons.arrow_drop_down, color: active ? c.faint : c.mint),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ),
                if (team.members.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Text(tr('Noch niemand im Team. Füge bis zu 8 Agent-Profile hinzu und schreib dazu, wofür jedes zuständig ist.'), style: t.bodySmall),
                  ),
                for (var i = 0; i < team.members.length; i++)
                  _MemberRow(
                    key: ValueKey('${team.id}-${team.members[i].profileId}'),
                    member: team.members[i],
                    index: i,
                    name: teamShownName(app.profiles.where((p) => p.id == team.members[i].profileId).firstOrNull?.name ?? tr('(Profil gelöscht)')),
                    locked: active,
                    way: team.way,
                    skills: app.roleSkills,
                    onSaveAsSkill: () {
                      final s = app.saveRoleAsSkill(team.members[i]);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Als Skill gespeichert')}: ${s.name} – ${tr('im Chat mit')} /${s.command}')));
                    },
                    suggested: app.teamDuty(TeamMember(profileId: team.members[i].profileId)),
                    onEdit: () {
                      final p = app.profiles.where((p) => p.id == team.members[i].profileId).firstOrNull;
                      if (p != null) editProfile(context, p, makeDefault: false);
                    },
                    onChanged: () => app.saveTeam(team),
                    full: full,
                    onCopy: () async {
                      final p = app.profiles.where((p) => p.id == team.members[i].profileId).firstOrNull;
                      if (p == null) return;
                      final copy = await app.duplicateProfile(p, team: team);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('${tr('Dupliziert')}: ${copy.name}'),
                        action: SnackBarAction(label: tr('Bearbeiten'), onPressed: () {
                          if (context.mounted) editProfile(context, copy, makeDefault: false);
                        }),
                      ));
                    },
                    onRemove: () => _removeMember(context, app, team, team.members[i]),
                  ),
                ],
                const SizedBox(height: 8),
                // Ein Agent mit Skills arbeitet immer in einem durchgehenden Gespräch – dort gibt es nichts einzustellen
                if (team.way != TeamWay.skills) SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tr('Aufeinander aufbauen')),
                  subtitle: Text(tr('Die Mitglieder arbeiten der Reihe nach, jedes sieht die Beiträge davor – die Reihenfolge der Mitglieder zählt. '
                      'Aus: jedes arbeitet für sich (mit Cloud oder eigenem Server gleichzeitig und schneller, aber ohne Bezug aufeinander).')),
                  value: team.chain,
                  onChanged: active
                      ? null
                      : (v) {
                          team.chain = v;
                          app.saveTeam(team);
                        },
                ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tr('Unabhängiger Prüfer')),
                  subtitle: Text(tr('Liest am Ende nur Auftrag und Ergebnis – nicht das Gespräch und nicht die Zwischenschritte. '
                      'Versteht er es nicht oder findet er Mängel, bessert die Leitung einmal nach. Kostet einen bis zwei Modellaufrufe mehr.')),
                  value: team.review,
                  onChanged: active
                      ? null
                      : (v) {
                          team.review = v;
                          app.saveTeam(team);
                        },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(
                    tr('Jedes Mitglied darf nachschlagen (Web, Wissensbasis, Kalender lesen, rechnen). Mit „Darf“ schaltest du je Mitglied frei: E-Mail und WhatsApp '
                        '(als Entwurf – raus geht es erst mit deiner Freigabe im Chat), Termine eintragen, Dateien erstellen. Kaufen und Bezahlen gibt es im Team nicht. '
                        'Im Modus Hybrid rechnet das Team am Hybrid-Ziel (Cloud oder eigener Server), sonst dort, wo auch der Chat rechnet. '
                        'Internet: Agents, deren Profil das Internet erlaubt, schlagen ohne Rückfrage nach – sonst fragt Belvin einmal vor dem Start.'),
                    style: t.bodySmall,
                  ),
                ),
            ];
            if (box.maxWidth >= 1100) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1680),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 11, child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 10, 32), children: mapPart)),
                    Expanded(flex: 8, child: ListView(padding: const EdgeInsets.fromLTRB(10, 12, 20, 32), children: [...workPart, ...setupPart])),
                  ]),
                ),
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), // Schmal (Handy): erst der Auftrag und das Ergebnis, dann die Karte mit dem Fortschritt, dann Verlauf und Einrichtung
                    children: [...workPart, const SizedBox(height: 12), ...mapPart, ...setupPart]),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Nur aus dem Team nehmen oder den Agent ganz löschen – beides erst nach Rückfrage.
Future<void> _removeMember(BuildContext context, AppController app, AgentTeam team, TeamMember m) async {
  final p = app.profiles.where((p) => p.id == m.profileId).firstOrNull;
  final others = [for (final t in app.teams.teams) if (t.id != team.id && t.members.any((x) => x.profileId == m.profileId)) t.name];
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('„${teamShownName(tr(p?.name ?? '(Profil gelöscht)'))}“ ${tr('entfernen?')}'),
      content: Text(
          [
            tr('Aus dem Team nehmen: Der Agent bleibt erhalten, seine Aufgabe und Rechte in diesem Team gehen verloren.'),
            if (p != null && !p.builtin) tr('Ganz löschen: Der Agent ist weg, das lässt sich nicht rückgängig machen.'),
            if (p != null && !p.builtin && others.isNotEmpty) '${tr('Er arbeitet auch in')}: ${others.join(', ')}.',
          ].join('\n\n'),
          style: const TextStyle(fontSize: 15.5, height: 1.45)),
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
        if (p != null && !p.builtin) TextButton(style: TextButton.styleFrom(foregroundColor: AppColors.of(ctx).red), onPressed: () => Navigator.pop(ctx, 'all'), child: Text(tr('Ganz löschen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'team'), child: Text(tr('Aus dem Team nehmen'))),
      ],
    ),
  );
  if (r == null) return;
  team.members.remove(m);
  app.saveTeam(team);
  if (r == 'all' && p != null) await app.deleteProfile(p);
}

class _MemberRow extends StatefulWidget {
  const _MemberRow(
      {super.key,
      required this.member,
      required this.index,
      required this.name,
      required this.locked,
      required this.onChanged,
      required this.onRemove,
      required this.onCopy,
      required this.onEdit,
      this.full = false,
      this.way = TeamWay.agents,
      this.skills = const [],
      this.onSaveAsSkill,
      this.suggested = ''});

  final TeamWay way;

  /// Skills, die man dieser Rolle fest zuteilen kann
  final List<Skill> skills;
  final VoidCallback? onSaveAsSkill;

  /// Zuständigkeit, die Belvin aus dem System-Prompt dieses Agents ableitet – gilt, solange das Feld leer ist.
  final String suggested;
  final VoidCallback onEdit;
  final TeamMember member;
  final int index;
  final String name;
  final bool locked;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  final VoidCallback onCopy;

  /// Schon acht im Team: keine Kopie mehr
  final bool full;

  @override
  State<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends State<_MemberRow> {
  Future<void> _editChecklist() async {
    final ctrl = TextEditingController(text: widget.member.checklist);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Checkliste')}: ${widget.name}'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Ein Punkt je Zeile. Belvin geht die Liste durch, bevor diese Rolle ihr Ergebnis abgibt.'), style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 10),
            TextField(controller: ctrl, autofocus: true, minLines: 4, maxLines: 10, decoration: InputDecoration(hintText: tr('Jede Zahl hat eine Quelle\nFristen mit Datum genannt\nRisiken stehen dabei'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Speichern'))),
        ],
      ),
    );
    if (v == null || !mounted) return;
    setState(() => widget.member.checklist = v.trim());
    widget.onChanged();
  }

  late final _duty = TextEditingController(text: widget.member.duty);

  @override
  void dispose() {
    _duty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            margin: const EdgeInsets.only(left: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: teamColor(context, widget.index), width: 1.6)),
            child: Text(_no(widget.index), style: TextStyle(fontFamily: Ui.mono, fontSize: 11, fontWeight: FontWeight.w700, color: teamColor(context, widget.index))),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                KindMark(agent: widget.way != TeamWay.skills && !(widget.way == TeamWay.mixed && m.asSkill), size: 22),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, height: 1.25, fontWeight: FontWeight.w600))),
              ]),
              TextField(
                controller: _duty,
                enabled: !widget.locked,
                style: Theme.of(context).textTheme.bodySmall,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  // leer = aus dem System-Prompt dieses Agents abgeleitet (steht hier grau), eigene Zeile überschreibt es
                  hintText: widget.suggested.isNotEmpty ? widget.suggested : tr('Zuständig für … (z. B. Zahlen prüfen, Quellen suchen)'),
                  hintMaxLines: 2,
                ),
                onChanged: (v) {
                  m.duty = v.trim();
                  widget.onChanged();
                },
              ),
              // Fester Skill (Anleitung, Vorlage) und Checkliste dieser Rolle
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  // Agent oder Skill der Leitung – nur bei „Agenten mit Skills“ je Rolle wählbar; ein Tipp wechselt
                  if (widget.way == TeamWay.mixed)
                    Tooltip(
                      message: m.asSkill ? tr('Skill der Leitung – tippen für eigenen Agenten') : tr('Eigener Agent – tippen für Skill der Leitung'),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: widget.locked
                            ? null
                            : () {
                                m.asSkill = !m.asSkill;
                                widget.onChanged();
                              },
                        child: KindTag(agent: !m.asSkill, text: m.asSkill ? tr('Skill der Leitung') : tr('Eigener Agent')),
                      ),
                    ),
                  PopupMenuButton<String>(
                    enabled: !widget.locked,
                    tooltip: tr('Skill mit Anleitung und Vorlage fest zuteilen'),
                    onSelected: (id) {
                      m.skillId = id == '-' ? '' : id;
                      widget.onChanged();
                    },
                    itemBuilder: (_) => [
                      kindHeader(context, agent: false, title: '${tr('Skill für')} ${widget.name}', sub: tr('Eine Anleitung, nach der dieser Agent arbeitet')),
                      CheckedPopupMenuItem(value: '-', checked: m.skillId.isEmpty, child: Text(tr('Belvin wählt passende selbst'))),
                      const PopupMenuDivider(),
                      for (final s in widget.skills) kindItem(value: s.id, name: tr(s.name), agent: false, checked: m.skillId == s.id),
                    ],
                    child: _RoleChip(
                      icon: Icons.extension_outlined,
                      text: switch (widget.skills.where((s) => s.id == m.skillId).firstOrNull) {
                        final s? => '${tr('Skill')}: ${tr(s.name)}',
                        _ => tr('Skill zuteilen'),
                      },
                      on: m.skillId.isNotEmpty,
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: widget.locked ? null : _editChecklist,
                    child: _RoleChip(icon: Icons.checklist, text: m.checks.isEmpty ? tr('Checkliste') : '${tr('Checkliste')} (${m.checks.length})', on: m.checks.isNotEmpty),
                  ),
                  if (widget.onSaveAsSkill != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: widget.locked ? null : widget.onSaveAsSkill,
                      child: Tooltip(message: tr('Als Skill speichern'), child: _RoleChip(icon: Icons.bookmark_add_outlined, text: tr('Als Skill speichern'))),
                    ),
                ]),
              ),
              // Darf ausführen: je Mitglied einzeln. Senden bleibt ein Entwurf, den du freigibst.
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(tr('Darf:'), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.of(context).muted)),
                for (final r in TeamRight.all)
                  FilterChip(
                    label: Text(tr(r.label), style: const TextStyle(fontSize: 11.5)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selected: m.can.contains(r.id),
                    onSelected: widget.locked
                        ? null
                        : (v) {
                            v ? m.can.add(r.id) : m.can.remove(r.id);
                            widget.onChanged();
                          },
                  ),
              ]),
            ]),
          ),
          if (MediaQuery.sizeOf(context).width < 600)
            PopupMenuButton<VoidCallback>(
              enabled: !widget.locked,
              tooltip: tr('Bearbeiten, duplizieren, löschen'),
              icon: const Icon(Icons.more_vert, size: 22),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(value: widget.onEdit, child: Text(tr('Bearbeiten'))),
                PopupMenuItem(value: widget.onCopy, enabled: !widget.full, child: Text(widget.full ? '${tr('Duplizieren')} (${tr('Team ist voll')})' : tr('Duplizieren'))),
                PopupMenuItem(value: widget.onRemove, child: Text(tr('Löschen'))),
              ],
            )
          else ...[
            IconButton(
              tooltip: tr('Agent bearbeiten (Prompt, Werkzeuge, Modell)'),
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: widget.locked ? null : widget.onEdit,
            ),
            IconButton(
              tooltip: widget.full ? tr('Team ist voll') : tr('Duplizieren'),
              icon: const Icon(Icons.copy_all_outlined, size: 20),
              onPressed: widget.locked || widget.full ? null : widget.onCopy,
            ),
            IconButton(
              tooltip: tr('Löschen'),
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: widget.locked ? null : widget.onRemove,
            ),
          ],
        ]),
      ),
    );
  }
}

/// Kleine Schaltfläche in der Rollen-Zeile
class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.icon, required this.text, this.on = false});
  final IconData icon;
  final String text;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: on ? c.violetSoft : null, border: Border.all(color: on ? c.violet : c.border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: on ? c.violet : c.muted),
        const SizedBox(width: 5),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: on ? c.violet : c.muted))),
      ]),
    );
  }
}

/// Arbeitsweise wählen: mehrere Agenten, ein Agent mit Skills, oder gemischt.
class _WayPicker extends StatelessWidget {
  const _WayPicker({required this.way, required this.locked, required this.onChanged});
  final TeamWay way;
  final bool locked;
  final ValueChanged<TeamWay> onChanged;

  static IconData icon(TeamWay w) => switch (w) {
        TeamWay.agents => Icons.groups_outlined,
        TeamWay.skills => Icons.auto_awesome,
        TeamWay.mixed => Icons.hub_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final w in TeamWay.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: way == w,
                label: tr(w.label),
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('way-${w.name}'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: locked ? null : () => onChanged(w),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: way == w ? c.violetSoft : null,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: way == w ? c.violet : Colors.transparent),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon(w), size: 16, color: way == w ? c.violet : c.muted),
                      const SizedBox(width: 6),
                      Flexible(child: Text(tr(w.short), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: way == w ? c.violet : c.muted))),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        TextSpan(text: '${tr(way.label)}: ', style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: tr(way.what)),
      ]), style: t.bodySmall),
    ]);
  }
}

/// Briefing (deine Eckdaten) und gewünschtes Ergebnis des Teams – gespeichert, sobald du das Feld verlässt.
class _BriefFields extends StatefulWidget {
  const _BriefFields({super.key, required this.team, required this.locked, required this.onSave});
  final AgentTeam team;
  final bool locked;
  final VoidCallback onSave;

  @override
  State<_BriefFields> createState() => _BriefFieldsState();
}

class _BriefFieldsState extends State<_BriefFields> {
  late final _brief = TextEditingController(text: widget.team.briefing);
  late final _out = TextEditingController(text: widget.team.outcome);

  void _save() {
    final b = _brief.text.trim(), o = _out.text.trim();
    if (b == widget.team.briefing && o == widget.team.outcome) return;
    widget.team
      ..briefing = b
      ..outcome = o;
    widget.onSave();
  }

  @override
  void dispose() {
    _save();
    _brief.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Focus(
      onFocusChange: (has) {
        if (!has) _save();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Briefing'), style: t.titleSmall),
        const SizedBox(height: 2),
        Text(tr('Deine Eckdaten, die jeder im Team kennen soll – dann muss niemand nachfragen oder raten.'), style: t.bodySmall),
        const SizedBox(height: 6),
        TextField(
          controller: _brief,
          enabled: !widget.locked,
          minLines: 2,
          maxLines: 8,
          decoration: InputDecoration(hintText: tr('z. B. Anlagehorizont 15 Jahre, Risiko mittel, 500 € im Monat, Österreich, Depot bei …'), isDense: true),
        ),
        const SizedBox(height: 12),
        Text(tr('Gewünschtes Ergebnis'), style: t.titleSmall),
        const SizedBox(height: 2),
        Text(tr('Wie die Antwort am Ende aussehen soll. Leitung und Prüfer messen das Ergebnis daran.'), style: t.bodySmall),
        const SizedBox(height: 6),
        TextField(
          controller: _out,
          enabled: !widget.locked,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(hintText: tr('z. B. Fünf konkrete Titel mit ISIN, je zwei Sätze Begründung, Risiko und laufende Kosten – zuerst die Empfehlung'), isDense: true),
        ),
      ]),
    );
  }
}

/// Ein Auftrag im Verlauf: Stand, Version, Auftrag, wann und wo – antippen zeigt ihn in der Karte.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.run, required this.selected, required this.versions, required this.hasChat, required this.onTap, required this.onAgain, required this.onChat, this.onReports});
  final Map<String, dynamic> run;
  final bool selected, hasChat;
  final int versions;
  final VoidCallback onTap, onChat;
  final VoidCallback? onAgain, onReports;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final end = TeamEnd.of(run['end']);
    final when = DateTime.tryParse('${run['finished'] ?? run['started'] ?? ''}');
    final tone = switch (end) { TeamEnd.ok => c.mint, TeamEnd.stopped => c.amber, TeamEnd.failed => c.red };
    final v = (run['v'] as num?)?.toInt() ?? 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: c.panel,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: selected ? c.mint : c.border, width: selected ? 1.4 : 1)),
            child: Row(children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              if (v > 1 || versions > 1) ...[
                Text('v$v', style: TextStyle(fontFamily: Ui.mono, fontSize: 11, fontWeight: FontWeight.w700, color: c.violet)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${run['task'] ?? ''}'.replaceAll('\n', ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      switch (end) { TeamEnd.ok => tr('fertig'), TeamEnd.stopped => tr('gestoppt'), TeamEnd.failed => tr('abgebrochen') },
                      if (when != null) '${when.day}.${when.month}. ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
                      if ('${run['device'] ?? ''}'.isNotEmpty) '${run['device']}',
                      if (end != TeamEnd.ok && '${run['reason'] ?? ''}'.isNotEmpty) '${run['reason']}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: end == TeamEnd.ok ? c.muted : tone, fontSize: 11.5),
                  ),
                ]),
              ),
              if (onReports != null) IconButton(tooltip: tr('Zwischenberichte'), icon: const Icon(Icons.article_outlined, size: 18), onPressed: onReports),
              if (hasChat) IconButton(tooltip: tr('Im Chat öffnen'), icon: const Icon(Icons.chat_bubble_outline, size: 18), onPressed: onChat),
              IconButton(tooltip: tr('Als neue Version beauftragen'), icon: const Icon(Icons.replay, size: 18), onPressed: onAgain),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Farbe eines Mitglieds (Platz 1–8) – Knoten, Karte und Protokoll tragen dieselbe.
Color teamColor(BuildContext context, int index) {
  final c = AppColors.of(context);
  final all = [c.amber, c.red, c.violet, c.mint, c.blue, const Color(0xFFE8A0C8), const Color(0xFF9AD0E6), const Color(0xFFC9D98A)];
  return all[index % all.length];
}

String _no(int i) => (i + 1).toString().padLeft(2, '0');

/// Die Team-Karte: Knoten-Diagramm (Leitung in der Mitte, Mitglieder 01–08 auf dem Ring), daneben je Mitglied eine
/// Karte mit Zuständigkeit, Teilauftrag und Stand; darunter Kennzahlen, das Urteil des Prüfers und das Protokoll.
class TeamMap extends StatelessWidget {
  const TeamMap({super.key, required this.members, this.run, this.review = true, this.command = '', this.lead = '', this.ids, this.onReport, this.way = TeamWay.agents, this.asSkill = const []});

  final TeamWay way;

  /// Je Mitglied: arbeitet es als Skill der Leitung?
  final List<bool> asSkill;

  /// Agent-Profile der [members] – damit ein älterer Auftrag auch nach Änderungen am Team den richtigen zugeordnet wird
  final List<String>? ids;

  /// Zwischenbericht eines Mitglieds öffnen (Platz im Lauf)
  final void Function(int seat)? onReport;

  /// Name des leitenden Agents; leer = Belvin selbst
  final String lead;

  /// (Name, Zuständigkeit)
  final List<(String, String)> members;
  final TeamRun? run;
  final bool review;
  final String command;

  /// Knoten i von n auf dem Ring (oben beginnend, im Uhrzeigersinn) – als Anteil der Fläche.
  static Offset node(int i, int n) {
    final a = -math.pi / 2 + 2 * math.pi * i / math.max(n, 1);
    return Offset(0.5 + 0.27 * math.cos(a), 0.5 + 0.27 * math.sin(a));
  }

  /// Platz des Mitglieds i in diesem Lauf (-1 = war nicht dabei)
  int _seat(int i) {
    final r = run;
    if (r == null) return -1;
    final list = ids;
    if (list != null && i < list.length) return r.seats.indexWhere((s) => s.profileId == list[i]);
    return i < r.seats.length ? i : -1;
  }

  String _state(int i) => _seat(i) < 0 ? '' : run!.seats[_seat(i)].state;

  @override
  Widget build(BuildContext context) => KeepLook(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final c = AppColors.of(context);
    final n = members.length;
    final hub = AspectRatio(
      aspectRatio: 1,
      child: _Hub(
        // bewegt sich nur, solange das Team arbeitet
        animate: run != null && run!.phase != TeamPhase.done && !run!.paused,
        build: (pulse) => _HubPainter(
          n: n,
          colors: [for (var i = 0; i < n; i++) teamColor(context, i)],
          states: [for (var i = 0; i < n; i++) _state(i)],
          leadBusy: const {TeamPhase.look, TeamPhase.plan, TeamPhase.merge, TeamPhase.revise}.contains(run?.phase),
          ink: c.muted,
          faint: c.border,
          panel: c.panel,
          textStyle: TextStyle(fontFamily: Ui.mono, fontSize: 10, fontWeight: FontWeight.w700, color: c.muted),
          lead: (lead.isEmpty ? tr('Leitung') : lead).toUpperCase(),
          pulse: pulse,
        ),
      ),
    );
    Widget card(int i) => _MemberCard(
          no: _no(i),
          color: teamColor(context, i),
          name: members[i].$1,
          duty: members[i].$2,
          kind: way == TeamWay.agents ? '' : (i < asSkill.length && asSkill[i] ? tr('Skill') : tr('Agent')),
          state: _state(i),
          task: _seat(i) < 0 ? '' : run!.seats[_seat(i)].task,
          hasReport: _seat(i) >= 0 && run!.seats[_seat(i)].hasReport,
          onReport: onReport == null || _seat(i) < 0 || !(run!.seats[_seat(i)].hasReport || run!.seats[_seat(i)].state == 'fehler') ? null : () => onReport!(_seat(i)),
        );
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 680;
      final left = [for (var i = 0; i < n; i++) if (i >= (n + 1) ~/ 2) i].reversed.toList(); // linke Hälfte des Rings, von oben
      final right = [for (var i = 0; i < n; i++) if (i < (n + 1) ~/ 2) i];
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _TaskBar(task: run?.task ?? '', command: command, members: n, review: review, way: way),
        const SizedBox(height: 10),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [for (final i in left) card(i)])),
            SizedBox(width: math.min(440.0, box.maxWidth * 0.42), child: hub),
            Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [for (final i in right) card(i)])),
          ])
        else ...[
          Center(child: SizedBox(width: math.min(300.0, box.maxWidth), child: hub)),
          for (var i = 0; i < n; i++) card(i),
        ],
        if (n == 0)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(tr('Noch keine Mitglieder – füge unten Agent-Profile hinzu.'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ),
        const SizedBox(height: 10),
        _Scoreboard(run: run, members: n, review: review),
        if (run != null) ...[
          const SizedBox(height: 10),
          _RunLog(run: run!, colorOf: (i) => teamColor(context, i), onReport: onReport),
        ],
      ]);
    });
  }
}

/// Kopfzeile: der Auftrag und woraus das Team besteht.
class _TaskBar extends StatelessWidget {
  const _TaskBar({required this.task, required this.command, required this.members, required this.review, this.way = TeamWay.agents});
  final TeamWay way;
  final String task, command;
  final int members;
  final bool review;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: c.muted),
            const SizedBox(width: 5),
            Text(text, style: t.labelSmall?.copyWith(fontSize: 11)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(tr('Auftrag').toUpperCase(), style: TextStyle(fontFamily: Ui.mono, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: c.muted)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(task.isEmpty ? tr('noch keiner – unten eingeben') : task,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontWeight: task.isEmpty ? FontWeight.w400 : FontWeight.w600, color: task.isEmpty ? c.muted : null)),
        ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        if (command.isNotEmpty) chip(Icons.terminal, '/$command'),
        chip(_WayPicker.icon(way), tr(way.label)),
        chip(Icons.group_outlined, '$members/${AgentTeam.maxMembers} ${way == TeamWay.agents ? tr('Agents') : tr('Rollen')}'),
        chip(review ? Icons.verified_outlined : Icons.remove_circle_outline, review ? tr('Unabhängiger Prüfer') : tr('ohne Prüfer')),
      ]),
    ]);
  }
}

/// Stand eines Mitglieds: Beschriftung und Farbe
(String, Color) teamSeatLabel(String state, AppColors c) => switch (state) {
      'arbeitet' => (tr('arbeitet'), c.amber),
      'fertig' => (tr('fertig'), c.mint),
      'fehler' => (tr('kein Beitrag'), c.red),
      'frei' => (tr('diesmal frei'), c.faint),
      'wartet' => (tr('wartet'), c.muted),
      _ => ('', c.muted),
    };

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.no, required this.color, required this.name, required this.duty, required this.state, required this.task, this.kind = '', this.hasReport = false, this.onReport});

  /// „Agent“ oder „Skill“ – leer, wenn alle Agenten sind
  final String kind;
  final bool hasReport;

  /// Zwischenbericht öffnen – ein Tipp auf die ganze Karte genügt
  final VoidCallback? onReport;
  final String no, name, duty, state, task;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final (label, tone) = teamSeatLabel(state, c);
    final card = Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: state == 'arbeitet' ? color : c.border, width: state == 'arbeitet' ? 1.4 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(no, style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(name.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8, fontSize: 11)),
          ),
          if (kind.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(kind, style: t.labelSmall?.copyWith(color: c.violet, fontSize: 10.5)),
            ),
          if (label.isNotEmpty) Text(label, style: t.labelSmall?.copyWith(color: tone, fontSize: 10.5, fontWeight: FontWeight.w600)),
        ]),
        if (duty.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(duty, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted, fontSize: 11.5)),
        ],
        if (task.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(6)),
            child: Text(task, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(fontSize: 11.5)),
          ),
        ],
        if (onReport != null) ...[
          const SizedBox(height: 7),
          Row(children: [
            Icon(hasReport ? Icons.article_outlined : Icons.help_outline, size: 15, color: tone),
            const SizedBox(width: 6),
            Expanded(
              child: Text(hasReport ? tr('Zwischenbericht lesen') : tr('Warum kein Beitrag?'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: tone, fontWeight: FontWeight.w600, fontSize: 11.5)),
            ),
            Icon(Icons.chevron_right, size: 16, color: tone),
          ]),
        ],
      ]),
    );
    if (onReport == null) return card;
    return Semantics(
      button: true,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onReport, child: card)),
    );
  }
}

/// Kennzahlen des Laufs und das Urteil des Prüfers ohne Vorwissen.
class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.run, required this.members, required this.review});
  final TeamRun? run;
  final int members;
  final bool review;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final r = run;
    final busy = r == null ? 0 : r.seats.where((s) => s.task.isNotEmpty).length;
    final done = r == null ? 0 : r.seats.where((s) => s.state == 'fertig').length;
    final secs = r == null ? 0 : (r.finished ?? DateTime.now()).difference(r.started).inSeconds;
    Widget tile(String label, String value, {Color? color}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
            decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: c.muted, fontSize: 10.5)),
              const SizedBox(height: 3),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color, height: 1.1)),
            ]),
          ),
        );
    final verdict = r == null || r.phase != TeamPhase.done || !review
        ? null
        : (r.issues.isEmpty ? (tr('keine Mängel'), c.mint) : ('${r.issues.length} · ${r.fixed ? tr('behoben') : tr('offen')}', r.fixed ? c.mint : c.amber));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        tile(tr('Im Team'), '$members/${AgentTeam.maxMembers}'),
        const SizedBox(width: 8),
        tile(tr('Beteiligt'), r == null ? '–' : '$busy'),
        const SizedBox(width: 8),
        tile(tr('Fertig'), r == null ? '–' : '$done/$busy', color: r != null && busy > 0 && done == busy ? c.mint : null),
        const SizedBox(width: 8),
        tile(tr('Dauer'), r == null ? '–' : '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}'),
      ]),
      if (review && r != null && (r.understood.isNotEmpty || r.issues.isNotEmpty || r.phase == TeamPhase.review)) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.verified_outlined, size: 15, color: verdict?.$2 ?? c.muted),
              const SizedBox(width: 6),
              Expanded(child: Text(tr('Unabhängiger Prüfer'), style: t.labelMedium?.copyWith(fontWeight: FontWeight.w700))),
              Text(verdict?.$1 ?? tr('liest …'), style: t.labelSmall?.copyWith(color: verdict?.$2 ?? c.amber, fontWeight: FontWeight.w600)),
            ]),
            if (r.understood.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('${tr('So hat er es verstanden')}: ${r.understood}', style: t.bodySmall),
            ],
            for (final i in r.issues)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 5, right: 7), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: r.fixed ? c.mint : c.amber, shape: BoxShape.circle))),
                  Expanded(child: Text(i, style: t.bodySmall)),
                ]),
              ),
          ]),
        ),
      ],
    ]);
  }
}

/// Protokoll: wer was getan hat, mit Stand.
class _RunLog extends StatelessWidget {
  const _RunLog({required this.run, required this.colorOf, this.onReport});
  final void Function(int seat)? onReport;
  final TeamRun run;
  final Color Function(int) colorOf;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final rows = <(Color, String, String, String, Color, int?)>[
      if (run.phase == TeamPhase.look || run.sources.isNotEmpty)
        (c.muted, tr('Leitung'), tr('nachgesehen, was es schon gibt'), run.phase == TeamPhase.look ? tr('läuft') : tr('fertig'), run.phase == TeamPhase.look ? c.amber : c.mint, null),
      if (run.phase != TeamPhase.look) (c.muted, tr('Leitung'), tr('Auftrag verteilt'), run.phase == TeamPhase.plan ? tr('läuft') : tr('fertig'), run.phase == TeamPhase.plan ? c.amber : c.mint, null),
      for (var i = 0; i < run.seats.length; i++)
        if (run.seats[i].task.isNotEmpty)
          (
            colorOf(i),
            run.seats[i].name,
            run.seats[i].task,
            switch (run.seats[i].state) { 'arbeitet' => tr('läuft'), 'fertig' => tr('fertig'), 'fehler' => tr('kein Beitrag'), _ => tr('wartet') },
            switch (run.seats[i].state) { 'arbeitet' => c.amber, 'fertig' => c.mint, 'fehler' => c.red, _ => c.muted },
            run.seats[i].hasReport ? i : null,
          ),
      if (run.phase.index >= TeamPhase.merge.index)
        (c.muted, tr('Leitung'), tr('Beiträge zusammengefügt'), run.phase == TeamPhase.merge ? tr('läuft') : tr('fertig'), run.phase == TeamPhase.merge ? c.amber : c.mint, null),
      if (run.phase == TeamPhase.revise || run.fixed)
        (c.muted, tr('Leitung'), tr('nach dem Prüfer nachgebessert'), run.phase == TeamPhase.revise ? tr('läuft') : tr('fertig'), run.phase == TeamPhase.revise ? c.amber : c.mint, null),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Protokoll').toUpperCase(), style: TextStyle(fontFamily: Ui.mono, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: c.muted)),
        const SizedBox(height: 4),
        for (final r in rows)
          InkWell(
            onTap: r.$6 == null || onReport == null ? null : () => onReport!(r.$6!),
            child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: r.$1, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              SizedBox(width: 92, child: Text(r.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: r.$1 == c.muted ? c.muted : r.$1))),
              Expanded(child: Text(r.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(fontSize: 11.5))),
              const SizedBox(width: 8),
              Text(r.$4, style: t.labelSmall?.copyWith(color: r.$5, fontSize: 10.5, fontWeight: FontWeight.w600)),
              if (r.$6 != null && onReport != null) Icon(Icons.chevron_right, size: 14, color: c.muted),
            ]),
          )),
      ]),
    );
  }
}

/// Trägt die Bewegung des Diagramms: läuft nur, solange gearbeitet wird; in Tests und bei „Bewegung reduzieren“ steht es.
class _Hub extends StatefulWidget {
  const _Hub({required this.animate, required this.build});
  final bool animate;

  /// [pulse] läuft von 0 bis 1 und beginnt wieder (0, wenn nichts läuft)
  final CustomPainter Function(double pulse) build;

  @override
  State<_Hub> createState() => _HubState();
}

class _HubState extends State<_Hub> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool get _still => WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _sync() {
    final on = widget.animate && !_still && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (on && !_c.isAnimating) {
      _c.repeat();
    } else if (!on && _c.isAnimating) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Hub old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (context, _) => CustomPaint(painter: widget.build(_c.isAnimating ? _c.value : 0)));
}

/// Knoten-Diagramm: feine Ringe, in der Mitte die Leitung als Punktwolke, auf dem Ring je Mitglied ein nummerierter
/// Knoten mit Strahlen nach außen (kräftig, wenn es arbeitet oder fertig ist).
class _HubPainter extends CustomPainter {
  _HubPainter(
      {required this.n,
      required this.colors,
      required this.states,
      required this.leadBusy,
      required this.ink,
      required this.faint,
      required this.panel,
      required this.textStyle,
      required this.lead,
      this.pulse = 0});

  /// 0…1, läuft im Kreis, solange gearbeitet wird: Leitung pulsiert, Aufträge wandern zu den arbeitenden Knoten
  final double pulse;
  final int n;
  final List<Color> colors;
  final List<String> states;
  final bool leadBusy;
  final Color ink, faint, panel;
  final TextStyle textStyle;
  final String lead;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);
    final thin = Paint()
      ..color = faint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, s * 0.27, thin);
    canvas.drawCircle(center, s * 0.44, thin..color = faint.withValues(alpha: 0.45));
    // Leitung: Punktwolke (fest ausgewürfelt, damit sie bei jedem Zeichnen gleich aussieht)
    final rnd = math.Random(7);
    final dot = Paint()..color = (leadBusy ? ink : ink.withValues(alpha: 0.55));
    final turn = leadBusy ? pulse * 2 * math.pi : 0.0;
    if (leadBusy && pulse > 0) {
      // Welle von der Leitung nach außen
      canvas.drawCircle(
          center,
          s * (0.11 + 0.15 * pulse),
          Paint()
            ..color = ink.withValues(alpha: 0.5 * (1 - pulse))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4);
    }
    for (var i = 0; i < 90; i++) {
      final a = rnd.nextDouble() * 2 * math.pi + turn, d = math.sqrt(rnd.nextDouble()) * s * 0.105;
      canvas.drawCircle(center + Offset(math.cos(a), math.sin(a)) * d, rnd.nextDouble() * 1.1 + 0.5, dot);
    }
    final tp = TextPainter(text: TextSpan(text: lead, style: textStyle.copyWith(letterSpacing: 1.4, fontSize: 9)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, center + Offset(-tp.width / 2, s * 0.125));
    for (var i = 0; i < n; i++) {
      final p = Offset(TeamMap.node(i, n).dx * size.width, TeamMap.node(i, n).dy * size.height);
      final dir = (p - center) / (p - center).distance;
      final st = states[i];
      final on = st == 'arbeitet' || st == 'fertig';
      final col = st == 'frei' || st == 'fehler' ? faint : colors[i];
      // Speiche zur Leitung
      canvas.drawLine(center + dir * s * 0.12, p - dir * 13, Paint()
        ..color = on ? col : faint
        ..strokeWidth = on ? 1.6 : 1);
      // Strahlen nach außen mit Punkten
      final base = math.atan2(dir.dy, dir.dx);
      final r2 = math.Random(31 + i);
      for (var k = -3; k <= 3; k++) {
        final a = base + k * 0.24;
        final len = s * (0.085 + r2.nextDouble() * 0.06);
        final from = p + Offset(math.cos(a), math.sin(a)) * 13;
        final to = p + Offset(math.cos(a), math.sin(a)) * (13 + len);
        canvas.drawLine(from, to, Paint()
          ..color = (on ? ink : faint)
          ..strokeWidth = 0.9);
        canvas.drawCircle(to, on ? 2.1 : 1.6, Paint()..color = on ? (k.isEven ? col : ink) : faint);
      }
      if (st == 'arbeitet' && pulse > 0) {
        // Auftrag wandert von der Leitung zum Knoten (zwei Punkte, versetzt) …
        final from = center + dir * s * 0.12, to = p - dir * 13;
        for (final shift in const [0.0, 0.5]) {
          final k = (pulse + shift) % 1.0;
          canvas.drawCircle(Offset.lerp(from, to, k)!, 2.6, Paint()..color = col.withValues(alpha: 0.35 + 0.65 * math.sin(k * math.pi)));
        }
        // … und der Knoten pulsiert
        canvas.drawCircle(
            p,
            12 + 12 * pulse,
            Paint()
              ..color = col.withValues(alpha: 0.6 * (1 - pulse))
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
      // Knoten mit Nummer
      canvas.drawCircle(p, 12, Paint()..color = panel);
      canvas.drawCircle(p, 12, Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = st == 'arbeitet' ? 2.4 : 1.6);
      if (st == 'fertig') canvas.drawCircle(p, 12, Paint()..color = col.withValues(alpha: 0.18));
      final np = TextPainter(text: TextSpan(text: _no(i), style: textStyle.copyWith(color: col == faint ? ink : col)), textDirection: TextDirection.ltr)..layout();
      np.paint(canvas, p - Offset(np.width / 2, np.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _HubPainter old) => true;
}

/// Ablauf als Leiste: Verteilen → Arbeiten → Zusammenfügen → Prüfen → Fertig.
class _PhaseStrip extends StatelessWidget {
  const _PhaseStrip({required this.run, required this.review, required this.active});
  final TeamRun? run;
  final bool review;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final steps = <(TeamPhase, String)>[
      (TeamPhase.look, tr('Nachsehen')),
      (TeamPhase.plan, tr('Verteilen')),
      (TeamPhase.work, tr('Arbeiten')),
      (TeamPhase.merge, tr('Zusammenfügen')),
      if (review) (TeamPhase.review, tr('Prüfen')),
      (TeamPhase.done, tr('Fertig')),
    ];
    if (run != null && run!.paused && run!.phase != TeamPhase.done) {
      return Center(child: StatusChip(tr('Pausiert – „Weiter“ setzt an derselben Stelle fort'), color: c.amber, soft: c.amberSoft, icon: Icons.pause, dense: true));
    }
    final now = run == null ? -1 : steps.indexWhere((s) => s.$1 == (run!.phase == TeamPhase.revise ? TeamPhase.review : run!.phase));
    return Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) Icon(Icons.chevron_right, size: 14, color: c.faint),
        StatusChip(
          run != null && run!.phase == TeamPhase.revise && steps[i].$1 == TeamPhase.review ? tr('Nachbessern') : steps[i].$2,
          color: now < 0 ? c.muted : (i < now || (i == now && steps[i].$1 == TeamPhase.done) ? c.mint : (i == now ? c.amber : c.muted)),
          soft: now < 0 ? c.raised : (i < now || (i == now && steps[i].$1 == TeamPhase.done) ? c.mintSoft : (i == now ? c.amberSoft : c.raised)),
          dense: true,
        ),
      ],
    ]);
  }
}
