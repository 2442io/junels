// Letzte Kontrolle vor der Anzeige. Anlass: „Agentin US Case“ und „Uwe Case“ (gemeint: Agentic Use Case) – das Modell
// erfand dazu einen Rechtsanwalt und Professor. Und Links, die ins Leere führten.
//  1. Vertippt oder von der Autokorrektur verdreht? → erkennen und sagen, wie es verstanden wurde
//  2. Person beschrieben, die in keiner Quelle vorkommt? → nicht ausgeben
//  3. Links wirklich aufrufen; was es nicht gibt, kommt nicht in die Antwort

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'network_tools.dart' show browserUserAgent, isPrivateHost;

// ------------------------------------------------------------ 1. Vertipper

int letterDistance(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      cur[j] = math.min(math.min(cur[j - 1], prev[j]) + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Feste Begriffe, die Autokorrektur und Spracherkennung gern verdrehen (längste zuerst).
const _terms = [
  'Agentic Use Cases', 'Agentic Use Case', 'Agentic AI', 'Use Cases', 'Use Case', 'Business Cases', 'Business Case', 'Best Practices', 'Best Practice',
  'Proof of Concept', 'Machine Learning', 'Open Source', 'Change Management', 'Design Thinking', 'Customer Journey', 'Prompt Engineering',
];
final _word = RegExp(r'[\p{L}\d]+', unicode: true);

/// Verdrehten Fachbegriff erkennen: „US Case“, „Uwe Case“ → „Use Case“. null = nichts zu ändern.
String? fixGarbledTerm(String text) {
  if (text.length > 600 || text.startsWith('/') || text.contains('http') || RegExp(r'[„“"«»]').hasMatch(text)) return null;
  var t = text;
  // erst die nächstliegende Deutung (ein Buchstabe), dann zwei – sonst würde aus „Uwe Case“ die Mehrzahl
  for (final (limit, term) in [for (final l in const [1, 1, 2]) for (final x in _terms) (l, x)]) {
    final want = term.toLowerCase().split(' ');
    final words = _word.allMatches(t).toList();
    for (var i = 0; i + want.length <= words.length; i++) {
      var sum = 0;
      var ok = true;
      for (var k = 0; k < want.length && ok; k++) {
        final w = words[i + k].group(0)!.toLowerCase();
        final d = letterDistance(w, want[k]);
        // nur ein Buchstabe daneben, gleicher Anfang, und zwischen den Wörtern nur Leerzeichen oder Bindestrich
        ok = d <= 1 && w[0] == want[k][0] && w != 'usb' &&
            (k == 0 || RegExp(r'^[ -]+$').hasMatch(t.substring(words[i + k - 1].end, words[i + k].start)));
        sum += d;
      }
      if (!ok || sum == 0 || sum > limit) continue;
      // Mehrzahl ist kein Tippfehler; „US case law“ meint wirklich die USA
      final plain = [for (var k = 0; k < want.length; k++) words[i + k].group(0)!.toLowerCase()].join(' ');
      if (_terms.any((x) => x.toLowerCase() == plain)) continue;
      final after = i + want.length < words.length ? words[i + want.length].group(0)!.toLowerCase() : '';
      if (const {'law', 'laws', 'number', 'numbers', 'study', 'studies'}.contains(after)) continue;
      t = t.replaceRange(words[i].start, words[i + want.length - 1].end, term);
      break;
    }
  }
  return t == text ? null : t;
}

/// Vorschlag eines Modells, was gemeint war, nur annehmen, wenn er wirklich wie ein Vertipper aussieht.
bool looksLikeTypo(String typed, String meant) {
  final a = typed.toLowerCase().trim(), b = meant.toLowerCase().trim();
  return b.length >= 4 && a != b && letterDistance(a, b) <= 2;
}

// ------------------------------------------------------------ 2. Personen ohne Beleg

const _nm = r"(\p{Lu}[\p{L}'’-]+(?: (?:van|von|de|der|den|di))?(?: \p{Lu}[\p{L}'’-]+){1,2})";
const _notName = {'der', 'die', 'das', 'ein', 'eine', 'im', 'in', 'am', 'the', 'a', 'an', 'dein', 'deine', 'mein', 'meine', 'unser', 'unsere', 'diese', 'dieser', 'dieses', 'jede', 'jeder'};
final _whoIs = RegExp('(?:^|[\\s,])(?:[Ww]er (?:ist|war|sind)|[Ww]ho (?:is|was)|[Kk]ennst du|[Dd]o you know) $_nm', unicode: true);
const _role = r'(anwalt|anwält|jurist|professor|politiker|minister|kanzler|präsident|autor|schriftsteller|journalist|schauspieler|sänger|musiker|komponist|maler|künstler|'
    r'regisseur|unternehmer|gründer|geschäftsführer|manager|ingenieur|wissenschaftler|forscher|informatiker|physiker|philosoph|historiker|arzt|ärzt|sportler|fußballer|'
    r'spieler|trainer|experte|expertin|person\b|persönlichkeit|lawyer|attorney|politician|president|author|writer|actor|actress|singer|musician|director|founder|entrepreneur|'
    r'engineer|scientist|researcher|doctor|athlete|player|coach|expert)';
final _bio = RegExp('$_nm(?: ?\\([^)]{0,80}\\))?,? (?:ist|war|gilt als|is|was) [^.\\n]{0,110}?$_role', unicode: true);

/// Personen, über die [answer] etwas behauptet („Uwe Case ist ein deutscher Rechtsanwalt …“).
List<String> describedPeople(String answer) => {
      for (final m in _bio.allMatches(answer.replaceAll('*', '')))
        if (!_notName.contains(m.group(1)!.split(' ').first.toLowerCase())) m.group(1)!,
    }.toList();

/// „Wer ist Uwe Case?“ → „Uwe Case“
String? personAsked(String text) {
  final n = _whoIs.firstMatch(text)?.group(1);
  return n == null || _notName.contains(n.split(' ').first.toLowerCase()) ? null : n;
}

String _flat(String s) => ' ${s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]+', unicode: true), ' ').trim()} ';

/// Steht der volle Name in den Belegen?
bool nameIn(String name, String evidence) => _flat(evidence).contains(_flat(name));

/// Person, die gefragt oder beschrieben wird und in keinem Beleg vorkommt. [evidence] ohne die Frage selbst –
/// dass der Nutzer den Namen tippt, belegt nicht, dass es ihn gibt.
String? unsupportedPerson(String question, String answer, String evidence) {
  final asked = personAsked(question);
  if (asked != null && !nameIn(asked, evidence)) return asked;
  for (final n in describedPeople(answer)) {
    if (nameIn(n, question) && !nameIn(n, evidence)) return n;
  }
  return null;
}

final _titled = RegExp('(?:Prof(?:essor(?:in)?)?\\.?|Dr\\.|Mag\\.|Dipl\\.-Ing\\.|Herr|Frau|Mr\\.|Mrs\\.|Ms\\.)(?: (?:Dr\\.|Mag\\.|Prof\\.))* (\\p{Lu}[\\p{L}-]+(?: \\p{Lu}[\\p{L}-]+)?)', unicode: true);
final _firm = RegExp(r'(?:\b[Ff]irma|\b[Uu]nternehmen|\bcompany) (\p{Lu}[\p{L}\d&-]+)|^\W*(\p{Lu}[\p{L}\d&. -]{1,40}?)(?::| ist) [^\n]{0,30}(?:[Uu]nternehmen|GmbH|Konzern|Startup|company)', unicode: true, multiLine: true);

/// Arbeitstexte ohne Quelle (Terminvorbereitung, Routinen): Zeilen mit Personen oder Firmen, die nirgends in den Angaben
/// stehen, fallen weg.
({String text, List<String> dropped}) dropUngrounded(String text, String evidence) {
  final dropped = <String>{};
  final out = <String>[];
  for (final line in text.split('\n')) {
    final plain = line.replaceAll('*', '');
    final names = [
      for (final m in _titled.allMatches(plain)) m.group(1)!,
      for (final m in _firm.allMatches(plain)) (m.group(1) ?? m.group(2))!.trim(),
    ].where((n) => !nameIn(n, evidence)).toList();
    if (names.isEmpty) {
      out.add(line);
    } else {
      dropped.addAll(names);
    }
  }
  return (text: dropped.isEmpty ? text : out.join('\n'), dropped: dropped.toList());
}

// ------------------------------------------------------------ 3. Links

final _mdLink = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+(?:\([^\s)]*\)[^\s)]*)?)\)', caseSensitive: false);
final _rawLink = RegExp(r'''https?://[^\s<>\[\]"|*]*[^\s<>\[\]"|*.,;:!?')]''', caseSensitive: false);

/// Solange noch nicht geprüft ist: nur den Linktext zeigen.
String hideLinks(String text) => text
    .replaceAllMapped(_mdLink, (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'\[([^\]\n]+)\]\(https?:[^\s)]*$'), (m) => m.group(1)!)
    .replaceAll(RegExp(r'https?://\S*'), '…');

List<String> linksIn(String text) {
  final out = <String>{for (final m in _mdLink.allMatches(text)) m.group(2)!};
  for (final m in _rawLink.allMatches(text.replaceAll(_mdLink, ' '))) {
    out.add(m.group(0)!);
  }
  return out.toList();
}

String _norm(String u) {
  var s = u.trim().toLowerCase().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'#.*$'), '');
  try {
    s = Uri.decodeFull(s);
  } catch (_) {}
  return s.replaceFirst(RegExp(r'[/?]+$'), '');
}

/// Kommt genau diese Adresse in [evidence] vor? (Ein bloßer Anfang zählt nicht: „…/wiki/Use“ ist nicht „…/wiki/Use_Case“.)
bool knownUrl(String url, String evidence) {
  final n = _norm(url), short = _norm(url.split('?').first);
  for (final e in linksIn(evidence)) {
    if (_norm(e) == n || _norm(e.split('?').first) == short) return true;
  }
  return false;
}

enum LinkState { ok, dead, unknown }

typedef PageProbe = Future<({int status, Uri at, String body})> Function(Uri url);

final _goneTitle = RegExp(
    r'<(?:title|h1)[^>]*>\s*(?:(?:error|fehler)\s*)?(?:404\b|[^<]{0,60}(?:nicht gefunden|existiert nicht|nicht (?:mehr )?verfügbar|not found|does(?: not|n.t) exist|no longer (?:available|exists)))',
    caseSensitive: false);
final _goneText = RegExp(
    r'Dieser Artikel existiert nicht|Diese Seite existiert nicht|Wikipedia does not have an article with this exact name|class="noarticletext|'
    r'Die (?:angeforderte|gesuchte) Seite (?:wurde nicht gefunden|existiert nicht|konnte nicht gefunden werden)',
    caseSensitive: false);

/// Ruft Links auf und merkt sich das Ergebnis eine Zeit lang.
class LinkChecker {
  LinkChecker({PageProbe? probe}) : _probe = probe ?? _get;
  final PageProbe _probe;
  final _cache = <String, (LinkState, DateTime)>{};

  static LinkState judge(Uri asked, int status, Uri at, String body) {
    if (status == 404 || status == 410) return LinkState.dead;
    // gesperrt, überlastet, Anmeldung nötig: sagt nichts darüber, ob es die Seite gibt
    if (status >= 400) return LinkState.unknown;
    if (_goneTitle.hasMatch(body) || _goneText.hasMatch(body)) return LinkState.dead;
    // Unterseite leitet auf die Startseite um: der Inhalt ist weg
    bool root(Uri u) => u.path.length <= 1 && u.query.isEmpty;
    String host(Uri u) => u.host.replaceFirst('www.', '');
    if (!root(asked) && root(at) && host(asked) == host(at)) return LinkState.dead;
    return LinkState.ok;
  }

  Future<LinkState> check(String url) async {
    final u = Uri.tryParse(url.trim());
    if (u == null || !u.scheme.startsWith('http') || u.host.isEmpty) return LinkState.dead;
    if (isPrivateHost(u.host)) return LinkState.unknown;
    final hit = _cache[url];
    if (hit != null && DateTime.now().difference(hit.$2) < const Duration(minutes: 30)) return hit.$1;
    LinkState s;
    try {
      final r = await _probe(u);
      s = judge(u, r.status, r.at, r.body);
    } on SocketException catch (e) {
      // Diese Domain gibt es nicht
      s = RegExp(r'Failed host lookup|nodename nor servname|No address associated', caseSensitive: false).hasMatch('$e') ? LinkState.dead : LinkState.unknown;
    } catch (_) {
      s = LinkState.unknown;
    }
    _cache[url] = (s, DateTime.now());
    return s;
  }

  /// Alle prüfen, acht zugleich. Was bis [within] nicht antwortet, bleibt „unbekannt“.
  Future<Map<String, LinkState>> checkAll(Iterable<String> urls, {Duration within = const Duration(seconds: 9)}) async {
    final todo = urls.toSet().toList();
    final out = {for (final u in todo) u: LinkState.unknown};
    var i = 0;
    Future<void> worker() async {
      while (i < todo.length) {
        final u = todo[i++];
        out[u] = await check(u);
      }
    }

    await Future.wait([for (var k = 0; k < 8; k++) worker()]).timeout(within, onTimeout: () => const []);
    return Map.of(out);
  }

  static Future<({int status, Uri at, String body})> _get(Uri url) async {
    final c = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..userAgent = browserUserAgent;
    try {
      var at = url;
      for (var hop = 0; hop < 7; hop++) {
        final req = await c.getUrl(at).timeout(const Duration(seconds: 6));
        req.followRedirects = false;
        req.headers.set(HttpHeaders.acceptHeader, 'text/html,*/*;q=0.5');
        req.headers.set(HttpHeaders.acceptLanguageHeader, 'de-AT,de;q=0.9,en;q=0.7');
        final res = await req.close().timeout(const Duration(seconds: 6));
        final loc = res.headers.value(HttpHeaders.locationHeader);
        if (res.isRedirect && loc != null) {
          final next = at.resolve(loc);
          if (!next.scheme.startsWith('http') || isPrivateHost(next.host)) return (status: 403, at: at, body: '');
          at = next;
          continue;
        }
        final bytes = <int>[];
        if (res.statusCode < 400 && (res.headers.contentType?.primaryType ?? 'text') == 'text') {
          await for (final p in res.timeout(const Duration(seconds: 5))) {
            bytes.addAll(p);
            if (bytes.length > 160 * 1024) break;
          }
        }
        return (status: res.statusCode, at: at, body: utf8.decode(bytes, allowMalformed: true));
      }
      return (status: 508, at: at, body: '');
    } finally {
      c.close(force: true);
    }
  }
}

/// Tote Links aus dem Text nehmen (der Linktext bleibt).
String withoutLinks(String text, Set<String> dead) {
  if (dead.isEmpty) return text;
  var t = text.replaceAllMapped(_mdLink, (m) => dead.contains(m.group(2)) ? m.group(1)! : m.group(0)!);
  // Linktext war selbst die Adresse, oder sie stand frei im Text
  t = t.replaceAllMapped(_rawLink, (m) => dead.contains(m.group(0)) ? '' : m.group(0)!);
  return t
      .replaceAll(RegExp(r'\(\s*\)'), '')
      .replaceAll(RegExp(r'^\s*[-*•]?\s*(?:quellen?|sources?|links?|mehr unter|siehe)\s*:?\s*$', caseSensitive: false, multiLine: true), '')
      .replaceAll(RegExp(r'^\s*[-*•]\s*$', multiLine: true), '')
      .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
