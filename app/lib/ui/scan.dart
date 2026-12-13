// Code scannen aus der Oberfläche (Schnellmenü, Anhängen): Kamera öffnen, dann geht der Code als Auftrag an Junels –
// bei einem Produkt-Barcode schlägt der Agent die Zutaten nach und warnt vor Zutaten der Meide-Liste.

import 'package:agent_engine/agent_engine.dart' show ScannedCode;
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/app_controller.dart';
import '../state/device_bridge.dart';
import '../state/voice_service.dart' show appLog;
import 'top_notice.dart';

bool get canScanCodes => DeviceBridge.supported;

/// Aus der Oberfläche: liest den Controller sofort (der Aufrufer kann danach verschwinden, z. B. das Schnellmenü).
Future<void> scanCodeAndAsk(BuildContext context, {bool newSache = true}) => scanWithApp(AppScope.read(context), newSache: newSache);

/// Meldung oben im Kopf – braucht keinen Kontext (das Schnellmenü ist beim Ergebnis schon zu).
void _say(String text) => TopNotice.show(Text(text), duration: const Duration(seconds: 5));

Future<void> scanWithApp(AppController app, {bool newSache = true}) async {
  if (!app.canChat) {
    _say(tr('Zum Nachschlagen braucht Junels ein Modell – erst eines laden, dann scannen.'));
    return;
  }
  ScannedCode? code;
  // sofort ein Zeichen, dass etwas passiert (beim ersten Mal lädt Android das Scanner-Modul nach)
  TopNotice.show(Text(tr('Kamera wird geöffnet …')), duration: const Duration(seconds: 3));
  try {
    code = await app.deviceBridge.scanCode();
  } catch (e) {
    appLog('Scannen', '$e', error: true);
    _say('${tr('Scannen nicht möglich')}: $e');
    return;
  }
  TopNotice.hide();
  if (code == null) return; // abgebrochen
  final gtin = code.productCode;
  final text = gtin != null
      ? '${tr('Barcode gescannt')}: $gtin (${code.format}). ${tr('Was ist drin – und ist etwas von meiner Meide-Liste dabei?')}'
      : '${tr('Code gescannt')} (${code.format}):\n${code.value}';
  // eigene Sache fürs Produkt, außer man ist gerade mitten in einem Chat und scannt von dort
  if (newSache && (app.current?.entries.isNotEmpty ?? false)) app.newConversation();
  await app.send(text);
}

/// Meide-Liste bearbeiten: Zutaten, vor denen Junels beim Scannen warnt.
Future<void> openAvoidList(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AvoidListPage()));

class AvoidListPage extends StatefulWidget {
  const AvoidListPage({super.key});
  @override
  State<AvoidListPage> createState() => _AvoidListPageState();
}

class _AvoidListPageState extends State<AvoidListPage> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final app = AppScope.read(context);
    final items = [for (final x in _ctrl.text.split(RegExp(r'[,;\n]'))) if (x.trim().isNotEmpty) x.trim()];
    if (items.isEmpty) return;
    final cur = [...app.settings.avoidIngredients];
    for (final i in items) {
      if (!cur.any((c) => c.toLowerCase() == i.toLowerCase())) cur.add(i);
    }
    _ctrl.clear();
    await app.setAvoidIngredients(cur);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = app.settings.avoidIngredients;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Meide-Liste'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(tr('Scannst du den Barcode eines Produkts, schlägt Junels die Zutaten nach (Open Food Facts) und warnt dich, wenn etwas von dieser Liste drin ist – auch als Spur.'),
            style: TextStyle(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _ctrl,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(labelText: tr('Zutat hinzufügen'), hintText: tr('z. B. Magermilchpulver, Palmöl')),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(onPressed: _add, child: Text(tr('Hinzufügen'))),
        ]),
        const SizedBox(height: 20),
        if (list.isEmpty)
          Text(tr('Noch leer. Du kannst Junels auch einfach sagen: „Warn mich vor Magermilchpulver.“'), style: TextStyle(color: scheme.onSurfaceVariant))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final x in list)
              InputChip(
                label: Text(x),
                onDeleted: () async {
                  await app.setAvoidIngredients([for (final y in list) if (y != x) y]);
                  if (mounted) setState(() {});
                },
              ),
          ]),
        const SizedBox(height: 28),
        if (canScanCodes)
          OutlinedButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(tr('Jetzt ein Produkt scannen')),
            onPressed: () {
              final a = AppScope.read(context);
              Navigator.of(context).popUntil((r) => r.isFirst);
              scanWithApp(a);
            },
          ),
        const SizedBox(height: 12),
        Text(tr('Die Angaben stammen von der Community von Open Food Facts und können unvollständig sein. Im Zweifel die Packung prüfen.'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}
