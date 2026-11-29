// Prüft echte Webdienste (nur in CI mit Internet): Börsenkurse, Suchmaschinen, Auszüge.
import 'package:agent_engine/agent_engine.dart';

Future<void> main() async {
  for (final n in ['Apple', 'Anthropic', 'Voestalpine', 'BTC-USD']) {
    try {
      final q = await fetchQuote(httpGetText, n);
      print('KURS $n → ${q == null ? 'kein Treffer' : speakQuote(q)}');
    } catch (e) {
      print('KURS $n → FEHLER $e');
    }
  }
  for (final e in [
    ('Yahoo', Uri.https('search.yahoo.com', '/search', {'p': 'EuroMillionen Gewinnzahlen', 'ei': 'UTF-8'}), 'yahoo.com'),
    ('Brave', Uri.https('search.brave.com', '/search', {'q': 'EuroMillionen Gewinnzahlen', 'source': 'web'}), 'brave.com'),
  ]) {
    try {
      final h = await httpGetText(e.$2);
      final hits = WebSearchTool.parseGeneric(h, e.$3);
      print('ENGINE ${e.$1}: ${h.length} Zeichen, ${hits.length} Treffer');
      for (final x in hits.take(5)) {
        print('   · ${x.title} | ${x.url} | ${x.snippet.substring(0, x.snippet.length.clamp(0, 120))}');
      }
    } catch (err) {
      print('ENGINE ${e.$1}: FEHLER $err');
    }
  }
  for (final q in ['Apple Aktie aktueller Kurs', 'EuroMillionen Gewinnzahlen aktuell']) {
    final (hits, used, errors) = await WebSearchTool.searchAllEngines(q, httpGetText);
    print('SUCHE "$q" → ${hits.length} Treffer über $used; Fehler: ${errors.join(' | ')}');
    final ex = await WebSearchTool.autoRead(hits, q, httpGetText);
    for (final e in ex) {
      print('  ${e.replaceAll('\n', ' ⏎ ').substring(0, e.length.clamp(0, 400))}');
    }
    for (final h in hits.take(3)) {
      print('  - ${h.title} | ${h.url.substring(0, h.url.length.clamp(0, 90))} | gn=${decodeGoogleNewsUrl(h.url)}');
    }
  }
}
