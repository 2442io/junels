// Zeitlauf: alles, was kam, an einem Ort – heute einzeln, davor nach Tagen, Wochen, Monaten und Jahren.
// Wiederkehrendes (jeden Tag dieselben Nachrichten) steht je Abschnitt nur einmal da. Reine Logik, ohne Oberfläche.

import '../l10n.dart';

/// Eine Sache im Zeitlauf.
class TimelineItem {
  TimelineItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.time,
    this.text = '',
    this.series = '',
    this.fresh = false,
    this.problem = false,
    this.sources = 0,
    this.done = const [],
    this.quiet = false,
    this.search = '',
    this.data,
  });

  final String id;

  /// ergebnis | gespräch | chat | mitschrift | erledigt | meldung | gemerkt
  final String kind;
  final String title, text;
  final DateTime time;

  /// Gleiche Reihe = dieselbe Aufgabe an verschiedenen Tagen ('' = Einzelstück)
  final String series;

  /// Noch nicht angesehen
  final bool fresh;
  final bool problem;
  final int sources;

  /// Was in diesem Chat erledigt wurde („E-Mail an Maier gesendet“) – steht dabei statt als eigene Zeile
  final List<String> done;

  /// Nur in Suche und Filter, nicht unter „Alles“ (steht dort schon an anderer Stelle)
  final bool quiet;
  final String search;
  final Object? data;
}

/// Eine Karte: ein Einzelstück oder mehrere Ausgaben derselben Reihe, neueste zuerst.
class TimelineBundle {
  TimelineBundle(this.items);
  final List<TimelineItem> items;
  TimelineItem get first => items.first;
  int get fresh => items.where((i) => i.fresh).length;
}

/// Ein Abschnitt der Vergangenheit: Tag, Woche, Monat oder Jahr. Monate und Jahre haben Unterabschnitte.
class TimelineGroup {
  TimelineGroup(this.key, this.title, this.sub, List<TimelineItem> items, {this.parts = const [], bool names = true})
      : bundles = parts.isEmpty ? bundle(items) : const [],
        count = items.length,
        fresh = items.where((i) => i.fresh).length,
        summary = names ? _names(items) : _kinds(items);

  final String key, title, sub;
  final List<TimelineBundle> bundles;
  final List<TimelineGroup> parts;
  final int count, fresh;

  /// Was drinsteckt, für die eingeklappte Zeile
  final String summary;

  static String _names(List<TimelineItem> items) => {for (final i in items) i.title}.take(4).join(', ');

  static String _kinds(List<TimelineItem> items) {
    int n(Set<String> k) => items.where((i) => k.contains(i.kind)).length;
    String part(int n, String one, String many) => n == 0 ? '' : '$n ${tr(n == 1 ? one : many)}';
    return [
      part(n({'ergebnis'}), 'Ergebnis', 'Ergebnisse'),
      part(n({'chat', 'mitschrift'}), 'Chat', 'Chats'),
      part(n({'gespräch'}), 'Gespräch', 'Gespräche'),
      part(n({'erledigt'}), 'erledigt', 'erledigt'),
      part(n({'meldung'}), 'Meldung', 'Meldungen'),
    ].where((s) => s.isNotEmpty).join(', ');
  }
}

/// Gleiche Reihe zusammenfassen; die Karte steht dort, wo die neueste Ausgabe steht.
List<TimelineBundle> bundle(List<TimelineItem> items) {
  final sorted = [...items]..sort((a, b) => b.time.compareTo(a.time));
  final out = <TimelineBundle>[];
  final rows = <String, TimelineBundle>{};
  for (final i in sorted) {
    final b = i.series.isEmpty ? null : rows[i.series];
    if (b != null) {
      b.items.add(i);
      continue;
    }
    final n = TimelineBundle([i]);
    out.add(n);
    if (i.series.isNotEmpty) rows[i.series] = n;
  }
  return out;
}

const _months = ['Jänner', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
const _days = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

String monthName(int m) => tr(_months[m - 1]);
String dayName(int weekday) => tr(_days[weekday - 1]);

/// „29. Dezember“ bzw. „December 29“
String dayMonth(DateTime d) => isEnglish ? '${monthName(d.month)} ${d.day}' : '${d.day}. ${monthName(d.month)}';

String _span(DateTime a, DateTime b) {
  if (a.day == b.day && a.month == b.month) return dayMonth(a);
  if (isEnglish) return a.month == b.month ? '${monthName(a.month)} ${a.day}–${b.day}' : '${dayMonth(a)} – ${dayMonth(b)}';
  return a.month == b.month ? '${a.day}. bis ${dayMonth(b)}' : '${dayMonth(a)} bis ${dayMonth(b)}';
}

/// Kalenderwoche (ISO: Die Woche gehört zum Jahr ihres Donnerstags).
int weekNumber(DateTime d) {
  final thursday = DateTime(d.year, d.month, d.day + 4 - d.weekday);
  final first = DateTime(thursday.year);
  return 1 + DateTime.utc(thursday.year, thursday.month, thursday.day).difference(DateTime.utc(first.year)).inDays ~/ 7;
}

/// Heute (Karten) und davor: Gestern, die Tage dieser Woche, letzte Woche, Monate (nach Wochen), Jahre (nach Monaten).
(List<TimelineBundle>, List<TimelineGroup>) groupTimeline(List<TimelineItem> items, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final lastMonday = DateTime(monday.year, monday.month, monday.day - 7);
  final sorted = [...items]..sort((a, b) => b.time.compareTo(a.time));
  final todays = <TimelineItem>[], lastWeek = <TimelineItem>[];
  final days = <DateTime, List<TimelineItem>>{};
  final months = <DateTime, List<TimelineItem>>{};
  final years = <int, List<TimelineItem>>{};
  for (final i in sorted) {
    final d = DateTime(i.time.year, i.time.month, i.time.day);
    if (!d.isBefore(today)) {
      todays.add(i);
    } else if (d == yesterday || !d.isBefore(monday)) {
      (days[d] ??= []).add(i);
    } else if (!d.isBefore(lastMonday)) {
      lastWeek.add(i);
    } else {
      // Zu Jahresbeginn bleiben die letzten drei Monate einzeln, sonst wäre Dezember am 1. Jänner schon „2026“
      final ago = (now.year - d.year) * 12 + now.month - d.month;
      if (d.year == now.year || ago <= 3) {
        (months[DateTime(d.year, d.month)] ??= []).add(i);
      } else {
        (years[d.year] ??= []).add(i);
      }
    }
  }

  List<TimelineGroup> weeks(String key, List<TimelineItem> list) {
    final by = <DateTime, List<TimelineItem>>{};
    for (final i in list) {
      final t = i.time;
      (by[DateTime(t.year, t.month, t.day - (t.weekday - 1))] ??= []).add(i);
    }
    return [
      for (final MapEntry(key: m, value: l) in by.entries)
        TimelineGroup('$key/w${m.year}-${m.month}-${m.day}', '${tr('KW')} ${weekNumber(m)}', _span(l.last.time, l.first.time), l, names: false),
    ];
  }

  return (
    bundle(todays),
    [
      for (final MapEntry(key: d, value: l) in days.entries)
        TimelineGroup('d${d.year}-${d.month}-${d.day}', d == yesterday ? tr('Gestern') : dayName(d.weekday), dayMonth(d), l),
      if (lastWeek.isNotEmpty)
        TimelineGroup('w${lastMonday.year}-${lastMonday.month}-${lastMonday.day}', tr('Letzte Woche'),
            _span(lastMonday, DateTime(monday.year, monday.month, monday.day - 1)), lastWeek, names: false),
      for (final MapEntry(key: m, value: l) in months.entries)
        TimelineGroup('m${m.year}-${m.month}', '${monthName(m.month)}${m.year == now.year ? '' : ' ${m.year}'}', '', l,
            parts: weeks('m${m.year}-${m.month}', l), names: false),
      for (final MapEntry(key: y, value: l) in years.entries)
        TimelineGroup('y$y', '$y', '', l, names: false, parts: [
          for (var m = 12; m >= 1; m--)
            if (l.where((i) => i.time.month == m).toList() case final x when x.isNotEmpty) TimelineGroup('y$y/m$m', monthName(m), '', x, names: false),
        ]),
    ],
  );
}

/// Was noch kommt.
class TimelineNext {
  const TimelineNext(this.id, this.title, this.at, {this.data, this.allDay = false});
  final String id, title;
  final DateTime at;
  final bool allDay;
  final Object? data;
}

/// „14:00“, „morgen 9:00“, „Mo 8:30“, „12. Jänner 8:30“
String whenText(DateTime at, DateTime now, {bool allDay = false}) {
  final hm = allDay ? '' : ' ${at.hour}:${at.minute.toString().padLeft(2, '0')}';
  final days = DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => '${tr('heute')}$hm',
    1 => '${tr('morgen')}$hm',
    > 1 && < 7 => '${dayName(at.weekday)}$hm',
    _ => '${dayMonth(at)}$hm',
  };
}
