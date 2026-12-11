// Startbild im Design „Begleiter“: keine leere Unterhaltung, sondern die Sachen, die Junels für dich in Arbeit hat.
// Oben ein Satz zum Stand, dann „Wartet auf dich“ und „Zuletzt“. Heute und Verlauf sind hier eine Liste.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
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
    var running = 0, fresh = 0;
    for (final x in app.conversations) {
      if (AppController.isRoutineChat(x)) continue;
      final h = app.hintFor(x);
      if (h == ChatHint.action || h == ChatHint.question || h == ChatHint.error) {
        need.add(x);
        continue;
      }
      if (h == ChatHint.running || h == ChatHint.queued) running++;
      if (h == ChatHint.answer) fresh++;
      if (x.entries.isNotEmpty || x.private) rest.add(x);
    }
    rest.sort((a, b) => b.updated.compareTo(a.updated));
    need.sort((a, b) => b.updated.compareTo(a.updated));
    final waiting = app.notifier.visible.where((i) => i.waiting).length + app.memory.pending.length;
    final parts = sentence(fresh: fresh, running: running, need: need.length + waiting);
    final name = app.settings.callName.trim().split(RegExp(r'\s+')).first;
    Color tone(ChatHint h) => switch (h) { ChatHint.answer => c.mint, ChatHint.running => c.blue, _ => c.amber };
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
    final total = need.length + rest.length;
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
      if (need.isNotEmpty || waiting > 0) ...[
        label(tr('Wartet auf dich')),
        block(edge: c.amber.withValues(alpha: 0.5), [
          for (final x in need.take(4)) _row(context, x),
          if (waiting > 0)
            _SacheRow(
              icon: Icons.notifications_active_outlined,
              tone: c.amber,
              title: waiting == 1 ? tr('Eine Mitteilung wartet') : '$waiting ${tr('Mitteilungen warten')}',
              sub: tr('Erinnerungen, Freigaben und Gedächtnis-Einträge'),
              onTap: () => openSection(context, AppSection.inbox),
            ),
        ]),
      ],
      if (rest.isNotEmpty) ...[
        label(tr('Zuletzt')),
        block([for (final x in rest.take(recent)) _row(context, x)]),
      ],
      if (onAll != null && total > 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextButton(onPressed: onAll, child: Text(total > recent ? '${tr('Alle zeigen')} ($total)' : tr('Suchen, Ordner und mehr'))),
        ),
    ]);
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
      ChatHint.running => (c.blue, Icons.autorenew, tr('läuft')),
      ChatHint.queued => (c.blue, Icons.hourglass_empty, tr('wartet')),
      ChatHint.answer => (c.mint, Icons.mark_chat_unread_outlined, tr('neue Antwort')),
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
