// Extensions: alles, was Belvin zusätzlich kann, an EINEM Ort – Skills, Automatisierung (geplant, beobachtet,
// Abläufe), Gadgets (Mini-Apps) und Werkzeuge wie „Code scannen“. Eine Suche und Filter über alles;
// „Verwalten ›“ führt in die ausführliche Seite des Bereichs.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/mini_apps.dart';
import 'gallery_page.dart' show openGallery, createGadget;
import 'goals_page.dart' show openGoals;
import 'mini_app_page.dart' show openMiniApp;
import 'nav.dart';
import 'quick_nav.dart';
import 'recipes_page.dart' show openRecipes;
import 'scan.dart' show canScanCodes, scanCodeAndAsk;
import '../state/skills.dart' show Skill;
import 'skill_run_page.dart' show createSkillQuick;
import 'skills_page.dart' show SkillCard, SkillsPage, skillKind, showCreateSheet;
import 'theme.dart';
import 'welcome_view.dart' show openIdeas;

Future<void> openExtensions(BuildContext context, {String filter = 'all'}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExtensionsPage(filter: filter)));

/// Skills ausführlich (Reiter, Probleme, Basis-Skills, Import/Export)
Future<void> openSkillsManager(BuildContext context, {String filter = 'all'}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillsPage(filter: filter)));

class ExtensionsPage extends StatefulWidget {
  const ExtensionsPage({super.key, this.filter = 'all'});

  /// all | skill | auto | gadget | tool
  final String filter;

  @override
  State<ExtensionsPage> createState() => _ExtensionsPageState();
}

class _Tool {
  const _Tool(this.icon, this.title, this.sub, this.open);
  final IconData icon;
  final String title, sub;
  final void Function(BuildContext context) open;
}

class _ExtensionsPageState extends State<ExtensionsPage> {
  late String _filter = widget.filter;
  String _q = '';
  bool _showBasis = false;

  /// Unterfilter der Skills: all | inputs | schedule | watch | flow
  String _skillKind = 'all';

  bool _hit(String s) => _q.isEmpty || s.toLowerCase().contains(_q.toLowerCase());

  List<_Tool> _tools() => [
        if (canScanCodes)
          _Tool(Icons.qr_code_scanner, tr('Code scannen'), tr('Barcode oder QR-Code – Produkt nachschlagen, vor Zutaten warnen'),
              (c) => scanCodeAndAsk(c)),
        _Tool(Icons.flag_outlined, tr('Ziele'), tr('Ziele mit Coaching und Schritten'), openGoals),
        _Tool(Icons.route_outlined, tr('Gelernte Wege'), tr('Wie Belvin Aufgaben schon gelöst hat'), openRecipes),
        _Tool(AppSection.prompts.icon, tr('Vorlagen'), tr('Fertige Aufträge zum Antippen'), (c) => openSection(c, AppSection.prompts)),
        _Tool(Icons.lightbulb_outline, tr('Ideen zum Ausprobieren'), tr('Was Belvin alles kann – zum Ausprobieren'), openIdeas),
      ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([app.skills, app.miniApps]),
      builder: (context, _) {
        // Skills und Automatisierung sind eins: ein Skill kann Eingaben haben, geplant laufen, beobachten oder ein Ablauf sein
        bool kindOk(Skill s) => switch (_skillKind) {
              'inputs' => s.inputs.trim().isNotEmpty,
              'all' => true,
              final k => skillKind(app, s) == k,
            };
        final own = app.skills.own;
        final skills = [for (final s in own) if (kindOk(s) && _hit('${s.name} ${s.when} /${s.command}')) s];
        final basis = [for (final s in app.skills.basis) if (kindOk(s) && _hit('${s.name} ${s.when} /${s.command}')) s];
        final mine = [for (final a in app.miniApps.apps) if (_hit(a.title)) a];
        final builtin = [
          for (final e in builtinMiniApps.entries)
            if (app.miniApps.bySource('junels:${e.key}') == null && _hit('${tr(e.value.title)} ${tr(e.value.description)}')) e
        ];
        final tools = [for (final x in _tools()) if (_hit('${x.title} ${x.sub}')) x];

        final filters = [
          ('all', tr('Alle'), Icons.dashboard_outlined, skills.length + mine.length + builtin.length + tools.length),
          ('skill', 'Skills', Icons.auto_awesome, skills.length + basis.length),
          ('gadget', tr('Gadgets'), Icons.widgets_outlined, mine.length + builtin.length),
          ('tool', tr('Werkzeuge'), Icons.handyman_outlined, tools.length),
        ];
        bool show(String k) => _filter == 'all' || _filter == k;

        Widget section(String title, List<Widget> children, {VoidCallback? manage, String manageLabel = 'Verwalten'}) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(
                  title,
                  padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
                  trailing: manage == null
                      ? null
                      : TextButton(onPressed: manage, child: Text('${tr(manageLabel)} ›')),
                ),
                ...children,
              ],
            );
        Widget empty(String text) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text(text, style: t.bodySmall?.copyWith(color: c.muted)),
            );
        Widget tile(IconData icon, String title, String sub, VoidCallback onTap, {Widget? trailing, Color? tint}) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                onTap: onTap,
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(children: [
                  Icon(icon, color: tint ?? c.mint),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: t.titleSmall),
                      if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
                    ]),
                  ),
                  trailing ?? Icon(Icons.chevron_right, color: c.muted),
                ]),
              ),
            );

        final body = <Widget>[
          // Neu anlegen – sichtbar auf der Seite (am Handy steht der „Neu“-Knopf sonst nur im Schnellmenü)
          Wrap(spacing: 8, runSpacing: 8, children: [
            ActionChip(avatar: const Icon(Icons.auto_awesome, size: 18), label: Text(tr('Neuer Skill')), onPressed: () => createSkillQuick(context)),
            ActionChip(
                avatar: const Icon(Icons.schedule, size: 18),
                label: Text(tr('Geplant / beobachtet')),
                onPressed: () => showCreateSheet(context, preferred: 'schedule')),
            ActionChip(avatar: const Icon(Icons.widgets_outlined, size: 18), label: Text(tr('Neues Gadget')), onPressed: () => createGadget(context)),
          ]),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr('Extensions durchsuchen …'),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
            ),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final f in filters)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: Icon(f.$3, size: 16),
                    label: Text(f.$4 > 0 ? '${f.$2} ${f.$4}' : f.$2),
                    selected: _filter == f.$1,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f.$1),
                  ),
                ),
            ]),
          ),
        ];

        if (show('tool') && (tools.isNotEmpty || _filter == 'tool')) {
          body.add(section(tr('Werkzeuge'), [
            for (final x in tools) tile(x.icon, x.title, x.sub, () => x.open(context)),
            if (tools.isEmpty) empty(tr('Nichts gefunden.')),
          ]));
        }
        if (show('skill')) {
          final list = <Widget>[
            // Art des Skills: mit Eingaben, geplant, beobachtet, Ablauf
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final k in [
                  ('all', tr('Alle'), Icons.auto_awesome),
                  ('inputs', tr('Mit Eingaben'), Icons.play_circle_outline),
                  ('schedule', tr('Geplant'), Icons.schedule),
                  ('watch', tr('Beobachtet'), Icons.visibility_outlined),
                  ('flow', tr('Abläufe'), Icons.account_tree_outlined),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 8),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(k.$3, size: 15),
                      label: Text(k.$2),
                      selected: _skillKind == k.$1,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _skillKind = k.$1),
                    ),
                  ),
              ]),
            ),
            for (final s in skills) SkillCard(skill: s),
          ];
          if (skills.isEmpty && _q.isEmpty) {
            list.add(empty(_skillKind == 'all'
                ? tr('Noch keine eigenen Skills – „Neuer Skill“ oben: Anweisung einfügen, fertig. Zeitplan oder Beobachten gibst du ihm in den Optionen.')
                : tr('Keine eigenen Skills dieser Art.')));
          }
          // Basis-Skills: bei Suche oder im Filter „Skills“ sichtbar, sonst aufklappbar
          final openBasis = _showBasis || _q.isNotEmpty || _filter == 'skill' || _skillKind != 'all';
          if (basis.isNotEmpty) {
            list.add(InkWell(
              onTap: () => setState(() => _showBasis = !_showBasis),
              child: SectionLabel('${tr('Basis-Skills')} (${basis.length})',
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                  trailing: Icon(openBasis ? Icons.expand_less : Icons.expand_more, size: 20, color: c.muted)),
            ));
            if (openBasis) list.addAll([for (final s in basis) SkillCard(skill: s)]);
          }
          body.add(section('Skills', list, manage: () => openSkillsManager(context)));
        }
        if (show('gadget') && (mine.isNotEmpty || builtin.isNotEmpty || _q.isEmpty)) {
          body.add(section(tr('Gadgets'), [
            for (final a in mine)
              tile(Icons.widgets_outlined, a.title, '${a.entries.length} ${tr('Einträge')}', () => openMiniApp(context, a.id)),
            for (final e in builtin)
              tile(Icons.widgets_outlined, tr(e.value.title), tr(e.value.description), () => openGallery(context),
                  tint: c.muted, trailing: Text(tr('Übernehmen'), style: t.labelMedium?.copyWith(color: c.mint))),
            tile(Icons.groups_outlined, tr('Gadgets vom Team'), tr('Was dein Team geteilt hat (mit SSO)'), () => openGallery(context, tab: 'team')),
          ], manage: () => openGallery(context, tab: 'mine')));
        }

        return Scaffold(
          appBar: JAppBar(
            title: Text(tr('Extensions')),
            actions: [
              if (canScanCodes) IconButton(tooltip: tr('Code scannen'), icon: const Icon(Icons.qr_code_scanner), onPressed: () => scanCodeAndAsk(context)),
              IconButton(
                  tooltip: tr('Skills verwalten'),
                  icon: const Icon(Icons.tune),
                  onPressed: () => openSkillsManager(context)),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
          floatingActionButton: PageFab(icon: Icons.add, label: tr('Neu'), onPressed: () => _create(context)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _create(BuildContext context) async {
    final picked = await showSheet<String>(
      context: context,
      title: tr('Neu anlegen'),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: Text(tr('Skill')),
            subtitle: Text(tr('Anweisung, die du immer wieder brauchst – mit Eingaben, die beim Start abgefragt werden')),
            onTap: () => Navigator.pop(ctx, 'skill'),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(tr('Skill mit Zeitplan oder Beobachten')),
            subtitle: Text(tr('Läuft von selbst – geplant, wenn sich etwas ändert, oder als Ablauf')),
            onTap: () => Navigator.pop(ctx, 'auto'),
          ),
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: Text(tr('Gadget')),
            subtitle: Text(tr('Eigene Oberfläche wie ein Trainings-Tracker – Belvin baut es')),
            onTap: () => Navigator.pop(ctx, 'gadget'),
          ),
        ]),
      ),
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case 'skill':
        await createSkillQuick(context);
      case 'auto':
        await showCreateSheet(context, preferred: 'schedule');
      case 'gadget':
        await createGadget(context);
    }
  }
}
