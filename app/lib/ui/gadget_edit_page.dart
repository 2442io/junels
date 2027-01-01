// Interactive bearbeiten: Ändern per Satz, Code selbst bearbeiten (mit Test vor dem Speichern), Fassungen ansehen und
// zurückholen. Jede Änderung legt eine neue Fassung an – der Verlauf geht nie verloren.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/gadget_builder.dart' show gadgetStaticProblems, gadgetDesignProblems;
import '../state/mini_apps.dart';
import 'theme.dart';

Future<void> openGadgetEdit(BuildContext context, String id, {int tab = 0}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GadgetEditPage(appId: id, initialTab: tab)));

/// Änderung per Satz: Belvin baut die neue Fassung in einem eigenen Chat (Interactive-Bauer bzw. Werkzeug mini_app)
void requestGadgetChange(BuildContext context, MiniApp a, String text) {
  final app = AppScope.read(context);
  final nav = Navigator.of(context);
  app.newConversation();
  nav.popUntil((r) => r.isFirst);
  app.showChatRequest.value++;
  if (a.custom) {
    unawaited(app.send('Ändere das Interactive „${a.title}“: $text', shown: '🧩 ${a.title}: $text'));
    return;
  }
  final fields = a.fields.map((f) => '${f.name}:${f.type}${f.type == 'auswahl' ? ':${f.options.join('|')}' : (f.unit.isEmpty ? '' : ':${f.unit}')}').join(', ');
  unawaited(app.send('Ändere die Mini-App „${a.title}“: $text\n'
      '(Werkzeug mini_app, aktion=ändern, app="${a.title}". Bisherige Felder: $fields. Gib bei felder die vollständige neue Liste an.)'));
}

String _when(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final day = d.year == now.year && d.month == now.month && d.day == now.day ? tr('heute') : '${d.day}.${d.month}.${d.year}';
  return '$day ${two(d.hour)}:${two(d.minute)}';
}

class GadgetEditPage extends StatefulWidget {
  const GadgetEditPage({super.key, required this.appId, this.initialTab = 0});
  final String appId;
  final int initialTab;

  @override
  State<GadgetEditPage> createState() => _GadgetEditPageState();
}

class _GadgetEditPageState extends State<GadgetEditPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2));
  final _change = TextEditingController();
  final _title = TextEditingController();
  final _code = TextEditingController();
  String _loaded = '';
  bool _busy = false;
  List<String> _hints = const [];

  MiniApp? get _app => AppScope.read(context).miniApps.byId(widget.appId);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = _app;
    if (a != null && _loaded.isEmpty) {
      _loaded = a.html;
      _code.text = a.html;
      _title.text = a.title;
    }
  }

  @override
  void dispose() {
    _change.dispose();
    _title.dispose();
    _code.dispose();
    _tabs.dispose();
    super.dispose();
  }

  bool get _dirty => _code.text != _loaded;

  Future<void> _saveCode(MiniApp a) async {
    final html = _code.text;
    if (html.trim().isEmpty) return;
    setState(() => _busy = true);
    final app = AppScope.read(context);
    final store = app.miniApps;
    var errors = gadgetStaticProblems(html);
    if (errors.isEmpty && app.gadgetTester != null) errors = await app.gadgetTester!(html, a.hosts) ?? const [];
    if (!mounted) return;
    setState(() => _busy = false);
    if (errors.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Der Test hat Fehler gefunden')),
          content: SingleChildScrollView(child: Text(errors.map((e) => '• $e').join('\n'))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Weiter bearbeiten'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Trotzdem speichern'))),
          ],
        ),
      );
      if (go != true) return;
    }
    await store.revise(a, isEnglish ? 'Code edited by hand' : 'Code von Hand bearbeitet', (x) {
      x.html = html;
      x.custom = true;
    });
    _loaded = html;
    if (!mounted) return;
    setState(() => _hints = gadgetDesignProblems(html));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Gespeichert als Fassung')} ${a.version}')));
  }

  Future<void> _restore(MiniApp a, int i) async {
    final n = a.versionNo(i);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Fassung')} $n ${tr('zurückholen?')}'),
        content: Text(tr('Die aktuelle Fassung bleibt im Verlauf – du kannst jederzeit wieder zurück. Deine Daten im Interactive bleiben erhalten.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Zurückholen'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.read(context).miniApps.restore(a, i);
    _loaded = a.html;
    _code.text = a.html;
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Fassung')} $n ${tr('ist wieder aktiv')}')));
    }
  }

  void _preview(MiniApp a, String html, String label) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => GadgetPreviewPage(title: '${a.title} · $label', html: html, hosts: a.hosts, data: a.data)));

  Widget _changeTab(MiniApp a, AppColors c) {
    final ideas = isEnglish
        ? ['Bigger numbers', 'More spacing, calmer look', 'Add an undo button', 'Dark board style', 'Show a summary at the top']
        : ['Zahlen größer', 'Mehr Abstand, ruhiger', 'Rückgängig-Knopf dazu', 'Dunkler Tafel-Look', 'Oben eine Zusammenfassung'];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(tr('Name'), style: TextStyle(color: c.muted, fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: TextField(controller: _title, textInputAction: TextInputAction.done)),
        const SizedBox(width: 8),
        TextButton(
            onPressed: () async {
              await AppScope.read(context).miniApps.rename(a, _title.text);
              if (mounted) setState(() {});
            },
            child: Text(tr('Umbenennen'))),
      ]),
      const SizedBox(height: 22),
      Text(tr('Was soll sich ändern?'), style: TextStyle(color: c.muted, fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      TextField(
        controller: _change,
        minLines: 3,
        maxLines: 8,
        decoration: InputDecoration(hintText: a.custom ? tr('z. B. „Die Striche wie mit Kreide auf einer Tafel“') : tr('z. B. „Füg Gewicht in kg hinzu“')),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in ideas)
          ActionChip(
            label: Text(s),
            onPressed: () => setState(() => _change.text = _change.text.trim().isEmpty ? s : '${_change.text.trim()}, ${s[0].toLowerCase()}${s.substring(1)}'),
          ),
      ]),
      const SizedBox(height: 16),
      FilledButton.icon(
        icon: const Icon(Icons.auto_fix_high),
        label: Text(tr('Ändern lassen')),
        onPressed: () {
          final t = _change.text.trim();
          if (t.isEmpty) return;
          requestGadgetChange(context, a, t);
        },
      ),
      const SizedBox(height: 10),
      Text(
        a.custom
            ? tr('Belvin ändert nur die betroffenen Stellen, testet die neue Fassung und speichert sie nur, wenn der Test besteht. Die bisherige Fassung bleibt unter „Fassungen“.')
            : tr('Belvin passt Felder und Auswertung an. Die bisherige Fassung bleibt unter „Fassungen“.'),
        style: TextStyle(color: c.muted, fontSize: 13),
      ),
    ]);
  }

  Widget _codeTab(MiniApp a, AppColors c) {
    if (!a.custom) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr('Dieses Interactive entsteht aus der Belvin-Vorlage (Felder und Liste) – ändern per Satz unter „Ändern“.'),
                  textAlign: TextAlign.center, style: TextStyle(color: c.muted))));
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Row(children: [
          Expanded(
            child: Text('${_code.text.length} ${tr('Zeichen')}${_dirty ? ' · ${tr('nicht gespeichert')}' : ''}',
                style: TextStyle(color: _dirty ? c.amber : c.muted, fontSize: 12)),
          ),
          IconButton(
              tooltip: tr('Kopieren'),
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _code.text));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Code kopiert'))));
              }),
          if (_dirty)
            IconButton(
                tooltip: tr('Änderungen verwerfen'),
                icon: const Icon(Icons.undo, size: 20),
                onPressed: () => setState(() => _code.text = _loaded)),
          TextButton.icon(
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: Text(tr('Vorschau')),
              onPressed: () => _preview(a, _code.text, tr('Vorschau'))),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: _busy || !_dirty ? null : () => _saveCode(a),
            child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr('Testen & speichern')),
          ),
        ]),
      ),
      if (_hints.isNotEmpty)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(10)),
          child: Text('${tr('Design-Tipps')}:\n${_hints.map((h) => '• $h').join('\n')}', style: const TextStyle(fontSize: 12)),
        ),
      Expanded(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(color: c.panel, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(12)),
          child: TextField(
            controller: _code,
            onChanged: (_) => setState(() {}),
            maxLines: null,
            expands: true,
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            style: const TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Menlo', 'Courier'], fontSize: 12.5, height: 1.35),
            decoration: const InputDecoration(border: InputBorder.none, contentPadding: EdgeInsets.all(12), isCollapsed: true),
          ),
        ),
      ),
    ]);
  }

  Widget _versionsTab(MiniApp a, AppColors c) {
    return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
      ListTile(
        leading: CircleAvatar(backgroundColor: c.mintSoft, child: Text('${a.version}', style: TextStyle(color: c.mint, fontWeight: FontWeight.w800))),
        title: Text('${tr('Fassung')} ${a.version} · ${tr('aktuell')}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([_when(a.updated), if ((a.verNote ?? '').isNotEmpty) a.verNote!].join(' · ')),
      ),
      const Divider(height: 1),
      for (var i = a.versions.length - 1; i >= 0; i--)
        ListTile(
          leading: CircleAvatar(backgroundColor: c.raised, child: Text('${a.versionNo(i)}', style: TextStyle(color: c.muted, fontWeight: FontWeight.w700))),
          title: Text('${tr('Fassung')} ${a.versionNo(i)}'),
          subtitle: Text([_when(DateTime.tryParse('${a.versions[i]['at'] ?? ''}')), if (a.versionNote(i).isNotEmpty) a.versionNote(i)].join(' · ')),
          trailing: PopupMenuButton<String>(
            onSelected: (v) {
              final html = '${a.versions[i]['html'] ?? ''}';
              if (v == 'view') _preview(a, html, '${tr('Fassung')} ${a.versionNo(i)}');
              if (v == 'restore') _restore(a, i);
              if (v == 'code') {
                setState(() => _code.text = html);
                _tabs.animateTo(1);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'view', child: Text(tr('Ansehen'))),
              PopupMenuItem(value: 'restore', child: Text(tr('Zurückholen'))),
              if (a.custom) PopupMenuItem(value: 'code', child: Text(tr('Code in den Editor laden'))),
            ],
          ),
          onTap: () => _preview(a, '${a.versions[i]['html'] ?? ''}', '${tr('Fassung')} ${a.versionNo(i)}'),
        ),
      if (a.versions.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text(tr('Noch keine früheren Fassungen.'), style: TextStyle(color: c.muted))),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('${tr('Gespeichert werden die letzten')} ${MiniAppStore.maxVersions} ${tr('Fassungen. Zurückholen legt eine neue Fassung an – nichts geht verloren.')}',
            style: TextStyle(color: c.muted, fontSize: 12)),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).miniApps;
    final c = AppColors.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final a = store.byId(widget.appId);
        if (a == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(tr('Mini-App nicht gefunden'))));
        return PopScope(
            canPop: !_dirty,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop) return;
              final leave = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(tr('Code nicht gespeichert')),
                  content: Text(tr('Deine Änderungen am Code gehen verloren.')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Bleiben'))),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Verwerfen'))),
                  ],
                ),
              );
              if (leave == true && context.mounted) {
                _code.text = _loaded;
                Navigator.of(context).pop();
              }
            },
            child: Scaffold(
              appBar: AppBar(
                title: Text('${a.title} · ${tr('Fassung')} ${a.version}'),
                bottom: TabBar(controller: _tabs, tabs: [
                  Tab(icon: const Icon(Icons.auto_fix_high, size: 20), text: tr('Ändern')),
                  Tab(icon: const Icon(Icons.code, size: 20), text: tr('Code')),
                  Tab(icon: const Icon(Icons.history, size: 20), text: '${tr('Fassungen')} (${a.versions.length + 1})'),
                ]),
              ),
              body: TabBarView(controller: _tabs, children: [_changeTab(a, c), _codeTab(a, c), _versionsTab(a, c)]),
            ),
        );
      },
    );
  }
}

/// Vorschau einer (noch nicht gespeicherten oder früheren) Fassung – mit den aktuellen Daten, speichert aber nichts.
class GadgetPreviewPage extends StatefulWidget {
  const GadgetPreviewPage({super.key, required this.title, required this.html, required this.hosts, required this.data});
  final String title;
  final String html;
  final List<String> hosts;
  final Map<String, dynamic> data;

  @override
  State<GadgetPreviewPage> createState() => _GadgetPreviewPageState();
}

class _GadgetPreviewPageState extends State<GadgetPreviewPage> {
  late final WebViewController _c;
  bool _told = false;

  @override
  void initState() {
    super.initState();
    _c = WebViewController();
    unawaited(_c.setJavaScriptMode(JavaScriptMode.unrestricted).catchError((Object _) {}));
    unawaited(_c.addJavaScriptChannel('JunelsApp', onMessageReceived: (m) async {
      try {
        final j = (jsonDecode(m.message) as Map).cast<String, dynamic>();
        final id = (j['id'] as num?)?.toInt() ?? 0;
        switch (j['op']) {
          case 'load':
            await _c.runJavaScript('Junels._reply($id, ${jsonEncode(widget.data)})');
          case 'pick' || 'confirm':
            await _c.runJavaScript('Junels._reply($id, ${j['op'] == 'confirm' ? 'true' : 'null'})');
          case 'fetch':
            await _c.runJavaScript('Junels._reply($id, {error: "In der Vorschau kein Netz"})');
          case 'save':
            if (!_told && mounted) {
              _told = true;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Vorschau – Änderungen werden nicht gespeichert'))));
            }
        }
      } catch (_) {}
    }).catchError((Object _) {}));
    unawaited(_c
        .setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) {
          final s = Uri.tryParse(r.url)?.scheme ?? '';
          return s == 'about' || s == 'data' ? NavigationDecision.navigate : NavigationDecision.prevent;
        }))
        .catchError((Object _) {}));
    unawaited(_c.loadHtmlString(miniAppDocumentFor(widget.html, miniAppCspForHosts(widget.hosts))).catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.title)), body: WebViewWidget(controller: _c));
}
