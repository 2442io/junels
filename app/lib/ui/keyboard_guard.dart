// Schutz gegen einen „hängenden“ Tastatur-Abstand (Android): Meldet das System nach dem Schließen der Tastatur
// (Zurück-Geste, App-Wechsel) weiter einen unteren Abstand, schrumpft jede Seite auf die obere Hälfte –
// Inhalt wird abgeschnitten, das Eingabefeld schwebt in der Mitte und die untere Leiste verschwindet.
// Darum zählt der Abstand nur, solange ein Eingabefeld (oder eine Webansicht) wirklich den Fokus hat.

import 'package:flutter/material.dart';

import '../state/voice_service.dart' show appLog;

class KeyboardInsetGuard extends StatefulWidget {
  const KeyboardInsetGuard({super.key, required this.child});
  final Widget child;

  @override
  State<KeyboardInsetGuard> createState() => _KeyboardInsetGuardState();
}

/// Hat gerade etwas den Fokus, das eine Tastatur braucht? (Textfeld oder eingebettete Webansicht)
bool keyboardTarget(FocusNode? f) {
  final ctx = f?.context;
  if (ctx == null) return false;
  if (ctx.widget is EditableText) return true;
  var hit = false;
  try {
    ctx.visitAncestorElements((e) {
      final w = e.widget;
      final n = w.runtimeType.toString();
      if (w is EditableText || n.contains('PlatformView') || n.contains('WebView') || n.contains('AndroidView') || n.contains('UiKitView')) {
        hit = true;
        return false;
      }
      return true;
    });
  } catch (_) {}
  return hit;
}

class _KeyboardInsetGuardState extends State<KeyboardInsetGuard> {
  bool _logged = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focus);
    super.dispose();
  }

  void _focus() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.viewInsets.bottom <= 0 || keyboardTarget(FocusManager.instance.primaryFocus)) {
      _logged = false;
      return widget.child;
    }
    if (!_logged) {
      _logged = true;
      appLog('Oberfläche', 'Tastatur-Abstand ${mq.viewInsets.bottom.round()} px ohne Eingabefeld – ignoriert');
    }
    return MediaQuery(data: mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: 0)), child: widget.child);
  }
}
