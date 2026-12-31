// Begleiten und Browser im Chat: oben Ziel und Stand, darunter groß entweder die Schritte, die Seite oder der Chat.
// Breite Fenster (Mac): links Plan und Chat, rechts die Seite. Die Web-Ansicht behält dabei ihren Zustand (GlobalKey).

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/board.dart' show boardQuestion;
import '../state/guide.dart';
import '../state/native_files.dart';
import 'browser_panel.dart';
import 'guide_card.dart';
import 'theme.dart';

/// Im Chat ist nur Platz für Stand, Entscheidung und Eingabe – der Verlauf bleibt weg.
class ChatDense extends InheritedWidget {
  const ChatDense({super.key, required this.on, required super.child});
  final bool on;
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ChatDense>()?.on ?? false;
  @override
  bool updateShouldNotify(ChatDense old) => old.on != on;
}

enum GuideView { steps, page, chat }

class GuideStage extends StatefulWidget {
  const GuideStage({super.key, required this.child});
  final Widget child;

  /// Nur für Bilder im Test: steht anstelle der Webseite.
  static Widget? pageForShots;

  /// Am Handy treten Reiter und Ordner zurück, solange begleitet wird oder eine Seite offen ist.
  static bool takesOver(AppController app) {
    final conv = app.current;
    if (conv == null) return false;
    final g = Guide.of(conv);
    return (g != null && g.active && !app.guideResting(conv)) || _pageOpen(app);
  }

  static bool _pageOpen(AppController app) => (pageForShots != null || app.browser.visible) && app.browser.expanded;

  @override
  State<GuideStage> createState() => _GuideStageState();
}

class _GuideStageState extends State<GuideStage> {
  final _webKey = GlobalKey(), _chatKey = GlobalKey();
  GuideView? _picked;
  String? _for;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final browser = app.browser;
    if (!AppColors.isSoft(context)) {
      return Column(children: [
        ListenableBuilder(listenable: browser, builder: (context, _) => const GuideCard()),
        Expanded(child: BrowserDock(browser: browser, child: widget.child)),
      ]);
    }
    return ListenableBuilder(
      listenable: browser,
      builder: (context, _) {
        final conv = app.current;
        if (_for != conv?.id) {
          _for = conv?.id;
          _picked = null;
        }
        final g = conv == null || app.isLocked(conv) ? null : Guide.of(conv);
        final shot = GuideStage.pageForShots;
        final hasPage = shot != null || (browser.created && !browser.recording);
        final pageOpen = hasPage && GuideStage._pageOpen(app);
        final web = !hasPage ? const SizedBox.shrink() : KeyedSubtree(key: _webKey, child: shot ?? WebViewWidget(controller: browser.controller));
        // eingeklappt: 0 hoch, aber in echter Größe aufgebaut – sonst baut sich die Seite falsch auf
        final hidden = SizedBox(height: 0, child: ClipRect(child: OverflowBox(alignment: Alignment.topCenter, minHeight: 760, maxHeight: 760, child: web)));
        Widget chat(bool dense) => ChatDense(on: dense, child: KeyedSubtree(key: _chatKey, child: widget.child));

        return LayoutBuilder(builder: (context, box) {
          if (pageOpen && browser.full) {
            return Column(children: [FullBrowserBar(browser: browser), Expanded(child: web), Offstage(child: SizedBox(height: 400, child: chat(false)))]);
          }
          if (box.maxWidth >= 900 && (g != null || pageOpen)) return _wide(context, app, conv, g, box, pageOpen, web, hidden, chat);

          final busy = conv != null && app.running && app.runningConvId == conv.id;
          final view = pageOpen
              ? GuideView.page
              : g == null
                  ? GuideView.chat
                  : _picked == GuideView.page
                      ? GuideView.steps
                      : _picked ?? (g.active && !app.guideResting(conv!) ? GuideView.steps : GuideView.chat);
          void pick(GuideView v) {
            setState(() => _picked = v);
            if (v == GuideView.page) {
              if (!browser.expanded) browser.toggleExpanded();
              browser.show();
            } else if (browser.expanded) {
              browser.toggleExpanded();
            }
          }

          final top = <Widget>[
            if (g != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                child: GuideHeader(app: app, conv: conv!, guide: g, busy: busy, view: view, onView: pick, hasPage: hasPage, short: view != GuideView.steps),
              )
            else if (hasPage && browser.visible)
              SoftBrowserBar(browser: browser, title: browserLabel(browser)),
          ];
          if (view == GuideView.chat) return Column(children: [...top, hidden, Expanded(child: chat(false))]);
          return Column(children: [
            ...top,
            Expanded(
              child: view == GuideView.page
                  ? ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(20)), child: web)
                  : Column(children: [hidden, Expanded(child: GuideSteps(guide: g!, busy: busy, padding: const EdgeInsets.fromLTRB(28, 8, 24, 16)))]),
            ),
            if (!busy && g != null) _LastSays(conv: conv!, onTap: () => pick(GuideView.chat)),
            ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6), child: chat(true)),
          ]);
        });
      },
    );
  }

  Widget _wide(BuildContext context, AppController app, Conversation? conv, Guide? g, BoxConstraints box, bool pageOpen, Widget web, Widget hidden, Widget Function(bool) chat) {
    final browser = app.browser;
    final left = (box.maxWidth * 0.36).clamp(380.0, 500.0);
    final busy = conv != null && app.running && app.runningConvId == conv.id;
    // schmale Spalte: der Chat ordnet sich an wie am Handy
    Widget narrow(double w, Widget child) => MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(w, box.maxHeight)), child: child);
    void page() {
      if (!browser.expanded) browser.toggleExpanded();
      browser.show();
    }

    Widget plan({required bool fill}) => Container(
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(26)),
          child: Column(mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min, children: [
            GuideHeader(app: app, conv: conv!, guide: g!, busy: busy, hasPage: GuideStage.pageForShots != null || browser.created, bare: true, onPage: pageOpen ? null : page),
            Flexible(fit: fill ? FlexFit.tight : FlexFit.loose, child: GuideSteps(guide: g, busy: busy, shrink: !fill, padding: const EdgeInsets.fromLTRB(22, 4, 18, 18))),
          ]),
        );
    if (!pageOpen) {
      // Plan links, Gespräch rechts
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: left, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 16), child: plan(fill: true))),
        Expanded(child: Column(children: [hidden, Expanded(child: narrow(box.maxWidth - left, chat(false)))])),
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: left,
        child: Column(children: [
          if (g != null) ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.52), child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 0), child: plan(fill: false))),
          Expanded(child: narrow(left, chat(false))),
        ]),
      ),
      Expanded(
        child: Column(children: [
          SoftBrowserBar(browser: browser, title: browserLabel(browser), hand: g == null),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 16, 16),
              child: ClipRRect(borderRadius: BorderRadius.circular(20), child: web),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Belvins letzte Nachricht in Kurzform, während Schritte oder Seite zu sehen sind.
class _LastSays extends StatelessWidget {
  const _LastSays({required this.conv, required this.onTap});
  final Conversation conv;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final last = conv.entries.lastOrNull;
    final text = last == null || last.role != 'assistant' ? '' : boardQuestion(last.text, max: 200);
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
            child: Row(children: [
              Expanded(child: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.35))),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Ziel, Stand und das Eine, was du tun kannst.
class GuideHeader extends StatelessWidget {
  const GuideHeader({super.key, required this.app, required this.conv, required this.guide, required this.busy, required this.hasPage, this.view, this.onView, this.onPage, this.short = false, this.bare = false});
  final AppController app;
  final Conversation conv;
  final Guide guide;
  final bool busy, hasPage;

  /// Umschalter Schritte | Seite | Chat (nur schmal)
  final GuideView? view;
  final ValueChanged<GuideView>? onView;

  /// „Seite ansehen“ (nur breit, solange sie zu ist)
  final VoidCallback? onPage;

  /// Weniger Text, weil darunter die Seite oder der Chat steht
  final bool short;

  /// Ohne eigene Fläche (sitzt schon auf einer)
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final browser = app.browser;
    final g = guide;
    final cur = g.current, total = g.steps.length;
    final piloted = g.history.isNotEmpty; // Schritte kommen beim Tun dazu – ein Ende steht noch nicht fest
    final hand = browser.handOverMessage;
    final yours = hand != null || (!busy && g.active && cur >= 0 && g.steps[cur].you);
    final (state, tone) = !g.active
        ? (g.unconfirmed ? (tr('Zu Ende, aber nicht bestätigt'), AppColors.call) : (tr('Geschafft'), c.mint))
        : yours
            ? (tr('Du bist dran'), AppColors.call)
            : busy
                ? (browser.activity.isNotEmpty ? 'Belvin ${browser.activity}' : tr('Belvin arbeitet daran'), c.mint)
                : (tr(app.guideResting(conv) ? 'Begleitung ruht' : 'Belvin wartet auf dich'), c.muted);
    final now = cur >= 0 ? g.steps[cur].text : (g.active && total > 0 ? g.steps.last.text : '');

    Future<void> menu(String v) async {
      final m = ScaffoldMessenger.of(context);
      switch (v) {
        case 'watch':
          app.settings.browserShowActions = !app.settings.browserShowActions;
          await app.saveSettingsNow();
          app.refreshUi();
          m.showSnackBar(SnackBar(
              content: Text(app.settings.browserShowActions
                  ? tr('Zusehen: Du siehst Mauszeiger, Klicks und Tippen im Browser.')
                  : tr('Nur Schritte: Belvin arbeitet schneller im Hintergrund und meldet sich, wenn du etwas tun musst.'))));
        case 'full':
          browser.show();
          browser.toggleFull();
        case 'out':
          await NativeFiles.openUrl(browser.url);
        case 'template':
          m.showSnackBar(SnackBar(content: Text(await app.saveGuideTemplate(conv))));
        case 'end':
          await app.endGuide(conv);
      }
    }

    final body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Expanded(child: Text(state, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
        PopupMenuButton<String>(
          tooltip: tr('Mehr'),
          icon: const Icon(Icons.more_horiz),
          onSelected: menu,
          itemBuilder: (_) => [
            CheckedPopupMenuItem(value: 'watch', checked: app.settings.browserShowActions, child: Text(tr('Zusehen'))),
            if (hasPage) PopupMenuItem(value: 'full', child: Text(tr('Seite im Vollbild'))),
            if (browser.hasPage) PopupMenuItem(value: 'out', child: Text(tr('Im normalen Browser öffnen'))),
            PopupMenuItem(value: 'template', child: Text(tr('Als Vorlage'))),
            PopupMenuItem(value: 'end', child: Text(g.active ? tr('Begleitung beenden') : tr('Schließen'))),
          ],
        ),
      ]),
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(g.goal, maxLines: short ? 1 : 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w700)),
          if (total > 0) ...[
            const SizedBox(height: 10),
            if (!piloted)
              Row(children: [
                for (var i = 0; i < total; i++)
                  Expanded(
                    child: Container(
                      height: 6,
                      margin: EdgeInsets.only(right: i < total - 1 ? 4 : 0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: switch (g.steps[i].status) { 'erledigt' => g.steps[i].unsure ? AppColors.call : c.mint, 'aktiv' => yours ? AppColors.call : Colors.white, _ => scheme.onSurface.withValues(alpha: 0.18) },
                      ),
                    ),
                  ),
              ]),
            const SizedBox(height: 7),
            Text(
              [
                !g.active
                    ? '$total ${tr('Schritte')}'
                    : piloted
                        ? '${tr('Schritt')} $total'
                        : '${tr('Schritt')} ${cur >= 0 ? cur + 1 : g.done} ${tr('von')} $total',
                if (now.isNotEmpty) now,
              ].join(': '),
              maxLines: short ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, height: 1.35),
            ),
          ],
        ]),
      ),
      // Übergabe: was zu tun ist, und der Knopf dazu
      if (yours || (g.active && !busy))
        Container(
          margin: const EdgeInsets.only(top: 12, right: 12),
          padding: yours ? const EdgeInsets.fromLTRB(16, 12, 12, 12) : EdgeInsets.zero,
          decoration: yours ? BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(20)) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (yours) ...[
              Text(hand ?? now, maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.onCall)),
              const SizedBox(height: 10),
            ],
            Wrap(spacing: 8, runSpacing: 6, children: [
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: yours ? AppColors.onCall : c.mint, foregroundColor: yours ? Colors.white : const Color(0xFF16261F), minimumSize: const Size(104, 44), shape: const StadiumBorder()),
                onPressed: hand != null ? () => browser.finishHandOver(true) : () => app.send('Weiter mit dem nächsten Schritt.'),
                child: Text(yours ? tr('Erledigt, weiter') : tr('Weiter')),
              ),
              if (hand != null)
                TextButton(style: TextButton.styleFrom(foregroundColor: AppColors.onCall, minimumSize: const Size(0, 44)), onPressed: () => browser.finishHandOver(false), child: Text(tr('Abbrechen'))),
              if (yours && view != null && view != GuideView.page && hasPage)
                TextButton(style: TextButton.styleFrom(foregroundColor: AppColors.onCall, minimumSize: const Size(0, 44)), onPressed: () => onView?.call(GuideView.page), child: Text(tr('Zur Seite'))),
            ]),
          ]),
        ),
      if (browser.watch != null)
        Row(children: [
          Expanded(child: Text('Belvin ${browser.watch!.label}', style: const TextStyle(fontSize: 14))),
          TextButton(onPressed: browser.stopWatch, child: Text(tr('Stopp'))),
        ])
      else if (g.note.isNotEmpty && !short)
        Padding(padding: const EdgeInsets.only(top: 8, right: 12), child: Text(g.note, style: const TextStyle(fontSize: 14, height: 1.4))),
      if (onPage != null && hasPage)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(onPressed: onPage, icon: const Icon(Icons.vertical_split_outlined, size: 18), label: Text(tr('Seite daneben zeigen'))),
          ),
        ),
      if (view != null && onView != null)
        Padding(
          padding: const EdgeInsets.only(top: 12, right: 12),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: c.well, borderRadius: BorderRadius.circular(24)),
            child: Row(children: [
              for (final (v, label) in [(GuideView.steps, tr('Schritte')), (GuideView.page, tr('Seite')), (GuideView.chat, tr('Chat'))])
                Expanded(
                  child: Material(
                    color: view == v ? c.raised : Colors.transparent,
                    borderRadius: BorderRadius.circular(21),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: v == GuideView.page && !hasPage ? null : () => onView!(v),
                      child: Container(
                        height: 42,
                        alignment: Alignment.center,
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: view == v ? FontWeight.w700 : FontWeight.w500, color: v == GuideView.page && !hasPage ? c.faint : scheme.onSurface)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
    ]);
    if (bare) return Padding(padding: const EdgeInsets.fromLTRB(22, 10, 8, 10), child: body);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 6, 14),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(26)),
      child: body,
    );
  }
}

/// Der Weg: alle Schritte, darunter, was Belvin zuletzt getan hat und warum.
class GuideSteps extends StatelessWidget {
  const GuideSteps({super.key, required this.guide, required this.busy, required this.padding, this.shrink = false});
  final Guide guide;
  final bool busy, shrink;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final steps = guide.steps;
    final log = guide.log.reversed.take(12).toList();
    // kommen Schritte laufend dazu, steht der neueste oben
    final piloted = guide.history.isNotEmpty;
    final order = [for (var i = 0; i < steps.length; i++) i];
    // neben der offenen Seite ist wenig Platz: ab dem Schritt vor dem jetzigen
    final from = shrink && !piloted && guide.current > 1 ? guide.current - 1 : 0;
    final shown = piloted ? order.reversed.toList() : order.sublist(from);
    return ListView(shrinkWrap: shrink, padding: padding, children: [
      for (final (k, i) in shown.indexed)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 26,
              child: Column(children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: switch (steps[i].status) { 'erledigt' => steps[i].unsure ? c.raised : c.mint, 'aktiv' => steps[i].you && !busy ? AppColors.call : Colors.white, _ => c.raised },
                  ),
                  child: steps[i].status == 'erledigt'
                      ? Icon(steps[i].unsure ? Icons.question_mark : Icons.check, size: 16, color: steps[i].unsure ? Colors.white : const Color(0xFF16261F))
                      : Text('${i + 1}', style: TextStyle(fontSize: 13, height: 1, fontWeight: FontWeight.w700, color: steps[i].status == 'aktiv' ? AppColors.onCall : Colors.white)),
                ),
                if (k < shown.length - 1) Expanded(child: Container(width: 2, color: steps[i].status == 'erledigt' ? c.mint : c.raised)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 2, bottom: k < shown.length - 1 ? 18 : 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(steps[i].text,
                      style: TextStyle(fontSize: 15.5, height: 1.35, fontWeight: steps[i].status == 'aktiv' ? FontWeight.w700 : FontWeight.w400, color: steps[i].status == 'erledigt' ? c.muted : scheme.onSurface)),
                  if (steps[i].you && steps[i].status != 'erledigt') Text(tr('machst du selbst'), style: TextStyle(fontSize: 13, color: c.muted)),
                  if (steps[i].status == 'erledigt' && (steps[i].unsure || steps[i].proof.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(guideProof(steps[i]), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, height: 1.35, color: steps[i].unsure ? AppColors.call : c.mint)),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      if (log.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(tr('Was zuletzt geschah'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
        for (final x in log)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x['was'] ?? '', style: const TextStyle(fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600)),
              if ([x['warum'], x['ergebnis']].any((s) => (s ?? '').isNotEmpty))
                Text([for (final s in [x['warum'], x['ergebnis']]) if ((s ?? '').isNotEmpty) s].join(' → '), style: TextStyle(fontSize: 13.5, height: 1.4, color: c.muted)),
            ]),
          ),
      ],
      if (steps.isEmpty && log.isEmpty) Text(tr('Belvin macht gerade den Plan.'), style: const TextStyle(fontSize: 15)),
    ]);
  }
}
