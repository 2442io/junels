// Dialog zum Bearbeiten eines Agent-Profils.

import 'package:flutter/material.dart';
import '../l10n.dart';

import '../data/models.dart';
import '../state/app_scope.dart';
import 'ask_delete.dart';

/// [makeDefault]: nach dem Speichern als Standard-Profil setzen (Einstellungen); aus dem Chat heraus nicht.
Future<void> editProfile(BuildContext context, AgentProfile profile, {bool makeDefault = true}) async {
  final app = AppScope.read(context);
  final result = await showDialog<AgentProfile?>(
    context: context,
    builder: (_) => _ProfileDialog(profile: profile),
  );
  if (result == null) return;
  if (result.id == '__delete__') {
    await app.deleteProfile(profile);
    return;
  }
  await app.saveProfile(result);
  if (makeDefault) await app.selectProfile(result.id);
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});
  final AgentProfile profile;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _prompt = TextEditingController(text: widget.profile.systemPrompt);
  late double _temp = widget.profile.temperature;
  late int _steps = widget.profile.maxSteps;
  late int _minutes = widget.profile.maxMinutes;
  late int _tokensK = widget.profile.maxTokensK;
  late bool _verify = widget.profile.verify;
  late bool _tools = widget.profile.useTools;
  late String? _model = widget.profile.modelId;
  late bool? _internet = widget.profile.internet;
  late String? _guard = widget.profile.guard;
  late Set<String>? _toolSet = widget.profile.tools?.toSet();
  bool _improving = false;
  String? _beforeImprove; // Text vor „Mit KI verbessern“ – für Rückgängig
  String? _improveNote;

  Future<void> _improve() async {
    final app = AppScope.read(context);
    final draft = _prompt.text;
    setState(() {
      _improving = true;
      _improveNote = null;
    });
    String? better;
    try {
      better = await app.improvePrompt(draft, name: _name.text);
    } catch (e) {
      _improveNote = '$e';
    }
    if (!mounted) return;
    setState(() {
      _improving = false;
      if (better == null) {
        _improveNote ??= tr('Kein Modell erreichbar – lade ein Modell oder prüfe die Verbindung.');
      } else {
        _beforeImprove = draft;
        _prompt.text = better;
        _improveNote = tr('Verbessert – lies ihn durch und passe ihn an. Gespeichert wird erst mit „Speichern“.');
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(p.builtin ? 'Profil anpassen' : 'Profil bearbeiten'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 12),
              TextField(
                controller: _prompt,
                minLines: 5,
                maxLines: 12,
                decoration: const InputDecoration(labelText: 'System-Prompt', alignLabelWithHint: true),
              ),
              const SizedBox(height: 4),
              // Eingegebenen Prompt vom Modell schärfen lassen (Rolle, Schritte, Regeln, Form) – mit Rückgängig
              ListenableBuilder(
                listenable: Listenable.merge([_prompt, AppScope.read(context)]),
                builder: (context, _) => Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  TextButton.icon(
                    onPressed: _improving || _prompt.text.trim().isEmpty || AppScope.read(context).running ? null : _improve,
                    icon: _improving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_fix_high, size: 18),
                    label: Text(_improving ? tr('Belvin verbessert …') : tr('Mit KI verbessern')),
                  ),
                  if (_beforeImprove != null && !_improving)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _prompt.text = _beforeImprove!;
                        _beforeImprove = null;
                        _improveNote = null;
                      }),
                      icon: const Icon(Icons.undo, size: 18),
                      label: Text(tr('Rückgängig')),
                    ),
                ]),
              ),
              if (_improveNote != null)
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 4),
                  child: Text(_improveNote!, style: t.bodySmall),
                ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Agent mit lokalen Tools'),
                subtitle: const Text('Aus: reiner Chat ohne Denkschritte'),
                value: _tools,
                onChanged: (v) => setState(() => _tools = v),
              ),
              const SizedBox(height: 4),
              DropdownButtonFormField<String?>(
                initialValue: _model,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Modell'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Automatisch (empfohlen)')),
                  for (final m in AppScope.read(context).models)
                    DropdownMenuItem(value: m.id, child: Text(m.displayName, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _model = v),
              ),
              const SizedBox(height: 10),
              Text('Internet', style: t.bodyMedium),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Wie eingestellt')),
                  ButtonSegment(value: 1, label: Text('Erlaubt')),
                  ButtonSegment(value: 2, label: Text('Aus')),
                ],
                selected: {_internet == null ? 0 : (_internet! ? 1 : 2)},
                onSelectionChanged: (v) => setState(() => _internet = switch (v.first) { 1 => true, 2 => false, _ => null }),
              ),
              const SizedBox(height: 12),
              Text('Temperatur: ${_temp.toStringAsFixed(1)}', style: t.bodyMedium),
              Slider(
                value: _temp,
                min: 0,
                max: 1.2,
                divisions: 12,
                label: _temp.toStringAsFixed(1),
                onChanged: (v) => setState(() => _temp = v),
              ),
              if (_tools) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alle eingeschalteten Werkzeuge'),
                  subtitle: const Text('Aus: nur die ausgewählten – kleine Modelle arbeiten mit wenigen Werkzeugen zuverlässiger'),
                  value: _toolSet == null,
                  onChanged: (v) => setState(() => _toolSet = v ? null : {'web_search', 'read_file', 'calculator'}),
                ),
                if (_toolSet != null)
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final tool in AppScope.read(context).tools.where((x) => x.name != 'recall_memory'))
                      FilterChip(
                        label: Text(tool.title),
                        selected: _toolSet!.contains(tool.name),
                        onSelected: (v) => setState(() => v ? _toolSet!.add(tool.name) : _toolSet!.remove(tool.name)),
                      ),
                  ]),
                const SizedBox(height: 10),
                Text('Max. Agenten-Schritte: $_steps', style: t.bodyMedium),
                Slider(
                  value: _steps.toDouble().clamp(1, 30),
                  min: 1,
                  max: 30,
                  divisions: 29,
                  label: '$_steps',
                  onChanged: (v) => setState(() => _steps = v.round()),
                ),
                Text('Höchstens $_minutes Minuten je Auftrag', style: t.bodyMedium),
                Slider(
                  value: _minutes.toDouble(),
                  min: 2,
                  max: 30,
                  divisions: 14,
                  label: '$_minutes min',
                  onChanged: (v) => setState(() => _minutes = v.round()),
                ),
                Text('Höchstens ${_tokensK}k Tokens je Auftrag', style: t.bodyMedium),
                Slider(
                  value: _tokensK.toDouble(),
                  min: 20,
                  max: 400,
                  divisions: 19,
                  label: '${_tokensK}k',
                  onChanged: (v) => setState(() => _tokensK = v.round()),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: _guard ?? '',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Guardrails mit diesem Profil'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    helperMaxLines: 3,
                    helperText: tr('Gilt für Chats mit diesem Profil. Legt auch der Ordner des Chats eine Stufe fest, gilt die strengere.'),
                  ),
                  items: [
                    DropdownMenuItem(value: '', child: Text(tr('wie allgemein eingestellt'))),
                    DropdownMenuItem(value: 'off', child: Text(tr('Aus'))),
                    DropdownMenuItem(value: 'standard', child: Text(tr('Standard'))),
                    DropdownMenuItem(value: 'strict', child: Text(tr('Streng'))),
                  ],
                  onChanged: (v) => setState(() => _guard = (v == null || v.isEmpty) ? null : v),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _verify,
                  title: const Text('Planen und prüfen'),
                  subtitle: const Text('Mehrteilige Aufträge erst planen, am Ende prüfen und einmal nachbessern'),
                  onChanged: (v) => setState(() => _verify = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!p.builtin)
          TextButton(
            onPressed: () async {
              if (!await askDelete(context, p.name, detail: 'Der Agent verschwindet auch aus allen Teams.') || !context.mounted) return;
              Navigator.pop(context, AgentProfile(id: '__delete__', name: '', systemPrompt: ''));
            },
            child: const Text('Löschen'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty || _prompt.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              AgentProfile(
                id: p.id,
                name: name,
                systemPrompt: _prompt.text.trim(),
                temperature: _temp,
                maxSteps: _steps,
                maxMinutes: _minutes,
                maxTokensK: _tokensK,
                verify: _verify,
                useTools: _tools,
                builtin: p.builtin,
                modelId: _model,
                internet: _internet,
                guard: _guard,
                face: p.face,
                faceOk: p.faceOk,
                tools: _toolSet?.toList(),
              ),
            );
          },
          child: const Text('Speichern'),
        ),
      ],
    );
  }
}
