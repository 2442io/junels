// Vorher und Nachher untereinander – in Rückfragen („Termin ändern?“) und an überarbeiteten Entwürfen.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/changes.dart';
import 'theme.dart';

class ChangeView extends StatelessWidget {
  const ChangeView(this.change, {super.key});
  final Change change;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget half(String label, String text, Color bg, Color fg, {bool strike = false, required BorderRadius r}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(color: bg, borderRadius: r),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: fg)),
            const SizedBox(height: 2),
            Text(text, style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: fg, decoration: strike ? TextDecoration.lineThrough : null)),
          ]),
        );
    const big = Radius.circular(20), small = Radius.circular(6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(children: [
        half(tr('Vorher'), change.before, scheme.onSurface.withValues(alpha: 0.07), scheme.onSurface,
            strike: change.removes, r: const BorderRadius.vertical(top: big, bottom: small)),
        const SizedBox(height: 3),
        half(tr('Nachher'), change.removes ? tr('Entfällt') : change.after, change.removes ? c.redSoft : c.mintSoft, scheme.onSurface,
            r: const BorderRadius.vertical(top: small, bottom: big)),
      ]),
    );
  }
}

/// Rückfrage vor einer Änderung. Erkennt sie Vorher/Nachher, zeigt sie beides; sonst den Text wie bisher.
Future<bool> confirmChange(BuildContext context, String title, String detail) async {
  final (changes, rest) = parseChanges(detail);
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: changes.isEmpty ? const Icon(Icons.help_outline) : null,
      title: Text(title),
      content: changes.isEmpty
          ? Text(detail)
          : SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final x in changes) ChangeView(x),
                  if (rest.isNotEmpty) Text(rest, style: const TextStyle(fontSize: 14)),
                ]),
              ),
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(changes.isEmpty ? tr('Nein') : tr('Nichts ändern'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(changes.isEmpty ? tr('Ja, ausführen') : tr('So ändern'))),
      ],
    ),
  );
  return ok ?? false;
}

/// Überarbeiteter Entwurf: Neues hervorgehoben, Gestrichenes durchgestrichen.
class DraftDiff extends StatelessWidget {
  const DraftDiff({super.key, required this.before, required this.after});
  final String before, after;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final base = Theme.of(context).textTheme.bodyMedium;
    final d = wordDiff(before, after);
    if (d == null) return ChangeView(Change(before, after));
    return Text.rich(TextSpan(style: base, children: [
      for (final (k, s) in d)
        TextSpan(
          text: s,
          style: switch (k) {
            DiffKind.added => TextStyle(backgroundColor: c.mintSoft, fontWeight: FontWeight.w600),
            DiffKind.removed => TextStyle(color: c.faint, decoration: TextDecoration.lineThrough),
            DiffKind.same => null,
          },
        ),
    ]));
  }
}
