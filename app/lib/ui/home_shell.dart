import 'dart:async';
// Three-Pane-Layout mit drei Breakpoints (SRS Abschnitt 3):
//   < 900 px   Smartphone / Tablet hochkant: Sidebar und Inspector als Drawer
//   900–1200   Tablet quer: Sidebar als Drawer, Inspector fest rechts
//   ≥ 1200     Mac / großes Tablet: alle drei Bereiche sichtbar

import '../state/online_services.dart';
import 'goals_page.dart' show openGoals;
import 'analytics_page.dart' show AnalyticsPage;
import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'browser_panel.dart';
import 'chat_view.dart';
import 'guide_card.dart';
import 'inspector.dart';
import 'prompt_editor.dart';
import 'conversation_page.dart';
import 'sidebar.dart';
import 'system_check.dart';
import 'nav.dart';
import 'self_test_page.dart';
import 'watchlist_page.dart';
import 'flows_page.dart';
import '../state/notifications.dart';
import 'notify_style.dart';
import 'profile_picker.dart';
import 'scan.dart' show showCrashNotice;
import 'update_page.dart';
import 'top_notice.dart';
import 'tour.dart';
import 'junels_bell.dart';
import 'chat_tabs.dart';
import 'gadget_tester.dart' show testGadgetPage;
import 'theme.dart';
import 'today_view.dart';
import 'start_bar.dart';
import 'web_settings.dart' show chooseDataProfile;
import 'transcribe_page.dart';
import 'call_page.dart';
import 'settings_page.dart' show openSettings;
import '../l10n.dart';

/// Fragt, ob der Agent ins Internet darf.
/// App-Code für private Chats (nur wenn das Gerät keine Bildschirmsperre hat).
Future<String?> askAppPin(BuildContext context, {required bool create}) {
  final a = TextEditingController(), b = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void done() {
        final pin = a.text.trim();
        if (pin.length < 4) return set(() => error = tr('Mindestens 4 Ziffern.'));
        if (create && pin != b.text.trim()) return set(() => error = tr('Die Codes stimmen nicht überein.'));
        Navigator.pop(ctx, pin);
      }

      InputDecoration deco(String label) => InputDecoration(labelText: label, errorText: null);
      return AlertDialog(
        icon: const Icon(Icons.pin_outlined),
        title: Text(create ? tr('App-Code festlegen') : tr('App-Code eingeben')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (create) ...[
            Text(tr('Dieses Gerät hat keine Bildschirmsperre. Lege einen Code fest, der deine privaten Chats schützt.')),
            const SizedBox(height: 4),
            Text(tr('Vergisst du ihn, lassen sich private Chats nicht mehr öffnen.'),
                style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: a,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: deco(tr('Code')),
            onSubmitted: (_) => create ? null : done(),
          ),
          if (create)
            TextField(
              controller: b,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: deco(tr('Code wiederholen')),
              onSubmitted: (_) => done(),
            ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: done, child: Text(create ? tr('Festlegen') : tr('Öffnen'))),
        ],
      );
    }),
  );
}

Future<NetworkChoice> askNetworkConsent(BuildContext context, String purpose) async {
  final service = onlineServiceOf(purpose);
  final r = await showDialog<NetworkChoice>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.public),
      title: Text(tr('Internetzugriff erlauben?')),
      content: Text(('Der Agent möchte ins Internet:\n\n$purpose\n\n' + tr('Dabei wird nur diese Anfrage gesendet. Das Sprachmodell selbst läuft weiter lokal.\n\n') + tr('„Einmal“ gilt für diese Frage, „Ganzer Chat“ für alle weiteren Fragen in diesem Chat.'))),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(
            child: TextButton(onPressed: () => Navigator.pop(ctx, NetworkChoice.deny), child: Text(tr('Nein'))),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx, NetworkChoice.once),
                child: Text(tr('Einmal'), textAlign: TextAlign.center)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: FilledButton(
                onPressed: () => Navigator.pop(ctx, NetworkChoice.chat),
                child: Text(tr('Ganzer Chat'), textAlign: TextAlign.center)),
          ),
        ]),
        // Fester Dienst (Wetter, Börse …): auf Wunsch immer – ohne weitere Rückfrage, auch in geplanten Aufgaben
        if (service != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(ctx, NetworkChoice.always),
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: Text('${tr('Immer für')} ${tr(service.label)}', textAlign: TextAlign.center),
              ),
            ),
          ),
      ],
    ),
  );
  return r ?? NetworkChoice.deny;
}

/// Fragt, ob eine Frage an den Cloud-Anbieter gehen darf.
Future<NetworkChoice> askCloudConsent(BuildContext context, String reason) async {
  final c = AppColors.of(context);
  final r = await showDialog<NetworkChoice>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.cloud_upload_outlined, color: c.blue),
      title: Text(tr('Cloud-Anbieter verwenden?')),
      content: Text(('$reason\n\n' + tr('Dabei gehen deine Frage, der bisherige Chatverlauf und gefundene Inhalte an den Anbieter.\n\n') + tr('„Einmal“ gilt für diese Frage, „Ganzer Chat“ für alle weiteren Fragen in diesem Chat.'))),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(child: TextButton(onPressed: () => Navigator.pop(ctx, NetworkChoice.deny), child: Text(tr('Nein')))),
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx, NetworkChoice.once),
                child: Text(tr('Einmal'), textAlign: TextAlign.center)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: FilledButton(
                onPressed: () => Navigator.pop(ctx, NetworkChoice.chat),
                child: Text(tr('Ganzer Chat'), textAlign: TextAlign.center)),
          ),
        ]),
      ],
    ),
  );
  return r ?? NetworkChoice.deny;
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  /// null = automatisch: nur zeigen, wenn der Chat Artefakte hat
  bool? _inspectorChoice;
  bool get _inspectorVisible => _inspectorChoice ?? (AppScope.read(context).current?.artifacts.isNotEmpty ?? false);
  bool _focus = false; // Fokus-Modus: nur der Chat

  // Design „Begleiter“ am Handy: 0 Heute (bzw. der offene Chat), 1 Verlauf, 2 Werkzeuge
  bool _all = false; // Design „Begleiter“ am Handy: die ganze Liste (Suche, Ordner) ist offen
  int _navTick = -1;
  bool _firstRunHandled = false;

  // Private Chats sperren, sobald die App in den Hintergrund geht (Handy) bzw. ausgeblendet wird (Mac)
  AppLifecycleListener? _life;

  @override
  void initState() {
    super.initState();
    // Belvin war beim letzten Mal abgestürzt: oben melden, Details zum Kopieren
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = AppScope.read(context);
      void crash() {
        final t = app.lastCrash.value;
        if (t != null) showCrashNotice(t);
      }
      app.lastCrash.addListener(crash);
      crash();
      // Update gefunden (von selbst beim Start, alle 6 h und beim Zurückkommen): einmal je Version oben melden
      String? told;
      void update() {
        final info = app.updates.available.value;
        if (info == null || told == info.version || !mounted) return;
        told = info.version;
        TopNotice.show(Text('${tr('Neue Version')} ${info.version} ${tr('ist da')}'),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(label: tr('Ansehen'), onPressed: () {
              final ctx = ShellControls.navigatorKey.currentState?.overlay?.context;
              if (ctx != null) openUpdates(ctx);
            }));
      }
      app.updates.available.addListener(update);
      update();
    });
    // kurz weg (Foto, Datei wählen, Bestätigung) zählt nicht – erst nach 30 s im Hintergrund wieder sperren
    DateTime? hiddenAt;
    void back() {
      final h = hiddenAt;
      hiddenAt = null;
      // nach einer Weile im Hintergrund: gleich wieder nach Updates sehen
      final up = AppScope.read(context).updates;
      if (h != null && DateTime.now().difference(h).inMinutes >= 20 && (up.lastCheck == null || DateTime.now().difference(up.lastCheck!).inMinutes >= 30)) {
        unawaited(up.check(quiet: true));
      }
      if (h != null && DateTime.now().difference(h).inSeconds >= 30) AppScope.read(context).lockPrivateChats();
    }
    _life = AppLifecycleListener(
      onHide: () => hiddenAt ??= DateTime.now(),
      onShow: back,
      onResume: back,
    );
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  void _onReady(AppController app) {
    if (_firstRunHandled) return;
    _firstRunHandled = true;
    // Im Chat als Karte fragen; ist der Chat nicht zu sehen, als Dialog
    app.pinPrompt = (create) => askAppPin(context, create: create);
    app.consentHandler = (purpose) => app.askInChat('internet', purpose, () => askNetworkConsent(context, purpose));
    app.cloudConsentHandler = (reason) => app.askInChat('cloud', reason, () => askCloudConsent(context, reason));
    app.deviceBridge.confirmHandler = (title, detail) => _confirm(title, detail);
    app.choiceHandler = (title, detail) => _choice(title, detail);
    app.dataChoiceHandler = (purpose, profiles) async => mounted ? chooseDataProfile(context, purpose, profiles) : null;
    // /mitschrift (oder Schnellmenü): Aufnahme-Seite öffnen
    app.openTranscriberRequest.addListener(() {
      if (mounted) openTranscriber(context);
    });
    app.showChatRequest.addListener(() {
      if (mounted) _go(AppSection.chat);
    });
    // „Ruf beim … an und mach einen Termin“ → Anruf-Assistent
    app.openCallAssistant = (b) {
      if (mounted) openCallAssistant(context, b);
    };
    // „Öffne die Einstellungen“ – ohne Sprachmodell
    app.openPage = (id) {
      final s = AppSection.values.asNameMap()[id];
      if (!mounted || s == null) return false;
      if (MediaQuery.sizeOf(context).width >= 1100 && !_focus) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        _go(s);
      } else {
        openSection(context, s);
      }
      return true;
    };
    // Gadget-Bauer: Selbsttest unsichtbar im Overlay
    app.gadgetTester = (html, hosts) async {
      if (!mounted) return null;
      return testGadgetPage(Overlay.of(context, rootOverlay: true), html, hosts);
    };
    app.pendingLaunch.addListener(() => _launch(app));
    if (app.pendingLaunch.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _launch(app));
    if (app.needsSystemCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await openSystemCheck(context);
        // erster Start: danach führt Belvin durch die App
        if (mounted) await maybeStartTour(context, app, firstRun: true);
      });
    } else {
      // nach einem Update: auf Wunsch nur das Neue zeigen
      Future<void>.delayed(const Duration(milliseconds: 1500), () async {
        if (mounted) await maybeStartTour(context, app);
      });
    }
  }

  Future<bool> _confirm(String title, String detail) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.help_outline),
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nein'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Ja, ausführen'))),
        ],
      ),
    );
    return ok ?? false;
  }

  /// Freigabe je Website: Nein / Einmal / Immer auf dieser Seite
  Future<String> _choice(String title, String detail) async {
    final r = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.verified_user_outlined),
        title: Text(title),
        content: Text(detail),
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: Text(tr('Nein'))),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'always'), child: Text(tr('Hier immer'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'once'), child: Text(tr('Ja, einmal'))),
        ],
      ),
    );
    return r ?? 'no';
  }

  /// Schnellstart vom Startbildschirm / Dock-Menü.
  void _launch(AppController app) {
    final a = app.pendingLaunch.value;
    if (a == null || !mounted) return;
    app.pendingLaunch.value = null;
    if (a == 'conversation') {
      openConversation(context);
    } else if (a == 'call') {
      openCallAssistant(context);
    } else if (a == 'selftest') {
      openSelfTest(context);
    } else if (a.startsWith('watch:') && app.watchlist.items.any((w) => w.id == a.substring(6))) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => WatchDetailPage(id: a.substring(6))));
    } else if (a.startsWith('flow:') && app.flows.flows.any((f) => f.id == a.substring(5))) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => FlowEditor(id: a.substring(5))));
    } else if (a.startsWith('watch:') || a.startsWith('flow:') || a == 'watch' || a == 'flows' || a == 'tasks') {
      final a2 = a.startsWith('watch:') ? 'watch' : (a.startsWith('flow:') ? 'flows' : a);
      // Watchlist gehört jetzt zu den Prozessen
      final s = a2 == 'watch' ? AppSection.flows : AppSection.values.firstWhere((x) => x.name == a2);
      final desktop = MediaQuery.sizeOf(context).width >= 1100 && !_focus;
      if (desktop) {
        _go(s);
      } else {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => pageFor(s)));
      }
    } else if (a == 'ask') {
      // Menüleiste / Tastenkürzel am Mac: zum Faden und gleich das Eingabefeld
      Navigator.of(context).popUntil((r) => r.isFirst);
      app.goHome();
      WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.openInput?.call());
    } else if (a == 'quality') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AnalyticsPage()));
    } else if (a == 'goals') {
      openGoals(context);
    } else if (a == 'showchat') {
      // z. B. aus einer Ziel-Mitteilung: der Chat läuft schon, hier nur hinsehen
      Navigator.of(context).popUntil((r) => r.isFirst);
      ShellControls.goSection?.call(AppSection.chat);
    } else if (a == 'newchat') {
      app.newConversation();
    } else if (a.startsWith('prompt:')) {
      final p = app.prompts.where((x) => x.id == a.substring(7)).firstOrNull;
      if (p != null) runSavedPrompt(context, app, p);
    }
  }

  AppSection _section = AppSection.chat;

  void _go(AppSection s) {
    if (_section != s) setState(() => _section = s);
  }

  @override
  Widget build(BuildContext context) {
    // Handy im Design „Begleiter“: Startbild und Chat ohne Umrandungen
    if (AppScope.of(context).settings.uiStyle == 'begleiter' && MediaQuery.sizeOf(context).width < 700) {
      return Theme(data: softTheme(Theme.of(context)), child: Builder(builder: _content));
    }
    return _content(context);
  }

  Widget _content(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (app.initError == null) _onReady(app);
    if (app.initError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Start fehlgeschlagen:\n${app.initError}', textAlign: TextAlign.center),
          ),
        ),
      );
    }

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final desktop = w >= 1100;
      final tabletWide = w >= 900 && !desktop;
      final compact = !desktop && !tabletWide;
      final colors = AppColors.of(context);
      final divider = VerticalDivider(width: 1, color: colors.border);
      final section = desktop ? _section : AppSection.chat;
      final onChat = section == AppSection.chat;
      // Design „Begleiter“ am Handy: ein Startbild mit deinen Sachen statt Menü-Knopf. Eine offene Sache hat einen Zurück-Pfeil.
      final companion = compact && !_focus && app.settings.uiStyle == 'begleiter';
      if (_navTick != app.navTick) {
        _navTick = app.navTick;
        _all = false; // eine Sache wurde gewählt oder neu angelegt
      }
      final cur = app.current;
      final inChat = cur != null && (cur.entries.isNotEmpty || cur.private);
      final placesHome = companion && !inChat;

      void toggleFocus() {
        final s = _scaffold.currentState;
        if (s?.isDrawerOpen ?? false) s!.closeDrawer();
        if (s?.isEndDrawerOpen ?? false) s!.closeEndDrawer();
        setState(() => _focus = !_focus);
      }

      final calm = app.settings.uiStyle == 'begleiter'; // Mitteilungen, Gespräch und „Neu“ liegen bei der Figur bzw. im Feld
      final actions = <Widget>[
        if (!_focus && calm) ...[
          // Glocke in der Farbe der Figur, mit Zahl – Benachrichtigungen und Ergebnisse
          const JunelsBell(),
          const SizedBox(width: 2),
          // Artefakte dieser Sache: nur zeigen, wenn es welche gibt
          if (app.artifacts.isNotEmpty || app.inspectorAttention || (!compact && _inspectorVisible))
            PillIconButton(
              icon: Icons.folder_open_outlined,
              tooltip: '${tr('Artefakte dieser Sache')} (${app.artifacts.length})',
              active: !compact && _inspectorVisible,
              badge: app.inspectorAttention,
              onPressed: () {
                app.clearInspectorAttention();
                if (compact) {
                  _scaffold.currentState?.openEndDrawer();
                } else {
                  setState(() => _inspectorChoice = !_inspectorVisible);
                }
              },
            ),
          const SizedBox(width: 6),
        ],
        if (!_focus && !calm) ...[
          // Glocke: Punkt in der Farbe der wichtigsten neuen Mitteilung (Warnung rot, Aktion violett, Erinnerung gelb …)
          Builder(builder: (context) {
            final top = app.notifier.topUnread ?? (app.todoCount > 0 ? NotifyKind.aktion : null);
            return PillIconButton(
              icon: top != null ? Icons.notifications_active : Icons.notifications_none,
              tooltip: top == null ? tr('Mitteilungen') : 'Mitteilungen – neu: ${top.label}',
              badge: top != null,
              badgeColor: top?.colors(context).$1,
              onPressed: () => openSection(context, AppSection.inbox),
            );
          }),
          const SizedBox(width: 6),
          if (!compact) ...[
            PillIconButton(
              icon: Icons.graphic_eq,
              tooltip: tr('Gesprächsmodus'),
              onPressed: app.status == EngineStatus.ready && !app.running ? () => openConversation(context) : null,
            ),
            const SizedBox(width: 6),
          ],
          if (!compact) ...[
            PillIconButton(icon: Icons.add, tooltip: tr('Neuer Chat'), onPressed: app.newConversation),
            const SizedBox(width: 6),
          ],
          if (compact)
            PillIconButton(
              icon: Icons.dashboard_outlined,
              tooltip: tr('Artefakte & Metriken'),
              badge: app.inspectorAttention,
              onPressed: () {
                app.clearInspectorAttention();
                _scaffold.currentState?.openEndDrawer();
              },
            )
          else
            PillIconButton(
              icon: Icons.view_sidebar_outlined,
              tooltip: _inspectorVisible ? tr('Artefakte ausblenden') : tr('Artefakte einblenden'),
              active: _inspectorVisible,
              badge: app.inspectorAttention && !_inspectorVisible,
              onPressed: () {
                app.clearInspectorAttention();
                setState(() => _inspectorChoice = !_inspectorVisible);
              },
            ),
          const SizedBox(width: 6),
        ],
        if (!compact || _focus)
          PillIconButton(
            icon: _focus ? Icons.close_fullscreen : Icons.open_in_full,
            tooltip: _focus ? tr('Fokus beenden') : tr('Fokus: nur der Chat'),
            active: _focus,
            onPressed: toggleFocus,
          ),
        const SizedBox(width: 12),
      ];

      final appBar = AppBar(
        toolbarHeight: 62,
        titleSpacing: desktop || _focus ? 20 : 4,
        title: _TitleBar(app: app),
        leading: desktop || _focus
            ? null
            : companion
                ? IconButton(tooltip: tr('Zurück zur Startseite'), icon: const Icon(Icons.arrow_back), onPressed: app.goHome)
                : IconButton(
                tooltip: tr('Menü'),
                icon: ValueListenableBuilder(
                  valueListenable: app.updates.available,
                  builder: (context, info, _) => Badge(isLabelVisible: info != null, child: const Icon(Icons.menu)),
                ),
                onPressed: () => _scaffold.currentState?.openDrawer(),
              ),
        automaticallyImplyLeading: false,
        actions: actions,
      );

      final drawerWidth = compact ? (w * 0.88).clamp(280.0, 340.0) : 320.0;
      final chatArea = Row(children: [
        Expanded(
          child: Column(children: [
            // Mac: Reiter „Übersicht“ + letzte Sachen über dem Chat
            // Begleiter (Mac und Handy): Reiter „Übersicht“ + letzte Sachen über dem Chat
            if (!_focus && app.settings.uiStyle == 'begleiter')
              // im Browser-Vollbild treten die Reiter zurück
              ListenableBuilder(
                listenable: app.browser,
                builder: (context, _) => app.browser.full && app.browser.visible && app.browser.expanded ? const SizedBox.shrink() : const ChatTabs(),
              ),
            ListenableBuilder(listenable: app.browser, builder: (context, _) => const GuideCard()),
            Expanded(child: BrowserDock(browser: app.browser, child: const ChatView())),
          ]),
        ),
        if (!compact && _inspectorVisible && !_focus) ...[
          divider,
          SizedBox(width: desktop ? 360 : 320, child: const InspectorPanel()),
        ],
      ]);

      ShellControls.openLeft = desktop || _focus
          ? null
          : companion
              ? () {
                  // „Menü“ heißt im neuen Design: alle Sachen – Suche und Themen stehen jetzt auf dem Startbild
                  if (inChat) app.goHome();
                  setState(() {
                    _navTick = app.navTick;
                    _all = false;
                  });
                  SachenBrowser.focusRequest.value++;
                }
              : () => _scaffold.currentState?.openDrawer();
      ShellControls.openRight = compact && !_focus
          ? () {
              app.clearInspectorAttention();
              _scaffold.currentState?.openEndDrawer();
            }
          : (_focus
              ? null
              : () {
                  app.clearInspectorAttention();
                  setState(() => _inspectorChoice = !_inspectorVisible);
                });
      ShellControls.goSection = _go;
      return ShellNav(
        section: section,
        embedded: desktop && !_focus,
        go: _go,
        child: Scaffold(
          key: _scaffold,
          drawer: desktop || _focus || companion
              ? null
              : Drawer(width: drawerWidth, child: const SafeArea(child: Sidebar(inDrawer: true))),
          endDrawer: compact && !_focus
              ? Drawer(
                  width: (w * 0.92).clamp(280.0, 420.0),
                  child: SafeArea(
                    child: Column(children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          tooltip: tr('Schließen'),
                          icon: const Icon(Icons.close),
                          onPressed: () => _scaffold.currentState?.closeEndDrawer(),
                        ),
                      ),
                      const Expanded(child: InspectorPanel()),
                    ]),
                  ),
                )
              : null,
          body: Row(
            children: [
              // „Begleiter“ am Mac: die Seitenleiste liegt global über dem Navigator (MacSidebar)
              if (desktop && !_focus && app.settings.uiStyle != 'begleiter') ...[
                ValueListenableBuilder<bool>(
                  valueListenable: DesktopSachen.all,
                  builder: (context, all, _) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    // Design „Begleiter“: nur die Symbolleiste – der Faden steht in der Mitte
                    width: app.settings.uiStyle == 'begleiter' ? (all ? 348 : 64) : 284,
                    child: SafeArea(
                      right: false,
                      child: app.settings.uiStyle == 'begleiter'
                          ? DesktopSachen(app: app, onHome: () => _go(AppSection.chat))
                          : const Sidebar(),
                    ),
                  ),
                ),
                divider,
              ],
              Expanded(
                child: onChat
                    ? PopScope(
                        // Zurück-Taste (Android): aus der Sache bzw. der ganzen Liste zurück zum Startbild, erst dann App verlassen
                        canPop: !(companion && (inChat || _all)),
                        onPopInvokedWithResult: (didPop, _) {
                          if (didPop) return;
                          if (inChat) {
                            app.goHome();
                          } else {
                            setState(() => _all = false);
                          }
                        },
                        child: Scaffold(
                        appBar: placesHome ? StartBar(app: app, all: _all, onAll: (v) => setState(() => _all = v)) : appBar,
                        body: SafeArea(
                          top: false,
                          child: placesHome && _all ? const Sidebar() : chatArea,
                        )))
                    : KeyedSubtree(key: ValueKey(section), child: pageFor(section)),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final (color, label) = switch (app.status) {
      EngineStatus.ready => (c.mint, app.loadedModel?.displayName ?? tr('Modell bereit')),
      EngineStatus.loading => (c.amber, tr('Modell wird geladen …')),
      EngineStatus.error => (c.red, tr('Fehler beim Laden')),
      EngineStatus.none => (c.faint, tr('Kein Modell geladen')),
    };
    final route = app.routingLabel;
    // Startbild (Begleiter): oben steht die Suche über alle Sachen statt „Belvin“
    final atHome = app.settings.uiStyle == 'begleiter' && (app.current == null || (app.current!.entries.isEmpty && !app.current!.private));
    if (atHome && app.canChat && app.status != EngineStatus.loading && app.status != EngineStatus.error) return const HomeSearchField();
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => openSettings(context, section: 'models'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Design „Begleiter“: Solange keine Sache offen ist, steht hier Belvin selbst
          Builder(builder: (context) {
            final home = app.settings.uiStyle == 'begleiter' && (app.current == null || (app.current!.entries.isEmpty && !app.current!.private));
            final conv = app.current;
            final title = Text(home ? 'Belvin' : app.isLocked(conv) ? tr('Privater Chat') : tr(conv?.title ?? 'Neuer Chat'),
                style: t.titleMedium?.copyWith(fontSize: 16.5), overflow: TextOverflow.ellipsis);
            if (home || conv == null || app.isLocked(conv) || conv.id == AppController.feedId) return title;
            // Titel antippen = umbenennen
            return Tooltip(
              message: tr('Chat umbenennen'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => renameChatDialog(context, conv),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: title),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 15, color: c.faint),
                ]),
              ),
            );
          }),
          // Design „Begleiter“: Modell, Profil und Verarbeitung stehen nicht mehr unter dem Titel
          // (Profil und Verarbeitung sind die Knöpfe über dem Eingabefeld, das Modell liegt im Schnellmenü).
          // Nur wenn mit dem Modell etwas nicht stimmt – fehlt, lädt, Fehler –, steht es hier.
          if (app.settings.uiStyle == 'begleiter') ...[
            if (!app.canChat || app.status == EngineStatus.loading || app.status == EngineStatus.error) ...[
              const SizedBox(height: 2),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(child: MonoText(label, size: 11)),
              ]),
            ] else if (AppColors.isSoft(context))
              // was hier gerade geschieht – auch wenn du nach oben gescrollt hast
              ValueListenableBuilder(
                valueListenable: app.pendingDecision,
                builder: (context, d, _) {
                  final waits = app.runningHere && d != null || (app.current?.entries.any((e) => e.actions.any((a) => a['status'] == 'pending')) ?? false);
                  if (!waits && !app.runningHere) return const SizedBox.shrink();
                  return Text(waits ? tr('Wartet auf deine Freigabe') : tr('Belvin arbeitet daran'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w400, letterSpacing: 0, color: waits ? AppColors.call : c.mint));
                },
              ),
          ] else ...[
          const SizedBox(height: 2),
          Row(children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(child: MonoText('$label · ', size: 11)),
            // Profil dieses Chats – antippen zum Wechseln
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => openProfilePicker(context),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                MonoText(tr(app.profileFor(app.current).name), size: 11),
                Icon(Icons.arrow_drop_down, size: 16, color: c.muted),
              ]),
            ),
            if (route != null) Flexible(child: MonoText(' · $route', size: 11)),
          ]),
          ],
        ],
      ),
    );
  }
}
