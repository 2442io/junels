// Werkzeug „Wissensnetz“: Junels trägt Projekte, Produkte, Funktionen, Personen … ein, verbindet sie
// und fragt das Netz ab – auch die Einsichten (doppelt gebaut, Lücken, was zusammenpasst).

import 'dart:convert';

import '../knowledge_graph.dart';
import 'graph_ask.dart';
import 'network_tools.dart' show httpGetText;
import 'tool.dart';

const insightLabels = {'doppelt': 'Doppelt gebaut', 'luecke': 'Lücke', 'synergie': 'Zusammenbringen'};

/// Auswertung fürs Gespräch – ohne Sprachmodell lesbar (Markdown). null = zu wenig im Netz.
String? graphInsightsReport(KnowledgeGraph g, {int each = 5}) {
  if (g.products.length < 2) return null;
  final b = StringBuffer('**Dein Wissensnetz** – ${g.products.length} Projekte/Produkte, ${g.nodes.length} Punkte, ${g.edges.length} Verbindungen.\n');
  void part(String title, List<GraphInsight> l, String none, String step) {
    b.writeln('\n**$title**');
    if (l.isEmpty) {
      b.writeln(none);
      return;
    }
    for (final i in l.take(each)) {
      b.writeln('- **${i.title}** – ${i.detail}');
    }
    b.writeln('_Erster Schritt: ${step}_');
  }

  part('Doppelt gebaut', g.duplicates(), 'Nichts Doppeltes gefunden.', 'die Funktion einmal sauber bauen und in beiden Projekten nutzen.');
  part('Lücken', g.gaps(), 'Keine Lücken erkannt (dafür braucht es mindestens drei Projekte mit Funktionen).', 'prüfen, ob die fehlende Funktion den Nutzern dort wirklich fehlt.');
  part('Zusammenbringen (Bundle / Joint Venture)', g.synergies(), 'Noch keine passenden Paare.', 'eine gemeinsame Zielgruppe benennen und ein kleines Bundle testen.');
  return b.toString().trim();
}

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
      'nachschlagen (find), Fragen dazu beantworten (ask: z. B. „Welche Funktionen hat X?“, „Wo wird Y genutzt?“, „Was haben X und Y gemeinsam?“), '
      'Dubletten finden und zusammenführen (duplicates, merge) oder auswerten (insights: doppelt gebaut, Lücken, was sich zusammenbringen lässt). '
      'Trag Neues ein, sobald der Nutzer über seine Projekte erzählt.';
  @override
  List<ToolParam> get params => const [
        ToolParam('action', ParamType.enumeration, 'add, relate, find, ask, insights, duplicates, merge oder remove',
            values: ['add', 'relate', 'find', 'ask', 'insights', 'duplicates', 'merge', 'remove']),
        ToolParam('question', ParamType.string, 'Frage ans Netz in eigenen Worten (ask)'),
        ToolParam('name', ParamType.string, 'Name des Knotens (add/find/remove) bzw. Suchtext'),
        ToolParam('type', ParamType.enumeration, 'Art (add)', values: ['projekt', 'produkt', 'funktion', 'technik', 'person', 'kunde', 'idee', 'dokument', 'notiz']),
        ToolParam('summary', ParamType.string, 'ein, zwei Sätze, was es ist (add)'),
        ToolParam('tags', ParamType.string, 'Schlagwörter, Zielgruppe, Markt – mit Komma (add)'),
        ToolParam('part_of', ParamType.string, 'gehört zu (Produkt/Projekt), mehrere mit Komma (add)'),
        ToolParam('uses', ParamType.string, 'nutzt (Technik, andere Funktion), mit Komma (add)'),
        ToolParam('from', ParamType.string, 'von (relate) bzw. der Knoten, der aufgeht (merge)'),
        ToolParam('to', ParamType.string, 'zu (relate) bzw. der Knoten, der bleibt (merge)'),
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
      case 'ask':
        final q = '${args['question'] ?? ''}'.trim().isEmpty ? name : '${args['question']}'.trim();
        if (q.isEmpty) throw ToolException('question fehlt');
        final a = askGraph(g, q);
        return '${a.text}${a.context.isEmpty ? '' : '\n\nAuszug aus dem Wissensnetz:\n${a.context}'}';
      case 'duplicates':
        final d = g.duplicateNodes();
        if (d.isEmpty) return 'Keine Dubletten im Wissensnetz (${g.nodes.length} Knoten).';
        return '${d.length} mögliche Dubletten (bleibt = geht auf):\n'
            '${d.take(25).map((x) => '- ${g.nodes[x.keep]?.name} = ${g.nodes[x.drop]?.name} (${x.why})').join('\n')}\n'
            'Zusammenführen nur nach Rückfrage beim Nutzer: action=merge, to=bleibt, from=geht auf.';
      case 'merge':
        final keep = g.byName('${args['to'] ?? ''}'), drop = g.byName('${args['from'] ?? ''}');
        if (keep == null || drop == null) throw ToolException('Nicht im Wissensnetz: ${keep == null ? args['to'] : args['from']}');
        if (keep.id == drop.id) return 'Das ist schon derselbe Knoten.';
        g.merge(keep.id, drop.id);
        await save();
        return 'Zusammengeführt: ${drop.name} ist jetzt Teil von ${keep.name}.';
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
        return [for (final i in list) '- ${insightLabels[i.kind]}: ${i.title} – ${i.detail}'].join('\n');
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

// ------------------------------------------------------------------ GitHub einlesen (ohne Sprachmodell)

/// Funktionen aus einer README: die Aufzählung unter einer Überschrift wie „Features“ / „Funktionen“,
/// sonst die ersten Aufzählungspunkte. Kurz gehalten (Name einer Funktion, kein Satz).
List<String> featuresFromReadme(String md, {int max = 12}) {
  final lines = md.split('\n');
  final head = RegExp(r'^#{1,4}\s*(.*)$');
  final bullet = RegExp(r'^\s{0,6}(?:[-*+•▪◦‣●■–]|\d{1,2}[.)])\s+(?:\[[ xX]\]\s*)?(.+)$');
  final want = RegExp(r'feature|funktion|kann|what it does|highlights|capabilit|fähigkeit|leistung', caseSensitive: false);
  List<String> collect(int from, {bool stopAtHeading = true}) {
    final out = <String>[];
    for (var i = from; i < lines.length && out.length < max; i++) {
      final l = lines[i];
      if (stopAtHeading && head.hasMatch(l) && out.isNotEmpty) break;
      final m = bullet.firstMatch(l);
      if (m == null) continue;
      var t = m.group(1)!
          .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '')
          .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (x) => x.group(1)!)
          .replaceAll(RegExp(r'[*_`]'), '')
          .replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '')
          .trim();
      // „Name: Erklärung“ / „Name – Erklärung“ → Name
      final cut = RegExp(r'\s[–—-]\s|:\s').firstMatch(t);
      if (cut != null && cut.start >= 3) t = t.substring(0, cut.start);
      if (t.length > 60) t = '${t.substring(0, 57).trimRight()}…';
      if (t.length < 3 || t.startsWith('http')) continue;
      if (!out.any((x) => x.toLowerCase() == t.toLowerCase())) out.add(t);
    }
    return out;
  }

  for (var i = 0; i < lines.length; i++) {
    final m = head.firstMatch(lines[i]);
    if (m != null && want.hasMatch(m.group(1)!)) {
      final f = collect(i + 1);
      if (f.isNotEmpty) return f;
    }
  }
  return collect(0, stopAtHeading: false).take(8).toList();
}

/// Funktionen an ein Projekt hängen. Gibt es dieselbe Funktion schon bei einem anderen Projekt, bekommt sie einen
/// eigenen Knoten („Login · Geobob“) – so wird „doppelt gebaut“ sichtbar. Zählt neue Funktionen.
int addFeatures(KnowledgeGraph g, GraphNode p, Iterable<String> feats, {String source = ''}) {
  var added = 0;
  for (final f in feats) {
    var fname = f;
    final have = g.byName(f);
    if (have != null && have.type == 'funktion' && !g.neighbors(have.id).any((x) => x.$2.id == p.id)) fname = '$f · ${p.name}';
    final existed = g.byName(fname) != null;
    final n = g.upsert(fname, type: 'funktion', source: source);
    g.relate(n.id, p.id, 'teil_von');
    if (!existed) added++;
  }
  return added;
}

/// Aufzählungszeichen aus PDFs (•, ▪, ●, –, ✓ …) zu Markdown-Listen, damit die Funktionen erkannt werden.
String normalizeBullets(String text) => text
    .split('\n')
    .map((l) => l.replaceFirst(RegExp(r'^\s*[•▪●◦·‣∙■□➤►✓✔–—]\s*'), '- '))
    .join('\n');

/// Ein Dokument (PDF, Markdown, Text) ins Netz: Projekt, Dokument-Knoten, Funktionen aus Aufzählungen.
/// Gibt die Zahl neuer Funktionen zurück.
int addDocumentToGraph(KnowledgeGraph g, {required String project, required String file, required String text, String source = ''}) {
  final p = g.upsert(project, type: g.byName(project)?.type ?? 'projekt', source: source);
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final d = g.upsert(file, type: 'dokument', summary: clean.length > 220 ? '${clean.substring(0, 217)}…' : clean, source: source);
  g.relate(d.id, p.id, 'teil_von');
  return addFeatures(g, p, featuresFromReadme(normalizeBullets(text)), source: source);
}

/// Einträge aus der Antwort eines MCP-Werkzeugs (JSON-Liste von Objekten oder eine Aufzählung):
/// (Name, Beschreibung, Schlagworte).
List<(String, String, List<String>)> mcpItems(String text) {
  List? findList(Object? v, int depth) {
    if (depth > 4) return null;
    if (v is List && v.any((x) => x is Map)) return v;
    if (v is Map) {
      for (final k in ['items', 'cards', 'results', 'data', 'issues', 'tasks', 'projects', 'records', 'entries', 'list']) {
        final r = findList(v[k], depth + 1);
        if (r != null) return r;
      }
      for (final x in v.values) {
        final r = findList(x, depth + 1);
        if (r != null) return r;
      }
    }
    return null;
  }

  String pick(Map m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      if (v is Map && v['name'] is String) return '${v['name']}';
    }
    return '';
  }

  Object? json;
  try {
    json = jsonDecode(text.trim());
  } catch (_) {
    // MCP liefert oft Text mit eingebettetem JSON
    final i = text.indexOf(RegExp(r'[\[{]'));
    if (i >= 0) {
      try {
        json = jsonDecode(text.substring(i).trim());
      } catch (_) {}
    }
  }
  final out = <(String, String, List<String>)>[];
  final list = findList(json, 0);
  if (list != null) {
    for (final m in list.whereType<Map>()) {
      final name = pick(m, ['title', 'name', 'summary', 'subject', 'label', 'heading', 'key']);
      if (name.isEmpty) continue;
      var desc = pick(m, ['description', 'desc', 'body', 'text', 'content', 'notes', 'details']);
      desc = desc.replaceAll(RegExp(r'\s+'), ' ');
      if (desc.length > 220) desc = '${desc.substring(0, 217)}…';
      final tags = <String>[
        for (final k in ['column', 'status', 'state', 'list', 'board', 'project', 'category', 'type'])
          if (pick(m, [k]).isNotEmpty) pick(m, [k]),
        for (final k in ['labels', 'tags'])
          if (m[k] is List) for (final t in m[k] as List) t is Map ? '${t['name'] ?? ''}' : '$t',
      ].where((t) => t.isNotEmpty && t.length < 40).toList();
      out.add((name.length > 90 ? '${name.substring(0, 87)}…' : name, desc, tags));
      if (out.length >= 200) break;
    }
    return out;
  }
  for (final l in text.split('\n')) {
    final m = RegExp(r'^\s*(?:[-*•]|\d+[.)])\s+(.{3,120})$').firstMatch(l);
    if (m != null) out.add((m.group(1)!.trim(), '', const []));
  }
  return out;
}

/// MCP-Einträge ins Netz: jeder als Knoten (Art [type]), verbunden mit der Quelle (z. B. dem Board).
int addMcpItemsToGraph(KnowledgeGraph g, String sourceName, String text, {String type = 'idee', String source = ''}) {
  final items = mcpItems(text);
  if (items.isEmpty) return 0;
  final src = g.upsert(sourceName, type: 'produkt', source: source);
  var added = 0;
  for (final (name, desc, tags) in items) {
    final existed = g.byName(name) != null;
    final n = g.upsert(name, type: type, summary: desc, tags: tags, source: source);
    g.relate(n.id, src.id, 'teil_von');
    if (!existed) added++;
  }
  return added;
}

/// Trägt eine Repo-Beschreibung ins Netz ein: Projekt, Funktionen (aus der README), Technik und Themen.
/// Gibt die Zahl neuer Funktionen zurück.
int addRepoToGraph(KnowledgeGraph g, {required String name, required String url, String description = '', String language = '', List<String> topics = const [], String readme = ''}) {
  final p = g.upsert(name, type: 'projekt', summary: description, tags: topics, source: url);
  final added = addFeatures(g, p, featuresFromReadme(readme), source: url);
  if (language.isNotEmpty) {
    final t = g.upsert(language, type: 'technik', source: url);
    g.relate(p.id, t.id, 'nutzt');
  }
  return added;
}

/// GitHub-Konto, Organisation oder einzelnes Repo aus einer Eingabe wie „2442io“, „github.com/2442io“
/// oder „https://github.com/2442io/junels“. (owner, repo?) oder null.
(String, String?)? parseGithubTarget(String input) {
  var s = input.trim().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'^(www\.)?github\.com/?'), '');
  s = s.replaceAll(RegExp(r'\.git$'), '').replaceAll(RegExp(r'/+$'), '');
  final parts = s.split('/').where((x) => x.isNotEmpty).toList();
  final ok = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$');
  if (parts.isEmpty || !ok.hasMatch(parts[0])) return null;
  if (parts.length >= 2 && ok.hasMatch(parts[1])) return (parts[0], parts[1]);
  return (parts[0], null);
}

/// Liest öffentliche Repos eines Kontos (oder ein Repo) über die GitHub-API und trägt sie ein.
/// [get] holt Text (für Tests austauschbar). Ergebnis: (Projekte, neue Funktionen).
Future<(int, int)> importGithubIntoGraph(KnowledgeGraph g, String input, {Future<String> Function(Uri)? get, int maxRepos = 30}) async {
  final target = parseGithubTarget(input);
  if (target == null) throw ToolException('Das ist keine GitHub-Adresse oder kein Kontoname.');
  final fetch = get ?? httpGetText;
  final (owner, repo) = target;
  final List<dynamic> repos;
  if (repo != null) {
    repos = [jsonDecode(await fetch(Uri.parse('https://api.github.com/repos/$owner/$repo')))];
  } else {
    repos = jsonDecode(await fetch(Uri.parse('https://api.github.com/users/$owner/repos?per_page=100&sort=pushed'))) as List<dynamic>;
  }
  var projects = 0, features = 0;
  for (final r in repos.whereType<Map<String, dynamic>>().where((r) => r['fork'] != true && r['archived'] != true).take(maxRepos)) {
    final full = '${r['full_name'] ?? '$owner/${r['name']}'}';
    final branch = '${r['default_branch'] ?? 'main'}';
    var readme = '';
    try {
      readme = await fetch(Uri.parse('https://raw.githubusercontent.com/$full/$branch/README.md'));
    } catch (_) {}
    features += addRepoToGraph(g,
        name: '${r['name']}',
        url: '${r['html_url'] ?? 'https://github.com/$full'}',
        description: (r['description'] as String? ?? '').trim(),
        language: r['language'] as String? ?? '',
        topics: [for (final t in (r['topics'] as List<dynamic>? ?? const [])) '$t'],
        readme: readme);
    projects++;
  }
  return (projects, features);
}
