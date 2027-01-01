// Belvin ist EINE Figur über allem – auf jeder Seite, Handy wie Mac.
// Angedockt sitzt sie im Eingabefeld (wenn eins zu sehen ist), sonst links unten.
// Antippen = Schnellmenü. Ziehen = verschieben; losgelassen rastet sie am nächsten Rand ein und bleibt dort.
// Zieht man sie zurück aufs Eingabefeld, sitzt sie wieder dort.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/menu_hint.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'theme.dart';

/// Läuft die schwebende Figur? Dann zeichnet der Sitz im Eingabefeld keine eigene (nur den Platz).
final junelsFloating = ValueNotifier<bool>(false);

class FloatingJunels extends StatefulWidget {
  const FloatingJunels({super.key, required this.app, required this.onTap, this.badge, this.size = 52, this.immersive = false});
  final AppController app;
  final VoidCallback onTap;

  /// Kleines Zeichen oben rechts (z. B. „diese Seite hat eigene Menüpunkte“)
  final Widget? badge;

  /// Vollbild-Seite (Gespräch, Anruf, Mitschrift): ohne Eingabefeld rechts statt links unten
  final bool immersive;
  final double size;

  @override
  State<FloatingJunels> createState() => _FloatingJunelsState();
}

class _FloatingJunelsState extends State<FloatingJunels> with SingleTickerProviderStateMixin {
  Offset? _drag; // Position während des Ziehens (oben links, in Pixeln)
  bool _settling = false;
  Rect? _seat; // Sitz im Eingabefeld (in eigenen Koordinaten), wenn sichtbar
  late final Ticker _ticker;

  bool get _docked => JunelsSeat.docked(widget.app.settings);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => junelsFloating.value = true);
    // dem Sitz folgen (Tastatur hebt das Feld, Seiten wechseln)
    _ticker = createTicker((_) {
      final r = _measureSeat();
      if (r != _seat && mounted) setState(() => _seat = r);
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) => junelsFloating.value = false);
    super.dispose();
  }

  Rect? _measureSeat() {
    // Unterseite: das Eingabefeld ist verdeckt – außer die Bereichsseite mit ihrem eigenen Feld liegt oben
    final pages = ShellControls.pages.value;
    final onPage = pages == JunelsSeat.pageDepth && JunelsSeat.page?.currentContext != null;
    if (pages > 1 && !onPage) return null;
    final seat = (onPage ? JunelsSeat.page! : JunelsSeat.bar).currentContext?.findRenderObject();
    final me = context.findRenderObject();
    if (seat is! RenderBox || !seat.attached || !seat.hasSize || me is! RenderBox || !me.hasSize) return null;
    final o = seat.localToGlobal(Offset.zero, ancestor: me);
    final r = o & seat.size;
    if (r.width < 8 || r.top < 0 || r.bottom > me.size.height + 4) return null;
    return r;
  }

  /// Vollbild-Seiten: Grundplatz links oben in der Kopfleiste.
  Offset _fullHome(MediaQueryData mq, double s) => Offset(8 + mq.padding.left, mq.padding.top + (kToolbarHeight - s) / 2);
  double _fullTop(MediaQueryData mq) => mq.padding.top + 8;

  /// Auf Vollbild-Seiten verschoben? (x 0/1, y 0…1) – null = Grundplatz in der Kopfleiste.
  (double, double)? get _fullDock {
    final p = widget.app.settings.junelsDockFull.split(',');
    if (p.length != 2) return null;
    final x = double.tryParse(p[0]), y = double.tryParse(p[1]);
    return x == null || y == null ? null : (x, y);
  }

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
    return ValueListenableBuilder<bool>(
      valueListenable: JunelsSeat.away,
      builder: (context, away, _) => LayoutBuilder(builder: (context, box) {
        const m = 16.0;
        final left0 = m + mq.padding.left, right0 = box.maxWidth - s - m - mq.padding.right;
        final top0 = m + mq.padding.top + kToolbarHeight, bottom0 = box.maxHeight - s - m - mq.padding.bottom - mq.viewInsets.bottom;
        final Offset rest;
        final seat = _seat;
        if (_docked && seat != null) {
          rest = seat.topLeft;
        } else if (widget.immersive) {
          // Vollbild-Seite (Gespräch, Anruf, Mitschrift): links oben in der Kopfleiste – dort lassen die Seiten Platz
          // (immersiveLeading). Verschiebst du sie, bleibt sie auf diesen Seiten an deinem Platz.
          final full = _fullDock;
          rest = full == null
              ? _fullHome(mq, s)
              : Offset(left0 + (right0 - left0).clamp(0, double.infinity) * full.$1,
                  _fullTop(mq) + (bottom0 - _fullTop(mq)).clamp(0, double.infinity) * full.$2);
        } else {
          final (dx, dy) = _docked ? (0.0, 1.0) : _dock;
          rest = Offset(left0 + (right0 - left0).clamp(0, double.infinity) * dx, top0 + (bottom0 - top0).clamp(0, double.infinity) * dy);
        }
        final pos = _drag ?? rest;
        void end() {
          final d = _drag;
          if (d == null) return;
          if (widget.immersive) {
            // zurück nach links oben gezogen → wieder in die Kopfleiste
            if ((d - _fullHome(mq, s)).distance < 56) {
              widget.app.setJunelsDockFull('');
            } else {
              final fx = d.dx + s / 2 < box.maxWidth / 2 ? 0.0 : 1.0;
              final t0 = _fullTop(mq);
              final fy = bottom0 > t0 ? ((d.dy - t0) / (bottom0 - t0)).clamp(0.0, 1.0) : 0.0;
              widget.app.setJunelsDockFull('${fx.toStringAsFixed(0)},${fy.toStringAsFixed(3)}');
            }
            setState(() {
              _drag = null;
              _settling = true;
            });
            Future.delayed(const Duration(milliseconds: 260), () {
              if (mounted) setState(() => _settling = false);
            });
            return;
          }
          final st = _seat;
          if (st != null && (d - st.topLeft).distance < 56) {
            widget.app.setJunelsDock(''); // zurück ins Eingabefeld
          } else {
            // am nächsten seitlichen Rand einrasten, Höhe behalten
            final fx = d.dx + s / 2 < box.maxWidth / 2 ? 0.0 : 1.0;
            final fy = bottom0 > top0 ? ((d.dy - top0) / (bottom0 - top0)).clamp(0.0, 1.0) : 1.0;
            widget.app.setJunelsDock('${fx.toStringAsFixed(0)},${fy.toStringAsFixed(3)}');
          }
          setState(() {
            _drag = null;
            _settling = true;
          });
          Future.delayed(const Duration(milliseconds: 260), () {
            if (mounted) setState(() => _settling = false);
          });
        }

        // Unterwegs (läuft zur Karte, hört groß zu): die Bühne zeigt die Figur – hier nichts
        if (away && _drag == null && !widget.immersive) return const SizedBox.shrink();
        final onSeat = _docked && seat != null && _drag == null;
        final size = onSeat ? seat.shortestSide : widget.size;
        return Stack(children: [
          AnimatedPositioned(
            duration: _drag != null || !_settling ? Duration.zero : const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            left: pos.dx,
            top: pos.dy,
            child: GestureDetector(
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
                  // im Eingabefeld ohne eigenen Kreis (wie bisher), frei schwebend mit Kreis und Schatten
                  Material(
                    color: onSeat ? Colors.transparent : scheme.surface,
                    shape: CircleBorder(side: BorderSide(color: onSeat ? Colors.transparent : AppColors.of(context).borderStrong)),
                    elevation: onSeat ? 0 : (_drag != null ? 10 : 4),
                    child: ValueListenableBuilder<HintPhase>(
                      valueListenable: MenuHint.phase,
                      builder: (context, hint, _) => JunelsButton(
                          app: widget.app, size: size, pointing: onSeat && hint != HintPhase.none, tooltip: tr('Schnellmenü – ziehen zum Verschieben'), onTap: widget.onTap),
                    ),
                  ),
                  if (widget.badge != null) Positioned(right: -4, top: -4, child: IgnorePointer(child: widget.badge!)),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

/// Größe der Figur auf Vollbild-Seiten (Kopfleiste) und der Platz, den diese Seiten links dafür frei lassen.
const double kImmersiveFigureSize = 42;
const double kImmersiveFigureSlot = 62;

/// Linker Bereich der Kopfleiste einer Vollbild-Seite: Platz für die Belvin-Figur (Design „Begleiter“),
/// danach optional ein eigener Knopf (z. B. Schließen). Mit `leadingWidth: immersiveLeadingWidth(...)` verwenden.
Widget? immersiveLeading(BuildContext context, {Widget? button}) {
  final st = AppScope.of(context).settings;
  final companion = st.uiStyle == 'begleiter' && st.junelsDockFull.isEmpty;
  if (!companion) return button;
  return Row(mainAxisSize: MainAxisSize.min, children: [const SizedBox(width: kImmersiveFigureSlot), if (button != null) button]);
}

double? immersiveLeadingWidth(BuildContext context, {bool button = false}) {
  final st = AppScope.of(context).settings;
  final companion = st.uiStyle == 'begleiter' && st.junelsDockFull.isEmpty;
  if (!companion) return null;
  return kImmersiveFigureSlot + (button ? 48 : 0);
}
