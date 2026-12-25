// Anmeldungen im Tresor: Benutzername + Passwort je Website. Belvin trägt sie beim Begleiten selbst ein –
// erst nach Fingerabdruck/Gesicht/Gerätecode, direkt in die Felder. Das Sprachmodell sieht die Werte nie.

import 'dart:convert';

import 'device_auth.dart';
import 'vault.dart';

class SavedLogin {
  SavedLogin(this.host, this.user);
  final String host;
  final String user;
}

class Logins {
  static const _index = 'login:index';

  static String norm(String host) => host.trim().toLowerCase().replaceFirst(RegExp(r'^https?://'), '').split('/').first.replaceFirst(RegExp(r'^www\.'), '');

  static Future<List<SavedLogin>> list() async {
    final raw = await Vault.read(_index);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [for (final m in (jsonDecode(raw) as List)) SavedLogin('${(m as Map)['h']}', '${m['u'] ?? ''}')];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _saveIndex(List<SavedLogin> l) =>
      Vault.write(_index, jsonEncode([for (final x in l) {'h': x.host, 'u': x.user}]));

  /// Gespeicherter Eintrag für diese Seite: gleiche Domain oder Unterdomain (login.beispiel.at → beispiel.at).
  static Future<String?> _keyFor(String host) async {
    final h = norm(host);
    if (h.isEmpty) return null;
    for (final x in await list()) {
      if (h == x.host || h.endsWith('.${x.host}')) return x.host;
    }
    return null;
  }

  static Future<bool> has(String host) async => await _keyFor(host) != null;

  static Future<void> save(String host, String user, String pass) async {
    final h = norm(host);
    await Vault.write('login:$h', jsonEncode({'u': user, 'p': pass}));
    final l = [for (final x in await list()) if (x.host != h) x, SavedLogin(h, user)];
    await _saveIndex(l);
  }

  static Future<void> remove(String host) async {
    final h = norm(host);
    await Vault.write('login:$h', null);
    await _saveIndex([for (final x in await list()) if (x.host != h) x]);
  }

  /// Zugangsdaten holen – nur nach Bestätigung durch den Nutzer. [confirmFallback]: Ja/Nein-Dialog, wenn das Gerät
  /// keine Sperre hat. null = nichts gespeichert oder nicht bestätigt.
  static Future<(String, String)?> use(String host, {Future<bool> Function(String text)? confirmFallback}) async {
    final key = await _keyFor(host);
    if (key == null) return null;
    final r = await DeviceAuth.confirm('Belvin meldet dich bei $key an');
    if (r == DeviceAuthResult.cancelled) return null;
    if (r != DeviceAuthResult.ok) {
      final ok = await confirmFallback?.call('Belvin meldet dich mit deinen gespeicherten Zugangsdaten bei $key an. Einverstanden?') ?? false;
      if (!ok) return null;
    }
    final raw = await Vault.read('login:$key');
    if (raw == null) return null;
    try {
      final m = (jsonDecode(raw) as Map);
      return ('${m['u'] ?? ''}', '${m['p'] ?? ''}');
    } catch (_) {
      return null;
    }
  }
}
