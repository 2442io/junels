// Browser-Leiste über dem Chat: zeigt, was der Agent im Browser tut.
// Die Seite selbst ist eingeklappt und lässt sich bei Bedarf aufklappen.
// Die Web-Ansicht bleibt immer an derselben Stelle im Fenster (eingeklappt = 0 px hoch),
// damit sie eine echte Größe hat und Seiten richtig aufbaut.

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/browser_service.dart';
import 'skills_page.dart' show MacroReviewPage;
import 'theme.dart';
import '../state/native_files.dart';

class BrowserDock extends StatelessWidget {
  const BrowserDock({super.key, required this.browser, required this.child});
  final BrowserService browser;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: browser,
      builder: (context, _) {
        // Beim Vormachen zeigt die eigene Seite den Browser (eine Ansicht darf nur einmal im Fenster hängen)
        if (!browser.created || browser.recording) return child;
        return LayoutBuilder(builder: (context, c) {
          final show = browser.visible;
          final open = show && browser.expanded;
          final full = open && browser.full;
          // Vollbild: die Seite füllt alles bis auf eine schmale Leiste (der Chat bleibt erhalten, nur ausgeblendet)
          final pageH = full ? (c.maxHeight - FullBrowserBar.height - 1).clamp(0.0, double.infinity) : open ? c.maxHeight * 0.48 : 0.0;
          return Column(
            children: [
              if (show) full ? FullBrowserBar(browser: browser) : _Bar(browser: browser),
              SizedBox(
                key: const ValueKey('browser-page'),
                height: pageH,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: open ? pageH : 760,
                    maxHeight: open ? pageH : 760,
                    child: WebViewWidget(controller: browser.controller),
                  ),
                ),
              ),
              if (open) Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
              Expanded(key: const ValueKey('browser-chat'), child: Offstage(offstage: full, child: child)),
            ],
          );
        });
      },
    );
  }
}

/// Leiste im Vollbild: was Belvin gerade tut, Übergabe/Weiter, zurück zum Chat.
class FullBrowserBar extends StatelessWidget {
  const FullBrowserBar({super.key, required this.browser});
  final BrowserService browser;
  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final host = (Uri.tryParse(browser.url)?.host ?? '').replaceFirst('www.', '');
    final hand = browser.handOverMessage;
    if (AppColors.isSoft(context)) return _soft(context, host, hand);
    return Material(
      color: hand != null ? scheme.tertiaryContainer : scheme.secondaryContainer,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
          child: Row(children: [
            browser.loading
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onSecondaryContainer))
                : Icon(hand != null ? Icons.pan_tool_alt_outlined : Icons.smart_toy_outlined, size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hand ?? (browser.activity.isNotEmpty ? 'Belvin ${browser.activity}' : (browser.loading ? 'Seite lädt …' : 'Belvin schaut sich die Seite an')),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600)),
                Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: scheme.onSecondaryContainer.withValues(alpha: 0.75))),
              ]),
            ),
            if (hand != null) ...[
              TextButton(onPressed: () => browser.finishHandOver(false), child: const Text('Abbrechen')),
              FilledButton(onPressed: () => browser.finishHandOver(true), child: const Text('Weiter')),
              const SizedBox(width: 6),
            ],
            IconButton(
              tooltip: 'Im normalen Browser öffnen',
              icon: Icon(Icons.open_in_new, size: 20, color: scheme.onSecondaryContainer),
              onPressed: browser.hasPage ? () => NativeFiles.openUrl(browser.url) : null,
            ),
            FilledButton.tonalIcon(
              onPressed: browser.toggleFull,
              icon: const Icon(Icons.fullscreen_exit, size: 18),
              label: const Text('Zum Chat'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Handy: eine Zeile, die sagt, was geschieht. Bist du dran, wird sie gelb.
extension on FullBrowserBar {
  Widget _soft(BuildContext context, String host, String? hand) {
    final c = AppColors.of(context);
    final ink = hand != null ? AppColors.onCall : Colors.white;
    return Material(
      color: hand != null ? AppColors.call : c.well,
      child: SizedBox(
        height: FullBrowserBar.height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hand ?? (browser.activity.isNotEmpty ? 'Belvin ${browser.activity}' : (browser.loading ? tr('Seite lädt …') : tr('Belvin schaut sich die Seite an'))),
                    maxLines: hand != null ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: ink)),
                if (hand == null) Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ]),
            ),
            if (hand != null) ...[
              IconButton(tooltip: tr('Abbrechen'), icon: Icon(Icons.close, color: ink), onPressed: () => browser.finishHandOver(false)),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white, shape: const StadiumBorder()),
                onPressed: () => browser.finishHandOver(true),
                child: Text(tr('Weiter')),
              ),
            ] else
              IconButton(tooltip: tr('Im normalen Browser öffnen'), icon: const Icon(Icons.open_in_new, size: 20), onPressed: browser.hasPage ? () => NativeFiles.openUrl(browser.url) : null),
            IconButton(tooltip: tr('Zum Chat'), icon: Icon(Icons.fullscreen_exit, color: ink), onPressed: browser.toggleFull),
          ]),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.browser});
  final BrowserService browser;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final host = (Uri.tryParse(browser.url)?.host ?? '').replaceFirst('www.', '');
    final label = browser.title.isNotEmpty ? browser.title : (host.isEmpty ? 'Browser' : host);
    if (AppColors.isSoft(context)) return SoftBrowserBar(browser: browser, title: label);
    return Material(
      color: scheme.secondaryContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: browser.toggleExpanded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: [
                  browser.loading
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onSecondaryContainer))
                      : Icon(Icons.travel_explore, size: 20, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(browser.activity.isNotEmpty ? 'Belvin ${browser.activity}' : (browser.loading ? 'Browser lädt …' : 'Browser'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelSmall?.copyWith(color: scheme.onSecondaryContainer.withValues(alpha: 0.8))),
                        Text(label,
                            style: t.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  if (browser.expanded) ...[
                    IconButton(
                      tooltip: 'Zurück',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.arrow_back, size: 20, color: scheme.onSecondaryContainer),
                      onPressed: browser.hasPage ? browser.back : null,
                    ),
                    IconButton(
                      tooltip: 'Im normalen Browser öffnen',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.open_in_new, size: 20, color: scheme.onSecondaryContainer),
                      onPressed: browser.hasPage ? () => NativeFiles.openUrl(browser.url) : null,
                    ),
                  ],
                  IconButton(
                    tooltip: 'Vollbild – Belvin zuschauen',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.fullscreen, color: scheme.onSecondaryContainer),
                    onPressed: browser.toggleFull,
                  ),
                  IconButton(
                    tooltip: browser.expanded ? 'Seite einklappen' : 'Seite anzeigen',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(browser.expanded ? Icons.expand_less : Icons.expand_more, color: scheme.onSecondaryContainer),
                    onPressed: browser.toggleExpanded,
                  ),
                  IconButton(
                    tooltip: 'Leiste schließen',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 20, color: scheme.onSecondaryContainer),
                    onPressed: browser.hide,
                  ),
                ],
              ),
            ),
          ),
          if (browser.watch != null)
            Container(
              width: double.infinity,
              color: scheme.primaryContainer,
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(children: [
                Icon(Icons.visibility_outlined, size: 18, color: scheme.onPrimaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Belvin ${browser.watch!.label} – du bekommst eine Benachrichtigung',
                      style: t.bodySmall?.copyWith(color: scheme.onPrimaryContainer)),
                ),
                TextButton(onPressed: browser.stopWatch, child: const Text('Stopp')),
              ]),
            ),
          if (browser.handOverMessage != null)
            Container(
              width: double.infinity,
              color: scheme.tertiaryContainer,
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.pan_tool_alt_outlined, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(browser.handOverMessage!, style: t.bodySmall?.copyWith(color: scheme.onTertiaryContainer)),
                  ),
                  TextButton(onPressed: () => browser.finishHandOver(false), child: const Text('Abbrechen')),
                  FilledButton(onPressed: () => browser.finishHandOver(true), child: const Text('Weiter')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Handy: Was Belvin auf der Seite tut, als ruhige Fläche. Nur wenn du dran bist, steht darunter eine gelbe Karte.
String browserLabel(BrowserService b) => b.title.isNotEmpty ? b.title : (Uri.tryParse(b.url)?.host ?? '').replaceFirst('www.', '');

class SoftBrowserBar extends StatelessWidget {
  const SoftBrowserBar({super.key, required this.browser, required this.title, this.hand = true});

  /// „Du bist dran“ hier zeigen (nicht, wenn der Begleit-Plan das schon tut)
  final bool hand;
  final BrowserService browser;
  final String title;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hand = this.hand ? browser.handOverMessage : null;
    final watch = browser.watch;
    return Material(
      color: c.canvas,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(26),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: browser.toggleExpanded,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 4, 6),
                child: Row(children: [
                  if (browser.loading) ...[
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.mint)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(browser.activity.isNotEmpty ? 'Belvin ${browser.activity}' : (browser.loading ? tr('Seite lädt …') : tr('Seite')),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.muted)),
                    ]),
                  ),
                  IconButton(tooltip: tr('Vollbild – Belvin zuschauen'), icon: const Icon(Icons.fullscreen), onPressed: browser.toggleFull),
                  IconButton(
                    tooltip: browser.expanded ? tr('Seite einklappen') : tr('Seite anzeigen'),
                    icon: Icon(browser.expanded ? Icons.expand_less : Icons.expand_more),
                    onPressed: browser.toggleExpanded,
                  ),
                  // Seltenes ins Menü, damit der Text Platz hat
                  PopupMenuButton<String>(
                    tooltip: tr('Mehr'),
                    onSelected: (v) => switch (v) {
                      'back' => browser.back(),
                      'out' => NativeFiles.openUrl(browser.url),
                      _ => browser.hide(),
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'back', enabled: browser.hasPage, child: Text(tr('Zurück'))),
                      PopupMenuItem(value: 'out', enabled: browser.hasPage, child: Text(tr('Im normalen Browser öffnen'))),
                      PopupMenuItem(value: 'hide', child: Text(tr('Leiste schließen'))),
                    ],
                  ),
                ]),
              ),
            ),
          ),
          if (watch != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 0, 0),
              child: Row(children: [
                Expanded(child: Text('Belvin ${watch.label}. ${tr('Du bekommst eine Benachrichtigung.')}', style: const TextStyle(fontSize: 13))),
                TextButton(onPressed: browser.stopWatch, child: Text(tr('Stopp'))),
              ]),
            ),
          if (hand != null)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.fromLTRB(20, 14, 18, 14),
              decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(26)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Du bist dran'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onCall)),
                const SizedBox(height: 3),
                Text(hand, style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.onCall)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.onCall, foregroundColor: Colors.white, minimumSize: const Size(112, 48), shape: const StadiumBorder()),
                    onPressed: () => browser.finishHandOver(true),
                    child: Text(tr('Weiter')),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.onCall.withValues(alpha: 0.12), foregroundColor: AppColors.onCall, minimumSize: const Size(92, 48), shape: const StadiumBorder()),
                    onPressed: () => browser.finishHandOver(false),
                    child: Text(tr('Abbrechen')),
                  ),
                ]),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Vormachen: eigene Seite mit dem Browser – du zeigst den Ablauf, Belvin zeichnet auf.
class RecordPage extends StatelessWidget {
  const RecordPage({super.key, required this.skillName});
  final String skillName;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final b = app.browser;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    void cancel() {
      app.finishRecording(keep: false);
      Navigator.of(context).pop();
    }

    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final steps = b.recorded.reversed.take(3).toList();
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) cancel();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(tooltip: 'Abbrechen', icon: const Icon(Icons.close), onPressed: cancel),
              title: Row(children: [
                Icon(Icons.fiber_manual_record, color: Colors.red.shade600, size: 16),
                const SizedBox(width: 8),
                Expanded(child: Text('Vormachen · ${b.recorded.length} Schritte', overflow: TextOverflow.ellipsis)),
              ]),
              actions: [
                IconButton(tooltip: 'Zurück', icon: const Icon(Icons.arrow_back), onPressed: b.hasPage ? b.back : null),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilledButton(
                    onPressed: () {
                      final s = app.finishRecording();
                      if (s == null) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MacroReviewPage(skillId: s.id)));
                      }
                    },
                    child: const Text('Fertig'),
                  ),
                ),
              ],
            ),
            body: Column(children: [
              Container(
                width: double.infinity,
                color: scheme.secondaryContainer,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Text(
                    '„$skillName“: Mach den Ablauf einfach vor – suchen, filtern, ausfüllen. Dann „Fertig“. '
                    'Passwörter und 🔒-Felder werden nie aufgezeichnet.',
                    style: t.bodySmall?.copyWith(color: scheme.onSecondaryContainer)),
              ),
              if (b.loading) LinearProgressIndicator(value: b.progress > 0 ? b.progress / 100 : null, minHeight: 2),
              Expanded(child: WebViewWidget(controller: b.controller)),
              if (steps.isNotEmpty)
                Container(
                  width: double.infinity,
                  color: scheme.surfaceContainerHighest,
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('Zuletzt aufgezeichnet', style: t.labelSmall),
                    for (final e in steps)
                      Text(_label(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                  ]),
                ),
            ]),
          ),
        );
      },
    );
  }

  static String _label(Map<String, dynamic> e) {
    final h = (e['hints'] as Map?) ?? const {};
    final l = '${h['label'] ?? ''}'.isNotEmpty ? '${h['label']}' : '${h['text'] ?? h['name'] ?? ''}';
    return switch ('${e['kind']}') {
      'type' => e['secret'] == true ? '🔒 „$l“ (nicht aufgezeichnet)' : '⌨ „$l“ ← ${e['value'] ?? ''}',
      'select' => '☰ „$l“: ${e['value'] ?? ''}',
      'check' => '☑ „$l“',
      _ => '👆 „$l“',
    };
  }
}
