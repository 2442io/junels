// Begleit-Karte über dem Chat: Ziel, Plan mit Häkchen, aktueller Schritt, Beobachtung, Vorlage speichern.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/guide.dart';
import 'theme.dart';

class GuideCard extends StatefulWidget {
  const GuideCard({super.key});

  @override
  State<GuideCard> createState() => _GuideCardState();
}

class _GuideCardState extends State<GuideCard> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final conv = app.current;
    final g = Guide.of(conv);
    if (conv == null || g == null) return const SizedBox.shrink();
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final cur = g.current;
    final total = g.steps.length;
    final watch = app.browser.watch;
    final busy = app.running && app.runningConvId == conv.id; // Begleiten läuft nie parallel

    Widget stepRow(int i) {
      final s = g.steps[i];
      final (icon, color) = switch (s.status) {
        'erledigt' => s.unsure ? (Icons.help_outline, c.amber) : (Icons.check_circle, c.mint),
        'aktiv' => (Icons.play_circle_fill, c.amber),
        _ => (Icons.radio_button_unchecked, c.faint),
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${i + 1}. ${s.text}${s.unsure ? ' (${tr('nicht bestätigt')})' : ''}',
              style: t.bodyMedium?.copyWith(
                color: s.status == 'erledigt' ? c.muted : scheme.onSurface,
                fontWeight: s.status == 'aktiv' ? FontWeight.w600 : null,
                decoration: s.status == 'erledigt' ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (s.you)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: c.violetSoft, borderRadius: BorderRadius.circular(99)),
              child: Text('du', style: t.labelSmall?.copyWith(color: c.violet)),
            ),
        ]),
      );
    }

    final headline = !g.active
        ? '${tr(g.unconfirmed ? 'Zu Ende, aber nicht bestätigt' : 'Geschafft')} · ${g.goal}'
        : cur >= 0
            ? 'Schritt ${cur + 1}/$total · ${g.steps[cur].text}'
            : (g.history.isNotEmpty && g.steps.isNotEmpty ? g.steps.last.text : g.goal);
    final piloted = g.history.isNotEmpty;

    void showPage() {
      if (!app.browser.expanded) app.browser.toggleExpanded();
      app.browser.show();
    }

    Future<void> toggleWatch() async {
      final m = ScaffoldMessenger.of(context);
      app.settings.browserShowActions = !app.settings.browserShowActions;
      await app.saveSettingsNow();
      if (!mounted) return;
      setState(() {});
      m.showSnackBar(SnackBar(
          content: Text(app.settings.browserShowActions
              ? tr('Zusehen: Du siehst Mauszeiger, Klicks und Tippen im Browser.')
              : tr('Nur Schritte: Belvin arbeitet schneller im Hintergrund und meldet sich, wenn du etwas tun musst.'))));
    }

    Future<void> saveTemplate() async {
      final m = ScaffoldMessenger.of(context);
      final r = await app.saveGuideTemplate(conv);
      m.showSnackBar(SnackBar(content: Text(r)));
    }

    // Handy: Ziel und Stand auf einen Blick, der Weg als Linie, ein Hauptknopf – Seltenes im Menü
    if (AppColors.isSoft(context)) {
      final yours = g.active && cur >= 0 && g.steps[cur].you;
      final state = !g.active
          ? tr('Geschafft')
          : busy
              ? (app.browser.activity.isNotEmpty ? 'Belvin ${app.browser.activity}' : tr('Belvin arbeitet daran'))
              : yours
                  ? tr('Du bist dran')
                  : tr(app.guideResting(conv) ? 'Begleitung ruht' : 'Begleitung läuft');
      return Container(
        margin: EdgeInsets.fromLTRB(Ui.sidePad(context, column: Ui.chatWidth(context)), 6, Ui.sidePad(context, column: Ui.chatWidth(context)), 6),
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
        decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(26)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      [state, if (total > 0) piloted ? '$total ${total == 1 ? tr('Schritt') : tr('Schritte')}' : '${g.done} ${tr('von')} $total'].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: yours && !busy ? AppColors.call : c.mint)),
                  const SizedBox(height: 2),
                  Text(_open || cur < 0 ? g.goal : g.steps[cur].text,
                      maxLines: _open ? 2 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            IconButton(tooltip: _open ? tr('Weg ausblenden') : tr('Weg zeigen'), icon: Icon(_open ? Icons.expand_less : Icons.expand_more), onPressed: () => setState(() => _open = !_open)),
            PopupMenuButton<String>(
              tooltip: tr('Mehr'),
              onSelected: (v) => switch (v) {
                'watch' => toggleWatch(),
                'template' => saveTemplate(),
                _ => app.endGuide(conv),
              },
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: 'watch', checked: app.settings.browserShowActions, child: Text(tr('Zusehen'))),
                PopupMenuItem(value: 'template', child: Text(tr('Als Vorlage'))),
                PopupMenuItem(value: 'end', child: Text(g.active ? tr('Beenden') : tr('Schließen'))),
              ],
            ),
          ]),
          if (_open) ...[
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height * 0.26).clamp(120.0, 240.0)),
              child: SingleChildScrollView(
                // immer beim jetzigen Schritt: Erledigtes liegt darüber
                reverse: cur < 0 || cur > total - 4,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < total; i++)
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(
                          width: 24,
                          child: Column(children: [
                            Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: switch (g.steps[i].status) { 'erledigt' => g.steps[i].unsure ? c.raised : c.mint, 'aktiv' => g.steps[i].you ? AppColors.call : Colors.white, _ => c.raised },
                              ),
                              child: g.steps[i].status == 'erledigt'
                                  ? Icon(g.steps[i].unsure ? Icons.question_mark : Icons.check, size: 15, color: g.steps[i].unsure ? Colors.white : const Color(0xFF16261F))
                                  : Text('${i + 1}', style: TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w600, color: g.steps[i].status == 'aktiv' ? AppColors.onCall : Colors.white)),
                            ),
                            if (i < total - 1) Expanded(child: Container(width: 2, color: g.steps[i].status == 'erledigt' ? c.mint : c.raised)),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: i < total - 1 ? 14 : 2, right: 10),
                            child: Text(g.steps[i].you ? '${g.steps[i].text} (${tr('du')})' : g.steps[i].text,
                                style: TextStyle(fontSize: 15, height: 1.4, fontWeight: g.steps[i].status == 'aktiv' ? FontWeight.w600 : FontWeight.w400, color: g.steps[i].status == 'erledigt' ? c.muted : scheme.onSurface)),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
          ],
          if (watch != null || g.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 10),
              child: Row(children: [
                Expanded(child: Text(watch != null ? 'Belvin ${watch.label}' : g.note, style: const TextStyle(fontSize: 14, height: 1.4))),
                if (watch != null) TextButton(onPressed: app.browser.stopWatch, child: Text(tr('Stopp'))),
              ]),
            ),
          if (_open && (g.active || app.browser.created))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                if (g.active)
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: yours ? AppColors.call : c.mint, foregroundColor: yours ? AppColors.onCall : const Color(0xFF16261F), minimumSize: const Size(112, 46), shape: const StadiumBorder()),
                    onPressed: busy ? null : () => app.send('Weiter mit dem nächsten Schritt.'),
                    child: Text(yours ? tr('Erledigt, weiter') : tr('Weiter')),
                  ),
                if (app.browser.created) OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(92, 46), shape: const StadiumBorder()), onPressed: showPage, child: Text(tr('Seite ansehen'))),
              ]),
            ),
        ]),
      );
    }

    return Material(
      color: scheme.surface,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Row(children: [
              busy
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.amber))
                  : Icon(g.active ? Icons.explore_outlined : Icons.task_alt, size: 20, color: g.active ? c.amber : c.mint),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Begleitung${busy && app.browser.activity.isNotEmpty ? ' · ${app.browser.activity}' : ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: c.muted)),
                  Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ]),
              ),
              if (total > 0) MonoText(piloted ? '$total Schritte' : '${g.done}/$total', color: c.muted),
              Icon(_open ? Icons.expand_less : Icons.expand_more, color: c.muted),
            ]),
          ),
          if (total > 0 && !piloted)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(minHeight: 3, value: g.done / total, color: c.mint, backgroundColor: c.raised),
              ),
            ),
          if (_open) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < total; i++) stepRow(i)]),
              ),
            ),
            if (watch != null || g.note.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6, right: 8),
                padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                decoration: BoxDecoration(color: c.blueSoft, borderRadius: BorderRadius.circular(Ui.r)),
                child: Row(children: [
                  Icon(watch != null ? Icons.visibility_outlined : Icons.notifications_active_outlined, size: 18, color: c.blue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(watch != null ? 'Belvin ${watch.label}' : g.note,
                        style: t.bodySmall?.copyWith(color: scheme.onSurface)),
                  ),
                  if (watch != null)
                    TextButton(onPressed: app.browser.stopWatch, child: const Text('Stopp')),
                ]),
              ),
            const SizedBox(height: 4),
            Wrap(spacing: 4, children: [
              if (g.active)
                TextButton.icon(
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text('Weiter'),
                  onPressed: busy ? null : () => app.send('Weiter mit dem nächsten Schritt.'),
                ),
              TextButton.icon(
                icon: const Icon(Icons.travel_explore, size: 18),
                label: const Text('Seite'),
                onPressed: app.browser.created
                    ? () {
                        if (!app.browser.expanded) app.browser.toggleExpanded();
                        app.browser.show();
                      }
                    : null,
              ),
              TextButton.icon(
                icon: Icon(app.settings.browserShowActions ? Icons.visibility_outlined : Icons.notifications_none, size: 18),
                label: Text(app.settings.browserShowActions ? 'Zusehen' : 'Nur Schritte'),
                onPressed: () async {
                  final m = ScaffoldMessenger.of(context);
                  app.settings.browserShowActions = !app.settings.browserShowActions;
                  await app.saveSettingsNow();
                  setState(() {});
                  m.showSnackBar(SnackBar(
                      content: Text(app.settings.browserShowActions
                          ? 'Zusehen: Du siehst Mauszeiger, Klicks und Tippen im Browser.'
                          : 'Nur Schritte: Belvin arbeitet schneller im Hintergrund und meldet sich, wenn du etwas tun musst.')));
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: const Text('Als Vorlage'),
                onPressed: () async {
                  final m = ScaffoldMessenger.of(context);
                  final r = await app.saveGuideTemplate(conv);
                  m.showSnackBar(SnackBar(content: Text(r)));
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.close, size: 18),
                label: Text(g.active ? 'Beenden' : 'Schließen'),
                onPressed: () => app.endGuide(conv),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Unter einem erledigten Schritt: woran man es sieht – oder dass es niemand bestätigt hat.
String guideProof(GuideStep s) {
  if (s.unsure) return tr('nicht bestätigt');
  final own = s.proof == tr('von dir bestätigt') || s.proof == tr('alle Pflichtfelder ausgefüllt');
  return own ? s.proof : '${tr('Beleg')}: „${s.proof}“';
}
