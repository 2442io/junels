// Prüft Haru mit dem echten Modell: dart run tool/duplex_check.dart <libspeech> <modell.gguf|-> [frage.wav 16 kHz mono] [stimme.wav]
// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:typed_data';

import 'package:agent_engine/src/duplex_talk.dart';

Future<void> main(List<String> a) async {
  if (a[1] == '-') {
    // nur: lässt sich die Bibliothek laden und antwortet sie?
    try {
      await DuplexTalk.load(library: a[0], model: '/gibt/es/nicht.gguf');
    } on DuplexException catch (e) {
      print('Bibliothek geladen, Meldung wie erwartet: $e');
      exit('$e'.startsWith('Modell laden') ? 0 : 1);
    }
    exit(1);
  }
  final sw = Stopwatch()..start();
  final t = await DuplexTalk.load(library: a[0], model: a[1], voiceWav: a.length > 3 ? a[3] : null);
  print('geladen in ${sw.elapsedMilliseconds} ms');
  t.ended.listen((e) => print('ENDE: $e'));
  final out = BytesBuilder();
  final text = StringBuffer();
  var frames = 0, audible = 0;
  t.frames.listen((f) {
    frames++;
    if (f.audible) audible++;
    if (f.text.trim().isNotEmpty) stdout.write('[${(f.heardMs / 1000).toStringAsFixed(1)}]${f.text}');
    text.write(f.text);
    final b = Int16List(f.audio.length);
    for (var i = 0; i < b.length; i++) {
      b[i] = (f.audio[i] * 32767).round().clamp(-32768, 32767);
    }
    out.add(b.buffer.asUint8List());
  });
  sw.reset();
  await t.open(DuplexCard.belvin(name: 'Belvin'));
  print('Gespräch offen nach ${sw.elapsedMilliseconds} ms');
  final raw = await File(a[2]).readAsBytes();
  final pcm = Int16List.sublistView(raw, 44, raw.length - raw.length % 2);
  final all = Float32List(pcm.length + 16000 * 8);
  for (var i = 0; i < pcm.length; i++) {
    all[i] = pcm[i] / 32768;
  }
  sw.reset();
  for (var i = 0; i + 1600 <= all.length; i += 1600) {
    t.push(Float32List.sublistView(all, i, i + 1600));
  }
  while (t.isOpen && t.lagMs > 200 && sw.elapsed < const Duration(minutes: 12)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  print('\n${all.length / 16000} s Ton in ${sw.elapsedMilliseconds / 1000} s gerechnet, $frames Stücke, $audible hörbar');
  print('TEXT: $text');
  // zweites Gespräch auf demselben Modell, dann sauber beenden
  sw.reset();
  await t.open(DuplexCard.belvin(name: 'Belvin', situation: 'Ihr habt gerade über das Wetter in Wien gesprochen.'));
  print('zweites Gespräch offen nach ${sw.elapsedMilliseconds} ms');
  await t.dispose();
  final data = out.takeBytes();
  final h = ByteData(44);
  void s(int o, String x) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(o + i, x.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  h.setUint32(4, 36 + data.length, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  h
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 24000, Endian.little)
    ..setUint32(28, 48000, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  s(36, 'data');
  h.setUint32(40, data.length, Endian.little);
  await File('antwort.wav').writeAsBytes([...h.buffer.asUint8List(), ...data]);
  exit(frames > 10 ? 0 : 1);
}
