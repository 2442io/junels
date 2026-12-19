// Dokumente: alles, was Junels in Chats erstellt hat – Word, PDF, Präsentationen, Tabellen, Bilder, Texte und Code –
// an einem Ort. Zu jedem steht, in welchem Chat es entstanden ist; ein Tipp öffnet es, „Zum Chat“ springt hinein.

import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show Artifact;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import 'theme.dart';

Future<void> openDocuments(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DocumentsPage()));

/// Ein Dokument aus einem Chat.
class DocItem {
  DocItem({required this.title, required this.group, required this.time, required this.conv, this.path, this.text, this.textKind});
  final String title;

  /// doc | slides | sheet | image | text
  final String group;
  final DateTime time;

  /// Chat, in dem es entstanden ist (null = „Ergebnisse“, also von selbst gelaufen)
  final Conversation? conv;
  final String? path; // Datei
  final String? text; // Text-Artefakt (Code, Tabelle, Markdown …)
  final String? textKind;
}

/// Gruppen (Reihenfolge = Filter-Chips): Schlüssel → (Name, Symbol).
const docGroups = <String, (String, IconData)>{
  'doc': ('Dokumente', Icons.description_outlined),
  'slides': ('Präsentationen', Icons.slideshow_outlined),
  'sheet': ('Tabellen', Icons.table_chart_outlined),
  'image': ('Bilder', Icons.image_outlined),
  'text': ('Texte & Code', Icons.code),
};

String docGroupOfPath(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'pptx' || 'key' || 'odp' => 'slides',
    'xlsx' || 'xls' || 'csv' || 'ods' || 'tsv' => 'sheet',
    'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' || 'svg' || 'heic' => 'image',
    'md' || 'txt' || 'json' || 'html' || 'py' || 'js' || 'dart' => 'text',
    _ => 'doc',
  };
}

/// Alles einsammeln, jüngstes zuerst. Private (gesperrte) Chats bleiben draußen.
List<DocItem> collectDocuments(AppController app) {
  final out = <DocItem>[];
  final seen = <String>{};
  void addFile(String path, DateTime time, Conversation? conv) {
    if (path.trim().isEmpty || !seen.add(path)) return;
    out.add(DocItem(title: path.split(Platform.pathSeparator).last, group: docGroupOfPath(path), time: time, conv: conv, path: path));
  }

  for (final c in [...app.conversations, app.feed]) {
    final feed = c.id == AppController.feedId;
    if (!feed && app.isLocked(c)) continue;
    for (final e in c.entries) {
      if (e.role != 'assistant') continue;
      for (final f in e.files) {
        addFile(f, e.time, feed ? null : c);
      }
    }
    for (final j in c.artifacts) {
      final a = Artifact.fromJson(j);
      final isFile = a.kind == 'file' || a.kind == 'image' || a.kind == 'pdf' || a.kind == 'pptx' || a.kind == 'docx' || a.kind == 'xlsx';
      if (isFile) {
        addFile(a.content, a.created, feed ? null : c);
      } else if (a.content.trim().isNotEmpty && seen.add('${c.id}|${a.title}|${a.content.hashCode}')) {
        out.add(DocItem(
          title: a.title.isEmpty ? tr('Text') : a.title,
          group: a.kind == 'table' ? 'sheet' : 'text',
          time: a.created,
          conv: feed ? null : c,
          text: a.content,
          textKind: a.kind,
        ));
      }
    }
  }
  out.sort((a, b) => b.time.compareTo(a.time));
  return out;
}

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  String? _group; // null = alle
  String _q = '';

  void _toChat(DocItem d) {
    final app = AppScope.read(context);
    final nav = Navigator.of(context);
    final c = d.conv;
    if (c == null) {
      app.openFeed();
    } else {
      app.selectConversation(c);
    }
    nav.popUntil((r) => r.isFirst);
    app.showChatRequest.value++;
  }

  Future<void> _open(DocItem d) async {
    final messenger = ScaffoldMessenger.of(context);
    final p = d.path;
    if (p != null) {
      if (!File(p).existsSync()) {
        messenger.showSnackBar(SnackBar(content: Text(tr('Datei nicht mehr vorhanden'))));
        return;
      }
      await NativeFiles.open(p);
      return;
    }
    await showSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(d.title, style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(_origin(d), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: d.text ?? ''));
                Navigator.pop(ctx);
                messenger.showSnackBar(SnackBar(content: Text(tr('Kopiert'))));
              },
              icon: const Icon(Icons.copy, size: 18),
              label: Text(tr('Kopieren')),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _toChat(d);
              },
              icon: const Icon(Icons.forum_outlined, size: 18),
              label: Text(tr('Zum Chat')),
            ),
          ]),
          const Divider(height: 24),
          SelectableText(d.text ?? '', style: TextStyle(fontFamily: d.textKind == 'code' || d.textKind == 'json' ? 'monospace' : null, fontSize: 13.5)),
        ]),
      ),
    );
  }

  String _origin(DocItem d) {
    final t = d.time;
    final date = '${t.day}.${t.month}.${t.year}';
    return '${d.conv == null ? tr('Ergebnisse') : tr(d.conv!.title)} · $date';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final all = collectDocuments(app);
    final q = _q.toLowerCase();
    final items = all
        .where((d) => _group == null || d.group == _group)
        .where((d) => q.isEmpty || '${d.title} ${d.conv?.title ?? ''}'.toLowerCase().contains(q))
        .toList();
    final counts = <String, int>{for (final d in all) d.group: 0};
    for (final d in all) {
      counts[d.group] = counts[d.group]! + 1;
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dokumente'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr('Dokument oder Chat suchen …'),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(label: Text('${tr('Alle')} ${all.length}'), selected: _group == null, onSelected: (_) => setState(() => _group = null)),
            ),
            for (final g in docGroups.entries)
              if ((counts[g.key] ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    avatar: Icon(g.value.$2, size: 16),
                    label: Text('${tr(g.value.$1)} ${counts[g.key]}'),
                    selected: _group == g.key,
                    onSelected: (_) => setState(() => _group = _group == g.key ? null : g.key),
                  ),
                ),
          ]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      all.isEmpty
                          ? tr('Noch keine Dokumente. Bitte Junels z. B. um eine Präsentation, ein Word-Dokument oder eine Tabelle – sie erscheinen dann hier, mit dem Chat, in dem sie entstanden sind.')
                          : tr('Nichts gefunden.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.muted),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final d = items[i];
                    final missing = d.path != null && !File(d.path!).existsSync();
                    return Material(
                      color: c.panel,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _open(d),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                          child: Row(children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: c.mintSoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(10)),
                              child: Icon(docGroups[d.group]!.$2, size: 22, color: scheme.onSurface),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(d.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: missing ? c.faint : scheme.onSurface,
                                        decoration: missing ? TextDecoration.lineThrough : null)),
                                const SizedBox(height: 2),
                                Row(children: [
                                  Icon(d.conv == null ? Icons.inbox_outlined : Icons.chat_bubble_outline, size: 13, color: c.muted),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(_origin(d),
                                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
                                  ),
                                ]),
                              ]),
                            ),
                            TextButton.icon(
                              onPressed: () => _toChat(d),
                              icon: const Icon(Icons.forum_outlined, size: 18),
                              label: Text(tr('Zum Chat')),
                            ),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
