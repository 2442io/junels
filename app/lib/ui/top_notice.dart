import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Eine kurze Meldung („Danke für die Bewertung.“) – steht oben im Kopf und verschwindet von selbst.
class NoticeData {
  NoticeData(this.id, this.content, this.action, {this.card = false});

  /// Der Inhalt ist selbst eine ganze Karte mit eigenen Knöpfen.
  final bool card;
  final int id;
  final Widget content;
  final SnackBarAction? action;
}

class TopNotice {
  static final current = ValueNotifier<NoticeData?>(null);
  static int _count = 0;
  static Timer? _timer;

  /// Wie lange eine Meldung steht: wie verlangt, aber mindestens 2,5 s (mit Knopf 5 s) und höchstens 8 s.
  static Duration stay(Duration wanted, {bool action = false}) {
    final min = action ? 5000 : 2500;
    return Duration(milliseconds: wanted.inMilliseconds.clamp(min, 8000));
  }

  static void show(Widget content, {SnackBarAction? action, Duration duration = const Duration(seconds: 4)}) {
    _timer?.cancel();
    current.value = NoticeData(++_count, content, action);
    _timer = Timer(stay(duration, action: action != null), hide);
  }

  /// Eine fertige Karte zeigen. Sie bleibt länger stehen, weil man sich entscheiden soll.
  static void card(Widget content, {Duration duration = const Duration(seconds: 15)}) {
    _timer?.cancel();
    current.value = NoticeData(++_count, content, null, card: true);
    _timer = Timer(duration, hide);
  }

  /// Stehen lassen, bis jemand antwortet.
  static void hold() {
    _timer?.cancel();
    _timer = null;
  }

  static void hide() {
    _timer?.cancel();
    _timer = null;
    current.value = null;
  }
}

/// Fängt alle Meldungen der App ab (jedes `showSnackBar`) und zeigt sie oben statt unten –
/// dort verdecken sie weder das Eingabefeld noch die Figur.
class TopMessenger extends ScaffoldMessenger {
  const TopMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _TopMessengerState();
}

class _TopMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(SnackBar snackBar, {AnimationStyle? snackBarAnimationStyle}) {
    TopNotice.show(snackBar.content, action: snackBar.action, duration: snackBar.duration);
    // unten bleibt nur ein unsichtbarer Platzhalter ohne Höhe – so stimmt, was Aufrufer zurückbekommen
    return super.showSnackBar(
      const SnackBar(
        content: SizedBox.shrink(),
        duration: Duration(milliseconds: 1),
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.fixed,
      ),
      snackBarAnimationStyle: const AnimationStyle(duration: Duration.zero, reverseDuration: Duration.zero),
    );
  }

  @override
  void hideCurrentSnackBar({SnackBarClosedReason reason = SnackBarClosedReason.hide}) {
    TopNotice.hide();
    super.hideCurrentSnackBar(reason: reason);
  }

  @override
  void removeCurrentSnackBar({SnackBarClosedReason reason = SnackBarClosedReason.remove}) {
    TopNotice.hide();
    super.removeCurrentSnackBar(reason: reason);
  }

  @override
  void clearSnackBars() {
    TopNotice.hide();
    super.clearSnackBars();
  }
}

/// Die Meldung selbst: gleitet oben herein, Tippen oder Wischen nach oben schließt sie.
class TopNoticeLayer extends StatelessWidget {
  const TopNoticeLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final theme = Theme.of(context);
    return Positioned(
      top: mq.padding.top + 6,
      left: 12,
      right: 12,
      child: ValueListenableBuilder<NoticeData?>(
        valueListenable: TopNotice.current,
        builder: (context, n, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(a), child: child),
          ),
          child: n == null
              ? const SizedBox(key: ValueKey('leer'), width: double.infinity)
              : Center(
                  key: ValueKey(n.id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      child: GestureDetector(
                        onTap: n.card ? null : TopNotice.hide,
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) < 0) TopNotice.hide();
                        },
                        child: n.card ? Material(color: Colors.transparent, elevation: 8, shadowColor: Colors.black54, borderRadius: BorderRadius.circular(28), child: n.content) : Material(
                          color: theme.snackBarTheme.backgroundColor ?? const Color(0xFF3A404C),
                          elevation: 8,
                          shadowColor: Colors.black54,
                          borderRadius: BorderRadius.circular(Ui.r),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(16, 10, n.action == null ? 16 : 6, 10),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(
                                child: DefaultTextStyle(
                                  style: const TextStyle(color: Colors.white, fontFamily: Ui.font, fontSize: 14, height: 1.3),
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  child: n.content,
                                ),
                              ),
                              if (n.action != null)
                                TextButton(
                                  onPressed: () {
                                    TopNotice.hide();
                                    n.action!.onPressed();
                                  },
                                  child: Text(n.action!.label, style: TextStyle(fontWeight: FontWeight.w700, color: theme.snackBarTheme.actionTextColor)),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
