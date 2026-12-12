// Design „Begleiter“: Kopfleiste des Startbilds (Handy) und die linke Spalte am Mac.
// Ein Ort statt dreier Reiter: deine Sachen. Die ganze Liste mit Suche und Ordnern liegt hinter der Lupe.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import 'quick_menu.dart';
import 'sidebar.dart';
import 'system_check.dart';
import 'theme.dart';
import 'today_view.dart';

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
        onTap: () => openSystemCheck(context),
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
          Expanded(
            child: Text(all ? tr('Alle Sachen') : 'Junels', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          ),
          // Das Feld unten sucht mit – hier oben steht das Modell nur, wenn etwas fehlt oder lädt
          if (!app.canChat || app.status == EngineStatus.loading || app.status == EngineStatus.error) ModelChip(app: app, maxWidth: 150),
        ]),
      ),
    );
  }
}

/// Mac: links die schmale Symbolleiste (Schnellmenü), daneben die Sachen.
class DesktopSachen extends StatefulWidget {
  const DesktopSachen({super.key, required this.app, required this.onHome});
  final AppController app;

  /// Zurück zur offenen Sache (falls gerade ein anderer Bereich zu sehen ist).
  final VoidCallback onHome;

  @override
  State<DesktopSachen> createState() => _DesktopSachenState();
}

class _DesktopSachenState extends State<DesktopSachen> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final hour = DateTime.now().hour;
    final greet = hour < 11 ? tr('Guten Morgen') : (hour < 18 ? tr('Hallo') : tr('Guten Abend'));
    return Row(children: [
      QuickRail(
        app: app,
        home: !_all,
        onHome: () {
          setState(() => _all = false);
          widget.onHome();
        },
      ),
      Expanded(
        child: _all
            ? Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
                  child: Row(children: [
                    IconButton(tooltip: tr('Zurück'), icon: const Icon(Icons.arrow_back, size: 20), onPressed: () => setState(() => _all = false)),
                    Text(tr('Alle Sachen'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const Expanded(child: Sidebar()),
              ])
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                  child: Row(children: [
                    const Expanded(child: Text('Junels', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
                    IconButton(tooltip: tr('Suchen, Ordner, alle Sachen'), icon: const Icon(Icons.search, size: 20), onPressed: () => setState(() => _all = true)),
                    IconButton(
                      tooltip: tr('Neue Sache'),
                      icon: const Icon(Icons.add, size: 22),
                      onPressed: () {
                        app.newConversation();
                        widget.onHome();
                      },
                    ),
                  ]),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                    child: TodayPanel(app: app, greet: greet, compact: true, recent: 12, onAll: () => setState(() => _all = true)),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Align(alignment: Alignment.centerLeft, child: ModelChip(app: app, maxWidth: 260)),
                ),
              ]),
      ),
    ]);
  }
}
