// Haru-4B über speech.cpp: ein Sprachmodell, das gleichzeitig hört und spricht (Versuch, nur Mac mit Apple-Chip).
// Es plaudert flüssig, ist aber weder zuverlässig bei Fakten noch folgt es Anweisungen – alles Inhaltliche übernimmt
// das Hauptmodell ([talkNeedsBelvin]). Läuft in einem eigenen Isolate, weil jeder Schritt (133 ms Ton) rechnet.

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'bindings.dart' show nativeAlloc, nativeFree;

/// Ein Stück Antwort: 133 ms Ton (24 kHz mono) und der Text, der darin beginnt.
class DuplexFrame {
  const DuplexFrame(this.talk, this.audio, this.text, this.heardMs);

  /// Nummer des Gesprächsabschnitts ([DuplexTalk.open])
  final int talk;
  final Float32List audio;
  final String text;

  /// So viel Mikrofon-Ton hat das Modell bis hier gehört
  final int heardMs;

  bool get audible {
    var sum = 0.0;
    for (final v in audio) {
      sum += v * v;
    }
    return audio.isNotEmpty && math.sqrt(sum / audio.length) > 0.004;
  }
}

/// Wer spricht hier, mit wem und worüber? (Charakterkarte des Modells)
class DuplexCard {
  const DuplexCard({this.name = 'Belvin', this.language = 'de', this.persona = '', this.situation = '', this.otherName = '', this.maxSeconds = 600});
  final String name, language, persona, situation, otherName;
  final int maxSeconds;

  factory DuplexCard.belvin({required String name, bool english = false, String situation = '', String otherName = ''}) => DuplexCard(
        name: name,
        language: english ? 'en' : 'de',
        otherName: otherName,
        persona: english
            ? 'Friendly, calm assistant. Listens closely, speaks briefly and naturally, asks one short question back.'
            : 'Freundlicher, ruhiger Assistent. Hört gut zu, spricht kurz und natürlich, duzt und fragt mit einem kurzen Satz nach.',
        situation: situation,
      );
}

class DuplexException implements Exception {
  DuplexException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Bibliothek, Modell und Gespräch in einem Isolate.
class DuplexTalk {
  DuplexTalk._(this._iso, this._to, this._events);
  final Isolate _iso;
  final SendPort _to;
  final Stream<dynamic> _events;

  final _frames = StreamController<DuplexFrame>.broadcast();
  Stream<DuplexFrame> get frames => _frames.stream;

  /// Meldung, wenn das Gespräch von selbst endet (Fehler, zu langsam, Zeit um)
  final _ended = StreamController<String>.broadcast();
  Stream<String> get ended => _ended.stream;

  int _talk = 0;
  bool _open = false;
  int _sent = 0, _heardMs = 0;

  /// Rückstand: gesendeter, aber noch nicht verarbeiteter Ton
  int get lagMs => _sent * 1000 ~/ 16000 - _heardMs;
  bool get isOpen => _open;

  static Future<DuplexTalk> load({required String library, required String model, String? voiceWav, String device = 'auto'}) async {
    final rp = ReceivePort();
    final iso = await Isolate.spawn(_main, (rp.sendPort, library, model, voiceWav, device), debugName: 'duplex', onError: rp.sendPort, onExit: rp.sendPort);
    final events = rp.asBroadcastStream();
    final first = await events.first;
    if (first is! SendPort) {
      iso.kill();
      rp.close();
      throw DuplexException(first is List && first.isNotEmpty ? '${first.first}' : '$first');
    }
    final t = DuplexTalk._(iso, first, events);
    t._events.listen(t._on, onDone: () {});
    return t;
  }

  Completer<void>? _opening;

  void _on(dynamic m) {
    if (_ended.isClosed) return;
    if (m is (int, Float32List, String, int)) {
      if (m.$1 != _talk) return;
      _heardMs = m.$4;
      _frames.add(DuplexFrame(m.$1, m.$2, m.$3, m.$4));
    } else if (m is (String, int, String)) {
      if (m.$2 != _talk) return;
      final o = _opening;
      if (m.$1 == 'open') {
        _open = true;
        if (o != null && !o.isCompleted) o.complete();
      } else {
        _open = false;
        if (o != null && !o.isCompleted) {
          o.completeError(DuplexException(m.$3));
        } else {
          _ended.add(m.$3);
        }
      }
    } else if (m is List || m == null) {
      _open = false;
      final o = _opening;
      final why = m is List && m.isNotEmpty ? '${m.first}' : 'beendet';
      if (o != null && !o.isCompleted) {
        o.completeError(DuplexException(why));
      } else {
        _ended.add(why);
      }
    }
  }

  /// Neues Gespräch mit dieser Karte (das alte endet).
  Future<void> open(DuplexCard c) {
    _open = false;
    _sent = 0;
    _heardMs = 0;
    final id = ++_talk;
    final o = _opening = Completer<void>();
    _to.send(('open', id, c.name, c.language, c.persona, c.situation, c.otherName, c.maxSeconds));
    return o.future;
  }

  /// Was das Mikrofon hört (16 kHz mono).
  void push(Float32List pcm16k) {
    if (!_open) return;
    _sent += pcm16k.length;
    _to.send((_talk, pcm16k));
  }

  void close() {
    _open = false;
    _talk++;
    _to.send('close');
  }

  Future<void> dispose() async {
    _open = false;
    _talk++;
    _to.send('dispose');
    // Metal bricht das Programm ab, wenn ein Modell beim Beenden noch geladen ist → auf das Aufräumen warten
    await _events.firstWhere((m) => m == 'bye', orElse: () => null).timeout(const Duration(seconds: 10), onTimeout: () => null);
    _iso.kill();
    await _frames.close();
    await _ended.close();
  }

  static void _main((SendPort, String, String, String?, String) a) {
    final (out, library, model, voiceWav, device) = a;
    final s = _Speech(library);
    s.load(model, device);
    if (voiceWav != null) s.addVoice('belvin', voiceWav);
    final rp = ReceivePort();
    out.send(rp.sendPort);
    var talk = 0, heard = 0;
    rp.listen((m) {
      if (m is (int, Float32List)) {
        if (m.$1 != talk || !s.talking) return;
        heard += m.$2.length;
        final err = s.push(m.$2);
        if (err != null) {
          s.end();
          out.send(('end', talk, err));
        }
      } else if (m is (String, int, String, String, String, String, String, int)) {
        s.end();
        talk = m.$2;
        heard = 0;
        final id = talk;
        try {
          s.start(DuplexCard(name: m.$3, language: m.$4, persona: m.$5, situation: m.$6, otherName: m.$7, maxSeconds: m.$8), voiceWav == null ? null : 'belvin',
              (audio, text) => out.send((id, audio, text, heard * 1000 ~/ 16000)));
          out.send(('open', id, ''));
        } catch (e) {
          out.send(('fail', id, '$e'));
        }
      } else if (m == 'close') {
        s.end();
      } else if (m == 'dispose') {
        s.end();
        s.free();
        out.send('bye');
        rp.close();
      }
    });
  }
}

typedef _OnFrameC = Int32 Function(Pointer<Float>, Size, Pointer<Uint8>, Pointer<Void>);

/// Dünne Hülle um die C-Schnittstelle (speech.h, Version 4).
class _Speech {
  _Speech(String path) : _lib = DynamicLibrary.open(path) {
    final v = _lib.lookupFunction<Int32 Function(), int Function()>('speech_api_version_major')();
    if (v != 4) throw DuplexException('speech.cpp: unerwartete Version $v');
  }
  final DynamicLibrary _lib;
  Pointer<Void> _model = nullptr, _dialogue = nullptr;
  NativeCallable<_OnFrameC>? _cb;
  bool get talking => _dialogue != nullptr;

  late final _lastError = _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('speech_last_error');
  late final _optByName = _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Pointer<Int32>), int Function(Pointer<Uint8>, Pointer<Int32>)>('speech_option_from_name');
  late final _setString = _lib.lookupFunction<Int32 Function(Pointer<Void>, Int32, Pointer<Uint8>), int Function(Pointer<Void>, int, Pointer<Uint8>)>('speech_request_set_string');
  late final _setFloat = _lib.lookupFunction<Int32 Function(Pointer<Void>, Int32, Double), int Function(Pointer<Void>, int, double)>('speech_request_set_float');
  late final _pushFn = _lib.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Float>, Size), int Function(Pointer<Void>, Pointer<Float>, int)>('speech_dialogue_push');
  late final _freeDialogue = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('speech_dialogue_free');

  static String _read(Pointer<Uint8> p) {
    if (p == nullptr) return '';
    var n = 0;
    while (p[n] != 0) {
      n++;
    }
    return utf8.decode(p.asTypedList(n), allowMalformed: true);
  }

  T _with<T>(String s, T Function(Pointer<Uint8>) f) {
    final b = utf8.encode(s);
    final p = nativeAlloc(b.length + 1).cast<Uint8>();
    p.asTypedList(b.length + 1)
      ..setAll(0, b)
      ..[b.length] = 0;
    try {
      return f(p);
    } finally {
      nativeFree(p.cast());
    }
  }

  void _check(int status, String what) {
    if (status != 0) throw DuplexException('$what: ${_read(_lastError())}');
  }

  void load(String model, String device) {
    final pp = nativeAlloc(8).cast<Pointer<Void>>();
    try {
      _check(_lib.lookupFunction<Int32 Function(Pointer<Pointer<Void>>), int Function(Pointer<Pointer<Void>>)>('speech_load_params_new')(pp), 'Vorbereiten');
      final params = pp.value;
      final setDevice = _lib.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Uint8>), int Function(Pointer<Void>, Pointer<Uint8>)>('speech_load_params_set_device');
      _with(device, (d) => _check(setDevice(params, d), 'Gerät'));
      _lib.lookupFunction<Int32 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>('speech_load_params_set_warmup')(params, 1);
      final loadFn = _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Pointer<Void>, Pointer<Pointer<Void>>),
          int Function(Pointer<Uint8>, Pointer<Void>, Pointer<Pointer<Void>>)>('speech_model_load');
      pp.value = nullptr;
      final st = _with(model, (m) => loadFn(m, params, pp));
      final err = st == 0 ? '' : _read(_lastError());
      _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('speech_load_params_free')(params);
      if (st != 0) throw DuplexException('Modell laden: $err');
      _model = pp.value;
    } finally {
      nativeFree(pp.cast());
    }
  }

  void addVoice(String name, String wav) {
    final add = _lib.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Uint8>, Pointer<Uint8>),
        int Function(Pointer<Void>, Pointer<Uint8>, Pointer<Uint8>)>('speech_voice_add');
    _with(name, (n) => _with(wav, (w) => _check(add(_model, n, w), 'Stimme')));
  }

  int _option(String name) {
    final p = nativeAlloc(4).cast<Int32>();
    try {
      _check(_with(name, (n) => _optByName(n, p)), 'Einstellung $name');
      return p.value;
    } finally {
      nativeFree(p.cast());
    }
  }

  void start(DuplexCard c, String? voice, void Function(Float32List audio, String text) onFrame) {
    final pp = nativeAlloc(8).cast<Pointer<Void>>();
    try {
      _check(_lib.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>), int Function(Pointer<Void>, Pointer<Pointer<Void>>)>('speech_request_new')(_model, pp), 'Gespräch');
      final rq = pp.value;
      final freeRq = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('speech_request_free');
      try {
        final strings = {
          'language': c.language, 'name': c.name, 'persona': c.persona, 'situation': c.situation, 'other_name': c.otherName,
          'backchannel': 'mid', if (voice != null) 'voice': voice,
        };
        for (final e in strings.entries) {
          if (e.value.isEmpty) continue;
          final o = _option(e.key);
          _with(e.value, (v) => _check(_setString(rq, o, v), 'Einstellung ${e.key}'));
        }
        _check(_setFloat(rq, _option('max_seconds'), c.maxSeconds.toDouble()), 'Einstellung max_seconds');
        final cb = _cb = NativeCallable<_OnFrameC>.isolateLocal((Pointer<Float> s, int n, Pointer<Uint8> t, Pointer<Void> _) {
          onFrame(Float32List.fromList(s.asTypedList(n)), _read(t));
          return 0;
        }, exceptionalReturn: 1);
        final startFn = _lib.lookupFunction<
            Int32 Function(Pointer<Void>, Int32, Pointer<NativeFunction<_OnFrameC>>, Pointer<Void>, Pointer<Pointer<Void>>),
            int Function(Pointer<Void>, int, Pointer<NativeFunction<_OnFrameC>>, Pointer<Void>, Pointer<Pointer<Void>>)>('speech_dialogue_start');
        pp.value = nullptr;
        final st = startFn(rq, 16000, cb.nativeFunction, nullptr, pp);
        final err = st == 0 ? '' : _read(_lastError());
        _dialogue = pp.value;
        if (st != 0) {
          end();
          throw DuplexException('Gespräch beginnen: $err');
        }
      } finally {
        freeRq(rq);
      }
    } finally {
      nativeFree(pp.cast());
    }
  }

  /// null = in Ordnung, sonst der Grund fürs Ende
  String? push(Float32List pcm) {
    final p = nativeAlloc(pcm.length * 4).cast<Float>();
    try {
      p.asTypedList(pcm.length).setAll(0, pcm);
      final st = _pushFn(_dialogue, p, pcm.length);
      return st == 0 ? null : (st > 0 ? 'angehalten' : _read(_lastError()));
    } finally {
      nativeFree(p.cast());
    }
  }

  void end() {
    if (_dialogue != nullptr) _freeDialogue(_dialogue);
    _dialogue = nullptr;
    _cb?.close();
    _cb = null;
  }

  void free() {
    if (_model != nullptr) _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('speech_model_free')(_model);
    _model = nullptr;
  }
}

/// Was darf aus Harus Mund hörbar werden? Solange nicht klar ist, ob die Frage an das Hauptmodell geht, wird
/// zurückgehalten; antwortet das Hauptmodell, schweigt Haru.
class DuplexGate {
  DuplexGate({this.maxHoldMs = 1500});
  final int maxHoldMs;
  final _held = <DuplexFrame>[];
  DateTime? _holdSince;
  bool _closed = false;

  bool get closed => _closed;
  bool get holding => _holdSince != null;

  /// Du hast eben aufgehört zu reden – erst verstehen, dann sprechen lassen.
  void hold(DateTime now) {
    if (!_closed) _holdSince ??= now;
  }

  /// Rückgabe: was jetzt abgespielt werden soll
  List<DuplexFrame> add(DuplexFrame f, DateTime now) {
    if (_closed) return const [];
    final since = _holdSince;
    if (since == null) return [f];
    _held.add(f);
    // Erkennung hängt: lieber plaudern als stumm bleiben
    return now.difference(since).inMilliseconds > maxHoldMs ? release() : const [];
  }

  /// Plauderei: Zurückgehaltenes abspielen – ohne die Stille davor, sonst käme alles verspätet.
  List<DuplexFrame> release() {
    _holdSince = null;
    if (_closed) return const [];
    final out = _held.skipWhile((f) => !f.audible).toList();
    _held.clear();
    return out;
  }

  /// Das Hauptmodell übernimmt.
  void close() {
    _closed = true;
    _holdSince = null;
    _held.clear();
  }

  void reopen() {
    _closed = false;
    _holdSince = null;
    _held.clear();
  }
}

/// Geht das Gesagte an das Hauptmodell? Ja bei allem mit Inhalt: Aufträge, Fragen nach Fakten, Rechnen, Termine, Persönliches
/// aus Chats – und wenn es jemandem schlecht geht. Nein bei Plauderei („Wie geht’s dir?“, „Ich bin heute müde“).
bool talkNeedsBelvin(String text, {String name = 'Belvin'}) {
  final t = text.toLowerCase().replaceAll(RegExp('\\b${RegExp.escape(name.toLowerCase())}\\b'), ' ').replaceAll('’', "'").replaceAll(RegExp(r'[\s,;:!.…–-]+'), ' ').trim();
  final words = t.split(RegExp(r'[^\p{L}\d]+', unicode: true)).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return false;
  // Not und Gesundheit nie einem Plaudermodell überlassen
  if (RegExp(r'umbringen|sterben|suizid|selbstmord|nicht mehr leben|will nicht mehr|verletz|ritz|notfall|notruf|überdosis|brustschmerz|keine luft|tablette|medikament|'
          r'kill myself|suicid|want to die|hurt myself|emergency|overdose|chest pain|medication')
      .hasMatch(t)) return true;
  // Fragen, die nur dem Gegenüber gelten
  if (RegExp(r"^(und |na |hey |hallo |hi |so |ja |gut |ach |danke |super |okay |ok |guten (morgen|tag|abend) )*"
          r"(wie geht'?e?s|wie geht es|wie läuft'?s|wie war dein|was machst du( so| gerade| heute)?|was treibst du|alles (gut|klar)|bist du (müde|da|wach|bereit)|hörst du( mich)?|"
          r"freust du dich|magst du|langweilst du|hast du gut|how are you|how's it going|what's up|are you there|can you hear me|do you like)\b")
      .hasMatch(t) && words.length <= 12) return false;
  if (t.contains('?')) return true;
  if (RegExp(r'\b(urls?|links?|adresse|webseite|website|internet)\b').hasMatch(t)) return true;
  // „Ich möchte genau …“, „ich brauche …“ ist ein Auftrag – außer jemand will nur reden oder schlafen
  if (RegExp(r'\bich (möchte|will|brauche|brauch|bräuchte|hätte gern\w*|suche|need|want)\b|\bi (need|want|would like)\b').hasMatch(t) &&
      !RegExp(r'\b(reden|plaudern|quatschen|schlafen|ins bett|ruhe|talk|chat|sleep)\b').hasMatch(t)) return true;
  if (RegExp(r'\d').hasMatch(t)) return true;
  if (RegExp(r'\b(wer|was|wann|wo|wohin|woher|warum|wieso|weshalb|wozu|womit|wie viele?|wie lange|wie weit|wie hoch|wie wird|wie ist|wie macht|wie kann|welche[rsnm]?|'
          r'kannst du|könntest du|würdest du|weißt du|kennst du|gibt es|gibt.s|hast du .*(gefunden|gemacht|geschickt)|ist es|stimmt es|soll ich|'
          r'what|who|when|where|why|which|how|can you|could you|would you|do you know|is there|should i)\b')
      .hasMatch(t)) return true;
  if (RegExp(r'(?<![a-zäöüß])(such\w*|find\w*|zeig\w*|sag mir|erklär\w*|erzähl\w* mir|schreib\w*|erstell\w*|mach\w* (mir|eine?n?|das|den|die|weiter)|öffne\w*|mail|spiel\w*|ruf\w*|schick\w*|send\w*|lies|les\w* vor|'
          r'erinner\w*|merk\w* dir|notier\w*|trag\w*|plan\w*|buch\w*|bestell\w*|kauf\w*|rechne\w*|übersetz\w*|fass\w* .*zusammen|vergleich\w*|prüf\w*|stell\w*|stopp?|start\w*|lösch\w*|ändere?|'
          r'starte|timer|wecker|termin\w*|kalender|wetter|nachrichten|mail|e-mail|whatsapp|ziel\w*|aufgabe\w*|skill|agent\w*|team|preis\w*|kurs\w*|aktie\w*|'
          r'search|find|show|tell me|explain|write|create|make|open|play|call|send|read|remind|remember|note|plan|book|order|calculate|translate|summari[sz]e|compare|check|set|stop|delete|change|weather|news|calendar|email)\b')
      .hasMatch(t)) return true;
  return words.length > 28; // lange Erzählung: da steckt meist eine Bitte drin
}
