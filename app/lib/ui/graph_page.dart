// Wissensnetz als Sternenhimmel: jeder Punkt ist ein Projekt, Produkt, eine Funktion, Person oder Idee.
// Ähnliches liegt beieinander, Verbundenes ist mit feinen Linien verknüpft. Ziehen dreht, zwei Finger zoomen,
// Antippen zeigt Details. Darunter die Einsichten: doppelt gebaut, Lücken, was zusammenpasst.

import 'dart:convert';
import 'dart:math' as math;

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/scheduler.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'mcp_page.dart';
import 'quick_nav.dart';

Future<void> openGraph(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GraphPage()));

/// Farbe je Art – leuchtend auf dunklem Grund.
const graphColors = <String, Color>{
  'projekt': Color(0xFF6FB7FF),
  'produkt': Color(0xFF4FD8FF),
  'funktion': Color(0xFFD6ECFF),
  'technik': Color(0xFF8EA2FF),
  'person': Color(0xFFFF8A65),
  'kunde': Color(0xFFFFC46B),
  'idee': Color(0xFFC792EA),
  'dokument': Color(0xFF7EE0B5),
  'notiz': Color(0xFF9AA4B2),
};

Color graphColor(String type) => graphColors[type] ?? const Color(0xFF9AA4B2);

class GraphPage extends StatefulWidget {
  const GraphPage({super.key});
  @override
  State<GraphPage> createState() => _GraphPageState();
}

class _GraphPageState extends State<GraphPage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _yaw = 0.6, _pitch = -0.35, _zoom = 1, _zoomStart = 1;
  bool _auto = true;
  Duration _last = Duration.zero;
  int _layoutVersion = -1;
  Map<String, (double, double, double)> _pos = {};
  List<(String, Offset, double)> _screen = []; // id, Bildpunkt, Größe – fürs Antippen
  String? _sel;
  Set<String> _focus = {}; // hervorgehobene Knoten (Einsicht, Suche)
  final Set<String> _hidden = {}; // ausgeblendete Arten
  final _search = TextEditingController();
  String _q = '';

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      final dt = (t - _last).inMicroseconds / 1e6;
      _last = t;
      if (_auto && dt > 0 && dt < 0.2) setState(() => _yaw += dt * 0.12);
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _search.dispose();
    super.dispose();
  }

  void _relayout(KnowledgeGraph g) {
    if (_layoutVersion == g.version) return;
    _layoutVersion = g.version;
    _pos = g.layout3d();
  }

  void _select(String? id, {Set<String>? focus}) => setState(() {
        _sel = id;
        _focus = focus ?? (id == null ? {} : {id});
        _auto = id == null && _focus.isEmpty;
      });

  void _tap(Offset p) {
    String? best;
    var bd = double.infinity;
    for (final (id, o, r) in _screen) {
      final d = (o - p).distance;
      if (d <= r + 18 && d < bd) {
        bd = d;
        best = id;
      }
    }
    _select(best);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.graph;
    _relayout(g);
    final sel = _sel == null ? null : g.nodes[_sel];
    final matches = _q.trim().isEmpty ? <String>{} : {for (final n in g.search(_q, limit: 30)) n.id};
    final hi = {..._focus, ...matches};
    if (sel != null) hi.addAll(g.neighbors(sel.id).map((x) => x.$2.id));
    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: const Color(0xFF04060C)),
      child: Scaffold(
        appBar: JAppBar(
          backgroundColor: const Color(0xFF04060C),
          title: Text(tr('Wissensnetz')),
          actions: [
            IconButton(tooltip: tr('Quellen anbinden'), icon: const Icon(Icons.cable_outlined), onPressed: () => _sources(app)),
            IconButton(tooltip: tr('Einsichten'), icon: const Icon(Icons.tips_and_updates_outlined), onPressed: () => _insights(app)),
            PopupMenuButton<String>(
              tooltip: tr('Mehr'),
              onSelected: (v) => switch (v) {
                'repo' => _readRepo(app),
                'folder' => _run(app.importFolderIntoGraph),
                'files' => _files(app),
                'mcp' => _mcp(app),
                'import' => _import(app),
                _ => null,
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'repo', child: ListTile(dense: true, leading: const Icon(Icons.code), title: Text(tr('GitHub einlesen')))),
                PopupMenuItem(value: 'folder', child: ListTile(dense: true, leading: const Icon(Icons.folder_open_outlined), title: Text(tr('Ordner anbinden')))),
                PopupMenuItem(value: 'files', child: ListTile(dense: true, leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(tr('PDF & Dateien übernehmen')))),
                PopupMenuItem(value: 'mcp', child: ListTile(dense: true, leading: const Icon(Icons.hub_outlined), title: Text(tr('MCP-Server anbinden')))),
                PopupMenuItem(value: 'import', child: ListTile(dense: true, leading: const Icon(Icons.download_outlined), title: Text(tr('Gedächtnis & Wissen übernehmen')))),
              ],
            ),
          ],
        ),
        floatingActionButton: PageFab(icon: Icons.add, label: tr('Hinzufügen'), onPressed: () => _edit(app)),
        body: g.nodes.isEmpty
            ? _empty(app)
            : Stack(children: [
                Positioned.fill(
                  child: LayoutBuilder(builder: (context, box) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _tap(d.localPosition),
                      onScaleStart: (_) {
                        _zoomStart = _zoom;
                        _auto = false;
                      },
                      onScaleUpdate: (d) => setState(() {
                        if (d.pointerCount >= 2) {
                          _zoom = (_zoomStart * d.scale).clamp(0.5, 4.0);
                        } else {
                          _yaw += d.focalPointDelta.dx * 0.008;
                          _pitch = (_pitch + d.focalPointDelta.dy * 0.008).clamp(-1.4, 1.4);
                        }
                      }),
                      child: CustomPaint(
                        size: Size(box.maxWidth, box.maxHeight),
                        painter: _StarPainter(
                          graph: g,
                          pos: _pos,
                          yaw: _yaw,
                          pitch: _pitch,
                          zoom: _zoom,
                          hidden: _hidden,
                          highlight: hi,
                          selected: _sel,
                          onProjected: (s) => _screen = s,
                        ),
                      ),
                    );
                  }),
                ),
                // Suche + Legende
                Positioned(
                  left: 12,
                  right: 12,
                  top: 8,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _q = v),
                      onSubmitted: (_) {
                        final first = g.search(_q, limit: 1).firstOrNull;
                        if (first != null) _select(first.id);
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        hintText: '${tr('Im Netz suchen')} · ${g.nodes.length} ${tr('Punkte')}, ${g.edges.length} ${tr('Verbindungen')}',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 30,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final t in graphTypes.entries)
                          if (g.nodes.values.any((n) => n.type == t.key))
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                showCheckmark: false,
                                selected: !_hidden.contains(t.key),
                                avatar: CircleAvatar(radius: 5, backgroundColor: graphColor(t.key)),
                                label: Text(tr(t.value), style: const TextStyle(fontSize: 12)),
                                onSelected: (on) => setState(() => on ? _hidden.remove(t.key) : _hidden.add(t.key)),
                              ),
                            ),
                      ]),
                    ),
                  ]),
                ),
                if (sel != null) Positioned(left: 12, right: 12, bottom: 12 + MediaQuery.of(context).padding.bottom, child: _detail(app, sel)),
              ]),
      ),
    );
  }

  Widget _empty(AppController app) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.hub_outlined, size: 56, color: Color(0xFF6FB7FF)),
            const SizedBox(height: 14),
            Text(tr('Dein Wissensnetz ist noch leer'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              tr('Erzähl Junels von deinen Projekten und Produkten – er trägt sie ein und verbindet sie. Oder lies deine GitHub-Repos ein – das geht ganz ohne Sprachmodell. '
                  'Dann zeigt er dir, was doppelt gebaut ist, wo Lücken sind und was zusammenpasst.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 18),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              FilledButton.icon(onPressed: () => _readRepo(app), icon: const Icon(Icons.code), label: Text(tr('GitHub einlesen'))),
              OutlinedButton.icon(onPressed: () => _run(app.importFolderIntoGraph), icon: const Icon(Icons.folder_open_outlined), label: Text(tr('Ordner anbinden'))),
              OutlinedButton.icon(onPressed: () => _files(app), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(tr('PDF & Dateien'))),
              OutlinedButton.icon(onPressed: () => _mcp(app), icon: const Icon(Icons.hub_outlined), label: Text(tr('MCP-Server'))),
              OutlinedButton.icon(onPressed: () => _import(app), icon: const Icon(Icons.download_outlined), label: Text(tr('Gedächtnis & Wissen übernehmen'))),
              OutlinedButton.icon(onPressed: () => _edit(app), icon: const Icon(Icons.add), label: Text(tr('Selbst eintragen'))),
            ]),
          ]),
        ),
      );

  Widget _detail(AppController app, GraphNode n) {
    final g = app.graph;
    final nb = g.neighbors(n.id);
    final like = [for (final h in g.similar(n.id, limit: 4, min: 0.35)) if (!nb.any((x) => x.$2.id == h.$1.id)) h.$1];
    return Material(
      color: const Color(0xEE0D1424),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.42),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(radius: 6, backgroundColor: graphColor(n.type)),
                const SizedBox(width: 10),
                Expanded(child: Text(n.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                Text(tr(graphTypes[n.type] ?? n.type), style: const TextStyle(fontSize: 12, color: Colors.white60)),
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 20), onPressed: () => _select(null)),
              ]),
              if (n.summary.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4, right: 8), child: Text(n.summary, style: const TextStyle(color: Colors.white70))),
              if (n.tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(n.tags.map((t) => '#$t').join('  '), style: const TextStyle(fontSize: 12, color: Color(0xFF7FB8FF))),
                ),
              if (nb.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (e, o) in nb.take(16))
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: CircleAvatar(radius: 4, backgroundColor: graphColor(o.type)),
                      label: Text('${e.from == n.id ? '' : '← '}${tr(graphRelations[e.type] ?? e.type)} ${o.name}', style: const TextStyle(fontSize: 12)),
                      onPressed: () => _select(o.id),
                    ),
                ]),
              ],
              if (like.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${tr('Ähnlich')}: ${like.map((x) => x.name).join(', ')}', style: const TextStyle(fontSize: 12, color: Color(0xFFFFC46B))),
              ],
              if (n.sources.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${tr('Quelle')}: ${n.sources.take(3).join(', ')}${n.byAgent ? ' · ${tr('von Junels eingetragen')}' : ''}',
                      style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
                ),
              const SizedBox(height: 6),
              Wrap(spacing: 4, children: [
                TextButton.icon(icon: const Icon(Icons.chat_bubble_outline, size: 18), label: Text(tr('Junels fragen')), onPressed: () => _ask(app, n)),
                TextButton.icon(icon: const Icon(Icons.edit_outlined, size: 18), label: Text(tr('Bearbeiten')), onPressed: () => _edit(app, n)),
                TextButton.icon(icon: const Icon(Icons.link, size: 18), label: Text(tr('Verbinden')), onPressed: () => _link(app, n)),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(tr('Löschen')),
                  onPressed: () async {
                    g.remove(n.id);
                    _select(null);
                    await app.saveGraph();
                  },
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── Aktionen

  Future<void> _ask(AppController app, GraphNode n) async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (app.current?.entries.isNotEmpty ?? false) app.newConversation();
    await app.send('${tr('Schau im Wissensnetz nach')} „${n.name}“: ${tr('Was hängt damit zusammen, gibt es Ähnliches, Doppeltes oder Lücken – und was könnte ich daraus machen?')}');
  }

  /// Länger dauernde Übernahme mit Hinweis unten.
  Future<void> _run(Future<String> Function() job) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text(tr('Lese ein …')), duration: const Duration(minutes: 2)));
    final msg = await job();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 6)));
  }

  /// PDF, Markdown oder Text wählen – zu einem Projekt oder je Datei ein Projekt.
  Future<void> _files(AppController app) async {
    final r = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.custom, allowedExtensions: const ['pdf', 'md', 'txt', 'markdown']);
    final files = [for (final f in r?.files ?? const <PlatformFile>[]) if (f.path != null) (f.path!, f.name)];
    if (files.isEmpty || !mounted) return;
    final projects = [for (final n in app.graph.nodes.values) if (n.type == 'projekt' || n.type == 'produkt') n.name]..sort();
    final ctrl = TextEditingController(text: files.length == 1 ? files.first.$2.replaceFirst(RegExp(r'\.[^.]+$'), '') : '');
    final project = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${files.length} ${files.length == 1 ? tr('Datei') : tr('Dateien')}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Autocomplete<String>(
            initialValue: ctrl.value,
            optionsBuilder: (v) => projects.where((p) => p.toLowerCase().contains(v.text.toLowerCase())).take(8),
            onSelected: (v) => ctrl.text = v,
            fieldViewBuilder: (context, tc, fn, onSubmit) {
              tc.addListener(() => ctrl.text = tc.text);
              return TextField(
                  controller: tc,
                  focusNode: fn,
                  autofocus: true,
                  decoration: InputDecoration(labelText: tr('Zu Projekt oder Produkt'), helperText: tr('leer = je Datei ein Projekt nach dem Dateinamen'), helperMaxLines: 2));
            },
          ),
          const SizedBox(height: 8),
          Text(tr('Aufzählungen in den Dateien werden zu Funktionen – daraus erkennt Junels Doppeltes und Lücken.'), style: const TextStyle(fontSize: 12.5, color: Colors.white60)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(tr('Übernehmen'))),
        ],
      ),
    );
    if (project == null) return;
    await _run(() => app.importFilesIntoGraph(files, project: project));
  }

  /// MCP-Server anbinden: Werkzeug wählen, das eine Liste liefert (Karten, Aufgaben, Projekte …).
  Future<void> _mcp(AppController app) async {
    final servers = app.mcpServers.where((s) => s.enabled && s.tools.isNotEmpty).toList();
    if (servers.isEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Noch kein MCP-Server')),
          content: Text(tr('Richte zuerst einen MCP-Server ein (Adresse, ggf. Schlüssel) und lade seine Werkzeuge.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('MCP-Server einrichten'))),
          ],
        ),
      );
      if (go == true && mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const McpPage()));
      return;
    }
    bool listy(McpToolSpec t) => RegExp(r'list|search|get_all|find|query|cards|items|projects|issues|tasks', caseSensitive: false).hasMatch(t.name);
    bool noRequired(McpToolSpec t) => ((t.inputSchema['required'] as List?) ?? const []).isEmpty;
    var srv = servers.first;
    var tool = srv.tools.where((t) => listy(t) && noRequired(t)).firstOrNull ?? srv.tools.first;
    var type = 'idee';
    final label = TextEditingController(text: srv.name);
    final args = TextEditingController(text: '{}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(tr('MCP-Server anbinden')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DropdownButtonFormField<String>(
                initialValue: srv.id,
                decoration: InputDecoration(labelText: tr('Server')),
                items: [for (final x in servers) DropdownMenuItem(value: x.id, child: Text(x.name))],
                onChanged: (v) => set(() {
                  srv = servers.firstWhere((x) => x.id == v);
                  tool = srv.tools.where((t) => listy(t) && noRequired(t)).firstOrNull ?? srv.tools.first;
                  label.text = srv.name;
                }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(srv.id),
                initialValue: tool.name,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Werkzeug, das eine Liste liefert')),
                items: [for (final t in srv.tools) DropdownMenuItem(value: t.name, child: Text(t.name, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => set(() => tool = srv.tools.firstWhere((t) => t.name == v)),
              ),
              if (tool.description.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(tool.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white60))),
              if (!noRequired(tool))
                TextField(
                  controller: args,
                  decoration: InputDecoration(labelText: tr('Angaben (JSON)'), helperText: '${tr('nötig')}: ${(tool.inputSchema['required'] as List).join(', ')}'),
                ),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: InputDecoration(labelText: tr('Einträge sind')),
                items: [for (final e in graphTypes.entries) DropdownMenuItem(value: e.key, child: Text(tr(e.value)))],
                onChanged: (v) => type = v ?? 'idee',
              ),
              TextField(controller: label, decoration: InputDecoration(labelText: tr('Name der Quelle im Netz'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Anbinden'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    Map<String, dynamic> a = const {};
    try {
      a = (jsonDecode(args.text.trim().isEmpty ? '{}' : args.text) as Map).cast<String, dynamic>();
    } catch (_) {}
    await _run(() => app.importMcpIntoGraph(srv.id, tool.name, args: a, type: type, label: label.text));
  }

  /// Angebundene Quellen: aktualisieren, entfernen, neue anbinden.
  Future<void> _sources(AppController app) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => StatefulBuilder(
          builder: (c, set) {
            final list = app.settings.graphSources;
            IconData icon(String? k) => switch (k) { 'github' => Icons.code, 'folder' => Icons.folder_outlined, 'mcp' => Icons.hub_outlined, _ => Icons.link };
            Widget add(IconData i, String l, VoidCallback f) => OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  f();
                },
                icon: Icon(i, size: 18),
                label: Text(l));
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('Quellen des Wissensnetzes'), style: Theme.of(c).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(tr('Angebundene Quellen liest Junels beim Aktualisieren neu ein – neue Projekte, Funktionen und Einträge kommen dazu.'),
                      style: const TextStyle(fontSize: 13, color: Colors.white60)),
                  const SizedBox(height: 10),
                  for (final s in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(icon(s['kind'])),
                      title: Text(s['name'] ?? s['input'] ?? ''),
                      subtitle: Text(switch (s['kind']) {
                        'github' => 'GitHub',
                        'folder' => tr('Ordner'),
                        'mcp' => 'MCP · ${s['tool']}',
                        _ => '',
                      }),
                      trailing: IconButton(
                        tooltip: tr('Entfernen'),
                        icon: const Icon(Icons.link_off),
                        onPressed: () async {
                          await app.removeGraphSource(s);
                          set(() {});
                        },
                      ),
                    ),
                  if (list.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(c);
                        _run(app.refreshGraphSources);
                      },
                      icon: const Icon(Icons.refresh),
                      label: Text(tr('Alle aktualisieren')),
                    ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    add(Icons.code, tr('GitHub'), () => _readRepo(app)),
                    add(Icons.folder_open_outlined, tr('Ordner'), () => _run(app.importFolderIntoGraph)),
                    add(Icons.picture_as_pdf_outlined, tr('PDF & Dateien'), () => _files(app)),
                    add(Icons.hub_outlined, tr('MCP-Server'), () => _mcp(app)),
                  ]),
                ]),
              ),
            );
          },
        ),
      );

  Future<void> _readRepo(AppController app) async {
    final ctrl = TextEditingController(text: app.settings.graphGithub.isEmpty ? 'github.com/' : app.settings.graphGithub);
    final input = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('GitHub einlesen')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
              labelText: tr('Konto, Organisation oder Repo'),
              helperMaxLines: 3,
              helperText: tr('z. B. github.com/2442io – Junels trägt alle öffentlichen Repos mit Funktionen (aus der README) und Technik ein. Geht ohne Sprachmodell.')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: Text(tr('Einlesen'))),
        ],
      ),
    );
    if (input == null || input.length < 2 || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text(tr('Lese GitHub …')), duration: const Duration(seconds: 30)));
    final msg = await app.importGithub(input);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _import(AppController app) async {
    final n = await app.importIntoGraph();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n == 0 ? tr('Nichts Neues zu übernehmen.') : '$n ${tr('Punkte übernommen.')}')));
  }

  Future<void> _edit(AppController app, [GraphNode? n]) async {
    final name = TextEditingController(text: n?.name ?? '');
    final summary = TextEditingController(text: n?.summary ?? '');
    final tags = TextEditingController(text: n?.tags.join(', ') ?? '');
    final partOf = TextEditingController();
    final features = TextEditingController();
    var type = n?.type ?? 'produkt';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(n == null ? tr('Ins Wissensnetz') : tr('Bearbeiten')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, autofocus: n == null, decoration: InputDecoration(labelText: tr('Name'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: type,
                decoration: InputDecoration(labelText: tr('Art')),
                items: [for (final t in graphTypes.entries) DropdownMenuItem(value: t.key, child: Text(tr(t.value)))],
                onChanged: (v) => set(() => type = v ?? type),
              ),
              TextField(controller: summary, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('Was ist es?'))),
              TextField(controller: tags, decoration: InputDecoration(labelText: tr('Schlagwörter / Zielgruppe'), helperText: tr('mit Komma'))),
              if (type == 'produkt' || type == 'projekt')
                TextField(controller: features, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('Funktionen'), helperText: tr('mit Komma – daraus erkennt Junels Doppeltes und Lücken'))),
              if (type == 'funktion' || type == 'technik')
                TextField(controller: partOf, decoration: InputDecoration(labelText: tr('Gehört zu (Produkt/Projekt)'), helperText: tr('mit Komma'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Speichern'))),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final g = app.graph;
    final tagList = [for (final t in tags.text.split(',')) if (t.trim().isNotEmpty) t.trim()];
    GraphNode node;
    if (n != null) {
      n
        ..name = name.text.trim()
        ..type = type
        ..summary = summary.text.trim()
        ..tags = tagList
        ..byAgent = false
        ..updated = DateTime.now();
      node = n;
      g.upsert(n.name); // Änderung melden (Ansicht neu)
    } else {
      node = g.upsert(name.text.trim(), type: type, summary: summary.text.trim(), tags: tagList, source: tr('selbst eingetragen'));
    }
    for (final p in partOf.text.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty)) {
      final o = g.byName(p) ?? g.upsert(p, type: 'produkt', source: tr('selbst eingetragen'));
      g.relate(node.id, o.id, 'teil_von');
    }
    for (final f in features.text.split(RegExp(r'[,;\n]')).map((x) => x.trim()).where((x) => x.length >= 2)) {
      final have = g.byName(f);
      final fname = have != null && have.type == 'funktion' && !g.neighbors(have.id).any((x) => x.$2.id == node.id) ? '$f · ${node.name}' : f;
      final o = g.upsert(fname, type: 'funktion', source: tr('selbst eingetragen'));
      g.relate(o.id, node.id, 'teil_von');
    }
    await app.saveGraph();
    _select(node.id);
  }

  Future<void> _link(AppController app, GraphNode n) async {
    final g = app.graph;
    var rel = 'ergänzt';
    String? target;
    final others = g.nodes.values.where((x) => x.id != n.id).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('${n.name} …'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: rel,
              decoration: InputDecoration(labelText: tr('Beziehung')),
              items: [for (final r in graphRelations.entries) DropdownMenuItem(value: r.key, child: Text(tr(r.value)))],
              onChanged: (v) => set(() => rel = v ?? rel),
            ),
            DropdownButtonFormField<String>(
              value: target,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('mit')),
              items: [for (final o in others) DropdownMenuItem(value: o.id, child: Text(o.name, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => set(() => target = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Verbinden'))),
          ],
        ),
      ),
    );
    if (ok != true || target == null) return;
    g.relate(n.id, target!, rel);
    await app.saveGraph();
    setState(() {});
  }

  Future<void> _insights(AppController app) async {
    final g = app.graph;
    final dup = g.duplicates(), gaps = g.gaps(), syn = g.synergies();
    Widget section(String title, IconData icon, Color color, List<GraphInsight> list, String empty) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Row(children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 8),
                Text('$title (${list.length})', style: TextStyle(fontWeight: FontWeight.w700, color: color)),
              ]),
            ),
            if (list.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 4), child: Text(empty, style: const TextStyle(color: Colors.white54, fontSize: 13))),
            for (final i in list)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(i.title),
                subtitle: Text(i.detail, style: const TextStyle(color: Colors.white60)),
                onTap: () {
                  Navigator.pop(context);
                  _select(i.nodes.first, focus: i.nodes.toSet());
                },
              ),
          ],
        );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1120),
      builder: (c) => Theme(
        data: ThemeData.dark(useMaterial3: true),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.92,
          builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 10),
            Text(tr('Einsichten'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (g.products.length < 2)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr('Für Einsichten braucht das Netz mindestens zwei Produkte oder Projekte mit ihren Funktionen.'), style: const TextStyle(color: Colors.white60)),
              ),
            section(tr('Doppelt gebaut'), Icons.copy_all_outlined, const Color(0xFFFFC46B), dup, tr('Nichts Doppeltes gefunden.')),
            section(tr('Lücken'), Icons.extension_outlined, const Color(0xFFFF8A65), gaps, tr('Keine Lücken erkannt.')),
            section(tr('Zusammenbringen'), Icons.handshake_outlined, const Color(0xFF7EE0B5), syn, tr('Noch keine passenden Paare.')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(tr('Junels ausführlich bewerten lassen')),
              onPressed: () async {
                Navigator.pop(c);
                Navigator.of(context).popUntil((r) => r.isFirst);
                if (app.current?.entries.isNotEmpty ?? false) app.newConversation();
                await app.send(tr('Werte mein Wissensnetz aus (wissensnetz insights alle): Was baue ich doppelt, wo haben meine Produkte Lücken, '
                    'und welche Produkte könnte ich zu einem Joint Venture oder Bundle zusammenbringen? Mit kurzer Begründung und erstem Schritt.'));
              },
            ),
          ]),
        ),
      ),
    );
  }
}

/// Zeichnet die Punkte als leuchtende Sterne mit Tiefe (fern = kleiner, blasser).
class _StarPainter extends CustomPainter {
  _StarPainter({
    required this.graph,
    required this.pos,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.hidden,
    required this.highlight,
    required this.selected,
    required this.onProjected,
  });
  final KnowledgeGraph graph;
  final Map<String, (double, double, double)> pos;
  final double yaw, pitch, zoom;
  final Set<String> hidden, highlight;
  final String? selected;
  final void Function(List<(String, Offset, double)>) onProjected;

  static final Map<String, TextPainter> _labels = {};

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.52);
    final radius = math.min(size.width, size.height) * 0.42 * zoom;
    final cy = math.cos(yaw), sy = math.sin(yaw), cp = math.cos(pitch), sp = math.sin(pitch);
    final degree = <String, int>{};
    for (final e in graph.edges.values) {
      degree[e.from] = (degree[e.from] ?? 0) + 1;
      degree[e.to] = (degree[e.to] ?? 0) + 1;
    }
    final proj = <String, (Offset, double, double)>{}; // Bildpunkt, Tiefe (0 fern … 1 nah), Skalierung
    for (final n in graph.nodes.values) {
      if (hidden.contains(n.type)) continue;
      final p = pos[n.id];
      if (p == null) continue;
      final (x0, y0, z0) = p;
      final x1 = x0 * cy + z0 * sy, z1 = -x0 * sy + z0 * cy;
      final y2 = y0 * cp - z1 * sp, z2 = y0 * sp + z1 * cp;
      final f = 2.8 / (2.8 + z2);
      proj[n.id] = (c + Offset(x1 * radius * f, y2 * radius * f), ((1 - z2) / 2).clamp(0.0, 1.0), f);
    }
    final dim = highlight.isNotEmpty;
    // Verbindungen
    final line = Paint()..strokeWidth = 0.8;
    for (final e in graph.edges.values) {
      final a = proj[e.from], b = proj[e.to];
      if (a == null || b == null) continue;
      final on = highlight.contains(e.from) && highlight.contains(e.to);
      line.color = const Color(0xFF7FB8FF).withValues(alpha: on ? 0.55 : (dim ? 0.05 : 0.16 * (a.$2 + b.$2) / 2 + 0.04));
      canvas.drawLine(a.$1, b.$1, line);
    }
    // Sterne, fern zuerst
    final order = proj.entries.toList()..sort((a, b) => a.value.$2.compareTo(b.value.$2));
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final core = Paint();
    final screen = <(String, Offset, double)>[];
    for (final en in order) {
      final n = graph.nodes[en.key]!;
      final (o, depth, f) = en.value;
      final big = n.type == 'produkt' || n.type == 'projekt';
      final r = (big ? 4.2 : 2.6) * f + math.min(4, (degree[n.id] ?? 0) * 0.35);
      final on = !dim || highlight.contains(n.id);
      final col = graphColor(n.type);
      final a = on ? (0.35 + 0.65 * depth) : 0.12;
      glow.color = col.withValues(alpha: a * 0.55);
      canvas.drawCircle(o, r * 2.4, glow);
      core.color = (n.id == selected ? Colors.white : col).withValues(alpha: math.min(1, a + 0.15));
      canvas.drawCircle(o, r, core);
      if (n.id == selected) {
        canvas.drawCircle(o, r + 6, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white70);
      }
      screen.add((n.id, o, r));
      // Beschriftung: wichtige, nahe oder hervorgehobene Punkte
      final label = on && (big || highlight.contains(n.id) || (degree[n.id] ?? 0) >= 3 || (depth > 0.72 && graph.nodes.length < 120));
      if (label) {
        final key = '${n.id}|${n.name}';
        final tp = _labels[key] ??= (TextPainter(
          text: TextSpan(text: n.name.length > 34 ? '${n.name.substring(0, 32)}…' : n.name, style: const TextStyle(fontSize: 11, color: Colors.white)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout());
        canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: (a * 0.9).clamp(0.0, 1.0)));
        // feine Linie zum Text wie im Sternbild
        canvas.drawLine(o + Offset(r + 2, 0), o + Offset(r + 12, 0), Paint()
          ..color = Colors.white38
          ..strokeWidth = 0.6);
        tp.paint(canvas, o + Offset(r + 14, -tp.height / 2));
        canvas.restore();
      }
    }
    if (_labels.length > 800) _labels.clear();
    onProjected(screen);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => true;
}
