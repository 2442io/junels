// Design „Begleiter“: Kopfleiste des Startbilds (Handy) und die linke Spalte am Mac.
// Ein Ort statt dreier Reiter: deine Sachen. Die ganze Liste mit Suche und Ordnern liegt hinter der Lupe.

import 'package:flutter/material.dart';

import 'settings_page.dart' show openSettings;
import '../l10n.dart';
import '../state/app_controller.dart';
import 'quick_menu.dart';
import 'sidebar.dart';
import 'system_check.dart';
import 'junels_bell.dart';
import 'theme.dart';
import 'today_view.dart' show HomeSearchField;

/// Aktives Modell als kleine Pille – antippen: Modelle & Systemcheck.
class ModelChip extends StatelessWidget {
  const ModelChip({super.key, required this.app, this.maxWidth = 150});
  final AppController app;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (dot, model) = switch (app.status) {
      EngineStatus.ready => (c.mint, app.loadedModel?.displayName ?? tr('bereit')),
      EngineStatus.loading => (c.amber, tr('lädt …')),
      EngineStatus.error => (c.red, tr('Fehler')),
      EngineStatus.none => (c.faint, app.canChat ? (app.routingLabel ?? tr('bereit')) : tr('Modell wählen')),
    };
    return Tooltip(
      message: tr('Modell & Systemcheck'),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openSettings(context, section: 'models'),
        child: Container(
          height: 44,
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 7),
            Flexible(child: Text(model, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: scheme.onSurface))),
          ]),
        ),
      ),
    );
  }
}

/// Kopfleiste am Handy: „Junels“, Lupe (alle Sachen, Suche, Ordner) und das Modell.
class StartBar extends StatelessWidget implements PreferredSizeWidget {
  const StartBar({super.key, required this.app, required this.all, required this.onAll});
  final AppController app;

  /// Die ganze Liste ist offen.
  final bool all;
  final ValueChanged<bool> onAll;

  @override
  Size get preferredSize => const Size.fromHeight(62);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(all ? 4 : 18, 8, 12, 8),
        child: Row(children: [
          if (all) IconButton(tooltip: tr('Zurück'), icon: const Icon(Icons.arrow_back), onPressed: () => onAll(false)),
          // Startbild: oben die Suche über alle Sachen (statt „Junels“) – wie am Mac
          Expanded(
            child: all
                ? Text(tr('Alle Sachen'), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3))
                : const HomeSearchField(),
          ),
          const SizedBox(width: 6),
          const JunelsBell(),
          // Das Feld unten sucht mit – hier oben steht das Modell nur, wenn etwas fehlt oder lädt
          if (!app.canChat || app.status == EngineStatus.loading || app.status == EngineStatus.error) ModelChip(app: app, maxWidth: 150),
        ]),
      ),
    );
  }
}

/// Mac: links nur die schmale Symbolleiste (Schnellmenü). Der Faden steht in der Mitte – wie am Handy.
/// „Alle Sachen“ (Suche, Ordner) klappt bei Bedarf daneben auf.
class DesktopSachen extends StatelessWidget {
  const DesktopSachen({super.key, required this.app, required this.onHome});
  final AppController app;

  /// Zurück zum Faden (falls gerade ein anderer Bereich oder eine Sache offen ist).
  final VoidCallback onHome;

  /// Die ganze Liste ist aufgeklappt.
  static final all = ValueNotifier<bool>(false);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: all,
        builder: (context, open, _) => Row(children: [
          QuickRail(
            app: app,
            home: !open,
            onHome: () {
              all.value = false;
              onHome();
              app.goHome();
            },
          ),
          if (open)
            Expanded(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
                  child: Row(children: [
                    IconButton(tooltip: tr('Schließen'), icon: const Icon(Icons.chevron_left, size: 22), onPressed: () => all.value = false),
                    Text(tr('Alle Sachen'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const Expanded(child: Sidebar()),
              ]),
            ),
        ]),
      );
}
