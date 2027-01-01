// Anmeldungen im Tresor: Belvin meldet dich beim Begleiten selbst an – nach Fingerabdruck, ohne dass die KI das Passwort sieht.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/logins.dart';
import 'quick_nav.dart';
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openLogins(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginsPage()));

class LoginsPage extends StatefulWidget {
  const LoginsPage({super.key});
  @override
  State<LoginsPage> createState() => _LoginsPageState();
}

class _LoginsPageState extends State<LoginsPage> {
  List<SavedLogin> _list = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Logins.list();
    if (mounted) setState(() => _list = l);
  }

  Future<void> _edit([SavedLogin? x]) async {
    final host = TextEditingController(text: x?.host ?? '');
    final user = TextEditingController(text: x?.user ?? '');
    final pass = TextEditingController();
    var show = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(x == null ? tr('Anmeldung speichern') : tr('Anmeldung ändern')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: host, enabled: x == null, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: tr('Website'), hintText: 'beispiel.at')),
            TextField(controller: user, autocorrect: false, decoration: InputDecoration(labelText: tr('Benutzername oder E-Mail'))),
            TextField(
              controller: pass,
              obscureText: !show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: x == null ? tr('Passwort') : tr('Neues Passwort (leer = behalten)'),
                suffixIcon: IconButton(icon: Icon(show ? Icons.visibility_off : Icons.visibility), onPressed: () => set(() => show = !show)),
              ),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Speichern'))),
          ],
        ),
      ),
    );
    if (ok != true || host.text.trim().isEmpty) return;
    var p = pass.text;
    if (p.isEmpty && x != null) {
      final old = await Logins.use(x.host);
      if (old == null) return; // nicht bestätigt
      p = old.$2;
    }
    if (p.isEmpty) return;
    await Logins.save(host.text, user.text.trim(), p);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Anmeldungen'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(tr('Anmeldung'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        Text(
            tr('Beim Begleiten meldet Belvin dich auf diesen Websites selbst an. Vorher bestätigst du mit Fingerabdruck, Gesicht oder Gerätecode. '
                'Die Zugangsdaten liegen verschlüsselt im Tresor des Geräts und gehen direkt in die Felder – die KI sieht sie nie, auch nicht in der Cloud. '
                'Zahlungen gibt Belvin immer an dich ab.'),
            style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 12),
        if (_list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 30),
            child: Center(child: Text(tr('Noch keine Anmeldungen gespeichert.'), style: t.bodyMedium?.copyWith(color: c.muted))),
          ),
        for (final x in _list)
          Card(
            child: ListTile(
              leading: const Icon(Icons.key_outlined),
              title: Text(x.host),
              subtitle: Text(x.user.isEmpty ? '–' : x.user),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: tr('Ändern'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(x)),
                IconButton(
                  tooltip: tr('Löschen'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await askDelete(context, x.host, detail: 'Die gespeicherte Anmeldung wird gelöscht.')) return;
                    await Logins.remove(x.host);
                    await _load();
                  },
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
