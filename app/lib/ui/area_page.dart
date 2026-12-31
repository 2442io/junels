// Eine Seite je Bereich (Mac): oben die drei wichtigsten Wege groß, darunter der Rest, dann die letzten Sachen dieses Bereichs
// und ein Feld, um gleich loszulegen. „Mehr“ zeigt Einstellungen, Auswertung und Hilfe.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../version.dart';
import 'conversation_page.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'quick_nav.dart';
import 'system_check.dart';
import 'theme.dart';
import 'timeline_page.dart';

Future<void> openArea(BuildContext context, String key) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AreaPage(area: key)));

class AreaPage extends StatefulWidget {
  const AreaPage({super.key, required this.area});
  final String area;

  @override
  State<AreaPage> createState() => _AreaPageState();
}

class _AreaPageState extends State<AreaPage> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send(AppController app) {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    openSection(context, AppSection.chat);
    app.newConversation();
    if (app.canChat || app.canInstant(t)) {
      app.send(t);
    } else {
      app.pendingInput.value = t; // noch kein Modell: der Text wartet im Eingabefeld
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = menuGroups(app).firstWhere((x) => x.key == widget.area);
    final more = g.key == 'mehr';
    return Scaffold(
      appBar: JAppBar(automaticallyImplyLeading: false, title: const SizedBox.shrink()),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(40, 0, 40, 28), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(g.title, style: const TextStyle(fontSize: 32, height: 1.2, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(g.sub, style: const TextStyle(fontSize: 17, height: 1.35)),
                  const SizedBox(height: 22),
                  if (more) ..._more(context, app, g) else ..._area(context, app, g),
                ]),
              ),
            ),
          ]),
        ),
        if (!more) _input(context, app, g),
      ]),
    );
  }

  List<Widget> _area(BuildContext context, AppController app, MenuGroup g) {
    final recent = [
      for (final i in collectTimeline(app))
        if (switch (g.key) { 'chat' => i.kind == 'chat', 'voice' => i.kind == 'gespräch' || i.kind == 'mitschrift', _ => i.kind == 'ergebnis' }) i
    ]..sort((a, b) => b.time.compareTo(a.time));
    return [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (n, t) in g.targets.take(3).indexed) ...[if (n > 0) const SizedBox(width: 14), Expanded(child: _big(context, t, g.color!, main: n == 0))],
        ]),
      ),
      const SizedBox(height: 14),
      _grid(context, g.targets.skip(3).toList(), g.color!),
      if (recent.isNotEmpty) ...[
        const SizedBox(height: 26),
        Text(tr('Zuletzt'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        for (final i in recent.take(4))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.of(context).well.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openTimelineItem(context, i),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 13, 20, 13),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: i.fresh ? FontWeight.w600 : FontWeight.w500)),
                        if (i.text.isNotEmpty) Text(i.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, height: 1.4, color: AppColors.of(context).muted)),
                      ]),
                    ),
                    const SizedBox(width: 16),
                    Text(_when(i.time), style: TextStyle(fontSize: 14, color: AppColors.of(context).muted)),
                  ]),
                ),
              ),
            ),
          ),
      ],
    ];
  }

  String _when(DateTime t) {
    final n = DateTime.now();
    final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
    return days == 0 ? '${t.hour}:${t.minute.toString().padLeft(2, '0')}' : days == 1 ? tr('Gestern') : '${t.day}.${t.month}.';
  }

  List<Widget> _more(BuildContext context, AppController app, MenuGroup g) {
    var from = 0;
    final c = AppColors.of(context);
    final (dot, state) = switch (app.status) {
      EngineStatus.ready => (c.mint, tr('bereit')),
      EngineStatus.loading => (c.amber, tr('lädt …')),
      EngineStatus.error => (c.red, tr('Fehler')),
      _ => (c.faint, tr('nicht geladen')),
    };
    return [
      for (final (name, n) in g.parts) ...[
        Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        _grid(context, g.targets.sublist(from, from += n), c.mint),
        const SizedBox(height: 24),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
          onPressed: () => openSystemCheck(context),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Flexible(child: Text('${app.loadedModel?.displayName ?? tr('Kein Modell geladen')}, $state', overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 14),
            Text('Belvin $appVersion', style: TextStyle(color: c.muted)),
          ]),
        ),
      ),
    ];
  }

  Widget _big(BuildContext context, MenuTarget t, Color color, {required bool main}) {
    final scheme = Theme.of(context).colorScheme;
    final fg = main ? onArea : scheme.onSurface;
    return Material(
      color: main ? color : scheme.surface,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => t.open(context),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(t.icon, size: 30, color: main ? onArea : color),
              const Spacer(),
              if (t.badge != null) menuBadge(context, t.badge!, dark: main) else if (t.state.isNotEmpty) Text(t.state, style: TextStyle(fontSize: 14, color: fg)),
            ]),
            const SizedBox(height: 12),
            Text(t.title, style: TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w600, color: fg)),
            const SizedBox(height: 6),
            Text(t.hint ?? t.sub, style: TextStyle(fontSize: 15, height: 1.4, color: fg)),
            const SizedBox(height: 16),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: main ? onArea : AppColors.of(context).well,
                  foregroundColor: main ? Colors.white : scheme.onSurface,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: const StadiumBorder()),
              onPressed: () => t.open(context),
              child: Text(t.action, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _grid(BuildContext context, List<MenuTarget> items, Color color) => LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 860 ? 3 : 2;
        return Column(children: [
          for (var i = 0; i < items.length; i += cols)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var k = 0; k < cols; k++) ...[
                    if (k > 0) const SizedBox(width: 12),
                    Expanded(child: i + k < items.length ? _small(context, items[i + k], color) : const SizedBox.shrink()),
                  ],
                ]),
              ),
            ),
        ]);
      });

  Widget _small(BuildContext context, MenuTarget t, Color color) => Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => t.open(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 76),
            padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
            child: Row(children: [
              Icon(t.icon, size: 24, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(t.hint ?? t.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.35)),
                ]),
              ),
              if (t.badge != null) ...[const SizedBox(width: 10), menuBadge(context, t.badge!)] else if (t.state.isNotEmpty) ...[const SizedBox(width: 10), Text(t.state, style: const TextStyle(fontSize: 13.5))],
            ]),
          ),
        ),
      );

  Widget _input(BuildContext context, AppController app, MenuGroup g) {
    final c = AppColors.of(context);
    return Padding(
      // links bleibt Platz für Belvin, der auf jeder Seite unten sitzt
      padding: const EdgeInsets.fromLTRB(92, 8, 40, 20),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 7, 8, 7),
            decoration: BoxDecoration(color: c.well, borderRadius: BorderRadius.circular(33)),
            child: ListenableBuilder(
              listenable: _text,
              builder: (context, _) => Row(children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    onSubmitted: (_) => _send(app),
                    style: const TextStyle(fontSize: 16),
                    decoration: InputDecoration(
                      hintText: tr(g.key == 'agent' ? 'Was soll Belvin erledigen?' : 'Frag Belvin oder gib einen Auftrag'),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _text.text.trim().isEmpty ? tr('Sprechen') : tr('Belvin fragen'),
                  style: IconButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF16261F), fixedSize: const Size(50, 50), shape: const CircleBorder()),
                  onPressed: () => _text.text.trim().isEmpty ? openConversation(context) : _send(app),
                  icon: Icon(_text.text.trim().isEmpty ? Icons.graphic_eq : Icons.arrow_upward, size: 23),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
