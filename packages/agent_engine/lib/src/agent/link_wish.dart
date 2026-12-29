// „Gib mir den Link“: Adressen, die Belvin schon gefunden hat, gleich nennen – statt das Modell eine erfinden zu lassen.
// Dazu Fragen, bei denen eine falsche Antwort schadet (giftig, verträglich): immer nachschlagen.

/// Was die Spracherkennung aus „URL“ macht: „Ul“, „Uhrlein blenden“, „Urlen“.
String fixHeardUrl(String text) => text
    .replaceAllMapped(RegExp(r'\b[Uu]hrlein[ -]?blenden\b'), (_) => 'URL einblenden')
    .replaceAllMapped(RegExp(r'\b(den|der|die|das|dem|einen|eine|einem|ein|keinen|keine|exakten|genauen|richtigen|genaue|exakte|the|an?) (?:Ul|Uhrl|Uhrlein|Urlen|Urle|Url|U\.? ?R\.? ?L\.?)\b'), (m) => '${m.group(1)} URL');

final _linkWord = RegExp(r'\b(urls?|links?|web-?adressen?|internet-?adressen?|homepage-?adresse)\b', caseSensitive: false);
final _linkOther = RegExp(r'\b(verlink\w*|link(e[rsn]?|s)\b(?! zu)|was ist (ein|eine) (url|link)|kürz\w*|qr)', caseSensitive: false);

/// Will der Nutzer eine Adresse haben? [before] = seine vorige Nachricht („Kannst du mir den zeigen?“).
bool wantsLink(String text, {String before = ''}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 220 || t.contains('http')) return false;
  if (_linkWord.hasMatch(t)) return !RegExp(r'was ist (ein|eine) (url|link)|\bqr\b|kürz', caseSensitive: false).hasMatch(t) && !RegExp(r'^\s*(schreib|erstell|bau)\w*\b', caseSensitive: false).hasMatch(t);
  return before.isNotEmpty && _linkWord.hasMatch(before) && t.length < 60 && RegExp(r'\b(den|ihn|die|sie|das|es|it|that)\b.*\b(zeig\w*|geb\w*|gib|schick\w*|nenn\w*|öffne\w*|show|give|open)|\b(zeig|gib|schick|nenn|öffne)\w*\b.*\b(den|ihn|die|sie|das|es)\b', caseSensitive: false).hasMatch(t);
}

const _filler = {
  'url', 'urls', 'link', 'links', 'adresse', 'webadresse', 'seite', 'webseite', 'website', 'online', 'shop', 'onlineshop', 'genau', 'genauen', 'exakt', 'exakten', 'direkt',
  'zeigen', 'geben', 'nennen', 'schicken', 'kannst', 'könntest', 'bitte', 'nachschauen', 'damit', 'dass', 'möchte', 'haben', 'habe', 'noch', 'immer', 'keinen', 'keine', 'einblenden',
  'draufklicken', 'klicken', 'kopieren', 'einen', 'eine', 'aber', 'nicht', 'mein', 'meine', 'mich', 'dich', 'für', 'einkaufen', 'kaufen', 'bestellen', 'dazu', 'davon', 'jetzt', 'schon', 'please', 'show', 'give',
};

List<String> _words(String s) => [for (final w in s.toLowerCase().split(RegExp(r'[^a-zäöüß0-9]+'))) if (w.length >= 4 && !_filler.contains(w)) w];

/// Passende Adressen aus dem, was schon gefunden wurde (Neuestes zuerst): (Titel, Adresse). Leer = nichts Passendes, dann suchen.
List<(String, String)> pickLinks(List<(String, String)> found, String ask, String topic, String country, {int max = 3}) {
  final asked = _words(ask), about = _words(topic);
  bool stem(String hay, String w) => hay.contains(w) || (w.length >= 6 && hay.contains(w.substring(0, w.length - 2))) || RegExp(r'[a-zäöüß0-9]{5,}').allMatches(hay).any((m) => w.startsWith(m.group(0)!));
  final scored = <(double, int, (String, String))>[];
  final seen = <String>{};
  for (final (i, l) in found.indexed) {
    final u = Uri.tryParse(l.$2);
    if (u == null || u.host.isEmpty || !seen.add('${u.host}${u.path}'.replaceAll(RegExp(r'^www\.|/$'), ''))) continue;
    final hay = '${l.$1} ${l.$2}'.toLowerCase();
    final hits = asked.where((w) => stem(hay, w)).length;
    // Wonach ausdrücklich gefragt wurde, muss vorkommen – sonst wäre es der falsche Link
    if (asked.isNotEmpty && hits == 0) continue;
    final tld = u.host.split('.').last;
    final score = hits * 3 + about.toSet().where((w) => stem(hay, w)).length + (country.isNotEmpty && tld == country ? 6.0 : 0.0) - i * 0.05;
    scored.add((score, i, l));
  }
  scored.sort((a, b) => b.$1 != a.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
  return [for (final s in scored.take(max)) s.$3];
}

final _safety = RegExp(
    r'\b(un)?giftig\w*|\bgift\b|vergift\w*|\bverträgt sich\b|wechselwirkung\w*|\b(hund|katze|kaninchen|baby|kleinkind|schwanger\w*)\w*\b.*\b(essen|fressen|trinken|gefährlich|schädlich|verträg\w*|verboten)\b|'
    r'\b(poisonous|toxic|non-toxic)\b|safe for (dogs|cats|babies|kids)',
    caseSensitive: false);

/// Eine falsche Entwarnung kann hier schaden.
bool needsSafetySource(String text) => text.trim().length >= 8 && text.length <= 600 && _safety.hasMatch(text) && !RegExp(r'^\s*(schreib|übersetz|formulier)', caseSensitive: false).hasMatch(text);

/// Dinge, die zuletzt aufgezählt wurden („Lavendel, Petunien und Ringelblumen“) – für „sind die giftig?“.
List<String> listedThings(String text) => {
      for (final m in RegExp(r'[A-ZÄÖÜ][\wäöüß-]+(?:, [A-ZÄÖÜ][\wäöüß-]+)*,? (?:und|oder|and|or) [A-ZÄÖÜ][\wäöüß-]+').allMatches(text))
        ...m.group(0)!.split(RegExp(r', | (?:und|oder|and|or) ')).map((w) => w.trim()).where((w) => w.length > 2),
      for (final m in RegExp(r'^- (?:\[[ x]\] )?([A-ZÄÖÜ][\wäöüß -]{2,30})$', multiLine: true).allMatches(text)) m.group(1)!.trim(),
    }.toList();

String safetyRule(String country) => '[SICHERHEIT: Nenne etwas nur dann ungiftig oder unbedenklich, wenn ein Treffer das ausdrücklich für genau diese Sache und genau dieses Tier bzw. diese Person sagt. '
    'Geh jede Sache einzeln durch. Sagt ein Treffer „giftig“, sag das klar. Steht zu einer Sache nichts da, sag „dazu habe ich nichts Verlässliches gefunden“ und rate ab. '
    '${country == 'at' ? 'Bei Verdacht auf Vergiftung: Vergiftungsinformationszentrale 01 406 43 43, bei Tieren die Tierärztin.' : 'Bei Verdacht auf Vergiftung: Giftnotruf, bei Tieren die Tierärztin.'}]';
