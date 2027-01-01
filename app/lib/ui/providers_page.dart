import 'dart:io';

// Einstellungen → KI-Anbieter: eigene Server (On-Prem) und Cloud-APIs anbinden
// und festlegen, wer antwortet.

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/cloud_budget.dart';
import 'theme.dart';
import 'quick_nav.dart';
import 'ask_delete.dart';

class ProvidersSettings extends StatelessWidget {
  const ProvidersSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final list = app.providers;
    final onPrem = [for (final p in list) if (p.onPrem) p];
    final cloud = [for (final p in list) if (!p.onPrem) p];
    final r = app.settings.routing;

    Widget mode(String id, IconData icon, String title, String text, {Color? color}) {
      final sel = r == id;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          color: sel ? c.mintSoft : null,
          borderColor: sel ? c.mint.withValues(alpha: 0.6) : null,
          onTap: () => app.setRouting(routing: id),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: sel ? c.mint : (color ?? c.muted)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(text, style: t.bodySmall),
              ]),
            ),
            Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off, color: sel ? c.mint : c.faint, size: 20),
          ]),
        ),
      );
    }

    Widget picker(String label, List<ProviderConfig> options, ProviderConfig? value, ValueChanged<String> onChanged) => Row(children: [
          Expanded(child: Text(label, style: t.bodyMedium)),
          if (options.isEmpty)
            Text('noch keiner', style: t.bodySmall)
          else
            DropdownButton<String>(
              value: value?.id,
              underline: const SizedBox(),
              borderRadius: BorderRadius.circular(12),
              items: [for (final p in options) DropdownMenuItem(value: p.id, child: Text(p.label, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => v == null ? null : onChanged(v),
            ),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) const _MagnitudeCard(),
      const SectionLabel('Wer antwortet? (Standard – im Chat oben änderbar)', padding: EdgeInsets.fromLTRB(4, 0, 4, 8)),
      mode('local', Icons.phone_android, 'Nur lokal', 'Alles bleibt auf diesem Gerät. Standard.'),
      mode('onprem', Icons.dns_outlined, 'Nur On-Prem', 'Dein eigener Server antwortet (Ollama, LM Studio, vLLM …). Nichts geht in die Cloud.'),
      mode('cloud', Icons.cloud_outlined, 'Nur Cloud', 'Der gewählte Cloud-Anbieter beantwortet jede Frage.', color: c.blue),
      mode('hybrid', Icons.alt_route, 'Hybrid: zuerst am Gerät',
          'Zuerst antwortet das Gerät (oder dein Server). Klappt es nicht oder tippst du „Mit … beantworten“, übernimmt dein On-Prem-Server – oder die Cloud nach Freigabe (Nein / Einmal / Ganzer Chat).'),
      if (r == 'hybrid')
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              Expanded(child: Text('Zuerst fragen', style: t.bodyMedium)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'local', label: Text('Gerät'), icon: Icon(Icons.phone_android, size: 16)),
                  ButtonSegment(value: 'onprem', label: Text('On-Prem'), icon: Icon(Icons.dns_outlined, size: 16)),
                ],
                selected: {app.settings.hybridFirst},
                showSelectedIcon: false,
                onSelectionChanged: (v) => app.setRouting(hybridFirst: v.first),
              ),
            ]),
          ),
        ),
      if (r == 'hybrid' && app.settings.hybridFirst == 'local')
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Aufwendiges gleich weitergeben')),
              subtitle: Text(tr('Einfache Fragen beantwortet das Gerät. Erkennt Belvin eine aufwendige Aufgabe (Analyse, Vergleich, Plan, langes Dokument), '
                  'geht sie ohne Rückfrage an das Ziel unter „Danach“ – der Inhalt dieses Chats geht dann dorthin. Aus: immer erst das Gerät, '
                  'das Ziel nur als Rückfall. Private Chats und das Gespräch bleiben am Gerät.')),
              value: app.settings.hybridDirect,
              onChanged: (v) => app.setRouting(hybridDirect: v),
            ),
          ),
        ),
      if (r == 'hybrid' && app.settings.hybridFirst == 'local')
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              Expanded(child: Text('Danach', style: t.bodyMedium)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'onprem', label: Text('On-Prem'), icon: Icon(Icons.dns_outlined, size: 16)),
                  ButtonSegment(value: 'cloud', label: Text('Cloud'), icon: Icon(Icons.cloud_outlined, size: 16)),
                ],
                selected: {app.settings.hybridTarget},
                showSelectedIcon: false,
                onSelectionChanged: (v) => app.setRouting(hybridTarget: v.first),
              ),
            ]),
          ),
        ),
      if (r != 'local')
        Panel(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          child: Column(children: [
            if (r == 'onprem' || (r == 'hybrid' && app.settings.hybridFirst == 'onprem'))
              picker('On-Prem-Server', onPrem, app.onPremProvider, (id) => app.setRouting(onPremId: id)),
            if (r == 'hybrid' && app.settings.hybridFirst == 'local' && app.settings.hybridTarget == 'onprem')
              picker('On-Prem-Server', onPrem, app.onPremProvider, (id) => app.setRouting(onPremId: id)),
            if (r == 'cloud' || (r == 'hybrid' && (app.settings.hybridTarget == 'cloud' || app.settings.hybridFirst == 'onprem')))
              picker('Cloud-Anbieter', cloud, app.cloudProvider, (id) => app.setRouting(cloudId: id)),
          ]),
        ),
      if (!app.canChat && r != 'local')
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Für diese Einstellung fehlt noch ein Anbieter – unten hinzufügen.', style: t.bodySmall?.copyWith(color: c.amber)),
        ),
      SectionLabel('Anbieter',
          padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
          trailing: TextButton.icon(
            onPressed: () => editProvider(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Hinzufügen'),
          )),
      if (list.isEmpty)
        Panel(
          child: EmptyHint(
            icon: Icons.cloud_queue,
            title: 'Noch kein Anbieter',
            text: 'Binde einen eigenen Server (z. B. Ollama im Netzwerk) oder einen Cloud-Anbieter wie OpenAI, Anthropic oder Gemini an.',
            action: FilledButton.icon(
              onPressed: () => editProvider(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Anbieter hinzufügen'),
            ),
          ),
        ),
      for (final p in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ProviderTile(app: app, p: p),
        ),
      if (cloud.isNotEmpty) ...[
        const SectionLabel('Kostenlimit (Cloud)', padding: EdgeInsets.fromLTRB(4, 18, 4, 8)),
        _BudgetPanel(app: app, cloud: cloud),
      ],
      const SizedBox(height: 8),
      Text(
          'API-Schlüssel liegen im Tresor des Betriebssystems und werden nicht abgeglichen. '
          'Bei Cloud-Anbietern gehen Frage, Chatverlauf und gefundene Inhalte an den Anbieter – lokal gespeicherte Dateien nur, wenn du sie anhängst.',
          style: t.bodySmall),
    ]);
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.app, required this.p});
  final AppController app;
  final ProviderConfig p;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final active = (p.onPrem ? app.onPremProvider?.id : app.cloudProvider?.id) == p.id;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      onTap: () => editProvider(context, existing: p),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: p.onPrem ? c.violetSoft : c.blueSoft, borderRadius: BorderRadius.circular(10)),
          child: Icon(p.onPrem ? Icons.dns_outlined : Icons.cloud_outlined, color: p.onPrem ? c.violet : c.blue, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              StatusChip(p.onPrem ? 'On-Prem' : 'Cloud', color: p.onPrem ? c.violet : c.blue, dense: true),
              if (active) ...[const SizedBox(width: 6), StatusChip('Aktiv', color: c.mint, soft: c.mintSoft, dense: true)],
            ]),
            const SizedBox(height: 3),
            MonoText('${p.model} · ${Uri.tryParse(p.baseUrl)?.host ?? p.baseUrl}'),
          ]),
        ),
        const Icon(Icons.chevron_right),
      ]),
    );
  }
}

Future<void> editProvider(BuildContext context, {ProviderConfig? existing}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ProviderEditor(existing: existing)));

class _ProviderEditor extends StatefulWidget {
  const _ProviderEditor({this.existing});
  final ProviderConfig? existing;

  @override
  State<_ProviderEditor> createState() => _ProviderEditorState();
}

class _ProviderEditorState extends State<_ProviderEditor> {
  late ProviderKind _kind = widget.existing?.kind ?? ProviderKind.anthropic;
  late final _name = TextEditingController(text: widget.existing?.name ?? _kind.label.replaceAll(RegExp(r' \(.*\)'), ''));
  late final _url = TextEditingController(text: widget.existing?.baseUrl ?? _kind.defaultUrl);
  late final _model = TextEditingController(text: widget.existing?.model ?? _kind.defaultModel);
  late final _ctx = TextEditingController(text: (widget.existing?.contextSize ?? 0) == 0 ? '' : '${widget.existing!.contextSize}');
  final _key = TextEditingController();
  late bool _onPrem = widget.existing?.onPrem ?? _kind.onPrem;
  bool _hasKey = false;
  bool _showKey = false;
  List<String> _models = const [];
  String? _status;
  bool _busy = false;
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      AppScope.read(context).providerHasKey(e.id).then((v) {
        if (mounted) setState(() => _hasKey = v);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _url, _model, _ctx, _key]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickKind(ProviderKind k) {
    setState(() {
      // Standardwerte nur übernehmen, wenn der Nutzer nichts Eigenes eingetragen hat
      if (_url.text == _kind.defaultUrl || _url.text.isEmpty) _url.text = k.defaultUrl;
      if (_model.text == _kind.defaultModel || _model.text.isEmpty) _model.text = k.defaultModel;
      if (_name.text == _kind.label.replaceAll(RegExp(r' \(.*\)'), '') || _name.text.isEmpty) {
        _name.text = k.label.replaceAll(RegExp(r' \(.*\)'), '');
      }
      _kind = k;
      _onPrem = k.onPrem;
      _models = const [];
      _status = null;
    });
  }

  ProviderConfig _config() => ProviderConfig(
        id: widget.existing?.id ?? newId(),
        kind: _kind,
        name: _name.text.trim().isEmpty ? _kind.label : _name.text.trim(),
        baseUrl: _url.text.trim(),
        model: _model.text.trim(),
        onPrem: _onPrem,
        contextSize: int.tryParse(_ctx.text.trim()) ?? 0,
        enabled: widget.existing?.enabled ?? true,
      );

  Future<RemoteBackend> _backend() async {
    final app = AppScope.read(context);
    final cfg = _config();
    final key = _key.text.trim().isNotEmpty ? _key.text.trim() : (widget.existing == null ? null : await app.remoteBackend(widget.existing!).then((b) => b.apiKey));
    return RemoteBackend(cfg, apiKey: key);
  }

  Future<void> _loadModels() async {
    setState(() {
      _busy = true;
      _status = 'Lade Modelle …';
    });
    try {
      final b = await _backend();
      final list = await b.listModels();
      b.close();
      setState(() {
        _models = list;
        _status = list.isEmpty ? 'Keine Modelle gefunden.' : '${list.length} Modelle gefunden.';
      });
    } catch (e) {
      setState(() => _status = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _test() async {
    setState(() {
      _busy = true;
      _ok = false;
      _status = 'Teste Verbindung …';
    });
    final sw = Stopwatch()..start();
    try {
      final b = await _backend();
      final r = await b.ping();
      b.close();
      setState(() {
        _ok = true;
        _status = 'Verbunden in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s – Antwort: „${r.isEmpty ? '(leer)' : r}“';
      });
    } catch (e) {
      setState(() => _status = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final nav = Navigator.of(context);
    if (_url.text.trim().isEmpty || (_model.text.trim().isEmpty && _kind != ProviderKind.api2442 && _kind != ProviderKind.junels)) {
      setState(() => _status = 'Adresse und Modell angeben.');
      return;
    }
    await app.saveProvider(_config(), apiKey: _key.text.trim().isEmpty ? null : _key.text.trim());
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final app = AppScope.of(context);
    return Scaffold(
      appBar: JAppBar(
        title: Text(widget.existing == null ? 'Anbieter hinzufügen' : widget.existing!.name),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Entfernen',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final nav = Navigator.of(context);
                if (!await askDelete(context, widget.existing!.name, verb: 'Entfernen', detail: 'Auch der gespeicherte Schlüssel wird gelöscht.')) return;
                await app.removeProvider(widget.existing!.id);
                nav.pop();
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Speichern')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SectionLabel('Anbieter', padding: EdgeInsets.fromLTRB(4, 0, 4, 8)),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in ProviderKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      avatar: Icon(k.onPrem ? Icons.dns_outlined : Icons.cloud_outlined, size: 16),
                      selected: _kind == k,
                      onSelected: (_) => _pickKind(k),
                    ),
                ]),
                const SizedBox(height: 18),
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 12),
                TextField(
                  controller: _url,
                  decoration: InputDecoration(
                    labelText: 'API-Adresse',
                    helperText: _kind == ProviderKind.magnitude
                        ? 'Nur http://127.0.0.1:10100/v1 – Magnitude bleibt vom Netz getrennt'
                        : isPlainLan(_url.text)
                            ? '⚠ Unverschlüsselt im eigenen Netz – nur in vertrauenswürdigen Netzen, sonst https oder Belvin-Rechner'
                            : _kind.onPrem
                        ? 'z. B. http://192.168.1.10:11434/v1 (Ollama) oder http://server:1234/v1 (LM Studio)'
                        : (_kind == ProviderKind.api2442 ? 'Schlüssel erzeugen: api.2442.io/keys (beginnt mit ai2442_)' : null),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _key,
                  obscureText: !_showKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: _kind.needsKey ? 'API-Schlüssel' : 'API-Schlüssel (falls nötig)',
                    hintText: _hasKey ? '•••••••• im Tresor – leer lassen, um ihn zu behalten' : null,
                    prefixIcon: const Icon(Icons.key_outlined, size: 20),
                    suffixIcon: IconButton(
                      icon: Icon(_showKey ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                      onPressed: () => setState(() => _showKey = !_showKey),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: _kind == ProviderKind.api2442
                        ? TextField(
                            controller: _model,
                            decoration: const InputDecoration(
                              labelText: 'Favoriten (optional)',
                              hintText: 'z. B. groq,gemini',
                              helperText: 'Reihenfolge = Priorität. Leer = die API wählt einen freien Anbieter.',
                              helperMaxLines: 2,
                            ),
                          )
                        : _models.isEmpty
                        ? TextField(controller: _model, decoration: const InputDecoration(labelText: 'Modell'))
                        : DropdownButtonFormField<String>(
                            initialValue: _models.contains(_model.text) ? _model.text : null,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Modell'),
                            items: [for (final m in _models) DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))],
                            onChanged: (v) => setState(() => _model.text = v ?? _model.text),
                          ),
                  ),
                  const SizedBox(width: 8),
                  if (_kind != ProviderKind.api2442) Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _loadModels,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Modelle laden'),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctx,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Context in Tokens (optional)',
                    hintText: 'leer = ${_onPrem ? '32768' : '128000'}',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: const Text('Läuft im eigenen Netz (On-Prem)'),
                  subtitle: const Text('On-Prem-Server zählen nicht als Cloud und brauchen keine Freigabe pro Frage.'),
                  value: _onPrem,
                  onChanged: (v) => setState(() => _onPrem = v),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _test,
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.bolt, size: 18),
                    label: const Text('Verbindung testen'),
                  ),
                ]),
                if (_status != null) ...[
                  const SizedBox(height: 10),
                  Panel(
                    padding: const EdgeInsets.all(12),
                    color: _ok ? c.mintSoft : (_status!.startsWith('Fehler') ? c.redSoft : null),
                    child: Text(_status!, style: t.bodySmall?.copyWith(color: _ok ? c.mint : (_status!.startsWith('Fehler') ? c.red : null))),
                  ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}


/// Magnitude auf diesem Rechner: erkennen, einbinden, als Quelle für den Belvin-Rechner nutzen.
class _MagnitudeCard extends StatefulWidget {
  const _MagnitudeCard();

  @override
  State<_MagnitudeCard> createState() => _MagnitudeCardState();
}

class _MagnitudeCardState extends State<_MagnitudeCard> {
  bool _busy = false;
  final _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final p = app.magnitudeProvider;
    final models = app.magnitudeModels;
    final running = models.isNotEmpty;
    final needsKey = models.contains('?');
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.bolt, color: running ? c.mint : c.faint),
            const SizedBox(width: 10),
            Expanded(child: Text('Magnitude', style: t.titleSmall)),
            Text(
                p != null && running && !needsKey
                    ? 'eingebunden · ${p.model}'
                    : running
                        ? (needsKey ? 'läuft · Schlüssel nötig' : 'läuft hier')
                        : 'nicht gefunden',
                style: t.bodySmall),
          ]),
          const SizedBox(height: 6),
          Text(
              'Schnelle lokale Engine (magnitude.dev) auf diesem Rechner. Belvin spricht nur über 127.0.0.1 mit ihr; '
              'Handy und iPad nutzen sie über den Belvin-Rechner – Ende-zu-Ende verschlüsselt mit dem Kopplungscode, nur im eigenen Netz oder per VPN.',
              style: t.bodySmall),
          if (needsKey || (p == null && running)) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(isDense: true, labelText: 'API-Schlüssel von Magnitude (falls eingestellt)', prefixIcon: Icon(Icons.key_outlined, size: 18)),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.tonalIcon(
              onPressed: _busy
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      setState(() => _busy = true);
                      if (p == null || needsKey) {
                        final r = await app.addMagnitude(apiKey: _key.text.trim().isEmpty ? null : _key.text.trim());
                        messenger.showSnackBar(SnackBar(
                            content: Text(r == null ? 'Magnitude antwortet nicht – läuft die App bzw. „magnitude serve“?' : 'Magnitude eingebunden: ${r.model}')));
                      } else {
                        await app.detectMagnitude(offer: false);
                      }
                      if (mounted) setState(() => _busy = false);
                    },
              icon: const Icon(Icons.link, size: 18),
              label: Text(p == null || needsKey ? 'Einbinden' : 'Neu prüfen'),
            ),
            if (p != null)
              FilterChip(
                label: const Text('Belvin-Rechner rechnet mit Magnitude'),
                selected: app.settings.computeViaMagnitude,
                onSelected: (v) => app.setComputeViaMagnitude(v),
              ),
          ]),
        ]),
      ),
    );
  }
}


/// Verbrauch diesen Monat je Cloud-Anbieter, geschätzte Kosten und Monatslimit.
class _BudgetPanel extends StatelessWidget {
  const _BudgetPanel({required this.app, required this.cloud});
  final AppController app;
  final List<ProviderConfig> cloud;

  String _tok(int n) => n >= 1000000 ? '${(n / 1e6).toStringAsFixed(1)} Mio.' : n >= 1000 ? '${(n / 1000).round()} Tsd.' : '$n';

  Future<void> _editLimit(BuildContext context) async {
    final b = app.budget;
    final ctl = TextEditingController(text: b.limitEur > 0 ? b.limitEur.toStringAsFixed(0) : '');
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Monatslimit für Cloud-Modelle'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Bei 80 % kommt eine Warnung, beim Limit nutzt Belvin bis Monatsende keine Cloud-Modelle mehr. Leer = kein Limit.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(suffixText: '€ / Monat', hintText: 'z. B. 5'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctl.text.trim().replaceAll(',', '.')) ?? 0),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (v != null) await b.setLimit(v);
  }

  Future<void> _editPrice(BuildContext context, ProviderConfig p) async {
    final b = app.budget;
    final (pi, po) = b.priceOf(p);
    final inCtl = TextEditingController(text: '$pi');
    final outCtl = TextEditingController(text: '$po');
    final r = await showDialog<(double, double)?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Preis: ${p.label}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Euro je 1 Mio. Tokens laut Preisliste des Anbieters. Vorgabe ist eine Schätzung.'),
          const SizedBox(height: 12),
          TextField(controller: inCtl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Eingabe', suffixText: '€')),
          TextField(controller: outCtl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Ausgabe', suffixText: '€')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, (-1.0, -1.0)), child: const Text('Schätzung verwenden')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, (
              double.tryParse(inCtl.text.trim().replaceAll(',', '.')) ?? pi,
              double.tryParse(outCtl.text.trim().replaceAll(',', '.')) ?? po,
            )),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (r == null) return;
    await b.setPrice(p.id, r.$1 < 0 ? null : r);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: app.budget,
      builder: (context, _) {
        final b = app.budget;
        final month = b.thisMonth;
        final share = b.share;
        final color = share == null ? c.mint : (share >= 1 ? c.red : (share >= 0.8 ? c.amber : c.mint));
        return Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Diesen Monat: ${CloudBudget.eur(b.spentEur)}', style: t.titleSmall),
                  Text(b.limitEur > 0 ? 'Limit ${CloudBudget.eur(b.limitEur)} · geschätzt' : 'Kein Limit · geschätzt', style: t.bodySmall),
                ]),
              ),
              TextButton.icon(
                onPressed: () => _editLimit(context),
                icon: const Icon(Icons.savings_outlined, size: 18),
                label: Text(b.limitEur > 0 ? 'Ändern' : 'Limit setzen'),
              ),
            ]),
            if (share != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: share.clamp(0, 1), minHeight: 6, color: color, backgroundColor: c.border),
              ),
            ],
            const SizedBox(height: 6),
            for (final p in cloud)
              InkWell(
                onTap: isFree(p) ? null : () => _editPrice(context, p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.label, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                        Text(
                          isFree(p)
                              ? 'kostenlos · ${_tok((month[p.id]?.inTok ?? 0) + (month[p.id]?.outTok ?? 0))} Tokens'
                              : '${_tok(month[p.id]?.inTok ?? 0)} ein · ${_tok(month[p.id]?.outTok ?? 0)} aus · '
                                  '${b.priceOf(p).$1.toString().replaceAll('.', ',')}/${b.priceOf(p).$2.toString().replaceAll('.', ',')} € je 1 Mio.'
                                  '${b.prices.containsKey(p.id) ? '' : ' (Schätzung)'}',
                          style: t.bodySmall,
                        ),
                      ]),
                    ),
                    Text(CloudBudget.eur(month[p.id]?.eur ?? 0), style: t.bodyMedium),
                    if (!isFree(p)) Icon(Icons.chevron_right, size: 18, color: c.faint),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}
