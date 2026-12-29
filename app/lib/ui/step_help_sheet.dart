// „Hilf mir beim Umsetzen“: Schritt der Anleitung wählen, dann geht Belvin ihn mit dir durch.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/step_help.dart';
import 'theme.dart';

/// Fragt, bei welchem Schritt Belvin helfen soll.
Future<HelpStep?> pickHelpStep(BuildContext context, List<HelpStep> steps, {Set<int> done = const {}}) => showModalBottomSheet<HelpStep>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      builder: (_) => StepHelpSheet(steps: steps, done: done),
    );

class StepHelpSheet extends StatelessWidget {
  const StepHelpSheet({super.key, required this.steps, this.done = const {}});
  final List<HelpStep> steps;

  /// Hier hat Belvin schon geholfen.
  final Set<int> done;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(tr('Womit soll ich dir helfen?'), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
            child: Text(tr('Ich suche die passende Seite und gehe sie mit dir durch. Anmelden, bezahlen und absenden machst du.'),
                style: const TextStyle(fontSize: 14.5, height: 1.4)),
          ),
          Material(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(26),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final s in steps)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                  leading: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: done.contains(s.nr) ? c.mint : c.raised),
                    child: done.contains(s.nr)
                        ? const Icon(Icons.check, size: 18, color: Color(0xFF16261F))
                        : Text('${s.nr}', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                  ),
                  title: Text(s.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.35)),
                  onTap: () => Navigator.pop(context, s),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
