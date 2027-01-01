// Wissensbasis (RAG) und Gedächtnis verwalten.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../state/memory_store.dart';
import 'graph_page.dart' show openGraph;
import 'knowledge_clusters_view.dart';
import 'quick_nav.dart';
import '../l10n.dart';
import 'ask_delete.dart';

Future<void> openKnowledge(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KnowledgePage()));

class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key});

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage> {
  final _url = TextEditingController();
  final _note = TextEditingController();
  bool _crawl = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _addUrl() async {
    final app = AppScope.read(context);
    if (_url.text.trim().isEmpty) return;
    setState(() => _error = null);
    final err = await app.addWebSource(_url.text, followLinks: _crawl);
    if (!mounted) return;
    setState(() => _error = err);
    if (err == null) _url.clear();
  }

  Future<void> _addFiles() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final r = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
    if (r == null) return;
    for (final f in r.files) {
      if (f.path == null) continue;
      final err = await app.addFileSource(f.path!, f.name);
      if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final kb = app.knowledge;
    final busy = app.knowledgeProgress != null;
    String date(DateTime d) => '${d.day}.${d.month}.${d.year}';
    final core = app.memory.core().toSet();

    return Scaffold(
      appBar: JAppBar(title: Text(tr('Wissen & Wissensnetz'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // Wissensnetz gehört hierher: oben als eigene Karte mit Stand
              Card(
                clipBehavior: Clip.antiAlias,
                color: const Color(0xFF0B1220),
                child: InkWell(
                  onTap: () => openGraph(context),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      const Icon(Icons.hub_outlined, size: 34, color: Color(0xFF6FB7FF)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('Wissensnetz'), style: t.titleMedium?.copyWith(color: Colors.white)),
                          const SizedBox(height: 2),
                          Text(
                              app.graph.nodes.isEmpty
                                  ? tr('Noch leer – lies deine GitHub-Repos ein oder trag Produkte mit Funktionen ein.')
                                  : '${app.graph.products.length} ${tr('Projekte/Produkte')} · ${app.graph.nodes.length} ${tr('Punkte')} · ${app.graph.edges.length} ${tr('Verbindungen')}',
                              style: t.bodySmall?.copyWith(color: Colors.white70)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white70),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(tr('Wissensbasis'), style: t.titleLarge),
              const SizedBox(height: 4),
              Text(
                (tr('Webseiten und Textdateien, die der Agent bei jeder Frage durchsucht. ') + tr('Passende Abschnitte bekommt er automatisch mit und nennt die Quelle. ') + tr('Die Inhalte werden einmal geladen und liegen dann lokal.')),
                style: t.bodySmall,
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _url,
                            enabled: !busy,
                            keyboardType: TextInputType.url,
                            onSubmitted: (_) => _addUrl(),
                            decoration: InputDecoration(
                              hintText: 'https://www.beispiel.at/hilfe',
                              errorText: _error,
                              prefixIcon: const Icon(Icons.public),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: busy ? null : _addUrl, child: Text(tr('Hinzufügen'))),
                      ]),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _crawl,
                        onChanged: busy ? null : (v) => setState(() => _crawl = v ?? false),
                        title: Text(tr('Unterseiten mitnehmen (gleiche Website, bis 30 Seiten)')),
                      ),
                      if (busy)
                        Row(children: [
                          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(app.knowledgeProgress!, style: t.bodySmall, maxLines: 2)),
                          TextButton(onPressed: app.cancelKnowledgeLoad, child: Text(tr('Stopp'))),
                        ]),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: busy ? null : _addFiles,
                          icon: const Icon(Icons.note_add_outlined),
                          label: Text(tr('Textdateien hinzufügen (TXT, MD, CSV, JSON)')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (kb.sources.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(tr('Noch keine Quellen.'), style: TextStyle(color: scheme.onSurfaceVariant)),
                ),
              for (final s in kb.sources)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(s.kind == 'web' ? Icons.public : Icons.description_outlined),
                    title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${s.origin}\n${s.pages} Seite(n) · ${(s.chars / 1000).toStringAsFixed(0)}k Zeichen · ${date(s.updated)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: true,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (s.kind == 'web')
                        IconButton(
                          tooltip: tr('Aktualisieren'),
                          icon: const Icon(Icons.refresh),
                          onPressed: busy
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  final err = await app.refreshSource(s);
                                  messenger.showSnackBar(SnackBar(content: Text(err ?? '${s.name} aktualisiert')));
                                },
                        ),
                      IconButton(
                        tooltip: tr('Entfernen'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy
                            ? null
                            : () async {
                                if (await askDelete(context, s.name.isEmpty ? s.origin : s.name, verb: 'Entfernen', detail: 'Belvin vergisst den Inhalt dieser Quelle. Das Original bleibt.')) await app.removeSource(s);
                              },
                      ),
                    ]),
                  ),
                ),
              const SizedBox(height: 24),
              const KnowledgeClustersView(),
              const SizedBox(height: 28),
              Text(tr('Gedächtnis'), style: t.titleLarge),
              const SizedBox(height: 4),
              Text(
                (tr('Was sich der Agent über dich gemerkt hat – gilt für alle Chats und den Gesprächsmodus. ') + tr('Sag einfach „Merk dir, dass …“ oder trag es hier ein.')),
                style: t.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _note,
                    decoration: InputDecoration(hintText: tr('z. B. Ich heiße Christoph und wohne in Wien.'), isDense: true),
                    onSubmitted: (v) async {
                      await app.addMemory(v);
                      _note.clear();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () async {
                    await app.addMemory(_note.text);
                    _note.clear();
                  },
                  child: Text(tr('Merken')),
                ),
              ]),
              const SizedBox(height: 8),
              // Neue Einträge warten auf Bestätigung
              if (app.memory.pending.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Neu – bitte bestätigen (${app.memory.pending.length})',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.primary)),
                for (final n in app.memory.pending.reversed)
                  Card(
                    color: scheme.primaryContainer.withValues(alpha: 0.4),
                    child: ListTile(
                      dense: true,
                      title: Text(n.text),
                      subtitle: Text('${MemoryNote.categories[n.category]} · ${date(n.created)}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: tr('Bestätigen'),
                          icon: const Icon(Icons.check_circle_outline),
                          onPressed: () => app.confirmMemory(n),
                        ),
                        IconButton(tooltip: tr('Verwerfen'), icon: const Icon(Icons.close), onPressed: () => app.removeMemory(n)),
                      ]),
                    ),
                  ),
              ],
              if (app.memory.confirmedNotes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    tr('Oft gebrauchte und angeheftete Erinnerungen stehen im Systemprompt; die übrigen sucht der Agent bei Bedarf.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              for (final cat in MemoryNote.categories.entries)
                if (app.memory.notes.any((n) => n.confirmed && n.category == cat.key)) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 2),
                    child: Text(cat.value, style: Theme.of(context).textTheme.titleSmall),
                  ),
                  for (final n in app.memory.notes.reversed)
                    if (n.confirmed && n.category == cat.key)
                      ListTile(
                        dense: true,
                        leading: Icon(
                            switch (n.category) {
                              'vorliebe' => Icons.favorite_border,
                              'person' => Icons.person_outline,
                              'routine' => Icons.repeat,
                              _ => Icons.bookmark_border,
                            },
                            size: 20),
                        title: Text(n.text),
                        subtitle: Text([
                          date(n.created),
                          if (n.uses > 0) '${n.uses}× ${tr('gebraucht')}',
                          if (core.contains(n)) tr('im Systemprompt'),
                        ].join(' · ')),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: n.pinned ? tr('Nicht mehr anheften') : tr('Anheften – immer im Systemprompt'),
                            icon: Icon(n.pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 18),
                            onPressed: () => app.setMemoryPinned(n, !n.pinned),
                          ),
                          PopupMenuButton<String>(
                            tooltip: tr('Bereich ändern'),
                            icon: const Icon(Icons.label_outline, size: 18),
                            onSelected: (k) => app.setMemoryCategory(n, k),
                            itemBuilder: (_) => [
                              for (final c in MemoryNote.categories.entries) PopupMenuItem(value: c.key, child: Text(c.value)),
                            ],
                          ),
                          IconButton(
                            tooltip: tr('Vergessen'),
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () async {
                              if (await askDelete(context, n.text, verb: 'Vergessen')) await app.removeMemory(n);
                            },
                          ),
                        ]),
                      ),
                ],
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Neue Einträge erst nach Bestätigung nutzen')),
                subtitle: Text(tr('Was der Agent sich merken will, erscheint oben zum Bestätigen.')),
                value: app.settings.memoryConfirm,
                onChanged: (v) => app.setMemoryOptions(confirm: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Sensible Themen merken')),
                subtitle: Text(tr('Gesundheit, Finanzen, Religion, Politik u. Ä. – standardmäßig aus.')),
                value: app.settings.memorySensitive,
                onChanged: (v) => app.setMemoryOptions(sensitive: v),
              ),
              if (app.memory.notes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(tr('Noch nichts gemerkt.'), style: TextStyle(color: scheme.onSurfaceVariant)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

