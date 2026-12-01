import 'dart:convert';
import 'dart:math';

import 'package:agent_engine/agent_engine.dart' show SyncKeys;

import '../state/vault.dart';

/// Verschlüsselung privater Chats auf der Festplatte.
/// Schlüssel: 32 Zufallsbytes, nur im Schlüsselbund (Mac) bzw. Android-Keystore – nie in einer Datei.
class PrivateCrypt {
  static const _key = 'private_chats_key';
  static SyncKeys? _keys;
  static Future<SyncKeys?>? _loading;

  /// Nur wo es einen echten Tresor gibt; anderswo ginge der Schlüssel beim Beenden verloren.
  static bool get available => Vault.secure;

  static Future<SyncKeys?> keys() {
    final k = _keys;
    if (k != null) return Future.value(k);
    return _loading ??= () async {
      try {
        var raw = await Vault.read(_key);
        if (raw == null) {
          final r = Random.secure();
          raw = base64.encode(List.generate(32, (_) => r.nextInt(256)));
          await Vault.write(_key, raw);
          // zurücklesen: nur verwenden, was wirklich im Tresor gelandet ist
          if (await Vault.read(_key) != raw) return null;
        }
        return _keys = SyncKeys.fromMaster(base64.decode(raw));
      } catch (_) {
        return null;
      } finally {
        _loading = null;
      }
    }();
  }

  static Future<String?> seal(String plain) async => (await keys())?.seal(plain);

  /// null, wenn der Schlüssel fehlt oder die Daten nicht passen.
  static Future<String?> open(String sealed) async {
    try {
      return (await keys())?.open(sealed);
    } catch (_) {
      return null;
    }
  }
}
