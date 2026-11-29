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
  for (final u in [
    Uri.https('html.duckduckgo.com', '/html/', {'q': 'EuroMillionen Gewinnzahlen', 'kl': 'de-de'}),
    Uri.https('www.bing.com', '/search', {'q': 'EuroMillionen Gewinnzahlen', 'setlang': 'de', 'cc': 'AT'}),
  ]) {
    try {
      final h = await httpGetText(u);
      print('ROH ${u.host}: ${h.length} Zeichen; result__body=${h.contains('result__body')} b_algo=${h.contains('b_algo')} '
          'anomaly=${h.contains('anomaly')} captcha=${h.toLowerCase().contains('captcha')}');
      final k = h.indexOf(u.host.contains('bing') ? 'b_algo' : 'result__body');
      if (k > 0) print('ROH ${u.host} block: ${h.substring(k, (k + 1500).clamp(0, h.length)).replaceAll('\n', ' ')}');
      final hits = u.host.contains('bing') ? WebSearchTool.parseBing(h) : WebSearchTool.parseDuckDuckGo(h);
      print('ROH ${u.host}: ${hits.length} Treffer: ${hits.take(3).map((x) => '${x.title} <${x.url}>').join(' ; ')}');
    } catch (err) {
      print('ROH ${u.host}: FEHLER $err');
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
