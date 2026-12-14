// Mac: eine feste Seitenleiste links – auf jeder Seite gleich, mit Beschriftung statt rätselhafter Symbole.
// Sie liegt über dem Navigator, verschwindet also nicht, wenn man eine Unterseite öffnet (kein „nur Zurück-Pfeil“).
// Einklappbar auf eine schmale Symbolleiste.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../version.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'system_check.dart';
import 'theme.dart';

class MacSidebar extends StatefulWidget {
  const MacSidebar({super.key});

  static const wide = 236.0, narrow = 64.0;

  /// eingeklappt (nur Symbole)
  static final collapsed = ValueNotifier<bool>(false);

  /// Welcher Punkt gerade offen ist (zum Hervorheben) – null = Startbild/Chat.
  static final active = ValueNotifier<String?>(null);

  @override
  State<MacSidebar> createState() => _MacSidebarState();
}

class _MacSidebarState extends State<MacSidebar> {
  final Set<int> _open = {};

  /// Kontext unterhalb des Navigators – Seiten öffnen sich dort.
  BuildContext? get _nav => ShellControls.navigatorKey.currentState?.overlay?.context;

  void _home(AppController app) {
    final ctx = _nav;
    if (ctx == null) return;
    Navigator.of(ctx).popUntil((r) => r.isFirst);
    MacSidebar.active.value = null;
    // Mitteilungen (Glocke) u. a. sind eingebettete Bereiche – zurück zum Startbild auch dort
    ShellControls.goSection?.call(AppSection.chat);
    app.goHome();
    openSection(ctx, AppSection.chat);
  }

  /// Immer nur EINE Seite offen: erst zurück zum Start, dann das Ziel öffnen – nichts stapelt sich.
  void _run(MenuTarget t) {
    final ctx = _nav;
    if (ctx == null) return;
    Navigator.of(ctx).popUntil((r) => r.isFirst);
    ShellControls.goSection?.call(AppSection.chat); // ein eingebetteter Bereich (z. B. Mitteilungen) bleibt sonst davor stehen
    MacSidebar.active.value = t.title;
    t.open(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final groups = menuGroups(app);
    return ValueListenableBuilder<bool>(
      valueListenable: MacSidebar.collapsed,
      builder: (context, small, _) => ListenableBuilder(
        listenable: Listenable.merge([ShellControls.pages, MacSidebar.active]),
        builder: (context, _) {
          // ohne offene Seite ist nichts aus dem Menü aktiv
          final active = ShellControls.pages.value <= 1 ? null : MacSidebar.active.value;
          final home = ShellControls.pages.value <= 1 && app.current == null;
          Widget row(IconData icon, String label, {String? badge, bool on = false, VoidCallback? onTap, bool sub = false, Widget? trailing, String? hint}) {
            final content = small
                ? Center(child: Icon(icon, size: 20, color: on ? c.mint : scheme.onSurface))
                : Row(children: [
                    SizedBox(width: sub ? 30 : 4),
                    Icon(icon, size: sub ? 17 : 19, color: on ? c.mint : (sub ? c.muted : scheme.onSurface)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: sub ? 13.5 : 14.5, fontWeight: on || !sub ? FontWeight.w600 : FontWeight.w400, color: on ? c.mint : scheme.onSurface)),
                        // was hinter der Zahl steckt („3 warten auf dich“)
                        if ((hint ?? '').isNotEmpty) Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: c.amber)),
                      ]),
                    ),
                    if (trailing != null) trailing,
                  ]);
            return Tooltip(
              message: small ? label : '',
              waitDuration: const Duration(milliseconds: 400),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap,
                child: Container(
                  height: (hint ?? '').isNotEmpty && !small ? (sub ? 44 : 50) : (sub ? 36 : 42),
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: on ? c.mint.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(child: content),
                    if (badge != null)
                      Positioned(
                        right: small ? -2 : 4,
                        top: small ? 0 : 11,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: c.amber, borderRadius: BorderRadius.circular(9)),
                          child: Text(badge, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF2A2208))),
                        ),
                      ),
                  ]),
                ),
              ),
            );
          }

          final items = <Widget>[];
          for (var i = 0; i < groups.length; i++) {
            final g = groups[i];
            if (g.targets.length == 1) {
              items.add(row(g.icon, g.title,
                  on: active == g.targets.single.title,
                  badge: g.badge,
                  hint: g.targets.single.badge == null ? null : g.targets.single.hint,
                  onTap: () => _run(g.targets.single)));
              continue;
            }
            if (small) {
              // schmal: aufklappen statt schwebender Menüs (die lagen sonst übereinander, weil die Leiste über allem liegt)
              items.add(row(g.icon, g.title, on: g.targets.any((t) => t.title == active), badge: g.badge, onTap: () {
                setState(() => _open
                  ..clear()
                  ..add(i));
                MacSidebar.collapsed.value = false;
              }));
              continue;
            }
            final open = _open.contains(i);
            items.add(row(g.icon, g.title,
                on: !open && g.targets.any((t) => t.title == active),
                badge: open ? null : g.badge,
                onTap: () => setState(() => open ? _open.remove(i) : _open.add(i)),
                trailing: Icon(open ? Icons.expand_less : Icons.expand_more, size: 18, color: c.faint)));
            if (open) {
              for (final t in g.targets) {
                items.add(row(t.icon, t.title, on: active == t.title, badge: t.badge, sub: true, hint: t.badge == null ? null : t.hint, onTap: () => _run(t)));
              }
            }
          }
          final dot = switch (app.status) {
            EngineStatus.ready => c.mint,
            EngineStatus.loading => c.amber,
            EngineStatus.error => c.red,
            EngineStatus.none => c.faint,
          };
          // liegt über dem Navigator: eigene Material-Fläche für Text und Tipp-Effekte
          return Material(type: MaterialType.transparency, child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: small ? MacSidebar.narrow : MacSidebar.wide,
            decoration: BoxDecoration(color: scheme.surface.withValues(alpha: 0.35), border: Border(right: BorderSide(color: c.border))),
            child: SafeArea(
              right: false,
              child: Column(children: [
                // Kopf: Junels und Einklappen
                SizedBox(
                  height: 60,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    if (!small) ...[
                      const SizedBox(width: 30, height: 30, child: JunelsFigure(mood: JunelsMood.idle, size: 30)),
                      const SizedBox(width: 10),
                      const Expanded(child: Text('Junels', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                    ],
                    IconButton(
                      tooltip: small ? tr('Leiste aufklappen') : tr('Leiste einklappen'),
                      icon: Icon(small ? Icons.chevron_right : Icons.chevron_left, size: 20, color: c.muted),
                      onPressed: () => MacSidebar.collapsed.value = !small,
                    ),
                    if (!small) const SizedBox(width: 4),
                  ]),
                ),
                row(Icons.home_outlined, tr('Startbild'), on: home, onTap: () => _home(app)),
                const SizedBox(height: 4),
                Expanded(child: ListView(padding: EdgeInsets.zero, children: items)),
                Divider(height: 1, color: c.border),
                const SizedBox(height: 6),
                Tooltip(
                  message: small ? '${app.loadedModel?.displayName ?? tr('Kein Modell geladen')} · v$appVersion' : '',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      final ctx = _nav;
                      if (ctx != null) openSystemCheck(ctx);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(children: [
                        Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                        if (!small) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(app.loadedModel?.displayName ?? tr('Kein Modell geladen'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              Text('v$appVersion', style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: c.faint)),
                            ]),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ]),
            ),
          ));
        },
      ),
    );
  }
}
