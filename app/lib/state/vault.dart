// Tresor für Geheimnisse (Passwörter, Anmelde-Tokens).
// Android: verschlüsselt mit einem Schlüssel aus dem Android-Keystore. Mac: Schlüsselbund.
// Der Agent hat keinen Zugriff: Es gibt kein Werkzeug, das den Tresor liest – nur App-Code
// (Mailversand, MCP-Anmeldung) holt sich gezielt, was er braucht.
//
// Mac: Alle Geheimnisse liegen in EINEM Schlüsselbund-Eintrag und werden nach dem ersten Lesen
// im Speicher gehalten. Ohne Apple-Developer-ID ordnet macOS den Eintrag nach jedem Update der
// neuen App-Version nicht mehr automatisch zu und fragt nach dem Passwort – so nur einmal pro
// Update statt einmal je Geheimnis und Zugriff.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class Vault {
  static const _ch = MethodChannel('junels/device');
  static final Map<String, String> _memory = {}; // Fallback auf anderen Plattformen (nur bis zum Beenden)
  static const _bundleKey = '__junels_bundle__';

  static bool get secure => Platform.isAndroid || Platform.isMacOS;

  // ---- Mac: ein Eintrag für alles
  static Map<String, String>? _bundle;
  static Future<Map<String, String>>? _loading;

  static Future<Map<String, String>> _macBundle() {
    final b = _bundle;
    if (b != null) return Future.value(b);
    return _loading ??= () async {
      final map = <String, String>{};
      try {
        final raw = await _ch.invokeMethod<String>('vaultGet', {'key': _bundleKey});
        if (raw != null && raw.isNotEmpty) {
          map.addAll((jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', '$v')));
        }
        // Einträge aus älteren Versionen (einer je Geheimnis) einmalig übernehmen
        final legacy = ((await _ch.invokeMethod<List>('vaultKeys')) ?? const []).cast<String>().where((k) => k != _bundleKey).toList();
        if (legacy.isNotEmpty) {
          for (final k in legacy) {
            final v = await _ch.invokeMethod<String>('vaultGet', {'key': k});
            if (v != null && !map.containsKey(k)) map[k] = v;
          }
          await _ch.invokeMethod('vaultSet', {'key': _bundleKey, 'value': jsonEncode(map)});
          for (final k in legacy) {
            await _ch.invokeMethod('vaultSet', {'key': k, 'value': null});
          }
        }
      } catch (_) {}
      _bundle = map;
      _loading = null;
      return map;
    }();
  }

  static Future<String?> read(String key) async {
    if (!secure) return _memory[key];
    if (Platform.isMacOS) return (await _macBundle())[key];
    try {
      return await _ch.invokeMethod<String>('vaultGet', {'key': key});
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, String? value) async {
    if (!secure) {
      value == null ? _memory.remove(key) : _memory[key] = value;
      return;
    }
    if (Platform.isMacOS) {
      final m = await _macBundle();
      value == null ? m.remove(key) : m[key] = value;
      await _ch.invokeMethod('vaultSet', {'key': _bundleKey, 'value': m.isEmpty ? null : jsonEncode(m)});
      return;
    }
    await _ch.invokeMethod('vaultSet', {'key': key, 'value': value});
  }

  static Future<void> delete(String key) => write(key, null);

  /// Nur Namen der Einträge (für die Anzeige „Was liegt im Tresor?“), nie die Werte.
  static Future<List<String>> keys() async {
    if (!secure) return _memory.keys.toList();
    if (Platform.isMacOS) return (await _macBundle()).keys.toList();
    try {
      return ((await _ch.invokeMethod<List>('vaultKeys')) ?? const []).cast<String>();
    } catch (_) {
      return const [];
    }
  }
}
