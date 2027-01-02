// Teambereich: oben die Mitglieder als Figuren, darunter drei Reiter – Berichte, Mitglieder, Regeln. Am Mac stehen die
// Teams links und der gewählte Bericht rechts daneben.

import 'package:flutter/material.dart';

import '../data/agent_face.dart';
import '../data/models.dart';
import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/team_check.dart';
import '../state/timeline.dart' show dayMonth;
import 'agent_maker_sheet.dart';
import 'kind_mark.dart';
import 'profile_editor.dart';
import 'quick_menu.dart' show areaVoice, onArea;
import 'quick_nav.dart';
import 'standup_page.dart';
import 'team_results_page.dart';
import 'team_wheel.dart';
import 'theme.dart';

Future<void> openAgentTeam(BuildContext context, String teamId, {int tab = 0}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamAreaPage(teamId: teamId, tab: tab)));

/// Neues Team anlegen (optional gleich mit einem Profil) und öffnen. [onMade]: statt zu öffnen.
Future<void> createAgentTeam(BuildContext context, {String? withProfile, void Function(AgentTeam)? onMade}) async {
  final app = AppScope.read(context);
  final name = await _askName(context, tr('Neues Team'), '');
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final t = AgentTeam(id: newId(), name: name.trim());
  if (withProfile != null) t.add(withProfile);
  app.saveTeam(t);
  if (onMade != null) return onMade(t);
  await openAgentTeam(context, t.id, tab: 1);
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

/// Auftrag schreiben; [basedOnId] = als neue Version dieses Laufs.
Future<void> openTeamOrder(BuildContext context, String teamId, {String? basedOnId}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamOrderPage(teamId: teamId, basedOnId: basedOnId)));

/// Die Mitglieder eines Teams als Plätze (ohne Auftrag).
List<WheelSeat> seatsOfTeam(AppController app, AgentTeam team, {TeamRun? live}) {
  final faces = app.agentFaces;
  return [
    for (final m in team.members)
      if (app.profiles.where((p) => p.id == m.profileId).firstOrNull case final p?)
        () {
          final role = teamRoleName(tr(p.name)), skill = team.usesAsSkill(m);
          return WheelSeat(
              name: skill ? role : faces[p.id]?.name ?? role,
              role: skill ? tr('Skill') : role,
              face: skill ? null : faces[p.id],
              skill: skill,
              state: live?.seats.where((s) => s.profileId == p.id).firstOrNull?.state ?? '');
        }(),
  ];
}

class TeamAreaPage extends StatefulWidget {
  const TeamAreaPage({super.key, this.teamId, this.tab = 0});

  /// null = das zuletzt geöffnete Team
  final String? teamId;

  /// 0 Berichte, 1 Mitglieder, 2 Regeln
  final int tab;

  /// zuletzt geöffnetes Team, solange die App läuft
  static String? last;

  @override
  State<TeamAreaPage> createState() => _TeamAreaPageState();
}

class _TeamAreaPageState extends State<TeamAreaPage> {
  late String? _teamId = widget.teamId ?? TeamAreaPage.last;
  late int _tab = widget.tab;
  String _q = '';
  bool _best = false, _all = false;

  /// Berichte: 0 alle, 1 Voice, 2 Aufträge
  int _kind = 0;
  (String, String)? _picked; // gewählter Bericht am Mac: Team, Wurzel

  void _open(AgentTeam t, {int? tab}) => setState(() {
        _teamId = TeamAreaPage.last = t.id;
        if (tab != null) _tab = tab;
        _all = false;
        _picked = null;
      });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.teams, app.teamBoard, app.teamBusy]),
      builder: (context, _) {
        final teams = app.teams.teams;
        final team = app.teams.byId(_teamId ?? '') ?? (teamTopics(teams).firstOrNull?.team ?? teams.firstOrNull);
        void fresh() => createAgentTeam(context, onMade: (t) => _open(t, tab: 1));
        if (team == null) {
          return Scaffold(
            appBar: JAppBar(title: Text(tr('Agent-Team'))),
            body: ListView(padding: Ui.page(context, 12, 96), children: [
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [for (final p in agentPeople.take(4)) Padding(padding: const EdgeInsets.only(right: 10), child: AgentFigure(face: p, size: 56))]),
                  const SizedBox(height: 12),
                  Text(tr('Noch kein Team'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(tr('Ein Team besteht aus mehreren Agents. Es sieht erst nach, was es schon gibt, arbeitet den Auftrag aus und lässt ihn unabhängig prüfen.'), style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: fresh, child: Text(tr('Team anlegen'))),
                ]),
              ),
            ]),
          );
        }
        final wide = MediaQuery.sizeOf(context).width >= 1100;
        return Scaffold(
          appBar: JAppBar(
            title: wide
                ? Text(tr('Agent-Team'))
                : PopupMenuButton<String>(
                    tooltip: tr('Team wechseln'),
                    position: PopupMenuPosition.under,
                    onSelected: (id) => id == '__new__' ? fresh() : _open(app.teams.byId(id)!),
                    itemBuilder: (_) => [
                      for (final t in teams) CheckedPopupMenuItem(value: t.id, checked: t.id == team.id, child: Text(t.name)),
                      const PopupMenuDivider(),
                      PopupMenuItem(value: '__new__', child: Text(tr('Neues Team'))),
                    ],
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down, size: 24),
                      ]),
                    ),
                  ),
            actions: [if (!wide) IconButton(tooltip: tr('Neues Team'), icon: const Icon(Icons.add), onPressed: fresh)],
          ),
          body: LayoutBuilder(builder: (context, box) {
            final edge = Ui.edge(context);
            if (box.maxWidth < 1000) {
              return ListView(padding: EdgeInsets.fromLTRB(edge, 8, edge, 110), children: _team(context, app, team, wide: false));
            }
            final topics = _topics(app, team);
            final running = _liveOf(app, team);
            final picked = _picked ?? (running != null ? (team.id, running.rootId.isEmpty ? running.id : running.rootId) : topics.firstOrNull == null ? null : (topics.first.team.id, topics.first.rootId));
            return Padding(
              padding: EdgeInsets.fromLTRB(edge, 8, edge, 20),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: (box.maxWidth * 0.17).clamp(180.0, 240.0),
                  child: ListView(children: [
                    for (final t in teams) _teamRow(context, app, t, t.id == team.id),
                    const SizedBox(height: 4),
                    Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: fresh, icon: const Icon(Icons.add, size: 20), label: Text(tr('Neues Team')))),
                  ]),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  width: (box.maxWidth * 0.33).clamp(380.0, 480.0),
                  child: ListView(padding: const EdgeInsets.only(bottom: 90), children: _team(context, app, team, wide: true, picked: picked?.$2)),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: picked == null
                      ? Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(40),
                          decoration: BoxDecoration(color: AppColors.of(context).well, borderRadius: BorderRadius.circular(28)),
                          child: Text(tr('Hier liest du die Berichte des Teams. Gib ihm oben einen Auftrag.'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                        )
                      : TeamTopicView(key: ValueKey('${picked.$1}-${picked.$2}'), teamId: picked.$1, rootId: picked.$2, embedded: true),
                ),
              ]),
            );
          }),
        );
      },
    );
  }

  TeamRun? _liveOf(AppController app, AgentTeam team) {
    final r = app.teamBoard.run;
    return r != null && r.teamId == team.id && r.phase != TeamPhase.done ? r : null;
  }

  List<TeamTopic> _topics(AppController app, AgentTeam team) {
    final q = _q.trim().toLowerCase();
    final out = [
      for (final x in teamTopics(_all ? app.teams.teams : [team]))
        if (_kind == 0 || (_kind == 1 ? '${x.latest['standup']}'.contains('voice: true') : x.latest['standup'] is! Map))
        if (q.isEmpty || x.task.toLowerCase().contains(q) || x.team.name.toLowerCase().contains(q) || '${x.latest['result']}'.toLowerCase().contains(q)) x
    ];
    if (_best) out.sort((a, b) => (b.score ?? -1).compareTo(a.score ?? -1));
    return out;
  }

  Widget _teamRow(BuildContext context, AppController app, AgentTeam t, bool on) {
    final live = _liveOf(app, t);
    final seats = seatsOfTeam(app, t);
    final last = teamTopics([t]).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? Theme.of(context).colorScheme.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _open(t),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(live != null ? tr('Arbeitet gerade') : (last == null ? tr('Noch kein Auftrag') : '${tr('Zuletzt')} ${runWhen(last.at)}'), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 14)),
              if (on && seats.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 4, runSpacing: 4, children: [for (final s in seats) AgentFigure(face: s.face, skill: s.skill, size: 32)]),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  List<Widget> _team(BuildContext context, AppController app, AgentTeam team, {required bool wide, String? picked}) {
    final live = _liveOf(app, team);
    final seats = seatsOfTeam(app, team, live: live);
    final ids = [for (final m in team.members) if (app.profiles.any((p) => p.id == m.profileId)) m.profileId];
    return [
      if (seats.isNotEmpty)
        LayoutBuilder(builder: (context, box) {
          final per = box.maxWidth >= 640 ? 8 : 4, w = box.maxWidth / per;
          return Wrap(children: [
            for (var i = 0; i < seats.length; i++)
              SizedBox(
                width: w,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => openTeamMember(context, team.id, ids[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                    child: Column(children: [
                      AgentFigure(face: seats[i].face, skill: seats[i].skill, state: seats[i].state, size: 56),
                      const SizedBox(height: 4),
                      Text(seats[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600)),
                      Text(live != null ? teamSeatLabel(seats[i].state, AppColors.of(context)).$1 : seats[i].role, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
      const SizedBox(height: 10),
      // Ein Team, zwei Wege: besprechen oder beauftragen
      if (seats.isEmpty)
        FilledButton(style: standupButton(AppColors.call, AppColors.onCall), onPressed: null, child: Text(tr('Füge zuerst Mitglieder hinzu')))
      else
        Row(children: [
          Expanded(
            child: FilledButton(
              style: standupButton(areaVoice, onArea),
              onPressed: live != null ? null : () => openStandupStart(context, team.id),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Standup starten'), maxLines: 1)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: standupButton(AppColors.call, AppColors.onCall),
              onPressed: app.running ? null : () => openTeamOrder(context, team.id),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Auftrag geben'), maxLines: 1)),
            ),
          ),
        ]),
      const SizedBox(height: 12),
      PillTabs(names: [tr('Berichte'), tr('Mitglieder'), tr('Regeln')], at: _tab, onPick: (i) => setState(() => _tab = i)),
      const SizedBox(height: 14),
      ...switch (_tab) { 1 => _members(context, app, team, seats, ids, live != null), 2 => _rules(context, app, team, live != null), _ => _reports(context, app, team, live, wide, picked) },
    ];
  }

  // ------------------------------------------------------------------- Berichte

  List<Widget> _reports(BuildContext context, AppController app, AgentTeam team, TeamRun? live, bool wide, String? picked) {
    final t = Theme.of(context).textTheme;
    final topics = _topics(app, team);
    final every = teamTopics(_all ? app.teams.teams : [team]);
    final others = app.teams.teams.any((x) => x.id != team.id && x.history.isNotEmpty);
    void show(String teamId, String root) => wide ? setState(() => _picked = (teamId, root)) : openTeamTopic(context, teamId: teamId, rootId: root);
    String day(DateTime d) {
      final n = DateTime.now(), k = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
      return k == 0 ? tr('Heute') : k == 1 ? tr('Gestern') : '${dayMonth(d)}${d.year == n.year ? '' : ' ${d.year}'}';
    }

    final seats = seatsOfTeam(app, team, live: live);
    final busy = seats.where((s) => s.state == 'arbeitet').firstOrNull;
    return [
      if (live != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            onTap: () => show(team.id, live.rootId.isEmpty ? live.id : live.rootId),
            child: Row(children: [
              AgentFigure(face: busy?.face, skill: busy?.skill ?? false, state: 'arbeitet', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(live.task, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
                  Text(busy == null ? (app.statusMessage ?? tr('Team arbeitet …')) : '${busy.name} ${tr('arbeitet')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                ]),
              ),
              const Icon(Icons.chevron_right, size: 20),
            ]),
          ),
        ),
      if (every.any((x) => x.latest['standup'] is Map)) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, n) in [tr('Alle'), 'Voice', tr('Aufträge')].indexed) ChoiceChip(label: Text(n), selected: _kind == i, showCheckmark: false, onSelected: (_) => setState(() => _kind = i)),
        ]),
        const SizedBox(height: 10),
      ],
      if (every.length > 5 || others || _all || _q.isNotEmpty) ...[
        if (every.length > 5 || _q.isNotEmpty) ...[
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: tr('Berichte durchsuchen')),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (others || _all) ...[
            ChoiceChip(label: Text(tr('Dieses Team')), selected: !_all, onSelected: (_) => setState(() => _all = false)),
            ChoiceChip(label: Text(tr('Alle Teams')), selected: _all, onSelected: (_) => setState(() => _all = true)),
          ],
          if (every.length > 1)
            TextButton.icon(onPressed: () => setState(() => _best = !_best), icon: const Icon(Icons.swap_vert, size: 18), label: Text(_best ? tr('Beste zuerst') : tr('Neueste zuerst'))),
        ]),
        const SizedBox(height: 6),
      ],
      for (var i = 0; i < topics.length; i++) ...[
        if (!_best && (i == 0 || day(topics[i].at) != day(topics[i - 1].at)))
          Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text(day(topics[i].at), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TeamTopicRow(topic: topics[i], showTeam: _all, selected: wide && topics[i].rootId == picked, onTap: () => show(topics[i].team.id, topics[i].rootId)),
        ),
      ],
      if (topics.isEmpty && live == null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_q.isNotEmpty || _kind != 0 ? tr('Nichts gefunden.') : tr('Noch keine Berichte. Gib dem Team einen Auftrag, das Ergebnis steht dann hier.'), style: t.bodyMedium),
        ),
    ];
  }

  // ------------------------------------------------------------------- Mitglieder

  List<Widget> _members(BuildContext context, AppController app, AgentTeam team, List<WheelSeat> seats, List<String> ids, bool locked) {
    final t = Theme.of(context).textTheme;
    final faces = app.agentFaces;
    final lead = app.profiles.where((p) => p.id == team.leadId).firstOrNull;
    final free = [for (final p in app.profiles) if (!team.members.any((m) => m.profileId == p.id)) p];
    final full = team.members.length >= AgentTeam.maxMembers;
    final fresh = [for (var i = 0; i < ids.length; i++) if (!seats[i].skill && !app.profiles.firstWhere((p) => p.id == ids[i]).faceOk) seats[i]];
    Widget row({required Widget figure, required String title, required String text, Widget? end, VoidCallback? onTap}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            onTap: onTap,
            child: Row(children: [
              figure,
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontSize: 14.5)),
                ]),
              ),
              const SizedBox(width: 6),
              end ?? const Icon(Icons.chevron_right, size: 20),
            ]),
          ),
        );
    return [
      if (fresh.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Passen die Namen und Gesichter?'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.onCall)),
            const SizedBox(height: 4),
            Text('${tr('Vorschlag')}: ${[for (final s in fresh) '${s.name} (${s.role})'].join(', ')}. ${tr('Jeder bekommt auch eine eigene Stimme. Zum Ändern tippe auf ein Mitglied.')}',
                style: const TextStyle(fontSize: 15, height: 1.45, color: AppColors.onCall)),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.onCall, foregroundColor: Colors.white),
              onPressed: () => app.acceptFaces(team),
              child: Text(tr('So übernehmen')),
            ),
          ]),
        ),
      // Leitung: wer verteilt, zusammenfügt und nachbessert
      row(
        figure: AgentFigure(face: lead == null ? null : faces[lead.id], size: 52),
        title: lead == null ? 'Belvin' : '${faces[lead.id]?.name ?? ''}, ${teamRoleName(tr(lead.name))}',
        text: tr('Leitet, verteilt und fasst zusammen'),
        onTap: () => openTeamLead(context, team.id),
        end: _AgentMenu(
          locked: locked,
          onSwap: () => swapLead(context, app, team),
          onEdit: () => openTeamLead(context, team.id),
          onClone: () => cloneLead(context, app, team),
          onRemove: lead == null
              ? null
              : () {
                  team.leadId = '';
                  app.saveTeam(team);
                },
          removeText: tr('Belvin leiten lassen'),
        ),
      ),
      for (var i = 0; i < seats.length; i++)
        if (team.members.firstWhere((m) => m.profileId == ids[i]) case final m)
          row(
            figure: AgentFigure(face: seats[i].face, skill: seats[i].skill, state: seats[i].state, size: 52),
            title: seats[i].skill ? seats[i].name : '${seats[i].name}, ${seats[i].role}',
            text: app.teamDuty(m),
            onTap: () => openTeamMember(context, team.id, ids[i]),
            end: _AgentMenu(
              locked: locked,
              onSwap: () => swapMember(context, app, team, m),
              onEdit: () => openTeamMember(context, team.id, ids[i]),
              onClone: () => cloneMember(context, app, team, m),
              onRemove: () => _removeMember(context, app, team, m),
            ),
          ),
      if (seats.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(tr('Noch niemand im Team. Füge bis zu 8 Agent-Profile hinzu und schreib dazu, wofür jedes zuständig ist.'), style: t.bodyMedium),
        ),
      const SizedBox(height: 4),
      if (full)
        Text(tr('Das Team ist voll: höchstens 8 Mitglieder.'), style: t.bodyMedium)
      else ...[
        SizedBox(height: 52, child: FilledButton(onPressed: locked ? null : () => makeAgents(context, team: team), child: Text(tr('Neues Mitglied anlegen lassen')))),
        if (free.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: TextButton(
              onPressed: locked
                  ? null
                  : () async {
                      final id = await pickAgent(context, app, title: tr('Agent hinzufügen'), not: {for (final m in team.members) m.profileId}, make: false);
                      if (id != null && team.add(id)) app.saveTeam(team);
                    },
              child: Text(tr('Vorhandenen Agent hinzufügen'), style: const TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ],
    ];
  }

  // ------------------------------------------------------------------- Regeln

  List<Widget> _rules(BuildContext context, AppController app, AgentTeam team, bool locked) {
    final t = Theme.of(context).textTheme;
    Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text(s, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)));
    Widget line(IconData icon, String s, VoidCallback onTap, {Color? color}) =>
        ListTile(minTileHeight: 54, leading: Icon(icon, size: 21, color: color), title: Text(s, style: TextStyle(fontSize: 16, color: color)), onTap: onTap);
    final plan = app.standupPlan(team);
    return [
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          ListTile(
            minTileHeight: 62,
            title: Text(tr('Ziel des Teams'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            subtitle: Text(team.goal.isSet ? '${team.goal.what}${team.goal.until == null ? '' : ', ${tr('bis')} ${goalDate(team.goal.until!)}'}' : tr('Noch keines. Dazu berichtet jeder im Standup.'), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.4)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamGoalPage(teamId: team.id))),
          ),
          ListTile(
            minTileHeight: 62,
            title: const Text('Standup', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            subtitle: Text('${tr('Auf Zuruf')}${plan == null ? '' : ', ${tr('und')} ${plan.scheduleLabel}'}', style: const TextStyle(fontSize: 15, height: 1.4)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StandupPlanPage(teamId: team.id))),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      _WayPicker(
        way: team.way,
        locked: locked,
        onChanged: (w) {
          team.way = w;
          // gemischt: ohne Auswahl wären alle Rollen Agenten – dann bliebe es beim Alten
          if (w == TeamWay.mixed && !team.members.any((m) => m.asSkill)) setState(() => _tab = 1);
          app.saveTeam(team);
        },
      ),
      title(tr('Briefing & Ergebnis')),
      Panel(child: _BriefFields(key: ValueKey('brief-${team.id}'), team: team, locked: locked, onSave: () => app.saveTeam(team))),
      title(tr('So arbeitet das Team')),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          // Ein Agent mit Skills arbeitet immer in einem durchgehenden Gespräch – dort gibt es nichts einzustellen
          if (team.way != TeamWay.skills)
            SwitchListTile(
              title: Text(tr('Aufeinander aufbauen')),
              subtitle: Text(tr('Die Mitglieder arbeiten der Reihe nach, jedes sieht die Beiträge davor. Aus: jedes arbeitet für sich, das geht mit Cloud oder eigenem Server schneller.')),
              value: team.chain,
              onChanged: locked
                  ? null
                  : (v) {
                      team.chain = v;
                      app.saveTeam(team);
                    },
            ),
          SwitchListTile(
            title: Text(tr('Unabhängiger Prüfer')),
            subtitle: Text(tr('Liest am Ende nur Auftrag und Ergebnis. Findet er Mängel, bessert die Leitung einmal nach.')),
            value: team.review,
            onChanged: locked
                ? null
                : (v) {
                    team.review = v;
                    app.saveTeam(team);
                  },
          ),
        ]),
      ),
      title(tr('Im Chat aufrufen')),
      Panel(child: Text('/${team.command} <${tr('Auftrag')}> – ${tr('so auch als geplante Aufgabe.')}', style: t.bodyMedium)),
      const SizedBox(height: 12),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          line(Icons.copy_all_outlined, tr('Team klonen'), () => _open(app.cloneTeam(team))),
          line(Icons.edit_outlined, tr('Umbenennen'), () async {
            final n = await _askName(context, tr('Team umbenennen'), team.name);
            if (n == null || n.trim().isEmpty) return;
            team.name = n.trim();
            app.saveTeam(team);
          }),
          line(Icons.delete_outline, tr('Team löschen'), () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('${tr('Team löschen')}: ${team.name}?'),
                content: Text(tr('Die Berichte des Teams gehen verloren, die Agents bleiben erhalten.')),
                actions: [
                  TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
                ],
              ),
            );
            if (ok != true || !mounted) return;
            app.deleteTeam(team);
            setState(() {
              _teamId = TeamAreaPage.last = null;
              _picked = null;
              _tab = 0;
            });
          }, color: AppColors.of(context).red),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
        child: Text(
          tr('Jedes Mitglied darf nachschlagen (Web, Wissensbasis, Kalender lesen, rechnen). Mit „Darf“ schaltest du je Mitglied frei: E-Mail und WhatsApp '
              '(als Entwurf – raus geht es erst mit deiner Freigabe im Chat), Termine eintragen, Dateien erstellen. Kaufen und Bezahlen gibt es im Team nicht. '
              'Im Modus Hybrid rechnet das Team am Hybrid-Ziel (Cloud oder eigener Server), sonst dort, wo auch der Chat rechnet. '
              'Internet: Agents, deren Profil das Internet erlaubt, schlagen ohne Rückfrage nach – sonst fragt Belvin einmal vor dem Start.'),
          style: t.bodySmall,
        ),
      ),
    ];
  }
}

// --------------------------------------------------------------------- Auftrag

class TeamOrderPage extends StatefulWidget {
  const TeamOrderPage({super.key, required this.teamId, this.basedOnId});
  final String teamId;

  /// Lauf, aus dem die nächste Beauftragung als neue Version entsteht
  final String? basedOnId;

  @override
  State<TeamOrderPage> createState() => _TeamOrderPageState();
}

class _TeamOrderPageState extends State<TeamOrderPage> {
  final _task = TextEditingController();
  late String? _basedOnId = widget.basedOnId;
  bool _improving = false;
  String? _beforeImprove; // Auftrag vor „Mit KI verbessern“ – für Rückgängig
  String? _improveNote;

  @override
  void initState() {
    super.initState();
    if (widget.basedOnId != null) {
      final h = AppScope.read(context).teams.byId(widget.teamId)?.history.where((h) => h['id'] == widget.basedOnId).firstOrNull;
      _task.text = '${h?['task'] ?? ''}';
    }
  }

  @override
  void dispose() {
    _task.dispose();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final team = app.teams.byId(widget.teamId);
    if (team == null) return Scaffold(appBar: JAppBar(title: Text(tr('Team'))), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
    final basedOn = _basedOnId == null ? null : team.history.where((h) => h['id'] == _basedOnId).firstOrNull;
    final next = basedOn == null ? 1 : ((team.versionsOf('${basedOn['root'] ?? basedOn['id']}').lastOrNull?['v'] as num?)?.toInt() ?? 1) + 1;
    return Scaffold(
      appBar: JAppBar(title: Text('${tr('Auftrag an')} ${team.name}')),
      body: ListView(padding: Ui.page(context, 8, 110), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [for (final s in seatsOfTeam(app, team)) AgentFigure(face: s.face, skill: s.skill, size: 44)]),
        const SizedBox(height: 14),
        if (basedOn != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(
                child: Text('${tr('Neue Version von')} v${basedOn['v'] ?? 1}: ${tr('Die Leitung bekommt das vorige Ergebnis mit. Ändere den Auftrag, wenn du willst.')}', style: t.bodyMedium),
              ),
              IconButton(tooltip: tr('Doch als neuer Auftrag'), icon: const Icon(Icons.close, size: 20), onPressed: () => setState(() => _basedOnId = null)),
            ]),
          ),
        TextField(
          controller: _task,
          autofocus: widget.basedOnId == null,
          minLines: 4,
          maxLines: 14,
          decoration: InputDecoration(
            hintText: team.way == TeamWay.agents
                ? tr('Was soll das Team erledigen? Die Leitung verteilt, jedes Mitglied arbeitet mit seinem Profil.')
                : tr('Was soll erledigt werden? Die Leitung holt sich nur die Rollen, die der Auftrag braucht.'),
          ),
        ),
        const SizedBox(height: 4),
        // Auftrag mit KI verbessern – mit Rückgängig
        ListenableBuilder(
          listenable: _task,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              TextButton.icon(
                onPressed: _improving || _task.text.trim().isEmpty || app.running ? null : () => _improve(team),
                icon: _improving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_fix_high, size: 18),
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
            const SizedBox(height: 14),
            _WayPicker(
              way: team.way,
              locked: app.running,
              onChanged: (w) {
                team.way = w;
                app.saveTeam(team);
                setState(() {});
              },
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, shape: const StadiumBorder(), textStyle: const TextStyle(fontFamily: Ui.font, fontSize: 16, fontWeight: FontWeight.w600)),
                onPressed: team.members.isEmpty || app.running || _improving || _task.text.trim().isEmpty
                    ? null
                    : () {
                        app.runTeam(team, _task.text.trim(), basedOn: basedOn);
                        // gleich zusehen: der Lauf steht schon im Rad
                        final run = app.teamBoard.run;
                        if (run == null || run.teamId != team.id) return Navigator.of(context).pop();
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TeamTopicPage(teamId: team.id, rootId: run.rootId.isEmpty ? run.id : run.rootId, runId: run.id)));
                      },
                child: Text(basedOn == null ? tr('Los') : '${tr('Als Version')} $next ${tr('beauftragen')}'),
              ),
            ),
            if (app.running) Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Belvin arbeitet noch. Danach kannst du den Auftrag starten.'), style: t.bodySmall)),
          ]),
        ),
      ]),
    );
  }
}

// --------------------------------------------------------------------- Austauschen, bearbeiten, klonen: für alle gleich

/// Dieselben vier Dinge an jedem Mitglied und an der Leitung.
class _AgentMenu extends StatelessWidget {
  const _AgentMenu({required this.locked, required this.onSwap, required this.onEdit, required this.onClone, this.onRemove, this.removeText});
  final bool locked;
  final VoidCallback onSwap, onEdit, onClone;
  final VoidCallback? onRemove;
  final String? removeText;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
        enabled: !locked,
        tooltip: tr('Austauschen, bearbeiten, klonen'),
        icon: const Icon(Icons.more_vert, size: 22),
        onSelected: (f) => f(),
        itemBuilder: (_) => [
          for (final (icon, text, f) in [
            (Icons.swap_horiz, tr('Austauschen'), onSwap),
            (Icons.edit_outlined, tr('Bearbeiten'), onEdit),
            (Icons.copy_all_outlined, tr('Klonen'), onClone),
            if (onRemove != null) (removeText == null ? Icons.delete_outline : Icons.undo, removeText ?? tr('Löschen'), onRemove!),
          ])
            PopupMenuItem(value: f, child: Row(children: [Icon(icon, size: 21), const SizedBox(width: 14), Flexible(child: Text(text))])),
        ],
      );
}

/// Agent auswählen: alle mit Figur, Rolle und Aufgabe, dazu suchen. Liefert die Kennung, '' = Belvin, null = abgebrochen.
Future<String?> pickAgent(BuildContext context, AppController app, {required String title, Set<String> not = const {}, bool belvin = false, bool make = true}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => AgentPicker(app: app, title: title, not: not, belvin: belvin, make: make),
    );

class AgentPicker extends StatefulWidget {
  const AgentPicker({super.key, required this.app, required this.title, this.not = const {}, this.belvin = false, this.make = true});
  final AppController app;
  final String title;

  /// diese nicht anbieten (schon im Team)
  final Set<String> not;
  final bool belvin, make;

  @override
  State<AgentPicker> createState() => _AgentPickerState();
}

class _AgentPickerState extends State<AgentPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final t = Theme.of(context).textTheme;
    final faces = app.agentFaces, q = _q.trim().toLowerCase();
    final list = [
      for (final p in app.profiles)
        if (!widget.not.contains(p.id) && (q.isEmpty || '${faces[p.id]?.name} ${tr(p.name)} ${p.systemPrompt}'.toLowerCase().contains(q))) p
    ];
    Widget row(Widget figure, String title, String text, String id) => ListTile(
          minTileHeight: 68,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: figure,
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          subtitle: text.isEmpty ? null : Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontSize: 14.5)),
          onTap: () => Navigator.pop(context, id),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 12), child: Text(widget.title, style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w600))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: tr('Name oder Aufgabe suchen')),
            ),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 20), children: [
              if (widget.make && q.isEmpty)
                ListTile(
                  minTileHeight: 60,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: SizedBox(width: 46, child: Icon(Icons.auto_awesome, color: AppColors.of(context).amber)),
                  title: Text(tr('Neuen Agent anlegen lassen'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final made = await makeAgents(context);
                    if (made.isNotEmpty && context.mounted) Navigator.pop(context, made.first.id);
                  },
                ),
              if (widget.belvin && q.isEmpty) row(const AgentFigure(size: 46), 'Belvin', tr('Leitet, verteilt und fasst zusammen'), ''),
              for (final p in list) row(AgentFigure(face: faces[p.id], size: 46), '${faces[p.id]?.name ?? ''}, ${teamRoleName(tr(p.name))}', dutyFromPrompt(p.systemPrompt), p.id),
              if (list.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text(tr('Kein passender Agent gefunden.'), style: t.bodyMedium)),
            ]),
          ),
        ]),
      ),
    );
  }
}

String _call(AppController app, String id) => app.agentFaces[id]?.name ?? 'Belvin';

/// Mitglied austauschen. [page] = gerade auf seiner Seite: dort geht es mit dem neuen weiter.
Future<void> swapMember(BuildContext context, AppController app, AgentTeam team, TeamMember m, {bool page = false}) async {
  final bar = ScaffoldMessenger.of(context);
  final was = _call(app, m.profileId);
  final id = await pickAgent(context, app, title: '$was ${tr('austauschen gegen')}', not: {for (final x in team.members) x.profileId});
  if (id == null || id.isEmpty) return;
  final now = team.swap(m, id);
  if (now == null) return;
  app.saveTeam(team);
  bar.showSnackBar(SnackBar(
    content: Text('${_call(app, id)} ${tr('ersetzt')} $was. $was ${tr('bleibt als Agent erhalten.')}'),
    action: SnackBarAction(
      label: tr('Rückgängig'),
      onPressed: () {
        final t = app.teams.byId(team.id), i = t?.members.indexWhere((x) => x.profileId == id) ?? -1;
        if (t == null || i < 0) return;
        t.members[i] = m;
        app.saveTeam(t);
      },
    ),
  ));
  if (page && context.mounted) await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TeamMemberPage(teamId: team.id, profileId: id)));
}

/// Mitglied klonen – auch im vollen Team: Dann liegt die Kopie bei deinen Agents und kann das Original ersetzen.
Future<void> cloneMember(BuildContext context, AppController app, AgentTeam team, TeamMember m) async {
  final bar = ScaffoldMessenger.of(context);
  final p = app.profiles.where((p) => p.id == m.profileId).firstOrNull;
  if (p == null) return;
  final full = team.members.length >= AgentTeam.maxMembers;
  final copy = await app.duplicateProfile(p, team: full ? null : team);
  final name = _call(app, copy.id);
  bar.showSnackBar(SnackBar(
    duration: Duration(seconds: full ? 9 : 5),
    content: Text(full
        ? '$name ${tr('ist die Kopie von')} ${_call(app, p.id)}. ${tr('Das Team ist voll, deshalb liegt sie bei deinen Agents.')}'
        : '$name ${tr('ist die Kopie von')} ${_call(app, p.id)} ${tr('und jetzt im Team.')}'),
    action: full
        ? SnackBarAction(
            label: '${tr('Statt')} ${_call(app, p.id)} ${tr('einsetzen')}',
            onPressed: () {
              final t = app.teams.byId(team.id), i = t?.members.indexWhere((x) => x.profileId == p.id) ?? -1;
              if (t == null || i < 0) return;
              t.members[i] = t.members[i].cloneFor(copy.id);
              app.saveTeam(t);
            })
        : SnackBarAction(label: tr('Bearbeiten'), onPressed: () {
            if (context.mounted) openTeamMember(context, team.id, copy.id);
          }),
  ));
}

Future<void> swapLead(BuildContext context, AppController app, AgentTeam team, {bool page = false}) async {
  final was = team.leadId;
  final id = await pickAgent(context, app, title: tr('Wer soll leiten?'), not: {if (was.isNotEmpty) was}, belvin: was.isNotEmpty);
  if (id == null || !context.mounted) return;
  team.leadId = id;
  app.saveTeam(team);
  if (page) await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TeamMemberPage(teamId: team.id, profileId: id, lead: true)));
}

Future<void> cloneLead(BuildContext context, AppController app, AgentTeam team, {bool page = false}) async {
  final bar = ScaffoldMessenger.of(context), nav = Navigator.of(context);
  final was = team.leadId;
  final copy = await app.cloneLead(team);
  bar.showSnackBar(SnackBar(
    content: Text('${_call(app, copy.id)} ${tr('ist die Kopie von')} ${was.isEmpty ? 'Belvin' : _call(app, was)} ${tr('und leitet jetzt.')}'),
    action: SnackBarAction(
      label: tr('Rückgängig'),
      onPressed: () {
        final t = app.teams.byId(team.id);
        if (t == null) return;
        t.leadId = was;
        app.saveTeam(t);
      },
    ),
  ));
  final next = MaterialPageRoute<void>(builder: (_) => TeamMemberPage(teamId: team.id, profileId: copy.id, lead: true));
  if (page && context.mounted) await nav.pushReplacement(next);
}

Future<void> openTeamLead(BuildContext context, String teamId) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => TeamMemberPage(teamId: teamId, profileId: AppScope.read(context).teams.byId(teamId)?.leadId ?? '', lead: true)));

// --------------------------------------------------------------------- Mitglied

Future<void> openTeamMember(BuildContext context, String teamId, String profileId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamMemberPage(teamId: teamId, profileId: profileId)));

/// Nur aus dem Team nehmen oder den Agent ganz löschen – beides erst nach Rückfrage.
/// true = entfernt
Future<bool> _removeMember(BuildContext context, AppController app, AgentTeam team, TeamMember m) async {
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
  if (r == null) return false;
  team.members.remove(m);
  app.saveTeam(team);
  if (r == 'all' && p != null) await app.deleteProfile(p);
  return true;
}

/// Ein Mitglied: wer es ist (Name, Farbe, Aussehen, Stimme), was es im Team tut und darf.
class TeamMemberPage extends StatefulWidget {
  const TeamMemberPage({super.key, required this.teamId, required this.profileId, this.lead = false});

  /// [profileId] leer = Belvin selbst (nur als Leitung)
  final String teamId, profileId;
  final bool lead;

  @override
  State<TeamMemberPage> createState() => _TeamMemberPageState();
}

class _TeamMemberPageState extends State<TeamMemberPage> {
  late final _app = AppScope.read(context);
  // immer frisch: der Abgleich kann das Team inzwischen ersetzt haben
  AgentTeam? get _team => _app.teams.byId(widget.teamId);
  TeamMember get _m => _team?.members.where((m) => m.profileId == widget.profileId).firstOrNull ?? _gone;
  late final _gone = TeamMember(profileId: widget.profileId);
  late final _leadNote = TextEditingController(text: _team?.leadNote ?? '');
  late final _name = TextEditingController(text: _face.name);
  late final _duty = TextEditingController(text: _m.duty);

  AgentProfile? get _p => _app.profiles.where((p) => p.id == widget.profileId).firstOrNull;
  AgentFace get _face => _app.agentFaces[widget.profileId] ?? agentPeople.first;

  void _save() {
    final t = _team;
    if (t != null) _app.saveTeam(t);
    if (mounted) setState(() {});
  }

  void _setFace(AgentFace f) {
    final p = _p;
    if (p == null) return;
    _app.setFace(p, f);
    setState(() {});
  }

  /// Andere Stimme: Name und Aussehen ziehen mit, solange du sie nicht selbst geändert hast.
  void _setVoice(String v) {
    final now = _face, mine = agentPeople.where((p) => p.voice == now.voice).firstOrNull, next = agentPeople.where((p) => p.voice == v).firstOrNull;
    if (next == null) return;
    final f = now == mine ? next : now.copyWith(voice: v);
    _setFace(f);
    _name.text = f.name;
  }

  Future<void> _editChecklist() async {
    final ctrl = TextEditingController(text: _m.checklist);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Checkliste')}: ${_face.name}'),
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
    setState(() => _m.checklist = v.trim());
    _save();
  }

  @override
  void dispose() {
    _name.dispose();
    _duty.dispose();
    _leadNote.dispose();
    super.dispose();
  }

  bool _locked(AppController app, AgentTeam team) => app.teamBoard.run?.teamId == team.id && app.teamBoard.run?.phase != TeamPhase.done && app.running;

  Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(s, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)));

  List<Widget> _who(BuildContext context, AppController app, AgentFace f, String role, bool skill) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final pocket = (app.settings.ttsVoiceId ?? '').startsWith('pocket');
    return <Widget>[
      Center(child: AgentFigure(face: f, skill: skill, size: 132, playful: true)),
      const SizedBox(height: 10),
      Text(skill ? role : f.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600)),
      if (!skill && f.name != role) Text(role, textAlign: TextAlign.center, style: t.bodyLarge),
      if (!skill) ...[
        title(tr('Farbe')),
        Wrap(spacing: 3, runSpacing: 4, children: [
          for (final (name, color) in agentColors)
            Semantics(
              button: true,
              selected: f.color == color,
              label: tr(name),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _setFace(f.copyWith(color: color)),
                child: Container(
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: f.color == color ? Colors.white : Colors.transparent, width: 3)),
                  child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Color(color))),
                ),
              ),
            ),
        ]),
        title(tr('Aussehen')),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final h in AgentHair.values)
            Semantics(
              button: true,
              selected: f.hair == h,
              label: tr(h.label),
              excludeSemantics: true,
              child: Material(
                color: f.hair == h ? c.raised : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _setFace(f.copyWith(hair: h)),
                  child: Padding(padding: const EdgeInsets.all(8), child: AgentFigure(face: f.copyWith(hair: h), size: 46)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final color in {for (final x in agentPeople) x.hairColor})
            Semantics(
              button: true,
              selected: f.hairColor == color,
              label: tr('Haarfarbe'),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _setFace(f.copyWith(hairColor: color)),
                child: Container(
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: f.hairColor == color ? Colors.white : Colors.transparent, width: 2)),
                  child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Color(color))),
                ),
              ),
            ),
          FilterChip(label: Text(tr('Brille')), selected: f.glasses, onSelected: (v) => _setFace(f.copyWith(glasses: v))),
        ]),
        title(tr('Name und Stimme')),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: tr('So rufst du dieses Mitglied'), isDense: true),
              onChanged: (v) {
                if (v.trim().isNotEmpty) _setFace(_face.copyWith(name: v.trim()));
              },
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('stimme-${f.voice}'),
                  initialValue: f.voice,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('Stimme'), isDense: true),
                  items: [for (final x in agentPeople) DropdownMenuItem(value: x.voice, child: Text(AppController.pocketVoiceLabel(x.voice)))],
                  onChanged: (v) => v == null ? null : _setVoice(v),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: tr('Stimme anhören'), icon: const Icon(Icons.volume_up_outlined), onPressed: () => app.hearFace(_face)),
            ]),
            if (!pocket)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr('Zum Anhören braucht es die Stimmen von Pocket TTS: Einstellungen, Voice, Stimme. Bis dahin hörst du Belvins Stimme.'), style: t.bodySmall),
              ),
          ]),
        ),
      ],
    ];
  }

  Widget _page(BuildContext context, AgentTeam team, List<Widget> actions, List<Widget> who, List<Widget> work) => Scaffold(
        appBar: JAppBar(title: Text(team.name), actions: actions),
        body: LayoutBuilder(builder: (context, box) {
          final edge = Ui.edge(context);
          if (box.maxWidth >= 900) {
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 5, child: ListView(padding: EdgeInsets.fromLTRB(edge, 8, 16, 96), children: who)),
              Expanded(flex: 7, child: ListView(padding: EdgeInsets.fromLTRB(16, 0, edge, 96), children: work)),
            ]);
          }
          return ListView(padding: EdgeInsets.fromLTRB(edge, 0, edge, 110), children: [...who, ...work]);
        }),
      );

  /// Die Leitung: dieselbe Seite wie bei einem Mitglied. Auch Belvin selbst lässt sich hier für dieses Team einstellen.
  Widget _leadPage(BuildContext context, AppController app, AgentTeam team, AgentProfile? p) {
    final t = Theme.of(context).textTheme;
    final locked = _locked(app, team);
    final who = p != null
        ? _who(context, app, _face, teamRoleName(tr(p.name)), false)
        : <Widget>[
            const Center(child: AgentFigure(size: 132, playful: true)),
            const SizedBox(height: 10),
            const Text('Belvin', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600)),
            Text(tr('Leitung'), textAlign: TextAlign.center, style: t.bodyLarge),
            const SizedBox(height: 14),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Belvins Name, Aussehen und Stimme gelten in der ganzen App. Für eine Leitung mit eigenem Gesicht klone ihn: Die Kopie übernimmt das Team und gehört nur dir.'), style: t.bodyMedium),
                const SizedBox(height: 12),
                FilledButton(onPressed: locked ? null : () => cloneLead(context, app, team, page: true), child: Text(tr('Klonen'))),
              ]),
            ),
          ];
    final work = <Widget>[
      title(tr('So soll dieses Team geleitet werden')),
      TextField(
        controller: _leadNote,
        enabled: !locked,
        minLines: 4,
        maxLines: 12,
        decoration: InputDecoration(hintText: tr('z. B. Zuerst die Zahlen prüfen lassen. Höchstens drei Empfehlungen. Bei Widersprüchen entscheidet das Red Team.'), hintMaxLines: 4),
        onChanged: (v) {
          team.leadNote = v;
          _save();
        },
      ),
      const SizedBox(height: 6),
      Text(tr('Gilt beim Verteilen, Zusammenfügen und Nachbessern, nur in diesem Team.'), style: t.bodySmall),
      if (p != null) ...[
        const SizedBox(height: 16),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: const Icon(Icons.tune),
            title: Text(tr('Anleitung, Werkzeuge und Modell')),
            enabled: !locked,
            onTap: () async {
              await editProfile(context, p, makeDefault: false);
              if (mounted) setState(() {});
            },
          ),
        ),
      ],
    ];
    return _page(context, team, [
      IconButton(tooltip: tr('Austauschen'), icon: const Icon(Icons.swap_horiz), onPressed: locked ? null : () => swapLead(context, app, team, page: true)),
      IconButton(tooltip: tr('Klonen'), icon: const Icon(Icons.copy_all_outlined), onPressed: locked ? null : () => cloneLead(context, app, team, page: true)),
    ], who, work);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final team = _team, p = _p;
    if (team != null && widget.lead) return _leadPage(context, app, team, p);
    if (team == null || p == null || !team.members.contains(_m)) {
      return Scaffold(appBar: JAppBar(title: Text(tr('Mitglied'))), body: Center(child: Text(tr('Dieses Mitglied ist nicht mehr im Team.'))));
    }
    final skill = team.usesAsSkill(_m);
    final locked = _locked(app, team);
    final f = _face, role = teamRoleName(tr(p.name));
    final who = _who(context, app, f, role, skill);

    final work = <Widget>[
      title(tr('Aufgabe im Team')),
      TextField(
        controller: _duty,
        enabled: !locked,
        minLines: 2,
        maxLines: 5,
        // leer = aus dem System-Prompt dieses Agents abgeleitet (steht hier grau), eigene Zeile überschreibt es
        decoration: InputDecoration(
          hintText: switch (app.teamDuty(TeamMember(profileId: p.id))) { '' => tr('Zuständig für … (z. B. Zahlen prüfen, Quellen suchen)'), final d => d },
          hintMaxLines: 4,
        ),
        onChanged: (v) {
          _m.duty = v.trim();
          _save();
        },
      ),
      const SizedBox(height: 12),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          // Agent oder Skill der Leitung – nur bei „Agenten mit Skills“ je Rolle wählbar
          if (team.way == TeamWay.mixed)
            SwitchListTile(
              title: Text(tr('Skill der Leitung')),
              subtitle: Text(tr('An: die Leitung arbeitet selbst nach dieser Anleitung. Aus: ein eigener Agent.')),
              value: _m.asSkill,
              onChanged: locked
                  ? null
                  : (v) {
                      _m.asSkill = v;
                      _save();
                    },
            ),
          PopupMenuButton<String>(
            enabled: !locked,
            tooltip: tr('Skill mit Anleitung und Vorlage fest zuteilen'),
            onSelected: (id) {
              _m.skillId = id == '-' ? '' : id;
              _save();
            },
            itemBuilder: (_) => [
              kindHeader(context, agent: false, title: '${tr('Skill für')} ${skill ? role : f.name}', sub: tr('Eine Anleitung, nach der dieser Agent arbeitet')),
              CheckedPopupMenuItem(value: '-', checked: _m.skillId.isEmpty, child: Text(tr('Belvin wählt passende selbst'))),
              const PopupMenuDivider(),
              for (final s in app.roleSkills) kindItem(value: s.id, name: tr(s.name), agent: false, checked: _m.skillId == s.id),
            ],
            child: ListTile(
              leading: const KindMark.skill(size: 28),
              title: Text(tr('Skill zuteilen')),
              subtitle: Text(switch (app.roleSkills.where((s) => s.id == _m.skillId).firstOrNull) { final s? => tr(s.name), _ => tr('Belvin wählt passende selbst') }),
              trailing: const Icon(Icons.chevron_right, size: 20),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.checklist),
            title: Text(_m.checks.isEmpty ? tr('Checkliste') : '${tr('Checkliste')} (${_m.checks.length})'),
            subtitle: Text(tr('Wird vor dem Abgeben durchgegangen')),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: locked ? null : _editChecklist,
          ),
        ]),
      ),
      title(tr('Darf ausführen')),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final r in TeamRight.all)
          FilterChip(
            label: Text(tr(r.label)),
            selected: _m.can.contains(r.id),
            onSelected: locked
                ? null
                : (v) {
                    v ? _m.can.add(r.id) : _m.can.remove(r.id);
                    _save();
                  },
          ),
      ]),
      const SizedBox(height: 6),
      Text(tr('Nachschlagen darf jeder. Nachrichten bleiben Entwürfe, bis du sie freigibst.'), style: t.bodySmall),
      const SizedBox(height: 16),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.tune),
            title: Text(tr('Anleitung, Werkzeuge und Modell')),
            enabled: !locked,
            onTap: () async {
              await editProfile(context, p, makeDefault: false);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            leading: const Icon(Icons.bookmark_add_outlined),
            title: Text(tr('Als Skill speichern')),
            enabled: !locked,
            onTap: () {
              final s = app.saveRoleAsSkill(_m);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Als Skill gespeichert')}: ${s.name} – ${tr('im Chat mit')} /${s.command}')));
            },
          ),
        ]),
      ),
    ];

    return _page(context, team, [
      IconButton(tooltip: tr('Austauschen'), icon: const Icon(Icons.swap_horiz), onPressed: locked ? null : () => swapMember(context, app, team, _m, page: true)),
      IconButton(tooltip: tr('Klonen'), icon: const Icon(Icons.copy_all_outlined), onPressed: locked ? null : () => cloneMember(context, app, team, _m)),
      IconButton(
        tooltip: tr('Löschen'),
        icon: const Icon(Icons.delete_outline),
        onPressed: locked
            ? null
            : () async {
                if (await _removeMember(context, app, team, _m) && context.mounted) Navigator.of(context).pop();
              },
      ),
    ], who, work);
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
