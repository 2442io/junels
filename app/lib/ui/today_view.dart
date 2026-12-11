// „Heute“ im Design „Begleiter“: Junels meldet sich zuerst – was fertig ist, woran es arbeitet
// und wo es dich braucht. Steht oben auf der Startseite; Schnellstart, Ideen und Skills folgen darunter.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import 'nav.dart';
import 'theme.dart';

class TodayPanel extends StatelessWidget {
  const TodayPanel({super.key, required this.app, required this.greet, this.pills = const [], this.compact = false});

  /// Schmale Spalte (Seitenleiste am Mac): kleinere Schrift, Karten ohne Knopf.
  final bool compact;
  final AppController app;
  final String greet;
  final List<Widget> pills;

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
        if (fresh > 0) (fresh == 1 ? tr('eine Antwort ist fertig') : '$fresh ${tr('Antworten sind fertig')}', ChatHint.answer),
        if (running > 0) (running == 1 ? tr('an einer Sache arbeite ich gerade') : '${tr('ich arbeite gerade an')} $running ${tr('Sachen')}', ChatHint.running),
        if (need > 0) (need == 1 ? tr('bei einer Sache brauche ich dich') : '${tr('ich brauche dich bei')} $need ${tr('Sachen')}', ChatHint.action),
      ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final need = <Conversation>[], running = <Conversation>[], fresh = <Conversation>[];
    for (final x in app.conversations) {
      if (AppController.isRoutineChat(x)) continue;
      switch (app.hintFor(x)) {
        case ChatHint.action || ChatHint.question || ChatHint.error:
          need.add(x);
        case ChatHint.running || ChatHint.queued:
          running.add(x);
        case ChatHint.answer:
          fresh.add(x);
        case ChatHint.none:
          break;
      }
    }
    final waiting = app.notifier.visible.where((i) => i.waiting).length + app.memory.pending.length;
    final parts = sentence(fresh: fresh.length, running: running.length, need: need.length + waiting);
    final name = app.settings.callName.trim().split(RegExp(r'\s+')).first;
    Color tone(ChatHint h) => switch (h) { ChatHint.answer => c.mint, ChatHint.running => c.blue, _ => c.amber };
    final big = t.headlineSmall?.copyWith(fontSize: compact ? 19 : 24, height: compact ? 1.3 : 1.24, fontWeight: FontWeight.w500, letterSpacing: -0.3);
    final cards = <Widget>[
      for (final x in need.take(3)) _card(context, x, app.hintFor(x)),
      if (waiting > 0)
        _TodayCard(
          compact: compact,
          tone: c.amber,
          icon: Icons.notifications_active_outlined,
          kicker: tr('Wartet auf dich'),
          title: waiting == 1 ? tr('Eine Mitteilung wartet') : '$waiting ${tr('Mitteilungen warten')}',
          sub: tr('Erinnerungen, Freigaben und Gedächtnis-Einträge'),
          action: tr('Ansehen'),
          onTap: () => openSection(context, AppSection.inbox),
        ),
      for (final x in running.take(2)) _card(context, x, ChatHint.running),
      for (final x in fresh.take(3)) _card(context, x, ChatHint.answer),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(left: 10, top: 6), child: Align(alignment: Alignment.centerLeft, child: CompanionOrb(size: compact ? 38 : 46))),
      const SizedBox(height: 18),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: name.isEmpty ? '$greet. ' : '$greet, $name. '),
          if (parts.isEmpty)
            TextSpan(text: tr('Gerade steht nichts an – womit fangen wir an?'))
          else
            for (var i = 0; i < parts.length; i++) ...[
              TextSpan(text: i == 0 ? _upper(parts[i].$1) : parts[i].$1, style: TextStyle(color: tone(parts[i].$2))),
              TextSpan(text: i == parts.length - 1 ? '.' : (i == parts.length - 2 ? ' – ' : ', ')),
            ],
        ]),
        style: big,
      ),
      if (cards.isNotEmpty) const SizedBox(height: 16),
      for (final w in cards.take(5)) Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
      if (pills.isNotEmpty) ...[
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 8, children: pills),
      ],
    ]);
  }

  Widget _card(BuildContext context, Conversation x, ChatHint h) {
    final c = AppColors.of(context);
    final locked = app.isLocked(x);
    final pending = x.entries.expand((e) => e.actions).where((a) => a['status'] == 'pending').firstOrNull;
    final who = pending == null ? '' : ((pending['name'] ?? '').isNotEmpty ? pending['name']! : (pending['to'] ?? ''));
    final (Color tone, IconData icon, String kicker, String action) = switch (h) {
      ChatHint.action => (c.amber, Icons.touch_app_outlined, tr('Braucht dich'), pending != null ? tr('Ansehen & freigeben') : tr('Öffnen')),
      ChatHint.question => (c.amber, Icons.help_outline, tr('Rückfrage an dich'), tr('Antworten')),
      ChatHint.error => (c.red, Icons.error_outline, tr('Fehler in der letzten Antwort'), tr('Öffnen')),
      ChatHint.running || ChatHint.queued => (c.blue, Icons.autorenew, tr('Läuft gerade'), tr('Zusehen')),
      _ => (c.mint, Icons.mark_chat_unread_outlined, tr('Neue Antwort'), tr('Lesen')),
    };
    final sub = locked
        ? ''
        : pending != null
            ? [if (who.isNotEmpty) '${tr('An')} $who', if ((pending['subject'] ?? '').isNotEmpty) pending['subject']!].join(' · ')
            : (h == ChatHint.running || h == ChatHint.queued ? '' : snippet(x));
    return _TodayCard(
      compact: compact,
      tone: tone,
      icon: icon,
      kicker: kicker,
      title: locked ? tr('Privater Chat') : tr(x.title),
      sub: sub,
      action: action,
      onTap: () {
        app.selectConversation(x);
        // Mac: falls gerade ein anderer Bereich offen ist, zurück zum Chat
        context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
      },
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({this.compact = false, required this.tone, required this.icon, required this.kicker, required this.title, required this.sub, required this.action, required this.onTap});
  final bool compact;
  final Color tone;
  final IconData icon;
  final String kicker, title, sub, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 14, color: tone),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(kicker.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: tone)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 15 : 17, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.4, color: c.muted)),
                ],
              ]),
            ),
            if (!compact) ...[const SizedBox(width: 10), FilledButton.tonal(onPressed: onTap, child: Text(action))],
          ]),
        ),
      ),
    );
  }
}

/// Der ruhige Kreis, der für Junels steht: eine Farbe, zwei Ringe, die langsam atmen.
class CompanionOrb extends StatefulWidget {
  const CompanionOrb({super.key, this.size = 46, this.rings = true});
  final double size;

  /// Ohne Ringe: ruhiger Kreis für enge Stellen (Eingabeleiste).
  final bool rings;

  @override
  State<CompanionOrb> createState() => _CompanionOrbState();
}

class _CompanionOrbState extends State<CompanionOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _a.stop();
      _a.value = 0;
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mint = AppColors.of(context).mint;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, __) {
        final t = Curves.easeInOut.transform(_a.value);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(color: mint, shape: BoxShape.circle, boxShadow: [
            if (widget.rings) ...[
              BoxShadow(color: mint.withValues(alpha: 0.18), spreadRadius: 6 + 4 * t),
              BoxShadow(color: mint.withValues(alpha: 0.07), spreadRadius: 14 + 10 * t),
            ] else
              BoxShadow(color: mint.withValues(alpha: 0.22), spreadRadius: 1 + 2 * t),
          ]),
        );
      },
    );
  }
}
