// Belvin-Rechner: Ein zweiter Rechner (z. B. ein Mac mini) stellt sein Sprachmodell den eigenen Geräten bereit.
// Verbindung im eigenen Netz (oder per VPN), jede Nachricht verschlüsselt (ChaCha20 + HMAC) mit einem Schlüssel aus dem
// Kopplungscode. Der Rechner nimmt nur Anfragen an, die mit diesem Code versiegelt sind, frisch sind (±2 min) und
// nicht wiederholt werden. Es gehen nur die Nachrichten des Chats hin – keine Dateien, kein Tresor.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'llama_engine.dart';
import 'remote_backend.dart' show isOwnNetworkHost;
import 'sync/sync_core.dart' show LanSyncHost;
import 'sync/sync_crypto.dart';

const computePort = 47331;
const computeDiscoveryPort = 47332;
const computePath = '/junels-rechner/v1';

/// Schlüssel aus dem Kopplungscode (gleich auf Rechner und Gerät).
class ComputeKeys {
  ComputeKeys._(this.keys);
  final SyncKeys keys;

  /// Dauert wegen der Ableitung ~0,5 s – einmal je Code, dann zwischenspeichern.
  factory ComputeKeys.fromCode(String code) => _cache[normalize(code)] ??=
      ComputeKeys._(SyncKeys.fromMaster(pbkdf2(utf8.encode('junels-rechner:${normalize(code)}'), utf8.encode('junels-compute-v1'), 60000, 32)));
  static final _cache = <String, ComputeKeys>{};

  static const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// Neuer Kopplungscode, 12 Zeichen (Anzeige XXXX-XXXX-XXXX) – rund 59 Bit.
  static String newCode() {
    final r = Random.secure();
    return List.generate(12, (_) => _alphabet[r.nextInt(_alphabet.length)]).join();
  }

  static String normalize(String code) => code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  static String show(String code) {
    final c = normalize(code);
    return c.length == 12 ? '${c.substring(0, 4)}-${c.substring(4, 8)}-${c.substring(8)}' : c;
  }

  /// Kennung, an der sich Rechner und Gerät erkennen (verrät nichts über den Code).
  String get account => keys.account.substring(0, 16);

  String seal(Map<String, dynamic> m) => keys.seal(jsonEncode(m));
  Map<String, dynamic> open(String s) => (jsonDecode(keys.open(s)) as Map).cast<String, dynamic>();
}

/// Was der Rechner über sich sagt.
class ComputeInfo {
  ComputeInfo(this.name, this.model, this.contextSize, this.busy);
  final String name, model;
  final int contextSize;
  final bool busy;
}

// ---------------------------------------------------------------- Rechner (Host)

class ComputeHost {
  ComputeHost({required this.code, required this.name, required this.engine, required this.modelName, this.onLog, this.port = computePort});

  final String code;
  final String name;
  final int port;

  /// Das geladene Modell des Rechners (null = gerade keins geladen).
  final AgentBackend? Function() engine;
  final String Function() modelName;
  final void Function(String text, {bool error})? onLog;

  late final ComputeKeys _k = ComputeKeys.fromCode(code);
  HttpServer? _http;
  RawDatagramSocket? _udp;
  final _seen = <String, DateTime>{};

  /// Fehlversuche je Adresse: nach 5 falschen Anfragen in 10 Minuten ist die Adresse 15 Minuten gesperrt.
  final _fails = <String, List<DateTime>>{};
  final _blocked = <String, DateTime>{};

  /// Auch Anfragen aus dem Internet annehmen (sonst nur eigenes Netz, VPN und dieses Gerät).
  bool allowPublic = false;

  bool _isBlocked(String ip) {
    final until = _blocked[ip];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _blocked.remove(ip);
      return false;
    }
    return true;
  }

  void _fail(String ip) {
    final now = DateTime.now();
    final l = (_fails[ip] ??= [])..removeWhere((t) => now.difference(t).inMinutes >= 10);
    l.add(now);
    if (l.length >= 5) {
      _blocked[ip] = now.add(const Duration(minutes: 15));
      _fails.remove(ip);
      onLog?.call('Rechner: $ip nach 5 falschen Anfragen für 15 Minuten gesperrt', error: true);
    }
  }
  Future<void> _queue = Future.value();
  int requests = 0;
  DateTime? lastRequest;
  String lastClient = '';

  bool get running => _http != null;

  Future<void> start() async {
    if (_http != null) return;
    _k; // Schlüssel vorab ableiten
    _http = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    _http!.listen(_handle);
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, computeDiscoveryPort, reuseAddress: true);
      _udp!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final d = _udp?.receive();
        if (d == null) return;
        if (utf8.decode(d.data, allowMalformed: true) == 'JRECHNER?${_k.account}') {
          _udp?.send(utf8.encode('JRECHNER!$port|$name'), d.address, d.port);
        }
      });
    } catch (_) {}
    onLog?.call('Belvin-Rechner bereit auf Port $port');
  }

  Future<void> stop() async {
    await _http?.close(force: true);
    _http = null;
    _udp?.close();
    _udp = null;
  }

  static Future<List<String>> addresses() => LanSyncHost.localAddresses();

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    Future<void> plain(int code, String msg) async {
      res
        ..statusCode = code
        ..headers.contentType = ContentType.text
        ..write(msg);
      await res.close();
    }

    final ip = req.connectionInfo?.remoteAddress.address ?? '';
    try {
      if (!allowPublic && !isOwnNetworkHost(ip)) return await plain(403, 'Nur im eigenen Netz oder per VPN');
      if (_isBlocked(ip)) return await plain(429, 'Zu viele falsche Anfragen – später erneut versuchen');
      if (req.uri.path != computePath || req.method != 'POST') return await plain(404, 'unbekannt');
      if ((req.contentLength) > 8 * 1024 * 1024) return await plain(413, 'Anfrage zu groß');
      final body = (jsonDecode(await utf8.decodeStream(req).timeout(const Duration(seconds: 30))) as Map).cast<String, dynamic>();
      if (body['a'] != _k.account) {
        _fail(ip);
        return await plain(403, 'Anderer Kopplungscode');
      }
      final Map<String, dynamic> q;
      try {
        q = _k.open('${body['s']}');
      } catch (_) {
        _fail(ip);
        return await plain(403, 'Kopplungscode passt nicht');
      }
      // frisch und nicht wiederholt
      final ts = DateTime.fromMillisecondsSinceEpoch((q['ts'] as num?)?.toInt() ?? 0);
      final nonce = '${q['n'] ?? ''}';
      final now = DateTime.now();
      _seen.removeWhere((_, t) => now.difference(t).inMinutes > 5);
      if (now.difference(ts).abs() > const Duration(minutes: 2) || nonce.length < 8 || _seen.containsKey(nonce)) {
        if (_seen.containsKey(nonce)) _fail(ip); // Wiederholung einer mitgeschnittenen Anfrage
        return await plain(403, 'Anfrage abgelaufen – Uhrzeit der Geräte prüfen');
      }
      _seen[nonce] = now;
      requests++;
      lastRequest = now;
      lastClient = '${q['from'] ?? req.connectionInfo?.remoteAddress.address ?? ''}';
      res.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
      res.bufferOutput = false;
      void send(Map<String, dynamic> ev) => res.write('${_k.seal(ev)}\n');

      final op = '${q['op'] ?? 'generate'}';
      if (op == 'info') {
        final e = engine();
        send({'t': 'info', 'name': name, 'model': e == null ? '' : modelName(), 'ctx': e?.contextSize ?? 0, 'busy': false});
        await res.close();
        return;
      }
      // eine Antwort nach der anderen – das Modell rechnet nicht doppelt
      final done = Completer<void>();
      final prev = _queue;
      _queue = done.future;
      try {
        await prev;
        var e = engine();
        // rechnet der Rechner gerade selbst (eigener Chat), kurz warten
        for (var i = 0; i < 360 && e is LlamaEngine && e.isGenerating; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          e = engine();
        }
        if (e == null) {
          send({'t': 'err', 'm': 'Auf dem Rechner ist gerade kein Modell geladen.'});
          await res.close();
          return;
        }
        final eng = e!;
        final msgs = [for (final m in (q['msgs'] as List? ?? const [])) ChatMessage('${(m as List)[0]}', '${m[1]}')];
        final prompt = await eng.formatChat(msgs);
        final s = (q['smp'] as List?)?.map((x) => (x as num).toDouble()).toList();
        final sampling = s == null || s.length < 4 ? const SamplingParams() : SamplingParams(temperature: s[0], topP: s[1], minP: s[2], seed: s[3].round());
        var closed = false;
        unawaited(res.done.then((_) {}, onError: (_) {
          closed = true;
          eng.stop();
        }));
        await for (final ev in eng.generate(prompt, grammar: q['g'] as String?, sampling: sampling, maxTokens: (q['max'] as num?)?.toInt() ?? 1024)) {
          if (closed) break;
          switch (ev) {
            case TokenEvent(:final text):
              send({'t': 'tok', 'x': text});
            case DoneEvent(:final reason, :final stats, :final error):
              send({
                't': 'done',
                'r': reason.name,
                if (error != null) 'e': error,
                'st': [
                  stats.promptTokens.toDouble(), stats.promptMs, stats.generatedTokens.toDouble(), stats.generationMs,
                  stats.contextUsed.toDouble(), stats.contextSize.toDouble(), stats.reusedTokens.toDouble(), stats.timeToFirstTokenMs,
                ],
              });
          }
          await res.flush();
        }
        await res.close();
      } finally {
        done.complete();
      }
    } catch (e) {
      onLog?.call('Rechner-Anfrage fehlgeschlagen: $e', error: true);
      try {
        res.write('');
        await res.close();
      } catch (_) {}
    }
  }
}

// ---------------------------------------------------------------- Gerät (Client)

String _nonce() {
  final r = Random.secure();
  return List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

Uri computeUri(String address) {
  var a = address.trim();
  if (!a.startsWith('http')) a = 'http://$a';
  final u = Uri.parse(a);
  return u.replace(port: u.hasPort ? u.port : computePort, path: computePath);
}

/// Anfrage stellen; liefert die entschlüsselten Ereignisse Zeile für Zeile.
Stream<Map<String, dynamic>> computeRequest(String address, String code, Map<String, dynamic> q,
    {HttpClient? client, void Function(HttpClientRequest r)? onRequest, Duration connect = const Duration(seconds: 6)}) async* {
  final k = ComputeKeys.fromCode(code);
  final c = client ?? HttpClient();
  c.connectionTimeout = connect;
  try {
    final req = await c.postUrl(computeUri(address));
    onRequest?.call(req);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'a': k.account, 's': k.seal({...q, 'ts': DateTime.now().millisecondsSinceEpoch, 'n': _nonce()})}));
    final res = await req.close();
    if (res.statusCode != 200) {
      final msg = await utf8.decodeStream(res);
      throw HttpException(res.statusCode == 403 ? msg : 'Rechner antwortet mit ${res.statusCode}: $msg');
    }
    await for (final line in res.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.trim().isEmpty) continue;
      yield k.open(line.trim());
    }
  } finally {
    if (client == null) c.close(force: true);
  }
}

/// Rechner nach Name, Modell und Kontext fragen (Verbindungstest).
Future<ComputeInfo> computeInfo(String address, String code) async {
  await for (final ev in computeRequest(address, code, {'op': 'info'})) {
    if (ev['t'] == 'info') {
      return ComputeInfo('${ev['name'] ?? ''}', '${ev['model'] ?? ''}', (ev['ctx'] as num?)?.toInt() ?? 0, ev['busy'] == true);
    }
  }
  throw const HttpException('Keine Antwort vom Rechner');
}

/// Antwort vom Rechner als Ereignisse wie bei der lokalen Engine.
Stream<GenerationEvent> computeGenerate(String address, String code, List<ChatMessage> msgs,
    {String? grammar, SamplingParams sampling = const SamplingParams(), int maxTokens = 1024, String from = '', void Function(HttpClientRequest r)? onRequest}) async* {
  final sw = Stopwatch()..start();
  var got = false;
  var outChars = 0;
  try {
    await for (final ev in computeRequest(address, code, {
      'op': 'generate',
      'msgs': [for (final m in msgs) [m.role, m.content]],
      if (grammar != null) 'g': grammar,
      'smp': [sampling.temperature, sampling.topP, sampling.minP, sampling.seed.toDouble()],
      'max': maxTokens,
      'from': from,
    }, onRequest: onRequest)) {
      switch (ev['t']) {
        case 'tok':
          final x = '${ev['x'] ?? ''}';
          outChars += x.length;
          yield TokenEvent(x);
        case 'err':
          got = true;
          yield DoneEvent(FinishReason.error, GenerationStats.fromList([0, 0, 0, 1, 0, 0, 0, 0]), '${ev['m']}');
        case 'done':
          got = true;
          final st = [for (final x in (ev['st'] as List? ?? const [])) (x as num).toDouble()];
          final reason = FinishReason.values.where((r) => r.name == ev['r']).firstOrNull ?? FinishReason.done;
          yield DoneEvent(reason, GenerationStats.fromList(st.length == 8 ? st : [0, 0, (outChars / 3.6), sw.elapsedMilliseconds.toDouble(), 0, 0, 0, 0]),
              ev['e'] as String?);
      }
    }
    if (!got) yield DoneEvent(FinishReason.stopped, GenerationStats.fromList([0, 0, outChars / 3.6, sw.elapsedMilliseconds.toDouble() + 1, 0, 0, 0, 0]));
  } catch (e) {
    yield DoneEvent(FinishReason.error, GenerationStats.fromList([0, 0, 0, 1, 0, 0, 0, 0]), 'Belvin-Rechner: $e');
  }
}

/// Rechner im Netz suchen (UDP-Broadcast) – nur solche mit demselben Kopplungscode antworten.
Future<List<(String address, int port, String name)>> discoverComputers(String code, {Duration wait = const Duration(seconds: 2)}) async {
  final k = ComputeKeys.fromCode(code);
  final found = <String, (String, int, String)>{};
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    final sub = s.listen((ev) {
      if (ev != RawSocketEvent.read) return;
      final d = s?.receive();
      if (d == null) return;
      final m = RegExp(r'^JRECHNER!(\d+)\|(.*)$').firstMatch(utf8.decode(d.data, allowMalformed: true));
      if (m != null) found[d.address.address] = (d.address.address, int.parse(m.group(1)!), m.group(2)!);
    });
    for (var i = 0; i < 3; i++) {
      s.send(utf8.encode('JRECHNER?${k.account}'), InternetAddress('255.255.255.255'), computeDiscoveryPort);
      await Future<void>.delayed(wait ~/ 3);
    }
    await sub.cancel();
  } catch (_) {
  } finally {
    s?.close();
  }
  return found.values.toList();
}
