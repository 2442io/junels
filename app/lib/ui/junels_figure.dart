// Junels als Figur: ein weiches Kissen mit Gesicht, kleinem Haken links unten und einem schwebenden Punkt.
// Grundfarbe Grün; die Farbe wechselt mit dem Anlass: Violett = Information, Gelb = Rückfrage, Rot = Warnung.
// Jede Bewegung zeigt einen echten Zustand – die Figur ist keine Verzierung.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:flutter/scheduler.dart';

import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/voice_service.dart' show VoicePhase;
import 'theme.dart';

/// Was Junels gerade tut bzw. von dir braucht.
enum JunelsMood { idle, listening, working, info, ask, warn, done }

/// Zustand der Figur aus dem Stand aller Sachen: Warnung vor Rückfrage vor Arbeit vor Information.
JunelsMood moodFromHints(Iterable<ChatHint> hints, {bool news = false}) {
  var ask = false, work = false, fresh = false;
  for (final h in hints) {
    if (h == ChatHint.error) return JunelsMood.warn;
    if (h == ChatHint.action || h == ChatHint.question) ask = true;
    if (h == ChatHint.running || h == ChatHint.queued) work = true;
    if (h == ChatHint.answer) fresh = true;
  }
  if (ask) return JunelsMood.ask;
  if (work) return JunelsMood.working;
  if (fresh || news) return JunelsMood.info;
  return JunelsMood.idle;
}

/// Zustand der Figur für die ganze App.
JunelsMood moodOf(AppController app) => moodFromHints(
      [
        for (final c in app.conversations)
          if (!AppController.isRoutineChat(c)) app.hintFor(c),
        // Mitteilungen, die auf dich warten (Freigaben, Erinnerungen), zählen wie eine Rückfrage – so wie auf dem Startbild
        if (app.todoCount > 0) ChatHint.action,
      ],
      news: app.feedUnread > 0,
    );

class JunelsFigure extends StatefulWidget {
  const JunelsFigure({super.key, required this.mood, this.size = 44});
  final JunelsMood mood;
  final double size;

  /// Farbe zum Zustand.
  static Color colorOf(JunelsMood m, AppColors c) => switch (m) {
        JunelsMood.info => c.violet,
        JunelsMood.ask => c.amber,
        JunelsMood.warn => c.red,
        _ => c.mint,
      };

  @override
  State<JunelsFigure> createState() => _JunelsFigureState();
}

class _JunelsFigureState extends State<JunelsFigure> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  /// In Tests und bei „Bewegung reduzieren“ steht die Figur still.
  void _sync() {
    final still = WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (still) {
      _t.value = 0.1;
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce && _t.isAnimating) _t.stop();
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: JunelsFigure.colorOf(widget.mood, c)),
      duration: const Duration(milliseconds: 400),
      builder: (context, color, _) => AnimatedBuilder(
        animation: _t,
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _FigurePainter(mood: widget.mood, color: color ?? c.mint, t: _t.value * 12, eye: const Color(0xFF16261F)),
        ),
      ),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter({required this.mood, required this.color, required this.t, required this.eye});
  final JunelsMood mood;
  final Color color, eye;

  /// Sekunden (läuft 0…12 im Kreis).
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 60; // gezeichnet auf 60 × 60
    canvas.scale(s);
    final fill = Paint()..color = color;
    double wave(double period, [double phase = 0]) => math.sin((t / period + phase) * 2 * math.pi);

    // Körperbewegung je Zustand (um den Fußpunkt)
    var dx = 0.0, dy = 0.0, rot = 0.0, sx = 1.0, sy = 1.0;
    switch (mood) {
      case JunelsMood.idle || JunelsMood.done:
        final b = wave(3.4);
        sx = 1 + 0.035 * b;
        sy = 1 - 0.035 * b;
      case JunelsMood.listening:
        break;
      case JunelsMood.working:
        final w = wave(0.9);
        dx = 2.5 * w;
        dy = -2 * (1 + w);
        rot = 0.07 * w;
      case JunelsMood.info:
        rot = 0.06 * (1 + wave(2.6));
      case JunelsMood.ask:
        final n = (1 + wave(1.2)) / 2;
        rot = -0.12 * n;
        dy = -3 * n;
      case JunelsMood.warn:
        dx = 2.2 * wave(0.5);
    }

    canvas.save();
    canvas.translate(30 + dx, 55 + dy);
    canvas.rotate(rot);
    canvas.scale(sx, sy);
    canvas.translate(-30, -55);
    // Haken links unten
    canvas.drawPath(
      Path()
        ..moveTo(9, 51)
        ..quadraticBezierTo(4, 50, 5, 44),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    // Kissen
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(9, 19, 42, 36), const Radius.circular(15)), fill);
    // Augen
    final e = Paint()..color = eye;
    var ex = 0.0, ey = 0.0, ry = 5.0;
    final blink = (t % 4.2) > 4.05; // kurzes Blinzeln
    switch (mood) {
      case JunelsMood.listening:
        ry = 1.3;
      case JunelsMood.working:
        ex = 3;
        ey = 1;
      case JunelsMood.info:
        ex = 2;
        ey = -2;
      case JunelsMood.done:
        ry = 2.4;
      default:
        break;
    }
    if (blink && mood != JunelsMood.listening && mood != JunelsMood.warn) ry = 0.8;
    if (mood == JunelsMood.warn) {
      for (final x in [22.5, 37.5]) {
        canvas.drawCircle(Offset(x, 36), 5, e);
        canvas.drawCircle(Offset(x + 1.5, 34.5), 1.6, Paint()..color = Colors.white);
      }
    } else {
      for (final x in [22.5, 37.5]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x + ex, 36 + ey), width: 6.4, height: ry * 2), e);
      }
    }
    canvas.restore();

    // Der schwebende Punkt spielt mit
    var px = 42.0, py = 8.0, pr = 4.5;
    switch (mood) {
      case JunelsMood.idle || JunelsMood.done:
        py -= 1.5 * (1 + wave(3.4));
      case JunelsMood.listening:
        final k = (t % 1.4) / 1.4;
        canvas.drawCircle(
          Offset(px, py),
          5 + 11 * k,
          Paint()
            ..color = color.withValues(alpha: 0.8 * (1 - k))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      case JunelsMood.working:
        final w = wave(0.9);
        px += 3.5 * w;
        py -= 2.5 * w;
      case JunelsMood.info || JunelsMood.ask:
        final n = (1 + wave(1.2)) / 2;
        py -= 6 * n;
        pr += 1.1 * n;
      case JunelsMood.warn:
        px += 2 * wave(0.25);
    }
    canvas.drawCircle(Offset(px, py), pr, fill);
  }

  @override
  bool shouldRepaint(_FigurePainter old) => old.t != t || old.mood != mood || old.color != color;
}

/// Die Plätze der Figur: ihr Sitz in der Eingabe und – solange sie arbeitet – die Karte der Sache.
class JunelsSeat {
  static final bar = GlobalKey(debugLabel: 'junels-sitz');
  static final card = GlobalKey(debugLabel: 'junels-karte');

  /// Läuft gerade eine Bühne, zeichnet sie die Figur; die Sitze halten nur den Platz frei.
  static int stages = 0;
}

/// Zustand samt Zuhören: Nimmt das Mikrofon auf, hört Junels zu – das geht vor.
JunelsMood liveMood(AppController app) => switch (app.voice.phase.value) {
      VoicePhase.recording => JunelsMood.listening,
      VoicePhase.transcribing => JunelsMood.working,
      VoicePhase.idle => moodOf(app),
    };

/// Bühne über der Startseite: Junels ist EINE Figur. Sie sitzt links unten im Feld; arbeitet sie an einer Sache,
/// die auf dem Startbild zu sehen ist, läuft sie zu deren Karte und kommt danach zurück.
class JunelsStage extends StatefulWidget {
  const JunelsStage({super.key, required this.child});
  final Widget child;

  @override
  State<JunelsStage> createState() => _JunelsStageState();
}

class _JunelsStageState extends State<JunelsStage> with SingleTickerProviderStateMixin {
  final _pos = ValueNotifier<Rect?>(null);
  Ticker? _ticker;
  late final bool _still = WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    JunelsSeat.stages++;
    if (!_still) _ticker = createTicker((_) => _follow())..start();
  }

  @override
  void dispose() {
    JunelsSeat.stages--;
    _ticker?.dispose();
    _pos.dispose();
    super.dispose();
  }

  Rect? _rectOf(GlobalKey key, RenderBox stage) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
  }

  /// Wohin die Figur gehört: zur Karte, wenn sie arbeitet und die Karte sichtbar ist – sonst auf ihren Sitz.
  Rect? _target() {
    final stage = context.findRenderObject();
    if (stage is! RenderBox || !stage.hasSize) return null;
    final app = AppScope.read(context);
    final bar = _rectOf(JunelsSeat.bar, stage);
    final mood = liveMood(app);
    if (mood == JunelsMood.working) {
      final card = _rectOf(JunelsSeat.card, stage);
      final floor = bar?.top ?? stage.size.height;
      if (card != null && card.top > 40 && card.bottom < floor - 4) return card;
    }
    if (bar == null) return null;
    // Beim Zuhören kommt Junels ein Stück nach vorn
    return mood == JunelsMood.listening ? Rect.fromCenter(center: bar.center.translate(4, -14), width: bar.width * 1.35, height: bar.height * 1.35) : bar;
  }

  void _follow({bool snap = false}) {
    if (!mounted) return;
    final to = _target();
    final at = _pos.value;
    if (to == null || at == null || snap) {
      _pos.value = to;
      return;
    }
    // weich nachziehen: folgt auch beim Scrollen und wenn die Tastatur das Feld hebt
    final next = Rect.lerp(at, to, 0.16)!;
    _pos.value = (next.center - to.center).distance < 0.3 ? to : next;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.settings.uiStyle != 'begleiter') return widget.child;
    if (_still) WidgetsBinding.instance.addPostFrameCallback((_) => _follow(snap: true));
    return Stack(children: [
      widget.child,
      ValueListenableBuilder<Rect?>(
        valueListenable: _pos,
        builder: (context, r, _) => r == null
            ? const SizedBox.shrink()
            : Positioned(
                left: r.left,
                top: r.top,
                width: r.width,
                height: r.height,
                child: IgnorePointer(
                  child: ValueListenableBuilder<VoicePhase>(
                    valueListenable: app.voice.phase,
                    builder: (context, _, __) => Center(child: JunelsFigure(mood: liveMood(app), size: math.min(r.width, r.height) * 0.92)),
                  ),
                ),
              ),
      ),
    ]);
  }
}

/// Die Figur als Knopf – immer links in der Eingabe; Antippen öffnet das Schnellmenü.
class JunelsButton extends StatelessWidget {
  const JunelsButton({super.key, required this.app, required this.onTap, this.size = 48, this.tooltip, this.seat = false});
  final AppController app;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  /// Der Sitz der Figur auf der Startseite: Dort zeichnet die Bühne sie (damit sie loslaufen kann).
  final bool seat;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip ?? 'Junels',
        child: InkResponse(
          onTap: onTap,
          radius: size * 0.6,
          child: SizedBox(
            key: seat ? JunelsSeat.bar : null,
            width: size,
            height: size,
            child: seat && JunelsSeat.stages > 0 ? null : Center(child: JunelsFigure(mood: moodOf(app), size: size * 0.92)),
          ),
        ),
      );
}
