// Ziele: Fortschritt, Schritte zum Abhaken, Fristen – Belvin fasst regelmäßig nach.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/goals.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'quick_nav.dart';
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openGoals(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GoalsPage()));

String _d(DateTime x) => '${x.day}.${x.month}.${x.year}';

class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key});
  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  bool _busy = false;
  bool _showDone = false;

  Future<void> _add() async {
    final app = AppScope.read(context);
    final title = TextEditingController();
    final why = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Neues Ziel')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: title,
            autofocus: true,
            decoration: InputDecoration(labelText: tr('Was willst du erreichen?'), hintText: tr('z. B. Bis März ein neues E-Auto')),
          ),
          TextField(controller: why, decoration: InputDecoration(labelText: tr('Warum? (optional)'))),
          const SizedBox(height: 8),
          Text(tr('Belvin macht daraus einen Plan mit Schritten und Fristen, arbeitet Schritte vor (Recherche, Vergleich, Entwurf) und coacht dich wöchentlich. Mit einer Zahl („5000 € sparen“) misst Belvin den Fortschritt.'),
              style: TextStyle(fontSize: 12.5, color: AppColors.of(c).muted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Plan erstellen'))),
        ],
      ),
    );
    if (ok != true || title.text.trim().length < 3) return;
    setState(() => _busy = true);
    await app.createGoal(title.text.trim(), why: why.text.trim());
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _editStep(Goal g, GoalStep? s) async {
    final app = AppScope.read(context);
    final text = TextEditingController(text: s?.text ?? '');
    DateTime? due = s?.due;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(s == null ? tr('Schritt hinzufügen') : tr('Schritt bearbeiten')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: text, autofocus: true, decoration: InputDecoration(labelText: tr('Schritt'))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(due == null ? tr('Keine Frist') : '${tr('Frist')}: ${_d(due!)}')),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: c, initialDate: due ?? DateTime.now().add(const Duration(days: 7)), firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (d != null) set(() => due = d);
                },
                child: Text(tr('Frist wählen')),
              ),
            ]),
          ]),
          actions: [
            if (s != null) TextButton(onPressed: () => Navigator.pop(c, 'delete'), child: Text(tr('Löschen'))),
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, 'ok'), child: Text(tr('Speichern'))),
          ],
        ),
      ),
    );
    if (r == 'delete' && s != null) {
      if (!mounted || !await askDelete(context, s.text)) return;
      g.steps.remove(s);
    } else if (r == 'ok' && text.text.trim().isNotEmpty) {
      if (s == null) {
        g.steps.add(GoalStep(text.text.trim(), due: due));
      } else {
        s
          ..text = text.text.trim()
          ..due = due;
      }
    } else {
      return;
    }
    await app.goals.save();
  }

  /// Zum Chat wechseln – dort läuft die Vorarbeit bzw. das Gespräch sichtbar.
  void _toChat() {
    ShellControls.goSection?.call(AppSection.chat);
    openSection(context, AppSection.chat);
  }

  void _work(Goal g, GoalStep s) {
    final app = AppScope.read(context);
    if (!app.canChat) return _snack(tr('Erst ein Modell laden – dann kann Belvin vorarbeiten.'));
    _toChat();
    app.workOnStep(g, s);
  }

  void _talk(Goal g) {
    final app = AppScope.read(context);
    if (!app.canChat) return _snack(tr('Erst ein Modell laden – dann kann Belvin vorarbeiten.'));
    _toChat();
    app.discussGoal(g);
  }

  Future<void> _replan(Goal g) async {
    final app = AppScope.read(context);
    if (!app.canChat) {
      _snack(tr('Erst ein Modell laden – dann kann Belvin vorarbeiten.'));
      return;
    }
    setState(() => _busy = true);
    final n = await app.replanGoal(g);
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(n == 0 ? tr('Der Plan konnte nicht angepasst werden.') : '${tr('Plan angepasst')} – $n ${tr('Schritte')}');
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Fortschritt notieren: was passiert ist (und bei messbaren Zielen der neue Stand).
  Future<void> _note(Goal g) async {
    final app = AppScope.read(context);
    final text = TextEditingController();
    final value = TextEditingController(text: g.measurable ? goalNum(g.current) : '');
    final unit = TextEditingController(text: g.unit);
    final target = TextEditingController(text: g.target > 0 ? goalNum(g.target) : '');
    var measure = g.measurable;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(tr('Fortschritt notieren')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: text,
                autofocus: true,
                maxLines: 3,
                minLines: 1,
                decoration: InputDecoration(labelText: tr('Was ist passiert, was hakt?'), hintText: tr('z. B. Zwei Händler angeschrieben, warte auf Antwort')),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: measure,
                onChanged: (v) => set(() => measure = v),
                title: Text(tr('Messbares Ziel')),
                subtitle: Text(tr('Mit Zahl: z. B. gesparte €, gelaufene km, gewonnene Kunden')),
              ),
              if (measure)
                Row(children: [
                  Expanded(child: TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Stand jetzt')))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: target, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Ziel')))),
                  const SizedBox(width: 8),
                  SizedBox(width: 70, child: TextField(controller: unit, decoration: InputDecoration(labelText: tr('Einheit')))),
                ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Speichern'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    double? parseN(String t) => double.tryParse(t.trim().replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
    double? v;
    if (measure) {
      final tg = parseN(target.text);
      if (tg != null && tg > 0) g.target = tg;
      g.unit = unit.text.trim();
      final nv = parseN(value.text);
      if (nv != null && nv != g.current) v = nv;
    } else {
      g.target = 0;
    }
    await app.goals.note(g, text.text, value: v);
    if (text.text.trim().isEmpty && v == null) await app.goals.save();
  }

  /// Was Belvin für einen Schritt vorbereitet hat.
  void _showNote(Goal g, GoalStep s) {
    final app = AppScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.text, style: Theme.of(c).textTheme.titleMedium),
            const SizedBox(height: 10),
            Flexible(child: SingleChildScrollView(child: SelectableText(s.note))),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              if (s.chatId != null && app.conversations.any((x) => x.id == s.chatId))
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    final conv = app.conversations.firstWhere((x) => x.id == s.chatId);
                    _toChat();
                    app.selectConversation(conv);
                  },
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: Text(tr('Ganzen Chat öffnen')),
                ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  _work(g, s);
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(tr('Nochmal vorarbeiten')),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: app.goals,
      builder: (context, _) {
        final list = [for (final g in app.goals.goals) if (_showDone || g.open) g];
        final doneCount = app.goals.goals.where((g) => !g.open).length;
        return Scaffold(
          appBar: JAppBar(title: Text(tr('Ziele')), actions: [
            if (doneCount > 0)
              TextButton(onPressed: () => setState(() => _showDone = !_showDone), child: Text(_showDone ? tr('Nur offene') : '${tr('Erreichte')} ($doneCount)')),
          ]),
          floatingActionButton: FloatingActionButton.extended(onPressed: _busy ? null : _add, icon: const Icon(Icons.flag_outlined), label: Text(tr('Neues Ziel'))),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
            if (_busy) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 50),
                child: Column(children: [
                  const JunelsFigure(mood: JunelsMood.ask, size: 72, look: JunelsLook(wear: JunelsWear.explorer)),
                  const SizedBox(height: 14),
                  Text(tr('Noch keine Ziele'), style: t.titleMedium),
                  const SizedBox(height: 6),
                  Text(tr('Sag mir, was du erreichen willst – z. B. „Mein Ziel: bis März ein neues Auto“. Ich mache einen Plan, arbeite Schritte für dich vor und helfe dir dranzubleiben.'),
                      textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: c.muted)),
                ]),
              ),
            for (final g in list)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  initiallyExpanded: list.length <= 2,
                  shape: const Border(),
                  leading: SizedBox(
                    width: 42,
                    height: 42,
                    child: Stack(alignment: Alignment.center, children: [
                      CircularProgressIndicator(value: g.progress, strokeWidth: 4, backgroundColor: c.border, color: g.open ? c.mint : c.violet),
                      Text('${(g.progress * 100).round()}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  title: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    [
                      '${g.done}/${g.steps.length} ${tr('Schritte')}',
                      if (g.due != null) '${tr('bis')} ${_d(g.due!)}',
                      if (g.overdue(now).isNotEmpty) '${g.overdue(now).length} ${tr('überfällig')}',
                      if (g.pace(now) case final p?) p < -0.15 ? tr('hinter dem Zeitplan') : (p > 0.1 ? tr('vor dem Zeitplan') : tr('im Zeitplan')),
                      if (g.state == 'erreicht') tr('erreicht'),
                      if (g.state == 'pausiert') tr('pausiert'),
                    ].join(' · '),
                    style: TextStyle(color: g.overdue(now).isNotEmpty ? c.amber : c.muted, fontSize: 12.5),
                  ),
                  children: [
                    if (g.measurable)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text('${goalNum(g.current)} / ${goalNum(g.target)} ${g.unit}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            TextButton(onPressed: () => _note(g), child: Text(tr('Stand eintragen'))),
                          ]),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(value: g.metricProgress, minHeight: 8, backgroundColor: c.border, color: c.mint),
                          ),
                        ]),
                      ),
                    if (g.tip.isNotEmpty && g.open)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: c.mintSoft, borderRadius: BorderRadius.circular(12)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const JunelsFigure(mood: JunelsMood.idle, size: 26),
                          const SizedBox(width: 10),
                          Expanded(child: Text(g.tip, style: const TextStyle(fontSize: 13.5))),
                        ]),
                      ),
                    if (g.why.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Align(alignment: Alignment.centerLeft, child: Text('${tr('Warum')}: ${g.why}', style: TextStyle(color: c.muted)))),
                    for (final s in g.steps)
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: s.done,
                        onChanged: (_) => app.goals.toggle(g, s),
                        title: Text(s.text, style: TextStyle(decoration: s.done ? TextDecoration.lineThrough : null)),
                        subtitle: s.due == null
                            ? null
                            : Text(_d(s.due!), style: TextStyle(color: s.overdue(now) ? c.amber : c.faint, fontSize: 12)),
                        secondary: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (s.note.isNotEmpty)
                            IconButton(
                              tooltip: tr('Was Belvin vorbereitet hat'),
                              icon: Icon(Icons.description_outlined, size: 18, color: c.mint),
                              onPressed: () => _showNote(g, s),
                            )
                          else if (!s.done)
                            IconButton(
                              tooltip: tr('Belvin arbeitet vor – recherchiert, vergleicht, entwirft'),
                              icon: Icon(Icons.smart_toy_outlined, size: 18, color: s.agent ? c.mint : c.faint),
                              onPressed: () => _work(g, s),
                            ),
                          IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _editStep(g, s)),
                        ]),
                      ),
                    if (g.log.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('Tagebuch'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.faint)),
                          const SizedBox(height: 4),
                          for (final n in g.log.take(4))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('${n.at.day}.${n.at.month}. · ${n.text}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
                            ),
                        ]),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Wrap(spacing: 4, children: [
                        if (g.open) ...[
                          FilledButton.tonalIcon(onPressed: () => _talk(g), icon: const Icon(Icons.forum_outlined, size: 18), label: Text(tr('Besprechen'))),
                          TextButton.icon(onPressed: () => _note(g), icon: const Icon(Icons.edit_note, size: 18), label: Text(tr('Fortschritt notieren'))),
                          TextButton.icon(onPressed: _busy ? null : () => _replan(g), icon: const Icon(Icons.auto_fix_high, size: 18), label: Text(tr('Plan anpassen'))),
                        ],
                        TextButton.icon(onPressed: () => _editStep(g, null), icon: const Icon(Icons.add, size: 18), label: Text(tr('Schritt'))),
                        // Wer arbeitet vor: Belvin allein oder eines deiner Teams
                        if (app.teams.teams.isNotEmpty)
                          PopupMenuButton<String>(
                            tooltip: tr('Wer arbeitet an den Schritten vor'),
                            onSelected: (v) async {
                              g.teamId = v.isEmpty ? null : v;
                              await app.goals.save();
                              if (mounted) setState(() {});
                            },
                            itemBuilder: (_) => [
                              CheckedPopupMenuItem(value: '', checked: app.teams.byId(g.teamId ?? '') == null, child: Text(tr('Belvin allein'))),
                              for (final t in app.teams.teams) CheckedPopupMenuItem(value: t.id, checked: g.teamId == t.id, child: Text('Team ${t.name}')),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.groups_2_outlined, size: 18, color: c.mint),
                                const SizedBox(width: 6),
                                Text(app.teams.byId(g.teamId ?? '') == null ? tr('Belvin allein') : 'Team ${app.teams.byId(g.teamId!)!.name}',
                                    style: TextStyle(color: c.mint, fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          ),
                        PopupMenuButton<int>(
                          tooltip: tr('Nachfassen'),
                          onSelected: (v) async {
                            g.checkDays = v;
                            await app.goals.save();
                          },
                          itemBuilder: (_) => [
                            for (final (v, l) in [(1, tr('täglich')), (3, tr('alle 3 Tage')), (7, tr('wöchentlich')), (14, tr('alle 2 Wochen')), (0, tr('nie'))])
                              CheckedPopupMenuItem(value: v, checked: g.checkDays == v, child: Text(l)),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.notifications_active_outlined, size: 18, color: c.mint),
                              const SizedBox(width: 6),
                              Text(g.checkDays == 0 ? tr('nachfassen: nie') : '${tr('nachfassen')}: ${g.checkDays == 7 ? tr('wöchentlich') : '${g.checkDays} ${tr('Tage')}'}',
                                  style: TextStyle(color: c.mint, fontSize: 13)),
                            ]),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            g.state = g.open ? 'pausiert' : 'offen';
                            await app.goals.save();
                          },
                          icon: Icon(g.open ? Icons.pause_outlined : Icons.play_arrow_outlined, size: 18),
                          label: Text(g.open ? tr('Pausieren') : tr('Wieder aufnehmen')),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (d) => AlertDialog(
                                title: Text(tr('Ziel löschen?')),
                                content: Text(g.title),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
                                  FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Löschen'))),
                                ],
                              ),
                            );
                            if (ok == true) await app.goals.remove(g);
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(tr('Löschen')),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
          ]),
        );
      },
    );
  }
}
