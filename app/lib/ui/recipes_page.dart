// Gelernte Wege: was Belvin sich auf Websites selbst beigebracht hat – mit Nutzung, Erfolg und Archiv (Kurator).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/recipes.dart';
import 'junels_figure.dart';
import 'quick_nav.dart';
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openRecipes(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecipesPage()));

class RecipesPage extends StatefulWidget {
  const RecipesPage({super.key});
  @override
  State<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends State<RecipesPage> {
  bool _archive = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app.recipes,
      builder: (context, _) {
        final list = [for (final r in app.recipes.recipes) if (r.archived == _archive) r];
        final archived = app.recipes.recipes.where((r) => r.archived).length;
        return Scaffold(
          appBar: JAppBar(title: Text(_archive ? tr('Archiv') : tr('Gelernte Wege')), actions: [
            if (app.recipes.failing.isNotEmpty)
              TextButton.icon(
                icon: Icon(Icons.bug_report_outlined, size: 18, color: c.amber),
                label: Text('${tr('Fehlerberichte')} (${app.recipes.failing.length})'),
                onPressed: () => showFailureReport(context, app.recipes.failing),
              ),
            if (archived > 0 || _archive)
              TextButton(onPressed: () => setState(() => _archive = !_archive), child: Text(_archive ? tr('Aktive') : '${tr('Archiv')} ($archived)')),
          ]),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
            Text(
                tr('Hat Belvin etwas auf einer Website geschafft, merkt er sich den Weg – nur die Klicks, keine persönlichen Angaben. '
                    'Beim nächsten ähnlichen Auftrag geht er ihn zuerst so. Wege, die 90 Tage nicht genutzt wurden oder öfter scheitern, räumt er ins Archiv.'),
                style: t.bodySmall?.copyWith(color: c.muted)),
            const SizedBox(height: 12),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(children: [
                  const JunelsFigure(mood: JunelsMood.idle, size: 64, look: JunelsLook(wear: JunelsWear.inventor)),
                  const SizedBox(height: 12),
                  Text(_archive ? tr('Archiv ist leer') : tr('Noch nichts gelernt – lass Belvin etwas auf einer Website erledigen (/begleiten).'),
                      textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: c.muted)),
                ]),
              ),
            for (final r in list) _tile(context, app.recipes, r, c),
          ]),
        );
      },
    );
  }

  Widget _tile(BuildContext context, RecipeStore store, Recipe r, AppColors c) {
    String d(DateTime x) => '${x.day}.${x.month}.${x.year}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        shape: const Border(),
        leading: Icon(Icons.route_outlined, color: r.archived ? c.faint : c.mint),
        title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${r.archived && r.archivedWhy.isNotEmpty ? '${tr(r.archivedWhy)} · ' : ''}${r.steps.length} ${tr('Schritte')} · ${r.uses}× ${tr('genutzt')} · ${r.wins} ${tr('geklappt')}${r.fails > 0 ? ' · ${r.fails} ${tr('gescheitert')}' : ''}'
          ' · ${tr('zuletzt')} ${d(r.lastUsed ?? r.created)}',
          style: TextStyle(fontSize: 12.5, color: r.fails > r.wins ? c.amber : c.muted),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(alignment: Alignment.centerLeft, child: Text('${tr('Auftrag')}: ${r.goal}', style: TextStyle(color: c.muted, fontSize: 13))),
          ),
          for (final (i, s) in r.steps.indexed)
            ListTile(
              dense: true,
              leading: CircleAvatar(radius: 11, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
              title: Text(switch (s.action) {
                'autofill' => tr('Meine Daten eintragen'),
                'locate' => tr('Ort aus Meine Daten'),
                'select' => '${tr('Wähle')} „${s.text}“ ${tr('bei')} „${s.label}“',
                _ => '${tr('Klicke')} „${s.label}“',
              }),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(spacing: 4, children: [
              if (r.failLog.isNotEmpty)
                TextButton.icon(
                  icon: Icon(Icons.bug_report_outlined, size: 18, color: c.amber),
                  label: Text('${tr('Fehlerbericht')} (${r.failLog.length})'),
                  onPressed: () => showFailureReport(context, [r]),
                ),
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(tr('Umbenennen')),
                onPressed: () async {
                  final ctrl = TextEditingController(text: r.name);
                  final n = await showDialog<String>(
                    context: context,
                    builder: (x) => AlertDialog(
                      title: Text(tr('Umbenennen')),
                      content: TextField(controller: ctrl, autofocus: true),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(x), child: Text(tr('Abbrechen'))),
                        FilledButton(onPressed: () => Navigator.pop(x, ctrl.text.trim()), child: const Text('OK')),
                      ],
                    ),
                  );
                  if (n != null && n.isNotEmpty) {
                    r.name = n;
                    await store.save();
                  }
                },
              ),
              TextButton.icon(
                icon: Icon(r.archived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 18),
                label: Text(r.archived ? tr('Wiederherstellen') : tr('Archivieren')),
                onPressed: () async {
                  r.archived = !r.archived;
                  if (!r.archived) {
                    r
                      ..fails = 0
                      ..lastUsed = DateTime.now();
                  }
                  await store.save();
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(tr('Löschen')),
                onPressed: () async {
                  if (await askDelete(context, r.name)) store.remove(r);
                },
              ),
            ]),
          ),
        ],
      ),
    );
  }
}


/// Fehlerbericht zeigen: kopieren oder gleich einem stärkeren Modell zum Lösen geben.
Future<void> showFailureReport(BuildContext context, List<Recipe> list) {
  final app = AppScope.read(context);
  final report = list.map(failureReport).join('\n\n---\n\n');
  final strong = app.settings.strongModelId != null;
  final cloud = app.cloudProvider != null;
  final onprem = app.onPremProvider != null;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) {
      final col = AppColors.of(c);
      Future<void> go(String how) async {
        Navigator.pop(c);
        Navigator.of(context).popUntil((r) => r.isFirst);
        await app.analyzeFailures(list, how);
      }

      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.82,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(list.length == 1 ? tr('Fehlerbericht') : '${tr('Fehlerberichte')} (${list.length})', style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(tr('Was Belvin versucht hat und wo es gescheitert ist – ohne Passwörter und persönliche Angaben.'),
                  style: TextStyle(color: col.muted, fontSize: 13)),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: col.raised, borderRadius: BorderRadius.circular(12), border: Border.all(color: col.border)),
                  child: SingleChildScrollView(child: SelectableText(report, style: TextStyle(fontFamily: Ui.mono, fontSize: 12.5, height: 1.4))),
                ),
              ),
              const SizedBox(height: 10),
              Text(tr('Mit einem stärkeren Modell Ursache finden und lösen'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (cloud) FilledButton.icon(onPressed: () => go('cloud'), icon: const Icon(Icons.cloud_outlined, size: 18), label: Text(tr('Cloud-Modell'))),
                if (onprem) FilledButton.icon(onPressed: () => go('onprem'), icon: const Icon(Icons.dns_outlined, size: 18), label: Text(tr('Belvin-Rechner / eigener Server'))),
                if (strong) FilledButton.tonalIcon(onPressed: () => go('strong'), icon: const Icon(Icons.memory, size: 18), label: Text(tr('Starkes Modell am Gerät'))),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: failureAnalysisPrompt(list)));
                    if (c.mounted) {
                      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(tr('Bericht mit Auftrag kopiert – z. B. in Claude einfügen.'))));
                    }
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(tr('Kopieren')),
                ),
              ]),
              if (!cloud && !onprem && !strong)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('Tipp: Verbinde unter Einstellungen › Modelle einen Belvin-Rechner oder ein Cloud-Modell – oder kopiere den Bericht.'),
                      style: TextStyle(color: col.muted, fontSize: 12.5)),
                ),
            ]),
          ),
        ),
      );
    },
  );
}
