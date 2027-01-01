// Wissens-Cluster: Quellen der Wissensbasis zu Gruppen zusammenfassen – selbst über Filter
// (Art, Adresse, Name, Stichwörter, Zeitraum, feste Auswahl) oder aus automatisch gefundenen Themen.
// Cluster lassen sich Skills, dem Gespräch, Ablauf-Agenten und Team-Mitgliedern zuteilen.

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';

import '../data/models.dart' show newId;
import '../l10n.dart';
import '../state/app_scope.dart';
import 'ask_delete.dart';

class KnowledgeClustersView extends StatefulWidget {
  const KnowledgeClustersView({super.key});

  @override
  State<KnowledgeClustersView> createState() => _KnowledgeClustersViewState();
}

class _KnowledgeClustersViewState extends State<KnowledgeClustersView> {
  List<TopicCluster>? _topics;
  int? _k; // Anzahl Themen (null = automatisch)

  void _findTopics() {
    final kb = AppScope.read(context).knowledge;
    setState(() => _topics = topicClusters(kb, k: _k));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final kb = app.knowledge;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    String srcName(String id) =>
        kb.sources.where((s) => s.id == id).map((s) => s.name.isEmpty ? s.origin : s.name).firstOrNull ?? id;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(tr('Cluster'), style: t.titleLarge)),
        FilledButton.tonalIcon(
          onPressed: kb.sources.isEmpty ? null : () => editCluster(context, null),
          icon: const Icon(Icons.add, size: 18),
          label: Text(tr('Neuer Cluster')),
        ),
      ]),
      const SizedBox(height: 4),
      Text(
          tr('Fasse Quellen zu Gruppen zusammen – über Filter oder aus automatisch gefundenen Themen. '
              'Einen Cluster kannst du Skills, dem Gespräch, Ablauf-Agenten und Team-Mitgliedern zuteilen; '
              'sie durchsuchen dann nur dieses Wissen. Filter-Cluster wachsen mit: neue passende Quellen sind automatisch dabei.'),
          style: t.bodySmall),
      const SizedBox(height: 10),
      if (kb.clusters.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(tr('Noch keine Cluster.'), style: TextStyle(color: scheme.onSurfaceVariant)),
        ),
      for (final c in kb.clusters)
        Builder(builder: (context) {
          final m = c.members(kb);
          final used = app.clusterUsage(c.id);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.workspaces_outline),
              title: Text(c.name),
              subtitle: Text(
                [
                  '${m.length} ${m.length == 1 ? tr('Quelle') : tr('Quellen')}${c.describe().isEmpty ? '' : ' · ${c.describe()}'}',
                  if (m.isNotEmpty) m.take(4).map(srcName).join(', ') + (m.length > 4 ? ' …' : ''),
                  if (used.isNotEmpty) '${tr('Genutzt von')}: ${used.toSet().join(', ')}',
                ].join('\n'),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
              isThreeLine: true,
              onTap: () => editCluster(context, c),
              trailing: IconButton(
                tooltip: tr('Löschen'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await askDelete(context, c.name, detail: 'Die Quellen darin bleiben erhalten.')) app.deleteCluster(c.id);
                },
              ),
            ),
          );
        }),
      const SizedBox(height: 10),
      // Automatische Themen
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.auto_awesome_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('Themen automatisch finden'), style: t.titleSmall)),
              DropdownButton<int?>(
                value: _k,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('Anzahl: automatisch'))),
                  for (final k in const [2, 3, 4, 5, 6, 8]) DropdownMenuItem(value: k, child: Text('$k ${tr('Themen')}')),
                ],
                onChanged: (v) => setState(() {
                  _k = v;
                  if (_topics != null) _findTopics();
                }),
              ),
            ]),
            Text(
                tr('Belvin vergleicht die Wörter aller Quellen (ohne KI-Modell, am Gerät) und gruppiert ähnliche. '
                    'Ein Thema als Cluster speichern hält die Auswahl fest.'),
                style: t.bodySmall),
            const SizedBox(height: 8),
            if (kb.sources.length < 3)
              Text(tr('Dafür braucht es mindestens 3 Quellen.'), style: TextStyle(color: scheme.onSurfaceVariant))
            else if (_topics == null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(onPressed: _findTopics, icon: const Icon(Icons.search, size: 18), label: Text(tr('Themen finden'))),
              )
            else if (_topics!.isEmpty)
              Text(tr('Keine klaren Themen gefunden – die Quellen sind sich zu ähnlich oder zu kurz.'),
                  style: TextStyle(color: scheme.onSurfaceVariant))
            else
              for (final tc in _topics!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(radius: 14, child: Text('${tc.index}', style: const TextStyle(fontSize: 12))),
                  title: Text(tc.label),
                  subtitle: Text('${tc.sourceIds.length} · ${tc.sourceIds.take(5).map(srcName).join(', ')}${tc.sourceIds.length > 5 ? ' …' : ''}',
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: TextButton(
                    onPressed: () => editCluster(context,
                        KnowledgeCluster(id: newId(), name: _title(tc.terms.take(2).join(' & ')), sourceIds: tc.sourceIds.toSet()),
                        isNew: true),
                    child: Text(tr('Als Cluster')),
                  ),
                ),
          ]),
        ),
      ),
    ]);
  }

  static String _title(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Cluster anlegen/bearbeiten: Name, Filter und feste Auswahl – mit Vorschau, welche Quellen dazugehören.
Future<void> editCluster(BuildContext context, KnowledgeCluster? existing, {bool isNew = false}) async {
  final app = AppScope.read(context);
  final kb = app.knowledge;
  final c = existing == null
      ? KnowledgeCluster(id: newId(), name: '')
      : KnowledgeCluster.fromJson(existing.toJson()); // Kopie: erst beim Speichern übernehmen
  final name = TextEditingController(text: c.name);
  final origin = TextEditingController(text: c.origin);
  final title = TextEditingController(text: c.title);
  final keywords = TextEditingController(text: c.keywords.join(', '));
  final days = TextEditingController(text: c.days > 0 ? '${c.days}' : '');
  final created = existing == null || isNew;

  void apply() {
    c
      ..name = name.text.trim()
      ..origin = origin.text.trim()
      ..title = title.text.trim()
      ..keywords = [for (final k in keywords.text.split(',')) if (k.trim().isNotEmpty) k.trim()]
      ..days = int.tryParse(days.text.trim()) ?? 0;
  }

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      apply();
      final members = c.members(kb);
      String srcName(KnowledgeSource s) => s.name.isEmpty ? s.origin : s.name;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Text(created ? tr('Neuer Cluster') : tr('Cluster bearbeiten'), style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 10),
          TextField(
            controller: name,
            decoration: InputDecoration(labelText: tr('Name'), hintText: tr('z. B. Steuern, Projekt Belvin, Gesundheit')),
            onChanged: (_) => set(() {}),
          ),
          const SizedBox(height: 14),
          Text(tr('Filter – Quellen, die passen, gehören automatisch dazu'), style: Theme.of(ctx).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            FilterChip(
              label: Text(tr('Webseiten')),
              selected: c.kinds.contains('web'),
              onSelected: (v) => set(() => c.kinds = {...c.kinds}..toggle('web', v)),
            ),
            FilterChip(
              label: Text(tr('Dokumente')),
              selected: c.kinds.contains('file'),
              onSelected: (v) => set(() => c.kinds = {...c.kinds}..toggle('file', v)),
            ),
          ]),
          TextField(
            controller: origin,
            decoration: InputDecoration(labelText: tr('Adresse oder Dateiname enthält'), hintText: tr('z. B. bmf.gv.at, .pdf (mehrere mit Komma)')),
            onChanged: (_) => set(() {}),
          ),
          TextField(
            controller: title,
            decoration: InputDecoration(labelText: tr('Name der Quelle enthält'), hintText: tr('mehrere mit Komma')),
            onChanged: (_) => set(() {}),
          ),
          TextField(
            controller: keywords,
            decoration: InputDecoration(labelText: tr('Stichwörter im Inhalt'), hintText: tr('z. B. Steuer, Lohnzettel (mehrere mit Komma)')),
            onChanged: (_) => set(() {}),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(tr('Alle Stichwörter müssen vorkommen')),
            subtitle: Text(tr('Aus: eines reicht')),
            value: c.allKeywords,
            onChanged: (v) => set(() => c.allKeywords = v),
          ),
          TextField(
            controller: days,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('Nur geladen in den letzten … Tagen'), hintText: tr('leer = egal')),
            onChanged: (_) => set(() {}),
          ),
          const SizedBox(height: 14),
          Text('${tr('Quellen')} – ${members.length} ${tr('im Cluster')}', style: Theme.of(ctx).textTheme.labelLarge),
          Text(tr('Haken = fest dabei, durchgestrichen = nie dabei (Tippen wechselt).'), style: Theme.of(ctx).textTheme.bodySmall),
          for (final s in kb.sources)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                c.exclude.contains(s.id)
                    ? Icons.block
                    : c.sourceIds.contains(s.id)
                        ? Icons.check_box
                        : members.contains(s.id)
                            ? Icons.check_box_outlined
                            : Icons.check_box_outline_blank,
                color: c.exclude.contains(s.id) ? Theme.of(ctx).colorScheme.error : null,
              ),
              title: Text(srcName(s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.exclude.contains(s.id) ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
              subtitle: Text(
                  members.contains(s.id) && !c.sourceIds.contains(s.id)
                      ? tr('passt zum Filter')
                      : c.sourceIds.contains(s.id)
                          ? tr('fest gewählt')
                          : s.origin,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              // Reihenfolge: nichts → fest dabei → nie dabei → nichts
              onTap: () => set(() {
                if (c.exclude.contains(s.id)) {
                  c.exclude = {...c.exclude}..remove(s.id);
                } else if (c.sourceIds.contains(s.id)) {
                  c.sourceIds = {...c.sourceIds}..remove(s.id);
                  c.exclude = {...c.exclude, s.id};
                } else {
                  c.sourceIds = {...c.sourceIds, s.id};
                }
              }),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: name.text.trim().isEmpty || (!c.hasFilter && c.sourceIds.isEmpty) ? null : () => Navigator.pop(ctx, true),
            child: Text(tr('Speichern')),
          ),
        ]),
      );
    }),
  );
  if (ok == true) {
    apply();
    await app.saveCluster(c);
  }
  for (final x in [name, origin, title, keywords, days]) {
    x.dispose();
  }
}

extension on Set<String> {
  void toggle(String v, bool on) => on ? add(v) : remove(v);
}
