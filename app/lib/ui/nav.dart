// Navigation zwischen den Hauptbereichen. Auf großen Bildschirmen bleibt die
// Seitenleiste stehen und der Bereich erscheint rechts daneben, auf dem Handy
// öffnet er sich als eigene Seite.

import 'package:flutter/material.dart';

import 'analytics_page.dart';
import 'help_page.dart';
import 'inbox_page.dart';
import 'extensions_page.dart';
import 'skills_page.dart';
import 'knowledge_page.dart';
import 'settings_page.dart';
import 'tasks_page.dart';
import 'watchlist_page.dart';
import '../l10n.dart';
import '../state/menu_hint.dart';

enum AppSection {
  chat('Chat', Icons.forum_outlined),
  inbox('Benachrichtigungen', Icons.notifications_outlined),
  extensions('Extensions', Icons.extension_outlined),
  skills('Skills', Icons.auto_awesome),
  tasks('Geplante Aufgaben', Icons.schedule),
  flows('Abläufe', Icons.account_tree_outlined),
  watch('Beobachtungen', Icons.radar),
  prompts('Vorlagen', Icons.bolt_outlined),
  knowledge('Wissen & Gedächtnis', Icons.local_library_outlined),
  activity('Aktivität & Überwachung', Icons.history),
  analytics('Auswertung', Icons.insights_outlined),
  settings('Einstellungen', Icons.settings_outlined),
  help('Hilfe', Icons.help_outline);

  const AppSection(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Anzeigename in der eingestellten Sprache
  String get title => tr(label);
}

Widget pageFor(AppSection s) => switch (s) {
      AppSection.inbox => const InboxHub(),
      AppSection.extensions => const ExtensionsPage(),
      AppSection.skills => const SkillsPage(),
      AppSection.tasks => const SkillsPage(filter: 'schedule'),
      AppSection.flows => const SkillsPage(filter: 'flow'),
      AppSection.watch => const WatchlistPage(),
      AppSection.prompts => const PromptsPage(),
      AppSection.knowledge => const KnowledgePage(),
      AppSection.activity => const ActivityPage(),
      AppSection.analytics => const AnalyticsPage(),
      AppSection.settings => const SettingsPage(),
      AppSection.help => const HelpPage(),
      AppSection.chat => const SizedBox(),
    };

/// Stellt den aktiven Bereich bereit (nur auf großen Bildschirmen eingebettet).
/// Steuerung der Hauptseite von überall (auch aus Unterseiten und dem Schnellmenü):
/// linkes Menü, rechte Leiste, Seitentiefe für den schwebenden Schnellmenü-Knopf.
class ShellControls {
  ShellControls._();
  static VoidCallback? openLeft;
  static VoidCallback? openRight;

  /// Bereich der Oberfläche wechseln (Desktop: eingebettete Bereiche wie Mitteilungen) – auch von außerhalb,
  /// z. B. aus der Mac-Seitenleiste, die über dem Navigator liegt.
  static ValueChanged<AppSection>? goSection;
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// Anzahl offener Seiten (1 = nur Chat) und ob gerade ein Dialog/Blatt offen ist
  static final pages = ValueNotifier<int>(1);
  static final popup = ValueNotifier<int>(0);

  /// Aktionen der gerade offenen Unterseite („Neu“, „App freigeben“ …): Sie stehen im Design „Begleiter“
  /// oben im Schnellmenü statt als eigener Knopf am Seitenrand. Zuletzt angemeldete Seite zuletzt.
  static final pageActions = ValueNotifier<List<PageActionHandle>>(const []);

  /// Die Aktionen der Seite, die gerade ganz oben liegt.
  static List<PageActionHandle> get activeActions => [for (final a in pageActions.value) if (a.isCurrent) a];

  /// Eingabefeld der Startseite öffnen (setzt das Eingabefeld selbst)
  static VoidCallback? openInput;

  /// Seiten mit eigener Bedienleiste am unteren Rand (Gespräch, Anruf, Mitschrift): dort kein schwebender Knopf
  static final immersive = ValueNotifier<int>(0);
}

class ShellObserver extends NavigatorObserver {
  void _set(Route<dynamic>? r, int delta) {
    if (r is PopupRoute) {
      ShellControls.popup.value = (ShellControls.popup.value + delta).clamp(0, 99);
    } else if (r is PageRoute) {
      ShellControls.pages.value = (ShellControls.pages.value + delta).clamp(1, 99);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _set(route, 1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route, -1);
}

class ShellNav extends InheritedWidget {
  const ShellNav({super.key, required this.section, required this.go, required this.embedded, required super.child});
  final AppSection section;
  final ValueChanged<AppSection> go;
  final bool embedded;

  static ShellNav? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellNav>();

  @override
  bool updateShouldNotify(ShellNav old) => old.section != section || old.embedded != embedded;
}

/// Wechselt in einen Bereich: eingebettet (Desktop) oder als neue Seite (Handy).
void openSection(BuildContext context, AppSection s, {bool fromDrawer = false}) {
  // Aus dem Seitenmenü (Handy): Menü immer schließen – sonst bleibt es über dem neuen Inhalt offen
  if (fromDrawer) {
    final sc = Scaffold.maybeOf(context);
    if (sc?.isDrawerOpen ?? false) sc!.closeDrawer();
  }
  if (s != AppSection.chat && s != AppSection.inbox) MenuHint.visited(s == AppSection.knowledge ? tr('Wissen') : s.title, nested: ShellControls.pages.value > 1, now: DateTime.now());
  final nav = context.getInheritedWidgetOfExactType<ShellNav>();
  if (nav != null && nav.embedded) {
    nav.go(s);
    return;
  }
  final navigator = Navigator.of(context);
  // Bereiche stapeln sich nicht: erst zurück zur Startseite, dann den Bereich öffnen (ein Schritt zurück reicht)
  navigator.popUntil((r) => r.isFirst);
  nav?.go(AppSection.chat);
  if (s == AppSection.chat) return;
  navigator.push(MaterialPageRoute(builder: (_) => pageFor(s)));
}

/// Eine Aktion, die eine Unterseite fürs Schnellmenü anmeldet.
abstract class PageActionHandle {
  IconData get icon;
  String get label;
  bool get isCurrent;
  void run();
}
