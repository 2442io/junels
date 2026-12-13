// Ziele: Fortschritt, Schritte zum Abhaken, Fristen – Junels fasst regelmäßig nach.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/goals.dart';
import 'junels_figure.dart';
import 'quick_nav.dart';
import 'theme.dart';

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
          Text(tr('Junels macht daraus einen Plan mit Schritten und Fristen und fragt wöchentlich nach.'),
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
                  Text(tr('Sag mir, was du erreichen willst – z. B. „Mein Ziel: bis März ein neues Auto“. Ich mache einen Plan und fasse wöchentlich nach.'),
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
                      if (g.state == 'erreicht') tr('erreicht'),
                      if (g.state == 'pausiert') tr('pausiert'),
                    ].join(' · '),
                    style: TextStyle(color: g.overdue(now).isNotEmpty ? c.amber : c.muted, fontSize: 12.5),
                  ),
                  children: [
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
                        secondary: IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _editStep(g, s)),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Wrap(spacing: 4, children: [
                        TextButton.icon(onPressed: () => _editStep(g, null), icon: const Icon(Icons.add, size: 18), label: Text(tr('Schritt'))),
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
