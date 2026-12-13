// Kostüm für Junels: Tüftler, Astronaut, Koch, DJ, Professor, Pirat, König – oder nach Jahreszeit und Wetter.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import 'junels_figure.dart';
import 'theme.dart';

Future<void> openCostumePicker(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => const _CostumeSheet(),
    );

class _CostumeSheet extends StatelessWidget {
  const _CostumeSheet();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final cur = app.settings.junelsCostume;
    Widget tile(String key, String label, JunelsWear? wear) {
      final on = cur == key;
      return InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => app.setCostume(key),
        child: Container(
          width: 96,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: on ? c.mint.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? c.mint : c.border),
          ),
          child: Column(children: [
            SizedBox(
              width: 58,
              height: 58,
              child: wear == null
                  ? const Icon(Icons.wb_sunny_outlined, size: 34)
                  : JunelsFigure(mood: JunelsMood.idle, size: 58, look: JunelsLook(wear: wear)),
            ),
            const SizedBox(height: 6),
            Text(tr(label), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Kostüm für Junels'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('Gilt überall, wo Junels zu sehen ist. Bei Regen kommt trotzdem der Schirm.'), style: TextStyle(color: c.muted)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: app.settings.costumeByTask,
            onChanged: app.setCostumeByTask,
            title: Text(tr('Passend zur Anfrage umziehen')),
            subtitle: Text(tr('Beim Kochen der Koch, bei der Reise der Forscher, bei der Suche der Detektiv …')),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(spacing: 10, runSpacing: 10, children: [
                tile('', 'Nach Jahreszeit', null),
                for (final e in junelsCostumes.entries) tile(e.key, e.value.$1, e.value.$2),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
