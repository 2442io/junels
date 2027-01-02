// Das Team-Rad: in der Mitte die Leitung mit ihrer Punktwolke, auf dem Ring die Mitglieder als Figuren, Skills als
// violettes Puzzleteil. Strahlen und Punkte zeigen, wer gearbeitet hat; läuft ein Auftrag, wandern Punkte zu dem, der
// gerade dran ist. Antippen wählt ein Mitglied.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/agent_face.dart';
import '../l10n.dart';
import '../state/agent_teams.dart';
import 'junels_figure.dart';
import 'kind_mark.dart';
import 'theme.dart';

/// Ein Platz im Rad.
class WheelSeat {
  const WheelSeat({required this.name, this.role = '', this.face, this.skill = false, this.state = ''});

  /// So rufst du ihn („Anna“); bei Skills der Name des Skills
  final String name;
  final String role;
  final AgentFace? face;
  final bool skill;

  /// wie TeamSeat.state; leer = kein Auftrag
  final String state;
}

/// Ein Agent als Figur, ein Skill als Puzzleteil. [state] wie TeamSeat.state.
class AgentFigure extends StatelessWidget {
  const AgentFigure({super.key, this.face, this.skill = false, this.state = '', this.size = 44, this.playful = false, this.needsYou = false});
  final AgentFace? face;
  final bool skill, playful, needsYou;
  final String state;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (skill) return SizedBox(width: size, height: size, child: Center(child: KindMark.skill(size: size * 0.78)));
    final mood = needsYou
        ? JunelsMood.ask
        : switch (state) { 'arbeitet' => JunelsMood.working, 'fehler' => JunelsMood.warn, _ => JunelsMood.idle };
    return Opacity(
      opacity: state == 'frei' ? 0.45 : 1,
      child: Semantics(image: true, label: face?.name ?? 'Belvin', child: JunelsFigure(mood: mood, size: size, face: face, playful: playful, calm: true)),
    );
  }
}

Color wheelColor(WheelSeat s, AppColors c) => s.skill ? const Color(0xFFDCCFFB) : (s.face == null ? c.mint : Color(s.face!.color));

class TeamWheel extends StatelessWidget {
  const TeamWheel({super.key, required this.seats, this.lead, this.leadName = 'Belvin', this.phase, this.paused = false, this.selected, this.onSelect});
  final List<WheelSeat> seats;

  /// Figur der Leitung; null = Belvin
  final AgentFace? lead;
  final String leadName;

  /// Stand des Auftrags; null = es läuft keiner
  final TeamPhase? phase;
  final bool paused;
  final int? selected;
  final ValueChanged<int>? onSelect;

  /// Halbmesser des Rings als Anteil der Breite
  static const ring = 0.315;

  /// Platz i von n (oben beginnend, im Uhrzeigersinn) als Anteil der Fläche.
  static Offset node(int i, int n) {
    final a = -math.pi / 2 + 2 * math.pi * i / math.max(n, 1);
    return Offset(0.5 + ring * math.cos(a), 0.5 + ring * math.sin(a));
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, box) {
          final c = AppColors.of(context);
          final d = box.maxWidth, n = seats.length;
          final labels = d >= 430; // darunter steht der Name auf der Karte unter dem Rad
          final fig = d * (labels ? 0.125 : 0.135), field = d * (labels ? 0.2 : 0.19);
          final live = phase != null && phase != TeamPhase.done;
          final leadBusy = const {TeamPhase.look, TeamPhase.plan, TeamPhase.merge, TeamPhase.revise, TeamPhase.review}.contains(phase);
          return Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: _Beat(
                  animate: live && !paused,
                  build: (pulse) => _RaysPainter(
                    seats: seats,
                    colors: [for (final s in seats) wheelColor(s, c)],
                    leadBusy: leadBusy,
                    line: c.borderStrong,
                    ray: c.faint,
                    fig: fig,
                    pulse: pulse,
                  ),
                ),
              ),
            ),
            Positioned(
              left: d / 2 - fig * 0.6,
              top: d / 2 - fig * 0.6,
              child: Semantics(
                label: '$leadName, ${tr('Leitung')}',
                child: ExcludeSemantics(child: JunelsFigure(mood: live && leadBusy && !paused ? JunelsMood.working : JunelsMood.idle, size: fig * 1.2, face: lead, calm: true)),
              ),
            ),
            for (var i = 0; i < n; i++)
              Positioned(
                left: node(i, n).dx * d - field / 2,
                top: node(i, n).dy * d - field / 2,
                width: field,
                height: field,
                child: _Node(seat: seats[i], size: fig, label: labels, on: i == selected, onTap: onSelect == null ? null : () => onSelect!(i)),
              ),
          ]);
        }),
      );
}

class _Node extends StatelessWidget {
  const _Node({required this.seat, required this.size, required this.label, required this.on, this.onTap});
  final WheelSeat seat;
  final double size;
  final bool label, on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (stand, _) = teamSeatLabel(seat.state, c);
    return Semantics(
      button: onTap != null,
      selected: on,
      label: [seat.name, if (seat.role.isNotEmpty) seat.role, if (stand.isNotEmpty) stand].join(', '),
      excludeSemantics: true,
      child: Material(
        color: on ? c.raised : Colors.transparent,
        shape: CircleBorder(side: BorderSide(color: on ? Colors.white : Colors.transparent, width: 3)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AgentFigure(face: seat.face, skill: seat.skill, state: seat.state, size: label ? size * 0.9 : size),
            if (label)
              // lange Skill-Namen kurz: „Delphi-Methode“ → „Delphi“
              Text(seat.skill && seat.name.length > 11 ? seat.name.split(RegExp(r'[-\s]')).first : seat.name, maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

/// Stand eines Mitglieds: Beschriftung und Farbe
(String, Color) teamSeatLabel(String state, AppColors c) => switch (state) {
      'arbeitet' => (tr('arbeitet'), c.amber),
      'fertig' => (tr('fertig'), c.mint),
      'fehler' => (tr('kein Beitrag'), c.red),
      'frei' => (tr('diesmal frei'), c.faint),
      'wartet' => (tr('wartet'), c.muted),
      _ => ('', c.muted),
    };

/// Trägt die Bewegung des Rads: läuft nur, solange gearbeitet wird; in Tests und bei „Bewegung reduzieren“ steht es.
class _Beat extends StatefulWidget {
  const _Beat({required this.animate, required this.build});
  final bool animate;
  final CustomPainter Function(double pulse) build;

  @override
  State<_Beat> createState() => _BeatState();
}

class _BeatState extends State<_Beat> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool get _still => WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _sync() {
    final on = widget.animate && !_still && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (on && !_c.isAnimating) {
      _c.repeat();
    } else if (!on && _c.isAnimating) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Beat old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (context, _) => CustomPaint(painter: widget.build(_c.isAnimating ? _c.value : 0)));
}

/// Ring, Speichen, Strahlen und Punktwolke. Nichts davon läuft durch Figuren oder Namen: Die Speichen enden vor beiden.
class _RaysPainter extends CustomPainter {
  _RaysPainter({required this.seats, required this.colors, required this.leadBusy, required this.line, required this.ray, required this.fig, required this.pulse});
  final List<WheelSeat> seats;
  final List<Color> colors;
  final bool leadBusy;
  final Color line, ray;
  final double fig, pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width, n = seats.length, mid = Offset(d / 2, d / 2);
    final r = d * TeamWheel.ring;
    // Ring, an den Plätzen unterbrochen
    final arc = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final gap = fig * 0.85 / r;
    if (n == 0) canvas.drawCircle(mid, r, arc);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final sweep = 2 * math.pi / n - 2 * gap;
      if (sweep > 0) canvas.drawArc(Rect.fromCircle(center: mid, radius: r), a + gap, sweep, false, arc);
    }
    // Punktwolke der Leitung (fest ausgewürfelt, damit sie immer gleich aussieht)
    final rnd = math.Random(7);
    final turn = leadBusy ? pulse * 2 * math.pi : 0.0;
    final dot = Paint()..color = ray.withValues(alpha: leadBusy ? 1 : 0.75);
    for (var i = 0; i < 52; i++) {
      final a = rnd.nextDouble() * 2 * math.pi + turn, q = fig * (0.74 + 0.26 * rnd.nextDouble());
      canvas.drawCircle(mid + Offset(math.cos(a), math.sin(a)) * q, 1 + 0.7 * rnd.nextDouble(), dot);
    }
    if (leadBusy && pulse > 0) {
      canvas.drawCircle(
          mid,
          fig * (1 + 0.9 * pulse),
          Paint()
            ..color = ray.withValues(alpha: 0.6 * (1 - pulse))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final dir = Offset(math.cos(a), math.sin(a)), st = seats[i].state;
      final on = st == 'arbeitet' || st == 'fertig' || st == '';
      final col = on ? colors[i] : line;
      final from = mid + dir * fig * 1.08, to = mid + dir * (r - fig * 0.86);
      canvas.drawLine(from, to, Paint()
        ..color = col
        ..strokeWidth = on ? 2.4 : 1.4
        ..strokeCap = StrokeCap.round);
      // Strahlen nach außen: zusammen ein Kranz, in der Farbe des Mitglieds
      final r2 = math.Random(31 + i), step = (2 * math.pi / math.max(n, 5)) / 7;
      for (var k = -3; k <= 3; k++) {
        final b = a + k * step;
        final e = Offset(math.cos(b), math.sin(b));
        final start = r + fig * 0.86, end = start + fig * (0.2 + 0.28 * r2.nextDouble());
        canvas.drawLine(mid + e * start, mid + e * end, Paint()
          ..color = on ? ray : line
          ..strokeWidth = 1.2);
        canvas.drawCircle(mid + e * end, on ? 2.8 : 2, Paint()..color = on ? (k.isEven ? Colors.white : col) : line);
      }
      if (st == 'arbeitet' && pulse > 0) {
        for (final shift in const [0.0, 0.5]) {
          final k = (pulse + shift) % 1.0;
          canvas.drawCircle(Offset.lerp(from, to, k)!, 3.4, Paint()..color = Colors.white.withValues(alpha: math.sin(k * math.pi)));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter old) => true;
}
