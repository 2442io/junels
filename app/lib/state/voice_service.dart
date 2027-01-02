// Sprache: Mikrofon als PCM-Stream (für Diktat und Gesprächsmodus),
// Whisper-Erkennung und Sprachausgabe mit Warteschlange
// (Piper über sherpa-onnx, Systemstimme als Rückfallebene).

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:agent_engine/agent_engine.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle, MethodChannel, EventChannel, MissingPluginException, PlatformException;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

enum VoicePhase { idle, recording, transcribing }

/// Protokolldatei der App (wird beim Start gesetzt).
File? voiceLogFile;

/// Neue Protokollzeile (für die Protokoll-Seite).
final logTick = ValueNotifier<int>(0);

/// Eintrag ins App-Protokoll. [area] z. B. "Modell", "Agent", "Sprache", "Sync".
void appLog(String area, String msg, {bool error = false}) {
  final ts = DateTime.now().toIso8601String().substring(0, 19).replaceFirst('T', ' ');
  final line = '$ts  ${error ? 'FEHLER' : 'info  '}  [$area] ${msg.replaceAll('\n', ' ⏎ ')}\n';
  debugPrint(line);
  final f = voiceLogFile;
  if (f == null) return;
  try {
    if (f.existsSync() && f.lengthSync() > 400000) {
      // ältere Hälfte verwerfen
      final all = f.readAsStringSync();
      f.writeAsStringSync(all.substring(all.length ~/ 2));
    }
    f.writeAsStringSync(line, mode: FileMode.append, flush: true);
    logTick.value++;
  } catch (_) {}
}

void voiceLog(String msg) => appLog('Sprache', msg, error: isVoiceError(msg));

/// Erkanntes ist nie ein Fehler – auch wenn du „fehlen“ oder „Fehler“ sagst.
bool isVoiceError(String msg) =>
    !RegExp(r'^\s*(Erkannt|Gehört|Heard)').hasMatch(msg) && RegExp(r'fehlgeschlagen|fehler|nicht verfügbar|Exception', caseSensitive: false).hasMatch(msg);

// ===========================================================================
// Mikrofon
// ===========================================================================

/// Liefert 16-kHz-Mono-Frames (float) vom Mikrofon.
class MicStream {
  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;
  int _rate = 16000;
  bool get running => _sub != null || _nsub != null;

  // Mac: Apples Sprachverarbeitung (Aufnahme + Wiedergabe in einer Engine) → echte Echo-Unterdrückung
  static const _device = MethodChannel('junels/device');
  static const _micEvents = EventChannel('junels/mic');
  StreamSubscription<dynamic>? _nsub;
  static bool _nativeAec = true;

  /// Läuft gerade die Echo-Unterdrückung (Mac: Sprachverarbeitung, sonst die des Systems)?
  bool echoCancelling = false;

  void _levelOf(Float32List f) {
    if (f.isEmpty) return;
    var sum = 0.0;
    for (final v in f) {
      sum += v * v;
    }
    final db = 20 * math.log(math.sqrt(sum / f.length) + 1e-9) / math.ln10;
    level.value = ((db + 60) / 60).clamp(0.0, 1.0);
  }

  Future<bool> _startNative(void Function(Float32List frame16k) onFrame) async {
    try {
      // Gleich nach einem Gerätewechsel (Kopfhörer, Aufwachen) lehnt macOS den ersten Start oft ab – kurz warten und noch einmal
      for (var i = 0;; i++) {
        try {
          await _device.invokeMethod<bool>('voiceStart');
          break;
        } on PlatformException catch (e) {
          if (i >= 2) rethrow;
          voiceLog('Mac-Sprachverarbeitung: Start ${i + 1} abgelehnt (${e.message}) – neuer Versuch');
          await Future<void>.delayed(Duration(milliseconds: 500 + i * 700));
        }
      }
      lastFrameAt = DateTime.now();
      _nsub = _micEvents.receiveBroadcastStream().listen((d) {
        if (d is! Float32List) return;
        lastFrameAt = DateTime.now();
        _levelOf(d);
        onFrame(d);
      });
      echoCancelling = true;
      voiceLog('Mikrofon: Mac-Sprachverarbeitung mit Echo-Unterdrückung');
      return true;
    } on MissingPluginException {
      _nativeAec = false;
    } catch (e) {
      // nur dieses Mal – beim nächsten Gespräch wird es wieder versucht
      voiceLog('Mac-Sprachverarbeitung nicht verfügbar: $e – nehme die normale Aufnahme');
    }
    return false;
  }

  /// Zeitpunkt des letzten Audio-Blocks (zum Erkennen eines hängenden Mikrofons).
  DateTime lastFrameAt = DateTime.now();

  final level = ValueNotifier<double>(0);

  Future<bool> hasPermission() async => (_rec ??= AudioRecorder()).hasPermission();

  /// [echoCancel]: Echo-Unterdrückung (wichtig, wenn der Agent gleichzeitig spricht).
  Future<void> start(void Function(Float32List frame16k) onFrame, {bool echoCancel = false}) async {
    await stop();
    final r = _rec ??= AudioRecorder();
    if (!await r.hasPermission()) {
      throw Exception('Kein Zugriff auf das Mikrofon. Bitte in den Systemeinstellungen erlauben.');
    }
    echoCancelling = false;
    if (Platform.isMacOS && echoCancel && _nativeAec && await _startNative(onFrame)) return;
    Stream<Uint8List>? stream;
    Object? lastError;
    // Manche Geräte (v. a. macOS) lehnen 16 kHz oder Echo-Unterdrückung ab → Varianten probieren
    final variants = <(int, bool)>[
      if (echoCancel) (16000, true),
      if (echoCancel) (48000, true),
      (16000, false),
      (48000, false),
      (44100, false),
    ];
    for (final (rate, aec) in variants) {
      try {
        stream = await r.startStream(RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: rate,
          numChannels: 1,
          echoCancel: aec,
          noiseSuppress: aec,
          // Kein Bluetooth-„Telefonmodus“ (SCO): der schaltet Kopfhörer/Auto auf Telefonqualität
          // und die Stimme klingt blechern. Aufgenommen wird übers Gerätemikrofon.
          androidConfig: const AndroidRecordConfig(manageBluetooth: false),
        ));
        _rate = rate;
        echoCancelling = aec;
        break;
      } catch (e) {
        lastError = e;
        try {
          await r.cancel();
        } catch (_) {}
      }
    }
    if (stream == null) throw Exception('Aufnahme konnte nicht gestartet werden: $lastError');
    lastFrameAt = DateTime.now();
    _sub = stream.listen((chunk) {
      lastFrameAt = DateTime.now();
      final bd = ByteData.sublistView(chunk);
      final n = chunk.length ~/ 2;
      final f = Float32List(n);
      var sum = 0.0;
      for (var i = 0; i < n; i++) {
        final v = bd.getInt16(i * 2, Endian.little) / 32768.0;
        f[i] = v;
        sum += v * v;
      }
      if (n > 0) {
        final db = 20 * math.log(math.sqrt(sum / n) + 1e-9) / math.ln10;
        level.value = ((db + 60) / 60).clamp(0.0, 1.0);
      }
      onFrame(resampleLinear(f, _rate, 16000));
    });
  }

  Future<void> stop() async {
    final ns = _nsub;
    if (ns != null) {
      _nsub = null;
      await ns.cancel();
      try {
        await _device.invokeMethod<bool>('voiceStop');
      } catch (_) {}
    }
    final s = _sub;
    _sub = null;
    level.value = 0;
    try {
      await _rec?.stop();
    } catch (_) {}
    await s?.cancel();
  }

  Future<void> dispose() async {
    await stop();
    await _rec?.dispose();
  }
}

// ===========================================================================
// Sprachausgabe mit Warteschlange
// ===========================================================================

class SpeechOutput {
  SpeechOutput(this.tempDir);
  final Directory tempDir;

  /// Gerade gesprochen (für Anzeige/Unterbrechen).
  final speaking = ValueNotifier<bool>(false);
  final lastError = ValueNotifier<String?>(null);

  /// Welche Stimme zuletzt verwendet wurde ("Piper …" oder "Systemstimme").
  String engineLabel = '';

  _TtsWorker? _piper;
  String? _piperDir;
  Future<_TtsWorker>? _starting;
  FlutterTts? _system;
  AudioPlayer _player = _newPlayer();

  /// Player mit abgefangenen Fehlern: Android meldet z. B. „MediaPlayer prepareAsync IllegalStateException“
  /// asynchron über den Ereignis-Strom – ohne Abfangen landete das als App-Fehler im Protokoll.
  static AudioPlayer _newPlayer() {
    final p = AudioPlayer();
    p.eventStream.listen((_) {}, onError: (Object e) => voiceLog('Wiedergabe (Player): $e'));
    return p;
  }
  bool _contextSet = false;

  /// So viele Sätze werden im Voraus erzeugt, während der aktuelle noch spielt.
  static const _lookahead = 40; // alle bekannten Sätze vorausberechnen (Puffern)

  final List<_QueueItem> _queue = [];
  bool _finished = true;
  int _generation = 0;
  Completer<void>? _drained;
  Completer<void>? _playDone;
  bool _loopRunning = false;
  bool _buffered = false; // Antwort hat schon einmal gepuffert
  DateTime _answerStart = DateTime.now();
  int _failures = 0;

  /// Zeit vom Start der Antwort bis zum ersten hörbaren Ton (ms, -1 = noch nicht) – für die Anzeige.
  int firstSoundMs = -1;

  /// Ersatzstimme, wenn die gewählte ausfällt (statt der Gerätestimme), z. B. Piper.
  String? Function()? fallbackDir;

  String? _voiceDir;

  /// Piper/Pocket-Ordner oder null = Systemstimme. Jeder Wechsel steht im Protokoll (Stimme springt sonst unbemerkt).
  String? get voiceDir => _voiceDir;
  set voiceDir(String? d) {
    if (d != _voiceDir) {
      String name(String? p) => p == null ? 'Systemstimme' : p.split(RegExp(r'[/\\]')).where((x) => x.isNotEmpty).last;
      if (_voiceDir != null || d == null) voiceLog('Stimme: ${name(_voiceDir)} → ${name(d)}\n${StackTrace.current.toString().split('\n').skip(1).take(3).join('\n')}');
      _voiceDir = d;
    }
  }

  /// Meldet jeden Satz, sobald er an der Reihe ist (Text zum Mitlesen).
  void Function(String sentence)? onSentence;

  /// Zuletzt gesprochene Sätze (für die Echo-Erkennung: das Mikrofon hört den Lautsprecher mit).
  final _spoken = <(DateTime, String)>[];
  List<String> recentSpoken([Duration within = const Duration(seconds: 40)]) {
    final since = DateTime.now().subtract(within);
    _spoken.removeWhere((e) => e.$1.isBefore(since));
    return [for (final e in _spoken) e.$2];
  }

  /// Sätze nie in Teilen ausgeben (Telefon: lieber minimal später, dafür ohne Lücke mitten im Satz).
  bool wholeSentences = false;
  String language = 'de';
  double speed = 1.0;

  /// Stimme des Geräts („Name|Locale“, leer = Standard der Sprache).
  String systemVoice = '';
  String? _systemVoiceSet;

  /// Wie oft die lokale Stimme langsamer als Echtzeit war (Grund für Pausen).
  int slowSynth = 0;
  /// Gemessene Rechenzeit je Zeichen pro Stimme (Ordner → ms) – für das Puffern; wird gespeichert.
  final Map<String, double> speedByDir = {};
  double get msPerChar => speedByDir[voiceDir] ?? 0;
  void Function(Map<String, double> speeds)? onSpeed;

  /// Stimmen des Geräts für die Auswahl: (Name, Locale), passend zur Sprache.
  Future<List<(String, String)>> systemVoices(String lang) async {
    try {
      final t = _system ??= FlutterTts();
      final list = (await t.getVoices) as List? ?? const [];
      final out = <(String, String)>[];
      for (final v in list) {
        if (v is! Map) continue;
        final name = '${v['name'] ?? ''}';
        final loc = '${v['locale'] ?? ''}';
        if (name.isEmpty || !loc.toLowerCase().startsWith(lang)) continue;
        out.add((name, loc));
      }
      out.sort((a, b) => a.$1.compareTo(b.$1));
      return out;
    } catch (e) {
      voiceLog('Gerätestimmen nicht lesbar: $e');
      return const [];
    }
  }

  /// Startet eine neue Ausgabe; danach [add] und am Ende [finish].
  void begin() {
    stop();
    _answerStart = DateTime.now();
    firstSoundMs = -1;
    _failures = 0;
    _buffered = false;
    _finished = false;
    _drained = Completer<void>();
  }

  void add(String sentence) {
    final text = normalizeForSpeech(sentence, language: language, markEnglish: _mixEnglish);
    if (text.trim().isEmpty) return;
    _spoken.add((DateTime.now(), sentence));
    // Rechnet die Stimme kaum schneller, als sie spricht: beim ersten Satz schon am ersten Komma beginnen,
    // statt still zu warten, bis der ganze Satz fertig ist
    if (!wholeSentences && !speaking.value && _queue.isEmpty && firstSoundMs < 0 && voiceDir != null && msPerChar >= 58) {
      final cut = RegExp(r'[,:;–](?=\s)').allMatches(text).where((m) => m.end >= 12 && text.length - m.end >= 8).firstOrNull;
      if (cut != null) {
        _queue.add(_QueueItem(text.substring(0, cut.end)));
        _queue.add(_QueueItem(text.substring(cut.end).trim()));
        _prefetch();
        _kick();
        return;
      }
    }
    final item = _QueueItem(text);
    // Nichts spielt und nichts liegt bereit: den Satz in Teilen erzeugen, damit der Ton sofort beginnt
    if (!wholeSentences && !speaking.value && _queue.every((q) => q.ready == null)) item.part = Completer<_Clip?>();
    _queue.add(item);
    _prefetch();
    _kick();
  }

  /// Nächste Sätze schon erzeugen (der Sprach-Prozess arbeitet sie der Reihe nach ab),
  /// damit zwischen den Sätzen keine Pause entsteht.
  void _prefetch() {
    for (final q in _queue.take(_lookahead)) {
      if (q.clip != null) continue;
      q.clip = _synth(q.text, part: q.part)
        ..then((c) => q.ready = c, onError: (_) {});
    }
  }

  /// Puffern: Ist die Stimme langsamer als Echtzeit, erst losspielen, wenn genug Ton vorbereitet ist,
  /// dass die (bekannten) folgenden Sätze ohne Pause anschließen. Einmal kurz warten statt ständig stocken.
  Future<void> _waitForBuffer(int gen, _Clip current) async {
    if (_buffered) return; // nur einmal am Anfang einer Antwort
    _buffered = true;
    if (msPerChar <= 0) return; // Tempo unbekannt → sofort spielen (misst dabei)
    // Viel langsamer als Echtzeit: Puffern würde zu lange dauern → sofort sprechen
    if (msPerChar > 65 * 2.2) return;
    final start = DateTime.now();
    var logged = false;
    // höchstens kurz warten – lieber eine kleine Pause später als lange Stille am Anfang
    while (gen == _generation && DateTime.now().difference(start).inMilliseconds < 700) {
      var ahead = current.seconds;
      var i = 0;
      for (; i < _queue.length; i++) {
        final r = _queue[i].ready;
        if (r == null) break;
        ahead += r.seconds;
      }
      final pendingChars = _queue.skip(i).fold<int>(0, (n, q) => n + q.text.length);
      if (pendingChars == 0 && _finished) return;
      // noch nicht berechnete Sätze + Reserve, falls das Sprachmodell noch weiterschreibt
      final need = pendingChars * msPerChar / 1000 + (_finished ? 0 : 1.5);
      if (ahead >= need) break;
      if (!logged) {
        logged = true;
        voiceLog('Puffere: ${ahead.toStringAsFixed(1)} s Ton bereit, brauche ${need.toStringAsFixed(1)} s');
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (logged) voiceLog('Puffer bereit nach ${DateTime.now().difference(start).inMilliseconds} ms');
  }

  /// Stimme vorab laden (z. B. beim Start des Gesprächs), damit der erste Satz sofort kommt.
  Future<void> warmUp() async {
    final dir = voiceDir;
    if (dir == null) return;
    try {
      final sw = Stopwatch()..start();
      await _worker(dir);
      voiceLog('Stimme bereit nach ${sw.elapsedMilliseconds} ms');
    } catch (e) {
      voiceLog('Stimme vorladen fehlgeschlagen: $e');
    }
  }

  /// Eingebaute Stimme eines Pakets (Pocket TTS), null = Vorgabe des Pakets.
  String? Function()? voiceName;

  /// Ordner des englischen Pocket-Pakets, wenn englische Passagen englisch gesprochen werden sollen (sonst null).
  String? Function()? englishDir;

  /// Spricht die geladene Stimme englische Passagen mit dem englischen Paket?
  bool get _mixEnglish => language != 'en' && (_piper?.english ?? false);

  Future<_TtsWorker> _worker(String dir) async {
    final name = voiceName?.call() ?? '';
    final en = language == 'en' ? '' : (englishDir?.call() ?? '');
    final key = '$dir|$name|$en';
    if (_piper != null && _piperDir == key) return _piper!;
    if (_starting != null && _piperDir == key) return _starting!;
    await _piper?.dispose();
    _piper = null;
    _piperDir = key;
    final f = _starting = _TtsWorker.start(dir, voice: name, enDir: en).timeout(const Duration(seconds: 60),
        onTimeout: () => throw Exception('Piper-Stimme lädt nicht (Zeitüberschreitung)'));
    try {
      final w = await f;
      if (_piperDir == key) {
        _piper = w;
        if (en.isNotEmpty) {
          voiceLog(w.english ? 'Englische Passagen: englisches Paket mit derselben Stimme geladen' : 'Englische Passagen: englisches Paket nicht nutzbar (${w.englishNote ?? 'kein Pocket-Paket'}) – deutsche Stimme spricht alles');
        }
      } else {
        unawaited(w.dispose());
      }
      return w;
    } finally {
      if (identical(_starting, f)) _starting = null;
    }
  }

  void finish() {
    _finished = true;
    _kick();
  }

  /// Wartet, bis alles gesprochen (oder abgebrochen) ist.
  Future<void> get done => _drained?.future ?? Future.value();

  /// Ganzen Text sprechen (Vorlesen-Taste).
  Future<void> speakAll(String text) async {
    begin();
    for (final s in splitForSpeech(cleanForSpeech(text))) {
      add(s);
    }
    finish();
    await done;
  }

  /// Einen bestimmten Satz nicht (weiter) sprechen – z. B. die Internet-Frage, wenn schon per Knopf beantwortet.
  void drop(String text) {
    _queue.removeWhere((q) => stripEnglishMarks(q.text) == stripEnglishMarks(text));
    if (_current != null && stripEnglishMarks(_current!) == stripEnglishMarks(text)) {
      // Satz wird evtl. noch erzeugt (am Handy dauert das): dann gar nicht erst abspielen
      _skipCurrent = true;
      if (Platform.isMacOS && _nativeClips) unawaited(_device.invokeMethod<void>('stopClip').catchError((_) {}));
      final p = _playDone;
      if (p != null && !p.isCompleted) p.complete();
      try {
        _player.stop();
      } catch (_) {}
      try {
        _system?.stop();
      } catch (_) {}
    }
  }

  String? _current;
  bool _skipCurrent = false;

  static const _device = MethodChannel('junels/device');
  bool _nativeClips = true;

  // ------------------------------------------------------------ Leiser werden, „mhm“

  bool _ducked = false;

  /// Sofort leiser, sobald du hineinredest – ob Belvin ganz aufhört, entscheidet sich einen Moment später.
  void duck(bool on) {
    if (_ducked == on) return;
    _ducked = on;
    _applyVolume();
  }

  void _applyVolume() {
    final v = _ducked ? 0.12 : 1.0;
    if (Platform.isMacOS && _nativeClips) {
      unawaited(_device.invokeMethod<void>('clipVolume', {'volume': v}).catchError((_) {}));
    } else {
      unawaited(_player.setVolume(v).catchError((Object _) {}));
    }
  }

  /// Text als Datei in der aktuellen Stimme (ohne Abspielen), null = Gerätestimme.
  Future<String?> render(String text) async => (await _synth(text))?.path;

  final _murmurs = <String, _Clip>{};
  bool _murmurBusy = false;
  AudioPlayer? _murmurPlayer;

  String _murmurKey(String t) => '$voiceDir|${voiceName?.call() ?? ''}|$t';

  /// Kurze Laute in der aktuellen Stimme vorab erzeugen, damit sie ohne Verzögerung kommen.
  Future<void> prepareMurmurs(List<String> words) async {
    if (_murmurBusy || voiceDir == null) return;
    _murmurBusy = true;
    try {
      for (final w in words) {
        final k = _murmurKey(w);
        if (_murmurs.containsKey(k) || !_finished || _queue.isNotEmpty) continue;
        final c = await _synth(w);
        // misslungen oder auffällig lang (Stimme verhaspelt sich bei einem Laut): lieber nicht verwenden
        if (c?.path != null && c!.seconds < 1.6) _murmurs[k] = c;
      }
    } catch (e) {
      voiceLog('Kurze Laute nicht vorbereitet: $e');
    } finally {
      _murmurBusy = false;
    }
  }

  /// Einen vorbereiteten Laut leise einwerfen, ohne die Sprachausgabe zu berühren. Rückgabe: Dauer oder null.
  Duration? murmur(String word) {
    final c = _murmurs[_murmurKey(word)];
    if (c == null || speaking.value || !File(c.path!).existsSync()) return null;
    if (Platform.isMacOS && _nativeClips) {
      unawaited(_device.invokeMethod<bool>('playClip', {'path': c.path}).then((_) {}, onError: (_) {}));
    } else {
      unawaited(() async {
        try {
          final p = _murmurPlayer ??= _newPlayer();
          if (Platform.isAndroid) {
            await p.setAudioContext(AudioContext(
              android: const AudioContextAndroid(contentType: AndroidContentType.speech, usageType: AndroidUsageType.media, audioFocus: AndroidAudioFocus.none),
            ));
          }
          await p.play(DeviceFileSource(c.path!), volume: 0.6);
        } catch (e) {
          voiceLog('Kurzer Laut nicht abgespielt: $e');
        }
      }());
    }
    return Duration(milliseconds: (c.seconds * 1000).round());
  }

  /// Wann in dieser Antwort der erste Ton zu hören war (null = noch keiner)
  DateTime? get firstSoundAt => firstSoundMs < 0 ? null : _answerStart.add(Duration(milliseconds: firstSoundMs));

  void stop() {
    _generation++;
    duck(false);
    // Stimme rechnet noch am Satz → sofort abbrechen statt CPU für verworfenen Ton zu verbrauchen
    _piper?.stopNow();
    if (Platform.isMacOS && _nativeClips) unawaited(_device.invokeMethod<void>('stopClip').catchError((_) {}));
    // schon erzeugte bzw. noch entstehende Sätze wegräumen
    for (final q in _queue) {
      q.clip?.then((c) {
        final p = c?.path;
        if (p != null) File(p).delete().then((_) {}, onError: (_) {});
      });
    }
    _queue.clear();
    _finished = true;
    final p = _playDone;
    if (p != null && !p.isCompleted) p.complete();
    try {
      // Pause verstummt sofort, stop() gibt den Player danach frei (am Handy sonst hörbar verzögert)
      final pl = _player, g = _generation;
      unawaited(pl.pause().then((_) {
        if (g == _generation) return pl.stop();
      }).catchError((Object _) {}));
    } catch (_) {}
    try {
      _system?.stop();
    } catch (_) {}
    speaking.value = false;
    final d = _drained;
    if (d != null && !d.isCompleted) d.complete();
  }

  void _kick() {
    if (_loopRunning) return;
    _loopRunning = true;
    final gen = _generation;
    unawaited(_loop(gen).whenComplete(() {
      _loopRunning = false;
      // Falls während des Endes neue Sätze kamen
      if (_queue.isNotEmpty && gen != _generation) _kick();
    }));
  }

  Future<void> _loop(int gen) async {
    while (gen == _generation) {
      if (_queue.isEmpty) {
        if (_finished) break;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        continue;
      }
      final item = _queue.removeAt(0);
      _current = item.text;
      _skipCurrent = false;
      onSentence?.call(item.text);
      final clipF = item.clip ??= _synth(item.text, part: item.part);
      // nächste Sätze schon erzeugen, während dieser spielt
      _prefetch();
      final part = item.part;
      if (part != null) {
        // erster Teil ist meist nach einem Bruchteil der Zeit da → sofort abspielen
        final first = await Future.any([part.future, clipF.then((_) => null)]);
        if (gen != _generation) break;
        if (first != null && _skipCurrent) {
          unawaited(File(first.path!).delete().then((_) {}, onError: (_) {}));
          unawaited(clipF.then((c) => c?.path == null ? null : File(c!.path!).delete().then((_) {}, onError: (_) {})));
          continue;
        }
        if (first != null) {
          speaking.value = true;
          _markSound();
          _buffered = true; // läuft schon – nicht mehr puffern
          await _play(first);
          unawaited(File(first.path!).delete().then((_) {}, onError: (_) {}));
          if (gen != _generation) break;
        }
        final rest = await clipF;
        if (gen != _generation) break;
        if (first != null && (rest == null || rest.path == null)) continue; // ganzer Satz war schon im ersten Teil
      }
      final clip = await clipF;
      if (gen != _generation) break;
      if (_skipCurrent) {
        final p = clip?.path;
        if (p != null) unawaited(File(p).delete().then((_) {}, onError: (_) {}));
        continue;
      }
      speaking.value = true;
      _markSound();
      if (clip == null) {
        await _speakSystem(item.text); // Piper nicht verfügbar → Systemstimme
      } else {
        await _waitForBuffer(gen, clip);
        if (gen != _generation) break;
        final ok = await _play(clip);
        if (!ok && gen == _generation) await _speakSystem(item.text);
        unawaited(File(clip.path!).delete().then((_) {}, onError: (_) {}));
      }
    }
    if (gen == _generation) {
      speaking.value = false;
      final d = _drained;
      if (d != null && !d.isCompleted) d.complete();
    }
  }

  void _markSound() {
    if (firstSoundMs < 0) firstSoundMs = DateTime.now().difference(_answerStart).inMilliseconds;
  }

  /// Erzeugt der Reihe nach: Der Sprach-Prozess bekommt den nächsten Satz erst, wenn der vorige fertig ist.
  /// So warten nach einem Unterbrechen höchstens ein, nicht mehrere veraltete Sätze.
  Future<void> _chain = Future.value();

  Future<_Clip?> _synth(String text, {Completer<_Clip?>? part}) {
    final gen = _generation;
    final f = _chain.then((_) => gen == _generation ? _synthNow(text, part: part) : Future<_Clip?>.value(null));
    _chain = f.then((_) {}, onError: (_) {});
    return f;
  }

  Future<_Clip?> _synthNow(String text, {Completer<_Clip?>? part, bool retry = true}) async {
    final dir = voiceDir;
    if (dir == null) {
      if (part != null && !part.isCompleted) part.complete(null);
      return null;
    }
    try {
      final w = await _worker(dir);
      final path = '${tempDir.path}/tts_${DateTime.now().microsecondsSinceEpoch}_${text.hashCode & 0xffff}.wav';
      final sw = Stopwatch()..start();
      // Teilen lohnt nur, wenn die Stimme schneller als Echtzeit rechnet (sonst entstünde eine Lücke)
      final rtf = msPerChar <= 0 ? 0.5 : msPerChar / 65;
      final total = text.length * 0.065;
      final partSec = part == null || rtf >= 0.9 ? 0.0 : math.max(1.0, total * rtf / (1 + rtf) + 0.4);
      final c = await w
          .synth(text, path, 1.0, partSeconds: partSec < total - 0.8 ? partSec : 0, onPart: (p) {
            if (part != null && !part.isCompleted) part.complete(p);
          })
          .timeout(const Duration(seconds: 45), onTimeout: () => throw Exception('Stimme antwortet nicht (Zeitüberschreitung)'));
      if (part != null && !part.isCompleted) part.complete(null);
      _failures = 0;
      engineLabel = 'Piper';
      final ms = sw.elapsedMilliseconds;
      // langsamer als Echtzeit → im Protokoll sichtbar (Grund für Pausen)
      if (ms > c.seconds * 1000) slowSynth++;
      if (ms > c.seconds * 1000 * 0.8) voiceLog('Stimme langsam: ${text.length} Zeichen in $ms ms für ${c.seconds.toStringAsFixed(1)} s Audio');
      // Tempo der Stimme merken (für das Puffern: lieber am Anfang kurz warten als mitten im Satz)
      if (text.length >= 12) {
        final mpc = ms / text.length;
        final old = speedByDir[dir] ?? 0;
        speedByDir[dir] = old <= 0 ? mpc : old * 0.6 + mpc * 0.4;
        onSpeed?.call(speedByDir);
      }
      return c;
    } catch (e, st) {
      voiceLog('Stimmen-Fehler ($dir): $e\n$st');
      if (part != null && !part.isCompleted) part.complete(null);
      // Einmal mit frischem Sprach-Prozess wiederholen – nicht gleich die Stimme wechseln
      if (retry && voiceDir == dir) {
        await _piper?.dispose();
        _piper = null;
        _piperDir = null;
        return _synthNow(text, retry: false);
      }
      // Weiter fehlerhaft: für den Rest auf die Ersatzstimme (Piper) – nicht zwischen Stimmen springen
      final fb = fallbackDir?.call();
      if (++_failures >= 1 && voiceDir == dir) {
        voiceDir = fb != null && fb != dir ? fb : null;
        lastError.value = 'Stimme ausgefallen ($e) – ${voiceDir == null ? 'nutze Systemstimme' : 'nutze Ersatzstimme'}.';
        if (voiceDir != null) return _synthNow(text, retry: false);
      }
      return null;
    }
  }

  Future<void> _ensureContext() async {
    if (_contextSet) return;
    _contextSet = true;
    if (!Platform.isAndroid) return;
    try {
      // Als Sprach-Medium abspielen (volle Qualität über Lautsprecher/Kopfhörer), andere Apps leiser stellen
      await _player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      ));
      await _player.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
      voiceLog('Audio-Einstellung nicht übernommen: $e');
    }
  }

  /// Spielt den Satz ab. Startet die Wiedergabe nicht wirklich (Player hängt nach einem Abbruch –
  /// dann stand „Ich spreche …“ da, aber man hörte nichts), wird der Player neu erzeugt und noch einmal versucht.
  Future<bool> _play(_Clip clip, {bool retry = true}) async {
    // Mac: eigener Player (AVAudioPlayer) – der Standard-Player hing, wenn gleichzeitig das Mikrofon lief
    if (Platform.isMacOS && _nativeClips) {
      final gen = _generation;
      try {
        final ok = await _device
            .invokeMethod<bool>('playClip', {'path': clip.path})
            .timeout(Duration(milliseconds: (clip.seconds * 1000).round() + 3000), onTimeout: () {
          unawaited(_device.invokeMethod<void>('stopClip').catchError((_) {}));
          return false;
        });
        return ok == true || gen != _generation;
      } on MissingPluginException {
        _nativeClips = false;
      } catch (e) {
        voiceLog('Wiedergabe (Mac) fehlgeschlagen: $e – nehme den Standard-Player');
        _nativeClips = false;
      }
    }
    await _ensureContext();
    final gen = _generation;
    final done = _playDone = Completer<void>();
    final player = _player;
    var started = false;
    final sub = player.onPlayerComplete.listen((_) {
      started = true;
      if (!done.isCompleted) done.complete();
    });
    final stateSub = player.onPlayerStateChanged.listen((s) {
      if (s == PlayerState.playing) started = true;
    });
    final posSub = player.onPositionChanged.listen((p) {
      if (p > Duration.zero) started = true;
    });
    try {
      try {
        await player.play(DeviceFileSource(clip.path!)).timeout(const Duration(seconds: 4));
        // Sprechtempo: über die Wiedergabe (Tonhöhe bleibt) – gilt so für Pocket, Piper und Kokoro gleich
        if ((speed - 1).abs() > 0.01) unawaited(player.setPlaybackRate(speed).catchError((Object _) {}));
      } on TimeoutException {
        // macOS: play() meldet sich manchmal nicht zurück, obwohl der Ton schon läuft –
        // dann NICHT abbrechen und neu starten (das klang wie Stottern/Wiederholen)
        if (!started) rethrow;
        voiceLog('Wiedergabe läuft, Player meldete den Start verspätet – spiele weiter');
      }
      // Läuft die Wiedergabe wirklich? (Zustand „playing“ oder Position bewegt sich)
      final sw = Stopwatch()..start();
      while (!started && !done.isCompleted && gen == _generation && sw.elapsedMilliseconds < 1500) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (!started && !done.isCompleted && gen == _generation) {
        voiceLog('Wiedergabe startet nicht – Player wird neu erzeugt${retry ? '' : ' (aufgegeben)'}');
        await _resetPlayer();
        if (retry) return _play(clip, retry: false);
        return false;
      }
      // Sicherheitsnetz, falls das Ende-Ereignis ausbleibt
      final ms = (clip.seconds * 1000).round() + 800;
      await done.future.timeout(Duration(milliseconds: ms), onTimeout: () {});
      return true;
    } catch (e, st) {
      voiceLog('Wiedergabe-Fehler (${clip.path}): $e\n$st');
      lastError.value = 'Wiedergabe: $e';
      await _resetPlayer();
      if (retry && gen == _generation) return _play(clip, retry: false);
      return false;
    } finally {
      await sub.cancel();
      await stateSub.cancel();
      await posSub.cancel();
    }
  }

  Future<void> _resetPlayer() async {
    final old = _player;
    _player = _newPlayer();
    _contextSet = false;
    try {
      await old.dispose();
    } catch (_) {}
  }

  Future<void> _speakSystem(String text) async {
    text = stripEnglishMarks(text);
    try {
      final t = _system ??= FlutterTts();
      await t.awaitSpeakCompletion(true);
      await t.setLanguage(language == 'en' ? 'en-US' : 'de-DE');
      if (systemVoice.contains('|') && _systemVoiceSet != systemVoice) {
        final i = systemVoice.indexOf('|');
        try {
          await t.setVoice({'name': systemVoice.substring(0, i), 'locale': systemVoice.substring(i + 1)});
          _systemVoiceSet = systemVoice;
        } catch (e) {
          voiceLog('Gerätestimme nicht gesetzt: $e');
        }
      }
      await t.setSpeechRate(0.5 * speed);
      engineLabel = 'Systemstimme';
      await t.speak(text).timeout(Duration(seconds: 10 + text.length ~/ 8), onTimeout: () => null);
    } catch (e) {
      voiceLog('Systemstimme-Fehler: $e');
      lastError.value = 'Systemstimme: $e';
    }
  }

  /// Test für den Systemcheck: erzeugt einen Satz, spielt ihn ab und meldet Details.
  /// Wirft nie – liefert (ok, Bericht).
  Future<(bool, String)> diagnose(String dir) async {
    final sw = Stopwatch()..start();
    final report = StringBuffer('Stimmen-Ordner: $dir\n');
    try {
      final files = Directory(dir).listSync(recursive: true).whereType<File>().map((f) => f.path.substring(dir.length)).toList();
      report.writeln('Dateien: ${files.length} (onnx: ${files.where((f) => f.endsWith('.onnx')).join(', ')})');
    } catch (e) {
      report.writeln('Ordner nicht lesbar: $e');
    }
    _TtsWorker? w;
    try {
      w = await _TtsWorker.start(dir).timeout(const Duration(seconds: 60),
          onTimeout: () => throw Exception('Laden dauert über 60 s'));
      final load = sw.elapsedMilliseconds;
      report.writeln('Geladen in $load ms.');
      final path = '${tempDir.path}/diag_${DateTime.now().millisecondsSinceEpoch}.wav';
      final c = await w.synth('Hallo! So klinge ich.', path, 1.0).timeout(const Duration(seconds: 45),
          onTimeout: () => throw Exception('Erzeugen dauert über 45 s'));
      report.writeln('Audio: ${c.seconds.toStringAsFixed(1)} s, ${c.sampleRate} Hz, '
          '${File(c.path!).lengthSync()} Bytes, erzeugt in ${sw.elapsedMilliseconds - load} ms.');
      final played = await _play(c);
      report.writeln(played ? 'Wiedergabe gestartet.' : 'Wiedergabe fehlgeschlagen: ${lastError.value}');
      voiceLog('Diagnose OK\n$report');
      return (played, report.toString());
    } catch (e, st) {
      report.writeln('FEHLER: $e');
      voiceLog('Diagnose fehlgeschlagen\n$report$st');
      return (false, report.toString());
    } finally {
      await w?.dispose();
    }
  }

  Future<void> dispose() async {
    stop();
    await _piper?.dispose();
    await _player.dispose();
    await _murmurPlayer?.dispose();
  }
}

class _QueueItem {
  _QueueItem(this.text);
  final String text;
  Future<_Clip?>? clip;
  _Clip? ready; // fertig berechnet
  /// Erster Teil des Satzes (Pocket TTS): spielt schon, während der Rest noch entsteht.
  Completer<_Clip?>? part;
}

class _Clip {
  _Clip(this.path, this.seconds, this.sampleRate);
  final String? path;
  final double seconds;
  final int sampleRate;
}

// ===========================================================================
// Fassade für die App (Diktat-Taste + Vorlesen)
// ===========================================================================

class VoiceService {
  VoiceService(this.tempDir) : output = SpeechOutput(tempDir);

  final Directory tempDir;
  final SpeechOutput output;
  final MicStream mic = MicStream();

  final phase = ValueNotifier<VoicePhase>(VoicePhase.idle);
  final recordSeconds = ValueNotifier<int>(0);

  /// Nachricht, die gerade vorgelesen wird (für die Taste).
  final speakingKey = ValueNotifier<Object?>(null);

  ValueNotifier<double> get level => mic.level;

  final List<Float32List> _dictation = [];
  Timer? _timer;

  Transcriber? _stt;
  String? _sttPath;

  SileroClassifier? _silero;
  bool _sileroTried = false;

  /// Silero-Sprachklassifikator (erkennt menschliche Sprache, ignoriert Lärm).
  /// null, wenn er auf diesem Gerät nicht geladen werden kann.
  Future<SileroClassifier?> speechClassifier(Directory dir) async {
    if (_sileroTried) return _silero;
    _sileroTried = true;
    _silero = await SileroClassifier.create(dir);
    return _silero;
  }

  /// Zuhören mit dem Hauptmodell (Qwen3-Omni). Wirft, wenn das Modell gerade beschäftigt ist.
  Future<String> Function(Float32List pcm16k)? omniHear;

  /// Ersatz, wenn das Omni-Modell gerade antwortet (Unterbrechen, Rückfragen): schneller Erkenner.
  Future<Transcriber?> Function()? omniFallback;

  Future<Transcriber> stt(String modelPath) async {
    if (modelPath == 'omni' && omniHear != null) return _OmniStt(omniHear!, omniFallback);
    if (_stt != null && _sttPath == modelPath) return _stt!;
    await _stt?.dispose();
    _stt = null;
    // Ordner = sherpa-onnx-Modell (Canary, Parakeet), Datei = Whisper (whisper.cpp)
    _stt = Directory(modelPath).existsSync()
        ? await SherpaAsr.start(modelPath)
        : _WhisperStt(await SttEngine.load(modelPath));
    _sttPath = modelPath;
    return _stt!;
  }

  /// Whisper aus dem Speicher nehmen (nach dem Gesprächsmodus – Platz fürs Sprachmodell).
  Future<void> releaseStt() async {
    final s = _stt;
    _stt = null;
    _sttPath = null;
    await s?.dispose();
  }

  // ------------------------------------------------------------ Diktat-Taste

  Future<void> startRecording() async {
    if (phase.value != VoicePhase.idle) return;
    await stopSpeaking();
    _dictation.clear();
    await mic.start(_dictation.add);
    recordSeconds.value = 0;
    phase.value = VoicePhase.recording;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      recordSeconds.value = t.tick;
      if (t.tick >= 120) unawaited(mic.stop());
    });
  }

  Future<void> cancelRecording() async {
    _timer?.cancel();
    await mic.stop();
    _dictation.clear();
    phase.value = VoicePhase.idle;
  }

  Future<Transcript> stopAndTranscribe({
    required String modelPath,
    required String language,
    required int threads,
  }) async {
    _timer?.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await mic.stop();
    phase.value = VoicePhase.transcribing;
    try {
      final total = _dictation.fold<int>(0, (a, b) => a + b.length);
      final pcm = Float32List(total);
      var o = 0;
      for (final f in _dictation) {
        pcm.setAll(o, f);
        o += f.length;
      }
      _dictation.clear();
      if (pcm.length < 16000 * 0.4) throw Exception('Aufnahme zu kurz');
      return await (await stt(modelPath)).transcribe(pcm, language: language, threads: threads);
    } finally {
      phase.value = VoicePhase.idle;
    }
  }

  // ---------------------------------------------------------------- Vorlesen

  Future<void> speak(String text, {String? voiceDir, Object? key, String language = 'de'}) async {
    await stopSpeaking();
    speakingKey.value = key ?? text.hashCode;
    output
      ..voiceDir = voiceDir
      ..language = language;
    try {
      await output.speakAll(text);
    } finally {
      if (speakingKey.value == (key ?? text.hashCode)) speakingKey.value = null;
    }
  }

  Future<void> stopSpeaking() async {
    speakingKey.value = null;
    output.stop();
  }

  Future<void> dispose() async {
    await cancelRecording();
    await output.dispose();
    await mic.dispose();
    await _stt?.dispose();
  }
}

// ===========================================================================
// Spracherkennung: Whisper (whisper.cpp) oder sherpa-onnx (Canary, Parakeet)
// ===========================================================================

abstract class Transcriber {
  Future<Transcript> transcribe(Float32List pcm16k, {String language = 'auto', int threads = 4});
  Future<void> dispose();
}

/// Qwen3-Omni hört direkt (über das geladene Hauptmodell). Ist es beschäftigt, übernimmt der schnelle Erkenner.
class _OmniStt implements Transcriber {
  _OmniStt(this._hear, this._fallback);
  final Future<String> Function(Float32List) _hear;
  final Future<Transcriber?> Function()? _fallback;

  @override
  Future<Transcript> transcribe(Float32List pcm16k, {String language = 'auto', int threads = 4}) async {
    final sw = Stopwatch()..start();
    try {
      final text = await _hear(pcm16k);
      return Transcript(text, language == 'auto' ? 'de' : language, sw.elapsed);
    } catch (e) {
      final fb = await _fallback?.call();
      if (fb == null) rethrow;
      voiceLog('Omni beschäftigt ($e) – schneller Erkenner springt ein');
      return fb.transcribe(pcm16k, language: language, threads: threads);
    }
  }

  @override
  Future<void> dispose() async {}
}

class _WhisperStt implements Transcriber {
  _WhisperStt(this._e);
  final SttEngine _e;
  @override
  Future<Transcript> transcribe(Float32List pcm16k, {String language = 'auto', int threads = 4}) =>
      _e.transcribe(pcm16k, language: language, threads: threads);
  @override
  Future<void> dispose() => _e.dispose();
}

/// Schnelle Offline-Erkenner über sherpa-onnx in einem eigenen Isolate.
class SherpaAsr implements Transcriber {
  SherpaAsr._(this._isolate, this._send, this._responses);
  final Isolate _isolate;
  final SendPort _send;
  final Stream<dynamic> _responses;
  int _id = 1;

  static Future<SherpaAsr> start(String dir) async {
    final rp = ReceivePort();
    final errors = ReceivePort();
    final iso = await Isolate.spawn(_asrMain, rp.sendPort, debugName: 'asr', onError: errors.sendPort);
    final responses = rp.asBroadcastStream();
    final crash = Completer<Map>();
    errors.listen((e) {
      if (!crash.isCompleted) crash.complete({'id': 0, 'ok': false, 'error': 'Absturz in der Spracherkennung: $e'});
    });
    final send = await Future.any([responses.first, crash.future.then((m) => throw Exception(m['error']))]) as SendPort;
    final threads = math.max(2, math.min(4, Platform.numberOfProcessors ~/ 2));
    send.send({'cmd': 'load', 'id': 0, 'dir': dir, 'threads': threads});
    final r = await Future.any([
      responses.firstWhere((m) => m is Map && m['id'] == 0).then((m) => m as Map),
      crash.future,
    ]).timeout(const Duration(seconds: 90));
    if (r['ok'] != true) {
      iso.kill(priority: Isolate.immediate);
      throw Exception(r['error'] ?? 'Spracherkennung konnte nicht geladen werden');
    }
    return SherpaAsr._(iso, send, responses);
  }

  @override
  Future<Transcript> transcribe(Float32List pcm16k, {String language = 'auto', int threads = 4}) async {
    final id = _id++;
    final sw = Stopwatch()..start();
    final f = _responses.firstWhere((m) => m is Map && m['id'] == id);
    _send.send({'cmd': 'run', 'id': id, 'pcm': TransferableTypedData.fromList([pcm16k])});
    final r = await f.timeout(const Duration(seconds: 60)) as Map;
    if (r['ok'] != true) throw Exception(r['error'] ?? 'Spracherkennung fehlgeschlagen');
    return Transcript((r['text'] as String).trim(), language == 'auto' ? 'de' : language, sw.elapsed);
  }

  @override
  Future<void> dispose() async {
    _send.send({'cmd': 'dispose', 'id': -1});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }
}

void _asrMain(SendPort out) {
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  sherpa.OfflineRecognizer? rec;
  inbox.listen((dynamic msg) {
    final m = msg as Map;
    final id = m['id'];
    try {
      switch (m['cmd']) {
        case 'load':
          _initSherpa();
          final dir = Directory(m['dir'] as String);
          final files = dir.listSync(recursive: true).whereType<File>().map((f) => f.path).toList()..sort();
          String? pick(String part) =>
              files.where((f) => f.endsWith('.onnx') && f.split('/').last.contains(part)).firstOrNull;
          final tokens = files.where((f) => f.endsWith('tokens.txt')).firstOrNull;
          final enc = pick('encoder'), dec = pick('decoder'), join = pick('joiner');
          if (tokens == null || enc == null || dec == null) {
            out.send({'id': id, 'ok': false, 'error': 'Spracherkennung unvollständig (encoder/decoder/tokens fehlen)'});
            return;
          }
          final threads = m['threads'] as int;
          final name = dir.path.toLowerCase();
          final model = join != null
              ? sherpa.OfflineModelConfig(
                  transducer: sherpa.OfflineTransducerModelConfig(encoder: enc, decoder: dec, joiner: join),
                  modelType: 'nemo_transducer',
                  tokens: tokens,
                  numThreads: threads,
                  debug: false)
              : name.contains('canary')
                  ? sherpa.OfflineModelConfig(
                      canary: sherpa.OfflineCanaryModelConfig(encoder: enc, decoder: dec, srcLang: 'de', tgtLang: 'de'),
                      tokens: tokens,
                      numThreads: threads,
                      debug: false)
                  : sherpa.OfflineModelConfig(
                      whisper: sherpa.OfflineWhisperModelConfig(encoder: enc, decoder: dec, language: 'de'),
                      tokens: tokens,
                      numThreads: threads,
                      debug: false);
          rec = sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(model: model));
          out.send({'id': id, 'ok': true});
        case 'run':
          final pcm = (m['pcm'] as TransferableTypedData).materialize().asFloat32List();
          final st = rec!.createStream();
          st.acceptWaveform(samples: pcm, sampleRate: 16000);
          rec!.decode(st);
          final text = rec!.getResult(st).text;
          st.free();
          out.send({'id': id, 'ok': true, 'text': text});
        case 'dispose':
          rec?.free();
          rec = null;
          inbox.close();
      }
    } catch (e) {
      out.send({'id': id, 'ok': false, 'error': e.toString()});
    }
  });
}

// ===========================================================================
// Piper-Isolate (sherpa-onnx)
// ===========================================================================

class _TtsWorker {
  _TtsWorker(this._isolate, this._send, this._responses, {this.english = false, this.englishNote, this.ptrs = const []});

  /// Native Pocket-Stimmen dieses Prozesses (leer bei Piper/Kokoro)
  final List<int> ptrs;

  /// Laufenden Satz sofort abbrechen (Unterbrechen): ohne das rechnete die Stimme den Satz zu Ende
  /// und bremste Erkennung und Sprachmodell der nächsten Frage aus.
  void stopNow() {
    for (final a in ptrs) {
      PocketTts.stopAt(a);
    }
  }

  /// Englisches Paket mitgeladen: englische Passagen werden englisch gesprochen.
  final bool english;
  final String? englishNote;
  final Isolate _isolate;
  final SendPort _send;
  final Stream<dynamic> _responses;
  int _id = 1;

  static Future<_TtsWorker> start(String voiceDir, {String voice = '', String enDir = ''}) async {
    final rp = ReceivePort();
    final errors = ReceivePort();
    final iso = await Isolate.spawn(_ttsMain, rp.sendPort, debugName: 'piper', onError: errors.sendPort);
    final responses = rp.asBroadcastStream();
    final crash = Completer<Map>();
    errors.listen((e) {
      if (!crash.isCompleted) crash.complete({'id': 0, 'ok': false, 'error': 'Absturz im Sprach-Prozess: $e'});
    });
    final send = await Future.any([responses.first, crash.future.then((m) => throw Exception(m['error']))]) as SendPort;
    send.send({'cmd': 'load', 'id': 0, 'dir': voiceDir, 'voice': voice, 'enDir': enDir});
    final r = await Future.any([
      responses.firstWhere((m) => m is Map && m['id'] == 0).then((m) => m as Map),
      crash.future,
    ]);
    if (r['ok'] != true) {
      iso.kill(priority: Isolate.immediate);
      throw Exception(r['error'] ?? 'Stimme konnte nicht geladen werden');
    }
    return _TtsWorker(iso, send, responses,
        english: r['english'] == true,
        englishNote: r['englishNote'] as String?,
        ptrs: [for (final k in const ['ptr', 'ptrEn']) if ((r[k] as num?)?.toInt() case final a? when a != 0) a]);
  }

  Future<_Clip> synth(String text, String outPath, double speed,
      {double partSeconds = 0, void Function(_Clip part)? onPart}) async {
    final id = _id++;
    StreamSubscription<dynamic>? parts;
    if (partSeconds > 0 && onPart != null) {
      parts = _responses.where((m) => m is Map && m['id'] == id && m['part'] != null).listen((m) {
        final p = m as Map;
        onPart(_Clip(p['part'] as String, (p['seconds'] as num).toDouble(), p['rate'] as int));
      });
    }
    final f = _responses.firstWhere((m) => m is Map && m['id'] == id && m['part'] == null);
    _send.send({'cmd': 'synth', 'id': id, 'text': text, 'out': outPath, 'speed': speed, 'partSeconds': partSeconds});
    final Map r;
    try {
      r = await f as Map;
    } finally {
      await parts?.cancel();
    }
    if (r['ok'] != true) throw Exception(r['error'] ?? 'Sprachausgabe fehlgeschlagen');
    if (r['path'] == null && r['partOnly'] == true) return _Clip(null, 0, 0);
    if (r['path'] == null) throw Exception('Piper hat für „$text“ kein Audio erzeugt');
    return _Clip(r['path'] as String, (r['seconds'] as num).toDouble(), r['rate'] as int);
  }

  Future<void> dispose() async {
    _send.send({'cmd': 'dispose', 'id': -1});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }
}

/// Silero-VAD über sherpa-onnx: entscheidet pro Frame, ob Sprache vorliegt.
class SileroClassifier {
  SileroClassifier._(this._vad);
  final sherpa.VoiceActivityDetector _vad;
  bool _last = false;

  static Future<SileroClassifier?> create(Directory dir) async {
    try {
      _initSherpa();
      final f = File('${dir.path}/silero_vad.onnx');
      final data = await rootBundle.load('assets/vad/silero_vad.onnx');
      if (!f.existsSync() || f.lengthSync() != data.lengthInBytes) {
        await f.parent.create(recursive: true);
        await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
      final vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: f.path,
            threshold: 0.5,
            minSilenceDuration: 0.15,
            minSpeechDuration: 0.1,
            windowSize: 512,
            maxSpeechDuration: 60,
          ),
          sampleRate: 16000,
          numThreads: 1,
          debug: false,
        ),
        bufferSizeInSeconds: 10,
      );
      voiceLog('Silero-VAD geladen');
      return SileroClassifier._(vad);
    } catch (e) {
      voiceLog('Silero-VAD nicht verfügbar, nutze Energie-Erkennung: $e');
      return null;
    }
  }

  bool call(Float32List frame) {
    try {
      _vad.acceptWaveform(frame);
      _last = _vad.isDetected();
      while (!_vad.isEmpty()) {
        _vad.pop();
      }
    } catch (_) {}
    return _last;
  }

  void reset() {
    try {
      _vad.reset();
    } catch (_) {}
    _last = false;
  }
}

bool _sherpaReady = false;

/// sherpa-onnx laden (für weitere Modelle wie Sprecher- und Geräuscherkennung).
void ensureSherpa() => _initSherpa();

/// Lädt die sherpa-onnx-Bibliothek; probiert mehrere Orte (macOS-App-Bundle).
void _initSherpa() {
  if (_sherpaReady) return;
  _initSherpaOnce();
  _sherpaReady = true;
}

void _initSherpaOnce() {
  final errors = <String>[];
  try {
    sherpa.initBindings();
    return;
  } catch (e) {
    errors.add('Standard: $e');
  }
  final candidates = <String>[];
  final exe = File(Platform.resolvedExecutable).parent; // …/Contents/MacOS
  if (Platform.isMacOS) {
    final fw = Directory('${exe.parent.path}/Frameworks');
    candidates.add('${fw.path}/libsherpa-onnx-c-api.dylib');
    try {
      for (final f in fw.listSync(recursive: true).whereType<File>()) {
        if (f.path.endsWith('libsherpa-onnx-c-api.dylib') || f.path.endsWith('/sherpa_onnx_macos')) {
          candidates.add(f.path);
        }
      }
    } catch (e) {
      errors.add('Frameworks nicht lesbar: $e');
    }
  } else if (Platform.isAndroid) {
    candidates.add('libsherpa-onnx-c-api.so');
  }
  for (final c in candidates) {
    try {
      sherpa.initBindings(c);
      return;
    } catch (e) {
      errors.add('$c: $e');
    }
  }
  throw Exception('sherpa-onnx-Bibliothek nicht ladbar:\n${errors.join('\n')}');
}

void _ttsMain(SendPort out) {
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  sherpa.OfflineTts? tts;
  PocketTts? pocket;
  PocketTts? pocketEn; // englisches Paket mit derselben Stimme – für englische Passagen in deutschem Text

  inbox.listen((dynamic msg) {
    final m = msg as Map;
    final id = m['id'];
    try {
      switch (m['cmd']) {
        case 'load':
          final dir = Directory(m['dir'] as String);
          if (!dir.existsSync()) {
            out.send({'id': id, 'ok': false, 'error': 'Stimmen-Ordner fehlt: ${dir.path}'});
            return;
          }
          // Pocket TTS (Kyutai): eigenes Modell über llama.cpp statt sherpa-onnx
          if (PocketTts.isPocketDir(dir.path)) {
            final threads = math.max(2, math.min(4, Platform.numberOfProcessors ~/ 2));
            final v = (m['voice'] as String?) ?? '';
            pocket = PocketTts.load(dir.path, threads: threads, voice: v.isEmpty ? null : v);
            final probe = pocket!.synth('Test.');
            if (probe.isEmpty) {
              out.send({'id': id, 'ok': false, 'error': 'Pocket-Stimme geladen, erzeugt aber kein Audio'});
              return;
            }
            // Englisches Paket dazu (gleiche Stimme): scheitert es, spricht die deutsche Stimme alles allein
            final enDir = (m['enDir'] as String?) ?? '';
            String? enNote;
            if (enDir.isNotEmpty && PocketTts.isPocketDir(enDir)) {
              try {
                final en = PocketTts.load(enDir, threads: threads, voice: pocket!.voice);
                if (en.sampleRate != pocket!.sampleRate || en.synth('Test.').isEmpty) {
                  en.dispose();
                  enNote = 'englisches Paket passt nicht zur Stimme';
                } else {
                  pocketEn = en;
                }
              } catch (e) {
                enNote = '$e';
              }
            }
            out.send({'id': id, 'ok': true, 'engine': 'pocket', 'english': pocketEn != null, 'englishNote': enNote, 'ptr': pocket!.address, 'ptrEn': pocketEn?.address ?? 0});
            return;
          }
          _initSherpa();
          // Archiv kann eine zusätzliche Ordnerebene haben → rekursiv suchen
          final files = dir.listSync(recursive: true).whereType<File>().toList();
          final model = files.where((f) => f.path.endsWith('.onnx')).firstOrNull;
          final tokens = files.where((f) => f.path.endsWith('tokens.txt')).firstOrNull;
          final espeak = dir
              .listSync(recursive: true)
              .whereType<Directory>()
              .where((d) => d.path.endsWith('espeak-ng-data'))
              .firstOrNull;
          if (model == null || tokens == null || espeak == null) {
            out.send({
              'id': id,
              'ok': false,
              'error': 'Stimme unvollständig (onnx: ${model != null}, tokens: ${tokens != null}, '
                  'espeak-ng-data: ${espeak != null})',
            });
            return;
          }
          // Kokoro-Stimmen haben eine voices.bin (Stil-Vektoren), Piper nicht
          final voices = files.where((f) => f.path.endsWith('voices.bin')).firstOrNull;
          // Nicht zu viele Kerne: das Sprachmodell rechnet oft gleichzeitig – zu viele Threads bremsen beide
          final threads = math.max(2, math.min(4, Platform.numberOfProcessors ~/ 2));
          tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
            model: voices != null
                ? sherpa.OfflineTtsModelConfig(
                    kokoro: sherpa.OfflineTtsKokoroModelConfig(
                      model: model.path,
                      voices: voices.path,
                      tokens: tokens.path,
                      dataDir: espeak.path,
                      lang: (m['lang'] as String?) ?? 'de',
                    ),
                    numThreads: threads,
                  )
                : sherpa.OfflineTtsModelConfig(
                    vits: sherpa.OfflineTtsVitsModelConfig(
                      model: model.path,
                      tokens: tokens.path,
                      dataDir: espeak.path,
                      // etwas weniger „Rauschen“ in der Betonung: ruhiger, natürlicher
                      noiseScale: 0.6,
                      noiseScaleW: 0.75,
                    ),
                    // Piper ist klein: 2 Threads reichen und lassen dem Sprachmodell Luft
                    numThreads: 2,
                  ),
          ));
          if (tts!.ptr.address == 0) {
            tts = null;
            out.send({'id': id, 'ok': false, 'error': 'sherpa-onnx konnte die Stimme nicht anlegen (Konfiguration abgelehnt)'});
            return;
          }
          // Probelauf: liefert die Stimme überhaupt Audio?
          final probe = tts!.generate(text: 'Test.', speed: 1.0);
          if (probe.samples.isEmpty) {
            out.send({'id': id, 'ok': false, 'error': 'Stimme geladen, erzeugt aber kein Audio (Phonemisierung fehlgeschlagen)'});
            return;
          }
          out.send({'id': id, 'ok': true});
        case 'synth':
          final pk = pocket;
          if (pk != null) {
            final path = m['out'] as String;
            final rate = pk.sampleRate;
            final partAt = (((m['partSeconds'] as num?) ?? 0) * rate).round();
            var sent = 0; // Samples, die schon als erster Teil verschickt sind
            var gain = 0.0;
            final buf = <double>[];
            final onChunk = partAt <= 0
                ? null
                : (Float32List c) {
                    if (sent != 0) return;
                    buf.addAll(c);
                    // erst teilen, wenn hinter der Wunschstelle genug Ton liegt, um eine Wortpause zu finden
                    final look = rate * 7 ~/ 10;
                    if (buf.length < partAt + look) return;
                    final cut = _quietCut(buf, partAt, partAt + look, rate);
                    if (cut < 0) {
                      sent = -1; // keine Pause gefunden → nicht mitten im Wort trennen, ganzer Satz am Stück
                      return;
                    }
                    final head = Float32List.fromList(buf.sublist(0, cut));
                    gain = _gainFor(head);
                    final p1 = _polishPart(head, rate, gain, start: true);
                    final ppath = path.replaceFirst('.wav', '_a.wav');
                    File(ppath).writeAsBytesSync(encodeWav16(p1, rate));
                    sent = head.length;
                    out.send({'id': id, 'part': ppath, 'seconds': p1.length / rate, 'rate': rate});
                  };
            // Englische Passagen (markiert) spricht das englische Paket, den Rest das deutsche – nahtlos hintereinander
            final raw = m['text'] as String;
            final en = pocketEn;
            Float32List samples;
            if (en == null || !raw.contains(speechEnOpen)) {
              samples = pk.synth(stripEnglishMarks(raw), onChunk: onChunk);
            } else {
              final pieces = <Float32List>[];
              for (final seg in splitEnglishMarks(raw)) {
                pieces.add((seg.$2 ? en : pk).synth(seg.$1.trim(), onChunk: onChunk));
              }
              final all = Float32List(pieces.fold<int>(0, (a, p) => a + p.length));
              var o = 0;
              for (final p in pieces) {
                all.setAll(o, p);
                o += p.length;
              }
              samples = all;
            }
            if (sent < 0) sent = 0;
            if (sent > 0 && samples.length <= sent + rate ~/ 50) {
              out.send({'id': id, 'ok': true, 'path': null, 'partOnly': true});
              return;
            }
            if (samples.isEmpty) {
              out.send({'id': id, 'ok': true, 'path': null});
              return;
            }
            final pcm = sent > 0
                ? _polishPart(Float32List.sublistView(samples, sent), rate, gain, start: false)
                : _polish(samples, rate);
            if (pcm.isEmpty) {
              out.send({'id': id, 'ok': true, 'path': null, 'partOnly': sent > 0});
              return;
            }
            File(path).writeAsBytesSync(encodeWav16(pcm, pk.sampleRate));
            out.send({'id': id, 'ok': true, 'path': path, 'seconds': pcm.length / pk.sampleRate, 'rate': pk.sampleRate});
            return;
          }
          final audio = tts!.generate(text: stripEnglishMarks(m['text'] as String), speed: (m['speed'] as num).toDouble());
          if (audio.samples.isEmpty || audio.sampleRate <= 0) {
            out.send({'id': id, 'ok': true, 'path': null});
            return;
          }
          final path = m['out'] as String;
          final pcm = _polish(audio.samples, audio.sampleRate);
          File(path).writeAsBytesSync(encodeWav16(pcm, audio.sampleRate));
          out.send({
            'id': id,
            'ok': true,
            'path': path,
            'seconds': pcm.length / audio.sampleRate,
            'rate': audio.sampleRate,
          });
        case 'dispose':
          tts?.free();
          tts = null;
          pocket?.dispose();
          pocket = null;
          pocketEn?.dispose();
          pocketEn = null;
          inbox.close();
      }
    } catch (e) {
      out.send({'id': id, 'ok': false, 'error': e.toString()});
    }
  });
}

double _gainFor(Float32List s) {
  var peak = 0.0;
  for (final v in s) {
    final a = v.abs();
    if (a > peak) peak = a;
  }
  return peak < 1e-4 ? 1.0 : math.min(3.0, 0.89 / peak);
}

/// Teilstück eines Satzes: gleiche Lautstärke wie der Rest, nur außen kürzen/einblenden
/// (an der Schnittstelle nichts abschneiden, sonst fehlt ein Stück Wort).
/// Stelle zum Teilen eines Satzes: Mitte der ersten ruhigen Lücke (≥ 60 ms leise) zwischen [from] und [to].
/// −1 = keine Wortpause gefunden (dann nicht teilen – sonst fehlt am Übergang eine Silbe).
int _quietCut(List<double> s, int from, int to, int rate) {
  var peak = 0.0;
  for (var i = 0; i < math.min(s.length, to); i++) {
    final a = s[i].abs();
    if (a > peak) peak = a;
  }
  if (peak < 1e-4) return -1;
  final thr = peak * 0.04;
  final win = rate * 6 ~/ 100; // 60 ms
  var run = 0;
  for (var i = from; i < math.min(s.length, to); i++) {
    run = s[i].abs() < thr ? run + 1 : 0;
    if (run >= win) return i - win ~/ 2;
  }
  return -1;
}

Float32List _polishPart(Float32List s, int rate, double gain, {required bool start}) {
  if (s.isEmpty) return s;
  var a = 0, b = s.length - 1;
  const thr = 0.008;
  if (start) {
    while (a < s.length && s[a].abs() < thr) {
      a++;
    }
    a = math.max(0, a - (rate * 0.02).round());
  } else {
    while (b > 0 && s[b].abs() < thr) {
      b--;
    }
    b = math.min(s.length - 1, b + (rate * 0.14).round());
  }
  if (b <= a) return Float32List(0);
  final out = Float32List.fromList(s.sublist(a, b + 1));
  final fade = math.min((rate * 0.008).round(), out.length ~/ 4);
  for (var i = 0; i < out.length; i++) {
    var g = gain;
    if (start && i < fade) g *= i / fade;
    if (!start && i >= out.length - fade) g *= (out.length - 1 - i) / fade;
    out[i] = (out[i] * g).clamp(-1.0, 1.0);
  }
  return out;
}

/// Klang aufbereiten: Stille am Anfang/Ende kürzen (weniger Pausen zwischen Sätzen),
/// Lautstärke angleichen (manche Stimmen sind sehr leise) und kurz ein-/ausblenden (kein Knacksen).
Float32List _polish(Float32List s, int rate) {
  if (s.isEmpty) return s;
  var peak = 0.0;
  for (final v in s) {
    final a = v.abs();
    if (a > peak) peak = a;
  }
  if (peak < 1e-4) return s;
  final thr = math.max(0.008, peak * 0.02);
  var a = 0, b = s.length - 1;
  while (a < s.length && s[a].abs() < thr) {
    a++;
  }
  while (b > a && s[b].abs() < thr) {
    b--;
  }
  final start = math.max(0, a - (rate * 0.02).round());
  final end = math.min(s.length, b + (rate * 0.14).round());
  final out = Float32List.fromList(s.sublist(start, end));
  final gain = math.min(3.0, 0.89 / peak);
  final fade = math.min((rate * 0.008).round(), out.length ~/ 4);
  for (var i = 0; i < out.length; i++) {
    var g = gain;
    if (i < fade) g *= i / fade;
    if (i >= out.length - fade) g *= (out.length - 1 - i) / fade;
    out[i] = (out[i] * g).clamp(-1.0, 1.0);
  }
  return out;
}
