// Benachrichtigungen & To-dos: alles, was auf dich wartet (Freigaben, Begleitungen, Erinnerungen, Gedächtnis),
// dazu alle Meldungen nach Art (Aktion, Warnung, Erinnerung, Ergebnis, Info) – nichts geht verloren.

import 'package:flutter/material.dart';
import 'history_page.dart' show HistoryPage;

import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/guide.dart';
import '../state/notifications.dart';
import 'nav.dart';
import 'notify_style.dart';
import 'team_page.dart' show openTeam;
import 'quick_sheet.dart' show snoozeChoices, snoozeTime;
import 'change_view.dart' show confirmChange;
import 'theme.dart';
import 'update_page.dart' show openUpdates;
import 'quick_nav.dart';
import '../l10n.dart';

/// Benachrichtigungen und Verlauf unter der Glocke – zwei Reiter, wischen wechselt.
class InboxHub extends StatelessWidget {
  const InboxHub({super.key, this.tab = 0, this.historyKind});
  final int tab;
  final String? historyKind;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: tab,
        child: TabBarView(children: [const InboxPage(inHub: true), HistoryPage(kind: historyKind, inHub: true)]),
      );
}

/// Die Reiter oben in beiden Seiten.
class HubTabs extends StatelessWidget implements PreferredSizeWidget {
  const HubTabs({super.key});
  @override
  Size get preferredSize => const Size.fromHeight(46);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = app.notifier.unread + app.todoCount + (app.updateId == null ? 0 : 1);
    return TabBar(tabs: [
      Tab(
          height: 46,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.notifications_none, size: 18),
            const SizedBox(width: 6),
            Text(tr('Benachrichtigungen')),
            if (n > 0) ...[const SizedBox(width: 6), Badge(label: Text('$n'))],
          ])),
      Tab(
          height: 46,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.manage_search, size: 18),
            const SizedBox(width: 6),
            Text(tr('Verlauf')),
          ])),
    ]);
  }
}

class InboxPage extends StatefulWidget {
  const InboxPage({super.key, this.inHub = false});
  final bool inHub;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  NotifyKind? _filter;
  bool _unreadOnly = false;
  bool _archive = false;
  bool _synced = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = app.notifier;
    // Beim Öffnen einmal abgleichen: was auf einem anderen Gerät erledigt oder gelesen wurde, stimmt dann auch hier
    if (!_synced) {
      _synced = true;
      app.syncInboxNow();
    }
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        final all = [
          for (final i in n.items)
            if (i.kind != NotifyKind.ruhig &&
                i.archived == _archive &&
                (_filter == null || i.kind == _filter) &&
                (!_unreadOnly || !i.read || i.waiting))
              i
        ];
        final waiting = all.where((i) => i.waiting).toList();
        final planned = all.where((i) => i.planned).toList()..sort((a, b) => a.due!.compareTo(b.due!));
        final now = DateTime.now();
        bool today(InboxItem i) => i.at.year == now.year && i.at.month == now.month && i.at.day == now.day;
        final rest = _archive ? all : all.where((i) => !i.waiting && !i.planned).toList();
        final todayList = rest.where(today).toList();
        final older = rest.where((i) => !today(i)).toList();

        Widget section(String title, List<InboxItem> list) => list.isEmpty
            ? const SizedBox.shrink()
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionLabel(title, padding: const EdgeInsets.fromLTRB(4, 14, 4, 6)),
                for (final i in list) _ItemTile(item: i),
              ]);

        Widget chip(String label, bool selected, VoidCallback onTap, {IconData? icon, Color? color, Color? soft}) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                avatar: icon == null ? null : Icon(icon, size: 16, color: color),
                label: Text(label),
                selected: selected,
                showCheckmark: false,
                selectedColor: soft,
                onSelected: (_) => onTap(),
              ),
            );

        return Scaffold(
          appBar: JAppBar(
            bottom: widget.inHub && !_archive ? const HubTabs() : null,
            title: Text(_archive ? tr('Archiv') : (widget.inHub ? tr('Benachrichtigungen & Verlauf') : tr('Benachrichtigungen'))),
            leading: _archive ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _archive = false)) : null,
            actions: [
              if (!_archive)
                IconButton(tooltip: tr('Alle als gelesen markieren'), icon: const Icon(Icons.done_all), onPressed: n.unread == 0 ? null : n.markAllRead),
              PopupMenuButton<String>(
                tooltip: tr('Mehr'),
                onSelected: (v) {
                  switch (v) {
                    case 'unread':
                      n.markAllUnread();
                    case 'read':
                      n.markAllRead();
                    case 'archiveRead':
                      n.archiveRead();
                    case 'archive':
                      setState(() => _archive = true);
                    case 'clearArchive':
                      n.clearArchive();
                  }
                },
                itemBuilder: (_) => [
                  if (!_archive) ...[
                    PopupMenuItem(value: 'read', child: ListTile(leading: Icon(Icons.mark_email_read_outlined), title: Text(tr('Alle als gelesen')))),
                    PopupMenuItem(value: 'unread', child: ListTile(leading: Icon(Icons.mark_email_unread_outlined), title: Text(tr('Alle als ungelesen')))),
                    PopupMenuItem(value: 'archiveRead', child: ListTile(leading: Icon(Icons.archive_outlined), title: Text(tr('Gelesene archivieren')))),
                    PopupMenuItem(
                        value: 'archive',
                        child: ListTile(
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text('Archiv (${n.items.where((i) => i.archived).length})'))),
                  ] else
                    PopupMenuItem(value: 'clearArchive', child: ListTile(leading: Icon(Icons.delete_outline), title: Text(tr('Archiv leeren')))),
                ],
              ),
            ],
          ),
          body: ListView(padding: EdgeInsets.fromLTRB(Ui.sidePad(context), 8, Ui.sidePad(context), 24), children: [
            if (!_archive)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  [
                    if (app.openCount > 0) '${app.openCount} offen',
                    '${n.unread} ungelesen',
                  ].join(' · '),
                  style: t.labelMedium?.copyWith(color: c.muted),
                ),
              ),
            // Neue Version: hier steht sie und von hier geht es gleich zum Update
            if (!_archive && app.updates.available.value != null) UpdateNotice(app: app),
            // Ergebnisse (was von selbst lief) gehören hierher – oben als eigene Zeile
            if (!_archive)
              Card(
                margin: const EdgeInsets.only(bottom: 10, top: 4),
                child: ListTile(
                  leading: Icon(Icons.inbox_outlined, color: app.feedUnread > 0 ? c.violet : c.muted),
                  title: Text(tr('Ergebnisse'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(app.feedUnread > 0 ? '${app.feedUnread} ${tr('neue Ergebnisse')}' : tr('Was Belvin von selbst erledigt hat')),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (app.feedUnread > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: c.violet, borderRadius: BorderRadius.circular(10)),
                        child: Text('${app.feedUnread}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF16261F))),
                      ),
                    const Icon(Icons.chevron_right),
                  ]),
                  onTap: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    app.openFeed();
                    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
                  },
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                chip(tr('Alle'), _filter == null && !_unreadOnly, () => setState(() {
                      _filter = null;
                      _unreadOnly = false;
                    })),
                chip(tr('Ungelesen'), _unreadOnly, () => setState(() => _unreadOnly = !_unreadOnly), icon: Icons.markunread_outlined),
                for (final k in NotifyKind.values.where((k) => k != NotifyKind.ruhig))
                  chip(k.label, _filter == k, () => setState(() => _filter = _filter == k ? null : k),
                      icon: k.icon, color: k.colors(context).$1, soft: k.colors(context).$2),
              ]),
            ),
            if (all.isEmpty && (_archive || app.openCount == 0))
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(children: [
                  Icon(_archive ? Icons.inventory_2_outlined : Icons.notifications_none, size: 44, color: c.faint),
                  const SizedBox(height: 10),
                  Text(_archive ? tr('Archiv ist leer') : (_unreadOnly ? tr('Alles gelesen') : tr('Keine Benachrichtigungen')), style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                      _archive
                          ? tr('Archivierte Meldungen bleiben 180 Tage und lassen sich wiederherstellen.')
                          : tr('Hier landet alles, was Belvin dir meldet – auch wenn du den Push weggewischt hast. Nichts verschwindet von selbst.'),
                      textAlign: TextAlign.center,
                      style: t.bodySmall?.copyWith(color: c.muted)),
                ]),
              ),
            if (!_archive && (_filter == null || _filter == NotifyKind.aktion) && !_unreadOnly) _TodoSection(app: app, waiting: waiting),
            if (!_archive && (_filter != null && _filter != NotifyKind.aktion || _unreadOnly)) section(tr('Wartet auf dich'), waiting),
            if (!_archive) section(tr('Geplant'), planned),
            section(tr('Heute'), todayList),
            section(_archive ? tr('Älter') : tr('Früher'), older),
            if (!_archive && all.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(tr('Wischen: nach rechts = gelesen/ungelesen, nach links = archivieren. ⋮ für mehr.'),
                    textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: c.faint)),
              ),
          ]),
        );
      },
    );
  }
}

/// Gelbe Karte oben in den Benachrichtigungen: Eine neue Version liegt bereit.
class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final info = app.updates.available.value!;
    // „1.251.0: Mac im neuen Design …“ – die Versionsnummer steht schon im Titel
    final what = info.notes.split('\n').first.replaceFirst(RegExp(r'^[\d.]+:\s*'), '').trim();
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 10),
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
      decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tr('Neue Version')} ${info.version}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onCall)),
            if (what.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(what, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.35, color: AppColors.onCall)),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.onCall, foregroundColor: Colors.white, minimumSize: const Size(0, 46), shape: const StadiumBorder()),
          onPressed: () => openUpdates(context),
          child: Text(tr('Zum Update')),
        ),
      ]),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item});
  final InboxItem item;

  String _time(DateTime t) {
    final now = DateTime.now();
    final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return hm;
    return '${t.day}.${t.month}. $hm';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final n = app.notifier;
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final (fg, _) = item.kind.colors(context);
    return Dismissible(
      key: ValueKey('${item.id}-${item.read}-${item.archived}'),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: c.blueSoft,
        child: Icon(item.read ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined, color: c.blue),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: c.raised,
        child: Icon(item.archived ? Icons.unarchive_outlined : Icons.archive_outlined, color: c.muted),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          n.toggleRead(item); // bleibt in der Liste
          return false;
        }
        if (item.archived) {
          n.restore(item);
        } else {
          n.archive(item);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Archiviert: ${item.title}'),
            action: SnackBarAction(label: tr('Rückgängig'), onPressed: () => n.restore(item)),
          ));
        }
        return true;
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? Ui.rCard : Ui.r),
          border: AppColors.isSoft(context) ? null : Border(left: BorderSide(color: fg, width: 4), top: BorderSide(color: c.border), right: BorderSide(color: c.border), bottom: BorderSide(color: c.border)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? Ui.rCard : Ui.r),
          onTap: () {
            n.markRead(item);
            final target = item.target;
            if (target != null) {
              _leave(context);
              app.openConversationById(target);
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NotifyBadge(item.kind),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    NotifyChip(item.kind),
                    const SizedBox(width: 6),
                    Text(item.planned ? 'um ${_time(item.due!)}' : _time(item.at), style: t.labelSmall?.copyWith(color: c.muted)),
                    const Spacer(),
                    if (!item.read) Container(width: 8, height: 8, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
                    SizedBox(
                      width: 32,
                      height: 24,
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        tooltip: tr('Aktionen'),
                        icon: Icon(Icons.more_vert, size: 18, color: c.muted),
                        onSelected: (v) {
                          switch (v) {
                            case 'open':
                              n.markRead(item);
                              _leave(context);
                              app.openConversationById(item.target!);
                            case 'read':
                              n.toggleRead(item);
                            case 'done':
                              n.markDone(item);
                            case 'snooze':
                              n.snooze(item, const Duration(hours: 1));
                            case 'archive':
                              item.archived ? n.restore(item) : n.archive(item);
                            case 'delete':
                              n.remove(item);
                          }
                        },
                        itemBuilder: (_) => [
                          if (item.target != null)
                            PopupMenuItem(value: 'open', child: ListTile(leading: Icon(Icons.open_in_new), title: Text(tr('Öffnen')))),
                          PopupMenuItem(
                              value: 'read',
                              child: ListTile(
                                  leading: Icon(item.read ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined),
                                  title: Text(item.read ? tr('Als ungelesen markieren') : tr('Als gelesen markieren')))),
                          if (item.waiting || item.planned)
                            PopupMenuItem(value: 'done', child: ListTile(leading: Icon(Icons.check_circle_outline), title: Text(tr('Erledigt')))),
                          if (item.kind == NotifyKind.erinnerung && !item.done)
                            PopupMenuItem(value: 'snooze', child: ListTile(leading: Icon(Icons.snooze), title: Text(tr('Schlummern 1 Std')))),
                          PopupMenuItem(
                              value: 'archive',
                              child: ListTile(
                                  leading: Icon(item.archived ? Icons.unarchive_outlined : Icons.archive_outlined),
                                  title: Text(item.archived ? tr('Wiederherstellen') : tr('Archivieren')))),
                          PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text(tr('Löschen')))),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(item.title,
                      style: t.titleSmall?.copyWith(
                          fontWeight: item.read ? FontWeight.w500 : FontWeight.w700, color: item.read ? c.muted : null)),
                  if (item.body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(item.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
                  ],
                  if (item.waiting || item.planned) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (item.target != null && item.waiting)
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(backgroundColor: c.violetSoft, foregroundColor: c.violet, minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                          onPressed: () {
                            n.markRead(item);
                            _leave(context);
                            app.openConversationById(item.target!);
                          },
                          child: Text(tr('Öffnen')),
                        ),
                      // Überschneidung: den Vorschlag gleich hier ansehen und annehmen
                      if (app.moveProposal(item) case final p?)
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(backgroundColor: c.violetSoft, foregroundColor: c.violet, minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                          onPressed: () async {
                            if (!await confirmChange(context, tr('Termin ändern?'), p.detail)) return;
                            await app.acceptMove(p.id);
                            n.markDone(item);
                          },
                          child: Text(tr('Vorschlag ansehen')),
                        ),
                      // Tippen statt schieben: Beim Schieben ist oft die ganze Karte mitgewandert
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                        onPressed: () {
                          final (done, read) = (item.done, item.read);
                          n.markDone(item);
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(
                              content: Text('${tr('Erledigt')}: ${item.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
                              action: SnackBarAction(label: tr('Rückgängig'), onPressed: () => n.undoDone(item, done: done, read: read)),
                            ));
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: Text(item.planned ? tr('Schon erledigt') : tr('Erledigt')),
                      ),
                      PopupMenuButton<Duration>(
                        tooltip: tr('Wann soll ich dich erinnern?'),
                        onSelected: (d) {
                          final (due, at, read) = (item.due, item.at, item.read);
                          n.snooze(item, d);
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(
                              content: Text('${tr('Kommt wieder:')} ${snoozeTime(DateTime.now().add(d))}'),
                              action: SnackBarAction(label: tr('Rückgängig'), onPressed: () => n.unsnooze(item, due: due, at: at, read: read)),
                            ));
                        },
                        itemBuilder: (_) => [for (final (label, d) in snoozeChoices) PopupMenuItem(value: d, child: Text(tr(label)))],
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: ShapeDecoration(shape: const StadiumBorder(), color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.14)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('Später'), style: t.labelLarge),
                            const SizedBox(width: 4),
                            const Icon(Icons.expand_more, size: 18),
                          ]),
                        ),
                      ),
                    ]),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Raus aus der Seite (Handy: zurück; Desktop: in den Chat-Bereich).
void _leave(BuildContext context) {
  final nav = context.getInheritedWidgetOfExactType<ShellNav>();
  if (nav != null && nav.embedded) {
    nav.go(AppSection.chat);
  } else {
    Navigator.of(context).maybePop();
  }
}

/// „Zu tun“: alles, was auf dich wartet – aus Chats, Begleitungen, Gedächtnis und Erinnerungen.
class _TodoSection extends StatelessWidget {
  const _TodoSection({required this.app, required this.waiting});
  final AppController app;
  final List<InboxItem> waiting;

  @override
  Widget build(BuildContext context) {
    final approvals = app.pendingApprovals;
    final guides = app.activeGuides;
    final mem = app.memory.pending.length;
    final unseen = app.watchlist.unseen;
    final total = waiting.length + approvals.length + guides.length + mem;
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    // im Schnellmenü auf später verschoben: hier steht, bis wann
    String later(String id) => switch (app.snoozedUntil(id)) { final u? => ' · ${tr('verschoben bis')} ${snoozeTime(u)}', _ => '' };
    final cards = <Widget>[
      for (final (conv, entry, i) in approvals)
        _TodoCard(
          kind: NotifyKind.aktion,
          icon: Icons.fact_check_outlined,
          title: entry.actions[i]['status'] == 'unklar' ? '${tr('Unklar, ob gesendet')}: ${_actionLabel(entry.actions[i])}' : 'Freigabe: ${_actionLabel(entry.actions[i])}',
          detail: 'Im Chat „${conv.title}“${entry.actions[i]['status'] == 'unklar' ? '' : ' – wartet auf „Ausführen“ oder „Senden“'}${later(AppController.approvalId(conv, entry, i))}',
          primary: (tr('Ansehen'), () {
            _leave(context);
            app.selectConversation(conv);
          }),
          secondary: (tr('Verwerfen'), () => app.updateAction(entry, i, {'status': 'discarded'})),
        ),
      for (final conv in guides)
        Builder(builder: (context) {
          final g = Guide.of(conv)!;
          final cur = g.current;
          return _TodoCard(
            kind: NotifyKind.aktion,
            icon: Icons.explore_outlined,
            title: 'Begleitung: ${g.goal}',
            detail: cur >= 0 ? 'Schritt ${cur + 1}/${g.steps.length}: ${g.steps[cur].text}${g.steps[cur].you ? ' (du)' : ''}${later('guide:${conv.id}')}' : '${g.note}${later('guide:${conv.id}')}',
            primary: (tr('Weitermachen'), () {
              _leave(context);
              app.selectConversation(conv);
            }),
            secondary: (tr('Beenden'), () => app.endGuide(conv)),
          );
        }),
      if (mem > 0)
        _TodoCard(
          kind: NotifyKind.aktion,
          icon: Icons.psychology_outlined,
          title: '$mem ${mem == 1 ? 'Gedächtnis-Eintrag' : 'Gedächtnis-Einträge'} bestätigen',
          detail: tr('Belvin merkt sich das erst, wenn du es bestätigst'),
          primary: (tr('Prüfen'), () => openSection(context, AppSection.knowledge)),
        ),
      for (final i in waiting) _ItemTile(item: i),
      if (unseen > 0)
        _TodoCard(
          kind: NotifyKind.info,
          icon: Icons.radar,
          title: '$unseen neue ${unseen == 1 ? 'Meldung' : 'Meldungen'} bei den Beobachtungen',
          detail: tr('Noch nicht angesehen'),
          primary: (tr('Ansehen'), () {
            // genau eine Beobachtung mit Neuem → direkt dorthin, sonst die Liste
            final items = app.watchlist.items.where((w) => w.unseen > 0).toList();
            if (items.length == 1) {
              _leave(context);
              app.openConversationById('watch:${items.first.id}');
            } else {
              openSection(context, AppSection.watch);
            }
          }),
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(tr('Zu tun'), padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (total > 0) Text('$total offen', style: t.labelSmall?.copyWith(color: c.violet)),
            TextButton(onPressed: () => openTeam(context), child: Text('${tr('Team & Freigaben')} ›')),
          ])),
      ...cards,
    ]);
  }

  static String _actionLabel(Map<String, String> a) => switch (a['type']) {
        'app' => a['body'] ?? tr('App-Aktion'),
        'email' => 'E-Mail an ${a['name']?.isNotEmpty == true ? a['name'] : a['to'] ?? ''}',
        'whatsapp' => 'WhatsApp an ${a['name']?.isNotEmpty == true ? a['name'] : a['to'] ?? ''}',
        _ => a['body'] ?? a['subject'] ?? a['type'] ?? tr('Aktion'),
      };
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({required this.kind, required this.icon, required this.title, required this.detail, required this.primary, this.secondary});
  final NotifyKind kind;
  final IconData icon;
  final String title, detail;
  final (String, VoidCallback) primary;
  final (String, VoidCallback)? secondary;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final (fg, bg) = kind.colors(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? Ui.rCard : Ui.r),
        border: AppColors.isSoft(context) ? null : Border(left: BorderSide(color: fg, width: 4), top: BorderSide(color: c.border), right: BorderSide(color: c.border), bottom: BorderSide(color: c.border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Icon(icon, size: 20, color: fg)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            NotifyChip(kind),
            const SizedBox(height: 4),
            Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
            ],
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              FilledButton.tonal(
                style: FilledButton.styleFrom(backgroundColor: bg, foregroundColor: fg, visualDensity: VisualDensity.compact),
                onPressed: primary.$2,
                child: Text(primary.$1),
              ),
              if (secondary != null) TextButton(onPressed: secondary!.$2, child: Text(secondary!.$1)),
            ]),
          ]),
        ),
      ]),
    );
  }
}
