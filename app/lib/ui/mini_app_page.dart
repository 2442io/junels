// Ansicht einer Mini-App: eigene, abgeschottete WebView (getrennt vom Browser mit seinen Anmeldungen) –
// kein Netz, keine Navigation nach außen; Daten nur über die Brücke Junels.load / Junels.save.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/mini_apps.dart';
import '../state/voice_service.dart' show appLog;
import 'markdown_lite.dart' show openExternalLink;
import 'gadget_edit_page.dart';
import 'theme.dart';

Future<void> openMiniApp(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MiniAppPage(appId: id)));

class MiniAppPage extends StatefulWidget {
  const MiniAppPage({super.key, required this.appId});
  final String appId;

  @override
  State<MiniAppPage> createState() => _MiniAppPageState();
}

class _MiniAppPageState extends State<MiniAppPage> {
  WebViewController? _c;
  MiniAppStore? _store;
  int _rev = -1;
  bool _blocked = false;

  MiniApp? get _app => _store?.byId(widget.appId);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store != null) return;
    _store = AppScope.read(context).miniApps..addListener(_changed);
    _c = _create();
    _reload();
  }

  @override
  void dispose() {
    _store?.removeListener(_changed);
    super.dispose();
  }

  /// Änderung von außen (Junels hat eingetragen, neue Fassung) → neu laden
  void _changed() {
    final a = _app;
    if (!mounted) return;
    if (a == null) {
      Navigator.of(context).maybePop();
      return;
    }
    if (a.rev != _rev) _reload();
    setState(() {});
  }

  void _reload() {
    final a = _app;
    if (a == null) return;
    _rev = a.rev;
    unawaited(_c!.loadHtmlString(miniAppDocument(a)).catchError((Object _) {}));
  }

  WebViewController _create() {
    final c = WebViewController();
    unawaited(c.setJavaScriptMode(JavaScriptMode.unrestricted).catchError((Object _) {}));
    unawaited(c.addJavaScriptChannel('JunelsApp', onMessageReceived: (m) async {
      final a = _app;
      if (a == null) return;
      try {
        final j = (jsonDecode(m.message) as Map).cast<String, dynamic>();
        if (j['op'] == 'load') {
          final id = (j['id'] as num?)?.toInt() ?? 0;
          await c.runJavaScript('Junels._reply($id, ${jsonEncode(a.data)})');
        } else if (j['op'] == 'fetch') {
          final id = (j['id'] as num?)?.toInt() ?? 0;
          final r = await miniAppFetch(a, j, log: (l) => appLog('Mini-App', l));
          await c.runJavaScript('Junels._reply($id, ${jsonEncode(r)})');
        } else if (j['op'] == 'pick') {
          // Datei wählen und als Text an die Seite geben (z. B. GPX)
          final id = (j['id'] as num?)?.toInt() ?? 0;
          Object? out;
          try {
            final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
            final f = r?.files.firstOrNull;
            if (f != null) {
              final bytes = f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
              if (bytes != null && bytes.length <= 10 * 1024 * 1024) {
                out = {'name': f.name, 'text': utf8.decode(bytes, allowMalformed: true)};
              } else if (bytes != null && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Datei zu groß (max. 10 MB)'))));
              }
            }
          } catch (e) {
            appLog('Mini-App', 'Datei wählen: $e', error: true);
          }
          await c.runJavaScript('Junels._reply($id, ${jsonEncode(out)})');
        } else if (j['op'] == 'confirm') {
          final id = (j['id'] as num?)?.toInt() ?? 0;
          var ok = false;
          if (mounted) {
            ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    content: Text('${j['text'] ?? ''}'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nein'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Ja'))),
                    ],
                  ),
                ) ??
                false;
          }
          await c.runJavaScript('Junels._reply($id, $ok)');
        } else if (j['op'] == 'open') {
          final url = '${j['url'] ?? ''}';
          if (mounted) await openExternalLink(context, url);
        } else if (j['op'] == 'save') {
          final ok = await _store!.setData(a, j['data']);
          if (!ok && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Zu viele Daten – nicht gespeichert'))));
          }
        }
      } catch (_) {}
    }).catchError((Object _) {}));
    unawaited(c.setNavigationDelegate(NavigationDelegate(
      // Nur die eigene Seite – kein Wechsel ins Netz, keine App-Links
      onNavigationRequest: (r) {
        final s = Uri.tryParse(r.url)?.scheme ?? '';
        if (s == 'about' || s == 'data') return NavigationDecision.navigate;
        if (mounted) setState(() => _blocked = true);
        return NavigationDecision.prevent;
      },
    )).catchError((Object _) {}));
    return c;
  }

  /// Freigegebene Adressen ansehen und entziehen
  Future<void> _net(MiniApp a) async {
    await showSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListenableBuilder(
          listenable: _store!,
          builder: (ctx, _) => ListView(shrinkWrap: true, children: [
            ListTile(
              title: Text(tr('Internet-Zugriff')),
              subtitle: Text(tr('Nur über Junels, nur https, nur diese Adressen. Jeder Abruf steht im Protokoll.')),
            ),
            for (final h in a.hosts)
              ListTile(
                leading: const Icon(Icons.public),
                title: Text(h),
                trailing: TextButton(onPressed: () => _store!.revokeHost(a, h), child: Text(tr('Entziehen'))),
              ),
            if (a.hosts.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr('Keine Adresse freigegeben – die App ist offline.'))),
          ]),
        ),
      ),
    );
  }

  Future<void> _delete(MiniApp a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Mini-App löschen?')),
        content: Text('„${a.title}“ ${tr('und alle Einträge werden gelöscht. Das lässt sich nicht rückgängig machen.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
        ],
      ),
    );
    if (ok == true) await _store!.remove(a);
  }

  @override
  Widget build(BuildContext context) {
    final a = _app;
    final c = AppColors.of(context);
    if (a == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(tr('Mini-App nicht gefunden'))));
    return Scaffold(
      appBar: AppBar(
        title: Text(a.title),
        actions: [
          IconButton(tooltip: tr('Bearbeiten'), icon: const Icon(Icons.edit_outlined), onPressed: () => openGadgetEdit(context, a.id)),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'versions') openGadgetEdit(context, a.id, tab: 2);
              if (v == 'code') openGadgetEdit(context, a.id, tab: 1);
              if (v == 'net') _net(a);
              if (v == 'reload') _reload();
              if (v == 'delete') _delete(a);
            },
            itemBuilder: (_) => [
              if (a.custom) PopupMenuItem(value: 'code', child: Text(tr('Code bearbeiten'))),
              PopupMenuItem(value: 'versions', child: Text('${tr('Fassungen')} (${a.versions.length + 1})')),
              PopupMenuItem(value: 'reload', child: Text(tr('Neu laden'))),
              if (a.custom) PopupMenuItem(value: 'net', child: Text('${tr('Internet-Zugriff')} (${a.hosts.length})')),
              PopupMenuItem(value: 'delete', child: Text(tr('Löschen'))),
            ],
          ),
        ],
      ),
      body: Column(children: [
        if (_blocked)
          MaterialBanner(
            backgroundColor: c.panel,
            leading: Icon(Icons.shield_outlined, color: c.amber),
            content: Text(tr('Die Mini-App wollte eine Seite im Netz öffnen – Mini-Apps bleiben offline.')),
            actions: [TextButton(onPressed: () => setState(() => _blocked = false), child: Text(tr('OK')))],
          ),
        // Die App möchte ins Internet – nur diese Adressen, erst nach Freigabe
        if (a.wantedHosts.isNotEmpty)
          MaterialBanner(
            backgroundColor: c.panel,
            leading: Icon(Icons.public, color: c.amber),
            content: Text('„${a.title}“ ${tr('möchte Daten abfragen bei')}: ${a.wantedHosts.join(', ')}. '
                '${tr('Gesendet wird nur, was die App dort abfragt – nicht deine Einträge aus anderen Apps oder Junels-Daten. Andere Adressen bleiben gesperrt.')}'),
            actions: [
              TextButton(onPressed: () => _store!.denyHosts(a), child: Text(tr('Nein'))),
              FilledButton(onPressed: () => _store!.allowHosts(a), child: Text(tr('Erlauben'))),
            ],
          ),
        Expanded(child: WebViewWidget(controller: _c!)),
      ]),
    );
  }
}
