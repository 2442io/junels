// Tagesfaden: das Dashboard am Handy. Jede Sache steht genau einmal da. Oben, was kommt (zu, mit Anzahl), darunter
// groß „Jetzt“ mit allem, was offen, in Arbeit oder heute neu ist, darunter, was war (zu, mit Anzahl). Farbe und Symbol sagen, woher sie stammt.
// threadNodes() ist reine Logik und wird in den Tests geprüft.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/board.dart';
import '../state/notifications.dart';
import '../state/timeline.dart';
import 'board_view.dart';
import 'home_parts.dart';
import 'nav.dart';
import 'quick_menu.dart' show areaAgent, areaChat, areaVoice, onArea;
import 'standup_page.dart' show StandupCard;
import 'theme.dart';
import 'timeline_page.dart';

const areaRoutine = Color(0xFFDCCFFB);

enum ThreadCat {
  chat('Chat', Icons.chat_bubble_outline, areaChat),
  voice('Voice', Icons.graphic_eq, areaVoice),
  agent('Agent', Icons.auto_awesome_outlined, areaAgent),
  routine('Routine', Icons.autorenew, areaRoutine),

  /// Gehört zu keinem Bereich: Termine, Updates, Hinweise
  other('', Icons.event_outlined, Color(0xFFFFFFFF));

  const ThreadCat(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;

  static ThreadCat of(BoardFrom f) => switch (f) {
        BoardFrom.voice => voice,
        BoardFrom.chat => chat,
        BoardFrom.auto || BoardFrom.flow || BoardFrom.watch || BoardFrom.reminder => routine,
        BoardFrom.memory || BoardFrom.update => other,
        _ => agent,
      };
}

ThreadCat catOf(TimelineItem i) {
  if (i.kind == 'gespräch' || i.kind == 'mitschrift') return ThreadCat.voice;
  if (i.kind == 'erledigt') return ThreadCat.agent;
  return switch (i.data) {
    final Conversation c => ThreadCat.of(boardFrom(c).$1),
    final InboxItem n => n.kind == NotifyKind.erinnerung || n.source.contains(RegExp(r'^(flow|prompt|watch):')) ? ThreadCat.routine : ThreadCat.other,
    _ => i.kind == 'ergebnis' ? ThreadCat.of(boardFromId(i.series) ?? BoardFrom.agent) : ThreadCat.other,
  };
}

ThreadCat nextCat(String id) => id.startsWith('prompt:') || id.startsWith('flow:') || id.startsWith('note:') ? ThreadCat.routine : ThreadCat.other;

enum ThreadKind { older, past, quiet, now, work, plan, fold }

class ThreadNode {
  const ThreadNode(this.id, this.kind, this.cat, this.when, this.title, this.text, {this.fresh = false, this.problem = false, this.item, this.next, this.board, this.count = 0, this.news = 0});
  final String id, when, title, text;
  final ThreadKind kind;
  final ThreadCat cat;
  final bool fresh, problem;
  final TimelineItem? item;
  final TimelineNext? next;
  final BoardItem? board;

  /// Bei Klappzeilen: wie viele Einträge, wie viele davon ungelesen
  final int count, news;

  /// Zeile, die aufklappt statt zu öffnen
  bool get folds => id.startsWith('fold:');
}

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
int _daysAgo(DateTime t, DateTime now) => DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;

/// Der Faden von oben nach unten: Kommt noch (Klappzeile), Jetzt, Vergangen (Klappzeile). Aufgeklappt läuft die Zeit
/// überall gleich: oben das Späteste. [only] = nur diese Kategorie, [open] = aufgeklappte Zeilen.
List<ThreadNode> threadNodes({
  required List<TimelineItem> timeline,
  required List<TimelineNext> next,
  required DateTime now,
  List<BoardItem> work = const [],
  List<BoardItem> fresh = const [],
  Set<String> skip = const {},
  ThreadCat? only,
  Set<String> open = const {},
  int most = 4,
}) {
  final busy = {for (final w in work) if (w.conv != null) w.conv!.id};
  final boards = {for (final f in fresh) if (f.conv != null) f.conv!.id: f};
  String? convId(TimelineItem i) => i.data is Conversation ? (i.data as Conversation).id : null;
  String label(DateTime t) => switch (_daysAgo(t, now)) { <= 0 => _hm(t), 1 => tr('Gestern'), _ => '${t.day}.${t.month}.' };
  final out = <ThreadNode>[];

  // ---- Kommt noch: heute und die nächsten sechs Tage
  final soon = [
    for (final n in next)
      if ((only == null || nextCat(n.id) == only) && (n.allDay || n.at.isAfter(now)) && _daysAgo(n.at, now) > -7) n
  ];
  if (soon.isNotEmpty) {
    final n = soon.first;
    final w = n.allDay && _daysAgo(n.at, now) >= 0 ? tr('Heute') : whenText(n.at, now, allDay: n.allDay).replaceFirst('${tr('heute')} ', '');
    out.add(ThreadNode('fold:next', ThreadKind.fold, ThreadCat.other, '', tr('Kommt noch'), '${w[0].toUpperCase()}${w.substring(1)} ${tr(n.title)}', count: soon.length));
    if (open.contains('fold:next')) {
      for (final n in soon.take(12).toList().reversed) {
        final d = _daysAgo(n.at, now);
        final cat = nextCat(n.id);
        final day = d >= 0 ? '' : (d == -1 ? tr('Morgen') : dayName(n.at.weekday));
        out.add(ThreadNode(n.id, ThreadKind.plan, cat, d < 0 ? (isEnglish ? day.substring(0, 3) : (d == -1 ? day : day.substring(0, 2))) : (n.allDay ? tr('Heute') : _hm(n.at)), tr(n.title),
            [if (d < 0 && !n.allDay) _hm(n.at), if (cat == ThreadCat.routine && !n.id.startsWith('note:')) tr('Läuft von selbst') else if (n.id.startsWith('note:')) tr('Erinnerung') else if (n.id == 'event') tr('Termin')].join(' · '),
            next: n));
      }
    }
  }

  // ---- Jede Reihe nur einmal (neueste Ausgabe), nichts doppelt zu „Wartet auf dich“ oder dem, was gerade läuft
  final seen = <String>{};
  final all = [
    for (final t in [...timeline]..sort((a, b) => b.time.compareTo(a.time)))
      if (!t.quiet && t.kind != 'archiv' && !t.time.isAfter(now) && !skip.contains(convId(t)) && !busy.contains(convId(t)) && (only == null || catOf(t) == only))
        if (t.series.isEmpty || seen.add('${_daysAgo(t.time, now)}|${t.series}')) t
  ];
  ThreadNode node(TimelineItem t) => ThreadNode(
        t.id, t.fresh || t.problem || !const {ThreadCat.routine, ThreadCat.other}.contains(catOf(t)) ? ThreadKind.past : ThreadKind.quiet, catOf(t), label(t.time), t.title, t.text,
        fresh: t.fresh, problem: t.problem, item: t, board: boards[convId(t)]);

  // ---- Jetzt: was läuft und was heute neu dazukam
  out.add(ThreadNode('now', ThreadKind.now, ThreadCat.other, _hm(now), tr('Jetzt'), ''));
  for (final w in work) {
    final cat = ThreadCat.of(w.from);
    if (only == null || cat == only) out.add(ThreadNode(w.id, ThreadKind.work, cat, '', w.title, w.sub.isEmpty ? w.state : w.sub, board: w));
  }
  // Neues ohne Platz im Zeitlauf (Update)
  final known = {for (final t in all) if (convId(t) != null) convId(t)};
  for (final f in fresh) {
    if (f.conv != null && (known.contains(f.conv!.id) || skip.contains(f.conv!.id))) continue;
    final cat = ThreadCat.of(f.from);
    if (only == null || cat == only) out.add(ThreadNode(f.id, ThreadKind.work, cat, '', f.title, f.sub.isEmpty ? f.state : f.sub, fresh: true, board: f));
  }
  final news = [for (final t in all) if (t.fresh && _daysAgo(t.time, now) == 0) t].take(most).toList();
  out.addAll([for (final t in news) node(t)]);

  // ---- Vergangen: der Rest von heute und gestern; Ungelesenes von früher geht nicht verloren
  final was = [
    for (final t in all)
      if (!news.contains(t) && (only != null || _daysAgo(t.time, now) <= 1 || t.fresh && _daysAgo(t.time, now) < 8)) t
  ];
  if (was.isNotEmpty) {
    out.add(ThreadNode('fold:past', ThreadKind.fold, ThreadCat.other, '', tr('Vergangen'), {for (final t in was) t.title}.take(3).join(', '), count: was.length, news: was.where((t) => t.fresh).length));
    if (open.contains('fold:past')) {
      const cap = 12;
      out.addAll([for (final t in was.take(cap)) node(t)]);
      out.add(ThreadNode('older', ThreadKind.older, ThreadCat.other, '', was.length > cap ? '${was.length - cap} ${tr('weitere im Zeitlauf')}' : tr('Ganzer Zeitlauf'), ''));
    }
  }
  return out;
}

/// Kategorien zum Antippen und darunter der Faden.
class DayThread extends StatefulWidget {
  const DayThread({super.key, required this.app, required this.items, required this.timeline, required this.now, this.lead});
  final AppController app;
  final List<BoardItem> items;
  final List<TimelineItem> timeline;
  final DateTime now;

  /// Steht unter „Jetzt“: was auf dich wartet
  final Widget? Function(List<BoardItem> need)? lead;

  /// Gewählte Kategorie, für die Sitzung gemerkt
  static ThreadCat? only;

  @override
  State<DayThread> createState() => _DayThreadState();
}

class _DayThreadState extends State<DayThread> {
  final _open = <String>{};

  void _tap(BuildContext context, ThreadNode n) {
    if (n.folds) {
      setState(() {
        if (n.id == 'fold:past' && DayThread.only != null) {
          _open.contains('shut:past') ? _open.remove('shut:past') : _open.add('shut:past');
          _open.remove('fold:past');
        } else {
          _open.contains(n.id) ? _open.remove(n.id) : _open.add(n.id);
        }
      });
    } else if (n.id == 'older') {
      openDay(context);
    } else if (n.board != null) {
      n.board!.open(context);
    } else if (n.item != null) {
      openTimelineItem(context, n.item!);
    } else if (n.next != null) {
      final id = n.next!.id;
      id.startsWith('prompt:') || id.startsWith('flow:') ? openSection(context, AppSection.tasks) : openDay(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    List<BoardItem> group(BoardGroup g) => [for (final i in widget.items) if (i.group == g) i];
    List<ThreadNode> nodes(ThreadCat? only) => threadNodes(
          timeline: widget.timeline,
          next: collectNext(app, widget.now),
          now: widget.now,
          work: group(BoardGroup.work),
          fresh: group(BoardGroup.fresh),
          skip: {for (final i in group(BoardGroup.need)) if (i.conv != null) i.conv!.id},
          only: only,
          // Wer eine Kategorie wählt, will sie sehen: dann ist „Vergangen“ offen
          open: {..._open, if (only != null && !_open.contains('shut:past')) 'fold:past'},
        );
    final all = nodes(null);
    final only = DayThread.only;
    final list = only == null ? all : nodes(only);
    final at = list.indexWhere((n) => n.kind == ThreadKind.now);
    final lead = widget.lead?.call([for (final i in group(BoardGroup.need)) if (only == null || ThreadCat.of(i.from) == only) i]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (i, k) in <ThreadCat?>[null, ThreadCat.chat, ThreadCat.voice, ThreadCat.agent, ThreadCat.routine].indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(flex: k == ThreadCat.routine ? 23 : 20, child: _chip(context, k, all.any((n) => n.fresh && n.cat == k))),
        ],
      ]),
      const SizedBox(height: 12),
      for (final (i, n) in list.indexed) ...[
        if (n.kind == ThreadKind.fold) _fold(context, n) else _row(context, n, first: i == at || list[i - 1].kind == ThreadKind.fold, last: i == list.length - 1 || list[i + 1].kind == ThreadKind.fold && i != at - 1, future: i < at),
        if (i == at && (only == null || only == ThreadCat.agent)) StandupCard(app: app),
        if (i == at && lead != null) lead,
        if (i == at && lead == null && (i == list.length - 1 || list[i + 1].kind == ThreadKind.fold))
          Padding(
            padding: const EdgeInsets.fromLTRB(112, 0, 8, 14),
            child: Text(only == null ? tr('Alles erledigt, gerade wartet nichts.') : tr('Hier ist gerade nichts offen.'), style: const TextStyle(fontSize: 15.5, height: 1.4)),
          ),
      ],
    ]);
  }

  Widget _chip(BuildContext context, ThreadCat? k, bool fresh) {
    final scheme = Theme.of(context).colorScheme;
    final on = DayThread.only == k;
    final color = k?.color ?? scheme.onSurface;
    final ink = on ? (k == null ? scheme.surface : onArea) : scheme.onSurface;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? color : scheme.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => DayThread.only = on ? null : k),
          child: SizedBox(
            height: 62,
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(k?.icon ?? Icons.dashboard_outlined, size: 21, color: on ? ink : color),
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(child: Text(tr(k?.label ?? 'Alle'), style: TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w600, color: ink))),
                  ),
                ]),
              ),
              if (fresh && !on) Positioned(right: 12, top: 10, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle))),
            ]),
          ),
        ),
      ),
    );
  }

  /// „Kommt noch“ und „Vergangen“: eine Zeile mit Anzahl, aufklappbar
  Widget _fold(BuildContext context, ThreadNode n) {
    final scheme = Theme.of(context).colorScheme;
    final past = n.id == 'fold:past';
    final open = _open.contains(n.id) || past && DayThread.only != null && !_open.contains('shut:past');
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Semantics(
        button: true,
        expanded: open,
        child: Material(
          color: scheme.surface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _tap(context, n),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(children: [
                Icon(past ? Icons.history : Icons.event_outlined, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600))),
                      const SizedBox(width: 8),
                      Container(
                        constraints: const BoxConstraints(minWidth: 24),
                        height: 24,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                        child: Text('${n.count}', style: const TextStyle(fontSize: 13.5, height: 1.1, fontWeight: FontWeight.w600)),
                      ),
                      if (n.news > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          height: 24,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          decoration: BoxDecoration(color: areaRoutine, borderRadius: BorderRadius.circular(12)),
                          child: Text('${n.news} ${tr('neu')}', style: const TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w600, color: onArea)),
                        ),
                      ],
                    ]),
                    if (!open && n.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(n.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.35))),
                  ]),
                ),
                const SizedBox(width: 8),
                Icon(open ? Icons.expand_less : Icons.expand_more, size: 24),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, ThreadNode n, {required bool first, required bool last, required bool future}) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    const mint = areaVoice;
    final grey = scheme.onSurface.withValues(alpha: 0.3);
    final soft = n.kind == ThreadKind.older || n.kind == ThreadKind.quiet || n.kind == ThreadKind.plan;
    final isNow = n.kind == ThreadKind.now;
    final color = n.problem ? c.red : (isNow ? mint : n.cat.color);
    final icon = n.problem
        ? Icons.error_outline
        : isNow
            ? Icons.circle
            : n.kind == ThreadKind.older
                ? Icons.history
                : n.board?.from == BoardFrom.update
                    ? Icons.system_update_alt
                    : n.cat == ThreadCat.other && n.item != null
                        ? Icons.notifications_none
                        : n.cat.icon;
    final ring = BoxDecoration(shape: BoxShape.circle, color: soft ? null : color, border: soft && n.kind != ThreadKind.plan ? Border.all(color: color, width: 2) : null);
    Widget dot = Container(width: 36, height: 36, decoration: ring, child: Icon(icon, size: isNow ? 9 : 19, color: soft ? color : onArea));
    if (n.kind == ThreadKind.plan) dot = CustomPaint(painter: _Dashed(color), child: dot);
    if (n.kind == ThreadKind.work && (n.board?.busy ?? false)) {
      dot = Stack(alignment: Alignment.center, children: [dot, SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.onSurface))]);
    }
    final label = Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Align(
        alignment: Alignment.topRight,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(n.when, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: isNow ? FontWeight.w600 : FontWeight.w500, color: isNow ? mint : null))),
      ),
    );
    final Widget body;
    if (isNow) {
      body = Padding(padding: const EdgeInsets.fromLTRB(16, 16, 8, 16), child: Text(n.title, style: const TextStyle(fontSize: 21, height: 1.1, fontWeight: FontWeight.w600, color: mint)));
    } else {
      final board = n.board;
      final pill = n.fresh || board != null;
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: soft ? Colors.transparent : scheme.surface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _tap(context, n),
            onLongPress: board == null ? null : () => showBoardSheet(context, widget.app, board.id),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, soft ? 7 : 12, pill ? 4 : 12, soft ? 7 : 13),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.3, fontWeight: soft ? FontWeight.w500 : FontWeight.w600)),
                    if (n.text.isNotEmpty) Text(n.text, maxLines: soft ? 1 : 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.35)),
                  ]),
                ),
                if (pill) _pill(context, n, color),
              ]),
            ),
          ),
        ),
      );
    }
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 52, child: label),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Column(children: [
            Container(width: 3, height: 9, color: first ? Colors.transparent : (future ? grey : mint)),
            dot,
            Expanded(child: Container(width: 3, color: last ? Colors.transparent : (future ? grey : mint))),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(child: body),
      ]),
    );
  }

  /// „Neu“, bei Chats und Aufträgen zugleich der Knopf für Antworten, Gelesen, Später
  Widget _pill(BuildContext context, ThreadNode n, Color color) {
    final board = n.board;
    final face = Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: n.fresh ? color : Colors.transparent, borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (n.fresh) Text(tr('Neu'), style: const TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w600, color: onArea)),
        if (n.fresh && board != null) const SizedBox(width: 3),
        if (board != null) Icon(Icons.more_horiz, size: 18, color: n.fresh ? onArea : Theme.of(context).colorScheme.onSurface),
      ]),
    );
    if (board == null) return Padding(padding: const EdgeInsets.only(left: 6, right: 8), child: face);
    return Tooltip(
      message: tr('Antworten, später, beenden'),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => showBoardSheet(context, widget.app, board.id),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9), child: face),
      ),
    );
  }
}

/// Gestrichelter Ring: kommt erst
class _Dashed extends CustomPainter {
  _Dashed(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 1);
    for (var i = 0; i < 14; i++) {
      canvas.drawArc(r, i * 6.28318 / 14, 0.27, false, p);
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}
