// Bild-Fassungen: Wird ein erzeugtes Bild im Chat weiterbearbeitet („mach den Himmel dunkler“), entsteht eine
// neue Fassung derselben Reihe. Die Reihe steht unter der Antwort; eine Fassung lässt sich als Ausgangspunkt
// für die nächste Änderung wählen („diese nehmen“). In Dokumente erscheint die Reihe als ein Eintrag.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart' show RasterImage;
import 'package:flutter/foundation.dart';

class ImageVersions extends ChangeNotifier {
  File? file;

  /// Reihe: erstes Bild → alle Fassungen (inkl. erstes), älteste zuerst
  final Map<String, List<String>> series = {};

  /// gewählte Fassung je Reihe (Ausgangspunkt der nächsten Änderung)
  final Map<String, String> picked = {};

  Future<void> load() async {
    final f = file;
    if (f == null || !f.existsSync()) return;
    try {
      final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
      series
        ..clear()
        ..addAll({for (final e in ((j['series'] as Map?) ?? const {}).entries) '${e.key}': [for (final p in (e.value as List)) '$p']});
      picked
        ..clear()
        ..addAll({for (final e in ((j['picked'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'});
    } catch (_) {}
  }

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    await f.writeAsString(jsonEncode({'series': series, 'picked': picked}));
  }

  String? rootOf(String path) {
    if (series.containsKey(path)) return path;
    for (final e in series.entries) {
      if (e.value.contains(path)) return e.key;
    }
    return null;
  }

  /// alle Fassungen der Reihe dieses Bildes (nur vorhandene Dateien); leer = keine Reihe
  List<String> versionsOf(String path) {
    final r = rootOf(path);
    if (r == null) return const [];
    return [for (final p in series[r]!) if (File(p).existsSync()) p];
  }

  /// Ausgangspunkt für eine Änderung: gewählte Fassung der Reihe, sonst das Bild selbst
  String baseFor(String path) {
    final r = rootOf(path);
    final p = r == null ? null : picked[r];
    return p != null && File(p).existsSync() ? p : path;
  }

  Future<void> add(String base, String created) async {
    final r = rootOf(base) ?? base;
    (series[r] ??= [base]).add(created);
    picked.remove(r); // die neue Fassung ist der nächste Ausgangspunkt
    await save();
    notifyListeners();
  }

  Future<void> pick(String path) async {
    final r = rootOf(path);
    if (r == null) return;
    picked[r] = path;
    await save();
    notifyListeners();
  }

  bool isPicked(String path) {
    final r = rootOf(path);
    if (r == null) return false;
    return (picked[r] ?? series[r]!.last) == path;
  }
}

/// Größe für Bild-zu-Bild: längste Seite höchstens [max], beide Seiten Vielfache von 64.
(int, int) editSize(int w, int h, {int max = 640}) {
  final s = w >= h ? max / w : max / h;
  int r(double v) => ((v / 64).round() * 64).clamp(256, max);
  return (r(w * (s > 1 ? 1 : s)), r(h * (s > 1 ? 1 : s)));
}

/// Einfaches bilineares Skalieren (RGB)
RasterImage resizeRgb(RasterImage src, int w, int h) {
  if (src.width == w && src.height == h) return src;
  final out = Uint8List(w * h * 3);
  final sx = src.width / w, sy = src.height / h;
  for (var y = 0; y < h; y++) {
    final fy = ((y + 0.5) * sy - 0.5).clamp(0.0, src.height - 1.0);
    final y0 = fy.floor(), y1 = (y0 + 1).clamp(0, src.height - 1);
    final dy = fy - y0;
    for (var x = 0; x < w; x++) {
      final fx = ((x + 0.5) * sx - 0.5).clamp(0.0, src.width - 1.0);
      final x0 = fx.floor(), x1 = (x0 + 1).clamp(0, src.width - 1);
      final dx = fx - x0;
      for (var c = 0; c < 3; c++) {
        final a = src.rgb[(y0 * src.width + x0) * 3 + c], b = src.rgb[(y0 * src.width + x1) * 3 + c];
        final cc = src.rgb[(y1 * src.width + x0) * 3 + c], d = src.rgb[(y1 * src.width + x1) * 3 + c];
        out[(y * w + x) * 3 + c] = ((a * (1 - dx) + b * dx) * (1 - dy) + (cc * (1 - dx) + d * dx) * dy).round().clamp(0, 255);
      }
    }
  }
  return RasterImage(w, h, out);
}

/// Stärke aus Wort: leicht / mittel / stark (oder Zahl 0..1)
double editStrength(String s) => switch (s.trim().toLowerCase()) {
      'leicht' || 'wenig' || 'light' => 0.35,
      'stark' || 'viel' || 'strong' => 0.75,
      _ => double.tryParse(s.replaceAll(',', '.'))?.clamp(0.1, 0.95) ?? 0.55,
    };
