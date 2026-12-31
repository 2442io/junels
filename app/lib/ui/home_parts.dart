// Bausteine der Startseite: Gruß mit Wetter, je eine Karte für Chat, Voice und Agent, und die Tagesleiste rechts.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/board.dart';
import '../state/guide.dart';
import '../state/timeline.dart';
import 'area_page.dart';
import 'board_view.dart';
import 'junels_bell.dart';
import 'mac_sidebar.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'start_bar.dart' show ModelChip;
import 'theme.dart';
import 'timeline_page.dart';

// ---------------------------------------------------------------- Kopf

IconData skyIcon(String kind, bool night) => switch (kind) {
      'sun' => night ? Icons.nightlight_outlined : Icons.wb_sunny_outlined,
      'partly' => night ? Icons.nights_stay_outlined : Icons.wb_cloudy_outlined,
      'rain' => Icons.water_drop_outlined,
      'snow' => Icons.ac_unit,
      'storm' => Icons.thunderstorm_outlined,
      'fog' => Icons.foggy,
      _ => Icons.cloud_outlined,
    };

/// Das Wetter in einer Zeile: „6°, leichter Regen in Wien“.
class WeatherLine extends StatelessWidget {
  const WeatherLine({super.key, required this.kind, required this.temp, required this.text, required this.night, this.onTap});
  final String kind, text;
  final int temp;
  final bool night;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(skyIcon(kind, night), size: 24, color: areaChat),
            const SizedBox(width: 10),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '$temp°', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (text.isNotEmpty) TextSpan(text: ', $text'),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ]),
        ),
      );
}

class HomeHead extends StatelessWidget {
  const HomeHead({super.key, required this.app, required this.greet, required this.sub, required this.weather, required this.wide});
  final AppController app;
  final String greet, sub;
  final Widget? weather;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final stuck = !app.canChat || app.status == EngineStatus.loading || app.status == EngineStatus.error;
    // Am Mac stehen Suche und Zeitlauf in der Leiste links
    final icons = !MacSidebar.shown;
    final title = Text(greet, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: wide ? 32 : 27, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: -0.3));
    final line = sub.isEmpty ? null : Text(sub, style: TextStyle(fontSize: wide ? 17 : 15.5, height: 1.4));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: wide ? CrossAxisAlignment.end : CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, if (wide && line != null) ...[const SizedBox(height: 6), line]]),
        ),
        const SizedBox(width: 12),
        if (stuck) ...[ModelChip(app: app, maxWidth: wide ? 220 : 130), const SizedBox(width: 6)],
        if (wide && weather != null) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: weather!),
        if (icons) ...[
          IconButton(tooltip: tr('Suchen'), icon: const Icon(Icons.search), onPressed: () => showQuickMenu(context, search: true)),
          const JunelsBell(),
        ],
      ]),
      if (!wide && weather != null) Align(alignment: Alignment.centerLeft, child: weather!),
      if (!wide && line != null) Padding(padding: const EdgeInsets.only(top: 2), child: line),
    ]);
  }
}

// ---------------------------------------------------------------- Drei Spuren

/// Zu welchem Bereich ein Eintrag gehört (null = keiner, zum Beispiel ein Update).
String? laneOf(BoardFrom f) => switch (f) {
      BoardFrom.voice => 'voice',
      BoardFrom.chat || BoardFrom.reminder => 'chat',
      BoardFrom.memory || BoardFrom.update => null,
      _ => 'agent',
    };

/// Was in den drei Spuren steht: erst was läuft, dann was neu ist. Der Rest steht darunter.
Map<String, BoardItem> laneItems(List<BoardItem> items) {
  final out = <String, BoardItem>{};
  for (final g in [BoardGroup.work, BoardGroup.fresh]) {
    for (final i in items) {
      final l = laneOf(i.from);
      if (i.group == g && l != null) out.putIfAbsent(l, () => i);
    }
  }
  return out;
}

class HomeLanes extends StatelessWidget {
  const HomeLanes({super.key, required this.app, required this.items, required this.timeline, required this.wide, this.skip = const {}});
  final AppController app;
  final Map<String, BoardItem> items;
  final List<TimelineItem> timeline;
  final bool wide;

  /// Sachen, die schon oben in „Wartet auf dich“ stehen
  final Set<String> skip;

  @override
  Widget build(BuildContext context) {
    final groups = menuGroups(app);
    Widget lane(String key) {
      final g = groups.firstWhere((x) => x.key == key);
      final i = items[key];
      if (i != null) return _Lane(app: app, group: g, wide: wide, item: i, title: i.title, sub: i.sub.isEmpty ? i.state : i.sub, trail: i.busy ? tr('läuft') : tr('neu'), action: _verb(key, i), open: (c) => i.open(c));
      final last = timeline
          .where((t) =>
              !t.quiet &&
              !(t.data is Conversation && skip.contains((t.data as Conversation).id)) &&
              switch (key) { 'chat' => t.kind == 'chat', 'voice' => t.kind == 'gespräch' || t.kind == 'mitschrift', _ => t.kind == 'ergebnis' })
          .fold<TimelineItem?>(null, (a, b) => a == null || b.time.isAfter(a.time) ? b : a);
      if (last != null) {
        return _Lane(app: app, group: g, wide: wide, title: last.title, sub: last.text, trail: clock(last.time), action: tr(key == 'chat' ? 'Weiterschreiben' : 'Ansehen'), open: (c) => openTimelineItem(c, last));
      }
      final first = g.targets[key == 'agent' ? 1 : 0];
      return _Lane(app: app, group: g, wide: wide, title: first.title, sub: first.sub, action: first.action, open: first.open);
    }

    const keys = ['chat', 'voice', 'agent'];
    if (!wide) return Column(children: [for (final k in keys) Padding(padding: const EdgeInsets.only(bottom: 8), child: lane(k))]);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (n, k) in keys.indexed) ...[if (n > 0) const SizedBox(width: 12), Expanded(child: lane(k))],
      ]),
    );
  }

  static String _verb(String key, BoardItem i) => i.busy
      ? tr('Zuschauen')
      : i.error
          ? tr('Ansehen')
          : key == 'chat'
              ? tr('Weiterlesen')
              : tr('Ansehen');

  /// „12:40“, „Gestern“ oder „28.12.“
  static String clock(DateTime t) {
    final n = DateTime.now();
    final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
    return days <= 0 ? '${t.hour}:${t.minute.toString().padLeft(2, '0')}' : days == 1 ? tr('Gestern') : '${t.day}.${t.month}.';
  }
}

class _Lane extends StatelessWidget {
  const _Lane({required this.app, required this.group, required this.wide, required this.title, required this.sub, required this.action, required this.open, this.item, this.trail = ''});
  final AppController app;
  final MenuGroup group;
  final bool wide;
  final BoardItem? item;
  final String title, sub, action, trail;
  final void Function(BuildContext) open;

  /// Bei einer Begleitung: (erledigte, alle Schritte)
  (int, int)? get _steps {
    final x = item?.conv;
    if (x == null || item?.busy != true || app.isLocked(x)) return null;
    final g = Guide.of(x);
    return g == null || g.steps.length < 2 || g.steps.length > 8 ? null : (g.done, g.steps.length);
  }

  /// Antworten, verschieben, beenden: die ganze Karte in einem Blatt
  void _more(BuildContext context) {
    final id = item!.id;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (ctx) => ListenableBuilder(
        listenable: app,
        builder: (ctx, _) {
          final now = boardItems(app).where((x) => x.id == id).firstOrNull;
          if (now == null) {
            // erledigt oder verschoben: Blatt schließt sich
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted && (ModalRoute.of(ctx)?.isCurrent ?? false)) Navigator.of(ctx).pop();
            });
            return const SizedBox(height: 40);
          }
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
              child: BoardCard(app: app, item: now),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = group.color!;
    final c = AppColors.of(context);
    final dots = item == null
        ? null
        : IconButton(tooltip: tr('Antworten, später, beenden'), constraints: const BoxConstraints(minWidth: 44, minHeight: 44), icon: const Icon(Icons.more_horiz, size: 22), onPressed: () => _more(context));
    final problem = item?.error ?? false;
    if (!wide) {
      return Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 66),
            padding: EdgeInsets.fromLTRB(18, 10, dots == null ? 18 : 6, 10),
            child: Row(children: [
              Icon(problem ? Icons.error_outline : group.icon, size: 24, color: problem ? c.red : color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
                  if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.4)),
                ]),
              ),
              if (trail.isNotEmpty) ...[const SizedBox(width: 10), Text(trail, style: const TextStyle(fontSize: 14))],
              if (dots != null) dots,
            ]),
          ),
        ),
      );
    }
    final steps = _steps;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 12, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 44,
              child: Row(children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => openLane(context, group),
                    child: Row(children: [
                      Icon(group.icon, size: 23, color: color),
                      const SizedBox(width: 10),
                      Flexible(child: Text(group.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: color))),
                    ]),
                  ),
                ),
                if (dots == null && trail.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 6), child: Text(trail, style: const TextStyle(fontSize: 14))),
                if (dots != null) dots,
              ]),
            ),
            const SizedBox(height: 4),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17.5, height: 1.3, fontWeight: FontWeight.w600)),
            if (sub.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.4, color: problem ? c.red : null)),
            ],
            if (steps != null) ...[
              const SizedBox(height: 12),
              Semantics(
                label: '${steps.$1} ${tr('von')} ${steps.$2}',
                child: Row(children: [
                  for (var i = 0; i < steps.$2; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(child: Container(height: 5, decoration: BoxDecoration(color: i < steps.$1 ? color : scheme.onSurface.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(3)))),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 16),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: onArea, minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 18), shape: const StadiumBorder()),
              onPressed: () => open(context),
              child: Text(action.isEmpty ? tr('Öffnen') : action, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Dein Tag

class DayEntry {
  const DayEntry(this.when, this.title, this.sub, this.open, {this.now = false, this.future = false});
  final String when, title, sub;
  final void Function(BuildContext) open;
  final bool now, future;
}

/// Heute auf einen Blick: was war, was läuft, was kommt.
List<DayEntry> dayEntries(AppController app, List<TimelineItem> timeline, List<BoardItem> items, DateTime now, {int before = 3, int after = 3}) {
  final work = [for (final i in items) if (i.group == BoardGroup.work) i];
  final busy = {for (final i in work) i.conv?.id};
  final seen = <String>{};
  final past = [
    for (final t in [...timeline]..sort((a, b) => b.time.compareTo(a.time)))
      if (!t.quiet &&
          t.kind != 'archiv' &&
          t.time.year == now.year &&
          t.time.month == now.month &&
          t.time.day == now.day &&
          !t.time.isAfter(now) &&
          !(t.data is Conversation && busy.contains((t.data as Conversation).id)) &&
          // Wiederholungen nur einmal
          (t.series.isEmpty || seen.add(t.series)))
        t
  ].take(before).toList().reversed;
  final next = [for (final n in collectNext(app, now)) if (n.at.difference(now) < const Duration(days: 7)) n].take(after);
  return [
    for (final t in past) DayEntry(HomeLanes.clock(t.time), t.title, t.text, (c) => openTimelineItem(c, t)),
    for (final i in work.take(2)) DayEntry(tr('Jetzt'), i.title, i.sub.isEmpty ? i.state : i.sub, i.open, now: true),
    if (work.isEmpty) DayEntry(tr('Jetzt'), '', '', (_) {}, now: true),
    for (final n in next)
      DayEntry(n.at.isAfter(now) ? _cap(whenText(n.at, now, allDay: n.allDay)) : tr('Jetzt'), tr(n.title), n.id.startsWith('prompt:') || n.id.startsWith('flow:') ? tr('Läuft von selbst') : '',
          (c) => n.id.startsWith('prompt:') ? openSection(c, AppSection.tasks) : n.id.startsWith('flow:') ? openSection(c, AppSection.flows) : openDay(c), future: true),
  ];
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

void openDay(BuildContext context) {
  if (MacSidebar.shown) MacSidebar.active.value = tr('Zeitlauf');
  openSection(context, AppSection.inbox);
}

/// „Dein Tag“: am Mac eine Spalte rechts, am Handy eine Karte. Lässt sich einklappen, der Stand bleibt gemerkt.
class DayRail extends StatelessWidget {
  const DayRail({super.key, required this.app, required this.entries, required this.wide});
  final AppController app;
  final List<DayEntry> entries;
  final bool wide;

  static const openWidth = 284.0, closedWidth = 66.0;

  void _flip() {
    app.settings.dayClosed = !app.settings.dayClosed;
    app.saveSettingsNow();
    app.refreshUi();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final closed = app.settings.dayClosed;
    const mint = areaVoice;
    final line = scheme.onSurface.withValues(alpha: 0.26);
    Widget toggle(IconData icon) => IconButton(
          tooltip: closed ? tr('Dein Tag aufklappen') : tr('Dein Tag einklappen'),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: Icon(icon, size: 24),
          onPressed: _flip,
        );
    Widget dot(bool now) => Container(width: 12, height: 12, decoration: BoxDecoration(color: now ? mint : Color.alphaBlend(line, scheme.surface), shape: BoxShape.circle));
    final next = entries.where((e) => e.future).firstOrNull;

    if (closed && wide) {
      // Schmaler Streifen: die Uhrzeiten bleiben zu sehen
      return Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _flip,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              toggle(Icons.chevron_left),
              const SizedBox(height: 10),
              for (final e in entries)
                Tooltip(
                  message: [e.when, e.title].where((s) => s.isNotEmpty).join(' · '),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(children: [
                      dot(e.now),
                      const SizedBox(height: 5),
                      // „Morgen 7:30“ passt nicht in den Streifen: Tag kurz, Uhrzeit darunter
                      Text(e.when.replaceFirst('${_cap(tr('heute'))} ', '').split(' ').map((w) => w.length > 6 ? '${w.substring(0, 2)}.' : w).join('\n'),
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    Widget row(DayEntry e, bool first, bool last) {
      final idle = e.now && e.title.isEmpty;
      return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 12,
            child: Column(children: [
              Container(width: 2, height: 14, color: first ? Colors.transparent : line),
              dot(e.now),
              Expanded(child: Container(width: 2, color: last ? Colors.transparent : line)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Material(
                color: e.now && !idle ? AppColors.of(context).canvas : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: idle ? null : () => e.open(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(e.when.replaceFirst('${_cap(tr('heute'))} ', ''), style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: e.now ? mint : null)),
                      if (e.title.isNotEmpty) Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w500)),
                      if (e.sub.isNotEmpty && wide) Text(e.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.35)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
    }

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 8, closed ? 10 : 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: InkWell(
                onTap: _flip,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: tr('Dein Tag'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    if (closed && next != null) TextSpan(text: '   ${next.when} ${next.title}', style: const TextStyle(fontSize: 14.5)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (!closed)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: mint, minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => openDay(context),
                child: Text(tr('Zeitlauf'), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              ),
            toggle(wide ? Icons.chevron_right : (closed ? Icons.expand_more : Icons.expand_less)),
          ]),
          if (!closed) ...[
            const SizedBox(height: 2),
            for (final (i, e) in entries.indexed) Padding(padding: const EdgeInsets.only(right: 8), child: row(e, i == 0, i == entries.length - 1)),
          ],
        ]),
      ),
    );
  }
}

/// Bereich als eigene Seite öffnen (Mac), Leiste links mit markiert.
void openLane(BuildContext context, MenuGroup g) {
  MacSidebar.active.value = g.title;
  openArea(context, g.key);
}

/// Der Zeitlauf für die Startseite. Alles einzusammeln ist teuer, darum nur neu, wenn sich etwas getan hat.
List<TimelineItem> homeTimeline(AppController app) {
  final n = DateTime.now();
  final last = app.conversations.fold<int>(0, (a, c) => c.updated.microsecondsSinceEpoch > a ? c.updated.microsecondsSinceEpoch : a);
  final key = '${app.conversations.length}|$last|${app.feed.entries.length}|${app.activity.items.length}|${app.notifier.items.length}|${app.bellCount}|${app.current?.id}|${n.day}';
  if (key != _key) {
    _key = key;
    _cached = collectTimeline(app);
  }
  return _cached;
}

String _key = '';
List<TimelineItem> _cached = const [];
