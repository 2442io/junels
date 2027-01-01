// Mini-Apps: kleine Werkzeuge, die Belvin auf Zuruf baut („Bau mir einen Tracker für mein Training“).
// Eine Mini-App ist eine einzelne HTML-Datei, die in einer abgeschotteten Ansicht in Belvin läuft:
// kein Netz, keine Navigation nach außen; ihre Daten liegen in Belvin und kommen über eine schmale Brücke
// (Junels.load / Junels.save). Belvin selbst kann Einträge lesen und ergänzen („trag 5 km ein“).
//
// Abgrenzung zu Skills: Ein Skill ist eine Anleitung für Belvin (das Modell arbeitet jedes Mal);
// eine Mini-App ist ein fertiges Werkzeug, das man selbst bedient – sofort, ohne Modell.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import 'gadget_gpx.dart';
import 'gadget_tally.dart';

/// Ein Feld der Vorlage (Eingabe, Liste, Auswertung).
class MiniField {
  const MiniField(this.name, this.type, {this.unit = '', this.options = const []});

  /// zahl | text | datum | auswahl | ja_nein
  final String name;
  final String type;
  final String unit;
  final List<String> options;

  Map<String, dynamic> toJson() => {'name': name, 'type': type, if (unit.isNotEmpty) 'unit': unit, if (options.isNotEmpty) 'options': options};

  factory MiniField.fromJson(Map<String, dynamic> j) => MiniField('${j['name']}', '${j['type'] ?? 'text'}',
      unit: '${j['unit'] ?? ''}', options: [for (final o in (j['options'] as List? ?? const [])) '$o']);

  static const _types = {
    'zahl': 'zahl', 'number': 'zahl', 'num': 'zahl', 'int': 'zahl', 'betrag': 'zahl',
    'text': 'text', 'string': 'text', 'notiz': 'text',
    'datum': 'datum', 'date': 'datum', 'tag': 'datum',
    'auswahl': 'auswahl', 'select': 'auswahl', 'liste': 'auswahl', 'choice': 'auswahl',
    'ja_nein': 'ja_nein', 'janein': 'ja_nein', 'ja/nein': 'ja_nein', 'bool': 'ja_nein', 'check': 'ja_nein', 'checkbox': 'ja_nein',
  };

  static final _numberish = RegExp(r'\b(km|kg|min|minuten|stunden|std|anzahl|zahl|gewicht|preis|betrag|euro|€|kcal|kalorien|puls|schritte|liter|meter|wdh|wiederholungen|sätze|runden|dauer|distanz|strecke|menge|kosten|punkte|note)\b',
      caseSensitive: false);

  /// „Distanz:zahl:km, Dauer:zahl:min, Gefühl:auswahl:gut|mittel|schlecht, Notiz“
  static List<MiniField> parseList(String s) {
    final out = <MiniField>[];
    final seen = <String>{};
    for (final raw in s.split(RegExp(r'[,;\n]'))) {
      final parts = raw.split(':').map((x) => x.trim()).toList();
      var name = parts.first;
      if (name.isEmpty) continue;
      var unit = '';
      // „Distanz (km)“ → Einheit km
      final paren = RegExp(r'^(.*?)\s*\(([^)]{1,12})\)$').firstMatch(name);
      if (paren != null) {
        name = paren.group(1)!.trim();
        unit = paren.group(2)!.trim();
      }
      if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
      var type = parts.length > 1 ? (_types[parts[1].toLowerCase()] ?? '') : '';
      final opts = <String>[];
      if (parts.length > 2) {
        if (type == 'auswahl') {
          opts.addAll(parts.sublist(2).join(':').split('|').map((x) => x.trim()).where((x) => x.isNotEmpty));
        } else {
          unit = parts[2];
        }
      }
      if (type.isEmpty) type = _numberish.hasMatch('$name $unit') ? 'zahl' : (RegExp(r'datum|date').hasMatch(name.toLowerCase()) ? 'datum' : 'text');
      if (type == 'auswahl' && opts.isEmpty) type = 'text';
      out.add(MiniField(name, type, unit: unit, options: opts));
      if (out.length >= 12) break;
    }
    return out;
  }

  String describe() => '$name (${type == 'auswahl' ? 'Auswahl: ${options.join('/')}' : type}${unit.isEmpty ? '' : ', $unit'})';
}

class MiniApp {
  MiniApp({
    required this.id,
    required this.title,
    required this.html,
    this.fields = const [],
    this.chart,
    this.custom = false,
    Map<String, dynamic>? data,
    List<Map<String, dynamic>>? versions,
    DateTime? created,
    DateTime? updated,
    this.convId,
    this.source,
    this.sourceVersion,
    List<String>? hosts,
    List<String>? wantedHosts,
    this.prompt,
    this.request,
    int? ver,
    this.verNote,
  })  : hosts = hosts ?? [],
        wantedHosts = wantedHosts ?? [],
        data = data ?? {'entries': <dynamic>[]},
        versions = versions ?? [],
        ver = ver ?? (versions?.length ?? 0) + 1,
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();

  final String id;
  String title;

  /// fertige Seite (aus der Vorlage erzeugt oder – custom – vom Modell geschrieben)
  String html;
  List<MiniField> fields;

  /// Zahlenfeld für den Verlauf
  String? chart;
  bool custom;

  /// Daten der App – bei Vorlagen-Apps {"entries": [{"t": ISO, Feld: Wert …}]}
  Map<String, dynamic> data;

  /// frühere Fassungen (neueste zuletzt) – zum Zurückholen
  List<Map<String, dynamic>> versions;
  final DateTime created;
  DateTime updated;

  /// Chat, in dem sie entstanden ist
  String? convId;

  /// Herkunft aus der Galerie: „junels:<schlüssel>“ (mitgeliefert) oder „team:<id>“ – null = selbst gebaut
  String? source;

  /// Fassung des Pakets beim Übernehmen (für den Update-Hinweis)
  int? sourceVersion;

  /// Freigegebene Internet-Adressen (nur über Junels.fetch, nur https, nur diese Hosts samt Unterdomains)
  List<String> hosts;

  /// Angefragte, noch nicht freigegebene Adressen – die App fragt beim Öffnen
  List<String> wantedHosts;

  /// Auftrags-Interactive: gespeicherte Anweisung; [fields] sind dann die Eingaben, die beim Aufruf abgefragt werden
  /// (z. B. Webseite). null = klassische Mini-App mit Liste und Auswertung.
  String? prompt;

  /// Ursprünglicher Wunsch beim Bauen (Interactive-Bauer) – hilft beim späteren Ändern
  String? request;

  /// Nummer der aktuellen Fassung (läuft immer weiter, auch beim Zurückholen) und wie sie entstand
  int ver;
  String? verNote;

  bool get isPrompt => prompt != null && prompt!.trim().isNotEmpty;

  /// Zähler für Änderungen von außen (Belvin trägt ein, neue Fassung) – die offene Ansicht lädt dann neu
  int rev = 0;

  List<Map<String, dynamic>> get entries => [for (final e in (data['entries'] as List? ?? const [])) if (e is Map) e.cast<String, dynamic>()];

  int get version => ver;

  /// Nummer einer gespeicherten Fassung (ältere Daten ohne „n“: nach Position)
  int versionNo(int i) => (versions[i]['n'] as num?)?.toInt() ?? i + 1;

  /// Wie die gespeicherte Fassung entstand (ältere Daten: was danach geändert wurde)
  String versionNote(int i) {
    final v = versions[i];
    if (v['note'] != null) return '${v['note']}';
    final w = '${v['what'] ?? ''}';
    return w.isEmpty ? '' : '→ $w';
  }

  Map<String, dynamic> snapshot(String what) => {
        'n': ver,
        if (verNote != null) 'note': verNote,
        'title': title,
        'html': html,
        'fields': [for (final f in fields) f.toJson()],
        if (chart != null) 'chart': chart,
        'custom': custom,
        if (prompt != null) 'prompt': prompt,
        'what': what,
        'at': DateTime.now().toIso8601String(),
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'html': html,
        'fields': [for (final f in fields) f.toJson()],
        if (chart != null) 'chart': chart,
        if (custom) 'custom': true,
        'data': data,
        'versions': versions,
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
        if (convId != null) 'convId': convId,
        if (hosts.isNotEmpty) 'hosts': hosts,
        if (wantedHosts.isNotEmpty) 'wantedHosts': wantedHosts,
        if (source != null) 'source': source,
        if (sourceVersion != null) 'sourceVersion': sourceVersion,
        if (prompt != null) 'prompt': prompt,
        if (request != null) 'request': request,
        'ver': ver,
        if (verNote != null) 'verNote': verNote,
      };

  factory MiniApp.fromJson(Map<String, dynamic> j) => MiniApp(
        id: '${j['id']}',
        title: '${j['title'] ?? 'Mini-App'}',
        html: '${j['html'] ?? ''}',
        fields: [for (final f in (j['fields'] as List? ?? const [])) if (f is Map) MiniField.fromJson(f.cast())],
        chart: j['chart'] as String?,
        custom: j['custom'] == true,
        data: (j['data'] as Map?)?.cast<String, dynamic>(),
        versions: [for (final v in (j['versions'] as List? ?? const [])) if (v is Map) v.cast<String, dynamic>()],
        created: DateTime.tryParse('${j['created']}'),
        updated: DateTime.tryParse('${j['updated']}'),
        convId: j['convId'] as String?,
        hosts: [for (final h in (j['hosts'] as List? ?? const [])) '$h'],
        wantedHosts: [for (final h in (j['wantedHosts'] as List? ?? const [])) '$h'],
        source: j['source'] as String?,
        sourceVersion: (j['sourceVersion'] as num?)?.toInt(),
        prompt: j['prompt'] as String?,
        request: j['request'] as String?,
        ver: (j['ver'] as num?)?.toInt(),
        verNote: j['verNote'] as String?,
      );
}

/// Alle Mini-Apps (Datei mini_apps.json im App-Verzeichnis).
class MiniAppStore extends ChangeNotifier {
  File? file;
  final List<MiniApp> apps = [];

  static const maxDataBytes = 1024 * 1024;

  Future<void> load() async {
    final f = file;
    if (f == null || !f.existsSync()) return;
    try {
      final j = jsonDecode(await f.readAsString());
      apps
        ..clear()
        ..addAll([for (final x in (j as List)) if (x is Map) MiniApp.fromJson(x.cast())]);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final a in apps) a.toJson()]));
    await tmp.rename(f.path);
  }

  MiniApp? byId(String id) => apps.where((a) => a.id == id).firstOrNull;

  /// per id oder Name (ungefähr); bei nur einer App auch ohne Angabe
  MiniApp? find(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return apps.length == 1 ? apps.first : null;
    return byId(q.trim()) ??
        apps.where((a) => a.title.toLowerCase() == s).firstOrNull ??
        apps.where((a) => a.title.toLowerCase().contains(s) || s.contains(a.title.toLowerCase())).firstOrNull ??
        apps.where((a) => s.split(RegExp(r'\s+')).any((w) => w.length >= 4 && a.title.toLowerCase().contains(w))).firstOrNull;
  }

  Future<MiniApp> create(
      {required String title,
      required List<MiniField> fields,
      String? chart,
      String? html,
      String? convId,
      String? source,
      int? sourceVersion,
      String? prompt,
      String? request,
      String? note}) async {
    final a = MiniApp(
      source: source,
      sourceVersion: sourceVersion,
      id: 'app-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      title: title,
      html: '',
      fields: fields,
      chart: chart,
      custom: html != null,
      convId: convId,
      prompt: prompt,
      request: request,
      verNote: note,
    );
    a.html = html ?? miniAppTemplate(a);
    apps.insert(0, a);
    await save();
    notifyListeners();
    return a;
  }

  /// Höchstzahl gespeicherter früherer Fassungen je Interactive
  static const maxVersions = 30;

  void _pushVersion(MiniApp a) {
    a.versions.add(a.snapshot(''));
    while (a.versions.length > maxVersions) {
      a.versions.removeAt(0);
    }
    a.ver = [a.ver, for (var i = 0; i < a.versions.length; i++) a.versionNo(i)].reduce((x, y) => x > y ? x : y) + 1;
  }

  /// neue Fassung – die alte bleibt zum Zurückholen; [what] beschreibt, wie die neue entstand
  Future<void> revise(MiniApp a, String what, void Function(MiniApp a) change) async {
    _pushVersion(a);
    a.verNote = what;
    change(a);
    if (!a.custom) a.html = miniAppTemplate(a);
    a.updated = DateTime.now();
    a.rev++;
    await save();
    notifyListeners();
  }

  /// Fassung [i] zurückholen: die aktuelle wird selbst zur Fassung, die zurückgeholte bleibt in der Liste –
  /// der Verlauf geht nie verloren, die zurückgeholte bekommt eine neue Nummer.
  Future<void> restore(MiniApp a, int i) async {
    if (i < 0 || i >= a.versions.length) return;
    final v = Map<String, dynamic>.from(a.versions[i]);
    final n = a.versionNo(i);
    _pushVersion(a);
    a.verNote = 'Fassung $n zurückgeholt';
    a.title = '${v['title'] ?? a.title}';
    a.html = '${v['html'] ?? a.html}';
    a.fields = [for (final f in (v['fields'] as List? ?? const [])) if (f is Map) MiniField.fromJson(f.cast())];
    a.chart = v['chart'] as String?;
    a.custom = v['custom'] == true;
    a.updated = DateTime.now();
    a.rev++;
    await save();
    notifyListeners();
  }

  /// Nur umbenennen – keine neue Fassung
  Future<void> rename(MiniApp a, String title) async {
    final t = title.trim();
    if (t.isEmpty || t == a.title) return;
    a.title = t;
    a.updated = DateTime.now();
    await save();
    notifyListeners();
  }

  /// Daten aus der App selbst (keine Neuladung der Ansicht)
  Future<bool> setData(MiniApp a, Object? d, {bool external = false}) async {
    if (d is! Map) return false;
    final s = jsonEncode(d);
    if (s.length > maxDataBytes) return false;
    a.data = (jsonDecode(s) as Map).cast<String, dynamic>();
    a.updated = DateTime.now();
    if (external) a.rev++;
    await save();
    notifyListeners();
    return true;
  }

  Future<void> remove(MiniApp a) async {
    apps.remove(a);
    await save();
    notifyListeners();
  }

  MiniApp? bySource(String src) => apps.where((a) => a.source == src).firstOrNull;

  /// Adressen anfragen – freigegeben werden sie erst vom Nutzer in der App
  Future<void> requestHosts(MiniApp a, List<String> hosts) async {
    final want = [for (final h in normalizeHosts(hosts)) if (!a.hosts.contains(h)) h];
    a.wantedHosts = {...a.wantedHosts, ...want}.toList();
    await save();
    notifyListeners();
  }

  Future<void> allowHosts(MiniApp a) async {
    a.hosts = {...a.hosts, ...a.wantedHosts}.toList();
    a.wantedHosts = [];
    await save();
    notifyListeners();
  }

  Future<void> denyHosts(MiniApp a) async {
    a.wantedHosts = [];
    await save();
    notifyListeners();
  }

  Future<void> revokeHost(MiniApp a, String host) async {
    a.hosts = [...a.hosts]..remove(host);
    await save();
    notifyListeners();
  }

  /// Paket aus der Galerie übernehmen (neu) oder eine vorhandene Kopie auf die neue Fassung bringen – Einträge bleiben.
  Future<MiniApp> install(MiniAppPackage p, {required String source, int? version}) async {
    final have = bySource(source);
    if (have == null) {
      final a = await create(title: p.title, fields: p.fields, chart: p.chart, html: p.html, source: source, sourceVersion: version, prompt: p.prompt);
      if (p.hosts.isNotEmpty) await requestHosts(a, p.hosts);
      return a;
    }
    if (p.hosts.any((h) => !have.hosts.contains(h))) await requestHosts(have, p.hosts);
    await revise(have, 'Fassung ${version ?? ''} aus der Galerie'.trim(), (a) {
      a.title = p.title;
      a.fields = p.fields;
      a.chart = p.chart;
      a.custom = p.html != null;
      if (p.html != null) a.html = p.html!;
      a.prompt = p.prompt;
      a.sourceVersion = version;
    });
    return have;
  }
}

/// Bauplan einer Mini-App ohne Daten – zum Teilen und für die mitgelieferten Start-Apps.
class MiniAppPackage {
  const MiniAppPackage({required this.title, this.description = '', this.fields = const [], this.chart, this.html, this.hosts = const [], this.prompt});

  /// Auftrags-Interactive: gespeicherte Anweisung, Eingaben = [fields]
  final String? prompt;

  /// Internet-Adressen, die die App braucht (werden beim Übernehmen angefragt, nicht freigegeben)
  final List<String> hosts;
  final String title;
  final String description;
  final List<MiniField> fields;
  final String? chart;

  /// nur bei eigener Seite (sonst aus der Vorlage)
  final String? html;

  factory MiniAppPackage.of(MiniApp a, {String description = ''}) =>
      MiniAppPackage(
          title: a.title,
          description: description,
          fields: a.fields,
          chart: a.chart,
          html: a.custom ? a.html : null,
          hosts: a.custom ? a.hosts : const [],
          prompt: a.prompt);

  /// Als ZIP (miniapp.json) – so nimmt die Team-Bibliothek des Servers Pakete an. Daten gehen nie mit.
  Uint8List toZip() {
    final arc = Archive()
      ..addFile(ArchiveFile.string(
          'miniapp.json',
          jsonEncode({
            'format': 'junels-miniapp/1',
            'title': title,
            'description': description,
            'fields': [for (final f in fields) f.toJson()],
            if (chart != null) 'chart': chart,
            if (html != null) 'html': html,
            if (hosts.isNotEmpty) 'hosts': hosts,
            if (prompt != null) 'prompt': prompt,
          })));
    return Uint8List.fromList(ZipEncoder().encodeBytes(arc));
  }

  static MiniAppPackage? fromZip(List<int> bytes) {
    try {
      final arc = ZipDecoder().decodeBytes(bytes);
      final f = arc.files.where((x) => x.isFile && x.name.split('/').last == 'miniapp.json').firstOrNull;
      if (f == null) return null;
      final j = (jsonDecode(utf8.decode(f.content as List<int>)) as Map).cast<String, dynamic>();
      final fields = [for (final x in (j['fields'] as List? ?? const [])) if (x is Map) MiniField.fromJson(x.cast())];
      final html = j['html'] as String?;
      final prompt = j['prompt'] as String?;
      if (fields.isEmpty && html == null && prompt == null) return null;
      return MiniAppPackage(
          title: '${j['title'] ?? 'Mini-App'}',
          description: '${j['description'] ?? ''}',
          fields: fields,
          chart: j['chart'] as String?,
          html: html,
          prompt: prompt,
          hosts: html == null ? const [] : normalizeHosts([for (final h in (j['hosts'] as List? ?? const [])) '$h']));
    } catch (_) {
      return null;
    }
  }

  /// Was die App darf – vor dem ersten Öffnen gezeigt
  String get permissions => prompt != null
      ? 'Auftrags-Interactive: eine gespeicherte Anweisung für Belvin. Beim Aufruf fragt es nach ${fields.map((f) => f.name).join(', ')} und startet einen Chat.'
      : html == null
      ? 'Aus der Belvin-Vorlage: Eingabe, Liste und Auswertung. Kein Netz, keine Daten außerhalb der App.'
      : hosts.isEmpty
          ? 'Eigene Seite (HTML/JavaScript) – läuft abgeschottet: kein Netz, keine Seiten von außen, nur ihre eigenen Daten.'
          : 'Eigene Seite (HTML/JavaScript) – abgeschottet, möchte aber Daten abfragen bei: ${hosts.join(', ')}. '
              'Das gibst du beim ersten Öffnen frei (oder nicht). Andere Adressen und deine übrigen Belvin-Daten bleiben gesperrt.';
}

/// Mitgelieferte Start-Apps („Von Belvin“)
final builtinMiniApps = <String, MiniAppPackage>{
  'gpx-tour': const MiniAppPackage(
      title: 'Touren-Karte (GPX)',
      description: 'GPX-Datei einlesen: Tour auf OpenStreetMap, Kilometer, Höhenmeter, Dauer, Höhenprofil – Start und Ziel in Google Maps.',
      html: gpxTourHtml,
      hosts: ['tile.openstreetmap.org']),
  'strichliste': const MiniAppPackage(
      title: 'Strichliste',
      description: 'Zählen wie mit Kreide auf der Tafel: vier Striche, der fünfte quer. Ab dem 3. Block wandern je zehn als Zähler neben das Thema.',
      html: tallyGadgetHtml),
  'training': MiniAppPackage(
      title: 'Trainings-Tracker',
      description: 'Läufe, Radtouren, Krafttraining – mit Wochen-Summe und Verlauf.',
      fields: MiniField.parseList('Datum:datum, Sport:auswahl:Laufen|Rad|Kraft|Schwimmen|Sonstiges, Distanz:zahl:km, Dauer:zahl:min, Gefühl:auswahl:gut|mittel|schwer, Notiz:text'),
      chart: 'Distanz'),
  'haushalt': MiniAppPackage(
      title: 'Haushaltsbuch',
      description: 'Ausgaben nach Kategorie, Summe der letzten 7 Tage.',
      fields: MiniField.parseList('Datum:datum, Betrag:zahl:€, Kategorie:auswahl:Lebensmittel|Wohnen|Mobilität|Freizeit|Gesundheit|Sonstiges, Wofür:text'),
      chart: 'Betrag'),
  'gewicht': MiniAppPackage(
      title: 'Gewicht',
      description: 'Gewicht eintragen und den Verlauf sehen.',
      fields: MiniField.parseList('Datum:datum, Gewicht:zahl:kg, Notiz:text'),
      chart: 'Gewicht'),
  'lesen': MiniAppPackage(
      title: 'Leseliste',
      description: 'Bücher mit Seiten und Bewertung.',
      fields: MiniField.parseList('Titel:text, Autor:text, Seiten:zahl, Bewertung:auswahl:★|★★|★★★|★★★★|★★★★★, Fertig:ja_nein'),
      chart: 'Seiten'),
  'einkauf': MiniAppPackage(
      title: 'Einkaufsliste',
      description: 'Was fehlt – mit Menge und Geschäft.',
      fields: MiniField.parseList('Was:text, Menge:text, Geschäft:auswahl:Supermarkt|Drogerie|Markt|Online, Erledigt:ja_nein')),
};

// ---------------------------------------------------------------- Abschottung & Brücke

/// Strenge Regeln für die Seite: kein Netz, keine fremden Skripte, keine Formulare nach außen, keine Rahmen.
/// Bilder (z. B. Kartenkacheln) dürfen nur von freigegebenen Adressen kommen – sonst bleibt alles offline.
String miniAppCspFor(MiniApp a) => miniAppCspForHosts(a.hosts);

String miniAppCspForHosts(List<String> hosts) =>
    miniAppCsp.replaceFirst('img-src data: blob:;', 'img-src data: blob:${[for (final h in hosts) ' https://$h'].join()};');

const miniAppCsp = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; "
    "font-src data:; media-src data: blob:; connect-src 'none'; form-action 'none'; frame-src 'none'; base-uri 'none'";

/// Grundstile für eigene Seiten (Baustein): niedrige Spezifität (:where), damit die Seite alles überschreiben kann.
const miniAppBaseCss = '''
:where(:root){--bg:#f4f5f2;--card:#fff;--ink:#1c2420;--muted:#6b7a72;--acc:#2f8f6b;--acc2:#e3f2ea;--on-acc:#fff;--line:#e2e7e3;
--ok:#2f8f6b;--warn:#c98a16;--bad:#d1453b;--r:18px;--sh:0 1px 2px rgba(20,30,25,.06),0 8px 24px -12px rgba(20,30,25,.18);color-scheme:light dark}
@media (prefers-color-scheme:dark){:where(:root){--bg:#181c1e;--card:#22282b;--ink:#eef2ef;--muted:#9fada6;--acc:#6fcf9f;--acc2:#20352b;--on-acc:#0d1a14;
--line:#323a3e;--ok:#6fcf9f;--warn:#f0b84a;--bad:#ff7a6b;--sh:0 1px 2px rgba(0,0,0,.3),0 10px 28px -14px rgba(0,0,0,.6)}}
:where(*,*::before,*::after){box-sizing:border-box}
[hidden]{display:none!important}
:where(body){margin:0;padding:16px 16px calc(28px + env(safe-area-inset-bottom));background:var(--bg);color:var(--ink);
font:16px/1.45 -apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,Roboto,sans-serif;-webkit-font-smoothing:antialiased;-webkit-tap-highlight-color:transparent}
:where(h1){font-size:24px;line-height:1.15;letter-spacing:-.02em;font-weight:800;margin:4px 0 6px}
:where(h2){font-size:13px;text-transform:uppercase;letter-spacing:.08em;color:var(--muted);font-weight:700;margin:22px 0 8px}
:where(h3){font-size:17px;margin:0 0 6px}
:where(p){margin:6px 0}
:where(button){-webkit-appearance:none;appearance:none;border:0;border-radius:14px;min-height:46px;padding:12px 18px;font:650 15px/1.2 inherit;font-family:inherit;
background:var(--acc);color:var(--on-acc);cursor:pointer;transition:transform .12s,filter .12s;touch-action:manipulation}
:where(button:active){transform:scale(.97);filter:brightness(.95)}
:where(button.ghost){background:var(--card);color:var(--ink);border:1px solid var(--line)}
:where(button.soft){background:var(--acc2);color:var(--acc)}
:where(button.danger){background:transparent;color:var(--bad);border:1px solid var(--line)}
:where(button.big){width:100%;min-height:58px;font-size:17px;border-radius:18px}
:where(button.icon){min-height:44px;width:44px;padding:0;border-radius:50%;font-size:20px}
:where(button:disabled){opacity:.45}
:where(input,select,textarea){width:100%;padding:12px 14px;min-height:46px;border-radius:12px;border:1px solid var(--line);background:var(--card);color:var(--ink);font:inherit;outline:none}
:where(input:focus,select:focus,textarea:focus){border-color:var(--acc);box-shadow:0 0 0 3px var(--acc2)}
:where(label){display:block;font-size:13px;color:var(--muted);font-weight:600;margin:12px 0 6px}
:where(.top){display:flex;align-items:flex-start;justify-content:space-between;gap:12px;margin:0 0 14px}
:where(.top .sub,.sub){color:var(--muted);font-size:14px}
:where(.card){background:var(--card);border:1px solid var(--line);border-radius:var(--r);padding:16px;margin:12px 0;box-shadow:var(--sh)}
:where(.row){display:flex;gap:10px;flex-wrap:wrap;align-items:center}
:where(.row>*){flex:1}
:where(.grid2){display:grid;grid-template-columns:1fr 1fr;gap:10px}
:where(.stats){display:grid;grid-template-columns:repeat(auto-fit,minmax(96px,1fr));gap:10px;margin:12px 0}
:where(.stat){background:var(--card);border:1px solid var(--line);border-radius:16px;padding:12px;text-align:center;box-shadow:var(--sh)}
:where(.stat b){display:block;font-size:22px;letter-spacing:-.02em}:where(.stat span){font-size:12px;color:var(--muted)}
:where(.hero){text-align:center;padding:18px 8px}
:where(.hero b){display:block;font-size:56px;line-height:1;font-weight:800;letter-spacing:-.04em;font-variant-numeric:tabular-nums}
:where(.hero span){color:var(--muted);font-size:14px}
:where(.badge){display:inline-flex;align-items:center;gap:6px;padding:5px 11px;border-radius:999px;background:var(--acc2);color:var(--acc);font-weight:700;font-size:13px;white-space:nowrap}
:where(.chips){display:flex;gap:8px;flex-wrap:wrap;margin:8px 0}
:where(.chip){padding:8px 14px;min-height:38px;border-radius:999px;border:1px solid var(--line);background:var(--card);color:var(--ink);font-weight:600;font-size:14px}
:where(.chip.on){background:var(--acc);border-color:var(--acc);color:var(--on-acc)}
:where(.seg){display:flex;background:var(--acc2);border-radius:14px;padding:4px;gap:4px}
:where(.seg button){flex:1;min-height:38px;background:transparent;color:var(--ink);font-weight:600}
:where(.seg button.on){background:var(--card);box-shadow:var(--sh)}
:where(.list){background:var(--card);border:1px solid var(--line);border-radius:var(--r);overflow:hidden;box-shadow:var(--sh);margin:12px 0}
:where(.item){display:flex;align-items:center;gap:12px;padding:13px 16px;border-bottom:1px solid var(--line)}
:where(.item:last-child){border-bottom:0}
:where(.item .main){flex:1;min-width:0}:where(.item small){display:block;color:var(--muted);font-size:13px}
:where(.actions){position:sticky;bottom:0;display:flex;gap:10px;padding:12px 0 calc(4px + env(safe-area-inset-bottom));background:linear-gradient(transparent,var(--bg) 30%)}
:where(.actions>*){flex:1}
:where(.empty){text-align:center;color:var(--muted);padding:28px 12px}
:where(.empty b){display:block;font-size:40px;margin-bottom:6px}
:where(.muted){color:var(--muted);font-size:14px}
:where(.ok){color:var(--ok)}:where(.warn){color:var(--warn)}:where(.bad){color:var(--bad)}
:where(.pop){animation:jpop .25s ease}
@keyframes jpop{0%{transform:scale(.92)}60%{transform:scale(1.04)}100%{transform:none}}
:where(table.jt){width:100%;border-collapse:collapse;font-size:14px}:where(table.jt th,table.jt td){padding:9px 8px;border-bottom:1px solid var(--line);text-align:left}
:where(table.jt th){color:var(--muted);font-weight:600}
#jtoast{position:fixed;left:50%;bottom:calc(22px + env(safe-area-inset-bottom));transform:translateX(-50%) translateY(20px);opacity:0;transition:.25s;
background:var(--ink);color:var(--bg);padding:10px 16px;border-radius:12px;font-size:14px;font-weight:600;pointer-events:none;z-index:99;max-width:86vw;text-align:center}
#jtoast.on{opacity:1;transform:translateX(-50%)}
''';

/// Kleines Skript vor der Seite: Junels.load() / Junels.save(daten) über den Kanal „JunelsApp“.
const miniAppBridgeJs = r'''
window.Junels = {
  _cb: {}, _n: 0,
  load() { return new Promise(r => { const i = ++this._n; this._cb[i] = r; JunelsApp.postMessage(JSON.stringify({op: 'load', id: i})); }); },
  save(d) { JunelsApp.postMessage(JSON.stringify({op: 'save', data: d})); return Promise.resolve(true); },
  _reply(i, d) { const f = this._cb[i]; delete this._cb[i]; if (f) f(d); },
  // Internet nur über Belvin und nur zu freigegebenen Adressen: fetch(url, {method, body, headers}) → {status, text, type}
  fetch(url, o) {
    return new Promise((r, j) => {
      const i = ++this._n;
      this._cb[i] = d => (d && d.error) ? j(new Error(d.error)) : r(d);
      JunelsApp.postMessage(JSON.stringify({op: 'fetch', id: i, url: String(url), method: (o && o.method) || 'GET',
        body: (o && o.body != null) ? String(o.body) : null, headers: (o && o.headers) || {}}));
    });
  },
  // Datei wählen (Text, max. 10 MB): Junels.pickFile(['gpx']) → {name, text} oder null
  pickFile(ext) {
    return new Promise(r => { const i = ++this._n; this._cb[i] = r;
      JunelsApp.postMessage(JSON.stringify({op: 'pick', id: i, ext: ext || []})); });
  },
  // Diagramm: Junels.chart(el, {labels: [...], series: [{name, values: [...]}], type: 'line'|'bar', unit})
  chart(el, o) {
    o = o || {}; const ser = (o.series || []).filter(s => s && s.values && s.values.length), lab = o.labels || [];
    const cols = ['var(--acc,#3f8f6b)', '#e4572e', '#2e86de', '#f2a541', '#8e6bd6'];
    const all = [].concat(...ser.map(s => s.values)).filter(v => typeof v === 'number' && isFinite(v));
    if (!all.length) { el.innerHTML = '<div style="color:var(--muted,#888);font-size:13px">Noch keine Daten</div>'; return; }
    const W = 320, H = 170, L = 36, B = 22, mx = Math.max(...all, 0), mn = Math.min(...all, 0), r = (mx - mn) || 1;
    const n = Math.max(...ser.map(s => s.values.length)), X = i => L + (n < 2 ? (W - L) / 2 : i * (W - L - 8) / (n - 1)), Y = v => 8 + (mx - v) / r * (H - B - 8);
    const f = v => Math.abs(v) >= 1000 ? Math.round(v).toLocaleString('de-AT') : (Math.round(v * 10) / 10).toLocaleString('de-AT');
    let s = '<line x1="' + L + '" y1="' + Y(0) + '" x2="' + W + '" y2="' + Y(0) + '" stroke="currentColor" stroke-opacity=".2"/>'
      + '<text x="2" y="14" font-size="10" fill="currentColor" opacity=".6">' + f(mx) + (o.unit ? ' ' + o.unit : '') + '</text>'
      + '<text x="2" y="' + (H - B) + '" font-size="10" fill="currentColor" opacity=".6">' + f(mn) + '</text>';
    ser.forEach((sr, k) => { const c = sr.color || cols[k % cols.length];
      if (o.type === 'bar') { const bw = Math.max(4, (W - L) / n / (ser.length + 1));
        sr.values.forEach((v, i) => { if (typeof v !== 'number') return; const x = X(i) - bw * ser.length / 2 + k * bw;
          s += '<rect x="' + x.toFixed(1) + '" y="' + Math.min(Y(v), Y(0)).toFixed(1) + '" width="' + (bw - 2).toFixed(1) + '" height="' + Math.abs(Y(v) - Y(0)).toFixed(1) + '" rx="2" fill="' + c + '"/>'; });
      } else s += '<polyline fill="none" stroke="' + c + '" stroke-width="2.5" stroke-linejoin="round" points="'
        + sr.values.map((v, i) => typeof v === 'number' ? X(i).toFixed(1) + ',' + Y(v).toFixed(1) : '').filter(Boolean).join(' ') + '"/>'; });
    const step = Math.max(1, Math.ceil(n / 6));
    lab.forEach((l, i) => { if (i % step === 0) s += '<text x="' + X(i).toFixed(1) + '" y="' + (H - 6) + '" font-size="10" text-anchor="middle" fill="currentColor" opacity=".6">' + String(l).replace(/[<&]/g, '').slice(0, 10) + '</text>'; });
    const leg = ser.length > 1 ? '<div style="display:flex;gap:10px;font-size:12px;margin-top:4px">' + ser.map((sr, k) => '<span><b style="color:' + (sr.color || cols[k % cols.length]) + '">●</b> ' + String(sr.name || '').replace(/[<&]/g, '') + '</span>').join('') + '</div>' : '';
    el.innerHTML = '<svg viewBox="0 0 ' + W + ' ' + H + '" style="width:100%;height:auto;display:block">' + s + '</svg>' + leg;
  },
  // Tabelle: Junels.table(el, [{Spalte: Wert, …}], ['Spalte', …]?)
  table(el, rows, cols) {
    rows = rows || []; cols = cols || [...new Set([].concat(...rows.map(r => Object.keys(r || {}))))];
    const e = v => String(v == null ? '' : v).replace(/[<&]/g, c => c === '<' ? '&lt;' : '&amp;');
    el.innerHTML = rows.length ? '<table class="jt"><thead><tr>' + cols.map(c => '<th>' + e(c) + '</th>').join('') + '</tr></thead><tbody>'
      + rows.map(r => '<tr>' + cols.map(c => '<td>' + e((r || {})[c]) + '</td>').join('') + '</tr>').join('') + '</tbody></table>'
      : '<div style="color:var(--muted,#888);font-size:13px">Noch keine Einträge</div>';
  },
  // Rückfrage mit Ja/Nein (statt confirm): if (await Junels.confirm('Alles löschen?')) …
  confirm(text) {
    return new Promise(r => { const i = ++this._n; this._cb[i] = v => r(v === true);
      JunelsApp.postMessage(JSON.stringify({op: 'confirm', id: i, text: String(text || '')})); });
  },
  // Kurzer Hinweis unten (statt alert)
  toast(text) {
    let t = document.getElementById('jtoast');
    if (!t) { t = document.createElement('div'); t.id = 'jtoast'; document.body.appendChild(t); }
    t.textContent = String(text || ''); t.classList.add('on');
    clearTimeout(this._tt); this._tt = setTimeout(() => t.classList.remove('on'), 2200);
  },
  // Kurzes Vibrieren bei Tippen (wo möglich)
  tap() { try { navigator.vibrate && navigator.vibrate(8); } catch (e) {} },
  // Link außerhalb öffnen (Browser, Google Maps …) – fragt vorher nach
  open(url) { JunelsApp.postMessage(JSON.stringify({op: 'open', url: String(url)})); },
  // Karte mit OpenStreetMap-Kacheln (braucht Freigabe für tile.openstreetmap.org, sonst ohne Hintergrund):
  // Junels.map(element, {lines: [[[lat, lon], …]], markers: [{lat, lon, label, color}], color, height})
  map(el, o) {
    o = o || {};
    const lines = o.lines || [], marks = o.markers || [];
    const pts = [].concat(...lines, marks.map(m => [m.lat, m.lon]));
    el.innerHTML = '';
    el.style.position = 'relative'; el.style.overflow = 'hidden'; el.style.touchAction = 'none';
    el.style.background = el.style.background || '#dfe6e9'; el.style.borderRadius = el.style.borderRadius || '12px';
    if (!el.style.height) el.style.height = (o.height || 320) + 'px';
    const W = () => el.clientWidth || 320, H = () => el.clientHeight || 320;
    const px = (lat, lon, z) => { const s = 256 * Math.pow(2, z), r = lat * Math.PI / 180;
      return [(lon + 180) / 360 * s, (1 - Math.log(Math.tan(r) + 1 / Math.cos(r)) / Math.PI) / 2 * s]; };
    let z = 3, cx = 0, cy = 0;
    const fit = () => {
      if (!pts.length) { const p = px(47.5, 13.5, z); cx = p[0]; cy = p[1]; return; }
      let a = 90, b = -90, c = 180, d = -180;
      pts.forEach(p => { a = Math.min(a, p[0]); b = Math.max(b, p[0]); c = Math.min(c, p[1]); d = Math.max(d, p[1]); });
      for (z = 17; z > 2; z--) { const p1 = px(b, c, z), p2 = px(a, d, z); if (p2[0] - p1[0] < W() * 0.85 && p2[1] - p1[1] < H() * 0.85) break; }
      const p1 = px(b, c, z), p2 = px(a, d, z); cx = (p1[0] + p2[0]) / 2; cy = (p1[1] + p2[1]) / 2;
    };
    const tiles = document.createElement('div'); tiles.style.cssText = 'position:absolute;inset:0';
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none';
    const att = document.createElement('div');
    att.style.cssText = 'position:absolute;right:4px;bottom:3px;font:10px sans-serif;background:rgba(255,255,255,.75);color:#333;padding:1px 4px;border-radius:4px';
    att.textContent = '© OpenStreetMap';
    const ctl = document.createElement('div'); ctl.style.cssText = 'position:absolute;left:8px;top:8px;display:flex;flex-direction:column;gap:6px';
    const btn = (t, f) => { const b = document.createElement('button'); b.textContent = t;
      b.style.cssText = 'width:34px;height:34px;border-radius:10px;border:0;background:rgba(255,255,255,.92);color:#222;font:600 18px sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.25)';
      b.onclick = e => { e.stopPropagation(); f(); }; ctl.appendChild(b); };
    const zoomTo = nz => { nz = Math.max(2, Math.min(18, nz)); const f = Math.pow(2, nz - z); cx *= f; cy *= f; z = nz; draw(); };
    btn('+', () => zoomTo(z + 1)); btn('−', () => zoomTo(z - 1)); btn('⤢', () => { fit(); draw(); });
    el.append(tiles, svg, att, ctl);
    const draw = () => {
      const w = W(), h = H(), n = Math.pow(2, z), x0 = cx - w / 2, y0 = cy - h / 2;
      tiles.innerHTML = '';
      if (o.tiles !== false) {
        for (let tx = Math.floor(x0 / 256); tx <= Math.floor((x0 + w) / 256); tx++)
          for (let ty = Math.floor(y0 / 256); ty <= Math.floor((y0 + h) / 256); ty++) {
            if (ty < 0 || ty >= n) continue;
            const img = new Image(); img.alt = '';
            img.style.cssText = 'position:absolute;width:256px;height:256px;left:' + (tx * 256 - x0) + 'px;top:' + (ty * 256 - y0) + 'px';
            img.onerror = () => img.remove();
            img.src = 'https://tile.openstreetmap.org/' + z + '/' + (((tx % n) + n) % n) + '/' + ty + '.png';
            tiles.appendChild(img);
          }
      }
      const P = (lat, lon) => { const q = px(lat, lon, z); return [(q[0] - x0).toFixed(1), (q[1] - y0).toFixed(1)]; };
      let s = '';
      lines.forEach(l => {
        const pl = l.map(p => P(p[0], p[1]).join(',')).join(' ');
        s += '<polyline fill="none" stroke="#fff" stroke-opacity=".8" stroke-width="7" stroke-linejoin="round" stroke-linecap="round" points="' + pl + '"/>'
          + '<polyline fill="none" stroke="' + (o.color || '#e4572e') + '" stroke-width="4" stroke-linejoin="round" stroke-linecap="round" points="' + pl + '"/>';
      });
      marks.forEach(m => { const q = P(m.lat, m.lon);
        s += '<circle cx="' + q[0] + '" cy="' + q[1] + '" r="8" fill="' + (m.color || '#2e86de') + '" stroke="#fff" stroke-width="3"/>';
        if (m.label) s += '<text x="' + (+q[0] + 12) + '" y="' + (+q[1] + 4) + '" font-size="12" font-family="sans-serif" font-weight="700" fill="#222" stroke="#fff" stroke-width="3" paint-order="stroke">'
          + String(m.label).replace(/[<&]/g, '') + '</text>'; });
      svg.innerHTML = s;
    };
    let drag = null;
    el.addEventListener('pointerdown', e => { if (e.target.tagName === 'BUTTON') return; drag = [e.clientX, e.clientY]; el.setPointerCapture(e.pointerId); });
    el.addEventListener('pointermove', e => { if (!drag) return; cx -= e.clientX - drag[0]; cy -= e.clientY - drag[1]; drag = [e.clientX, e.clientY]; draw(); });
    el.addEventListener('pointerup', () => drag = null);
    el.addEventListener('wheel', e => { e.preventDefault(); zoomTo(z + (e.deltaY < 0 ? 1 : -1)); }, {passive: false});
    el.addEventListener('dblclick', () => zoomTo(z + 1));
    fit(); draw();
    try { new ResizeObserver(() => draw()).observe(el); } catch (e) {}
    return {redraw: draw, fit: () => { fit(); draw(); }};
  }
};
// alert/confirm/prompt gibt es in der App-Ansicht nicht: Hinweis statt alert, confirm fragt nicht (immer „ja“) –
// Interactives sollen await Junels.confirm(...) verwenden.
window.alert = t => Junels.toast(t);
window.confirm = () => true;
window.prompt = () => null;
try { Object.defineProperty(window, 'localStorage', {get() { throw new Error('Speicher: bitte Junels.save verwenden'); }}); } catch (e) {}
''';

/// Seite für die Ansicht: Abschottung + Brücke vorne einfügen (auch bei vom Modell geschriebenem HTML).
String miniAppDocument(MiniApp a, {String testHook = ''}) => miniAppDocumentFor(a.html, miniAppCspFor(a), testHook: testHook);

/// Wie [miniAppDocument], für eine Seite, die (noch) nicht gespeichert ist – z. B. im Selbsttest des Interactive-Bauers.
String miniAppDocumentFor(String page, String csp, {String testHook = ''}) {
  final head = '<meta http-equiv="Content-Security-Policy" content="$csp">'
      '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">'
      '${testHook.isEmpty ? '' : '<script>$testHook</script>'}'
      '<script>$miniAppBridgeJs</script><style>$miniAppBaseCss</style>';
  final html = page;
  final m = RegExp(r'<head[^>]*>', caseSensitive: false).firstMatch(html);
  if (m != null) return html.replaceRange(m.end, m.end, head);
  final b = RegExp(r'<html[^>]*>', caseSensitive: false).firstMatch(html);
  if (b != null) return html.replaceRange(b.end, b.end, '<head>$head</head>');
  return '<!doctype html><html><head><meta charset="utf-8">$head</head><body>$html</body></html>';
}

// ---------------------------------------------------------------- Vorlage

String _esc(String s) => const HtmlEscape().convert(s);

/// Fertige Seite aus der Vorlage: Eingabe, Liste, Auswertung und Verlauf – offline, ohne fremde Bibliotheken.
String miniAppTemplate(MiniApp a) {
  final cfg = jsonEncode({'title': a.title, 'fields': [for (final f in a.fields) f.toJson()], 'chart': a.chart});
  return '''<!doctype html>
<html lang="de"><head><meta charset="utf-8"><title>${_esc(a.title)}</title>
<style>
:root{--bg:#f6f5f1;--panel:#fff;--ink:#1d1d1b;--muted:#6b6a64;--line:#e3e1da;--acc:#2f8f6b;--acc2:#e7f3ee;--warn:#c0442b}
@media (prefers-color-scheme:dark){:root{--bg:#141413;--panel:#1f1f1d;--ink:#eceae4;--muted:#a3a19a;--line:#33322f;--acc:#5cc29a;--acc2:#1d3029;--warn:#ff7a5c}}
*{box-sizing:border-box}body{margin:0;font:16px/1.4 -apple-system,system-ui,Roboto,sans-serif;background:var(--bg);color:var(--ink);padding:16px 16px 40px}
h1{font-size:22px;margin:4px 0 14px}h2{font-size:14px;text-transform:uppercase;letter-spacing:.06em;color:var(--muted);margin:22px 0 8px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:14px}
label{display:block;font-size:13px;color:var(--muted);margin:10px 0 4px}
input,select,textarea{width:100%;font:inherit;padding:10px 12px;border-radius:10px;border:1px solid var(--line);background:var(--bg);color:var(--ink)}
.row{display:flex;gap:10px}.row>div{flex:1}
button{font:inherit;border:0;border-radius:12px;padding:12px 16px;background:var(--acc);color:#fff;font-weight:600;width:100%;margin-top:14px}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:10px}
.stat b{display:block;font-size:22px}.stat span{font-size:12px;color:var(--muted)}
.item{display:flex;gap:10px;align-items:flex-start;padding:10px 0;border-bottom:1px solid var(--line)}.item:last-child{border:0}
.item .when{font-size:12px;color:var(--muted);min-width:76px}.item .what{flex:1}.item .del{background:none;color:var(--muted);width:auto;margin:0;padding:4px 8px;font-weight:400}
.item .del.sure{color:var(--warn)}.empty{color:var(--muted);text-align:center;padding:18px}
svg{width:100%;height:160px;display:block}.chk{display:flex;align-items:center;gap:8px}.chk input{width:auto}
</style></head><body>
<h1 id="t"></h1>
<div class="card"><form id="f"></form></div>
<div id="statsWrap"><h2>Überblick</h2><div class="stats" id="stats"></div></div>
<div id="chartWrap"><h2 id="ct"></h2><div class="card"><svg id="chart" viewBox="0 0 320 160" preserveAspectRatio="none"></svg></div></div>
<h2>Einträge</h2><div class="card" id="list"></div>
<script>
const CFG = $cfg;
let DATA = {entries: []};
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const num = v => { const n = parseFloat(String(v).replace(',', '.')); return isNaN(n) ? null : n; };
const fmt = n => (Math.round(n * 100) / 100).toLocaleString('de-AT');
const today = () => new Date().toISOString().slice(0, 10);
const DF = (CFG.fields.find(x => x.type === 'datum') || {}).name;
const dateOf = e => (DF && e[DF]) || e.t;
const when = e => { const d = new Date(dateOf(e)); return isNaN(d) ? '' : d.toLocaleDateString('de-AT', {day: '2-digit', month: '2-digit'}) + (DF && e[DF] ? '' : ' ' + d.toLocaleTimeString('de-AT', {hour: '2-digit', minute: '2-digit'})); };
document.getElementById('t').textContent = CFG.title;
function form() {
  const f = document.getElementById('f');
  f.innerHTML = CFG.fields.map((x, i) => {
    const id = 'f' + i, u = x.unit ? ' (' + esc(x.unit) + ')' : '';
    if (x.type === 'ja_nein') return '<label class="chk"><input type="checkbox" id="' + id + '"> ' + esc(x.name) + '</label>';
    let inp;
    if (x.type === 'auswahl') inp = '<select id="' + id + '"><option value=""></option>' + (x.options || []).map(o => '<option>' + esc(o) + '</option>').join('') + '</select>';
    else if (x.type === 'datum') inp = '<input type="date" id="' + id + '" value="' + today() + '">';
    else if (x.type === 'zahl') inp = '<input inputmode="decimal" id="' + id + '" placeholder="0">';
    else inp = '<input id="' + id + '">';
    return '<label for="' + id + '">' + esc(x.name) + u + '</label>' + inp;
  }).join('') + '<button type="submit">Eintragen</button>';
  f.onsubmit = ev => {
    ev.preventDefault();
    const e = {t: new Date().toISOString()};
    let any = false;
    CFG.fields.forEach((x, i) => {
      const el = document.getElementById('f' + i);
      let v = x.type === 'ja_nein' ? el.checked : el.value.trim();
      if (x.type === 'zahl') v = v === '' ? null : num(v);
      if (v !== null && v !== '') { e[x.name] = v; if (x.type !== 'datum') any = any || v !== false; }
    });
    if (!any) return;
    DATA.entries.push(e);
    Junels.save(DATA);
    form();
    render();
  };
}
function render() {
  const es = DATA.entries.slice().sort((a, b) => String(dateOf(b)).localeCompare(String(dateOf(a))));
  const list = document.getElementById('list');
  list.innerHTML = es.length ? es.slice(0, 200).map(e => {
    const parts = CFG.fields.filter(x => x.type !== 'datum' && e[x.name] !== undefined && e[x.name] !== '' && e[x.name] !== null)
      .map(x => x.type === 'ja_nein' ? (e[x.name] ? esc(x.name) : '') : (x.type === 'zahl' ? '<b>' + fmt(e[x.name]) + '</b>' + (x.unit ? ' ' + esc(x.unit) : '') + ' ' + esc(x.name) : esc(e[x.name])))
      .filter(Boolean);
    return '<div class="item"><div class="when">' + when(e) + '</div><div class="what">' + (parts.join(' · ') || '–') + '</div><button class="del" data-t="' + esc(e.t) + '">✕</button></div>';
  }).join('') : '<div class="empty">Noch keine Einträge – oben eintragen oder Belvin sagen, z. B. „trag 5 ein“.</div>';
  list.querySelectorAll('.del').forEach(b => b.onclick = () => {
    if (!b.classList.contains('sure')) { b.classList.add('sure'); b.textContent = 'löschen?'; return; }
    DATA.entries = DATA.entries.filter(e => e.t !== b.dataset.t);
    Junels.save(DATA); render();
  });
  const nums = CFG.fields.filter(x => x.type === 'zahl');
  const week = Date.now() - 7 * 864e5;
  const stats = [{l: 'Einträge', v: es.length}];
  nums.forEach(x => {
    const vs = es.map(e => num(e[x.name])).filter(v => v !== null);
    if (!vs.length) return;
    const sum = vs.reduce((a, b) => a + b, 0);
    const wk = es.filter(e => new Date(dateOf(e)) >= week).map(e => num(e[x.name])).filter(v => v !== null).reduce((a, b) => a + b, 0);
    stats.push({l: x.name + ' gesamt', v: fmt(sum) + (x.unit ? ' ' + x.unit : '')});
    stats.push({l: x.name + ' Schnitt', v: fmt(sum / vs.length) + (x.unit ? ' ' + x.unit : '')});
    stats.push({l: x.name + ' 7 Tage', v: fmt(wk) + (x.unit ? ' ' + x.unit : '')});
  });
  document.getElementById('stats').innerHTML = stats.slice(0, 10).map(s => '<div class="card stat"><b>' + esc(s.v) + '</b><span>' + esc(s.l) + '</span></div>').join('');
  const cf = CFG.chart || (nums[0] && nums[0].name);
  const pts = cf ? es.slice().reverse().map(e => num(e[cf])).filter(v => v !== null).slice(-30) : [];
  const cw = document.getElementById('chartWrap');
  cw.style.display = pts.length >= 2 ? '' : 'none';
  if (pts.length >= 2) {
    document.getElementById('ct').textContent = 'Verlauf ' + cf;
    const mn = Math.min(...pts), mx = Math.max(...pts), r = mx - mn || 1;
    const xy = pts.map((v, i) => [10 + i * 300 / (pts.length - 1), 150 - (v - mn) / r * 130]);
    document.getElementById('chart').innerHTML =
      '<polyline fill="none" stroke="var(--acc)" stroke-width="3" stroke-linejoin="round" points="' + xy.map(p => p.join(',')).join(' ') + '"/>' +
      xy.map(p => '<circle cx="' + p[0] + '" cy="' + p[1] + '" r="3.5" fill="var(--acc)"/>').join('') +
      '<text x="4" y="14" font-size="11" fill="var(--muted)">' + fmt(mx) + '</text><text x="4" y="158" font-size="11" fill="var(--muted)">' + fmt(mn) + '</text>';
  }
}
form();
Junels.load().then(d => { if (d && Array.isArray(d.entries)) DATA = d; render(); }).catch(() => render());
</script></body></html>''';
}

// ---------------------------------------------------------------- Werkzeug

/// Werte „Distanz=5; Dauer=30“ oder JSON {"Distanz":5} → Eintrag nach den Feldern der App.
Map<String, dynamic> parseMiniValues(MiniApp a, Object? raw) {
  final pairs = <String, Object?>{};
  if (raw is Map) {
    raw.forEach((k, v) => pairs['$k'] = v);
  } else {
    final s = '${raw ?? ''}'.trim();
    if (s.startsWith('{')) {
      try {
        (jsonDecode(s) as Map).forEach((k, v) => pairs['$k'] = v);
      } catch (_) {}
    }
    if (pairs.isEmpty) {
      // Komma trennt nur, wenn danach „Feld=“ kommt – „5,5“ bleibt eine Zahl
      for (final part in s.split(RegExp(r';|\n|,(?=\s*[^\d\s=,;][^=,;]*[=:])'))) {
        final m = RegExp(r'^\s*([^=:]+?)\s*[=:]\s*(.+?)\s*$').firstMatch(part);
        if (m != null) pairs[m.group(1)!] = m.group(2);
      }
    }
  }
  final e = <String, dynamic>{};
  final unknown = <String>[];
  pairs.forEach((k, v) {
    final f = a.fields.where((x) => x.name.toLowerCase() == k.toLowerCase().trim()).firstOrNull ??
        a.fields.where((x) => x.name.toLowerCase().startsWith(k.toLowerCase().trim()) || k.toLowerCase().contains(x.name.toLowerCase())).firstOrNull;
    if (f == null) {
      if (a.fields.isEmpty) e[k] = v;
      unknown.add(k);
      return;
    }
    if (f.type == 'zahl') {
      final n = double.tryParse('$v'.replaceAll(',', '.').replaceAll(RegExp(r'[^\d.\-]'), ''));
      if (n == null) throw ToolException('„$v“ ist keine Zahl für ${f.name}');
      e[f.name] = n == n.roundToDouble() ? n.toInt() : n;
    } else if (f.type == 'ja_nein') {
      e[f.name] = RegExp(r'^(ja|true|1|yes|x|erledigt)$', caseSensitive: false).hasMatch('$v'.trim());
    } else {
      e[f.name] = '$v';
    }
  });
  if (e.isEmpty) {
    throw ToolException('Keine passenden Werte. Felder der App: ${a.fields.map((f) => f.name).join(', ')}'
        '${unknown.isEmpty ? '' : ' (unbekannt: ${unknown.join(', ')})'}. Format: werte="Feld=Wert; Feld=Wert".');
  }
  return e;
}

/// Mini-Apps erstellen, ändern, Einträge ergänzen und lesen.
class MiniAppTool extends AgentTool {
  MiniAppTool(this.store, {this.onApp, this.convId});
  final MiniAppStore store;

  /// meldet die App an die laufende Antwort (Karte „Öffnen“ im Chat)
  final void Function(MiniApp a)? onApp;
  final String? Function()? convId;

  @override
  String get name => 'mini_app';
  @override
  String get title => 'Mini-App';
  @override
  String get keywords => 'mini-app app tracker werkzeug tagebuch protokoll log eintragen eintrag liste zähler bauen';
  @override
  String get description =>
      'Baut kleine Werkzeuge (Mini-Apps), die der Nutzer selbst bedient: Tracker, Protokolle, Listen mit Auswertung und Verlauf '
      '(z. B. Training, Gewicht, Ausgaben, Lesen). aktion=erstellen mit titel und felder („Distanz:zahl:km, Dauer:zahl:min, '
      'Gefühl:auswahl:gut|mittel|schlecht, Notiz:text“; Typen zahl, text, datum, auswahl, ja_nein). aktion=ändern ändert '
      'titel/felder (felder = vollständige neue Liste) einer App. aktion=eintragen ergänzt einen Eintrag (werte="Distanz=5; Dauer=30"). '
      'aktion=lesen zeigt Überblick und letzte Einträge, aktion=liste alle Apps. Mini-Apps sind offline; nur eigene Seiten (html) dürfen '
      'über await Junels.fetch(url) Adressen abfragen, die bei internet stehen und der Nutzer freigibt (z. B. Kurse, Fahrplan). '
      'Eigene Seiten (html) haben außerdem: await Junels.pickFile(["gpx"]) → {name, text} zum Einlesen einer Datei, '
      'Junels.open(url) für Links nach außen (Google Maps, Webseite) und Junels.map(element, {lines:[[[lat,lon],…]], markers:[{lat,lon,label}]}) '
      'für eine OpenStreetMap-Karte (internet="tile.openstreetmap.org"). Keine externen Skripte/CDNs (Leaflet & Co. laden nicht), '
      'kein localStorage. Für GPX-Touren gibt es das fertige Interactive „Touren-Karte (GPX)“.';
  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'was tun', values: ['erstellen', 'ändern', 'eintragen', 'lesen', 'liste']),
        ToolParam('app', ParamType.string, 'Name der Mini-App (bei ändern/eintragen/lesen)'),
        ToolParam('titel', ParamType.string, 'Titel (bei erstellen, optional bei ändern)'),
        ToolParam('felder', ParamType.string, 'Felder, kommagetrennt „Name:typ:einheit“'),
        ToolParam('diagramm', ParamType.string, 'Zahlenfeld für den Verlauf (optional)'),
        ToolParam('werte', ParamType.string, 'bei eintragen: „Feld=Wert; Feld=Wert“'),
        ToolParam('html', ParamType.string, 'nur für Sonderfälle: vollständige eigene Seite (Speichern nur über Junels.load()/Junels.save(daten))'),
        ToolParam('internet', ParamType.string,
            'nur mit html: Adressen (Hosts), die die Seite über await Junels.fetch(url) abfragen darf, kommagetrennt, z. B. "api.coingecko.com". Der Nutzer gibt sie beim Öffnen frei.'),
      ];

  String _overview(MiniApp a) {
    final es = a.entries;
    final b = StringBuffer('„${a.title}“ – ${es.length} Einträge. Felder: ${a.fields.map((f) => f.describe()).join(', ')}.');
    for (final f in a.fields.where((f) => f.type == 'zahl')) {
      final vs = [for (final e in es) if (e[f.name] is num) (e[f.name] as num).toDouble()];
      if (vs.isEmpty) continue;
      final sum = vs.reduce((x, y) => x + y);
      b.write('\n${f.name}: gesamt ${_n(sum)}${f.unit.isEmpty ? '' : ' ${f.unit}'}, Schnitt ${_n(sum / vs.length)}, letzter ${_n(vs.last)}');
    }
    if (es.isNotEmpty) {
      b.write('\nLetzte Einträge:');
      for (final e in es.reversed.take(10)) {
        final t = DateTime.tryParse('${e['t']}');
        final vals = [for (final f in a.fields) if (e[f.name] != null) '${f.name}=${e[f.name]}'];
        b.write('\n- ${t == null ? '' : '${t.day}.${t.month}. '}${vals.join(', ')}');
      }
    }
    return b.toString();
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final action = '${args['aktion'] ?? 'liste'}'.toLowerCase().replaceAll('ae', 'ä');
    String arg(String k) => '${args[k] ?? ''}'.trim();
    MiniApp need() {
      final a = store.find(arg('app'));
      if (a == null) {
        throw ToolException(store.apps.isEmpty
            ? 'Es gibt noch keine Mini-App – zuerst mit aktion=erstellen anlegen.'
            : 'Welche App? Vorhanden: ${store.apps.map((a) => a.title).join(', ')}');
      }
      return a;
    }

    switch (action) {
      case 'erstellen':
        final title = arg('titel').isEmpty ? (arg('app').isEmpty ? 'Mini-App' : arg('app')) : arg('titel');
        final html = arg('html');
        final fields = MiniField.parseList(arg('felder'));
        if (fields.isEmpty && html.isEmpty) throw ToolException('felder fehlt, z. B. felder="Distanz:zahl:km, Dauer:zahl:min, Notiz"');
        if (html.isNotEmpty && !html.contains('Junels.')) {
          throw ToolException('Eigene Seite muss ihre Daten mit Junels.load() und Junels.save(daten) speichern (kein localStorage, kein Netz).');
        }
        final chart = arg('diagramm').isEmpty ? null : fields.where((f) => f.name.toLowerCase() == arg('diagramm').toLowerCase()).firstOrNull?.name;
        final a = await store.create(title: title, fields: fields, chart: chart, html: html.isEmpty ? null : html, convId: convId?.call());
        final net = html.isEmpty ? const <String>[] : normalizeHosts(arg('internet').split(RegExp(r'[,\s]+')));
        if (net.isNotEmpty) await store.requestHosts(a, net);
        onApp?.call(a);
        return 'Mini-App „${a.title}“ erstellt${fields.isEmpty ? '' : ' mit ${fields.map((f) => f.describe()).join(', ')}'}. '
            '${net.isEmpty ? '' : 'Internet angefragt für ${net.join(', ')} – der Nutzer gibt das beim ersten Öffnen frei. '}'
            'Sie öffnet sich über die Karte unter der Antwort und liegt unter Dokumente → Apps. Einträge kann der Nutzer selbst machen '
            'oder dir sagen (dann aktion=eintragen).';
      case 'ändern':
        final a = need();
        final fields = arg('felder').isEmpty ? null : MiniField.parseList(arg('felder'));
        final html = arg('html');
        final what = [
          if (arg('titel').isNotEmpty && arg('titel') != a.title) 'Titel „${arg('titel')}“',
          if (fields != null) 'Felder: ${fields.map((f) => f.name).join(', ')}',
          if (arg('diagramm').isNotEmpty) 'Verlauf: ${arg('diagramm')}',
          if (html.isNotEmpty) 'eigene Seite',
        ];
        final net = normalizeHosts(arg('internet').split(RegExp(r'[,\s]+')));
        if (what.isEmpty && net.isNotEmpty && a.custom) {
          await store.requestHosts(a, net);
          return 'Internet für „${a.title}“ angefragt: ${net.join(', ')} – der Nutzer gibt das beim Öffnen der App frei.';
        }
        if (what.isEmpty) throw ToolException('Nichts zu ändern – titel, felder, diagramm, html oder internet angeben.');
        await store.revise(a, what.join(', '), (a) {
          if (arg('titel').isNotEmpty) a.title = arg('titel');
          if (fields != null && fields.isNotEmpty) a.fields = fields;
          if (arg('diagramm').isNotEmpty) a.chart = a.fields.where((f) => f.name.toLowerCase() == arg('diagramm').toLowerCase()).firstOrNull?.name;
          if (html.isNotEmpty) {
            a.html = html;
            a.custom = true;
          }
        });
        if (net.isNotEmpty && a.custom) await store.requestHosts(a, net);
        onApp?.call(a);
        return 'Mini-App „${a.title}“ geändert (Fassung ${a.version}: ${what.join(', ')}). Vorherige Fassung lässt sich in der App zurückholen; '
            'bisherige Einträge bleiben.';
      case 'eintragen':
        final a = need();
        final e = parseMiniValues(a, args['werte'] ?? '');
        final d = Map<String, dynamic>.from(a.data);
        d['entries'] = [...a.entries, {'t': DateTime.now().toIso8601String(), ...e}];
        if (!await store.setData(a, d, external: true)) throw ToolException('Daten zu groß');
        onApp?.call(a);
        return 'In „${a.title}“ eingetragen: ${e.entries.map((x) => '${x.key} ${x.value}').join(', ')}.\n${_overview(a)}';
      case 'lesen':
        final a = need();
        return _overview(a);
      default:
        if (store.apps.isEmpty) return 'Noch keine Mini-Apps.';
        return store.apps.map((a) => '- ${a.title}: ${a.entries.length} Einträge, Felder ${a.fields.map((f) => f.name).join(', ')}').join('\n');
    }
  }
}

// ---------------------------------------------------------------- Internet für Mini-Apps (nur freigegebene Adressen)

/// „https://api.example.com/x“, „API.example.com“ → „api.example.com“. Keine IP-Adressen, kein localhost, höchstens 5.
List<String> normalizeHosts(Iterable<String> raw) {
  final out = <String>[];
  for (var h in raw) {
    h = h.trim().toLowerCase();
    if (h.isEmpty) continue;
    if (h.contains('://')) h = Uri.tryParse(h)?.host ?? '';
    h = h.split('/').first.split(':').first.replaceFirst(RegExp(r'^\*\.'), '');
    if (!RegExp(r'^([a-z0-9-]+\.)+[a-z]{2,}$').hasMatch(h)) continue; // nur echte Namen, keine IPs
    if (h == 'localhost' || h.endsWith('.local') || h.endsWith('.internal')) continue;
    if (!out.contains(h)) out.add(h);
    if (out.length >= 5) break;
  }
  return out;
}

/// Darf die App diese Adresse abfragen? Nur https, nur freigegebene Hosts (samt Unterdomains).
bool miniAppHostAllowed(MiniApp a, Uri u) =>
    u.scheme == 'https' && a.hosts.any((h) => u.host.toLowerCase() == h || u.host.toLowerCase().endsWith('.$h'));

/// Abfrage für eine Mini-App über Belvin: ohne Cookies und Anmeldedaten, höchstens 512 KB, 15 s.
Future<Map<String, Object?>> miniAppFetch(MiniApp a, Map<String, dynamic> req, {void Function(String line)? log}) async {
  final u = Uri.tryParse('${req['url'] ?? ''}');
  if (u == null || !u.hasAuthority) return {'error': 'Ungültige Adresse'};
  if (!miniAppHostAllowed(a, u)) {
    log?.call('${a.title}: gesperrt ${u.scheme}://${u.host}');
    return {'error': 'Nicht freigegeben: ${u.host}. Freigegeben: ${a.hosts.isEmpty ? 'nichts' : a.hosts.join(', ')}'};
  }
  final method = '${req['method'] ?? 'GET'}'.toUpperCase();
  if (method != 'GET' && method != 'POST') return {'error': 'Nur GET und POST'};
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final r = await client.openUrl(method, u).timeout(const Duration(seconds: 10));
    r.followRedirects = false;
    final hdr = req['headers'];
    if (hdr is Map) {
      for (final e in hdr.entries) {
        final k = '${e.key}'.toLowerCase();
        if (k == 'accept' || k == 'content-type') r.headers.set(k, '${e.value}');
      }
    }
    final body = req['body'];
    if (method == 'POST' && body != null) r.add(utf8.encode('$body'.length > 65536 ? '$body'.substring(0, 65536) : '$body'));
    final res = await r.close().timeout(const Duration(seconds: 15));
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 15))) {
      bytes.addAll(chunk);
      if (bytes.length > 512 * 1024) return {'error': 'Antwort zu groß (über 512 KB)'};
    }
    log?.call('${a.title}: $method ${u.host}${u.path} → ${res.statusCode}');
    return {'status': res.statusCode, 'text': utf8.decode(bytes, allowMalformed: true), 'type': res.headers.contentType?.mimeType ?? ''};
  } catch (e) {
    return {'error': 'Abruf fehlgeschlagen: $e'};
  } finally {
    client.close(force: true);
  }
}

// ------------------------------------------------------------------------------------------ Auftrags-Interactives
// Gespeicherte Anweisung + Eingaben, die erst beim Aufruf abgefragt werden (Webseite, Text, Thema …).

/// Eingaben aus der Anweisung ableiten: Platzhalter {{Name}} / [NAME] zuerst, sonst typische Begriffe.
List<MiniField> promptInputs(String prompt) {
  final out = <MiniField>[];
  final seen = <String>{};
  void add(String name, String type) {
    final n = name.trim();
    if (n.isEmpty || !seen.add(n.toLowerCase()) || out.length >= 6) return;
    out.add(MiniField(n, type));
  }

  String typeFor(String n) => gadgetInputType(n);

  for (final m in RegExp(r'\{\{\s*([^}]{1,30}?)\s*\}\}|\[([A-ZÄÖÜ][A-ZÄÖÜa-zäöüß _-]{1,28})\]').allMatches(prompt)) {
    final n = (m.group(1) ?? m.group(2))!;
    final nice = n == n.toUpperCase() ? '${n[0]}${n.substring(1).toLowerCase()}' : n;
    add(nice, typeFor(nice));
  }
  if (out.isNotEmpty) return out;
  final l = prompt.toLowerCase();
  if (RegExp(r'webseite|website|\burl\b|landingpage|online-shop|homepage').hasMatch(l)) add('Webseite', 'link');
  if (RegExp(r'\b(den|einen|folgenden|diesen) text\b|\btext:|dokument|e-mail|entwurf').hasMatch(l)) add('Text', 'langtext');
  if (RegExp(r'\bthema\b').hasMatch(l)) add('Thema', 'text');
  if (RegExp(r'\bprodukt\b').hasMatch(l)) add('Produkt', 'text');
  if (RegExp(r'unternehmen|firma\b').hasMatch(l)) add('Unternehmen', 'text');
  if (RegExp(r'zielgruppe').hasMatch(l)) add('Zielgruppe', 'text');
  if (out.isEmpty) add('Eingabe', 'langtext');
  return out;
}

/// Sieht der Text wie eine fertige Anweisung (Prompt) aus statt wie ein Tracker-Wunsch?
bool looksLikePrompt(String s) {
  final t = s.trim().toLowerCase();
  if (RegExp(r'tracker|protokoll(iere)?|haushaltsbuch|tagebuch|liste (für|mit)|zähl|eintrag|eintragen|log\b').hasMatch(t) && t.length < 200) {
    return false;
  }
  return t.length >= 120 ||
      RegExp(r'^(du bist|agiere als|act as|you are|analysiere|erstelle|schreib|prüfe|übersetze|fasse)').hasMatch(t) ||
      RegExp(r'\{\{[^}]+\}\}').hasMatch(t);
}

/// Kurzer Name aus der Anweisung („Du bist ein erfahrener UX/UI-Designer …“ → „UX/UI-Designer“).
String promptTitle(String prompt) {
  final role = RegExp(r'du bist (?:ein|eine)?\s*(?:erfahrene[rn]?|professionelle[rn]?|kreative[rn]?|\s)*([A-ZÄÖÜ][\wÄÖÜäöüß/+-]{2,40})', caseSensitive: false)
      .firstMatch(prompt);
  if (role != null) return role.group(1)!;
  final first = prompt.trim().split(RegExp(r'[.\n:]')).first.trim();
  return first.length > 40 ? '${first.substring(0, 40).trim()} …' : (first.isEmpty ? 'Interactive' : first);
}

/// Nachricht an Belvin: Anweisung mit eingesetzten Eingaben (fehlende Platzhalter → Liste darunter).
String composeGadget(String prompt, List<MiniField> inputs, Map<String, String> values) {
  var text = prompt.trim();
  final rest = <String>[];
  for (final f in inputs) {
    final v = (values[f.name] ?? '').trim();
    var used = false;
    for (final ph in ['{{${f.name}}}', '{{ ${f.name} }}', '[${f.name.toUpperCase()}]', '[${f.name}]']) {
      if (text.contains(ph)) {
        text = text.replaceAll(ph, v.isEmpty ? '(nicht angegeben)' : v);
        used = true;
      }
    }
    if (!used && v.isNotEmpty) rest.add('- ${f.name}: $v');
  }
  if (rest.isNotEmpty) text = '$text\n\nEingaben:\n${rest.join('\n')}';
  return text;
}

/// Was im Chat als „Dein Auftrag“ steht: Interactive-Name und die Eingaben – nicht die ganze Anweisung.
String gadgetShown(String title, List<MiniField> inputs, Map<String, String> values) {
  final b = StringBuffer('🧩 $title');
  for (final f in inputs) {
    final v = (values[f.name] ?? '').trim();
    if (v.isEmpty) continue;
    b.write('\n${f.name}: ${v.length > 300 ? '${v.substring(0, 300)} …' : v}');
  }
  return b.toString();
}

/// Art einer Eingabe nach ihrem Namen: link (Webseite), langtext (Text, Mail …) oder text
String gadgetInputType(String name) {
  final l = name.toLowerCase();
  if (RegExp(r'webseite|website|url|link|seite|domain|shop').hasMatch(l)) return 'link';
  if (RegExp(r'text|inhalt|dokument|mail|entwurf|beschreibung|notizen').hasMatch(l)) return 'langtext';
  return 'text';
}

/// „Webseite:link, Zielgruppe, Text:langtext“ → Eingaben; leer → aus der Anweisung ableiten
List<MiniField> parseGadgetInputs(String list, String prompt) {
  final out = <MiniField>[];
  final seen = <String>{};
  for (final raw in list.split(RegExp(r'[,;\n]'))) {
    final parts = raw.split(':').map((x) => x.trim()).toList();
    final name = parts.first;
    if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
    final t = parts.length > 1 ? parts[1].toLowerCase() : '';
    final type = const {'link', 'langtext', 'text'}.contains(t)
        ? t
        : (t == 'url' || t == 'webseite' ? 'link' : (t == 'lang' || t == 'mehrzeilig' ? 'langtext' : gadgetInputType(name)));
    out.add(MiniField(name, type));
    if (out.length >= 8) break;
  }
  return out.isEmpty ? promptInputs(prompt) : out;
}

/// Beschreibt der Text ein Werkzeug mit eigener Oberfläche (Datei einlesen, Karte, Knöpfe …)? Dann ist es ein Interactive,
/// kein Skill – auch wenn es wie eine Anweisung („Du bist Entwickler … baue …“) formuliert ist.
bool looksLikeApp(String s) => RegExp(
        r'\bhtml\b|oberfläche|\bbutton|knopf|drag ?(&|und) ?drop|datei[^.]{0,40}(einles|auslesen|lesen|hochlad|wählen)|einlesen|auslesen|'
        r'hochladen|upload|openstreetmap|\bosm\b|leaflet|landkarte|\bkarte\b|\bmap\b|\bgpx\b|tracker|eingabefeld|formular|rechner|kalkulator|'
        r'diagramm|\bchart\b|dashboard|widget|anzeige über|infoleiste|mini-?app',
        caseSensitive: false)
    .hasMatch(s);

/// Wünscht sich der Text eine GPX-/Touren-Karte? Dafür gibt es das fertige Interactive „Touren-Karte (GPX)“.
bool wantsGpxGadget(String s) =>
    RegExp(r'\bgp[xu]\b|\.gp[xu]\b|gpx-|wanderroute|wandertour|tourdaten', caseSensitive: false).hasMatch(s) &&
    RegExp(r'karte|map|openstreetmap|\bosm\b|anzeig|darstell|km|höhenmeter|\bhm\b', caseSensitive: false).hasMatch(s);
