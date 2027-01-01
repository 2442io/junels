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

Future<void> openDeviceControl(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DeviceControlPage()));

class DeviceControlPage extends StatefulWidget {
  const DeviceControlPage({super.key});

  /// Bilder für die Prüfung (kein Android): eingerichtet, gesperrt
  static (bool ready, bool restricted)? preview;

  @override
  State<DeviceControlPage> createState() => _DeviceControlPageState();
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

  /// Android hat die Bedienungshilfe gesperrt (gemeldet oder: war in der Liste, ist aber noch nicht an)
  bool _blocked = false, _tried = false;

  Future<void> _refresh() async {
    if (!mounted || DeviceControlPage.preview != null) return;
    final f = AppScope.read(context).float;
    final was = f.restricted;
    await f.refresh();
    if (!mounted) return;
    // eben freigeschaltet: weiter mit dem Einschalten. Sonst steht nach einem Versuch der Weg zum Freischalten da.
    setState(() => _blocked = !f.ready && (f.restricted || (_tried && !was)));
  }

  Future<void> _go(DeviceFloat f, String cmd) async {
    if (cmd == 'request') _tried = true;
    try {
      await f.app.computerHelper.call(cmd);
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
          final ready = p?.$1 ?? app.float.ready, restricted = p?.$2 ?? (_blocked || app.float.restricted);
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
                  if (!ready) ..._setup(context, app.float, restricted) else ...[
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

  List<Widget> _setup(BuildContext context, DeviceFloat f, bool restricted) {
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
    Widget button(String label, String cmd, {bool main = true}) => FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: main ? AppColors.call : c.well, foregroundColor: main ? AppColors.onCall : scheme.onSurface, minimumSize: const Size(0, 52), shape: const StadiumBorder()),
          onPressed: () => _go(f, cmd),
          child: Text(label, style: const TextStyle(fontSize: 16)),
        );
    return [
      if (restricted) ...[
        Text(tr('Android sperrt das anfangs bei jeder App, die nicht aus dem Play Store kommt. So schaltest du Belvin frei:'), style: const TextStyle(fontSize: 15, height: 1.45)),
        const SizedBox(height: 14),
        step(1, tr('Einmal antippen'), tr('Tippe in der Liste auf das graue Belvin. Android meldet „Zugriff verweigert“, das gehört dazu: Erst danach gibt es den Menüpunkt aus Schritt 2.'), now: !_tried),
        step(2, tr('Freischalten'), tr('In der App-Info oben rechts auf die drei Punkte (oder „Mehr“), dann „Eingeschränkte Einstellungen zulassen“ und bestätigen.'), now: _tried),
        step(3, tr('Belvin einschalten'), tr('Zurück in der Liste ist Belvin nicht mehr grau. Antippen und einschalten.')),
        const SizedBox(height: 6),
        button(tr('Schritt 1 und 3: Zur Liste'), 'request', main: !_tried),
        const SizedBox(height: 10),
        button(tr('Schritt 2: Zur App-Info'), 'appinfo', main: _tried),
        const SizedBox(height: 14),
        Text(tr('Kein Menüpunkt da? Belvin in den Einstellungen mit „Stopp erzwingen“ beenden, Schritt 1 wiederholen und die App-Info neu öffnen.'), style: const TextStyle(fontSize: 14.5, height: 1.45)),
      ] else ...[
        step(1, tr('Bedienungshilfe einschalten'), open, now: true),
        step(2, tr('Loslegen'), tr('Komm hierher zurück. Belvin erscheint dann als Symbol und fragt bei jeder App einmal, ob er dort arbeiten darf.')),
        const SizedBox(height: 6),
        button(tr('Zur Bedienungshilfe'), 'request'),
        const SizedBox(height: 14),
        Text(tr('Belvin ist in der Liste grau oder der Zugriff wird verweigert? Komm hierher zurück, dann zeigt dir Belvin, wie du ihn freischaltest.'), style: const TextStyle(fontSize: 14.5, height: 1.45)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48), padding: EdgeInsets.zero),
            onPressed: () => _go(f, 'appinfo'),
            child: Text(tr('Zur App-Info')),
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
