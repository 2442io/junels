// Welche Links gehören unter eine Antwort? Nur Treffer zur Frage – nicht, was auf einer Seite sonst noch anklickbar war.
// Anlass: Unter einer Fernseher-Suche standen „Wie funktioniert die Google Suche?“, Googles Klimaschutz-Werbung und die
// Adresse einer Filiale aus einer Anzeige.

import 'network_tools.dart';

final _engineHost = RegExp(r'(^|\.)(google\.[a-z.]{2,6}|bing\.com|duckduckgo\.com|ecosia\.org|qwant\.com|startpage\.com|search\.yahoo\.com|search\.brave\.com)$');

/// Startseite oder Trefferseite einer Suchmaschine
bool isSearchEngine(String url) {
  final u = Uri.tryParse(url);
  return u != null && _engineHost.hasMatch(u.host.toLowerCase());
}

/// Anzeigen, Suchvorschläge und Eigenwerbung einer Suchmaschine – nie ein Treffer.
bool isEngineChrome(String link, {String from = ''}) {
  final u = Uri.tryParse(link);
  if (u == null || u.host.isEmpty) return false;
  final h = u.host.toLowerCase(), p = u.path.toLowerCase();
  if (h.endsWith('.google') || RegExp(r'(^|\.)(googleadservices|doubleclick)\.').hasMatch(h)) return true;
  if (_engineHost.hasMatch(h)) {
    if (p == '/goto' || p == '/url') return false; // Umleitung zu einem echten Treffer
    if (p.length <= 1 || RegExp(r'^/(search|aclk|intl|advanced_search|preferences|setprefs|imghp|webhp|about|account|images/search|videos/search)\b').hasMatch(p)) return true;
    // auf der Trefferseite selbst: alles, was bei derselben Suchmaschine bleibt (Hilfe, Datenschutz, Konto)
    if (isSearchEngine(from)) return !p.startsWith('/maps');
  }
  return false;
}

final _tracker = RegExp(r'awin1\.|tradedoubler\.|webgains\.|belboon\.|financeads\.|/trck/|/aclk$|/cread\.php$|/redirect\b|/eclick/|/url$', caseSensitive: false);

/// Werbe- oder Zähl-Umleitung → die Adresse, zu der sie führt. null = keine.
String? trackerTarget(Uri u) {
  if (!_tracker.hasMatch('${u.host}${u.path}')) return null;
  Map<String, String> q;
  try {
    q = u.queryParameters;
  } catch (_) {
    return null;
  }
  for (final k in const ['url', 'ued', 'adurl', 'murl', 'q', 'u', 'deeplink']) {
    final t = Uri.tryParse(q[k] ?? '');
    if (t != null && (t.scheme == 'https' || t.scheme == 'http') && t.host.contains('.')) return t.toString();
  }
  return null;
}

const _common = {'einen', 'einem', 'einer', 'eines', 'oder', 'aber', 'dies', 'diese', 'nicht', 'nach', 'über', 'beim', 'mehr', 'alle', 'alles', 'jetzt', 'hier', 'auch',
  'wird', 'werde', 'sind', 'haben', 'kann', 'könne', 'sein', 'eine', 'welch', 'suche', 'such', 'mein', 'dein', 'unser', 'ihre', 'from', 'with', 'this', 'that', 'your', 'about',
  'preis', 'link', 'http', 'https', 'bild', 'beste', 'neue', 'neuer', 'neues', 'wien', 'jahr', 'jahre', 'entsc'};

/// Wortstämme und Modellnamen („s99h“); reine Zahlen zählen nicht
Set<String> topicStems(String text) => {
      for (final w in text.toLowerCase().split(RegExp(r'[^\p{L}\d]+', unicode: true)))
        if (RegExp(r'\d').hasMatch(w))
          if (w.length >= 2 && RegExp(r'\p{L}', unicode: true).hasMatch(w)) w else ...const <String>[]
        else if (w.length >= 4 && !_common.contains(w.length > 5 ? w.substring(0, 5) : w)) w.length > 5 ? w.substring(0, 5) : w
    };

final _pageLine = RegExp(r'^Seite: (.*) \((https?://\S+)\)\s*$', multiLine: true);

/// Seite, die ein Browser-Schritt gezeigt hat: (Titel, Adresse)
({String title, String url})? pageOf(String observation) {
  final m = _pageLine.firstMatch(observation);
  return m == null ? null : (title: m.group(1)!.trim(), url: m.group(2)!);
}

/// Karten eines Werkzeug-Schritts, die zur Frage oder zur Antwort passen.
/// Nachrichten, Shop-Suche und gescannte Produkte wurden schon gezielt gesucht – dort fällt nur Unrat weg.
List<ResultCard> contextCards(String observation, {required String tool, required String asked, String answer = ''}) {
  final page = pageOf(observation);
  final items = [
    for (final c in parseResultCards(observation))
      if (c.link.isEmpty || (!isEngineChrome(c.link, from: page?.url ?? '') && !isJunkLink(c.link, c.title))) c,
  ];
  if (!const {'browser', 'web_search', 'web_fetch'}.contains(tool) || items.isEmpty) return items;
  final want = topicStems(asked), said = topicStems(answer);
  if (want.isEmpty) return items;
  // Du hast die Seite selbst genannt, oder die ganze Seite handelt vom Thema: ihre Einträge gehören dazu
  if (page != null && !isSearchEngine(page.url)) {
    final host = Uri.parse(page.url).host.replaceFirst('www.', '');
    if (asked.toLowerCase().contains(host) || topicStems(page.title).intersection(want).isNotEmpty) return items;
  }
  return [
    for (final c in items)
      if (topicStems('${c.title} ${c.note}') case final t when t.intersection(want).isNotEmpty || t.intersection(said).isNotEmpty) c,
  ];
}
