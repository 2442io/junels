// „Suche Testberichte für diese neun Fernseher“: je Eintrag eine eigene Suche. Eine Suche über alle zusammen findet nichts,
// und ein Modell, das neunmal selbst suchen soll, hört nach zwei Versuchen auf.

import 'answer_quality.dart';
import 'network_tools.dart';
import 'tool.dart';

/// Nummerierte Einträge am Anfang ihrer Beschreibung: „1.Samsung S99H•Bild: …2.Panasonic Z95B•…“ – auch ohne Zeilenumbrüche.
List<String> numberedItems(String text) {
  final out = <String>[];
  var from = 0;
  for (var n = 1; n <= 20; n++) {
    final m = RegExp('(?<!\\d)$n[.)]\\s*(?=\\p{Lu}|\\d*\\p{Lu})', unicode: true).allMatches(text, from).firstOrNull;
    if (m == null) break;
    final rest = text.substring(m.end);
    final name = _nameOf(rest);
    if (name.length < 2 || name.length > 70) break;
    out.add(name);
    from = m.end;
  }
  if (out.length >= 2) return out;
  // Häkchen- oder Punktliste: „[ ] TCL C7L Fernseher - Preis: …“
  final list = [
    for (final m in RegExp(r'^[ \t]*(?:[-*•][ \t]+(?:\[[ xX]?\][ \t]*)?|\[[ xX]?\][ \t]*)(.+)$', multiLine: true).allMatches(text)) _nameOf(m.group(1)!),
  ].where((n) => n.length >= 2 && n.length <= 70).toList();
  // einfache Punkte nur, wenn es Dinge mit Modellnamen sind – „- Preis“ ist kein Eintrag zum Nachschlagen
  final ticks = RegExp(r'^[ \t]*(?:[-*•][ \t]+)?\[[ xX]?\]', multiLine: true).hasMatch(text);
  return list.length >= 2 && (ticks || list.every((n) => RegExp(r'\d').hasMatch(n))) ? list : out;
}

String _nameOf(String rest) => rest.split(RegExp(r'\s*(?:[•\n;|↗]|: | – | - |, )')).first.replaceAll(RegExp(r'[*_`]'), '').trim();

/// Mehrere benannte Dinge nachzuschlagen? (Thema, Einträge) – null, wenn es keine solche Bitte ist.
/// [earlier]: frühere Nachrichten des Nutzers, für „such nochmal nach Testberichten für die Fernseher“.
({String topic, List<String> items})? itemSearch(String input, [List<String> earlier = const []]) {
  var items = numberedItems(input);
  final start = items.isEmpty ? -1 : input.indexOf(RegExp(r'(?:1[.)]|[-*•]|\[[ xX]?\])\s*[^\n]{0,8}' + RegExp.escape(items.first)));
  final head = start > 0 ? input.substring(0, start) : input;
  if (head.trim().isEmpty || head.length > 400 || !wantsWebSearch(head)) return null;
  if (items.length < 2) {
    if (!RegExp(r'\b(die|diese[nr]?|alle[nr]?|obige[nr]?|genannte[nr]?|these|them|those)\b', caseSensitive: false).hasMatch(head)) return null;
    for (final e in earlier.reversed.take(4)) {
      items = numberedItems(e);
      if (items.length >= 2) break;
    }
  }
  if (items.length < 2) return null;
  const skip = {'folgenden', 'folgende', 'diese', 'diesen', 'dieser', 'nochmals', 'nochmal', 'alle', 'allen', 'jeden', 'jedes', 'genannten', 'obigen', 'tabelle', 'liste'};
  final topic = contentWords(head).where((w) => !skip.contains(w)).take(4).join(' ');
  return (topic: topic, items: items.take(12).toList());
}

/// Nennt ein Treffer wirklich diesen Eintrag? Modellnummern („S99H“) müssen vorkommen, sonst ist es ein anderes Gerät.
bool hitNames(String item, SearchHit h) {
  String flat(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]+', unicode: true), '');
  final hay = flat('${h.title} ${h.snippet} ${h.url}');
  final words = item.split(RegExp(r'\s+'));
  final codes = words.where((w) => RegExp(r'\d').hasMatch(w)).map(flat).where((w) => w.length >= 2).toList();
  if (codes.isNotEmpty) {
    // „TCL C7L 55C7L“: eine der Modellnummern genügt; reine Zahlen („iPhone 15“) müssen immer stimmen
    final models = codes.where((c) => RegExp(r'\p{L}', unicode: true).hasMatch(c));
    return codes.where((c) => !models.contains(c)).every(hay.contains) && (models.isEmpty || models.any(hay.contains));
  }
  return words.map(flat).where((w) => w.length >= 3).every(hay.contains);
}

class ItemSearchTool extends AgentTool {
  ItemSearchTool(this.items, this.topic, {this.fetcher = httpGetText, this.perItem = 3, this.onProgress});
  final List<String> items;
  final String topic;
  final int perItem;
  final Future<String> Function(Uri uri) fetcher;
  final void Function(int done, int of)? onProgress;

  @override
  String get name => 'web_search';
  @override
  String get title => 'Websuche';
  @override
  String get description => 'Sucht für jeden Eintrag einzeln.';
  @override
  bool get requiresNetwork => true;
  @override
  List<ToolParam> get params => const [];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    await ctx.ensureNetwork('Websuche nach „$topic“ für ${items.length} Einträge');
    final found = List<List<SearchHit>?>.filled(items.length, null);
    var done = 0;
    // höchstens drei gleichzeitig: Suchmaschinen sperren sonst
    for (var i = 0; i < items.length; i += 3) {
      await Future.wait([
        for (var k = i; k < items.length && k < i + 3; k++)
          () async {
            try {
              final (hits, _, _) = await WebSearchTool.searchAllEngines('${items[k]} $topic'.trim(), fetcher).timeout(const Duration(seconds: 14));
              found[k] = hits.where((h) => hitNames(items[k], h)).take(perItem).toList();
            } catch (_) {
              found[k] = null;
            }
            onProgress?.call(++done, items.length);
          }(),
      ]);
    }
    if (found.every((f) => f == null)) throw ToolException('Die Websuche antwortet gerade nicht.');
    String cut(String s, int n) => s.length > n ? '${s.substring(0, n)} …' : s;
    return [
      'Treffer je Eintrag. Der Nutzer sieht sie als Karten. Geh JEDEN Eintrag durch und nenne, was die Treffer zu „$topic“ sagen, mit Link. '
          'Noten und Urteile nur, wenn sie in einem Treffer stehen. Zu Einträgen ohne Treffer schreib „nichts gefunden“ – nichts aus der Beschreibung des Nutzers wiederholen.',
      for (var i = 0; i < items.length; i++) ...[
        '\n## ${i + 1}. ${items[i]}',
        if (found[i] == null)
          'Suche hat nicht geantwortet.'
        else if (found[i]!.isEmpty)
          'Nichts gefunden, das genau „${items[i]}“ nennt.'
        else
          for (final h in found[i]!) '- ${h.title}\n${h.snippet.isEmpty ? '' : '  ${cut(h.snippet, 220)}\n'}${h.image.isEmpty ? '' : '  Bild: ${h.image}\n'}  Link: ${h.url}',
      ],
    ].join('\n');
  }
}
