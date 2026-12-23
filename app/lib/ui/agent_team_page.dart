// Agent-Team: die „Team-Runde“ (wer sitzt am Tisch, wer arbeitet gerade, was sagt der Prüfer ohne Vorwissen),
// darunter Mitglieder verwalten (höchstens 8 Agent-Profile) und einen Auftrag starten.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_scope.dart';
import 'junels_figure.dart';
import 'markdown_lite.dart';
import 'quick_nav.dart';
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

/// Kostüm eines Mitglieds: das gewählte, sonst eines nach dem Platz am Tisch (jeder sieht anders aus).
JunelsWear teamWear(TeamMember m, int index) {
  final own = junelsCostumes[m.costume];
  if (own != null) return own.$2;
  final all = junelsCostumes.values.toList();
  return all[index % all.length].$2;
}

class AgentTeamPage extends StatefulWidget {
  const AgentTeamPage({super.key, required this.teamId});
  final String teamId;

  @override
  State<AgentTeamPage> createState() => _AgentTeamPageState();
}

class _AgentTeamPageState extends State<AgentTeamPage> {
  final _task = TextEditingController();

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
        final run = app.teamBoard.run?.teamId == team.id ? app.teamBoard.run : null;
        final active = run != null && run.phase != TeamPhase.done && app.running;
        final members = [for (final m in team.members) if (app.profiles.any((p) => p.id == m.profileId)) m];
        String nameOf(TeamMember m) => app.profiles.firstWhere((p) => p.id == m.profileId).name;
        final free = [for (final p in app.profiles) if (!team.members.any((m) => m.profileId == p.id)) p];
        final full = team.members.length >= AgentTeam.maxMembers;
        return Scaffold(
          appBar: JAppBar(
            title: Text('Team ${team.name}'),
            actions: [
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
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                // ------------------------------------------------------- Team-Runde
                Panel(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                  child: Column(children: [
                    TeamRound(
                      members: [for (var i = 0; i < members.length; i++) (nameOf(members[i]), members[i].duty, teamWear(members[i], team.members.indexOf(members[i])))],
                      run: run,
                      review: team.review,
                    ),
                    const SizedBox(height: 8),
                    _PhaseStrip(run: run, review: team.review, active: active),
                  ]),
                ),
                const SizedBox(height: 12),
                // ------------------------------------------------------- Auftrag
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text(tr('Auftrag ans Team'), style: t.titleSmall)),
                      StatusChip('/${team.command}', color: c.violet, soft: c.violetSoft, dense: true),
                    ]),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _task,
                      minLines: 2,
                      maxLines: 6,
                      decoration: InputDecoration(
                        hintText: tr('Was soll das Team erledigen? Die Leitung verteilt, jedes Mitglied arbeitet mit seinem Profil.'),
                      ),
                    ),
                    const SizedBox(height: 8),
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
                      if (active)
                        OutlinedButton.icon(onPressed: () => app.stop(), icon: const Icon(Icons.stop, size: 18), label: Text(tr('Stopp')))
                      else
                        FilledButton.icon(
                          onPressed: members.isEmpty || app.running
                              ? null
                              : () {
                                  final task = _task.text.trim();
                                  if (task.isEmpty) return;
                                  app.runTeam(team, task);
                                },
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: Text(tr('Los')),
                        ),
                    ]),
                  ]),
                ),
                if (run != null && run.phase == TeamPhase.done && run.result.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Text(tr('Ergebnis'), style: t.titleSmall)),
                        if (team.review)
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
                      const SizedBox(height: 8),
                      MarkdownLite(run.result),
                      if (run.issues.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(tr('Das hat der Prüfer ohne Vorwissen bemängelt:'), style: t.labelMedium),
                        for (final i in run.issues) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $i', style: t.bodySmall)),
                      ],
                    ]),
                  ),
                ],
                // ------------------------------------------------------- Mitglieder
                SectionLabel('${tr('Mitglieder')} (${team.members.length}/${AgentTeam.maxMembers})',
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                    trailing: PopupMenuButton<String>(
                      enabled: !full && free.isNotEmpty && !active,
                      tooltip: full ? tr('Höchstens 8 Agents je Team') : tr('Agent-Profil hinzufügen'),
                      onSelected: (id) {
                        if (team.add(id)) app.saveTeam(team);
                      },
                      itemBuilder: (_) => [for (final p in free) PopupMenuItem(value: p.id, child: Text(p.name))],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.person_add_alt, size: 18, color: full || free.isEmpty ? c.faint : c.mint),
                          const SizedBox(width: 6),
                          Text(full ? tr('Team ist voll') : tr('Hinzufügen'), style: TextStyle(color: full || free.isEmpty ? c.faint : c.mint, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    )),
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
                    name: app.profiles.where((p) => p.id == team.members[i].profileId).firstOrNull?.name ?? tr('(Profil gelöscht)'),
                    locked: active,
                    onChanged: () => app.saveTeam(team),
                    onRemove: () {
                      team.members.removeAt(i);
                      app.saveTeam(team);
                    },
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tr('Prüfer ohne Vorwissen')),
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
                    tr('Mitglieder dürfen nachschlagen (Web, Wissensbasis, Kalender lesen, rechnen) – senden, ändern oder kaufen kann im Team niemand. '
                        'Mit Cloud oder eigenem Server arbeiten sie gleichzeitig, auf dem Gerät nacheinander.'),
                    style: t.bodySmall,
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _MemberRow extends StatefulWidget {
  const _MemberRow({super.key, required this.member, required this.index, required this.name, required this.locked, required this.onChanged, required this.onRemove});
  final TeamMember member;
  final int index;
  final String name;
  final bool locked;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  State<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends State<_MemberRow> {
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
          // Kostüm: antippen wechselt zum nächsten
          Tooltip(
            message: tr('Kostüm wechseln'),
            child: InkWell(
              borderRadius: BorderRadius.circular(Ui.r),
              onTap: widget.locked
                  ? null
                  : () {
                      final keys = junelsCostumes.keys.toList();
                      final now = keys.indexOf(m.costume);
                      m.costume = keys[((now < 0 ? widget.index : now) + 1) % keys.length];
                      widget.onChanged();
                    },
              child: SizedBox(width: 56, height: 56, child: Center(child: JunelsPose(size: 40, look: JunelsLook(wear: teamWear(m, widget.index))))),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  hintText: tr('Zuständig für … (z. B. Zahlen prüfen, Quellen suchen)'),
                ),
                onChanged: (v) {
                  m.duty = v.trim();
                  widget.onChanged();
                },
              ),
            ]),
          ),
          IconButton(
            tooltip: tr('Aus dem Team nehmen'),
            icon: const Icon(Icons.close, size: 18),
            onPressed: widget.locked ? null : widget.onRemove,
          ),
        ]),
      ),
    );
  }
}

/// Die Team-Runde: Mitglieder im Kreis um die Leitung, Linien zeigen, wer gerade einen Teilauftrag hat;
/// der Prüfer ohne Vorwissen sitzt abseits – er war beim Gespräch nicht dabei.
class TeamRound extends StatelessWidget {
  const TeamRound({super.key, required this.members, this.run, this.review = true, this.height = 320});

  /// (Name, Zuständigkeit, Kostüm)
  final List<(String, String, JunelsWear)> members;
  final TeamRun? run;
  final bool review;
  final double height;

  /// Platz i von n auf dem Kreis (oben beginnend, im Uhrzeigersinn) – als Anteil der Fläche.
  static Offset seat(int i, int n) {
    final a = -math.pi / 2 + 2 * math.pi * i / math.max(n, 1);
    return Offset(0.5 + 0.36 * math.cos(a), 0.42 + 0.30 * math.sin(a));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final n = members.length;
    String stateOf(int i) => run != null && i < run!.seats.length ? run!.seats[i].state : '';
    Color ring(String s) => switch (s) { 'arbeitet' => c.amber, 'fertig' => c.mint, 'fehler' => c.red, 'frei' => c.faint, 'wartet' => c.violet, _ => c.border };
    JunelsMood mood(String s) => switch (s) { 'arbeitet' => JunelsMood.working, 'fertig' => JunelsMood.done, 'fehler' => JunelsMood.warn, _ => JunelsMood.idle };
    final phase = run?.phase;
    final leadMood = switch (phase) {
      TeamPhase.plan || TeamPhase.merge || TeamPhase.revise => JunelsMood.working,
      TeamPhase.done => JunelsMood.done,
      _ => JunelsMood.idle,
    };
    final goldMood = switch (phase) {
      TeamPhase.review => JunelsMood.working,
      TeamPhase.revise => JunelsMood.ask,
      TeamPhase.done => (run!.issues.isEmpty || run!.fixed) ? JunelsMood.done : JunelsMood.ask,
      _ => JunelsMood.idle,
    };
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        Offset at(int i) => Offset(seat(i, n).dx * w, seat(i, n).dy * h);
        final center = Offset(0.5 * w, 0.42 * h);
        final small = w < 420;
        final fig = small ? 36.0 : 44.0;
        final label = small ? 78.0 : 110.0;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RoundPainter(
                center: center,
                seats: [for (var i = 0; i < n; i++) at(i)],
                colors: [for (var i = 0; i < n; i++) ring(stateOf(i))],
                live: [for (var i = 0; i < n; i++) const {'arbeitet', 'fertig', 'wartet'}.contains(stateOf(i))],
                table: c.raised,
                tableLine: c.border,
              ),
            ),
          ),
          // Leitung in der Mitte: kennt den ganzen Auftrag
          Positioned(
            left: center.dx - 60,
            top: center.dy - 34,
            width: 120,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              JunelsPose(mood: leadMood, size: fig + 8),
              const SizedBox(height: 2),
              Text(tr('Leitung'), style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
          for (var i = 0; i < n; i++)
            Positioned(
              left: at(i).dx - label / 2,
              top: at(i).dy - fig / 2 - 6,
              width: label,
              child: Tooltip(
                message: [
                  members[i].$1,
                  if (members[i].$2.isNotEmpty) '${tr('Zuständig für')}: ${members[i].$2}',
                  if (run != null && i < run!.seats.length && run!.seats[i].task.isNotEmpty) '${tr('Teilauftrag')}: ${run!.seats[i].task}',
                ].join('\n'),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring(stateOf(i)), width: 2), color: c.panel),
                    child: JunelsPose(mood: mood(stateOf(i)), size: fig, look: JunelsLook(wear: members[i].$3)),
                  ),
                  const SizedBox(height: 2),
                  Text(members[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: t.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
                  if (stateOf(i).isNotEmpty || members[i].$2.isNotEmpty)
                    Text(
                      switch (stateOf(i)) { 'arbeitet' => tr('arbeitet …'), 'fertig' => tr('fertig'), 'fehler' => tr('kein Beitrag'), 'frei' => tr('diesmal frei'), 'wartet' => tr('ist gleich dran'), _ => members[i].$2 },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: t.labelSmall?.copyWith(color: stateOf(i).isEmpty ? c.muted : ring(stateOf(i)), fontSize: 10.5),
                    ),
                ]),
              ),
            ),
          if (n == 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 18,
              child: Text(tr('Die Plätze am Tisch sind noch frei.'), textAlign: TextAlign.center, style: t.bodySmall),
            ),
          // Prüfer ohne Vorwissen: abseits, sieht nur das Ergebnis
          if (review)
            Positioned(
              right: 4,
              bottom: 0,
              width: small ? 96 : 130,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.panel,
                    border: Border.all(color: phase == TeamPhase.review ? c.amber : (phase == TeamPhase.done ? (run!.issues.isEmpty || run!.fixed ? c.mint : c.amber) : c.border), width: 2),
                  ),
                  child: JunelsPose(mood: goldMood, size: fig - 6, look: const JunelsLook(wear: JunelsWear.detective)),
                ),
                const SizedBox(height: 2),
                Text(tr('Prüfer ohne Vorwissen'), maxLines: 2, textAlign: TextAlign.center, style: t.labelSmall?.copyWith(fontSize: 10.5, color: c.muted)),
              ]),
            ),
        ]);
      }),
    );
  }
}

class _RoundPainter extends CustomPainter {
  _RoundPainter({required this.center, required this.seats, required this.colors, required this.live, required this.table, required this.tableLine});
  final Offset center;
  final List<Offset> seats;
  final List<Color> colors;
  final List<bool> live;
  final Color table, tableLine;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) * 0.17;
    // der Tisch
    canvas.drawCircle(center, r, Paint()..color = table);
    canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = tableLine
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    // Verbindungen: Leitung ↔ Mitglied (kräftig, wenn das Mitglied einen Teilauftrag hat)
    for (var i = 0; i < seats.length; i++) {
      final d = seats[i] - center;
      final len = d.distance;
      if (len <= r) continue;
      final from = center + d / len * r;
      final to = center + d / len * (len - 30);
      canvas.drawLine(
          from,
          to,
          Paint()
            ..color = live[i] ? colors[i] : tableLine
            ..strokeWidth = live[i] ? 2 : 1
            ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(covariant _RoundPainter old) => true;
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
      (TeamPhase.plan, tr('Verteilen')),
      (TeamPhase.work, tr('Arbeiten')),
      (TeamPhase.merge, tr('Zusammenfügen')),
      if (review) (TeamPhase.review, tr('Prüfen')),
      (TeamPhase.done, tr('Fertig')),
    ];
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
