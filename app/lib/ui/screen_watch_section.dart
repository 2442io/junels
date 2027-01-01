// „Im Blick“ (Mac): laufende Fenster-Beobachtungen mit Stopp per Tipp, neue starten.

import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import '../state/screen_watch.dart';
import 'theme.dart';
import 'ask_delete.dart';

class ScreenWatchSection extends StatelessWidget {
  const ScreenWatchSection({super.key});

  static String _hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _new(BuildContext context) async {
    final app = AppScope.read(context);
    final apps = app.screenApps;
    if (apps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('Erst eine App freigeben: Agent → Mac steuern.'))));
      return;
    }
    var pick = apps.first;
    final cond = TextEditingController();
    var every = 30.0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('Fenster im Blick behalten')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<(String, String)>(
              initialValue: pick,
              decoration: InputDecoration(labelText: tr('App')),
              items: [for (final a in apps) DropdownMenuItem(value: a, child: Text(a.$1))],
              onChanged: (v) => set(() => pick = v ?? pick),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: cond,
              decoration: InputDecoration(labelText: tr('Melden, wenn …'), hintText: tr('z. B. der Build fertig ist (leer = jede Änderung)')),
            ),
            const SizedBox(height: 10),
            Text('${tr('Prüfen alle')} ${every.round()} s', style: Theme.of(ctx).textTheme.bodySmall),
            Slider(value: every, min: 10, max: 300, divisions: 29, onChanged: (v) => set(() => every = v)),
            Text(tr('Belvin liest das Fenster über die Bedienungshilfen, ohne es nach vorne zu holen. Aufnahmen werden nicht gespeichert – nur das Foto eines Treffers.'),
                style: Theme.of(ctx).textTheme.bodySmall),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Starten'))),
          ],
        ),
      ),
    );
    if (ok == true) app.screenWatch.start(appId: pick.$2, appName: pick.$1, condition: cond.text, intervalSec: every.round());
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isMacOS) return const SizedBox.shrink();
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final list = app.screenWatch.watches;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(tr('Im Blick (Bildschirm)'),
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
          trailing: TextButton.icon(onPressed: () => _new(context), icon: const Icon(Icons.add, size: 18), label: Text(tr('Fenster beobachten')))),
      if (list.isEmpty)
        Panel(
          child: EmptyHint(
            icon: Icons.visibility_outlined,
            title: tr('Nichts im Blick'),
            text: tr('Sag z. B. „Sag mir Bescheid, wenn der Build in Xcode fertig ist“ – Belvin beobachtet das Fenster und meldet sich von selbst.'),
          ),
        ),
      for (final ScreenWatch w in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(children: [
              Icon(w.hit != null ? Icons.notifications_active_outlined : (w.active ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  color: w.hit != null ? c.amber : (w.active ? c.mint : c.faint)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${w.appName} · ${w.condition.isEmpty ? tr('jede Änderung') : w.condition}', style: t.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    w.hit != null
                        ? '${tr('Gemeldet')}: ${w.hit}'
                        : w.active
                            ? '${tr('alle')} ${w.interval.inSeconds} s · ${w.checks} ${tr('Prüfungen')}${w.mode == 'bild' ? ' · ${tr('per Bild')}' : ''} · ${tr('bis')} ${_hm(w.until)}'
                            : '${tr('beendet')}${w.lastNote == null ? '' : ' · ${w.lastNote}'}',
                    style: t.bodySmall?.copyWith(color: c.muted),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
              if (w.hitImage != null)
                IconButton(tooltip: tr('Foto ansehen'), icon: const Icon(Icons.image_outlined), onPressed: () => NativeFiles.open(w.hitImage!)),
              w.active
                  ? TextButton(onPressed: () => app.screenWatch.stop(w), child: Text(tr('Stopp')))
                  : IconButton(tooltip: tr('Entfernen'), icon: const Icon(Icons.close), onPressed: () async {
                      if (await askDelete(context, '', verb: 'Entfernen')) app.screenWatch.remove(w);
                    }),
            ]),
          ),
        ),
    ]);
  }
}
