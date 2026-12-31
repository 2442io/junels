// Das Menü: drei Bereiche (Chat, Voice, Agent) und „Mehr“. Am Mac stehen sie als Leiste am Rand (mac_sidebar.dart) mit je einer
// eigenen Seite (area_page.dart), am Handy schaltet man im Schnellmenü zwischen ihnen um (quick_sheet.dart).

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
import 'device_control_page.dart';
import 'mac_control_page.dart' show MacControlPage, openMacControl;
import '../state/computer_use.dart' show ComputerHelper;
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
import 'timeline_page.dart' show openHistory;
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

/// Ein Ziel im Menü.
class MenuTarget {
  const MenuTarget(this.icon, this.title, this.open, {this.badge, this.hint, this.sub = '', this.state = '', this.action = ''});
  final IconData icon;
  final String title;

  /// Was dahinter steckt, in einem kurzen Satz.
  final String sub;

  /// Aktueller Stand („läuft“, „24“).
  final String state;

  /// Beschriftung des Knopfs auf der Bereichsseite.
  final String action;

  /// Was hinter der Zahl steckt („3 warten auf dich“) – steht unter dem Ziel.
  final String? hint;
  final void Function(BuildContext context) open;
  final String? badge;
}

/// Ein Bereich: Chat, Voice, Agent – und „Mehr“ mit Einstellungen, Auswertung und Hilfe.
class MenuGroup {
  const MenuGroup(this.icon, this.title, this.sub, this.targets, {this.key = '', this.color, this.parts = const []});
  final String key;
  final IconData icon;
  final String title, sub;
  final List<MenuTarget> targets;

  /// Kennfarbe des Bereichs
  final Color? color;

  /// Zwischenüberschriften: (Titel, Anzahl der Ziele)
  final List<(String, int)> parts;

  /// Zahl an der Zeile: Summe der Zahlen ihrer Ziele.
  String? get badge {
    final n = targets.fold<int>(0, (a, t) => a + (int.tryParse(t.badge ?? '') ?? 0));
    return n > 0 ? '$n' : null;
  }
}

/// Kennfarben der Bereiche und die Schrift darauf.
const areaChat = Color(0xFFCFE6FA), areaVoice = Color(0xFFC6EBDB), areaAgent = Color(0xFFF3D491), onArea = Color(0xFF1B2230);

/// „Agent-Team“: Teams, Ergebnisse, Versionen, Punkte.
MenuTarget agentTeamTarget(AppController app) {
  final busy = app.teamBoard.run != null && app.teamBoard.run!.phase != TeamPhase.done;
  return MenuTarget(Icons.groups_outlined, tr('Agent-Team'), openTeamResults,
      sub: tr('Mehrere Agenten, ein geprüftes Ergebnis'), state: busy ? tr('arbeitet') : '', action: tr('Team beauftragen'));
}

void _newChat(BuildContext c, AppController app, {String text = ''}) {
  openSection(c, AppSection.chat);
  app.newConversation();
  if (text.isNotEmpty) app.pendingInput.value = text;
}

/// Die drei Bereiche und „Mehr“. Hier steht jedes Ziel des Menüs genau einmal.
List<MenuGroup> menuGroups(AppController app) {
  final update = app.updates.available.value;
  final pending = app.memory.pending.length;
  final now = DateTime.now();
  final auto = app.prompts.where((p) => p.nextAfter(now) != null).length + app.flows.flows.where((f) => f.nextAfter(now) != null).length;
  final late = app.goals.overdueCount();
  final mac = ComputerHelper.supported || MacControlPage.preview;
  final screen = app.screenApps.length;
  return [
    MenuGroup(Icons.chat_bubble_outline, tr('Chat'), tr('Fragen, schreiben, Dateien. Belvin kennt deine Themen.'), key: 'chat', color: areaChat, [
      MenuTarget(Icons.edit_outlined, tr('Neuer Chat'), (c) => _newChat(c, app), sub: tr('Fragen, schreiben, Dateien anhängen'), action: tr('Schreiben')),
      MenuTarget(AppSection.knowledge.icon, tr('Wissen'), (c) => openSection(c, AppSection.knowledge),
          sub: tr('Was Belvin weiß: Gedächtnis, Quellen, Wissensnetz'), action: tr('Öffnen'), badge: pending > 0 ? '$pending' : null, hint: pending > 0 ? tr('Erinnerungen warten auf deine Bestätigung') : null),
      MenuTarget(Icons.folder_copy_outlined, tr('Dokumente'), openDocuments, sub: tr('Alles, was in Chats entstanden ist'), action: tr('Öffnen')),
      MenuTarget(Icons.bolt_outlined, tr('Vorlagen'), (c) => openSection(c, AppSection.prompts), sub: tr('Fertige Anweisungen mit einem Klick')),
      if (canScanCodes) MenuTarget(Icons.qr_code_scanner, tr('Code scannen'), (c) => scanCodeAndAsk(c), sub: tr('Barcode oder QR-Code vor die Kamera halten')),
      MenuTarget(Icons.badge_outlined, tr('Assistent wählen'), (c) {
        openSection(c, AppSection.chat);
        openProfilePicker(ShellControls.navigatorKey.currentContext ?? c);
      }, sub: tr('Wer antwortet: allgemein oder dein eigener Agent')),
    ]),
    MenuGroup(Icons.graphic_eq, tr('Voice'), tr('Reden statt tippen. Belvin hört zu, antwortet und schreibt mit.'), key: 'voice', color: areaVoice, [
      MenuTarget(Icons.graphic_eq, tr('Gespräch'), (c) => openConversation(c), sub: tr('Einfach reden, Belvin antwortet mit Stimme'), action: tr('Sprechen')),
      MenuTarget(Icons.mic_none, tr('Mitschrift'), openTranscriber, sub: tr('Zusammenfassung, Todos und das Original'), action: tr('Aufnehmen')),
      MenuTarget(Icons.phone_forwarded_outlined, tr('Anrufen lassen'), openCallAssistant, sub: tr('Belvin telefoniert für dich'), action: tr('Anruf planen')),
      MenuTarget(Icons.record_voice_over_outlined, tr('Per Stimme steuern'), (c) => openHelp(c, article: 'instant'), sub: tr('Was du sagen kannst, zum Beispiel „Öffne Notizen“')),
      MenuTarget(Icons.tune, tr('Stimme und Sprache'), (c) => openSettings(c, section: 'voice'), sub: tr('Stimme, Tempo, Mikrofon')),
    ]),
    MenuGroup(Icons.auto_awesome_outlined, tr('Agent'), mac ? tr('Belvin erledigt Dinge für dich, am Mac und im Web.') : tr('Belvin erledigt Dinge für dich, in Apps und im Web.'), key: 'agent', color: areaAgent, [
      if (mac)
        MenuTarget(Icons.desktop_mac_outlined, tr('Mac steuern'), openMacControl,
            sub: tr('Klickt und tippt in deinen Programmen'), state: screen == 0 ? tr('einrichten') : '$screen ${tr(screen == 1 ? 'Programm' : 'Programme')}', action: screen == 0 ? tr('Einrichten') : tr('Auftrag geben'))
      else
        MenuTarget(Icons.smartphone, tr('Gerät steuern'), openDeviceControl,
            sub: tr('Belvin über allen Apps, liest und tippt für dich'), state: app.float.ready ? (screen == 0 ? tr('bereit') : '$screen ${tr(screen == 1 ? 'App' : 'Apps')}') : tr('einrichten'), action: app.float.ready ? tr('Öffnen') : tr('Einrichten')),
      MenuTarget(Icons.public, tr('Im Web arbeiten'), (c) => _newChat(c, app, text: '/begleiten '),
          sub: tr('Formulare, Buchungen, Recherche. Vor dem Absenden fragt Belvin.'), state: app.activeGuides.isNotEmpty ? tr('offen') : '', action: tr('Auftrag geben')),
      agentTeamTarget(app),
      MenuTarget(Icons.extension_outlined, tr('Skills'), (c) => openSkillsManager(c), sub: tr('Wiederkehrende Aufgaben mit einem Befehl'), state: '${app.skills.enabled.length}'),
      MenuTarget(Icons.schedule, tr('Automatisch'), (c) => openSkillsManager(c, filter: 'schedule'), sub: tr('Geplant, beobachtet, Abläufe'), state: auto == 0 ? '' : '$auto ${tr('geplant')}'),
      MenuTarget(Icons.widgets_outlined, tr('Gadgets'), openGallery, sub: tr('Kleine eigene Apps')),
      MenuTarget(Icons.flag_outlined, tr('Ziele'), openGoals, sub: tr('Schritt für Schritt dranbleiben'),
          badge: late > 0 ? '$late' : null, hint: switch (late) { 0 => null, 1 => tr('1 Schritt überfällig'), final n => '$n ${tr('Schritte überfällig')}' }),
      MenuTarget(Icons.fact_check_outlined, tr('Team & Freigaben'), openTeam, sub: tr('Was läuft und was auf dein OK wartet'), badge: app.pendingApprovals.isEmpty ? null : '${app.pendingApprovals.length}'),
      MenuTarget(Icons.route_outlined, tr('Gelernte Wege'), openRecipes, sub: tr('Webseiten, die Belvin schon kennt')),
    ]),
    MenuGroup(Icons.more_horiz, tr('Mehr'), tr('Einstellungen, Auswertung und Hilfe'), key: 'mehr', parts: [(tr('Einstellungen'), 6), (tr('Nachsehen'), 3), (tr('Kennenlernen'), 6)], [
      MenuTarget(Icons.settings_outlined, tr('Alle Einstellungen'), (c) => openSettings(c), sub: tr('Mit Suche über jede einzelne')),
      MenuTarget(Icons.memory, tr('KI: Chat, Voice & Agent'), (c) => openSettings(c, section: 'ki'), sub: app.loadedModel?.displayName ?? tr('Kein Modell geladen')),
      MenuTarget(Icons.cable, tr('Verbindungen & Web'), (c) => openSettings(c, section: 'ext'), sub: tr('Internet, Apps, E-Mail, Kalender')),
      MenuTarget(Icons.palette_outlined, tr('Darstellung & Mitteilungen'), (c) => openSettings(c, section: 'app'), sub: tr('Design, Schrift, Ruhezeiten')),
      MenuTarget(Icons.manage_accounts_outlined, tr('Konto & Daten'), (c) => openSettings(c, section: 'account'), sub: tr('Anmeldung, Abgleich, Sicherung')),
      MenuTarget(Icons.system_update_alt, tr('Updates & Wartung'), (c) => openSettings(c, section: 'maint'),
          sub: '${tr('Version')} $appVersion', badge: update != null ? '1' : null, hint: update != null ? '${tr('Neue Version')} ${update.version}' : null),
      MenuTarget(Icons.history, tr('Aktivität & Überwachung'), (c) => openSection(c, AppSection.activity), sub: tr('Was Belvin getan hat')),
      MenuTarget(Icons.insights_outlined, tr('Auswertung'), (c) => openSection(c, AppSection.analytics), sub: tr('Nutzung und gesparte Zeit')),
      MenuTarget(Icons.dashboard_outlined, tr('Artefakte & Metriken'), (c) {
        Navigator.of(c).popUntil((r) => r.isFirst);
        ShellControls.openRight?.call();
      }, sub: tr('Dateien und Messwerte zum Chat')),
      MenuTarget(Icons.help_outline, tr('Hilfe'), (c) => openSection(c, AppSection.help), sub: tr('Anleitungen mit Suche')),
      MenuTarget(Icons.tour_outlined, tr('Geführte Tour'), (c) => chooseTour(c, app), sub: tr('Belvin zeigt dir alles')),
      MenuTarget(Icons.flag_circle_outlined, tr('Geführter Auftrag'), openFirstTask, sub: tr('Einmal Schritt für Schritt mitgehen')),
      MenuTarget(Icons.lightbulb_outline, tr('Ideen zum Ausprobieren'), openIdeas, sub: tr('Beispiele zum Antippen')),
      MenuTarget(Icons.travel_explore, tr('Alle Extensions'), (c) => openSection(c, AppSection.extensions), sub: tr('Skills und Gadgets durchsuchen')),
      MenuTarget(Icons.school_outlined, tr('Heute gelernt'), (c) {
        openSection(c, AppSection.chat);
        app.newConversation();
        app.send(tr('Was hast du heute gelernt?'));
      }, sub: tr('Was sich Belvin heute gemerkt hat')),
    ]),
  ];
}

Widget menuBadge(BuildContext context, String n, {bool dark = false}) {
  final c = AppColors.of(context);
  // feste eigene Breite: in einer Listenzeile darf die Plakette nicht die ganze Zeile füllen
  return UnconstrainedBox(
    child: Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: dark ? onArea : c.amber, borderRadius: BorderRadius.circular(10)),
      child: Center(widthFactor: 1, child: Text(n, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: dark ? Colors.white : const Color(0xFF2A2208)))),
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
Future<void> showQuickMenu(BuildContext context, {bool search = false}) async {
  final app = AppScope.read(context);
  // vor dem Öffnen merken: danach liegt das Blatt oben und keine Seite ist mehr „aktuell“
  final here = ShellControls.activeActions;
  final fly = MenuHint.visible; // die Punkte aus dem Hinweis fliegen auf ihre Kacheln
  MenuHint.opened(DateTime.now());
  app.noteMenu(opened: true);
  final picked = await (MediaQuery.sizeOf(context).width >= 700 ? _wideSheet(context, app, here, fly, search) : _phoneSheet(context, app, here, fly, search));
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
Future<Object?> _phoneSheet(BuildContext context, AppController app, List<PageActionHandle> here, bool fly, bool search) => showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      clipBehavior: Clip.antiAlias,
      builder: (_) => QuickSheet(app: app, here: here, fly: fly, search: search),
    );

/// Breite Fenster (Mac, Tablet): dasselbe Menü als schwebende Karte.
Future<Object?> _wideSheet(BuildContext context, AppController app, List<PageActionHandle> here, bool fly, bool search) => showDialog<Object>(
      context: context,
      builder: (ctx) => Dialog(
        alignment: Alignment.bottomCenter,
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: AppColors.of(ctx).canvas,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(38)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 540, child: Padding(padding: const EdgeInsets.only(top: 18), child: QuickSheet(app: app, here: here, fly: fly, search: search))),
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
        btn(Icons.timeline, tr('Zeitlauf'), badge: app.bellCount > 0 ? '${app.bellCount}' : null, onTap: () => openSection(context, AppSection.inbox)),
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
