// Werkzeuge fürs Gerät: E-Mail, WhatsApp, Anrufen, Kalender, Kontakte und (Mac)
// Dateien. Belvin bereitet nur vor – senden, anrufen und speichern bestätigt der
// Nutzer in der jeweiligen App bzw. per Rückfrage.

import 'notify_tool.dart' show parseWhen;
import 'tool.dart';

class ContactInfo {
  ContactInfo(this.name, this.phones, this.emails);
  final String name;
  final List<String> phones;
  final List<String> emails;
}

class CalendarEvent {
  CalendarEvent(this.title, this.begin, this.end, {this.allDay = false, this.location = '', this.notes = '', this.calendar = ''});
  final String title;
  final DateTime begin;
  final DateTime end;
  final bool allDay;
  final String location;
  final String notes;
  final String calendar;
}

class FileHit {
  FileHit(this.path, this.name, {this.isDir = false, this.size = 0, this.modified});
  final String path;
  final String name;
  final bool isDir;
  final int size;
  final DateTime? modified;
}

/// Plattform-Funktionen (Android/macOS über MethodChannel, in Tests ein Fake).
abstract class DeviceActions {
  Future<List<ContactInfo>> contacts(String query);
  Future<void> composeEmail(String to, String subject, String body);
  Future<void> whatsapp(String phone, String text);
  Future<void> dial(String number);
  Future<void> calendarInsert(CalendarEvent e);
  Future<List<CalendarEvent>> calendarList(DateTime from, DateTime to);

  /// Welche Kalender sind lesbar (Name, Konto, Termine) – für die Fehlersuche, wenn nichts kommt.
  Future<String> calendarInfo() async => '';

  /// Termin verschieben ([newBegin]/[newEnd]) oder absagen ([delete]). Gefunden wird er über Titel und Beginn.
  Future<void> calendarChange(CalendarEvent e, {DateTime? newBegin, DateTime? newEnd, bool delete = false}) async =>
      throw ToolException('Termine ändern geht auf diesem Gerät nicht – bitte im Kalender selbst.');
  Future<List<FileHit>> fileSearch(String query, String ext);
  Future<String> fileRename(String path, String newName);
  Future<String> fileMove(String path, String folder);

  /// Rückfrage an den Nutzer (Dialog); true = bestätigt.
  Future<bool> confirm(String title, String detail);
  String get countryCode; // z. B. "43"
}

const _wd = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
String _two(int v) => v.toString().padLeft(2, '0');
String formatEvent(CalendarEvent e) {
  final d = '${_wd[e.begin.weekday - 1].substring(0, 2)} ${e.begin.day}.${e.begin.month}.';
  final t = e.allDay ? 'ganztägig' : '${_two(e.begin.hour)}:${_two(e.begin.minute)}–${_two(e.end.hour)}:${_two(e.end.minute)}';
  return '$d $t ${e.title}${e.location.isEmpty ? '' : ' (${e.location})'}';
}

/// Telefonnummer international (ohne +), z. B. "0664 123" → "43664123".
String normalizePhone(String raw, String countryCode) {
  var s = raw.replaceAll(RegExp(r'[^\d+]'), '');
  if (s.startsWith('+')) return s.substring(1);
  if (s.startsWith('00')) return s.substring(2);
  if (s.startsWith('0')) return '$countryCode${s.substring(1)}';
  return s;
}

/// Tag(e) aus "heute", "morgen", "übermorgen", "Freitag", "2026-11-21", "21.11." → [von, bis).
(DateTime, DateTime) parseDayRange(String raw, int days, DateTime now) {
  final s = raw.trim().toLowerCase();
  final today = DateTime(now.year, now.month, now.day);
  DateTime start = today;
  if (s.isEmpty || s == 'heute') {
    start = today;
  } else if (s == 'morgen') {
    start = today.add(const Duration(days: 1));
  } else if (s == 'übermorgen') {
    start = today.add(const Duration(days: 2));
  } else if (RegExp(r'^(diese |nächste )?woche$').hasMatch(s)) {
    start = s.startsWith('nächste') ? today.add(Duration(days: 8 - today.weekday)) : today;
    days = s.startsWith('nächste') ? 7 : 8 - today.weekday;
  } else {
    final i = _wd.indexWhere((w) => s.startsWith(w.toLowerCase().substring(0, 2)) && s.length >= 2 && w.toLowerCase().startsWith(s.split(' ').first));
    if (i >= 0) {
      var diff = (i + 1 - today.weekday) % 7;
      if (diff == 0) diff = 0;
      start = today.add(Duration(days: diff));
    } else {
      final iso = DateTime.tryParse(s);
      final de = RegExp(r'^(\d{1,2})\.(\d{1,2})\.?(\d{2,4})?$').firstMatch(s);
      if (iso != null) {
        start = DateTime(iso.year, iso.month, iso.day);
      } else if (de != null) {
        var y = de.group(3) == null ? now.year : int.parse(de.group(3)!);
        if (y < 100) y += 2000;
        start = DateTime(y, int.parse(de.group(2)!), int.parse(de.group(1)!));
      } else {
        throw ToolException('Tag nicht verstanden: "$raw" (z. B. heute, morgen, Freitag, 2026-11-21)');
      }
    }
  }
  return (start, start.add(Duration(days: days.clamp(1, 31))));
}

abstract class _DeviceTool extends AgentTool {
  _DeviceTool(this.device);
  final DeviceActions device;

  /// Empfänger auflösen: E-Mail/Nummer direkt, sonst im Adressbuch.
  Future<(String?, String)> resolve(String to, {required bool email}) async {
    final t = to.trim();
    if (t.isEmpty) return (null, '');
    if (email && t.contains('@')) return (t, t);
    if (!email && RegExp(r'^[\d\s+()/-]{5,}$').hasMatch(t)) return (t, t);
    final found = await device.contacts(t);
    final usable = [for (final c in found) if ((email ? c.emails : c.phones).isNotEmpty) c];
    if (usable.isEmpty) {
      throw ToolException(found.isEmpty
          ? 'Kein Kontakt „$t“ im Adressbuch gefunden. Frag nach der ${email ? 'E-Mail-Adresse' : 'Telefonnummer'}.'
          : '„$t“ hat keine ${email ? 'E-Mail-Adresse' : 'Telefonnummer'} im Adressbuch.');
    }
    final exact = usable.where((c) => c.name.toLowerCase() == t.toLowerCase()).toList();
    final pick = exact.length == 1 ? exact : usable;
    if (pick.length > 1) {
      throw ToolException('Mehrere Kontakte passen: ${pick.take(5).map((c) => c.name).join(', ')}. Frag, wer gemeint ist.');
    }
    final c = pick.single;
    final v = email ? c.emails.first : c.phones.firstWhere((p) => RegExp(r'^(\+|00)?4?3?\s*0?6').hasMatch(p), orElse: () => c.phones.first);
    return (v, c.name);
  }
}

class ContactsTool extends _DeviceTool {
  ContactsTool(super.device);
  @override
  String get name => 'contacts_search';
  @override
  String get title => 'Kontakte';
  @override
  String get description => 'Sucht im Adressbuch nach Namen und liefert Telefonnummern und E-Mail-Adressen.';
  @override
  List<ToolParam> get params => const [ToolParam('name', ParamType.string, 'Name oder Teil davon')];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final q = (args['name'] ?? '').toString().trim();
    if (q.isEmpty) throw ToolException('name ist leer');
    final list = await device.contacts(q);
    if (list.isEmpty) return 'Kein Kontakt „$q“ gefunden.';
    return [
      for (final c in list.take(8))
        '- ${c.name}${c.phones.isEmpty ? '' : ' · Tel: ${c.phones.join(', ')}'}${c.emails.isEmpty ? '' : ' · E-Mail: ${c.emails.join(', ')}'}',
    ].join('\n');
  }
}

class EmailTool extends _DeviceTool {
  EmailTool(super.device);
  @override
  String get name => 'compose_email';
  @override
  String get title => 'E-Mail vorbereiten';
  @override
  String get description => 'Öffnet die Mail-App mit fertigem Entwurf (Empfänger, Betreff, Text). '
      'Der Nutzer prüft und sendet selbst. to: E-Mail-Adresse oder Name aus dem Adressbuch (leer = ohne Empfänger).';
  @override
  List<ToolParam> get params => const [
        ToolParam('to', ParamType.string, 'Empfänger (Adresse oder Name)'),
        ToolParam('subject', ParamType.string, 'Betreff'),
        ToolParam('body', ParamType.string, 'Text der E-Mail'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final (addr, who) = await resolve((args['to'] ?? '').toString(), email: true);
    final subject = (args['subject'] ?? '').toString();
    final body = (args['body'] ?? '').toString();
    final propose = ctx.propose;
    if (propose != null) {
      // Entwurf als Karte im Chat – gesendet wird erst nach dem Tipp auf „Senden“
      propose({'type': 'email', 'to': addr ?? '', 'name': who, 'subject': subject, 'body': body, 'status': 'pending'});
      ctx.answerNow = true;
      return 'Entwurf liegt als Karte im Chat${addr == null ? ' (Empfänger fehlt noch)' : ' an $who <$addr>'}, Betreff „$subject“. '
          'Der Nutzer sendet mit einem Tipp auf „Senden“. Sag nur kurz, an wen es geht, und frag „Soll ich das senden?“ – '
          'wiederhole den Text nicht.';
    }
    await device.composeEmail(addr ?? '', subject, body);
    return 'Mail-App geöffnet mit Entwurf${addr == null ? '' : ' an $who <$addr>'}, Betreff „$subject“. '
        'Der Nutzer muss nur noch auf Senden tippen. Sag ihm das kurz und zeig den Text.';
  }
}

class WhatsAppTool extends _DeviceTool {
  WhatsAppTool(super.device);
  @override
  String get name => 'compose_whatsapp';
  @override
  String get title => 'WhatsApp vorbereiten';
  @override
  String get description => 'Öffnet WhatsApp mit fertigem Text an eine Person (Nummer oder Name aus dem Adressbuch). '
      'Der Nutzer sendet selbst.';
  @override
  List<ToolParam> get params => const [
        ToolParam('to', ParamType.string, 'Empfänger (Nummer oder Name; leer = Kontakt in WhatsApp wählen)'),
        ToolParam('text', ParamType.string, 'Nachricht'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final text = (args['text'] ?? '').toString().trim();
    if (text.isEmpty) throw ToolException('text ist leer – schreib die fertige Nachricht hinein.');
    final propose = ctx.propose;
    var (String? nr, String who) = (null, '');
    try {
      (nr, who) = await resolve((args['to'] ?? '').toString(), email: false);
    } on ToolException catch (e) {
      // Kein Kontakt oder keine Nummer: die Nachricht trotzdem vorlegen, den Empfänger wählt man in WhatsApp
      if (propose == null || e.message.contains('Mehrere Kontakte')) rethrow;
      who = (args['to'] ?? '').toString().trim();
    } catch (_) {
      if (propose == null) rethrow; // z. B. kein Zugriff aufs Adressbuch
      who = (args['to'] ?? '').toString().trim();
    }
    if (propose != null) {
      propose({
        'type': 'whatsapp',
        'to': nr == null ? '' : normalizePhone(nr, device.countryCode),
        'name': who,
        'body': text,
        'status': 'pending',
      });
      ctx.answerNow = true;
      return 'Entwurf liegt als Karte im Chat${who.isEmpty ? '' : ' an $who'}${nr == null ? ' (Empfänger wählt der Nutzer in WhatsApp)' : ''}. Mit „Senden“ öffnet sich WhatsApp mit dem Text. '
          'Sag kurz, an wen es geht, und frag „Soll ich das senden?“ – wiederhole den Text nicht.';
    }
    await device.whatsapp(nr == null ? '' : normalizePhone(nr, device.countryCode), text);
    return 'WhatsApp geöffnet${nr == null ? ' (Kontakt dort wählen)' : ' mit $who ($nr)'} und der Nachricht. '
        'Der Nutzer muss nur noch auf Senden tippen.';
  }
}

class CallTool extends _DeviceTool {
  CallTool(super.device);
  @override
  String get name => 'call_phone';
  @override
  String get title => 'Anrufen';
  @override
  String get description => 'Öffnet die Telefon-App mit der Nummer (Name aus dem Adressbuch oder Nummer). '
      'Der Nutzer startet den Anruf selbst.';
  @override
  List<ToolParam> get params => const [ToolParam('to', ParamType.string, 'Name oder Telefonnummer')];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final (nr, who) = await resolve((args['to'] ?? '').toString(), email: false);
    if (nr == null) throw ToolException('Wen soll ich anrufen? to ist leer.');
    await device.dial(nr);
    return 'Telefon-App geöffnet mit $who ($nr). Der Nutzer tippt auf Anrufen.';
  }
}

class CalendarAddTool extends _DeviceTool {
  CalendarAddTool(super.device, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  @override
  String get name => 'calendar_add';
  @override
  String get title => 'Termin eintragen';
  @override
  String get description => 'Legt einen Termin im Kalender an (der Nutzer bestätigt im Kalender). '
      'start z. B. "2026-11-21 14:00", "morgen 9:30", "21.11. 18:00"; nur Datum = ganztägig.';
  @override
  List<ToolParam> get params => const [
        ToolParam('title', ParamType.string, 'Titel'),
        ToolParam('start', ParamType.string, 'Beginn'),
        ToolParam('duration_minutes', ParamType.integer, 'Dauer in Minuten (Standard 60)'),
        ToolParam('location', ParamType.string, 'Ort (optional)'),
        ToolParam('notes', ParamType.string, 'Notizen (optional)'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final title = (args['title'] ?? '').toString().trim();
    if (title.isEmpty) throw ToolException('title ist leer');
    final raw = (args['start'] ?? '').toString().trim();
    final now = _clock();
    DateTime begin;
    var allDay = false;
    try {
      // nur ein Datum ohne Uhrzeit → ganztägig
      if (!RegExp(r'\d[:.]\d{2}(?!\.)|\buhr\b|^in ', caseSensitive: false).hasMatch(raw) ||
          RegExp(r'^\d{1,2}\.\d{1,2}\.(\d{2,4})?$').hasMatch(raw)) {
        throw const FormatException('Datum');
      }
      begin = parseWhen(raw, now) ?? (throw const FormatException('leer'));
    } on FormatException {
      try {
        begin = parseDayRange(raw, 1, now).$1;
        allDay = true;
      } on ToolException {
        throw ToolException('Beginn nicht verstanden: "$raw". Format z. B. "2026-11-21 14:00".');
      }
    }
    final mins = (int.tryParse('${args['duration_minutes'] ?? 60}') ?? 60).clamp(5, 24 * 60);
    final end = allDay ? begin.add(const Duration(days: 1)) : begin.add(Duration(minutes: mins));
    final e = CalendarEvent(title, begin, end,
        allDay: allDay, location: (args['location'] ?? '').toString(), notes: (args['notes'] ?? '').toString());
    await device.calendarInsert(e);
    return 'Kalender geöffnet mit dem Termin: ${formatEvent(e)}. Der Nutzer bestätigt dort mit Speichern.';
  }
}

/// Eine Änderung aus einer Zeile „<Termin> -> <neuer Zeitpunkt | absagen>“.
class CalendarChangeRequest {
  CalendarChangeRequest(this.what, this.to);
  final String what;
  final String to;
  bool get cancel => RegExp(r'^(absag\w*|abgesagt|lösch\w*|streich\w*|entfern\w*|storn\w*|cancel\w*|delete|weg)$', caseSensitive: false)
      .hasMatch(to.trim());

  /// „Zahnarzt morgen -> Freitag 10:00“, „Abendessen => absagen“, „Zahnarzt: auf 16:00“
  static List<CalendarChangeRequest> parse(String raw) => [
        for (final line in raw.split(RegExp(r'\n|;')))
          if (RegExp(r'\s*(->|=>|→|:\s*(auf|nach|um)\b)\s*').hasMatch(line))
            () {
              final m = RegExp(r'\s*(->|=>|→|:\s*(?:auf|nach|um)\b)\s*').firstMatch(line)!;
              return CalendarChangeRequest(line.substring(0, m.start).trim(), line.substring(m.end).trim());
            }()
      ].where((c) => c.what.isNotEmpty && c.to.isNotEmpty).toList();
}

final _dayWord = RegExp(r'\b(heute|morgen|übermorgen|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.(?:\d{2,4})?)\b',
    caseSensitive: false);

/// Passenden Termin finden: Wörter aus dem Titel, optional ein Tag („Zahnarzt morgen“).
CalendarEvent? matchEvent(String what, List<CalendarEvent> events, DateTime now) {
  var pool = events;
  final day = _dayWord.firstMatch(what);
  if (day != null) {
    try {
      final (from, to) = parseDayRange(day.group(0)!, 1, now);
      pool = [for (final e in events) if (e.begin.isBefore(to) && e.end.isAfter(from)) e];
    } on ToolException {
      // Tag nicht lesbar → alle
    }
  }
  final words = what.toLowerCase().replaceAll(_dayWord, ' ').split(RegExp(r'[^\p{L}\d]+', unicode: true)).where((w) => w.length >= 3).toSet()
    ..removeAll(const {'termin', 'den', 'die', 'das', 'mit', 'beim', 'bei', 'vom', 'von', 'und', 'uhr', 'mein', 'meinen'});
  CalendarEvent? best;
  var bestScore = 0;
  for (final e in pool) {
    final t = e.title.toLowerCase();
    var score = 0;
    for (final w in words) {
      if (t.contains(w) || (w.length >= 5 && t.contains(w.substring(0, w.length - 1)))) score += 10;
    }
    if (score > bestScore || (score == bestScore && score > 0 && best != null && e.begin.isBefore(best.begin) && e.begin.isAfter(now))) {
      best = e;
      bestScore = score;
    }
  }
  return bestScore > 0 ? best : (pool.length == 1 && words.isEmpty ? pool.first : null);
}

/// Neuer Beginn: „16:00“ (gleicher Tag), „Freitag 10:00“, „morgen 9“, „21.12. 18:00“, „in 2 Stunden“.
DateTime? newBeginFor(String to, CalendarEvent e, DateTime now) {
  final s = to.trim().toLowerCase().replaceAll(RegExp(r'^(auf|nach|um)\s+'), '');
  final timeOnly = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?\s*(uhr)?$').firstMatch(s);
  if (timeOnly != null) {
    return DateTime(e.begin.year, e.begin.month, e.begin.day, int.parse(timeOnly.group(1)!), int.parse(timeOnly.group(2) ?? '0'));
  }
  final day = _dayWord.firstMatch(s);
  if (day != null) {
    final rest = s.replaceFirst(day.group(0)!, '').replaceAll(RegExp(r'\b(um|uhr)\b'), '').trim();
    try {
      final d = parseDayRange(day.group(0)!, 1, now).$1;
      final tm = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?$').firstMatch(rest);
      if (tm != null) return DateTime(d.year, d.month, d.day, int.parse(tm.group(1)!), int.parse(tm.group(2) ?? '0'));
      if (rest.isEmpty) return DateTime(d.year, d.month, d.day, e.begin.hour, e.begin.minute);
    } on ToolException {
      // weiter unten versuchen
    }
  }
  try {
    return parseWhen(s, now);
  } on FormatException {
    return null;
  }
}

class CalendarChangeTool extends _DeviceTool {
  CalendarChangeTool(super.device, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  @override
  String get name => 'calendar_change';
  @override
  String get title => 'Termine verschieben oder absagen';
  @override
  String get keywords => 'verschieben verlegen absagen streichen löschen später früher umplanen';
  @override
  String get description => 'Verschiebt oder sagt einen oder mehrere bestehende Termine ab – in einem Aufruf. '
      'changes: eine Zeile je Termin, Form "<Titel und evtl. Tag> -> <neuer Zeitpunkt>" oder "<Titel> -> absagen", '
      'z. B. "Zahnarzt morgen -> Freitag 10:00" und "Abendessen Freitag -> absagen". '
      'Nur Uhrzeit ("-> 16:00") = gleicher Tag. Der Nutzer bestätigt alle Änderungen auf einmal.';
  @override
  List<ToolParam> get params => const [
        ToolParam('changes', ParamType.string, 'Änderungen, eine je Zeile: "Termin -> neuer Zeitpunkt" oder "Termin -> absagen"'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final reqs = CalendarChangeRequest.parse((args['changes'] ?? '').toString());
    if (reqs.isEmpty) {
      throw ToolException('changes leer oder ohne "->". Beispiel: "Zahnarzt morgen -> Freitag 10:00" bzw. "Abendessen -> absagen".');
    }
    final now = _clock();
    final events = await device.calendarList(DateTime(now.year, now.month, now.day - 1), now.add(const Duration(days: 60)));
    final plan = <(CalendarEvent, DateTime?, bool)>[];
    final problems = <String>[];
    for (final r in reqs) {
      final e = matchEvent(r.what, events, now);
      if (e == null) {
        problems.add('„${r.what}“: kein passender Termin in den nächsten 60 Tagen');
        continue;
      }
      if (r.cancel) {
        plan.add((e, null, true));
        continue;
      }
      final nb = newBeginFor(r.to, e, now);
      if (nb == null) {
        problems.add('„${r.what}“: neuer Zeitpunkt „${r.to}“ nicht verstanden');
        continue;
      }
      plan.add((e, nb, false));
    }
    if (plan.isEmpty) throw ToolException(problems.join('\n'));
    String line((CalendarEvent, DateTime?, bool) p) {
      final (e, nb, del) = p;
      if (del) return '✕ ${formatEvent(e)} – absagen';
      final ne = CalendarEvent(e.title, nb!, nb.add(e.end.difference(e.begin)), allDay: e.allDay, location: e.location);
      return '→ ${formatEvent(e)}  ⇒  ${formatEvent(ne)}';
    }

    final ok = await device.confirm(
        plan.length == 1 ? 'Termin ändern?' : '${plan.length} Termine ändern?',
        [for (final p in plan) line(p), if (problems.isNotEmpty) '\nNicht gefunden: ${problems.join('; ')}'].join('\n'));
    if (!ok) return 'Der Nutzer hat die Änderungen nicht bestätigt – nichts geändert.';
    final done = <String>[];
    final failed = <String>[];
    for (final p in plan) {
      final (e, nb, del) = p;
      try {
        await device.calendarChange(e, newBegin: nb, newEnd: nb?.add(e.end.difference(e.begin)), delete: del);
        done.add(line(p));
      } catch (err) {
        failed.add('${formatEvent(e)}: ${err is ToolException ? err.message : err}');
      }
    }
    return [
      if (done.isNotEmpty) 'Geändert:\n${done.join('\n')}',
      if (failed.isNotEmpty) 'Nicht geändert:\n${failed.join('\n')}',
      if (problems.isNotEmpty) 'Nicht gefunden:\n${problems.join('\n')}',
    ].join('\n\n');
  }
}

class CalendarListTool extends _DeviceTool {
  CalendarListTool(super.device, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  @override
  String get name => 'calendar_list';
  @override
  String get title => 'Termine abrufen';
  @override
  String get description => 'Liest die Termine aus dem Kalender des Geräts. day: "heute", "morgen", "Freitag", '
      '"2026-11-21", "diese Woche".';
  @override
  List<ToolParam> get params => const [
        ToolParam('day', ParamType.string, 'Tag (Standard heute)'),
        ToolParam('days', ParamType.integer, 'Anzahl Tage ab day (Standard 1)'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final days = int.tryParse('${args['days'] ?? 1}') ?? 1;
    final (from, to) = parseDayRange((args['day'] ?? '').toString(), days, _clock());
    final list = await device.calendarList(from, to);
    final span = to.difference(from).inDays <= 1
        ? '${_wd[from.weekday - 1]}, ${from.day}.${from.month}.'
        : '${from.day}.${from.month}. bis ${to.subtract(const Duration(days: 1)).day}.${to.subtract(const Duration(days: 1)).month}.';
    // Wenige Treffer: prüfen, ob Kalender fehlen/nicht synchronisiert sind (Hinweis nur bei Problemen)
    var info = '';
    if (list.length < 5) {
      try {
        info = await device.calendarInfo();
      } catch (_) {}
    }
    if (list.isEmpty) return 'Keine Termine ($span).${info.isEmpty ? '' : '\n$info'}';
    return 'Termine $span (Quelle: Kalender des Geräts):\n${list.map((e) => '- ${formatEvent(e)}').join('\n')}'
        '${info.isEmpty ? '' : '\n$info'}';
  }
}

// ------------------------------------------------------------ Dateien (Mac)

class FileSearchTool extends _DeviceTool {
  FileSearchTool(super.device);
  @override
  String get name => 'file_search';
  @override
  String get title => 'Dateien suchen';
  @override
  String get description => 'Sucht Dateien nach Namen in den freigegebenen Ordnern des Macs.';
  @override
  List<ToolParam> get params => const [
        ToolParam('query', ParamType.string, 'Wörter im Dateinamen (leer = alle)'),
        ToolParam('ext', ParamType.string, 'Dateityp, z. B. "pdf" (optional)'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final hits = await device.fileSearch((args['query'] ?? '').toString(), (args['ext'] ?? '').toString());
    if (hits.isEmpty) return 'Nichts gefunden.';
    return [
      for (final h in hits.take(40))
        '- ${h.path}${h.isDir ? ' (Ordner)' : ' (${(h.size / 1024).ceil()} KB${h.modified == null ? '' : ', ${h.modified!.day}.${h.modified!.month}.${h.modified!.year}'})'}',
    ].join('\n');
  }
}

class FileRenameTool extends _DeviceTool {
  FileRenameTool(super.device);
  @override
  String get name => 'file_rename';
  @override
  String get title => 'Datei umbenennen';
  @override
  String get description => 'Benennt eine Datei um (nur nach Bestätigung durch den Nutzer). path: voller Pfad aus file_search.';
  @override
  List<ToolParam> get params => const [
        ToolParam('path', ParamType.string, 'Voller Pfad'),
        ToolParam('new_name', ParamType.string, 'Neuer Dateiname inkl. Endung'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final path = (args['path'] ?? '').toString();
    final name = (args['new_name'] ?? '').toString().trim();
    if (path.isEmpty || name.isEmpty) throw ToolException('path und new_name nötig');
    final old = path.split('/').last;
    if (!await device.confirm('Datei umbenennen?', '„$old“\n→ „$name“')) return 'Der Nutzer hat das Umbenennen abgelehnt.';
    final p = await device.fileRename(path, name);
    return 'Umbenannt: $p';
  }
}

class FileMoveTool extends _DeviceTool {
  FileMoveTool(super.device);
  @override
  String get name => 'file_move';
  @override
  String get title => 'Datei verschieben';
  @override
  String get description => 'Verschiebt eine Datei in einen Ordner (wird angelegt, falls nötig) – nur nach Bestätigung. '
      'Zum Sortieren mehrerer Dateien: erst file_search, dann je Datei file_move.';
  @override
  List<ToolParam> get params => const [
        ToolParam('path', ParamType.string, 'Voller Pfad der Datei'),
        ToolParam('folder', ParamType.string, 'Voller Pfad des Zielordners'),
      ];
  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final path = (args['path'] ?? '').toString();
    final folder = (args['folder'] ?? '').toString();
    if (path.isEmpty || folder.isEmpty) throw ToolException('path und folder nötig');
    // Vorher/Nachher mit dem Ordner, sonst sieht man nicht, was sich ändert
    final parts = path.split('/'), file = parts.last;
    final from = parts.length > 1 ? parts[parts.length - 2] : '';
    final to = folder.split('/').where((x) => x.isNotEmpty).lastOrNull ?? folder;
    if (!await device.confirm('Datei verschieben?', '→ $from/$file  ⇒  $to/$file\n$folder')) {
      return 'Der Nutzer hat das Verschieben abgelehnt.';
    }
    final p = await device.fileMove(path, folder);
    return 'Verschoben nach: $p';
  }
}
