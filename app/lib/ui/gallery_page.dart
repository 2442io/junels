// Gadgets (früher „Galerie“): Mini-Apps und Skills an einem Ort – „Von Junels“ (mitgeliefert), „Vom Team“ (Team-Bibliothek
// auf eurem Server, SSO) und „Meine“ (selbst gebaut, zum Teilen). Nicht öffentlich – nur euer Team.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/mini_apps.dart';
import 'mini_app_page.dart';
import 'nav.dart' show ShellNav, AppSection;
import 'skills_page.dart' show showSkillImport;
import 'theme.dart';

Future<void> openGallery(BuildContext context, {String tab = 'junels'}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GalleryPage(tab: tab)));

/// Neues Gadget – zwei Arten:
/// • Auftrag mit Eingaben: gespeicherte Anweisung (Prompt); beim Aufruf fragt das Gadget nach Webseite, Text … und startet.
/// • Tracker/Liste: Junels baut im Chat ein Werkzeug mit Feldern, Liste und Auswertung.
Future<void> createGadget(BuildContext context, {String initial = ''}) async {
  final result = await showDialog<_NewGadget>(context: context, builder: (_) => _NewGadgetDialog(initial: initial));
  if (result == null || !context.mounted) return;
  final app = AppScope.read(context);
  if (result.prompt != null) {
    final a = await app.miniApps.create(title: result.title, fields: result.inputs, prompt: result.prompt);
    if (context.mounted) await openMiniApp(context, a.id);
    return;
  }
  context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  Navigator.of(context).popUntil((r) => r.isFirst);
  app.newConversation();
  unawaited(app.send('${tr('Bau mir eine Mini-App')}: ${result.title}'));
}

class _NewGadget {
  const _NewGadget(this.title, {this.prompt, this.inputs = const []});
  final String title;
  final String? prompt;
  final List<MiniField> inputs;
}

class _NewGadgetDialog extends StatefulWidget {
  const _NewGadgetDialog({this.initial = ''});
  final String initial;

  @override
  State<_NewGadgetDialog> createState() => _NewGadgetDialogState();
}

class _NewGadgetDialogState extends State<_NewGadgetDialog> {
  late final _text = TextEditingController(text: widget.initial);
  final _title = TextEditingController();
  final _inputs = TextEditingController();
  late bool _prompt = widget.initial.isEmpty || looksLikePrompt(widget.initial);
  bool _titleTouched = false, _inputsTouched = false;

  @override
  void initState() {
    super.initState();
    _derive();
  }

  void _derive() {
    final p = _text.text.trim();
    if (!_titleTouched) _title.text = p.isEmpty ? '' : promptTitle(p);
    if (!_inputsTouched) {
      _inputs.text = p.isEmpty ? '' : promptInputs(p).map((f) => f.type == 'text' ? f.name : '${f.name}:${f.type}').join(', ');
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _title.dispose();
    _inputs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      icon: const Icon(Icons.widgets_outlined),
      title: Text(tr('Neues Gadget')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, icon: const Icon(Icons.play_circle_outline), label: Text(tr('Auftrag'))),
                ButtonSegment(value: false, icon: const Icon(Icons.list_alt), label: Text(tr('Tracker / Liste'))),
              ],
              selected: {_prompt},
              onSelectionChanged: (v) => setState(() => _prompt = v.first),
            ),
            const SizedBox(height: 8),
            Text(
                _prompt
                    ? tr('Eine Anweisung, die du immer wieder brauchst. Was sich ändert (Webseite, Text …), fragt das Gadget erst beim Aufruf.')
                    : tr('Ein Werkzeug mit Feldern, Liste und Auswertung – Junels baut es im Chat.'),
                style: t.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: widget.initial.isEmpty,
              minLines: _prompt ? 5 : 2,
              maxLines: _prompt ? 14 : 4,
              onChanged: (_) => setState(_derive),
              decoration: InputDecoration(
                labelText: _prompt ? tr('Anweisung') : tr('Was soll es können?'),
                hintText: _prompt
                    ? tr('z. B. Du bist UX-Experte. Analysiere die Webseite {{Webseite}} und gib priorisierte Empfehlungen.')
                    : tr('z. B. Tracker für mein Training mit Distanz, Dauer und Gefühl'),
                hintMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_prompt) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                onChanged: (_) => _titleTouched = true,
                decoration: InputDecoration(labelText: tr('Name')),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _inputs,
                onChanged: (_) => _inputsTouched = true,
                decoration: InputDecoration(
                  labelText: tr('Eingaben beim Aufruf'),
                  helperText: tr('Komma-getrennt, z. B. Webseite:link, Zielgruppe, Text:langtext'),
                  helperMaxLines: 2,
                ),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen'))),
        FilledButton(
          onPressed: () {
            final p = _text.text.trim();
            if (p.isEmpty) return;
            Navigator.pop(
                context,
                _prompt
                    ? _NewGadget(_title.text.trim().isEmpty ? promptTitle(p) : _title.text.trim(), prompt: p, inputs: parseGadgetInputs(_inputs.text, p))
                    : _NewGadget(p));
          },
          child: Text(_prompt ? tr('Speichern') : tr('Bauen')),
        ),
      ],
    );
  }
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, this.tab = 'junels'});

  /// Start-Reiter: junels | team | mine
  final String tab;
  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  late String _tab = widget.tab;
  String _q = '';
  String? _kind; // null = alle (nur „Vom Team“)
  List<Map<String, dynamic>>? _team;
  String? _teamErr;
  String? _busy;
  bool _teamRequested = false;

  AppController get _app => AppScope.read(context);

  bool _hit(String s) => _q.isEmpty || s.toLowerCase().contains(_q.toLowerCase());

  Future<void> _loadTeam([Map<String, dynamic>? body]) async {
    if (!_app.sync.canShare) {
      setState(() => _teamErr = tr('Die Team-Gadgets brauchen die Anmeldung mit SSO (Einstellungen → Konto, Daten & Abgleich).'));
      return;
    }
    try {
      final r = await _app.sync.libraryApi(body ?? {'op': 'list'});
      if (!mounted) return;
      setState(() {
        _team = [for (final x in (r['items'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
        _teamErr = null;
      });
    } catch (e) {
      if (mounted) setState(() => _teamErr = '$e');
    }
  }

  /// Vor dem Übernehmen zeigen, was die App ist und darf
  Future<bool> _confirm(MiniAppPackage p, {String? by, bool update = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(update ? '${tr('Aktualisieren')}: ${p.title}' : p.title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.description.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(p.description)),
            if (by != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${tr('von')} $by')),
            if (p.fields.isNotEmpty) Text('${tr('Felder')}: ${p.fields.map((f) => f.name).join(', ')}'),
            if (p.hosts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('${tr('Möchte ins Internet')}: ${p.hosts.join(', ')}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.shield_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(tr(p.permissions), style: Theme.of(ctx).textTheme.bodySmall)),
            ]),
            if (update) ...[
              const SizedBox(height: 8),
              Text(tr('Deine Einträge bleiben; die bisherige Fassung lässt sich in der App zurückholen.'), style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(update ? tr('Aktualisieren') : tr('Übernehmen'))),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _installBuiltin(String key, MiniAppPackage p) async {
    final have = _app.miniApps.bySource('junels:$key');
    if (have != null) return openMiniApp(context, have.id);
    final a = await _app.miniApps.install(p, source: 'junels:$key');
    if (mounted) await openMiniApp(context, a.id);
  }

  Future<void> _takeTeam(Map<String, dynamic> it) async {
    final id = '${it['id']}';
    final kind = '${it['kind'] ?? 'skill'}';
    final have = _app.miniApps.bySource('team:$id');
    final ver = (it['version'] as num?)?.toInt() ?? 1;
    if (kind == 'app' && have != null && (have.sourceVersion ?? 1) >= ver) return openMiniApp(context, have.id);
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = id);
    try {
      final r = await _app.sync.libraryApi({'op': 'get', 'id': id});
      final bytes = base64Decode('${r['zip']}');
      if (!mounted) return;
      if (kind == 'app') {
        final p = MiniAppPackage.fromZip(bytes);
        if (p == null) throw Exception(tr('Kein gültiges Mini-App-Paket'));
        if (!await _confirm(p, by: '${it['by'] ?? ''}', update: have != null)) return;
        final a = await _app.miniApps.install(p, source: 'team:$id', version: ver);
        if (mounted) await openMiniApp(context, a.id);
      } else {
        await showSkillImport(context, preset: bytes);
      }
      unawaited(_loadTeam());
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _share(MiniApp a) async {
    final m = ScaffoldMessenger.of(context);
    final ctl = TextEditingController();
    final desc = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Im Team teilen')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('„${a.title}“ ${tr('wird für alle sichtbar, die mit eurem SSO bei diesem Server angemeldet sind. Geteilt wird nur der Bauplan – deine Einträge bleiben bei dir.')}'),
          const SizedBox(height: 10),
          TextField(controller: ctl, decoration: InputDecoration(labelText: tr('Kurze Beschreibung (optional)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text(tr('Teilen'))),
        ],
      ),
    );
    if (desc == null) return;
    try {
      final zip = MiniAppPackage.of(a, description: desc).toZip();
      await _app.sync.libraryApi({'op': 'publish', 'name': a.title, 'description': desc, 'kind': 'app', 'zip': base64Encode(zip)});
      m.showSnackBar(SnackBar(content: Text('„${a.title}“ ${tr('ist jetzt bei den Team-Gadgets')}')));
      setState(() {
        _team = null;
        _teamRequested = false;
      });
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  static IconData _icon(String kind) => switch (kind) {
        'app' => Icons.widgets_outlined,
        'plugin' => Icons.extension_outlined,
        _ => Icons.auto_awesome,
      };

  Widget _tile({required IconData icon, required String title, required String sub, required Widget action, VoidCallback? onTap}) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border)),
      child: ListTile(
        leading: Icon(icon, color: c.mint),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(sub, maxLines: 3, overflow: TextOverflow.ellipsis),
        trailing: action,
        onTap: onTap,
      ),
    );
  }

  List<Widget> _junels() {
    final store = AppScope.of(context).miniApps;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(tr('Fertige Gadgets zum Sofort-Loslegen. Junels trägt auch auf Zuruf ein („trag 5 km ein“) und baut weitere nach deinem Satz.'),
            style: TextStyle(color: AppColors.of(context).muted)),
      ),
      for (final e in builtinMiniApps.entries)
        if (_hit('${e.value.title} ${e.value.description}'))
          _tile(
            icon: Icons.widgets_outlined,
            title: tr(e.value.title),
            sub: tr(e.value.description),
            action: store.bySource('junels:${e.key}') != null
                ? OutlinedButton(onPressed: () => _installBuiltin(e.key, e.value), child: Text(tr('Öffnen')))
                : FilledButton.tonal(onPressed: () => _installBuiltin(e.key, e.value), child: Text(tr('Übernehmen'))),
          ),
    ];
  }

  List<Widget> _teamList() {
    final store = AppScope.of(context).miniApps;
    if (_team == null && _teamErr == null) {
      if (!_teamRequested) {
        _teamRequested = true;
        Future.microtask(_loadTeam);
      }
      return [const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))];
    }
    final items = (_team ?? const <Map<String, dynamic>>[])
        .where((it) => _kind == null || '${it['kind'] ?? 'skill'}' == _kind)
        .where((it) => _hit('${it['name']} ${it['description']}'))
        .toList();
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Wrap(spacing: 6, children: [
          for (final (k, l) in [(null, 'Alle'), ('app', 'Apps'), ('skill', 'Skills'), ('plugin', 'Plugins')])
            ChoiceChip(label: Text(tr(l)), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
        ]),
      ),
      if (_teamErr != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_teamErr!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (_team != null && items.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('Noch nichts geteilt. Unter „Meine“ eine Mini-App teilen, oder im Skill-Editor: ⋮ → „Im Team teilen“.'), textAlign: TextAlign.center),
        ),
      for (final it in items)
        () {
          final id = '${it['id']}';
          final kind = '${it['kind'] ?? 'skill'}';
          final ver = (it['version'] as num?)?.toInt() ?? 1;
          final have = kind == 'app' ? store.bySource('team:$id') : null;
          final update = have != null && (have.sourceVersion ?? 1) < ver;
          final uses = (it['uses'] as num?)?.toInt() ?? 0;
          return _tile(
            icon: _icon(kind),
            title: '${it['name']}',
            sub: [
              if ('${it['description'] ?? ''}'.isNotEmpty) '${it['description']}',
              '${it['mine'] == true ? tr('von dir') : '${tr('von')} ${it['by']}'} · ${tr('Fassung')} $ver${uses > 0 ? ' · $uses× ${tr('übernommen')}' : ''}',
              if (update) tr('Neue Fassung verfügbar'),
            ].join('\n'),
            action: Row(mainAxisSize: MainAxisSize.min, children: [
              if (it['mine'] == true)
                IconButton(
                  tooltip: tr('Aus der Bibliothek entfernen'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _loadTeam({'op': 'remove', 'id': id}),
                ),
              _busy == id
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                  : FilledButton.tonal(
                      onPressed: _busy != null ? null : () => _takeTeam(it),
                      child: Text(update ? tr('Aktualisieren') : (have != null ? tr('Öffnen') : tr('Übernehmen'))),
                    ),
            ]),
          );
        }(),
    ];
  }

  List<Widget> _mine() {
    final apps = AppScope.of(context).miniApps.apps.where((a) => _hit(a.title)).toList();
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => createGadget(context), icon: const Icon(Icons.add), label: Text(tr('Neues Gadget'))),
        ),
      ),
      if (apps.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('Noch keine eigenen Gadgets. Tipp auf „Neues Gadget“ oder sag Junels z. B. „Bau mir einen Tracker für mein Training“.'), textAlign: TextAlign.center),
        ),
      for (final a in apps)
        _tile(
          icon: Icons.widgets_outlined,
          title: a.title,
          sub: [
            a.isPrompt
                ? '${tr('fragt nach')}: ${a.fields.map((f) => f.name).join(', ')}'
                : '${a.entries.length} ${tr('Einträge')} · ${tr('Fassung')} ${a.version}',
            if (a.source?.startsWith('junels:') ?? false) tr('aus „Von Junels“'),
            if (a.source?.startsWith('team:') ?? false) tr('aus „Vom Team“'),
          ].join(' · '),
          onTap: () => openMiniApp(context, a.id),
          action: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: tr('Im Team teilen'), icon: const Icon(Icons.ios_share), onPressed: () => _share(a)),
            OutlinedButton(onPressed: () => openMiniApp(context, a.id), child: Text(tr('Öffnen'))),
          ]),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // neu zeichnen bei Änderungen
    final body = switch (_tab) { 'team' => _teamList(), 'mine' => _mine(), _ => _junels() };
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'junels', label: Text(tr('Von Junels')), icon: const Icon(Icons.auto_awesome_outlined)),
            ButtonSegment(value: 'team', label: Text(tr('Vom Team')), icon: const Icon(Icons.groups_outlined)),
            ButtonSegment(value: 'mine', label: Text(tr('Meine')), icon: const Icon(Icons.person_outline)),
          ],
          selected: {_tab},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 10),
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: tr('Suchen …'),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
        const SizedBox(height: 12),
        ...body,
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Gadgets'))),
      floatingActionButton: _tab == 'mine'
          ? null
          : FloatingActionButton.extended(
              heroTag: null, onPressed: () => createGadget(context), icon: const Icon(Icons.add), label: Text(tr('Neues Gadget'))),
      body: list,
    );
  }
}
