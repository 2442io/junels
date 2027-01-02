// Kopf und Haare der Agents. Gezeichnet im Feld 60 × 60 der Figur (junels_figure.dart); der Körper ist Belvins Kissen,
// je Frisur etwas breiter, schmaler oder runder.

import 'package:flutter/painting.dart';

import '../data/agent_face.dart';

/// Kleiner Leser für Pfade in SVG-Schreibweise (nur M, L, C, S, Q, Z mit absoluten Werten).
Path svgPath(String d) {
  final p = Path();
  var at = Offset.zero, ctrl = Offset.zero;
  var curve = false;
  for (final m in RegExp(r'([MLCSQZ])([^MLCSQZ]*)').allMatches(d)) {
    final n = [for (final x in RegExp(r'-?\d*\.?\d+').allMatches(m.group(2)!)) double.parse(x.group(0)!)];
    final cmd = m.group(1)!;
    Offset o(int i) => Offset(n[i], n[i + 1]);
    final step = switch (cmd) { 'C' => 6, 'S' || 'Q' => 4, _ => 2 };
    if (cmd == 'Z') {
      p.close();
      curve = false;
      continue;
    }
    for (var i = 0; i + step <= n.length; i += step) {
      switch (cmd) {
        case 'M':
          at = o(i);
          i == 0 ? p.moveTo(at.dx, at.dy) : p.lineTo(at.dx, at.dy);
        case 'L':
          at = o(i);
          p.lineTo(at.dx, at.dy);
        case 'Q':
          final c = o(i);
          at = o(i + 2);
          p.quadraticBezierTo(c.dx, c.dy, at.dx, at.dy);
        default:
          // „S“ setzt die vorige Kurve glatt fort: erster Griff gespiegelt
          final a = cmd == 'C' ? o(i) : (curve ? at * 2 - ctrl : at);
          ctrl = o(cmd == 'C' ? i + 2 : i);
          at = o(cmd == 'C' ? i + 4 : i + 2);
          p.cubicTo(a.dx, a.dy, ctrl.dx, ctrl.dy, at.dx, at.dy);
      }
      curve = cmd == 'C' || cmd == 'S';
    }
  }
  return p;
}

RRect _box(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

class AgentHead {
  AgentHead._(this.face, this.body, this.eyeY);
  final AgentFace face;
  final RRect body;
  final double eyeY;

  static final _made = <AgentFace, AgentHead>{};
  static AgentHead of(AgentFace f) => _made.putIfAbsent(f, () {
        final (body, eye) = switch (f.hair) {
          AgentHair.bob => (_box(9, 18, 42, 37, 18.5), 39.0),
          AgentHair.quiff => (_box(10, 17, 40, 38, 13), 39.0),
          AgentHair.long => (_box(11, 20, 38, 35, 15), 40.0),
          AgentHair.curls => (_box(10, 19, 40, 36, 16), 38.0),
          AgentHair.bun || AgentHair.tail => (_box(10, 18, 40, 37, 16), 39.0),
          AgentHair.short => (_box(10, 17, 40, 38, 14), 37.0),
          AgentHair.beard => (_box(9, 18, 42, 37, 15), 33.0),
          AgentHair.sage => (_box(7, 20, 46, 35, 13), 35.0),
        };
        return AgentHead._(f, body, eye);
      });

  static final _paths = <String, Path>{};
  void _fill(Canvas c, String d) => c.drawPath(_paths.putIfAbsent(d, () => svgPath(d)), Paint()..color = Color(face.hairColor));
  void _dot(Canvas c, double x, double y, double r) => c.drawCircle(Offset(x, y), r, Paint()..color = Color(face.hairColor));

  /// Hinter dem Körper
  void behind(Canvas c) {
    switch (face.hair) {
      case AgentHair.long:
        _fill(c, 'M5 54C3 30 10 13 30 13S57 30 55 54C55 57 49 57 48 54L12 54C11 57 5 57 5 54Z');
      case AgentHair.bun:
        _dot(c, 27, 11, 7.5);
      case AgentHair.tail:
        _fill(c, 'M42 19C54 13 61 24 57 36C55.500 42 51 43 50 38C50 32 47 27 42 25Z');
      default:
        break;
    }
  }

  /// Auf dem Körper, unter den Augen
  void front(Canvas c) {
    switch (face.hair) {
      case AgentHair.bob:
        _fill(c, 'M6.5 41C4 24 14 14 30 14S56 24 53.5 41C53 45 47.5 45 47.5 40C47.5 32 44 27.5 38 25C32 29 20 30 14 29C12.8 32 12.5 36 12.5 40C12.5 45 7 45 6.5 41Z');
      case AgentHair.quiff:
        _fill(c, 'M11 27C10 18 15 13 22 13C27 6 42 5 47 13C50 18 50 23 49 27C45 22 39 21 33 22C25 23 17 22 11 27Z');
        final brow = Paint()
          ..color = Color(face.hairColor)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        c.drawLine(const Offset(19, 30.5), const Offset(25.5, 30.5), brow);
        c.drawLine(const Offset(34.5, 30.5), const Offset(41, 30.5), brow);
      case AgentHair.long:
        _fill(c, 'M10 33C11 21 20 16 30 16S49 21 50 33C43 32 34 27 30 20C26 27 17 32 10 33Z');
      case AgentHair.curls:
        for (final (x, y, r) in const [(9.0, 31.0, 5.5), (12.0, 22.0, 7.0), (20.0, 16.0, 7.5), (30.0, 14.0, 8.0), (40.0, 16.0, 7.5), (48.0, 22.0, 7.0), (51.0, 31.0, 5.5)]) {
          _dot(c, x, y, r);
        }
      case AgentHair.bun || AgentHair.tail:
        _fill(c, 'M9 35C7 21 17 15.5 30 15.5S53 21 51 35C48 29 45 25 40 24C32 30 18 27 9 35Z');
      case AgentHair.short:
        _fill(c, 'M9.500 29C8 16 17 11 30 11S52 16 50.500 29C47.500 24.500 43 22.500 36 22.500C30 22.500 25 20.500 21 17C19 23 14 25.500 9.500 29Z');
      case AgentHair.beard:
        _fill(c, 'M9 26C8 15 17 11 30 11S52 15 51 26C48 21 45 20 41 21C34 22.5 24 17 17 20C13 21 11 23 9 26Z');
        _fill(c, 'M9 41C9.5 51 17 55.5 30 55.5S50.5 51 51 41C49 47 43 49.5 38 47.5C33 45.5 27 45.5 22 47.5C17 49.5 11 47 9 41Z');
      case AgentHair.sage:
        _fill(c, 'M7 33C5 23 10 20 15 20L15 24C12 26 10.5 29 10 34ZM53 33C55 23 50 20 45 20L45 24C48 26 49.5 29 50 34Z');
        _fill(c, 'M20 48C23 43.5 28 43.5 30 46C32 43.5 37 43.5 40 48C36 50 32 49.5 30 48C28 49.5 24 50 20 48Z');
    }
  }

  /// Über den Augen
  void over(Canvas c, Color ink) {
    if (!face.glasses) return;
    final rim = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final x in const [22.5, 37.5]) {
      c.drawCircle(Offset(x, eyeY), 7, rim);
    }
    c.drawLine(Offset(29.5, eyeY - 1), Offset(30.5, eyeY - 1), rim);
  }
}
