// Vor dem Löschen immer fragen: eine Rückfrage für die ganze App. Jede Stelle, die etwas löscht oder entfernt, geht hier durch.

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'theme.dart';

/// „‚Name‘ löschen?“ – true nur bei ausdrücklichem Ja; daneben tippen oder zurück heißt Nein.
/// [detail] = was dabei verloren geht oder bleibt, [verb] = Beschriftung (Löschen, Entfernen, Vergessen …).
Future<bool> askDelete(BuildContext context, String name, {String detail = '', String verb = 'Löschen'}) async {
  final short = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  final what = short.length > 80 ? '${short.substring(0, 78).trimRight()} …' : short;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${what.isEmpty ? '' : '„$what“ '}${isEnglish ? '– ${tr(verb).toLowerCase()}?' : '${tr(verb).toLowerCase()}?'}'),
      content: Text(tr(detail.isEmpty ? 'Das lässt sich nicht rückgängig machen.' : detail), style: const TextStyle(fontSize: 15.5, height: 1.45)),
      actions: [
        TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.of(ctx).red, foregroundColor: const Color(0xFF1B2230)),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr(verb)),
        ),
      ],
    ),
  );
  return ok ?? false;
}
