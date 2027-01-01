// Einstellungen → Browser & Recherche: Cookie-Banner ablehnen, Aktionen sichtbar machen, Seiten für /recherche.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import 'theme.dart' show Ui;

void openBrowserSettings(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BrowserSettingsPage()));

class BrowserSettingsPage extends StatefulWidget {
  const BrowserSettingsPage({super.key});

  @override
  State<BrowserSettingsPage> createState() => _BrowserSettingsPageState();
}

class _BrowserSettingsPageState extends State<BrowserSettingsPage> {
  final _site = TextEditingController();

  @override
  void dispose() {
    _site.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final app = AppScope.read(context);
    for (final raw in _site.text.split(RegExp(r'[\s,;]+'))) {
      final d = raw.trim().toLowerCase().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceAll(RegExp(r'/.*$'), '');
      if (d.contains('.') && !app.settings.researchSites.contains(d)) app.settings.researchSites.add(d);
    }
    _site.clear();
    await app.saveSettingsNow();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final st = app.settings;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Browser & Recherche'))),
      body: ListView(padding: Ui.page(context, 8, 32), children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Cookie-Banner automatisch ablehnen')),
          subtitle: Text(tr('„Alle ablehnen“ bzw. „Nur notwendige“ – auf jeder Seite, die der Browser öffnet.')),
          value: st.browserRejectCookies,
          onChanged: (v) async {
            st.browserRejectCookies = v;
            await app.saveSettingsNow();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Zeigen, was im Browser passiert')),
          subtitle: Text(tr('Mauszeiger, Klicks, Tippen, Scrollen, Weiterblättern, Absenden und Downloads sind sichtbar; '
              'die Seite klappt dabei auf. Aus = schneller, ohne Animation.')),
          value: st.browserShowActions,
          onChanged: (v) async {
            st.browserShowActions = v;
            await app.saveSettingsNow();
          },
        ),
        if (app.browser.rejectedCookies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${tr('Zuletzt abgelehnt auf:')} ${app.browser.rejectedCookies.reversed.toSet().take(5).join(', ')}',
              style: t.bodySmall,
            ),
          ),
        const Divider(height: 28),
        Text(tr('Recherche: nur diese Seiten durchsuchen'), style: t.titleMedium),
        const SizedBox(height: 4),
        Text(
          tr('Gilt für /recherche. Leer = ganzes Web. Für eine einzelne Recherche kannst du Seiten auch direkt nennen, '
              'z. B. „/recherche KI-Agenten auf heise.de und golem.de“ – die haben dann Vorrang.'),
          style: t.bodySmall,
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _site,
              decoration: InputDecoration(hintText: tr('z. B. derstandard.at, heise.de'), isDense: true),
              onSubmitted: (_) => _add(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: _add, child: Text(tr('Hinzufügen'))),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final s in st.researchSites)
            InputChip(
              label: Text(s),
              onDeleted: () async {
                st.researchSites.remove(s);
                await app.saveSettingsNow();
              },
            ),
        ]),
        if (st.researchSites.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('Keine Seiten festgelegt – /recherche sucht im ganzen Web.'), style: t.bodySmall),
          ),
      ]),
    );
  }
}
