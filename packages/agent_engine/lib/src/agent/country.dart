// Welches Land gilt? Behörden, Pension, Steuern, Fristen sind je Land verschieden – kleine Modelle antworten sonst
// gern mit den Regeln aus Deutschland, auch wenn ausdrücklich nach Österreich gefragt wurde.

/// Kürzel (at, de, ch) zur Landesvorwahl aus den Einstellungen; '' = unbekannt.
String countryOfDialCode(String code) => switch (code.replaceAll(RegExp(r'\D'), '')) { '43' => 'at', '49' => 'de', '41' => 'ch', _ => '' };

const countryNames = {'at': 'Österreich', 'de': 'Deutschland', 'ch': 'Schweiz'};

final _named = {
  'at': RegExp(r'österreich|oesterreich|\baustria\b|\b(wien|niederösterreich|oberösterreich|steiermark|salzburg|tirol|kärnten|vorarlberg|burgenland|graz|linz|innsbruck|klagenfurt)\b', caseSensitive: false),
  'de': RegExp(r'deutschland|\bgermany\b|bundesdeutsch|\bin (berlin|hamburg|münchen|köln|frankfurt|bayern|sachsen|hessen)\b', caseSensitive: false),
  'ch': RegExp(r'\bschweiz|\bswitzerland\b|\bin (zürich|bern|basel|genf)\b', caseSensitive: false),
};

/// Alle Länder, die der Text nennt.
Set<String> countriesIn(String text) => {for (final e in _named.entries) if (e.value.hasMatch(text)) e.key};

/// Das Land, das für diese Frage gilt: das genannte, sonst das des Nutzers. '' = keines oder mehrere (Vergleich).
String countryFor(String question, String home) {
  final named = countriesIn(question);
  return named.isEmpty ? home : (named.length == 1 ? named.first : '');
}

final _official = RegExp(
    r'\b(pension(?!at)\w*|rente\b|renten\w*|ruhestand\w*|korridor\w*|steuer(?!ung|n\b|e\b|e?st\b|t\b|rad|gerät)\w*|\w*steuer|finanzamt\w*|finanzonline|arbeitnehmerveranlagung|umsatzsteuer\w*|karenz\w*|elternzeit|elterngeld|'
    r'kindergeld|kinderbetreuungsgeld|familienbeihilfe|arbeitslos\w*|kündigungsfrist\w*|abfertigung|abfindung|pflegegeld|pflegestufe\w*|sozialversicherung\w*|krankenkasse\w*|'
    r'krankenversicherung\w*|e-card|krankenstand|krankengeld|mindestsicherung|sozialhilfe|bürgergeld|mutterschutz|wochengeld|reisepass|personalausweis|führerschein\w*|'
    r'meldezettel|ummeld\w*|hauptwohnsitz|zulassung|scheidung|unterhalt|testament|erbschaft\w*|erbrecht|mietrecht\w*|mietvertrag\w*|staatsbürgerschaft|visum|aufenthaltstitel|'
    r'förderung\w*|beihilfe\w*|gewerbeschein|gewerbeanmeldung|vignette|maut|mindestlohn|kollektivvertrag\w*|behörde\w*|gesetzlich\w*|rechtslage|'
    r'tax(es)?|retire\w*|social security|parental leave)\b',
    caseSensitive: false);

/// Hängt die Antwort vom Land ab (Recht, Behörden, Geld vom Staat)?
bool isOfficialTopic(String text) => _official.hasMatch(_guesthouse.hasMatch(text) ? text.replaceAll(RegExp(r'\bpension(en)?\b', caseSensitive: false), ' ') : text);

/// „Eine Pension am Wörthersee“ ist eine Unterkunft.
final _guesthouse = RegExp(r'zimmer|übernacht|hotel|urlaub|frühstück|pension(en)? (am|bei|nahe|in der nähe)\b', caseSensitive: false);

final _asks = RegExp(r'\?|^\s*(was|wie|wann|wo|wer|welche\w*|ab wann|kann|darf|muss|möchte|erklär|hilf|sag|zeig)\b|\b(möchte|will|schritte|voraussetzung\w*|was brauch\w*)\b', caseSensitive: false);
final _writes = RegExp(r'^\s*(bitte )?(schreib|verfass|formulier|entwirf|übersetz|korrigier|fass)\w*\b', caseSensitive: false);

/// „Was steht in meinen Unterlagen …“ – das steht nicht im Web.
final _ownPapers = RegExp(r'\b(mein|unser)\w* (unterlagen|dokument\w*|datei\w*|mails?|notizen|kalender|vertrag|mietvertrag|wissen\w*)|im (anhang|dokument)', caseSensitive: false);

/// Eine Frage, die man nur mit aktuellen amtlichen Angaben richtig beantwortet – auch wenn es um „meine Mutter“ geht.
bool needsOfficialSource(String text) {
  final t = text.trim();
  return t.length >= 8 && t.length <= 600 && !t.startsWith('/') && !_ownPapers.hasMatch(t) && !_writes.hasMatch(t) && isOfficialTopic(t) && _asks.hasMatch(t);
}

/// Hinweis ans Modell, welches Land gilt.
String countryRule(String country) => switch (country) {
      'at' => '[LAND: Österreich. Es gelten nur österreichisches Recht, österreichische Stellen und österreichische Begriffe: '
          'Pension (nicht Rente), Pensionsversicherungsanstalt PV, Finanzamt Österreich und FinanzOnline, AMS, ÖGK, Familienbeihilfe, Karenz, Jänner. '
          'Altersgrenzen, Fristen, Rechner und Behörden aus Deutschland sind hier falsch – nenne sie nicht. '
          'Zahlen und Fristen nur aus den Suchtreffern (oesterreich.gv.at, Ministerien, pv.at). Hast du keine, sag das und nenne die zuständige Stelle. '
          'Sprich den Nutzer mit „du“ an.]',
      'de' => '[LAND: Deutschland. Es gelten nur deutsches Recht und deutsche Stellen, keine Regeln aus Österreich oder der Schweiz. '
          'Zahlen und Fristen nur aus den Suchtreffern (bund.de, Behörden). Hast du keine, sag das. Sprich den Nutzer mit „du“ an.]',
      'ch' => '[LAND: Schweiz. Es gelten nur Schweizer Recht und Schweizer Stellen (AHV, Kanton, Gemeinde), keine Regeln aus Deutschland oder Österreich. '
          'Zahlen und Fristen nur aus den Suchtreffern (ch.ch, admin.ch). Hast du keine, sag das. Sprich den Nutzer mit „du“ an.]',
      _ => '',
    };

/// Suchanfrage um das Land ergänzen, wenn es für die Frage zählt und noch fehlt.
String countryQuery(String query, String question, String country) {
  if (country.isEmpty || !(isOfficialTopic(question) || isOfficialTopic(query)) || countriesIn(query).isNotEmpty) return query;
  return '$query ${countryNames[country] ?? ''}'.trim();
}

final _officialHosts = {
  'at': RegExp(r'(\.gv\.at|(^|\.)(pv|ams|oegk|gesundheitskasse|svs|arbeiterkammer|wko|sozialversicherung|bvaeb|help)\.(at|gv\.at))$'),
  'de': RegExp(r'(^|\.)(bund|deutsche-rentenversicherung|arbeitsagentur|elster|bundesregierung|service|bmas|bzst)\.de$'),
  'ch': RegExp(r'(^|\.)(admin|ch|ahv-iv)\.ch$'),
};

/// Rang eines Treffers: 0 = amtlich im richtigen Land, 1 = sonst, 2 = aus einem anderen Land.
int countryRank(String url, String country) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  if (_officialHosts[country]?.hasMatch(host) ?? false) return 0;
  final other = _officialHosts.entries.any((e) => e.key != country && e.value.hasMatch(host));
  final tld = host.split('.').last;
  return other || (countryNames.containsKey(tld) && tld != country) ? 2 : 1;
}

final _traces = {
  'de': RegExp(
      r'[Dd]eutsche[nr]? Rentenversicherung|\bDRV\b|Bundesagentur für Arbeit|\bJobcenter\b|Bürgergeld|\bELSTER\b|\bB[Aa][Ff](ö|Ö)G\b|\bSchufa\b|\bBGB\b|'
      r'Einwohnermeldeamt|Bundeszentralamt für Steuern|\bBMAS\b|[Dd]eutsche[nms]? (Recht|Gesetz)|Rente mit 6[37]'),
  'at': RegExp(r'Pensionsversicherungsanstalt|\bFinanzOnline\b|\bÖGK\b|\bAMS\b|[Öö]sterreichische[nms]? (Recht|Gesetz)'),
  'ch': RegExp(r'\bAHV\b|\bkantonale[nrs]? steueramt|\bSUVA\b'),
};

/// Stellen in der Antwort, die zu einem anderen Land gehören. Leer = passt (oder die Frage vergleicht Länder).
List<String> foreignTraces(String answer, String question, String country) {
  if (country.isEmpty || !isOfficialTopic('$question $answer')) return const [];
  final asked = countriesIn(question);
  return {
    for (final e in _traces.entries)
      if (e.key != country && !asked.contains(e.key))
        for (final m in e.value.allMatches(answer)) m.group(0)!,
  }.toList();
}

/// Zuständige Stelle zum Weiterlesen: (Name, Adresse).
(String, String)? officialPlace(String question, String country) {
  final q = question.toLowerCase();
  bool has(String r) => RegExp(r).hasMatch(q);
  return switch (country) {
    'at' => has(r'pension|rente|ruhestand')
        ? ('Pensionsversicherung', 'https://www.pv.at')
        : has(r'steuer|finanz|veranlagung')
            ? ('Finanzministerium', 'https://www.bmf.gv.at')
            : has(r'arbeitslos|ams\b')
                ? ('AMS', 'https://www.ams.at')
                : ('oesterreich.gv.at', 'https://www.oesterreich.gv.at'),
    'de' => ('Bundesportal', 'https://verwaltung.bund.de'),
    'ch' => ('ch.ch', 'https://www.ch.ch'),
    _ => null,
  };
}
