// „Was Belvin darf“: eine Seite, je Fähigkeit nur Darf / Fragt / Nie.
// Gilt immer – auch wenn die Leitplanken (Guardrails) aus sind. Geld ausgeben fragt immer vorher.
// Die feinen Einstellungen (Budgets, Themen, Schwärzen, eigene Regeln) liegen unter „Erweitert“.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/guardrails.dart';
import 'guardrails_page.dart';
import 'theme.dart';

void openPermissions(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PermissionsPage()));

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key});

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage> {
  static const _icons = {
    'pay': Icons.payments_outlined,
    'send': Icons.send_outlined,
    'web': Icons.ads_click,
    'files': Icons.drive_file_rename_outline,
    'apps': Icons.apps,
    'calendar': Icons.event_outlined,
    'mcp': Icons.hub_outlined,
    'memory': Icons.psychology_outlined,
    'internet': Icons.public,
  };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.guard;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final level = g.level == 'off' ? 'perms' : g.level;

    Future<void> set(String id, String v) async {
      g.actions[id] = v;
      await app.saveGuard();
      if (mounted) setState(() {});
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('Was Belvin darf'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            tr('Je Fähigkeit eine Regel: Darf (einfach machen), Fragt (vorher bestätigen) oder Nie. '
                'Gilt im Chat, im Gespräch und in Abläufen. In Abläufen ohne dich wird „Fragt“ zu „Nie“.'),
            style: t.bodyMedium?.copyWith(color: c.muted),
          ),
          const SizedBox(height: 14),
          for (final a in GuardAction.all) ...[
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(_icons[a.id] ?? Icons.tune, size: 20, color: a.id == 'pay' ? c.amber : c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr(a.label), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(tr(a.detail), style: TextStyle(fontSize: 12, color: c.muted)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      // Geld ausgeben ohne Rückfrage gibt es nicht
                      if (a.id != 'pay') ButtonSegment(value: 'allow', label: Text(tr('Darf'))),
                      ButtonSegment(value: 'ask', label: Text(tr('Fragt'))),
                      ButtonSegment(value: 'block', label: Text(tr('Nie'))),
                    ],
                    selected: {Guard.ruleFor(g, level, a.id) == 'allow' && a.id == 'pay' ? 'ask' : Guard.ruleFor(g, level, a.id)},
                    onSelectionChanged: (v) => set(a.id, v.first),
                  ),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 6),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.shield_outlined),
            title: Text(tr('Erweitert: Leitplanken')),
            subtitle: Text(tr('Budgets je Auftrag, gesperrte Ziele, heikle Themen, sensible Daten schwärzen, eigene Regeln')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openGuardrails(context),
          ),
        ],
      ),
    );
  }
}
