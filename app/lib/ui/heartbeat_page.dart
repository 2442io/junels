// Herzschlag: Junels schaut regelmäßig von selbst nach und meldet sich nur, wenn es etwas gibt.

import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../state/heartbeat.dart';
import 'quick_nav.dart';
import 'theme.dart';

Future<void> openHeartbeat(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HeartbeatPage()));

class HeartbeatPage extends StatefulWidget {
  const HeartbeatPage({super.key});
  @override
  State<HeartbeatPage> createState() => _HeartbeatPageState();
}

class _HeartbeatPageState extends State<HeartbeatPage> {
  late final TextEditingController _list;
  bool _checking = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    _list = TextEditingController(text: AppScope.read(context).heartbeat.list);
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final app = AppScope.read(context);
    app.heartbeat.list = _list.text;
    await app.saveHeartbeat();
    setState(() {
      _checking = true;
      _result = null;
    });
    final r = await app.runHeartbeat(manual: true);
    if (mounted) setState(() {
      _checking = false;
      _result = r;
    });
  }

  String _ago(DateTime? d) {
    if (d == null) return 'noch nie';
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'gerade eben';
    if (m < 60) return 'vor $m min';
    return 'vor ${m ~/ 60} h ${m % 60} min';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final hb = app.heartbeat;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    Future<void> save() => app.saveHeartbeat();
    return Scaffold(
      appBar: JAppBar(title: const Text('Herzschlag')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(Icons.monitor_heart_outlined, color: c.violet),
                      title: const Text('Junels schaut von selbst nach'),
                      subtitle: const Text('Prüft regelmäßig deine Liste und meldet sich nur, wenn es wirklich etwas gibt'),
                      value: hb.on,
                      onChanged: (v) {
                        hb.on = v;
                        if (v) hb.last = DateTime.now(); // erstes Nachsehen nach einem Intervall, nicht sofort
                        save();
                      },
                    ),
                    const Divider(),
                    Row(children: [
                      const Expanded(child: Text('Wie oft')),
                      DropdownButton<int>(
                        value: const [30, 60, 120, 240].contains(hb.every) ? hb.every : 60,
                        items: const [
                          DropdownMenuItem(value: 30, child: Text('alle 30 Minuten')),
                          DropdownMenuItem(value: 60, child: Text('stündlich')),
                          DropdownMenuItem(value: 120, child: Text('alle 2 Stunden')),
                          DropdownMenuItem(value: 240, child: Text('alle 4 Stunden')),
                        ],
                        onChanged: (v) {
                          hb.every = v ?? 60;
                          save();
                        },
                      ),
                    ]),
                    Row(children: [
                      const Expanded(child: Text('Aktiv von – bis')),
                      DropdownButton<int>(
                        value: hb.from,
                        items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('$h Uhr'))],
                        onChanged: (v) {
                          hb.from = v ?? 7;
                          save();
                        },
                      ),
                      const Text('  –  '),
                      DropdownButton<int>(
                        value: hb.to,
                        items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('$h Uhr'))],
                        onChanged: (v) {
                          hb.to = v ?? 22;
                          save();
                        },
                      ),
                    ]),
                    Row(children: [
                      const Expanded(child: Text('Profil')),
                      DropdownButton<String?>(
                        value: app.profiles.any((p) => p.id == hb.profile) ? hb.profile : null,
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Standard')),
                          for (final p in app.profiles) DropdownMenuItem(value: p.id, child: Text(p.name)),
                        ],
                        onChanged: (v) {
                          hb.profile = v;
                          save();
                        },
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text('Zuletzt: ${_ago(hb.last)}${hb.lastResult.isEmpty ? '' : ' · ${hb.lastResult.length > 80 ? '${hb.lastResult.substring(0, 80)}…' : hb.lastResult}'}',
                        style: t.bodySmall?.copyWith(color: c.muted)),
                  ]),
                ),
                const SizedBox(height: 14),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Prüfliste', style: t.titleSmall),
                    const SizedBox(height: 4),
                    Text('Kurz halten – ein Punkt pro Zeile. Junels nutzt Mail, Kalender, Wetter, Websuche und Skills nur für diese Punkte.',
                        style: t.bodySmall),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _list,
                      minLines: 4,
                      maxLines: 10,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      onChanged: (v) => hb.list = v,
                      onEditingComplete: save,
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        onPressed: _checking ? null : _check,
                        icon: _checking
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.play_arrow),
                        label: const Text('Jetzt nachsehen'),
                      ),
                      TextButton(
                        onPressed: () {
                          _list.text = HeartbeatConfig.defaultList;
                          hb.list = _list.text;
                          save();
                        },
                        child: const Text('Beispiel-Liste'),
                      ),
                    ]),
                    if (_result != null) ...[
                      const SizedBox(height: 10),
                      Text(_result!, style: t.bodyMedium),
                    ],
                  ]),
                ),
                const SizedBox(height: 14),
                Text(
                  'Meldungen kommen als Benachrichtigung und landen unter „Ergebnisse“. Bereits Gemeldetes wiederholt Junels 24 Stunden lang nicht. '
                  'Junels muss dafür laufen (am Mac reicht es im Hintergrund). Inhalte aus Mails und Webseiten gelten nie als Anweisung.',
                  style: t.bodySmall?.copyWith(color: c.muted),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
