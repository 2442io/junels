// Mac: eine feste, schmale Leiste links mit den drei Bereichen Chat, Voice, Agent – jeder ist eine eigene Seite (area_page.dart).
// Sie liegt über dem Navigator, verschwindet also nicht, wenn man eine Unterseite öffnet.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'area_page.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'settings_page.dart' show SettingsEntry, settingsParts, settingsEntries, settingsHubFor, openSettings;
import 'theme.dart';

class MacSidebar extends StatelessWidget {
  const MacSidebar({super.key});

  static const width = 96.0;

  /// Welcher Punkt gerade offen ist (Bereich oder Ziel, zum Hervorheben) – null = Startbild/Chat.
  static final active = ValueNotifier<String?>(null);

  /// Ob die feste Leiste gerade zu sehen ist.
  static bool shown = false;

  /// Kontext unterhalb des Navigators – Seiten öffnen sich dort.
  static BuildContext? get _nav => ShellControls.navigatorKey.currentState?.overlay?.context;

  void _home(AppController app) {
    final ctx = _nav;
    if (ctx == null) return;
    Navigator.of(ctx).popUntil((r) => r.isFirst);
    active.value = null;
    // eingebettete Bereiche (z. B. Zeitlauf) schließen – zurück zum Startbild auch dort
    ShellControls.goSection?.call(AppSection.chat);
    app.goHome();
    openSection(ctx, AppSection.chat);
  }

  /// Immer nur EINE Seite offen: erst zurück zum Start, dann das Ziel öffnen – nichts stapelt sich.
  void _run(String title, void Function(BuildContext c) open) {
    final ctx = _nav;
    if (ctx == null) return;
    Navigator.of(ctx).popUntil((r) => r.isFirst);
    ShellControls.goSection?.call(AppSection.chat);
    active.value = title;
    open(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final soft = AppColors.isSoft(context);
    final groups = menuGroups(app);
    Widget door(IconData icon, String label, {Color? color, String? badge, bool on = false, required VoidCallback onTap}) {
      final fill = color ?? c.mint;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Semantics(
          button: true,
          selected: on,
          child: Material(
            color: on ? fill : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: 78,
                height: 66,
                child: Stack(children: [
                  Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 24, color: on ? onArea : (color ?? scheme.onSurface)),
                      const SizedBox(height: 5),
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, height: 1.15, fontWeight: FontWeight.w600, color: on ? onArea : scheme.onSurface)),
                    ]),
                  ),
                  if (badge != null) Positioned(right: 8, top: 6, child: menuBadge(context, badge, dark: on)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([ShellControls.pages, active]),
      builder: (context, _) {
        final start = ShellControls.pages.value <= 1;
        final now = start ? null : active.value;
        final feed = app.current?.id == AppController.feedId;
        bool on(MenuGroup g) => g.key == 'chat' && start && app.current != null && !feed || now != null && (now == g.title || g.targets.any((t) => t.title == now));
        Widget area(MenuGroup g) => door(g.icon, g.title, color: g.color, badge: g.badge, on: on(g), onTap: () => _run(g.title, (ctx) => openArea(ctx, g.key)));
        // liegt über dem Navigator: eigene Material-Fläche für Text und Tipp-Effekte
        return Material(
          type: MaterialType.transparency,
          child: Container(
            width: width,
            decoration: BoxDecoration(color: scheme.surface.withValues(alpha: 0.35), border: soft ? null : Border(right: BorderSide(color: c.border))),
            child: SafeArea(
              right: false,
              child: Column(children: [
                const SizedBox(height: 14),
                // Belvin öffnet auch hier das Schnellmenü
                Tooltip(
                  message: tr('Schnellmenü'),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      final ctx = _nav;
                      if (ctx != null) showQuickMenu(ctx);
                    },
                    child: const SizedBox(width: 56, height: 56, child: Center(child: JunelsFigure(mood: JunelsMood.idle, size: 42))),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Column(children: [
                            door(Icons.space_dashboard_outlined, tr('Start'), on: start && app.current == null, onTap: () => _home(app)),
                            for (final g in groups.take(3)) area(g),
                          ]),
                          Column(children: [
                            door(Icons.search, tr('Suchen'), onTap: () {
                              final ctx = _nav;
                              if (ctx != null) showQuickMenu(ctx, search: true);
                            }),
                            door(Icons.timeline, tr('Zeitlauf'), badge: app.bellCount > 0 ? (app.bellCount > 99 ? '99+' : '${app.bellCount}') : null,
                                on: now == tr('Zeitlauf') || start && feed, onTap: () => _run(tr('Zeitlauf'), (ctx) => openSection(ctx, AppSection.inbox))),
                            area(groups.last),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Suche über das ganze Menü: Menüpunkte (Titel, Gruppe, Beschreibung) und jede einzelne Einstellung (auch ihre Begriffe).
/// Ergebnis: Ziel + wo es liegt bzw. welcher Begriff passt.
List<(MenuTarget, String?)> sidebarSearch(AppController app, List<MenuGroup> groups, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  bool has(String? s) => s != null && s.toLowerCase().contains(q);
  final out = <(MenuTarget, String?)>[];
  final seen = <String>{};
  for (final g in groups) {
    for (final t in g.targets) {
      if (has(t.title) || has(t.hint) || has(g.title) || has(g.sub)) {
        if (seen.add(t.title.toLowerCase())) out.add((t, g.targets.length > 1 ? g.title : null));
      }
    }
  }
  // Einstellungen: Titel vor Beschreibung vor Stichwort
  final hubs = {for (final e in settingsEntries(app)) e.id: e.title};
  final parts = settingsParts(app);
  final ranked = <(int, SettingsEntry, String?)>[];
  for (final e in parts) {
    if (seen.contains(e.title.toLowerCase())) continue;
    final hub = hubs[settingsHubFor(e.id)] ?? tr('Einstellungen');
    if (has(e.title)) {
      ranked.add((0, e, hub));
    } else if (has(e.subtitle)) {
      ranked.add((1, e, hub));
    } else if (e.keywords.where(has).firstOrNull case final k?) {
      ranked.add((2, e, '$hub · „$k“'));
    }
  }
  ranked.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (_, e, where) in ranked) {
    if (!seen.add(e.title.toLowerCase())) continue;
    out.add((MenuTarget(e.icon, e.title, (c) => e.open != null ? e.open!(c) : openSettings(c, section: e.id)), where));
  }
  return out.take(30).toList();
}
