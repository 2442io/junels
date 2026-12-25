// Wissensnetz: ein Graph aus Projekten, Produkten, Funktionen, Personen, Ideen … mit Beziehungen.
// Er wächst mit (Belvin trägt ein, was er erfährt; du bestätigst oder löschst) und wird lokal gespeichert.
// Jeder Knoten bekommt einen Bedeutungs-Vektor (offline, ohne Modell: gehashte Wörter + Trigramme),
// daraus entstehen die 3D-Ansicht (ähnliches liegt beieinander) und die Einsichten:
// doppelt gebaut, Lücken in Produkten, Produkte, die zusammenpassen.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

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

  /// von Belvin selbst eingetragen (noch nicht von dir angefasst)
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

/// Vorberechnete Merkmale eines Worts: sein Platz im Vektor und die seiner Buchstaben-Trigramme.
/// (Wörter wiederholen sich ständig – so wird jedes nur einmal zerlegt.)
class _TokFeat {
  _TokFeat(this.slot, this.sign, this.tri);
  final int slot;
  final double sign;
  final Int32List tri; // slot * 2 + Vorzeichen-Bit
}

final _tokFeat = <String, _TokFeat>{};

_TokFeat _feat(String t) {
  final c = _tokFeat[t];
  if (c != null) return c;
  if (_tokFeat.length > 200000) _tokFeat.clear();
  final h = _hash(t);
  final padded = '#$t#';
  final tri = Int32List(math.max(0, padded.length - 2));
  for (var i = 0; i + 3 <= padded.length; i++) {
    final g = _hash('3:${padded.substring(i, i + 3)}');
    tri[i] = (g % vectorDims) * 2 + ((g & 0x10000) == 0 ? 0 : 1);
  }
  return _tokFeat[t] = _TokFeat(h % vectorDims, (h & 0x10000) == 0 ? 1.0 : -1.0, tri);
}

List<double> _vectorOf(Iterable<String> toks, Map<String, double>? idf) {
  final v = Float64List(vectorDims);
  for (final t in toks) {
    final w = idf?[t] ?? 1.0;
    final f = _feat(t);
    v[f.slot] += f.sign * w;
    final tw = 0.35 * w;
    for (final code in f.tri) {
      v[code >> 1] += (code & 1) == 0 ? tw : -tw;
    }
  }
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  if (n > 0) {
    for (var i = 0; i < v.length; i++) {
      v[i] /= n;
    }
  }
  return v;
}

/// Vektor aus Wörtern (Gewicht 1) und Buchstaben-Trigrammen (fängt Zusammensetzungen: „Health-Monitoring“ ≈ „Monitoring“).
List<double> graphVector(String text, {Map<String, double>? idf}) => _vectorOf(graphTokens(text), idf);

double cosine(List<double> a, List<double> b) {
  var s = 0.0;
  final n = math.min(a.length, b.length);
  for (var i = 0; i < n; i++) {
    s += a[i] * b[i];
  }
  return s;
}

/// Schlüssel eines Namens: Stammformen ohne Füllwörter – „Exporte“ = „Export“, „Login-Funktion“ = „Login Funktion“.
String graphNameKey(String name) {
  final t = graphTokens(name);
  return t.isEmpty ? foldText(name) : t.join(' ');
}

Set<int> _trigrams(String s) {
  final p = '  ${foldText(s)} ';
  return {for (var i = 0; i + 3 <= p.length; i++) _hash(p.substring(i, i + 3))};
}

/// Eine Dublette: zwei Knoten, die dasselbe meinen. [keep] bleibt, [drop] geht beim Zusammenführen darin auf.
class GraphDuplicate {
  GraphDuplicate(this.keep, this.drop, this.score, this.why);
  final String keep, drop;
  final double score;
  final String why;
}

// ─────────────────────────────────────────────── Graph

class KnowledgeGraph {
  KnowledgeGraph([this.file]);
  final File? file;
  final Map<String, GraphNode> nodes = {};
  final Map<String, GraphEdge> edges = {};

  /// Zusammengeführte Namen → Knoten (damit ein neues Einlesen die Dublette nicht wieder anlegt)
  final Map<String, String> aliases = {};

  /// Zusammengeführte Knoten-IDs → bleibender Knoten (für Verbindungen vom anderen Gerät)
  final Map<String, String> merged = {};

  /// zählt jede Änderung (Ansicht neu berechnen)
  int version = 0;
  Map<String, List<double>>? _vecCache;
  final Map<String, (String, List<String>, String)> _textCache = {}; // id → (Text, Wörter, gefalteter Text)
  Map<String, String>? _idx; // Namensschlüssel → id
  int _idxCount = -1;
  Map<String, List<GraphEdge>>? _adj;

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      loadJson(j);
    } catch (_) {}
    _changed();
  }

  /// Aus gespeicherten Daten aufbauen (auch für die Berechnung im Hintergrund).
  void loadJson(Map<String, dynamic> j) {
    for (final n in (j['nodes'] as List?) ?? const []) {
      final g = GraphNode.fromJson((n as Map).cast());
      nodes[g.id] = g;
    }
    for (final e in (j['edges'] as List?) ?? const []) {
      final g = GraphEdge.fromJson((e as Map).cast());
      if (nodes.containsKey(g.from) && nodes.containsKey(g.to)) edges[g.key] = g;
    }
    for (final e in ((j['aliases'] as Map?) ?? const {}).entries) {
      aliases['${e.key}'] = '${e.value}';
    }
    for (final e in ((j['merged'] as Map?) ?? const {}).entries) {
      merged['${e.key}'] = '${e.value}';
    }
    _idx = null;
    _adj = null;
  }

  Map<String, Object> toJson() => {
        'nodes': [for (final n in nodes.values) n.toJson()],
        'edges': [for (final e in edges.values) e.toJson()],
        if (aliases.isNotEmpty) 'aliases': aliases,
        if (merged.isNotEmpty) 'merged': merged,
      };

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(toJson()));
    await tmp.rename(f.path);
  }

  void _changed() {
    version++;
    _vecCache = null;
  }

  /// Nach einer Änderung von außen (z. B. Knoten umbenannt): alle Verzeichnisse neu.
  void markChanged() {
    _idx = null;
    _adj = null;
    _changed();
  }

  static String _id(String name) {
    final f = foldText(name).replaceAll(' ', '-');
    return f.isEmpty ? 'k${DateTime.now().microsecondsSinceEpoch}' : (f.length > 60 ? f.substring(0, 60) : f);
  }

  Map<String, String> _index() {
    final c = _idx;
    if (c != null && _idxCount == nodes.length) return c;
    final m = <String, String>{};
    for (final n in nodes.values) {
      m.putIfAbsent(graphNameKey(n.name), () => n.id);
    }
    _idxCount = nodes.length;
    return _idx = m;
  }

  /// Knoten nach Name finden (Groß/klein, Umlaute, Bindestriche, Mehrzahl egal) – über ein Verzeichnis, nicht durch Absuchen.
  GraphNode? byName(String name) {
    if (foldText(name).isEmpty) return null;
    final direct = nodes[_id(name)];
    if (direct != null) return direct;
    final k = graphNameKey(name);
    var id = _index()[k];
    if (id != null) {
      final n = nodes[id];
      if (n != null && graphNameKey(n.name) == k) return n;
      _idx = null; // umbenannt: Verzeichnis neu
      id = _index()[k];
      if (id != null && nodes[id] != null) return nodes[id];
    }
    final a = aliases[k];
    return a == null ? null : nodes[a];
  }

  /// Knoten zu einem fertigen Namensschlüssel (siehe [graphNameKey]).
  GraphNode? byKey(String key) {
    final id = _index()[key] ?? aliases[key];
    final n = id == null ? null : nodes[id];
    if (n != null) return n;
    return null;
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
      final idx = _idx;
      if (idx != null && _idxCount == nodes.length - 1) {
        idx.putIfAbsent(graphNameKey(clean), () => id);
        _idxCount = nodes.length;
      }
    } else if (type != null && graphTypes.containsKey(type) && (n.type == 'notiz' || !byAgent)) {
      n.type = type;
    }
    if (summary != null && summary.trim().isNotEmpty) {
      final s = summary.trim();
      // Ergänzen statt überschreiben, wenn Belvin nachträgt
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

  void _addAdj(GraphEdge e) {
    final a = _adj;
    if (a == null) return;
    (a[e.from] ??= []).add(e);
    (a[e.to] ??= []).add(e);
  }

  GraphEdge? relate(String fromId, String toId, String type, {String note = ''}) {
    if (fromId == toId || !nodes.containsKey(fromId) || !nodes.containsKey(toId)) return null;
    final t = graphRelations.containsKey(type) ? type : 'verwandt';
    final e = GraphEdge(fromId, toId, t, note: note);
    final had = edges[e.key];
    edges[e.key] = e;
    if (had == null) {
      _addAdj(e);
    } else {
      _adj = null;
    }
    _changed();
    return e;
  }

  /// Vom anderen Gerät übernommen (neuer gewinnt).
  void putNode(GraphNode n) {
    if (merged.containsKey(n.id)) return; // hier schon in einem anderen Knoten aufgegangen
    final a = aliases[graphNameKey(n.name)];
    if (a != null && a != n.id && nodes.containsKey(a) && !nodes.containsKey(n.id)) return;
    final cur = nodes[n.id];
    if (cur != null && !n.updated.isAfter(cur.updated)) return;
    nodes[n.id] = n;
    _idx = null;
    // Verbindungen, die vor ihren Knoten ankamen
    for (final p in _pending.values.where((e) => nodes.containsKey(e.from) && nodes.containsKey(e.to)).toList()) {
      _pending.remove(p.key);
      edges[p.key] = p;
    }
    _adj = null;
    _changed();
  }

  final Map<String, GraphEdge> _pending = {};

  void putEdge(GraphEdge e) {
    final from = merged[e.from] ?? e.from, to = merged[e.to] ?? e.to;
    if (from != e.from || to != e.to) {
      if (from == to) return;
      e = GraphEdge(from, to, e.type, note: e.note, updated: e.updated);
    }
    if (!nodes.containsKey(e.from) || !nodes.containsKey(e.to)) {
      _pending[e.key] = e;
      return;
    }
    final had = edges[e.key];
    edges[e.key] = e;
    if (had == null) {
      _addAdj(e);
    } else {
      _adj = null;
    }
    _changed();
  }

  void remove(String id) {
    nodes.remove(id);
    edges.removeWhere((_, e) => e.from == id || e.to == id);
    aliases.removeWhere((_, v) => v == id);
    _textCache.remove(id);
    _idx = null;
    _adj = null;
    _changed();
  }

  void removeEdge(String key) {
    edges.remove(key);
    _adj = null;
    _changed();
  }

  /// Verbindungen eines Knotens (aus einem Verzeichnis – schnell auch bei vielen Tausend).
  List<GraphEdge> edgesOf(String id) {
    var a = _adj;
    if (a == null) {
      a = <String, List<GraphEdge>>{};
      for (final e in edges.values) {
        (a[e.from] ??= []).add(e);
        (a[e.to] ??= []).add(e);
      }
      _adj = a;
    }
    return a[id] ?? const [];
  }

  /// Nachbarn mit Beziehung (in beide Richtungen).
  List<(GraphEdge, GraphNode)> neighbors(String id) => [
        for (final e in edgesOf(id))
          if (e.from == id && nodes[e.to] != null)
            (e, nodes[e.to]!)
          else if (e.to == id && nodes[e.from] != null)
            (e, nodes[e.from]!),
      ];

  /// Zu welchem Produkt/Projekt gehört ein Knoten (über „gehört zu“, bis zu zwei Stufen)?
  List<GraphNode> ownersOf(String id) {
    final out = <GraphNode>[];
    void up(String x, int depth) {
      for (final e in edgesOf(x)) {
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

  (String, List<String>, String) _textInfo(GraphNode n) {
    final t = textOf(n);
    final c = _textCache[n.id];
    if (c != null && c.$1 == t) return c;
    return _textCache[n.id] = (t, graphTokens(t), foldText(t));
  }

  /// Vektoren aller Knoten (gewichtet: seltene Wörter zählen mehr).
  Map<String, List<double>> vectors() {
    final c = _vecCache;
    if (c != null) return c;
    final df = <String, int>{};
    final toks = <String, List<String>>{};
    for (final n in nodes.values) {
      final t = _textInfo(n).$2;
      toks[n.id] = t;
      for (final w in t.toSet()) {
        df[w] = (df[w] ?? 0) + 1;
      }
    }
    if (_textCache.length > nodes.length * 2) _textCache.removeWhere((k, _) => !nodes.containsKey(k));
    final total = math.max(1, nodes.length);
    final idf = {for (final e in df.entries) e.key: 1 + math.log((total + 1) / (e.value + 0.5))};
    return _vecCache = {for (final n in nodes.values) n.id: _vectorOf(toks[n.id]!, idf)};
  }

  /// Ähnliche Knoten zu einem Text oder Knoten.
  List<(GraphNode, double)> similar(String query, {int limit = 8, String? exceptId, double min = 0.12, Set<String>? types}) {
    final vs = vectors();
    final q = nodes[query] != null ? vs[query]! : graphVector(query);
    final hits = <(GraphNode, double)>[];
    for (final n in nodes.values) {
      if (n.id == exceptId || n.id == query || (types != null && !types.contains(n.type))) continue;
      final s = cosine(q, vs[n.id]!);
      if (s >= min) hits.add((n, s));
    }
    hits.sort((a, b) => b.$2.compareTo(a.$2));
    return hits.take(limit).toList();
  }

  /// Suche nach Name/Inhalt: erst Treffer im Text, dann Bedeutung.
  List<GraphNode> search(String query, {int limit = 12}) {
    final f = foldText(query);
    if (f.isEmpty) return [];
    final direct = <GraphNode>[];
    for (final n in nodes.values) {
      if (_textInfo(n).$3.contains(f)) direct.add(n);
    }
    // Namenstreffer vor Inhaltstreffern
    direct.sort((a, b) => (foldText(a.name).contains(f) ? 0 : 1).compareTo(foldText(b.name).contains(f) ? 0 : 1));
    if (direct.length >= limit) return direct.take(limit).toList();
    final seen = direct.toSet();
    final rest = [for (final h in similar(query, limit: limit)) if (!seen.contains(h.$1)) h.$1];
    return [...direct, ...rest].take(limit).toList();
  }

  // ───────────────────────────── Dubletten

  /// Knoten, die dasselbe meinen: gleicher oder fast gleicher Name, gleiche Wörter in anderer Reihenfolge –
  /// bei verträglicher Art. Dieselbe Funktion in zwei verschiedenen Projekten ist keine Dublette, sondern „doppelt gebaut“.
  List<GraphDuplicate> duplicateNodes({int limit = 80, double min = 0.8}) {
    if (nodes.length < 2) return [];
    final vs = vectors();
    final keys = <String, String>{}, tokSets = <String, Set<String>>{}, tris = <String, Set<int>>{};
    final buckets = <String, List<String>>{};
    for (final n in nodes.values) {
      final k = graphNameKey(n.name);
      keys[n.id] = k;
      final ts = {for (final t in k.split(' ')) if (t.length >= 2) t};
      tokSets[n.id] = ts;
      for (final t in ts) {
        if (t.length >= 3 || ts.length == 1) (buckets[t] ??= []).add(n.id);
      }
    }
    bool compatible(GraphNode a, GraphNode b) {
      if (a.type == b.type || a.type == 'notiz' || b.type == 'notiz') return true;
      const big = {'projekt', 'produkt'};
      return big.contains(a.type) && big.contains(b.type);
    }

    double weight(GraphNode n) => (n.byAgent ? 0 : 4) + edgesOf(n.id).length + math.min(3, n.summary.length / 200) + (n.type == 'notiz' ? 0 : 1);

    final seen = <String>{};
    final out = <GraphDuplicate>[];
    for (final b in buckets.values) {
      if (b.length < 2 || b.length > 300) continue;
      for (var i = 0; i < b.length; i++) {
        for (var j = i + 1; j < b.length; j++) {
          final x = b[i], y = b[j];
          final pk = x.compareTo(y) < 0 ? '$x|$y' : '$y|$x';
          if (!seen.add(pk)) continue;
          final a = nodes[x]!, c = nodes[y]!;
          if (!compatible(a, c)) continue;
          // Funktion/Technik in verschiedenen Projekten → das zeigt „doppelt gebaut“
          if (const {'funktion', 'technik', 'dokument'}.contains(a.type)) {
            final oa = ownersOf(x).map((o) => o.id).toSet(), oc = ownersOf(y).map((o) => o.id).toSet();
            if (oa.isNotEmpty && oc.isNotEmpty && oa.intersection(oc).isEmpty) continue;
          }
          final ta = tokSets[x]!, tc = tokSets[y]!;
          final jac = ta.isEmpty || tc.isEmpty ? 0.0 : ta.intersection(tc).length / ta.union(tc).length;
          String why;
          double name;
          if (keys[x] == keys[y]) {
            name = 1;
            why = 'gleicher Name';
          } else {
            final tx = tris[x] ??= _trigrams(a.name), ty = tris[y] ??= _trigrams(c.name);
            final dice = 2 * tx.intersection(ty).length / math.max(1, tx.length + ty.length);
            name = math.max(dice, jac);
            why = jac >= dice ? 'gleiche Wörter' : 'fast gleicher Name';
          }
          if (name < 0.5) continue;
          final cos = cosine(vs[x]!, vs[y]!);
          final score = name >= 0.9 ? name : 0.65 * name + 0.35 * cos;
          if (score < min) continue;
          if (cos > 0.8 && name < 1) why = '$why, ähnlicher Inhalt';
          final keepA = weight(a) >= weight(c);
          out.add(GraphDuplicate(keepA ? x : y, keepA ? y : x, score, why));
        }
      }
    }
    out.sort((p, q) => q.score.compareTo(p.score));
    return out.take(limit).toList();
  }

  /// [dropId] in [keepId] aufgehen lassen: Verbindungen, Schlagwörter, Quellen und Beschreibung wandern mit.
  GraphNode? merge(String keepId, String dropId) {
    keepId = merged[keepId] ?? keepId;
    final k = nodes[keepId], d = nodes[dropId];
    if (k == null || d == null || keepId == dropId) return null;
    for (final e in [...edgesOf(dropId)]) {
      edges.remove(e.key);
      final f = e.from == dropId ? keepId : e.from, t = e.to == dropId ? keepId : e.to;
      if (f == t) continue;
      final ne = GraphEdge(f, t, e.type, note: e.note);
      edges.putIfAbsent(ne.key, () => ne);
    }
    for (final t in d.tags) {
      if (!k.tags.any((x) => foldText(x) == foldText(t))) k.tags.add(t);
    }
    for (final s in d.sources) {
      if (!k.sources.contains(s)) k.sources.add(s);
    }
    if (d.summary.isNotEmpty && !k.summary.contains(d.summary)) {
      k.summary = k.summary.isEmpty ? d.summary : '${k.summary} ${d.summary}';
      if (k.summary.length > 1200) k.summary = k.summary.substring(0, 1200);
    }
    if (k.type == 'notiz' && d.type != 'notiz') k.type = d.type;
    k.byAgent = k.byAgent && d.byAgent;
    k.updated = DateTime.now();
    nodes.remove(dropId);
    _textCache.remove(dropId);
    aliases[graphNameKey(d.name)] = keepId;
    aliases.updateAll((_, v) => v == dropId ? keepId : v);
    merged[dropId] = keepId;
    merged.updateAll((_, v) => v == dropId ? keepId : v);
    _idx = null;
    _adj = null;
    _changed();
    return k;
  }

  /// Mehrere Dubletten auf einmal zusammenführen. Gibt die Zahl der aufgelösten Knoten zurück.
  int mergeAll(Iterable<GraphDuplicate> list) {
    var n = 0;
    for (final d in list) {
      final keep = merged[d.keep] ?? d.keep;
      if (!nodes.containsKey(d.drop) || !nodes.containsKey(keep)) continue;
      if (merge(keep, d.drop) != null) n++;
    }
    return n;
  }

  // ───────────────────────────── 3D-Lage: Ähnliches liegt beieinander, Verbundenes zieht sich an

  /// [prev]: bisherige Lage – bekannte Punkte bleiben, wo sie sind, neue kommen zu ihren Nachbarn (kein Springen).
  Map<String, (double, double, double)> layout3d({int seed = 7, Map<String, (double, double, double)>? prev}) {
    final ids = nodes.keys.toList()..sort();
    if (ids.isEmpty) return {};
    final vs = vectors();
    final rnd = math.Random(seed);
    final index = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    final n = ids.length;
    final px = Float64List(n), py = Float64List(n), pz = Float64List(n);
    final known = prev == null ? 0 : ids.where(prev.containsKey).length;
    final incremental = prev != null && known >= n * 0.6;
    // schrittweise: nur Neues und seine direkten Nachbarn bewegen sich, alles andere bleibt stehen
    final movable = Uint8List(n)..fillRange(0, n, 1);
    if (incremental) {
      movable.fillRange(0, n, 0);
      for (var i = 0; i < n; i++) {
        if (prev.containsKey(ids[i])) continue;
        movable[i] = 1;
        for (final e in edgesOf(ids[i])) {
          final j = index[e.from == ids[i] ? e.to : e.from];
          if (j != null) movable[j] = 1;
        }
      }
      final missing = <int>[];
      for (var i = 0; i < n; i++) {
        final p = prev[ids[i]];
        if (p == null) {
          missing.add(i);
        } else {
          px[i] = p.$1;
          py[i] = p.$2;
          pz[i] = p.$3;
        }
      }
      // neue Punkte: zu ihren Nachbarn, sonst zum ähnlichsten bekannten Punkt
      final sample = [for (var i = 0; i < n; i++) if (prev.containsKey(ids[i])) i]..shuffle(rnd);
      final probe = sample.take(300).toList();
      for (final i in missing) {
        var sx = 0.0, sy = 0.0, sz = 0.0, c = 0;
        for (final e in edgesOf(ids[i])) {
          final o = prev[e.from == ids[i] ? e.to : e.from];
          if (o == null) continue;
          sx += o.$1;
          sy += o.$2;
          sz += o.$3;
          c++;
        }
        if (c == 0) {
          var best = -2.0;
          for (final j in probe) {
            final s = cosine(vs[ids[i]]!, vs[ids[j]]!);
            if (s > best) {
              best = s;
              sx = px[j];
              sy = py[j];
              sz = pz[j];
            }
          }
          c = 1;
        }
        px[i] = sx / c + (rnd.nextDouble() - 0.5) * 0.06;
        py[i] = sy / c + (rnd.nextDouble() - 0.5) * 0.06;
        pz[i] = sz / c + (rnd.nextDouble() - 0.5) * 0.06;
      }
    } else {
      // Hauptachsen der Vektoren (Potenz-Iteration an einer Stichprobe, 3 Komponenten)
      final mean = Float64List(vectorDims);
      for (final id in ids) {
        final v = vs[id]!;
        for (var i = 0; i < vectorDims; i++) {
          mean[i] += v[i] / n;
        }
      }
      List<double> centered(String id) {
        final v = vs[id]!;
        final c = Float64List(vectorDims);
        for (var i = 0; i < vectorDims; i++) {
          c[i] = v[i] - mean[i];
        }
        return c;
      }

      final pick = n <= 1200 ? ids : ([...ids]..shuffle(rnd)).take(1200).toList();
      final sample = [for (final id in pick) centered(id)];
      final comps = <List<double>>[];
      for (var c = 0; c < 3; c++) {
        List<double> w = Float64List.fromList(List<double>.generate(vectorDims, (_) => rnd.nextDouble() - 0.5));
        for (var it = 0; it < 18; it++) {
          final next = Float64List(vectorDims);
          for (final x in sample) {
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
          var nn = 0.0;
          for (final x in next) {
            nn += x * x;
          }
          nn = math.sqrt(nn);
          if (nn < 1e-9) break;
          for (var i = 0; i < vectorDims; i++) {
            next[i] /= nn;
          }
          w = next;
        }
        comps.add(w);
      }
      for (var k = 0; k < n; k++) {
        final x = centered(ids[k]);
        px[k] = cosine(x, comps[0]) + (rnd.nextDouble() - 0.5) * 0.04;
        py[k] = cosine(x, comps[1]) + (rnd.nextDouble() - 0.5) * 0.04;
        pz[k] = cosine(x, comps[2]) + (rnd.nextDouble() - 0.5) * 0.04;
      }
    }
    // Verbindungen als Indexpaare
    final ea = <int>[], eb = <int>[];
    for (final e in edges.values) {
      final a = index[e.from], b = index[e.to];
      if (a == null || b == null) continue;
      ea.add(a);
      eb.add(b);
    }
    // Verbundenes zieht sich an, Nahes stößt sich ab (Gitter statt jeder gegen jeden)
    final mx = Float64List(n), my = Float64List(n), mz = Float64List(n);
    const cell = 0.15;
    final steps = incremental ? 12 : 40;
    for (var step = 0; step < steps; step++) {
      mx.fillRange(0, n, 0);
      my.fillRange(0, n, 0);
      mz.fillRange(0, n, 0);
      for (var k = 0; k < ea.length; k++) {
        final a = ea[k], b = eb[k];
        final dx = (px[b] - px[a]) * 0.04, dy = (py[b] - py[a]) * 0.04, dz = (pz[b] - pz[a]) * 0.04;
        mx[a] += dx;
        my[a] += dy;
        mz[a] += dz;
        mx[b] -= dx;
        my[b] -= dy;
        mz[b] -= dz;
      }
      final grid = <int, List<int>>{};
      int keyOf(int x, int y, int z) => ((x + 512) << 20) | ((y + 512) << 10) | (z + 512);
      final cx = Int32List(n), cy = Int32List(n), cz = Int32List(n);
      for (var i = 0; i < n; i++) {
        cx[i] = (px[i] / cell).floor().clamp(-500, 500);
        cy[i] = (py[i] / cell).floor().clamp(-500, 500);
        cz[i] = (pz[i] / cell).floor().clamp(-500, 500);
        (grid[keyOf(cx[i], cy[i], cz[i])] ??= []).add(i);
      }
      for (var i = 0; i < n; i++) {
        var checked = 0;
        for (var ox = -1; ox <= 1; ox++) {
          for (var oy = -1; oy <= 1; oy++) {
            for (var oz = -1; oz <= 1; oz++) {
              final l = grid[keyOf(cx[i] + ox, cy[i] + oy, cz[i] + oz)];
              if (l == null) continue;
              for (final j in l) {
                if (j <= i) continue;
                if (++checked > 400) break; // sehr dichte Haufen: genug
                final dx = px[i] - px[j], dy = py[i] - py[j], dz = pz[i] - pz[j];
                final d2 = dx * dx + dy * dy + dz * dz + 1e-4;
                if (d2 > 0.02) continue;
                final f = 0.0008 / d2;
                mx[i] += dx * f;
                my[i] += dy * f;
                mz[i] += dz * f;
                mx[j] -= dx * f;
                my[j] -= dy * f;
                mz[j] -= dz * f;
              }
            }
          }
        }
      }
      for (var i = 0; i < n; i++) {
        if (movable[i] == 0) continue;
        px[i] += mx[i].clamp(-0.05, 0.05);
        py[i] += my[i].clamp(-0.05, 0.05);
        pz[i] += mz[i].clamp(-0.05, 0.05);
      }
    }
    // auf -1…1 bringen
    var maxAbs = 1e-6;
    for (var i = 0; i < n; i++) {
      maxAbs = math.max(maxAbs, math.max(px[i].abs(), math.max(py[i].abs(), pz[i].abs())));
    }
    if (incremental) maxAbs = math.max(1.0, maxAbs); // Bestehendes nicht aufblähen
    return {for (var i = 0; i < n; i++) ids[i]: (px[i] / maxAbs, py[i] / maxAbs, pz[i] / maxAbs)};
  }

  /// Lage im Hintergrund berechnen (für Isolate.run): nur einfache Daten hinein und heraus.
  static Map<String, (double, double, double)> layoutFromJson((Map<String, dynamic>, Map<String, (double, double, double)>?) job) {
    final g = KnowledgeGraph()..loadJson(job.$1);
    return g.layout3d(prev: job.$2);
  }

  // ───────────────────────────── Einsichten

  List<GraphNode> get products => [for (final n in nodes.values) if (n.type == 'produkt' || n.type == 'projekt') n];

  /// Fähigkeiten eines Produkts: Funktionen/Technik, die „gehört zu“ / „nutzt“ verbunden sind.
  List<GraphNode> capabilitiesOf(String productId) => [
        for (final e in edgesOf(productId))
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
          for (final e in edgesOf(p.id))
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
        final explicit = edgesOf(a.id).any((e) => e.type == 'ergänzt' && ((e.from == a.id && e.to == b.id) || (e.from == b.id && e.to == a.id)));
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
