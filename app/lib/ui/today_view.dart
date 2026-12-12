// Startbild im Design „Begleiter“: keine leere Unterhaltung, sondern die Sachen, die Junels für dich in Arbeit hat.
// Oben ein Satz zum Stand, dann „Wartet auf dich“ und „Zuletzt“. Heute und Verlauf sind hier eine Liste.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'system_check.dart';
import 'theme.dart';

class TodayPanel extends StatelessWidget {
  const TodayPanel({super.key, required this.app, required this.greet, this.compact = false, this.recent = 6, this.onAll});
  final AppController app;
  final String greet;

  /// Schmale Spalte (Seitenleiste am Mac): kleinere Schrift.
  final bool compact;

  /// So viele Sachen stehen unter „Zuletzt“; der Rest liegt hinter „Alle zeigen“.
  final int recent;

  /// „Alle zeigen“: die ganze Liste mit Suche und Ordnern öffnen.
  final VoidCallback? onAll;

  static String _upper(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// Kurzer Auszug der letzten Antwort (eine Zeile, ohne Formatierung).
  static String snippet(Conversation c, {int max = 110}) {
    final last = c.entries.lastOrNull;
    if (last == null) return '';
    final t = (last.error ?? last.text).replaceAll(RegExp(r'[*_#>`|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= max ? t : '${t.substring(0, max).trimRight()} …';
  }

  /// Der Satz, mit dem sich Junels meldet: Teile mit ihrer Art (answer | running | action).
  static List<(String, ChatHint)> sentence({required int fresh, required int running, required int need}) => [
        if (need > 0) (need == 1 ? tr('eine Sache wartet auf dich') : '$need ${tr('Sachen warten auf dich')}', ChatHint.action),
        if (running > 0) (running == 1 ? tr('an einer arbeite ich gerade') : '${tr('ich arbeite gerade an')} $running ${tr('Sachen')}', ChatHint.running),
        if (fresh > 0) (fresh == 1 ? tr('eine Antwort ist fertig') : '$fresh ${tr('Antworten sind fertig')}', ChatHint.answer),
      ];

  /// Wann zuletzt etwas geschah: heute die Uhrzeit, sonst „gestern“ oder das Datum.
  static String when(DateTime t, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final days = DateTime(n.year, n.month, n.day).difference(DateTime(t.year, t.month, t.day)).inDays;
    String two(int v) => v.toString().padLeft(2, '0');
    if (days <= 0) return '${two(t.hour)}:${two(t.minute)}';
    if (days == 1) return tr('gestern');
    return '${two(t.day)}.${two(t.month)}.';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final need = <Conversation>[], rest = <Conversation>[];
    int running, fresh;
    final work = <Conversation>[], news = <Conversation>[];
    for (final x in app.conversations) {
      if (AppController.isRoutineChat(x)) continue;
      final h = app.hintFor(x);
      if (h == ChatHint.action || h == ChatHint.question || h == ChatHint.error) {
        need.add(x);
      } else if (h == ChatHint.running || h == ChatHint.queued) {
        work.add(x);
      } else if (h == ChatHint.answer) {
        news.add(x);
      } else if (x.entries.isNotEmpty || x.private) {
        rest.add(x);
      }
    }
    running = work.length;
    fresh = news.length;
    for (final l in [need, work, news, rest]) {
      l.sort((a, b) => b.updated.compareTo(a.updated));
    }
    // Karten zeigen höchstens drei je Art – der Rest steht unter „Früher“
    rest.insertAll(0, [...need.skip(3), ...work.skip(3), ...news.skip(3)]);
    final waiting = app.notifier.visible.where((i) => i.waiting).length + app.memory.pending.length;
    final parts = sentence(fresh: fresh, running: running, need: need.length + waiting);
    final name = app.settings.callName.trim().split(RegExp(r'\s+')).first;
    Color tone(ChatHint h) => switch (h) { ChatHint.answer => c.violet, ChatHint.running => c.mint, _ => c.amber };
    final big = t.headlineSmall?.copyWith(fontSize: compact ? 18 : 22, height: 1.28, fontWeight: FontWeight.w500, letterSpacing: -0.2);
    Widget label(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(s.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.7, color: c.muted)),
        );
    Widget block(List<Widget> rows, {Color? edge}) => Material(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: edge ?? c.border)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), rows[i]],
          ]),
        );
    void open(Conversation x) {
      app.selectConversation(x);
      // Mac: falls gerade ein anderer Bereich offen ist, zurück zur Sache
      context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    }

    final total = need.length + work.length + news.length + rest.length;
    final cards = <Widget>[
      for (final x in need.take(3)) _needCard(context, x, () => open(x)),
      if (waiting > 0)
        SacheCard(
          tone: c.amber,
          kicker: tr('Braucht dich'),
          title: waiting == 1 ? tr('Eine Mitteilung wartet') : '$waiting ${tr('Mitteilungen warten')}',
          sub: tr('Erinnerungen, Freigaben und Gedächtnis-Einträge'),
          action: tr('Ansehen'),
          strong: true,
          compact: compact,
          onTap: () => openSection(context, AppSection.inbox),
        ),
      for (final (i, x) in work.take(3).indexed)
        SacheCard(
          figureSeat: i == 0,
          tone: c.mint,
          kicker: app.hintFor(x) == ChatHint.queued ? tr('Wartet') : tr('Arbeitet'),
          title: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
          sub: app.isLocked(x) ? '' : stepLine(x),
          busy: app.hintFor(x) == ChatHint.running,
          compact: compact,
          selected: app.current?.id == x.id,
          onTap: () => open(x),
        ),
      for (final x in news.take(3))
        SacheCard(
          tone: c.violet,
          kicker: tr('Neu für dich'),
          title: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
          sub: app.isLocked(x) ? '' : snippet(x, max: compact ? 70 : 120),
          compact: compact,
          selected: app.current?.id == x.id,
          onTap: () => open(x),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text.rich(
        TextSpan(children: [
          TextSpan(text: name.isEmpty ? '$greet. ' : '$greet, $name. '),
          if (parts.isEmpty)
            TextSpan(text: tr('Gerade steht nichts an – womit fangen wir an?'))
          else
            for (var i = 0; i < parts.length; i++) ...[
              TextSpan(text: i == 0 ? _upper(parts[i].$1) : parts[i].$1, style: TextStyle(color: tone(parts[i].$2))),
              TextSpan(text: i == parts.length - 1 ? '.' : ', '),
            ],
        ]),
        style: big,
      ),
      if (!app.canChat) ...[
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => openSystemCheck(context),
            icon: const Icon(Icons.speed_outlined, size: 18),
            label: Text(tr('Systemcheck & Modell laden')),
          ),
        ),
      ],
      if (cards.isNotEmpty) const SizedBox(height: 14),
      for (final w in cards) Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
      if (rest.isNotEmpty) ...[
        label(tr('Früher')),
        block([for (final x in rest.take(recent)) _row(context, x)]),
      ],
      if (onAll != null && total > 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextButton(onPressed: onAll, child: Text(rest.length > recent ? '${tr('Alle zeigen')} ($total)' : tr('Suchen, Ordner und mehr'))),
        ),
    ]);
  }

  /// Woran Junels in dieser Sache gerade sitzt: „Schritt 4 · sucht im Web“.
  static String stepLine(Conversation x) {
    final st = x.entries.lastOrNull?.steps.lastOrNull;
    if (st == null) return tr('denkt nach …');
    final what = (st.tool ?? '').isEmpty ? tr('denkt nach …') : st.tool!.replaceAll('_', ' ');
    return '${tr('Schritt')} ${st.step} · $what';
  }

  Widget _needCard(BuildContext context, Conversation x, VoidCallback open) {
    final c = AppColors.of(context);
    final h = app.hintFor(x);
    final locked = app.isLocked(x);
    final pending = x.entries.expand((e) => e.actions).where((a) => a['status'] == 'pending').firstOrNull;
    final who = pending == null ? '' : ((pending['name'] ?? '').isNotEmpty ? pending['name']! : (pending['to'] ?? ''));
    final err = h == ChatHint.error;
    final entry = pending == null ? null : x.entries.firstWhere((e) => e.actions.contains(pending));
    final body = (pending?['body'] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final lastText = x.entries.lastOrNull?.text ?? '';
    final messenger = ScaffoldMessenger.maybeOf(context);
    void answer(String text) {
      // gleich hier antworten – Junels arbeitet in der Sache weiter, du bleibst auf dem Startbild
      app.send(text, target: x);
    }

    return SacheCard(
      tone: err ? c.red : c.amber,
      kicker: err ? tr('Hinweis') : tr('Braucht dich'),
      title: locked ? tr('Privater Chat') : tr(x.title),
      sub: locked
          ? ''
          : pending != null
              ? [
                  tr('Freigabe'),
                  if (who.isNotEmpty) '${tr('an')} $who',
                  if ((pending['subject'] ?? '').isNotEmpty) pending['subject']!,
                  if (body.isNotEmpty && !compact) body.length > 90 ? '${body.substring(0, 90)} …' : body,
                ].join(' · ')
              : snippet(x, max: compact ? 70 : 120),
      actions: [
        if (!locked && pending != null && entry != null)
          (
            tr('Freigeben'),
            () async {
              final msg = await app.runAction(entry, entry.actions.indexOf(pending), approval: 'Du hast auf dem Startbild „Freigeben“ getippt');
              messenger?.showSnackBar(SnackBar(content: Text(tr(msg))));
            }
          ),
        if (!locked && pending == null && h == ChatHint.question && app.canChat && yesNoQuestion(lastText)) ...[
          (tr('Ja'), () => answer(tr('Ja'))),
          (tr('Nein'), () => answer(tr('Nein'))),
        ],
      ],
      action: err || pending != null ? tr('Ansehen') : tr('Antworten'),
      strong: true,
      compact: compact,
      selected: app.current?.id == x.id,
      onTap: open,
    );
  }

  Widget _row(BuildContext context, Conversation x) {
    final c = AppColors.of(context);
    final h = app.hintFor(x);
    final locked = app.isLocked(x);
    final pending = x.entries.expand((e) => e.actions).where((a) => a['status'] == 'pending').firstOrNull;
    final who = pending == null ? '' : ((pending['name'] ?? '').isNotEmpty ? pending['name']! : (pending['to'] ?? ''));
    final (Color tone, IconData icon, String state) = switch (h) {
      ChatHint.action => (c.amber, Icons.touch_app_outlined, pending != null ? tr('Freigabe') : tr('braucht dich')),
      ChatHint.question => (c.amber, Icons.help_outline, tr('Rückfrage')),
      ChatHint.error => (c.red, Icons.error_outline, tr('Fehler')),
      ChatHint.running => (c.mint, Icons.autorenew, tr('läuft')),
      ChatHint.queued => (c.mint, Icons.hourglass_empty, tr('wartet')),
      ChatHint.answer => (c.violet, Icons.mark_chat_unread_outlined, tr('neue Antwort')),
      ChatHint.none => (c.muted, locked ? Icons.lock_outline : Icons.chat_bubble_outline, ''),
    };
    final detail = locked
        ? ''
        : pending != null
            ? [if (who.isNotEmpty) '${tr('an')} $who', if ((pending['subject'] ?? '').isNotEmpty) pending['subject']!].join(' · ')
            : (h == ChatHint.question || h == ChatHint.error ? snippet(x, max: 70) : when(x.updated));
    return _SacheRow(
      icon: icon,
      tone: tone,
      title: locked ? tr('Privater Chat') : tr(x.title),
      sub: [if (state.isNotEmpty) state, if (detail.isNotEmpty) detail].join(' · '),
      busy: h == ChatHint.running,
      selected: app.current?.id == x.id,
      onTap: () {
        app.selectConversation(x);
        // Mac: falls gerade ein anderer Bereich offen ist, zurück zur Sache
        context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
      },
    );
  }
}

class _SacheRow extends StatelessWidget {
  const _SacheRow({required this.icon, required this.tone, required this.title, required this.sub, required this.onTap, this.busy = false, this.selected = false});
  final IconData icon;
  final Color tone;
  final String title, sub;
  final VoidCallback onTap;
  final bool busy, selected;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        color: selected ? c.mint.withValues(alpha: 0.14) : null,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(children: [
          SizedBox(width: 24, child: Icon(icon, size: 19, color: tone)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ],
            ]),
          ),
          if (busy) ...[
            const SizedBox(width: 10),
            const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ]),
      ),
    );
  }
}

/// Eine Sache als Karte: Zustand oben (Farbe wie die Figur), Titel, eine Zeile dazu – und höchstens ein Knopf.
class SacheCard extends StatelessWidget {
  const SacheCard({
    super.key,
    required this.tone,
    required this.kicker,
    required this.title,
    required this.onTap,
    this.sub = '',
    this.action,
    this.actions = const [],
    this.figureSeat = false,
    this.strong = false,
    this.busy = false,
    this.compact = false,
    this.selected = false,
  });
  final Color tone;
  final String kicker, title, sub;
  final String? action;

  /// Antworten mit einem Tipp: der erste Knopf ist der Hauptknopf.
  final List<(String, VoidCallback)> actions;

  /// Hier nimmt die Figur Platz, solange sie an dieser Sache arbeitet.
  final bool figureSeat;

  /// Hervorgehoben (Rand in der Zustandsfarbe): Junels braucht dich.
  final bool strong;

  /// Laufender Balken: Junels arbeitet gerade daran.
  final bool busy;
  final bool compact, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: strong ? Color.alphaBlend(tone.withValues(alpha: 0.10), scheme.surface) : (selected ? Color.alphaBlend(c.mint.withValues(alpha: 0.12), scheme.surface) : scheme.surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: strong ? tone : c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, compact ? 11 : 14, 16, compact ? 12 : 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text(kicker.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: tone)),
              if (figureSeat) ...[const Spacer(), SizedBox(key: JunelsSeat.card, width: compact ? 28 : 36, height: compact ? 28 : 36)],
            ]),
            SizedBox(height: figureSeat ? 0 : 6),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 14.5 : 16.5, fontWeight: FontWeight.w600, height: 1.3, color: scheme.onSurface)),
            if (busy) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(minHeight: 4, color: tone, backgroundColor: c.raised),
              ),
            ],
            if (sub.isNotEmpty) ...[
              SizedBox(height: busy ? 8 : 4),
              Text(sub, maxLines: compact ? 1 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 12.5 : 13.5, height: 1.4, color: c.muted)),
            ],
            if (action != null || actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, a) in [...actions, if (action != null) (action!, onTap)].indexed)
                  Material(
                    color: i == 0 ? tone : Colors.transparent,
                    shape: StadiumBorder(side: BorderSide(color: i == 0 ? tone : c.borderStrong)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: a.$2,
                      child: Container(
                        height: 40,
                        constraints: const BoxConstraints(minWidth: 64),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Center(
                          widthFactor: 1,
                          child: Text(a.$1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: i == 0 ? const Color(0xFF2A2208) : scheme.onSurface)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
