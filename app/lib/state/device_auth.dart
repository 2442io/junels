// Bestätigung mit Fingerabdruck, Gesicht oder Gerätecode (Android: Gerätesperre, Mac: Touch ID / Passwort).

import 'package:flutter/services.dart';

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
