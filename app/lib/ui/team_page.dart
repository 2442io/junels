// Team-Übersicht: Was gerade läuft, was auf deine Freigabe wartet (mit dem Urteil der Kontrolle) und was fertig ist.
// Du sprichst nur mit Junels – die Fachrollen und die Kontrolle arbeiten im Hintergrund. Nichts geht raus ohne dein OK.

import 'package:agent_engine/agent_engine.dart' show CrewRole, crewById, crewRoles;
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/guide.dart';
import 'nav.dart';
import 'quick_nav.dart';
import 'theme.dart';

Future<void> openTeam(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamPage()));

IconData crewIcon(String? id) => switch (id) {
      'buero' => Icons.mail_outline,
      'finanzen' => Icons.euro,
      'uebersetzung' => Icons.translate,
      'recherche' => Icons.travel_explore,
      'text' => Icons.edit_note,
      'kontrolle' => Icons.verified_outlined,
      _ => Icons.person_outline,
    };

/// Kleines Abzeichen: Fachrolle und Urteil der Kontrolle („Büro · geprüft“).
class CrewBadge extends StatelessWidget {
  const CrewBadge({super.key, required this.entry, this.onTap});
  final ChatEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final role = crewById(entry.crew);
    final r = entry.review;
    if (role == null && r == null) return const SizedBox.shrink();
    final c = AppColors.of(context);
    final ok = r?['ok'] == true;
    final fixed = r?['fixed'] == true;
    final notes = (r?['notes'] as List?)?.length ?? 0;
    final verdict = r == null
        ? null
        : ok
            ? tr('geprüft')
            : fixed
                ? '${tr('geprüft')} · $notes ${notes == 1 ? tr('Punkt verbessert') : tr('Punkte verbessert')}'
                : '$notes ${notes == 1 ? tr('Hinweis der Kontrolle') : tr('Hinweise der Kontrolle')}';
    final color = r == null || ok || fixed ? c.mint : c.amber;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (role != null) ...[
            Icon(crewIcon(role.id), size: 13, color: c.muted),
            const SizedBox(width: 4),
            Text(tr(role.name), style: TextStyle(fontSize: 11.5, color: c.muted, fontWeight: FontWeight.w600)),
          ],
          if (role != null && verdict != null) Text('  ·  ', style: TextStyle(fontSize: 11.5, color: c.faint)),
          if (verdict != null) ...[
            Icon(ok || fixed ? Icons.verified_outlined : Icons.report_outlined, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(child: Text(verdict, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600))),
          ],
        ]),
      ),
    );
  }
}

/// Hinweise der Kontrolle (aufgeklappt).
class ReviewNotes extends StatelessWidget {
  const ReviewNotes({super.key, required this.review});
  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final notes = [for (final n in (review['notes'] as List? ?? const [])) '$n'];
    if (notes.isEmpty) return const SizedBox.shrink();
    final c = AppColors.of(context);
    final fixed = review['fixed'] == true;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: (fixed ? c.mint : c.amber).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: (fixed ? c.mint : c.amber).withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(fixed ? tr('Die Kontrolle hat das zurückgeschickt – Junels hat nachgebessert:') : tr('Die Kontrolle sagt – bitte vor dem Freigeben ansehen:'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fixed ? c.mint : c.amber)),
        const SizedBox(height: 4),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('• $n', style: TextStyle(fontSize: 12.5, color: c.muted)),
          ),
      ]),
    );
  }
}

class TeamPage extends StatelessWidget {
  const TeamPage({super.key});

  void _open(BuildContext context, Conversation conv) {
    final app = AppScope.read(context);
    final nav = context.getInheritedWidgetOfExactType<ShellNav>();
    if (nav != null && nav.embedded) {
      nav.go(AppSection.chat);
    } else {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    app.selectConversation(conv);
  }

  static String actionLabel(Map<String, String> a) => switch (a['type']) {
        'app' => a['body'] ?? tr('App-Aktion'),
        'email' => '${tr('E-Mail an')} ${a['name']?.isNotEmpty == true ? a['name'] : a['to'] ?? ''}',
        'whatsapp' => '${tr('WhatsApp an')} ${a['name']?.isNotEmpty == true ? a['name'] : a['to'] ?? ''}',
        _ => a['body'] ?? a['subject'] ?? a['type'] ?? tr('Aktion'),
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final convById = {for (final cv in app.conversations) cv.id: cv};
    final runningIds = {if (app.running && app.runningConvId != null) app.runningConvId!, ...app.sideConvIds};
    final guides = app.activeGuides;
    final approvals = app.pendingApprovals;
    final since = DateTime.now().subtract(const Duration(days: 7));
    final done = <(Conversation, ChatEntry)>[
      for (final cv in app.conversations)
        if (!cv.private)
          for (final e in cv.entries)
            if (e.role == 'assistant' && (e.crew != null || e.review != null) && e.time.isAfter(since) && !e.actions.any((a) => a['status'] == 'pending'))
              (cv, e),
    ]..sort((a, b) => b.$2.time.compareTo(a.$2.time));

    Widget card({required IconData icon, required String title, String? sub, Widget? extra, List<Widget> actions = const [], Color? tone}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: tone ?? c.mint),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: t.titleSmall),
                    if (sub != null && sub.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(sub, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
                      ),
                  ]),
                ),
              ]),
              if (extra != null) extra,
              if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(alignment: WrapAlignment.end, spacing: 4, children: actions)),
            ]),
          ),
        );
    Widget label(String s, {String? trailing}) => SectionLabel(s,
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        trailing: trailing == null ? null : Text(trailing, style: t.labelSmall?.copyWith(color: c.violet)));

    final body = <Widget>[
      Text(tr('Du sprichst nur mit Junels. Die Fachrollen arbeiten im Hintergrund, die Kontrolle prüft jedes Arbeitsergebnis – und nichts geht raus ohne dein OK.'),
          style: t.bodyMedium?.copyWith(color: c.muted)),
      label(tr('Wartet auf deine Freigabe'), trailing: approvals.isEmpty ? null : '${approvals.length}'),
      if (approvals.isEmpty) Text(tr('Nichts offen.'), style: t.bodySmall?.copyWith(color: c.faint)),
      for (final (conv, entry, i) in approvals)
        card(
          icon: crewIcon(entry.crew ?? 'buero'),
          tone: entry.review != null && entry.review!['ok'] != true ? c.amber : c.mint,
          title: actionLabel(entry.actions[i]),
          sub: [
            '${tr('Im Chat')} „${conv.title}“',
            if ((entry.actions[i]['subject'] ?? '').isNotEmpty) entry.actions[i]['subject']!,
          ].join(' · '),
          extra: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if ((entry.actions[i]['body'] ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(entry.actions[i]['body']!, maxLines: 4, overflow: TextOverflow.ellipsis, style: t.bodySmall),
              ),
            Padding(padding: const EdgeInsets.only(top: 6), child: CrewBadge(entry: entry)),
            if (entry.review != null) ReviewNotes(review: entry.review!),
          ]),
          actions: [
            TextButton(onPressed: () => app.updateAction(entry, i, {'status': 'discarded'}), child: Text(tr('Verwerfen'))),
            TextButton(onPressed: () => _open(context, conv), child: Text(tr('Ansehen'))),
            FilledButton.icon(
              icon: const Icon(Icons.check, size: 18),
              label: Text(tr('Freigeben')),
              onPressed: () async {
                final msg = await app.runAction(entry, i, approval: 'In der Team-Übersicht freigegeben');
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(msg))));
              },
            ),
          ],
        ),
      label(tr('Läuft gerade'), trailing: runningIds.length + guides.length == 0 ? null : '${runningIds.length + guides.length}'),
      if (runningIds.isEmpty && guides.isEmpty) Text(tr('Gerade arbeitet niemand.'), style: t.bodySmall?.copyWith(color: c.faint)),
      for (final id in runningIds)
        if (convById[id] case final conv?)
          Builder(builder: (context) {
            final last = conv.entries.lastOrNull;
            final role = crewById(last?.crew);
            return card(
              icon: crewIcon(role?.id),
              title: conv.title,
              sub: [
                if (role != null) tr(role.name) else 'Junels',
                if (id == app.runningConvId && (app.statusMessage ?? '').isNotEmpty) app.statusMessage!,
                if (last != null && last.steps.isNotEmpty) '${tr('Schritt')} ${last.steps.length}',
              ].join(' · '),
              extra: const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 3)),
              actions: [TextButton(onPressed: () => _open(context, conv), child: Text(tr('Ansehen')))],
            );
          }),
      for (final conv in guides)
        Builder(builder: (context) {
          final g = Guide.of(conv)!;
          final cur = g.current;
          return card(
            icon: Icons.explore_outlined,
            title: '${tr('Begleitung')}: ${g.goal}',
            sub: cur >= 0 ? '${tr('Schritt')} ${cur + 1}/${g.steps.length}: ${g.steps[cur].text}' : g.note,
            actions: [TextButton(onPressed: () => _open(context, conv), child: Text(tr('Weitermachen')))],
          );
        }),
      label(tr('Fertig – letzte 7 Tage'), trailing: done.isEmpty ? null : '${done.length}'),
      if (done.isEmpty) Text(tr('Noch keine Ergebnisse vom Team.'), style: t.bodySmall?.copyWith(color: c.faint)),
      for (final (conv, e) in done.take(30))
        card(
          icon: crewIcon(e.crew ?? 'kontrolle'),
          tone: e.review != null && e.review!['ok'] != true && e.review!['fixed'] != true ? c.amber : c.mint,
          title: conv.title,
          sub: e.text.replaceAll(RegExp(r'[*_#>`]'), '').replaceAll(RegExp(r'\s+'), ' ').trim(),
          extra: Padding(padding: const EdgeInsets.only(top: 6), child: CrewBadge(entry: e)),
          actions: [TextButton(onPressed: () => _open(context, conv), child: Text(tr('Ansehen')))],
        ),
      label(tr('Das Team')),
      Panel(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Column(children: [
          SwitchListTile(
            secondary: Icon(crewIcon('kontrolle'), color: c.mint),
            title: Text(tr('Kontrolle')),
            subtitle: Text(tr('Prüft Fakten, Fristen, Beträge, Ton und Platzhalter, bevor du ein Ergebnis siehst – schickt Mängel einmal zurück')),
            value: app.settings.teamControl,
            onChanged: (v) => app.setTeam(control: v),
          ),
          SwitchListTile(
            secondary: Icon(Icons.groups_outlined, color: c.mint),
            title: Text(tr('Fachrollen')),
            subtitle: Text(tr('Junels wählt je Auftrag selbst die passende Rolle')),
            value: app.settings.teamRoles,
            onChanged: (v) => app.setTeam(roles: v),
          ),
          for (final CrewRole r in crewRoles)
            ListTile(
              dense: true,
              enabled: app.settings.teamRoles,
              leading: Icon(crewIcon(r.id), size: 20),
              title: Text(tr(r.name)),
              subtitle: Text(tr(r.what)),
            ),
        ]),
      ),
    ];

    return Scaffold(
      appBar: JAppBar(title: Text(tr('Team'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body))),
        ],
      ),
    );
  }
}
