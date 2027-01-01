// „Gerät steuern“ (Android): Belvin als Symbol über allen Apps. Einmal einrichten, Symbol an/aus, erlaubte Apps.
// Der Schalter fürs Symbol (FloatCard) steht auch auf „Mac steuern“.

import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/device_float.dart';
import 'apps_page.dart';
import 'quick_nav.dart';
import 'theme.dart';
import 'unlock_guide.dart';

Future<void> openDeviceControl(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DeviceControlPage()));

class DeviceControlPage extends StatefulWidget {
  const DeviceControlPage({super.key});

  /// Bilder für die Prüfung (kein Android): eingerichtet, gesperrt
  static (bool ready, bool restricted)? preview;
  static int previewStep = 0;

  @override
  State<DeviceControlPage> createState() => _DeviceControlPageState();
}

/// Wie es nach der Rückkehr aus den Einstellungen weitergeht ([went] = was offen war, [was] = davor gesperrt).
int? nextUnlockStep(int? step, {required String went, required bool restricted, required bool was}) {
  if (was && !restricted) return 2; // eben freigegeben
  if (step == null) return restricted ? (went == 'request' ? 1 : 0) : (went == 'request' ? 1 : null);
  if (went == 'request' && step == 0) return 1;
  // Meldet das Gerät die Sperre nicht, glauben wir dem Besuch in der App-Info
  if (went == 'appinfo' && step == 1 && !restricted) return 2;
  return step;
}

class _DeviceControlPageState extends State<DeviceControlPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// Freischalten in Schritten: 0 antippen, 1 freigeben, 2 einschalten. null = nicht gesperrt, einfacher Weg.
  int? _step;
  bool _still = false;

  /// Zuletzt geöffnete Android-Seite
  String _went = '';

  Future<void> _refresh() async {
    if (!mounted || DeviceControlPage.preview != null) return;
    final f = AppScope.read(context).float;
    final was = f.restricted;
    await f.refresh();
    if (!mounted) return;
    final went = _went;
    _went = '';
    setState(() {
      final old = _step;
      _step = f.ready ? null : nextUnlockStep(old, went: went, restricted: f.restricted, was: was);
      _still = went.isNotEmpty && _step != null && _step == old;
    });
  }

  Future<void> _go(DeviceFloat f, String cmd, [String hint = '']) async {
    _went = cmd;
    try {
      await f.app.computerHelper.call(cmd, {if (hint.isNotEmpty) 'hint': hint});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Gerät steuern'))),
      body: ListenableBuilder(
        listenable: app.float,
        builder: (context, _) {
          final p = DeviceControlPage.preview;
          final ready = p?.$1 ?? app.float.ready;
          final step = p != null ? (p.$2 ? DeviceControlPage.previewStep : null) : (_step ?? (app.float.restricted ? 0 : null));
          final list = app.allowedApps;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('Belvin am ganzen Gerät'), style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text(tr('Belvin schwebt als Symbol über deinen Apps. Er liest und tippt nur in Apps, die du erlaubst, und nur, wenn du ihm etwas aufträgst.'), style: const TextStyle(fontSize: 16, height: 1.45)),
                  const SizedBox(height: 18),
                  if (!ready) ..._setup(context, app.float, step) else ...[
                    const FloatCard(),
                    const SizedBox(height: 24),
                    Text(tr('Das kannst du sagen'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    for (final s in [tr('Fass zusammen, was hier steht'), tr('Mach daraus einen Termin'), tr('Schreib „Milch“ auf meine Einkaufsliste in Notizen')])
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(22)),
                        child: Text(s, style: const TextStyle(fontSize: 15.5, height: 1.35)),
                      ),
                    const SizedBox(height: 18),
                    Text(tr('Erlaubte Apps'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Material(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(24),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (list.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Text(tr('Noch keine. Belvin fragt dich, sobald er eine App zum ersten Mal braucht.'), style: const TextStyle(fontSize: 15, height: 1.4))),
                          for (final a in list)
                            SwitchListTile(
                              title: Text(a.name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
                              subtitle: a.sensitive ? Text(tr('Bei Bank/Shop/Zahlung gesperrt')) : null,
                              value: a.computer && !a.sensitive,
                              onChanged: a.sensitive
                                  ? null
                                  : (v) {
                                      a.computer = v;
                                      app.saveAllowedApps(list);
                                    },
                            ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 16)),
                              onPressed: () => openAppsPage(context),
                              child: Text(tr('Apps hinzufügen und mehr')),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${tr('„Stopp“ hält sofort an.')} ', style: const TextStyle(fontWeight: FontWeight.w600)),
                      TextSpan(text: tr('Vor Senden, Kaufen und Löschen fragt Belvin. Passwörter tippt er nie. Bank- und Bezahl-Apps und die Einstellungen bleiben gesperrt.')),
                    ]),
                    style: const TextStyle(fontSize: 15, height: 1.5),
                  ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }

  List<Widget> _setup(BuildContext context, DeviceFloat f, int? step3) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    Widget step(int n, String title, String text, {bool now = false}) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(26)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: now ? AppColors.call : c.well),
              child: Text('$n', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: now ? AppColors.onCall : scheme.onSurface)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 16.5, height: 1.3, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(fontSize: 15, height: 1.4)),
              ]),
            ),
          ]),
        );
    final open = tr('Tippe unter „Installierte Apps“ auf Belvin und schalte ihn ein. Android zeigt dazu einen Warnhinweis, das ist bei jeder Bedienungshilfe so.');
    Widget button(String label, String cmd, {String hint = ''}) => FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 52), shape: const StadiumBorder()),
          onPressed: () => _go(f, cmd, hint),
          child: Text(label, style: const TextStyle(fontSize: 16)),
        );
    return [
      if (step3 != null) ...[
        Text(tr('Android sperrt das anfangs bei jeder App, die nicht aus dem Play Store kommt. So schaltest du Belvin frei:'), style: const TextStyle(fontSize: 15, height: 1.45)),
        const SizedBox(height: 14),
        UnlockGuide(
          step: step3,
          still: _still || (DeviceControlPage.preview != null && step3 == 1),
          onStep: (n) => setState(() {
            _step = n;
            _still = false;
          }),
          onGo: (cmd, hint) => _go(f, cmd, hint),
        ),
      ] else ...[
        step(1, tr('Bedienungshilfe einschalten'), open, now: true),
        step(2, tr('Loslegen'), tr('Komm hierher zurück. Belvin erscheint dann als Symbol und fragt bei jeder App einmal, ob er dort arbeiten darf.')),
        const SizedBox(height: 6),
        button(tr('Zur Bedienungshilfe'), 'request', hint: tr('Installierte Apps → „Belvin“ → Schalter ein → Zulassen')),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48), padding: EdgeInsets.zero),
            onPressed: () => setState(() => _step = 0),
            child: Text(tr('Belvin ist grau oder „Zugriff verweigert“?'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    ];
  }
}

/// Schalter: Belvin als Symbol über allen Apps bzw. Fenstern
class FloatCard extends StatelessWidget {
  const FloatCard({super.key});

  @override
  Widget build(BuildContext context) {
    final f = AppScope.of(context).float;
    final mac = !Platform.isAndroid && DeviceControlPage.preview == null;
    return ListenableBuilder(
      listenable: f,
      builder: (context, _) => Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          contentPadding: const EdgeInsets.fromLTRB(22, 10, 16, 10),
          title: Text(tr(mac ? 'Belvin über allen Fenstern' : 'Belvin über allen Apps'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                tr(mac
                    ? 'Als Symbol am Bildschirm und in der Menüleiste. Anklicken und fragen, was du gerade siehst, oder etwas auftragen.'
                    : 'Antippen und fragen, was du gerade siehst, oder etwas auftragen. Zum Ausblenden nach unten ziehen.'),
                style: const TextStyle(fontSize: 15, height: 1.4)),
          ),
          value: f.on,
          onChanged: f.set,
        ),
      ),
    );
  }
}
