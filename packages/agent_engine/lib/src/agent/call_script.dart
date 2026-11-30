// Anruf-Assistent: Der Agent führt ein Telefonat für den Nutzer (z. B. Termin vereinbaren).
//
// Hier liegt nur die reine Logik (Auftrag, Systemprompt, Begrüßung, Ergebnis-Marker) –
// Mikrofon, Spracherkennung und Stimme steuert die App.

import 'device_tools.dart' show CalendarEvent;

/// Was der Agent am Telefon erreichen soll – vom Nutzer vorher bestätigt.
class CallBrief {
  CallBrief({
    this.who = '',
    this.number = '',
    this.goal = '',
    this.windows = '',
    this.myName = '',
    this.details = '',
    this.durationMinutes = 30,
    this.flexible = true,
  });

  /// Auch Zeiten außerhalb von [windows] annehmen, wenn der Kalender dann frei ist.
  bool flexible;

  /// Wen anrufen (z. B. „Friseur Haarmonie“)
  String who;
  String number;

  /// Worum es geht (z. B. „Termin zum Haareschneiden“)
  String goal;

  /// Wann es passt (freier Text, z. B. „Di oder Do ab 16 Uhr, nicht vor dem 5.12.“)
  String windows;

  /// In wessen Auftrag (Name, den der Agent nennt)
  String myName;

  /// Was der Agent zusätzlich sagen darf (Versicherung, Rückrufnummer …)
  String details;

  /// Erwartete Dauer des Termins (für den Kalender, falls am Telefon nichts gesagt wird)
  int durationMinutes;

  bool get ready => goal.trim().isNotEmpty && windows.trim().isNotEmpty;

  Map<String, Object?> toJson() => {
        'who': who,
        'number': number,
        'goal': goal,
        'windows': windows,
        'myName': myName,
        'details': details,
        'durationMinutes': durationMinutes,
        'flexible': flexible,
      };

  factory CallBrief.fromJson(Map<String, dynamic> j) => CallBrief(
        who: '${j['who'] ?? ''}',
        number: '${j['number'] ?? ''}',
        goal: '${j['goal'] ?? ''}',
        windows: '${j['windows'] ?? ''}',
        myName: '${j['myName'] ?? ''}',
        details: '${j['details'] ?? ''}',
        durationMinutes: int.tryParse('${j['durationMinutes'] ?? 30}') ?? 30,
        flexible: j['flexible'] != false,
      );
}

const _days = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
String _two(int v) => v.toString().padLeft(2, '0');
String _date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Kalenderblatt der nächsten Tage, damit das Modell „nächsten Dienstag“ richtig zuordnet.
String callCalendarSheet(DateTime now, {int days = 21}) {
  final b = StringBuffer();
  for (var i = 0; i < days; i++) {
    final d = DateTime(now.year, now.month, now.day + i);
    b.write('${_days[d.weekday - 1]} ${d.day}.${d.month}.${d.year} = ${_date(d)}');
    if (i == 0) b.write(' (heute)');
    if (i == 1) b.write(' (morgen)');
    b.writeln();
  }
  return b.toString();
}

/// Freie Zeiten aus dem Kalender: je Werktag die Lücken zwischen [fromHour] und [toHour]
/// (mindestens [minMinutes] lang). Ganztägige Termine blockieren den ganzen Tag.
List<String> freeSlots(List<CalendarEvent> events, DateTime now,
    {int days = 14, int fromHour = 8, int toHour = 18, int minMinutes = 30, bool weekdaysOnly = true}) {
  const wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
  String hm(DateTime d) => '${d.hour}:${_two(d.minute)}';
  final out = <String>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    if (weekdaysOnly && day.weekday > 5) continue;
    var start = DateTime(day.year, day.month, day.day, fromHour);
    final end = DateTime(day.year, day.month, day.day, toHour);
    if (i == 0) {
      // heute: frühestens in zwei Stunden, auf halbe Stunden gerundet
      final soon = now.add(const Duration(hours: 2));
      final r = soon.minute == 0
          ? DateTime(soon.year, soon.month, soon.day, soon.hour)
          : DateTime(soon.year, soon.month, soon.day, soon.hour, soon.minute <= 30 ? 30 : 0).add(Duration(hours: soon.minute > 30 ? 1 : 0));
      if (r.isAfter(start)) start = r;
    }
    if (!start.isBefore(end)) continue;
    final busy = [
      for (final e in events)
        if (e.allDay ? (!e.begin.isAfter(day) && e.end.isAfter(day)) || (e.begin.year == day.year && e.begin.month == day.month && e.begin.day == day.day)
            : e.end.isAfter(start) && e.begin.isBefore(end))
          e.allDay ? (start, end) : (e.begin.isBefore(start) ? start : e.begin, e.end.isAfter(end) ? end : e.end),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final gaps = <String>[];
    var cur = start;
    for (final (b, e) in busy) {
      if (b.difference(cur).inMinutes >= minMinutes) gaps.add('${hm(cur)}–${hm(b)}');
      if (e.isAfter(cur)) cur = e;
    }
    if (end.difference(cur).inMinutes >= minMinutes) gaps.add('${hm(cur)}–${hm(end)}');
    if (gaps.isNotEmpty) out.add('${wd[day.weekday - 1]} ${day.day}.${day.month}.: ${gaps.join(', ')}');
  }
  return out;
}

/// Feste Begrüßung – sofort gesprochen, wenn abgehoben wird (keine Wartezeit aufs Modell).
/// Stellt sich als KI vor (Transparenzpflicht, Art. 50 KI-Verordnung).
String callGreeting(CallBrief b, {bool english = false}) {
  final name = b.myName.trim();
  if (english) {
    return name.isEmpty
        ? 'Hello, this is an AI assistant calling on behalf of a customer.'
        : 'Hello, this is an AI assistant calling on behalf of $name.';
  }
  return name.isEmpty
      ? 'Grüß Gott, hier spricht ein KI-Assistent im Auftrag eines Kunden.'
      : 'Grüß Gott, hier spricht ein KI-Assistent. Ich rufe im Auftrag von $name an.';
}

/// Systemprompt fürs Telefonat. [busy] = belegte Zeiten aus dem Kalender des Nutzers.
String callSystemPrompt(CallBrief b, DateTime now, {List<String> busy = const [], List<String> free = const []}) {
  final name = b.myName.trim().isEmpty ? 'deinem Auftraggeber' : b.myName.trim();
  final who = b.who.trim().isEmpty ? 'dem Gegenüber' : b.who.trim();
  return '''Du bist ein KI-Assistent und telefonierst gerade im Auftrag von $name mit $who.
Du hast dich bereits als KI-Assistent vorgestellt. Gib dich nie als Mensch aus.

AUFTRAG: ${b.goal.trim()}
WUNSCHZEIT: ${b.windows.trim().isEmpty ? 'keine Vorgabe – jede Zeit, die laut Kalender frei ist' : b.windows.trim()}
${b.details.trim().isEmpty ? '' : 'DAS DARFST DU ANGEBEN: ${b.details.trim()}\n'}${busy.isEmpty ? '' : 'SCHON BELEGT (nie zusagen): ${busy.join('; ')}\n'}${free.isEmpty ? '' : 'FREI LAUT KALENDER:\n${free.join('\n')}\n'}
Heute ist ${_days[now.weekday - 1]}, ${now.day}.${now.month}.${now.year}, ${_two(now.hour)}:${_two(now.minute)} Uhr.
Kalender:
${callCalendarSheet(now)}
SO TELEFONIERST DU:
- Sprich kurz und freundlich wie am Telefon: höchstens zwei kurze Sätze, keine Listen, kein Markdown.
- Antworte nur auf das, was das Gegenüber wirklich gesagt hat. Erfinde nie seine Antworten und führe das Gespräch nicht allein weiter.
- Stell immer nur eine Frage und warte dann auf die Antwort.
${b.flexible ? '''- Die Wunschzeit ist eine Vorliebe, keine harte Grenze. Bietet das Gegenüber etwas anderes an, nimm es, wenn es laut Kalender frei ist${free.isEmpty ? ' und nicht belegt ist' : ''}. Hart ist nur: nie eine belegte Zeit.
- Hat das Gegenüber feste Zeitfenster oder Slots, wähle einen der angebotenen – bestehe nicht auf einer genauen Uhrzeit.
- Passt nichts Angebotenes, schlag selbst eine freie Zeit aus dem Kalender vor.''' : '- Sag nur einen Termin zu, der in der Wunschzeit liegt. Passt ein Vorschlag nicht, frag nach einer anderen Zeit im passenden Rahmen.'}
- Wiederhole nie denselben Vorschlag oder dieselbe Frage. Dreht sich das Gespräch im Kreis, nimm den nächsten passenden Vorschlag des Gegenübers an oder beende höflich.
- Ein Termin ist erst vereinbart, wenn das Gegenüber ihn ausdrücklich bestätigt hat (z. B. „Ja, passt, ist eingetragen“). Vorher ist es nur ein Vorschlag.
- Nach der Bestätigung: Termin mit Wochentag, Datum und Uhrzeit wiederholen und fragen, ob noch etwas gebraucht wird.
- Verabschiede dich erst, wenn das Gegenüber nichts mehr braucht oder sich selbst verabschiedet.
- Gib keine Daten weiter, die oben nicht stehen. Fragt man nach etwas Unbekanntem (z. B. Geburtsdatum, Versicherungsnummer), sag: „Das muss ich mit $name klären.“
- Stimme keinen Kosten, Verträgen, Zahlungen oder Bedingungen zu, die nicht im Auftrag stehen.
- Bist du bei einer Bandansage, Warteschleife oder Mailbox, oder versteht man dich nicht: höflich beenden.

ERGEBNIS (wird nicht vorgelesen, nur am Ende deiner Antwort, in eigener Zeile):
- Erst NACH der ausdrücklichen Bestätigung durch das Gegenüber: [[TERMIN JJJJ-MM-TT HH:MM | Dauer in Minuten | Ort | Notiz]]
- Steht fest, dass es keinen Termin gibt: [[KEIN_TERMIN Grund]]
- Erst wenn ihr euch beide verabschiedet habt: [[AUFLEGEN]]''';
}

/// Was das Modell als Ergebnis gemeldet hat.
class CallOutcome {
  CallOutcome({this.begin, this.minutes = 0, this.place = '', this.note = '', this.failure = ''});
  final DateTime? begin;
  final int minutes;
  final String place;
  final String note;

  /// Grund, wenn kein Termin zustande kam
  final String failure;

  bool get booked => begin != null;

  @override
  String toString() => booked
      ? 'Termin ${_date(begin!)} ${_two(begin!.hour)}:${_two(begin!.minute)}${minutes > 0 ? ' ($minutes min)' : ''}${place.isEmpty ? '' : ' · $place'}${note.isEmpty ? '' : ' · $note'}'
      : 'kein Termin${failure.isEmpty ? '' : ': $failure'}';
}

/// Antwort des Modells zerlegt: Gesagtes (ohne Marker), Ergebnis, Auflegen.
class CallReply {
  CallReply(this.spoken, this.outcome, this.hangUp);
  final String spoken;
  final CallOutcome? outcome;
  final bool hangUp;
}

final _marker = RegExp(r'\[\[\s*(TERMIN|KEIN_TERMIN|AUFLEGEN)\b([^\]]*)\]\]', caseSensitive: false);

/// Marker entfernen und auswerten. Unvollständige Marker am Ende (beim Streamen) werden abgeschnitten.
CallReply parseCallReply(String raw) {
  CallOutcome? outcome;
  var hangUp = false;
  for (final m in _marker.allMatches(raw)) {
    final kind = m.group(1)!.toUpperCase();
    final body = m.group(2)!.trim();
    switch (kind) {
      case 'AUFLEGEN':
        hangUp = true;
      case 'KEIN_TERMIN':
        outcome ??= CallOutcome(failure: body);
      case 'TERMIN':
        final parts = body.split('|').map((s) => s.trim()).toList();
        final dt = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2})[:.](\d{2})').firstMatch(parts.first);
        if (dt != null) {
          final begin = DateTime(int.parse(dt.group(1)!), int.parse(dt.group(2)!), int.parse(dt.group(3)!),
              int.parse(dt.group(4)!), int.parse(dt.group(5)!));
          outcome = CallOutcome(
            begin: begin,
            minutes: parts.length > 1 ? (int.tryParse(RegExp(r'\d+').firstMatch(parts[1])?.group(0) ?? '') ?? 0) : 0,
            place: parts.length > 2 ? parts[2] : '',
            note: parts.length > 3 ? parts.sublist(3).join(' | ') : '',
          );
        }
    }
  }
  var spoken = raw.replaceAll(_marker, '');
  // angefangener Marker beim Streamen („[[TER…“) nicht vorlesen
  final open = spoken.lastIndexOf('[[');
  if (open >= 0 && !spoken.substring(open).contains(']]')) spoken = spoken.substring(0, open);
  if (spoken.endsWith('[')) spoken = spoken.substring(0, spoken.length - 1);
  spoken = spoken.replaceAll(RegExp(r'[*_#`]'), '').replaceAll(RegExp(r'[ \t]+\n'), '\n').trim();
  return CallReply(spoken, outcome, hangUp);
}

/// Klingt der Wunsch nach „ruf an und vereinbare einen Termin“? Liefert einen vorausgefüllten Auftrag.
CallBrief? parseCallRequest(String text) {
  final t = text.trim();
  final low = t.toLowerCase();
  final call = RegExp(r'\b(ruf|rufe|anrufen|telefonier\w*|call)\b').hasMatch(low);
  // auch Zusammensetzungen: Friseurtermin, Arzttermin, Tischreservierung
  final book = RegExp(r'termin|reservier|\bbuch\w*|vereinbar|ausmach|\bappointment|\bbook|\breserv').hasMatch(low);
  if (!call || !book) return null;
  // „ruf (beim|bei|die|den) X an“ → X
  var who = '';
  final m = RegExp(r'\bruf[e]?\s+(?:bitte\s+)?(?:mal\s+)?(?:beim|bei der|bei dem|bei|die|den|das|in der|im)?\s*(.+?)\s+an\b', caseSensitive: false).firstMatch(t);
  if (m != null) who = m.group(1)!.trim();
  final m2 = RegExp(r'\bcall\s+(?:the\s+)?(.+?)\s+(?:and|to)\b', caseSensitive: false).firstMatch(t);
  if (who.isEmpty && m2 != null) who = m2.group(1)!.trim();
  // Zeitwunsch: alles nach „(am|für|nächste|zwischen|ab) …“
  var windows = '';
  final w = RegExp(r'\b((?:am|für|nächste[nrs]?|diese[nrs]?|zwischen|ab|vor|nach|morgen|übermorgen|montag|dienstag|mittwoch|donnerstag|freitag|samstag)\b.*)$',
          caseSensitive: false)
      .firstMatch(t.split(RegExp(r'\b(und|,)\s*(mach|vereinbar|buch|reservier)', caseSensitive: false)).last);
  if (w != null && RegExp(r'\d|morgen|tag\b|woche|uhr|früh|abend|nachmittag|vormittag', caseSensitive: false).hasMatch(w.group(1)!)) {
    windows = w.group(1)!.replaceAll(RegExp(r'[.!?]+$'), '').trim();
  }
  final goal = RegExp(r'termin', caseSensitive: false).hasMatch(low)
      ? 'Einen Termin vereinbaren${who.isEmpty ? '' : ' bei $who'}'
      : t;
  return CallBrief(who: who, goal: goal, windows: windows);
}
