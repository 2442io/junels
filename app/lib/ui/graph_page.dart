// Wissensnetz als Sternenhimmel: jeder Punkt ist ein Projekt, Produkt, eine Funktion, Person oder Idee.
// Ähnliches liegt beieinander, Verbundenes ist mit feinen Linien verknüpft. Ziehen dreht, zwei Finger zoomen,
// Antippen zeigt Details. Darunter die Einsichten: doppelt gebaut, Lücken, was zusammenpasst.

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/scheduler.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'mcp_page.dart';
import '../state/voice_service.dart' show appLog;
import 'markdown_lite.dart';
import 'quick_nav.dart';
import 'theme.dart' show KeepLook;
import 'ask_delete.dart';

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

/// Lage im Hintergrund berechnen – eigene Funktion, damit nur die Daten (nicht die Seite) mitgeschickt werden.
Future<Map<String, (double, double, double)>> _layoutInBackground(Map<String, dynamic> json, Map<String, (double, double, double)>? prev) =>
    Isolate.run(() => KnowledgeGraph.layoutFromJson((json, prev)));

/// Blickwinkel – ändert sich jedes Bild, ohne die Seite neu aufzubauen.
class _Cam extends ChangeNotifier {
  double yaw = 0.6, pitch = -0.35, zoom = 1;
  void bump() => notifyListeners();
}

/// Was gezeichnet wird – einmal je Stand des Netzes vorbereitet, nicht in jedem Bild.
class _Scene {
  _Scene(KnowledgeGraph g, Map<String, (double, double, double)> pos, Set<String> hidden) {
    final list = [for (final n in g.nodes.values) if (!hidden.contains(n.type)) n];
    final index = <String, int>{};
    for (final n in list) {
      index[n.id] = ids.length;
      ids.add(n.id);
      names.add(n.name.length > 34 ? '${n.name.substring(0, 32)}…' : n.name);
      types.add(n.type);
      colors.add(graphColor(n.type));
      big.add(n.type == 'produkt' || n.type == 'projekt');
    }
    final n = ids.length;
    x = Float32List(n);
    y = Float32List(n);
    z = Float32List(n);
    degree = Int32List(n);
    final ea = <int>[], eb = <int>[];
    for (final e in g.edges.values) {
      final i = index[e.from], j = index[e.to];
      if (i == null || j == null) continue;
      ea.add(i);
      eb.add(j);
      degree[i]++;
      degree[j]++;
    }
    from = Int32List.fromList(ea);
    to = Int32List.fromList(eb);
    final rnd = math.Random(3);
    for (var i = 0; i < n; i++) {
      final p = pos[ids[i]];
      if (p != null) {
        x[i] = p.$1;
        y[i] = p.$2;
        z[i] = p.$3;
      } else {
        // noch nicht eingeordnet: zu einem eingeordneten Nachbarn, sonst leise in die Mitte
        (double, double, double)? near;
        for (final e in g.edgesOf(ids[i])) {
          near = pos[e.from == ids[i] ? e.to : e.from];
          if (near != null) break;
        }
        final c = near ?? (0.0, 0.0, 0.0);
        x[i] = c.$1 + (rnd.nextDouble() - 0.5) * 0.12;
        y[i] = c.$2 + (rnd.nextDouble() - 0.5) * 0.12;
        z[i] = c.$3 + (rnd.nextDouble() - 0.5) * 0.12;
      }
    }
    sx = Float32List(n);
    sy = Float32List(n);
    depth = Float32List(n);
    radius = Float32List(n);
    visible = Uint8List(n);
    order = List<int>.generate(n, (i) => i);
    present = {for (final t in g.nodes.values) t.type};
  }

  final ids = <String>[], names = <String>[], types = <String>[];
  final colors = <Color>[];
  final big = <bool>[];
  late final Float32List x, y, z, sx, sy, depth, radius;
  late final Uint8List visible;
  late final Int32List degree, from, to;
  late final List<int> order;
  late final Set<String> present;
  Float32List? _lineBuf;

  Float32List lineBuf() => _lineBuf ??= Float32List(math.max(4, from.length * 4));
}

class _GraphPageState extends State<GraphPage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _cam = _Cam();
  double _zoomStart = 1;
  bool _auto = true;
  Duration _last = Duration.zero;
  int _layoutVersion = -1;
  bool _layoutBusy = false;
  Timer? _layoutTimer;
  Map<String, (double, double, double)> _pos = {};
  _Scene? _scene;
  String _sceneKey = '';
  String? _sel;
  Set<String> _focus = {}; // hervorgehobene Knoten (Einsicht, Suche, Antwort)
  final Set<String> _hidden = {}; // ausgeblendete Arten
  final _search = TextEditingController();
  String _q = '';
  String _matchKey = '';
  Set<String> _matches = {};

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      final dt = (t - _last).inMicroseconds / 1e6;
      _last = t;
      if (_auto && dt > 0 && dt < 0.2) {
        _cam.yaw += dt * 0.12;
        _cam.bump();
      }
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _layoutTimer?.cancel();
    _cam.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Neu anordnen, wenn sich das Netz geändert hat – gebündelt und im Hintergrund, die Ansicht bleibt flüssig.
  void _scheduleLayout(KnowledgeGraph g) {
    if (_layoutVersion == g.version || _layoutBusy) return;
    _layoutTimer?.cancel();
    _layoutTimer = Timer(Duration(milliseconds: _pos.isEmpty ? 0 : 600), () => _runLayout(g));
  }

  Future<void> _runLayout(KnowledgeGraph g) async {
    if (_layoutBusy || !mounted) return;
    _layoutBusy = true;
    final v = g.version;
    try {
      final prev = _pos.isEmpty ? null : Map.of(_pos);
      final res = g.nodes.length < 150 ? g.layout3d(prev: prev) : await _layoutInBackground(g.toJson(), prev);
      if (!mounted) return;
      setState(() {
        _pos = res;
        _layoutVersion = v;
        _sceneKey = '';
      });
    } catch (e) {
      appLog('Wissensnetz', 'Anordnen: $e', error: true);
      _layoutVersion = v;
    } finally {
      _layoutBusy = false;
      if (mounted && g.version != _layoutVersion) _scheduleLayout(g);
    }
  }

  _Scene _sceneFor(KnowledgeGraph g) {
    final key = '${g.version}|$_layoutVersion|${_hidden.join(',')}|${_pos.length}';
    if (_scene == null || key != _sceneKey) {
      _scene = _Scene(g, _pos, _hidden);
      _sceneKey = key;
    }
    return _scene!;
  }

  void _select(String? id, {Set<String>? focus}) => setState(() {
        _sel = id;
        _focus = focus ?? (id == null ? {} : {id});
        _auto = id == null && _focus.isEmpty;
      });

  void _tap(Offset p) {
    final s = _scene;
    if (s == null) return;
    String? best;
    var bd = double.infinity;
    for (var i = 0; i < s.ids.length; i++) {
      if (s.visible[i] == 0) continue;
      final d = (Offset(s.sx[i], s.sy[i]) - p).distance;
      if (d <= s.radius[i] + 18 && d < bd) {
        bd = d;
        best = s.ids[i];
      }
    }
    _select(best);
  }

  /// Sieht die Eingabe wie eine Frage aus?
  static bool _isQuestion(String q) {
    final f = q.trim().toLowerCase();
    return f.endsWith('?') ||
        RegExp(r'^(was|wer|wie|wo|wozu|welche\w*|gibt|hat|haben|zeig|vergleich|finde|liste|what|which|who|where|how|show|list|compare|does|do)\b').hasMatch(f) ||
        f.split(RegExp(r'\s+')).length >= 4;
  }

  @override
  Widget build(BuildContext context) => KeepLook(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.graph;
    _scheduleLayout(g);
    final scene = g.nodes.isEmpty ? null : _sceneFor(g);
    final sel = _sel == null ? null : g.nodes[_sel];
    final mk = '$_q|${g.version}';
    if (mk != _matchKey) {
      _matchKey = mk;
      _matches = _q.trim().length < 2 || _isQuestion(_q) ? <String>{} : {for (final n in g.search(_q, limit: 30)) n.id};
    }
    final hi = {..._focus, ..._matches};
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
                'dups' => _insights(app),
                _ => null,
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'repo', child: ListTile(dense: true, leading: const Icon(Icons.code), title: Text(tr('GitHub einlesen')))),
                PopupMenuItem(value: 'folder', child: ListTile(dense: true, leading: const Icon(Icons.folder_open_outlined), title: Text(tr('Ordner anbinden')))),
                PopupMenuItem(value: 'files', child: ListTile(dense: true, leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(tr('PDF & Dateien übernehmen')))),
                PopupMenuItem(value: 'mcp', child: ListTile(dense: true, leading: const Icon(Icons.hub_outlined), title: Text(tr('MCP-Server anbinden')))),
                PopupMenuItem(value: 'import', child: ListTile(dense: true, leading: const Icon(Icons.download_outlined), title: Text(tr('Gedächtnis & Wissen übernehmen')))),
                PopupMenuItem(value: 'dups', child: ListTile(dense: true, leading: const Icon(Icons.merge_type), title: Text(tr('Dubletten zusammenführen')))),
              ],
            ),
          ],
        ),
        floatingActionButton: PageFab(icon: Icons.add, label: tr('Hinzufügen'), onPressed: () => _edit(app)),
        body: scene == null
            ? _empty(app)
            : Stack(children: [
                Positioned.fill(
                  child: LayoutBuilder(builder: (context, box) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _tap(d.localPosition),
                      onScaleStart: (_) {
                        _zoomStart = _cam.zoom;
                        _auto = false;
                      },
                      onScaleUpdate: (d) {
                        if (d.pointerCount >= 2) {
                          _cam.zoom = (_zoomStart * d.scale).clamp(0.5, 4.0);
                        } else {
                          _cam.yaw += d.focalPointDelta.dx * 0.008;
                          _cam.pitch = (_cam.pitch + d.focalPointDelta.dy * 0.008).clamp(-1.4, 1.4);
                        }
                        _cam.bump();
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: Size(box.maxWidth, box.maxHeight),
                          painter: _StarPainter(scene: scene, cam: _cam, highlight: hi, selected: _sel),
                        ),
                      ),
                    );
                  }),
                ),
                if (_pos.isEmpty)
                  Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5)),
                      const SizedBox(height: 12),
                      Text('${tr('Ordne')} ${g.nodes.length} ${tr('Punkte')} …', style: const TextStyle(color: Colors.white70)),
                    ]),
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
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) {
                        if (_isQuestion(v)) {
                          _askSheet(app, v);
                          return;
                        }
                        final first = g.search(v, limit: 1).firstOrNull;
                        if (first != null) _select(first.id, focus: {first.id, ..._matches});
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: IconButton(
                          tooltip: tr('Frage ans Netz stellen'),
                          icon: const Icon(Icons.question_answer_outlined, size: 20),
                          onPressed: () => _askSheet(app, _search.text),
                        ),
                        hintText: '${tr('Suchen oder fragen')} · ${g.nodes.length} ${tr('Punkte')}, ${g.edges.length} ${tr('Verbindungen')}',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 30,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final t in graphTypes.entries)
                          if (scene.present.contains(t.key))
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
              tr('Erzähl Belvin von deinen Projekten und Produkten – er trägt sie ein und verbindet sie. Oder lies deine GitHub-Repos ein – das geht ganz ohne Sprachmodell. '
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
                  child: Text('${tr('Quelle')}: ${n.sources.take(3).join(', ')}${n.byAgent ? ' · ${tr('von Belvin eingetragen')}' : ''}',
                      style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
                ),
              const SizedBox(height: 6),
              Wrap(spacing: 4, children: [
                TextButton.icon(icon: const Icon(Icons.chat_bubble_outline, size: 18), label: Text(tr('Belvin fragen')), onPressed: () => _ask(app, n)),
                TextButton.icon(icon: const Icon(Icons.edit_outlined, size: 18), label: Text(tr('Bearbeiten')), onPressed: () => _edit(app, n)),
                TextButton.icon(icon: const Icon(Icons.link, size: 18), label: Text(tr('Verbinden')), onPressed: () => _link(app, n)),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(tr('Löschen')),
                  onPressed: () async {
                    if (!await askDelete(context, n.name, detail: 'Auch seine Verbindungen im Wissensnetz werden gelöscht.')) return;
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
          Text(tr('Aufzählungen in den Dateien werden zu Funktionen – daraus erkennt Belvin Doppeltes und Lücken.'), style: const TextStyle(fontSize: 12.5, color: Colors.white60)),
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
                  Text(tr('Angebundene Quellen liest Belvin beim Aktualisieren neu ein – neue Projekte, Funktionen und Einträge kommen dazu.'),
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
                          if (!await askDelete(context, '', verb: 'Entfernen', detail: 'Diese Quelle wird nicht mehr ausgelesen. Was schon im Netz steht, bleibt.')) return;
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
              helperText: tr('z. B. github.com/2442io – Belvin trägt alle öffentlichen Repos mit Funktionen (aus der README) und Technik ein. Geht ohne Sprachmodell.')),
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
                TextField(controller: features, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('Funktionen'), helperText: tr('mit Komma – daraus erkennt Belvin Doppeltes und Lücken'))),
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
      g.markChanged(); // Änderung melden (Verzeichnisse und Ansicht neu)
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

  /// Frage ans Netz: direkte Antwort aus den Verbindungen, beteiligte Punkte leuchten auf.
  Future<void> _askSheet(AppController app, String question) async {
    final g = app.graph;
    final examples = <String>[
      if (g.products.isNotEmpty) '${tr('Welche Funktionen hat')} ${g.products.first.name}?',
      if (g.products.length >= 2) '${tr('Was haben')} ${g.products[0].name} ${tr('und')} ${g.products[1].name} ${tr('gemeinsam?')}',
      tr('Welche Projekte haben einen Login?'),
      tr('Gibt es Dubletten?'),
      tr('Was ist diese Woche neu?'),
      tr('Wo habe ich Lücken?'),
    ];
    var q = question.trim();
    GraphAnswer? ans = q.isEmpty ? null : askGraph(g, q);
    if (ans != null && ans.nodes.isNotEmpty) _select(null, focus: ans.nodes.toSet());
    final ctrl = TextEditingController(text: q);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1120),
      builder: (c) => Theme(
        data: ThemeData.dark(useMaterial3: true),
        child: StatefulBuilder(builder: (c, setSheet) {
          void run(String v) {
            q = v.trim();
            if (q.isEmpty) return;
            ctrl.text = q;
            final a = askGraph(g, q);
            setSheet(() => ans = a);
            if (a.nodes.isNotEmpty) _select(null, focus: a.nodes.toSet());
          }

          final a = ans;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.55,
            maxChildSize: 0.92,
            builder: (c, scroll) => ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.of(c).viewInsets.bottom),
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 10),
                Text(tr('Frag dein Wissensnetz'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  autofocus: a == null,
                  textInputAction: TextInputAction.search,
                  onSubmitted: run,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('z. B. Welche Projekte nutzen OAuth?'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: () => run(ctrl.text)),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in examples)
                    ActionChip(visualDensity: VisualDensity.compact, label: Text(e, style: const TextStyle(fontSize: 12)), onPressed: () => run(e)),
                ]),
                if (a != null) ...[
                  const SizedBox(height: 14),
                  MarkdownLite(a.text, selectable: true),
                  if (a.nodes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final id in a.nodes.toSet().take(20))
                        if (g.nodes[id] != null)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: CircleAvatar(radius: 4, backgroundColor: graphColor(g.nodes[id]!.type)),
                            label: Text(g.nodes[id]!.name, style: const TextStyle(fontSize: 12)),
                            onPressed: () {
                              Navigator.pop(c);
                              _select(id, focus: a.nodes.toSet());
                            },
                          ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (a.nodes.isNotEmpty)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.blur_on),
                        label: Text(tr('Im Netz zeigen')),
                        onPressed: () {
                          Navigator.pop(c);
                          _select(null, focus: a.nodes.toSet());
                        },
                      ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(tr('Mit Belvin vertiefen')),
                      onPressed: () async {
                        Navigator.pop(c);
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        if (app.current?.entries.isNotEmpty ?? false) app.newConversation();
                        await app.send('${tr('Frage an mein Wissensnetz (wissensnetz ask)')}: $q');
                      },
                    ),
                  ]),
                ],
              ],
            ),
          );
        }),
      ),
    );
  }

  Future<void> _insights(AppController app) async {
    final g = app.graph;
    var dupNodes = g.duplicateNodes();
    final dup = g.duplicates(), gaps = g.gaps(), syn = g.synergies();
    final messenger = ScaffoldMessenger.of(context);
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
        child: StatefulBuilder(builder: (c, setSheet) {
          Future<void> mergeSome(List<GraphDuplicate> list) async {
            final n = g.mergeAll(list);
            await app.saveGraph();
            setSheet(() => dupNodes = g.duplicateNodes());
            if (mounted) setState(() {});
            messenger.showSnackBar(SnackBar(content: Text('$n ${n == 1 ? tr('Dublette zusammengeführt') : tr('Dubletten zusammengeführt')}')));
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.92,
            builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 10),
              Text(tr('Einsichten'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              // Dubletten: dieselbe Sache mehrfach im Netz
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                child: Row(children: [
                  const Icon(Icons.merge_type, size: 18, color: Color(0xFF9FD3FF)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${tr('Dubletten')} (${dupNodes.length})', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF9FD3FF))),
                  ),
                  if (dupNodes.length > 1)
                    TextButton(onPressed: () => mergeSome(dupNodes), child: Text(tr('Alle zusammenführen'))),
                ]),
              ),
              if (dupNodes.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: Text(tr('Keine Dubletten – jede Sache steht nur einmal im Netz.'), style: const TextStyle(color: Colors.white54, fontSize: 13)),
                ),
              for (final d in dupNodes.take(40))
                if (g.nodes[d.keep] != null && g.nodes[d.drop] != null)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text('${g.nodes[d.keep]!.name}  =  ${g.nodes[d.drop]!.name}'),
                    subtitle: Text('${tr(d.why)} · ${tr(graphTypes[g.nodes[d.keep]!.type] ?? '')} · ${(d.score * 100).round()} %',
                        style: const TextStyle(color: Colors.white60)),
                    trailing: IconButton(tooltip: tr('Zusammenführen'), icon: const Icon(Icons.call_merge), onPressed: () => mergeSome([d])),
                    onTap: () {
                      Navigator.pop(context);
                      _select(d.keep, focus: {d.keep, d.drop});
                    },
                  ),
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
                label: Text(tr('Belvin ausführlich bewerten lassen')),
                onPressed: () async {
                  Navigator.pop(c);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  if (app.current?.entries.isNotEmpty ?? false) app.newConversation();
                  await app.send(tr('Werte mein Wissensnetz aus (wissensnetz insights alle): Was baue ich doppelt, wo haben meine Produkte Lücken, '
                      'und welche Produkte könnte ich zu einem Joint Venture oder Bundle zusammenbringen? Mit kurzer Begründung und erstem Schritt.'));
                },
              ),
            ]),
          );
        }),
      ),
    );
  }
}

/// Zeichnet die Punkte als leuchtende Sterne mit Tiefe (fern = kleiner, blasser).
/// Für große Netze: Linien gebündelt, Leuchten nur bei wichtigen Punkten, höchstens 60 Beschriftungen.
class _StarPainter extends CustomPainter {
  _StarPainter({required this.scene, required this.cam, required this.highlight, required this.selected}) : super(repaint: cam);
  final _Scene scene;
  final _Cam cam;
  final Set<String> highlight;
  final String? selected;

  static final Map<String, TextPainter> _labels = {};

  @override
  void paint(Canvas canvas, Size size) {
    final s = scene;
    final n = s.ids.length;
    final c = Offset(size.width / 2, size.height * 0.52);
    final rad = math.min(size.width, size.height) * 0.42 * cam.zoom;
    final cy = math.cos(cam.yaw), sy = math.sin(cam.yaw), cp = math.cos(cam.pitch), sp = math.sin(cam.pitch);
    final dim = highlight.isNotEmpty;
    final on = Uint8List(n);
    for (var i = 0; i < n; i++) {
      final x0 = s.x[i], y0 = s.y[i], z0 = s.z[i];
      final x1 = x0 * cy + z0 * sy, z1 = -x0 * sy + z0 * cy;
      final y2 = y0 * cp - z1 * sp, z2 = y0 * sp + z1 * cp;
      final f = 2.8 / (2.8 + z2);
      s.sx[i] = c.dx + x1 * rad * f;
      s.sy[i] = c.dy + y2 * rad * f;
      s.depth[i] = ((1 - z2) / 2).clamp(0.0, 1.0);
      s.radius[i] = (s.big[i] ? 4.2 : 2.6) * f + math.min(4, s.degree[i] * 0.35);
      s.visible[i] = 1;
      on[i] = !dim || highlight.contains(s.ids[i]) ? 1 : 0;
    }
    // Verbindungen: in vier Helligkeitsstufen gebündelt gezeichnet
    final e = s.from.length;
    if (e > 0) {
      final buf = s.lineBuf();
      final lvl = Uint8List(e);
      final counts = [0, 0, 0, 0, 0];
      for (var k = 0; k < e; k++) {
        final a = s.from[k], b = s.to[k];
        final l = on[a] == 1 && on[b] == 1 && dim ? 4 : (dim ? 0 : (((s.depth[a] + s.depth[b]) / 2) * 3.99).floor() );
        lvl[k] = l;
        counts[l]++;
      }
      final start = [0, 0, 0, 0, 0];
      for (var l = 1; l < 5; l++) {
        start[l] = start[l - 1] + counts[l - 1] * 4;
      }
      final at = [...start];
      for (var k = 0; k < e; k++) {
        final a = s.from[k], b = s.to[k];
        var p = at[lvl[k]];
        buf[p++] = s.sx[a];
        buf[p++] = s.sy[a];
        buf[p++] = s.sx[b];
        buf[p++] = s.sy[b];
        at[lvl[k]] = p;
      }
      final line = Paint()..strokeWidth = 0.8;
      for (var l = 0; l < 5; l++) {
        if (counts[l] == 0) continue;
        final alpha = l == 4 ? 0.55 : (dim ? 0.05 : 0.04 + 0.16 * (l + 0.5) / 4);
        line.color = const Color(0xFF7FB8FF).withValues(alpha: alpha);
        canvas.drawRawPoints(PointMode.lines, Float32List.sublistView(buf, start[l], start[l] + counts[l] * 4), line);
      }
    }
    // Sterne, fern zuerst
    final order = s.order..sort((a, b) => s.depth[a].compareTo(s.depth[b]));
    final many = n > 250;
    final blur = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final core = Paint();
    final labels = <int>[];
    for (final i in order) {
      final o = Offset(s.sx[i], s.sy[i]);
      final r = s.radius[i];
      final lit = on[i] == 1;
      final hi = dim && lit;
      final depth = s.depth[i];
      final a = lit ? (0.35 + 0.65 * depth) : 0.12;
      final col = s.colors[i];
      if (!many || s.big[i] || hi) {
        blur.color = col.withValues(alpha: a * 0.55);
        canvas.drawCircle(o, r * 2.4, blur);
      }
      final isSel = s.ids[i] == selected;
      core.color = (isSel ? Colors.white : col).withValues(alpha: math.min(1, a + 0.15));
      canvas.drawCircle(o, r, core);
      if (isSel) {
        canvas.drawCircle(o, r + 6, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white70);
      }
      if (lit && (s.big[i] || hi || isSel || s.degree[i] >= 3 || (depth > 0.72 && n < 120))) labels.add(i);
    }
    // Beschriftung: wichtigste zuerst, höchstens 60
    if (labels.length > 60) {
      int rank(int i) => (s.ids[i] == selected ? 1000 : 0) + (dim && on[i] == 1 ? 500 : 0) + (s.big[i] ? 200 : 0) + s.degree[i];
      labels.sort((a, b) => rank(b).compareTo(rank(a)));
      labels.length = 60;
    }
    final tick = Paint()..strokeWidth = 0.6;
    for (final i in labels) {
      final o = Offset(s.sx[i], s.sy[i]);
      final r = s.radius[i];
      final level = ((0.35 + 0.65 * s.depth[i]) * 4).round().clamp(1, 4); // Helligkeit in Stufen → Text wiederverwendbar
      final key = '${s.ids[i]}|${s.names[i]}|$level';
      final tp = _labels[key] ??= (TextPainter(
        text: TextSpan(text: s.names[i], style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: level / 4 * 0.9))),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout());
      tick.color = Colors.white.withValues(alpha: 0.35 * level / 4);
      canvas.drawLine(o + Offset(r + 2, 0), o + Offset(r + 12, 0), tick);
      tp.paint(canvas, o + Offset(r + 14, -tp.height / 2));
    }
    if (_labels.length > 1500) _labels.clear();
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.scene != scene || old.highlight != highlight || old.selected != selected;
}
