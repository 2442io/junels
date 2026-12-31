// Das Schnellmenü als weiches Blatt: oben die eine Sache, die als Nächstes auf dich wartet, darunter die Wege zu
// Belvin, dann die Bereiche. Suche und Frage teilen sich ein Eingabefeld ganz unten.

import 'package:flutter/material.dart';

import '../data/models.dart' show ChatEntry, Conversation;
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/guide.dart';
import '../state/notifications.dart';
import '../version.dart';
import 'junels_figure.dart';
import 'menu_hint.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'scan.dart';
import 'settings_page.dart' show openSettings;
import 'team_page.dart' show TeamPage;
import 'theme.dart';
import 'update_page.dart' show openUpdates;

const _ink = AppColors.onCall;
const _yellow = AppColors.call;

/// Eine Sache, die auf dich wartet, mit dem einen Knopf dazu.
class NextThing {
  const NextThing(this.id, this.kind, this.title, this.action, {this.run, this.open, this.item, this.drop, this.waits = true});

  /// Braucht wirklich dich (Freigabe, Frage, Erinnerung) – sonst ist es nur neu.
  final bool waits;

  /// Loswerden statt erledigen: (Beschriftung, was passiert, Rückgängig – null = keines).
  final (String, VoidCallback, VoidCallback?)? drop;

  /// Mitteilung dahinter (hat ihr eigenes Schlummern).
  final InboxItem? item;

  /// Merkt sich, was in dieser Runde schon auf „Später“ gestellt wurde.
  final String id;
  final String kind, title, action;

  /// Gleich hier erledigen – das Menü bleibt offen und zeigt das Nächste.
  final VoidCallback? run;

  /// Dorthin springen – das Menü schließt.
  final void Function(BuildContext context)? open;
}

/// Alles, was wartet, Wichtigstes zuerst. Freigaben (Senden, Ausführen) lassen sich hier bewusst nur ansehen:
/// Bevor etwas hinausgeht, soll die Vorschau im Chat zu sehen sein.
List<NextThing> nextThings(AppController app, AppColors c) {
  void toChat(BuildContext context, String id) {
    final conv = app.conversations.where((x) => x.id == id).firstOrNull;
    if (conv == null) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.selectConversation(conv);
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  }

  // Freigaben und Begleitungen stehen einzeln in der Liste – ihr Chat braucht keinen zweiten Eintrag
  final listed = {for (final (conv, _, _) in app.pendingApprovals) conv.id, for (final g in app.activeGuides) g.id};
  bool twice(MoodReason r) => r.color == c.amber && r.conv != null && listed.contains(r.conv!.id);
  final reasons = [for (final r in moodReasons(app, c, max: 99, todo: false)) if (!twice(r)) r];
  bool urgent(MoodReason r) => r.color == c.amber;
  NextThing reason(MoodReason r) => NextThing('mood:${r.conv?.id ?? ''}:${r.title}:${r.sub}', r.sub, r.title, tr('Ansehen'), open: r.open, waits: urgent(r));
  final all = [
    for (final r in reasons.where(urgent)) reason(r),
    for (final (conv, entry, i) in app.pendingApprovals)
      NextThing(AppController.approvalId(conv, entry, i), tr(entry.actions[i]['status'] == 'unklar' ? 'Unklar, ob gesendet' : 'Wartet auf deine Freigabe'),
          app.isLocked(conv) ? tr('Privater Chat') : TeamPage.actionLabel(entry.actions[i]), tr('Ansehen'),
          open: (ctx) => toChat(ctx, conv.id),
          drop: (tr('Verwerfen'), () => app.updateAction(entry, i, {'status': 'discarded'}), _keep(app, entry, i))),
    for (final conv in app.activeGuides)
      NextThing('guide:${conv.id}', tr(app.isRunningIn(conv.id) ? 'Begleitung läuft' : 'Angefangene Begleitung'), app.isLocked(conv) ? tr('Privater Chat') : Guide.of(conv)!.goal, tr('Weitermachen'),
          open: (ctx) => toChat(ctx, conv.id),
          drop: _endGuide(app, conv)),
    for (final i in app.notifier.visible.where((i) => i.waiting))
      i.kind == NotifyKind.erinnerung || i.source.startsWith('todo:')
          ? NextThing('note:${i.id}', tr(i.kind == NotifyKind.erinnerung ? 'Erinnerung' : 'Todo'), i.title, tr('Erledigt'), run: () => app.notifier.markDone(i), item: i)
          : NextThing('note:${i.id}', tr('Zu tun'), i.title, tr('Ansehen'), open: (ctx) => openSection(ctx, AppSection.inbox), item: i),
    for (final n in app.memory.pending)
      NextThing('mem:${n.text}', tr('Soll ich mir das merken?'), n.text, tr('Merken'), run: () => app.confirmMemory(n), drop: (tr('Nicht merken'), () => app.removeMemory(n), null)),
    if (app.updateId != null)
      NextThing(app.updateId!, tr('Update verfügbar'), 'Belvin ${app.updates.available.value!.version}', tr('Zum Update'), open: openUpdates),
    // was schiefging, danach was nur neu ist
    for (final r in reasons.where((r) => !urgent(r))) reason(r),
  ];
  return [for (final t in all) if (!app.thingSnoozed(t.id)) t];
}

(String, VoidCallback, VoidCallback?) _endGuide(AppController app, Conversation conv) {
  final kept = conv.guide;
  return (tr('Begleitung beenden'), () => app.endGuide(conv), kept == null ? null : () => app.restoreGuide(conv, kept));
}

/// Auswahl hinter „Später“.
const snoozeChoices = <(String, Duration)>[
  ('5 Min', Duration(minutes: 5)),
  ('10 Min', Duration(minutes: 10)),
  ('1 Std', Duration(hours: 1)),
  ('5 Std', Duration(hours: 5)),
  ('1 Tag', Duration(days: 1)),
  ('1 Woche', Duration(days: 7)),
];

/// „14:30“, „morgen 14:30“ oder „5.1. 14:30“.
String snoozeTime(DateTime t) {
  final now = DateTime.now();
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inHours;
  if (days < 12) return hm;
  if (days < 36) return '${tr('morgen')} $hm';
  return '${t.day}.${t.month}. $hm';
}

/// Eine Kachel im Menü: ein Bereich mit seinen Zielen (oder ein Ziel, das gleich aufgeht).
class _Tile {
  const _Tile(this.icon, this.title, this.sub, this.targets, {this.now});

  /// Kurze Zeile, wenn etwas ansteht – sonst sagt es der Hinweis des Ziels.
  final String? now;
  final IconData icon;
  final String title, sub;
  final List<MenuTarget> targets;

  bool get news => targets.any((t) => t.badge != null);

  /// Gibt es etwas Neues, sagt die Kachel, was – sonst, was drinsteckt.
  String get line => now ?? targets.where((t) => t.badge != null && (t.hint ?? '').isNotEmpty).map((t) => t.hint!).firstOrNull ?? sub;
}

List<_Tile> _tiles(AppController app) {
  final g = menuGroups(app);
  final state = switch (app.status) {
    EngineStatus.ready => tr('bereit'),
    EngineStatus.loading => tr('lädt …'),
    EngineStatus.error => tr('Fehler'),
    _ => '',
  };
  final model = app.loadedModel?.displayName;
  return [
    _Tile(g[0].icon, tr('Extensions'), tr('Skills, Gadgets, Ziele'), g[0].targets),
    _Tile(g[1].icon, tr('Gespräch'), tr('Reden, anrufen lassen'), g[1].targets),
    _Tile(g[2].icon, tr('Wissen'), tr('Dokumente, Gedächtnis'), g[2].targets,
        now: app.memory.pending.isNotEmpty ? '${app.memory.pending.length} ${tr('zum Merken')}' : null),
    // Benachrichtigungen haben im Menü ihren eigenen Knopf
    _Tile(Icons.groups_outlined, tr('Teams'), tr('Ergebnisse, Freigaben'), [agentTeamTarget(app), g[3].targets[1]],
        now: app.pendingApprovals.isNotEmpty ? '${app.pendingApprovals.length} ${tr('auf dein OK')}' : null),
    _Tile(Icons.memory, tr('Modell'), model == null ? tr('Kein Modell geladen') : [model, state].where((s) => s.isNotEmpty).join(', '),
        [MenuTarget(Icons.memory, tr('Modell'), (c) => openSettings(c, section: 'models'))]),
    _Tile(g[4].icon, tr('Einstellungen'), '${tr('Version')} $appVersion', g[4].targets),
  ];
}

/// Inhalt des Schnellmenüs. Schließt mit dem gewählten Ziel (siehe showQuickMenu).
class QuickSheet extends StatefulWidget {
  const QuickSheet({super.key, required this.app, required this.here, this.fly = false});

  /// Aus dem Hinweis geöffnet: Belvins Punkte fliegen auf die Kacheln.
  final bool fly;
  final AppController app;

  /// Aktionen der Seite, von der aus das Menü geöffnet wurde.
  final List<PageActionHandle> here;

  @override
  State<QuickSheet> createState() => _QuickSheetState();
}

class _QuickSheetState extends State<QuickSheet> {
  final _text = TextEditingController();
  final _later = <String>{};
  final _belvin = GlobalKey();
  final _tileKeys = [for (var i = 0; i < 6; i++) GlobalKey()];
  int _open = -1;

  /// Karte, bei der gerade „Wann wieder?“ gefragt wird.
  String? _asking;

  /// Zuletzt verschoben: Hinweis mit „Rückgängig“.
  (String, VoidCallback?)? _moved;

  Future<void> _snooze(NextThing t, Duration d) async {
    final i = t.item;
    final text = '${tr('Kommt wieder:')} ${snoozeTime(DateTime.now().add(d))}';
    VoidCallback undo;
    if (i != null) {
      final (due, at, read) = (i.due, i.at, i.read);
      undo = () => app.notifier.unsnooze(i, due: due, at: at, read: read);
    } else {
      undo = () => app.unsnoozeThing(t.id);
    }
    setState(() {
      _asking = null;
      _moved = (text, undo);
    });
    await (i != null ? app.notifier.snooze(i, d) : app.snoozeThing(t.id, t.kind, t.title, d));
  }

  AppController get app => widget.app;
  String get _q => _text.text.trim();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _pick(Object v) => Navigator.pop(context, v);

  void _back() {
    if (_open < 0 && _q.isEmpty) {
      if (_asking != null) return setState(() => _asking = null);
      Navigator.pop(context);
      return;
    }
    _text.clear();
    FocusScope.of(context).unfocus();
    setState(() => _open = -1);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return PopScope(
      canPop: _open < 0 && _q.isEmpty && _asking == null,
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([app, app.notifier]),
        builder: (context, _) {
          final tiles = _tiles(app);
          final Widget body = _q.isNotEmpty
              ? _results(context)
              : _open >= 0
                  ? _group(context, tiles[_open])
                  : _home(context, tiles);
          return Padding(
            padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
            child: SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Stack(children: [Column(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: body,
                        ),
                      ),
                    ),
                    _input(context),
                  ]), if (widget.fly) Positioned.fill(child: MenuDotsFlight(start: _belvin, tiles: _tileKeys))]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Color _soft(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Color.alphaBlend(s.onSurface.withValues(alpha: 0.10), AppColors.of(context).canvas);
  }

  Widget _home(BuildContext context, List<_Tile> tiles) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _next(context),
      if (_moved != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 4, 0),
          child: Row(children: [
            Expanded(child: Text(_moved!.$1, style: const TextStyle(fontSize: 14))),
            if (_moved!.$2 != null) TextButton(
              onPressed: () {
                _moved!.$2!();
                setState(() => _moved = null);
              },
              child: Text(tr('Rückgängig')),
            ),
          ]),
        ),
      const SizedBox(height: 20),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _round(context, Icons.space_dashboard_outlined, tr('Dashboard'), 'home'),
        _round(context, Icons.edit_outlined, tr('Schreiben'), 'write'),
        _round(context, Icons.graphic_eq, tr('Sprechen'), 'talk', main: true),
        _round(context, Icons.badge_outlined, tr('Agent'), 'agent'),
        if (canScanCodes) _round(context, Icons.qr_code_scanner, tr('Scannen'), 'scan'),
      ]),
      const SizedBox(height: 20),
      for (var i = 0; i < tiles.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(key: _tileKeys[i], child: _tile(context, tiles[i], i)),
            const SizedBox(width: 10),
            Expanded(key: _tileKeys[i + 1], child: _tile(context, tiles[i + 1], i + 1)),
          ]),
        ),
      ],
      const SizedBox(height: 10),
      // Zeitlauf und Suche – immer an derselben Stelle, in Daumennähe
      Row(children: [
        Expanded(flex: 6, child: _pill(context, Icons.timeline, tr('Zeitlauf'), 'inbox', count: app.bellCount)),
        const SizedBox(width: 10),
        Expanded(flex: 4, child: _pill(context, Icons.manage_search, tr('Suchen'), 'history')),
      ]),
      // Was es nur auf dieser Seite gibt
      if (widget.here.isNotEmpty) const SizedBox(height: 6),
      if (widget.here.isNotEmpty) Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
        for (final a in widget.here) _link(context, a.icon, a.label, a),
      ]),
    ]);
  }

  /// Die gelbe Karte: genau eine Sache. „Später“ fragt, wann sie wiederkommen soll, dann steht die nächste da.
  Widget _next(BuildContext context) {
    final c = AppColors.of(context);
    final all = nextThings(app, c);
    final left = [for (final t in all) if (!_later.contains(t.id)) t];
    if (left.isEmpty) {
      return Container(
        key: const ValueKey('quick-ruhe'),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(color: _soft(context), borderRadius: BorderRadius.circular(28)),
        child: Text(
          all.isEmpty ? tr('Nichts wartet auf dich.') : tr('Das war alles. Der Rest wartet im Zeitlauf.'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3),
        ),
      );
    }
    final t = left.first;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: child),
      ),
      child: Container(
        key: ValueKey('quick-${t.id}${_asking == t.id ? '-wann' : ''}'),
        padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
        decoration: BoxDecoration(color: _yellow, borderRadius: BorderRadius.circular(28)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(t.kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink))),
            if (left.length > 1)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text('${tr('noch')} ${left.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink)),
              ),
          ]),
          const SizedBox(height: 4),
          Text(t.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 14),
          if (_asking == t.id) ...[
            Text(tr('Wann soll ich dich erinnern?'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _ink)),
            const SizedBox(height: 10),
            for (var row = 0; row < 2; row++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  for (var k = 0; k < 3; k++) ...[
                    if (k > 0) const SizedBox(width: 8),
                    Expanded(child: _when(tr(snoozeChoices[row * 3 + k].$1), () => _snooze(t, snoozeChoices[row * 3 + k].$2))),
                  ],
                ]),
              ),
            Row(children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(0, 44)),
                onPressed: () => setState(() => _asking = null),
                child: Text(tr('Zurück')),
              ),
              const Spacer(),
              // nur weiterblättern, ohne Termin: beim nächsten Öffnen steht es wieder da
              if (left.length > 1)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(0, 44)),
                  onPressed: () => setState(() {
                    _asking = null;
                    _later.add(t.id);
                  }),
                  child: Text(tr('Nur überspringen')),
                ),
            ]),
          ] else Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
                onPressed: () {
                  final run = t.run;
                  if (run == null) return _pick(t);
                  run();
                  setState(() => _later.add(t.id));
                },
                child: Text(t.action, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _ink.withValues(alpha: 0.12), foregroundColor: _ink, elevation: 0, minimumSize: const Size(92, 48), shape: const StadiumBorder()),
              onPressed: () => setState(() {
                _asking = t.id;
                _moved = null;
              }),
              child: Text(tr('Später'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ]),
          if (_asking != t.id && t.drop != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(0, 44), padding: const EdgeInsets.only(right: 12)),
                onPressed: () {
                  final (label, act, undo) = t.drop!;
                  act();
                  setState(() => _moved = ('$label ✓', undo));
                },
                child: Text(t.drop!.$1, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _when(String label, VoidCallback onTap) => FilledButton(
        style: FilledButton.styleFrom(
            backgroundColor: _ink.withValues(alpha: 0.12), foregroundColor: _ink, elevation: 0, padding: EdgeInsets.zero, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
        onPressed: onTap,
        child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      );

  Widget _round(BuildContext context, IconData icon, String label, String value, {bool main = false}) {
    final c = AppColors.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _pick(value),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(shape: BoxShape.circle, color: main ? c.mint : _soft(context)),
              child: Icon(icon, size: 25, color: main ? const Color(0xFF16261F) : null),
            ),
            const SizedBox(height: 7),
            // fünf Knöpfe auf einem schmalen Handy: Beschriftungen berühren sich nicht
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _dot(bool on) => Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? _yellow : Colors.transparent));

  Widget _tile(BuildContext context, _Tile t, int i) {
    final c = AppColors.of(context);
    return Material(
      color: _soft(context),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => t.targets.length == 1 ? _pick(t.targets.single) : setState(() => _open = i),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(t.icon, size: 22, color: c.mint), const Spacer(), _dot(t.news)]),
              const SizedBox(height: 7),
              Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.25)),
              Text(t.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.3)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, IconData icon, String label, Object value, {int count = 0}) => Material(
        color: _soft(context),
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _pick(value),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            // kleine Handys und große Schrift: lieber etwas kleiner als abgeschnitten
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 20, color: AppColors.of(context).mint),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                if (count > 0) ...[const SizedBox(width: 8), menuBadge(context, count > 99 ? '99+' : '$count')],
              ]),
            ),
          ),
        ),
      );

  Widget _link(BuildContext context, IconData icon, String label, Object value) => TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: AppColors.of(context).mint, minimumSize: const Size(0, 44), shape: const StadiumBorder()),
        onPressed: () => _pick(value),
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
      );

  Widget _title(BuildContext context, String text) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 6)),
          onPressed: _back,
          icon: const Icon(Icons.arrow_back, size: 22),
          label: Text(text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _panel(BuildContext context, List<Widget> rows) => Material(
        color: _soft(context),
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(mainAxisSize: MainAxisSize.min, children: rows)),
      );

  Widget _row(IconData icon, String title, String? sub, {required VoidCallback onTap, String? badge}) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(icon, size: 22, color: AppColors.of(context).mint),
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: sub == null || sub.isEmpty ? null : Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
        trailing: badge == null ? null : menuBadge(context, badge),
        onTap: onTap,
      );

  Widget _group(BuildContext context, _Tile t) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        _title(context, t.title),
        const SizedBox(height: 4),
        _panel(context, [for (final x in t.targets) _row(x.icon, x.title, x.hint, badge: x.badge, onTap: () => _pick(x))]),
      ]);

  Widget _results(BuildContext context) {
    final hits = quickSearch(app, [...menuGroups(app), MenuGroup(Icons.groups_outlined, tr('Agent-Team'), tr('Teams, Ergebnisse, Versionen, Punkte'), [agentTeamTarget(app)])], _q);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _title(context, tr('Treffer')),
      const SizedBox(height: 4),
      _panel(context, [
        for (final h in hits) _row(h.icon, h.title, h.where, onTap: () => _pick(h)),
        _row(Icons.manage_search, tr('Im Verlauf suchen'), '„$_q“', onTap: () => _pick('history')),
        _row(Icons.auto_awesome_outlined, tr('Belvin fragen'), '„$_q“', onTap: () => _pick(QuickAsk(_q))),
      ]),
    ]);
  }

  /// Ein Feld für Suche und Frage. Leer ist der runde Knopf das Gespräch, mit Text schickt er ihn an Belvin.
  Widget _input(BuildContext context) {
    final c = AppColors.of(context);
    final has = _q.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(color: c.well, borderRadius: BorderRadius.circular(34)),
      child: Row(children: [
        JunelsButton(key: _belvin, app: app, size: 50, tooltip: tr('Schnellmenü schließen'), onTap: _back),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) {
              if (_q.isNotEmpty) _pick(QuickAsk(_q));
            },
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: tr('Suchen oder fragen'),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: has ? tr('Belvin fragen') : tr('Sprechen'),
          style: IconButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF16261F), fixedSize: const Size(52, 52), shape: const CircleBorder()),
          onPressed: () => _pick(has ? QuickAsk(_q) : 'talk'),
          icon: Icon(has ? Icons.arrow_upward : Icons.graphic_eq, size: 23),
        ),
      ]),
    );
  }
}

/// Text aus dem Feld des Schnellmenüs, der als neue Sache an Belvin geht.
class QuickAsk {
  const QuickAsk(this.text);
  final String text;
}

/// Rückgängig nach „Verwerfen“: der Zustand von vorher (offen oder unklar)
VoidCallback _keep(AppController app, ChatEntry entry, int i) {
  final before = entry.actions[i]['status'] ?? 'pending';
  return () => app.updateAction(entry, i, {'status': before});
}
