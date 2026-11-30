// QR-Code als Bild (schwarz auf weiß, mit Ruhezone) – z. B. Telefonnummer zum Abscannen mit dem Handy.

import 'package:agent_engine/agent_engine.dart' show QrCode;
import 'package:flutter/material.dart';

class QrView extends StatelessWidget {
  const QrView(this.data, {super.key, this.size = 220});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final QrCode q;
    try {
      q = QrCode.encode(data);
    } catch (_) {
      return const SizedBox.shrink();
    }
    return Container(
      width: size,
      height: size,
      color: Colors.white,
      child: CustomPaint(painter: _QrPainter(q)),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.q);
  final QrCode q;

  @override
  void paint(Canvas canvas, Size s) {
    const quiet = 4;
    final cell = s.width / (q.size + quiet * 2);
    final p = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < q.size; y++) {
      for (var x = 0; x < q.size; x++) {
        if (q.dark(x, y)) {
          canvas.drawRect(Rect.fromLTWH((x + quiet) * cell, (y + quiet) * cell, cell + 0.5, cell + 0.5), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.q != q;
}
