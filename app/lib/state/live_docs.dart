// Live-Dokumente: ein in einem Chat erstelltes Dokument (Word, PDF, Präsentation, Excel …) „aktuell halten“ –
// Belvin führt den ursprünglichen Auftrag in festem Abstand im Hintergrund neu aus und ersetzt die Datei
// (gleicher Name, gleicher Ort). Das Ergebnis meldet sich in den Benachrichtigungen.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class LiveDoc {
  LiveDoc({required this.id, required this.path, required this.prompt, required this.hours, this.convId, this.lastRun, this.lastError});
  final String id;

  /// Datei, die aktuell gehalten wird
  final String path;

  /// ursprünglicher Auftrag (aus dem Chat)
  final String prompt;

  /// Abstand in Stunden (1, 24, 168 …)
  int hours;

  /// Chat, in dem das Dokument entstanden ist (zum Hinspringen)
  final String? convId;
  DateTime? lastRun;
  String? lastError;

  String get name => path.split(Platform.pathSeparator).last;

  bool isDue(DateTime now) => lastRun == null || now.difference(lastRun!) >= Duration(hours: hours);

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'prompt': prompt,
        'hours': hours,
        if (convId != null) 'convId': convId,
        if (lastRun != null) 'lastRun': lastRun!.toIso8601String(),
        if (lastError != null) 'lastError': lastError,
      };

  factory LiveDoc.fromJson(Map<String, dynamic> j) => LiveDoc(
        id: j['id'] as String,
        path: j['path'] as String,
        prompt: j['prompt'] as String? ?? '',
        hours: (j['hours'] as num?)?.toInt() ?? 24,
        convId: j['convId'] as String?,
        lastRun: DateTime.tryParse(j['lastRun'] as String? ?? ''),
        lastError: j['lastError'] as String?,
      );
}

/// Auftrag für die Aktualisierung: gleicher Aufbau, frische Daten, gleiche Dateiart.
String liveDocPrompt(LiveDoc d, {bool english = false}) {
  final ext = d.name.split('.').last.toLowerCase();
  return english
      ? 'Update the document "${d.name}" with current data. Original request: "${d.prompt}". '
          'Look up the facts again (e.g. web search, calendar), keep the structure and create it again as a .$ext file. '
          'Mention at the end in one sentence what changed since last time.'
      : 'Aktualisiere das Dokument „${d.name}“ mit aktuellen Daten. Ursprünglicher Auftrag: „${d.prompt}“. '
          'Hol die Fakten neu (z. B. Websuche, Kalender), behalte den Aufbau bei und erstelle es wieder als .$ext-Datei. '
          'Sag am Ende in einem Satz, was sich seit dem letzten Mal geändert hat.';
}

class LiveDocStore extends ChangeNotifier {
  LiveDocStore([this.file]);
  File? file;
  final List<LiveDoc> docs = [];

  LiveDoc? forPath(String path) => docs.where((d) => d.path == path).firstOrNull;

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      docs
        ..clear()
        ..addAll([for (final j in jsonDecode(await f.readAsString()) as List) LiveDoc.fromJson((j as Map).cast())]);
    } catch (_) {}
  }

  Future<void> save() async {
    await file?.writeAsString(jsonEncode([for (final d in docs) d.toJson()]));
    notifyListeners();
  }

  Future<void> set(LiveDoc d) async {
    docs.removeWhere((x) => x.path == d.path);
    docs.add(d);
    await save();
  }

  Future<void> remove(String path) async {
    docs.removeWhere((x) => x.path == path);
    await save();
  }
}
