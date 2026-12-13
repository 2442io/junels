// Junels schwebt dort, wo es keine Eingabe gibt (Ergebnisse, Unterseiten): antippen = Schnellmenü,
// gedrückt halten oder ziehen = verschieben. Beim Loslassen rastet die Figur am nächsten Rand ein;
// der Platz gilt überall und bleibt gespeichert.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import 'junels_figure.dart';
import 'theme.dart';

class FloatingJunels extends StatefulWidget {
  const FloatingJunels({super.key, required this.app, required this.onTap, this.badge, this.size = 56});
  final AppController app;
  final VoidCallback onTap;

  /// Kleines Zeichen oben rechts (z. B. „diese Seite hat eigene Menüpunkte“)
  final Widget? badge;
  final double size;

  @override
  State<FloatingJunels> createState() => _FloatingJunelsState();
}

class _FloatingJunelsState extends State<FloatingJunels> {
  Offset? _drag; // Position während des Ziehens (oben links, in Pixeln)
  bool _settling = false;

  /// gespeicherter Platz: x 0 = links, 1 = rechts; y 0 = oben, 1 = unten (bezogen auf den freien Bereich)
  (double, double) get _dock {
    final p = widget.app.settings.junelsDock.split(',');
    final x = p.length == 2 ? double.tryParse(p[0]) : null;
    final y = p.length == 2 ? double.tryParse(p[1]) : null;
    return (x ?? 0, y ?? 1);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    final s = widget.size + 4; // mit Rand
    return LayoutBuilder(builder: (context, box) {
      const m = 16.0;
      final left0 = m + mq.padding.left, right0 = box.maxWidth - s - m - mq.padding.right;
      final top0 = m + mq.padding.top + kToolbarHeight, bottom0 = box.maxHeight - s - m - mq.padding.bottom;
      final (dx, dy) = _dock;
      final rest = Offset(left0 + (right0 - left0).clamp(0, double.infinity) * dx, top0 + (bottom0 - top0).clamp(0, double.infinity) * dy);
      final pos = _drag ?? rest;
      void end() {
        final d = _drag;
        if (d == null) return;
        // am nächsten seitlichen Rand einrasten, Höhe behalten
        final fx = d.dx + s / 2 < box.maxWidth / 2 ? 0.0 : 1.0;
        final fy = bottom0 > top0 ? ((d.dy - top0) / (bottom0 - top0)).clamp(0.0, 1.0) : 1.0;
        widget.app.setJunelsDock('${fx.toStringAsFixed(0)},${fy.toStringAsFixed(3)}');
        setState(() {
          _drag = null;
          _settling = true;
        });
        Future.delayed(const Duration(milliseconds: 260), () {
          if (mounted) setState(() => _settling = false);
        });
      }

      return Stack(children: [
        AnimatedPositioned(
          duration: _drag != null || !_settling ? Duration.zero : const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          left: pos.dx,
          top: pos.dy,
          child: GestureDetector(
            // Ziehen sofort, Halten zeigt es an – beides verschiebt
            onPanStart: (_) => setState(() => _drag = pos),
            onPanUpdate: (e) => setState(() {
              final p = (_drag ?? pos) + e.delta;
              _drag = Offset(p.dx.clamp(m, box.maxWidth - s - m), p.dy.clamp(m + mq.padding.top, box.maxHeight - s - m));
            }),
            onPanEnd: (_) => end(),
            onPanCancel: end,
            child: AnimatedScale(
              scale: _drag != null ? 1.12 : 1,
              duration: const Duration(milliseconds: 140),
              child: Stack(clipBehavior: Clip.none, children: [
                Material(
                  color: scheme.surface,
                  shape: CircleBorder(side: BorderSide(color: AppColors.of(context).borderStrong)),
                  elevation: _drag != null ? 10 : 4,
                  child: JunelsButton(app: widget.app, size: widget.size, tooltip: tr('Schnellmenü – ziehen zum Verschieben'), onTap: widget.onTap),
                ),
                if (widget.badge != null) Positioned(right: -4, top: -4, child: IgnorePointer(child: widget.badge!)),
              ]),
            ),
          ),
        ),
      ]);
    });
  }
}
