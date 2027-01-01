// Belvin-Rechner: einen zweiten Rechner (z. B. Mac mini) als Rechenkraft für die eigenen Geräte nutzen.
// Auf dem Rechner: „Als Rechner bereitstellen“ – auf dem Handy: Code scannen oder eintippen, fertig.

import 'dart:async';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'qr_view.dart';
import 'quick_nav.dart';
import 'scan.dart' show canScanCodes;
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openComputePage(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ComputePage()));

/// QR-Inhalt: junels-rechner:CODE@adresse1,adresse2:port
String computeQr(String code, List<String> addresses, int port) => 'junels-rechner:${ComputeKeys.normalize(code)}@${addresses.join(',')}:$port';

(String code, List<String> addresses)? parseComputeQr(String raw) {
  final m = RegExp(r'^junels-rechner:([A-Z0-9]{8,})@([^:]+)(?::(\d+))?$').firstMatch(raw.trim());
  if (m == null) return null;
  final port = m.group(3) ?? '$computePort';
  return (m.group(1)!, [for (final a in m.group(2)!.split(',')) if (a.isNotEmpty) '$a:$port']);
}

class ComputePage extends StatefulWidget {
  const ComputePage({super.key});
  @override
  State<ComputePage> createState() => _ComputePageState();
}

class _ComputePageState extends State<ComputePage> {
  String? _code;
  List<String> _addresses = const [];
  final _codeIn = TextEditingController();
  final _addrIn = TextEditingController();
  bool _busy = false;
  String? _msg;
  List<(String, int, String)> _found = const [];
  final _status = <String, String>{};
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _tick = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _codeIn.dispose();
    _addrIn.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = AppScope.read(context);
    final a = await ComputeHost.addresses();
    final c = app.settings.computeHost ? await app.computeCode() : null;
    if (!mounted) return;
    setState(() {
      _addresses = a;
      _code = c;
    });
    for (final p in app.providers.where((p) => p.kind == ProviderKind.junels)) {
      unawaited(_test(app, p));
    }
  }

  Future<void> _test(AppController app, ProviderConfig p) async {
    setState(() => _status[p.id] = tr('prüfe …'));
    final key = await app.providerKey(p.id);
    try {
      final i = await computeInfo(p.baseUrl, key ?? '');
      if (mounted) setState(() => _status[p.id] = i.model.isEmpty ? tr('erreichbar · kein Modell geladen') : '${tr('erreichbar')} · ${i.model}');
    } catch (e) {
      if (mounted) setState(() => _status[p.id] = tr('nicht erreichbar'));
    }
  }

  Future<void> _connect(String address, String code) async {
    final app = AppScope.read(context);
    setState(() {
      _busy = true;
      _msg = null;
    });
    final err = await app.connectCompute(address, code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = err ?? tr('Verbunden. Ab jetzt rechnet der Rechner für dieses Gerät.');
    });
    unawaited(_load());
  }

  Future<void> _scan() async {
    final app = AppScope.read(context);
    final c = await app.deviceBridge.scanCode();
    final q = c == null ? null : parseComputeQr(c.value);
    if (q == null) {
      if (c != null && mounted) setState(() => _msg = tr('Das ist kein Belvin-Rechner-Code.'));
      return;
    }
    // die erste erreichbare Adresse nehmen
    for (final a in q.$2) {
      try {
        await computeInfo(a, q.$1);
        await _connect(a, q.$1);
        return;
      } catch (_) {}
    }
    if (mounted) setState(() => _msg = tr('Rechner nicht erreichbar – seid ihr im selben Netz?'));
  }

  Future<void> _search() async {
    final code = ComputeKeys.normalize(_codeIn.text);
    if (code.length < 8) {
      setState(() => _msg = tr('Bitte zuerst den Kopplungscode des Rechners eingeben.'));
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    final f = await discoverComputers(code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _found = f;
      if (f.isEmpty) _msg = tr('Kein Rechner mit diesem Code im Netz gefunden. Adresse von Hand eintragen?');
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final host = app.computeHost;
    final mine = app.providers.where((p) => p.kind == ProviderKind.junels).toList();
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Belvin-Rechner'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        Text(
            tr('Ein zweiter Rechner (z. B. ein Mac mini) rechnet für deine Geräte – mit seinem größeren Modell. Die Verbindung läuft in deinem eigenen Netz, '
                'jede Nachricht ist verschlüsselt. Nichts geht über fremde Dienste.'),
            style: t.bodyMedium?.copyWith(color: c.muted)),
        const SizedBox(height: 18),
        // ---------------- dieses Gerät bereitstellen
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: app.settings.computeHost,
                onChanged: (v) async {
                  await app.setComputeHosting(v);
                  await _load();
                },
                title: Text(tr('Dieses Gerät als Rechner bereitstellen'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(app.engine == null
                    ? tr('Lade zuerst ein Modell – das nutzen dann deine anderen Geräte.')
                    : '${tr('Stellt bereit')}: ${app.loadedModel?.displayName ?? ''}'),
              ),
              if (app.computeHostError != null) Text(app.computeHostError!, style: TextStyle(color: c.red)),
              if (host != null && host.running && _code != null) ...[
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  QrView(computeQr(_code!, _addresses, computePort), size: 150),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('Kopplungscode'), style: t.labelMedium?.copyWith(color: c.muted)),
                      SelectableText(ComputeKeys.show(_code!), style: TextStyle(fontFamily: Ui.mono, fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(tr('Adresse im Netz'), style: t.labelMedium?.copyWith(color: c.muted)),
                      for (final a in _addresses) SelectableText('$a:$computePort', style: TextStyle(fontFamily: Ui.mono, fontSize: 13)),
                      const SizedBox(height: 8),
                      Text(
                          host.requests == 0
                              ? tr('Noch keine Anfragen')
                              : '${host.requests} ${tr('Anfragen')} · ${tr('zuletzt')} ${host.lastClient}',
                          style: t.bodySmall?.copyWith(color: c.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(tr('Am Handy: Belvin-Rechner › „Code scannen“ – oder Code und Adresse eintippen.'), style: t.bodySmall?.copyWith(color: c.muted)),
                TextButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(tr('Neuen Code erzeugen')),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: Text(tr('Neuen Code erzeugen?')),
                        content: Text(tr('Alle gekoppelten Geräte verlieren die Verbindung und müssen neu koppeln.')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
                          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Neu erzeugen'))),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await app.renewComputeCode();
                      await _load();
                    }
                  },
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 18),
        // ---------------- mit einem Rechner verbinden
        Text(tr('Mit einem Rechner verbinden'), style: t.titleMedium),
        const SizedBox(height: 8),
        if (canScanCodes)
          FilledButton.icon(onPressed: _busy ? null : _scan, icon: const Icon(Icons.qr_code_scanner), label: Text(tr('Code am Rechner scannen'))),
        const SizedBox(height: 10),
        TextField(
          controller: _codeIn,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: tr('Kopplungscode'), hintText: 'XXXX-XXXX-XXXX', prefixIcon: const Icon(Icons.key_outlined)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _addrIn,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: tr('Adresse (optional)'), hintText: '192.168.1.20  ·  ${tr('oder VPN-Adresse')}'),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _addrIn.text.trim().isEmpty ? _search() : _connect(_addrIn.text.trim(), _codeIn.text),
            child: Text(_addrIn.text.trim().isEmpty ? tr('Im Netz suchen') : tr('Verbinden')),
          ),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
        if (_msg != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_msg!, style: TextStyle(color: c.amber))),
        for (final f in _found)
          ListTile(
            leading: const Icon(Icons.computer),
            title: Text(f.$3),
            subtitle: Text('${f.$1}:${f.$2}'),
            trailing: FilledButton(onPressed: () => _connect('${f.$1}:${f.$2}', _codeIn.text), child: Text(tr('Verbinden'))),
          ),
        if (mine.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(tr('Gekoppelte Rechner'), style: t.titleMedium),
          for (final p in mine)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.dns_outlined, color: app.settings.onPremId == p.id ? c.mint : c.muted),
              title: Text(p.name),
              subtitle: Text('${p.baseUrl} · ${_status[p.id] ?? ''}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: tr('Prüfen'), icon: const Icon(Icons.refresh), onPressed: () => _test(app, p)),
                IconButton(
                  tooltip: tr('Entkoppeln'),
                  icon: const Icon(Icons.link_off),
                  onPressed: () async {
                    if (!await askDelete(context, p.name, verb: 'Entkoppeln')) return;
                    await app.removeProvider(p.id);
                    if (app.settings.routing == 'onprem' && app.onPremProvider == null) await app.setRouting(routing: 'local');
                  },
                ),
              ]),
            ),
          Text(
              app.settings.routing == 'onprem'
                  ? tr('Chats rechnen auf dem Rechner. Umstellen: KI-Modus über dem Eingabefeld.')
                  : tr('Der Rechner wird genutzt, wenn du im KI-Modus „Eigener Server“ oder „Hybrid“ wählst.'),
              style: t.bodySmall?.copyWith(color: c.muted)),
        ],
        const SizedBox(height: 18),
        Text(
            tr('Unterwegs: Mit einem VPN in dein Heimnetz (z. B. WireGuard in der Fritzbox) erreichst du den Rechner auch von außen – trag dann seine VPN-Adresse ein.'),
            style: t.bodySmall?.copyWith(color: c.faint)),
      ]),
    );
  }
}
