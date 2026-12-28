// Endkontrolle jeder Antwort mit festen Regeln – ohne Modell, ohne Netz: Datumsangaben, Fristen, Rechnungen, Summen,
// Anzahl, Doppeltes, Preisgrenze, verlangte Quellen. Was eindeutig ist, wird gleich richtiggestellt;
// der Rest wird gemeldet (und kann vom Modell nachgebessert werden).

import 'answer_quality.dart';
import 'fact_check.dart';

class OutputCheck {
  OutputCheck(this.text, this.fixed, this.open);

  /// Antwort mit den eindeutigen Korrekturen
  final String text;

  /// Was korrigiert wurde, und was noch nicht stimmt
  final List<String> fixed, open;

  bool get clean => fixed.isEmpty && open.isEmpty;
}

const _months = {
  'januar': 1, 'jänner': 1, 'jan': 1, 'january': 1, 'februar': 2, 'feber': 2, 'feb': 2, 'february': 2, 'märz': 3, 'mrz': 3, 'march': 3, 'mar': 3,
  'april': 4, 'apr': 4, 'mai': 5, 'may': 5, 'juni': 6, 'jun': 6, 'june': 6, 'juli': 7, 'jul': 7, 'july': 7, 'august': 8, 'aug': 8,
  'september': 9, 'sept': 9, 'sep': 9, 'oktober': 10, 'okt': 10, 'october': 10, 'oct': 10, 'november': 11, 'nov': 11,
  'dezember': 12, 'dez': 12, 'december': 12, 'dec': 12,
};
const _de = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
const _en = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _daysDe = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
const _daysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

final String _mon = (_months.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');
const String _wd = 'montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonnabend|sonntag|monday|tuesday|wednesday|thursday|friday|saturday|sunday';

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);

final _dmy = _re('(?<![\\p{L}\\d.])(?:($_wd),?\\s+(?:(?:den|dem|der)\\s+)?)?(\\d{1,2})\\.\\s?(?:(\\d{1,2})\\.\\s?|($_mon)\\.?\\s+)(\\d{4})(?!\\d)');
final _mdy = _re('(?<![\\p{L}\\d.])(?:($_wd),?\\s+)?($_mon)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?,\\s*(\\d{4})(?!\\d)');
final _my = _re('(?<![\\p{L}])($_mon)\\.?\\s+(\\d{4})(?!\\d)');

/// Eine Datumsangabe im Text; [day] null = nur Monat und Jahr.
class _Date {
  _Date(this.start, this.end, this.raw, this.year, this.month, this.day, this.weekday);
  final int start, end, year, month;
  final int? day, weekday;
  final String raw;

  bool get valid => month >= 1 && month <= 12 && (day == null || (day! >= 1 && day! <= DateTime(year, month + 1, 0).day));
  DateTime get first => DateTime(year, month, day ?? 1);
  DateTime get last => day == null ? DateTime(year, month + 1, 0) : DateTime(year, month, day!);
}

int? _weekdayOf(String? s) {
  if (s == null) return null;
  final l = s.toLowerCase();
  if (l == 'sonnabend') return 6;
  final i = _daysDe.indexWhere((d) => d.toLowerCase() == l);
  return (i >= 0 ? i : _daysEn.indexWhere((d) => d.toLowerCase() == l)) + 1;
}

List<_Date> _datesIn(String t) {
  final out = <_Date>[];
  bool taken(Match m) => out.any((d) => m.start < d.end && m.end > d.start);
  for (final m in _dmy.allMatches(t)) {
    out.add(_Date(m.start, m.end, m[0]!, int.parse(m[5]!), m[3] != null ? int.parse(m[3]!) : _months[m[4]!.toLowerCase()]!, int.parse(m[2]!), _weekdayOf(m[1])));
  }
  for (final m in _mdy.allMatches(t)) {
    if (!taken(m)) out.add(_Date(m.start, m.end, m[0]!, int.parse(m[4]!), _months[m[2]!.toLowerCase()]!, int.parse(m[3]!), _weekdayOf(m[1])));
  }
  for (final m in _my.allMatches(t)) {
    if (!taken(m)) out.add(_Date(m.start, m.end, m[0]!, int.parse(m[2]!), _months[m[1]!.toLowerCase()]!, null, null));
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

/// Der eine Termin in der Zukunft, um den es im Auftrag geht („im Mai 2027“, „im September“) – null, wenn unklar.
(DateTime, DateTime)? _targetOf(String task, DateTime today) {
  final found = <(DateTime, DateTime)>{};
  final dates = _datesIn(task);
  for (final d in dates) {
    if (d.valid && !d.last.isBefore(today)) found.add((d.first, d.last));
  }
  for (final m in _re('(?<![\\p{L}])(?:im|in|ab|bis|anfang|mitte|ende|by)\\s+($_mon)(?![\\p{L}.])(?!\\s+\\d)').allMatches(task)) {
    final mo = _months[m[1]!.toLowerCase()]!;
    final y = mo < today.month ? today.year + 1 : today.year;
    found.add((DateTime(y, mo, 1), DateTime(y, mo + 1, 0)));
  }
  return found.length == 1 ? found.single : null;
}

DateTime _shift(DateTime d, int n, String unit, {bool end = false}) {
  if (unit == 'm') {
    if (end) return DateTime(d.year, d.month + n + 1, 0);
    final last = DateTime(d.year, d.month + n + 1, 0).day;
    return DateTime(d.year, d.month + n, d.day > last ? last : d.day);
  }
  return DateTime(d.year, d.month, d.day + n * (unit == 'w' ? 7 : 1));
}

const _unitWord = r'(monate?n?|wochen?|tage?n?|months?|weeks?|days?)';
String _unit(String w) => w.toLowerCase().startsWith('mo') ? 'm' : w.toLowerCase().startsWith('w') ? 'w' : 'd';

final _before = _re('(\\d{1,2})(?:\\s?(?:[–-]|bis)\\s?(\\d{1,2}))?\\s+$_unitWord\\s+'
    '(?:im voraus|vorher|davor|zuvor|in advance|(?:vor|before)\\s+(?:dem\\s+|der\\s+|deinem\\s+|eurem\\s+|the\\s+|your\\s+)?'
    '(?:umzug\\p{L}*|einzug\\p{L}*|termin|start|beginn|abreise|abflug|reise\\p{L}*|geburt\\p{L}*|hochzeit\\p{L}*|feier|fest|abgabe\\p{L}*|prüfung\\p{L}*|stichtag|move|trip|departure|wedding|birth|event|deadline|date))'
    '[*_\\s(:,–-]*(?:ca\\.|etwa|also|spätestens|bis|im|ab|anfang|mitte|ende|by|around|in)?\\s*\$');
final _ahead = _re('(?<![\\p{L}])in\\s+(\\d{1,2})\\s+$_unitWord[*_\\s(:,–-]*(?:also|am|im|on)?\\s*\$');
final _todayIs = _re('(?<![\\p{L}])(?:heute ist|today is)\\s+(?:der\\s+|den\\s+)?\$');
final _daysUntil = _re('(?:noch|only|still)\\s+(\\d{1,4})\\s+(?:tage?|days?)\\s+(?:bis|until|to)\\s+(?:zum\\s+)?\$');
final _rangeGap = _re('^\\s*(?:bis(?:\\s+zum)?|–|-|to|until)\\s*\$');

final _planning = _re('(?<![\\p{L}])(?:plane?|zeitplan|anleitung|checkliste|checklist|schrittweise|roadmap|timeline|step[- ]by)(?![\\p{L}])|vorbereitung');
final _pastWord = _re('(?<![\\p{L}])(?:seit|stand|vom(?=\\s+\\d)|war|waren|wurden?|erschien\\p{L}*|veröffentlicht|kraft|gültig|gesetz|fassung|novelle|quelle|geboren|letzt\\p{L}*|bisher|vorbei|rückwirkend|'
    'since|as of|published|was|were|last|born|source|expired|passed)(?![\\p{L}])');

String _name(int month, String like) {
  final l = like.toLowerCase();
  final en = _en.any((m) => l.contains(m.toLowerCase()) && !_de.any((d) => d.toLowerCase() == m.toLowerCase())) || l.contains('may ');
  return (en ? _en : _de)[month - 1];
}

String _full(DateTime d) => '${d.day}.${d.month}.${d.year}';

/// Gleich lange Leerstellen statt Code und Adressen: Dort wird nichts geprüft, Positionen bleiben gleich.
String _mask(String t) => t.replaceAllMapped(RegExp(r'```[\s\S]*?(?:```|$)|`[^`\n]*`|https?://[^\s)>\]]+'), (m) => m[0]!.replaceAll(RegExp(r'[^\n]'), ' '));

// --------------------------------------------------------------------------------------------- Zahlen

const _num = r'\d{1,3}(?:[.\u00A0 ]\d{3})+(?:,\d+)?|\d{1,3}(?:,\d{3})+\.\d+|\d+(?:[.,]\d+)?';
const _u = r'(?:\s?(€|eur|euro|\$|km|kg|m²|m2|m|h|std\.?|stunden|monate|tage|stück|personen|hours|months|days)(?![\p{L}\d²]))?';

/// Mögliche Lesarten: „1.500“ ist 1500 oder 1,5.
List<double> _values(String s) {
  final t = s.replaceAll(RegExp(r'[\u00A0 ]'), '');
  if (RegExp(r'^\d{1,3}(\.\d{3})+,\d+$').hasMatch(t)) return [double.parse(t.replaceAll('.', '').replaceAll(',', '.'))];
  if (RegExp(r'^\d{1,3}(,\d{3})+\.\d+$').hasMatch(t)) return [double.parse(t.replaceAll(',', ''))];
  if (RegExp(r'^\d{1,3}(\.\d{3}){2,}$').hasMatch(t)) return [double.parse(t.replaceAll('.', ''))];
  if (RegExp(r'^\d{1,3}[.,]\d{3}$').hasMatch(t)) return [double.parse(t.replaceAll(RegExp('[.,]'), '')), double.parse(t.replaceAll(',', '.'))];
  return [double.parse(t.replaceAll(',', '.'))];
}

int _decimals(String s) => RegExp(r'^\d+[.,](\d{1,2})$|[.,]\d{3}[.,](\d+)$').firstMatch(s.trim())?.let((m) => (m[1] ?? m[2])!.length) ?? 0;

extension<T extends Object> on T {
  R let<R>(R Function(T) f) => f(this);
}

String _show(double v, int decimals, {bool english = false}) {
  final d = decimals == 0 && (v - v.round()).abs() > 0.004 ? 2 : decimals;
  final p = v.abs().toStringAsFixed(d).split('.');
  final whole = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => english ? ',' : '.');
  return '${v < 0 ? '-' : ''}$whole${p.length > 1 ? '${english ? '.' : ','}${p[1]}' : ''}';
}

bool _near(double want, double got, int decimals, {bool about = false}) {
  final step = decimals == 0 ? 0.5 : decimals == 1 ? 0.05 : 0.005;
  final rel = want.abs() * (about ? 0.03 : 0.005);
  return (want - got).abs() <= (rel > step ? rel : step) + 1e-9;
}

double? _calc(List<double> n, List<String> ops) {
  final v = [n.first];
  final o = <String>[];
  for (var i = 0; i < ops.length; i++) {
    if ('×x*·'.contains(ops[i])) {
      v.last *= n[i + 1];
    } else if ('÷/'.contains(ops[i])) {
      if (n[i + 1] == 0) return null;
      v.last /= n[i + 1];
    } else {
      o.add(ops[i]);
      v.add(n[i + 1]);
    }
  }
  var r = v.first;
  for (var i = 0; i < o.length; i++) {
    r = o[i] == '+' ? r + v[i + 1] : r - v[i + 1];
  }
  return r;
}

List<List<double>> _combos(List<List<double>> xs) {
  var out = <List<double>>[[]];
  for (final x in xs) {
    out = [for (final o in out) for (final v in x) [...o, v]];
    if (out.length > 256) return const [];
  }
  return out;
}

final _math = _re('((?:$_num)$_u(?:\\s*[+×x*·÷/−–-]\\s*(?:€\\s?)?(?:$_num)$_u)+)\\s*(=|≈|ergibt)\\s*(ca\\.\\s|rund\\s)?(?:€\\s?)?($_num)(?!\\d)');
final _percent = _re('($_num)\\s?%\\s+(?:von|of)\\s+(?:€\\s?)?($_num)$_u\\s*(?:=|≈|sind|ergeben|ergibt|are|is)\\s*(ca\\.\\s|rund\\s|about\\s)?(?:€\\s?)?($_num)(?!\\d)');
final _scale = _re('^\\s?(?:mio|mrd|tsd|tausend|million|milli|%|[+×*·÷/^]|\\p{L}\\d)');

// --------------------------------------------------------------------------------------------- Listen

const _countWords = {'drei': 3, 'vier': 4, 'fünf': 5, 'sechs': 6, 'sieben': 7, 'acht': 8, 'neun': 9, 'zehn': 10, 'zwölf': 12, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10};
const _listNoun = r'(?:namen?|ideen|vorschläge?n?|beispiele?n?|titel|begriffe?n?|slogans?|tipps|gründe?n?|punkte?n?|fragen|argumente?n?|names|ideas|suggestions|examples|titles|tips|reasons|points|questions)';
final _wanted = _re('(?<![\\p{L}\\d–-])(\\d{1,2}|${_countWords.keys.join('|')})\\s+(?:\\p{L}+e[nrs]?\\s+){0,2}$_listNoun(?![\\p{L}])');
final _ideas = _re('(?<![\\p{L}])(?:namen?|ideen|vorschläge?n?|beispiele?n?|titel|begriffe?n?|slogans?|tipps|names|ideas|suggestions|examples|titles|tips)(?![\\p{L}])');
final _item = RegExp(r'^(\d{1,2}[.)]|[-*•])\s+(.+)$');
final _cap = _re('(?:max(?:imal|\\.)?|höchstens|bis(?:\\s+zu)?|unter|nicht\\s+(?:teurer|mehr)\\s+als|under|at most|up to|below|no more than)\\s*(?:€\\s?|\\\$\\s?)?($_num)\\s*(?:€|eur|euro|\\\$)');
final _price = _re('(?:€\\s?($_num))|(?:($_num)\\s?(?:€|eur|euro)(?![\\p{L}]))');
final _overCap = _re('über (?:dem|deinem|der|deiner)|teurer als|zu teuer|sprengt|above your|over budget|over your|gesamt|summe|total');

/// [task] = Auftrag, [evidence] = Fundstellen (nur um zu entscheiden, welche Angabe stimmt), [linked]: Quellen stehen schon unter der Antwort.
OutputCheck checkOutput(String task, String answer, {required DateTime now, String evidence = '', bool english = false, bool linked = false}) {
  final fixed = <String>[], open = <String>[];
  var text = answer;
  String say(String de, String en) => english ? en : de;

  // ------------------------------------------------------------------ Doppelte Einträge in Listen (Namen, Ideen …)
  if (_ideas.hasMatch(task)) {
    final lines = text.split('\n');
    final seen = <String>{};
    final keep = <String>[];
    var dropped = 0;
    int? no;
    for (var i = 0; i < lines.length; i++) {
      final m = _item.firstMatch(lines[i]);
      if (m == null) {
        if (lines[i].trim().isNotEmpty && !lines[i].startsWith(' ')) no = null;
        keep.add(lines[i]);
        continue;
      }
      final plain = m[2]!.replaceAll(RegExp(r'[*_„“".:]'), '').trim().toLowerCase();
      final next = i + 1 < lines.length ? lines[i + 1] : '';
      final single = next.trim().isEmpty || _item.hasMatch(next);
      if (plain.length <= 80 && single && !seen.add(plain)) {
        dropped++;
        continue;
      }
      if (RegExp(r'^\d').hasMatch(m[1]!)) {
        no = no == null ? int.parse(m[1]!.replaceAll(RegExp(r'\D'), '')) : no + 1;
        keep.add(dropped == 0 ? lines[i] : '$no${m[1]!.endsWith(')') ? ')' : '.'} ${m[2]}');
      } else {
        keep.add(lines[i]);
      }
    }
    if (dropped > 0) {
      text = keep.join('\n');
      fixed.add(say('$dropped doppelte Einträge entfernt', '$dropped duplicate entries removed'));
    }
  }

  final masked = _mask(text);
  final today = DateTime(now.year, now.month, now.day);
  final edits = <(int, int, String)>[];
  String lineAt(int i) {
    final a = i == 0 ? 0 : masked.lastIndexOf('\n', i - 1) + 1, b = masked.indexOf('\n', i);
    return masked.substring(a, b < 0 ? masked.length : b);
  }

  // ------------------------------------------------------------------ Datum
  final dates = _datesIn(masked);
  final target = _targetOf(task, today);
  final inTask = {for (final d in _datesIn(task)) if (d.valid) (d.first, d.last)};
  final plan = target != null || _planning.hasMatch(task);
  final done = <_Date>{};
  for (var i = 0; i < dates.length; i++) {
    final d = dates[i];
    final line = lineAt(d.start);
    if (!d.valid) {
      open.add(say('Das Datum „${d.raw}“ gibt es nicht', 'The date “${d.raw}” does not exist'));
      done.add(d);
      continue;
    }
    if (d.weekday != null && d.first.weekday != d.weekday) {
      final names = _daysEn.any((w) => d.raw.toLowerCase().startsWith(w.toLowerCase())) ? _daysEn : _daysDe;
      final right = names[d.first.weekday - 1];
      final rest = d.raw.substring(RegExp(r'^\p{L}+', unicode: true).firstMatch(d.raw)!.end);
      final known = inTask.contains((d.first, d.last)) || _datesIn(evidence).any((e) => e.valid && e.first == d.first && e.day != null);
      if (known) {
        edits.add((d.start, d.end, '$right$rest'));
        fixed.add('${d.raw} → $right$rest');
      } else {
        open.add(say('„${d.raw}“ passt nicht zusammen: Der ${_full(d.first)} ist ein $right', '“${d.raw}” does not match: ${_full(d.first)} is a $right'));
      }
    }
    final lineStart = d.start == 0 ? 0 : masked.lastIndexOf('\n', d.start - 1) + 1;
    final before = masked.substring(lineStart, d.start);

    // „6 Monate im Voraus (Juni 2026)“ gegen den Termin im Auftrag rechnen, „in 3 Wochen (…)“ gegen heute
    final back = target == null ? null : _before.firstMatch(before);
    final fwd = back == null ? _ahead.firstMatch(before) : null;
    if (back != null || fwd != null) {
      final m = (back ?? fwd)!;
      final unit = _unit(back != null ? m[3]! : m[2]!);
      final a = int.parse(m[1]!), b = back != null && m[2] != null ? int.parse(m[2]!) : a;
      final hi = a > b ? a : b, lo = a > b ? b : a;
      final from = back != null ? _shift(target!.$1, -hi, unit) : _shift(today, a, unit);
      final to = back != null ? _shift(target!.$2, -lo, unit, end: target.$1 != target.$2) : from;
      final slack = Duration(days: unit == 'm' ? 20 : unit == 'w' ? 7 : 2);
      final wrong = d.last.isBefore(from.subtract(slack)) || d.first.isAfter(to.add(slack));
      final exact = from == to;
      if (wrong) {
        done.add(d);
        final monthOnly = d.day == null;
        if (monthOnly || exact) {
          var right = monthOnly ? '${_name(from.month, d.raw)} ${from.year}' : _full(from);
          if (back != null && to.isBefore(today)) right = say('sofort – $right ist schon vorbei', 'right away – $right has already passed');
          edits.add((d.start, d.end, right));
          fixed.add('${m[0]!.replaceAll(RegExp(r'[*_(:,\s–-]+$'), '').trim()}: ${d.raw} → $right');
        } else {
          open.add(say('„${m[1]} ${back != null ? m[3] : m[2]}“ und ${d.raw} passen nicht zusammen', '“${m[1]} ${back != null ? m[3] : m[2]}” and ${d.raw} do not match'));
        }
        continue;
      }
    }
    if (d.day != null) {
      if (_todayIs.hasMatch(before) && d.first != today) {
        final right = d.weekday != null ? '${(english ? _daysEn : _daysDe)[today.weekday - 1]}, ${_full(today)}' : _full(today);
        edits.add((d.start, d.end, right));
        fixed.add('${say('Heute ist', 'Today is')}: ${d.raw} → $right');
        done.add(d);
        continue;
      }
      final u = _daysUntil.firstMatch(before);
      if (u != null) {
        final n = DateTime.utc(d.year, d.month, d.day!).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
        if (n >= 0 && (n - int.parse(u[1]!)).abs() > 1) {
          final at = lineStart + u.start + u[0]!.indexOf(u[1]!);
          edits.add((at, at + u[1]!.length, '$n'));
          fixed.add(say('Tage bis ${d.raw}: ${u[1]} → $n', 'Days until ${d.raw}: ${u[1]} → $n'));
        }
      }
    }
    // Zeitraum: Ende vor Anfang
    if (i + 1 < dates.length && dates[i + 1].valid && _rangeGap.hasMatch(masked.substring(d.end, dates[i + 1].start)) && dates[i + 1].last.isBefore(d.first)) {
      open.add(say('Zeitraum „${d.raw} bis ${dates[i + 1].raw}“ endet vor dem Anfang', 'The period “${d.raw} to ${dates[i + 1].raw}” ends before it starts'));
      continue;
    }
    // Schritt eines Plans, der schon vorbei ist
    if (plan && !done.contains(d) && d.last.isBefore(today) && d.year >= today.year - 1 && !inTask.contains((d.first, d.last)) &&
        RegExp(r'^\s*(\d+[.)]|[-*•|#])').hasMatch(line) && !_pastWord.hasMatch(line)) {
      open.add(say('${d.raw} liegt schon in der Vergangenheit (heute ist der ${_full(today)})', '${d.raw} is already in the past (today is ${_full(today)})'));
    }
  }

  // ------------------------------------------------------------------ Rechnungen
  bool freeBefore(int i) {
    final a = i == 0 ? 0 : masked.lastIndexOf('\n', i - 1) + 1;
    final p = masked.substring(a, i);
    if (p.isNotEmpty && RegExp(r'[\p{L}\d.,]$', unicode: true).hasMatch(p)) return false;
    final t = p.trimRight();
    if (t.isEmpty || t.endsWith('**') || RegExp(r'^\s*[-*•]$').hasMatch(t)) return true;
    return !RegExp(r'[+×*·÷/^(=−–-]$').hasMatch(t) || t.endsWith(' –');
  }

  void sum(Match m, List<List<double>> inputs, double? Function(List<double>) f, String got, int gotEnd, bool about, String what) {
    if (_scale.hasMatch(masked.substring(gotEnd))) return;
    final dec = _decimals(got);
    final results = [for (final c in _combos(inputs)) f(c)].whereType<double>().toList();
    // „10–12 = 2“ ist ein Bereich, keine Rechnung
    if (results.isEmpty || results.every((r) => r < 0)) return;
    if (results.any((r) => _values(got).any((g) => _near(r, g, dec, about: about)))) return;
    if (inputs.any((x) => x.length > 1)) {
      open.add(say('Rechnung stimmt nicht: ${what.trim()} = $got', 'Calculation is wrong: ${what.trim()} = $got'));
      return;
    }
    final right = _show(results.single, dec, english: english);
    edits.add((gotEnd - got.length, gotEnd, right));
    fixed.add('${what.trim()} = $got → $right');
  }

  for (final m in _math.allMatches(masked)) {
    if (!freeBefore(m.start)) continue;
    final expr = m[1]!;
    final parts = _re('($_num)$_u').allMatches(expr).toList();
    final ops = [for (var i = 0; i + 1 < parts.length; i++) RegExp('[+×x*·÷/−–-]').firstMatch(expr.substring(parts[i].end, parts[i + 1].start))?.group(0) ?? '?'];
    if (ops.contains('?')) continue;
    final units = {for (final p in parts) if (p[2] != null) p[2]!.toLowerCase().replaceAll(RegExp(r'^(eur|euro)$'), '€')};
    // „1 km + 500 m“: verschiedene Einheiten nicht zusammenzählen
    if (units.length > 1 && ops.any((o) => '+−–-'.contains(o))) continue;
    if (units.contains('km') && units.contains('m')) continue;
    final got = _re('($_num)\$').firstMatch(m[0]!)![1]!;
    sum(m, [for (final p in parts) _values(p[1]!)], (n) => _calc(n, ops), got, m.end, !m[0]!.contains('=') || m[0]!.contains('ca.') || m[0]!.contains('rund'), expr);
  }
  for (final m in _percent.allMatches(masked)) {
    final got = _re('($_num)\$').firstMatch(m[0]!)![1]!;
    sum(m, [_values(m[1]!), _values(m[2]!)], (n) => n[0] * n[1] / 100, got, m.end, !m[0]!.contains('='), '${m[1]} % ${say('von', 'of')} ${m[2]}');
  }

  // Summenzeile einer Tabelle
  final rows = masked.split('\n');
  for (var i = 0; i < rows.length; i++) {
    if (!RegExp(r'^\s*\|?\s*\**\s*(gesamt\p{L}*|summe|total|sum)(?![\p{L}])', caseSensitive: false, unicode: true).hasMatch(rows[i]) || !rows[i].contains('|')) continue;
    List<String> cells(String r) => [for (final c in r.trim().replaceAll(RegExp(r'^\||\|$'), '').split('|')) c.replaceAll('**', '').trim()];
    final body = <List<String>>[];
    for (var k = i - 1; k >= 0 && rows[k].contains('|') && !RegExp(r'^[\s|:-]+$').hasMatch(rows[k]); k--) {
      body.add(cells(rows[k]));
    }
    final total = cells(rows[i]);
    if (body.length < 2 || body.any((b) => _re('zwischensumme|subtotal|gesamt|summe').hasMatch(b.first))) continue;
    final cell = _re('^(?:€\\s?)?($_num)\\s?(?:€|eur|euro|\\\$|kg|km|h|m²)?\$');
    for (var c = 1; c < total.length; c++) {
      final t = cell.firstMatch(total[c]);
      final col = [for (final b in body) c < b.length ? cell.firstMatch(b[c]) : null];
      if (t == null || col.any((x) => x == null)) continue;
      final sums = [for (final v in _combos([for (final x in col) _values(x![1]!)])) v.fold<double>(0, (a, b) => a + b)];
      if (sums.isEmpty || sums.any((s) => _values(t[1]!).any((g) => _near(s, g, _decimals(t[1]!))))) continue;
      open.add(say('Summe in der Tabelle stimmt nicht: ${total[c]} statt ${_show(sums.first, _decimals(t[1]!), english: english)}',
          'Table total is wrong: ${total[c]} instead of ${_show(sums.first, _decimals(t[1]!), english: english)}'));
    }
  }

  // ------------------------------------------------------------------ Vorgaben des Auftrags
  final top = [for (final l in rows) if (_item.hasMatch(l)) l];
  final w = _wanted.firstMatch(task);
  if (w != null && top.isNotEmpty) {
    final n = int.tryParse(w[1]!) ?? _countWords[w[1]!.toLowerCase()] ?? 0;
    final numbered = [for (final l in top) if (RegExp(r'^\d').hasMatch(l)) l].length;
    final have = numbered > 0 ? numbered : top.length;
    final heads = rows.where((l) => RegExp(r'^#{2,4}\s').hasMatch(l)).length;
    if (n >= 3 && n <= 30 && have < n && heads < n) open.add(say('Verlangt waren $n, geliefert sind $have', '$n were requested, $have delivered'));
  }
  final cap = _cap.firstMatch(task);
  if (cap != null) {
    final limit = _values(cap[1]!).reduce((a, b) => a > b ? a : b);
    final blocks = <List<String>>[];
    for (final l in rows) {
      if (_item.hasMatch(l) || (l.trimLeft().startsWith('|') && !RegExp(r'^[\s|:-]+$').hasMatch(l))) {
        blocks.add([l]);
      } else if (blocks.isNotEmpty && (l.startsWith(' ') || l.startsWith('\t'))) {
        blocks.last.add(l);
      }
    }
    for (final b in blocks) {
      final t = b.join('\n');
      if (_overCap.hasMatch(t)) continue;
      final prices = [for (final m in _price.allMatches(t)) _values((m[1] ?? m[2])!).reduce((a, b) => a > b ? a : b)];
      if (prices.isEmpty) continue;
      final least = prices.reduce((a, b) => a < b ? a : b);
      if (least <= limit * 1.001) continue;
      var name = (_item.firstMatch(b.first)?[2] ?? b.first.replaceAll('|', ' ')).replaceAll('*', '').trim();
      if (name.length > 50) name = '${name.substring(0, 50)}…';
      open.add(say('„$name“ liegt mit ${_show(least, 0)} € über deiner Grenze von ${_show(limit, 0)} €', '“$name” costs ${_show(least, 0, english: true)}, above your limit of ${_show(limit, 0, english: true)}'));
    }
  }
  if (!linked && RegExp(r'\b(quellen?|quellenangaben?|sources?)\b', caseSensitive: false).hasMatch(task) && task.length < 600 &&
      !answer.contains('http') && answer.length > 40 && !_re('(?<![\\p{L}])(?:keine?n?|nicht|no|not|none)(?![\\p{L}])').hasMatch(answer)) {
    open.add(say('Quellen waren verlangt, es steht aber keine Adresse dabei', 'Sources were requested, but no address is given'));
  }

  edits.sort((a, b) => b.$1.compareTo(a.$1));
  var limit = text.length + 1;
  for (final (a, b, r) in edits) {
    if (b > limit) continue;
    text = text.replaceRange(a, b, r);
    limit = a;
  }
  return OutputCheck(text, fixed.toSet().toList(), open.toSet().take(6).toList());
}

/// Auftrag ans Modell: genau diese Fehler ausbessern, sonst nichts ändern.
String outputFixPrompt({required String task, required String answer, required List<String> issues, required DateTime now, String evidence = ''}) =>
    'Heute ist der ${_full(now)}. Bessere in der ANTWORT genau diese Fehler aus:\n${[for (final i in issues) '- $i'].join('\n')}\n\n'
    'Ändere nur, was dafür nötig ist. Erfinde nichts dazu – keine neuen Zahlen, Namen, Preise oder Adressen. '
    'Lässt sich etwas nicht richtigstellen, streich es oder schreib offen dazu, was fehlt.\n\n'
    'AUFTRAG: $task\n\nANTWORT:\n$answer\n\n${evidence.isEmpty ? '' : 'BELEGE:\n$evidence\n\n'}'
    'Gib nur die verbesserte Antwort aus, vollständig, in derselben Sprache und Form, ohne Vorbemerkung.';

/// Zahlen, Personen und Titel mit Jahr, die in keiner Fundstelle stehen – für jede Antwort, zu der nachgeschlagen wurde.
/// Nicht gemeldet: was der Nutzer selbst sagte, Ausdrücke in Anführungszeichen und naheliegende Jahre (Planung).
List<FactClaim> openClaims(String answer, String evidence, {String said = '', required DateTime now}) {
  final quoted = quotedTitles(answer).toSet();
  return [
    for (final c in withoutSaid(checkFacts(_mask(answer), evidence), said))
      if (!quoted.contains(c.text) && !((int.tryParse(c.text) ?? 0) >= now.year - 1 && (int.tryParse(c.text) ?? 0) <= now.year + 3)) c,
  ];
}

/// Die Stellen der Fundstellen, die zur Antwort gehören – statt einfach des Anfangs.
String relevantEvidence(String answer, String evidence, int max) {
  if (evidence.length <= max) return evidence;
  final words = contentWords(answer).toSet();
  final parts = [
    for (final l in evidence.split('\n'))
      for (var i = 0; i < l.length; i += 400) l.substring(i, i + 400 > l.length ? l.length : i + 400),
  ];
  final score = [for (final p in parts) contentWords(p).toSet().intersection(words).length];
  final order = [for (var i = 0; i < parts.length; i++) if (score[i] > 0) i]..sort((a, b) => score[b] != score[a] ? score[b].compareTo(score[a]) : a.compareTo(b));
  final pick = <int>[];
  var n = 0;
  for (final i in order) {
    if (n + parts[i].length + 1 > max) continue;
    pick.add(i);
    n += parts[i].length + 1;
  }
  pick.sort();
  return [for (final i in pick) parts[i]].join('\n');
}
