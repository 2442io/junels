// Links mit dem echten Netz prüfen: dart run tool/link_check.dart <url> …
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:agent_engine/src/agent/truth_guard.dart';

Future<void> main(List<String> urls) async {
  final sw = Stopwatch()..start();
  final r = await LinkChecker().checkAll(urls);
  r.forEach((u, s) => print('LINK ${s.name.padRight(8)} $u'));
  print('LINK ${sw.elapsedMilliseconds} ms');
  exit(0);
}
