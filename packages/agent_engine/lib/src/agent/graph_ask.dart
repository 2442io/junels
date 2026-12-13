// Fragen an das Wissensnetz – direkt beantwortet, ohne Sprachmodell: „Welche Funktionen hat Geobob?“,
// „Wo wird Login genutzt?“, „Was haben Junels und Mindboard gemeinsam?“, „Welche Projekte haben einen Crawler?“,
// „Gibt es Dubletten?“ … Was sich nicht direkt beantworten lässt, bekommt einen kompakten Auszug fürs Sprachmodell.

import '../knowledge_graph.dart';
import 'product_tools.dart' show foldText;

/// Antwort aus dem Netz: lesbarer Text (Markdown), beteiligte Knoten (zum Hervorheben) und ein Auszug fürs Sprachmodell.
class GraphAnswer {
  GraphAnswer(this.text, this.nodes, {this.context = '', this.direct = true});
  final String text;
  final List<String> nodes;
  final String context;

  /// true = die Frage wurde aus den Verbindungen beantwortet; false = nur passende Einträge gefunden
  final bool direct;
}

final _generic = {
  for (final w in ['projekt', 'projekte', 'produkt', 'produkte', 'funktion', 'funktionen', 'feature', 'features', 'idee', 'ideen', 'dokument', 'dokumente',
    'technik', 'person', 'personen', 'kunde', 'kunden', 'netz', 'wissensnetz', 'app', 'apps', 'welche', 'welcher', 'welches', 'was', 'wer', 'wo', 'gibt',
    'haben', 'hat', 'mein', 'meine', 'meinen', 'meiner', 'my', 'which', 'what', 'where', 'who', 'does', 'have', 'has'])
    ...graphTokens(w),
};

String _typeName(GraphNode n) => graphTypes[n.type] ?? n.type;

/// Knoten, die in der Frage genannt sind – längste Namen zuerst, jedes Wort nur einmal.
List<GraphNode> graphEntities(KnowledgeGraph g, String question) {
  final toks = graphTokens(question);
  final used = List<bool>.filled(toks.length, false);
  final out = <GraphNode>[];
  for (var len = 6; len >= 1; len--) {
    for (var i = 0; i + len <= toks.length; i++) {
      if (used.sublist(i, i + len).any((x) => x)) continue;
      final part = toks.sublist(i, i + len);
      if (len == 1 && (_generic.contains(part.first) || part.first.length < 3)) continue;
      final n = g.byKey(part.join(' '));
      if (n == null || out.contains(n)) continue;
      out.add(n);
      used.fillRange(i, i + len, true);
    }
  }
  // Projekte/Produkte auch erkennen, wenn alle Wörter ihres Namens irgendwo vorkommen
  final set = toks.toSet();
  for (final p in g.products) {
    if (out.contains(p)) continue;
    final k = graphNameKey(p.name).split(' ').where((t) => t.length >= 3 && !_generic.contains(t)).toList();
    if (k.isNotEmpty && k.every(set.contains)) out.add(p);
  }
  return out;
}

String _rel(GraphEdge e, GraphNode self, GraphNode other) =>
    e.from == self.id ? '${graphRelations[e.type] ?? e.type} ${other.name}' : '${other.name} → ${graphRelations[e.type] ?? e.type}';

/// Kompakter Auszug aus dem Netz zu einer Frage – fürs Sprachmodell (begrenzt auf [max] Zeichen).
String graphContext(KnowledgeGraph g, String question, {int max = 3500}) {
  final picked = <GraphNode>[...graphEntities(g, question)];
  for (final n in g.search(question, limit: 10)) {
    if (!picked.contains(n)) picked.add(n);
  }
  final b = StringBuffer();
  for (final n in picked.take(14)) {
    final nb = g.neighbors(n.id);
    final s = n.summary.length > 160 ? '${n.summary.substring(0, 157)}…' : n.summary;
    final line = StringBuffer('- ${n.name} (${_typeName(n)})${s.isEmpty ? '' : ': $s'}');
    if (nb.isNotEmpty) line.write(' | ${nb.take(8).map((x) => _rel(x.$1, n, x.$2)).join('; ')}${nb.length > 8 ? ' …(+${nb.length - 8})' : ''}');
    if (b.length + line.length > max) break;
    b.writeln(line);
  }
  return b.toString().trim();
}

String _list(Iterable<GraphNode> l, {int max = 12}) {
  final x = l.toList();
  if (x.isEmpty) return '–';
  return '${x.take(max).map((n) => n.name).join(', ')}${x.length > max ? ' … (+${x.length - max})' : ''}';
}

bool _has(String f, String pattern) => RegExp(pattern).hasMatch(f);

/// Eine Frage ans Netz beantworten.
GraphAnswer askGraph(KnowledgeGraph g, String question) {
  final q = question.trim();
  if (g.nodes.isEmpty) return GraphAnswer('Das Wissensnetz ist noch leer.', const []);
  final f = foldText(q);
  final ents = graphEntities(g, q);
  final e = ents.firstOrNull;
  final ctx = graphContext(g, q);

  // Dubletten / doppelt gebaut
  if (_has(f, r'dublett|duplikat|duplicate|mehrfach|doppelt|zweimal|twice')) {
    if (_has(f, r'gebaut|entwickelt|built|programmiert|umgesetzt')) {
      final d = g.duplicates();
      return GraphAnswer(
          d.isEmpty ? 'Nichts doppelt gebaut.' : '**Doppelt gebaut (${d.length})**\n${d.take(10).map((i) => '- ${i.title} – ${i.detail}').join('\n')}',
          [for (final i in d.take(10)) ...i.nodes],
          context: ctx);
    }
    final d = g.duplicateNodes();
    return GraphAnswer(
        d.isEmpty
            ? 'Keine Dubletten gefunden.'
            : '**${d.length} mögliche Dubletten**\n${d.take(12).map((x) => '- ${g.nodes[x.keep]?.name} = ${g.nodes[x.drop]?.name} (${x.why})').join('\n')}\n\n_Unter Einsichten → Dubletten zusammenführen._',
        [for (final x in d.take(12)) ...[x.keep, x.drop]],
        context: ctx);
  }

  // Lücken
  if (_has(f, r'\bluecke|\bluecken|fehlt|fehlen|gap|missing')) {
    var l = g.gaps();
    if (e != null) l = l.where((i) => i.nodes.contains(e.id)).toList();
    return GraphAnswer(
        l.isEmpty ? 'Keine Lücken erkannt${e == null ? '' : ' bei ${e.name}'}.' : '**Lücken**\n${l.take(10).map((i) => '- ${i.title} – ${i.detail}').join('\n')}',
        [for (final i in l.take(10)) ...i.nodes],
        context: ctx);
  }

  // Zusammenbringen
  if (_has(f, r'synergi|joint|bundle|kooperation|zusammenbring|zusammenpass|passt .*zusammen|zusammen passen|team up')) {
    var l = g.synergies();
    if (e != null) l = l.where((i) => i.nodes.contains(e.id)).toList();
    return GraphAnswer(
        l.isEmpty ? 'Noch keine passenden Paare.' : '**Zusammenbringen**\n${l.take(8).map((i) => '- ${i.title} – ${i.detail}').join('\n')}',
        [for (final i in l.take(8)) ...i.nodes],
        context: ctx);
  }

  // Vergleich zweier Knoten
  if (ents.length >= 2 && _has(f, r'gemeinsam|unterschied|vergleich|versus|\bvs\b|compare|common|differ|beide|und .* gleich')) {
    final a = ents[0], b = ents[1];
    final vs = g.vectors();
    String base(GraphNode x) => graphNameKey(x.name.split(' · ').first);
    bool same(GraphNode x, GraphNode y) => x.id == y.id || base(x) == base(y) || cosine(vs[x.id]!, vs[y.id]!) >= 0.55;
    Set<GraphNode> parts(GraphNode p) => {...g.capabilitiesOf(p.id), for (final (ed, o) in g.neighbors(p.id)) if (ed.type == 'nutzt' && ed.from == p.id) o};
    final ca = parts(a), cb = parts(b);
    final both = [for (final x in ca) if (cb.any((y) => same(x, y))) x];
    final onlyA = [for (final x in ca) if (!cb.any((y) => same(x, y))) x];
    final onlyB = [for (final y in cb) if (!ca.any((x) => same(x, y))) y];
    final sharedTags = a.tags.map(foldText).toSet().intersection(b.tags.map(foldText).toSet());
    final sim = cosine(vs[a.id]!, vs[b.id]!);
    return GraphAnswer(
        '**${a.name} und ${b.name}**\n'
        '- Gemeinsam: ${_list(both)}\n'
        '- Nur ${a.name}: ${_list(onlyA)}\n'
        '- Nur ${b.name}: ${_list(onlyB)}'
        '${sharedTags.isEmpty ? '' : '\n- Gleiche Schlagwörter: ${sharedTags.join(', ')}'}\n'
        '- Thematische Nähe: ${(sim * 100).round()} %',
        [a.id, b.id, ...both.map((x) => x.id)],
        context: ctx);
  }

  // Wie viele …
  if (_has(f, r'^wie ?viele|how many|anzahl|wieviel')) {
    if (e != null) {
      final by = <String, int>{};
      for (final (_, o) in g.neighbors(e.id)) {
        by[o.type] = (by[o.type] ?? 0) + 1;
      }
      return GraphAnswer(
          '**${e.name}** hat ${g.neighbors(e.id).length} Verbindungen'
          '${by.isEmpty ? '.' : ': ${by.entries.map((x) => '${x.value} × ${graphTypes[x.key] ?? x.key}').join(', ')}.'}',
          [e.id],
          context: ctx);
    }
    final by = <String, int>{};
    for (final n in g.nodes.values) {
      by[n.type] = (by[n.type] ?? 0) + 1;
    }
    return GraphAnswer(
        '**${g.nodes.length} Punkte, ${g.edges.length} Verbindungen**\n${[for (final t in graphTypes.keys) if (by[t] != null) '- ${graphTypes[t]}: ${by[t]}'].join('\n')}',
        const [],
        context: ctx);
  }

  // Neu / zuletzt
  if (_has(f, r'\bneu|zuletzt|kuerzlich|heute|diese woche|recent|latest|new\b')) {
    final since = DateTime.now().subtract(Duration(days: _has(f, r'heute|today') ? 1 : 7));
    final l = [for (final n in g.nodes.values) if (n.created.isAfter(since)) n]..sort((a, b) => b.created.compareTo(a.created));
    return GraphAnswer(l.isEmpty ? 'In dieser Zeit ist nichts Neues dazugekommen.' : '**Neu im Netz (${l.length})**\n${l.take(15).map((n) => '- ${n.name} (${_typeName(n)})').join('\n')}',
        [for (final n in l.take(15)) n.id],
        context: ctx);
  }

  if (e != null) {
    // Wozu gehört …
    if (_has(f, r'zu welch|wozu|wo ?hin|gehoert .* zu|belongs|part of|in welch')) {
      final o = g.ownersOf(e.id);
      return GraphAnswer(o.isEmpty ? '${e.name} gehört zu keinem Projekt oder Produkt.' : '**${e.name}** gehört zu: ${_list(o)}', [e.id, ...o.map((x) => x.id)], context: ctx);
    }
    // Wer nutzt / wo kommt vor …
    if (_has(f, r'nutzt|nutzen|verwendet|braucht|benoetigt|kommt .*vor|vorkommt|genutzt|uses|used|depend')) {
      final users = <GraphNode>{
        for (final (ed, o) in g.neighbors(e.id))
          if (ed.to == e.id && (ed.type == 'nutzt' || ed.type == 'teil_von')) o,
        ...g.ownersOf(e.id),
      };
      // ähnliche Funktionen in anderen Projekten
      final like = <String>[];
      for (final (n, _) in g.similar(e.id, limit: 6, min: 0.5, types: const {'funktion', 'technik'})) {
        final o = g.ownersOf(n.id);
        if (o.isNotEmpty) like.add('${n.name} (${o.map((x) => x.name).join(', ')})');
      }
      return GraphAnswer(
          '**${e.name}** wird genutzt von: ${_list(users)}${like.isEmpty ? '' : '\nÄhnlich auch: ${like.join('; ')}'}',
          [e.id, ...users.map((x) => x.id)],
          context: ctx);
    }
    // Funktionen / Bestandteile
    if (_has(f, r'funktion|feature|kann|faehigkeit|capabilit|bietet|besteht|bestandteil|enthaelt|was hat|teile|dokument')) {
      final caps = g.capabilitiesOf(e.id);
      final docs = [for (final (ed, o) in g.neighbors(e.id)) if (ed.to == e.id && ed.type == 'teil_von' && o.type == 'dokument') o];
      final other = [for (final (ed, o) in g.neighbors(e.id)) if (ed.to == e.id && ed.type == 'teil_von' && o.type != 'dokument' && !caps.contains(o)) o];
      return GraphAnswer(
          '**${e.name}** (${_typeName(e)})\n'
          '- Funktionen (${caps.length}): ${_list(caps, max: 25)}'
          '${docs.isEmpty ? '' : '\n- Dokumente (${docs.length}): ${_list(docs)}'}'
          '${other.isEmpty ? '' : '\n- Weitere Teile: ${_list(other)}'}',
          [e.id, ...caps.map((x) => x.id)],
          context: ctx);
    }
  }

  // Welche Projekte haben/nutzen <Begriff>?
  if (_has(f, r'welche[snrm]? (projekt|produkt|app)|which (project|product|app)|wo (gibt|habe)|in welchen')) {
    final term = graphTokens(q).where((t) => !_generic.contains(t)).join(' ');
    final owners = <String, (GraphNode, List<String>)>{};
    if (term.isNotEmpty) {
      for (final (n, _) in g.similar(term, limit: 40, min: 0.3, types: const {'funktion', 'technik', 'dokument', 'idee'})) {
        for (final o in g.ownersOf(n.id)) {
          (owners[o.id] ??= (o, <String>[])).$2.add(n.name);
        }
      }
      for (final (p, _) in g.similar(term, limit: 6, min: 0.35, types: const {'projekt', 'produkt'})) {
        owners.putIfAbsent(p.id, () => (p, <String>[]));
      }
    }
    if (owners.isNotEmpty) {
      final l = owners.values.toList()..sort((a, b) => b.$2.length.compareTo(a.$2.length));
      return GraphAnswer(
          '**${l.length} Projekte/Produkte**\n${l.take(12).map((x) => '- ${x.$1.name}${x.$2.isEmpty ? '' : ': ${x.$2.take(4).join(', ')}'}').join('\n')}',
          [for (final x in l.take(12)) x.$1.id],
          context: ctx);
    }
  }

  // Ein Knoten genannt: beschreiben
  if (e != null) {
    final nb = g.neighbors(e.id);
    final like = [for (final (n, _) in g.similar(e.id, limit: 4, min: 0.4)) if (!nb.any((x) => x.$2.id == n.id)) n];
    return GraphAnswer(
        '**${e.name}** (${_typeName(e)})'
        '${e.summary.isEmpty ? '' : '\n${e.summary.length > 400 ? '${e.summary.substring(0, 397)}…' : e.summary}'}'
        '${nb.isEmpty ? '' : '\n${nb.take(12).map((x) => '- ${_rel(x.$1, e, x.$2)}').join('\n')}${nb.length > 12 ? '\n- … ${nb.length - 12} weitere' : ''}'}'
        '${like.isEmpty ? '' : '\nÄhnlich: ${_list(like)}'}',
        [e.id, ...nb.take(12).map((x) => x.$2.id)],
        context: ctx);
  }

  // Sonst: passende Einträge
  final hits = g.search(q, limit: 8);
  if (hits.isEmpty) return GraphAnswer('Dazu finde ich nichts im Wissensnetz.', const [], context: ctx, direct: false);
  return GraphAnswer(
      '**Passende Einträge**\n${hits.map((n) {
        final o = g.ownersOf(n.id);
        return '- ${n.name} (${_typeName(n)})${o.isEmpty ? '' : ' – ${o.map((x) => x.name).join(', ')}'}';
      }).join('\n')}',
      [for (final n in hits) n.id],
      context: ctx,
      direct: false);
}
