// Internet-Tools. Jeder Aufruf fragt vorher über ToolContext.ensureNetwork
// den Nutzer (nur diese Frage / ganzer Chat / ablehnen).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'link_context.dart';
import 'country.dart';
import 'tool.dart';

List<AgentTool> networkTools() => [WebSearchTool(), WebFetchTool()];

class SearchHit {
  SearchHit(this.title, this.url, this.snippet, {this.image = ''});
  final String title;
  final String url;
  final String snippet;
  final String image;
}

class WebSearchTool extends AgentTool {
  WebSearchTool({this.fetcher = httpGetText});

  /// Austauschbar für Tests.
  final Future<String> Function(Uri uri) fetcher;

  /// Mehrere Suchmaschinen und zwei gelesene Seiten: im Mobilfunk reichen 20 s nicht
  @override
  Duration? get timeout => const Duration(seconds: 45);
  @override
  String get name => 'web_search';
  @override
  String get keywords => 'url web internet suche suchen google recherche aktuell heute neueste preis angebot';
  @override
  String get title => 'Websuche';
  @override
  String get description => 'Sucht im Internet und liefert Titel, Adresse und Kurztext der besten Treffer.';
  @override
  bool get requiresNetwork => true;
  @override
  List<ToolParam> get params => const [ToolParam('query', ParamType.string, 'Suchbegriffe')];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final asked = (args['query'] ?? '').toString().trim();
    if (asked.isEmpty) throw ToolException('query ist leer');
    // Recht, Pension, Steuer …: immer im richtigen Land suchen
    final land = countryFor('${ctx.userRequest} $asked', ctx.country);
    final q = countryQuery(asked, ctx.userRequest, land);
    // Schleifenbremse: dieselbe Suche nochmal oder mehr als 2 Suchen pro Antwort bringen nichts Neues
    final done = _searches[ctx] ??= <String>[];
    final key = simplifyQuery(q).toLowerCase();
    if (done.length >= 2 || done.contains(key)) {
      ctx.answerNow = true;
      return 'Keine weitere Suche (schon ${done.length}× gesucht – eine neue Suche liefert dieselben Treffer). '
          'Antworte JETZT mit dem, was in den Treffern und Auszügen steht. Steht die Antwort dort nicht, sag das kurz '
          'und nenne die beste Quelle als Link. Lies höchstens noch EINE Seite mit web_fetch, wenn ein Treffer die Antwort sicher enthält.';
    }
    done.add(key);
    await ctx.ensureNetwork('Websuche nach „$q“');
    final (found, used, errors) = await searchAllEngines(q, fetcher);
    // amtliche Seiten des Landes zuerst, Seiten aus anderen Ländern ans Ende
    var hits = land.isEmpty || !(isOfficialTopic(ctx.userRequest) || isOfficialTopic(q))
        ? found
        : [for (var r = 0; r < 3; r++) for (final h in found) if (countryRank(h.url, land) == r) h];
    // Nicht alles, was eine Suchmaschine liefert, gehört zur Frage: nur Passendes lesen, Unpassendes weglassen
    final fits = [for (final h in hits) if (fitsTopic(h.title, h.snippet, query: q, question: ctx.userRequest)) h];
    if (fits.length >= 3) hits = fits;
    if (hits.isEmpty) {
      return 'Websuche ohne Ergebnis (${errors.join('; ')}). '
          'Sag dem Nutzer den Grund und erfinde keine Treffer oder Links. Für Produkte/Preise kann site_search (z. B. geizhals) helfen.';
    }
    String fmt(SearchHit h) =>
        '- ${h.title}\n${h.snippet.isEmpty ? '' : '  ${h.snippet}\n'}${h.image.isEmpty ? '' : '  Bild: ${h.image}\n'}  Link: ${h.url}';
    // Die besten Treffer gleich lesen: spart dem Modell eine (am Handy minutenlange) Runde web_fetch
    final excerpts = await autoRead(fits.isEmpty ? hits : fits, q, fetcher);
    return [
      if (excerpts.isEmpty)
        'Treffer ($used) – lies die passendsten mit web_fetch, bevor du antwortest. Der Nutzer sieht die Treffer als Karten.'
      else
        'Treffer ($used). Der Nutzer sieht die Treffer als Karten. AUSZÜGE der besten Treffer stehen unten – '
            'beantwortet ein Auszug die Frage, antworte direkt damit (mit Quelle), ohne weitere Suche.',
      for (final h in hits.take(6)) fmt(h),
      if (hits.length > 6) moreCardsMarker.trim(),
      for (final h in hits.skip(6).take(30)) fmt(h),
      if (excerpts.isNotEmpty) '\nAUSZÜGE:\n${excerpts.join('\n\n')}',
    ].join('\n');
  }

  static final _searches = Expando<List<String>>();

  /// Liest bis zu zwei der besten Treffer (parallel, mit Zeitlimit) und liefert die Stellen,
  /// die zur Frage passen. Google-News-Links werden, wenn möglich, in die Original-Adresse übersetzt.
  static Future<List<String>> autoRead(List<SearchHit> hits, String query, Future<String> Function(Uri) fetcher,
      {int pages = 2, Duration timeout = const Duration(seconds: 6)}) async {
    final urls = <Uri>[];
    for (final h in hits.take(6)) {
      var u = h.url;
      if (u.contains('news.google.com/')) u = decodeGoogleNewsUrl(u) ?? '';
      final uri = Uri.tryParse(u);
      if (uri == null || !uri.hasScheme || uri.host.isEmpty || WebFetchTool._isPrivateHost(uri.host)) continue;
      if (urls.any((x) => x.host == uri.host)) continue; // verschiedene Quellen
      urls.add(uri);
      if (urls.length >= pages) break;
    }
    final out = await Future.wait(urls.map((u) async {
      try {
        final html = await fetcher(u).timeout(timeout);
        final ex = pageExcerpt(html, query);
        return ex.isEmpty ? null : 'Auszug aus $u:\n$ex';
      } catch (_) {
        return null;
      }
    }));
    return out.whereType<String>().toList();
  }

  /// Fragt die Suchmaschinen der Reihe nach ab: (Treffer, benutzte Maschine, Fehler).
  static Future<(List<SearchHit>, String, List<String>)> searchAllEngines(
      String q, Future<String> Function(Uri) fetcher) async {
    // Alles zusammen muss ins Zeitlimit des Werkzeugs passen – sonst geht am Ende auch ein guter Treffer verloren
    final sw = Stopwatch()..start();
    var (hits, used, errors) = await _searchEngines(q, fetcher);
    if (hits.isNotEmpty) return (hits, used, errors);
    // Nichts gefunden: vereinfachte Anfrage (ohne Datum, Anführungszeichen, Füllwörter) …
    final simple = simplifyQuery(q);
    if (simple.isNotEmpty && simple != q && sw.elapsed < const Duration(seconds: 10)) {
      final (h2, u2, e2) = await _searchEngines(simple, fetcher);
      if (h2.isNotEmpty) return (h2, '$u2, vereinfacht: „$simple“', errors);
      errors.addAll(e2.map((e) => '$e (vereinfacht)'));
    }
    // … und zuletzt die Nachrichtensuche (Google News), die praktisch nie sperrt
    try {
      final rss = Uri.https('news.google.com', '/rss/search', {'q': simple.isEmpty ? q : simple, 'hl': 'de', 'gl': 'AT', 'ceid': 'AT:de'});
      final items = extractFeedItems(await fetcher(rss).timeout(const Duration(seconds: 8)), rss);
      if (items.isNotEmpty) {
        return ([
          for (final i in items.take(12))
            SearchHit(i.title, i.link, [i.summary, i.date].where((x) => x.isNotEmpty).join(' · '), image: i.image)
        ], 'Google News', errors);
      }
      errors.add('Google News: keine Treffer');
    } catch (e) {
      errors.add('Google News: $e');
    }
    return (hits, used, errors);
  }

  /// Suchanfrage vereinfachen: Datum/Uhrzeit, Operatoren und Füllwörter weg, höchstens 6 Wörter.
  static String simplifyQuery(String q) {
    const stop = {
      'bitte', 'such', 'suche', 'suchen', 'finde', 'mir', 'mal', 'nach', 'die', 'der', 'das', 'aktuelle', 'aktuellen', 'neueste',
      'neuesten', 'heute', 'jetzt', 'von', 'zu', 'zum', 'zur', 'über', 'im', 'in', 'und', 'oder', 'ein', 'eine', 'den', 'dem',
      'was', 'wie', 'ist', 'gibt', 'es', 'news', 'informationen', 'infos', 'gestartet',
    };
    final words = q
        .replaceAll(RegExp(r'\b\d{1,2}\.\d{1,2}\.(\d{2,4})?|\b\d{1,2}:\d{2}\b|\b20\d\d\b'), ' ')
        .replaceAll(RegExp(r'site:\S+|["„“”()]|\s-\S+'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1 && !stop.contains(w.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]', unicode: true), '')))
        .take(6)
        .toList();
    return words.join(' ').trim();
  }

  static Future<(List<SearchHit>, String, List<String>)> _searchEngines(String q, Future<String> Function(Uri) fetcher) async {
    List<SearchHit> hits = [];
    final errors = <String>[];
    var used = '';
    final sw = Stopwatch()..start();
    for (final engine in [
      ('DuckDuckGo', Uri.https('html.duckduckgo.com', '/html/', {'q': q, 'kl': 'de-de'}), parseDuckDuckGo),
      ('DuckDuckGo Lite', Uri.https('lite.duckduckgo.com', '/lite/', {'q': q, 'kl': 'de-de'}), parseDuckDuckGoLite),
      ('Bing', Uri.https('www.bing.com', '/search', {'q': q, 'setlang': 'de', 'cc': 'AT'}), parseBing),
      ('Mojeek', Uri.https('www.mojeek.com', '/search', {'q': q}), parseMojeek),
      // Ausweich-Suchen, falls die obigen sperren (häufig von Handy-Netzen und Rechenzentren aus)
      ('Yahoo', Uri.https('search.yahoo.com', '/search', {'p': q, 'ei': 'UTF-8'}), (String h) => parseGeneric(h, 'yahoo.com')),
      ('Brave', Uri.https('search.brave.com', '/search', {'q': q, 'source': 'web'}), (String h) => parseGeneric(h, 'brave.com')),
    ]) {
      if (sw.elapsed > const Duration(seconds: 12)) break;
      try {
        final html = await fetcher(engine.$2).timeout(const Duration(seconds: 7));
        hits = engine.$3(html);
        if (hits.isNotEmpty) {
          used = engine.$1;
          break;
        }
        final blocked = detectBlockPage(html);
        errors.add('${engine.$1}: ${blocked != null ? 'gesperrt ($blocked)' : 'keine Treffer'}');
      } catch (e) {
        errors.add('${engine.$1}: $e');
      }
    }
    return (hits, used, errors);
  }

  static List<SearchHit> parseDuckDuckGo(String html) {
    final hits = <SearchHit>[];
    final blocks = html.split(RegExp(r'class="[^"]*\bresult__body\b[^"]*"')).skip(1);
    for (final b in blocks) {
      // Attribut-Reihenfolge egal (DuckDuckGo stellt href mal vor, mal nach class)
      final tag = RegExp(r'<a\b[^>]*class="[^"]*result__a[^"]*"[^>]*>(.*?)</a>', dotAll: true).firstMatch(b);
      if (tag == null) continue;
      final hrefM = RegExp(r'href="([^"]+)"').firstMatch(tag.group(0)!);
      if (hrefM == null) continue;
      final a = (hrefM.group(1)!, tag.group(1)!);
      var href = htmlDecode(a.$1);
      final uddg = RegExp(r'[?&]uddg=([^&]+)').firstMatch(href);
      if (uddg != null) href = Uri.decodeComponent(uddg.group(1)!);
      if (href.startsWith('//')) href = 'https:$href';
      if (href.contains('duckduckgo.com/y.js')) continue; // Anzeigen
      final sn = RegExp(r'class="[^"]*result__snippet[^"]*"[^>]*>(.*?)</(?:a|div|span)>', dotAll: true).firstMatch(b);
      hits.add(SearchHit(htmlToText(a.$2), href, sn == null ? '' : htmlToText(sn.group(1)!)));
    }
    return hits;
  }

  static List<SearchHit> parseDuckDuckGoLite(String html) {
    final hits = <SearchHit>[];
    final links = RegExp(r"<a[^>]*class=.result-link.[^>]*href=.([^'\x22]+).[^>]*>(.*?)</a>", dotAll: true).allMatches(html).toList();
    final snippets = RegExp(r"class=.result-snippet.[^>]*>(.*?)</td>", dotAll: true).allMatches(html).toList();
    for (var i = 0; i < links.length; i++) {
      var href = htmlDecode(links[i].group(1)!);
      final uddg = RegExp(r'[?&]uddg=([^&]+)').firstMatch(href);
      if (uddg != null) href = Uri.decodeComponent(uddg.group(1)!);
      if (href.startsWith('//')) href = 'https:$href';
      if (href.contains('duckduckgo.com/y.js')) continue;
      hits.add(SearchHit(htmlToText(links[i].group(2)!), href, i < snippets.length ? htmlToText(snippets[i].group(1)!) : ''));
    }
    return hits;
  }

  static List<SearchHit> parseBing(String html) {
    final hits = <SearchHit>[];
    for (final b in html.split(RegExp(r'<li\b[^>]*class="b_algo\b[^"]*"')).skip(1)) {
      final h2 = RegExp(r'<h2\b[^>]*>(.*?)</h2>', dotAll: true).firstMatch(b)?.group(1) ?? '';
      final at = RegExp(r'<a\b([^>]*)>(.*?)</a>', dotAll: true).firstMatch(h2);
      final hm = at == null ? null : RegExp(r'href="([^"]+)"').firstMatch(at.group(1)!);
      if (at == null || hm == null) continue;
      final a = (hm.group(1)!, at.group(2)!);
      var href = htmlDecode(a.$1);
      // Bing-Weiterleitung (…/ck/a?…&u=a1<base64>) auflösen
      final u = RegExp(r'[?&]u=a1([^&]+)').firstMatch(href);
      if (u != null) {
        try {
          var b64 = u.group(1)!.replaceAll('-', '+').replaceAll('_', '/');
          while (b64.length % 4 != 0) {
            b64 += '=';
          }
          href = utf8.decode(base64.decode(b64));
        } catch (_) {}
      }
      if (!href.startsWith('http')) continue; // Video-/Bilder-Blöcke von Bing
      final sn = RegExp(r'<p[^>]*>(.*?)</p>', dotAll: true).firstMatch(b);
      hits.add(SearchHit(htmlToText(a.$2), href, sn == null ? '' : htmlToText(sn.group(1)!)));
    }
    return hits;
  }

  /// Allgemeiner Ergebnis-Leser: Links nach außen mit aussagekräftigem Text, Weiterleitungen
  /// (Yahoo „RU=…“, „url=…“) aufgelöst, Text danach als Kurztext.
  static List<SearchHit> parseGeneric(String html, String ownHost) {
    final clean = html
        .replaceAll(RegExp(r'<script\b.*?</script>', dotAll: true, caseSensitive: false), '')
        .replaceAll(RegExp(r'<style\b.*?</style>', dotAll: true, caseSensitive: false), '');
    final hits = <SearchHit>[];
    final seen = <String>{};
    final links = RegExp(r'<a\b[^>]*href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true, caseSensitive: false).allMatches(clean).toList();
    for (var i = 0; i < links.length && hits.length < 15; i++) {
      final m = links[i];
      var href = htmlDecode(m.group(1)!);
      final ru = RegExp(r'/RU=([^/]+)/').firstMatch(href);
      if (ru != null) href = Uri.decodeComponent(ru.group(1)!);
      final u0 = RegExp(r'[?&](?:url|u|q)=(https?[^&]+)').firstMatch(href);
      if (!href.startsWith('http') && u0 != null) href = Uri.decodeComponent(u0.group(1)!);
      final uri = Uri.tryParse(href);
      if (uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty) continue;
      final host = uri.host;
      if (host.endsWith(ownHost) || host.contains('bing.com') || host.contains('yahoo') || host.contains('brave.com') ||
          host.contains('microsoft.com') || host.contains('google.')) {
        continue;
      }
      final title = htmlToText(m.group(2)!).trim();
      if (title.length < 15 || title.startsWith('http') || !seen.add('${uri.host}${uri.path}')) continue;
      // Kurztext: Text bis zum nächsten Link
      final end = i + 1 < links.length ? links[i + 1].start : (m.end + 600).clamp(0, clean.length);
      var snip = htmlToText(clean.substring(m.end, end.clamp(m.end, (m.end + 600).clamp(0, clean.length)))).trim();
      if (snip.length > 240) snip = '${snip.substring(0, 237)}…';
      hits.add(SearchHit(title.length > 140 ? '${title.substring(0, 137)}…' : title, href, snip));
    }
    return hits;
  }

  static List<SearchHit> parseMojeek(String html) {
    final hits = <SearchHit>[];
    for (final li in html.split('<li').skip(1)) {
      final a = RegExp(r'<a[^>]*class="title"[^>]*href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true).firstMatch(li) ??
          RegExp(r'<h2>\s*<a[^>]*href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true).firstMatch(li);
      if (a == null) continue;
      final sn = RegExp(r'<p class="s">(.*?)</p>', dotAll: true).firstMatch(li);
      hits.add(SearchHit(htmlToText(a.group(2)!), htmlDecode(a.group(1)!), sn == null ? '' : htmlToText(sn.group(1)!)));
    }
    return hits;
  }
}

class WebFetchTool extends AgentTool {
  WebFetchTool({this.fetcher = httpGetText});
  final Future<String> Function(Uri uri) fetcher;
  static const maxChars = 6000;

  @override
  String get name => 'web_fetch';
  @override
  String get keywords => 'url http https www link seite webseite website öffnen aufrufen abrufen holen lesen news nachrichten artikel';
  @override
  String get title => 'Webseite lesen';
  @override
  String get description => 'Lädt eine Webseite und liefert ihren Text (gekürzt).';
  @override
  bool get requiresNetwork => true;
  @override
  List<ToolParam> get params => const [ToolParam('url', ParamType.string, 'vollständige https-Adresse')];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    var url = (args['url'] ?? '').toString().trim();
    if (!url.startsWith('http')) url = 'https://$url';
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) throw ToolException('Ungültige Adresse "$url"');
    if (_isPrivateHost(uri.host)) throw ToolException('Lokale Netzwerkadressen sind nicht erlaubt.');
    await ctx.ensureNetwork('Webseite lesen: ${uri.host}');
    var html = await fetcher(uri);
    var source = uri;
    // RSS/Atom direkt?
    var items = extractFeedItems(html, source);
    if (items.isEmpty) {
      items = extractPageItems(html, source);
      // Seite mit wenig Text (per JavaScript gebaut)? → verlinkten Feed probieren
      final feed = RegExp(r'<link[^>]+type=["\x27]application/(?:rss|atom)\+xml["\x27][^>]*>', caseSensitive: false)
          .firstMatch(html);
      if (feed != null && items.length < 3) {
        final href = RegExp(r'href=["\x27]([^"\x27]+)["\x27]').firstMatch(feed.group(0)!)?.group(1);
        if (href != null) {
          try {
            final feedUri = uri.resolve(htmlDecode(href));
            final xml = await fetcher(feedUri);
            final fi = extractFeedItems(xml, feedUri);
            if (fi.isNotEmpty) {
              items = fi;
              source = feedUri;
            }
          } catch (_) {}
        }
      }
    }
    final titleM = RegExp(r'<title[^>]*>(.*?)</title>', dotAll: true, caseSensitive: false).firstMatch(html);
    final title = titleM == null ? '' : '${htmlToText(titleM.group(1)!)}\n';
    final b = StringBuffer('$title$url\n');
    if (items.isNotEmpty) {
      b.writeln('\nEINTRÄGE (${items.length}${source != uri ? ', aus Feed $source' : ''}) – Titel / Bild / Link:');
      b.write(formatCardItems(items.take(12)));
      b.writeln('\nDie Einträge sieht der Nutzer bereits als Karten mit Bild, Titel und Link. '
          'Fasse zusammen bzw. beantworte die Frage, keine Bilder einbinden, die Überschrift EINTRÄGE nicht übernehmen.');
    }
    if (items.isEmpty) {
      // einzelne Seite als Karte (Titel, Vorschaubild, Beschreibung)
      String? meta(String prop) => RegExp('<meta[^>]+(?:property|name)=["\x27]$prop["\x27][^>]*content=["\x27]([^"\x27]+)',
              caseSensitive: false)
          .firstMatch(html)
          ?.group(1);
      final img = _abs(uri, meta('og:image') ?? meta('twitter:image'));
      final desc = htmlDecode(meta('og:description') ?? meta('description') ?? '');
      final t = htmlDecode(meta('og:title') ?? (titleM == null ? '' : htmlToText(titleM.group(1)!)));
      if (t.trim().isNotEmpty) {
        b.writeln('\nSEITE:');
        b.write(formatCardItems([PageItem(t.trim(), uri.toString(), img, summary: desc.length > 200 ? '${desc.substring(0, 197)}…' : desc)]));
      }
    }
    var text = htmlToText(html);
    final room = maxChars - b.length;
    if (room > 500) {
      if (text.length > room) text = '${text.substring(0, room)}\n[… gekürzt]';
      b.writeln('\nTEXT:\n$text');
    } else if (text.trim().isEmpty && items.isEmpty) {
      b.writeln('\n(Die Seite enthält keinen lesbaren Text – sie wird vermutlich per JavaScript aufgebaut.)');
    }
    if (items.length > 12) {
      b
        ..write(moreCardsMarker)
        ..write(formatCardItems(items.skip(12).take(30)));
    }
    return b.toString();
  }

  static bool _isPrivateHost(String h) => isPrivateHost(h);
}

/// Adresse im eigenen Gerät oder Heimnetz (Router, NAS, lokale Dienste)? Solche Ziele ruft der
/// Agent nicht von sich aus ab – eine Webseite könnte ihn sonst dorthin schicken.
bool isPrivateHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
  if (h.endsWith('.')) h = h.substring(0, h.length - 1);
  if (h.isEmpty) return true;
  if (h == 'localhost' ||
      h.endsWith('.localhost') ||
      h.endsWith('.local') ||
      h.endsWith('.lan') ||
      h.endsWith('.internal') ||
      h.endsWith('.intranet') ||
      h.endsWith('.home.arpa') ||
      h.endsWith('.fritz.box') ||
      h == 'fritz.box') {
    return true;
  }
  // Schreibweisen wie 2130706433, 0x7f000001 oder 127.1 löst das System als IPv4 auf
  if (RegExp(r'^(0x[0-9a-f]+|\d+)(\.(0x[0-9a-f]+|\d+)){0,2}$').hasMatch(h) && !RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(h)) {
    return true;
  }
  final v4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
  if (v4 != null) {
    final a = int.parse(v4.group(1)!), b = int.parse(v4.group(2)!);
    return a == 0 ||
        a == 10 ||
        a == 127 ||
        (a == 169 && b == 254) ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 100 && b >= 64 && b <= 127) ||
        a >= 224;
  }
  if (h.contains(':')) {
    // IPv6: Loopback, link-lokal, private Bereiche und eingebettete IPv4-Adressen
    if (h == '::' || h == '::1') return true;
    if (h.startsWith('fe8') || h.startsWith('fe9') || h.startsWith('fea') || h.startsWith('feb')) return true;
    if (h.startsWith('fc') || h.startsWith('fd')) return true;
    final m = RegExp(r'^::(?:ffff:)?(\d+\.\d+\.\d+\.\d+)$').firstMatch(h);
    if (m != null) return isPrivateHost(m.group(1)!);
    if (h.startsWith('::ffff:')) return true;
  }
  return false;
}

/// GET mit Zeitlimit, Größenlimit und Zeichensatz-Erkennung.
Future<String> httpGetText(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = browserUserAgent;
  try {
    // Weiterleitungen selbst folgen: Eine öffentliche Seite darf nicht ins eigene Netz umleiten.
    final startPrivate = isPrivateHost(uri.host);
    var at = uri;
    late HttpClientResponse resp;
    for (var hop = 0;; hop++) {
      final req = await client.getUrl(at);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml,application/xml;q=0.9,text/plain;q=0.8,*/*;q=0.5');
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'de-AT,de;q=0.9,en;q=0.7');
      resp = await req.close().timeout(const Duration(seconds: 20));
      if (!resp.isRedirect) break;
      final loc = resp.headers.value(HttpHeaders.locationHeader);
      await resp.drain<void>();
      if (loc == null || hop >= 7) throw ToolException('Zu viele Weiterleitungen bei ${uri.host}');
      final next = at.resolve(loc);
      if (next.scheme != 'http' && next.scheme != 'https') throw ToolException('${uri.host} leitet auf eine ungültige Adresse um');
      if (!startPrivate && isPrivateHost(next.host)) {
        throw ToolException('${uri.host} leitet auf eine lokale Netzwerkadresse um – nicht erlaubt.');
      }
      at = next;
    }
    if (resp.statusCode == 503 || resp.statusCode == 429 || resp.statusCode == 403) {
      await resp.drain<void>();
      throw ToolException('${uri.host} blockiert automatische Abrufe (HTTP ${resp.statusCode})');
    }
    if (resp.statusCode >= 400) throw ToolException('HTTP ${resp.statusCode} von ${uri.host}');
    final type = resp.headers.contentType;
    if (type != null && !(type.primaryType == 'text' || type.subType.contains('json') || type.subType.contains('xml'))) {
      await resp.drain<void>();
      throw ToolException('Kein Text (${type.mimeType})');
    }
    final bytes = <int>[];
    await for (final c in resp.timeout(const Duration(seconds: 20))) {
      bytes.addAll(c);
      if (bytes.length > 3 * 1024 * 1024) break;
    }
    final charset = type?.charset?.toLowerCase();
    final text = charset == 'iso-8859-1' || charset == 'latin1' || charset == 'windows-1252'
        ? latin1.decode(bytes, allowInvalid: true)
        : utf8.decode(bytes, allowMalformed: true);
    final block = detectBlockPage(text);
    if (block != null) throw ToolException('${uri.host}: $block');
    return text;
  } on TimeoutException {
    throw ToolException('Zeitüberschreitung bei ${uri.host}');
  } on SocketException catch (e) {
    throw ToolException('Keine Verbindung zu ${uri.host}: ${e.message}');
  } finally {
    client.close(force: true);
  }
}

/// Wie ein normaler Handy-Browser – manche Seiten liefern sonst nichts.
const browserUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

/// Erkennt Captcha-/Sperrseiten (Amazon, DuckDuckGo, Cloudflare …).
String? detectBlockPage(String html) {
  final head = html.length > 20000 ? html.substring(0, 20000) : html;
  if (RegExp(r'api-services-support@amazon|Geben Sie die unten angezeigten Zeichen ein|Enter the characters you see below|'
          r'opfcaptcha|/errors/validateCaptcha', caseSensitive: false)
      .hasMatch(head)) {
    return 'blockiert automatische Abrufe (Captcha)';
  }
  if (RegExp(r'anomaly-modal|Unfortunately, bots use DuckDuckGo too|challenge-form|cf-chl-|Just a moment\.\.\.|Attention Required',
          caseSensitive: false)
      .hasMatch(head)) {
    return 'verlangt eine Bot-Prüfung (Captcha)';
  }
  return null;
}

/// Wandelt HTML in lesbaren Text um.
String htmlToText(String html) {
  var s = html
      .replaceAll(RegExp(r'<(script|style|noscript|svg|head)[^>]*>.*?</\1>', dotAll: true, caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ')
      .replaceAll(RegExp(r'<(br|/p|/div|/li|/h[1-6]|/tr|/section|/article)[^>]*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp(r'<[^>]+>'), ' ');
  s = htmlDecode(s);
  s = s.replaceAll(RegExp(r'[ \t\r\f]+'), ' ').replaceAll(RegExp(r' *\n *'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return s.trim();
}

String htmlDecode(String s) => s.replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|[a-zA-Z]+);'), (m) {
      final e = m.group(1)!;
      if (e.startsWith('#x') || e.startsWith('#X')) {
        return String.fromCharCode(int.tryParse(e.substring(2), radix: 16) ?? 63);
      }
      if (e.startsWith('#')) return String.fromCharCode(int.tryParse(e.substring(1)) ?? 63);
      return const {
            'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ',
            'auml': 'ä', 'ouml': 'ö', 'uuml': 'ü', 'Auml': 'Ä', 'Ouml': 'Ö', 'Uuml': 'Ü', 'szlig': 'ß',
            'euro': '€', 'ndash': '–', 'mdash': '—', 'hellip': '…', 'laquo': '«', 'raquo': '»',
          }[e] ??
          m.group(0)!;
    });

/// Eintrag einer News-/Übersichtsseite.
class PageItem {
  PageItem(this.title, this.link, this.image, {this.summary = '', this.date = ''});
  final String title;
  final String link;
  final String image;
  final String summary;
  final String date;
}

String _abs(Uri base, String? u) {
  if (u == null) return '';
  final v = htmlDecode(u.trim());
  if (v.isEmpty || v.startsWith('data:') || v.startsWith('javascript:')) return '';
  try {
    return base.resolve(v).toString();
  } catch (_) {
    return '';
  }
}

String? _imgSrc(String block) {
  final img = RegExp(r'<img\b[^>]*>', caseSensitive: false).firstMatch(block)?.group(0);
  if (img != null) {
    for (final attr in ['data-src', 'data-lazy-src', 'src', 'data-original']) {
      final m = RegExp('\\b$attr=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(img);
      if (m != null && !m.group(1)!.startsWith('data:')) return m.group(1);
    }
    final set = RegExp(r'srcset=["\x27]([^"\x27\s,]+)', caseSensitive: false).firstMatch(img);
    if (set != null) return set.group(1);
  }
  return RegExp(r'background(?:-image)?\s*:\s*url\(\s*["\x27]?([^"\x27)]+)', caseSensitive: false).firstMatch(block)?.group(1);
}

/// Preis in einem HTML-Block (z. B. "19,99 €", "€ 24,90", "EUR 12.50").
String? findPrice(String block) {
  final off = RegExp(r'class="a-offscreen"[^>]*>([^<]+)<').firstMatch(block);
  if (off != null) return htmlToText(off.group(1)!).trim();
  final t = htmlToText(block);
  final m = RegExp(r'(?:€|EUR)\s?\d{1,5}(?:[.,]\d{2})?|\d{1,5}(?:[.,]\d{2})\s?(?:€|EUR)').firstMatch(t);
  return m?.group(0)?.trim();
}

/// Einträge aus RSS/Atom.
List<PageItem> extractFeedItems(String xml, Uri base) {
  final head = xml.length > 600 ? xml.substring(0, 600) : xml;
  if (!RegExp(r'<(rss|feed|rdf:RDF)\b', caseSensitive: false).hasMatch(head)) return const [];
  String tag(String block, String name) {
    final m = RegExp('<$name\\b[^>]*>(.*?)</$name>', dotAll: true, caseSensitive: false).firstMatch(block);
    if (m == null) return '';
    var v = m.group(1)!.trim();
    final cdata = RegExp(r'^<!\[CDATA\[(.*)\]\]>$', dotAll: true).firstMatch(v);
    if (cdata != null) v = cdata.group(1)!;
    return v;
  }

  final out = <PageItem>[];
  for (final m in RegExp(r'<(item|entry)\b[^>]*>(.*?)</\1>', dotAll: true, caseSensitive: false).allMatches(xml)) {
    final b = m.group(2)!;
    var link = tag(b, 'link');
    if (link.isEmpty) {
      link = RegExp(r'<link\b[^>]*href=["\x27]([^"\x27]+)', caseSensitive: false).firstMatch(b)?.group(1) ?? '';
    }
    final desc = tag(b, 'description').isNotEmpty ? tag(b, 'description') : tag(b, 'summary');
    final img = RegExp(r'<(?:media:content|media:thumbnail|enclosure)\b[^>]*url=["\x27]([^"\x27]+)', caseSensitive: false)
            .firstMatch(b)
            ?.group(1) ??
        _imgSrc(htmlDecode(desc)) ??
        _imgSrc(tag(b, 'content:encoded'));
    final summary = htmlToText(htmlDecode(desc));
    // Google News liefert keine Bilder – dann wenigstens das Logo der Quelle (<source url="…">)
    final src = RegExp(r'<source\b[^>]*url=["\x27]([^"\x27]+)', caseSensitive: false).firstMatch(b)?.group(1);
    final srcHost = src == null ? '' : (Uri.tryParse(src)?.host ?? '');
    final image = img ?? (srcHost.isEmpty ? null : 'https://www.google.com/s2/favicons?domain=$srcHost&sz=256');
    out.add(PageItem(
      htmlToText(htmlDecode(tag(b, 'title'))),
      _abs(base, link),
      _abs(base, image),
      summary: summary.length > 200 ? '${summary.substring(0, 197)}…' : summary,
      date: tag(b, 'pubDate').isNotEmpty ? tag(b, 'pubDate') : tag(b, 'updated'),
    ));
  }
  return out;
}

/// Einträge einer HTML-Übersichtsseite: Artikel bzw. Links mit Bild oder Überschrift.
List<PageItem> extractPageItems(String html, Uri base) {
  final clean = html
      .replaceAll(RegExp(r'<script\b.*?</script>', dotAll: true, caseSensitive: false), '')
      .replaceAll(RegExp(r'<style\b.*?</style>', dotAll: true, caseSensitive: false), '');
  final blocks = <String>[
    for (final m in RegExp(r'<article\b.*?</article>', dotAll: true, caseSensitive: false).allMatches(clean)) m.group(0)!,
  ];
  // Shop-Ergebnislisten (Amazon u. a.): jeder Treffer in einem eigenen Block
  final shop = clean.split(RegExp(r'<div[^>]+data-component-type="s-search-result"')).skip(1).toList();
  final isShop = shop.length >= 2;
  if (isShop) {
    blocks
      ..clear()
      ..addAll(shop.map((b) => b.length > 12000 ? b.substring(0, 12000) : b));
  }
  if (blocks.length < 3 && !isShop) {
    // Kopf-, Navigations- und Fußbereich enthalten keine Treffer (App-Store-Badges, Social-Links …)
    final body = clean.replaceAll(
        RegExp(r'<(header|nav|footer|aside)\b.*?</\1>', dotAll: true, caseSensitive: false), '');
    blocks
      ..clear()
      ..addAll([
        for (final m in RegExp(r'<a\b[^>]*href=[^>]*>.*?</a>', dotAll: true, caseSensitive: false).allMatches(body))
          if (RegExp(r'<img\b|<h[1-4]\b', caseSensitive: false).hasMatch(m.group(0)!)) m.group(0)!,
      ]);
  }
  final out = <PageItem>[];
  final seen = <String>{};
  for (final b in blocks) {
    final h = RegExp(r'<h[1-4]\b[^>]*>(.*?)</h[1-4]>', dotAll: true, caseSensitive: false).firstMatch(b)?.group(1);
    final hrefRe = RegExp(r'<a\b[^>]*href=["\x27]([^"\x27#][^"\x27]*)["\x27]', caseSensitive: false);
    // Link der Überschrift bevorzugen (Produktseite statt Bild-Link)
    final href = (h == null ? null : hrefRe.firstMatch(h)?.group(1)) ?? hrefRe.firstMatch(b)?.group(1);
    final link = _abs(base, href);
    final alt = RegExp(r'<img\b[^>]*alt=["\x27]([^"\x27]+)', caseSensitive: false).firstMatch(b)?.group(1);
    var title = htmlToText(h ?? '').trim();
    if (title.isEmpty) title = htmlToText(b).trim();
    if (title.isEmpty && alt != null) title = htmlDecode(alt);
    if (title.length > 160) title = '${title.substring(0, 157)}…';
    final key = link.isNotEmpty ? link : title;
    if (title.isEmpty || isJunkLink(link, title) || !seen.add(key)) continue;
    var summary = h == null ? '' : htmlToText(b.replaceFirst(h, '')).trim();
    if (summary.length > 160) summary = '${summary.substring(0, 157)}…';
    final price = findPrice(b);
    if (price != null && !summary.contains(price)) summary = 'Preis: $price${summary.isEmpty ? '' : ' · $summary'}';
    out.add(PageItem(title, cleanLink(link), _abs(base, _imgSrc(b)), summary: summary));
    if (out.length >= 30) break;
  }
  return out;
}

final _junkHost = RegExp(
    r'(^|\.)(apps\.apple\.com|itunes\.apple\.com|play\.google\.com|appgallery\.huawei\.com|appgallery\.cloud\.huawei\.com|'
    r'galaxy\.store|microsoft\.com|facebook\.com|instagram\.com|twitter\.com|x\.com|youtube\.com|tiktok\.com|'
    r'linkedin\.com|pinterest\.\w+|whatsapp\.com|t\.me|threads\.net|maps\.google\.com)$');
final _junkTitle = RegExp(
    r'^(app ?store|apple|google play|play store|huawei|appgallery|app gallery|facebook|instagram|youtube|tiktok|'
    r'impressum|datenschutz\w*|agb|kontakt|cookie\w*|anmelden|login|registrieren|newsletter|hilfe|karriere|presse|'
    r'fehler bei google maps|report a map|nutzungsbedingungen|terms|kurzbefehle|keyboard shortcuts)\b',
    caseSensitive: false);

/// Lesbarer, kurzer Link: Werbe-Weiterleitungen auflösen, Tracking entfernen.
String cleanLink(String link) {
  final u = Uri.tryParse(link);
  if (u == null || u.host.isEmpty) return link;
  // Werbe-Umleitung: gleich die echte Adresse zeigen
  final real = trackerTarget(u);
  if (real != null && real != link) return cleanLink(real);
  var r = u;
  // Amazon „Gesponsert“: /sspa/click?…&url=/Produkt/dp/ASIN/…
  final target = u.queryParameters['url'];
  if (u.path.contains('/sspa/click') && target != null && target.startsWith('/')) {
    r = u.resolve(target);
  }
  // Amazon-Produkt: nur /dp/ASIN behalten
  final dp = RegExp(r'/dp/([A-Z0-9]{10})').firstMatch(r.path);
  if (r.host.contains('amazon.') && dp != null) {
    final name = RegExp(r'^/([^/]+)/dp/').firstMatch(r.path)?.group(1);
    return 'https://${r.host}${name == null ? '' : '/$name'}/dp/${dp.group(1)}';
  }
  return r.toString();
}

/// Links, die keine Inhalte sind: App-Stores, soziale Netzwerke, Rechtliches, Konto.
bool isJunkLink(String link, String title) {
  final host = Uri.tryParse(link)?.host.toLowerCase() ?? '';
  if (host.isNotEmpty && _junkHost.hasMatch(host)) return true;
  if (isEngineChrome(link)) return true; // Anzeige oder Eigenwerbung einer Suchmaschine
  final t = title.trim();
  return t.length < 40 && _junkTitle.hasMatch(t);
}

/// Wortstämme einer Suchanfrage (für die Prüfung, ob ein Treffer passt).
List<String> queryStems(String q) => [
      for (final w in q.toLowerCase().split(RegExp(r'[^a-z0-9äöüß]+')))
        if (w.length >= 4 && !const {'eine', 'einen', 'einer', 'für', 'fuer', 'damit', 'gerne', 'soll', 'sein', 'mit', 'oder', 'von', 'auf', 'nach', 'link', 'links', 'amazon', 'news', 'nachrichten', 'zeige', 'zeig', 'gehe', 'seite', 'bitte', 'welche', 'gibt', 'alle', 'aktuelle', 'neuesten'}.contains(w))
          w.length >= 8 ? w.substring(0, 4) : (w.length > 6 ? w.substring(0, 6) : w),
    ];

/// Nur Treffer, die mindestens einen Begriff der Anfrage enthalten.
List<PageItem> relevantItems(List<PageItem> items, String q) {
  final stems = queryStems(q);
  if (stems.isEmpty) return items;
  return [
    for (final i in items)
      if (stems.any(('${i.title} ${i.summary} ${Uri.decodeFull(i.link)}').toLowerCase().contains)) i,
  ];
}

/// Ab hier folgen weitere Einträge nur für die Karten-Anzeige (nicht fürs Modell).
const moreCardsMarker = '\n<<<WEITERE-KARTEN>>>\n';

/// Einträge im einheitlichen Karten-Format ("- Titel", eingerückt Preis/Bild/Link/Text).
String formatCardItems(Iterable<PageItem> items, {String source = ''}) {
  final b = StringBuffer();
  for (final i in items) {
    b.writeln('- ${i.title}${i.date.isEmpty ? '' : ' (${source.isEmpty ? '' : '$source, '}${i.date})'}');
    if (i.summary.isNotEmpty) b.writeln('  ${i.summary}');
    if (i.image.isNotEmpty) b.writeln('  Bild: ${i.image}');
    if (i.link.isNotEmpty) b.writeln('  Link: ${i.link}');
  }
  return b.toString();
}

/// Ergebnis-Karte (für die Darstellung als Karussell im Chat).
class ResultCard {
  ResultCard({required this.title, this.link = '', this.image = '', this.price = '', this.note = ''});
  final String title;
  final String link;
  final String image;
  final String price;
  final String note;

  Map<String, String> toJson() => {
        'title': title,
        if (link.isNotEmpty) 'link': link,
        if (image.isNotEmpty) 'image': image,
        if (price.isNotEmpty) 'price': price,
        if (note.isNotEmpty) 'note': note,
      };
}

/// Liest Einträge aus der Ausgabe von site_search / news / web_fetch
/// ("- Titel", eingerückt "Preis: …", "Bild: …", "Link: …").
List<ResultCard> parseResultCards(String observation) {
  final out = <ResultCard>[];
  String? title;
  var link = '', image = '', price = '', note = '';
  void flush() {
    final t = title;
    if (t != null && t.trim().isNotEmpty && (link.isNotEmpty || image.isNotEmpty)) {
      out.add(ResultCard(title: t.trim(), link: link, image: image, price: price, note: note));
    }
    title = null;
    link = image = price = note = '';
  }

  for (final raw in observation.split('\n')) {
    if (raw.startsWith('- ')) {
      flush();
      title = raw.substring(2);
      continue;
    }
    if (title == null || !raw.startsWith('  ')) {
      if (raw.trim().isEmpty || !raw.startsWith(' ')) flush();
      continue;
    }
    final l = raw.trim();
    if (l.startsWith('Link: ')) {
      link = l.substring(6).trim();
    } else if (l.startsWith('Bild: ')) {
      image = l.substring(6).trim();
    } else if (l.startsWith('Preis: ')) {
      final p = l.substring(7);
      final i = p.indexOf(' · ');
      price = (i < 0 ? p : p.substring(0, i)).trim();
      if (i >= 0 && note.isEmpty) note = p.substring(i + 3).trim();
    } else if (note.isEmpty) {
      note = l;
    }
  }
  flush();
  return out;
}

/// Google-News-Link (…/rss/articles/CBMi…) → Original-Adresse, falls sie im Link steckt
/// (bei älteren Links base64-kodiert). null = nicht auflösbar.
String? decodeGoogleNewsUrl(String link) {
  final m = RegExp(r'/articles/([A-Za-z0-9_-]+)').firstMatch(link);
  if (m == null) return null;
  var b64 = m.group(1)!;
  while (b64.length % 4 != 0) {
    b64 += '=';
  }
  try {
    final s = latin1.decode(base64Url.decode(b64), allowInvalid: true);
    final i = s.indexOf('http');
    if (i < 0) return null;
    var j = i;
    while (j < s.length && s.codeUnitAt(j) > 0x20 && s.codeUnitAt(j) < 0x7f) {
      j++;
    }
    final url = s.substring(i, j);
    return Uri.tryParse(url)?.host.isNotEmpty == true ? url : null;
  } catch (_) {
    return null;
  }
}

/// Stellen einer Seite, die zur Frage passen: Sätze/Zeilen mit Suchwörtern, Zahlen bevorzugt.
String pageExcerpt(String html, String query, {int max = 900}) {
  final body = html.replaceAll(RegExp(r'<(script|style|nav|footer|header)[^>]*>.*?</\1>', dotAll: true, caseSensitive: false), ' ');
  final text = htmlToText(body);
  final words = WebSearchTool.simplifyQuery(query).toLowerCase().split(RegExp(r'\s+')).where((w) => w.length > 2).toSet();
  final parts = text
      .split(RegExp(r'(?<=[.!?])\s+|\n+'))
      .map((p) => p.trim())
      .where((p) => p.length >= 20 && p.length <= 400)
      .toList();
  final scored = <(int, int)>[];
  for (var i = 0; i < parts.length; i++) {
    final l = parts[i].toLowerCase();
    var sc = 0;
    for (final w in words) {
      if (l.contains(w)) sc += 2;
    }
    if (RegExp(r'\d').hasMatch(l)) sc += 1;
    if (sc >= 3) scored.add((sc, i));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  final pick = scored.take(6).map((e) => e.$2).toList()..sort();
  final b = StringBuffer();
  final seen = <String>{};
  for (final i in pick) {
    if (!seen.add(parts[i])) continue; // doppelte Sätze (Seitenkopf/-fuß) nur einmal
    if (b.length + parts[i].length > max) break;
    b.writeln(parts[i]);
  }
  return b.toString().trim();
}
