// „Was hat der Agent getan?“ – verständlicher Verlauf von Aktionen mit Freigabe.
// Alles läuft lokal; Kosten gibt es keine.

import 'dart:convert';
import 'dart:io';

class Activity {
  Activity({required this.kind, required this.title, this.detail = '', this.approval = '', this.conversationId, DateTime? time, this.undo, this.undone = false})
      : time = time ?? DateTime.now();

  /// mail | whatsapp | calendar | file | task | browser | memory | internet | call
  final String kind;
  final String title;
  final String detail;

  /// Wer hat es freigegeben, z. B. „Du hast ‚Senden‘ getippt“, „Geplante Aufgabe“.
  final String approval;
  final String? conversationId;
  final DateTime time;

  /// Wie sich die Aktion zurücknehmen lässt (null: gar nicht – z. B. eine gesendete Mail).
  /// op: memory | internet | watch | file_rename | file_move, dazu die nötigen Angaben.
  final Map<String, String>? undo;

  /// Wurde schon zurückgenommen.
  bool undone;

  Map<String, Object?> toJson() => {
        'k': kind,
        't': title,
        if (detail.isNotEmpty) 'd': detail,
        if (approval.isNotEmpty) 'a': approval,
        if (conversationId != null) 'c': conversationId,
        'at': time.toIso8601String(),
        if (undo != null) 'u': undo,
        if (undone) 'x': true,
      };

  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
        kind: j['k'] as String? ?? 'task',
        title: j['t'] as String? ?? '',
        detail: j['d'] as String? ?? '',
        approval: j['a'] as String? ?? '',
        conversationId: j['c'] as String?,
        time: DateTime.tryParse(j['at'] as String? ?? ''),
        undo: (j['u'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
        undone: j['x'] == true,
      );
}

class ActivityLog {
  ActivityLog(this.file);
  final File file;
  final List<Activity> items = [];
  static const maxItems = 500;

  Future<void> load() async {
    items.clear();
    try {
      if (await file.exists()) {
        final j = jsonDecode(await file.readAsString()) as List;
        items.addAll([for (final x in j) Activity.fromJson((x as Map).cast())]);
      }
    } catch (_) {}
  }

  Future<void> add(Activity a) async {
    items.add(a);
    while (items.length > maxItems) {
      items.removeAt(0);
    }
    await save();
  }

  Future<void> save() async {
    try {
      final tmp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await tmp.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
      await tmp.rename(file.path);
    } catch (_) {}
  }

  Future<void> clear() async {
    items.clear();
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
