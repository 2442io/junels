// Kleiner QR-Code-Erzeuger (Byte-Modus, Fehlerkorrektur M, Version 1–10).
// Nach dem Verfahren von Project Nayuki (MIT). Reicht für Links, Telefonnummern, kurze Texte.
// Ohne Pub-Abhängigkeit, damit das Paket mit reinem Dart testbar bleibt.

import 'dart:convert';
import 'dart:math' as math;

// Fehlerkorrektur M, Index = Version (0 unbenutzt)
const _eccPerBlock = [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26];
const _numBlocks = [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5];
const _formatBitsM = 0;

class QrCode {
  QrCode._(this.version, this.size, this.mask, this._modules);
  final int version;
  final int size;
  final int mask;
  final List<List<bool>> _modules;

  /// Dunkles Modul an (x, y)?
  bool dark(int x, int y) => x >= 0 && y >= 0 && x < size && y < size && _modules[y][x];

  /// QR-Code für [text]; [forceMask] nur für Tests. Wirft bei mehr als 213 Bytes.
  factory QrCode.encode(String text, {int? forceMask}) {
    final data = utf8.encode(text);
    var ver = 1;
    for (; ver <= 10; ver++) {
      final countBits = ver <= 9 ? 8 : 16;
      if (4 + countBits + data.length * 8 <= _dataCodewords(ver) * 8) break;
    }
    if (ver > 10) throw ArgumentError('Text zu lang für den QR-Code (${data.length} Bytes)');
    // Bitfolge: Modus Byte, Länge, Daten, Abschluss, Füllbytes
    final bits = <int>[];
    void put(int val, int len) {
      for (var i = len - 1; i >= 0; i--) {
        bits.add((val >> i) & 1);
      }
    }

    put(4, 4);
    put(data.length, ver <= 9 ? 8 : 16);
    for (final b in data) {
      put(b, 8);
    }
    final cap = _dataCodewords(ver) * 8;
    put(0, math.min(4, cap - bits.length));
    put(0, (8 - bits.length % 8) % 8);
    for (var pad = 0xEC; bits.length < cap; pad ^= 0xEC ^ 0x11) {
      put(pad, 8);
    }
    final codewords = <int>[for (var i = 0; i < bits.length; i += 8) bits.sublist(i, i + 8).fold(0, (a, b) => a << 1 | b)];

    final q = _Builder(ver);
    q.drawFunctionPatterns();
    q.drawCodewords(_addEccAndInterleave(codewords, ver));
    var best = forceMask ?? 0;
    if (forceMask == null) {
      var minPenalty = 1 << 30;
      for (var m = 0; m < 8; m++) {
        q.applyMask(m);
        q.drawFormatBits(m);
        final p = q.penalty();
        if (p < minPenalty) {
          minPenalty = p;
          best = m;
        }
        q.applyMask(m); // zurücknehmen
      }
    }
    q.applyMask(best);
    q.drawFormatBits(best);
    return QrCode._(ver, q.size, best, q.modules);
  }
}

int _rawDataModules(int ver) {
  var r = (16 * ver + 128) * ver + 64;
  if (ver >= 2) {
    final numAlign = ver ~/ 7 + 2;
    r -= (25 * numAlign - 10) * numAlign - 55;
    if (ver >= 7) r -= 36;
  }
  return r;
}

int _dataCodewords(int ver) => _rawDataModules(ver) ~/ 8 - _eccPerBlock[ver] * _numBlocks[ver];

int _gfMul(int x, int y) {
  var z = 0;
  for (var i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >> 7) * 0x11D);
    z ^= ((y >> i) & 1) * x;
  }
  return z & 0xFF;
}

List<int> _rsDivisor(int degree) {
  final r = List<int>.filled(degree, 0);
  r[degree - 1] = 1;
  var root = 1;
  for (var i = 0; i < degree; i++) {
    for (var j = 0; j < r.length; j++) {
      r[j] = _gfMul(r[j], root);
      if (j + 1 < r.length) r[j] ^= r[j + 1];
    }
    root = _gfMul(root, 0x02);
  }
  return r;
}

List<int> _rsRemainder(List<int> data, List<int> divisor) {
  final r = List<int>.filled(divisor.length, 0, growable: true);
  for (final b in data) {
    final factor = b ^ r.removeAt(0);
    r.add(0);
    for (var i = 0; i < r.length; i++) {
      r[i] ^= _gfMul(divisor[i], factor);
    }
  }
  return r;
}

List<int> _addEccAndInterleave(List<int> data, int ver) {
  final numBlocks = _numBlocks[ver];
  final eccLen = _eccPerBlock[ver];
  final raw = _rawDataModules(ver) ~/ 8;
  final numShort = numBlocks - raw % numBlocks;
  final shortLen = raw ~/ numBlocks;
  final div = _rsDivisor(eccLen);
  final blocks = <List<int>>[];
  for (var i = 0, k = 0; i < numBlocks; i++) {
    final len = shortLen - eccLen + (i < numShort ? 0 : 1);
    final dat = data.sublist(k, k + len);
    k += len;
    final ecc = _rsRemainder(dat, div);
    blocks.add([...dat, if (i < numShort) 0, ...ecc]);
  }
  final out = <int>[];
  for (var i = 0; i < blocks[0].length; i++) {
    for (var j = 0; j < blocks.length; j++) {
      if (i != shortLen - eccLen || j >= numShort) out.add(blocks[j][i]);
    }
  }
  return out;
}

class _Builder {
  _Builder(this.version)
      : size = version * 4 + 17,
        modules = List.generate(version * 4 + 17, (_) => List.filled(version * 4 + 17, false)),
        isFunction = List.generate(version * 4 + 17, (_) => List.filled(version * 4 + 17, false));
  final int version;
  final int size;
  final List<List<bool>> modules;
  final List<List<bool>> isFunction;

  void _set(int x, int y, bool dark) {
    modules[y][x] = dark;
    isFunction[y][x] = true;
  }

  void drawFunctionPatterns() {
    for (var i = 0; i < size; i++) {
      _set(6, i, i % 2 == 0);
      _set(i, 6, i % 2 == 0);
    }
    _finder(3, 3);
    _finder(size - 4, 3);
    _finder(3, size - 4);
    final pos = _alignmentPositions();
    final n = pos.length;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if ((i == 0 && j == 0) || (i == 0 && j == n - 1) || (i == n - 1 && j == 0)) continue;
        _alignment(pos[i], pos[j]);
      }
    }
    drawFormatBits(0);
    _drawVersion();
  }

  List<int> _alignmentPositions() {
    if (version == 1) return const [];
    final numAlign = version ~/ 7 + 2;
    final step = (version * 8 + numAlign * 3 + 5) ~/ (numAlign * 4 - 4) * 2;
    final r = <int>[6];
    for (var p = size - 7; r.length < numAlign; p -= step) {
      r.insert(1, p);
    }
    return r;
  }

  void _finder(int x, int y) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final d = math.max(dx.abs(), dy.abs());
        final xx = x + dx, yy = y + dy;
        if (xx >= 0 && xx < size && yy >= 0 && yy < size) _set(xx, yy, d != 2 && d != 4);
      }
    }
  }

  void _alignment(int x, int y) {
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        _set(x + dx, y + dy, math.max(dx.abs(), dy.abs()) != 1);
      }
    }
  }

  static bool _bit(int v, int i) => ((v >> i) & 1) != 0;

  void drawFormatBits(int mask) {
    final data = _formatBitsM << 3 | mask;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    }
    final bits = (data << 10 | rem) ^ 0x5412;
    for (var i = 0; i <= 5; i++) {
      _set(8, i, _bit(bits, i));
    }
    _set(8, 7, _bit(bits, 6));
    _set(8, 8, _bit(bits, 7));
    _set(7, 8, _bit(bits, 8));
    for (var i = 9; i < 15; i++) {
      _set(14 - i, 8, _bit(bits, i));
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, _bit(bits, i));
    }
    for (var i = 8; i < 15; i++) {
      _set(8, size - 15 + i, _bit(bits, i));
    }
    _set(8, size - 8, true);
  }

  void _drawVersion() {
    if (version < 7) return;
    var rem = version;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
    }
    final bits = version << 12 | rem;
    for (var i = 0; i < 18; i++) {
      final b = _bit(bits, i);
      final a = size - 11 + i % 3, c = i ~/ 3;
      _set(a, c, b);
      _set(c, a, b);
    }
  }

  void drawCodewords(List<int> data) {
    var i = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var vert = 0; vert < size; vert++) {
        for (var j = 0; j < 2; j++) {
          final x = right - j;
          final upward = ((right + 1) & 2) == 0;
          final y = upward ? size - 1 - vert : vert;
          if (!isFunction[y][x] && i < data.length * 8) {
            modules[y][x] = _bit(data[i >> 3], 7 - (i & 7));
            i++;
          }
        }
      }
    }
  }

  void applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final invert = switch (mask) {
          0 => (x + y) % 2 == 0,
          1 => y % 2 == 0,
          2 => x % 3 == 0,
          3 => (x + y) % 3 == 0,
          4 => (x ~/ 3 + y ~/ 2) % 2 == 0,
          5 => x * y % 2 + x * y % 3 == 0,
          6 => (x * y % 2 + x * y % 3) % 2 == 0,
          _ => ((x + y) % 2 + x * y % 3) % 2 == 0,
        };
        if (invert && !isFunction[y][x]) modules[y][x] = !modules[y][x];
      }
    }
  }

  /// Vereinfachte Strafpunkte (Läufe, 2×2-Blöcke, Hell/Dunkel-Verhältnis) – jede Maske ist lesbar,
  /// das wählt nur eine gut lesbare aus.
  int penalty() {
    var p = 0;
    for (var pass = 0; pass < 2; pass++) {
      for (var a = 0; a < size; a++) {
        var run = 1;
        for (var b = 1; b < size; b++) {
          final cur = pass == 0 ? modules[a][b] : modules[b][a];
          final prev = pass == 0 ? modules[a][b - 1] : modules[b - 1][a];
          if (cur == prev) {
            run++;
            if (run == 5) p += 3;
            if (run > 5) p++;
          } else {
            run = 1;
          }
        }
      }
    }
    var darkCount = 0;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (modules[y][x]) darkCount++;
        if (y + 1 < size && x + 1 < size) {
          final c = modules[y][x];
          if (c == modules[y][x + 1] && c == modules[y + 1][x] && c == modules[y + 1][x + 1]) p += 3;
        }
      }
    }
    final total = size * size;
    final k = ((darkCount * 20 - total * 10).abs() + total - 1) ~/ total - 1;
    return p + math.max(0, k) * 10;
  }
}
