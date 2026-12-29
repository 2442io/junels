// Geführter erster Auftrag: eine kleine Aufgabe wählen, dann erklärt eine Karte im Chat, was gerade passiert –
// was Belvin tut, wo du anhalten kannst und dass nichts ohne dein OK hinausgeht.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'nav.dart';
import 'system_check.dart';
import 'theme.dart';

/// Wo der geführte Auftrag gerade steht.
enum FirstTaskStage { ask, work, approve, failed, done }

FirstTaskStage firstTaskStage({required bool running, required bool asking, required ChatEntry? last}) {
  if (asking) return FirstTaskStage.ask;
  if (running || last == null || last.role == 'user') return FirstTaskStage.work;
  if (last.error != null) return FirstTaskStage.failed;
  if (last.actions.any((a) => a['status'] == 'pending')) return FirstTaskStage.approve;
  return FirstTaskStage.done;
}

Future<void> openFirstTask(BuildContext context) async {
  final app = AppScope.read(context);
  if (!app.canChat && app.status != EngineStatus.loading) return openSystemCheck(context);
  final text = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.of(context).canvas,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
    builder: (_) => FirstTaskSheet(city: app.settings.homeCity),
  );
  if (text == null || !context.mounted) return;
  openSection(context, AppSection.chat);
  app.newConversation();
  final sending = app.send(text);
  app.setFirstTask(app.current?.id ?? '');
  await sending;
}

class FirstTaskSheet extends StatefulWidget {
  const FirstTaskSheet({super.key, this.city = '', this.initial = -1});
  final String city;
  final int initial;

  @override
  State<FirstTaskSheet> createState() => _FirstTaskSheetState();
}

class _FirstTaskSheetState extends State<FirstTaskSheet> {
  late int _pick = widget.initial;
  late final _place = TextEditingController(text: widget.city);
  final _who = TextEditingController(), _what = TextEditingController(), _own = TextEditingController();

  @override
  void dispose() {
    for (final x in [_place, _who, _what, _own]) {
      x.dispose();
    }
    super.dispose();
  }

  String? get _text {
    String v(TextEditingController x) => x.text.trim();
    return switch (_pick) {
      0 when v(_place).isNotEmpty => '${tr('Wie wird das Wetter morgen in')} ${v(_place)}?',
      1 when v(_who).isNotEmpty && v(_what).isNotEmpty => '${tr('Schreib eine WhatsApp an')} ${v(_who)}: ${v(_what)}',
      2 when v(_own).isNotEmpty => v(_own),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget field(TextEditingController ctrl, String hint, {int lines = 1}) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(controller: ctrl, minLines: 1, maxLines: lines, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: hint)),
        );
    Widget option(int i, IconData icon, String title, String sub, List<Widget> fields) {
      final on = _pick == i;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: on ? c.raised : scheme.surface,
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _pick = i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(icon, size: 22, color: c.mint),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      Text(sub, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                    ]),
                  ),
                ]),
                if (on) ...[const SizedBox(height: 4), ...fields],
              ]),
            ),
          ),
        ),
      );
    }

    final text = _text;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(tr('Dein erster Auftrag'), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
              child: Text(tr('Such dir etwas Kleines aus. Du siehst jeden Schritt, kannst jederzeit anhalten, und nichts geht hinaus ohne dein OK.'),
                  style: const TextStyle(fontSize: 14.5, height: 1.4)),
            ),
            option(0, Icons.wb_sunny_outlined, tr('Etwas nachsehen'), tr('Das Wetter von morgen. Belvin fragt vorher, ob er ins Internet darf.'), [field(_place, tr('Ort, zum Beispiel Wien'))]),
            option(1, Icons.chat_outlined, tr('Etwas vorbereiten'), tr('Eine Nachricht als Entwurf. Abschicken tust du selbst.'),
                [field(_who, tr('An wen?')), field(_what, tr('Was soll drinstehen?'), lines: 3)]),
            option(2, Icons.edit_outlined, tr('Etwas Eigenes'), tr('Schreib in deinen Worten, was du brauchst.'), [field(_own, tr('Dein Auftrag'), lines: 4)]),
            const SizedBox(height: 4),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
              onPressed: text == null ? null : () => Navigator.pop(context, text),
              child: Text(tr('Auftrag geben')),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Karte unter dem Verlauf, solange der geführte Auftrag läuft.
class FirstTaskGuide extends StatelessWidget {
  const FirstTaskGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final conv = app.current;
    if (conv == null || app.settings.firstTask.isEmpty || app.settings.firstTask != conv.id) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: app.pendingDecision,
      builder: (context, d, _) {
        final stage = firstTaskStage(running: app.runningHere, asking: app.runningHere && d != null, last: conv.entries.lastOrNull);
        final c = AppColors.of(context);
        final (title, text) = switch (stage) {
          FirstTaskStage.ask => (tr('Belvin fragt zuerst'), tr('Ins Internet geht er nur, wenn du es erlaubst. Tippe oben auf „Einmal erlauben“.')),
          FirstTaskStage.work => (tr('Belvin arbeitet'), tr('Du siehst jeden Schritt. Mit „Anhalten“ stoppst du ihn und kannst ihm sagen, was er anders machen soll.')),
          FirstTaskStage.approve => (tr('Jetzt bist du dran'), tr('Das ist erst ein Entwurf. Lies ihn durch, ändere ihn oder verwirf ihn. Ohne deinen Tipp passiert nichts.')),
          FirstTaskStage.failed => (tr('Das hat nicht geklappt'), tr('Kommt vor. Oben steht der Grund. Versuch etwas anderes, oder stell die Frage anders.')),
          FirstTaskStage.done => (tr('Geschafft'), tr('So läuft jeder Auftrag: Du sagst, was du brauchst, Belvin zeigt, was er tut, und du entscheidest.')),
        };
        final at = switch (stage) { FirstTaskStage.ask || FirstTaskStage.work => 1, FirstTaskStage.approve || FirstTaskStage.failed => 2, FirstTaskStage.done => 3 };
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(26)),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              label: '${tr('Schritt')} $at / 3',
              child: Row(children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: 6),
                  Expanded(child: Container(height: 6, decoration: BoxDecoration(color: i <= at ? c.mint : c.raised, borderRadius: BorderRadius.circular(3)))),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4)),
            if (stage != FirstTaskStage.work && stage != FirstTaskStage.ask) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                if (stage == FirstTaskStage.failed || stage == FirstTaskStage.done)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 46), shape: const StadiumBorder()),
                    onPressed: () => openFirstTask(context),
                    child: Text(stage == FirstTaskStage.done ? tr('Noch einen Auftrag') : tr('Etwas anderes')),
                  ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 46)),
                  onPressed: () => app.setFirstTask(''),
                  child: Text(stage == FirstTaskStage.done ? tr('Fertig') : tr('Ohne Begleitung weiter')),
                ),
              ]),
            ],
          ]),
        );
      },
    );
  }
}
