// Wächter an Terminen: meldet sich nur, wenn es etwas zu tun gibt – mit fertigem Vorschlag.
//  - Überschneidung zweier Termine → Vorschlag: den späteren hinter den früheren legen („Ja, verschieben“)
//  - Termin mit Ort bald → „Zeit loszufahren“ (Fahrzeit aus der Einstellung bzw. Schätzung) mit „Route öffnen“
//  - Regen zur Zeit eines Termins mit Ort → „Schirm mitnehmen“
// Reine Logik ohne Flutter (testbar); Termine lesen, Wetter holen und Melden macht der AppController.

import 'package:agent_engine/agent_engine.dart' show CalendarEvent;

class EventHint {
  EventHint({required this.key, required this.kind, required this.title, required this.body, this.event, this.moveTo, this.place});

  /// Eindeutig je Anlass (wird nur einmal gemeldet)
  final String key;

  /// conflict | leave | rain
  final String kind;
  final String title;
  final String body;

  /// conflict: dieser Termin soll verschoben werden …
  final CalendarEvent? event;

  /// … auf diesen Beginn
  final DateTime? moveTo;

  /// leave: Ort für die Route
  final String? place;
}

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Ort, zu dem man hinfahren muss (keine Videokonferenz, kein Link)?
bool isPhysicalPlace(String location) {
  final l = location.trim().toLowerCase();
  if (l.length < 3) return false;
  return !RegExp(r'https?://|teams|zoom|meet\.google|webex|skype|online|virtuell|telefon|anruf|call\b|discord|slack').hasMatch(l);
}

/// Hinweise für die nächsten Stunden. [rainAt] liefert die Regenwahrscheinlichkeit (0–100) zu einer Stunde, wenn bekannt.
/// [travel] = Fahrzeit (Standard 30 min), dazu 15 min Puffer.
List<EventHint> eventHints(
  List<CalendarEvent> events,
  DateTime now, {
  Duration travel = const Duration(minutes: 30),
  int? Function(DateTime hour)? rainAt,
}) {
  final timed = [
    for (final e in events)
      if (!e.allDay && e.title.trim().isNotEmpty && e.end.isAfter(now) && e.begin.isBefore(now.add(const Duration(hours: 24)))) e
  ]..sort((a, b) => a.begin.compareTo(b.begin));
  final out = <EventHint>[];

  // 1. Überschneidungen (beide noch nicht begonnen)
  for (var i = 0; i < timed.length; i++) {
    for (var j = i + 1; j < timed.length; j++) {
      final a = timed[i], b = timed[j];
      if (!b.begin.isBefore(a.end)) break; // sortiert: keine weitere Überschneidung mit a
      if (!b.begin.isAfter(now)) continue;
      if (a.title.trim().toLowerCase() == b.title.trim().toLowerCase()) continue; // doppelt eingetragen, kein Konflikt
      out.add(EventHint(
        key: 'conflict|${a.title}|${a.begin.millisecondsSinceEpoch}|${b.title}|${b.begin.millisecondsSinceEpoch}',
        kind: 'conflict',
        title: 'Überschneidung: ${b.title}',
        body: '„${a.title}“ ${_hm(a.begin)}–${_hm(a.end)} und „${b.title}“ ab ${_hm(b.begin)}. '
            'Vorschlag: „${b.title}“ auf ${_hm(a.end)} verschieben.',
        event: b,
        moveTo: a.end,
      ));
    }
  }

  // 2. Losfahren
  final lead = travel + const Duration(minutes: 15);
  for (final e in timed) {
    if (!isPhysicalPlace(e.location) || !e.begin.isAfter(now)) continue;
    final leaveAt = e.begin.subtract(lead);
    // melden ab 5 min vor der Abfahrtszeit bis zum Beginn
    if (now.isBefore(leaveAt.subtract(const Duration(minutes: 5)))) continue;
    final mins = e.begin.difference(now).inMinutes;
    out.add(EventHint(
      key: 'leave|${e.title}|${e.begin.millisecondsSinceEpoch}',
      kind: 'leave',
      title: 'Zeit loszufahren: ${e.title}',
      body: 'Um ${_hm(e.begin)} in ${e.location.trim()} – noch $mins min, Fahrzeit etwa ${travel.inMinutes} min.',
      event: e,
      place: e.location.trim(),
    ));
  }

  // 3. Regen zur Termin-Zeit (nächste 4 h)
  if (rainAt != null) {
    for (final e in timed) {
      if (!isPhysicalPlace(e.location) || !e.begin.isAfter(now) || e.begin.isAfter(now.add(const Duration(hours: 4)))) continue;
      final p = rainAt(DateTime(e.begin.year, e.begin.month, e.begin.day, e.begin.hour));
      if (p == null || p < 60) continue;
      out.add(EventHint(
        key: 'rain|${e.title}|${e.begin.millisecondsSinceEpoch}',
        kind: 'rain',
        title: 'Schirm mitnehmen: ${e.title}',
        body: 'Um ${_hm(e.begin)} regnet es wahrscheinlich ($p %) – ${e.location.trim()}.',
        event: e,
      ));
    }
  }
  return out;
}
