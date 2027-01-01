// Zeitlauf: ein Ort für Benachrichtigungen, Ergebnisse und Verlauf. Links läuft ein Faden durch die Zeit:
// blau = kommt noch, weiß = jetzt, grau = früher. Offen ist nur, was heute war; alles andere klappt man auf.
// Gelb = du musst etwas entscheiden, Mint „neu“ = noch nicht angesehen.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/activity_log.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/notifications.dart';
import '../state/timeline.dart';
import 'change_view.dart' show confirmChange;
import 'chat_view.dart' show FeedRun, FeedRunCard, feedRuns;
import 'junels_figure.dart';
import 'nav.dart';
import 'quick_nav.dart';
import 'quick_sheet.dart' show NextThing, nextThings, snoozeChoices, snoozeTime;
import 'sidebar.dart' show showChatMenu;
import 'theme.dart';
import 'ask_delete.dart';

/// Über alles suchen: der Zeitlauf mit offenem Suchfeld.
Future<void> openHistory(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TimelinePage(search: true)));

/// Farben des Fadens
const _next = Color(0xFF7FB4E2);

class TimelinePage extends StatelessWidget {
  const TimelinePage({super.key, this.search = false});
  final bool search;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: JAppBar(title: Text(tr('Zeitlauf'))),
        body: SafeArea(top: false, bottom: false, child: TimelineBody(search: search)),
      );
}

/// Filter: Schlüssel → (Beschriftung, Arten)
const _filters = <String, (String, Set<String>)>{
  '': ('Alles', {}),
  'ergebnis': ('Ergebnisse', {'ergebnis'}),
  'chat': ('Chats', {'chat', 'mitschrift'}),
  'gespräch': ('Gespräche', {'gespräch'}),
  'erledigt': ('Erledigt', {'erledigt'}),
  'meldung': ('Meldungen', {'meldung'}),
  'gemerkt': ('Gemerkt', {'gemerkt'}),
  'archiv': ('Archiv', {'archiv'}),
};

String _snip(String s, [int n = 180]) {
  final t = s.replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1] ?? '').replaceAll(RegExp(r'[*_#>`|]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > n ? '${t.substring(0, n)}…' : t;
}

/// Alles einsammeln, jede Sache einmal.
List<TimelineItem> collectTimeline(AppController app) {
  final out = <TimelineItem>[];
  DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);

  // Ergebnisse: was von selbst lief, und Gespräche
  for (final r in feedRuns(app.feed.entries, null)) {
    final a = r.answer;
    final job = r.originId.startsWith('job:') ? app.webJobs.byId(r.originId.substring(4)) : null;
    final text = a == null ? '' : (a.error ?? (a.text.trim().isEmpty && job != null && !job.finished ? tr('läuft …') : _snip(a.text)));
    if (!r.isVoice && a == null) continue;
    final first = r.entries.first;
    out.add(TimelineItem(
      id: 'run:${r.originId}:${r.time.microsecondsSinceEpoch}',
      kind: r.isVoice ? 'gespräch' : 'ergebnis',
      title: FeedRunCard.titleOf(r.origin),
      text: r.isVoice && first.role == 'user' && first.text.trim().isNotEmpty ? _snip(first.text) : text,
      time: r.time,
      series: r.isVoice ? '' : r.originId,
      fresh: r.entries.any(app.feedIsNew),
      problem: a?.error != null,
      sources: a?.sources.where((s) => s.kind != 'model').length ?? 0,
      search: '${r.origin} ${r.entries.map((e) => e.text).join(' ')}'.toLowerCase(),
      data: r,
    ));
  }

  // Was in einem Chat erledigt wurde, steht beim Chat
  final convs = {for (final c in app.conversations) if (c.id != AppController.feedId && c.entries.isNotEmpty) c.id: c};
  final doneIn = <String, List<String>>{};
  for (final a in app.activity.items) {
    if (a.kind == 'flow') continue; // steht als Ergebnis da
    final c = convs[a.conversationId];
    final inChat = c != null && day(c.updated) == day(a.time);
    if (inChat && !app.isLocked(c)) (doneIn[c.id] ??= []).add(a.title);
    out.add(TimelineItem(
      id: 'act:${a.time.microsecondsSinceEpoch}',
      kind: 'erledigt',
      title: a.title,
      text: _snip([a.detail, a.approval].where((x) => x.isNotEmpty).join(' · ')),
      time: a.time,
      quiet: inChat || !const {'mail', 'whatsapp', 'calendar', 'file', 'task', 'call', 'app'}.contains(a.kind),
      search: '${a.title} ${a.detail} ${a.approval}'.toLowerCase(),
      data: a,
    ));
  }

  for (final x in convs.values) {
    final locked = app.isLocked(x);
    final hint = app.hintFor(x);
    final voice = x.entries.any((e) => e.viaVoice);
    final last = x.entries.lastWhere((e) => e.text.trim().isNotEmpty, orElse: () => x.entries.last);
    out.add(TimelineItem(
      id: 'chat:${x.id}',
      kind: x.icon == 'post' || x.title.startsWith('Mitschrift') ? 'mitschrift' : (voice ? 'gespräch' : 'chat'),
      title: locked ? tr('Privater Chat') : tr(x.title),
      text: locked ? '' : (last.error ?? _snip(switch (last.meeting?['summary']) { final String t when t.isNotEmpty => t, _ => last.text })),
      time: x.updated,
      fresh: hint == ChatHint.answer || hint == ChatHint.question || hint == ChatHint.error,
      problem: hint == ChatHint.error,
      done: doneIn[x.id]?.reversed.take(3).toList() ?? const [],
      search: locked ? '' : '${x.title} ${x.entries.map((e) => e.text).join(' ')}'.toLowerCase(),
      data: x,
    ));
  }

  // Meldungen: nur, was nicht schon als Chat oder Ergebnis dasteht. Offenes steht oben, Geplantes unter „Kommt noch“.
  for (final i in app.notifier.items) {
    if (i.kind == NotifyKind.ruhig || i.waiting || i.planned) continue;
    final covered = i.target == AppController.feedId ||
        convs.containsKey(i.target) ||
        RegExp(r'^(flow|prompt|job|voice|sync|watch):').hasMatch(i.source) && app.feed.entries.any((e) => e.role == 'assistant' && e.time.difference(i.at).abs() < const Duration(minutes: 20));
    if (covered && !i.archived) continue;
    out.add(TimelineItem(
      id: 'note:${i.id}',
      kind: i.archived ? 'archiv' : 'meldung',
      title: i.title,
      text: i.body.trim(),
      time: i.at,
      series: i.source.isEmpty ? '' : 'note:${i.source}',
      fresh: !i.read && !i.archived,
      problem: i.kind == NotifyKind.warnung,
      quiet: i.archived,
      search: '${i.title} ${i.body}'.toLowerCase(),
      data: i,
    ));
  }
  for (final n in app.memory.notes) {
    out.add(TimelineItem(id: 'mem:${n.text}', kind: 'gemerkt', title: _snip(n.text, 80), text: '', time: n.created, quiet: true, search: n.text.toLowerCase(), data: n));
  }
  return out;
}

/// Einen Eintrag öffnen (von den Bereichsseiten aus).
void openTimelineItem(BuildContext context, TimelineItem i) {
  final app = AppScope.read(context);
  void chat(Conversation c) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.selectConversation(c);
    ShellControls.goSection?.call(AppSection.chat);
  }

  switch (i.data) {
    case final FeedRun r:
      app.markFeedRead(r.entries);
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => _RunPage(id: i.id, title: FeedRunCard.titleOf(r.origin))));
    case final Conversation c:
      chat(c);
    case _:
      openSection(context, AppSection.inbox);
  }
}

/// Was noch kommt, das Nächste zuerst.
List<TimelineNext> collectNext(AppController app, DateTime now) {
  final e = app.nextEvent;
  final out = [
    for (final i in app.notifier.visible) if (i.planned) TimelineNext('note:${i.id}', i.title, i.due!, data: i),
    if (e != null && e.end.isAfter(now)) TimelineNext('event', e.title, e.begin, allDay: e.allDay, data: e),
    for (final p in app.prompts)
      if (p.nextAfter(now) case final at?) TimelineNext('prompt:${p.id}', p.title, at),
    for (final f in app.flows.flows)
      if (f.nextAfter(now) case final at?) TimelineNext('flow:${f.id}', f.name, at),
    for (final MapEntry(:key, :value) in app.settings.snoozed.entries)
      if (app.snoozedUntil(key) case final at?) TimelineNext('snz:$key', _snoozed(app, key, value), at),
  ];
  return out..sort((a, b) => a.at.compareTo(b.at));
}

String _snoozed(AppController app, String id, Object? value) {
  final p = id.split(':');
  final c = p.length < 2 ? null : app.conversations.where((x) => x.id == p[1]).firstOrNull;
  return c == null ? tr('Verschobenes') : (app.isLocked(c) ? tr('Privater Chat') : tr(c.title));
}

class TimelineBody extends StatefulWidget {
  const TimelineBody({super.key, this.filter = '', this.origin, this.search = false});

  /// Vorauswahl (Schlüssel aus [_filters]) und Herkunft, z. B. nur „flow:f1“
  final String filter;
  final String? origin;
  final bool search;

  @override
  State<TimelineBody> createState() => _TimelineBodyState();
}

class _TimelineBodyState extends State<TimelineBody> {
  late String _filter = widget.filter;
  late String? _origin = widget.origin;
  late bool _searching = widget.search;
  final _text = TextEditingController();
  final _open = <String>{};
  int _limit = 60;
  bool _moreWaiting = false;

  /// Rechts gezeigtes Ergebnis (breite Fenster)
  String? _shown;
  bool _synced = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _flip(String key) => setState(() => _open.contains(key) ? _open.remove(key) : _open.add(key));

  void _toChat(Conversation c) {
    final app = AppScope.read(context);
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.selectConversation(c);
    ShellControls.goSection?.call(AppSection.chat);
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  }

  void _tap(TimelineBundle b, bool wide) {
    final app = AppScope.read(context);
    final i = b.first;
    switch (i.data) {
      case final FeedRun r:
        app.markFeedRead([for (final x in b.items) ...(x.data as FeedRun).entries]);
        if (wide) {
          setState(() => _shown = i.id);
        } else {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => _RunPage(id: i.id, title: FeedRunCard.titleOf(r.origin))));
        }
      case final Conversation c:
        _toChat(c);
      case final Activity a:
        final c = a.conversationId == null ? null : app.conversations.where((x) => x.id == a.conversationId && x.id != AppController.feedId).firstOrNull;
        c != null ? _toChat(c) : openSection(context, AppSection.activity);
      case InboxItem _:
        for (final x in b.items) {
          final n = x.data as InboxItem;
          if (!n.read) app.notifier.markRead(n);
        }
        _flip(i.id);
      case _:
        openSection(context, AppSection.knowledge);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // Beim Öffnen einmal abgleichen: was auf einem anderen Gerät erledigt oder gelesen wurde, stimmt dann auch hier
    if (!_synced) {
      _synced = true;
      app.syncInboxNow();
    }
    return ListenableBuilder(listenable: app.notifier, builder: (context, _) => _build(context, app));
  }

  Widget _build(BuildContext context, AppController app) {
    final now = DateTime.now();
    final all = [
      for (final i in collectTimeline(app))
        if (_origin == null || i.data is FeedRun && (i.data as FeedRun).originId.startsWith(_origin!)) i
    ];
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final side = wide ? 16.0 : (box.maxWidth > 760 ? (box.maxWidth - 720) / 2 : 16.0);
      final list = Column(children: [
        _bar(context, app, all, side),
        Expanded(child: _searching && _text.text.trim().isNotEmpty ? _hits(context, app, all, side, wide) : _thread(context, app, all, now, side, wide)),
      ]);
      if (!wide) return list;
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: (box.maxWidth * 0.44).clamp(420.0, 600.0), child: list),
        Expanded(child: _pane(context, app, all)),
      ]);
    });
  }

  // ------------------------------------------------------------ Kopf: Filter, Suche, alles gelesen

  Widget _bar(BuildContext context, AppController app, List<TimelineItem> all, double side) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (_searching) {
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 8, side, 8),
        child: TextField(
          controller: _text,
          autofocus: true,
          onChanged: (_) => setState(() => _limit = 60),
          decoration: InputDecoration(
            filled: true,
            fillColor: scheme.surface,
            prefixIcon: const Icon(Icons.search, size: 20),
            hintText: tr('Chats, Gespräche, Ergebnisse durchsuchen'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: c.mint, width: 1.5)),
            suffixIcon: IconButton(
              tooltip: tr('Suche schließen'),
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => setState(() {
                _text.clear();
                _searching = false;
              }),
            ),
          ),
        ),
      );
    }
    final kinds = {for (final i in all) i.kind};
    final news = all.any((i) => i.fresh);
    return SizedBox(
      height: 56,
      child: Row(children: [
        Expanded(
          child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.fromLTRB(side, 8, 8, 8), children: [
            if (_origin != null)
              _chip(context, '${all.isEmpty ? tr('Auswahl') : all.first.title}  ✕', true, () => setState(() => _origin = null))
            else
              for (final MapEntry(key: k, value: (label, of)) in _filters.entries)
                if (k.isEmpty || k == _filter || k != 'archiv' && of.any(kinds.contains))
                  _chip(context, tr(label), _filter == k, () => setState(() => _filter = _filter == k ? '' : k)),
          ]),
        ),
        IconButton(tooltip: tr('Suchen'), icon: const Icon(Icons.search), onPressed: () => setState(() => _searching = true)),
        PopupMenuButton<String>(
          tooltip: tr('Mehr'),
          icon: const Icon(Icons.more_horiz),
          onSelected: (v) {
            switch (v) {
              case 'read':
                app.markAllSeen();
              case 'archive':
                app.notifier.archiveRead();
              case 'archiv':
                setState(() {
                  _origin = null;
                  _filter = 'archiv';
                });
              case 'settings':
                openSection(context, AppSection.settings);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'read', enabled: news, child: ListTile(leading: const Icon(Icons.done_all), title: Text(tr('Alles als gelesen markieren')))),
            PopupMenuItem(value: 'archive', child: ListTile(leading: const Icon(Icons.archive_outlined), title: Text(tr('Gelesene Meldungen archivieren')))),
            if (kinds.contains('archiv')) PopupMenuItem(value: 'archiv', child: ListTile(leading: const Icon(Icons.inventory_2_outlined), title: Text(tr('Archiv')))),
          ],
        ),
        SizedBox(width: side > 16 ? side - 16 : 4),
      ]),
    );
  }

  Widget _chip(BuildContext context, String label, bool on, VoidCallback tap) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: on ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Text(label, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: on ? AppColors.of(context).canvas : scheme.onSurface)),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Der Faden

  Widget _thread(BuildContext context, AppController app, List<TimelineItem> all, DateTime now, double side, bool wide) {
    final c = AppColors.of(context);
    final white = Theme.of(context).colorScheme.onSurface;
    final kinds = _filters[_filter]!.$2;
    final items = [for (final i in all) if (kinds.isEmpty ? !i.quiet : kinds.contains(i.kind)) i];
    final (today, earlier) = groupTimeline(items, now);
    final plain = _filter.isEmpty && _origin == null;
    final next = plain ? collectNext(app, now) : const <TimelineNext>[];
    final waiting = plain ? [for (final t in nextThings(app, c)) if (t.waits) t] : const <NextThing>[];
    final openNext = _open.contains('next');
    final rows = <Widget>[
      if (waiting.isNotEmpty) _waiting(context, app, waiting),
      if (next.isNotEmpty)
        _rail(
          from: _next,
          to: openNext ? _next : white,
          child: _head('next', tr('Kommt noch'), openNext ? '' : '${next.first.title}, ${whenText(next.first.at, now, allDay: next.first.allDay)}', '${next.length}', 0, const Color(0xFFCFE6FA)),
        ),
      if (next.isNotEmpty && openNext) ..._nextRows(context, app, next, now, white),
      // Jetzt
      _rail(
        from: white,
        to: white,
        left: 0,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            ColoredBox(color: c.canvas, child: JunelsFigure(mood: moodOf(app), size: 36)),
            const SizedBox(width: 8),
            Text(tr('Jetzt'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            // Der Strich läuft bis zum Rand, das Datum steht davor
            Expanded(
              child: Stack(alignment: Alignment.centerLeft, children: [
                Positioned.fill(child: Center(child: Container(height: 2, decoration: BoxDecoration(color: white, borderRadius: BorderRadius.circular(1))))),
                Container(
                  color: c.canvas,
                  padding: const EdgeInsets.only(right: 10),
                  child: Text('${dayName(now.weekday).substring(0, isEnglish ? 3 : 2)}, ${dayMonth(now)}, ${now.hour}:${now.minute.toString().padLeft(2, '0')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                ),
              ]),
            ),
          ]),
        ),
      ),
      if (today.isEmpty)
        _rail(from: white, to: white, child: Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 16), child: Text(tr('Heute war noch nichts.'), style: TextStyle(fontSize: 15, color: c.muted)))),
      for (final b in today) _rail(from: white, to: white, dot: _dot(b.fresh > 0 ? white : c.faint), child: _card(context, app, b, now, wide)),
      for (final (n, g) in earlier.indexed) ..._group(context, app, g, now, wide, _past(n, earlier.length, white), _past(n + 1, earlier.length, white)),
    ];
    return ListView(padding: EdgeInsets.fromLTRB(side, 4, side, 120), children: rows);
  }

  /// Der Faden verblasst, je weiter es zurückgeht.
  Color _past(int n, int of, Color white) => white.withValues(alpha: (0.85 - 0.75 * n / (of < 4 ? 4 : of)).clamp(0.08, 1.0));

  Widget _dot(Color color, {bool ring = false}) => Builder(
        builder: (context) => Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppColors.of(context).canvas, shape: BoxShape.circle),
          child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: ring ? null : color, border: ring ? Border.all(color: color, width: 3) : null)),
        ),
      );

  Widget _rail({required Color from, required Color to, required Widget child, Widget? dot, double left = 34}) => Stack(children: [
        Positioned(
          left: 16,
          top: 0,
          bottom: 0,
          width: 4,
          child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [from, to]))),
        ),
        Padding(padding: EdgeInsets.only(left: left), child: child),
        if (dot != null) Positioned(left: 6, top: 12, child: dot),
      ]);

  /// Zeile zum Auf- und Zuklappen
  Widget _head(String key, String title, String sub, String count, int fresh, Color color, {double size = 16.5, double indent = 0}) {
    final open = _open.contains(key);
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _flip(key),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(4 + indent, 4, 6, 4),
          child: Row(children: [
            AnimatedRotation(turns: open ? 0.25 : 0, duration: const Duration(milliseconds: 180), child: Icon(Icons.chevron_right, size: 22, color: color)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: color)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.35, color: color.withValues(alpha: 0.88))),
              ]),
            ),
            if (fresh > 0) ...[const SizedBox(width: 8), _new(count: fresh)],
            const SizedBox(width: 10),
            Text(count, style: TextStyle(fontSize: 14, color: color)),
          ]),
        ),
      ),
    );
  }

  Widget _new({int count = 1}) => Container(
        height: 23,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(color: const Color(0xFFB4D9C9), borderRadius: BorderRadius.circular(12)),
        child: Text(count > 1 ? '$count ${tr('neu')}' : tr('neu'), style: const TextStyle(fontSize: 12.5, height: 1.1, fontWeight: FontWeight.w600, color: Color(0xFF16261F))),
      );

  List<Widget> _group(BuildContext context, AppController app, TimelineGroup g, DateTime now, bool wide, Color from, Color to, {int depth = 0}) {
    final c = AppColors.of(context);
    final open = _open.contains(g.key);
    final sub = open ? g.sub : [if (g.sub.isNotEmpty && depth > 0) g.sub, g.summary].where((s) => s.isNotEmpty).join(' · ');
    return [
      _rail(from: from, to: open ? from : to, child: _head(g.key, g.title, sub.isEmpty ? g.summary : sub, '${g.count}', g.fresh, depth == 0 ? Theme.of(context).colorScheme.onSurface : c.muted, size: depth == 0 ? 16.5 : 15, indent: depth * 14)),
      if (open && g.parts.isNotEmpty) for (final p in g.parts) ..._group(context, app, p, now, wide, from, from, depth: depth + 1),
      if (open)
        for (final b in g.bundles)
          _rail(from: from, to: from, dot: _dot(b.fresh > 0 ? Theme.of(context).colorScheme.onSurface : c.faint), child: _card(context, app, b, now, wide, showDay: !g.key.startsWith('d'))),
      if (open) _rail(from: from, to: to, child: const SizedBox(height: 6, width: double.infinity)),
    ];
  }

  // ------------------------------------------------------------ Kommt noch

  List<Widget> _nextRows(BuildContext context, AppController app, List<TimelineNext> next, DateTime now, Color white) {
    // Das Nächste steht direkt über „Jetzt“, Ferneres darüber; ab einer Woche eingeklappt
    final near = [for (final n in next) if (n.at.difference(now) < const Duration(days: 7)) n];
    final far = [for (final n in next) if (!near.contains(n)) n];
    final farOpen = _open.contains('far');
    final shown = [if (farOpen) ...far.reversed, ...near.reversed];
    Color at(int i) => Color.lerp(_next, white, shown.isEmpty ? 1 : i / shown.length)!;
    return [
      if (far.isNotEmpty) _rail(from: _next, to: _next, child: _head('far', tr('Später'), farOpen ? '' : '${far.first.title}, ${whenText(far.first.at, now)}', '${far.length}', 0, const Color(0xFFCFE6FA), size: 15, indent: 14)),
      for (final (i, n) in shown.indexed)
        _rail(
          from: at(i),
          to: at(i + 1),
          dot: _dot(at(i), ring: true),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openNext(app, n),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
              child: Row(children: [
                Expanded(child: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
                const SizedBox(width: 10),
                Text(whenText(n.at, now, allDay: n.allDay), style: const TextStyle(fontSize: 14.5)),
                if (n.data case final InboxItem i)
                  IconButton(tooltip: tr('Schon erledigt'), icon: const Icon(Icons.check, size: 20), onPressed: () => app.notifier.markDone(i)),
              ]),
            ),
          ),
        ),
    ];
  }

  void _openNext(AppController app, TimelineNext n) {
    if (n.id.startsWith('prompt:') || n.id.startsWith('flow:')) {
      openSection(context, n.id.startsWith('flow:') ? AppSection.flows : AppSection.tasks);
    } else if (n.id.startsWith('snz:')) {
      final p = n.id.split(':');
      final c = p.length < 3 ? null : app.conversations.where((x) => x.id == p[2]).firstOrNull;
      if (c != null) _toChat(c);
    } else if (n.data case final InboxItem i when i.target != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      app.openConversationById(i.target!);
      context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    }
  }

  // ------------------------------------------------------------ Karten

  String _clock(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  Widget _card(BuildContext context, AppController app, TimelineBundle b, DateTime now, bool wide, {bool showDay = false}) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final i = b.first;
    final fresh = b.fresh > 0;
    final on = wide && _shown == i.id;
    final note = i.data is InboxItem ? i.data as InboxItem : null;
    final full = note != null && _open.contains(i.id);
    final foot = [
      if (b.items.length > 1) '${b.items.length} ×',
      if (i.sources > 0) '${i.sources} ${tr(i.sources == 1 ? 'Quelle' : 'Quellen')}',
      for (final d in i.done) '✓ $d',
    ].join('   ');
    final short = dayName(i.time.weekday).substring(0, isEnglish ? 3 : 2);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Color.alphaBlend(scheme.onSurface.withValues(alpha: on ? 0.22 : (fresh ? 0.15 : 0.075)), c.canvas),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _tap(b, wide),
          onLongPress: i.data is Conversation && !app.isLocked(i.data as Conversation) ? () => showChatMenu(context, i.data as Conversation) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, height: 1.3, fontWeight: fresh ? FontWeight.w600 : FontWeight.w500))),
                if (fresh) ...[const SizedBox(width: 8), _new(count: b.fresh)],
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Text(showDay ? '$short ${_clock(i.time)}' : _clock(i.time), style: TextStyle(fontSize: 14, color: c.muted)),
                ),
              ]),
              if (i.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(i.text,
                      maxLines: full ? null : 2,
                      overflow: full ? null : TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, height: 1.4, color: i.problem ? Color.lerp(c.red, scheme.onSurface, 0.45) : c.muted)),
                ),
              if (foot.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(foot, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: Color.lerp(c.mint, scheme.onSurface, 0.35))),
                ),
              if (full) _noteButtons(context, app, note),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _noteButtons(BuildContext context, AppController app, InboxItem i) {
    final n = app.notifier;
    ButtonStyle style() => TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.only(right: 18), alignment: Alignment.centerLeft);
    return Wrap(children: [
      if (i.target != null)
        TextButton(
          style: style(),
          onPressed: () {
            Navigator.of(context).popUntil((r) => r.isFirst);
            app.openConversationById(i.target!);
            context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
          },
          child: Text(tr('Öffnen')),
        ),
      if (!i.archived) TextButton(style: style(), onPressed: () => n.toggleRead(i), child: Text(tr(i.read ? 'Als ungelesen markieren' : 'Als gelesen markieren'))),
      TextButton(style: style(), onPressed: () => i.archived ? n.restore(i) : n.archive(i), child: Text(tr(i.archived ? 'Wiederherstellen' : 'Archivieren'))),
      TextButton(style: style(), onPressed: () async {
            if (await askDelete(context, i.title)) n.remove(i);
          }, child: Text(tr('Löschen'))),
    ]);
  }

  // ------------------------------------------------------------ Gelb: wartet auf dich

  Widget _waiting(BuildContext context, AppController app, List<NextThing> things) {
    const ink = AppColors.onCall;
    final shown = _moreWaiting ? things : things.take(1).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 15, 14, 10),
      decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(26)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (n, t) in shown.indexed) ...[
          if (n > 0) const SizedBox(height: 12),
          Text(t.kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: ink)),
          const SizedBox(height: 3),
          Text(t.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w500, color: ink)),
          if (t.item?.body.isNotEmpty ?? false)
            Padding(padding: const EdgeInsets.only(top: 3), child: Text(t.item!.body, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.4, color: ink))),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 4, children: _actions(context, app, t)),
        ],
        if (things.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 44), padding: const EdgeInsets.only(right: 12)),
              onPressed: () => setState(() => _moreWaiting = !_moreWaiting),
              child: Text(_moreWaiting ? tr('Weniger zeigen') : '${tr('und')} ${things.length - 1} ${tr(things.length == 2 ? 'weitere Sache' : 'weitere Sachen')}'),
            ),
          ),
      ]),
    );
  }

  List<Widget> _actions(BuildContext context, AppController app, NextThing t) {
    const ink = AppColors.onCall;
    final i = t.item;
    final move = i == null ? null : app.moveProposal(i);
    void undoBar(String text, VoidCallback? undo) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis), action: undo == null ? null : SnackBarAction(label: tr('Rückgängig'), onPressed: undo)));
    void done() {
      final (d, r) = (i!.done, i.read);
      app.notifier.markDone(i);
      undoBar('${tr('Erledigt')}: ${i.title}', () => app.notifier.undoDone(i, done: d, read: r));
    }

    Widget main(String label, VoidCallback tap) => FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white, minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 20), shape: const StadiumBorder()),
          onPressed: tap,
          child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        );
    Widget soft(String label, VoidCallback tap) => TextButton(
          style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 14), shape: const StadiumBorder()),
          onPressed: tap,
          child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        );
    return [
      if (move != null)
        main(tr('Vorschlag ansehen'), () async {
          if (!await confirmChange(context, tr('Termin ändern?'), move.detail)) return;
          await app.acceptMove(move.id);
          app.notifier.markDone(i!);
        })
      else if (i != null && i.target != null)
        main(tr('Öffnen'), () {
          app.notifier.markRead(i);
          Navigator.of(context).popUntil((r) => r.isFirst);
          app.openConversationById(i.target!);
          context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
        })
      else if (i != null)
        main(tr('Erledigt'), done)
      else
        main(t.action, () => t.run != null ? t.run!() : t.open?.call(context)),
      if (i != null && (move != null || i.target != null)) soft(tr('Erledigt'), done),
      PopupMenuButton<Duration>(
        tooltip: tr('Wann soll ich dich erinnern?'),
        onSelected: (d) async {
          final text = '${tr('Kommt wieder:')} ${snoozeTime(DateTime.now().add(d))}';
          if (i != null) {
            final (due, at, read) = (i.due, i.at, i.read);
            undoBar(text, () => app.notifier.unsnooze(i, due: due, at: at, read: read));
            await app.notifier.snooze(i, d);
          } else {
            undoBar(text, () => app.unsnoozeThing(t.id));
            await app.snoozeThing(t.id, t.kind, t.title, d);
          }
        },
        itemBuilder: (_) => [for (final (label, d) in snoozeChoices) PopupMenuItem(value: d, child: Text(tr(label)))],
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13.5),
          child: Text(tr('Später'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: ink)),
        ),
      ),
      if (t.drop != null)
        soft(t.drop!.$1, () {
          final (label, act, undo) = t.drop!;
          act();
          undoBar(label, undo);
        }),
    ];
  }

  // ------------------------------------------------------------ Suche

  Widget _hits(BuildContext context, AppController app, List<TimelineItem> all, double side, bool wide) {
    final words = _text.text.trim().toLowerCase().split(RegExp(r'\s+'));
    final found = [for (final i in all) if (i.kind != 'archiv' && words.every((w) => i.search.contains(w) || i.title.toLowerCase().contains(w))) i]..sort((a, b) => b.time.compareTo(a.time));
    final c = AppColors.of(context);
    if (found.isEmpty) return Center(child: Text(tr('Nichts gefunden.'), style: TextStyle(fontSize: 15, color: c.muted)));
    final now = DateTime.now();
    String? last;
    return ListView(padding: EdgeInsets.fromLTRB(side, 4, side, 120), children: [
      for (final i in found.take(_limit)) ...[
        if ('${dayMonth(i.time)}${i.time.year == now.year ? '' : ' ${i.time.year}'}' case final d when d != last)
          Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 8), child: Text(last = d, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.muted))),
        _card(context, app, TimelineBundle([i]), now, wide),
      ],
      if (found.length > _limit) Center(child: TextButton(onPressed: () => setState(() => _limit += 100), child: Text('${tr('Mehr zeigen')} (${found.length - _limit})'))),
    ]);
  }

  // ------------------------------------------------------------ Rechts: das Ergebnis (breite Fenster)

  Widget _pane(BuildContext context, AppController app, List<TimelineItem> all) {
    final runs = [for (final i in all) if (i.data is FeedRun) i]..sort((a, b) => b.time.compareTo(a.time));
    final i = runs.where((x) => x.id == _shown).firstOrNull ?? runs.firstOrNull;
    if (i == null) {
      return Center(child: Text(tr('Hier liest du Ergebnisse, ohne die Liste zu verlassen.'), style: TextStyle(fontSize: 15, color: AppColors.of(context).muted)));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(4, 8, 20, 120), children: [_RunView(id: i.id, onPick: (id) => setState(() => _shown = id))]);
  }
}

/// Ein Ergebnis ganz, darunter die früheren Ausgaben derselben Aufgabe.
class _RunView extends StatelessWidget {
  const _RunView({required this.id, required this.onPick});
  final String id;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    String key(FeedRun r) => 'run:${r.originId}:${r.time.microsecondsSinceEpoch}';
    final runs = feedRuns(app.feed.entries, null);
    final r = runs.where((x) => key(x) == id).firstOrNull;
    if (r == null) return Padding(padding: const EdgeInsets.all(24), child: Text(tr('Dieses Ergebnis gibt es nicht mehr.')));
    final others = r.isVoice ? const <FeedRun>[] : [for (final x in runs) if (x.originId == r.originId && !identical(x, r) && key(x) != id) x];
    final now = DateTime.now();
    String label(DateTime t) {
      final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
      final hm = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
      return days == 0 ? hm : days == 1 ? '${tr('Gestern')} $hm' : '${t.day}.${t.month}. $hm';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FeedRunCard(key: ValueKey(id), item: r, unread: false, expanded: true, onToggle: null),
      if (others.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(6, 10, 6, 8), child: Text(tr('Andere Ausgaben'), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in others.take(14))
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 16)),
              onPressed: () {
                app.markFeedRead(x.entries);
                onPick(key(x));
              },
              child: Text(label(x.time)),
            ),
        ]),
      ],
    ]);
  }
}

class _RunPage extends StatefulWidget {
  const _RunPage({required this.id, required this.title});
  final String id, title;

  @override
  State<_RunPage> createState() => _RunPageState();
}

class _RunPageState extends State<_RunPage> {
  late String _id = widget.id;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: JAppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: ListView(padding: EdgeInsets.fromLTRB(Ui.sidePad(context), 8, Ui.sidePad(context), 120), children: [_RunView(id: _id, onPick: (id) => setState(() => _id = id))]),
      );
}
