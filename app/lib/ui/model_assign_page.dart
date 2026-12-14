// Modelle zuweisen: an einem Ort festlegen, welches Modell welche Arbeit macht –
// Skills (z. B. Zukunftsforschung mit dem stärksten Modell), Teilaufgaben (Sub-Agenten) und die Automatik.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/skills.dart';
import 'quick_nav.dart';
import 'skills_page.dart' show skillIcon;

Future<void> openModelAssign(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ModelAssignPage()));

class ModelAssignPage extends StatefulWidget {
  const ModelAssignPage({super.key});
  @override
  State<ModelAssignPage> createState() => _ModelAssignPageState();
}

class _ModelAssignPageState extends State<ModelAssignPage> {
  String _q = '';
  bool _onlyAssigned = false;

  Widget _picker(AppController app, String value, ValueChanged<String> onChanged, {bool remoteOnly = false}) {
    final choices = app.modelChoices(current: value, remoteOnly: remoteOnly);
    return DropdownButton<String>(
      value: value,
      isExpanded: true,
      isDense: true,
      underline: const SizedBox.shrink(),
      items: [
        for (final (v, label) in choices)
          DropdownMenuItem(value: v, child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5))),
      ],
      onChanged: (v) => onChanged(v ?? ''),
    );
  }

  Widget _row(BuildContext context, {required IconData icon, required String title, String? subtitle, required Widget picker}) {
    final wide = MediaQuery.sizeOf(context).width > 640;
    final label = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      if (subtitle != null) Text(subtitle, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: wide
          ? Row(children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Expanded(flex: 5, child: label),
              const SizedBox(width: 12),
              Expanded(flex: 4, child: picker),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 20)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [label, picker])),
            ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final q = _q.trim().toLowerCase();
    final skills = [
      for (final s in app.skills.all)
        if (s.enabled && !s.runsFlow && (!_onlyAssigned || s.model.isNotEmpty) && (q.isEmpty || '${s.name} ${s.command} ${s.when}'.toLowerCase().contains(q))) s
    ]..sort((a, b) => (a.model.isEmpty ? 1 : 0).compareTo(b.model.isEmpty ? 1 : 0));
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Modelle zuweisen'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            Text(
              tr('Leg fest, welches Modell welche Arbeit macht. „Wie eingestellt“ folgt dem KI-Modus des Chats. '
                  'Ein bestimmtes Modell auf dem Gerät wird bei Bedarf geladen und danach wieder gegen das gewohnte getauscht.'),
              style: t.bodySmall,
            ),
            const SizedBox(height: 14),
            Text(tr('Agenten'), style: t.titleMedium),
            _row(context,
                icon: Icons.call_split,
                title: tr('Teilaufgaben (Sub-Agenten)'),
                subtitle: tr('Mit Cloud, eigenem Server oder Junels-Rechner laufen sie gleichzeitig, auf dem Gerät nacheinander.'),
                picker: _picker(app, app.settings.subtaskModel, (v) => app.setRoleModels(subtasks: v), remoteOnly: true)),
            _row(context,
                icon: Icons.record_voice_over_outlined,
                title: tr('Gespräch (Voice)'),
                subtitle: tr('Antworten im Gesprächsmodus – für schnelle erste Sätze z. B. lokal oder dein Junels-Rechner. '
                    'Bei „Wie eingestellt“ und „Lokal“ beantwortet ein eigenes Gesprächsmodell einfache Fragen zuerst.'),
                picker: _picker(app, app.settings.voiceRouting, (v) => app.setRoleModels(voice: v))),
            _row(context,
                icon: Icons.schedule,
                title: tr('Automatik'),
                subtitle: tr('Geplante Aufgaben und Abläufe ohne eigene Modellwahl. Abläufe: je Baustein im Ablauf wählbar.'),
                picker: _picker(app, app.settings.automationModel, (v) => app.setRoleModels(automation: v))),
            const Divider(height: 28),
            Row(children: [
              Expanded(child: Text('${tr('Skills')} (${skills.length})', style: t.titleMedium)),
              FilterChip(
                label: Text(tr('Nur zugewiesene')),
                selected: _onlyAssigned,
                onSelected: (v) => setState(() => _onlyAssigned = v),
              ),
            ]),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: tr('Skill suchen')),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 6),
            for (final Skill s in skills)
              _row(context,
                  icon: skillIcon(s.icon),
                  title: s.name,
                  subtitle: '/${s.command}',
                  picker: _picker(app, s.model, (v) {
                    app.setSkillModel(s, v);
                    setState(() {});
                  })),
          ]),
        ),
      ),
    );
  }
}
