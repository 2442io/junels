// Schnelle Wege: aus jeder Unterseite direkt in einen anderen Bereich oder zurück zum Chat –
// ohne Seite für Seite zurückzugehen.

import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import 'floating_junels.dart';
import 'junels_bell.dart';
import 'mac_sidebar.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'quick_menu.dart';
import 'self_test_page.dart';
import 'monitor_page.dart';
import 'conversation_page.dart';
import 'theme.dart';
import 'today_view.dart' show Pulse;
import '../l10n.dart';

/// AppBar mit Schnellnavigation (⋯-Raster rechts), sobald man tiefer als die Startseite ist.
class JAppBar extends AppBar {
  JAppBar({
    super.key,
    super.title,
    List<Widget>? actions,
    super.leading,
    super.bottom,
    super.backgroundColor,
    super.foregroundColor,
    super.toolbarHeight,
    super.titleSpacing,
    super.automaticallyImplyLeading,
    super.centerTitle,
  }) : super(actions: [...?actions, const QuickNavButton(), const SizedBox(width: 4)]);
}

class QuickNavButton extends StatelessWidget {
  const QuickNavButton({super.key});

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is PopupRoute) return const SizedBox.shrink();
    // Design „Begleiter“: kein eigenes Schnellmenü-Symbol – das steckt in der Figur. Oben steht die Glocke.
    if (AppScope.of(context).settings.uiStyle == 'begleiter') return const JunelsBell();
    // Handy: der schwebende Knopf rechts unten übernimmt (eine Hand reicht)
    if (MediaQuery.sizeOf(context).width < 700) return const SizedBox.shrink();
    // überall gleich: auf jeder Seite, auch am Desktop und auf der Startseite
    return IconButton(
      tooltip: tr('Schnell wechseln'),
      icon: const Icon(Icons.apps_rounded),
      onPressed: () => showQuickNav(context),
    );
  }
}

/// Zurück zum Chat – alle offenen Seiten auf einmal schließen.
void goHome(BuildContext context) => Navigator.of(context).popUntil((r) => r.isFirst);

Future<void> showQuickNav(BuildContext context) async {
  final app = AppScope.read(context);
  // Design „Begleiter“: überall dasselbe Schnellmenü mit sechs Zeilen
  if (app.settings.uiStyle == 'begleiter') return showQuickMenu(context);
  final rootContext = Navigator.of(context, rootNavigator: true).context;
  // Desktop: Bereiche sind eingebettet (Seitenleiste) – dorthin wechseln statt eine Seite zu öffnen
  final shell = context.getInheritedWidgetOfExactType<ShellNav>();
  final c = AppColors.of(context);
  final sections = [
    (AppSection.inbox, app.todoCount > 0 ? '${app.todoCount}' : null),
    (AppSection.extensions, null),
    (AppSection.prompts, null),
    (AppSection.knowledge, app.memory.pending.isNotEmpty ? '${app.memory.pending.length}' : null),
    (AppSection.activity, null),
    (AppSection.settings, null),
    (AppSection.help, null),
  ];
  final canLeft = ShellControls.openLeft != null;
  final canRight = ShellControls.openRight != null;
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Center(
        heightFactor: 1,
        // Mac/Tablet: nicht über die ganze Breite ziehen – sonst werden die Kacheln riesig und unten abgeschnitten
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // oben links: Menü (Seitenleiste), oben rechts: Artefakte & Metriken
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Row(children: [
              TextButton.icon(
                icon: const Icon(Icons.menu),
                label: Text(tr('Menü')),
                onPressed: canLeft ? () => Navigator.pop(ctx, 'left') : null,
              ),
              const Spacer(),
              IconButton(tooltip: tr('Schließen'), icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.dashboard_outlined),
                label: Text(tr('Artefakte')),
                iconAlignment: IconAlignment.end,
                onPressed: canRight ? () => Navigator.pop(ctx, 'right') : null,
              ),
            ]),
          ),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.forum_outlined),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Zum Chat'))),
                onPressed: () => Navigator.pop(ctx, 'home'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Neuer Chat'))),
                onPressed: () => Navigator.pop(ctx, 'new'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.graphic_eq),
                label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Voice')),
                onPressed: () => Navigator.pop(ctx, 'voice'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          const SizedBox(height: 12),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 120,
              mainAxisExtent: 92,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            children: [
              for (final (s, badge) in sections)
                InkWell(
                  borderRadius: BorderRadius.circular(Ui.r),
                  onTap: () => Navigator.pop(ctx, s),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Badge(
                      isLabelVisible: badge != null,
                      label: Text(badge ?? ''),
                      backgroundColor: c.violet,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12)),
                        child: Icon(s.icon, size: 22),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(_short(s), textAlign: TextAlign.center, maxLines: 2, style: Theme.of(ctx).textTheme.labelSmall),
                  ]),
                ),
            ],
          ),
        ]),
          ),
        ),
      ),
    ),
  );
  if (picked == null || !rootContext.mounted) return;
  final navigator = Navigator.of(rootContext);
  navigator.popUntil((r) => r.isFirst);
  if (picked == 'left' || picked == 'right') {
    shell?.go(AppSection.chat);
    // nach dem Schließen der Seiten das Menü öffnen
    await Future<void>.delayed(const Duration(milliseconds: 250));
    (picked == 'left' ? ShellControls.openLeft : ShellControls.openRight)?.call();
    return;
  }
  if (picked == 'voice') {
    shell?.go(AppSection.chat);
    if (rootContext.mounted) await openConversation(rootContext);
    return;
  }
  if (picked == 'monitor') {
    if (rootContext.mounted) Navigator.of(rootContext).push(MaterialPageRoute(builder: (_) => const MonitorPage()));
    return;
  }
  if (picked == 'selftest') {
    if (rootContext.mounted) Navigator.of(rootContext).push(MaterialPageRoute(builder: (_) => const SelfTestPage()));
    return;
  }
  if (picked == 'home' || picked == 'new') {
    if (picked == 'new') app.newConversation();
    shell?.go(AppSection.chat);
    return;
  }
  if (picked is! AppSection) return;
  if (shell != null && shell.embedded) {
    shell.go(picked);
  } else {
    shell?.go(AppSection.chat);
    navigator.push(MaterialPageRoute(builder: (_) => pageFor(picked)));
  }
}

String _short(AppSection s) => switch (s) {
      AppSection.inbox => tr('Benach­richtigungen'),
      AppSection.flows => tr('Prozesse'),
      AppSection.tasks => tr('Geplant'),
      AppSection.prompts => tr('Vorlagen'),
      AppSection.extensions => tr('Extensions'),
      AppSection.skills => tr('Skills'),
      AppSection.knowledge => tr('Wissen'),
      AppSection.activity => tr('Aktivität'),
      AppSection.settings => tr('Einstellungen'),
      AppSection.help => tr('Hilfe'),
      _ => s.title,
    };


/// Schwebender Schnellmenü-Knopf rechts unten (Handy, auf Unterseiten). Auf dem Chat sitzt er schon über der Eingabe.
class QuickFabLayer extends StatelessWidget {
  const QuickFabLayer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final phone = mq.size.width < 700;
    final app = AppScope.of(context);
    final companion = app.settings.uiStyle == 'begleiter';
    // Mac (breit): feste Seitenleiste links auf jeder Seite – über dem Navigator, damit sie nie verschwindet
    final side = companion && mq.size.width >= 1100;
    MacSidebar.shown = side;
    Widget body = child;
    if (side) {
      body = ValueListenableBuilder<bool>(
        valueListenable: MacSidebar.collapsed,
        builder: (context, small, _) {
          final w = small ? MacSidebar.narrow : MacSidebar.wide;
          return Row(children: [
            const MacSidebar(),
            Expanded(child: MediaQuery(data: mq.copyWith(size: Size(mq.size.width - w, mq.size.height)), child: child)),
          ]);
        },
      );
    }
    // Eigene Overlay-Ebene: Diese Ebene liegt über dem Navigator, Hinweise (Tooltips) der Figur und der
    // Seitenleiste brauchen aber ein Overlay über sich – sonst zeigt Flutter statt der Figur einen Fehler.
    return _LayerOverlay(child: Stack(children: [
      Positioned.fill(child: body),
      ListenableBuilder(
        listenable: Listenable.merge([ShellControls.pages, ShellControls.popup, ShellControls.immersive, ShellControls.pageActions, MacSidebar.collapsed, JunelsSeat.away]),
        builder: (context, _) {
          // Die Figur mit dem Schnellmenü ist auf JEDER Seite da – auch im Gespräch, beim Anrufen und Mitschreiben
          // (dort rechts am Rand, damit sie keine Knöpfe verdeckt). Nur Dialoge und die Tour blenden sie aus.
          if (ShellControls.popup.value > 0) return const SizedBox.shrink();
          final immersive = ShellControls.immersive.value > 0;
          final scheme = Theme.of(context).colorScheme;
          void open() {
            final ctx = ShellControls.navigatorKey.currentState?.overlay?.context;
            if (ctx != null) showQuickNav(ctx);
          }

          // Design „Begleiter“: EINE Belvin-Figur über allem – auf jeder Seite, Handy wie Mac. Sie sitzt im
          // Eingabefeld (wenn eins zu sehen ist), sonst links unten; ziehen verschiebt sie frei.
          if (companion) {
            final extra = ShellControls.activeActions;
            return Positioned(
              left: side ? (MacSidebar.collapsed.value ? MacSidebar.narrow : MacSidebar.wide) : 0,
              top: 0,
              right: 0,
              bottom: 0,
              child: FloatingJunels(
                app: app,
                onTap: open,
                immersive: immersive,
                size: immersive ? kImmersiveFigureSize : 52,
                // Diese Seite hat eigene Menüpunkte (z. B. „Neu“): Die Figur macht darauf aufmerksam
                badge: extra.isEmpty
                    ? null
                    : Pulse(
                        color: AppColors.of(context).mint,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(color: AppColors.of(context).mint, shape: BoxShape.circle, border: Border.all(color: scheme.surface, width: 2)),
                          child: Icon(extra.first.icon, size: 15, color: const Color(0xFF16261F)),
                        ),
                      ),
              ),
            );
          }
          if (!phone || mq.viewInsets.bottom > 0 || ShellControls.pages.value <= 1) return const SizedBox.shrink();
          return Positioned(
            right: 16,
            top: immersive ? mq.padding.top + kToolbarHeight + 12 : null,
            bottom: immersive ? null : 16 + mq.padding.bottom,
            child: Material(
              color: scheme.primaryContainer,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: open,
                child: SizedBox(width: 54, height: 54, child: Icon(Icons.apps_rounded, color: scheme.onPrimaryContainer, semanticLabel: tr('Schnellmenü'))),
              ),
            ),
          );
        },
      ),
    ]));
  }
}

/// Overlay mit einem einzigen Eintrag, der beim Neuaufbau der Eltern mitgezogen wird.
class _LayerOverlay extends StatefulWidget {
  const _LayerOverlay({required this.child});
  final Widget child;
  @override
  State<_LayerOverlay> createState() => _LayerOverlayState();
}

class _LayerOverlayState extends State<_LayerOverlay> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => widget.child, maintainState: true);

  @override
  void didUpdateWidget(covariant _LayerOverlay old) {
    super.didUpdateWidget(old);
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

/// Der Hauptknopf einer Unterseite („Neu“, „App freigeben“ …).
/// Im Design „Begleiter“ am Handy erscheint er nicht als eigener Knopf, sondern oben im Schnellmenü –
/// so bleibt links unten immer die Figur. Sonst (klassisch, Mac) ist er der gewohnte Knopf.
class PageFab extends StatefulWidget {
  const PageFab({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  State<PageFab> createState() => _PageFabState();
}

class _PageFabState extends State<PageFab> implements PageActionHandle {
  @override
  IconData get icon => widget.icon;
  @override
  String get label => widget.label;
  @override
  bool get isCurrent => mounted && (ModalRoute.of(context)?.isCurrent ?? true);
  @override
  void run() => widget.onPressed();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ShellControls.pageActions.value = [...ShellControls.pageActions.value, this];
    });
  }

  @override
  void dispose() {
    final me = this;
    WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.pageActions.value = [for (final a in ShellControls.pageActions.value) if (!identical(a, me)) a]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final companion = AppScope.of(context).settings.uiStyle == 'begleiter';
    if (companion && MediaQuery.sizeOf(context).width < 700) return const SizedBox.shrink();
    final fab = FloatingActionButton.extended(heroTag: null, onPressed: widget.onPressed, icon: Icon(widget.icon), label: Text(widget.label));
    // links unten sitzt die Figur – der Knopf steht daneben, nicht darunter
    return companion ? Padding(padding: const EdgeInsets.only(left: 64), child: fab) : fab;
  }
}
