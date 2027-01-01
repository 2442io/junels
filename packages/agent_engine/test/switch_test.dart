// Mehrere Vorbereitungen im Arbeitsspeicher: Wechsel zwischen Aufgaben rechnet den Anfang nicht neu.
// AE_LIB_PATH=… AE_TEST_TEXT_MODEL=/pfad/modell.gguf dart run test/switch_test.dart
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';

var _bad = 0;
void check(bool ok, String what) {
  print('  ${ok ? 'ok  ' : 'FAIL'} $what');
  if (!ok) _bad++;
}

Future<void> main() async {
  final path = Platform.environment['AE_TEST_TEXT_MODEL'] ?? '';
  if (!File(path).existsSync()) {
    print('FAIL AE_TEST_TEXT_MODEL fehlt');
    exit(1);
  }
  final e = await LlamaEngine.load(EngineConfig(modelPath: path, contextSize: 2048, threads: 2));
  Future<String> task(String who, String ask) => e.formatChat([ChatMessage('system', '$who ' * 60), ChatMessage('user', ask)]);
  Future<(int, String, double)> run(String p) async {
    final b = StringBuffer();
    var reused = 0;
    var ms = 0.0;
    await for (final ev in e.generate(p, maxTokens: 12, sampling: const SamplingParams(temperature: 0, seed: 1))) {
      if (ev is TokenEvent) b.write(ev.text);
      if (ev is DoneEvent) {
        reused = ev.stats.reusedTokens;
        ms = ev.stats.timeToFirstTokenMs;
      }
    }
    return (reused, b.toString(), ms);
  }

  final tasks = [
    await task('You help with cooking.', 'What goes well with rice?'),
    await task('Rule: check every invoice carefully.', 'Is 3 + 4 = 8 right?'),
    await task('Plan the next three steps.', 'I want to paint a wall.'),
  ];
  final sizes = [for (final t in tasks) await e.countTokens(t)];
  print('  Anfänge: $sizes Tokens');
  final first = [for (final t in tasks) await run(t)];
  check(first[1].$1 < sizes[1] ~/ 2, 'beim ersten Mal wird gerechnet (${first[1].$1} wiederverwendet)');
  for (var round = 0; round < 2; round++) {
    for (var i = 0; i < tasks.length; i++) {
      final r = await run(tasks[i]);
      check(r.$1 >= sizes[i] - 2, 'Aufgabe $i, Runde ${round + 2}: ${r.$1}/${sizes[i]} wiederverwendet, ${first[i].$3.round()} → ${r.$3.round()} ms');
      check(r.$2 == first[i].$2, 'Aufgabe $i: gleiche Antwort wie beim ersten Mal');
    }
  }
  // Chat geht weiter, dazwischen eine andere Aufgabe
  final more = '${tasks[0]}${first[0].$2} And which spices?';
  await run(tasks[1]);
  final m = await run(more);
  check(m.$1 >= sizes[0], 'fortgesetzter Chat findet seinen Anfang wieder (${m.$1})');
  // Abgebrochenes Vorrechnen: danach stimmt die Antwort trotzdem
  final warm = e.prefill(await task('A completely different and long preparation text.', 'x'));
  await Future<void>.delayed(const Duration(milliseconds: 20));
  e.stop();
  await warm;
  final after = await run(tasks[2]);
  check(after.$2 == first[2].$2, 'nach abgebrochenem Vorrechnen gleiche Antwort (${after.$1} wiederverwendet)');
  await e.dispose();
  print(_bad == 0 ? 'Wechsel-Test bestanden' : '$_bad fehlgeschlagen');
  exit(_bad == 0 ? 0 : 1);
}
