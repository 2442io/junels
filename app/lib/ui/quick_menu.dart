// Schnellmenü im Design „Begleiter“: Bereiche und Ziele. Das Blatt selbst steht in quick_sheet.dart.
// Am Handy öffnet es der Knopf links in der Eingabeleiste; am Mac steht es als schmale Symbolleiste am Rand.

import 'package:flutter/material.dart';

import '../data/models.dart';
import 'today_view.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../version.dart';
import 'call_page.dart';
import 'conversation_page.dart';
import 'nav.dart';
import 'goals_page.dart';
import 'documents_page.dart' show openDocuments;
import 'extensions_page.dart' show openSkillsManager;
import 'gallery_page.dart' show openGallery;
import 'team_page.dart' show openTeam;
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
List<MenuGroup> menuGroups(AppController app) {
  MenuTarget sec(AppSection s, {String? badge}) => MenuTarget(s.icon, s.title, (c) => openSection(c, s), badge: badge);
  final todo = app.todoCount;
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
          badge: todo + results > 0 ? '${todo + results}' : null,
          hint: [if (todo > 0) '$todo ${tr('warten auf dich')}', if (results > 0) '$results ${tr('neue Ergebnisse')}'].join(' · ')),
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
  final picked = await (MediaQuery.sizeOf(context).width >= 700 ? _wideSheet(context, app, here) : _phoneSheet(context, app, here));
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
Future<Object?> _phoneSheet(BuildContext context, AppController app, List<PageActionHandle> here) => showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      clipBehavior: Clip.antiAlias,
      builder: (_) => QuickSheet(app: app, here: here),
    );

/// Breite Fenster (Mac, Tablet): das bisherige Blatt.
Future<Object?> _wideSheet(BuildContext context, AppController app, List<PageActionHandle> here) {
  // Benachrichtigungen stehen oben als Glocke – unten nicht noch einmal
  final groups = [for (final g in menuGroups(app)) if (g.icon != Icons.notifications_none) g];
  final search = TextEditingController();
  var query = '';
  var open = -1;
  final reasons = moodReasons(app, AppColors.of(context));
  return showModalBottomSheet<Object>(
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
                // Kopfzeile: Startseite · Benachrichtigungen · Version (nur Symbole)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    IconButton.filledTonal(
                      tooltip: tr('Zur Startseite'),
                      onPressed: () => Navigator.pop(ctx, 'home'),
                      icon: const Icon(Icons.home_outlined),
                    ),
                    const SizedBox(width: 6),
                    Badge(
                      isLabelVisible: app.todoCount + app.feedUnread > 0,
                      label: Text('${app.todoCount + app.feedUnread}'),
                      child: IconButton.filledTonal(
                        tooltip: tr('Benachrichtigungen'),
                        onPressed: () => Navigator.pop(ctx, 'inbox'),
                        icon: const Icon(Icons.notifications_none),
                      ),
                    ),
                    const Spacer(),
                    Tooltip(
                      message: tr('Versionen & Update'),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.pop(ctx, 'version'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: c.amber.withValues(alpha: 0.6))),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('v$appVersion', style: TextStyle(fontFamily: Ui.mono, fontSize: 11.5, color: c.amber, fontWeight: FontWeight.w600)),
                            if (app.updates.available.value != null) ...[const SizedBox(width: 6), menuBadge(ctx, '1')],
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
                // Suche über alles: Menü & Einstellungen, Hilfe, Chats, Wissen
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: search,
                    onChanged: (v) => setState(() => query = v),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) {
                      final h = quickSearch(app, groups, query);
                      if (h.isNotEmpty) Navigator.pop(ctx, h.first);
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: tr('Suchen – Hilfe, Wissen, Chats, Einstellungen …'),
                      suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() {
                            search.clear();
                            query = '';
                          })),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                if (query.trim().isNotEmpty) ...[
                  for (final h in quickSearch(app, groups, query))
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: Icon(h.icon, size: 20, color: c.mint),
                      title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                      subtitle: Text(h.where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                      onTap: () => Navigator.pop(ctx, h),
                    ),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: Icon(Icons.manage_search, size: 20, color: c.muted),
                    title: Text('${tr('Im Verlauf suchen')}: „${query.trim()}“', style: const TextStyle(fontSize: 15)),
                    onTap: () => Navigator.pop(ctx, 'history'),
                  ),
                ] else ...[
                // Die Wege zu Belvin – schreiben, Agent/Team wählen, sprechen, Code scannen
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52), padding: const EdgeInsets.symmetric(horizontal: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                        onPressed: () => Navigator.pop(ctx, 'write'),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        label: Text(tr('Schreiben'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Agent und Teams: auswählen, bearbeiten, einem Team einen Auftrag geben
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52), padding: const EdgeInsets.symmetric(horizontal: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                        onPressed: () => Navigator.pop(ctx, 'agent'),
                        icon: const Icon(Icons.badge_outlined, size: 20),
                        label: Text(tr('Agent'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52), padding: const EdgeInsets.symmetric(horizontal: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                        onPressed: () => Navigator.pop(ctx, 'talk'),
                        icon: const Icon(Icons.graphic_eq, size: 20),
                        label: Text(tr('Sprechen'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    // Kamera: Barcode oder QR-Code scannen (Produkt → Zutaten, Warnung vor der Meide-Liste)
                    if (canScanCodes) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: tr('Code scannen'),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(52, 52), padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                          onPressed: () => Navigator.pop(ctx, 'scan'),
                          child: const Icon(Icons.qr_code_scanner, size: 22),
                        ),
                      ),
                    ],
                  ]),
                ),
                // Modell: Überschrift „Modell“, darunter klein, welches
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.05),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.border)),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.memory, color: switch (app.status) {
                        EngineStatus.ready => c.mint,
                        EngineStatus.loading => c.amber,
                        EngineStatus.error => c.red,
                        _ => c.faint,
                      }),
                      title: Text(tr('Modell'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${app.loadedModel?.displayName ?? tr('Kein Modell geladen')}${switch (app.status) {
                            EngineStatus.ready => ' · ${tr('bereit')}',
                            EngineStatus.loading => ' · ${tr('lädt …')}',
                            EngineStatus.error => ' · ${tr('Fehler')}',
                            _ => '',
                          }}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.muted)),
                      trailing: Icon(Icons.chevron_right, size: 20, color: c.muted),
                      onTap: () => Navigator.pop(ctx, 'model'),
                    ),
                  ),
                ),
                // Was es nur auf dieser Seite gibt („Neu“ …)
                if (here.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                    child: Text(tr('Auf dieser Seite').toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: c.muted)),
                  ),
                  for (final a in here)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: c.mint.withValues(alpha: 0.14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.mint)),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          dense: true,
                          leading: Icon(a.icon, color: c.mint, size: 22),
                          title: Text(a.label, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                          onTap: () => Navigator.pop(ctx, a),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                ],
                // Warum Belvin gerade rot, gelb oder violett ist – und was zu tun ist
                if (reasons.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                    child: Text(tr('Das ist gerade los').toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: c.muted)),
                  ),
                  for (final r in reasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: Color.alphaBlend(r.color.withValues(alpha: 0.10), Theme.of(ctx).colorScheme.surface),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: r.color)),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          dense: true,
                          leading: Icon(r.icon, color: r.color, size: 22),
                          title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          subtitle: r.sub.isEmpty ? null : Text(r.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
                          trailing: Icon(Icons.chevron_right, size: 20, color: c.muted),
                          onTap: () => Navigator.pop(ctx, r),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                ],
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
                    // steht eine Zahl dran, sagt die Zeile, was dahinter steckt
                    subtitle: Builder(builder: (_) {
                      final hint = [for (final t in groups[i].targets) if (t.badge != null && (t.hint ?? '').isNotEmpty) t.hint!].join(' · ');
                      return Text(hint.isEmpty ? groups[i].sub : hint,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: hint.isEmpty ? c.muted : c.amber, fontWeight: hint.isEmpty ? null : FontWeight.w600));
                    }),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (groups[i].badge != null) menuBadge(ctx, groups[i].badge!),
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
                            subtitle: t.badge == null || (t.hint ?? '').isEmpty ? null : Text(t.hint!, style: TextStyle(fontSize: 12, color: c.amber)),
                            trailing: t.badge == null ? null : menuBadge(ctx, t.badge!),
                            onTap: () => Navigator.pop(ctx, t),
                          ),
                      ]),
                    ),
                ],
                ],
              ]),
            ),
          ),
        ),
      );
    }),
  );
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
        btn(Icons.home_outlined, tr('Zum Faden'), on: home, onTap: onHome),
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
