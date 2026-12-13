// Werkzeug „Wissensnetz“: Junels trägt Projekte, Produkte, Funktionen, Personen … ein, verbindet sie
// und fragt das Netz ab – auch die Einsichten (doppelt gebaut, Lücken, was zusammenpasst).

import '../knowledge_graph.dart';
import 'tool.dart';

class KnowledgeGraphTool extends AgentTool {
  KnowledgeGraphTool(this.graph, {required this.save});
  final KnowledgeGraph Function() graph;
  final Future<void> Function() save;

  @override
  String get name => 'wissensnetz';
  @override
  String get title => 'Wissensnetz';
  @override
  String get keywords => 'wissensnetz projekt projekte produkt produkte funktion feature merk dir zusammenhang verbindung doppelt '
      'doppelentwicklung lücke gap joint venture kooperation zusammenbringen synergie überblick portfolio repo';
  @override
  String get description => 'Dein Netz aus Projekten, Produkten, Funktionen, Personen und Ideen: eintragen (add), verbinden (relate), '
      'nachschlagen (find) oder auswerten (insights: doppelt gebaut, Lücken, was sich zusammenbringen lässt). '
      'Trag Neues ein, sobald der Nutzer über seine Projekte erzählt.';
  @override
  List<ToolParam> get params => const [
        ToolParam('action', ParamType.enumeration, 'add, relate, find, insights oder remove', values: ['add', 'relate', 'find', 'insights', 'remove']),
        ToolParam('name', ParamType.string, 'Name des Knotens (add/find/remove) bzw. Suchtext'),
        ToolParam('type', ParamType.enumeration, 'Art (add)', values: ['projekt', 'produkt', 'funktion', 'technik', 'person', 'kunde', 'idee', 'dokument', 'notiz']),
        ToolParam('summary', ParamType.string, 'ein, zwei Sätze, was es ist (add)'),
        ToolParam('tags', ParamType.string, 'Schlagwörter, Zielgruppe, Markt – mit Komma (add)'),
        ToolParam('part_of', ParamType.string, 'gehört zu (Produkt/Projekt), mehrere mit Komma (add)'),
        ToolParam('uses', ParamType.string, 'nutzt (Technik, andere Funktion), mit Komma (add)'),
        ToolParam('from', ParamType.string, 'von (relate)'),
        ToolParam('to', ParamType.string, 'zu (relate)'),
        ToolParam('relation', ParamType.enumeration, 'Beziehung (relate)', values: ['teil_von', 'nutzt', 'ergänzt', 'ähnlich', 'konkurriert', 'für', 'von', 'verwandt']),
        ToolParam('kind', ParamType.enumeration, 'welche Einsichten (insights)', values: ['alle', 'doppelt', 'luecken', 'synergien']),
        ToolParam('source', ParamType.string, 'woher (Repo-/Web-Adresse, Dokument); leer = dieser Chat'),
      ];

  List<String> _list(Object? v) => [for (final x in '${v ?? ''}'.split(RegExp(r'[,;\n]'))) if (x.trim().isNotEmpty) x.trim()];

  String _describe(KnowledgeGraph g, GraphNode n) {
    final nb = g.neighbors(n.id);
    return [
      '${n.name} (${graphTypes[n.type] ?? n.type})${n.byAgent ? ' – von Junels eingetragen' : ''}',
      if (n.summary.isNotEmpty) '  ${n.summary}',
      if (n.tags.isNotEmpty) '  Schlagwörter: ${n.tags.join(', ')}',
      for (final (e, o) in nb.take(12)) '  ${e.from == n.id ? '→ ${graphRelations[e.type]} ${o.name}' : '← ${o.name} ${graphRelations[e.type]}'}',
      if (n.sources.isNotEmpty) '  Quellen: ${n.sources.take(3).join(', ')}',
    ].join('\n');
  }

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final g = graph();
    final action = '${args['action'] ?? 'find'}';
    final name = '${args['name'] ?? ''}'.trim();
    switch (action) {
      case 'add':
        if (name.isEmpty) throw ToolException('name fehlt');
        final src = '${args['source'] ?? ''}'.trim();
        final n = g.upsert(name,
            type: '${args['type'] ?? ''}'.isEmpty ? null : '${args['type']}',
            summary: '${args['summary'] ?? ''}',
            tags: _list(args['tags']),
            source: src.isEmpty ? 'Chat' : src,
            byAgent: true);
        final linked = <String>[];
        for (final p in _list(args['part_of'])) {
          final o = g.byName(p) ?? g.upsert(p, type: 'produkt', source: src.isEmpty ? 'Chat' : src, byAgent: true);
          g.relate(n.id, o.id, 'teil_von');
          linked.add('gehört zu ${o.name}');
        }
        for (final u in _list(args['uses'])) {
          final o = g.byName(u) ?? g.upsert(u, type: 'technik', source: src.isEmpty ? 'Chat' : src, byAgent: true);
          g.relate(n.id, o.id, 'nutzt');
          linked.add('nutzt ${o.name}');
        }
        await save();
        // gleich zeigen, ob es so etwas schon gibt – Doppelentwicklungen früh erkennen
        final like = [for (final h in g.similar(n.id, limit: 4, min: 0.45)) if (!g.neighbors(n.id).any((x) => x.$2.id == h.$1.id)) h.$1];
        return 'Im Wissensnetz: ${n.name} (${graphTypes[n.type]})${linked.isEmpty ? '' : ', ${linked.join(', ')}'}.'
            '${like.isEmpty ? '' : '\nÄhnlich schon vorhanden: ${like.map((x) => '${x.name} (${graphTypes[x.type]})').join(', ')} – erwähne das kurz, falls es eine Doppelentwicklung sein könnte.'}';
      case 'relate':
        final a = g.byName('${args['from'] ?? ''}'), b = g.byName('${args['to'] ?? ''}');
        if (a == null || b == null) throw ToolException('Nicht im Wissensnetz: ${a == null ? args['from'] : args['to']} – erst mit add eintragen.');
        final rel = '${args['relation'] ?? 'verwandt'}';
        g.relate(a.id, b.id, rel);
        await save();
        return 'Verbunden: ${a.name} ${graphRelations[rel] ?? rel} ${b.name}.';
      case 'remove':
        final n = g.byName(name);
        if (n == null) throw ToolException('Nicht im Wissensnetz: $name');
        g.remove(n.id);
        await save();
        ctx.answerNow = true;
        return 'Entfernt: ${n.name}.';
      case 'insights':
        final kind = '${args['kind'] ?? 'alle'}';
        final list = switch (kind) {
          'doppelt' => g.duplicates(),
          'luecken' => g.gaps(),
          'synergien' => g.synergies(),
          _ => [...g.duplicates().take(5), ...g.gaps().take(5), ...g.synergies().take(5)],
        };
        if (g.products.length < 2) {
          return 'Zu wenig im Netz: ${g.products.length} Produkte/Projekte. Für Einsichten braucht es mindestens zwei mit ihren Funktionen '
              '(add mit type=funktion und part_of=Produkt). Frag den Nutzer nach seinen Produkten oder lies seine Repos.';
        }
        if (list.isEmpty) return 'Keine Auffälligkeiten (${g.nodes.length} Knoten, ${g.edges.length} Verbindungen).';
        const label = {'doppelt': 'Doppelt gebaut', 'luecke': 'Lücke', 'synergie': 'Zusammenbringen'};
        return [for (final i in list) '- ${label[i.kind]}: ${i.title} – ${i.detail}'].join('\n');
      default:
        if (name.isEmpty) {
          return 'Wissensnetz: ${g.nodes.length} Knoten, ${g.edges.length} Verbindungen. Produkte/Projekte: '
              '${g.products.map((p) => p.name).take(20).join(', ')}';
        }
        final hits = g.search(name, limit: 6);
        if (hits.isEmpty) return 'Nichts zu „$name“ im Wissensnetz.';
        return hits.map((n) => _describe(g, n)).join('\n\n');
    }
  }
}
