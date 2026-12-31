// Benachrichtigungen: sechs Arten (Aktion, Warnung, Erinnerung, Ergebnis, Info, Ruhig) mit Farbe, Symbol und
// Lautstärke, ein Postfach in der App, Ruhezeiten und Bündeln. Konzept: „Belvin – Konzept Benachrichtigungen“.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'background_work.dart';

enum NotifyKind { aktion, warnung, erinnerung, ergebnis, info, ruhig }

extension NotifyKindX on NotifyKind {
  String get label => switch (this) {
        NotifyKind.aktion => 'Aktion',
        NotifyKind.warnung => 'Warnung',
        NotifyKind.erinnerung => 'Erinnerung',
        NotifyKind.ergebnis => 'Fertig',
        NotifyKind.info => 'Info',
        NotifyKind.ruhig => 'Hintergrund',
      };

  /// Mehrzahl für Bündel („3 Warnungen“).
  String get plural => switch (this) {
        NotifyKind.aktion => 'Aktionen',
        NotifyKind.warnung => 'Warnungen',
        NotifyKind.erinnerung => 'Erinnerungen',
        NotifyKind.ergebnis => 'Ergebnisse',
        NotifyKind.info => 'Infos',
        NotifyKind.ruhig => 'Hinweise',
      };

  /// Kommt auch in der Ruhezeit durch.
  bool get breaksQuiet => this == NotifyKind.aktion || this == NotifyKind.erinnerung;

  static NotifyKind parse(String? s, {NotifyKind fallback = NotifyKind.info}) {
    final t = (s ?? '').trim().toLowerCase();
    for (final k in NotifyKind.values) {
      if (k.name == t) return k;
    }
    return switch (t) {
      'action' || 'todo' => NotifyKind.aktion,
      'warning' || 'fehler' || 'alarm' => NotifyKind.warnung,
      'reminder' => NotifyKind.erinnerung,
      'result' || 'fertig' || 'done' => NotifyKind.ergebnis,
      _ => fallback,
    };
  }
}

/// Eine Meldung im Postfach.
class InboxItem {
  InboxItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.target,
    this.source = '',
    this.read = false,
    this.done = false,
    this.due,
    this.nativeId,
    this.archived = false,
    this.synced = false,
  });

  final String id;
  final NotifyKind kind;
  String title;
  String body;
  DateTime at;
  final String? target; // Chat-Id oder watch:<id>
  final String source;
  bool read;
  bool done; // Aktion/Erinnerung erledigt
  DateTime? due; // Erinnerung: wann sie fällig ist (in der Zukunft = geplant)
  String? nativeId; // Kennung der geplanten System-Meldung (Schlummern, Abbrechen)
  bool archived; // aus der Liste genommen, aber im Archiv auffindbar
  bool synced; // kam über den Abgleich von einem anderen Gerät (nicht hier entstanden)

  bool get planned => due != null && due!.isAfter(DateTime.now()) && !done;
  bool get waiting => (kind == NotifyKind.aktion || kind == NotifyKind.erinnerung) && !done && !planned;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'body': body,
        'at': at.toIso8601String(),
        if (target != null) 'target': target,
        if (source.isNotEmpty) 'source': source,
        if (read) 'read': true,
        if (done) 'done': true,
        if (due != null) 'due': due!.toIso8601String(),
        if (nativeId != null) 'native': nativeId,
        if (archived) 'archived': true,
        if (synced) 'sy': true,
      };

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        id: '${j['id']}',
        kind: NotifyKindX.parse(j['kind'] as String?),
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        at: DateTime.tryParse('${j['at']}') ?? DateTime.now(),
        target: j['target'] as String?,
        source: '${j['source'] ?? ''}',
        read: j['read'] == true,
        done: j['done'] == true,
        due: DateTime.tryParse('${j['due'] ?? ''}'),
        nativeId: j['native'] as String?,
        archived: j['archived'] == true,
        synced: j['sy'] == true,
      );
}

/// Einstellungen (liegen in den App-Einstellungen als Map).
class NotifySettings {
  NotifySettings({Set<NotifyKind>? off, this.quiet = false, this.quietFrom = 22, this.quietTo = 7, this.infoDigest = false})
      : off = off ?? {};
  final Set<NotifyKind> off; // Arten ohne Push (landen nur im Postfach)
  bool quiet;
  int quietFrom, quietTo; // Stunden
  bool infoDigest; // Infos einmal täglich gesammelt statt einzeln

  Map<String, Object?> toJson() => {
        'off': [for (final k in off) k.name],
        'quiet': quiet,
        'from': quietFrom,
        'to': quietTo,
        if (infoDigest) 'infoDigest': true,
      };

  factory NotifySettings.fromJson(Map<String, dynamic>? j) => j == null
      ? NotifySettings()
      : NotifySettings(
          off: {for (final s in (j['off'] as List? ?? const [])) NotifyKindX.parse('$s')},
          quiet: j['quiet'] == true,
          quietFrom: (j['from'] as num?)?.toInt() ?? 22,
          quietTo: (j['to'] as num?)?.toInt() ?? 7,
          infoDigest: j['infoDigest'] == true,
        );

  bool inQuiet(DateTime t) {
    if (!quiet || quietFrom == quietTo) return false;
    final h = t.hour;
    return quietFrom < quietTo ? (h >= quietFrom && h < quietTo) : (h >= quietFrom || h < quietTo);
  }

  /// Ende der aktuellen Ruhezeit.
  DateTime quietEnd(DateTime t) {
    var end = DateTime(t.year, t.month, t.day, quietTo);
    if (!end.isAfter(t)) end = end.add(const Duration(days: 1));
    return end;
  }
}

/// Postfach + Zustellung (Ruhezeit, Bündeln, Abschalten je Art).
class Notifier extends ChangeNotifier {
  Notifier(this._file, this.settings);

  final File _file;
  NotifySettings Function() settings;
  final List<InboxItem> items = [];
  final Map<String, (int, DateTime)> _bundle = {}; // Quelle → (Anzahl, seit)
  final Map<NotifyKind, List<String>> _deferred = {}; // Ruhezeit: gesammelte Titel je Art

  Iterable<InboxItem> get visible => items.where((i) => !i.archived);
  int get unread => visible.where((i) => !i.read && !i.planned && i.kind != NotifyKind.ruhig).length;
  bool get hasWaiting => visible.any((i) => i.waiting);
  bool get hasWarning => visible.any((i) => !i.read && i.kind == NotifyKind.warnung);

  /// Wichtigste ungelesene Art (für den Punkt an der Glocke): Warnung > Aktion > Erinnerung > Fertig > Info.
  NotifyKind? get topUnread {
    const order = [NotifyKind.warnung, NotifyKind.aktion, NotifyKind.erinnerung, NotifyKind.ergebnis, NotifyKind.info];
    for (final k in order) {
      if (visible.any((i) => !i.read && !i.planned && i.kind == k)) return k;
    }
    return null;
  }

  Future<void> load() async {
    try {
      if (!await _file.exists()) return;
      final list = jsonDecode(await _file.readAsString()) as List;
      items
        ..clear()
        ..addAll([for (final j in list) InboxItem.fromJson((j as Map).cast())]);
      // Nichts verschwindet von selbst: nur archivierte Meldungen älter als 180 Tage werden entfernt
      final cut = DateTime.now().subtract(const Duration(days: 180));
      items.removeWhere((i) => i.archived && i.at.isBefore(cut));
      notifyListeners();
    } catch (_) {}
  }

  Timer? _saveTimer;
  void _save() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final tmp = File('${_file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
        await tmp.writeAsString(jsonEncode([for (final i in items.take(300)) i.toJson()]), flush: true);
        await tmp.rename(_file.path);
      } catch (_) {}
    });
    notifyListeners();
  }

  /// Meldung ins Postfach legen und – je nach Art und Einstellungen – als Push zustellen.
  Future<void> send(NotifyKind kind, String title, String body,
      {String? target, String source = '', DateTime? at, bool inboxOnly = false, List<(String, String)> actions = const []}) async {
    title = title.trim().isEmpty ? 'Belvin' : title.trim();
    body = body.trim();
    final now = DateTime.now();
    // Kam dieselbe Meldung schon über den Abgleich vom anderen Gerät, nicht noch einmal anlegen
    if (inboxOnly && at == null && source.startsWith('sync:') && twinOf(kind, title, target, now) != null) return;
    if (kind != NotifyKind.ruhig && at == null) {
      // Gleiche Quelle kurz hintereinander (Infos/Ergebnisse): eine Postfach-Zeile aktualisieren
      final same = source.isEmpty
          ? null
          : items.where((i) => i.source == source && !i.read && now.difference(i.at).inMinutes < 30 && i.kind == kind).firstOrNull;
      if (same != null && (kind == NotifyKind.info || kind == NotifyKind.ergebnis)) {
        same
          ..title = title
          ..body = body
          ..at = now;
      } else {
        items.insert(
            0,
            InboxItem(
              id: '${now.microsecondsSinceEpoch}',
              kind: kind,
              title: title,
              body: body,
              at: now,
              target: target,
              source: source,
            ));
      }
      _save();
    }
    if (inboxOnly || kind == NotifyKind.ruhig) return;
    final s = settings();
    if (s.off.contains(kind)) return;

    // Geplante Erinnerung: genau zur Zeit, unabhängig von Ruhezeit (Schlummern/Erledigt in der Meldung)
    if (at != null) {
      final item = InboxItem(
        id: '${now.microsecondsSinceEpoch}',
        kind: kind,
        title: title,
        body: body,
        at: at,
        target: target,
        source: source,
        due: at,
      )..nativeId = 'rem-${now.microsecondsSinceEpoch}';
      items.insert(0, item);
      _save();
      await BackgroundWork.notify(title, body, conversationId: target, at: at, kind: kind.name, id: item.nativeId);
      return;
    }
    // Infos gesammelt (einmal täglich 18 Uhr)
    if (kind == NotifyKind.info && s.infoDigest) {
      final list = _deferred[NotifyKind.info] ??= [];
      list.add(title);
      var when = DateTime(now.year, now.month, now.day, 18);
      if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
      await BackgroundWork.notify('${list.length} ${list.length == 1 ? 'Info' : 'Infos'} von heute', list.reversed.take(6).join(' · '),
          at: when, kind: kind.name, id: 'digest-info');
      return;
    }
    // Ruhezeit: sammeln und am Ende zustellen
    if (s.inQuiet(now) && !kind.breaksQuiet) {
      final list = _deferred[kind] ??= [];
      list.add(title);
      await BackgroundWork.notify(list.length == 1 ? title : '${list.length} ${kind.plural}',
          list.length == 1 ? body : list.reversed.take(6).join(' · '),
          conversationId: list.length == 1 ? target : null, at: s.quietEnd(now), kind: kind.name, id: 'quiet-${kind.name}');
      return;
    }
    _deferred.remove(kind);
    // Bündeln: mehr als 3 Meldungen derselben Quelle in 30 Min → eine Meldung, die sich aktualisiert
    var id = '${target ?? title}';
    var t = title, b = body;
    if (source.isNotEmpty) {
      final prev = _bundle[source];
      final fresh = prev == null || now.difference(prev.$2).inMinutes >= 30;
      final count = fresh ? 1 : prev.$1 + 1;
      _bundle[source] = (count, fresh ? now : prev.$2);
      if (kind == NotifyKind.info || count > 3) {
        id = 'src-$source';
        if (count > 1) t = '$title (+${count - 1} weitere)';
      }
    }
    await BackgroundWork.notify(t, b, conversationId: target, kind: kind.name, id: id, actions: actions);
  }

  // ------------------------------------------------- Todos (z. B. aus einer Mitschrift)

  static String todoSource(String id) => 'todo:$id';
  InboxItem? todo(String id) => items.where((i) => i.source == todoSource(id)).firstOrNull;

  /// Todo in den Zeitlauf legen: mit Frist als Erinnerung zu dieser Zeit, sonst als offene Aufgabe (ohne Push).
  Future<InboxItem> addTodo(String id, String title, String body, {DateTime? due, String? target}) async {
    final old = todo(id);
    if (old != null) {
      items.remove(old);
      if (old.nativeId != null) await BackgroundWork.cancelNotify(old.nativeId!);
    }
    final now = DateTime.now();
    final later = due != null && due.isAfter(now);
    final item = InboxItem(
      id: old?.id ?? '${now.microsecondsSinceEpoch}',
      kind: due != null ? NotifyKind.erinnerung : NotifyKind.aktion,
      title: title,
      body: body,
      at: later ? due : now,
      due: later ? due : null,
      target: target,
      source: todoSource(id),
      read: true, // selbst angelegt: nichts Neues
    );
    items.insert(0, item);
    if (later) {
      item.nativeId = 'rem-${item.id}';
      await BackgroundWork.notify(title, body, conversationId: target, at: due, kind: item.kind.name, id: item.nativeId);
    }
    _changed();
    return item;
  }

  void removeTodo(String id) {
    final i = todo(id);
    if (i == null) return;
    if (i.nativeId != null) unawaited(BackgroundWork.cancelNotify(i.nativeId!));
    remove(i);
  }

  /// Wieder offen (Häkchen weg).
  void reopen(InboxItem i) => undoDone(i, done: false, read: true);

  // ------------------------------------------------- Abgleich zwischen den eigenen Geräten

  /// Der Nutzer hat an einer Meldung etwas geändert (gelesen, erledigt, archiviert, gelöscht …) –
  /// die App stößt damit den Abgleich an, damit die anderen Geräte denselben Stand bekommen.
  void Function()? onLocalChange;

  void _changed() {
    _save();
    onLocalChange?.call();
  }

  /// Meldungen für den Abgleich: Schlüssel → JSON (ohne die Kennung der System-Meldung dieses Geräts).
  Map<String, String> exportSync() => {
        for (final i in items.take(300)) 'note:${i.id}': jsonEncode(i.toJson()..remove('native')..remove('sy')),
      };

  /// Dieselbe Meldung, die ein anderes Gerät selbst erzeugt hat – z. B. der Wächter auf Mac und Handy oder das
  /// Ergebnis einer Aufgabe: gleiche Art und gleiches Ziel (höchstens 6 Stunden auseinander) oder gleicher Titel
  /// (höchstens 2 Stunden). [localOnly]: nur Meldungen, die hier entstanden sind – zwei verschiedene Meldungen
  /// eines anderen Geräts mit gleichem Titel bleiben zwei.
  InboxItem? twinOf(NotifyKind kind, String title, String? target, DateTime at, {bool localOnly = false}) => items
      .where((i) =>
          i.kind == kind &&
          !i.source.startsWith('todo:') &&
          (!localOnly || !i.synced) &&
          ((target != null && i.target == target && i.at.difference(at).abs() < const Duration(hours: 6)) ||
              (i.title == title && i.at.difference(at).abs() < const Duration(hours: 2))))
      .firstOrNull;

  /// Stand einer Meldung von einem anderen Gerät übernehmen ([j] == null: dort gelöscht).
  void applySync(String id, Map<String, dynamic>? j) {
    final own = items.where((i) => i.id == id).firstOrNull;
    if (j == null) {
      if (own == null) return;
      if (own.nativeId != null) unawaited(BackgroundWork.cancelNotify(own.nativeId!));
      items.remove(own);
      _save();
      return;
    }
    final r = InboxItem.fromJson({...j, 'id': id});
    if (own != null) {
      // dieselbe Meldung: der neuere Stand gilt ganz (auch „wieder ungelesen“, Wiederherstellen, Schlummern)
      own
        ..title = r.title
        ..body = r.body
        ..at = r.at
        ..due = r.due
        ..read = r.read
        ..done = r.done
        ..archived = r.archived;
      if (r.done && own.nativeId != null) unawaited(BackgroundWork.cancelNotify(own.nativeId!));
      if (r.read || r.done) _clear(own);
      _save();
      return;
    }
    final twin = r.source.startsWith('todo:')
        ? items.where((i) => i.source == r.source).firstOrNull
        : twinOf(r.kind, r.title, r.target, r.at, localOnly: true);
    if (twin == null) {
      items.add(r..synced = true);
      items.sort((a, b) => b.at.compareTo(a.at));
      _save();
      return;
    }
    // Zwilling (beide Geräte haben die Meldung selbst erzeugt): erledigt/gelesen/archiviert gilt, sobald es eines sagt.
    // Damit am Ende beide dieselbe Meldung führen, gewinnt die kleinere Kennung.
    final read = twin.read || r.read, done = twin.done || r.done, archived = twin.archived || r.archived;
    if (done && twin.nativeId != null) unawaited(BackgroundWork.cancelNotify(twin.nativeId!));
    if (read || done) _clear(twin);
    if (_idBefore(id, twin.id)) {
      items[items.indexOf(twin)] = InboxItem(
        id: id,
        kind: twin.kind,
        title: twin.title,
        body: twin.body,
        at: twin.at,
        target: twin.target,
        source: twin.source,
        read: read,
        done: done,
        due: twin.due,
        nativeId: twin.nativeId,
        archived: archived,
        synced: true,
      );
    } else {
      twin
        ..read = read
        ..done = done
        ..archived = archived;
    }
    _save();
  }

  static bool _idBefore(String a, String b) => a.length != b.length ? a.length < b.length : a.compareTo(b) < 0;

  /// Auch aus der Mitteilungsleiste des Geräts nehmen, was gelesen oder erledigt ist.
  void _clear(InboxItem i) {
    if (i.planned) return;
    unawaited(BackgroundWork.cancelNotify(i.target ?? i.title));
    if (i.source.isNotEmpty) unawaited(BackgroundWork.cancelNotify('src-${i.source}'));
  }

  /// Hat sich die Sache anderswo geklärt (Chat gelesen, Freigabe erteilt)? Dann gelten auch ihre Meldungen als gelesen bzw. erledigt.
  void settle({required bool Function(InboxItem i) read, required bool Function(InboxItem i) done}) {
    var changed = false;
    for (final i in items) {
      if (i.planned) continue;
      final d = !i.done && done(i);
      if (d) i.done = true;
      if (d || (!i.read && !i.waiting && read(i))) {
        i.read = true;
        _clear(i);
        changed = true;
      }
    }
    if (changed) _changed();
  }

  void markRead(InboxItem i) {
    i.read = true;
    _clear(i);
    _changed();
  }

  void markAllRead() {
    for (final i in visible) {
      i.read = true;
    }
    _changed();
  }

  void markAllUnread() {
    for (final i in visible) {
      if (!i.planned) i.read = false;
    }
    _changed();
  }

  void toggleRead(InboxItem i) {
    i.read = !i.read;
    _changed();
  }

  /// Aus der Liste nehmen – bleibt im Archiv und lässt sich wiederherstellen.
  void archive(InboxItem i) {
    i
      ..archived = true
      ..read = true;
    _changed();
  }

  void restore(InboxItem i) {
    i.archived = false;
    _changed();
  }

  /// Gelesenes (außer Offenem) ins Archiv.
  void archiveRead() {
    for (final i in items) {
      if (i.read && !i.waiting && !i.planned) i.archived = true;
    }
    _changed();
  }

  /// „Rückgängig“ nach „Erledigt“.
  void undoDone(InboxItem i, {required bool done, required bool read}) {
    i
      ..done = done
      ..read = read;
    final due = i.due;
    if (due != null && due.isAfter(DateTime.now()) && i.nativeId != null) {
      unawaited(BackgroundWork.notify(i.title, i.body, conversationId: i.target, at: due, kind: i.kind.name, id: i.nativeId));
    }
    _changed();
  }

  void markDone(InboxItem i) {
    i
      ..done = true
      ..read = true;
    if (i.nativeId != null) unawaited(BackgroundWork.cancelNotify(i.nativeId!));
    _clear(i);
    _changed();
  }

  /// Erinnerung verschieben (Schlummern) – neue System-Meldung zur neuen Zeit.
  Future<void> snooze(InboxItem i, Duration d) async {
    final when = DateTime.now().add(d);
    i
      ..nativeId ??= 'rem-${i.id}'
      ..due = when
      ..at = when
      ..read = true;
    _changed();
    await BackgroundWork.cancelNotify(i.nativeId!);
    await BackgroundWork.notify(i.title, i.body, conversationId: i.target, at: when, kind: i.kind.name, id: i.nativeId);
  }

  /// „Rückgängig“ nach dem Verschieben: wieder wie vorher.
  void unsnooze(InboxItem i, {DateTime? due, required DateTime at, required bool read}) {
    i
      ..due = due
      ..at = at
      ..read = read;
    if (i.nativeId != null) unawaited(BackgroundWork.cancelNotify(i.nativeId!));
    _changed();
  }

  /// In Meldungen getipptes „Schlummern“/„Erledigt“ übernehmen (beim Start und wenn die App wieder vorne ist).
  Future<void> syncNative() async {
    final ev = await BackgroundWork.takeNotifyEvents();
    if (ev.isEmpty) return;
    for (final e in ev) {
      final i = items.where((i) => i.nativeId != null && BackgroundWork.stableId(i.nativeId!) == e.id).firstOrNull;
      if (i == null) continue;
      if (e.action == 'done') {
        i
          ..done = true
          ..read = true;
      } else if (e.action == 'snooze') {
        i
          ..due = e.at
          ..at = e.at;
      }
    }
    _changed();
  }

  /// Offene Aktionen eines Ziels erledigt (z. B. Begleitung „Weiter“ getippt).
  void doneFor(String target) {
    var changed = false;
    for (final i in items) {
      if (i.waiting && i.kind == NotifyKind.aktion && i.target == target) {
        i
          ..done = true
          ..read = true;
        changed = true;
      }
    }
    if (changed) _changed();
  }

  void remove(InboxItem i) {
    items.remove(i);
    _changed();
  }

  void clearArchive() {
    items.removeWhere((i) => i.archived);
    _changed();
  }
}
