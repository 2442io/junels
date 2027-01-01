// Einstellungen → KI → Systemprompt: ansehen, bearbeiten, speichern, auf Standard zurücksetzen.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'theme.dart' show Ui;

void openSystemPrompt(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SystemPromptPage()));

class SystemPromptPage extends StatefulWidget {
  const SystemPromptPage({super.key});

  @override
  State<SystemPromptPage> createState() => _SystemPromptPageState();
}

class _SystemPromptPageState extends State<SystemPromptPage> {
  late final TextEditingController _ctl;
  String _saved = '';

  @override
  void initState() {
    super.initState();
    _saved = AppScope.read(context).systemPrompt;
    _ctl = TextEditingController(text: _saved)..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _dirty => _ctl.text.trim() != _saved.trim();

  Future<void> _save(AppController app) async {
    await app.saveSystemPrompt(_ctl.text);
    _saved = app.systemPrompt;
    if (_ctl.text.trim().isEmpty) _ctl.text = _saved;
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Systemprompt gespeichert'))));
  }

  Future<void> _reset(AppController app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Auf Standard zurücksetzen?')),
        content: Text(tr('Dein eigener Systemprompt für dieses Profil wird gelöscht und durch den Standard ersetzt.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Zurücksetzen'))),
        ],
      ),
    );
    if (ok != true) return;
    await app.resetSystemPrompt();
    _saved = app.systemPrompt;
    _ctl.text = _saved;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Standard wiederhergestellt'))));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(tr('Änderungen verwerfen?')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Weiter bearbeiten'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Verwerfen'))),
            ],
          ),
        );
        if (leave == true && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Systemprompt')),
          actions: [
            TextButton(onPressed: _dirty ? () => _save(app) : null, child: Text(tr('Speichern'))),
          ],
        ),
        body: ListView(
          padding: Ui.page(context, 8, 32),
          children: [
            Row(children: [
              Chip(
                avatar: Icon(app.systemPromptCustom ? Icons.edit_note : Icons.verified_outlined, size: 18),
                label: Text(app.systemPromptCustom ? tr('Eigener Text') : tr('Standard')),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('${tr('Profil:')} ${app.activeProfile.name}', style: t.bodySmall)),
            ]),
            const SizedBox(height: 8),
            Text(
              tr('Diese Anweisungen bekommt das Modell vor jeder Antwort. Erinnerungen, die Liste der Werkzeuge, '
                  'Leitplanken und die Regeln für den Gesprächsmodus ergänzt die App automatisch.'),
              style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctl,
              minLines: 12,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.35),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                helperText: '${_ctl.text.length} ${tr('Zeichen')} · ≈ ${(_ctl.text.length / 3.5).round()} Tokens',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _dirty ? () => _save(app) : null,
                icon: const Icon(Icons.save_outlined),
                label: Text(tr('Speichern')),
              ),
              OutlinedButton.icon(
                onPressed: app.systemPromptCustom || _dirty ? () => _reset(app) : null,
                icon: const Icon(Icons.restore),
                label: Text(tr('Auf Standard zurücksetzen')),
              ),
            ]),
            const SizedBox(height: 20),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(tr('Vollständig ansehen, wie ihn das Modell bekommt')),
              subtitle: Text(tr('inkl. Erinnerungen – ohne Werkzeugbeschreibungen'), style: t.bodySmall),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    app.systemPromptPreview(),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
