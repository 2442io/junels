// Auftrags-Gadget aufrufen: gespeicherte Anweisung + Eingaben, die erst jetzt abgefragt werden (Webseite, Text …).
// „Los“ startet einen neuen Chat; dort steht nur Gadget-Name und Eingaben, Junels bekommt die ganze Anweisung.

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/mini_apps.dart';
import 'nav.dart' show ShellNav, AppSection;
import 'theme.dart';

class GadgetRunPage extends StatefulWidget {
  const GadgetRunPage({super.key, required this.appId});
  final String appId;

  @override
  State<GadgetRunPage> createState() => _GadgetRunPageState();
}

class _GadgetRunPageState extends State<GadgetRunPage> {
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

  void _run(MiniApp a) {
    final values = {for (final f in a.fields) f.name: _c(f.name).text.trim()};
    final missing = [for (final f in a.fields) if (values[f.name]!.isEmpty) f.name];
    if (missing.length == a.fields.length && a.fields.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Bitte ausfüllen')}: ${missing.join(', ')}')));
      return;
    }
    final app = AppScope.read(context);
    final text = composeGadget(a.prompt!, a.fields, values);
    final shown = gadgetShown(a.title, a.fields, values);
    context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    Navigator.of(context).popUntil((r) => r.isFirst);
    app.newConversation();
    final first = values.values.firstWhere((v) => v.isNotEmpty, orElse: () => '');
    app.current?.title = '🧩 ${a.title}${first.isEmpty ? '' : ' · ${first.length > 40 ? '${first.substring(0, 40)}…' : first}'}';
    unawaited(app.send(text, shown: shown));
  }

  Future<void> _edit(MiniApp a) async {
    final store = AppScope.read(context).miniApps;
    final title = TextEditingController(text: a.title);
    final prompt = TextEditingController(text: a.prompt);
    final inputs = TextEditingController(text: a.fields.map((f) => f.type == 'text' ? f.name : '${f.name}:${f.type}').join(', '));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Gadget bearbeiten')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: InputDecoration(labelText: tr('Name'))),
            const SizedBox(height: 10),
            TextField(controller: prompt, minLines: 4, maxLines: 12, decoration: InputDecoration(labelText: tr('Anweisung'), border: const OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
              controller: inputs,
              decoration: InputDecoration(
                labelText: tr('Eingaben beim Aufruf'),
                helperText: tr('Komma-getrennt, z. B. Webseite:link, Zielgruppe, Text:langtext'),
                helperMaxLines: 2,
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Speichern'))),
        ],
      ),
    );
    if (ok != true || prompt.text.trim().isEmpty) return;
    await store.revise(a, 'bearbeitet', (x) {
      x.title = title.text.trim().isEmpty ? x.title : title.text.trim();
      x.prompt = prompt.text.trim();
      x.fields = parseGadgetInputs(inputs.text, x.prompt!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app.miniApps,
      builder: (context, _) {
        final a = app.miniApps.byId(widget.appId);
        if (a == null || !a.isPrompt) return Scaffold(appBar: AppBar(), body: Center(child: Text(tr('Nicht gefunden.'))));
        return Scaffold(
          appBar: AppBar(
            title: Text(a.title),
            actions: [
              IconButton(tooltip: tr('Bearbeiten'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(a)),
              IconButton(
                tooltip: tr('Löschen'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('„${a.title}“ ${tr('löschen?')}'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
                      ],
                    ),
                  );
                  if (yes == true) {
                    await app.miniApps.remove(a);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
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
                    Row(children: [
                      Icon(Icons.widgets_outlined, color: c.mint),
                      const SizedBox(width: 8),
                      Expanded(child: Text(tr('Gib an, womit Junels diesmal arbeiten soll – dann „Los“.'), style: t.bodyMedium?.copyWith(color: c.muted))),
                    ]),
                    const SizedBox(height: 14),
                    for (final f in a.fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: _c(f.name),
                          keyboardType: f.type == 'link' ? TextInputType.url : (f.type == 'langtext' ? TextInputType.multiline : TextInputType.text),
                          minLines: f.type == 'langtext' ? 4 : 1,
                          maxLines: f.type == 'langtext' ? 12 : 1,
                          textInputAction: f.type == 'langtext' ? TextInputAction.newline : TextInputAction.next,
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
                      onPressed: () => _run(a),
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
                    if (_showPrompt)
                      Panel(
                        padding: const EdgeInsets.all(12),
                        child: SelectableText(a.prompt!, style: t.bodySmall),
                      ),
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
