import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'state/app_controller.dart';
import 'state/app_scope.dart';
import 'state/background_work.dart';
import 'state/voice_service.dart' show appLog;
import 'ui/top_notice.dart';
import 'ui/home_shell.dart';
import 'ui/nav.dart' show ShellControls, ShellObserver;
import 'ui/junels_figure.dart' show JunelsStage;
import 'ui/quick_nav.dart' show QuickFabLayer;
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    appLog('App', '${d.exceptionAsString()}${d.stack == null ? '' : ' @ ${d.stack.toString().split('\n').take(3).join(' | ')}'}', error: true);
    prev?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    appLog('App', '$e @ ${st.toString().split('\n').take(3).join(' | ')}', error: true);
    return false;
  };
  final controller = AppController();
  controller.init();
  runApp(OfflineAgentApp(controller: controller));
}

/// Einstieg der Android-Hintergrund-Engine: führt einen geplanten Prompt ohne Oberfläche aus.
@pragma('vm:entry-point')
Future<void> backgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final id = await BackgroundWork.headlessTask();
    final app = AppController()..headless = true;
    await app.init();
    if (id != null && !await app.runAutomation(id)) {
      final p = app.prompts.where((x) => x.id == id).firstOrNull;
      if (p != null) await app.runPrompt(p, automated: true);
    }
    await app.unloadModel();
  } catch (e) {
    await BackgroundWork.notify('Geplanter Prompt fehlgeschlagen', 'Fehler: $e', kind: 'warnung');
  } finally {
    await BackgroundWork.headlessFinished();
  }
}

class OfflineAgentApp extends StatelessWidget {
  const OfflineAgentApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: ValueListenableBuilder<bool?>(
        valueListenable: controller.darkMode,
        builder: (context, dark, _) => ValueListenableBuilder<String>(
          valueListenable: controller.uiStyle,
          builder: (context, style, _) => ValueListenableBuilder<String>(
            valueListenable: controller.language,
            builder: (context, lang, _) => MaterialApp(
              key: ValueKey('app-$lang'),
              title: 'Junels',
              debugShowCheckedModeBanner: false,
              // „Begleiter“ hat einen festen mittleren Ton – unabhängig von Hell/Dunkel
              theme: style == 'begleiter' ? buildTheme(Brightness.dark, slate: true) : buildTheme(Brightness.light, warm: style == 'junels'),
              darkTheme: style == 'begleiter' ? buildTheme(Brightness.dark, slate: true) : buildTheme(Brightness.dark),
              themeMode: dark == null ? ThemeMode.system : (dark ? ThemeMode.dark : ThemeMode.light),
              navigatorKey: ShellControls.navigatorKey,
              navigatorObservers: [_shellObserver],
              // Schnellmenü als schwebender Knopf rechts unten – mit einer Hand erreichbar (Handy, Unterseiten)
              // Meldungen („Danke für die Bewertung.“) kommen oben im Kopf und verschwinden von selbst
              // Eigenes Overlay: Seitenleiste und Schnellmenü liegen über dem Navigator – ohne Overlay
              // stürzten Textfelder dort beim Markieren/Kontextmenü ab („No Overlay widget found“)
              builder: (context, child) => _RootOverlay(
                child: Stack(fit: StackFit.expand, children: [
                  TopMessenger(child: QuickFabLayer(child: child ?? const SizedBox())),
                  const TopNoticeLayer(),
                ]),
              ),
              home: const JunelsStage(child: HomeShell()),
            ),
          ),
        ),
      ),
    );
  }
}

final _shellObserver = ShellObserver();


/// Overlay um alles, was über dem Navigator liegt; der Inhalt wird bei jeder Änderung neu gebaut.
class _RootOverlay extends StatefulWidget {
  const _RootOverlay({required this.child});
  final Widget child;

  @override
  State<_RootOverlay> createState() => _RootOverlayState();
}

class _RootOverlayState extends State<_RootOverlay> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => widget.child);

  @override
  void didUpdateWidget(covariant _RootOverlay old) {
    super.didUpdateWidget(old);
    _entry.markNeedsBuild(); // Nachfahre: darf im selben Durchgang neu gebaut werden
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}
