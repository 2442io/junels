// Belvin am ganzen Gerät: das Symbol über allen Apps (Android) bzw. Fenstern (Mac), Aufträge von dort, Schritte mit Stopp,
// Rückfragen und die Antwort – ohne dass du Belvin öffnen musst.
// Android: JunelsHands.kt (Bedienungshilfe) · Mac: JunelsHelper.swift (Belvin Helfer). Beide sprechen dieselbe Sprache.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'app_controller.dart';
import 'computer_use.dart';
import 'voice_service.dart' show appLog;

/// Bezieht sich der Auftrag auf das, was gerade am Bildschirm steht?
bool aboutScreen(String text) => RegExp(
        r'\bhier(aus|von|zu|bei|drauf|rauf)?\b|bildschirm|\bscreen\b|\bdaraus\b|\bdavon\b|\bdazu\b|\bdarauf\b|was (steht|ist) (da|das|dort)|'
        r'\b(dies|das|den|die|der|this|the)\w* (artikel|seite|text|nachricht|mail|e-mail|liste|rezept|beitrag|video|angebot|termin|article|page|message|post|recipe)\b|'
        r'zusammenfass|fass\b.*zusammen|summar|\bübersetz|\btranslate|\berklär|\bexplain|antworte|\breply\b|\bthis\b',
        caseSensitive: false)
    .hasMatch(text);

/// Antwort für die kleine Karte: ohne Auszeichnung, Links nur als Text.
String plainAnswer(String s, {int max = 1200}) {
  var t = s
      .replaceAll(RegExp(r'```[\s\S]*?```'), '')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
      .replaceAll(RegExp(r'\*\*|__|`'), '')
      .replaceAll(RegExp(r'^[ \t]*[-*][ \t]+', multiLine: true), '• ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (t.length > max) t = '${t.substring(0, t.lastIndexOf(' ', max).clamp(max ~/ 2, max))} …';
  return t;
}

class DeviceFloat extends ChangeNotifier {
  DeviceFloat(this.app);
  final AppController app;

  static bool get supported => ComputerHelper.anywhere;

  /// Android: Bedienungshilfe ist eingeschaltet · Mac: Helfer hat die Bedienungshilfen-Freigabe
  bool ready = false;

  /// Android 13+: „Eingeschränkte Einstellungen“ sperren Belvin noch
  bool restricted = false;

  bool get on => app.settings.floatBelvin;

  /// Die Figur von heute als Bild (setzt die Oberfläche)
  Future<Uint8List?> Function()? render;

  ComputerHelper get _h => app.computerHelper;
  bool _seen = false, _started = false, _loop = false, _busy = false;

  /// Läuft gerade ein Auftrag, der vom Symbol kam?
  bool get busy => _busy;

  Future<void> start() async {
    if (_started || !supported) return;
    _started = true;
    app.deviceBridge.onHands = _event;
    await refresh();
    if (on) await _show();
    if (Platform.isAndroid) {
      final w = (await _try('waiting'))?['event'];
      if (w is Map) await _event(w.cast<String, dynamic>());
    }
  }

  Future<Map<String, dynamic>?> _try(String cmd, [Map<String, Object?> args = const {}]) async {
    try {
      return await _h.call(cmd, args);
    } catch (e) {
      debugPrint('Belvin am Gerät: $cmd – $e');
      return null;
    }
  }

  Future<void> refresh() async {
    if (!supported) return;
    if (Platform.isMacOS && !on && !_h.started) return; // den Helfer nicht nur zum Nachsehen starten
    final before = ready;
    final s = await _try('status');
    ready = s?['accessibility'] == true;
    restricted = s?['restricted'] == true;
    notifyListeners();
    // gerade in den Android-Einstellungen eingeschaltet: Symbol gleich zeigen
    if (Platform.isAndroid && _seen && !before && ready && !on) await set(true);
    _seen = true;
  }

  /// Symbol zeigen oder ausblenden.
  Future<void> set(bool v) async {
    app.settings.floatBelvin = v;
    await app.storage.saveSettings(app.settings);
    notifyListeners();
    if (v) {
      await _show();
      await refresh();
    } else {
      await _try('float', {'on': false});
    }
  }

  Future<void> _show() async {
    await redraw();
    await _try('float', {'on': true});
    if (Platform.isMacOS) unawaited(_listen());
  }

  /// Aussehen von heute übergeben (Mütze, Regenschirm …).
  Future<void> redraw() async {
    final png = await render?.call();
    if (png == null) return;
    final lang = isEnglish ? 'en' : 'de';
    if (Platform.isAndroid) {
      final f = File('${(await getApplicationSupportDirectory()).path}/belvin_symbol.png');
      await f.writeAsBytes(png);
      await _try('look', {'path': f.path, 'lang': lang});
    } else {
      await _try('look', {'png': base64Encode(png), 'lang': lang});
    }
  }

  // Mac: Der Helfer kann Belvin nicht anrufen – Belvin fragt nach und bekommt Antwort, sobald etwas passiert.
  Future<void> _listen() async {
    if (_loop) return;
    _loop = true;
    var failed = 0;
    while (on) {
      try {
        if (!await _h.running) {
          // beendet oder neu gestartet (z. B. nach einer Freigabe): Symbol wieder zeigen
          await _h.start();
          await redraw();
          await _h.call('float', {'on': true});
        }
        final r = await _h.call('events', const {}, const Duration(seconds: 40));
        failed = 0;
        for (final e in (r['events'] as List?) ?? const []) {
          unawaited(_event((e as Map).cast<String, dynamic>()));
        }
      } catch (e) {
        if (++failed > 10) {
          appLog('Belvin am Gerät', 'Symbol am Mac pausiert: $e', error: true);
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    }
    _loop = false;
  }

  Future<void> _event(Map<String, dynamic> e) async {
    switch (e['type']) {
      case 'prompt':
        await _prompt('${e['text'] ?? ''}', '${e['app'] ?? ''}', '${e['id'] ?? ''}', '${e['screen'] ?? ''}');
      case 'stop':
        app.stop();
      case 'hidden':
        app.settings.floatBelvin = false;
        await app.storage.saveSettings(app.settings);
        notifyListeners();
      case 'mic':
        await _mic();
      case 'micdone':
        await _micDone();
      case 'miccancel':
        await app.voice.cancelRecording();
    }
  }

  Future<void> _say(String t) => _try('result', {'text': t});

  Future<void> _prompt(String text, String name, String id, String screen) async {
    if (text.trim().isEmpty) return;
    if (app.running) return _say(tr('Belvin arbeitet noch an etwas anderem. Versuch es danach noch einmal.')).then((_) {});
    _busy = true;
    try {
      await _try('fresh');
      app.newConversation();
      app.setChatProfile(app.current, app.profiles.where((p) => p.id == 'assistant').firstOrNull?.id);
      final read = screen.trim().isNotEmpty && aboutScreen(text);
      app.computerTool.front = id.isEmpty ? null : (name, id);
      appLog('Belvin am Gerät', 'Auftrag vom Symbol${name.isEmpty ? '' : ' in „$name“'}${read ? ', mit Bildschirminhalt' : ''}');
      if (!await app.wakeModel()) {
        if (!read && await app.sendInstant(text)) return await finished();
        await _say(tr('Dafür braucht Belvin ein geladenes Sprachmodell. Öffne Belvin einmal, dann geht es hier weiter.'));
        return;
      }
      await app.send(text, withDocs: read ? [Attachment(name: '${tr('Bildschirm')} $name.txt', content: screen)] : null);
      await finished();
    } catch (e) {
      await _say('$e');
    } finally {
      _busy = false;
      app.computerTool.front = null;
    }
  }

  /// Antwort dort zeigen, wo du gerade bist. Bist du in Belvin, steht sie ohnehin im Chat.
  Future<void> finished() async {
    if (!supported || (!_busy && !app.computerTool.touched)) return;
    app.computerTool.touched = false;
    await _try('done');
    if (Platform.isMacOS && !on) return;
    final f = await _try('front');
    if (f?['own'] == true) return;
    final last = app.current?.entries.lastOrNull;
    if (last == null || last.role != 'assistant') return;
    final text = last.error ?? plainAnswer(last.text);
    if (text.isNotEmpty && !AppController.isStoppedText(last.text)) await _say(text);
  }

  // ---- Sprechen

  Future<void> _mic() async {
    if (app.sttModelPath == null) return _say(tr('Für Spracheingabe zuerst ein Whisper-Modell laden.')).then((_) {});
    try {
      await app.voice.startRecording();
      await _try('listening', {'text': tr('Ich höre zu …')});
    } catch (e) {
      await _try('heard', {'text': ''});
      appLog('Belvin am Gerät', 'Mikrofon: $e', error: true);
    }
  }

  Future<void> _micDone() async {
    await _try('listening', {'text': tr('Ich schreibe es auf …')});
    var t = '';
    try {
      t = (await app.finishVoiceInput()).trim();
    } catch (e) {
      appLog('Belvin am Gerät', 'Diktat: $e', error: true);
    }
    await _try('heard', {'text': t});
  }
}
