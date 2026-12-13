// Mac (breit): rechte Spalte der Übersicht – Ziele, Wissensnetz, gelernte Wege, Rechner. Alles mit einem Klick erreichbar.

import 'package:agent_engine/agent_engine.dart' show ProviderKind;
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import 'compute_page.dart';
import 'goals_page.dart';
import 'graph_page.dart';
import 'mac_sidebar.dart';
import 'recipes_page.dart';
import 'theme.dart';
import 'welcome_view.dart' show openIdeas;

class DashboardSide extends StatelessWidget {
  const DashboardSide({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();

    Widget card(IconData icon, String title, {required List<Widget> children, VoidCallback? onTap, String? action}) => Card(
          margin: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 18, color: c.mint),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                  if (action != null) Text(action, style: TextStyle(color: c.mint, fontSize: 12.5)),
                ]),
                const SizedBox(height: 8),
                ...children,
              ]),
            ),
          ),
        );

    void open(String label, Future<void> Function(BuildContext) f) {
      MacSidebar.active.value = label;
      f(context);
    }

    final goals = app.goals.open.take(3).toList();
    final failing = app.recipes.failing.length;
    final learned = app.recipes.active.length;
    final rechner = app.providers.where((p) => p.kind == ProviderKind.junels).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card(Icons.flag_outlined, tr('Ziele'), action: goals.isEmpty ? tr('Ziel setzen') : tr('Alle'), onTap: () => open(tr('Ziele'), openGoals), children: [
        if (goals.isEmpty)
          Text(tr('Sag z. B. „Mein Ziel: bis März ein neues Auto“ – Junels macht einen Plan.'), style: t.bodySmall?.copyWith(color: c.muted))
        else
          for (final g in goals)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
                  Text('${g.done}/${g.steps.length}', style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: g.progress, minHeight: 5, backgroundColor: c.border, color: g.overdue(now).isEmpty ? c.mint : c.amber),
                ),
                if (g.next != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${tr('Nächster')}: ${g.next!.text}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                  ),
              ]),
            ),
      ]),
      card(Icons.hub_outlined, tr('Wissensnetz'), action: tr('Öffnen'), onTap: () => open(tr('Wissen & Wissensnetz'), openGraph), children: [
        Text(
            app.graph.nodes.isEmpty
                ? tr('Noch leer – lies deine GitHub-Repos ein.')
                : '${app.graph.products.length} ${tr('Projekte/Produkte')} · ${app.graph.nodes.length} ${tr('Punkte')}',
            style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
      card(Icons.route_outlined, tr('Gelernte Wege'), action: tr('Öffnen'), onTap: () => open(tr('Gelernte Wege'), openRecipes), children: [
        Text(learned == 0 ? tr('Noch nichts gelernt.') : '$learned ${tr('Wege gelernt')}', style: t.bodySmall?.copyWith(color: c.muted)),
        if (failing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('$failing ${tr('mit Fehlerbericht')}', style: TextStyle(fontSize: 12.5, color: c.amber, fontWeight: FontWeight.w600)),
          ),
      ]),
      if (rechner != null || app.settings.computeHost)
        card(Icons.dns_outlined, tr('Junels-Rechner'), onTap: () => open(tr('Junels-Rechner'), openComputePage), children: [
          Text(
              app.settings.computeHost
                  ? '${tr('Dieses Gerät rechnet für deine anderen Geräte')}${app.computeHost == null ? '' : ' · ${app.computeHost!.requests} ${tr('Anfragen')}'}'
                  : '${rechner!.name} · ${app.settings.routing == 'onprem' ? tr('rechnet für dich') : tr('bereit')}',
              style: t.bodySmall?.copyWith(color: c.muted)),
        ]),
      card(Icons.school_outlined, tr('Heute gelernt'), action: tr('Zeigen'), onTap: () {
        app.newConversation();
        app.send(tr('Was hast du heute gelernt?'));
      }, children: [
        Text(tr('Was Junels heute dazugelernt hat – über dich, im Wissensnetz, auf Websites.'), style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
      card(Icons.lightbulb_outline, tr('Ideen zum Ausprobieren'), action: tr('Öffnen'), onTap: () => open(tr('Ideen zum Ausprobieren'), (ctx) async => openIdeas(ctx)), children: [
        Text(tr('Was Junels alles kann – ein Tipp setzt die Idee ins Eingabefeld.'), style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
    ]);
  }
}
