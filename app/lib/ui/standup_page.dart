// Standup: starten, sprechen, mitnehmen, nachlesen – dazu das Ziel des Teams und die feste Zeit.

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/agent_face.dart';
import '../data/models.dart';
import '../l10n.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/standup.dart';
import '../state/standup_talk.dart';
import '../state/team_reports.dart';
import '../state/timeline.dart' show dayMonth;
import 'floating_junels.dart' show immersiveLeadingWidth;
import 'junels_figure.dart';
import 'nav.dart' show ShellControls;
import 'quick_menu.dart' show areaVoice, onArea;
import 'quick_nav.dart';
import 'settings_page.dart' show VoicePicker;
import 'team_results_page.dart';
import 'team_wheel.dart';
import 'theme.dart';

Future<void> openStandupStart(BuildContext context, String teamId) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StandupStartPage(teamId: teamId)));

/// Ein fertiges, still gelaufenes Standup (oder ein anderer Bericht) mit Stimme durchgehen.
Future<void> openStandupVoice(BuildContext context, String teamId, String runId) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => StandupPage(teamId: teamId, runId: runId)));

ButtonStyle standupButton(Color bg, Color fg) => FilledButton.styleFrom(
    backgroundColor: bg,
    foregroundColor: fg,
    minimumSize: const Size(0, 54),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(fontFamily: Ui.font, fontSize: 16, fontWeight: FontWeight.w600));

Widget _fit(String s) => FittedBox(fit: BoxFit.scaleDown, child: Text(s, maxLines: 1));
/// „Ziel, bis 28. Februar“ ohne Punkt vor dem Beistrich
String goalLine(TeamGoal g) => g.until == null ? g.what : '${g.what.replaceFirst(RegExp(r'[.\s]+$'), '')}, ${tr('bis')} ${goalDate(g.until!)}';
String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String goalDate(DateTime d) => '${dayMonth(d)}${d.year == DateTime.now().year ? '' : ' ${d.year}'}';
String _minutes(int ms) => ms < 60000 ? (isEnglish ? 'under a minute' : 'unter einer Minute') : '${(ms / 60000).round()} ${(ms / 60000).round() == 1 ? tr('Minute') : tr('Minuten')}';

Color _toneOf(AgentFace? f, AppColors c) => f == null ? c.mint : Color(f.color);

class VoiceBadge extends StatelessWidget {
  const VoiceBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(color: areaVoice, borderRadius: BorderRadius.circular(13)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.graphic_eq, size: 16, color: onArea),
          SizedBox(width: 5),
          Text('Voice', style: TextStyle(fontSize: 13.5, height: 1.1, fontWeight: FontWeight.w600, color: onArea)),
        ]),
      );
}

// --------------------------------------------------------------------- Starten: worum geht es heute?

class StandupStartPage extends StatefulWidget {
  const StandupStartPage({super.key, required this.teamId, this.pick = 0});
  final String teamId;

  /// 0 Stand zum Ziel, 1 Offenes, 2 Etwas anderes
  final int pick;
  @override
  State<StandupStartPage> createState() => _StandupStartPageState();
}

class _StandupStartPageState extends State<StandupStartPage> {
  late int _pick = widget.pick;
  final _topic = TextEditingController();

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final team = app.teams.byId(widget.teamId);
    if (team == null) return Scaffold(appBar: JAppBar(title: const Text('Standup')), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
    final open = lastStandup(team)?.open ?? const <String>[];
    final ways = [
      (team.goal.isSet ? tr('Stand zum Ziel') : tr('Stand der Dinge'), tr('Jeder sagt, was neu ist und was fehlt')),
      if (open.isNotEmpty) (tr('Offenes vom letzten Mal'), open.take(3).join(', ')),
      (tr('Etwas anderes'), tr('Du gibst das Thema nur für heute vor')),
    ];
    final other = ways.length - 1;
    final at = _pick >= 2 || _pick > other ? other : _pick;
    final own = at == other;
    String topic() => own ? _topic.text.trim() : (at == 1 ? open.join('; ') : '');
    final ready = !app.running && (!own || _topic.text.trim().isNotEmpty);
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Standup starten'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(children: [
            Expanded(
              child: ListView(padding: EdgeInsets.fromLTRB(Ui.edge(context), 8, Ui.edge(context), 20), children: [
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [for (final s in seatsForStandup(app, team)) AgentFigure(face: s.$1, skill: s.$2, size: team.members.length > 4 ? 48 : 64)]),
                const SizedBox(height: 16),
                Panel(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamGoalPage(teamId: team.id))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(team.goal.isSet ? '${tr('Ziel des Teams')}${team.goal.until == null ? '' : ', ${tr('bis')} ${goalDate(team.goal.until!)}'}' : tr('Noch kein Ziel'), style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 3),
                        Text(team.goal.isSet ? team.goal.what : tr('Leg fest, was das Team erreichen soll. Dann berichtet jeder genau dazu.'), style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.chevron_right, size: 22),
                  ]),
                ),
                const SizedBox(height: 22),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(tr('Worum geht es heute?'), style: const TextStyle(fontSize: 22, height: 1.25, fontWeight: FontWeight.w600))),
                const SizedBox(height: 12),
                for (final (i, w) in ways.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      inMutuallyExclusiveGroup: true,
                      checked: at == i,
                      child: Material(
                        color: at == i ? areaVoice : scheme.surface,
                        borderRadius: BorderRadius.circular(22),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('thema-$i'),
                          onTap: () => setState(() => _pick = i == other ? 2 : i),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Text(w.$1, style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: at == i ? onArea : null)),
                              const SizedBox(height: 2),
                              Text(w.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, height: 1.35, color: at == i ? onArea : null)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (own) ...[
                  const SizedBox(height: 8),
                  TextField(controller: _topic, minLines: 1, maxLines: 3, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: tr('Thema'), hintText: tr('z. B. Was darf die App kosten?'))),
                ],
                if (!app.agentVoices) ...[
                  const SizedBox(height: 16),
                  Text(tr('Eigene Stimmen für jeden gibt es mit Pocket TTS. Bis dahin sprechen alle mit Belvins Stimme.'), style: TextStyle(fontSize: 14.5, height: 1.4, color: scheme.onSurface)),
                  Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), child: VoicePicker(app: app)))), child: Text(tr('Stimme wählen')))),
                ],
              ]),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(Ui.edge(context), 6, Ui.edge(context), 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(app.running ? tr('Belvin arbeitet noch. Danach kann das Standup beginnen.') : tr('Oder sag im Gespräch: „Starte das Standup zum Thema Preise.“'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4)),
                const SizedBox(height: 12),
                FilledButton(
                  style: standupButton(areaVoice, onArea),
                  onPressed: ready ? () => Navigator.of(context).pushReplacement(MaterialPageRoute(fullscreenDialog: true, builder: (_) => StandupPage(teamId: team.id, topic: topic()))) : null,
                  child: _fit(tr('Mit Stimme starten')),
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: c.mint),
                  onPressed: ready
                      ? () {
                          unawaited(app.runStandup(team, topic: topic()));
                          Navigator.of(context).pop();
                        }
                      : null,
                  child: Text(tr('Nur als Bericht, ohne Stimme'), style: const TextStyle(fontSize: 16)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

List<(AgentFace?, bool)> seatsForStandup(AppController app, AgentTeam team) => [for (final m in team.members) if (app.profiles.any((p) => p.id == m.profileId)) (team.usesAsSkill(m) ? null : app.agentFaces[m.profileId], team.usesAsSkill(m))];

// --------------------------------------------------------------------- Das Gespräch

class StandupPage extends StatefulWidget {
  const StandupPage({super.key, required this.teamId, this.topic = '', this.runId, this.talk});
  final String teamId, topic;

  /// Fertiges Standup, das mit Stimme durchgegangen wird
  final String? runId;

  /// Für Bilder und Tests: ein vorbereitetes Gespräch ohne Ton
  final StandupTalk? talk;
  @override
  State<StandupPage> createState() => _StandupPageState();
}

class _StandupPageState extends State<StandupPage> {
  StandupTalk? _talk;

  @override
  void initState() {
    super.initState();
    ShellControls.immersive.value++;
    final app = AppScope.read(context);
    final team = app.teams.byId(widget.teamId);
    _talk = widget.talk;
    if (team == null || _talk != null) return;
    TeamRun? run;
    if (widget.runId != null) {
      run = TeamRun.fromJson(team.id, team.history.where((h) => h['id'] == widget.runId).firstOrNull);
      if (run != null && run.standup == null) run = _asStandup(run);
    }
    _talk = StandupTalk(app, team, topic: widget.topic, run: run);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_talk!.start()));
  }

  /// Ein gewöhnlicher Team-Bericht zum Durchgehen: jeder sagt den Anfang seines Beitrags, die Leitung das Ergebnis.
  /// Er wird ein eigener Eintrag, der Auftrag selbst bleibt, wie er ist.
  static TeamRun _asStandup(TeamRun old) {
    final s = Standup(topic: old.task.split('\n').first, voice: true)..stand = shortSpoken(old.result, max: 500);
    for (final x in old.seats) {
      if (x.hasReport) s.reports[x.profileId] = StandupReport(say: shortSpoken(x.result));
    }
    return TeamRun(old.teamId, standupTitle(s, fallback: tr('Besprechung')), old.seats)
      ..standup = s
      ..phase = TeamPhase.done
      ..finished = DateTime.now()
      ..lead = old.lead
      ..chatId = old.chatId;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.immersive.value = (ShellControls.immersive.value - 1).clamp(0, 9));
    _talk?.close();
    if (widget.talk == null) _talk?.dispose();
    super.dispose();
  }

  Future<void> _type(StandupTalk t) async {
    final ctrl = TextEditingController();
    final said = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Sag es')} ${t.speaker}'),
        content: TextField(controller: ctrl, autofocus: true, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))), FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Senden')))],
      ),
    );
    if (said != null) t.say(said, typed: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = _talk;
    final app = AppScope.of(context);
    if (t == null) return Scaffold(appBar: AppBar(title: const Text('Standup')), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
    return ListenableBuilder(
      listenable: Listenable.merge([t, app.teamBoard]),
      builder: (context, _) => t.phase == TalkPhase.done ? StandupTakeaway(talk: t) : _stage(context, t),
    );
  }

  Widget _stage(BuildContext context, StandupTalk t) {
    final c = AppColors.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    // kleines Handy: lieber Platz für Text und Auswahl
    final low = !wide && MediaQuery.sizeOf(context).height < 740;
    return Scaffold(
      backgroundColor: c.well,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 12, wide ? 28 : 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              // dort sitzt Belvins Symbol
              SizedBox(width: immersiveLeadingWidth(context) == null ? 4 : immersiveLeadingWidth(context)! - 12),
              Expanded(child: Text(wide ? 'Standup, ${t.team.name}' : 'Standup', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: wide ? 24 : 20, fontWeight: FontWeight.w600))),
              if (!wide)
                Container(
                  height: 36,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: c.canvas, borderRadius: BorderRadius.circular(18)),
                  child: Text('${t.notes} ${tr('notiert')}', style: const TextStyle(fontSize: 14, height: 1.1, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(width: 4),
              wide
                  ? FilledButton(style: FilledButton.styleFrom(backgroundColor: c.canvas, foregroundColor: Theme.of(context).colorScheme.onSurface, minimumSize: const Size(0, 44)), onPressed: t.finish, child: Text(tr('Beenden')))
                  : IconButton(tooltip: tr('Standup beenden'), icon: const Icon(Icons.close), onPressed: t.finish),
            ]),
            const SizedBox(height: 10),
            if (!wide) _people(context, t, false),
            Expanded(
              child: wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(width: 230, child: SingleChildScrollView(child: _people(context, t, true))),
                      const SizedBox(width: 32),
                      Expanded(child: _text(context, t, true)),
                      const SizedBox(width: 32),
                      SizedBox(width: 290, child: _noted(context, t)),
                    ])
                  : _text(context, t, false),
            ),
            const SizedBox(height: 10),
            wide
                ? Row(children: [
                    _figure(t, 112),
                    const SizedBox(width: 24),
                    Expanded(child: _status(context, t, false)),
                    _wave(t),
                    const SizedBox(width: 32),
                    SizedBox(width: 390, child: _buttons(context, t)),
                  ])
                : Column(children: [if (!low) ...[_figure(t, 88), const SizedBox(height: 8)], _status(context, t, true), if (!low) ...[const SizedBox(height: 8), _wave(t)], const SizedBox(height: 14), _buttons(context, t)]),
          ]),
        ),
      ),
    );
  }

  /// Wer berichtet: am Handy nebeneinander, am Mac untereinander
  Widget _people(BuildContext context, StandupTalk t, bool column) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    Widget one(int i) {
      final s = t.seats[i];
      final skill = t.asSkill(s.profileId);
      final on = i == t.cur, was = t.heard.contains(i) && !on;
      final name = skill ? teamRoleName(s.name) : t.nameOf(s.profileId);
      final needs = on && t.phase == TalkPhase.decide;
      final stand = on
          ? switch (t.phase) { TalkPhase.decide => tr('Wartet auf dich'), TalkPhase.listen || TalkPhase.noted => tr('Hört zu'), TalkPhase.think => tr('Denkt nach'), _ => tr('Spricht') }
          : was
              ? tr('War dran')
              : s.state == 'fehler'
                  ? tr('Kein Bericht')
                  : t.standup.reports.containsKey(s.profileId)
                      ? tr('Bereit')
                      : tr('Bereitet sich vor');
      final fig = Opacity(opacity: s.state == 'fehler' ? 0.45 : 1, child: AgentFigure(face: t.faceOf(s.profileId), skill: skill, needsYou: needs, state: s.state == 'arbeitet' && !on ? 'arbeitet' : '', size: column ? 52 : 46));
      return Semantics(
        label: '$name, $stand',
        excludeSemantics: true,
        child: Container(
          width: column ? null : 84,
          padding: EdgeInsets.symmetric(vertical: 10, horizontal: column ? 14 : 2),
          decoration: BoxDecoration(color: on ? scheme.surface : Colors.transparent, borderRadius: BorderRadius.circular(column ? 26 : 22)),
          child: column
              ? Row(children: [
                  fig,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600)),
                      Text(stand, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.3)),
                    ]),
                  ),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  fig,
                  const SizedBox(height: 4),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, height: 1.3, fontWeight: on ? FontWeight.w600 : FontWeight.w500))),
                    if (was) Padding(padding: const EdgeInsets.only(left: 3), child: Icon(Icons.check, size: 15, color: c.mint)),
                  ]),
                ]),
        ),
      );
    }

    final all = [for (var i = 0; i < t.seats.length; i++) one(i)];
    if (column) return Column(children: [for (final w in all) Padding(padding: const EdgeInsets.only(bottom: 8), child: w)]);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(constraints: BoxConstraints(minWidth: box.maxWidth), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: all)),
      ),
    );
  }

  Widget _text(BuildContext context, StandupTalk t, bool wide) {
    final c = AppColors.of(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    final rep = t.report;
    final size = wide ? 27.0 : 21.0;
    final waiting = t.phase == TalkPhase.wait;
    final cut = t.phase == TalkPhase.speak || t.phase == TalkPhase.close ? t.spoken.clamp(0, t.text.length) : t.text.length;
    final who = TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600, color: _toneOf(t.voiceNow, c));
    return ListView(padding: EdgeInsets.fromLTRB(4, wide ? 4 : 16, 4, 8), children: [
      if (t.you.isNotEmpty) ...[
        Text(tr('Du'), style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
        Text(t.you, style: const TextStyle(fontSize: 17, height: 1.4)),
        const SizedBox(height: 14),
      ],
      if (waiting)
        Text(t.run == null ? tr('Gleich geht es los …') : (t.heard.length == t.seats.length || t.run!.phase == TeamPhase.merge ? '${t.nameOf('lead')} ${tr('fasst zusammen …')}' : tr('Der nächste Bericht ist gleich fertig.')), style: TextStyle(fontSize: size, height: 1.42, fontWeight: FontWeight.w600))
      else ...[
        if (t.text.isNotEmpty) ...[
          Text(t.speaker, style: who),
          Text.rich(
            TextSpan(children: [TextSpan(text: t.text.substring(0, cut)), TextSpan(text: t.text.substring(cut), style: TextStyle(color: ink.withValues(alpha: 0.62)))]),
            style: TextStyle(fontSize: size, height: 1.42, fontWeight: FontWeight.w600),
          ),
        ],
      ],
      if (t.note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
              decoration: BoxDecoration(color: areaVoice, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.check, size: 18, color: onArea), const SizedBox(width: 8), Flexible(child: Text(t.note, style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: onArea)))]),
            ),
          ),
        ),
      if (t.phase == TalkPhase.goalCheck) ...[const SizedBox(height: 16), _goalCard(t)],
      if (rep != null && !waiting && rep.question.isNotEmpty && !t.standup.decided.any((d) => d.$1 == rep.question) && t.phase != TalkPhase.close) ...[const SizedBox(height: 16), _choice(t, rep)],
      if (rep != null && !waiting && t.you.isEmpty && t.phase != TalkPhase.close) ...[
        const SizedBox(height: 16),
        for (final (kind, text) in [for (final d in rep.done) (tr('Erledigt'), d), for (final d in rep.today) (tr('Als Nächstes'), d), if (rep.need.isNotEmpty) (tr('Braucht von dir'), rep.need)])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(color: c.canvas, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(kind, style: const TextStyle(fontSize: 13.5, height: 1.4)), Text(text, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600))])),
                if (kind == tr('Erledigt') && _source(t) != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.mint, minimumSize: const Size(0, 44)),
                    onPressed: () {
                      t.interrupt();
                      final h = _source(t)!;
                      openTeamTopic(context, teamId: t.team.id, rootId: '${h['root'] ?? h['id']}', runId: '${h['id']}', tab: 1);
                    },
                    child: Text(tr('Ansehen')),
                  ),
              ]),
            ),
          ),
      ],
      if (t.error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(t.error, style: TextStyle(fontSize: 15, height: 1.4, color: c.red))),
    ]);
  }

  /// Der letzte Auftrag, zu dem dieses Mitglied beigetragen hat
  Map<String, dynamic>? _source(StandupTalk t) => t.cur < 0
      ? null
      : t.team.history.where((h) => h['standup'] is! Map && (h['seats'] as List? ?? const []).any((s) => s is Map && s['p'] == t.seats[t.cur].profileId && '${s['r'] ?? ''}'.isNotEmpty)).firstOrNull;

  Widget _yellow(List<Widget> children) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _choice(StandupTalk t, StandupReport rep) => _yellow([
        Text(rep.question, style: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.onCall)),
        for (final (i, o) in rep.options.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton(
              key: ValueKey('wahl-$i'),
              style: FilledButton.styleFrom(
                  backgroundColor: i == 0 ? AppColors.onCall : AppColors.onCall.withValues(alpha: 0.14),
                  foregroundColor: i == 0 ? Colors.white : AppColors.onCall,
                  minimumSize: const Size(0, 54),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              onPressed: () => t.pick(i),
              child: Text(o, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)),
            ),
          ),
      ]);

  Widget _goalCard(StandupTalk t) => _yellow([
        Text(tr('Soll das das Ziel des Teams sein?'), style: const TextStyle(fontSize: 15, height: 1.35, color: AppColors.onCall)),
        const SizedBox(height: 4),
        Text(t.draft?.what ?? '', style: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.onCall)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: FilledButton(style: standupButton(AppColors.onCall, Colors.white), onPressed: () => t.confirmGoal(true), child: _fit(tr('Ja, speichern')))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(style: standupButton(AppColors.onCall.withValues(alpha: 0.14), AppColors.onCall), onPressed: () => t.confirmGoal(false), child: _fit(tr('Noch einmal')))),
        ]),
      ]);

  Widget _noted(BuildContext context, StandupTalk t) {
    final s = t.standup;
    final list = [for (final d in s.decided) (tr('Entschieden'), d.$2), for (final o in s.orders) (t.nameOf(o.who), o.text)];
    return ListView(padding: const EdgeInsets.only(top: 4), children: [
      Text(tr('Notiert'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      if (list.isEmpty) Text(tr('Was ihr beschließt, steht gleich hier. Du musst nichts mitschreiben.'), style: const TextStyle(fontSize: 15.5, height: 1.45)),
      for (final (who, text) in list)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(who, style: const TextStyle(fontSize: 14, height: 1.4)), Text(text, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600))])),
    ]);
  }

  Widget _figure(StandupTalk t, double size) => JunelsFigure(
        size: size,
        face: t.voiceNow,
        mood: switch (t.phase) {
          TalkPhase.decide || TalkPhase.goalCheck => JunelsMood.ask,
          TalkPhase.think || TalkPhase.wait => JunelsMood.working,
          TalkPhase.listen || TalkPhase.goal || TalkPhase.noted => JunelsMood.listening,
          _ => JunelsMood.info,
        },
        playful: true,
      );

  Widget _status(BuildContext context, StandupTalk t, bool center) {
    final n = t.speaker;
    final (head, sub) = switch (t.phase) {
      TalkPhase.goal => ('$n ${tr('fragt dich')}', t.hears ? tr('Sag das Ziel in einem Satz') : tr('Tippe das Ziel ein')),
      TalkPhase.goalCheck => (isEnglish ? '$n is waiting for you' : '$n wartet auf dich', tr('Sag „ja“ oder „noch einmal“')),
      TalkPhase.wait => (tr('Einen Moment'), t.app.standupParallel ? tr('Alle bereiten sich gleichzeitig vor') : tr('Am Gerät bereitet sich einer nach dem anderen vor')),
      TalkPhase.speak => ('$n ${tr('spricht')}', t.hears ? tr('Sag einen Namen, um dazwischenzureden') : tr('Tippe auf Unterbrechen, um etwas zu sagen')),
      TalkPhase.listen => ('$n ${tr('hört zu')}', t.hears ? tr('Sprich, oder sag „weiter“') : tr('Tippe, oder geh weiter')),
      TalkPhase.decide => (isEnglish ? '$n is waiting for you' : '$n wartet auf dich', (t.report?.options ?? const []).isEmpty ? tr('Sag, wie du entscheidest') : t.hears ? tr('Sag deine Wahl oder tippe eine an') : tr('Tippe eine an')),
      TalkPhase.think => ('$n ${tr('denkt nach')}', t.app.standupParallel ? '' : tr('Antwortet, sobald das Modell frei ist')),
      TalkPhase.noted => (tr('Notiert'), t.hears ? tr('Sag „weiter“, dann geht es weiter') : ''),
      _ => ('$n ${tr('fasst zusammen')}', ''),
    };
    final align = center ? TextAlign.center : TextAlign.start;
    return Semantics(
      liveRegion: true,
      child: Column(crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(head, textAlign: align, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w600)),
        Text(sub, textAlign: align, maxLines: 2, style: const TextStyle(fontSize: 14.5, height: 1.4)),
      ]),
    );
  }

  Widget _wave(StandupTalk t) => StandupWave(
        level: t.hears ? t.app.voice.level : null,
        talking: t.phase == TalkPhase.speak || t.phase == TalkPhase.close,
        color: _toneOf(t.voiceNow, AppColors.of(context)),
      );

  Widget _buttons(BuildContext context, StandupTalk t) {
    final scheme = Theme.of(context).colorScheme;
    final talking = t.phase == TalkPhase.speak || t.phase == TalkPhase.close;
    final last = t.heard.length >= t.seats.length;
    void left() {
      if (t.hears && talking) return t.interrupt();
      if (talking) t.interrupt();
      unawaited(_type(t));
    }

    final right = switch (t.phase) { TalkPhase.noted || TalkPhase.listen || TalkPhase.think => tr('Weiter'), _ => last || t.phase == TalkPhase.close ? tr('Abschließen') : tr('Nächster') };
    return Row(children: [
      Expanded(
        child: FilledButton(
          style: standupButton(scheme.onSurface.withValues(alpha: 0.24), scheme.onSurface),
          onPressed: t.phase == TalkPhase.wait ? null : left,
          child: _fit(talking ? tr('Unterbrechen') : t.phase == TalkPhase.noted ? tr('Noch etwas') : tr('Tippen')),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(child: FilledButton(style: standupButton(Colors.white, onArea), onPressed: t.phase == TalkPhase.wait ? null : t.next, child: _fit(t.phase == TalkPhase.goal || t.phase == TalkPhase.goalCheck ? tr('Ohne Ziel') : right))),
    ]);
  }
}

/// Balken in der Farbe des Agents: er spricht, oder dein Pegel
class StandupWave extends StatefulWidget {
  const StandupWave({super.key, required this.talking, required this.color, this.level});
  final bool talking;
  final Color color;
  final ValueNotifier<double>? level;
  @override
  State<StandupWave> createState() => _StandupWaveState();
}

class _StandupWaveState extends State<StandupWave> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool get _still => WidgetsBinding.instance.runtimeType.toString().contains('Test') || (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StandupWave old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_still || !widget.talking) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: AnimatedBuilder(
          animation: Listenable.merge([_a, if (widget.level != null) widget.level!]),
          builder: (context, _) => SizedBox(
            height: 24,
            width: 156,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var i = 0; i < 19; i++)
                () {
                  final mid = 1 - (i - 9).abs() / 11;
                  final beat = widget.talking ? 0.35 + 0.65 * ((i * 7 + (_a.value * 19).floor() * 5) % 11) / 10 : (widget.level?.value ?? 0).clamp(0.0, 1.0) * (0.5 + (i * 5 % 7) / 12);
                  return Container(width: 4, height: 4 + 18 * mid * beat, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)));
                }(),
            ]),
          ),
        ),
      );
}

// --------------------------------------------------------------------- Danach: was ihr mitnehmt

class StandupTakeaway extends StatefulWidget {
  const StandupTakeaway({super.key, required this.talk});
  final StandupTalk talk;
  @override
  State<StandupTakeaway> createState() => _StandupTakeawayState();
}

class _StandupTakeawayState extends State<StandupTakeaway> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.talk, s = t.standup;
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final go = s.orders.where((o) => o.on && !o.started).length;
    final mine = s.todos.where((o) => o.on && !o.started).length;
    final preparing = t.run != null && t.run!.phase != TeamPhase.done;
    Widget title(String x) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(x, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)));
    Widget row(Widget lead, String text, String sub, Color tone, {StandupItem? item}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            onTap: item == null || item.started ? null : () => setState(() => item.on = !item.on),
            child: Semantics(
              checked: item?.on,
              child: Row(children: [
                SizedBox(width: 40, child: Center(child: lead)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)), Text(sub, style: const TextStyle(fontSize: 14.5, height: 1.35))])),
                const SizedBox(width: 10),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: item?.on == false ? null : tone, border: item?.on == false ? Border.all(color: scheme.onSurface, width: 2) : null),
                  child: item?.on == false ? null : const Icon(Icons.check, size: 18, color: onArea),
                ),
              ]),
            ),
          ),
        );
    Widget du() => Text(tr('Du'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600));
    final needs = {for (final r in s.reports.entries) if (r.value.need.isNotEmpty) r.value.need: r.key};
    Future<void> start() async {
      setState(() => _busy = true);
      final nav = Navigator.of(context);
      final root = t.run!;
      await Future.any([
        app.startStandupItems(t.team, root, onRun: (r) {
          if (nav.mounted) nav.pushReplacement(MaterialPageRoute(builder: (_) => TeamTopicPage(teamId: t.team.id, rootId: r.rootId.isEmpty ? r.id : r.rootId, runId: r.id)));
        }),
        if (go > 0) Future<void>.delayed(const Duration(seconds: 2)),
      ]);
      if (go == 0 && nav.mounted) nav.pop();
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(children: [
              Expanded(
                child: ListView(padding: EdgeInsets.fromLTRB(Ui.edge(context), 18, Ui.edge(context), 12), children: [
                  Row(children: [
                    if (immersiveLeadingWidth(context) case final w?) SizedBox(width: w - 8) else ...[AgentFigure(face: t.faceOf('lead'), size: 60), const SizedBox(width: 14)],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Das nehmen wir mit'), style: const TextStyle(fontSize: 24, height: 1.25, fontWeight: FontWeight.w600)),
                        Text('${t.team.name}, ${_minutes(s.ms)}', style: const TextStyle(fontSize: 15, height: 1.4)),
                      ]),
                    ),
                  ]),
                  if (s.stand.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 0), child: Text(s.stand, style: const TextStyle(fontSize: 16, height: 1.45))),
                  if (s.decided.isNotEmpty) ...[title(tr('Entschieden')), for (final d in s.decided) row(du(), d.$2, '${d.$1}${t.nameOf(d.$3).isEmpty ? '' : ' (${t.nameOf(d.$3)})'}', areaVoice)],
                  if (s.orders.isNotEmpty) ...[
                    title(tr('Aufträge')),
                    for (final o in s.orders)
                      row(AgentFigure(face: t.faceOf(o.who), skill: t.asSkill(o.who), size: 40), o.text, '${t.nameOf(o.who)} ${o.started ? tr('arbeitet daran') : o.on ? tr('übernimmt') : tr('lässt es')}', _toneOf(t.faceOf(o.who), c), item: o),
                  ],
                  if (s.todos.isNotEmpty) ...[title(tr('Für dich')), for (final o in s.todos) row(du(), o.text, t.nameOf(needs[o.text] ?? o.who).isEmpty ? tr('Kommt in deinen Zeitlauf') : '${t.nameOf(needs[o.text] ?? o.who)} ${tr('braucht es')}', const Color(0xFFCFE6FA), item: o)],
                  if (preparing)
                    Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 0), child: Text(tr('Die übrigen Berichte entstehen noch. Du findest sie danach im Teambereich.'), style: const TextStyle(fontSize: 15, height: 1.45)))
                  else if (s.decided.isEmpty && s.orders.isEmpty && s.todos.isEmpty)
                    Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 0), child: Text(t.error.isNotEmpty && s.reports.isEmpty ? t.error : tr('Diesmal gibt es nichts zu tun.'), style: const TextStyle(fontSize: 16, height: 1.45))),
                ]),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(Ui.edge(context), 4, Ui.edge(context), 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (t.run != null && s.reports.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: c.mint, minimumSize: const Size(0, 48)),
                      onPressed: () {
                        app.keepStandup(t.team, t.run!);
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TeamTopicPage(teamId: t.team.id, rootId: t.run!.rootId.isEmpty ? t.run!.id : t.run!.rootId)));
                      },
                      child: Text(tr('Im Teambereich nachlesen'), style: const TextStyle(fontSize: 16)),
                    ),
                  const SizedBox(height: 6),
                  Row(children: [
                    if (go + mine > 0) ...[
                      Expanded(
                        child: FilledButton(
                          style: standupButton(scheme.onSurface.withValues(alpha: 0.24), scheme.onSurface),
                          onPressed: () {
                            if (t.run != null) app.keepStandup(t.team, t.run!);
                            Navigator.of(context).pop();
                          },
                          child: _fit(tr('Später')),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: go + mine > 0 ? 2 : 1,
                      child: FilledButton(
                        style: standupButton(go > 0 ? AppColors.call : c.mint, AppColors.onCall),
                        onPressed: _busy || (go > 0 && app.running) ? null : (go + mine == 0 ? () => Navigator.of(context).pop() : start),
                        child: _fit(go == 1 ? tr('1 Auftrag starten') : go > 1 ? (isEnglish ? 'Start $go tasks' : '$go Aufträge starten') : mine > 0 ? tr('Todos übernehmen') : tr('Fertig')),
                      ),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- Nachlesen

class StandupReadView extends StatefulWidget {
  const StandupReadView({super.key, required this.team, required this.run, this.embedded = false});
  final AgentTeam team;
  final TeamRun run;
  final bool embedded;
  @override
  State<StandupReadView> createState() => _StandupReadViewState();
}

class _StandupReadViewState extends State<StandupReadView> {
  int _at = -1, _play = 0;
  late final _voice = AppScope.read(context).voice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.run.standup!.seen) return;
      widget.run.standup!.seen = true;
      AppScope.read(context).keepStandup(widget.team, widget.run);
    });
  }

  @override
  void dispose() {
    if (_at >= 0) _voice.output.stop();
    _play++;
    super.dispose();
  }

  /// Nochmal hören: die Mitschrift, jeder mit seiner Stimme; deine Sätze liest niemand vor.
  Future<void> _hear(AppController app, List<StandupLine> lines) async {
    final me = ++_play;
    if (_at >= 0) {
      app.voice.output.stop();
      setState(() => _at = -1);
      return;
    }
    for (var i = 0; i < lines.length && mounted && me == _play; i++) {
      if (lines[i].who == 'du') continue;
      setState(() => _at = i);
      await app.sayAs(app.agentFaces[lines[i].who == 'lead' ? widget.team.leadId : lines[i].who], lines[i].text);
    }
    if (mounted && me == _play) setState(() => _at = -1);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final s = widget.run.standup!, lines = s.lines;
    final at = widget.run.finished ?? widget.run.started;
    AgentFace? face(String id) => app.agentFaces[id == 'lead' ? widget.team.leadId : id];
    final used = {for (final x in widget.run.seats) if (x.used.isNotEmpty) x.profileId: x.used};
    final waiting = s.orders.where((o) => o.on && !o.started).length + s.todos.where((o) => o.on && !o.started).length;
    final edge = widget.embedded ? 20.0 : Ui.edge(context);
    final body = ListView(padding: EdgeInsets.fromLTRB(edge, widget.embedded ? 20 : 8, edge, 16), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Standup, ${dayMonth(at)}', style: const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w600)),
            Text([_hm(at), if (s.voice) '${tr('Gespräch')}, ${_minutes(s.ms)}' else standupSummary(s, nameOf: (id) => face(id)?.name ?? ''), if (widget.run.device.isNotEmpty) widget.run.device].join(', '), style: const TextStyle(fontSize: 15, height: 1.4)),
          ]),
        ),
        if (s.voice) const Padding(padding: EdgeInsets.only(left: 10, top: 2), child: VoiceBadge()),
      ]),
      if (s.goal.isNotEmpty || s.topic.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 10), child: Text([if (s.topic.isNotEmpty) '${tr('Thema')}: ${s.topic}' else '${tr('Ziel')}: ${s.goal}'].join('\n'), style: const TextStyle(fontSize: 15.5, height: 1.45, fontWeight: FontWeight.w600))),
      const SizedBox(height: 18),
      for (final (i, l) in lines.indexed)
        if (l.who == 'du')
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                child: SelectableText(l.text, style: const TextStyle(fontSize: 16, height: 1.4)),
              ),
              if (l.mark.isNotEmpty) _mark(c, l.mark),
            ]),
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: i == _at ? scheme.surface : Colors.transparent, borderRadius: BorderRadius.circular(22)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AgentFigure(face: face(l.who), size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(face(l.who)?.name ?? 'Belvin', style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: _toneOf(face(l.who), c))),
                  SelectableText(l.text, style: const TextStyle(fontSize: 16, height: 1.45)),
                  if (used[l.who] case final u? when lines.indexWhere((x) => x.who == l.who) == i) Padding(padding: const EdgeInsets.only(top: 3), child: Text('Skill: ${u.join(', ')}', style: const TextStyle(fontSize: 14, height: 1.4))),
                  if (l.mark.isNotEmpty) _mark(c, l.mark),
                ]),
              ),
            ]),
          ),
      for (final (title, list) in [
        (tr('Entschieden'), [for (final d in s.decided) '${d.$1} ${d.$2}']),
        (tr('Aufträge'), [for (final o in s.orders) '${face(o.who)?.name ?? ''}: ${o.text}${o.started ? ' (${tr('gestartet')})' : ''}']),
        (tr('Für dich'), [for (final o in s.todos) o.text]),
      ])
        if (list.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 6), child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          for (final x in list) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.check, size: 19, color: c.mint)), const SizedBox(width: 10), Expanded(child: Text(x, style: const TextStyle(fontSize: 16, height: 1.4)))])),
        ],
      if (waiting > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: c.mint, minimumSize: const Size(0, 48)),
            onPressed: () {
              final t = StandupTalk(app, widget.team, run: widget.run, sound: false)..phase = TalkPhase.done;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => StandupTakeaway(talk: t)));
            },
            child: Text(tr('Auswählen, was startet'), style: const TextStyle(fontSize: 16)),
          ),
        ),
    ]);
    final button = Padding(
      padding: EdgeInsets.fromLTRB(edge, 6, edge, widget.embedded ? 20 : 88),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: standupButton(s.voice ? c.mint : areaVoice, onArea),
          onPressed: s.voice ? () => unawaited(_hear(app, lines)) : (app.running ? null : () => openStandupVoice(context, widget.team.id, widget.run.id)),
          child: _fit(s.voice ? (_at >= 0 ? tr('Anhalten') : tr('Nochmal hören')) : tr('Mit Stimme durchgehen')),
        ),
      ),
    );
    final all = Column(children: [Expanded(child: body), button]);
    return widget.embedded ? Container(clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: c.well, borderRadius: BorderRadius.circular(28)), child: all) : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: all));
  }

  Widget _mark(AppColors c, String s) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check, size: 18, color: c.mint), const SizedBox(width: 7), Flexible(child: Text(s, style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: c.mint)))]),
      );
}

// --------------------------------------------------------------------- Ziel des Teams

class TeamGoalPage extends StatefulWidget {
  const TeamGoalPage({super.key, required this.teamId});
  final String teamId;
  @override
  State<TeamGoalPage> createState() => _TeamGoalPageState();
}

class _TeamGoalPageState extends State<TeamGoalPage> {
  late final AgentTeam? _team = AppScope.read(context).teams.byId(widget.teamId);
  late final _what = TextEditingController(text: _team?.goal.what), _done = TextEditingController(text: _team?.goal.done);

  @override
  void dispose() {
    _what.dispose();
    _done.dispose();
    super.dispose();
  }

  void _save() {
    final team = _team;
    if (team == null) return;
    team.goal
      ..what = _what.text.trim()
      ..done = _done.text.trim();
    AppScope.read(context).saveTeam(team);
  }

  @override
  Widget build(BuildContext context) {
    final team = _team;
    if (team == null) return Scaffold(appBar: JAppBar(title: Text(tr('Ziel des Teams'))), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
    final g = team.goal;
    final c = AppColors.of(context);
    Widget head(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(s, style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600)));
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Ziel des Teams'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: EdgeInsets.fromLTRB(Ui.edge(context), 0, Ui.edge(context), 110), children: [
            head(tr('Was soll das Team erreichen?')),
            TextField(controller: _what, minLines: 2, maxLines: 5, onChanged: (_) => _save(), decoration: InputDecoration(hintText: tr('z. B. Die Rezept-App ist fertig und in beiden Stores veröffentlicht.'))),
            head(tr('Woran merkst du, dass es geschafft ist?')),
            TextField(controller: _done, minLines: 2, maxLines: 5, onChanged: (_) => _save(), decoration: InputDecoration(hintText: tr('z. B. 100 Familien nutzen sie jede Woche.'))),
            const SizedBox(height: 18),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ListTile(
                minTileHeight: 58,
                title: Text(tr('Bis wann'), style: const TextStyle(fontSize: 16)),
                subtitle: Text(g.until == null ? tr('Ohne Datum') : goalDate(g.until!), style: const TextStyle(fontSize: 15)),
                trailing: g.until == null
                    ? const Icon(Icons.chevron_right)
                    : IconButton(tooltip: tr('Ohne Datum'), icon: const Icon(Icons.close, size: 20), onPressed: () => setState(() {
                          g.until = null;
                          _save();
                        })),
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(context: context, initialDate: g.until != null && g.until!.isAfter(now) ? g.until! : now.add(const Duration(days: 30)), firstDate: now, lastDate: now.add(const Duration(days: 3650)));
                  if (d == null || !mounted) return;
                  setState(() {
                    g.until = d;
                    _save();
                  });
                },
              ),
            ),
            head(tr('Das beantwortet jeder im Standup')),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final (i, q) in goalQuestions.indexed)
                  SwitchListTile(
                    title: Text(tr(q), style: const TextStyle(fontSize: 16)),
                    value: g.ask[i],
                    onChanged: (v) => setState(() {
                      // mindestens eine Frage bleibt, sonst hätte niemand etwas zu sagen
                      if (!v && g.ask.where((x) => x).length == 1) return;
                      g.ask[i] = v;
                      _save();
                    }),
                  ),
              ]),
            ),
            const SizedBox(height: 22),
            FilledButton(style: standupButton(c.mint, onArea), onPressed: () => Navigator.of(context).pop(), child: _fit(tr('Fertig'))),
          ]),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- Feste Zeit

class StandupPlanPage extends StatefulWidget {
  const StandupPlanPage({super.key, required this.teamId});
  final String teamId;
  @override
  State<StandupPlanPage> createState() => _StandupPlanPageState();
}

class _StandupPlanPageState extends State<StandupPlanPage> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final team = app.teams.byId(widget.teamId);
    if (team == null) return Scaffold(appBar: JAppBar(title: const Text('Standup')), body: Center(child: Text(tr('Dieses Team gibt es nicht mehr.'))));
    final p = app.standupPlan(team);
    Future<void> set({ScheduleKind? kind, TimeOfDay? at, int? weekday}) => app.setStandupPlan(team,
        kind: kind ?? p?.schedule ?? ScheduleKind.weekdays, hour: at?.hour ?? p?.hour ?? 8, minute: at?.minute ?? p?.minute ?? 30, weekday: weekday ?? p?.weekday ?? DateTime.monday);
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w);
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Standup einrichten'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: EdgeInsets.fromLTRB(Ui.edge(context), 8, Ui.edge(context), 110), children: [
            pad(Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Auf Zuruf, mit Stimme'), style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(tr('Geht immer: Sag im Gespräch „Starte das Standup“ oder tippe im Team auf „Standup starten“.'), style: const TextStyle(fontSize: 15, height: 1.4)),
              ]),
            )),
            pad(Panel(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                SwitchListTile(
                  title: Text(tr('Zu fester Zeit, als Bericht'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  subtitle: Text(tr('Läuft still von selbst, immer zum Ziel. Du liest es und kannst es später mit Stimme durchgehen.'), style: const TextStyle(fontSize: 15, height: 1.4)),
                  value: p != null,
                  onChanged: (v) => v ? set() : app.setStandupPlan(team, kind: ScheduleKind.off),
                ),
                if (p != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final (k, n) in [(ScheduleKind.daily, tr('Täglich')), (ScheduleKind.weekdays, tr('Montag bis Freitag')), (ScheduleKind.weekly, tr('Einmal pro Woche'))])
                        ChoiceChip(label: Text(n), selected: p.schedule == k, onSelected: (_) => set(kind: k)),
                    ]),
                  ),
                  if (p.schedule == ScheduleKind.weekly)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: DropdownButtonFormField<int>(
                        initialValue: p.weekday,
                        decoration: InputDecoration(labelText: tr('Tag'), isDense: true),
                        items: [for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(tr(SavedPrompt.weekdayNames[d - 1])))],
                        onChanged: (v) => set(weekday: v),
                      ),
                    ),
                  ListTile(
                    minTileHeight: 56,
                    title: Text(tr('Uhrzeit'), style: const TextStyle(fontSize: 16)),
                    subtitle: Text('${p.timeLabel}${isEnglish ? '' : ' Uhr'}', style: const TextStyle(fontSize: 15)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: p.hour, minute: p.minute));
                      if (t != null) await set(at: t);
                    },
                  ),
                ],
              ]),
            )),
            const SizedBox(height: 4),
            FilledButton(style: standupButton(c.mint, onArea), onPressed: () => Navigator.of(context).pop(), child: _fit(tr('Fertig'))),
          ]),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- Startseite: das Standup von heute früh

class StandupCard extends StatelessWidget {
  const StandupCard({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.teams,
        builder: (context, _) {
          final o = app.openStandup;
          if (o == null) return const SizedBox.shrink();
          final (team, run) = o;
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(28)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Standup ${tr('von')} ${_hm(run.started)}, ${team.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w500, color: AppColors.onCall)),
              const SizedBox(height: 3),
              Text(standupSummary(run.standup!, nameOf: (id) => app.agentFaces[id]?.name ?? ''), style: const TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w600, color: AppColors.onCall)),
              const SizedBox(height: 12),
              Wrap(spacing: 10, children: [for (final id in run.standup!.reports.keys) AgentFigure(face: app.agentFaces[id], size: 44)]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: FilledButton(style: standupButton(AppColors.onCall, Colors.white), onPressed: () => openTeamTopic(context, teamId: team.id, rootId: run.rootId.isEmpty ? run.id : run.rootId), child: _fit(tr('Lesen')))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(style: standupButton(AppColors.onCall.withValues(alpha: 0.14), AppColors.onCall), onPressed: app.running ? null : () => openStandupVoice(context, team.id, run.id), child: _fit(tr('Mit Stimme')))),
              ]),
            ]),
          );
        },
      );
}
