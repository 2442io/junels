// Schnellmenü im Design „Begleiter“: sechs Zeilen statt vieler Kacheln.
// Am Handy öffnet es der Knopf links in der Eingabeleiste; am Mac steht es als schmale Symbolleiste am Rand.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'call_page.dart';
import 'conversation_page.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'profile_picker.dart';
import 'system_check.dart';
import 'theme.dart';
import 'transcribe_page.dart';
import 'update_page.dart';
import 'welcome_view.dart';

/// Ein Ziel im Schnellmenü.
class MenuTarget {
  const MenuTarget(this.icon, this.title, this.open, {this.badge});
  final IconData icon;
  final String title;
  final void Function(BuildContext context) open;
  final String? badge;
}

/// Eine Zeile des Schnellmenüs; mit mehreren Zielen klappt sie auf.
class MenuGroup {
  const MenuGroup(this.icon, this.title, this.sub, this.targets);
  final IconData icon;
  final String title, sub;
  final List<MenuTarget> targets;

  /// Zahl an der Zeile: Summe der Zahlen ihrer Ziele.
  String? get badge {
    final n = targets.fold<int>(0, (a, t) => a + (int.tryParse(t.badge ?? '') ?? 0));
    return n > 0 ? '$n' : null;
  }
}

/// Die sechs Zeilen – alles, was früher in Menü, Werkzeuge und Startkacheln lag.
List<MenuGroup> menuGroups(AppController app) {
  MenuTarget sec(AppSection s, {String? badge}) => MenuTarget(s.icon, s.title, (c) => openSection(c, s), badge: badge);
  final todo = app.todoCount;
  final skills = app.skills.enabled.length;
  return [
    MenuGroup(Icons.auto_awesome_outlined, tr('Skills & Vorlagen'), tr('Fertige Abläufe und eigene Aufträge'), [
      sec(AppSection.skills, badge: skills > 0 ? '$skills' : null),
      sec(AppSection.flows),
      sec(AppSection.prompts),
      MenuTarget(Icons.lightbulb_outline, tr('Ideen zum Ausprobieren'), openIdeas),
    ]),
    MenuGroup(Icons.schedule, tr('Automatik'), tr('Geplante Aufgaben und Beobachtungen'), [
      sec(AppSection.tasks),
      sec(AppSection.watch),
    ]),
    MenuGroup(Icons.phone_forwarded_outlined, tr('Gespräch & Anruf'), tr('Sprechen, telefonieren lassen, mitschreiben'), [
      MenuTarget(Icons.graphic_eq, tr('Gespräch'), (c) => openConversation(c)),
      MenuTarget(Icons.phone_forwarded_outlined, tr('Anrufen lassen'), openCallAssistant),
      MenuTarget(Icons.mic_none, tr('Mitschrift'), openTranscriber),
    ]),
    MenuGroup(AppSection.knowledge.icon, tr('Wissen'), tr('Was Junels über dich weiß'), [
      sec(AppSection.knowledge, badge: app.memory.pending.isNotEmpty ? '${app.memory.pending.length}' : null),
    ]),
    MenuGroup(Icons.notifications_none, tr('Mitteilungen'), tr('Erinnerungen und Ergebnisse'), [
      sec(AppSection.inbox, badge: todo > 0 ? '$todo' : null),
      MenuTarget(Icons.inbox_outlined, tr('Ergebnisse'), (c) {
        app.openFeed();
        openSection(c, AppSection.chat);
      }, badge: app.feedUnread > 0 ? '${app.feedUnread}' : null),
    ]),
    MenuGroup(AppSection.settings.icon, tr('Einstellungen'), tr('Modelle, Guardrails, Hilfe'), [
      sec(AppSection.settings),
      MenuTarget(Icons.bolt_outlined, tr('Modelle & Systemcheck'), openSystemCheck),
      MenuTarget(Icons.badge_outlined, tr('Profil'), openProfilePicker),
      sec(AppSection.activity),
      sec(AppSection.analytics),
      MenuTarget(Icons.dashboard_outlined, tr('Artefakte & Metriken'), (c) => ShellControls.openRight?.call()),
      MenuTarget(Icons.system_update_alt, tr('Versionen & Update'), openUpdates, badge: app.updates.available.value != null ? '1' : null),
      sec(AppSection.help),
    ]),
  ];
}

Widget _badge(BuildContext context, String n) {
  final c = AppColors.of(context);
  return Container(
    constraints: const BoxConstraints(minWidth: 20),
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: c.amber, borderRadius: BorderRadius.circular(10)),
    child: Text(n, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2A2208))),
  );
}

/// Schnellmenü als Blatt von unten (Handy und Unterseiten).
Future<void> showQuickMenu(BuildContext context) async {
  final app = AppScope.read(context);
  final groups = menuGroups(app);
  final away = ShellControls.pages.value > 1 || (app.current?.entries.isNotEmpty ?? false);
  var open = -1;
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final c = AppColors.of(ctx);
      return SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (away)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(icon: const Icon(Icons.home_outlined, size: 18), label: Text(tr('Zur Startseite')), onPressed: () => Navigator.pop(ctx, 'home')),
                    ),
                  ),
                for (var i = 0; i < groups.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.border),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                      child: Icon(groups[i].icon, size: 20, color: c.mint),
                    ),
                    title: Text(groups[i].title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    subtitle: Text(groups[i].sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (groups[i].badge != null) _badge(ctx, groups[i].badge!),
                      const SizedBox(width: 6),
                      Icon(groups[i].targets.length == 1 ? Icons.chevron_right : (open == i ? Icons.expand_less : Icons.expand_more), size: 20, color: c.muted),
                    ]),
                    onTap: () => groups[i].targets.length == 1 ? Navigator.pop(ctx, groups[i].targets.single) : setState(() => open = open == i ? -1 : i),
                  ),
                  if (open == i)
                    Padding(
                      padding: const EdgeInsets.only(left: 52, bottom: 6),
                      child: Column(children: [
                        for (final t in groups[i].targets)
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                            leading: Icon(t.icon, size: 19, color: c.muted),
                            title: Text(t.title, style: const TextStyle(fontSize: 15)),
                            trailing: t.badge == null ? null : _badge(ctx, t.badge!),
                            onTap: () => Navigator.pop(ctx, t),
                          ),
                      ]),
                    ),
                ],
              ]),
            ),
          ),
        ),
      );
    }),
  );
  if (!context.mounted || picked == null) return;
  if (picked == 'home') {
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.goHome();
    return;
  }
  if (picked is MenuTarget) picked.open(context);
}

/// Mac: das Schnellmenü als schmale Symbolleiste. Eine Zeile mit mehreren Zielen öffnet ein kleines Menü.
class QuickRail extends StatelessWidget {
  const QuickRail({super.key, required this.app, required this.home, required this.onHome});
  final AppController app;

  /// Die Liste der Sachen ist gerade zu sehen.
  final bool home;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final groups = menuGroups(app);
    Widget btn(IconData icon, String tip, {bool on = false, String? badge, VoidCallback? onTap}) => Tooltip(
          message: tip,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: on ? c.mint.withValues(alpha: 0.16) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, size: 20, color: on ? c.mint : Theme.of(context).colorScheme.onSurface),
              ),
              if (badge != null) Positioned(right: -2, top: -2, child: _badge(context, badge)),
            ]),
          ),
        );
    Widget group(MenuGroup g) => g.targets.length == 1
        ? btn(g.icon, g.title, badge: g.badge, onTap: () => g.targets.single.open(context))
        : PopupMenuButton<MenuTarget>(
            tooltip: g.title,
            position: PopupMenuPosition.over,
            offset: const Offset(52, 0),
            onSelected: (t) => t.open(context),
            itemBuilder: (_) => [
              for (final t in g.targets)
                PopupMenuItem(
                  value: t,
                  child: Row(children: [
                    Icon(t.icon, size: 18, color: c.muted),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t.title)),
                    if (t.badge != null) _badge(context, t.badge!),
                  ]),
                ),
            ],
            child: IgnorePointer(child: btn(g.icon, g.title, badge: g.badge)),
          );
    return Container(
      width: 64,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(border: Border(right: BorderSide(color: c.border))),
      child: Column(children: [
        // Mac: Junels sitzt oben in der Leiste (das Eingabefeld hat dort keinen Sitz)
        if (MediaQuery.sizeOf(context).width >= 1100)
          JunelsButton(app: app, size: 46, seat: true, tooltip: tr('Sachen'), onTap: onHome)
        else
          btn(Icons.home_outlined, tr('Sachen'), on: home, onTap: onHome),
        const SizedBox(height: 6),
        for (final g in groups.take(groups.length - 1)) ...[group(g), const SizedBox(height: 6)],
        const Spacer(),
        group(groups.last),
      ]),
    );
  }
}
