// Sofortbefehle: kurze, eindeutige Bitten, die Belvin ohne Sprachmodell erledigt – Uhrzeit, Datum, Timer,
// Erinnerung, Musik steuern, freigegebene App oder einen Bereich in Belvin öffnen.
// Grundsatz: nur, was der ganze Satz eindeutig sagt. Bleibt ein Wort übrig oder ist etwas mehrdeutig
// („an den Termin morgen um 8“ – Zeit des Termins oder der Erinnerung?), kommt null und das Modell entscheidet.

import 'device_tools.dart' show CalendarEvent;

enum InstantKind { time, date, week, timer, remind, media, openApp, play, openPage, numbers, clickNumber }

class InstantCommand {
  const InstantCommand(this.kind, {this.arg = '', this.app = '', this.at, this.duration});
  final InstantKind kind;

  /// timer/remind: woran · media: pause | abspielen | weiter | zurueck · play: was · openPage: Bereich ·
  /// numbers: zeigen | ausblenden · clickNumber: die Nummer
  final String arg;

  /// openApp/play: Name der App, wie gesagt
  final String app;
  final DateTime? at;
  final Duration? duration;

  @override
  String toString() => '${kind.name}(${[arg, app, if (at != null) '$at', if (duration != null) '$duration'].where((x) => x.isNotEmpty).join(', ')})';
}

const _numbers = <String, int>{
  'ein': 1, 'eine': 1, 'einer': 1, 'einen': 1, 'einem': 1, 'zwei': 2, 'drei': 3, 'vier': 4, 'fünf': 5, 'sechs': 6, 'sieben': 7, 'acht': 8,
  'neun': 9, 'zehn': 10, 'elf': 11, 'zwölf': 12, 'fünfzehn': 15, 'zwanzig': 20, 'fünfundzwanzig': 25, 'dreißig': 30, 'vierzig': 40,
  'fünfundvierzig': 45, 'fünfzig': 50, 'sechzig': 60, 'neunzig': 90,
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
  'eleven': 11, 'twelve': 12, 'fifteen': 15, 'twenty': 20, 'thirty': 30, 'forty': 40, 'forty-five': 45, 'fifty': 50, 'sixty': 60, 'ninety': 90,
};

final _num = '(?:\\d+(?:[.,]\\d+)?|${(_numbers.keys.toList()..sort((a, b) => b.length - a.length)).join('|')})';
const _unit = r'(?:sekunden?|sek|minuten?|min|stunden?|std|seconds?|secs?|minutes?|mins?|hours?|hrs?|h)';
final _special = r'(?:(?:einer?|ne) halben? stunde|(?:einer?|ne) viertelstunde|(?:einer?|ne) dreiviertelstunde|(?:anderthalb|eineinhalb) stunden|half an hour|an hour and a half)';
final _durPart = '$_num[ -]?$_unit\\b';

/// Dauer als Muster („10 Minuten“, „eine Stunde und 20 Minuten“, „half an hour“).
final _dur = '(?:$_special|$_durPart(?:(?: und | and | )$_durPart)?)';

/// Dauer aus dem Text – null, wenn nicht der ganze Text eine Dauer ist.
Duration? parseDuration(String raw) {
  final s = raw.trim().toLowerCase();
  if (!RegExp('^$_dur\$').hasMatch(s)) return null;
  if (s.contains('dreiviertelstunde')) return const Duration(minutes: 45);
  if (s.contains('viertelstunde')) return const Duration(minutes: 15);
  if (RegExp(r'anderthalb|eineinhalb|hour and a half').hasMatch(s)) return const Duration(minutes: 90);
  if (RegExp(r'halben? stunde|half an hour').hasMatch(s)) return const Duration(minutes: 30);
  var secs = 0.0;
  for (final m in RegExp('($_num)[ -]?($_unit)\\b').allMatches(s)) {
    final n = m.group(1)!, u = m.group(2)!;
    final v = _numbers[n]?.toDouble() ?? double.parse(n.replaceAll(',', '.'));
    secs += v * (u.startsWith('s') && !u.startsWith('st') ? 1 : (u.startsWith('m') ? 60 : 3600));
  }
  return secs <= 0 ? null : Duration(seconds: secs.round());
}

const _days = ['montag', 'dienstag', 'mittwoch', 'donnerstag', 'freitag', 'samstag', 'sonntag'];
const _daysEn = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
final _dayPat = '(?:heute|morgen|übermorgen|(?:am )?(?:${_days.join('|')})|today|tomorrow|(?:on )?(?:${_daysEn.join('|')}))';
const _clockDe = r'um \d{1,2}(?:[:.]\d{2}(?: ?uhr)?| ?uhr(?: \d{1,2})?)?(?![\d.:])';
const _clockEn = r'at \d{1,2}(?::\d{2})?(?: ?(?:am|pm|a\.m\.|p\.m\.))?(?![\d.:])';
final _whenPat = '(?:in $_dur|(?:$_dayPat )?(?:$_clockDe|$_clockEn)(?: $_dayPat)?)';

/// Zeitpunkt aus „in 20 Minuten“, „morgen um 8:30“, „am Freitag um 9 Uhr“, „at 6 pm tomorrow“ – null, wenn unklar oder vorbei.
DateTime? parseInstantWhen(String raw, DateTime now) {
  final s = raw.trim().toLowerCase();
  if (s.startsWith('in ')) {
    final d = parseDuration(s.substring(3));
    return d == null ? null : now.add(d);
  }
  final c = RegExp(r'\b(um|at) (\d{1,2})(?:(?:[:.](\d{2}))(?: ?uhr)?| ?uhr(?: (\d{1,2}))?)?(?: ?(am|pm|a\.m\.|p\.m\.))?').firstMatch(s);
  if (c == null) return null;
  var h = int.parse(c.group(2)!);
  final min = int.parse(c.group(3) ?? c.group(4) ?? '0');
  final half = c.group(1) == 'at' ? c.group(5)?.replaceAll('.', '') : null;
  // „um 9 am Freitag“: „am“ ist hier kein englisches a.m.
  if (c.group(1) == 'at' && half == null && h <= 12) return null; // „at 8“ ist zweideutig
  if (half != null) {
    if (h < 1 || h > 12) return null;
    h = h % 12 + (half == 'pm' ? 12 : 0);
  }
  if (h > 23 || min > 59) return null;
  int? add;
  final rest = s.replaceRange(c.start, c.end, ' ');
  if (RegExp(r'übermorgen').hasMatch(rest)) {
    add = 2;
  } else if (RegExp(r'\b(morgen|tomorrow)\b').hasMatch(rest)) {
    add = 1;
  } else if (RegExp(r'\b(heute|today)\b').hasMatch(rest)) {
    add = 0;
  } else {
    for (var i = 0; i < 7; i++) {
      if (rest.contains(_days[i]) || rest.contains(_daysEn[i])) {
        add = (i + 1 - now.weekday) % 7;
        if (add == 0 && !DateTime(now.year, now.month, now.day, h, min).isAfter(now)) add = 7;
      }
    }
  }
  var at = DateTime(now.year, now.month, now.day + (add ?? 0), h, min);
  if (add == null && !at.isAfter(now)) at = DateTime(now.year, now.month, now.day + 1, h, min);
  return at.isAfter(now) ? at : null;
}

const _pages = <String, List<String>>{
  'settings': ['einstellungen', 'settings'],
  'skills': ['skills', 'skill-liste'],
  'extensions': ['extensions', 'erweiterungen'],
  'inbox': ['benachrichtigungen', 'mitteilungen', 'notifications'],
  'knowledge': ['wissen', 'wissen & gedächtnis', 'gedächtnis', 'wissensnetz', 'knowledge', 'memory'],
  'tasks': ['geplante aufgaben', 'geplanten aufgaben', 'scheduled tasks'],
  'flows': ['abläufe', 'flows'],
  'watch': ['beobachtungen', 'watchlist'],
  'activity': ['aktivitäten', 'aktivität', 'activity'],
  'analytics': ['auswertung', 'analytics'],
  'help': ['hilfe', 'help'],
};

const _media = <String, String>{
  'pause': r'(?:die )?(?:musik|wiedergabe|playlist) (?:aus|stopp?|stoppen|pause|pausieren|anhalten)|(?:pausier|pausiere|stopp|stoppe) (?:die )?(?:musik|wiedergabe|playlist)|'
      r'(?:mach|schalt) (?:die )?musik aus|halt (?:die )?musik an|(?:pause|stop) (?:the )?(?:music|playback|song)|(?:turn|switch) (?:the )?music off|(?:turn|switch) off (?:the )?music',
  'abspielen': r'(?:die )?musik (?:wieder an|weiter|fortsetzen|weiterspielen)|(?:spiel|spiele) (?:die )?musik weiter|mach (?:die )?musik (?:wieder )?an|resume (?:the )?(?:music|playback)',
  'weiter': r'nächste[rsn]? (?:lied|titel|song|track)|(?:das )?(?:lied|song|titel) überspringen|überspring(?:e)? (?:das|den) (?:lied|song|titel)|ein lied weiter|next (?:song|track)|skip (?:this |the )?(?:song|track)',
  'zurueck': r'(?:vorherige[rsn]?|voriges|voriger) (?:lied|titel|song|track)|ein lied zurück|previous (?:song|track)',
};

final _repeat = RegExp(r'\b(jede[nrsm]?|täglich|wöchentlich|monatlich|immer|every|daily|weekly|monthly|always|werktags)\b', caseSensitive: false);
final _appointment = RegExp(r'termin|meeting|besprechung|treffen|flug|zug\b|konzert|appointment|flight|train|arzt|dentist|geburtstag|birthday', caseSensitive: false);

/// Weitere Zeitangaben im Text der Erinnerung – dann ist unklar, welche gilt.
final _moreTime = RegExp(
    '\\d{1,2}\\.\\d{1,2}|\\b(?:$_dayPat|früh|abends?|vormittags?|nachmittags?|mittags?|morgens|nachts|wochen?|week|tonight|morning|evening|${_monthsDe.join('|')}|${_monthsEn.join('|')})\\b|$_whenPat',
    caseSensitive: false);

/// Erkennt einen Sofortbefehl. [appNames]: freigegebene Apps – nur die lassen sich öffnen.
/// [name]: Name des Agenten („Belvin, wie spät ist es?“).
InstantCommand? parseInstant(String input, {DateTime? now, List<String> appNames = const [], String name = ''}) {
  final at0 = now ?? DateTime.now();
  final raw = input.trim();
  if (raw.isEmpty || raw.length > 110 || raw.contains('\n') || raw.startsWith('/')) return null;
  // Höflichkeit und Satzzeichen am Rand zählen nicht
  final t = raw
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp('^(?:(?:hey|hallo|hi|ok|okay|bitte|please|so|also|na${name.trim().isEmpty ? '' : '|${RegExp.escape(name.trim())}'})[, ]+)+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'[\s,]*(?:bitte|danke|please|thanks)?[\s.!?]*$', caseSensitive: false), '')
      .replaceAll(RegExp(r' (?:bitte|please)(?= )', caseSensitive: false), '')
      .trim();
  if (t.isEmpty) return null;
  final l = t.toLowerCase();
  bool full(String p) => RegExp('^(?:$p)\$').hasMatch(l);
  RegExpMatch? m(String p) => RegExp('^(?:$p)\$', caseSensitive: false).firstMatch(t);

  // ---- Uhrzeit, Datum
  if (full(r"(?:sag mir (?:mal )?)?(?:wie sp[äa]t (?:ist es|haben wir(?: es)?|es ist)|wie ?viel uhr (?:ist es|haben wir|es ist)|(?:die )?uhrzeit)(?: (?:jetzt|gerade|eigentlich|denn))*|"
      r"what time is it(?: now)?|what(?:'|’)?s the time|what is the time")) {
    return const InstantCommand(InstantKind.time);
  }
  if (full(r"(?:welche[rsn]? (?:wochen)?tag|welches datum|den wievielten|der wievielte) (?:ist|haben wir)(?: (?:heute|denn))*|"
      r"what day is (?:it(?: today)?|today)|what(?:'|’)?s (?:the date(?: today)?|today(?:'|’)?s date)|what is (?:the date(?: today)?|today(?:'|’)?s date)")) {
    return const InstantCommand(InstantKind.date);
  }
  if (full(r'(?:welche|in welcher) (?:kalender)?woche (?:ist|haben wir|sind wir)(?: (?:heute|gerade|jetzt))*|welche kw (?:ist|haben wir)(?: (?:heute|gerade|jetzt))*')) {
    return const InstantCommand(InstantKind.week);
  }

  // ---- Timer
  final timer = m('(?:(?:stell|stelle|starte|start|mach|setz|setze|set|create)\\s+)?(?:mir )?(?:mal )?(?:einen |den |a |the )?timer (?:auf |für |von |for |of )?($_dur)(?: (?:ein|an))?(?: (?:für|for) (.{2,50}))?') ??
      m('(?:(?:stell|stelle|starte|start|mach|setz|setze|set)\\s+)?(?:mir )?(?:einen |a )?($_dur)[ -]timer(?: (?:für|for) (.{2,50}))?');
  if (timer != null) {
    final d = parseDuration(timer.group(1)!);
    if (d == null || d.inSeconds < 5 || d.inHours > 24) return null;
    return InstantCommand(InstantKind.timer, arg: _thing(timer.group(2) ?? ''), at: at0.add(d), duration: d);
  }

  // ---- Erinnerung
  final rem = m('(?:erinner|erinnere|remind) (?:mich|me) (.+)');
  if (rem != null) {
    if (_repeat.hasMatch(l)) return null;
    final body = rem.group(1)!.replaceFirst(RegExp(r'^(?:bitte|mal|please) ', caseSensitive: false), '');
    const link = r'(?:daran,? dass (?:ich )?|daran,? |an |dass (?:ich )?|to |about |that (?:i )?)';
    // „… morgen um 9 an die Müllabfuhr“
    final a = RegExp('^($_whenPat),? $link(.{2,80})\$', caseSensitive: false).firstMatch(body);
    if (a != null) {
      final at = parseInstantWhen(a.group(1)!, at0);
      if (at == null || _moreTime.hasMatch(a.group(2)!)) return null;
      return InstantCommand(InstantKind.remind, arg: _thing(a.group(2)!), at: at);
    }
    // „… an die Müllabfuhr morgen um 9“
    final b = RegExp('^$link(.{2,80}?),? ($_whenPat)\$', caseSensitive: false).firstMatch(body);
    if (b != null && !_appointment.hasMatch(b.group(1)!)) {
      final what = b.group(1)!;
      if (_moreTime.hasMatch(what)) return null;
      final at = parseInstantWhen(b.group(2)!, at0);
      return at == null ? null : InstantCommand(InstantKind.remind, arg: _thing(what), at: at);
    }
    return null;
  }

  // Ab hier: zusammengesetzte Aufträge gehören dem Modell
  if (RegExp(r'\b(und|dann|danach|and|then|sowie)\b').hasMatch(l)) return null;

  // ---- Nummern an den Knöpfen eines Fensters (Mac)
  if (full(r'(?:zeig|zeige|blende) (?:mir )?(?:mal )?(?:die |alle )?nummern(?: an| ein)?|nummern (?:an)?zeigen|nummern (?:ein(?:blenden)?|an)|show (?:me )?(?:the )?numbers')) {
    return const InstantCommand(InstantKind.numbers, arg: 'zeigen');
  }
  if (full(r'(?:blende |mach )?(?:die )?nummern (?:aus(?:blenden)?|weg)|hide (?:the )?numbers')) {
    return const InstantCommand(InstantKind.numbers, arg: 'ausblenden');
  }
  final hit = m('(?:(?:klick|klicke|drück|drücke|click|press|tap)(?: mal)?(?: auf| on)?(?: die| the)?(?: nummer| nr\\.?| number)?|nummer|number) (\\d{1,2}|[a-zäöüß-]+)(?: (?:klicken|drücken|an))?');
  if (hit != null) {
    final n = numberFrom(hit.group(1)!);
    if (n != null && n > 0) return InstantCommand(InstantKind.clickNumber, arg: '$n');
  }

  // ---- Musik steuern
  for (final e in _media.entries) {
    if (full(e.value)) return InstantCommand(InstantKind.media, arg: e.key);
  }

  String? appOf(String said) {
    final s = said.trim().toLowerCase().replaceFirst(RegExp(r'^(?:die |the )?(?:app )?'), '').replaceFirst(RegExp(r'[ -]app$'), '').trim();
    for (final a in appNames) {
      if (a.trim().toLowerCase() == s) return a;
    }
    return null;
  }

  // ---- „Spiel Weihnachtslieder auf Spotify“
  final play = m(r'(?:spiel|spiele|play) (?:mir |me )?(?:bitte |mal )?(.{2,60}) (?:auf|in|mit|on) ([\wäöüÄÖÜß .+-]{2,30}?)(?: ab)?');
  if (play != null) {
    final a = appOf(play.group(2)!);
    final what = play.group(1)!.trim();
    if (a != null && RegExp(r'^(?:etwas |ein bisschen |some )?(?:musik|music)$', caseSensitive: false).hasMatch(what)) {
      return InstantCommand(InstantKind.media, arg: 'abspielen', app: a);
    }
    if (a != null) return InstantCommand(InstantKind.play, arg: what, app: a);
  }

  // ---- Öffnen: freigegebene App oder Bereich in Belvin
  final open = m(r'(?:öffne|öffnen|starte|open|launch|start|zeig|zeige|show|geh zu|gehe zu|go to) (?:mir |me )?(?:bitte |mal )?(.{2,40})');
  if (open != null) {
    final what = open.group(1)!.toLowerCase();
    final shows = RegExp(r'^(zeig|show|geh|go)').hasMatch(l);
    if (!shows) {
      final a = appOf(what);
      if (a != null) return InstantCommand(InstantKind.openApp, app: a);
    }
    final page = what.replaceFirst(RegExp(r'^(?:die |den |das |meine |deine |the |my |your )'), '').trim();
    for (final e in _pages.entries) {
      if (e.value.contains(page)) return InstantCommand(InstantKind.openPage, arg: e.key);
    }
  }
  return null;
}

const _onesDe = ['', 'ein', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun'];
const _tensDe = ['', '', 'zwanzig', 'dreißig', 'vierzig', 'fünfzig', 'sechzig', 'siebzig', 'achtzig', 'neunzig'];
const _onesEn = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
const _tensEn = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
final _spoken = <String, int>{
  for (var i = 1; i < 10; i++) ...{_onesDe[i]: i, _onesEn[i]: i},
  'eins': 1, 'eine': 1, 'zwo': 2, 'zehn': 10, 'elf': 11, 'zwölf': 12, 'dreizehn': 13, 'vierzehn': 14, 'fünfzehn': 15, 'sechzehn': 16,
  'siebzehn': 17, 'achtzehn': 18, 'neunzehn': 19, 'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15,
  'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
  for (var t = 2; t < 10; t++) ...{
    _tensDe[t]: t * 10,
    _tensEn[t]: t * 10,
    for (var o = 1; o < 10; o++) ...{'${_onesDe[o]}und${_tensDe[t]}': t * 10 + o, '${_tensEn[t]}-${_onesEn[o]}': t * 10 + o},
  },
};

/// Zahl bis 99 aus Ziffern oder einem Zahlwort („17“, „siebzehn“, „forty-seven“).
int? numberFrom(String s) => int.tryParse(s) ?? _spoken[s.trim().toLowerCase()];

/// Kommt genau diese Zahl im Gesagten vor – und keine andere? („Erlauben 47“)
bool heardCode(String text, int code) {
  final t = text.toLowerCase().replaceAllMapped(RegExp('\\b(${_tensEn.skip(2).join('|')}) (${_onesEn.skip(1).join('|')})\\b'), (m) => '${m[1]}-${m[2]}');
  final all = [
    for (final w in t.split(RegExp(r'[^\wäöüß-]+')))
      if (w != 'eine' && w != 'ein') numberFrom(w),
  ].whereType<int>().toSet();
  return all.length == 1 && all.first == code;
}

/// „den Kuchen“ → „Kuchen“, „die Wäsche aufzuhängen“ → „Wäsche aufzuhängen“
String _thing(String s) {
  var t = s.trim().replaceFirst(RegExp(r'^(?:de[nmr]|die|das|the|an?|eine[nmr]?|ein) ', caseSensitive: false), '').trim();
  if (t.isEmpty) t = s.trim();
  return t.isEmpty ? '' : t[0].toUpperCase() + t.substring(1);
}

// ------------------------------------------------------------ Antworten in Worten

const _monthsDe = ['Jänner', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
String _cap(String s) => s[0].toUpperCase() + s.substring(1);
String _hm(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';

String sayTime(DateTime n, {bool english = false}) => english ? 'It is ${_hm(n)}.' : 'Es ist ${_hm(n)} Uhr.';

String sayDate(DateTime n, {bool english = false}) => english
    ? 'Today is ${_cap(_daysEn[n.weekday - 1])}, ${_monthsEn[n.month - 1]} ${n.day}, ${n.year}.'
    : 'Heute ist ${_cap(_days[n.weekday - 1])}, der ${n.day}. ${_monthsDe[n.month - 1]} ${n.year}.';

/// Kalenderwoche nach ISO 8601
int isoWeekOf(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  final thursday = day.add(Duration(days: 4 - day.weekday));
  return 1 + thursday.difference(DateTime.utc(thursday.year, 1, 1)).inDays ~/ 7;
}

String sayWeek(DateTime n, {bool english = false}) =>
    english ? 'It is calendar week ${isoWeekOf(n)}.' : 'Wir haben Kalenderwoche ${isoWeekOf(n)}.';

/// „um 14:32 Uhr“, „morgen um 8:00 Uhr“, „am Freitag, 1.1., um 9:00 Uhr“
String sayWhen(DateTime at, DateTime now, {bool english = false}) {
  final diff = DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  if (english) {
    final day = switch (diff) { 0 => '', 1 => 'tomorrow ', _ => 'on ${_cap(_daysEn[at.weekday - 1])}, ${_monthsEn[at.month - 1]} ${at.day}, ' };
    return '${day}at ${_hm(at)}';
  }
  final day = switch (diff) { 0 => '', 1 => 'morgen ', _ => 'am ${_cap(_days[at.weekday - 1])}, ${at.day}.${at.month}., ' };
  return '${day}um ${_hm(at)} Uhr';
}

String sayDuration(Duration d, {bool english = false}) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String p(int n, String de1, String de2, String en1) => '$n ${english ? '$en1${n == 1 ? '' : 's'}' : (n == 1 ? de1 : de2)}';
  return [
    if (h > 0) p(h, 'Stunde', 'Stunden', 'hour'),
    if (m > 0) p(m, 'Minute', 'Minuten', 'minute'),
    if (s > 0) p(s, 'Sekunde', 'Sekunden', 'second'),
  ].join(english ? ' and ' : ' und ');
}

/// Ist die Kalenderfrage ein schlichtes „Was steht … an?“ Nur dann genügt die Liste der Termine –
/// „Wann ist mein Zahnarzttermin?“ oder „Hab ich um 15 Uhr Zeit?“ braucht mehr.
bool isPlainAgendaQuestion(String input) {
  final t = input.trim().toLowerCase();
  if (t.length > 80 || RegExp(r'\d').hasMatch(t)) return false;
  return !RegExp(r'\b(beim|bei (?!mir|uns)|wann|wo|wer|wem|warum|wieso|wie|mit|zwischen|nach|vor de[mr]|bis|frei|zeit|und|oder|vormittag\w*|nachmittag\w*|mittag\w*|früh|abends?|'
          r'when|where|who|why|how|with|between|after|before|until|free|busy|and|or|morning|afternoon|evening|tonight|'
          r'letzte\w*|vergangene\w*|gestern|last|yesterday|nächste[rn]? termin|next appointment)\b')
      .hasMatch(t);
}

/// Termine als Antwort: „Morgen hast du 2 Termine: 9:00 Uhr Zahnarzt, 14:30 Uhr Team.“
String sayEvents(List<CalendarEvent> events, DateTime from, DateTime to, DateTime now, {bool english = false}) {
  final days = DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
  final diff = DateTime.utc(from.year, from.month, from.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final wd = english ? _daysEn : _days;
  final span = days > 1
      ? (english ? 'From ${_monthsEn[from.month - 1]} ${from.day} on' : 'Ab ${from.day}.${from.month}.')
      : switch (diff) {
          0 => english ? 'Today' : 'Heute',
          1 => english ? 'Tomorrow' : 'Morgen',
          _ => '${english ? 'On' : 'Am'} ${_cap(wd[from.weekday - 1])}',
        };
  String one(CalendarEvent e) {
    final t = e.allDay ? (english ? 'all day' : 'ganztägig') : '${_hm(e.begin)}${english ? '' : ' Uhr'}';
    return '${days > 1 ? '${_cap(wd[e.begin.weekday - 1])} ' : ''}$t ${e.title}${e.location.isEmpty ? '' : ' (${e.location})'}';
  }

  final n = events.length;
  final head = english ? '$span you have $n appointment${n == 1 ? '' : 's'}' : '$span hast du ${n == 1 ? 'einen Termin' : '$n Termine'}';
  if (n <= 3) return '$head: ${events.map(one).join(', ')}.';
  return '$head:\n${events.map((e) => '- ${one(e)}').join('\n')}';
}

// ------------------------------------------------------------ Schon beim Sprechen vorbereiten

/// Hält Abrufe kurz bereit, die schon während des Sprechens begonnen haben. Gleiche Adresse → derselbe Abruf;
/// war die Vorbereitung falsch geraten, passt die Adresse nicht und es wird normal abgerufen.
class AheadCache {
  AheadCache(this._fetch, {this.ttl = const Duration(seconds: 60), DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final Future<String> Function(Uri) _fetch;
  final Duration ttl;
  final DateTime Function() _clock;
  final _held = <String, (DateTime, Future<String>)>{};

  /// So viele echte Abrufe hat ein vorbereiteter ersetzt (für Protokoll und Tests)
  int hits = 0;

  void _clean() => _held.removeWhere((_, v) => _clock().difference(v.$1) > ttl);

  /// Vorbereiten: abrufen und merken.
  Future<String> prepare(Uri u) {
    _clean();
    final old = _held['$u'];
    if (old != null) return old.$2;
    final f = _fetch(u);
    _held['$u'] = (_clock(), f);
    // Fehlgeschlagen: nicht aufheben, der echte Abruf versucht es selbst
    f.then<void>((_) {}, onError: (Object _) {
      _held.remove('$u');
    });
    return f;
  }

  /// Echter Abruf: Vorbereitetes (auch noch laufend) nehmen, sonst holen.
  Future<String> get(Uri u) async {
    _clean();
    final old = _held['$u'];
    if (old != null) {
      try {
        final r = await old.$2;
        hits++;
        return r;
      } catch (_) {
        _held.remove('$u');
      }
    }
    return prepare(u);
  }

  void clear() => _held.clear();
}

/// „Öffne Chrome und gehe auf orf.at“, „/öffne Spotify und spiel Jazz“, „starte den Rechner“.
/// [app]: Name, wie gesagt. [url]/[play]: was dort passieren soll. [more]: weiterer Auftrag, den diese Regel nicht erledigt.
class AppOrder {
  const AppOrder(this.app, {this.url = '', this.play, this.more = ''});
  final String app, url, more;

  /// null = nichts abspielen, '' = einfach weiterspielen
  final String? play;
}

AppOrder? parseAppOrder(String input) {
  final t = input.trim().replaceFirst(RegExp(r'^/'), '').replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp(r'[\s.!]+$'), '');
  if (t.isEmpty || t.length > 160 || input.trim().contains('\n')) return null;
  final open = RegExp(
          r'^(?:(?:hey|bitte|please|belvin)[, ]+)*(?:öffne|oeffne|öffnen|starte|open|launch|start) (?:mir |bitte |mal )*(?:(?:die|den|das|the) )?(?:app )?'
          r'([\wäöüÄÖÜß.&+ -]{2,40}?)(?: app)?(?:(?:\s*,\s*|\s+)(?:und|and|dann|then)(?: dann| then)?\s+(.+))?$',
          caseSensitive: false)
      .firstMatch(t);
  if (open == null) return null;
  final app = open.group(1)!.trim();
  // „öffne orf.at“ ist eine Seite, keine App
  if (RegExp(r'\.[a-z]{2,4}$', caseSensitive: false).hasMatch(app)) return null;
  final rest = (open.group(2) ?? '').trim();
  if (rest.isEmpty) return AppOrder(app);
  final go = RegExp(
          r'^(?:dort |da |bitte )*(?:geh|gehe|surf|surfe|öffne|ruf|rufe|lade|go|open|navigate|visit)\s*(?:dort |mir )?(?:auf|zu|zur|to)?\s*(?:die |der )?(?:seite |webseite |website |page )?'
          r'((?:https?://)?(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/[^\s,]*)?)(?: auf)?(?:(?:\s*,\s*|\s+)(?:und|and|dann|then)?\s*(.+))?$',
          caseSensitive: false)
      .firstMatch(rest);
  if (go != null) {
    final a = go.group(1)!;
    return AppOrder(app, url: a.contains('://') ? a : 'https://$a', more: (go.group(2) ?? '').trim());
  }
  final play = RegExp(r'^(?:dort |da |bitte )*(?:spiell?e?|play|höre?)(?: (?:mir|bitte|mal|dort|da|me))*(?: (.+?))?(?: ab)?$', caseSensitive: false).firstMatch(rest);
  if (play != null) {
    final what = (play.group(1) ?? '').trim();
    final any = RegExp(r'^(?:(?:etwas|was|ein bisschen|irgendwas|some)(?: (?:musik|music))?|(?:die )?musik|music|ab|weiter)?$', caseSensitive: false).hasMatch(what);
    return AppOrder(app, play: any ? '' : what);
  }
  return AppOrder(app, more: rest);
}

/// Passende App unter (Name, ID): genau, dann ganzes Wort („chrome“ → „Google Chrome“), dann Wortanfang.
(String, String)? matchApp(String said, Iterable<(String, String)> apps) {
  String n(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
  final q = n(said);
  if (q.length < 2) return null;
  final byLength = [...apps]..sort((a, b) => a.$1.length.compareTo(b.$1.length));
  for (final test in <bool Function(String)>[(x) => x == q, (x) => ' $x '.contains(' $q '), (x) => q.length >= 4 && x.startsWith(q)]) {
    for (final a in byLength) {
      if (test(n(a.$1))) return a;
    }
  }
  return null;
}
