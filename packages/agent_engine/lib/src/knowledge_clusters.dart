// Cluster in der Wissensbasis: Quellen zu Gruppen zusammenfassen – automatisch nach Themen
// (TF-IDF + k-Means, ohne Embedding-Modell) oder selbst definiert über Filter.
// Agenten (Skills, Gespräch, Abläufe, Teams) bekommen statt einzelner Quellen einen Cluster zugeteilt
// („c:<id>“ bzw. „t:<Nr>“ in der Zuteilung) und durchsuchen dann nur dieses Wissen.

import 'dart:math' as math;

import 'knowledge.dart';

/// Selbst definierter Cluster: alle Quellen, die zum Filter passen (plus fest gewählte).
class KnowledgeCluster {
  KnowledgeCluster({
    required this.id,
    required this.name,
    this.kinds = const {},
    this.origin = '',
    this.title = '',
    this.keywords = const [],
    this.allKeywords = false,
    this.days = 0,
    this.sourceIds = const {},
    this.exclude = const {},
  });

  final String id;
  String name;

  /// web | file – leer = alle Arten
  Set<String> kinds;

  /// Adresse/Dateiname enthält (z. B. „bmf.gv.at“, „.pdf“) – mehrere mit Komma
  String origin;

  /// Name der Quelle enthält – mehrere mit Komma
  String title;

  /// Stichwörter im Inhalt (mindestens eines bzw. alle, siehe [allKeywords])
  List<String> keywords;
  bool allKeywords;

  /// nur Quellen, die in den letzten N Tagen geladen/aktualisiert wurden (0 = egal)
  int days;

  /// immer dabei bzw. nie dabei
  Set<String> sourceIds;
  Set<String> exclude;

  bool get hasFilter => kinds.isNotEmpty || origin.trim().isNotEmpty || title.trim().isNotEmpty || keywords.isNotEmpty || days > 0;

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        if (kinds.isNotEmpty) 'kinds': kinds.toList(),
        if (origin.isNotEmpty) 'origin': origin,
        if (title.isNotEmpty) 'title': title,
        if (keywords.isNotEmpty) 'keywords': keywords,
        if (allKeywords) 'all': true,
        if (days > 0) 'days': days,
        if (sourceIds.isNotEmpty) 'sources': sourceIds.toList(),
        if (exclude.isNotEmpty) 'exclude': exclude.toList(),
      };

  factory KnowledgeCluster.fromJson(Map<String, dynamic> j) => KnowledgeCluster(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        kinds: {for (final k in (j['kinds'] as List?) ?? const []) '$k'},
        origin: j['origin'] as String? ?? '',
        title: j['title'] as String? ?? '',
        keywords: [for (final k in (j['keywords'] as List?) ?? const []) '$k'],
        allKeywords: j['all'] as bool? ?? false,
        days: (j['days'] as num?)?.toInt() ?? 0,
        sourceIds: {for (final k in (j['sources'] as List?) ?? const []) '$k'},
        exclude: {for (final k in (j['exclude'] as List?) ?? const []) '$k'},
      );

  /// Kurzbeschreibung des Filters, z. B. „Web · enthält bmf.gv.at · Stichwort: Steuer“
  String describe() => [
        if (kinds.isNotEmpty) kinds.map((k) => k == 'web' ? 'Webseiten' : 'Dokumente').join(' + '),
        if (origin.trim().isNotEmpty) 'Adresse: ${origin.trim()}',
        if (title.trim().isNotEmpty) 'Name: ${title.trim()}',
        if (keywords.isNotEmpty) '${allKeywords ? 'alle' : 'eines'} von: ${keywords.join(', ')}',
        if (days > 0) 'letzte $days Tage',
        if (sourceIds.isNotEmpty) '${sourceIds.length} fest gewählt',
      ].join(' · ');

  /// Quellen-IDs dieses Clusters
  Set<String> members(KnowledgeBase kb, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final out = <String>{};
    List<String> parts(String s) => [for (final p in s.toLowerCase().split(',')) if (p.trim().isNotEmpty) p.trim()];
    final origins = parts(origin), titles = parts(title);
    final kws = [for (final k in keywords) ...knowledgeTokens(k)];
    // Inhalt je Quelle einmal zusammenfassen (nur wenn Stichwörter gefragt sind)
    final text = <String, Set<String>>{};
    if (kws.isNotEmpty) {
      for (final c in kb.chunks) {
        (text[c.sourceId] ??= <String>{}).addAll(knowledgeTokens('${c.title} ${c.text}'));
      }
    }
    for (final s in kb.sources) {
      if (exclude.contains(s.id)) continue;
      if (sourceIds.contains(s.id)) {
        out.add(s.id);
        continue;
      }
      if (!hasFilter) continue;
      if (kinds.isNotEmpty && !kinds.contains(s.kind)) continue;
      if (origins.isNotEmpty && !origins.any((o) => s.origin.toLowerCase().contains(o))) continue;
      if (titles.isNotEmpty && !titles.any((o) => s.name.toLowerCase().contains(o))) continue;
      if (days > 0 && t.difference(s.updated).inDays >= days) continue;
      if (kws.isNotEmpty) {
        final have = text[s.id] ?? const <String>{};
        final ok = allKeywords ? kws.every(have.contains) : kws.any(have.contains);
        if (!ok) continue;
      }
      out.add(s.id);
    }
    return out;
  }
}

/// Automatisch gefundene Themen-Gruppe
class TopicCluster {
  TopicCluster(this.index, this.terms, this.sourceIds);
  final int index;

  /// typische Wörter des Themas (für den Namen)
  final List<String> terms;
  final List<String> sourceIds;

  String get label => terms.take(3).join(' · ');
}

/// Themen finden: jede Quelle als TF-IDF-Vektor, k-Means mit Kosinus-Ähnlichkeit,
/// Startpunkte möglichst weit auseinander (reproduzierbar, kein Zufall).
/// [k] = Anzahl Gruppen; null = automatisch (≈ √(Quellen/2), 2–8).
List<TopicCluster> topicClusters(KnowledgeBase kb, {int? k, int iterations = 20}) {
  final ids = [for (final s in kb.sources) s.id];
  if (ids.length < 3) return const [];
  // Wortzählung je Quelle
  final tf = {for (final id in ids) id: <String, double>{}};
  for (final c in kb.chunks) {
    final m = tf[c.sourceId];
    if (m == null) continue;
    for (final t in knowledgeTokens('${c.title} ${c.text}')) {
      if (t.length < 3 || RegExp(r'^\d+$').hasMatch(t)) continue;
      m[t] = (m[t] ?? 0) + 1;
    }
  }
  final df = <String, int>{};
  for (final m in tf.values) {
    for (final t in m.keys) {
      df[t] = (df[t] ?? 0) + 1;
    }
  }
  final n = ids.length;
  // Vektoren: TF-IDF, Wörter in fast allen Quellen bzw. nur einer zählen nicht
  final vec = <String, Map<String, double>>{};
  for (final id in ids) {
    final v = <String, double>{};
    tf[id]!.forEach((t, f) {
      final d = df[t]!;
      if (d < 2 && n > 4) return;
      if (d > n * 0.8) return;
      v[t] = (1 + math.log(f)) * math.log(n / d);
    });
    // nur die 60 stärksten Wörter je Quelle
    final top = v.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final kept = {for (final e in top.take(60)) e.key: e.value};
    final norm = math.sqrt(kept.values.fold(0.0, (a, b) => a + b * b));
    vec[id] = norm == 0 ? {} : {for (final e in kept.entries) e.key: e.value / norm};
  }
  double cos(Map<String, double> a, Map<String, double> b) {
    final (s, l) = a.length < b.length ? (a, b) : (b, a);
    var d = 0.0;
    s.forEach((t, x) {
      final y = l[t];
      if (y != null) d += x * y;
    });
    return d;
  }

  final kk = (k ?? math.sqrt(n / 2).round()).clamp(2, math.min(8, n - 1));
  // Startpunkte: erste Quelle mit Inhalt, dann jeweils die unähnlichste
  final withData = [for (final id in ids) if (vec[id]!.isNotEmpty) id];
  if (withData.length < 3) return const [];
  final centers = <Map<String, double>>[Map.of(vec[withData.first]!)];
  while (centers.length < kk) {
    String? far;
    var best = double.infinity;
    for (final id in withData) {
      final sim = centers.map((c) => cos(vec[id]!, c)).reduce(math.max);
      if (sim < best) {
        best = sim;
        far = id;
      }
    }
    if (far == null) break;
    centers.add(Map.of(vec[far]!));
  }
  var assign = <String, int>{};
  for (var it = 0; it < iterations; it++) {
    final next = <String, int>{};
    for (final id in withData) {
      var bi = 0;
      var bs = -1.0;
      for (var c = 0; c < centers.length; c++) {
        final s = cos(vec[id]!, centers[c]);
        if (s > bs) {
          bs = s;
          bi = c;
        }
      }
      next[id] = bi;
    }
    final changed = next.length != assign.length || next.entries.any((e) => assign[e.key] != e.value);
    assign = next;
    // Mittelpunkte neu berechnen
    for (var c = 0; c < centers.length; c++) {
      final members = [for (final e in assign.entries) if (e.value == c) e.key];
      if (members.isEmpty) continue;
      final sum = <String, double>{};
      for (final id in members) {
        vec[id]!.forEach((t, x) => sum[t] = (sum[t] ?? 0) + x);
      }
      final norm = math.sqrt(sum.values.fold(0.0, (a, b) => a + b * b));
      centers[c] = norm == 0 ? {} : {for (final e in sum.entries) e.key: e.value / norm};
    }
    if (!changed) break;
  }
  final out = <TopicCluster>[];
  for (var c = 0; c < centers.length; c++) {
    final members = [for (final id in withData) if (assign[id] == c) id];
    if (members.isEmpty) continue;
    final terms = (centers[c].entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).map((e) => e.key).toList();
    out.add(TopicCluster(out.length + 1, terms, members));
  }
  out.sort((a, b) => b.sourceIds.length.compareTo(a.sourceIds.length));
  return [for (final (i, t) in out.indexed) TopicCluster(i + 1, t.terms, t.sourceIds)];
}

/// Zuteilung auflösen: Quellen-IDs und Cluster („c:<id>“) → Quellen-IDs. „graph“ und „-“ zählen hier nicht.
Set<String> resolveKnowledgeScope(KnowledgeBase kb, Iterable<String> assign) {
  final out = <String>{};
  for (final a in assign) {
    if (a == 'graph' || a == '-') continue;
    if (a.startsWith('c:')) {
      final c = kb.clusters.where((x) => x.id == a.substring(2)).firstOrNull;
      if (c != null) out.addAll(c.members(kb));
    } else {
      out.add(a);
    }
  }
  return out;
}

/// Cluster nach Name finden (genau, sonst enthält) – für knowledge_search(cluster: …)
KnowledgeCluster? clusterByName(KnowledgeBase kb, String name) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return null;
  return kb.clusters.where((c) => c.name.toLowerCase() == n).firstOrNull ??
      kb.clusters.where((c) => c.name.toLowerCase().contains(n) || n.contains(c.name.toLowerCase())).firstOrNull;
}
