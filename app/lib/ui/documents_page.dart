// Dokumente: alles, was Belvin in Chats erstellt hat – Word, PDF, Präsentationen, Tabellen, Bilder, Texte und Code –
// an einem Ort. Zu jedem steht, in welchem Chat es entstanden ist; ein Tipp öffnet es, „Zum Chat“ springt hinein.

import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show Artifact;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/live_docs.dart';
import '../state/native_files.dart';
import 'gallery_page.dart';
import 'mini_app_page.dart';
import 'theme.dart';

Future<void> openDocuments(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DocumentsPage()));

/// Ein Dokument aus einem Chat.
class DocItem {
  DocItem({required this.title, required this.group, required this.time, required this.conv, this.path, this.text, this.textKind, this.prompt, this.appId, this.appInfo});

  /// Mini-App (öffnet sich in Belvin)
  final String? appId;
  final String? appInfo;

  /// Auftrag, aus dem das Dokument entstand (für „Aktuell halten“)
  final String? prompt;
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
  'apps': ('Apps', Icons.widgets_outlined),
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
  void addFile(String path, DateTime time, Conversation? conv, {String? prompt}) {
    if (path.trim().isEmpty || !seen.add(path)) return;
    out.add(DocItem(
        title: path.split(Platform.pathSeparator).last, group: docGroupOfPath(path), time: time, conv: conv, path: path, prompt: prompt));
  }

  for (final c in [...app.conversations, app.feed]) {
    final feed = c.id == AppController.feedId;
    if (!feed && app.isLocked(c)) continue;
    String? ask;
    for (final e in c.entries) {
      if (e.role == 'user') ask = e.text.trim();
      if (e.role != 'assistant') continue;
      for (final f in e.files) {
        addFile(f, e.time, feed ? null : c, prompt: ask);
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
  for (final a in app.miniApps.apps) {
    final conv = app.conversations.where((c) => c.id == a.convId).firstOrNull;
    if (conv != null && app.isLocked(conv)) continue;
    out.add(DocItem(
      title: a.title,
      group: 'apps',
      time: a.updated,
      conv: conv,
      appId: a.id,
      appInfo: '${tr('Mini-App')} · ${a.entries.length} ${tr('Einträge')}',
    ));
  }
  // Bild-Fassungen: eine Reihe = ein Eintrag (neueste Fassung, mit Anzahl)
  final grouped = <DocItem>[];
  final shown = <String>{};
  for (final d in out) {
    final p = d.path;
    final versions = p == null || d.group != 'image' ? const <String>[] : app.imageVersions.versionsOf(p);
    if (versions.length < 2) {
      grouped.add(d);
      continue;
    }
    final root = app.imageVersions.rootOf(p!)!;
    if (!shown.add(root)) continue;
    final newest = out.where((x) => x.path == versions.last).firstOrNull ?? d;
    grouped.add(DocItem(
        title: '${newest.title} · ${versions.length} ${tr('Fassungen')}',
        group: 'image',
        time: newest.time,
        conv: newest.conv,
        path: versions.last,
        prompt: newest.prompt));
  }
  out
    ..clear()
    ..addAll(grouped);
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
    if (d.appId != null) return openMiniApp(context, d.appId!);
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
    if (d.appInfo != null) return '${d.appInfo} · $date';
    final live = d.path == null ? null : AppScope.read(context).liveDocs.forPath(d.path!);
    final base = '${d.conv == null ? tr('Ergebnisse') : tr(d.conv!.title)} · $date';
    if (live == null) return base;
    final r = live.lastRun;
    final stand = r == null ? '' : ' · ${tr('Stand')} ${r.day}.${r.month}. ${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    return '● Live · ${_every(live.hours)}$stand${live.lastError != null ? ' · ⚠' : ''}';
  }

  static String _every(int h) => switch (h) { 1 => tr('stündlich'), 24 => tr('täglich'), 168 => tr('wöchentlich'), _ => '${tr('alle')} $h h' };

  /// „Aktuell halten“: Abstand wählen, jetzt aktualisieren oder beenden.
  Future<void> _liveMenu(DocItem d) async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final live = app.liveDocs.forPath(d.path!);
    final choice = await showSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(tr('Aktuell halten'), style: Theme.of(ctx).textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
                tr('Belvin führt den ursprünglichen Auftrag regelmäßig neu aus und ersetzt die Datei (Name und Ort bleiben). Das Ergebnis kommt in die Benachrichtigungen; die alte Fassung lässt sich unter Aktivität zurückholen.'),
                style: Theme.of(ctx).textTheme.bodySmall),
          ),
          for (final (h, label) in [(1, tr('stündlich')), (24, tr('täglich')), (168, tr('wöchentlich'))])
            ListTile(
              leading: Icon(live?.hours == h ? Icons.radio_button_checked : Icons.radio_button_off),
              title: Text(label),
              onTap: () => Navigator.pop(ctx, 'h$h'),
            ),
          if (live != null) ...[
            ListTile(leading: const Icon(Icons.refresh), title: Text(tr('Jetzt aktualisieren')), onTap: () => Navigator.pop(ctx, 'now')),
            ListTile(leading: const Icon(Icons.pause_circle_outline), title: Text(tr('Nicht mehr aktuell halten')), onTap: () => Navigator.pop(ctx, 'off')),
          ],
        ]),
      ),
    );
    if (choice == null) return;
    if (choice == 'off') {
      await app.liveDocs.remove(d.path!);
    } else if (choice == 'now' && live != null) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Wird aktualisiert …'))));
      final msg = await app.refreshLiveDoc(live);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } else if (choice.startsWith('h')) {
      final h = int.parse(choice.substring(1));
      if (live != null) {
        live.hours = h;
        await app.liveDocs.save();
      } else {
        await app.liveDocs.set(LiveDoc(
          id: '${DateTime.now().millisecondsSinceEpoch}',
          path: d.path!,
          prompt: d.prompt ?? d.title,
          hours: h,
          convId: d.conv?.id,
          lastRun: DateTime.now(), // gerade erstellt – erste Aktualisierung nach dem Abstand
        ));
        messenger.showSnackBar(SnackBar(content: Text('${d.title}: ${tr('wird')} ${_every(h)} ${tr('aktualisiert')}')));
      }
    }
    if (mounted) setState(() {});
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
      appBar: AppBar(title: Text(tr('Dokumente')), actions: [
        TextButton.icon(onPressed: () => openGallery(context), icon: const Icon(Icons.storefront_outlined), label: Text(tr('Interactives'))),
      ]),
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
                          ? tr('Noch keine Dokumente. Bitte Belvin z. B. um eine Präsentation, ein Word-Dokument oder eine Tabelle – sie erscheinen dann hier, mit dem Chat, in dem sie entstanden sind.')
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
                            if (d.path != null && !missing && d.prompt != null)
                              IconButton(
                                tooltip: tr('Aktuell halten'),
                                onPressed: () => _liveMenu(d),
                                icon: Icon(app.liveDocs.forPath(d.path!) != null ? Icons.sync : Icons.sync_disabled_outlined,
                                    size: 20, color: app.liveDocs.forPath(d.path!) != null ? c.mint : c.muted),
                              ),
                            if (d.appId == null || d.conv != null)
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
