// Fakten-Check: Fragen nach Filmen, Personen, Orten, Jahren und Zahlen beantwortet ein Modell gern aus dem Gedächtnis –
// und erfindet dabei Titel, Jahre und Handlungen. Darum: erst nachschlagen, dann antworten, danach Titel, Namen, Jahre
// und Zahlen der Antwort mit den Fundstellen abgleichen. Reine Logik, ohne Modell und ohne Netz.

import 'answer_quality.dart';

final _question = RegExp(
    r'^\s*(was|wie|wer|wo|wann|worum|wovon|welche\w*|gibt es|ist|sind|war|hat|in welche\w*|kennst|nenn\w*|what|how|who|where|when|which|is|are|was|did|do you know|name)\b|\?',
    caseSensitive: false);
final _smallTalk = RegExp(
    r'\bwie geht( e)?s (dir|ihnen|euch)|\bwie heißt du|\bwer bist du|\bwas (kannst|bist|machst) du|\b(denkst|meinst|findest|empfiehlst|rätst|fühlst) du|'
    r'how are you|who are you|what can you do|do you (think|like|feel)',
    caseSensitive: false);

/// Erklärungen, die sich nicht an einzelnen Fakten festmachen („Warum ist der Himmel blau?“)
final _concept = RegExp(
    r'^\s*(warum|wieso|weshalb|why|erklär\w*|explain|wie (funktionier\w*|entsteh\w*|macht man|mache|mach|kann|geht|schreib\w*|sag\w*)|how (does|do|to|can)|'
    r'was (bedeutet|heißt|ist der unterschied|ist ein|ist eine)|what (does|is an?|is the difference))\b',
    caseSensitive: false);
final _factForm = RegExp(
    r'\b(wer (war|waren|ist|sind|hat|spielt\w*|schrieb|erfand|gründete|sang|singt)|wann (wurde\w*|war|ist|sind|kam\w*|starb|fand|begann|endete|erschien)|'
    r'wo (liegt|steht|befindet|wurde|spielt)|wie (viele?|hoch|groß|lang|alt|weit|tief|schwer|schnell) (ist|sind|war|waren|wurde|hat|haben|\w+)|'
    r'in welche[mrn] \w+|worum geht|wovon handelt|who (is|was|wrote|invented|founded|directed|played)|when (was|did|is|were)|how (many|old|tall|high|long|far|big)|what year)\b',
    caseSensitive: false);
final _factNoun = RegExp(
    r'\b[\wäöüß-]*(filme?[ns]?|movies?|serien?|romane?|bücher|buch|krimis?|lieder|lied|songs?|alben|album|videospiele?|brettspiele?|'
    r'schauspieler\w*|regisseur\w*|autor(en|in)?|sänger\w*|musiker\w*|maler\w*|erfinder\w*|gründer\w*|präsident\w*|könig\w*|kaiser\w*|minister\w*|'
    r'hauptstadt|hauptstädte|einwohner\w*|fläche|gebirge|berge?|flüsse|fluss|seen|inseln?|gesetze?|paragra(f|ph)\w*|'
    r'studien?|rekorde?|weltmeister\w*|olympia\w*|nobelpreis\w*|oscars?|actors?|directors?|authors?|books?|novels?|singers?|founders?|capital|population|mountains?|rivers?)\b',
    caseSensitive: false);
final _superlative = RegExp(r'\b(höchste|größte|längste|älteste|tiefste|kleinste|schnellste|meiste|erste|largest|highest|longest|oldest|first)\w*\b', caseSensitive: false);
final _year = RegExp(r'\b(1[5-9]\d\d|20\d\d)\b');
final _quoted = RegExp(r'[„“"»«]([^„“”"»«\n]{3,80})[“”"«»]');

/// Datum und Uhrzeit rechnet das Gerät selbst
final _dateQuestion = RegExp(r'wochentag|uhrzeit|wie spät|kalenderwoche|welche(r|n|s)? (tag|datum)|\b\d{1,2}\.\s?\d{1,2}\.\s?20\d\d', caseSensitive: false);

/// Fragt [text] nach nachprüfbaren Einzelheiten (Titel, Personen, Orte, Jahre, Zahlen)?
bool isFactQuestion(String text) {
  final t = text.trim();
  if (t.length < 8 || t.length > 260 || t.startsWith('/') || t.contains('http')) return false;
  if (!_question.hasMatch(t) || _smallTalk.hasMatch(t) || _concept.hasMatch(t) || _dateQuestion.hasMatch(t)) return false;
  return _factForm.hasMatch(t) || _factNoun.hasMatch(t) || _superlative.hasMatch(t) || _quoted.hasMatch(t) || _year.hasMatch(t);
}

final _own = RegExp(r'\b(?!(?:meine|meinte) ich\b)(mein\w*|unser\w*|hab\w* ich|ich hab\w*|my|our|(have|did|do) i)\b', caseSensitive: false);

/// Faktenfrage, die im Web zu klären ist (nicht: eigene Daten des Nutzers).
bool needsLookup(String text) => isFactQuestion(text) && !_own.hasMatch(text);

final _freshWord = RegExp(
    r'\b(aktuell\w*|derzeit\w*|momentan\w*|zurzeit|heuer|neueste\w*|neuste\w*|dieses jahr|current(ly)?|latest|newest|this year|right now)\b', caseSensitive: false);
final _product = RegExp(
    r'\b[\wäöüß-]*(tvs?|fernseher\w*|smart-?phones?|handys?|iphones?|laptops?|notebooks?|tablets?|ipads?|macbooks?|kameras?|kopfhörer\w*|drucker\w*|monitore?n?|'
    r'grafikkarten?|prozessor\w*|router|smartwatch\w*|konsolen?|soundbars?|lautsprecher\w*|beamer|e-?autos?|e-?bikes?|e-?scooter|waschmaschinen?|geschirrspüler\w*|'
    r'kühlschr\w*|staubsauger\w*|saugroboter\w*|kaffeemaschinen?|kaffeevollautomat\w*|wärmepumpen?|photovoltaik\w*|handytarife?|tarife?|stromanbieter\w*|'
    r'versicherung(en)?|kreditkarten?|girokont\w*|sprachmodelle?|ki-modelle?|phones?|headphones?|cameras?|printers?|cars?|dishwashers?|washing machines?)\b',
    caseSensitive: false);
final _choose = RegExp(
    r'\b(beste[nrsm]?|günstigste\w*|billigste\w*|empfehl\w*|empfiehl\w*|vergleich\w*|tests?|testsieger\w*|kaufen|kauf|lohnt|soll ich|welche[nrsm]?|unter \d+|best|cheapest|recommend\w*|buy|compare)\b',
    caseSensitive: false);
final _rate = RegExp(
    r'\b(was kostet|was kosten|wie teuer|wie viel kostet|wieviel kostet|wie hoch (ist|sind) (der|die|das)? ?(preis|zinsen|inflation|mindestlohn|strompreis|leitzins)\w*|'
    r'(strom|benzin|diesel|gas|gold)preis\w*|leitzins\w*|inflation(srate)?|how much (is|does|are)|price of|interest rates?)\b',
    caseSensitive: false);
final _office = RegExp(
    r'\bwer (ist|sind)\b.*\b(kanzler\w*|bundeskanzler\w*|präsident\w*|bundespräsident\w*|\w*minister\w*|bürgermeister\w*|papst|ceo|vorstand\w*|trainer\w*|chef\w*)\b|'
    r'\bwho is\b.*\b(president|chancellor|prime minister|minister|mayor|pope|ceo|coach)\b',
    caseSensitive: false);
final _request = RegExp(r'\?|^\s*(find\w*|such\w*|zeig\w*|nenn\w*|empfiehl\w*|vergleich\w*|gib\b|liste|ich (suche|brauche|möchte|will)|recommend|compare|show|list|what|which|who|how)\b', caseSensitive: false);

/// Hängt die Antwort vom heutigen Stand ab (Geräte, Preise, Tarife, Amtsinhaber, „aktuell“)? Das Wissen eines
/// Modells ist dafür zu alt – dann fragt Belvin von sich aus, ob er im Internet nachsehen darf.
bool needsFresh(String text, {DateTime? now}) {
  final t = text.trim().replaceFirst(RegExp(r'^/begleiten\s+', caseSensitive: false), '');
  if (t.length < 8 || t.length > 400 || t.startsWith('/') || t.contains('http') || _dateQuestion.hasMatch(t)) return false;
  // „Welches Handy empfiehlst du?“ ist kein Plaudern, wenn es um ein Gerät geht
  if (_smallTalk.hasMatch(t) && !_product.hasMatch(t)) return false;
  if (!_question.hasMatch(t) && !_request.hasMatch(t)) return false;
  // Eigene Sachen („mein aktueller Vertrag“) und Erklärungen („Wie funktioniert ein Beamer?“) sind nicht gemeint
  if (RegExp(r'\b(mein\w*|unser\w*|my|our)\s+(\w+\s+)?(aktuell\w*|neueste\w*|termin\w*|kalender|datei\w*|mail\w*|notiz\w*)', caseSensitive: false).hasMatch(t)) return false;
  if (_rate.hasMatch(t) || _office.hasMatch(t)) return true;
  if (_concept.hasMatch(t) && !_freshWord.hasMatch(t)) return false;
  if (_product.hasMatch(t) && _choose.hasMatch(t)) return true;
  final y = (now ?? DateTime.now()).year;
  return _freshWord.hasMatch(t) || _year.allMatches(t).any((m) => int.parse(m[1]!) >= y - 1);
}

final _oldNote = RegExp(
    r'(mein(es|em)? wissens?(stand)?\w*|trainingsdaten|meine (daten|informationen) (reichen|gehen|enden)|wissensstichtag|kein\w* (echtzeit|live|aktuell\w*)[- ]?\w*( \w+)? (zugriff|daten|informationen|preise)|'
    r'(kann|können|könnte\w*) (inzwischen |mittlerweile |bereits |schon )?(veraltet|überholt|nicht mehr aktuell) sein|'
    r'knowledge cut-?off|my training data|as of my (last|knowledge)|(may|might|could) be (outdated|out of date)|no (access to )?real-?time)',
    caseSensitive: false);
final _asOf = RegExp(r'\b(stand|as of)\b:?\s*(\(?[\wäöüÄÖÜ]+\.?\s+)?(20\d\d)\b', caseSensitive: false);

/// Sagt die Antwort selbst, dass ihr Stand alt ist („Mein Wissensstand …“, „Stand 2023“)?
bool looksOutdated(String answer, {DateTime? now}) {
  final y = (now ?? DateTime.now()).year;
  return _oldNote.hasMatch(answer) || _asOf.allMatches(answer).any((m) => int.parse(m[3]!) < y);
}

final _recheck = RegExp(
    r'\b(stimmt (so |das |aber |gar |doch |leider )*nicht|nicht (korrekt|richtig|wahr)|(ist|war|sind) (das )?(leider |aber |doch |völlig |komplett |total )?falsch|falsche (antwort|angabe\w*|info\w*)|'
    r'(frei |alles )?erfunden|ausgedacht|halluzinier\w*|halluzination\w*|gibt es (doch |gar |so )*nicht|bist du (dir )?(da )?sicher|stimmt das( wirklich)?(?=\s*\?)|'
    r'prüf\w* (das|die antwort)\b.*\bnach|überprüf\w* (das|die antwort)|'
    r'(that.s|this is|it.s|that is) (wrong|not (correct|right|true))|not correct|made (that|it) up|are you sure|check (that|this))\b|^\s*(falsch|wrong|nein,? falsch)[\s.!]*$',
    caseSensitive: false);

/// Widerspricht der Nutzer der vorigen Antwort oder will er sie nachgeprüft haben?
bool wantsRecheck(String text) => text.trim().length <= 200 && _recheck.hasMatch(text.trim());

/// Titel in Anführungszeichen
List<String> quotedTitles(String text) => [for (final m in _quoted.allMatches(text)) m.group(1)!.trim()];

final _refers = RegExp(
    r'\b(diese[mrsn]?|dessen|deren|davon|darin|dazu|er|sie|ihn|ihm|(der|dem|den|das) (film|serie|buch|song|lied|album|roman)|this|that|he|she|they)\b',
    caseSensitive: false);
const _noise = {
  'welche', 'welcher', 'welches', 'kennst', 'kennt', 'gibt', 'geht', 'worum', 'wovon', 'handelt', 'diesem', 'dieser', 'dieses', 'diesen', 'diese',
  'meine', 'meinte', 'wer', 'wann', 'wo', 'sag', 'nenn', 'nenne', 'which', 'what', 'who', 'when', 'do', 'you', 'know', 'about', 'this', 'that',
};

/// Suchbegriffe zu einer Faktenfrage. Bezieht sie sich auf Vorheriges („worum geht es in diesem Film?“) oder ist sie ein
/// Widerspruch („das stimmt nicht“), kommt der Gegenstand aus dem Gespräch. [turns]: (ist Nutzer, Text), ältestes zuerst.
String factQuery(String input, List<(bool, String)> turns) {
  if (wantsRecheck(input)) {
    for (var i = turns.length - 1; i >= 0; i--) {
      final (user, text) = turns[i];
      if (!user || wantsRecheck(text)) continue;
      return factQuery(text, turns.sublist(0, i));
    }
  }
  List<String> words(String s) => [for (final w in contentWords(s)) if (!_noise.contains(w)) w];
  final own = words(input);
  final plot = RegExp(r'worum geht|wovon handelt|handlung|inhalt|plot', caseSensitive: false).hasMatch(input);
  final out = <String>[];
  if (_refers.hasMatch(input) && quotedTitles(input).isEmpty && own.length < 4) {
    final said = turns.lastWhere((t) => !t.$1, orElse: () => (false, '')).$2;
    final titles = quotedTitles(said);
    final asked = turns.lastWhere((t) => t.$1, orElse: () => (true, '')).$2;
    out.addAll(titles.isNotEmpty ? contentWords(titles.first) : words(asked));
  }
  for (final w in [...own, if (plot) 'handlung']) {
    if (!out.contains(w)) out.add(w);
  }
  return out.isEmpty ? input.trim() : out.take(12).join(' ');
}

/// Eine nachprüfbare Angabe in der Antwort: Wortlaut und Ende im Text.
typedef FactClaim = ({String text, int end, bool confirmed});

String _norm(String s) => ' ${s.toLowerCase().replaceAll('ß', 'ss').replaceAll(RegExp(r'[^\p{L}\d]+', unicode: true), ' ').trim()} ';
String _digits(String s) => s.replaceAllMapped(RegExp(r'(\d)[.\u00A0\u202F ](?=\d{3}\b)'), (m) => m[1]!).replaceAll(',', '.');

final _boldTitle = RegExp(r'\*\*([^*\n]{3,80})\*\*(?=\s*[(,–-]\s*(?:1[5-9]|20)\d\d)');
final _person = RegExp(
    r'(?:\b(?:von|mit|durch|regisseur(?:in)?|autor(?:in)?|schauspieler(?:in)?|sänger(?:in)?|by|with|starring|director|author)\s+)'
    r'(\p{Lu}[\p{L}.]+(?:[ -]\p{Lu}[\p{L}.]+){1,2})',
    unicode: true);
final _number = RegExp(r'(?<![\w.,])(\d{1,3}(?:[.\u00A0\u202F ]\d{3})+|\d{3,}|\d+,\d+)(?![\w])');

/// Titel, Personen, Jahre und Zahlen aus [answer] – jeweils mit Ergebnis des Abgleichs gegen [evidence].
List<FactClaim> checkFacts(String answer, String evidence) {
  final ev = _norm(evidence);
  final evDigits = _digits(evidence);
  final out = <FactClaim>[];
  final seen = <String>{};
  final covered = <int>{}; // Jahre, die schon mit ihrem Titel geprüft sind
  void add(String text, int end, bool ok) {
    if (seen.add(_norm(text))) out.add((text: text, end: end, confirmed: ok));
  }

  for (final re in [_quoted, _boldTitle]) {
    for (final m in re.allMatches(answer)) {
      final title = m.group(1)!.trim();
      final n = _norm(title);
      if (n.trim().length < 3) continue;
      final has = ev.contains(n);
      // „Titel (1994)“: Das Jahr muss in den Fundstellen beim Titel stehen, nicht nur irgendwo
      final tail = RegExp(r'^\s*[(,–-]\s*((?:1[5-9]|20)\d\d)\b').firstMatch(answer.substring(m.end));
      if (tail != null) {
        final year = tail.group(1)!;
        covered.add(m.end + tail.end - year.length);
        var near = false;
        for (var i = ev.indexOf(n); i >= 0 && !near; i = ev.indexOf(n, i + 1)) {
          final from = i < 160 ? 0 : i - 160, to = i + n.length + 160;
          near = ev.substring(from, to > ev.length ? ev.length : to).contains(year);
        }
        final close = answer.substring(m.end + tail.end).startsWith(')') ? 1 : 0;
        add('$title ($year)', m.end + tail.end + close, has && near);
      } else {
        add(title, m.end, has);
      }
    }
  }
  for (final m in _person.allMatches(answer)) {
    final name = m.group(1)!.replaceFirst(RegExp(r'\.$'), '');
    add(name, m.start + m.group(0)!.length, ev.contains(_norm(name)));
  }
  for (final m in _year.allMatches(answer)) {
    if (covered.contains(m.start)) continue;
    add(m.group(0)!, m.end, RegExp('(?<!\\d)${m.group(0)}(?!\\d)').hasMatch(evidence));
  }
  for (final m in _number.allMatches(answer)) {
    final raw = m.group(1)!;
    if (_year.hasMatch(raw)) continue;
    final d = _digits(raw);
    add(raw, m.end, RegExp('(?<![\\d.])${RegExp.escape(d)}(?!\\d)').hasMatch(evDigits));
  }
  return out;
}

/// Angaben, die der Nutzer selbst genannt hat, zählen nicht: Sie sind weder belegt noch vom Modell erfunden.
List<FactClaim> withoutSaid(List<FactClaim> claims, String userText) {
  final said = _norm(userText);
  return [for (final c in claims) if (!said.contains(_norm(c.text))) c];
}

/// Nicht bestätigte Angaben im Text kennzeichnen.
String markUnconfirmed(String answer, List<FactClaim> claims, {bool english = false}) {
  final note = english ? ' _(not confirmed)_' : ' _(nicht bestätigt)_';
  var t = answer;
  final open = [for (final c in claims) if (!c.confirmed) c]..sort((a, b) => b.end.compareTo(a.end));
  for (final c in open) {
    var e = c.end;
    // nicht mitten in Fettschrift, Klammer oder Einheit setzen
    final skip = RegExp(r'^(\*\*|\)|\s?(%|€|m|km|kg)\b|\s?[%€])+').firstMatch(t.substring(e));
    if (skip != null) e += skip.end;
    t = t.substring(0, e) + note + t.substring(e);
  }
  return t;
}

/// Prompt zum Ausbessern: Angaben ohne Beleg streichen oder aus den Fundstellen ersetzen.
String factFixPrompt({required String task, required String answer, required List<String> open, required String evidence}) {
  final ev = evidence.length > 6000 ? '${evidence.substring(0, 6000)} …' : evidence;
  return 'Verbessere eine ANTWORT. Diese Angaben stehen NICHT in den FUNDSTELLEN: ${open.map((o) => '„$o“').join(', ')}.\n'
      'Streiche sie oder ersetze sie durch Angaben, die wörtlich in den Fundstellen stehen. Füge sonst nichts Neues hinzu. '
      'Bleibt zu wenig übrig, sag offen, was sich nicht belegen lässt.\n\n'
      'FRAGE: $task\n\nANTWORT:\n$answer\n\nFUNDSTELLEN:\n$ev\n\n'
      'Gib nur die verbesserte Antwort aus, in der Sprache der Antwort, ohne Vorbemerkung.';
}

/// Sagt [a] im Kern dasselbe wie [b]? (nach einem Widerspruch darf die alte Antwort nicht wiederkommen)
bool sameAnswer(String a, String b) {
  final x = contentWords(a).toSet(), y = contentWords(b).toSet();
  if (x.length < 4 || y.length < 4) return false;
  return x.intersection(y).length / x.union(y).length >= 0.7;
}
