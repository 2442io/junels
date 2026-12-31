// Gerät bedienen (Mac: Belvin Helfer, Android: Bedienungshilfe): Belvin liest Fenster freigegebener Apps, klickt und tippt –
// über den „Belvin Helfer“, ein kleines Programm ohne Sandbox in der App (Belvin selbst bleibt in der Sandbox).
// Schutz: nur Apps mit „Bildschirm bedienen“ in der Freigabeliste, nie Bank/Shop/Zahlung, nie Passwörter,
// vor Senden/Kaufen/Löschen immer nachfragen, Esc bricht sofort ab.
// Der Helfer prüft jedes Ziel direkt vor dem Klick neu und meldet danach, ob sich etwas getan hat (effect: ja|nein|unklar).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/services.dart';

import 'app_control.dart';

/// Verbindung zum Belvin Helfer (127.0.0.1, geheimer Schlüssel).
class ComputerHelper {
  static const _ch = MethodChannel('junels/device');
  int _port = 0;
  String _token = '';
  bool _started = false;

  static bool get supported => Platform.isMacOS;

  /// Mac oder Android
  static bool get anywhere => Platform.isMacOS || Platform.isAndroid;

  bool get started => _started;

  /// Läuft der Helfer gerade?
  Future<bool> get running async => _started && await _ping();

  /// Von Hand starten (Einstellungen) – startet sonst automatisch beim ersten Einsatz.
  Future<void> start() => _ensure();

  Future<void> _ensure() async {
    if (_started && await _ping()) return;
    final r = Random.secure();
    _port = 41000 + r.nextInt(8000);
    _token = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
    try {
      await _ch.invokeMethod('helperStart', {'port': _port, 'token': _token});
    } on PlatformException catch (e) {
      throw ToolException('Belvin Helfer ließ sich nicht starten: ${e.message}');
    }
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (await _ping()) {
        _started = true;
        return;
      }
    }
    throw ToolException('Belvin Helfer antwortet nicht. Bitte Belvin neu starten und erneut versuchen.');
  }

  Future<bool> _ping() async {
    try {
      final r = await _send({'cmd': 'ping'}, timeout: const Duration(seconds: 1));
      return r['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _send(Map<String, Object?> req, {Duration timeout = const Duration(seconds: 30)}) async {
    final s = await Socket.connect(InternetAddress.loopbackIPv4, _port, timeout: const Duration(seconds: 2));
    try {
      s.write('${jsonEncode({...req, 'token': _token})}\n');
      await s.flush();
      final line = await s.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).first.timeout(timeout);
      return (jsonDecode(line) as Map).cast<String, dynamic>();
    } finally {
      s.destroy();
    }
  }

  /// Befehl ausführen; Fehler des Helfers als [ToolException].
  Future<Map<String, dynamic>> call(String cmd, [Map<String, Object?> args = const {}, Duration timeout = const Duration(seconds: 30)]) async {
    await _ensure();
    final r = await _send({'cmd': cmd, ...args}, timeout: timeout);
    if (r['ok'] != true) throw ToolException('${r['error'] ?? 'Fehler im Belvin Helfer'}');
    return r;
  }

  /// Freigaben (Bedienungshilfen, Bildschirmaufnahme) – mit [ask] fragt macOS danach.
  Future<({bool accessibility, bool screen})> permissions({bool ask = false, bool screen = false}) async {
    final r = await call(ask ? 'request' : 'status', {'screen': screen});
    return (accessibility: r['accessibility'] == true, screen: r['screen'] == true);
  }

  /// Neu starten: macOS gibt eine frisch erteilte Bildschirmaufnahme erst dem neu gestarteten Helfer.
  Future<void> restart() async {
    await quit();
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // der alte beendet sich nach 0,2 Sekunden
    try {
      await _ensure();
    } on ToolException {
      // macOS war mit dem Beenden noch nicht fertig
      await Future<void>.delayed(const Duration(seconds: 2));
      await _ensure();
    }
  }

  /// Den Helfer im Finder zeigen – von dort lässt er sich in die Liste der Systemeinstellungen ziehen.
  Future<void> reveal() => _ch.invokeMethod('helperReveal');

  Future<void> quit() async {
    if (!_started) return;
    try {
      await _send({'cmd': 'quit'}, timeout: const Duration(seconds: 1));
    } catch (_) {}
    _started = false;
  }
}

/// Android: dieselben Befehle, ausgeführt von der Bedienungshilfe in Belvin selbst (JunelsHands.kt).
class AndroidHelper extends ComputerHelper {
  @override
  bool get started => true;
  @override
  Future<bool> get running async => true;
  @override
  Future<void> start() async {}
  @override
  Future<void> restart() async {}
  @override
  Future<void> reveal() async {}
  @override
  Future<void> quit() async {}

  @override
  Future<Map<String, dynamic>> call(String cmd, [Map<String, Object?> args = const {}, Duration timeout = const Duration(seconds: 30)]) async {
    final r = await ComputerHelper._ch.invokeMapMethod<String, dynamic>('hands', {'cmd': cmd, ...args}).timeout(timeout);
    if (r == null || r['ok'] != true) throw ToolException('${r?['error'] ?? 'Die Bedienungshilfe antwortet nicht'}');
    return r;
  }
}

/// Stelle aus der Antwort eines Bildmodells, 0–1000 über das Bild (x von links, y von oben) – null, wenn nichts gefunden.
/// Kennt {"x":…,"y":…}, point/bbox_2d (x zuerst) und box_2d (Gemma: y zuerst), auch als Anteil 0–1.
(double, double)? parsePoint(String raw) {
  final t = raw.replaceAll('```json', '').replaceAll('```', '');
  double? num1(String? v) => v == null ? null : double.tryParse(v);
  const n = r'(-?\d+(?:\.\d+)?)';
  double? x, y;
  final named = RegExp('"?x"?\\s*[:=]\\s*$n\\D+?"?y"?\\s*[:=]\\s*$n', caseSensitive: false).firstMatch(t);
  if (named != null) {
    x = num1(named.group(1));
    y = num1(named.group(2));
  } else {
    final box = RegExp('[\\[(]\\s*$n\\s*,\\s*$n\\s*,\\s*$n\\s*,\\s*$n\\s*[\\])]').firstMatch(t);
    final point = RegExp('[\\[(]\\s*$n\\s*,\\s*$n\\s*[\\])]').firstMatch(t);
    if (box != null) {
      final a = (num1(box.group(1))! + num1(box.group(3))!) / 2, b = (num1(box.group(2))! + num1(box.group(4))!) / 2;
      (x, y) = t.contains('box_2d') && !t.contains('bbox_2d') ? (b, a) : (a, b);
    } else if (point != null) {
      x = num1(point.group(1));
      y = num1(point.group(2));
    }
  }
  if (x == null || y == null || x < 0 || y < 0 || x > 1000 || y > 1000) return null;
  if (x <= 1 && y <= 1) return x == 0 && y == 0 ? null : (x * 1000, y * 1000);
  return (x, y);
}

/// Werkzeug „computer“: Fenster lesen, klicken, tippen, Tasten, Bildschirmfoto.
class ComputerTool extends AgentTool {
  ComputerTool({
    required this.helper,
    required this.allowed,
    required this.confirm,
    required this.unattended,
    required this.describeImage,
    required this.tempDir,
    this.supported = _onMac,
    this.english = _german,
    this.allow,
    this.android = false,
  });

  static bool _german() => false;
  static bool _onMac() => ComputerHelper.anywhere;

  final ComputerHelper helper;
  final List<AllowedApp> Function() allowed;

  /// Nachfrage beim Nutzer (true = ausführen).
  final Future<bool> Function(String text) confirm;
  final bool Function() unattended;
  final Future<String> Function(String path, String question) describeImage;
  final Future<Directory> Function() tempDir;
  final bool Function() supported;

  /// Noch nicht erlaubte App: fragt den Nutzer und erlaubt sie (null = nicht installiert oder abgelehnt).
  final Future<AllowedApp?> Function(String name)? allow;
  final bool android;

  /// App, die vorne war, als der Auftrag vom Symbol kam
  (String, String)? front;

  /// Wurde in diesem Lauf etwas bedient?
  bool touched = false;

  /// „Ändern“ statt Ja oder Nein: was der Nutzer anders haben will
  String changed = '';
  int _step = 0;

  ToolException _refused(String what) {
    final c = changed;
    changed = '';
    return c.isEmpty ? ToolException('$what Nicht erneut versuchen.') : ToolException('Noch nicht ausgeführt. Der Nutzer möchte es anders: „$c“. Setz das um und versuch es dann.');
  }

  /// Antworten an den Nutzer („Zeig Nummern“) auf Englisch
  final bool Function() english;
  String _t(String de, String en) => english() ? en : de;

  String? _app; // Bundle-ID der App, deren Fenster zuletzt gelesen wurde
  Map<int, String> _labels = {};

  /// Letzter Klick ohne sichtbare Wirkung – derselbe wird nicht gleich noch einmal ausgeführt.
  String? _dead;

  List<AllowedApp> get _apps => allowed().where((a) => a.computer && !a.sensitive).toList();

  @override
  String get name => 'computer';
  @override
  String get title => 'Computer bedienen';
  @override
  String get keywords => 'klicken tippen fenster app bedienen ausfüllen menü knopf mac computer bildschirm';

  @override
  String get description =>
      'Bedient ${android ? 'Apps auf diesem Handy oder Tablet' : 'Programme auf diesem Mac'} wie ein Mensch. ${front == null ? '' : 'Gerade offen: „${front!.$1}“. '}Ablauf: lesen (zeigt Knöpfe und Felder mit Nummern) → '
      'klicken / tippen mit nr → das Ergebnis zeigt den neuen Stand. aktion: oeffnen, lesen, klicken, doppelklick, tippen '
      '(text in Feld nr, ersetzt den Inhalt), taste (text = ${android ? '"return" nach dem Tippen, "zurück" oder "home"' : 'z. B. "return", "tab", "cmd+s", "esc"'}), scrollen (text = runter/hoch), '
      'bild (Bildschirmfoto beschreiben, wenn lesen nichts Brauchbares zeigt), bildklick (nur wenn lesen den Knopf nicht zeigt: '
      'text = was angeklickt werden soll, z. B. „blauer Knopf Weiter unten rechts“), fertig (am Ende). '
      'Steht im Ergebnis „keine sichtbare Wirkung“, nicht wiederholen, sondern neu lesen oder einen anderen Weg nehmen. '
      'Freigegeben: ${_apps.isEmpty ? '(keine)' : _apps.map((a) => a.name).join(', ')}. ${allow == null ? '' : 'Andere Apps einfach öffnen: Belvin fragt den Nutzer dann um Erlaubnis. '}'
      'Nie Passwörter eintippen; Senden, Kaufen und Löschen fragt Belvin vorher nach.';

  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'Was tun',
            values: ['oeffnen', 'lesen', 'klicken', 'doppelklick', 'tippen', 'taste', 'scrollen', 'bild', 'bildklick', 'fertig']),
        ToolParam('app', ParamType.string, 'App-Name (bei oeffnen/lesen/bild; sonst "")'),
        ToolParam('nr', ParamType.integer, 'Nummer des Elements aus „lesen“ (sonst 0)'),
        ToolParam('text', ParamType.string, 'Text zum Tippen, Tastenkürzel oder Richtung (sonst "")'),
      ];

  @override
  Duration? get timeout => const Duration(minutes: 3);

  Future<AllowedApp> _find(String name) async {
    try {
      return _known(name);
    } on ToolException {
      final wanted = name.trim().isEmpty && _app == null ? front?.$1 ?? '' : name.trim();
      if (wanted.isEmpty || allow == null) rethrow;
      return await allow!(wanted) ?? (throw _notAllowed(wanted));
    }
  }

  AllowedApp _known(String name) {
    final n = (name.trim().isEmpty && _app == null ? front?.$1 ?? '' : name).trim().toLowerCase();
    final list = _apps;
    final hit = list.where((a) => a.name.toLowerCase() == n || a.id.toLowerCase() == n).firstOrNull ??
        (n.isEmpty ? null : list.where((a) => a.name.toLowerCase().contains(n) || n.contains(a.name.toLowerCase())).firstOrNull);
    if (hit != null) return hit;
    if (_app != null && n.isEmpty) return list.firstWhere((a) => a.id == _app, orElse: () => throw _notAllowed(name));
    throw _notAllowed(name);
  }

  ToolException _notAllowed(String name) => ToolException(
      '„$name“ darf Belvin nicht bedienen. Freigegeben: ${_apps.isEmpty ? 'keine' : _apps.map((a) => a.name).join(', ')}. '
      'Hinweis für den Nutzer: Agent → ${android ? 'Gerät steuern' : 'Mac steuern'} einschalten.');

  static final _risky = RegExp(
      r'senden|absenden|abschicken|send|posten|post\b|veröffentlich|publish|teilen|share|kauf|buy|bestell|order|bezahl|pay|zahlung|'
      r'checkout|kasse|überweis|transfer|abonn|subscri|lösch|delete|entfern|remove|papierkorb|trash|leeren|empty|formatier|'
      r'zurücksetzen|reset|deinstall|uninstall|unterschreib|sign\b|bestätig|confirm|akzeptier|accept|zustimm|agree',
      caseSensitive: false);

  static final _secret = RegExp(r'\b(?:\d[ -]?){13,19}\b|\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){3,7}\b|passwor|kennwort|\bpin\b|\btan\b',
      caseSensitive: false);

  Future<String> _read({bool activate = true}) async {
    final r = await helper.call('read', {'app': _app, 'activate': activate, 'keep': true});
    final text = '${r['text'] ?? ''}';
    _labels = {
      for (final m in RegExp(r'^\[(\d+)\] (.*)$', multiLine: true).allMatches(text)) int.parse(m.group(1)!): m.group(2)!,
    };
    final shown = text.length > 6000 ? '${text.substring(0, 6000)}\n… (gekürzt)' : text;
    return 'Fenster „${r['title'] ?? ''}“:\n${shown.isEmpty ? '(keine lesbaren Elemente – versuch aktion bild, danach bildklick)' : shown}';
  }

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    if (!supported()) throw ToolException('Das gibt es nur am Mac und auf Android.');
    if (unattended()) throw ToolException('Computer bedienen nur, wenn du selbst dabei bist – nicht in Prozessen oder geplanten Aufgaben.');
    final action = '${args['aktion'] ?? 'lesen'}'.trim();
    final appName = '${args['app'] ?? ''}'.trim();
    final nr = int.tryParse('${args['nr'] ?? 0}') ?? 0;
    final text = '${args['text'] ?? ''}';

    if (!touched) _step = 0;
    touched = true;
    if (action == 'fertig') {
      await helper.call('done');
      return 'Erledigt.';
    }
    if (action == 'oeffnen' || action == 'lesen' || action == 'bild' || action == 'bildklick' || appName.isNotEmpty) {
      _app = (await _find(appName)).id;
    }
    final appId = _app;
    if (appId == null) throw ToolException('Erst eine App lesen: aktion lesen mit app.');
    final app = _apps.where((a) => a.id == appId).firstOrNull ?? (throw _notAllowed(appName));
    if (app.confirm && action != 'lesen' && action != 'bild' && action != 'bildklick' && !await confirm('Belvin möchte in „${app.name}“: $action ${nr > 0 ? '[$nr] ${_labels[nr] ?? ''}' : ''} $text'.trim())) {
      throw _refused('Der Nutzer hat die Aktion abgelehnt.');
    }
    await _tell(switch (action) {
      'oeffnen' => _t('Öffnet „${app.name}“', 'Opens “${app.name}”'),
      'klicken' || 'doppelklick' => _t('Tippt auf ${_short(nr)}', 'Taps ${_short(nr)}'),
      'tippen' => _t('Schreibt „${_cut(text)}“', 'Types “${_cut(text)}”'),
      'taste' => _t('Drückt $text', 'Presses $text'),
      'scrollen' => _t('Blättert weiter', 'Scrolls'),
      'bildklick' => _t('Sucht „${_cut(text)}“', 'Looks for “${_cut(text)}”'),
      _ => _t('Liest „${app.name}“', 'Reads “${app.name}”'),
    });

    switch (action) {
      case 'oeffnen':
        await helper.call('open', {'app': appId});
        return '„${app.name}“ ist offen.\n${await _read()}';
      case 'lesen':
        await _ensureRunning(appId);
        _dead = null;
        return _read();
      case 'bild':
        await _ensureRunning(appId);
        final path = await _shot('screenshot', appId);
        final d = await describeImage(path,
            'Das ist ein Fenster der App „${app.name}“. Beschreibe knapp, was zu sehen ist: Überschriften, Knöpfe, Felder, '
            'Listen, Meldungen – mit ungefährer Lage (oben/mitte/unten, links/rechts). ${text.isEmpty ? '' : 'Achte besonders auf: $text'}');
        _drop(path);
        _dead = null;
        return 'Bildschirmfoto von „${app.name}“:\n$d';
      case 'klicken':
      case 'doppelklick':
        final label = _labels[nr] ?? '';
        if (label.isEmpty) throw ToolException('Element [$nr] kenne ich nicht – erst aktion lesen.');
        if (_risky.hasMatch(label) && !await confirm('Belvin möchte in „${app.name}“ auf $label klicken. Ausführen?')) {
          throw _refused('Der Nutzer hat den Klick auf $label abgelehnt.');
        }
        final id = '$appId|$action|${label.replaceAll(RegExp(r' = „.*'), '')}';
        if (_dead == id) {
          _dead = null;
          throw ToolException('Derselbe Klick auf $label hatte gerade keine sichtbare Wirkung – ich wiederhole ihn nicht blind. '
              'Sieh erst mit aktion lesen oder bild nach, was jetzt im Fenster steht.');
        }
        final r = await _input(action == 'klicken' ? 'click' : 'doubleclick', {'nr': nr});
        _dead = r['effect'] == 'nein' ? id : null;
        return '${effectText('Geklickt: [$nr] $label', r)}\n${await _read(activate: false)}';
      case 'tippen':
        final label = _labels[nr] ?? '';
        if (label.isEmpty) throw ToolException('Feld [$nr] kenne ich nicht – erst aktion lesen.');
        if (label.startsWith('Passwortfeld') || _secret.hasMatch(text) || _secret.hasMatch(label)) {
          throw ToolException('Passwörter, PINs, TANs, Karten- oder Kontonummern tippt Belvin nie – das macht der Nutzer selbst.');
        }
        final r = await _input('type', {'nr': nr, 'text': text});
        _dead = null;
        _inSearch = RegExp(r'such|search|find', caseSensitive: false).hasMatch(label);
        return '${effectText('Getippt in [$nr] $label: „$text“', r)}\n${await _read(activate: false)}';
      case 'taste':
        final k = text.trim().toLowerCase();
        if (k.isEmpty) throw ToolException('Welche Taste? text z. B. "return" oder "cmd+s".');
        // in einem Suchfeld sendet Eingabe nichts ab
        if (RegExp(r'^(return|enter|eingabe)$').hasMatch(k) && !_inSearch && !await confirm('Belvin möchte in „${app.name}“ Eingabe drücken (kann absenden). Ausführen?')) {
          throw _refused('Der Nutzer hat Eingabe abgelehnt.');
        }
        if (RegExp(r'(cmd|command|befehl)\+(q|w|delete|backspace)').hasMatch(k)) {
          throw ToolException('Fenster schließen, Programme beenden oder Löschen per Tastenkürzel macht Belvin nicht.');
        }
        final r = await _input('key', {'keys': k, 'app': appId});
        _dead = null;
        return '${effectText('Taste $k gedrückt', r)}\n${await _read(activate: false)}';
      case 'scrollen':
        final target = nr > 0 ? nr : (_labels.keys.isEmpty ? 0 : _labels.keys.first);
        if (target == 0) throw ToolException('Erst aktion lesen.');
        final r = await _input('scroll', {'nr': target, 'dir': text.toLowerCase().contains('hoch') ? 'hoch' : 'runter'});
        _dead = null;
        return '${r['effect'] == 'nein' ? 'Hier geht es nicht weiter – das Ende ist erreicht oder der Bereich lässt sich nicht scrollen.' : 'Gescrollt.'}\n${await _read(activate: false)}';
      case 'bildklick':
        if (text.trim().isEmpty) throw ToolException('Was soll angeklickt werden? text z. B. „blauer Knopf Weiter unten rechts“.');
        await _ensureRunning(appId);
        return _clickInImage(app, text.trim());
    }
    throw ToolException('Unbekannte aktion $action');
  }

  /// Eingabe ausführen. Hat sich das Fenster seit dem Lesen geändert, wird nichts ausgeführt – das Modell bekommt gleich den neuen Stand.
  Future<Map<String, dynamic>> _input(String cmd, Map<String, Object?> args) async {
    try {
      return await helper.call(cmd, args);
    } on ToolException catch (e) {
      if (!RegExp(r'[Ll]ies .*neu').hasMatch(e.message)) rethrow;
      throw ToolException('${e.message}\nNeuer Stand – ${await _read(activate: false)}');
    }
  }

  /// Ergebnis in Worten: nie „erledigt“ melden, wenn sich nichts getan hat.
  static String effectText(String what, Map<String, dynamic> r) => switch (r['effect']) {
        'nein' => '$what – KEINE SICHTBARE WIRKUNG. Nicht wiederholen: erst prüfen, was im Fenster steht, oder einen anderen Weg nehmen.',
        'unklar' => '$what – ob es gewirkt hat, ist nicht erkennbar. Prüfe es am neuen Stand, bevor du weitermachst.',
        'anders' => '$what – im Feld steht jetzt aber „${r['value']}“. Prüfe das, bevor du weitermachst.',
        _ => '$what.',
      };

  Future<String> _shot(String cmd, String appId, [Map<String, Object?> more = const {}, void Function(Map<String, dynamic>)? got]) async {
    final path = '${(await tempDir()).path}/screen_${DateTime.now().microsecondsSinceEpoch}.png';
    try {
      final r = await helper.call(cmd, {'app': appId, 'path': path, ...more});
      got?.call(r);
    } on ToolException catch (e) {
      if ('$e'.contains('Bildschirmaufnahme')) await helper.permissions(ask: true, screen: true);
      rethrow;
    }
    return path;
  }

  bool _inSearch = false;

  /// Beschriftung ohne Art und Wert, kurz genug für die Leiste
  String _short(int nr) => _cut(RegExp('„([^“]*)“').firstMatch(_labels[nr] ?? '')?.group(1) ?? _t('ein Element', 'an item'), quote: true);
  static String _cut(String s, {bool quote = false}) {
    final t = s.length > 38 ? '${s.substring(0, 38)} …' : s;
    return quote ? '„$t“' : t;
  }

  /// Schritt in der Leiste über den Apps zeigen
  Future<void> _tell(String text) async {
    _step++;
    try {
      await helper.call('banner', {'text': text, 'n': _step});
    } on ToolException {
      rethrow; // „Vom Nutzer gestoppt“
    } catch (_) {}
  }

  void _drop(String path) => unawaited(File(path).delete().then((_) {}, onError: (_) {}));

  static String _where(String target) => 'Finde auf diesem Bild: „$target“. Antworte nur mit der Mitte davon als JSON {"x": …, "y": …}, '
      'beide Werte von 0 bis 1000 (x von links nach rechts, y von oben nach unten). Ist es nicht zu sehen, antworte nur mit NEIN.';

  /// Ersatz, wenn die App keine Knöpfe nennt: Das Bildmodell sucht die Stelle, eine Nahaufnahme bestätigt sie, dann fragt Belvin.
  Future<String> _clickInImage(AllowedApp app, String target) async {
    final missing = ToolException('„$target“ ist am Bild nicht sicher zu finden – nichts geklickt. Beschreib es genauer oder sieh mit aktion bild nach.');
    final id = '${app.id}|bildklick|${target.toLowerCase()}';
    if (_dead == id) {
      _dead = null;
      throw ToolException('Derselbe Klick auf „$target“ hatte gerade keine sichtbare Wirkung – sieh erst mit aktion bild nach.');
    }
    var path = await _shot('screenshot', app.id);
    final rough = parsePoint(await describeImage(path, _where(target)));
    _drop(path);
    if (rough == null) throw missing;
    var area = const <String, dynamic>{};
    path = await _shot('crop', app.id, {'x': rough.$1, 'y': rough.$2}, (r) => area = r);
    final near = parsePoint(await describeImage(path, _where(target)));
    _drop(path);
    if (near == null) throw missing;
    double part(String k) => (area[k] as num? ?? 0).toDouble();
    final x = (part('left') + near.$1 / 1000 * part('width')).clamp(0, 1000).toDouble();
    final y = (part('top') + near.$2 / 1000 * part('height')).clamp(0, 1000).toDouble();
    await helper.call('mark', {'app': app.id, 'x': x, 'y': y});
    if (!await confirm('Belvin möchte in „${app.name}“ auf „$target“ klicken. Die Stelle ist nur am Bild erkannt, der grüne Zeiger zeigt sie. Ausführen?')) {
      throw _refused('Der Nutzer hat den Klick auf „$target“ abgelehnt.');
    }
    final r = await helper.call('clickat', {'app': app.id, 'x': x, 'y': y});
    _dead = r['effect'] == 'nein' ? id : null;
    return '${effectText('Geklickt (am Bild): „$target“', r)}\n${await _read(activate: false)}';
  }

  // ---- „Zeig Nummern“, „Klick 2“ (ohne Sprachmodell)

  DateTime _numbersUntil = DateTime.fromMillisecondsSinceEpoch(0);
  AllowedApp? _numbersApp;
  static const _numbersFor = Duration(seconds: 30);

  bool get numbersVisible => DateTime.now().isBefore(_numbersUntil);

  /// Nummern an die Knöpfe des vorderen Fensters heften; liefert die Antwort an den Nutzer.
  Future<String> showNumbers() async {
    final front = await helper.call('front');
    final app = _apps.where((a) => a.id == front['id']).firstOrNull;
    if (app == null) {
      final other = '${front['name'] ?? ''}';
      return sensitiveApp('$other ${front['id']}')
          ? _t('„$other“ bediene ich nicht – Bank-, Bezahl- und Shopping-Apps sind ausgenommen.', 'I don\'t control “$other” – banking, payment and shopping apps are excluded.')
          : _t('„$other“ ist nicht freigegeben. Einschalten unter Agent → Mac steuern.', '“$other” is not allowed yet. Switch it on under Agent → Control Mac.');
    }
    final r = await helper.call('numbers', {'app': app.id, 'seconds': _numbersFor.inSeconds});
    _numbersUntil = DateTime.now().add(_numbersFor);
    _numbersApp = app;
    return _t('${r['count']} Nummern in „${app.name}“. Sag zum Beispiel „Klick 2“.', '${r['count']} numbers in “${app.name}”. Say for example “click 2”.');
  }

  Future<String> hideNumbers() async {
    _numbersUntil = DateTime.fromMillisecondsSinceEpoch(0);
    await helper.call('hidenumbers');
    return _t('Nummern sind weg.', 'Numbers are gone.');
  }

  Future<String> clickNumber(int n) async {
    final app = _apps.where((a) => a.id == _numbersApp?.id).firstOrNull ?? (throw _notAllowed(_numbersApp?.name ?? ''));
    final label = '${(await helper.call('number', {'nr': n}))['label'] ?? ''}';
    if ((app.confirm || _risky.hasMatch(label)) && !await confirm(_t('In „${app.name}“ auf „$label“ (Nummer $n) klicken?', 'Click “$label” (number $n) in “${app.name}”?'))) {
      return _t('Nicht geklickt.', 'Not clicked.');
    }
    final r = await helper.call('number', {'nr': n, 'go': true});
    _numbersUntil = DateTime.fromMillisecondsSinceEpoch(0);
    return switch (r['effect']) {
      'nein' => _t('„$label“ angeklickt, im Fenster hat sich aber nichts getan.', 'Clicked “$label”, but nothing changed in the window.'),
      'unklar' => _t('„$label“ angeklickt. Ob es gewirkt hat, sehe ich nicht.', 'Clicked “$label”. I can\'t tell whether it worked.'),
      _ => _t('„$label“ angeklickt.', 'Clicked “$label”.'),
    };
  }

  Future<void> _ensureRunning(String id) async {
    final r = await helper.call('apps');
    final running = ((r['apps'] as List?) ?? const []).any((a) => (a as Map)['id'] == id);
    if (!running) await helper.call('open', {'app': id});
  }
}
