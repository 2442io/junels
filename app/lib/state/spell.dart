// Tippfehler beim Eintippen erkennen – mit dem Wörterbuch des Systems (Mac: NSSpellChecker,
// Android/iOS: Rechtschreibdienst des Systems). Nichts verlässt das Gerät.

import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart';

/// Ein gefundener Tippfehler mit Vorschlag.
class Typo {
  Typo(this.start, this.end, this.word, this.fix);
  final int start, end;
  final String word, fix;
  @override
  String toString() => '$word → $fix';
}

const _ch = MethodChannel('junels/device');

/// Wie viele Zeichen trennen a und b? (Levenshtein, abgebrochen ab 4)
int editDistance(String a, String b) {
  a = a.toLowerCase();
  b = b.toLowerCase();
  if ((a.length - b.length).abs() > 3) return 4;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Nur sichere Korrekturen: echtes Wort, kein Name/Code/Link, Vorschlag nah am Getippten.
bool plausibleTypo(String word, String fix, {Set<String> ignore = const {}}) {
  if (fix.isEmpty || fix == word || word.length < 2) return false;
  if (ignore.contains(word.toLowerCase())) return false;
  if (RegExp(r'[\d@/_#:.\\]').hasMatch(word)) return false; // Zahlen, Adressen, Befehle, Pfade
  if (RegExp(r'^[A-ZÄÖÜ]{2,}$').hasMatch(word)) return false; // Abkürzungen (BRZ, KI)
  if (RegExp(r'[a-zäöüß][A-ZÄÖÜ]').hasMatch(word)) return false; // CamelCase (iPhone, OpenAI)
  if (fix.contains(' ') && fix.replaceAll(' ', '').toLowerCase() != word.toLowerCase()) return false;
  return editDistance(word, fix) <= (word.length <= 4 ? 1 : 2);
}

/// Tippfehler in [text] (leer, wenn das System keinen Rechtschreibdienst hat).
Future<List<Typo>> findTypos(String text, {String lang = 'de', Set<String> ignore = const {}}) async {
  if (text.trim().length < 3 || text.startsWith('/')) return const [];
  final out = <Typo>[];
  try {
    if (Platform.isMacOS) {
      final r = await _ch.invokeListMethod<Map>('spellCheck', {'text': text, 'lang': lang});
      for (final m in r ?? const <Map>[]) {
        final t = Typo((m['start'] as num).toInt(), (m['end'] as num).toInt(), '${m['word']}', '${m['fix'] ?? ''}');
        if (plausibleTypo(t.word, t.fix, ignore: ignore)) out.add(t);
      }
    } else if (Platform.isAndroid || Platform.isIOS) {
      final spans = await DefaultSpellCheckService().fetchSpellCheckSuggestions(Locale(lang), text);
      for (final s in spans ?? const <SuggestionSpan>[]) {
        if (s.range.start < 0 || s.range.end > text.length || s.suggestions.isEmpty) continue;
        final word = text.substring(s.range.start, s.range.end);
        final fix = s.suggestions.firstWhere((f) => plausibleTypo(word, f, ignore: ignore), orElse: () => '');
        if (fix.isNotEmpty) out.add(Typo(s.range.start, s.range.end, word, fix));
      }
    }
  } catch (_) {
    return const [];
  }
  return out;
}

/// Korrekturen anwenden (von hinten, damit die Positionen stimmen).
String applyTypos(String text, List<Typo> typos) {
  var t = text;
  for (final x in [...typos]..sort((a, b) => b.start.compareTo(a.start))) {
    if (x.end > t.length || t.substring(x.start, x.end) != x.word) continue;
    t = t.replaceRange(x.start, x.end, x.fix);
  }
  return t;
}
