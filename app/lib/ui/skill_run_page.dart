// Skill mit Eingaben starten: Was sich jedes Mal ändert (Webseite, Text, Zielgruppe …), fragt der Skill erst jetzt ab.
// „Los“ startet einen neuen Chat; dort stehen nur Skill-Name und Eingaben, Junels bekommt Skill und Angaben.
// Auch: Schnell-Anlegen eines Skills aus einer eingefügten Anweisung (Prompt).

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/mini_apps.dart' show MiniField, parseGadgetInputs, promptInputs, promptTitle, gadgetShown;
import '../state/skills.dart';
import 'nav.dart' show ShellNav, AppSection;
import 'skills_page.dart' show SkillEditor;
import 'theme.dart';

/// Eingabefelder eines Skills („Webseite:link, Zielgruppe“)
List<MiniField> skillInputs(Skill s) => s.inputs.trim().isEmpty ? const [] : parseGadgetInputs(s.inputs, s.instructions);

/// Skill starten: mit Eingaben → Formular, sonst direkt im Chat (Eingabe vorbelegt mit /befehl)
Future<void> startSkill(BuildContext context, Skill s) async {
  if (s.inputs.trim().isNotEmpty) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillRunPage(skillId: s.id)));
    return;
  }
  final app = AppScope.read(context);
  context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  Navigator.of(context).popUntil((r) => r.isFirst);
  app.newConversation();
  app.pendingInput.value = '/${s.command} ';
}

class SkillRunPage extends StatefulWidget {
  const SkillRunPage({super.key, required this.skillId});
  final String skillId;

  @override
  State<SkillRunPage> createState() => _SkillRunPageState();
}

class _SkillRunPageState extends State<SkillRunPage> {
  final _ctl = <String, TextEditingController>{};
  bool _showPrompt = false;

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(String name) => _ctl.putIfAbsent(name, TextEditingController.new);

  void _run(Skill s, List<MiniField> fields) {
    final values = {for (final f in fields) f.name: _c(f.name).text.trim()};
    if (fields.isNotEmpty && values.values.every((v) => v.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Bitte ausfüllen')}: ${fields.map((f) => f.name).join(', ')}')));
      return;
    }
    final app = AppScope.read(context);
    final given = [for (final f in fields) if (values[f.name]!.isNotEmpty) '${f.name}: ${values[f.name]}'];
    final text = '/${s.command}\n${given.join('\n')}';
    final shown = gadgetShown(s.name, fields, values);
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.newConversation();
    final first = values.values.firstWhere((v) => v.isNotEmpty, orElse: () => '');
    app.current?.title = '🧩 ${s.name}${first.isEmpty ? '' : ' · ${first.length > 40 ? '${first.substring(0, 40)}…' : first}'}';
    unawaited(app.send(text, shown: shown));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app.skills,
      builder: (context, _) {
        final s = app.skills.byId(widget.skillId);
        if (s == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(tr('Nicht gefunden.'))));
        final fields = skillInputs(s);
        return Scaffold(
          appBar: AppBar(
            title: Text(s.name),
            actions: [
              IconButton(
                tooltip: tr('Bearbeiten'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillEditor(skill: s))),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (s.when.isNotEmpty) Text(s.when, style: t.bodyMedium?.copyWith(color: c.muted)),
                    const SizedBox(height: 4),
                    Text('${tr('Gib an, womit Junels diesmal arbeiten soll – dann „Los“.')}  /${s.command}',
                        style: t.bodySmall?.copyWith(color: c.faint)),
                    const SizedBox(height: 14),
                    for (final f in fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: _c(f.name),
                          keyboardType: f.type == 'link' ? TextInputType.url : (f.type == 'langtext' ? TextInputType.multiline : TextInputType.text),
                          minLines: f.type == 'langtext' ? 4 : 1,
                          maxLines: f.type == 'langtext' ? 12 : 1,
                          decoration: InputDecoration(
                            labelText: f.name,
                            hintText: f.type == 'link' ? 'https://…' : null,
                            prefixIcon: Icon(f.type == 'link' ? Icons.link : (f.type == 'langtext' ? Icons.notes : Icons.short_text)),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: Text(tr('Los')),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: app.running ? null : () => _run(s, fields),
                    ),
                    const SizedBox(height: 18),
                    InkWell(
                      onTap: () => setState(() => _showPrompt = !_showPrompt),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Icon(_showPrompt ? Icons.expand_less : Icons.expand_more, size: 20, color: c.muted),
                          const SizedBox(width: 4),
                          Text(tr('Anweisung ansehen'), style: t.labelLarge?.copyWith(color: c.muted)),
                        ]),
                      ),
                    ),
                    if (_showPrompt) Panel(padding: const EdgeInsets.all(12), child: SelectableText(s.instructions, style: t.bodySmall)),
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Skill schnell anlegen: Anweisung einfügen – Name und Eingaben werden vorgeschlagen. „Mehr Optionen“ öffnet den
/// vollen Editor (Zeitplan, Beobachten, Werkzeuge, Modell, Internet …).
Future<void> createSkillQuick(BuildContext context, {String initial = ''}) async {
  final r = await showDialog<(String, String, String, bool)>(context: context, builder: (_) => _QuickSkillDialog(initial: initial));
  if (r == null || !context.mounted) return;
  final app = AppScope.read(context);
  final (prompt, title, inputs, more) = r;
  final s = app.skillFromPrompt(prompt, title: title, inputs: inputs.isEmpty ? const <MiniField>[] : parseGadgetInputs(inputs, prompt));
  if (!context.mounted) return;
  if (more) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillEditor(skill: s)));
  } else {
    await startSkill(context, s);
  }
}

class _QuickSkillDialog extends StatefulWidget {
  const _QuickSkillDialog({this.initial = ''});
  final String initial;

  @override
  State<_QuickSkillDialog> createState() => _QuickSkillDialogState();
}

class _QuickSkillDialogState extends State<_QuickSkillDialog> {
  late final _text = TextEditingController(text: widget.initial);
  final _title = TextEditingController();
  final _inputs = TextEditingController();
  bool _titleTouched = false, _inputsTouched = false;

  @override
  void initState() {
    super.initState();
    _derive();
  }

  void _derive() {
    final p = _text.text.trim();
    if (!_titleTouched) _title.text = p.isEmpty ? '' : promptTitle(p);
    if (!_inputsTouched) _inputs.text = p.isEmpty ? '' : promptInputs(p).map((f) => f.type == 'text' ? f.name : '${f.name}:${f.type}').join(', ');
  }

  @override
  void dispose() {
    _text.dispose();
    _title.dispose();
    _inputs.dispose();
    super.dispose();
  }

  void _done(bool more) {
    final p = _text.text.trim();
    if (p.isEmpty) return;
    Navigator.pop(context, (p, _title.text.trim(), _inputs.text.trim(), more));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.auto_awesome),
      title: Text(tr('Neuer Skill')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Eine Anweisung, die du immer wieder brauchst. Was sich ändert (Webseite, Text …), fragt der Skill erst beim Start.'),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: widget.initial.isEmpty,
              minLines: 5,
              maxLines: 14,
              onChanged: (_) => setState(_derive),
              decoration: InputDecoration(
                labelText: tr('Anweisung'),
                hintText: tr('z. B. Du bist UX-Experte. Analysiere die Webseite {{Webseite}} und gib priorisierte Empfehlungen.'),
                hintMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(controller: _title, onChanged: (_) => _titleTouched = true, decoration: InputDecoration(labelText: tr('Name'))),
            const SizedBox(height: 8),
            TextField(
              controller: _inputs,
              onChanged: (_) => _inputsTouched = true,
              decoration: InputDecoration(
                labelText: tr('Eingaben beim Start'),
                helperText: tr('Komma-getrennt, z. B. Webseite:link, Zielgruppe, Text:langtext – leer = keine'),
                helperMaxLines: 2,
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen'))),
        TextButton(onPressed: () => _done(true), child: Text(tr('Mehr Optionen'))),
        FilledButton(onPressed: () => _done(false), child: Text(tr('Speichern & starten'))),
      ],
    );
  }
}
