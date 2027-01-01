/// Qualität der Antworten: Absagen erkennen („ich bin nur ein Sprachmodell, ich kann nicht suchen“),
/// Selbstauskunft des Basismodells ersetzen, Denk-Vorspann entfernen, Such-Wunsch erkennen
/// – und die Bausteine für den wöchentlichen Qualitätsbericht.
library;

// ---------------------------------------------------------------- Absagen

final _denial = RegExp(
    r'(ich (bin|als) (nur |lediglich |ein |eine )*(großes |reines |textbasiertes )?(sprachmodell|ki-modell|language model)|'
    r'als (großes |reines )?(sprachmodell|ki|ki-modell)[^.]{0,80}(kann|habe) ich (nicht|kein)|'
    r'(kann|könnte) ich (leider )?(keine?n?|nicht) (live-|echtzeit-|direkte |aktive |aktuelle )*(suche|websuche|internetsuche|recherche|im (web|internet|netz))|'
    r'(kann|darf) (leider )?(nicht|keine?) (im (internet|web|netz)|online) (suchen|recherchieren|nachsehen)|'
    r'\b(keinen|keine|kein)\b[^.\n]{0,40}\b(zugriff|zugang)\b[^.\n]{0,40}(internet|web|portal|datenbank|echtzeit|live)|'
    r'\b(bin|als)\b[^.\n]{0,40}\b(großes|reines|textbasiertes) sprachmodell|keine live-aktionen|'
    r'(bin|ich bin) kein(e)? (live-)?(webbrowser|browser|suchmaschine|autonomer agent|agent)|'
    r'\bmir\b[^.\n]{0,80}\b(kein\w*|fehl\w*)\b[^.\n]{0,60}(werkzeuge?n?|suchfunktion|tools?)\b|\bfehlen (die |mir )?(benötigten |nötigen )?(werkzeuge|tools)\b|(websuche|recherche|suche) ist (leider )?nicht möglich|'
    r'keine externen aktionen|kein echtzeit-web|nicht in echtzeit|'
    r"i (am|'m) (just |only )?(a |an )?(large )?language model|i (can't|cannot|can not|don't have the ability to) (browse|search|access the internet))",
    caseSensitive: false);

/// Sagt die Antwort ab, weil sich das Modell für ein reines Sprachmodell ohne Werkzeuge hält?
bool deniesCapability(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  return _denial.hasMatch(t.length > 1500 ? t.substring(0, 1500) : t);
}

// ---------------------------------------------------------------- Selbstauskunft

final _selfId = RegExp(
    r'(ich bin|i am|i\x27m)\s+(\*\*)?(gemma|qwen|llama|mistral|phi|deepseek|granite|smollm|hermes|olmo|ministral|gpt|claude|gemini)\b[^.!\n]*[.!]?',
    caseSensitive: false);
/// „Ich bin Gemma 4, ein großes Sprachmodell von Google DeepMind.“ → „Ich bin Belvin, dein KI-Agent.“
/// (Nur die Selbstauskunft – über Modelle reden darf Belvin weiterhin.)
String fixSelfIdentity(String text, {String name = 'Belvin', bool english = false}) {
  if (!_selfId.hasMatch(text)) return text;
  return text
      .replaceAllMapped(_selfId, (_) => english ? "I'm $name, your AI agent." : 'Ich bin $name, dein KI-Agent.')
      .replaceAll(RegExp(r' {2,}'), ' ');
}

// ---------------------------------------------------------------- Denk-Vorspann

final _metaHead = RegExp(
    r'^\s*(\*\*)?(der|die) (benutzer|nutzer|user|anwender)(in)?\b[^\n]{0,200}\b(fragt|möchte|will|stellt|drängt|ist|hat|bittet|wünscht|erwartet|sagt|schreibt|meint|wiederholt|akzeptiert)|'
    r'^\s*(\*\*)?(strategie|vorgehen|überlegung|gedanken?|denkprozess|analyse der (frage|anfrage))(\*\*)?\s*:',
    caseSensitive: false);
// nach einem Denk-Absatz gehören auch „Ziel:“, „Plan:“ und Aufzählungen noch dazu
final _metaMore = RegExp(r'^\s*((\*\*)?(ziel|plan|antwort-?plan|ansatz)(\*\*)?\s*:|(\d+\.|[-*•])\s)', caseSensitive: false);

/// Entfernt einen Vorspann, in dem das Modell über die Frage nachdenkt („Der Benutzer drängt erneut … Strategie: …“).
/// Bleibt danach nichts übrig, kommt der Text unverändert zurück.
String stripMetaPreamble(String text) {
  final paras = text.split(RegExp(r'\n\s*\n'));
  if (paras.isEmpty || !_metaHead.hasMatch(paras.first)) return text;
  var i = 1;
  while (i < paras.length && (_metaHead.hasMatch(paras[i]) || _metaMore.hasMatch(paras[i]))) {
    i++;
  }
  final rest = paras.sublist(i).join('\n\n').trim();
  return rest.length < 20 ? text : rest;
}

// ---------------------------------------------------------------- Such-Wunsch

final _searchVerb = RegExp(
    r'\b(such\w*|recherchier\w*|googl\w*|nachschauen|schau\w* (mal )?(nach|online|im (netz|internet|web))|finde?\s+(mir|uns|was|etwas|aktuelle)|'
    r'find(e|en)?\s+((mir|uns|die|den|das|einen|eine|ein)\s+)*(beste\w*|günstigste\w*|billigste\w*|neueste\w*|aktuelle\w*)|im (internet|netz|web)|online (nach|suchen|finden)|search|look (it )?up|find me)\b',
    caseSensitive: false);
final _localPlace = RegExp(
    r'\b(datei\w*|ordner|mail\w*|e-mail\w*|kalender|termin\w*|notiz\w*|wissen\w*|wissensnetz|chat\w*|verlauf|foto\w*|bild\w*|dokument\w*|'
    r'kontakt\w*|nachricht\w*|downloads?|festplatte|auf (dem|meinem) (gerät|mac|handy)|in meine\w*|files?|folder)\b',
    caseSensitive: false);

/// Will der Nutzer, dass Belvin im Web sucht? („such mir …“, „recherchier das“, „du suchst sonst auch“)
bool wantsWebSearch(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 400) return false;
  // „Bau einen Skill, der auf den Portalen sucht“ ist ein Bau-Auftrag, keine Suche
  if (RegExp(r'\bskills?\b|automatisier|workflow|ablauf', caseSensitive: false).hasMatch(t)) return false;
  return _searchVerb.hasMatch(t) && !_localPlace.hasMatch(t);
}

const _filler = {
  'du', 'dich', 'dir', 'ich', 'mir', 'mich', 'wir', 'uns', 'es', 'das', 'die', 'der', 'den', 'dem', 'ein', 'eine', 'einen', 'und', 'oder',
  'aber', 'doch', 'auch', 'noch', 'mal', 'bitte', 'sonst', 'jetzt', 'genauer', 'dazu', 'danach', 'darüber', 'nach', 'im', 'in', 'am', 'an',
  'auf', 'für', 'mit', 'von', 'zu', 'zum', 'zur', 'ist', 'sind', 'bist', 'hast', 'habe', 'kannst', 'kann', 'soll', 'sollst', 'willst',
  'was', 'wie', 'warum', 'wieso', 'nicht', 'kein', 'keine', 'so', 'ja', 'nein', 'ok', 'okay', 'internet', 'netz', 'web', 'online',
  'schwachsinn', 'quatsch', 'unsinn', 'blödsinn', 'immer', 'wieder', 'einfach', 'mehr', 'etwas', 'please', 'it', 'for', 'me', 'the',
};

List<String> contentWords(String t) => _content(t);

List<String> _content(String t) => [
      for (final w in t.toLowerCase().split(RegExp(r'[^\p{L}\d-]+', unicode: true)))
        if (w.length >= 2 && !_filler.contains(w) && !_searchVerb.hasMatch(w)) w
    ];

/// Wörter, die nur sagen, WIE gesucht werden soll, nicht WONACH
final _how = RegExp(
    r'^(hab\w*|hat|nutz\w*|benutz\w*|verwend\w*|nimm|finden?|zeig\w*|aktuell\w*|neue?[nrs]?|neuere\w*|neueste\w*|heutige\w*|stand|jahr\w*|daten|info\w*|quelle\w*|'
    r'ergebnis\w*|treffer|antwort\w*|veraltet\w*|alte?[nrs]?|schon|bereits|längst|inzwischen|mittlerweile|dafür|hierzu|damit|dabei|heuer|mein\w*|gemeint|'
    r'sein|wäre|eigentlich|lieber|nochmals?|erneut|eben|halt|use|using|current|latest|year|we|have|are|now|a|an)$',
    caseSensitive: false);
final _year = RegExp(r'^(19|20)\d\d$');
final _howOrder = RegExp(
    r'\b(nutz\w*|benutz\w*|verwend\w*|nimm|use)\b.{0,20}\b(internet|netz|web|websuche)\b|\b(wir haben|es ist|wir sind( im jahr)?|we are in|it is)\s+(\w+\s+)?20\d\d\b|'
    r'\baktuelle\w* (suche|daten|infos?|ergebnisse|quellen)\b',
    caseSensitive: false);

List<String> _topic(String t) => [for (final w in _content(t.replaceFirst(RegExp(r'^\s*/[\wäöüß-]+\s*'), ''))) if (!_how.hasMatch(w) && !_year.hasMatch(w)) w];

/// Ist die Nachricht nur eine Vorgabe zur vorigen Frage („Wir haben 2027, nutze das Internet für eine aktuelle Suche“)?
/// Liefert diese Frage, sonst ''.
String meantQuestion(String input, List<String> earlierUser) {
  final t = input.trim();
  if (t.isEmpty || t.length > 200 || t.startsWith('/') || isThanksOnly(t)) return '';
  final own = _topic(t);
  final order = _howOrder.hasMatch(t);
  final year = _content(t).any(_year.hasMatch);
  if (!(own.isEmpty && (order || year) || own.length == 1 && order)) return '';
  for (final prev in earlierUser.reversed) {
    if (_topic(prev).length >= 2 && !deniesCapability(prev)) return prev.replaceFirst(RegExp(r'^\s*/[\wäöüß-]+\s*'), '').trim();
  }
  return '';
}

/// Suchbegriffe: aus der Nachricht – ist sie nur ein Nachsatz („Du suchst sonst auch“, „such genauer“, „?“)
/// oder eine Vorgabe („nutze das Internet“, „wir haben 2027“), aus der letzten inhaltlichen Frage davor.
String searchQueryFrom(String input, List<String> earlierUser) {
  final years = [for (final w in _content(input)) if (_year.hasMatch(w)) w];
  final meant = meantQuestion(input, earlierUser);
  if (meant.isNotEmpty) {
    final add = [for (final w in _topic(input)) w, ...years];
    final prev = [for (final w in _content(meant)) if (!_how.hasMatch(w) && !(years.isNotEmpty && _year.hasMatch(w)) && !add.contains(w)) w];
    return [...prev.take(10 - add.length.clamp(0, 5)), ...add.take(5)].join(' ');
  }
  final topic = _topic(input);
  // „Nutze das Internet und such das Wetter in Paris“: ohne die Vorgabe suchen
  if (topic.length >= 2 && _howOrder.hasMatch(input)) return [...topic.take(9), ...years.take(1)].join(' ');
  final own = _content(input.replaceFirst(RegExp(r'^\s*/[\wäöüß-]+\s*'), ''));
  if (own.length >= 3) return own.take(10).join(' ');
  for (final prev in earlierUser.reversed) {
    final c = _content(prev.replaceFirst(RegExp(r'^\s*/[\wäöüß-]+\s*'), ''));
    if (c.length >= 3 && !deniesCapability(prev)) {
      final merged = [...c, for (final w in own) if (!c.contains(w)) w];
      return merged.take(10).join(' ');
    }
  }
  return own.isEmpty ? input.trim() : own.join(' ');
}

// ---------------------------------------------------------------- Unzufriedenheit

final _frustrated = RegExp(
    r'\b(schwachsinn|quatsch|unsinn|blödsinn|bullshit|nutzlos|unbrauchbar|stimmt nicht|falsch|so nicht|nicht das|verstehst du nicht|'
    r'hab ich (doch )?(schon )?gesagt|nochmal|noch ?mal|wieder nicht|warum (nutzt|machst|kannst) du (das )?(nicht|kein)|du bist (aber|doch) (ein )?agent|'
    r'wrong|useless|not what i)\b',
    caseSensitive: false);

/// Klingt die Nachricht nach Unzufriedenheit mit der vorigen Antwort?
bool soundsFrustrated(String text) => _frustrated.hasMatch(text) || RegExp(r'^\s*\?+\s*$').hasMatch(text);

// ---------------------------------------------------------------- Wochenbericht

/// Eine Runde (Frage → Antwort) für den Qualitätsbericht.
class QualityTurn {
  QualityTurn({
    required this.chat,
    required this.time,
    required this.question,
    required this.answer,
    this.error,
    this.truncated = false,
    this.rating,
    this.feedback = '',
    this.model = '',
    this.tools = const [],
    this.nextUser = '',
    this.seconds,
    this.toolErrors = const [],
    this.tps,
  });
  final String chat;
  final DateTime time;
  final String question;
  final String answer;
  final String? error;
  final bool truncated;
  final int? rating;
  final String feedback;
  final String model;
  final List<String> tools;
  final String nextUser;
  final int? seconds;

  /// Werkzeuge, die in dieser Runde mit Fehler endeten
  final List<String> toolErrors;

  /// Tokens pro Sekunde (Tempo des Modells)
  final double? tps;
}

/// Ein Problem einer Runde.
class QualityIssue {
  QualityIssue(this.turn, this.kinds);
  final QualityTurn turn;
  final List<String> kinds;
}

double _jaccard(String a, String b) {
  final x = _content(a).toSet(), y = _content(b).toSet();
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / x.union(y).length;
}

/// Was an dieser Runde schiefging (leer = nichts).
List<String> issueKinds(QualityTurn t) => [
      if (t.error != null && t.error!.isNotEmpty) 'Fehler',
      if (t.answer.contains('_(gestoppt)_')) 'Abgebrochen',
      if (t.error == null && t.answer.trim().isEmpty) 'Keine Antwort',
      if (deniesCapability(t.answer)) 'Absage („kann ich nicht“)',
      if (t.truncated) 'Abgeschnitten',
      if (t.rating != null && t.rating! < 0) 'Daumen runter',
      if (t.answer.contains('Nicht geprüfte Quelle entfernt') || t.answer.contains('Source not verified')) 'Quelle erfunden',
      if (t.nextUser.isNotEmpty && soundsFrustrated(t.nextUser)) 'Nutzer unzufrieden',
      if (t.nextUser.isNotEmpty && _jaccard(t.question, t.nextUser) >= 0.6) 'Frage wiederholt',
      if ((t.seconds ?? 0) >= 180) 'Sehr langsam',
    ];

List<QualityIssue> findIssues(Iterable<QualityTurn> turns) => [
      for (final t in turns)
        if (issueKinds(t) case final k when k.isNotEmpty) QualityIssue(t, k)
    ];

String _cut(String t, int n) {
  final one = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.length > n ? '${one.substring(0, n)} …' : one;
}

String _d(DateTime d) => '${d.day}.${d.month}.${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Der Bericht als Markdown – zum Weitergeben an die Entwicklung (oder an eine KI zur Analyse).
String qualityReportMarkdown({
  required DateTime from,
  required DateTime to,
  required int turnCount,
  required List<QualityIssue> issues,
  required List<String> logErrors,
  String summary = '',
  String version = '',
  String device = '',
  List<String> models = const [],
}) {
  final b = StringBuffer('# Belvin – Qualitätsbericht\n\n');
  b.writeln('Zeitraum: ${_d(from)} – ${_d(to)}  ');
  if (version.isNotEmpty) b.writeln('Version: $version  ');
  if (device.isNotEmpty) b.writeln('Gerät: $device  ');
  if (models.isNotEmpty) b.writeln('Modelle: ${models.join(', ')}  ');
  b.writeln('Runden: $turnCount · mit Problem: ${issues.length}'
      '${turnCount == 0 ? '' : ' (${(issues.length * 100 / turnCount).round()} %)'}');
  if (summary.trim().isNotEmpty) {
    b.writeln('\n## Zusammenfassung\n\n${summary.trim()}');
  }
  final kinds = <String, int>{}, byModel = <String, int>{}, byTool = <String, int>{};
  for (final i in issues) {
    for (final k in i.kinds) {
      kinds[k] = (kinds[k] ?? 0) + 1;
    }
    final m = i.turn.model.isEmpty ? 'unbekannt' : i.turn.model;
    byModel[m] = (byModel[m] ?? 0) + 1;
    for (final t in i.turn.tools.isEmpty ? const ['(kein Werkzeug)'] : i.turn.tools.toSet()) {
      byTool[t] = (byTool[t] ?? 0) + 1;
    }
  }
  void table(String title, Map<String, int> m) {
    if (m.isEmpty) return;
    b.writeln('\n## $title\n\n| | Anzahl |\n|---|---|');
    for (final e in (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))) {
      b.writeln('| ${e.key} | ${e.value} |');
    }
  }

  table('Probleme nach Art', kinds);
  table('Probleme nach Modell', byModel);
  table('Probleme nach Werkzeug', byTool);
  if (issues.isNotEmpty) {
    b.writeln('\n## Einzelne Fälle\n');
    for (final (n, i) in issues.indexed) {
      final t = i.turn;
      b.writeln('### ${n + 1}. ${_cut(t.question, 80)}');
      b.writeln('- **Wann:** ${_d(t.time)} · Chat „${_cut(t.chat, 50)}“');
      b.writeln('- **Problem:** ${i.kinds.join(', ')}');
      if (t.model.isNotEmpty) b.writeln('- **Modell:** ${t.model}${t.seconds == null ? '' : ' · ${t.seconds} s'}');
      b.writeln('- **Werkzeuge:** ${t.tools.isEmpty ? 'keine' : t.tools.join(', ')}');
      b.writeln('- **Frage:** ${_cut(t.question, 400)}');
      if (t.error != null && t.error!.isNotEmpty) b.writeln('- **Fehler:** ${_cut(t.error!, 300)}');
      if (t.answer.trim().isNotEmpty) b.writeln('- **Antwort:** ${_cut(t.answer, 500)}');
      if (t.feedback.isNotEmpty) b.writeln('- **Kommentar:** ${_cut(t.feedback, 300)}');
      if (t.nextUser.isNotEmpty) b.writeln('- **Danach schrieb der Nutzer:** ${_cut(t.nextUser, 200)}');
      b.writeln();
    }
  }
  if (logErrors.isNotEmpty) {
    b.writeln('\n## Fehler im Protokoll (${logErrors.length})\n\n```');
    for (final l in logErrors.take(80)) {
      b.writeln(_cut(l, 300));
    }
    b.writeln('```');
  }
  return b.toString();
}

/// Auftrag an das Modell: Themen zusammenfassen, die nicht beantwortet werden konnten.
String qualitySummaryPrompt(List<QualityIssue> issues) {
  final lines = [
    for (final i in issues.take(40)) '- [${i.kinds.join(', ')}] ${_cut(i.turn.question, 160)}',
  ].join('\n');
  return 'Hier sind Anfragen an einen KI-Assistenten aus der letzten Woche, die nicht gut beantwortet wurden, mit der Art des Problems:\n'
      '$lines\n\n'
      'Fasse in 3 bis 6 Stichpunkten zusammen, welche THEMEN bzw. Arten von Aufgaben nicht beantwortet werden konnten '
      'und was die wahrscheinliche Ursache ist (z. B. Websuche nicht genutzt, Modell zu klein, Werkzeug fehlt). '
      'Nur die Stichpunkte, auf Deutsch, keine Einleitung.';
}

/// Abgeschnittene Antwort („Ich habe **keinen direkten, akt“): bis zum letzten ganzen Satz kürzen,
/// offene Fettschrift schließen.
String trimToSentence(String text) {
  var t = text.trimRight();
  final m = RegExp(r'[.!?:](\*\*)?(?=\s)|\n').allMatches('$t ').lastOrNull;
  if (m != null && m.end >= 12 && m.end < t.length) t = t.substring(0, m.end).trimRight();
  if ('**'.allMatches(t).length.isOdd) t = t.replaceFirst(RegExp(r'\*\*(?!.*\*\*)', dotAll: true), '');
  return t;
}

// ---------------------------------------------------------------- Gerede über die Frage

/// Sätze, in denen das Modell über die Frage, „den Benutzer“ oder sein Vorgehen redet statt zu antworten.
final _metaSentence = RegExp(
    r'(\b(der|den|dem|des) (benutzer|nutzer|user|anwender)s?\b|'
    r'\bdie (frage|anfrage)\b[^.!?\n]{0,60}\b(ist|wirkt|scheint|bleibt)\b[^.!?\n]{0,25}\b(vage|unklar|unspezifisch|mehrdeutig|allgemein|ungenau)|'
    r'\bich muss (zuerst |erst )?(wissen|verstehen|klären|herausfinden)\b|'
    r'\bich werde (eine |ihm |dem nutzer )?(allgemeine |kurze |präzise )?antwort geben\b|'
    r'\b(werde|will|sollte) ich [^.!?\n]{0,40}\b(nach klärung fragen|nachfragen|eine antwort formulieren)\b|'
    r'\bantworte ich (daher |deshalb |also )?(basierend auf|auf grundlage|aus) (meinem|meinen) (allgemeinen )?wissen\b|'
    r'\bda ich (aber |jedoch )?keine (spezifischen? )?(kontextinformationen?|informationen|werkzeuge|tools)\b|'
    r'\bmeine antwort (sollte|muss|wird)\b|\bum eine (präzise|gute|hilfreiche) antwort (geben|zu geben)\b|'
    r'\bthe user (is|wants|asks|asked)\b|\bi (need|have) to (know|clarify)\b)',
    caseSensitive: false);

List<String> _sentences(String t) => [
      for (final m in RegExp(r'[^.!?\n]+[.!?]*\s*|\n+').allMatches(t)) m.group(0)!,
    ];

/// Besteht die Antwort überwiegend aus Gerede über die Frage?
bool isMetaAnswer(String text) {
  final s = _sentences(text).where((x) => x.trim().length > 3).toList();
  if (s.isEmpty) return false;
  final meta = s.where((x) => _metaSentence.hasMatch(x)).length;
  return meta >= 2 && meta * 2 >= s.length || (s.length == 1 && meta == 1);
}

/// Einzelne Meta-Sätze aus einer sonst guten Antwort streichen (bleibt nichts übrig: unverändert).
String stripMetaSentences(String text) {
  if (!_metaSentence.hasMatch(text)) return text;
  // Listen, Tabellen, Code: nicht anfassen – dort stehen „Nutzer“ & Co. als Inhalt
  if (RegExp(r'^\s*([-*•|]|\d+\.|```)', multiLine: true).hasMatch(text)) {
    final paras = text.split(RegExp(r'\n\s*\n'));
    final kept = [for (final p in paras) if (!(isMetaAnswer(p) && !RegExp(r'^\s*([-*•|]|\d+\.)', multiLine: true).hasMatch(p))) p];
    final r = kept.join('\n\n').trim();
    return r.isEmpty ? text : r;
  }
  final kept = _sentences(text).where((x) => !_metaSentence.hasMatch(x)).join().trim();
  return kept.length < 15 ? text : kept;
}

// ---------------------------------------------------------------- Ausweichende Antworten

final _notUnderstood = RegExp(
    r'(nicht (ganz |richtig |genau )?verstanden|nicht verstehen|unverständlich|kannst du (das |es |deine frage )?(bitte )?(noch ?mal |nochmals )?(wiederholen|anders formulieren|genauer sagen)|'
    r'bitte wiederhol|sag (das|es) (bitte )?(noch ?mal|nochmals)|did ?n.t (quite )?(catch|understand)|could you (please )?repeat)',
    caseSensitive: false);

/// Hat der Nutzer etwas gefragt oder aufgezählt (statt nur etwas mitzuteilen)?
bool asksSomething(String input) =>
    input.contains('?') ||
    RegExp(r'\b(erstens|zweitens|drittens|viertens|first(ly)?|second(ly)?)\b|^\s*(\d+[.)]|[-*•])\s', caseSensitive: false, multiLine: true)
        .hasMatch(input) ||
    // Wunsch oder Auftrag ohne Fragezeichen („Ich hätte eine Liste gebraucht“, „Mach mir …“)
    RegExp(r'\b(brauch\w*|gebraucht|hätte gern\w*|möchte|will|wollte|kannst|könntest|würdest|mach\w*|erstell\w*|schreib\w*|liste|checkliste)\b',
            caseSensitive: false)
        .hasMatch(input);

/// Nur ein Dank oder eine Bestätigung („Okay, danke dir.“, „Passt, super.“) – keine Zusage zu einem Angebot.
/// Darauf kurz reagieren, ohne Werkzeuge und ohne Internet.
bool isThanksOnly(String input) {
  final t = input.trim().toLowerCase();
  if (t.length > 60 || !RegExp(r'dank|thank|thx').hasMatch(t)) return false;
  return RegExp(r'^(?:(?:ok(?:ay)?|okey|gut|sehr gut|super|perfekt|passt|prima|toll|top|cool|alles klar|klar|ja|vielen|lieben|herzlichen|'
          r'danke(?:schön| schön| sehr)?|dank|thanks?|thank you|thx|dir|euch|ihnen|für alles|für die (?:info|hilfe|antwort))[\s,.!]*)+$')
      .hasMatch(t);
}

/// Will der Nutzer eine Liste (Einkaufs-, Termin-, To-do-Liste, „Liste mit folgenden Punkten“)?
/// Dann schreibt das Modell die Liste – statt im Web nach den einzelnen Punkten zu suchen.
bool wantsList(String input) {
  final t = input.toLowerCase();
  return RegExp(r'\b(to-?do|checkliste|einkaufsliste|packliste|terminliste|termingliste|aufgabenliste|merkliste|liste)\b').hasMatch(t) &&
      !RegExp(r'\b(such\w*|recherch\w*|öffnungszeit\w*|im (internet|netz|web)|google|preise? (von|für|vergleich))\b').hasMatch(t);
}

/// Weicht die Antwort aus, obwohl eine klare Nachricht da ist? – „Hab dich nicht verstanden, wiederhol bitte“
/// bei einem langen, lesbaren Text, oder nur „Alles klar.“/👍 auf eine Frage bzw. Aufzählung.
/// Liefert den Hinweis für einen zweiten Versuch (null = Antwort ist in Ordnung).
String? evasiveAnswerHint(String answer, String userInput) {
  final a = answer.trim();
  final words = userInput.trim().split(RegExp(r'\s+')).where((w) => w.length > 1).length;
  if (a.length < 220 && words >= 5 && _notUnderstood.hasMatch(a)) {
    return 'Du hast geantwortet, du hättest nichts verstanden – die Nachricht ist aber lesbar. Die Spracherkennung macht kleine Fehler: '
        'rate wohlwollend, was gemeint ist, und antworte jetzt darauf.';
  }
  final bare = a.replaceAll(RegExp(r'[\s.!👍🙏👌😊]+'), ' ').trim().toLowerCase();
  if (asksSomething(userInput) && words >= 4 && (bare.isEmpty || RegExp(r'^(alles klar|ok(ay)?|verstanden|gut|notiert|got it|sure)$').hasMatch(bare))) {
    return 'Die Nachricht enthält eine Frage oder eine Aufzählung von Aufgaben – „Alles klar“ reicht nicht. Beantworte die Fragen '
        'und erledige oder bestätige die Punkte konkret (z. B. als Liste oder Erinnerungen anlegen).';
  }
  return null;
}


/// Antwort ist nur eine Bestätigung ohne Inhalt („Alles klar 👍“, „Alles“, „👍“, „Ok.“)?
bool isAckOnly(String answer) {
  final t = answer
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\s]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (answer.trim().isEmpty) return false;
  return RegExp(r'^(alles( klar)?|ok(ay)?|okey|gut|verstanden|in ordnung|passt|klar|super|prima|alright|got it)?$').hasMatch(t);
}
