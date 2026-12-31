// Dashboard: alles, was wartet, läuft oder neu ist – mit Herkunft und den passenden Knöpfen direkt auf der Karte.
// Antworten, freigeben, verschieben und beenden geht hier, ohne den Chat zu öffnen.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/board.dart';
import '../state/guide.dart';
import '../state/notifications.dart';
import 'chat_view.dart' show ActionCard;
import 'nav.dart';
import 'quick_sheet.dart' show snoozeChoices, snoozeTime;
import 'team_page.dart' show TeamPage;
import 'theme.dart';
import 'today_view.dart';
import 'update_page.dart' show openUpdates;

(IconData, String) boardFromLabel(BoardFrom f, [String name = '']) {
  final (icon, label) = switch (f) {
    BoardFrom.chat => (Icons.chat_bubble_outline, tr('Chat')),
    BoardFrom.agent => (Icons.auto_awesome_outlined, tr('Agent')),
    BoardFrom.skill => (Icons.bolt_outlined, tr('Skill')),
    BoardFrom.team => (Icons.groups_outlined, tr('Team')),
    BoardFrom.auto => (Icons.schedule, tr('Automatisch')),
    BoardFrom.flow => (Icons.account_tree_outlined, tr('Ablauf')),
    BoardFrom.watch => (Icons.radar, tr('Beobachtung')),
    BoardFrom.web => (Icons.travel_explore, tr('Web-Auftrag')),
    BoardFrom.voice => (Icons.graphic_eq, tr('Gespräch')),
    BoardFrom.extern => (Icons.cable, tr('Extern')),
    BoardFrom.guide => (Icons.explore_outlined, tr('Begleitung')),
    BoardFrom.reminder => (Icons.alarm, tr('Erinnerung')),
    BoardFrom.memory => (Icons.psychology_outlined, tr('Gedächtnis')),
    BoardFrom.update => (Icons.system_update_alt, tr('Update')),
  };
  return (icon, name.isEmpty ? label : '$label · ${tr(name)}');
}

enum BoardGroup { need, work, fresh }

class BoardItem {
  const BoardItem({
    required this.id,
    required this.group,
    required this.from,
    this.fromName = '',
    required this.state,
    required this.title,
    this.sub = '',
    required this.open,
    this.main,
    this.quick = const [],
    this.reply,
    this.approval,
    this.snooze,
    this.drop,
    this.conv,
    this.error = false,
    this.busy = false,
  });
  final String id;
  final BoardGroup group;
  final BoardFrom from;
  final String fromName;

  /// Was ansteht: „Freigabe offen“, „Rückfrage“, „Läuft“ …
  final String state;
  final String title, sub;
  final void Function(BuildContext) open;

  /// Hauptknopf, der gleich etwas tut (null = Antworten, Freigeben oder Ansehen).
  final (String, void Function(BuildContext))? main;

  /// Antworten mit einem Tipp („Ja“, „Nein“).
  final List<(String, VoidCallback)> quick;

  /// In diese Sache kann direkt geantwortet werden.
  final Conversation? reply;

  /// Offene Freigabe: Entwurf mit Senden, Bearbeiten, Verwerfen klappt auf der Karte auf.
  final (ChatEntry, int)? approval;

  /// Verschieben; liefert „Rückgängig“.
  final VoidCallback Function(Duration)? snooze;

  /// Loswerden: (Knopf, Meldung danach, was passiert – liefert „Rückgängig“ oder null).
  final (String, String, VoidCallback? Function())? drop;
  final Conversation? conv;
  final bool error, busy;
}

/// Alles, was auf dem Dashboard steht: Wartendes zuerst, dann Laufendes, dann Neues.
List<BoardItem> boardItems(AppController app) {
  void go(BuildContext context, Conversation x) {
    app.selectConversation(x);
    // Mac: falls gerade ein anderer Bereich offen ist, zurück zur Sache
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  }

  VoidCallback Function(Duration) later(String id, String kind, String title) => (d) {
        app.snoozeThing(id, kind, title, d);
        return () => app.unsnoozeThing(id);
      };
  final need = <(DateTime, BoardItem)>[], failed = <(DateTime, BoardItem)>[], work = <(DateTime, BoardItem)>[], fresh = <(DateTime, BoardItem)>[];

  // ---- Freigaben, jede für sich
  final withApproval = <String>{};
  for (final (conv, entry, i) in app.pendingApprovals) {
    withApproval.add(conv.id);
    final id = AppController.approvalId(conv, entry, i);
    if (app.thingSnoozed(id)) continue;
    final locked = app.isLocked(conv);
    final a = entry.actions[i];
    final (from, name) = boardFrom(conv, entry: entry);
    final title = locked ? tr('Privater Chat') : TeamPage.actionLabel(a);
    need.add((
      entry.time,
      BoardItem(
        id: id,
        group: BoardGroup.need,
        from: from,
        fromName: name,
        state: tr(a['status'] == 'unklar' ? 'Unklar, ob gesendet' : 'Freigabe offen'),
        title: title,
        sub: locked
            ? ''
            : [
                if ((a['subject'] ?? '').isNotEmpty) a['subject']!,
                if ((a['body'] ?? '').isNotEmpty && a['type'] != 'app') a['body']!.replaceAll(RegExp(r'\s+'), ' ').trim() else boardTitle(tr(conv.title)),
              ].join(' · '),
        open: (ctx) => go(ctx, conv),
        approval: locked ? null : (entry, i),
        snooze: later(id, tr('Freigabe offen'), title),
        drop: locked
            ? null
            : (
                tr('Verwerfen'),
                tr('Verworfen'),
                () {
                  final before = a['status'] ?? 'pending';
                  app.updateAction(entry, i, {'status': 'discarded'});
                  return () => app.updateAction(entry, i, {'status': before});
                }
              ),
      )
    ));
  }

  // ---- Sachen
  for (final x in app.conversations) {
    if (AppController.isRoutineChat(x) || withApproval.contains(x.id) || app.convSnoozed(x)) continue;
    final h = app.hintFor(x);
    if (h == ChatHint.none) continue;
    final locked = app.isLocked(x);
    final (from, raw) = boardFrom(x);
    final name = from == BoardFrom.skill ? (app.skills.byCommand(raw)?.name ?? raw) : raw;
    final title = locked ? tr('Privater Chat') : boardTitle(tr(x.title));
    final last = x.entries.lastOrNull;
    final text = last?.text ?? '';
    final canReply = !locked && app.canChat;
    final id = 'mood:${x.id}:board';
    (String, String, VoidCallback? Function()) seen(String label, String done) => (label, done, () => app.archiveFromBoard(x));
    switch (h) {
      case ChatHint.running || ChatHint.queued:
        final mine = app.running && app.runningConvId == x.id;
        work.add((
          x.updated,
          BoardItem(
            id: id,
            group: BoardGroup.work,
            from: from,
            fromName: name,
            state: h == ChatHint.queued ? tr('Kommt gleich dran') : tr('Läuft'),
            title: title,
            sub: locked ? '' : TodayPanel.stepLine(x),
            open: (ctx) => go(ctx, x),
            busy: h == ChatHint.running,
            conv: x,
            drop: mine
                ? (
                    tr('Abbrechen'),
                    tr('Abgebrochen'),
                    () {
                      app.stop();
                      return null;
                    }
                  )
                : null,
          )
        ));
      case ChatHint.action when x.guide?['state'] == 'aktiv':
        final g = Guide.of(x)!;
        final cur = g.current;
        final gid = 'guide:${x.id}';
        need.add((
          x.updated,
          BoardItem(
            id: gid,
            group: BoardGroup.need,
            from: BoardFrom.guide,
            state: cur >= 0 && g.steps[cur].you ? tr('Du bist dran') : tr('Angefangen'),
            title: locked ? tr('Privater Chat') : g.goal,
            sub: locked
                ? ''
                : cur >= 0
                    ? '${tr('Schritt')} ${cur + 1} ${tr('von')} ${g.steps.length}: ${g.steps[cur].text}'
                    : g.note,
            open: (ctx) => go(ctx, x),
            main: (tr('Weitermachen'), (ctx) => go(ctx, x)),
            snooze: later(gid, tr('Begleitung'), g.goal),
            drop: (
              tr('Beenden'),
              tr('Begleitung beendet'),
              () {
                final kept = x.guide;
                app.endGuide(x);
                return kept == null ? null : () => app.restoreGuide(x, kept);
              }
            ),
          )
        ));
      case ChatHint.action || ChatHint.question:
        // Internet/Cloud-Entscheidungen brauchen ihre Karte im Chat
        final ask = h == ChatHint.question;
        need.add((
          x.updated,
          BoardItem(
            id: id,
            group: BoardGroup.need,
            from: from,
            fromName: name,
            state: ask ? tr('Rückfrage') : tr('Entscheidung'),
            title: title,
            sub: locked ? '' : (ask ? boardQuestion(text) : TodayPanel.snippet(x, max: 160)),
            open: (ctx) => go(ctx, x),
            reply: ask && canReply ? x : null,
            quick: [
              if (ask && canReply && yesNoQuestion(text))
                for (final a in [tr('Ja'), tr('Nein')]) (a, () => app.send(a, target: x)),
            ],
            snooze: later(id, tr('Rückfrage'), title),
            drop: seen(tr('Erledigt'), tr('Erledigt')),
            conv: x,
          )
        ));
      case ChatHint.error:
        final lastAsk = x.entries.where((e) => e.role == 'user').lastOrNull;
        final again = canReply && lastAsk != null && lastAsk.attachments.isEmpty && lastAsk.files.isEmpty;
        failed.add((
          x.updated,
          BoardItem(
            id: id,
            group: BoardGroup.need,
            from: from,
            fromName: name,
            state: tr('Hat nicht geklappt'),
            title: title,
            sub: locked ? '' : TodayPanel.snippet(x, max: 160),
            open: (ctx) => go(ctx, x),
            main: again ? (tr('Nochmal'), (_) => app.send(lastAsk.text, target: x)) : null,
            snooze: later(id, tr('Hat nicht geklappt'), title),
            drop: seen(tr('Ausblenden'), tr('Ausgeblendet')),
            conv: x,
            error: true,
          )
        ));
      case ChatHint.answer:
        fresh.add((
          x.updated,
          BoardItem(
            id: id,
            group: BoardGroup.fresh,
            from: from,
            fromName: name,
            state: tr('Fertig'),
            title: title,
            sub: locked ? '' : TodayPanel.snippet(x, max: 160),
            open: (ctx) => go(ctx, x),
            main: (tr('Ansehen'), (ctx) => go(ctx, x)),
            reply: canReply ? x : null,
            drop: seen(tr('Gelesen'), tr('Als gelesen markiert')),
            conv: x,
          )
        ));
      case ChatHint.none:
        break;
    }
  }

  // ---- Erinnerungen und Mitteilungen, die auf ein „Erledigt“ warten
  for (final i in app.notifier.visible.where((i) => i.waiting)) {
    final target = app.conversations.where((x) => x.id == i.target).firstOrNull;
    need.add((
      i.at,
      BoardItem(
        id: 'note:${i.id}',
        group: BoardGroup.need,
        from: i.kind == NotifyKind.erinnerung ? BoardFrom.reminder : (target == null ? BoardFrom.agent : boardFrom(target).$1),
        fromName: i.kind == NotifyKind.erinnerung || target == null ? '' : boardFrom(target).$2,
        state: i.kind == NotifyKind.erinnerung ? tr('Fällig') : tr('Zu tun'),
        title: i.title,
        sub: i.body,
        open: (ctx) => target != null ? go(ctx, target) : openSection(ctx, AppSection.inbox),
        main: (tr('Erledigt'), (_) => app.notifier.markDone(i)),
        snooze: (d) {
          final (due, at, read) = (i.due, i.at, i.read);
          app.notifier.snooze(i, d);
          return () => app.notifier.unsnooze(i, due: due, at: at, read: read);
        },
      )
    ));
  }
  for (final n in app.openMemories) {
    need.add((
      DateTime(2000),
      BoardItem(
        id: 'mem:${n.text}',
        group: BoardGroup.need,
        from: BoardFrom.memory,
        state: tr('Soll ich mir das merken?'),
        title: n.text,
        open: (ctx) => openSection(ctx, AppSection.inbox),
        main: (tr('Merken'), (_) => app.confirmMemory(n)),
        snooze: later('mem:${n.text}', tr('Gedächtnis'), n.text),
        drop: (
          tr('Nicht merken'),
          tr('Nicht gemerkt'),
          () {
            app.removeMemory(n);
            return null;
          }
        ),
      )
    ));
  }
  final up = app.updateId;
  if (up != null && !app.thingSnoozed(up)) {
    final title = 'Belvin ${app.updates.available.value!.version}';
    fresh.add((
      DateTime(2000),
      BoardItem(
        id: up,
        group: BoardGroup.fresh,
        from: BoardFrom.update,
        state: tr('Bereit'),
        title: title,
        open: openUpdates,
        main: (tr('Zum Update'), openUpdates),
        snooze: later(up, tr('Update'), title),
      )
    ));
  }
  for (final l in [need, failed, work, fresh]) {
    l.sort((a, b) => b.$1.compareTo(a.$1));
  }
  return [for (final l in [need, failed, work, fresh]) for (final (_, i) in l) i];
}

/// Ein Abschnitt des Dashboards: Überschrift mit Zahl, die ersten Karten, der Rest auf Wunsch.
class BoardSection extends StatefulWidget {
  const BoardSection({super.key, required this.title, required this.items, required this.card, this.first = 4, this.bare = false});

  /// Ohne eigene Überschrift; mit first 0 eine Zeile zum Aufklappen.
  final bool bare;
  final String title;
  final List<BoardItem> items;
  final Widget Function(BoardItem item, int index) card;
  final int first;

  @override
  State<BoardSection> createState() => _BoardSectionState();
}

class _BoardSectionState extends State<BoardSection> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final c = AppColors.of(context);
    final shown = _all ? widget.items : widget.items.take(widget.first).toList();
    final more = widget.items.length - shown.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!widget.bare) Padding(
        padding: const EdgeInsets.fromLTRB(6, 18, 6, 10),
        child: Row(children: [
          Flexible(child: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          Text('${widget.items.length}', style: TextStyle(fontSize: 15, color: c.muted)),
        ]),
      ),
      if (widget.bare && widget.first == 0) const SizedBox(height: 6),
      for (final (i, item) in shown.indexed) Padding(key: ValueKey(item.id), padding: EdgeInsets.only(bottom: widget.bare && widget.first > 0 ? 14 : 10), child: widget.card(item, i)),
      if (more > 0 || _all && widget.items.length > widget.first)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: Theme.of(context).colorScheme.onSurface),
            onPressed: () => setState(() => _all = !_all),
            child: Text(widget.first == 0 ? '${widget.title}: ${widget.items.length}${_all ? '  ·  ${tr('einklappen')}' : ''}' : _all ? tr('Weniger zeigen') : '$more ${tr(widget.bare ? (more == 1 ? 'wartet auch auf dich' : 'warten auch auf dich') : 'weitere zeigen')}'),
          ),
        ),
    ]);
  }
}

enum _Mode { rest, reply, approve, snooze }

/// Karte eines Eintrags. Antwortfeld, Freigabe und „Wann wieder?“ klappen auf der Karte selbst auf.
class BoardCard extends StatefulWidget {
  const BoardCard({super.key, required this.app, required this.item, this.hero = false, this.compact = false, this.figureSeat = false, this.onMore});
  final AppController app;
  final BoardItem item;
  final bool hero, compact, figureSeat;

  /// „⋯“: Ordner, archivieren, löschen.
  final VoidCallback? onMore;

  @override
  State<BoardCard> createState() => _BoardCardState();
}

class _BoardCardState extends State<BoardCard> {
  _Mode _mode = _Mode.rest;
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _say(String text, VoidCallback? undo) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: undo == null ? null : SnackBarAction(label: tr('Rückgängig'), onPressed: undo)));
  }

  void _send() {
    final t = _text.text.trim();
    final x = widget.item.reply;
    if (t.isEmpty || x == null) return;
    // Belvin arbeitet in der Sache weiter, du bleibst auf dem Dashboard
    widget.app.send(t, target: x);
    _text.clear();
    setState(() => _mode = _Mode.rest);
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final c = AppColors.of(context);
    final ink = widget.hero ? AppColors.onCall : Theme.of(context).colorScheme.onSurface;
    final (icon, from) = boardFromLabel(i.from, i.fromName);
    final x = i.conv;
    final open = x == null || widget.app.isLocked(x);
    final path = i.busy && !open ? TodayPanel.stepPath(x) : const <String>[];
    final drop = i.drop;
    final mode = _mode == _Mode.reply && i.reply == null || _mode == _Mode.approve && i.approval == null ? _Mode.rest : _mode;
    return SacheCard(
      tone: i.error
          ? c.red
          : switch (i.group) { BoardGroup.need => c.amber, BoardGroup.work => c.mint, BoardGroup.fresh => c.violet },
      kicker: i.state,
      badge: (icon, from),
      onMore: widget.onMore,
      title: i.title,
      sub: mode == _Mode.approve ? '' : i.sub,
      strong: i.group == BoardGroup.need,
      hero: widget.hero,
      compact: widget.compact,
      figureSeat: widget.figureSeat,
      path: path,
      sites: i.busy && !open ? TodayPanel.stepSites(x) : const [],
      busy: i.busy && path.isEmpty,
      onTap: () => i.open(context),
      actions: mode != _Mode.rest
          ? const []
          : [
              ...i.quick,
              if (i.approval != null)
                (tr('Freigeben'), () => setState(() => _mode = _Mode.approve))
              else if (i.main != null)
                (i.main!.$1, () => i.main!.$2(context)),
              if (i.reply != null)
                (i.group == BoardGroup.fresh ? tr('Nachfragen') : tr('Antworten'), () => setState(() => _mode = _Mode.reply))
              else if (i.approval == null && i.main == null)
                (tr('Ansehen'), () => i.open(context)),
              if (i.snooze != null) (tr('Später'), () => setState(() => _mode = _Mode.snooze)),
              if (drop != null)
                (
                  drop.$1,
                  () {
                    final undo = drop.$3();
                    _say(drop.$2, undo);
                  }
                ),
            ],
      below: switch (mode) {
        _Mode.rest => null,
        _Mode.reply => _reply(ink),
        _Mode.approve => _approve(ink),
        _Mode.snooze => _snooze(ink),
      },
    );
  }

  Widget _back(Color ink, [String? label]) => TextButton(
        style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 44)),
        onPressed: () => setState(() => _mode = _Mode.rest),
        child: Text(label ?? tr('Zurück')),
      );

  Widget _reply(Color ink) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _send(),
          cursorColor: ink,
          style: TextStyle(fontSize: 15.5, color: ink),
          decoration: InputDecoration(
            hintText: tr('Deine Antwort'),
            hintStyle: TextStyle(color: ink.withValues(alpha: 0.7)),
            filled: true,
            fillColor: ink.withValues(alpha: 0.10),
            contentPadding: const EdgeInsets.fromLTRB(18, 13, 6, 13),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            suffixIcon: IconButton(tooltip: tr('Senden'), icon: Icon(Icons.arrow_upward_rounded, color: ink), onPressed: _send),
          ),
        ),
        Row(children: [
          _back(ink),
          const Spacer(),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 44)),
            onPressed: () => widget.item.open(context),
            child: Text(tr('Im Chat öffnen')),
          ),
        ]),
      ]);

  /// Der ganze Entwurf mit Senden, Bearbeiten und Verwerfen: Nichts geht hinaus, ohne dass du es gesehen hast.
  Widget _approve(Color ink) {
    final (entry, index) = widget.item.approval!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ActionCard(entry: entry, index: index),
      Row(children: [
        _back(ink),
        const Spacer(),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 44)),
          onPressed: () => widget.item.open(context),
          child: Text(tr('Im Chat öffnen')),
        ),
      ]),
    ]);
  }

  Widget _snooze(Color ink) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Wann soll ich dich erinnern?'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ink)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (label, d) in snoozeChoices)
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: ink.withValues(alpha: 0.14), foregroundColor: ink, elevation: 0, minimumSize: const Size(84, 46), padding: const EdgeInsets.symmetric(horizontal: 14), shape: const StadiumBorder()),
              onPressed: () {
                final undo = widget.item.snooze!(d);
                setState(() => _mode = _Mode.rest);
                _say('${tr('Kommt wieder:')} ${snoozeTime(DateTime.now().add(d))}', undo);
              },
              child: Text(tr(label)),
            ),
        ]),
        _back(ink),
      ]);
}
