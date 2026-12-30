// Hinweis aufs Schnellmenü: Ab und zu teilt sich Belvins Punkt in sechs Punkte (wie die sechs Kacheln), und im leeren
// Eingabefeld steht kurz, was dahinter steckt. Hier steht nur, WANN das passiert – gezeichnet wird es in ui/menu_hint.dart.

import 'package:flutter/foundation.dart';

enum HintPhase { none, dots, text }

/// Anlass des Hinweises.
enum HintKind { menu, waiting, detour }

class MenuHint {
  MenuHint._();

  static final phase = ValueNotifier<HintPhase>(HintPhase.none);
  static HintKind kind = HintKind.menu;

  /// Wie viel gerade wartet (so viele Punkte sind gelb).
  static int waiting = 0;

  /// Bereich, zu dem du über Umwege gegangen bist – nur in dieser Sitzung gemerkt.
  static String? detour;
  static DateTime _opened = DateTime.fromMillisecondsSinceEpoch(0);

  static bool get visible => phase.value != HintPhase.none;
  static void hide() => phase.value = HintPhase.none;

  /// Schnellmenü geöffnet: Der Umweg ist damit erledigt.
  static void opened(DateTime now) {
    _opened = now;
    detour = null;
    hide();
  }

  /// Ein Bereich wurde aus einer Unterseite heraus geöffnet. War es nicht das Schnellmenü, war es ein Umweg.
  static void visited(String title, {required bool nested, required DateTime now}) {
    if (nested && now.difference(_opened) > const Duration(minutes: 1)) detour = title;
  }
}

/// Soll jetzt ein Hinweis kommen? Höchstens einmal pro Woche; der allererste, sobald alles eingerichtet ist.
/// [lastOpen]/[lastShown]: zuletzt benutzt bzw. gezeigt (0 = noch nie).
HintKind? menuHintDue({required DateTime now, required int lastOpen, required int lastShown, required bool detour, required int waiting}) {
  Duration since(int ms) => now.difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (lastShown == 0 && lastOpen == 0) return HintKind.menu;
  if (lastShown != 0 && since(lastShown) < const Duration(days: 7)) return null;
  if (detour) return HintKind.detour;
  if (waiting > 0 && since(lastOpen) >= const Duration(days: 2)) return HintKind.waiting;
  if (since(lastOpen) >= const Duration(days: 7)) return HintKind.menu;
  return null;
}
