// „Meine Daten“ (zum Ausfüllen von Formularen) und „Websites & Freigaben“ (wie frei Belvin im Web handeln darf).

import 'dart:async';
import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show SitePolicy, myDataFields, sensitiveField;
import 'package:flutter/material.dart';

import '../data/models.dart';

import '../state/app_scope.dart';
import 'quick_nav.dart';
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openMyData(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyDataPage()));

Future<void> openSitePolicy(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SitePolicyPage()));

/// Fragt, welches Daten-Profil Belvin verwenden soll. Rückgabe: Profil-Id, '' = keine gespeicherten Daten, null = abgebrochen.
Future<String?> chooseDataProfile(BuildContext context, String purpose, List<DataProfile> profiles) {
  String label(String k) => k.startsWith('kunde:') ? 'Nr. ${k.substring(6)}' : (myDataFields.where((f) => f.$1 == k).firstOrNull?.$2 ?? k);
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      final c = AppColors.of(ctx);
      return AlertDialog(
        title: const Text('Welche Daten soll ich verwenden?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(purpose, style: t.bodySmall?.copyWith(color: c.muted)),
              const SizedBox(height: 10),
              for (final p in profiles)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: Text(p.name),
                    subtitle: Text(p.summary(label), maxLines: 3, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(ctx, p.id),
                  ),
                ),
              Text('Die Wahl gilt für diesen Chat. Belvin trägt nur ein, was im gewählten Profil steht.', style: t.bodySmall?.copyWith(color: c.muted)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Keine – ich sage es selbst')),
        ],
      );
    },
  );
}

class MyDataPage extends StatefulWidget {
  const MyDataPage({super.key});

  @override
  State<MyDataPage> createState() => _MyDataPageState();
}

class _MyDataPageState extends State<MyDataPage> {
  late final app = AppScope.read(context);
  late String _sel;
  final _custName = TextEditingController();
  final _custNr = TextEditingController();
  Timer? _debounce;
  DateTime? _saved;

  @override
  void initState() {
    super.initState();
    if (app.dataProfiles.isEmpty && !app.dataLocked) {
      app.dataProfiles.add(DataProfile(name: 'Standard'));
      app.defaultDataProfileId = app.dataProfiles.first.id;
    }
    _sel = app.defaultDataProfile?.id ?? '';
  }

  DataProfile? get _p => app.dataProfiles.where((x) => x.id == _sel).firstOrNull ?? app.dataProfiles.firstOrNull;

  /// Jede Änderung wird gleich gespeichert (kurz verzögert) – nichts geht verloren, auch ohne „Speichern“.
  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _saveNow);
  }

  Future<void> _saveNow() async {
    _debounce?.cancel();
    // Die Karten der Profile bleiben dieselben Objekte (die Eingabefelder schreiben direkt hinein); leere Werte fallen beim Speichern weg
    await app.saveDataProfiles();
    if (mounted) setState(() => _saved = DateTime.now());
  }

  @override
  void dispose() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      app.saveDataProfiles();
    }
    _custName.dispose();
    _custNr.dispose();
    super.dispose();
  }

  Future<String?> _askName(String title, String initial) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name des Profils', hintText: 'z. B. Privat, Nur das Nötigste, Firma'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _add({bool copy = false}) async {
    final name = await _askName(copy ? 'Profil kopieren' : 'Neues Profil', copy ? '${_p?.name ?? ''} (Kopie)' : '');
    if (name == null || name.isEmpty) return;
    final p = DataProfile(name: name, data: copy ? {...?_p?.data} : null);
    setState(() {
      app.dataProfiles.add(p);
      _sel = p.id;
    });
    await _saveNow();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final p = _p;
    if (app.dataLocked || p == null) {
      return Scaffold(
        appBar: JAppBar(title: const Text('Meine Daten')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Panel(
            color: c.amberSoft,
            child: Text(
                'Deine Daten sind verschlüsselt gespeichert, aber der Schlüssel im ${Platform.isMacOS ? 'Schlüsselbund' : 'Geräte-Tresor'} '
                'war gerade nicht lesbar. Es wurde nichts gelöscht. Bitte Belvin neu starten und den Zugriff auf den Schlüsselbund erlauben.',
                style: t.bodyMedium),
          ),
        ),
      );
    }
    final data = p.data;
    final customers = data.keys.where((k) => k.startsWith('kunde:')).toList();
    final isDefault = p.id == app.defaultDataProfile?.id;
    return Scaffold(
      appBar: JAppBar(title: const Text('Meine Daten')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 60), children: [
        Panel(
          color: c.mintSoft,
          child: Text(
              'Belvin füllt Formulare damit aus. Die Werte trägt Belvin direkt ins Formular ein – das KI-Modell sieht sie nicht, '
              'nur welche Felder gefüllt wurden. ${app.dataEncrypted ? 'Gespeichert wird verschlüsselt, nur auf diesem Gerät. ' : 'Gespeichert wird nur auf diesem Gerät. '}'
              'Du kannst mehrere Profile anlegen (z. B. „Alles“ und „Nur das Nötigste“) – gibt es mehr als eines, fragt Belvin vor dem Ausfüllen, welches es nehmen soll. '
              'Sozialversicherungsnummer, IBAN, Ausweis und Passwörter gehören nicht hierher.',
              style: t.bodySmall),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final x in app.dataProfiles)
            ChoiceChip(
              avatar: x.id == app.defaultDataProfile?.id ? const Icon(Icons.star, size: 16) : null,
              label: Text(x.name),
              selected: x.id == p.id,
              onSelected: (_) async {
                await _saveNow();
                setState(() => _sel = x.id);
              },
            ),
          ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Neues Profil'), onPressed: _add),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 4, children: [
          TextButton.icon(
            icon: Icon(isDefault ? Icons.star : Icons.star_border, size: 18),
            label: Text(isDefault ? 'Standard-Profil' : 'Als Standard'),
            onPressed: isDefault
                ? null
                : () {
                    setState(() => app.defaultDataProfileId = p.id);
                    _saveNow();
                  },
          ),
          TextButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Umbenennen'),
            onPressed: () async {
              final n = await _askName('Profil umbenennen', p.name);
              if (n == null || n.isEmpty) return;
              setState(() => p.name = n);
              _saveNow();
            },
          ),
          TextButton.icon(icon: const Icon(Icons.copy_outlined, size: 18), label: const Text('Kopieren'), onPressed: () => _add(copy: true)),
          if (app.dataProfiles.length > 1)
            TextButton.icon(
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Löschen'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Profil „${p.name}“ löschen?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
                    ],
                  ),
                );
                if (ok != true) return;
                setState(() {
                  app.dataProfiles.remove(p);
                  _sel = app.defaultDataProfile?.id ?? '';
                });
                _saveNow();
              },
            ),
        ]),
        const SizedBox(height: 8),
        for (final f in myDataFields)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextFormField(
              key: ValueKey('${p.id}:${f.$1}'),
              initialValue: data[f.$1] ?? '',
              keyboardType: f.$1 == 'email'
                  ? TextInputType.emailAddress
                  : (f.$1 == 'telefon' ? TextInputType.phone : TextInputType.text),
              decoration: InputDecoration(labelText: f.$2, isDense: true),
              onChanged: (v) {
                data[f.$1] = v;
                _changed();
              },
            ),
          ),
        const SizedBox(height: 10),
        Text('Kunden- und Vertragsnummern', style: t.titleSmall),
        const SizedBox(height: 4),
        Text('z. B. Wien Energie, A1, Versicherung – werden bei „Kundennummer“-Feldern eingetragen.', style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 8),
        for (final k in customers)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.badge_outlined),
            title: Text(k.substring(6)),
            subtitle: Text(data[k] ?? ''),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await askDelete(context, k.substring(6)) || !mounted) return;
                setState(() => data.remove(k));
                _saveNow();
              },
            ),
          ),
        Row(children: [
          Expanded(child: TextField(controller: _custName, decoration: const InputDecoration(labelText: 'Anbieter', isDense: true))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _custNr, decoration: const InputDecoration(labelText: 'Nummer', isDense: true))),
          IconButton(
            tooltip: 'Hinzufügen',
            icon: const Icon(Icons.add),
            onPressed: () {
              final n = _custName.text.trim(), v = _custNr.text.trim();
              if (n.isEmpty || v.isEmpty) return;
              if (sensitiveField.hasMatch(n)) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Kontonummern, IBAN, Ausweis- oder SV-Nummern speichert Belvin hier nicht.')));
                return;
              }
              setState(() {
                data['kunde:$n'] = v;
                _custName.clear();
                _custNr.clear();
              });
              _saveNow();
            },
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Icon(_saved == null ? Icons.cloud_done_outlined : Icons.check_circle, size: 16, color: _saved == null ? c.muted : c.mint),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                _saved == null
                    ? 'Änderungen werden automatisch gespeichert.'
                    : 'Gespeichert um ${_saved!.hour.toString().padLeft(2, '0')}:${_saved!.minute.toString().padLeft(2, '0')}:${_saved!.second.toString().padLeft(2, '0')}'
                        '${app.dataEncrypted ? ' · verschlüsselt' : ''}',
                style: t.bodySmall?.copyWith(color: c.muted)),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Speichern & schließen'),
          onPressed: () async {
            await _saveNow();
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

class SitePolicyPage extends StatefulWidget {
  const SitePolicyPage({super.key});

  @override
  State<SitePolicyPage> createState() => _SitePolicyPageState();
}

class _SitePolicyPageState extends State<SitePolicyPage> {
  late SitePolicy pol = AppScope.read(context).sitePolicy;

  Future<void> _save() => AppScope.read(context).saveSitePolicy(pol);

  Widget _levelPicker(String value, ValueChanged<String> onChanged, {bool allowBlock = true}) => SegmentedButton<String>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          const ButtonSegment(value: 'allow', label: Text('frei')),
          const ButtonSegment(value: 'ask', label: Text('fragen')),
          if (allowBlock) const ButtonSegment(value: 'block', label: Text('nie')),
        ],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final hosts = pol.sites.keys.toList()..sort();
    Widget row(String title, String sub, Widget picker) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleSmall),
            Text(sub, style: t.bodySmall?.copyWith(color: c.muted)),
            const SizedBox(height: 6),
            picker,
          ]),
        );
    return Scaffold(
      appBar: JAppBar(title: const Text('Websites & Freigaben')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 60), children: [
        Text('So frei darf Belvin im Browser handeln. Fragt Belvin nach, kannst du mit „Hier immer“ eine Website freigeben.',
            style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 14),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            row('Lesen & Suchen', 'Seiten öffnen, suchen, Listen sammeln', Text('immer frei (mit deiner Internet-Freigabe)', style: t.bodyMedium)),
            row('Formulare ausfüllen', 'Felder eintragen, auswählen, ankreuzen', _levelPicker(pol.fill, (v) {
              setState(() => pol.fill = v);
              _save();
            })),
            row('Absenden', 'Formular abschicken, buchen, bestätigen, Nachricht senden', _levelPicker(pol.submit, (v) {
              setState(() => pol.submit = v);
              _save();
            })),
            row('Zahlen', 'Kaufen, bezahlen, Karte oder Konto eingeben', Text('nie – das machst immer du', style: t.bodyMedium?.copyWith(color: c.red))),
            row('Anmelden', 'Passwort, ID Austria, Passkey, CAPTCHA', Text('machst immer du – Belvin wartet und macht danach weiter', style: t.bodyMedium)),
          ]),
        ),
        const SizedBox(height: 18),
        Text('Eigene Regeln je Website', style: t.titleSmall),
        const SizedBox(height: 8),
        if (hosts.isEmpty) Text('Noch keine – entstehen, wenn du bei einer Rückfrage „Hier immer“ wählst.', style: t.bodySmall?.copyWith(color: c.muted)),
        for (final h in hosts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Icons.public, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(h, style: t.titleSmall)),
                  IconButton(
                    tooltip: 'Regel entfernen',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (!await askDelete(context, h, verb: 'Entfernen', detail: 'Für diese Seite gelten dann wieder die allgemeinen Regeln.') || !mounted) return;
                      setState(() => pol.sites.remove(h));
                      _save();
                    },
                  ),
                ]),
                const SizedBox(height: 4),
                Text('Ausfüllen', style: t.labelMedium),
                _levelPicker(pol.sites[h]?['fill'] ?? pol.fill, (v) {
                  setState(() => pol.set(h, 'fill', v));
                  _save();
                }),
                const SizedBox(height: 6),
                Text('Absenden', style: t.labelMedium),
                _levelPicker(pol.sites[h]?['submit'] ?? pol.submit, (v) {
                  setState(() => pol.set(h, 'submit', v));
                  _save();
                }),
              ]),
            ),
          ),
      ]),
    );
  }
}
