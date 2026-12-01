// Bestätigung mit Fingerabdruck, Gesicht oder Gerätecode (Android: Gerätesperre, Mac: Touch ID / Passwort).

import 'dart:math';

import 'package:agent_engine/agent_engine.dart' show hexOf, pbkdf2Master;
import 'package:flutter/services.dart';

import 'vault.dart';

enum DeviceAuthResult { ok, cancelled, noLock, unsupported }

class DeviceAuth {
  static const _ch = MethodChannel('junels/device');

  static Future<DeviceAuthResult> confirm(String reason) async {
    try {
      final r = await _ch.invokeMethod<String>('authenticate', {'reason': reason, 'title': 'Junels'});
      return switch (r) {
        'ok' => DeviceAuthResult.ok,
        'nolock' => DeviceAuthResult.noLock,
        _ => DeviceAuthResult.cancelled,
      };
    } on MissingPluginException {
      return DeviceAuthResult.unsupported;
    } catch (_) {
      return DeviceAuthResult.cancelled;
    }
  }
}

/// App-Code als Ersatz, wenn das Gerät keine Bildschirmsperre hat.
/// Gespeichert nur als Prüfwert (PBKDF2 mit Zufallssalz) im Tresor, nie der Code selbst.
class AppPin {
  static const _key = 'private_chats_pin';
  static int _wrong = 0;
  static DateTime? _blockedUntil;

  static Future<bool> get isSet async => await Vault.read(_key) != null;

  static String _hash(String salt, String pin) => hexOf(pbkdf2Master('$salt:$pin', iterations: 40000));

  static Future<void> set(String pin) async {
    final r = Random.secure();
    final salt = hexOf(List.generate(16, (_) => r.nextInt(256)));
    await Vault.write(_key, '$salt:${_hash(salt, pin)}');
  }

  /// Sekunden, die nach zu vielen Fehlversuchen noch zu warten sind (0 = frei).
  static int get waitSeconds {
    final b = _blockedUntil;
    if (b == null) return 0;
    final s = b.difference(DateTime.now()).inSeconds;
    return s > 0 ? s : 0;
  }

  static Future<bool> check(String pin) async {
    if (waitSeconds > 0) return false;
    final v = await Vault.read(_key);
    final i = v?.indexOf(':') ?? -1;
    if (v == null || i < 0) return false;
    final ok = _hash(v.substring(0, i), pin) == v.substring(i + 1);
    if (ok) {
      _wrong = 0;
      _blockedUntil = null;
    } else if (++_wrong >= 5) {
      // ab dem 5. Fehlversuch: Wartezeit, die sich jedes Mal verdoppelt
      _blockedUntil = DateTime.now().add(Duration(seconds: 30 << (_wrong - 5).clamp(0, 6)));
    }
    return ok;
  }
}
