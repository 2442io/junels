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
import 'quick_nav.dart' show showQuickNav;
import 'quick_menu.dart';
import 'settings_page.dart' show SettingsEntry, settingsParts, settingsEntries, settingsHubFor, openSettings;
import 'system_check.dart';
import 'theme.dart';

class MacSidebar extends StatefulWidget {
  const MacSidebar({super.key});

  static const wide = 272.0, narrow = 64.0;

  /// eingeklappt (nur Symbole)
  static final collapsed = ValueNotifier<bool>(false);

  /// Welcher Punkt gerade offen ist (zum Hervorheben) – null = Startbild/Chat.
  static final active = ValueNotifier<String?>(null);

  /// Ob die feste Seitenleiste gerade zu sehen ist (dann brauchen Seiten wie die Einstellungen keine eigene Liste).
  static bool shown = false;

  @override
  State<MacSidebar> createState() => _MacSidebarState();
}

class _MacSidebarState extends State<MacSidebar> {
  final Set<int> _open = {};
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clearSearch() => setState(() {
        _search.clear();
        _q = '';
      });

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
    final soft = AppColors.isSoft(context);
    final groups = menuGroups(app);
    final team = agentTeamTarget(app);
    final findIn = [...groups, MenuGroup(team.icon, team.title, tr('Teams, Ergebnisse, Versionen, Punkte'), [team])];
    return ValueListenableBuilder<bool>(
      valueListenable: MacSidebar.collapsed,
      builder: (context, small, _) => ListenableBuilder(
        listenable: Listenable.merge([ShellControls.pages, MacSidebar.active]),
        builder: (context, _) {
          // ohne offene Seite ist nichts aus dem Menü aktiv
          final active = ShellControls.pages.value <= 1 ? null : MacSidebar.active.value;
          final home = ShellControls.pages.value <= 1 && app.current == null;
          Widget row(IconData icon, String label, {String? badge, bool on = false, VoidCallback? onTap, bool sub = false, Widget? trailing, String? hint, Color? hintColor}) {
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
                        if ((hint ?? '').isNotEmpty) Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: hintColor ?? c.amber)),
                      ]),
                    ),
                    if (badge != null) Padding(padding: const EdgeInsets.only(left: 6, right: 4), child: menuBadge(context, badge)),
                    if (trailing != null) trailing,
                  ]);
            return Tooltip(
              message: small ? label : '',
              waitDuration: const Duration(milliseconds: 400),
              child: InkWell(
                borderRadius: BorderRadius.circular(soft ? 21 : 12),
                onTap: onTap,
                child: Container(
                  height: (hint ?? '').isNotEmpty && !small ? (sub ? 44 : 50) : (sub ? 36 : 42),
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: on ? c.mint.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(soft ? 21 : 12)),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(child: content),
                    if (badge != null && small)
                      Positioned(
                        right: -2,
                        top: 0,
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
          final hits = small ? const <(MenuTarget, String?)>[] : sidebarSearch(app, findIn, _q);
          if (_q.trim().isNotEmpty && !small) {
            if (hits.isEmpty) {
              items.add(Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Text(tr('Nichts gefunden. Tipp: in der Hilfe suchen.'), style: TextStyle(fontSize: 12.5, color: c.faint)),
              ));
            }
            for (final (t, where) in hits) {
              items.add(row(t.icon, t.title, hint: where, hintColor: c.faint, badge: t.badge, onTap: () {
                _clearSearch();
                _focus.unfocus();
                _run(t);
              }));
            }
          }
          for (var i = 0; i < groups.length && (_q.trim().isEmpty || small); i++) {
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
            items.add(row(g.icon, g.icon == Icons.notifications_none ? tr('Benachrichtigungen') : g.title,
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
            decoration: BoxDecoration(color: scheme.surface.withValues(alpha: 0.35), border: soft ? null : Border(right: BorderSide(color: c.border))),
            child: SafeArea(
              right: false,
              child: Column(children: [
                // Kopf: Belvin und Einklappen
                SizedBox(
                  height: 60,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    if (!small) ...[
                      // auch dieser Belvin öffnet das Schnellmenü
                      Expanded(
                        child: Tooltip(
                          message: tr('Schnellmenü'),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(21),
                            onTap: () {
                              final ctx = _nav;
                              if (ctx != null) showQuickNav(ctx);
                            },
                            child: const SizedBox(
                              height: 44,
                              child: Row(children: [
                                SizedBox(width: 30, height: 30, child: JunelsFigure(mood: JunelsMood.idle, size: 30)),
                                SizedBox(width: 10),
                                Expanded(child: Text('Belvin', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ],
                    IconButton(
                      tooltip: small ? tr('Leiste aufklappen') : tr('Leiste einklappen'),
                      icon: Icon(small ? Icons.chevron_right : Icons.chevron_left, size: 20, color: c.muted),
                      onPressed: () => MacSidebar.collapsed.value = !small,
                    ),
                    if (!small) const SizedBox(width: 4),
                  ]),
                ),
                // Suche über das ganze Menü – auch über jede einzelne Einstellung
                if (small)
                  row(Icons.search, tr('Menü durchsuchen'), onTap: () {
                    MacSidebar.collapsed.value = false;
                    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
                  })
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: TextField(
                      controller: _search,
                      focusNode: _focus,
                      onChanged: (v) => setState(() => _q = v),
                      onSubmitted: (_) {
                        final h = sidebarSearch(app, findIn, _q);
                        if (h.isEmpty) return;
                        _clearSearch();
                        _run(h.first.$1);
                      },
                      style: const TextStyle(fontSize: 13.5),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 18, color: c.faint),
                        prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 34),
                        hintText: tr('Menü durchsuchen'),
                        suffixIcon: _q.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: _clearSearch),
                      ),
                    ),
                  ),
                row(Icons.space_dashboard_outlined, tr('Dashboard'), on: home, onTap: () => _home(app)),
                row(team.icon, team.title, on: active == team.title, hint: team.hint, onTap: () => _run(team)),
                const SizedBox(height: 4),
                Expanded(child: ListView(padding: EdgeInsets.zero, children: items)),
                if (!soft) Divider(height: 1, color: c.border),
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
