// Gedächtnis- und Wissens-Tools. Die Daten liegen in der App; die Tools
// bekommen nur Funktionen zum Lesen/Schreiben.

import '../knowledge.dart';
import '../knowledge_clusters.dart';
import 'tool.dart';

/// Langfristige Notiz über den Nutzer speichern.
class RememberTool extends AgentTool {
  RememberTool(this.save);

  /// Liefert eine Meldung zurück (z. B. „wartet auf Bestätigung“ oder warum nicht gespeichert).
  final Future<String?> Function(String fact, String category) save;

  @override
  String get name => 'remember';
  @override
  String get title => 'Merken';
  @override
  String get description =>
      'Speichert dauerhaft eine wichtige Information über den Nutzer (Vorlieben, Fakten, Absprachen) für spätere Gespräche.';
  @override
  List<ToolParam> get params => const [
        ToolParam('fact', ParamType.string, 'kurzer Satz, was gemerkt werden soll'),
        ToolParam('category', ParamType.enumeration, 'Bereich',
            values: ['vorliebe', 'person', 'routine', 'sonstiges']),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final f = (args['fact'] ?? '').toString().trim();
    if (f.length < 3) throw ToolException('fact ist leer');
    final note = await save(f, (args['category'] ?? 'sonstiges').toString());
    return note ?? 'Gemerkt: $f';
  }
}

/// Sucht in den gespeicherten Erinnerungen über den Nutzer (die nicht im Systemprompt stehen).
class RecallMemoryTool extends AgentTool {
  RecallMemoryTool(this.recall);
  final Future<List<String>> Function(String query) recall;

  @override
  String get name => 'recall_memory';
  @override
  String get title => 'Erinnerungen';
  @override
  String get keywords => 'erinnerung merken gemerkt weißt du noch mein meine wohnort familie vorliebe';
  @override
  String get description => 'Sucht in den gespeicherten Erinnerungen über den Nutzer (Personen, Vorlieben, Routinen, Fakten).';
  @override
  List<ToolParam> get params => const [ToolParam('query', ParamType.string, 'Stichwörter, z. B. „Tochter Geburtstag“')];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final q = (args['query'] ?? '').toString().trim();
    if (q.isEmpty) throw ToolException('query ist leer');
    final hits = await recall(q);
    if (hits.isEmpty) return 'Keine passende Erinnerung zu „$q“. Frag den Nutzer, wenn es wichtig ist.';
    return 'Erinnerungen zu „$q“:\n${hits.map((h) => '- $h').join('\n')}';
  }
}

/// Durchsucht frühere Gespräche (Text- und Sprachchats).
class HistorySearchTool extends AgentTool {
  HistorySearchTool(this.search);
  final List<String> Function(String query) search;

  @override
  String get name => 'search_history';
  @override
  String get title => 'Frühere Gespräche';
  @override
  String get description => 'Durchsucht frühere Gespräche mit dem Nutzer nach einem Thema.';
  @override
  List<ToolParam> get params => const [ToolParam('query', ParamType.string, 'Suchbegriffe')];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final q = (args['query'] ?? '').toString().trim();
    if (q.isEmpty) throw ToolException('query ist leer');
    final hits = search(q);
    return hits.isEmpty ? 'Nichts zu "$q" in früheren Gesprächen gefunden.' : hits.take(6).join('\n---\n');
  }
}

/// Gezielte Suche in der Wissensbasis (zusätzlich zur automatischen Einbindung).
class KnowledgeSearchTool extends AgentTool {
  KnowledgeSearchTool(this.kb, {this.scope});
  final KnowledgeBase kb;

  /// Zugeteiltes Wissen des laufenden Auftrags (Quellen-IDs), null = alles.
  final Set<String>? Function()? scope;

  @override
  String get name => 'knowledge_search';
  @override
  String get title => 'Wissensbasis';
  @override
  String get description => 'Durchsucht die vom Nutzer hinterlegten Webseiten und Dokumente.'
      '${kb.clusters.isEmpty ? '' : ' Mit cluster nur in einer Gruppe suchen: ${kb.clusters.map((c) => '"${c.name}"').join(', ')}.'}';
  @override
  List<ToolParam> get params => [
        const ToolParam('query', ParamType.string, 'Suchbegriffe'),
        if (kb.clusters.isNotEmpty) const ToolParam('cluster', ParamType.string, 'Name eines Wissens-Clusters oder leer für alles'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final q = (args['query'] ?? '').toString().trim();
    if (kb.isEmpty) return 'Die Wissensbasis ist leer.';
    var only = scope?.call();
    if (only != null && only.isEmpty) return 'Für diesen Auftrag ist kein Wissen zugeteilt.';
    final cName = (args['cluster'] ?? '').toString().trim();
    if (cName.isNotEmpty) {
      final c = clusterByName(kb, cName);
      if (c == null) return 'Cluster "$cName" gibt es nicht. Vorhanden: ${kb.clusters.map((c) => c.name).join(', ')}.';
      final m = c.members(kb);
      only = only == null ? m : only.intersection(m);
      if (only.isEmpty) return 'Im Cluster "${c.name}" ist (für diesen Auftrag) kein Wissen.';
    }
    final hits = kb.search(q, k: 5, minScore: 0.2, only: only);
    if (hits.isEmpty) return 'Keine passenden Abschnitte zu "$q".';
    return [
      for (final (i, h) in hits.indexed)
        '[${i + 1}] ${h.chunk.title} – ${h.chunk.url}\n${h.chunk.text.length > 900 ? '${h.chunk.text.substring(0, 900)} …' : h.chunk.text}'
    ].join('\n---\n');
  }
}

/// Einfache Suche über Gesprächsverläufe (für HistorySearchTool).
/// [conversations]: (Titel, Datum, Liste von (Rolle, Text)).
List<String> searchConversations(
  String query,
  Iterable<({String title, DateTime date, List<({String role, String text})> messages})> conversations, {
  String? excludeTitle,
}) {
  final q = knowledgeTokens(query).toSet();
  if (q.isEmpty) return [];
  final scored = <(double, String)>[];
  for (final c in conversations) {
    for (var i = 0; i < c.messages.length; i++) {
      final m = c.messages[i];
      final toks = knowledgeTokens(m.text);
      if (toks.isEmpty) continue;
      final hit = toks.where(q.contains).length;
      if (hit == 0) continue;
      final score = hit / (1 + toks.length / 50);
      // Frage und Antwort zusammen zeigen
      final pair = StringBuffer('${c.date.day}.${c.date.month}.${c.date.year} „${c.title}“\n');
      final from = m.role == 'assistant' && i > 0 ? i - 1 : i;
      for (var j = from; j <= from + 1 && j < c.messages.length; j++) {
        final t = c.messages[j].text;
        pair.writeln('${c.messages[j].role == 'user' ? 'Nutzer' : 'Agent'}: ${t.length > 400 ? '${t.substring(0, 400)} …' : t}');
      }
      scored.add((score, pair.toString().trim()));
    }
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  final seen = <String>{};
  return [for (final s in scored) if (seen.add(s.$2)) s.$2];
}
