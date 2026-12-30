// Immobilien-Inserate suchen: Kriterien aus dem Satz lesen, die Portale mit gesetzten Filtern im eingebauten Browser
// öffnen, jede Anzeige mit Preis, Fläche und Ort auslesen und selbst nachrechnen, ob sie passt.
// Das Ergebnis ist eine Liste echter Anzeigen – nie der Rat, selbst auf dem Portal zu suchen.

import 'dart:async';
import 'dart:convert';

import 'browser_tool.dart';
import 'network_tools.dart';
import 'tool.dart';

class ListingAsk {
  const ListingAsk({required this.kind, this.rent = false, this.region = '', this.around = false, this.maxPrice, this.minArea});

  /// grundstueck | haus | wohnung
  final String kind;
  final bool rent;

  /// Bundesland als Adress-Kürzel („wien“, „niederoesterreich“) – leer = nicht genannt
  final String region;

  /// Auch das Umland („1 h Verkehrsanbindung“, „Nähe Wien“)
  final bool around;
  final int? maxPrice;
  final int? minArea;

  bool get hasFilter => maxPrice != null || minArea != null;

  /// Fehlende Angaben aus einem zweiten Text (Ziel, Tagebuch) ergänzen.
  ListingAsk fill(ListingAsk? o) => o == null
      ? this
      : ListingAsk(
          kind: kind,
          rent: rent,
          region: region.isEmpty ? o.region : region,
          around: around || o.around,
          maxPrice: maxPrice ?? o.maxPrice,
          minArea: minArea ?? o.minArea);

  @override
  String toString() => '$kind${rent ? ' Miete' : ''} $region${around ? '+Umland' : ''} bis ${maxPrice ?? '-'} € ab ${minArea ?? '-'} m²';
}

const listingRegions = <String, String>{
  'wien': 'wien|vienna', 'niederoesterreich': 'niederösterreich|niederoesterreich|nö|lower austria', 'burgenland': 'burgenland',
  'oberoesterreich': 'oberösterreich|oberoesterreich|oö|upper austria|linz', 'steiermark': 'steiermark|styria|graz', 'salzburg': 'salzburg',
  'kaernten': 'kärnten|kaernten|carinthia|klagenfurt|villach', 'tirol': 'tirol|tyrol|innsbruck', 'vorarlberg': 'vorarlberg|bregenz',
};

String regionLabel(String slug) => switch (slug) {
      'niederoesterreich' => 'Niederösterreich',
      'oberoesterreich' => 'Oberösterreich',
      'kaernten' => 'Kärnten',
      '' => 'Österreich',
      _ => slug[0].toUpperCase() + slug.substring(1),
    };

int? _amount(String digits, String? unit) {
  final n = double.tryParse(digits.replaceAll(RegExp(r'[.\s](?=\d{3})'), '').replaceAll(',', '.'));
  if (n == null) return null;
  return (n * (unit == null || unit.isEmpty ? 1 : 1000)).round();
}

/// Art, Gegend, Preis und Fläche aus dem Text – null, wenn es nicht um Immobilien geht.
ListingAsk? parseListing(String text) {
  final t = text.toLowerCase().replaceAll('\u00a0', ' ');
  final kind = RegExp(r'grundst[üu]e?ck|baugrund|bauland|parzelle|\bplot\b|building land').hasMatch(t)
      ? 'grundstueck'
      : RegExp(r'\b\w*(wohnung|wohnungen|apartment|flat)\b').hasMatch(t)
          ? 'wohnung'
          : RegExp(r'\b(ein|reihen|doppel|familien|einfamilien|bauern|ferien)?h(aus|äuser)\b|\bhouse\b').hasMatch(t)
              ? 'haus'
              : null;
  if (kind == null) return null;
  var region = '';
  var first = 1 << 30;
  for (final e in listingRegions.entries) {
    final m = RegExp('(?<![a-zäöüß])(?:${e.value})(?![a-zäöüß])').firstMatch(t);
    if (m != null && m.start < first) {
      first = m.start;
      region = e.key;
    }
  }
  int? price;
  const num0 = r'(\d{1,3}(?:[. ]\d{3})+|\d+(?:,\d+)?)';
  for (final p in [
    RegExp('(?:<=|≤|<|bis(?: zu)?|max(?:imal|\\.)?|höchstens|unter|under|up to|budget(?: von)?:?)\\s*(?:€|eur|euro)?\\s*$num0\\s*(k|tsd\\.?|tausend)?(?!\\s*(?:m²|m2|qm|quadrat|h\\b|std|stunde|min|km|zimmer))\\b'),
    RegExp('$num0\\s*(k|tsd\\.?|tausend)?\\s*(?:€|eur\\b|euro)'),
    RegExp('€\\s*$num0\\s*(k|tsd\\.?|tausend)?'),
  ]) {
    for (final m in p.allMatches(t)) {
      final v = _amount(m.group(1)!, m.group(2));
      if (v != null && v >= 200 && !(v >= 1990 && v <= 2100 && m.group(2) == null)) {
        price = v;
        break;
      }
    }
    if (price != null) break;
  }
  final a = RegExp('$num0\\s*(?:m²|m2|qm|quadratmeter|sqm)').firstMatch(t);
  return ListingAsk(
      kind: kind,
      rent: RegExp(r'\bmiet|\brent\b|zur miete').hasMatch(t),
      region: region,
      around: RegExp(r'umgebung|umland|umkreis|nähe|\bnahe\b|\bum wien|rund um|anbindung|pendel|erreichbar|entfern|fahrzeit|öffi|öpnv|\bstunde|\b1 ?h\b|commut|near').hasMatch(t),
      maxPrice: price,
      minArea: a == null ? null : _amount(a.group(1)!, null));
}

/// Bittet der Text darum, Inserate zu finden? (nicht: Steuern, Gebühren, allgemeine Fragen)
bool wantsListings(String text) {
  final t = text.toLowerCase();
  final search = RegExp(r'\b(such\w*|find\w*|recherch\w*|angebot\w*|inserat\w*|anzeige\w*|portal\w*|immobilienportal\w*|sicht\w*|vergleich\w*|zeig\w*|liste\w*|gibt es|'
          r'filter\w*|willhaben|immoscout\w*|immowelt|marktüberblick|search|listing\w*|offers?)\b')
      .hasMatch(t);
  return search && !RegExp(r'grunderwerbsteuer|notar|kreditvertrag|bebauungsplan prüfen|widmung prüfen|besichtigung vereinbar|steuer\b|nebenkosten').hasMatch(t);
}

class ListingSource {
  const ListingSource(this.portal, this.area, this.url);
  final String portal;
  final String area;
  final Uri url;
}

/// Bezirke rund um Wien mit Bahn-/Autobahnanschluss (ImmoScout24.at)
const _aroundVienna = ['wien-umgebung', 'korneuburg', 'moedling', 'gaenserndorf', 'tulln', 'baden', 'bruck-an-der-leitha'];

/// Ergebnisseiten mit gesetzten Filtern.
List<ListingSource> listingSources(ListingAsk a) {
  final region = a.region.isEmpty ? 'oesterreich' : a.region;
  final what = '${a.kind}-${a.rent && a.kind != 'grundstueck' ? 'mieten' : 'kaufen'}';
  final q = {if (a.maxPrice != null) 'primaryPriceTo': '${a.maxPrice}', if (a.minArea != null) 'primaryAreaFrom': '${a.minArea}'};
  Uri scout(String path) => Uri.https('www.immobilienscout24.at', '/regional/$path/$what', q.isEmpty ? null : q);
  final whKind = switch ((a.kind, a.rent)) {
    ('grundstueck', _) => 'grundstuecke',
    ('haus', false) => 'haus-kaufen',
    ('haus', true) => 'haus-mieten',
    ('wohnung', true) => 'mietwohnungen',
    _ => 'eigentumswohnung',
  };
  Uri wh(String r) => Uri.https('www.willhaben.at', '/iad/immobilien/$whKind${r == 'oesterreich' ? '' : '/$r'}', a.maxPrice == null ? null : {'PRICE_TO': '${a.maxPrice}'});
  final vienna = region == 'wien';
  return [
    ListingSource('ImmoScout24.at', regionLabel(a.region), scout(vienna ? 'wien/wien' : region)),
    ListingSource('willhaben', regionLabel(a.region), wh(region)),
    if (vienna && a.around) ...[
      for (final d in _aroundVienna) ListingSource('ImmoScout24.at', 'Bezirk ${_district(d)}', scout('niederoesterreich/$d')),
      ListingSource('willhaben', 'Niederösterreich', wh('niederoesterreich')),
    ],
  ];
}

String _district(String slug) => switch (slug) {
      'wien-umgebung' => 'Wien-Umgebung',
      'moedling' => 'Mödling',
      'gaenserndorf' => 'Gänserndorf',
      'bruck-an-der-leitha' => 'Bruck an der Leitha',
      _ => slug[0].toUpperCase() + slug.substring(1),
    };

/// Postleitzahl in etwa einer Stunde um Wien?
bool plzAroundVienna(String plz) {
  final n = int.tryParse(plz) ?? 0;
  return (n >= 1000 && n < 2620) || n == 2700 || (n >= 3000 && n < 3110) || (n >= 3400 && n < 3500) || (n >= 7000 && n < 7130);
}

class Listing {
  Listing({required this.title, required this.link, required this.portal, this.image = '', this.price, this.area, this.plz = '', this.place = ''});
  final String title, link, portal, image, plz, place;
  final int? price;
  final int? area;
  int? get perM2 => price == null || area == null || area == 0 ? null : (price! / area!).round();

  /// Worauf man vor dem Besichtigen achten muss
  String get caution {
    final t = title.toLowerCase();
    if (RegExp(r'baurecht|pacht').hasMatch(t)) return 'Baurecht/Pacht – der Grund gehört dir nicht';
    if (RegExp(r'anteil|ideell').hasMatch(t)) return 'nur ein Anteil';
    if (RegExp(r'hoffnungsgebiet|aufschließungszone|bauerwartung|grünland|landwirtschaft|\bwald(?:grund|stück)?\b|\backer|kleingarten|schreber').hasMatch(t)) {
      return 'Widmung prüfen – evtl. nicht (gleich) bebaubar';
    }
    return '';
  }
}

/// Anzeigen der Ergebnisseite: jeder Link, dessen Kachel Preis und Fläche zeigt. Texte einzeln (mit | getrennt),
/// damit „149.000 €“, „2.676 m²“ und „1210 Wien“ nicht zusammenkleben.
const listingsJs = r'''
(function(){
  var leaf=function(n){var r=[],w=document.createTreeWalker(n,NodeFilter.SHOW_TEXT,null),x;
    while((x=w.nextNode())){var p=x.parentNode?x.parentNode.nodeName:'';if(p==='SCRIPT'||p==='STYLE'||p==='NOSCRIPT')continue;
      var s=(x.nodeValue||'').replace(/[\s\u00a0]+/g,' ').trim();if(s)r.push(s);}return r.join('|');};
  var ok=function(t){return /€|EUR/.test(t)&&/m²|m2/.test(t);};
  var out=[],seen={},as=document.querySelectorAll('a[href]');
  for(var i=0;i<as.length&&out.length<80;i++){
    var a=as[i],h=a.href;if(!/^https?:/.test(h)||seen[h])continue;
    var box=a,t=leaf(a);
    if(!ok(t)){box=a.closest?a.closest('article,li'):null;if(!box)continue;t=leaf(box);if(!ok(t)||t.length>900)continue;}
    if(t.length>1500)continue;
    var hd=box.querySelector('h1,h2,h3,h4'),im=box.querySelector('img');
    var src=im?(im.currentSrc||im.src||''):'';if(!/^https?:/.test(src))src='';
    seen[h]=1;out.push({link:h,text:t.slice(0,700),title:hd?(hd.textContent||'').replace(/\s+/g,' ').trim().slice(0,160):'',image:src});
  }
  var h1=document.querySelector('h1'),b=document.body?(document.body.innerText||document.body.textContent||''):'';
  return JSON.stringify({url:location.href,h1:h1?h1.textContent.replace(/\s+/g,' ').trim():'',items:out,text:b.replace(/\s+/g,' ').slice(0,400)});
})()
''';

final _priceRe = RegExp(r'(?:€|EUR)\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:,(?:\d{2}|-+))?(?!\s*(?:€\s*)?/\s*m)|(\d{1,3}(?:\.\d{3})+|\d+)(?:,(?:\d{2}|-+))?\s*(?:€|EUR)(?!\s*/\s*m)');
final _areaRe = RegExp(r'(\d{1,3}(?:\.\d{3})+|\d+)(?:,\d+)?\s*(?:m²|m2)');
final _plzRe = RegExp(r'(?<!\d)([1-9]\d{3})\s+([A-ZÄÖÜ][^|,]{1,40})');

/// Eine Kachel auswerten – null, wenn es keine Anzeige ist.
Listing? parseListingCard(Map<String, dynamic> c, String portal) {
  final text = '${c['text'] ?? ''}', link = '${c['link'] ?? ''}';
  if (link.isEmpty) return null;
  final parts = text.split('|').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  int? pick(RegExp re) {
    // eigenes Feld („149.000 €“) vor einer Zahl mitten im Titel
    for (final whole in [true, false]) {
      for (final p in parts) {
        final m = re.firstMatch(p);
        if (m == null || (whole && m.group(0)!.length < p.length - 3)) continue;
        final g = m.group(1) ?? (m.groupCount > 1 ? m.group(2) : null);
        final v = int.tryParse((g ?? '').replaceAll('.', ''));
        if (v != null) return v;
      }
    }
    // Zahl und Einheit in getrennten Feldern
    final m = re.firstMatch(parts.join(' '));
    return m == null ? null : int.tryParse((m.group(1) ?? (m.groupCount > 1 ? m.group(2) : null) ?? '').replaceAll('.', ''));
  }

  final z = _plzRe.firstMatch(text);
  var title = '${c['title'] ?? ''}'.trim();
  if (title.isEmpty) title = (parts.toList()..sort((a, b) => b.length - a.length)).firstOrNull ?? '';
  if (title.isEmpty) return null;
  final u = Uri.tryParse(link);
  return Listing(
      title: title,
      link: u == null ? link : u.replace(queryParameters: null, fragment: null).toString().replaceFirst(RegExp(r'[?#]+$'), ''),
      portal: portal,
      image: '${c['image'] ?? ''}',
      price: pick(_priceRe),
      area: pick(_areaRe),
      plz: z?.group(1) ?? '',
      place: (z?.group(2) ?? '').trim());
}

class ListingResult {
  final hits = <Listing>[];
  int seen = 0;
  int implausible = 0;
  final searched = <String>[];
  final failed = <String>[];
}

/// Passt die Anzeige zu den Kriterien? Unbekannter Preis oder unbekannte Fläche zählt nicht als Treffer.
bool listingFits(Listing l, ListingAsk a) {
  if (a.maxPrice != null && (l.price == null || l.price! > a.maxPrice!)) return false;
  if (a.minArea != null && (l.area == null || l.area! < a.minArea!)) return false;
  if (a.region == 'wien' && l.plz.isNotEmpty) return a.around ? plzAroundVienna(l.plz) : l.plz.startsWith('1');
  return true;
}

/// Öffnet die Ergebnisseiten nacheinander und sammelt passende Anzeigen.
Future<ListingResult> searchListings(BrowserDriver d, ListingAsk ask,
    {void Function(String text)? onStep, bool Function()? stopped, Duration pause = const Duration(milliseconds: 600), Duration maxTime = const Duration(minutes: 4)}) async {
  final res = ListingResult();
  final links = <String>{}, same = <String>{};
  final sw = Stopwatch()..start();
  final broken = <String>{};
  for (final s in listingSources(ask)) {
    if ((stopped?.call() ?? false) || sw.elapsed > maxTime) break;
    if (broken.contains(s.portal)) continue;
    onStep?.call('${s.portal} – ${s.area}');
    try {
      await d.open(s.url);
      await d.settle();
      final cards = <String, Map<String, dynamic>>{};
      var head = '', body = '';
      // Kacheln entstehen erst beim Scrollen
      for (var i = 0; i < 6; i++) {
        final r = _json(await d.eval(listingsJs));
        head = '${r['h1'] ?? ''}';
        body = '${r['text'] ?? ''}';
        final before = cards.length;
        for (final c in ((r['items'] as List?) ?? const [])) {
          final m = (c as Map).cast<String, dynamic>();
          cards['${m['link']}'] = m;
        }
        if (i > 2 && cards.length == before) break;
        await d.eval('(function(){window.scrollBy(0,innerHeight*2.5);return "ok";})()');
        await Future<void>.delayed(pause);
      }
      if (cards.isEmpty) {
        final robot = RegExp(r'captcha|roboter|robot|are you human|zugriff verweigert|access denied', caseSensitive: false).hasMatch('$head $body');
        if (robot) broken.add(s.portal);
        final none = RegExp(r'\b0 |keine (?:ergebnisse|treffer|immobilien)', caseSensitive: false).hasMatch('$head $body');
        if (none) {
          res.searched.add('${s.portal} (${s.area})');
        } else {
          res.failed.add('${s.portal} (${s.area}): ${robot ? 'Sicherheitsabfrage der Seite' : 'keine Anzeigen lesbar'}');
        }
        continue;
      }
      res.searched.add('${s.portal} (${s.area})');
      for (final c in cards.values) {
        final l = parseListingCard(c, s.portal);
        if (l == null || !links.add(l.link)) continue;
        res.seen++;
        // „120 €“ für 7.000 m² ist der Preis je Quadratmeter
        if (!ask.rent && l.price != null && l.price! < 3000) {
          res.implausible++;
          continue;
        }
        if (!listingFits(l, ask) || !same.add('${l.price}|${l.area}|${l.plz}')) continue;
        res.hits.add(l);
      }
    } catch (e) {
      res.failed.add('${s.portal} (${s.area}): ${'$e'.split('\n').first}');
    }
  }
  res.hits.sort((a, b) {
    final c = (a.caution.isEmpty ? 0 : 1) - (b.caution.isEmpty ? 0 : 1);
    if (c != 0) return c;
    final v = (a.plz.startsWith('1') ? 0 : 1) - (b.plz.startsWith('1') ? 0 : 1);
    if (v != 0) return v;
    return (a.perM2 ?? 1 << 30) - (b.perM2 ?? 1 << 30);
  });
  return res;
}

Map<String, dynamic> _json(String raw) {
  Object? v = raw;
  for (var i = 0; i < 3 && v is String; i++) {
    v = jsonDecode(v);
  }
  return v is Map ? v.cast<String, dynamic>() : {};
}

String _n(int? v) => v == null ? '–' : v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// Antwort mit Tabelle – ohne Sprachmodell, damit nichts dazuerfunden wird.
String listingAnswer(ListingAsk a, ListingResult r, {int max = 12}) {
  final what = switch (a.kind) { 'grundstueck' => 'Grundstücke', 'haus' => 'Häuser', _ => 'Wohnungen' };
  final crit = [
    if (a.minArea != null) 'ab ${_n(a.minArea)} m²',
    if (a.maxPrice != null) 'bis ${_n(a.maxPrice)} €',
    '${regionLabel(a.region)}${a.region == 'wien' && a.around ? ' und Umland' : ''}',
  ].join(', ');
  final b = StringBuffer();
  if (r.hits.isEmpty) {
    b.writeln('Ich habe ${r.seen} Anzeigen durchgesehen, aber keine passt zu deinen Kriterien ($crit).');
  } else {
    b.writeln('**${r.hits.length} passende $what** ($crit), aus ${r.seen} durchgesehenen Anzeigen${r.hits.length > max ? '. Die ersten $max' : ''}:\n');
    b
      ..writeln('| Ort | Größe | Preis | €/m² | Anzeige | Hinweis |')
      ..writeln('|---|---|---|---|---|---|');
    for (final l in r.hits.take(max)) {
      final t = l.title.replaceAll(RegExp(r'[|\[\]\n]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      b.writeln('| ${l.plz} ${l.place.replaceAll('|', ' ')} | ${_n(l.area)} m² | ${_n(l.price)} € | ${_n(l.perM2)} | '
          '[${t.length > 60 ? '${t.substring(0, 59)}…' : t}](${l.link}) | ${l.caution} |');
    }
  }
  b.writeln('\n**Durchsucht:** ${r.searched.isEmpty ? 'keine Seite erfolgreich' : r.searched.join(', ')}.');
  if (r.failed.isNotEmpty) b.writeln('**Ging nicht:** ${r.failed.join('; ')}.');
  if (r.implausible > 0) {
    b.writeln('${r.implausible} ${r.implausible == 1 ? 'Anzeige' : 'Anzeigen'} mit unplausiblem Preis (vermutlich je m²) ausgelassen.');
  }
  if (a.region == 'wien' && a.around) {
    b.writeln('Das Umland habe ich nach Postleitzahl eingegrenzt; die genaue Fahrzeit je Ort habe ich nicht geprüft.');
  }
  if (a.kind == 'grundstueck' && r.hits.isNotEmpty) b.writeln('Widmung, Aufschließung und Bauzwang stehen nicht in der Liste – das klärt erst die Anzeige oder die Gemeinde.');
  return b.toString().trim();
}

/// Endet die Antwort damit, dass sie die eigentliche Arbeit nur ankündigt („… führe ich nun eine direkte Suche durch.“)?
bool announcesOnly(String answer) {
  final t = answer.trim();
  if (t.endsWith('?') || RegExp(r'\]\(https?://').allMatches(t).length >= 3) return false;
  final lines = t.split(RegExp(r'\n+'));
  final last = lines.last.toLowerCase();
  return RegExp(r'\b(führe|starte|beginne|suche|durchsuche|öffne|recherchiere|prüfe|werde) ich (nun|jetzt|gleich|als nächstes|daher|deshalb|dir jetzt)\b|'
          r'\bich (führe|starte|beginne|suche|durchsuche|öffne|recherchiere|werde) (nun|jetzt|gleich|als nächstes|dir jetzt|dafür jetzt)\b|'
          r"\bi('ll| will| am going to) now (search|look|open|start)|\blet me (search|look|open) ")
      .hasMatch(last);
}

/// Schiebt die Antwort die Arbeit zurück („Du musst selbst auf den Plattformen suchen“)?
/// [strict] für den Chat: nur der ausdrückliche Rat, es selbst zu tun. Liefert die Antwort Treffer (Tabelle oder mehrere
/// Links), ist ein „prüf das direkt auf der Seite“ in Ordnung.
bool handsBack(String answer, {bool strict = false}) {
  if (announcesOnly(answer)) return true;
  final t = answer.toLowerCase();
  if (RegExp(r'^\s*\|.*\|', multiLine: true).allMatches(t).length >= 3 || RegExp(r'\]\(https?://').allMatches(t).length >= 3) return false;
  const site = r'(platt?form|portal|webseite|website|browser|online)';
  if (RegExp('(du|sie) (musst|müssen|solltest|sollten)[^.\\n]{0,80}\\b(selbst|selber|manuell)\\b[^.\\n]{0,80}(such|filter|prüf|öffn|anwend|$site)|'
          '\\b(such\\w*|filter\\w*|prüf\\w*|öffne) [^.\\n]{0,60}\\b(selbst|selber|manuell)\\b[^.\\n]{0,60}$site|'
          'you (need|have) to[^.\\n]{0,40}(search|check|filter)[^.\\n]{0,40}yourself')
      .hasMatch(t)) return true;
  if (strict) return false;
  return RegExp('(du|sie) (kannst|können)[^.\\n]{0,60}\\b(selbst|selber|manuell|direkt)\\b[^.\\n]{0,80}$site|'
          r'(konnte|kann)[^.\n]{0,60}keine (konkreten|spezifischen|filterbaren|passenden)|keine (konkreten|spezifischen)[^.\n]{0,40}(ergebnisse|angebote|treffer)')
      .hasMatch(t);
}

/// Karten (Bild, Titel, Preis, Link) zu den Treffern.
String listingCards(ListingResult r) => formatCardItems([
      for (final l in r.hits.take(40))
        PageItem(l.title, l.link, l.image, summary: 'Preis: ${_n(l.price)} € · ${_n(l.area)} m² · ${'${l.plz} ${l.place}'.trim()}'),
    ]);

/// Werkzeug für Chat und Agent-Teams: sucht selbst auf den Portalen und liefert passende Anzeigen.
class ListingTool extends AgentTool {
  ListingTool(this.driver);
  final BrowserDriver? Function() driver;

  /// Es gibt nur einen Browser: Mitglieder eines Teams kommen nacheinander dran.
  static Future<void> _turn = Future<void>.value();

  @override
  String get name => 'inserate';
  @override
  String get title => 'Inserate suchen';
  @override
  String get keywords => 'grundstück haus wohnung immobilie inserat anzeige willhaben immoscout kaufen mieten';
  @override
  String get description => 'Sucht Grundstücke, Häuser und Wohnungen in Österreich direkt auf ImmoScout24.at und willhaben, filtert nach Preis, '
      'Fläche und Gegend und liefert die passenden Anzeigen mit Link. Immer nutzen, statt den Nutzer auf die Portale zu verweisen.';
  @override
  bool get requiresNetwork => true;
  @override
  Duration? get timeout => const Duration(minutes: 6);
  @override
  List<ToolParam> get params => const [
        ToolParam('suche', ParamType.string, 'Alle Kriterien in einem Satz, z. B. "Grundstück Wien und Umland ab 600 m² bis 150000 €"'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final q = '${args['suche'] ?? ''}'.trim();
    final ask = (parseListing(q) ?? parseListing(ctx.userRequest))?.fill(parseListing(ctx.userRequest));
    if (ask == null) throw ToolException('Nenne die Art (Grundstück, Haus oder Wohnung), die Gegend und wenn möglich Preis und Fläche.');
    final d = driver();
    if (d == null) throw ToolException('Der Browser ist hier gerade nicht verfügbar (Hintergrund) – nutze web_search.');
    await ctx.ensureNetwork('Inserate auf ImmoScout24.at und willhaben suchen');
    final before = _turn;
    final mine = Completer<void>();
    _turn = mine.future;
    try {
      await before;
      await d.show();
      final r = await searchListings(d, ask, onStep: (s) => d.showActivity('sucht: $s'));
      if (r.searched.isEmpty) throw ToolException('Portale nicht lesbar: ${r.failed.join('; ')}');
      return '${listingAnswer(ask, r)}${r.hits.isEmpty ? '' : '\n$moreCardsMarker${listingCards(r)}'}';
    } finally {
      mine.complete();
    }
  }
}
