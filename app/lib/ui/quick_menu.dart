// Schnellmenü im Design „Begleiter“: Bereiche und Ziele. Das Blatt selbst steht in quick_sheet.dart.
// Am Handy öffnet es der Knopf links in der Eingabeleiste; am Mac steht es als schmale Symbolleiste am Rand.

import 'package:flutter/material.dart';

import '../data/models.dart';
import 'today_view.dart';
import '../l10n.dart';
import '../state/menu_hint.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../version.dart';
import 'call_page.dart';
import 'conversation_page.dart';
import 'nav.dart';
import 'goals_page.dart';
import 'first_task.dart' show openFirstTask;
import 'documents_page.dart' show openDocuments;
import 'extensions_page.dart' show openSkillsManager;
import 'gallery_page.dart' show openGallery;
import 'team_page.dart' show openTeam;
import 'team_results_page.dart' show openTeamResults;
import '../state/agent_teams.dart' show TeamPhase;
import 'help_page.dart' show helpArticles, openHelp;
import 'mac_sidebar.dart' show sidebarSearch;
import 'history_page.dart';
import 'recipes_page.dart';
import 'tour.dart';
import 'profile_picker.dart';
import 'quick_sheet.dart';
import 'scan.dart';
import 'settings_page.dart' show openSettings;
import 'sidebar.dart';
import 'system_check.dart';
import 'theme.dart';
import 'transcribe_page.dart';
import 'update_page.dart';
import 'welcome_view.dart';

/// Ein Ziel im Schnellmenü.
class MenuTarget {
  const MenuTarget(this.icon, this.title, this.open, {this.badge, this.hint});
  final IconData icon;
  final String title;

  /// Was hinter der Zahl steckt („3 warten auf dich“) – steht unter dem Ziel.
  final String? hint;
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
/// „Agent-Team“: ein eigener Punkt in der Leiste am Mac und die erste Zeile unter „Teams“ im Schnellmenü.
MenuTarget agentTeamTarget(AppController app) => MenuTarget(Icons.groups_outlined, tr('Agent-Team'), openTeamResults,
    hint: app.teamBoard.run != null && app.teamBoard.run!.phase != TeamPhase.done ? tr('arbeitet gerade') : null);

List<MenuGroup> menuGroups(AppController app) {
  MenuTarget sec(AppSection s, {String? badge}) => MenuTarget(s.icon, s.title, (c) => openSection(c, s), badge: badge);
  final todo = app.todoCount;
  final update = app.updateId != null;
  final results = app.feedUnread;
  final pending = app.memory.pending.length;
  return [
    // Extensions: Skills & Automatisierung, Gadgets, Code scannen … – eine Seite mit Suche und Filter, darunter die Bereiche direkt
    MenuGroup(Icons.extension_outlined, tr('Extensions'), tr('Skills (auch geplant und beobachtet), Gadgets, Code scannen, Ziele'), [
      MenuTarget(Icons.extension_outlined, tr('Alle Extensions'), (c) => openSection(c, AppSection.extensions),
          hint: tr('Alles durchsuchen und filtern')),
      MenuTarget(Icons.auto_awesome_outlined, tr('Skills'), (c) => openSkillsManager(c),
          hint: tr('Anweisungen mit Eingaben, Zeitplan, Beobachten, Abläufe')),
      MenuTarget(Icons.widgets_outlined, tr('Gadgets'), openGallery, hint: tr('Mini-Apps – von Belvin, vom Team, deine eigenen; neue bauen')),
      if (canScanCodes) MenuTarget(Icons.qr_code_scanner, tr('Code scannen'), (c) => scanCodeAndAsk(c)),
      MenuTarget(Icons.flag_outlined, tr('Ziele'), openGoals,
          badge: app.goals.overdueCount() > 0 ? '${app.goals.overdueCount()}' : null,
          hint: switch (app.goals.overdueCount()) { 0 => null, 1 => tr('1 Schritt überfällig'), final n => '$n ${tr('Schritte überfällig')}' }),
      MenuTarget(Icons.route_outlined, tr('Gelernte Wege'), openRecipes),
      sec(AppSection.prompts),
      MenuTarget(Icons.lightbulb_outline, tr('Ideen zum Ausprobieren'), openIdeas),
    ]),
    MenuGroup(Icons.phone_forwarded_outlined, tr('Gespräch & Anruf'), tr('Sprechen, telefonieren lassen, mitschreiben'), [
      MenuTarget(Icons.graphic_eq, tr('Gespräch'), (c) => openConversation(c)),
      MenuTarget(Icons.phone_forwarded_outlined, tr('Anrufen lassen'), openCallAssistant),
      MenuTarget(Icons.mic_none, tr('Mitschrift'), openTranscriber),
    ]),
    // Wissen, Gedächtnis und Wissensnetz auf einer Seite (das Netz steht oben als eigene Karte)
    MenuGroup(AppSection.knowledge.icon, tr('Wissen'), tr('Was Belvin weiß – Dokumente, Gedächtnis, Quellen, Wissensnetz'), [
      MenuTarget(AppSection.knowledge.icon, tr('Wissen & Wissensnetz'), (c) => openSection(c, AppSection.knowledge),
          badge: pending > 0 ? '$pending' : null, hint: pending > 0 ? tr('Erinnerungen warten auf deine Bestätigung') : null),
      MenuTarget(Icons.folder_copy_outlined, tr('Dokumente'), openDocuments, hint: tr('Alles, was in Chats entstanden ist – mit Sprung in den Chat')),
      MenuTarget(Icons.school_outlined, tr('Heute gelernt'), (c) {
        openSection(c, AppSection.chat);
        app.newConversation();
        app.send(tr('Was hast du heute gelernt?'));
      }),
    ]),
    // Benachrichtigungen und Verlauf: eine Seite mit zwei Reitern unter der Glocke (im Schnellmenü oben als Glocke)
    MenuGroup(Icons.notifications_none, tr('Benachrichtigungen & Verlauf'), tr('Was auf dich wartet, was Belvin erledigt hat – und alles davor'), [
      MenuTarget(Icons.notifications_none, tr('Benachrichtigungen'), (c) => openSection(c, AppSection.inbox),
          badge: app.bellCount > 0 ? '${app.bellCount}' : null,
          hint: [if (update) tr('Update verfügbar'), if (todo > 0) '$todo ${tr('warten auf dich')}', if (results > 0) '$results ${tr('neue Ergebnisse')}'].join(' · ')),
      MenuTarget(Icons.groups_outlined, tr('Team & Freigaben'), openTeam,
          badge: app.pendingApprovals.isEmpty ? null : '${app.pendingApprovals.length}',
          hint: tr('Was läuft, was auf dein OK wartet, was die Kontrolle sagt')),
      MenuTarget(Icons.manage_search, tr('Verlauf'), (c) => openHistory(c), hint: tr('Über alles suchen – Chats, Gespräche, Mitschriften, Automatik')),
    ]),
    // Einstellungen: die Bereiche direkt – kein „Einstellungen“ unter „Einstellungen“, keine doppelten Modell-Menüs
    MenuGroup(AppSection.settings.icon, tr('Einstellungen'), tr('KI, Verbindungen, Konto, Hilfe'), [
      MenuTarget(Icons.memory, tr('KI: Chat, Voice & Agent'), (c) => openSettings(c, section: 'ki'),
          hint: app.loadedModel?.displayName ?? tr('Kein Modell geladen')),
      MenuTarget(Icons.extension_outlined, tr('Verbindungen & Web'), (c) => openSettings(c, section: 'ext')),
      MenuTarget(Icons.palette_outlined, tr('Darstellung & Mitteilungen'), (c) => openSettings(c, section: 'app')),
      MenuTarget(Icons.manage_accounts_outlined, tr('Konto & Daten'), (c) => openSettings(c, section: 'account')),
      MenuTarget(Icons.system_update_alt, tr('Updates & Wartung'), (c) => openSettings(c, section: 'maint'),
          badge: app.updates.available.value != null ? '1' : null, hint: app.updates.available.value != null ? '${tr('Neue Version')} ${app.updates.available.value!.version}' : null),
      sec(AppSection.activity),
      sec(AppSection.analytics),
      MenuTarget(Icons.dashboard_outlined, tr('Artefakte & Metriken'), (c) => ShellControls.openRight?.call()),
      sec(AppSection.help),
      MenuTarget(Icons.tour_outlined, tr('Geführte Tour'), (c) => chooseTour(c, app)),
      MenuTarget(Icons.flag_circle_outlined, tr('Geführter Auftrag'), openFirstTask, hint: tr('Einmal Schritt für Schritt mitgehen')),
    ]),
  ];
}

Widget menuBadge(BuildContext context, String n) {
  final c = AppColors.of(context);
  // feste eigene Breite: in einer Listenzeile darf die Plakette nicht die ganze Zeile füllen
  return UnconstrainedBox(
    child: Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: c.amber, borderRadius: BorderRadius.circular(10)),
      child: Center(widthFactor: 1, child: Text(n, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2A2208)))),
    ),
  );
}

/// Warum die Figur gerade rot, gelb oder violett ist – mit dem Weg dorthin.
class MoodReason {
  const MoodReason(this.color, this.icon, this.title, this.sub, this.open, {this.conv});

  /// Der Chat, um den es geht (falls es einer ist).
  final Conversation? conv;
  final Color color;
  final IconData icon;
  final String title, sub;
  final void Function(BuildContext context) open;
}

/// Die Gründe hinter dem Zustand der Figur (höchstens vier, Wichtigstes zuerst).
List<MoodReason> moodReasons(AppController app, AppColors c, {int max = 4, bool todo = true}) {
  final warn = <MoodReason>[], ask = <MoodReason>[], info = <MoodReason>[];
  void openConv(BuildContext context, Conversation x) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.selectConversation(x);
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  }

  for (final x in app.conversations) {
    if (AppController.isRoutineChat(x) || app.convSnoozed(x)) continue;
    final title = app.isLocked(x) ? tr('Privater Chat') : tr(x.title);
    switch (app.hintFor(x)) {
      case ChatHint.error:
        warn.add(MoodReason(c.red, Icons.error_outline, title, app.isLocked(x) ? tr('Etwas hat nicht geklappt') : TodayPanel.snippet(x, max: 70), (ctx) => openConv(ctx, x), conv: x));
      case ChatHint.action:
        ask.add(MoodReason(c.amber, Icons.touch_app_outlined, title, tr('wartet auf deine Freigabe'), (ctx) => openConv(ctx, x), conv: x));
      case ChatHint.question:
        ask.add(MoodReason(c.amber, Icons.help_outline, title, tr('Belvin hat eine Rückfrage'), (ctx) => openConv(ctx, x), conv: x));
      case ChatHint.answer:
        info.add(MoodReason(c.violet, Icons.mark_chat_unread_outlined, title, tr('neue Antwort'), (ctx) => openConv(ctx, x), conv: x));
      default:
        break;
    }
  }
  if (todo && app.todoCount > 0) {
    ask.add(MoodReason(c.amber, Icons.notifications_active_outlined, app.todoCount == 1 ? tr('Eine Mitteilung wartet') : '${app.todoCount} ${tr('Mitteilungen warten')}',
        tr('Erinnerungen, Freigaben und Gedächtnis-Einträge'), (ctx) => openSection(ctx, AppSection.inbox)));
  }
  if (app.feedUnread > 0) {
    info.add(MoodReason(c.violet, Icons.inbox_outlined, app.feedUnread == 1 ? tr('Ein neues Ergebnis') : '${app.feedUnread} ${tr('neue Ergebnisse')}',
        tr('Aus deinen Beobachtungen und geplanten Aufgaben'), (ctx) {
      app.openFeed();
      openSection(ctx, AppSection.chat);
    }));
  }
  return [...warn, ...ask, ...info].take(max).toList();
}

/// Schnellmenü als Blatt von unten (Handy und Unterseiten).
Future<void> showQuickMenu(BuildContext context) async {
  final app = AppScope.read(context);
  // vor dem Öffnen merken: danach liegt das Blatt oben und keine Seite ist mehr „aktuell“
  final here = ShellControls.activeActions;
  final fly = MenuHint.visible; // die Punkte aus dem Hinweis fliegen auf ihre Kacheln
  MenuHint.opened(DateTime.now());
  app.noteMenu(opened: true);
  final picked = await (MediaQuery.sizeOf(context).width >= 700 ? _wideSheet(context, app, here, fly) : _phoneSheet(context, app, here, fly));
  if (!context.mounted || picked == null) return;
  if (picked == 'inbox') return openSection(context, AppSection.inbox);
  if (picked == 'history') return openHistory(context);
  if (picked == 'model') return openSettings(context, section: 'models');
  if (picked == 'version') return openUpdates(context);
  if (picked is QuickHit) return picked.open(context);
  if (picked is NextThing) return picked.open?.call(context);
  if (picked is QuickAsk) {
    openSection(context, AppSection.chat);
    app.newConversation();
    if (app.canChat) {
      app.send(picked.text);
    } else {
      // noch kein Modell: der Text geht nicht verloren, er wartet im Eingabefeld
      app.pendingInput.value = picked.text;
    }
    return;
  }
  if (picked == 'home') {
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.goHome();
    return;
  }
  if (picked == 'agent') {
    // erst zum Chat (dort gilt der gewählte Agent), dann das Agent-Blatt
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    await openProfilePicker(ShellControls.navigatorKey.currentContext ?? nav.context);
    return;
  }
  if (picked == 'scan') {
    // app ist oben schon gelesen – nicht vom (womöglich schon geschlossenen) Kontext abhängen
    Navigator.of(context).popUntil((r) => r.isFirst);
    await scanWithApp(app);
    return;
  }
  if (picked is PageActionHandle) picked.run();
  if (picked == 'write' || picked == 'talk') {
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    if (picked == 'write') {
      WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.openInput?.call());
    } else {
      final ctx = ShellControls.navigatorKey.currentContext ?? nav.context;
      if (ctx.mounted) openConversation(ctx, inChat: app.current != null && app.current!.entries.isNotEmpty && app.current!.id != AppController.feedId);
    }
    return;
  }
  if (picked is MoodReason) picked.open(context);
  if (picked is MenuTarget) picked.open(context);
}

/// Handy: das weiche Blatt mit der einen Sache oben (quick_sheet.dart).
Future<Object?> _phoneSheet(BuildContext context, AppController app, List<PageActionHandle> here, bool fly) => showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      clipBehavior: Clip.antiAlias,
      builder: (_) => QuickSheet(app: app, here: here, fly: fly),
    );

/// Breite Fenster (Mac, Tablet): dasselbe Menü als schwebende Karte.
Future<Object?> _wideSheet(BuildContext context, AppController app, List<PageActionHandle> here, bool fly) => showDialog<Object>(
      context: context,
      builder: (ctx) => Dialog(
        alignment: Alignment.bottomCenter,
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: AppColors.of(ctx).canvas,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(38)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 540, child: Padding(padding: const EdgeInsets.only(top: 18), child: QuickSheet(app: app, here: here, fly: fly))),
      ),
    );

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
              if (badge != null) Positioned(right: -2, top: -2, child: menuBadge(context, badge)),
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
                    if (t.badge != null) menuBadge(context, t.badge!),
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
        btn(Icons.space_dashboard_outlined, tr('Dashboard'), on: home, onTap: onHome),
        const SizedBox(height: 6),
        for (final g in groups.take(groups.length - 1)) ...[group(g), const SizedBox(height: 6)],
        const Spacer(),
        // Modell (Punkt = Zustand) – früher oben in „Alle Sachen“
        Builder(builder: (context) {
          final dot = switch (app.status) {
            EngineStatus.ready => c.mint,
            EngineStatus.loading => c.amber,
            EngineStatus.error => c.red,
            EngineStatus.none => c.faint,
          };
          return Stack(clipBehavior: Clip.none, children: [
            btn(Icons.memory_outlined, '${app.loadedModel?.displayName ?? tr('Kein Modell geladen')} · v$appVersion', onTap: () => openSettings(context, section: 'models')),
            Positioned(right: 6, bottom: 6, child: IgnorePointer(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)))),
          ]);
        }),
        const SizedBox(height: 6),
        group(groups.last),
      ]),
    );
  }
}


/// Ein Treffer der Suche im Schnellmenü.
class QuickHit {
  QuickHit(this.icon, this.title, this.where, this.open);
  final IconData icon;
  final String title, where;
  final void Function(BuildContext context) open;
}

/// Suche über alles: Menü & Einstellungen, Hilfe-Artikel, Chats, Wissen.
List<QuickHit> quickSearch(AppController app, List<MenuGroup> groups, String query) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return const [];
  final out = <QuickHit>[];
  for (final (t, where) in sidebarSearch(app, groups, q).take(5)) {
    out.add(QuickHit(t.icon, t.title, where ?? tr('Menü'), t.open));
  }
  for (final a in helpArticles
      .where((a) => '${a.title} ${a.summary} ${a.keywords}'.toLowerCase().contains(q))
      .take(3)) {
    out.add(QuickHit(Icons.help_outline, a.title, '${tr('Hilfe')} · ${a.summary}', (c) => openHelp(c, article: a.id)));
  }
  final chats = app.conversations
      .where((c) => c.id != AppController.feedId && !c.private && (c.title.toLowerCase().contains(q) || c.entries.any((e) => e.text.toLowerCase().contains(q))))
      .take(4);
  for (final conv in chats) {
    out.add(QuickHit(Icons.chat_bubble_outline, conv.title, tr('Chat'), (c) {
      app.selectConversation(conv);
      openSection(c, AppSection.chat);
    }));
  }
  if (!app.knowledge.isEmpty) {
    final seen = <String>{};
    for (final h in app.knowledge.search(q, k: 5)) {
      if (!seen.add(h.chunk.title) || seen.length > 3) continue;
      out.add(QuickHit(AppSection.knowledge.icon, h.chunk.title.isEmpty ? h.chunk.url : h.chunk.title, tr('Wissen'),
          (c) => openSection(c, AppSection.knowledge)));
    }
  }
  return out;
}
