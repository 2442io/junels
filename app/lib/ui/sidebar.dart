import 'dart:io';
// Linke Seitenleiste: Marke, Modellstatus, Schnellaktionen, Arbeitsbereiche,
// Chats (durchsuchbar) und unten Einstellungen & Hilfe.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import '../version.dart';
import 'conversation_page.dart';
import 'nav.dart';
import 'system_check.dart';
import 'chat_style.dart';
import 'theme.dart';
import 'update_page.dart';
import 'settings_page.dart' show openSettings;
import '../l10n.dart';
import 'ask_delete.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({super.key, this.inDrawer = false});
  final bool inDrawer;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final _search = TextEditingController();
  String _query = '';
  final _openFolders = <String>{};
  final _closedFolders = <String>{}; // ausdrücklich zugeklappt (auch wenn der aktuelle Chat darin liegt)
  bool _showAll = false;

  /// Aufgeklappte Gruppen – bleiben für die Sitzung gemerkt (Standard: alles zu, nur Chats offen)
  static final Set<String> _open = {'chats'};
  void _toggle(String g) => setState(() => _open.contains(g) ? _open.remove(g) : _open.add(g));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _go(AppSection s) => openSection(context, s, fromDrawer: widget.inDrawer);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final nav = ShellNav.maybeOf(context);
    final active = nav?.embedded == true ? nav!.section : null;

    final templates = app.prompts.where((p) => p.schedule == ScheduleKind.off).length;
    final q = _query.trim().toLowerCase();
    // Routinen (geplante Aufgaben, Prozesse) haben eine eigene Kategorie
    final routines = app.conversations.where(AppController.isRoutineChat).toList();
    final normal = app.conversations.where((c) => !AppController.isRoutineChat(c)).toList();
    final chats = q.isEmpty
        ? normal
        : app.conversations
            .where((c) => c.private
                // private Chats: nur über den Titel, und nur wenn gerade entsperrt
                ? !app.isLocked(c) && c.title.toLowerCase().contains(q)
                : c.title.toLowerCase().contains(q) || c.entries.any((e) => e.text.toLowerCase().contains(q)))
            .toList();
    final visible = _showAll || q.isNotEmpty ? chats.take(200).toList() : chats.take(12).toList();
    final pinned = normal.where((c) => c.pinned).toList();
    final folders = app.chatFolders;
    final looseAll = normal.where((c) => !c.pinned && c.folder == null).toList();
    final loose = _showAll ? looseAll.take(200).toList() : looseAll.take(5).toList();
    Widget row(Conversation conv) => _draggable(
        context,
        _Drag(chat: conv.id),
        conv.title,
        _ChatRow(
          key: ValueKey(conv.id),
          conv: conv,
          selected: app.current?.id == conv.id && (active == null || active == AppSection.chat),
          hint: app.hintFor(conv),
          onTap: () {
            app.selectConversation(conv);
            _go(AppSection.chat);
          },
          onDelete: () => app.deleteConversation(conv),
        ));

    bool isOpen(String f) =>
        !_closedFolders.contains(f) &&
        (_openFolders.contains(f) || normal.any((c) => AppController.inFolder(c.folder, f) && c.id == app.current?.id));
    late Widget Function(String f) folder;
    folder = (String f) => _FolderGroup(
          key: ValueKey('folder:$f'),
          name: f,
          meta: app.folderMeta(f),
          count: normal.where((c) => AppController.inFolder(c.folder, f)).length,
          hint: app.folderHint(f),
          open: isOpen(f),
          onToggle: () => setState(() {
            if (isOpen(f)) {
              _openFolders.remove(f);
              _closedFolders.add(f);
            } else {
              _closedFolders.remove(f);
              _openFolders.add(f);
            }
          }),
          onExpand: () {
            if (!isOpen(f)) {
              setState(() {
                _closedFolders.remove(f);
                _openFolders.add(f);
              });
            }
          },
          children: [
            for (final sub in folders.where((x) => AppController.folderParent(x) == f)) folder(sub),
            for (final conv in normal.where((c) => c.folder == f && !c.pinned)) row(conv),
          ],
        );

    Widget item(AppSection s, {String? count, bool dot = false}) => _NavItem(
          icon: s.icon,
          label: s.title,
          count: count,
          dot: dot,
          selected: active == s,
          onTap: () => _go(s),
        );

    return Container(
      color: c.panel,
      child: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            children: [
              // ---- Marke
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Row(children: [
                  const BrandMark(size: 30),
                  const SizedBox(width: 10),
                  Text('Belvin', style: t.titleMedium?.copyWith(fontSize: 18, letterSpacing: -0.4)),
                  const SizedBox(width: 8),
                  // Tippen auf die Version: Versionsübersicht und Update
                  Tooltip(
                    message: tr('Versionen & Update'),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.inDrawer) Scaffold.maybeOf(context)?.closeDrawer();
                        openUpdates(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: c.amber.withValues(alpha: 0.6)),
                        ),
                        child: Text('v$appVersion',
                            style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, color: c.amber, fontWeight: FontWeight.w500)),
                      ),
                    ),
                  ),
                  if (widget.inDrawer) ...[
                    const Spacer(),
                    IconButton(
                      tooltip: tr('Menü schließen'),
                      icon: const Icon(Icons.close),
                      onPressed: () => Scaffold.maybeOf(context)?.closeDrawer(),
                    ),
                  ],
                ]),
              ),
              const UpdateBanner(),
              ModelPill(app: app),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(tr('Neuer Chat')),
                    onPressed: () {
                      app.newConversation();
                      _go(AppSection.chat);
                      if (widget.inDrawer) Scaffold.maybeOf(context)?.closeDrawer();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                PillIconButton(
                  icon: Icons.graphic_eq,
                  tooltip: tr('Gesprächsmodus'),
                  onPressed: app.engine == null || app.running
                      ? null
                      : () {
                          if (widget.inDrawer) Navigator.of(context).maybePop();
                          openConversation(context);
                        },
                ),
              ]),
              if (routines.isNotEmpty) ...[
                const SizedBox(height: 8),
                // Alles, was von selbst läuft (Abläufe, geplante Aufgaben, Gespräche), an einem Ort
                _NavItem(
                  icon: Icons.timeline,
                  label: tr('Zeitlauf'),
                  count: app.feedUnread > 0 ? '${app.feedUnread}' : null,
                  dot: app.feedUnread > 0,
                  selected: app.current?.id == AppController.feedId && (active == null || active == AppSection.chat),
                  onTap: () {
                    app.openFeed();
                    _go(AppSection.chat);
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                style: t.bodyMedium,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 18, color: c.faint),
                  hintText: tr('Chats durchsuchen …'),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                        ),
                ),
              ),

              // ---- Chats gleich unter der Suche
              _GroupHeader(
                label: q.isEmpty ? tr('Chats') : tr('Treffer'),
                count: '${chats.length}',
                open: q.isNotEmpty || _open.contains('chats'),
                onTap: q.isNotEmpty ? null : () => _toggle('chats'),
              ),
              if (q.isNotEmpty || _open.contains('chats')) ...[
                if (chats.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(q.isEmpty ? tr('Noch keine Chats.') : tr('Nichts gefunden.'), style: t.bodySmall),
                  ),
                if (q.isNotEmpty)
                  for (final conv in visible) row(conv)
                else ...[
                  // angeheftet: Ordner und Chats
                  if (pinned.isNotEmpty || folders.any((f) => !f.contains('/') && app.folderPinned(f)))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                      child: Row(children: [
                        Icon(Icons.push_pin, size: 12, color: c.faint),
                        const SizedBox(width: 6),
                        Text(tr('Angeheftet'), style: t.labelSmall?.copyWith(color: c.faint)),
                      ]),
                    ),
                  for (final f in folders.where((f) => !f.contains('/') && app.folderPinned(f))) folder(f),
                  for (final conv in pinned) row(conv),
                  if (pinned.isNotEmpty || folders.any((f) => !f.contains('/') && app.folderPinned(f))) Divider(height: 14, color: c.border),
                  // Ordner / Projekte (oberste Ebene; Unterordner stecken darin)
                  for (final f in folders.where((f) => !f.contains('/') && !app.folderPinned(f))) folder(f),
                  // Ablegen hier = aus dem Ordner nehmen / Ordner auf oberste Ebene
                  _TopDrop(),
                  for (final conv in loose) row(conv),
                ],
                if (q.isEmpty && looseAll.length > 5)
                  TextButton(
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(_showAll ? tr('Weniger anzeigen') : 'Alle ${looseAll.length} Chats anzeigen'),
                  ),
              ],

              if (q.isEmpty) ...[
                // ---- Skills: klassische, Routines und Interactives
                _GroupHeader(
                  label: tr('Skills'),
                  open: _open.contains('auto'),
                  dot: app.watchlist.unseen > 0 ? c.amber : null,
                  onTap: () => _toggle('auto'),
                ),
                if (_open.contains('auto')) ...[
                  item(AppSection.skills,
                      count: app.watchlist.unseen > 0 || app.skills.own.isEmpty ? null : '${app.skills.own.length}',
                      dot: app.watchlist.unseen > 0),
                ],
                // ---- Wissen
                _GroupHeader(
                  label: tr('Wissen & Vorlagen'),
                  open: _open.contains('skills'),
                  dot: app.memory.pending.isNotEmpty ? c.amber : null,
                  onTap: () => _toggle('skills'),
                ),
                if (_open.contains('skills')) ...[
                  item(AppSection.prompts, count: templates == 0 ? null : '$templates'),
                  item(AppSection.knowledge, dot: app.memory.pending.isNotEmpty),
                ],
                // ---- Kontrolle
                _GroupHeader(
                  label: tr('Kontrolle'),
                  open: _open.contains('control'),
                  dot: app.runStats.records.isNotEmpty && app.runStats.records.last.status == 'error' ? c.red : null,
                  onTap: () => _toggle('control'),
                ),
                if (_open.contains('control')) ...[item(AppSection.activity), item(AppSection.analytics)],
              ],
            ],
          ),
        ),

        // ---- Fuß: Einstellungen & Hilfe
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(children: [
            item(AppSection.settings, dot: app.updates.available.value != null),
            item(AppSection.help),
          ]),
        ),
      ]),
    );
  }
}

/// Eintrag der Hauptnavigation.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.count,
    this.dot = false,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final String? count;
  final bool dot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? c.mintSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(children: [
              Icon(icon, size: 19, color: selected ? c.mint : c.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: scheme.onSurface)),
              ),
              if (dot)
                Container(width: 8, height: 8, decoration: BoxDecoration(color: c.amber, shape: BoxShape.circle)),
              if (count != null) ...[
                const SizedBox(width: 6),
                MonoText(count!, size: 11, color: c.faint),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Geladenes Modell bzw. aktiver Anbieter – Tipp öffnet den Systemcheck.
class ModelPill extends StatelessWidget {
  const ModelPill({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final m = app.loadedModel;
    final (color, state) = switch (app.status) {
      EngineStatus.ready => (c.mint, tr('bereit')),
      EngineStatus.loading => (c.amber, tr('lädt …')),
      EngineStatus.error => (c.red, tr('Fehler')),
      _ => (c.faint, tr('nicht geladen')),
    };
    final route = app.routingLabel;
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      onTap: () => openSettings(context, section: 'models'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m?.displayName ?? tr('Kein Modell geladen'),
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              MonoText(m == null ? tr('Tippen zum Einrichten') : '${tr('lokal')} · $state${route == null ? '' : ' · $route'}', size: 10.5),
            ]),
          ),
          Icon(Icons.chevron_right, size: 18, color: c.faint),
        ]),
        if (app.status == EngineStatus.loading) ...[
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: const LinearProgressIndicator(minHeight: 3)),
        ],
      ]),
    );
  }
}

class _ChatRow extends StatefulWidget {
  const _ChatRow({
    super.key,
    required this.conv,
    required this.selected,
    required this.hint,
    required this.onTap,
    required this.onDelete,
  });
  final Conversation conv;
  final bool selected;
  final ChatHint hint;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  State<_ChatRow> createState() => _ChatRowState();
}

class _ChatRowState extends State<_ChatRow> {
  bool _hover = false;

  static String _date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) return '${two(d.hour)}:${two(d.minute)}';
    final y = now.subtract(const Duration(days: 1));
    if (d.year == y.year && d.month == y.month && d.day == y.day) return 'gestern';
    return '${two(d.day)}.${two(d.month)}.';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final conv = widget.conv;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: Material(
          color: widget.selected ? c.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: widget.onTap,
            onLongPress: () => _menu(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
              child: Row(children: [
                if (conv.private) ...[Icon(Icons.lock_outline, size: 16, color: AppColors.of(context).violet), const SizedBox(width: 8)]
                else if (styleMark(context, icon: conv.icon, color: conv.color) case final m?) ...[m, const SizedBox(width: 10)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(AppScope.of(context).isLocked(conv) ? tr('Privater Chat') : tr(conv.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            color: scheme.onSurface,
                            fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400)),
                    const SizedBox(height: 1),
                    MonoText('${_date(conv.updated)} · ${conv.entries.length ~/ 2} ${tr('Nachr.')}', size: 10.5, color: c.faint),
                  ]),
                ),
                if (widget.hint != ChatHint.none && widget.hint != ChatHint.running) HintMark(widget.hint),
                if (widget.hint == ChatHint.running)
                  const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_hover || widget.selected)
                  IconButton(
                    tooltip: tr('Mehr'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 17,
                    icon: const Icon(Icons.more_horiz),
                    onPressed: () => _menu(context),
                  )
                else if (conv.pinned)
                  Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.push_pin, size: 14, color: c.faint))
                else
                  const SizedBox(width: 40),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context) => showChatMenu(context, widget.conv, onDelete: widget.onDelete);
}


/// Menü eines Chats (Anheften, Privat, Ordner, Teilen, Umbenennen, Löschen) – Seitenleiste und Startbild.
Future<void> showChatMenu(BuildContext context, Conversation conv, {VoidCallback? onDelete}) async {
    final app = AppScope.read(context);
    final r = await showSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(app.isLocked(conv) ? tr('Privater Chat') : conv.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ListTile(
            leading: Icon(conv.private ? Icons.lock_open_outlined : Icons.lock_outline),
            title: Text(conv.private ? tr('Privat-Modus aufheben') : tr('Privat machen')),
            subtitle: conv.private ? null : Text(tr('Öffnen nur mit Fingerabdruck oder Gerätecode')),
            onTap: () => Navigator.pop(ctx, 'private'),
          ),
          ListTile(
            leading: Icon(conv.pinned ? Icons.push_pin_outlined : Icons.push_pin),
            title: Text(conv.pinned ? tr('Lösen') : tr('Anheften')),
            onTap: () => Navigator.pop(ctx, 'pin'),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: Text(tr('Symbol & Farbe …')),
            onTap: () => Navigator.pop(ctx, 'style'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(conv.folder == null ? tr('In Ordner verschieben …') : 'Ordner: ${conv.folder} – ändern …'),
            onTap: () => Navigator.pop(ctx, 'folder'),
          ),
          if (!app.isLocked(conv) && conv.entries.isNotEmpty)
            ListTile(leading: const Icon(Icons.ios_share), title: Text(tr('Teilen …')), onTap: () => Navigator.pop(ctx, 'share')),
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(tr('Umbenennen')), onTap: () => Navigator.pop(ctx, 'rename')),
          ListTile(leading: const Icon(Icons.delete_outline), title: Text(tr('Chat löschen')), onTap: () => Navigator.pop(ctx, 'delete')),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (r) {
      case 'pin':
        await app.setPinned(conv, !conv.pinned);
      case 'private':
        final err = await app.setPrivate(conv, !conv.private);
        if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      case 'style':
        final r = await pickStyle(context, title: conv.title, icon: conv.icon, color: conv.color);
        if (r != null) await app.setChatStyle(conv, icon: r.$1, color: r.$2);
      case 'folder':
        final f = await _pickFolder(context, app.chatFolders, conv.folder);
        if (f != null) await app.setFolder(conv, f == '-' ? null : f);
      case 'share':
        await shareConversation(context, app, conv);
      case 'rename':
        final t = await _askText(context, tr('Chat umbenennen'), conv.title);
        if (t != null) await app.renameConversation(conv, t);
      case 'delete':
        if (!context.mounted || !await askDelete(context, conv.title, detail: 'Der ganze Chat wird gelöscht, auf allen abgeglichenen Geräten.')) return;
        (onDelete ?? () => app.deleteConversation(conv))();
    }
}

/// Ordner wählen (auch für das Startbild). '-' = aus dem Ordner nehmen.
Future<String?> pickChatFolder(BuildContext context, List<String> folders, String? current) => _pickFolder(context, folders, current);

/// Ordner wählen oder neu anlegen. '-' = aus dem Ordner nehmen.
Future<String?> _pickFolder(BuildContext context, List<String> folders, String? current, {String? title, bool topLevel = false}) =>
    showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title ?? tr('In Ordner verschieben')),
        children: [
          if (topLevel)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, '-'),
              child: Row(children: [
                Icon(current == null ? Icons.check : Icons.vertical_align_top, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('Oberste Ebene'))),
              ]),
            ),
          for (final f in folders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, f),
              child: Padding(
                padding: EdgeInsets.only(left: 16.0 * ('/'.allMatches(f).length)),
                child: Row(children: [
                  Icon(f == current ? Icons.folder : Icons.folder_outlined, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(AppController.folderName(f))),
                ]),
              ),
            ),
          SimpleDialogOption(
            onPressed: () async {
              final name = await _askText(ctx, tr('Neuer Ordner'), '');
              if (ctx.mounted) Navigator.pop(ctx, name);
            },
            child: Row(children: [Icon(Icons.create_new_folder_outlined, size: 18), SizedBox(width: 10), Text(tr('Neuer Ordner …'))]),
          ),
          if (current != null && !topLevel)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, '-'),
              child: Row(children: [Icon(Icons.folder_off_outlined, size: 18), SizedBox(width: 10), Text(tr('Aus dem Ordner nehmen'))]),
            ),
        ],
      ),
    );

/// Titel eines Chats ändern (Kopfzeile, Verlauf, Menü).
Future<void> renameChatDialog(BuildContext context, Conversation conv) async {
  final app = AppScope.read(context);
  final t = await _askText(context, tr('Chat umbenennen'), tr(conv.title));
  if (t != null) await app.renameConversation(conv, t);
}

Future<String?> _askText(BuildContext context, String title, String initial) async {
  final ctrl = TextEditingController(text: initial)..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('OK')),
      ],
    ),
  );
  ctrl.dispose();
  return r == null || r.trim().isEmpty ? null : r.trim();
}

/// Menü eines Ordners (Unterordner, Verschieben, Anheften, Stil, Guardrails, Umbenennen, Auflösen).
Future<void> showFolderMenu(BuildContext context, String f, {VoidCallback? onExpand}) async {
    final app = AppScope.read(context);
    final meta = app.folderMeta(f);
    final pinned = meta['pinned'] == true;
    final r = await showSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.folder_outlined), title: Text(f.replaceAll('/', ' › '), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ListTile(leading: const Icon(Icons.create_new_folder_outlined), title: Text(tr('Unterordner anlegen …')), onTap: () => Navigator.pop(ctx, 'sub')),
          ListTile(leading: const Icon(Icons.drive_file_move_outline), title: Text(tr('Verschieben nach …')), onTap: () => Navigator.pop(ctx, 'move')),
          ListTile(
            leading: Icon(pinned ? Icons.push_pin_outlined : Icons.push_pin),
            title: Text(pinned ? tr('Lösen') : tr('Anheften')),
            onTap: () => Navigator.pop(ctx, 'pin'),
          ),
          ListTile(leading: const Icon(Icons.palette_outlined), title: Text(tr('Symbol & Farbe …')), onTap: () => Navigator.pop(ctx, 'style')),
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Guardrails …'),
            subtitle: Text(switch (meta['guard']) {
              'strict' => tr('Streng'),
              'standard' => tr('Standard'),
              'off' => tr('Aus'),
              _ => tr('wie allgemein eingestellt'),
            }),
            onTap: () => Navigator.pop(ctx, 'guard'),
          ),
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(tr('Umbenennen')), onTap: () => Navigator.pop(ctx, 'rename')),
          ListTile(
            leading: const Icon(Icons.folder_off_outlined),
            title: Text(tr('Ordner auflösen')),
            subtitle: Text(tr('Die Chats bleiben erhalten, nur ohne Ordner')),
            onTap: () => Navigator.pop(ctx, 'dissolve'),
          ),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (r) {
      case 'pin':
        await app.setFolderPinned(f, !pinned);
      case 'guard':
        final g = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(title: Text('Guardrails · ${AppController.folderName(f)}'), children: [
            for (final (v, l) in [('', tr('wie allgemein eingestellt')), ('off', tr('Aus')), ('standard', tr('Standard')), ('strict', tr('Streng'))])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, v),
                child: Row(children: [
                  Icon((meta['guard'] ?? '') == v ? Icons.radio_button_checked : Icons.radio_button_off, size: 18),
                  const SizedBox(width: 10),
                  Text(l),
                ]),
              ),
          ]),
        );
        if (g != null) await app.setFolderGuard(f, g.isEmpty ? null : g);
      case 'style':
        final s = await pickStyle(context, title: f, icon: meta['icon'] as String?, color: meta['color'] as String?);
        if (s != null) await app.setFolderStyle(f, icon: s.$1, color: s.$2);
      case 'sub':
        final t = await _askText(context, tr('Neuer Unterordner'), '');
        if (t != null) {
          await app.createFolder('$f/${t.replaceAll('/', '-')}');
          onExpand?.call();
        }
      case 'move':
        final to = await _pickFolder(context, app.chatFolders.where((x) => x != f && !x.startsWith('$f/')).toList(), AppController.folderParent(f),
            title: tr('Ordner verschieben nach'), topLevel: true);
        if (to != null) await app.moveFolder(f, to == '-' ? null : to);
      case 'rename':
        final t = await _askText(context, tr('Ordner umbenennen'), AppController.folderName(f));
        if (t != null) {
          final parent = AppController.folderParent(f);
          await app.renameFolder(f, parent == null ? t.replaceAll('/', '-') : '$parent/${t.replaceAll('/', '-')}');
        }
      case 'dissolve':
        await app.dissolveFolder(f);
    }
}

/// Neuen Ordner anlegen (oberste Ebene). Gibt den Namen zurück.
Future<String?> createFolderDialog(BuildContext context) async {
  final t = await _askText(context, tr('Neuer Ordner'), '');
  if (t == null || !context.mounted) return null;
  final name = t.replaceAll('/', '-');
  await AppScope.read(context).createFolder(name);
  return name;
}

/// Ordner in der Chat-Liste (aufklappbar) – mit Symbol, Farbe, Anheften.
class _FolderGroup extends StatefulWidget {
  const _FolderGroup({
    super.key,
    required this.name,
    required this.meta,
    required this.count,
    required this.open,
    required this.onToggle,
    required this.children,
    this.onExpand,
    this.hint = ChatHint.none,
  });
  final ChatHint hint;
  final VoidCallback? onExpand;
  final String name;
  final Map<String, dynamic> meta;
  final int count;
  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  State<_FolderGroup> createState() => _FolderGroupState();
}

class _FolderGroupState extends State<_FolderGroup> {
  bool _hover = false;

  Future<void> _menu(BuildContext context) => showFolderMenu(context, widget.name, onExpand: widget.onExpand);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final open = widget.open;
    final icon = widget.meta['icon'] as String?;
    final color = widget.meta['color'] as String?;
    final tint = tagColor(color);
    final mark = styleMark(context, icon: icon, color: color, size: 17) ??
        Icon(open ? Icons.folder_open_outlined : Icons.folder_outlined, size: 17, color: c.muted);
    final app = AppScope.read(context);
    final f = widget.name;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DragTarget<_Drag>(
        onWillAcceptWithDetails: (d) {
          final x = d.data;
          final ok = x.chat != null
              ? app.conversations.any((c) => c.id == x.chat && c.folder != f)
              : (x.folder != null && x.folder != f && !f.startsWith('${x.folder}/') && AppController.folderParent(x.folder!) != f);
          if (ok) widget.onExpand?.call();
          return ok;
        },
        onAcceptWithDetails: (d) async {
          final x = d.data;
          if (x.chat != null) {
            final conv = app.conversations.where((c) => c.id == x.chat).firstOrNull;
            if (conv != null) await app.setFolder(conv, f);
          } else if (x.folder != null) {
            await app.moveFolder(x.folder!, f);
          }
        },
        builder: (context, cand, _) => Container(
          decoration: cand.isEmpty
              ? null
              : BoxDecoration(color: c.mintSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.mint, width: 1.5)),
          child: _draggable(context, _Drag(folder: f), AppController.folderName(f), MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onToggle,
          onLongPress: () => _menu(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 3, 4, 3),
            child: Row(children: [
              // nur Farbe ohne Symbol: Ordner-Symbol in der Farbe
              if (icon == null && tint != null) Icon(open ? Icons.folder_open : Icons.folder, size: 17, color: tint) else mark,
              const SizedBox(width: 10),
              Expanded(
                child: Text(AppController.folderName(widget.name),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
              ),
              // zugeklappt: Hinweis des zuletzt aktiven Chats darin
              if (!open && widget.hint != ChatHint.none) ...[HintMark(widget.hint), const SizedBox(width: 8)],
              MonoText('${widget.count}', size: 11, color: c.faint),
              IconButton(
                tooltip: tr('Ordner-Menü'),
                visualDensity: VisualDensity.compact,
                iconSize: 17,
                icon: Icon(Icons.more_horiz, color: _hover ? null : c.faint.withValues(alpha: 0.6)),
                onPressed: () => _menu(context),
              ),
              Icon(open ? Icons.expand_less : Icons.expand_more, size: 17, color: c.faint),
            ]),
          ),
        ),
      )),
        ),
      ),
      if (open)
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Container(
            decoration: tint == null ? null : BoxDecoration(border: Border(left: BorderSide(color: tint.withValues(alpha: 0.5), width: 2))),
            padding: EdgeInsets.only(left: tint == null ? 0 : 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
          ),
        ),
    ]);
  }
}


/// Bewegter Hinweis neben einem Chat oder Ordner: läuft, wartet auf dich, Rückfrage, neue Antwort, Fehler.
class HintMark extends StatefulWidget {
  const HintMark(this.hint, {super.key});
  final ChatHint hint;

  @override
  State<HintMark> createState() => _HintMarkState();
}

class _HintMarkState extends State<HintMark> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  bool get _moves => widget.hint == ChatHint.action || widget.hint == ChatHint.question || widget.hint == ChatHint.answer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HintMark old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_moves && !still) {
      if (!_a.isAnimating) _a.repeat(reverse: true);
    } else {
      _a.stop();
      _a.value = 1;
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (IconData icon, Color color, String tip) = switch (widget.hint) {
      ChatHint.running => (Icons.autorenew, c.muted, tr('Antwort läuft')),
      ChatHint.queued => (Icons.hourglass_empty, c.faint, tr('Wartet, bis die laufende Antwort fertig ist')),
      ChatHint.action => (Icons.touch_app_outlined, c.amber, tr('Wartet auf dich')),
      ChatHint.question => (Icons.help_outline, c.amber, tr('Rückfrage an dich')),
      ChatHint.answer => (Icons.mark_chat_unread_outlined, c.mint, tr('Neue Antwort')),
      ChatHint.error => (Icons.error_outline, Theme.of(context).colorScheme.error, tr('Fehler in der letzten Antwort')),
      ChatHint.none => (Icons.circle, Colors.transparent, ''),
    };
    if (widget.hint == ChatHint.none) return const SizedBox.shrink();
    if (widget.hint == ChatHint.running) {
      return Tooltip(message: tip, child: const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2)));
    }
    // „Wartet auf dich“ pulsiert deutlich, eine neue Antwort nur sanft
    final strong = widget.hint != ChatHint.answer;
    return Tooltip(
      message: tip,
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, child) {
          final t = Curves.easeInOut.transform(_a.value);
          return Opacity(
            opacity: (strong ? 0.55 : 0.7) + (strong ? 0.45 : 0.3) * t,
            child: Transform.scale(scale: strong ? 0.86 + 0.24 * t : 0.95 + 0.08 * t, child: child),
          );
        },
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

/// Aufklappbare Gruppen-Überschrift im Seitenmenü.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.open, this.onTap, this.count, this.dot});
  final String label;
  final bool open;
  final VoidCallback? onTap;
  final String? count;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          child: Row(children: [
            Text(label.toUpperCase(),
                style: TextStyle(fontSize: 11, letterSpacing: 0.9, fontWeight: FontWeight.w600, color: c.faint)),
            if (dot != null && !open) ...[
              const SizedBox(width: 8),
              Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            ],
            const Spacer(),
            if (count != null) MonoText(count!, size: 11, color: c.faint),
            if (onTap != null) Icon(open ? Icons.expand_less : Icons.expand_more, size: 18, color: c.faint),
          ]),
        ),
      ),
    );
  }
}


/// Was gezogen wird: ein Chat oder ein Ordner
class _Drag {
  const _Drag({this.chat, this.folder});
  final String? chat;
  final String? folder;
}

bool get _touch => Platform.isAndroid || Platform.isIOS;

/// Läuft gerade ein Ziehen? (zeigt die Ablagefläche „oberste Ebene“)
final _dragging = ValueNotifier<bool>(false);

/// Ziehbar machen: am Mac sofort mit der Maus, am Handy seitlich ziehen (senkrecht bleibt Scrollen)
Widget _draggable(BuildContext context, _Drag data, String label, Widget child) {
  final c = AppColors.of(context);
  final feedback = Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.mint),
        boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(data.folder != null ? Icons.folder_outlined : Icons.chat_bubble_outline, size: 16, color: c.mint),
        const SizedBox(width: 8),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
    ),
  );
  return Draggable<_Drag>(
    data: data,
    affinity: _touch ? Axis.horizontal : null,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: feedback,
    childWhenDragging: Opacity(opacity: 0.4, child: child),
    onDragStarted: () => _dragging.value = true,
    onDragEnd: (_) => _dragging.value = false,
    onDraggableCanceled: (_, __) => _dragging.value = false,
    child: child,
  );
}

/// Ablagefläche unter den Ordnern: Chat aus dem Ordner nehmen bzw. Ordner auf die oberste Ebene
class _TopDrop extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final c = AppColors.of(context);
    return DragTarget<_Drag>(
      onWillAcceptWithDetails: (d) =>
          d.data.chat != null ? app.conversations.any((x) => x.id == d.data.chat && x.folder != null) : (d.data.folder?.contains('/') ?? false),
      onAcceptWithDetails: (d) async {
        if (d.data.chat != null) {
          final conv = app.conversations.where((x) => x.id == d.data.chat).firstOrNull;
          if (conv != null) await app.setFolder(conv, null);
        } else if (d.data.folder != null) {
          await app.moveFolder(d.data.folder!, null);
        }
      },
      builder: (context, cand, _) => ValueListenableBuilder<bool>(
        valueListenable: _dragging,
        builder: (context, dragging, _) => !dragging
          ? const SizedBox(height: 6)
          : Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: cand.isEmpty ? Colors.transparent : c.mintSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.mint.withValues(alpha: cand.isEmpty ? 0.4 : 1))),
              child: Row(children: [
                Icon(Icons.vertical_align_top, size: 16, color: c.mint),
                const SizedBox(width: 8),
                Text(tr('Hier ablegen: oberste Ebene'), style: TextStyle(color: c.mint, fontWeight: FontWeight.w600, fontSize: 13)),
              ]),
            ),
      ),
    );
  }
}


/// Chat teilen: als Text kopieren oder als Datei (Markdown/PDF) an andere Apps geben.
Future<void> shareConversation(BuildContext context, AppController app, Conversation conv) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          title: Text(tr('Chat teilen')),
          subtitle: Text(conv.private
              ? tr('Achtung: Das ist ein privater Chat. Geteilt wird der ganze Verlauf im Klartext.')
              : tr('Geteilt werden Fragen, Antworten und Links – keine Denkschritte, keine Anhänge.')),
        ),
        ListTile(leading: const Icon(Icons.copy_outlined), title: Text(tr('Als Text kopieren')), onTap: () => Navigator.pop(ctx, 'copy')),
        ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(tr('Als PDF teilen')), onTap: () => Navigator.pop(ctx, 'pdf')),
        ListTile(leading: const Icon(Icons.description_outlined), title: Text(tr('Als Markdown-Datei teilen')), onTap: () => Navigator.pop(ctx, 'md')),
        const Divider(height: 8),
        if (!conv.private)
          ListTile(
            leading: const Icon(Icons.link),
            title: Text(tr('Verschlüsselten Web-Link erstellen')),
            subtitle: Text(app.sync.canShare
                ? tr('Liegt verschlüsselt auf deinem Server; öffnen nur mit Link und Code')
                : tr('Braucht die Anmeldung mit SSO (Konto, Daten & Abgleich)')),
            enabled: app.sync.canShare,
            onTap: () => Navigator.pop(ctx, 'web'),
          ),
        ListTile(leading: const Icon(Icons.list_alt), title: Text(tr('Meine geteilten Links …')), enabled: app.sync.canShare, onTap: () => Navigator.pop(ctx, 'links')),
      ]),
    ),
  );
  if (how == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (how == 'links') return showWebShares(context, app);
  if (how == 'web') return _shareToWeb(context, app, conv);
  try {
    if (how == 'copy') {
      await Clipboard.setData(ClipboardData(text: app.conversationMarkdown(conv)));
      messenger.showSnackBar(SnackBar(content: Text(tr('Chat in die Zwischenablage kopiert.'))));
      return;
    }
    final f = await app.exportConversation(conv, pdf: how == 'pdf');
    await NativeFiles.share(f.path);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('${tr('Teilen fehlgeschlagen')}: $e')));
  }
}


String _dateOf(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '' : '${d.day}.${d.month}.${d.year}';
}

/// Web-Link: Laufzeit wählen, verschlüsselt hochladen, Link und Code getrennt zum Kopieren zeigen.
Future<void> _shareToWeb(BuildContext context, AppController app, Conversation conv) async {
  var days = 7;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(tr('Verschlüsselten Web-Link erstellen')),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Belvin verschlüsselt den Chat auf diesem Gerät und legt ihn auf deinen Server. Lesen kann ihn nur, wer den Link UND den Code hat – der Server selbst nicht.'),
                style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 14),
            Text(tr('Link gilt'), style: Theme.of(ctx).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final (d, l) in [(1, tr('1 Tag')), (7, tr('7 Tage')), (30, tr('30 Tage')), (365, tr('1 Jahr'))])
                ChoiceChip(label: Text(l), selected: days == d, onSelected: (_) => setState(() => days = d)),
            ]),
            const SizedBox(height: 10),
            Text(tr('Du kannst den Link jederzeit unter „Meine geteilten Links“ löschen. Späteres im Chat wird nicht mitgeteilt.'),
                style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Link erstellen'))),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(content: Text(tr('Verschlüssele und lade hoch …')), duration: const Duration(seconds: 20)));
  try {
    final r = await app.shareConversationToWeb(conv, days: days);
    messenger.hideCurrentSnackBar();
    if (!context.mounted) return;
    await _showShareResult(context, title: conv.title, link: r.link, code: r.code, expires: _dateOf(r.expires.toIso8601String()));
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text('${tr('Teilen fehlgeschlagen')}: ${'$e'.replaceFirst('Exception: ', '')}')));
  }
}

Future<void> _showShareResult(BuildContext context, {required String title, required String link, required String code, required String expires}) =>
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        Widget row(String label, String value, String copied) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: t.labelMedium),
                    SelectableText(value, maxLines: 2, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                  ]),
                ),
                IconButton(
                  tooltip: tr('Kopieren'),
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: value));
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(copied), duration: const Duration(seconds: 2)));
                  },
                ),
              ]),
            );
        return AlertDialog(
          title: Text(title.trim().isEmpty ? tr('Geteilter Chat') : title, maxLines: 1, overflow: TextOverflow.ellipsis),
          content: SizedBox(
            width: 480,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Schick Link und Code am besten auf zwei verschiedenen Wegen (z. B. Link per Mail, Code per Nachricht).'), style: t.bodySmall),
              row(tr('Link'), link, tr('Link kopiert.')),
              row(tr('Code'), code, tr('Code kopiert.')),
              if (expires.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text('${tr('Gilt bis')} $expires', style: t.bodySmall)),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Fertig')))],
        );
      },
    );

/// Liste der eigenen Web-Links: ansehen (Link/Code erneut zeigen) und löschen.
Future<void> showWebShares(BuildContext context, AppController app) async {
  String? error;
  try {
    await app.refreshWebShares();
  } catch (e) {
    error = '$e'.replaceFirst('Exception: ', '');
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final t = Theme.of(ctx).textTheme;
        final list = app.webShares;
        return AlertDialog(
          title: Text(tr('Meine geteilten Links')),
          content: SizedBox(
            width: 520,
            child: list.isEmpty
                ? Text(error ?? tr('Du hast gerade keine Chats per Link geteilt.'))
                : SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: t.bodySmall?.copyWith(color: Theme.of(ctx).colorScheme.error))),
                      for (final w in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.link),
                          title: Text('${w['title'] ?? ''}'.trim().isEmpty ? tr('Von einem anderen Gerät geteilt') : '${w['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${tr('seit')} ${_dateOf(w['created'])} · ${tr('gilt bis')} ${_dateOf(w['expires'])}${w['views'] == null ? '' : ' · ${w['views']} ${tr('Aufrufe')}'}'),
                          onTap: w['link'] == null
                              ? null
                              : () => _showShareResult(ctx,
                                  title: '${w['title'] ?? ''}', link: '${w['link']}', code: ChatShareCode.show('${w['code'] ?? ''}'), expires: _dateOf(w['expires'])),
                          trailing: IconButton(
                            tooltip: tr('Link löschen'),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (!await askDelete(ctx, '${w['title'] ?? ''}', detail: 'Der Link funktioniert dann für niemanden mehr.')) return;
                              try {
                                await app.deleteWebShare('${w['id']}');
                              } catch (e) {
                                error = '$e'.replaceFirst('Exception: ', '');
                              }
                              setState(() {});
                            },
                          ),
                        ),
                    ]),
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Schließen')))],
        );
      },
    ),
  );
}

class ChatShareCode {
  static String show(String code) => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;
}
