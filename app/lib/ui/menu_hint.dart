// Der Hinweis aufs Schnellmenü im Eingabefeld: sechs Punkte neben Belvin und ein kurzer Satz statt des Platzhalters.

import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/menu_hint.dart';
import 'junels_figure.dart' show JunelsSeat;
import 'theme.dart';

String menuHintText() => switch (MenuHint.kind) {
      HintKind.waiting => MenuHint.waiting == 1 ? tr('1 Sache wartet auf dich') : '${MenuHint.waiting} ${tr('Sachen warten auf dich')}',
      HintKind.detour => '${MenuHint.detour ?? tr('Alles')} ${tr('geht hier schneller')}',
      HintKind.menu => Platform.isMacOS ? tr('Klick auf mich: dein Menü') : tr('Tipp mich an: dein Menü'),
    };

/// Lage der sechs Punkte (zwei Spalten, drei Zeilen wie im Schnellmenü), Mittelpunkte ab links oben.
Offset menuDot(int i) => Offset(4.0 + (i % 2) * 9, 4.0 + (i ~/ 2) * 9);

class MenuHintLine extends StatefulWidget {
  const MenuHintLine({super.key, required this.phase, this.fontSize = 15.5});
  final HintPhase phase;
  final double fontSize;

  @override
  State<MenuHintLine> createState() => _MenuHintLineState();
}

class _MenuHintLineState extends State<MenuHintLine> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 680));
  Offset _from = const Offset(-28, -8);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final seat = JunelsSeat.bar.currentContext?.findRenderObject();
      final me = context.findRenderObject();
      if (seat is RenderBox && seat.attached && seat.hasSize && me is RenderBox && me.hasSize) {
        // Belvins Punkt schwebt rechts oben über ihm
        _from = me.globalToLocal(seat.localToGlobal(Offset(seat.size.width * 0.68, seat.size.height * 0.16)));
      }
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final on = widget.phase == HintPhase.text;
    return Row(children: [
      AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          size: const Size(17, 26),
          painter: _DotsPainter(_c.value, _from, c.mint, AppColors.call, MenuHint.kind == HintKind.waiting ? MenuHint.waiting : 0),
        ),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: AnimatedSlide(
          offset: on ? Offset.zero : const Offset(-0.04, 0),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(menuHintText(),
                  maxLines: 1, style: TextStyle(fontSize: widget.fontSize, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface)),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.t, this.from, this.color, this.call, this.calls);
  final double t;
  final Offset from;
  final Color color, call;
  final int calls;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 6; i++) {
      final k = Curves.easeOutBack.transform(((t - i * 0.05) / 0.75).clamp(0.0, 1.0));
      canvas.drawCircle(Offset.lerp(from, menuDot(i), k)!, 3.2, Paint()..color = i < calls ? Color.lerp(color, call, t)! : color);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.t != t || old.from != from || old.color != color || old.calls != calls;
}

/// Beim Öffnen aus dem Hinweis fliegen die sechs Punkte von Belvin auf ihre Kacheln.
class MenuDotsFlight extends StatefulWidget {
  const MenuDotsFlight({super.key, required this.start, required this.tiles});
  final GlobalKey start;
  final List<GlobalKey> tiles;

  @override
  State<MenuDotsFlight> createState() => _MenuDotsFlightState();
}

class _MenuDotsFlightState extends State<MenuDotsFlight> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Offset? _center(GlobalKey k) {
    final b = k.currentContext?.findRenderObject(), me = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize || me is! RenderBox || !me.hasSize) return null;
    return me.globalToLocal(b.localToGlobal(b.size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            if (_c.value == 0 || _c.isCompleted) return const SizedBox.expand();
            final from = _center(widget.start);
            final to = [for (final k in widget.tiles) _center(k)];
            return CustomPaint(size: Size.infinite, painter: _FlightPainter(_c.value, from, to, AppColors.of(context).mint));
          },
        ),
      );
}

class _FlightPainter extends CustomPainter {
  _FlightPainter(this.t, this.from, this.to, this.color);
  final double t;
  final Offset? from;
  final List<Offset?> to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final a = from;
    if (a == null) return;
    for (final (i, b) in to.indexed) {
      if (b == null) continue;
      final k = ((t - i * 0.04) / 0.8).clamp(0.0, 1.0);
      final p = Offset.lerp(a + menuDot(i) - const Offset(8, 30), b, Curves.easeInOutCubic.transform(k))!;
      canvas.drawCircle(p, 3.2 + 5 * k, Paint()..color = color.withValues(alpha: math.min(1, (1 - k) * 2.2)));
    }
  }

  @override
  bool shouldRepaint(_FlightPainter old) => old.t != t;
}
