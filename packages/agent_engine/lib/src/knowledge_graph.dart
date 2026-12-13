// Wissensnetz: ein Graph aus Projekten, Produkten, Funktionen, Personen, Ideen … mit Beziehungen.
// Er wächst mit (Junels trägt ein, was er erfährt; du bestätigst oder löschst) und wird lokal gespeichert.
// Jeder Knoten bekommt einen Bedeutungs-Vektor (offline, ohne Modell: gehashte Wörter + Trigramme),
// daraus entstehen die 3D-Ansicht (ähnliches liegt beieinander) und die Einsichten:
// doppelt gebaut, Lücken in Produkten, Produkte, die zusammenpassen.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'agent/product_tools.dart' show foldText;

/// Arten von Knoten (Reihenfolge = Legende).
const graphTypes = <String, String>{
  'projekt': 'Projekt',
  'produkt': 'Produkt',
  'funktion': 'Funktion',
  'technik': 'Technik',
  'person': 'Person',
  'kunde': 'Kunde/Zielgruppe',
  'idee': 'Idee',
  'dokument': 'Dokument',
  'notiz': 'Notiz',
};

/// Arten von Beziehungen.
const graphRelations = <String, String>{
  'teil_von': 'gehört zu',
  'nutzt': 'nutzt',
  'ergänzt': 'ergänzt',
  'ähnlich': 'ähnlich wie',
  'konkurriert': 'konkurriert mit',
  'für': 'für',
  'von': 'von',
  'verwandt': 'verwandt',
};

class GraphNode {
  GraphNode({
    required this.id,
    required this.name,
    this.type = 'notiz',
    this.summary = '',
    List<String>? tags,
    List<String>? sources,
    DateTime? created,
    DateTime? updated,
    this.byAgent = false,
  })  : tags = tags ?? [],
        sources = sources ?? [],
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();

  final String id;
  String name;
  String type;
  String summary;
  List<String> tags;

  /// Herkunft: „Chat“, Dokumentname, Repo- oder Web-Adresse
  List<String> sources;
  final DateTime created;
  DateTime updated;

  /// von Junels selbst eingetragen (noch nicht von dir angefasst)
  bool byAgent;

  Map<String, Object> toJson() => {
        'id': id,
        'n': name,
        'y': type,
        if (summary.isNotEmpty) 's': summary,
        if (tags.isNotEmpty) 'g': tags,
        if (sources.isNotEmpty) 'q': sources,
        'c': created.toIso8601String(),
        'u': updated.toIso8601String(),
        if (byAgent) 'a': true,
      };

  factory GraphNode.fromJson(Map<String, dynamic> j) => GraphNode(
        id: j['id'] as String,
        name: j['n'] as String? ?? '',
        type: j['y'] as String? ?? 'notiz',
        summary: j['s'] as String? ?? '',
        tags: [for (final t in (j['g'] as List?) ?? const []) '$t'],
        sources: [for (final t in (j['q'] as List?) ?? const []) '$t'],
        created: DateTime.tryParse(j['c'] as String? ?? ''),
        updated: DateTime.tryParse(j['u'] as String? ?? ''),
        byAgent: j['a'] == true,
      );
}

class GraphEdge {
  GraphEdge(this.from, this.to, this.type, {this.note = '', DateTime? updated}) : updated = updated ?? DateTime.now();
  final String from, to, type;
  String note;
  DateTime updated;

  String get key => '$from|$type|$to';

  Map<String, Object> toJson() => {'f': from, 't': to, 'y': type, if (note.isNotEmpty) 'n': note, 'u': updated.toIso8601String()};
  factory GraphEdge.fromJson(Map<String, dynamic> j) =>
      GraphEdge(j['f'] as String, j['t'] as String, j['y'] as String? ?? 'verwandt', note: j['n'] as String? ?? '', updated: DateTime.tryParse(j['u'] as String? ?? ''));
}

/// Eine Einsicht: doppelt, Lücke oder Zusammenbringen – mit beteiligten Knoten.
class GraphInsight {
  GraphInsight(this.kind, this.title, this.detail, this.nodes, this.score);
  final String kind; // doppelt | luecke | synergie
  final String title, detail;
  final List<String> nodes;
  final double score;
}

// ─────────────────────────────────────────────── Bedeutungs-Vektor (offline)

const _stop = {
  'und', 'oder', 'der', 'die', 'das', 'den', 'dem', 'des', 'ein', 'eine', 'einen', 'einem', 'einer', 'mit', 'für', 'fuer', 'von', 'vom',
  'zum', 'zur', 'auf', 'aus', 'bei', 'ist', 'sind', 'wird', 'werden', 'als', 'auch', 'nicht', 'noch', 'nur', 'sich', 'wie', 'was', 'per',
  'the', 'and', 'for', 'with', 'from', 'that', 'this', 'into', 'are', 'can', 'its', 'via', 'über', 'ueber', 'unter', 'mehr', 'alle',
  'in', 'im', 'an', 'am', 'zu', 'es', 'ob', 'so', 'da', 'du', 'er', 'wo', 'we', 'of', 'to', 'is', 'on', 'at', 'by', 'or', 'it', 'be', 'as',
};

/// Grobe Stammform: häufige deutsche/englische Endungen ab.
String _stem(String w) {
  for (final e in ['ungen', 'ung', 'heiten', 'heit', 'keiten', 'keit', 'ieren', 'ing', 'ern', 'en', 'er', 'es', 'e', 's']) {
    if (w.length > e.length + 3 && w.endsWith(e)) return w.substring(0, w.length - e.length);
  }
  return w;
}

List<String> graphTokens(String text) => [
      for (final w in foldText(text).split(' '))
        if (w.length >= 2 && !_stop.contains(w)) _stem(w), // auch KI, AI, UI
    ];

const vectorDims = 384;

int _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// Vektor aus Wörtern (Gewicht 1) und Buchstaben-Trigrammen (fängt Zusammensetzungen: „Health-Monitoring“ ≈ „Monitoring“).
List<double> graphVector(String text, {Map<String, double>? idf}) {
  final v = List<double>.filled(vectorDims, 0);
  for (final t in graphTokens(text)) {
    final w = idf?[t] ?? 1.0;
    final h = _hash(t);
    v[h % vectorDims] += (h & 0x10000) == 0 ? w : -w;
    final padded = '#$t#';
    for (var i = 0; i + 3 <= padded.length; i++) {
      final g = _hash('3:${padded.substring(i, i + 3)}');
      v[g % vectorDims] += ((g & 0x10000) == 0 ? 0.35 : -0.35) * w;
    }
  }
  final n = math.sqrt(v.fold<double>(0, (a, x) => a + x * x));
  if (n > 0) {
    for (var i = 0; i < v.length; i++) {
      v[i] /= n;
    }
  }
  return v;
}

double cosine(List<double> a, List<double> b) {
  var s = 0.0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

// ─────────────────────────────────────────────── Graph

class KnowledgeGraph {
  KnowledgeGraph([this.file]);
  final File? file;
  final Map<String, GraphNode> nodes = {};
  final Map<String, GraphEdge> edges = {};

  /// zählt jede Änderung (Ansicht neu berechnen)
  int version = 0;
  Map<String, List<double>>? _vecCache;

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      for (final n in (j['nodes'] as List?) ?? const []) {
        final g = GraphNode.fromJson((n as Map).cast());
        nodes[g.id] = g;
      }
      for (final e in (j['edges'] as List?) ?? const []) {
        final g = GraphEdge.fromJson((e as Map).cast());
        if (nodes.containsKey(g.from) && nodes.containsKey(g.to)) edges[g.key] = g;
      }
    } catch (_) {}
    _changed();
  }

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'nodes': [for (final n in nodes.values) n.toJson()],
      'edges': [for (final e in edges.values) e.toJson()],
    }));
    await tmp.rename(f.path);
  }

  void _changed() {
    version++;
    _vecCache = null;
  }

  static String _id(String name) {
    final f = foldText(name).replaceAll(' ', '-');
    return f.isEmpty ? 'k${DateTime.now().microsecondsSinceEpoch}' : (f.length > 60 ? f.substring(0, 60) : f);
  }

  /// Knoten nach Name finden (Groß/klein, Umlaute, Bindestriche egal).
  GraphNode? byName(String name) {
    final f = foldText(name);
    if (f.isEmpty) return null;
    return nodes[_id(name)] ?? nodes.values.where((n) => foldText(n.name) == f).firstOrNull;
  }

  /// Anlegen oder ergänzen (gleicher Name = derselbe Knoten). Gibt den Knoten zurück.
  GraphNode upsert(String name, {String? type, String? summary, List<String> tags = const [], String? source, bool byAgent = false}) {
    final clean = name.trim();
    var n = byName(clean);
    if (n == null) {
      var id = _id(clean);
      while (nodes.containsKey(id)) {
        id = '$id-2';
      }
      n = GraphNode(id: id, name: clean, type: graphTypes.containsKey(type) ? type! : 'notiz', byAgent: byAgent);
      nodes[id] = n;
    } else if (type != null && graphTypes.containsKey(type) && (n.type == 'notiz' || !byAgent)) {
      n.type = type;
    }
    if (summary != null && summary.trim().isNotEmpty) {
      final s = summary.trim();
      // Ergänzen statt überschreiben, wenn Junels nachträgt
      n.summary = n.summary.isEmpty || !byAgent ? s : (n.summary.contains(s) ? n.summary : '${n.summary} $s');
      if (n.summary.length > 1200) n.summary = n.summary.substring(0, 1200);
    }
    for (final t in tags) {
      final tt = t.trim();
      if (tt.isNotEmpty && !n.tags.any((x) => foldText(x) == foldText(tt))) n.tags.add(tt);
    }
    if (source != null && source.trim().isNotEmpty && !n.sources.contains(source.trim())) n.sources.add(source.trim());
    if (!byAgent) n.byAgent = false;
    n.updated = DateTime.now();
    _changed();
    return n;
  }

  GraphEdge? relate(String fromId, String toId, String type, {String note = ''}) {
    if (fromId == toId || !nodes.containsKey(fromId) || !nodes.containsKey(toId)) return null;
    final t = graphRelations.containsKey(type) ? type : 'verwandt';
    final e = GraphEdge(fromId, toId, t, note: note);
    edges[e.key] = e;
    _changed();
    return e;
  }

  /// Vom anderen Gerät übernommen (neuer gewinnt).
  void putNode(GraphNode n) {
    final cur = nodes[n.id];
    if (cur != null && !n.updated.isAfter(cur.updated)) return;
    nodes[n.id] = n;
    // Verbindungen, die vor ihren Knoten ankamen
    for (final p in _pending.values.where((e) => nodes.containsKey(e.from) && nodes.containsKey(e.to)).toList()) {
      _pending.remove(p.key);
      edges[p.key] = p;
    }
    _changed();
  }

  final Map<String, GraphEdge> _pending = {};

  void putEdge(GraphEdge e) {
    if (!nodes.containsKey(e.from) || !nodes.containsKey(e.to)) {
      _pending[e.key] = e;
      return;
    }
    edges[e.key] = e;
    _changed();
  }

  void remove(String id) {
    nodes.remove(id);
    edges.removeWhere((_, e) => e.from == id || e.to == id);
    _changed();
  }

  void removeEdge(String key) {
    edges.remove(key);
    _changed();
  }

  /// Nachbarn mit Beziehung (in beide Richtungen).
  List<(GraphEdge, GraphNode)> neighbors(String id) => [
        for (final e in edges.values)
          if (e.from == id && nodes[e.to] != null)
            (e, nodes[e.to]!)
          else if (e.to == id && nodes[e.from] != null)
            (e, nodes[e.from]!),
      ];

  /// Zu welchem Produkt/Projekt gehört ein Knoten (über „gehört zu“, bis zu zwei Stufen)?
  List<GraphNode> ownersOf(String id) {
    final out = <GraphNode>[];
    void up(String x, int depth) {
      for (final e in edges.values) {
        if (e.from == x && e.type == 'teil_von') {
          final o = nodes[e.to];
          if (o == null || out.contains(o)) continue;
          if (o.type == 'produkt' || o.type == 'projekt') out.add(o);
          if (depth < 2) up(o.id, depth + 1);
        }
      }
    }

    up(id, 0);
    return out;
  }

  String textOf(GraphNode n) => '${n.name} ${n.name} ${n.summary} ${n.tags.join(' ')}';

  /// Vektoren aller Knoten (gewichtet: seltene Wörter zählen mehr).
  Map<String, List<double>> vectors() {
    final c = _vecCache;
    if (c != null) return c;
    final df = <String, int>{};
    for (final n in nodes.values) {
      for (final t in graphTokens(textOf(n)).toSet()) {
        df[t] = (df[t] ?? 0) + 1;
      }
    }
    final total = math.max(1, nodes.length);
    final idf = {for (final e in df.entries) e.key: 1 + math.log((total + 1) / (e.value + 0.5))};
    return _vecCache = {for (final n in nodes.values) n.id: graphVector(textOf(n), idf: idf)};
  }

  /// Ähnliche Knoten zu einem Text oder Knoten.
  List<(GraphNode, double)> similar(String query, {int limit = 8, String? exceptId, double min = 0.12}) {
    final vs = vectors();
    final q = nodes[query] != null ? vs[query]! : graphVector(query);
    final hits = <(GraphNode, double)>[
      for (final n in nodes.values)
        if (n.id != exceptId && n.id != query) (n, cosine(q, vs[n.id]!)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return hits.where((h) => h.$2 >= min).take(limit).toList();
  }

  /// Suche nach Name/Inhalt: erst Treffer im Text, dann Bedeutung.
  List<GraphNode> search(String query, {int limit = 12}) {
    final f = foldText(query);
    if (f.isEmpty) return [];
    final direct = [for (final n in nodes.values) if (foldText(textOf(n)).contains(f)) n];
    final rest = [for (final h in similar(query, limit: limit)) if (!direct.contains(h.$1)) h.$1];
    return [...direct, ...rest].take(limit).toList();
  }

  // ───────────────────────────── 3D-Lage: Ähnliches liegt beieinander, Verbundenes zieht sich an

  Map<String, (double, double, double)> layout3d({int seed = 7}) {
    final ids = nodes.keys.toList()..sort();
    if (ids.isEmpty) return {};
    final vs = vectors();
    final rnd = math.Random(seed);
    // Hauptachsen der Vektoren (Potenz-Iteration, 3 Komponenten)
    final mean = List<double>.filled(vectorDims, 0);
    for (final id in ids) {
      final v = vs[id]!;
      for (var i = 0; i < vectorDims; i++) {
        mean[i] += v[i] / ids.length;
      }
    }
    final centered = [
      for (final id in ids) [for (var i = 0; i < vectorDims; i++) vs[id]![i] - mean[i]],
    ];
    final comps = <List<double>>[];
    for (var c = 0; c < 3; c++) {
      var w = List<double>.generate(vectorDims, (_) => rnd.nextDouble() - 0.5);
      for (var it = 0; it < 30; it++) {
        final next = List<double>.filled(vectorDims, 0);
        for (final x in centered) {
          final d = cosine(x, w);
          for (var i = 0; i < vectorDims; i++) {
            next[i] += d * x[i];
          }
        }
        for (final p in comps) {
          final d = cosine(next, p);
          for (var i = 0; i < vectorDims; i++) {
            next[i] -= d * p[i];
          }
        }
        final n = math.sqrt(next.fold<double>(0, (a, x) => a + x * x));
        if (n < 1e-9) break;
        w = [for (final x in next) x / n];
      }
      comps.add(w);
    }
    final pos = <String, List<double>>{};
    for (var k = 0; k < ids.length; k++) {
      pos[ids[k]] = [
        for (var c = 0; c < 3; c++) cosine(centered[k], comps[c]) + (rnd.nextDouble() - 0.5) * 0.04,
      ];
    }
    // Verbundenes zieht sich an, alles stößt sich leicht ab (wenige Schritte)
    for (var step = 0; step < 40; step++) {
      final move = {for (final id in ids) id: [0.0, 0.0, 0.0]};
      for (final e in edges.values) {
        final a = pos[e.from], b = pos[e.to];
        if (a == null || b == null) continue;
        for (var i = 0; i < 3; i++) {
          final d = (b[i] - a[i]) * 0.04;
          move[e.from]![i] += d;
          move[e.to]![i] -= d;
        }
      }
      if (ids.length <= 400) {
        for (var x = 0; x < ids.length; x++) {
          for (var y = x + 1; y < ids.length; y++) {
            final a = pos[ids[x]]!, b = pos[ids[y]]!;
            final dx = a[0] - b[0], dy = a[1] - b[1], dz = a[2] - b[2];
            final d2 = dx * dx + dy * dy + dz * dz + 1e-4;
            if (d2 > 0.02) continue;
            final f = 0.0008 / d2;
            move[ids[x]]![0] += dx * f;
            move[ids[x]]![1] += dy * f;
            move[ids[x]]![2] += dz * f;
            move[ids[y]]![0] -= dx * f;
            move[ids[y]]![1] -= dy * f;
            move[ids[y]]![2] -= dz * f;
          }
        }
      }
      for (final id in ids) {
        for (var i = 0; i < 3; i++) {
          pos[id]![i] += move[id]![i].clamp(-0.05, 0.05);
        }
      }
    }
    // auf -1…1 bringen
    var maxAbs = 1e-6;
    for (final p in pos.values) {
      for (final x in p) {
        maxAbs = math.max(maxAbs, x.abs());
      }
    }
    return {for (final e in pos.entries) e.key: (e.value[0] / maxAbs, e.value[1] / maxAbs, e.value[2] / maxAbs)};
  }

  // ───────────────────────────── Einsichten

  List<GraphNode> get products => [for (final n in nodes.values) if (n.type == 'produkt' || n.type == 'projekt') n];

  /// Fähigkeiten eines Produkts: Funktionen/Technik, die „gehört zu“ / „nutzt“ verbunden sind.
  List<GraphNode> capabilitiesOf(String productId) => [
        for (final e in edges.values)
          if (e.to == productId && (e.type == 'teil_von') && nodes[e.from] != null && const {'funktion', 'technik'}.contains(nodes[e.from]!.type))
            nodes[e.from]!
          else if (e.from == productId && e.type == 'nutzt' && nodes[e.to] != null && const {'funktion', 'technik'}.contains(nodes[e.to]!.type))
            nodes[e.to]!,
      ];

  bool _same(GraphNode a, GraphNode b, Map<String, List<double>> vs, {double min = 0.55}) =>
      foldText(a.name) == foldText(b.name) || cosine(vs[a.id]!, vs[b.id]!) >= min;

  List<GraphInsight> insights() => [...duplicates(), ...gaps(), ...synergies()];

  /// Doppelt gebaut: (fast) gleiche Funktion in zwei verschiedenen Produkten.
  List<GraphInsight> duplicates() {
    final vs = vectors();
    final out = <GraphInsight>[];
    final prods = products;
    final caps = {for (final p in prods) p.id: capabilitiesOf(p.id)};
    final seen = <String>{};
    for (var i = 0; i < prods.length; i++) {
      for (var j = i + 1; j < prods.length; j++) {
        final a = prods[i], b = prods[j];
        for (final ca in caps[a.id]!) {
          for (final cb in caps[b.id]!) {
            if (ca.id == cb.id) {
              // dieselbe Funktion hängt an beiden – gemeinsam genutzt ist gut, nur melden, wenn beide sie selbst bauen
              continue;
            }
            if (!_same(ca, cb, vs)) continue;
            final key = ([ca.id, cb.id]..sort()).join('|');
            if (!seen.add(key)) continue;
            final s = cosine(vs[ca.id]!, vs[cb.id]!);
            out.add(GraphInsight('doppelt', '${ca.name} ≈ ${cb.name}',
                '„${ca.name}“ in ${a.name} und „${cb.name}“ in ${b.name} sehen gleich aus – einmal bauen, beide nutzen?', [ca.id, cb.id, a.id, b.id], s));
          }
        }
      }
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return out.take(20).toList();
  }

  /// Lücken: Fähigkeiten, die mindestens zwei andere Produkte haben, eines aber nicht.
  List<GraphInsight> gaps() {
    final vs = vectors();
    final prods = products;
    if (prods.length < 3) return [];
    final caps = {for (final p in prods) p.id: capabilitiesOf(p.id)};
    // Fähigkeiten zu Gruppen zusammenfassen (gleich/ähnlich)
    final groups = <List<GraphNode>>[];
    for (final c in {for (final l in caps.values) ...l}) {
      final g = groups.where((g) => g.any((x) => _same(x, c, vs, min: 0.6))).firstOrNull;
      if (g == null) {
        groups.add([c]);
      } else {
        g.add(c);
      }
    }
    final out = <GraphInsight>[];
    for (final g in groups) {
      final have = [for (final p in prods) if (caps[p.id]!.any(g.contains)) p];
      if (have.length < 2) continue;
      for (final p in prods) {
        if (have.contains(p) || caps[p.id]!.isEmpty) continue;
        out.add(GraphInsight('luecke', '${p.name}: ${g.first.name} fehlt',
            '${have.map((h) => h.name).join(', ')} ${have.length == 1 ? 'hat' : 'haben'} „${g.first.name}“ – ${p.name} nicht.', [p.id, g.first.id, ...have.map((h) => h.id)],
            have.length.toDouble()));
      }
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return out.take(20).toList();
  }

  /// Zusammenbringen: Produkte mit gemeinsamer Zielgruppe/gemeinsamen Themen, die sich bei den Fähigkeiten ergänzen.
  List<GraphInsight> synergies() {
    final vs = vectors();
    final prods = products;
    final caps = {for (final p in prods) p.id: capabilitiesOf(p.id)};
    Set<String> audience(GraphNode p) => {
          ...p.tags.map(foldText),
          for (final e in edges.values)
            if (e.from == p.id && e.type == 'für' && nodes[e.to] != null) foldText(nodes[e.to]!.name),
        };
    final out = <GraphInsight>[];
    for (var i = 0; i < prods.length; i++) {
      for (var j = i + 1; j < prods.length; j++) {
        final a = prods[i], b = prods[j];
        final shared = audience(a).intersection(audience(b));
        final topic = cosine(vs[a.id]!, vs[b.id]!);
        final ca = caps[a.id]!, cb = caps[b.id]!;
        final overlap = ca.where((x) => cb.any((y) => _same(x, y, vs))).length;
        final onlyA = ca.where((x) => !cb.any((y) => _same(x, y, vs))).toList();
        final onlyB = cb.where((y) => !ca.any((x) => _same(x, y, vs))).toList();
        final explicit = edges.values.any((e) => e.type == 'ergänzt' && ((e.from == a.id && e.to == b.id) || (e.from == b.id && e.to == a.id)));
        final score = shared.length * 1.0 + topic * 2 + (onlyA.isNotEmpty && onlyB.isNotEmpty ? 1 : 0) - overlap * 0.3 + (explicit ? 2 : 0);
        if (score < 1.4) continue;
        final why = [
          if (shared.isNotEmpty) 'gleiche Zielgruppe/Themen: ${shared.take(3).join(', ')}',
          if (onlyA.isNotEmpty) '${a.name} bringt ${onlyA.take(2).map((x) => x.name).join(', ')}',
          if (onlyB.isNotEmpty) '${b.name} bringt ${onlyB.take(2).map((x) => x.name).join(', ')}',
          if (explicit) 'als „ergänzt“ verbunden',
        ];
        out.add(GraphInsight('synergie', '${a.name} + ${b.name}', why.isEmpty ? 'Thematisch nah beieinander.' : '${why.join(' · ')}.', [a.id, b.id], score));
      }
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return out.take(10).toList();
  }
}
