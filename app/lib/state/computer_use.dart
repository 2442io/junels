// Computer bedienen (Mac, Beta): Junels liest Fenster freigegebener Apps, klickt und tippt –
// über den „Junels Helfer“, ein kleines Programm ohne Sandbox in der App (Junels selbst bleibt in der Sandbox).
// Schutz: nur Apps mit „Bildschirm bedienen“ in der Freigabeliste, nie Bank/Shop/Zahlung, nie Passwörter,
// vor Senden/Kaufen/Löschen immer nachfragen, Esc bricht sofort ab.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/services.dart';

import 'app_control.dart';

/// Verbindung zum Junels Helfer (127.0.0.1, geheimer Schlüssel).
class ComputerHelper {
  static const _ch = MethodChannel('junels/device');
  int _port = 0;
  String _token = '';
  bool _started = false;

  static bool get supported => Platform.isMacOS;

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
      throw ToolException('Junels Helfer ließ sich nicht starten: ${e.message}');
    }
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (await _ping()) {
        _started = true;
        return;
      }
    }
    throw ToolException('Junels Helfer antwortet nicht. Bitte Junels neu starten und erneut versuchen.');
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
  Future<Map<String, dynamic>> call(String cmd, [Map<String, Object?> args = const {}]) async {
    await _ensure();
    final r = await _send({'cmd': cmd, ...args});
    if (r['ok'] != true) throw ToolException('${r['error'] ?? 'Fehler im Junels Helfer'}');
    return r;
  }

  /// Freigaben (Bedienungshilfen, Bildschirmaufnahme) – mit [ask] fragt macOS danach.
  Future<({bool accessibility, bool screen})> permissions({bool ask = false, bool screen = false}) async {
    final r = await call(ask ? 'request' : 'status', {'screen': screen});
    return (accessibility: r['accessibility'] == true, screen: r['screen'] == true);
  }

  Future<void> quit() async {
    if (!_started) return;
    try {
      await _send({'cmd': 'quit'}, timeout: const Duration(seconds: 1));
    } catch (_) {}
    _started = false;
  }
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
  });

  final ComputerHelper helper;
  final List<AllowedApp> Function() allowed;

  /// Nachfrage beim Nutzer (true = ausführen).
  final Future<bool> Function(String text) confirm;
  final bool Function() unattended;
  final Future<String> Function(String path, String question) describeImage;
  final Future<Directory> Function() tempDir;

  String? _app; // Bundle-ID der App, deren Fenster zuletzt gelesen wurde
  Map<int, String> _labels = {};

  List<AllowedApp> get _apps => allowed().where((a) => a.computer && !a.sensitive).toList();

  @override
  String get name => 'computer';
  @override
  String get title => 'Computer bedienen';
  @override
  String get keywords => 'klicken tippen fenster app bedienen ausfüllen menü knopf mac computer bildschirm';

  @override
  String get description =>
      'Bedient freigegebene Mac-Apps wie ein Mensch. Ablauf: lesen (zeigt Knöpfe und Felder mit Nummern) → '
      'klicken / tippen mit nr → das Ergebnis zeigt den neuen Stand. aktion: oeffnen, lesen, klicken, doppelklick, tippen '
      '(text in Feld nr, ersetzt den Inhalt), taste (text = z. B. "return", "tab", "cmd+s", "esc"), scrollen (text = runter/hoch), '
      'bild (Bildschirmfoto beschreiben, wenn lesen nichts Brauchbares zeigt), fertig (am Ende). '
      'Freigegeben: ${_apps.isEmpty ? '(keine)' : _apps.map((a) => a.name).join(', ')}. '
      'Nie Passwörter eintippen; Senden, Kaufen und Löschen fragt Junels vorher nach.';

  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'Was tun',
            values: ['oeffnen', 'lesen', 'klicken', 'doppelklick', 'tippen', 'taste', 'scrollen', 'bild', 'fertig']),
        ToolParam('app', ParamType.string, 'App-Name (bei oeffnen/lesen/bild; sonst "")'),
        ToolParam('nr', ParamType.integer, 'Nummer des Elements aus „lesen“ (sonst 0)'),
        ToolParam('text', ParamType.string, 'Text zum Tippen, Tastenkürzel oder Richtung (sonst "")'),
      ];

  @override
  Duration? get timeout => const Duration(seconds: 60);

  AllowedApp _find(String name) {
    final n = name.trim().toLowerCase();
    final list = _apps;
    final hit = list.where((a) => a.name.toLowerCase() == n || a.id.toLowerCase() == n).firstOrNull ??
        (n.isEmpty ? null : list.where((a) => a.name.toLowerCase().contains(n) || n.contains(a.name.toLowerCase())).firstOrNull);
    if (hit != null) return hit;
    if (_app != null && n.isEmpty) return list.firstWhere((a) => a.id == _app, orElse: () => throw _notAllowed(name));
    throw _notAllowed(name);
  }

  ToolException _notAllowed(String name) => ToolException(
      '„$name“ darf Junels nicht bedienen. Freigegeben: ${_apps.isEmpty ? 'keine' : _apps.map((a) => a.name).join(', ')}. '
      'Hinweis für den Nutzer: Einstellungen → Erweiterungen → Apps steuern → „Bildschirm bedienen“ einschalten.');

  static final _risky = RegExp(
      r'senden|absenden|abschicken|send|posten|post\b|veröffentlich|publish|teilen|share|kauf|buy|bestell|order|bezahl|pay|zahlung|'
      r'checkout|kasse|überweis|transfer|abonn|subscri|lösch|delete|entfern|remove|papierkorb|trash|leeren|empty|formatier|'
      r'zurücksetzen|reset|deinstall|uninstall|unterschreib|sign\b|bestätig|confirm|akzeptier|accept|zustimm|agree',
      caseSensitive: false);

  static final _secret = RegExp(r'\b(?:\d[ -]?){13,19}\b|\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){3,7}\b|passwor|kennwort|\bpin\b|\btan\b',
      caseSensitive: false);

  Future<String> _read({bool activate = true}) async {
    final r = await helper.call('read', {'app': _app, 'activate': activate});
    final text = '${r['text'] ?? ''}';
    _labels = {
      for (final m in RegExp(r'^\[(\d+)\] (.*)$', multiLine: true).allMatches(text)) int.parse(m.group(1)!): m.group(2)!,
    };
    final shown = text.length > 6000 ? '${text.substring(0, 6000)}\n… (gekürzt)' : text;
    return 'Fenster „${r['title'] ?? ''}“:\n${shown.isEmpty ? '(keine lesbaren Elemente – versuch aktion bild)' : shown}';
  }

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    if (!ComputerHelper.supported) throw ToolException('Computer bedienen gibt es nur am Mac.');
    if (unattended()) throw ToolException('Computer bedienen nur, wenn du selbst dabei bist – nicht in Prozessen oder geplanten Aufgaben.');
    final action = '${args['aktion'] ?? 'lesen'}'.trim();
    final appName = '${args['app'] ?? ''}'.trim();
    final nr = int.tryParse('${args['nr'] ?? 0}') ?? 0;
    final text = '${args['text'] ?? ''}';

    if (action == 'fertig') {
      await helper.call('done');
      return 'Erledigt.';
    }
    if (action == 'oeffnen' || action == 'lesen' || action == 'bild' || appName.isNotEmpty) {
      _app = _find(appName).id;
    }
    final appId = _app;
    if (appId == null) throw ToolException('Erst eine App lesen: aktion lesen mit app.');
    final app = _apps.where((a) => a.id == appId).firstOrNull ?? (throw _notAllowed(appName));
    if (app.confirm && action != 'lesen' && action != 'bild' && !await confirm('Junels möchte in „${app.name}“: $action ${nr > 0 ? '[$nr] ${_labels[nr] ?? ''}' : ''} $text'.trim())) {
      throw ToolException('Der Nutzer hat die Aktion abgelehnt.');
    }

    switch (action) {
      case 'oeffnen':
        await helper.call('open', {'app': appId});
        return '„${app.name}“ ist offen.\n${await _read()}';
      case 'lesen':
        await _ensureRunning(appId);
        return _read();
      case 'bild':
        await _ensureRunning(appId);
        final dir = await tempDir();
        final path = '${dir.path}/screen_${DateTime.now().millisecondsSinceEpoch}.png';
        try {
          await helper.call('screenshot', {'app': appId, 'path': path});
        } on ToolException catch (e) {
          if ('$e'.contains('Bildschirmaufnahme')) await helper.permissions(ask: true, screen: true);
          rethrow;
        }
        final d = await describeImage(path,
            'Das ist ein Fenster der App „${app.name}“. Beschreibe knapp, was zu sehen ist: Überschriften, Knöpfe, Felder, '
            'Listen, Meldungen – mit ungefährer Lage (oben/mitte/unten, links/rechts). ${text.isEmpty ? '' : 'Achte besonders auf: $text'}');
        unawaited(File(path).delete().catchError((_) => File(path)));
        return 'Bildschirmfoto von „${app.name}“:\n$d';
      case 'klicken':
      case 'doppelklick':
        final label = _labels[nr] ?? '';
        if (label.isEmpty) throw ToolException('Element [$nr] kenne ich nicht – erst aktion lesen.');
        if (_risky.hasMatch(label) && !await confirm('Junels möchte in „${app.name}“ auf $label klicken. Ausführen?')) {
          throw ToolException('Der Nutzer hat den Klick auf $label abgelehnt. Nicht erneut versuchen.');
        }
        await helper.call(action == 'klicken' ? 'click' : 'doubleclick', {'nr': nr});
        return 'Geklickt: [$nr] $label\n${await _read(activate: false)}';
      case 'tippen':
        final label = _labels[nr] ?? '';
        if (label.isEmpty) throw ToolException('Feld [$nr] kenne ich nicht – erst aktion lesen.');
        if (label.startsWith('Passwortfeld') || _secret.hasMatch(text) || _secret.hasMatch(label)) {
          throw ToolException('Passwörter, PINs, TANs, Karten- oder Kontonummern tippt Junels nie – das macht der Nutzer selbst.');
        }
        await helper.call('type', {'nr': nr, 'text': text});
        return 'Getippt in [$nr] $label: „$text“\n${await _read(activate: false)}';
      case 'taste':
        final k = text.trim().toLowerCase();
        if (k.isEmpty) throw ToolException('Welche Taste? text z. B. "return" oder "cmd+s".');
        if (RegExp(r'^(return|enter|eingabe)$').hasMatch(k) && !await confirm('Junels möchte in „${app.name}“ Eingabe drücken (kann absenden). Ausführen?')) {
          throw ToolException('Der Nutzer hat Eingabe abgelehnt.');
        }
        if (RegExp(r'(cmd|command|befehl)\+(q|w|delete|backspace)').hasMatch(k)) {
          throw ToolException('Fenster schließen, Programme beenden oder Löschen per Tastenkürzel macht Junels nicht.');
        }
        await helper.call('key', {'keys': k});
        return 'Taste $k gedrückt.\n${await _read(activate: false)}';
      case 'scrollen':
        final target = nr > 0 ? nr : (_labels.keys.isEmpty ? 0 : _labels.keys.first);
        if (target == 0) throw ToolException('Erst aktion lesen.');
        await helper.call('scroll', {'nr': target, 'dir': text.toLowerCase().contains('hoch') ? 'hoch' : 'runter'});
        return 'Gescrollt.\n${await _read(activate: false)}';
    }
    throw ToolException('Unbekannte aktion $action');
  }

  Future<void> _ensureRunning(String id) async {
    final r = await helper.call('apps');
    final running = ((r['apps'] as List?) ?? const []).any((a) => (a as Map)['id'] == id);
    if (!running) await helper.call('open', {'app': id});
  }
}
