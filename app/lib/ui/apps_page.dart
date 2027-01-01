// Freigabeliste: Welche Apps darf Belvin öffnen und steuern?

import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n.dart';

import '../state/app_control.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import 'theme.dart';
import 'quick_nav.dart';
import 'ask_delete.dart';

Future<void> openAppsPage(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AppsPage()));

class AppsPage extends StatefulWidget {
  const AppsPage({super.key});
  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  Future<void> _add() async {
    final app = AppScope.read(context);
    List<(String, String)> installed;
    try {
      installed = await app.deviceBridge.listApps();
    } catch (_) {
      installed = const [];
    }
    if (!mounted) return;
    final have = app.allowedApps.map((a) => a.id).toSet();
    final filter = TextEditingController();
    final picked = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = filter.text.toLowerCase();
          final list = installed.where((a) => !have.contains(a.$2) && (q.isEmpty || a.$1.toLowerCase().contains(q))).toList();
          return AlertDialog(
            title: const Text('App freigeben'),
            content: SizedBox(
              width: 420,
              height: 420,
              child: Column(children: [
                TextField(
                  controller: filter,
                  autofocus: true,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'z. B. Spotify'),
                  onChanged: (_) => setS(() {}),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: installed.isEmpty
                      ? const Center(child: Text('Keine Apps gefunden.'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) => ListTile(
                            dense: true,
                            title: Text(list[i].$1),
                            subtitle: Text(list[i].$2, style: const TextStyle(fontSize: 11)),
                            trailing: sensitiveApp('${list[i].$1} ${list[i].$2}') ? const Icon(Icons.shield_outlined, size: 18) : null,
                            onTap: () => Navigator.pop(ctx, list[i]),
                          ),
                        ),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen'))],
          );
        },
      ),
    );
    filter.dispose();
    if (picked == null) return;
    final a = AllowedApp(name: picked.$1, id: picked.$2);
    // Musik-/Video-Apps: Suchen gleich erlauben; Bank/Shop nie
    a.links = !a.sensitive && searchLinkFor(a.id, 'x', android: true) != null;
    await app.saveAllowedApps([...app.allowedApps, a]);
  }

  /// Belvin Helfer starten und die Mac-Freigaben anfragen.
  Future<void> _setupComputer() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final p = await app.computerHelper.permissions(ask: true, screen: true);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.mouse_outlined),
          title: const Text('Bildschirm bedienen einrichten'),
          content: Text(
            'Das übernimmt der „Belvin Helfer“ – ein kleines Programm in Belvin. Er braucht in '
            'Systemeinstellungen → Datenschutz & Sicherheit zwei Freigaben:\n\n'
            '${p.accessibility ? '✓' : '○'} Bedienungshilfen (klicken und tippen)\n'
            '${p.screen ? '✓' : '○'} Bildschirmaufnahme (nur für Bildschirmfotos)\n\n'
            'Beides kannst du dort jederzeit wieder entziehen. Während Belvin steuert, siehst du oben einen Hinweis; '
            'Esc bricht sofort ab.',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Belvin Helfer: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final list = app.allowedApps;
    Future<void> save() => app.saveAllowedApps(list);
    return Scaffold(
      appBar: JAppBar(title: const Text('Apps steuern')),
      // rechts unten sitzt der Schnellmenü-Knopf
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: PageFab(onPressed: _add, icon: Icons.add, label: tr('App freigeben')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                  'Belvin darf nur Apps aus dieser Liste öffnen. Möglich sind: App öffnen, Wiedergabe steuern '
                  '(Abspielen, Pause, nächster/vorheriger Titel) und – wenn erlaubt – eine Suche in der App öffnen. '
                  'Sag z. B. „Spiel Musik auf Spotify“, „Pause“ oder „Such auf Spotify nach Jazz“.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: 10),
                Panel(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.shield_outlined, color: c.mint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Immer geschützt: Belvin tippt nichts in fremden Apps, kann nichts kaufen, bestellen, abonnieren oder bezahlen. '
                        'Suchen mit Kauf-/Zahlungsbezug werden abgelehnt. Bank-, Bezahl- und Shopping-Apps lassen sich nur öffnen. '
                        'Alles läuft lokal auf diesem Gerät.',
                        style: t.bodySmall,
                      ),
                    ),
                  ]),
                ),
                if (Platform.isMacOS) ...[const SizedBox(height: 10), const _HelperPanel()],
                const SizedBox(height: 16),
                if (list.isEmpty)
                  const Panel(child: EmptyHint(icon: Icons.apps, title: 'Noch keine App freigegeben', text: 'Tippe auf „App freigeben“, z. B. für Spotify.')),
                for (final a in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Panel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Flexible(child: Text(a.name, style: t.titleSmall, overflow: TextOverflow.ellipsis)),
                                if (a.sensitive) ...[
                                  const SizedBox(width: 8),
                                  StatusChip('nur öffnen', color: c.amber, soft: c.amberSoft, dense: true),
                                ],
                              ]),
                              MonoText(a.id, size: 11),
                            ]),
                          ),
                          IconButton(
                            tooltip: 'Entfernen',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await askDelete(context, a.name, verb: 'Entfernen', detail: 'Belvin darf diese App dann nicht mehr öffnen oder bedienen.')) app.saveAllowedApps([for (final x in list) if (x.id != a.id) x]);
                            },
                          ),
                        ]),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Suchen in der App öffnen'),
                          subtitle: Text(a.sensitive
                              ? 'Bei Bank/Shop/Zahlung gesperrt'
                              : (searchLinkFor(a.id, 'x', android: true) == null ? 'Für diese App nicht verfügbar' : 'z. B. „Such nach Jazz“')),
                          value: a.links && !a.sensitive,
                          onChanged: a.sensitive || searchLinkFor(a.id, 'x', android: true) == null
                              ? null
                              : (v) {
                                  a.links = v;
                                  save();
                                },
                        ),
                        if (Platform.isMacOS)
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Bildschirm bedienen (Beta)'),
                            subtitle: Text(a.sensitive
                                ? 'Bei Bank/Shop/Zahlung gesperrt'
                                : 'Belvin liest das Fenster, klickt und tippt – nie Passwörter, Senden/Kaufen/Löschen nur nach Rückfrage'),
                            value: a.computer && !a.sensitive,
                            onChanged: a.sensitive
                                ? null
                                : (v) async {
                                    a.computer = v;
                                    await save();
                                    if (v && context.mounted) await _setupComputer();
                                  },
                          ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Vor jeder Aktion fragen'),
                          subtitle: const Text('Belvin zeigt eine Karte mit „Ausführen“'),
                          value: a.confirm,
                          onChanged: (v) {
                            a.confirm = v;
                            save();
                          },
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Auch in Prozessen & geplanten Aufgaben'),
                          subtitle: const Text('Sonst nur, wenn du selbst im Chat oder Gespräch bist'),
                          value: a.inAutomation,
                          onChanged: (v) {
                            a.inAutomation = v;
                            save();
                          },
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mac: Belvin Helfer (für „Bildschirm bedienen“) – Status, starten, Freigaben.
class _HelperPanel extends StatefulWidget {
  const _HelperPanel();
  @override
  State<_HelperPanel> createState() => _HelperPanelState();
}

class _HelperPanelState extends State<_HelperPanel> {
  bool? _running;
  bool _ax = false, _screen = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final h = AppScope.read(context).computerHelper;
    final r = await h.running;
    var ax = false, sc = false;
    if (r) {
      try {
        final p = await h.permissions();
        ax = p.accessibility;
        sc = p.screen;
      } catch (_) {}
    }
    if (mounted) setState(() {
      _running = r;
      _ax = ax;
      _screen = sc;
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final h = AppScope.read(context).computerHelper;
      // läuft er schon: neu starten, sonst sieht er eine frische Bildschirmaufnahme nicht
      if (await h.running) {
        await h.restart();
      } else {
        await h.start();
      }
      await h.permissions(ask: true, screen: true);
    } catch (e) {
      _error = '$e';
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    Widget row(bool ok, String label) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: ok ? c.mint : c.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: t.bodySmall)),
          ]),
        );
    final running = _running ?? false;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.mouse_outlined, color: c.violet),
          const SizedBox(width: 10),
          Expanded(child: Text('Mac bedienen (Beta) – Belvin Helfer', style: t.titleSmall)),
          if (_running != null)
            StatusChip(running ? 'läuft' : 'aus', color: running ? c.mint : c.muted, soft: running ? c.mintSoft : c.raised, dense: true),
        ]),
        const SizedBox(height: 6),
        Text(
          'Damit Belvin in freigegebenen Apps klicken und tippen kann, braucht es den Belvin Helfer. Er startet von selbst, '
          'sobald Belvin eine App bedienen soll, und endet mit Belvin. Beim ersten Mal hier starten und die zwei Freigaben erteilen.',
          style: t.bodySmall,
        ),
        row(running, 'Helfer läuft'),
        row(_ax, 'Bedienungshilfen (klicken und tippen)'),
        row(_screen, 'Bildschirmaufnahme (Zusatz, nur für Bildschirmfotos)'),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(_error!, style: t.bodySmall?.copyWith(color: c.red)),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            label: Text(running ? 'Freigaben prüfen' : 'Helfer starten'),
          ),
          OutlinedButton.icon(
            onPressed: () => NativeFiles.openUrl('x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'),
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Bedienungshilfen öffnen'),
          ),
          OutlinedButton.icon(
            onPressed: () => NativeFiles.openUrl('x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'),
            icon: const Icon(Icons.screenshot_monitor_outlined),
            label: const Text('Bildschirmaufnahme öffnen'),
          ),
          TextButton(onPressed: _refresh, child: const Text('Aktualisieren')),
        ]),
        const SizedBox(height: 6),
        Text('Danach bei einer App unten „Bildschirm bedienen (Beta)“ einschalten.', style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
    );
  }
}
