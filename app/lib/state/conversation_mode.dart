// Gesprächsmodus: freihändig sprechen wie mit einem Menschen.
//
//  zuhören → (Sprechpause oder „Fertig“) → Whisper → Agent → satzweise vorlesen → zuhören
//
// Spricht der Nutzer, während der Agent denkt oder spricht, wird sofort
// unterbrochen ("Barge-in"). "Mach weiter" setzt die unterbrochene Antwort fort,
// weil die bereits gesprochenen Sätze im Verlauf stehen.

import 'skills.dart' show Skill;
import '../l10n.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';

import '../data/models.dart' show Conversation, ChatEntry, newId;
import 'app_controller.dart';
import 'duplex_voice.dart';
import 'standup.dart';
import 'voice_flow.dart';
import 'voice_service.dart';

enum ConvState { off, listening, hearing, transcribing, thinking, speaking }

extension ConvStateLabel on ConvState {
  String get label => switch (this) {
        ConvState.off => 'Aus',
        ConvState.listening => 'Ich höre zu …',
        ConvState.hearing => 'Du sprichst …',
        ConvState.transcribing => 'Verstehe …',
        ConvState.thinking => 'Denke nach …',
        ConvState.speaking => 'Ich spreche …',
      };
}

/// Ein Beitrag im Gesprächsverlauf (für die Dialog-Ansicht).
class VoiceTurn {
  const VoiceTurn({required this.user, required this.text, this.interrupted = false, this.earlier = false});
  final bool user;
  final String text;

  /// Antwort wurde unterbrochen (Tipp, Reinreden, „Stopp“)
  final bool interrupted;

  /// Stammt aus dem Chat vor Beginn des Gesprächs
  final bool earlier;

  VoiceTurn copyWith({String? text, bool? interrupted}) =>
      VoiceTurn(user: user, text: text ?? this.text, interrupted: interrupted ?? this.interrupted, earlier: earlier);
}

class ConversationMode {
  ConversationMode(this.app) {
    agentText.addListener(_syncAgent);
    duplex.onText = _haruSays;
  }
  final AppController app;

  /// Versuch: Haru-4B plaudert, Belvin übernimmt Fragen und Aufträge (nur Mac)
  late final duplex = DuplexVoice(app);
  ChatEntry? _chatter; // laufender Haru-Beitrag im Chat

  void _haruSays(String text) {
    if (state.value == ConvState.thinking || state.value == ConvState.speaking) return;
    var e = _chatter;
    if (e == null) {
      if (text.trim().isEmpty) return;
      final c = target;
      if (c == null) return;
      e = _chatter = _tag(ChatEntry(role: 'assistant', text: '', fast: 'haru'));
      c.entries.add(e);
      _agentIdx = null;
      agentText.value = '';
    }
    e.text = '${e.text}$text'.replaceAll(RegExp(r'\s+'), ' ').trimLeft();
    agentText.value = e.text;
    _keepOpen();
  }

  /// Wann du den laufenden Satz begonnen hast – diese Zeit steht im Verlauf, nicht die der fertigen Antwort.
  DateTime _spokenAt = DateTime.now();

  /// Gehört zu diesem Gespräch: ohne Kennung stünde jede Plauder-Zeile als eigene Karte bei den Ergebnissen
  /// und Belvin wüsste bei der nächsten Frage nichts davon.
  ChatEntry _tag(ChatEntry e) {
    final tag = app.feedTag;
    if (_inFeed && tag != null) {
      e
        ..origin = tag.origin
        ..originId = tag.id;
    }
    return e;
  }

  /// Mitten im Gespräch mit Haru braucht es keinen Namen – erst nach zwei Minuten Stille wieder.
  void _keepOpen() {
    if (!duplex.active.value) return;
    final until = DateTime.now().add(const Duration(minutes: 2));
    if (until.isAfter(_followUntil)) _followUntil = until;
    if (needsName.value) needsName.value = false;
  }

  /// Plauderei: dein Satz kommt in den Verlauf, Haru antwortet.
  void _smallTalk(String text) {
    userText.value = text;
    // Hat Haru schon zu antworten begonnen, bevor dein Satz erkannt war: dein Satz gehört davor, die Antwort läuft weiter
    final early = _chatter;
    final running = early != null && early.time.isAfter(_spokenAt) && _agentIdx != null;
    if (running) {
      turns.value = [...turns.value]..insert(_agentIdx!, VoiceTurn(user: true, text: text));
      _agentIdx = _agentIdx! + 1;
    } else {
      _closeChatter();
      _addUserTurn(text);
    }
    _keepOpen();
    final c = target;
    if (c != null) {
      final mine = _tag(ChatEntry(role: 'user', text: text, time: _spokenAt, viaVoice: true));
      final at = running ? c.entries.indexOf(early) : -1;
      at < 0 ? c.entries.add(mine) : c.entries.insert(at, mine);
      c.updated = DateTime.now();
      unawaited(app.storage.saveConversation(c));
    }
    if (duplex.gate.closed) unawaited(duplex.resume(asked: text));
    duplex.release();
    _startListening();
  }

  void _closeChatter() {
    if (_chatter == null) return;
    _chatter = null;
    final c = target;
    if (c != null) unawaited(app.storage.saveConversation(c));
  }

  /// Verlauf dieses Gesprächs: was du gesagt hast und was Belvin geantwortet hat – zum Nachlesen und Scrollen.
  final turns = ValueNotifier<List<VoiceTurn>>(const []);
  int? _agentIdx; // Antwort der laufenden Runde im Verlauf

  void _addUserTurn(String text) {
    turns.value = [...turns.value, VoiceTurn(user: true, text: text)];
    _agentIdx = null;
  }

  void _syncAgent() {
    final a = agentText.value;
    if (a.trim().isEmpty) return;
    final l = [...turns.value];
    final i = _agentIdx;
    if (i == null || i >= l.length || l[i].user) {
      l.add(VoiceTurn(user: false, text: a));
      _agentIdx = l.length - 1;
    } else {
      l[i] = l[i].copyWith(text: a);
    }
    turns.value = l;
  }

  void _markInterrupted() {
    final i = _agentIdx;
    if (i == null || i >= turns.value.length) return;
    final l = [...turns.value];
    l[i] = l[i].copyWith(interrupted: true);
    turns.value = l;
  }

  /// Im Gespräch gewählter Skill – gilt für die nächste Frage
  final pendingSkill = ValueNotifier<Skill?>(null);

  final state = ValueNotifier<ConvState>(ConvState.off);
  final userText = ValueNotifier<String>('');
  final agentText = ValueNotifier<String>('');

  /// Frage ist gestellt, die Antwort (erste Worte) noch nicht da – auch während „Okay, Moment.“ läuft.
  /// Steuert die Ladeanzeige in jeder Runde, nicht nur in der ersten.
  final waiting = ValueNotifier<bool>(false);
  final error = ValueNotifier<String?>(null);
  final muted = ValueNotifier<bool>(false);

  /// Zeiten der letzten Runde, z. B. „Aufnahme 3,2 s · Erkennung 1,4 s · erste Antwort 2,1 s“.
  final timing = ValueNotifier<String>('');

  /// Erkennt die Spracherkennung gerade Sprache? (Anzeige)
  final voiced = ValueNotifier<bool>(false);

  ValueNotifier<double> get level => app.voice.mic.level;

  // 700 ms Vorlauf: der Anfang des ersten Wortes liegt oft vor dem erkannten Sprachbeginn
  final _vad = VoiceActivityDetector(endSilenceMs: 1200, maxUtteranceMs: 20000, preRollMs: 700);
  SileroClassifier? _silero;

  /// Absender-Modus: Äußerung endet erst mit „Fertig“.
  final manualEnd = ValueNotifier<bool>(false);

  /// true, wenn der Silero-Sprachklassifikator aktiv ist.
  final smartVad = ValueNotifier<bool>(false);

  // Absender-Modus: alles seit Beginn der Runde wird aufgenommen (unabhängig von der Erkennung)
  final List<double> _manualBuf = [];
  bool _manualHeard = false;
  static const _manualMaxSamples = 16000 * 120;

  final _streamer = SentenceStreamer();

  // ---- Flüssiger Sprecherwechsel: kurze Pause → schon erkennen; ist der Satz fertig, gleich antworten,
  // klingt er unfertig („… und“), noch bis zur eingestellten Sprechpause warten.
  static const _shortEndMs = 320;
  final _murmurClock = MurmurClock();
  DateTime _murmurUntil = DateTime(2000); // so lange ist ein eigenes „mhm“ zu hören
  Float32List? _lastPcm; // Ton der laufenden Frage – falls du nach einer Atempause weitersprichst
  DateTime _turnAt = DateTime(2000);
  Future<void>? _withdrawing;
  final _pending = <Float32List>[];
  int _pendingGen = 0;
  DateTime? _speechEndAt;
  // Live-Untertitel, während gesprochen wird (nur bei schneller Spracherkennung)
  final _live = <Float32List>[];
  Timer? _liveTimer;
  bool _liveBusy = false;
  double _sttRatio = -1; // Rechenzeit / Audiolänge der letzten Erkennung
  int _lastFirstMs = 0;
  Future<void> _sttLock = Future.value();

  bool get _smartTurn => app.settings.voiceSmartTurn && !manualEnd.value;

  /// Erkennung nacheinander (ein Modell, ein Rechenweg)
  Future<String> _transcribe(Float32List pcm) {
    final c = Completer<String>();
    _sttLock = _sttLock.then((_) async {
      try {
        final stt = await app.voice.stt(app.sttModelPath!);
        final padded = Float32List(pcm.length + 4000 + 3200)..setRange(4000, 4000 + pcm.length, pcm);
        c.complete((await stt.transcribe(padded, language: _language, threads: app.device.threads)).text.trim());
      } catch (e) {
        c.completeError(e);
      }
    });
    return c.future;
  }

  static Float32List _concat(List<Float32List> parts) {
    final out = Float32List(parts.fold<int>(0, (n, p) => n + p.length));
    var o = 0;
    for (final p in parts) {
      out.setRange(o, o + p.length, p);
      o += p.length;
    }
    return out;
  }

  /// Klingt der Satz fertig? (Satzzeichen am Ende, nicht „und“, „aber“, „äh“ …)
  static bool soundsComplete(String t) {
    final s = t.trim();
    if (s.isEmpty) return false;
    final words = s.split(RegExp(r'\s+'));
    final last = words.last.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    const open = {
      'und', 'oder', 'aber', 'weil', 'dass', 'also', 'äh', 'ähm', 'öhm', 'hm', 'der', 'die', 'das', 'den', 'dem', 'ein', 'eine', 'einen',
      'mit', 'für', 'zu', 'zum', 'zur', 'in', 'im', 'an', 'auf', 'von', 'bei', 'wenn', 'ob', 'wie', 'sondern', 'sowie', 'dann', 'noch',
      'and', 'or', 'but', 'because', 'the', 'a', 'to', 'of', 'with', 'for', 'so', 'uh', 'um', 'if',
    };
    if (open.contains(last)) return false;
    if (s.endsWith(',') || s.endsWith('…') || s.endsWith('-') || s.endsWith('–')) return false;
    if (RegExp(r'[.?!]["“”]?$').hasMatch(s)) return true;
    // ohne Satzzeichen: Fragen/kurze Befehle mit mind. 3 Wörtern gelten als fertig
    return words.length >= 3 && RegExp(r'^(wie|was|wer|wo|wann|warum|wieso|welche[rsn]?|kannst|könntest|mach|zeig|sag|spiel|öffne|schreib|such|what|how|who|where|when|why|can|could|please|play|open|show|tell)\b',
            caseSensitive: false)
        .hasMatch(s);
  }

  /// Äußerung (vorläufig) zu Ende: schon erkennen, dann je nach Satz gleich antworten oder kurz weiter zuhören.
  void _onShortEnd(Float32List pcm) {
    duplex.hold();
    _speechEndAt = DateTime.now();
    _pending.add(pcm);
    _live.clear();
    final total = _pending.fold<int>(0, (n, p) => n + p.length);
    if (total > 16000 * 40) _pending.removeAt(0); // nicht endlos sammeln
    final gen = ++_pendingGen;
    final all = _concat(_pending);
    final sw = Stopwatch()..start();
    final spec = _transcribe(all).then((t) => (t, sw.elapsedMilliseconds));
    state.value = ConvState.transcribing;
    unawaited(() async {
      String text;
      int ms;
      try {
        (text, ms) = await spec;
      } catch (e) {
        if (gen != _pendingGen) return;
        _pending.clear();
        error.value = 'Spracherkennung: $e';
        _startListening();
        return;
      }
      if (gen != _pendingGen || !active) return; // weitergesprochen
      _sttRatio = ms / math.max(1, all.length * 1000 ~/ 16000);
      if (text.isNotEmpty) userText.value = text;
      final waited = DateTime.now().difference(_speechEndAt!).inMilliseconds + _shortEndMs;
      final full = app.settings.voicePauseMs;
      if (!soundsComplete(text) && waited < full) {
        // unfertig: noch zuhören – spricht der Nutzer weiter, wird angehängt
        _prepareAhead(text, paused: true);
        duplex.release();
        state.value = ConvState.hearing;
        await Future<void>.delayed(Duration(milliseconds: full - waited));
        if (gen != _pendingGen || !active || _vad.inSpeech) return;
      }
      // Timer, Erinnerung, App öffnen: sofort ausgeführt und nicht zurückzunehmen – erst sicher sein, dass der Satz zu Ende ist
      if (waited < 800 && parseInstant(text, now: DateTime.now(), name: agentName) != null) {
        await Future<void>.delayed(Duration(milliseconds: 800 - waited));
        if (gen != _pendingGen || !active || _vad.inSpeech) return;
      }
      final audio = all;
      _pending.clear();
      _lastPcm = audio;
      unawaited(_handleUtterance(audio, pre: text, preMs: ms));
    }());
  }

  /// Spricht der Nutzer nach einer kurzen Pause weiter: vorläufiges Ende verwerfen, anhängen.
  void _onSpeechResumed() {
    if (_pending.isEmpty) return;
    _pendingGen++;
    state.value = ConvState.hearing;
  }

  /// Harmloses (nur Lesen) schon beginnen, während noch gesprochen wird – nie, wenn Belvin nicht gemeint ist
  /// (Namens-Modus), gerade eine Ja/Nein-Frage offen ist oder das eigene Echo zu hören sein könnte.
  void _prepareAhead(String text, {bool paused = false}) {
    if (_consent != null || _yesNo != null || DateTime.now().difference(_speakingUntil).inMilliseconds < 1500) return;
    var t = text;
    if (_wake) {
      final rest = stripWakeName(t, agentName);
      if (rest == null && !_followOpen) return;
      if (rest != null) t = rest;
    }
    app.prepareAhead(t, target, paused: paused);
  }

  /// Live-Untertitel: Während gesprochen wird, alle ~0,9 s den bisherigen Text zeigen.
  void _liveTick() {
    if (!active || _liveBusy || !_vad.inSpeech || _live.isEmpty) return;
    if (state.value != ConvState.hearing && state.value != ConvState.listening) return;
    // nur bei schneller Erkennung (Parakeet/Canary, Whisper auf starkem Gerät)
    final fast = _sttRatio >= 0 ? _sttRatio < 0.35 : Directory(app.sttModelPath ?? '').existsSync();
    if (!fast) return;
    final pcm = _concat([..._pending, ..._live]);
    if (pcm.length < 16000 * 0.8) return;
    _liveBusy = true;
    final gen = _pendingGen;
    _transcribe(pcm).then((t) {
      if (gen == _pendingGen && active && _vad.inSpeech && t.isNotEmpty) {
        userText.value = '$t …';
        _prepareAhead(t);
      }
    }).catchError((_) {}).whenComplete(() => _liveBusy = false);
  }
  bool _sttSlow = false;
  int _turn = 0; // erhöht sich bei jeder neuen Runde/Unterbrechung
  bool _speakingStarted = false;

  /// Stimme dieses Gesprächs – mitten im Gespräch wechselt sie nicht.
  String? _voicePath;
  int _bargedTurn = -1;

  /// Die laufende Runde wurde unterbrochen (ihre Antwort wird verworfen)
  bool get _interruptedTurn => _bargedTurn == _turn;
  Future<void>? _turnFuture;
  Timer? _watchdog;
  bool _restartingMic = false;

  /// Bis wann eine Folgefrage ohne Namen angenommen wird.
  DateTime _followUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool _nameCheckBusy = false;
  DateTime? _bargeSince; // Stimme während der Antwort seit … (unterbricht, wenn sie anhält)
  DateTime _speakingUntil = DateTime(2000); // zuletzt lief Belvin' Stimme

  /// Anzeige: Der Agent wartet auf seinen Namen.
  final needsName = ValueNotifier<bool>(false);

  bool get _wake => app.settings.voiceWakeWord;

  /// Reinreden unterbricht nur, wenn ausdrücklich eingeschaltet (sonst brechen Geräusche die Antwort ab).
  bool get _autoBargeIn => app.settings.voiceBargeIn && !_wake;
  String get agentName => app.settings.agentName;
  bool get _followOpen => DateTime.now().isBefore(_followUntil);

  bool get active => state.value != ConvState.off;

  /// Einstellungen (Sprechpause, Absender-Modus, Nahfeld) übernehmen.
  void applySettings() {
    final st = app.settings;
    _vad
      ..endSilenceMs = st.voiceSmartTurn && !st.voiceManualEnd ? math.min(_shortEndMs, st.voicePauseMs) : st.voicePauseMs
      ..nearFieldDb = st.voiceNearField ? 15 : 0
      ..manual = false; // Absender-Modus nimmt selbst auf; VAD nur fürs Unterbrechen
    _vad.classifier = st.voiceSmartVad ? _silero?.call : null;
    smartVad.value = st.voiceSmartVad && _silero != null;
    manualEnd.value = st.voiceManualEnd;
  }

  String get _language => app.settings.sttLanguage == 'auto' ? appLang : app.settings.sttLanguage;

  /// Gespräch ohne offenen Chat → läuft in der Sammlung „Ergebnisse“ (kein neuer Chat je Gespräch)
  bool _inFeed = false;
  String _session = '';

  /// Chat, in dem das Gespräch läuft (Sammlung „Ergebnisse“ oder der offene Chat) – für KI-Modus & Co.
  Conversation? get target => _inFeed ? app.feed : app.current;

  /// [inChat]: im gerade offenen Chat weitersprechen (Wechsel Text → Gespräch); ohne Chat wird einer angelegt.
  Future<void> start({bool inChat = false}) async {
    if (active) return;
    error.value = null;
    var cur = app.current;
    if (inChat && (cur == null || cur.id == AppController.feedId)) {
      final now = DateTime.now();
      cur = Conversation(id: newId(), title: '🎙 ${isEnglish ? 'Conversation' : 'Gespräch'} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}');
      app.conversations.insert(0, cur);
      app.current = cur;
      app.refreshUi();
    }
    _inFeed = !inChat && (cur == null || cur.id == AppController.feedId || cur.entries.isEmpty);
    final now = DateTime.now();
    _session = 'voice:${now.millisecondsSinceEpoch}';
    app.feedTag = _inFeed ? (origin: '🎙 Gespräch ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}', id: _session) : null;
    timing.value = '';
    if (app.engine == null) throw Exception('Bitte zuerst ein Sprachmodell laden.');
    final stt = app.sttModelPath;
    if (stt == null) throw Exception('Für den Gesprächsmodus wird ein Whisper-Modell gebraucht (Systemcheck).');
    await app.voice.stopSpeaking();
    // Whisper vorab laden, damit die erste Antwort schnell kommt
    await app.voice.stt(stt);
    _silero = await app.voice.speechClassifier(Directory('${app.storage.root.path}/vad'));
    applySettings();
    _vad.reset();
    _silero?.reset();
    _manualBuf.clear();
    _manualHeard = false;
    // Fragt der Agent nach Internet, das ansagen – der Nutzer schaut evtl. nicht aufs Display
    app.onConsentAsk = null;
    app.voiceConsentHandler = _askConsentByVoice;
    // Gesprächs-Prompt vorrechnen und Stimme laden → erste Antwort ohne Wartezeit
    _since = DateTime.now();
    // Verlauf: im offenen Chat die letzten Beiträge davor zeigen (zum Anknüpfen), sonst leer beginnen
    _agentIdx = null;
    turns.value = [
      if (!_inFeed && cur != null)
        for (final e in cur.entries.where((e) => (e.role == 'user' || e.role == 'assistant') && e.text.trim().isNotEmpty).toList().reversed.take(6).toList().reversed)
          VoiceTurn(user: e.role == 'user', text: e.text.trim(), earlier: true),
    ];
    unawaited(app.warmUp(voice: true));
    // englisches Paket für englische Namen/Passagen (einmalig, im Hintergrund)
    unawaited(app.ensureEnglishVoice());
    // eigenes kleines Gesprächsmodell neben dem Hauptmodell (schnellere Antworten)
    unawaited(app.prepareVoiceModel());
    // Neue Standardstimme (Pocket TTS): am Desktop einmalig automatisch einrichten
    if (!app.device.isMobile && app.newDefaultVoice != null) unawaited(app.adoptNewDefaultVoice());
    app.voice.output
      ..voiceDir = (_voicePath = app.talkVoicePath)
      ..systemVoice = app.settings.systemVoice
      ..slowSynth = 0
      ..language = _language == 'en' ? 'en' : 'de';
    unawaited(app.voice.output.warmUp());
    // Wer das Gespräch gerade geöffnet hat, meint den Agenten – erste Frage ohne Namen
    _followUntil = DateTime.now().add(const Duration(seconds: 30));
    needsName.value = false;
    state.value = ConvState.listening;
    await app.voice.mic.start(_onFrame, echoCancel: true);
    unawaited(duplex.start().then((_) => _keepOpen()));
    // Manche Android-Geräte beenden die Aufnahme, wenn die Sprachausgabe läuft → neu starten
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) => _checkMic());
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(const Duration(milliseconds: 900), (_) => _liveTick());
    voiceLog('Gespräch gestartet (Silero: ${smartVad.value}, Absender-Modus: ${manualEnd.value}, '
        'Pause: ${app.settings.voicePauseMs} ms, Sprache: $_language)');
  }

  Future<void> _checkMic() async {
    if (!active || _restartingMic) return;
    final s = state.value;
    // Nicht während der Agent spricht: ein Neustart dort würde die Sprachausgabe stören
    if (s != ConvState.listening && s != ConvState.hearing) return;
    if (DateTime.now().difference(app.voice.mic.lastFrameAt).inMilliseconds < 2000) return;
    _restartingMic = true;
    voiceLog('Mikrofon liefert nichts mehr – starte neu');
    try {
      await app.voice.mic.start(_onFrame, echoCancel: true);
    } catch (e) {
      error.value = 'Mikrofon: $e';
    } finally {
      _restartingMic = false;
    }
  }

  /// Wechsel Gespräch → Text: liefert den Chat, in dem es schriftlich weitergeht.
  /// Lief das Gespräch in „Ergebnisse“, wird daraus ein eigener Chat mit dem bisherigen Verlauf.
  Future<Conversation?> toText() async {
    if (!_inFeed) return app.current;
    final entries = app.feed.entries.where((e) => e.originId == _session).toList();
    final now = DateTime.now();
    final c = Conversation(
      id: newId(),
      title: '🎙 ${isEnglish ? 'Conversation' : 'Gespräch'} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
    );
    for (final e in entries) {
      c.entries.add(ChatEntry.fromJson(e.toJson())
        ..origin = null
        ..originId = null);
    }
    if (entries.isNotEmpty) {
      final firstUser = entries.where((e) => e.role == 'user').firstOrNull;
      if (firstUser != null && firstUser.text.trim().isNotEmpty) {
        final t = firstUser.text.trim();
        c.title = t.length > 48 ? '${t.substring(0, 48)}…' : t;
      }
    }
    app.conversations.insert(0, c);
    await app.storage.saveConversation(c);
    return c;
  }

  Future<void> stop() async {
    _watchdog?.cancel();
    _watchdog = null;
    _liveTimer?.cancel();
    _liveTimer = null;
    _pending.clear();
    _live.clear();
    _lastPcm = null;
    _pendingGen++;
    app.onConsentAsk = null;
    app.feedTag = null;
    app.voiceConsentHandler = null;
    answerConsent(NetworkChoice.deny);
    _turn++;
    _closeChatter();
    duplex.stop();
    state.value = ConvState.off;
    waiting.value = false;
    await app.voice.mic.stop();
    app.voice.output.stop();
    if (app.running) app.stop(isEnglish ? 'conversation ended' : 'Gespräch beendet');
    // Whisper freigeben – mehr Speicher fürs Sprachmodell
    unawaited(app.voice.releaseStt());
    app.releaseVoiceModelLater();
    app.clearAhead();
  }

  void toggleMute() => muted.value = !muted.value;

  // ------------------------------------------------------------ Internet-Freigabe per Stimme

  /// Wofür der Agent gerade Internet möchte (Anzeige mit Knöpfen) – null = keine Frage offen.
  final consentPrompt = ValueNotifier<String?>(null);

  /// Überschrift der offenen Frage (Internet oder „Senden?“).
  final askTitle = ValueNotifier<String>('Internet erlauben? Sag „Ja“ oder „Nein“.');
  Completer<bool?>? _yesNo;

  /// Ja/Nein per Stimme oder Knopf; null = keine Antwort.
  Future<bool?> _askYesNo(String spoken, String title) async {
    final c = _yesNo = Completer<bool?>();
    askTitle.value = '$title Sag „Ja“ oder „Nein“.';
    consentPrompt.value = '';
    _consentSpokenUntil = DateTime.now().add(Duration(milliseconds: 600 + spoken.length * 75));
    final o = app.voice.output;
    _consentMsg = spoken;
    o.begin();
    o.add(spoken);
    o.finish();
    state.value = ConvState.listening;
    final r = await c.future.timeout(const Duration(seconds: 30), onTimeout: () => null);
    _yesNo = null;
    consentPrompt.value = null;
    return r;
  }

  /// Zahl, die zur gesprochenen Freigabe gehört – ein „Ja“ aus Fernseher oder Nebengespräch genügt dann nicht.
  int? _code;

  /// Freigabe beim Bedienen des Mac: „Erlauben 47“, „Nein“ oder Knopf. Die Zahl steht nur am Bildschirm ([show]: Leiste oben).
  Future<bool> askAllow(String what, {required Future<void> Function(String text) show}) async {
    var n = 21 + math.Random().nextInt(78);
    if (n % 10 == 0) n++;
    final word = isEnglish ? 'Allow' : 'Erlauben';
    final c = _yesNo = Completer<bool?>();
    _code = n;
    _consentReasked = false;
    askTitle.value = '$what Sag „$word $n“ oder „Nein“.';
    consentPrompt.value = '';
    await show('„$word $n“ oder „${isEnglish ? 'No' : 'Nein'}“ sagen');
    final msg = isEnglish ? '$what Say allow and the number on the screen.' : '$what Sag Erlauben und die Zahl am Bildschirm.';
    _consentMsg = msg;
    _consentSpokenUntil = DateTime.now().add(Duration(milliseconds: 600 + msg.length * 75));
    app.voice.output.add(msg);
    final r = await c.future.timeout(Duration(seconds: 30 + msg.length ~/ 13), onTimeout: () => null);
    _yesNo = null;
    _code = null;
    consentPrompt.value = null;
    await show('');
    return r == true;
  }
  Completer<NetworkChoice>? _consent;
  bool _consentReasked = false;
  DateTime _consentSpokenUntil = DateTime.fromMillisecondsSinceEpoch(0);

  Future<NetworkChoice> _askConsentByVoice(String purpose) async {
    final c = _consent = Completer<NetworkChoice>();
    askTitle.value = 'Internet erlauben? Sag „Ja“ oder „Nein“.';
    consentPrompt.value = purpose;
    final msg = isEnglish ? 'I need the internet for that. May I? Say yes or no.' : 'Dafür brauche ich das Internet. Darf ich? Sag ja oder nein.';
    _consentMsg = msg;
    // ungefähre Sprechdauer: so lange gilt Gehörtes als Echo der eigenen Frage
    _consentSpokenUntil = DateTime.now().add(Duration(milliseconds: 600 + msg.length * 75));
    app.voice.output.add(msg);
    voiceLog('Frage nach Internet: $purpose');
    _consentReasked = false;
    // Zeit ab Ende der Frage: vorher kann noch der Rest der Antwort laufen
    final r = await c.future.timeout(const Duration(seconds: 35), onTimeout: () {
      voiceLog('Keine Antwort auf die Internet-Frage – abgelehnt');
      return NetworkChoice.deny;
    });
    _consent = null;
    consentPrompt.value = null;
    return r;
  }

  String? _consentMsg;

  /// Antwort per Knopf (oder Stimme) – sofort weiter: Frage nicht zu Ende vorlesen, Anzeige auf „denkt nach“.
  void answerConsent(NetworkChoice choice) {
    final y = _yesNo;
    if (y != null && !y.isCompleted) {
      y.complete(choice != NetworkChoice.deny);
      final m = _consentMsg;
      if (m != null) app.voice.output.drop(m);
      return;
    }
    final c = _consent;
    if (c != null && !c.isCompleted) {
      voiceLog('Internet-Frage beantwortet: $choice');
      c.complete(choice);
      consentPrompt.value = null;
      final m = _consentMsg;
      if (m != null) app.voice.output.drop(m);
      // auch die Nachfrage „Ja oder nein?“ nicht mehr sprechen
      app.voice.output.drop(isEnglish ? 'Yes or no?' : 'Ja oder nein?');
      if (active && choice != NetworkChoice.deny) state.value = ConvState.thinking;
    }
  }

  Future<void> _consentFromSpeech(Float32List pcm) async {
    // Kein Zeitfenster mehr: ein schnelles „Ja“ direkt nach der Frage ging sonst still verloren.
    // Echo der eigenen Frage fangen die Text-Prüfungen unten ab.
    if (pcm.length < 16000 * 0.2) return;
    try {
      final stt = await app.voice.stt(app.sttModelPath!);
      final padded = Float32List(pcm.length + 4000 + 3200)..setRange(4000, 4000 + pcm.length, pcm);
      final text = (await stt.transcribe(padded, language: _language, threads: app.device.threads))
          .text
          .trim()
          .toLowerCase()
          .replaceAll(RegExp('[áàâ]'), 'a'); // „já“ (falsch erkannte Sprache) ist auch ein Ja
      // Die Zahl wird nie vorgelesen – ein eigenes Echo kann sie nicht enthalten
      final code = _code;
      if (code != null && heardCode(text, code) && !RegExp(r'\b(nein|nicht|no|abbrechen|stopp?)\b').hasMatch(text)) {
        voiceLog('Freigabe mit Zahl: "$text"');
        answerConsent(NetworkChoice.once);
        return;
      }
      // eigenes Echo („Darf ich? Sag ja oder nein“) nicht als Antwort werten
      if (text.isEmpty ||
          text.contains('darf ich') ||
          text.contains('soll ich') ||
          (RegExp(r'\bja\b').hasMatch(text) && text.contains('nein')) ||
          (RegExp(r'\byes\b').hasMatch(text) && RegExp(r'\bno\b').hasMatch(text)) ||
          withoutEcho(text, app.voice.output.recentSpoken(const Duration(seconds: 15))) == null) {
        voiceLog('Internet-Frage: eigenes Echo ignoriert: "$text"');
        return;
      }
      final no = RegExp(r'\b(nein|nee|ne|nicht|lieber nicht|lass|stopp?|abbrechen|kein|no|nope)\b').hasMatch(text);
      final yes = code == null && RegExp(r'\b(ja|jo|jep|jawohl|klar|gern|gerne|okay|ok|erlaub\w*|mach|darfst|passt|sicher|bitte|jetzt|immer|los|geht|yes|yeah|yep|sure|go)\b')
          .hasMatch(text);
      voiceLog('Antwort auf Internet-Frage: "$text"');
      if (no) {
        answerConsent(NetworkChoice.deny);
      } else if (yes) {
        answerConsent(NetworkChoice.chat);
      } else if (!_consentReasked && (_consent != null || _yesNo != null)) {
        // nicht verstanden: einmal kurz nachfragen statt stumm zu warten
        _consentReasked = true;
        final again = _code != null ? 'Sag Erlauben und die Zahl am Bildschirm.' : 'Ja oder nein?';
        _consentSpokenUntil = DateTime.now().add(Duration(milliseconds: 600 + again.length * 75));
        app.voice.output.add(isEnglish ? (_code != null ? 'Say allow and the number on the screen.' : 'Yes or no?') : again);
      }
    } catch (e) {
      voiceLog('Internet-Frage: Erkennung fehlgeschlagen: $e');
    }
  }

  /// Tippen auf den Kreis oder „Unterbrechen“: Agent sofort anhalten und zuhören.
  /// Wirkt, solange Belvin spricht, nachdenkt, erkennt oder noch Ton abspielt. Liefert false, wenn es nichts gab.
  bool interrupt() {
    final s = state.value;
    if (!(s == ConvState.speaking || s == ConvState.thinking || s == ConvState.transcribing || canInterrupt)) return false;
    if (s == ConvState.transcribing) voiceLog('Erkennung verworfen: Tipp');
    _bargeIn();
    app.voice.output.stop(); // auch Ton, der nach dem Antwortende noch läuft
    duplex.silence();
    if (duplex.active.value && duplex.gate.closed) unawaited(duplex.resume());
    // Was das Mikrofon während der Antwort aufgenommen hat (Nachhall der eigenen Stimme), nicht als neue Frage nehmen
    _vad.reset();
    _silero?.reset();
    _pending.clear();
    _pendingGen++;
    _live.clear();
    // Getippt = eindeutig an Belvin gerichtet: die nächste Frage geht ohne Namen
    _followUntil = DateTime.now().add(const Duration(seconds: 20));
    _startListening();
    return true;
  }

  /// Gibt es gerade etwas zu unterbrechen? (für den Knopf)
  bool get canInterrupt {
    final s = state.value;
    return s == ConvState.speaking || s == ConvState.thinking || s == ConvState.transcribing || app.voice.output.speaking.value || app.running;
  }

  void _startListening() {
    _manualBuf.clear();
    _manualHeard = false;
    needsName.value = _wake && !_followOpen;
    if (duplex.gate.holding) duplex.release();
    state.value = ConvState.listening;
    if (app.settings.voiceBackchannel) unawaited(app.voice.output.prepareMurmurs(MurmurClock.words(isEnglish)));
  }

  /// „Mhm“, während du länger redest – in einer Atempause, nur mit Echo-Unterdrückung und nur, wenn Belvin gemeint ist.
  void _maybeMurmur() {
    if (duplex.active.value) return; // Haru sagt selbst „mhm“
    if (!app.settings.voiceBackchannel || !_smartTurn || !app.voice.mic.echoCancelling || (_wake && !_followOpen)) return;
    if (state.value != ConvState.hearing || app.voice.output.speaking.value) return;
    final before = _pending.fold<int>(0, (n, p) => n + p.length) * 1000 ~/ 16000;
    final now = DateTime.now();
    final i = _murmurClock.take(now: now, speechMs: before + _vad.utteranceMs, silenceMs: _vad.silenceMs);
    if (i == null) return;
    final d = app.voice.output.murmur(MurmurClock.words(isEnglish)[i]);
    if (d != null) _murmurUntil = now.add(d + const Duration(milliseconds: 200));
  }

  /// Du hast nur Luft geholt und sprichst weiter: Belvin nimmt die angefangene Antwort zurück und hört den ganzen Satz.
  bool _takeBack() {
    final pcm = _lastPcm;
    final s = state.value;
    if (pcm == null || !_smartTurn || (s != ConvState.thinking && s != ConvState.speaking)) return false;
    if (!stillSameThought(now: DateTime.now(), speechEnd: _speechEndAt, firstSound: app.voice.output.firstSoundAt)) return false;
    voiceLog('Weitergesprochen – Antwort zurückgenommen, höre den ganzen Satz');
    _lastPcm = null;
    _turn++;
    _bargedTurn = _turn;
    waiting.value = false;
    app.voice.output.stop();
    if (app.running) app.stop(isEnglish ? 'you kept talking' : 'du hast weitergesprochen');
    _withdrawing = app.withdrawSince(target, _turnAt);
    // im Verlauf: die halbe Frage und den Anfang der Antwort entfernen
    final l = [...turns.value];
    while (l.isNotEmpty && !l.last.user && !l.last.earlier) {
      l.removeLast();
    }
    if (l.isNotEmpty && l.last.user && !l.last.earlier) l.removeLast();
    turns.value = l;
    _agentIdx = null;
    _speakingStarted = false;
    agentText.value = '';
    _pendingGen++;
    _pending
      ..clear()
      ..add(pcm);
    state.value = ConvState.hearing;
    return true;
  }

  /// Absender-Modus: „Ich bin fertig, antworte jetzt.“
  void finishSpeaking() {
    final s = state.value;
    if (s != ConvState.hearing && s != ConvState.listening) return;
    // Getippt = eindeutig an den Agenten gerichtet, Name nicht nötig
    _followUntil = DateTime.now().add(const Duration(seconds: 15));
    if (manualEnd.value) {
      if (_manualBuf.length < 16000 * 0.4) return;
      if (!_manualHeard) {
        // keine Stimme in der Aufnahme – nichts zu erkennen, kein „bitte noch einmal“
        error.value = 'Ich habe noch nichts gehört – sprich einfach, dann „Fertig“.';
        return;
      }
      final pcm = Float32List.fromList(_manualBuf);
      _manualBuf.clear();
      _manualHeard = false;
      _vad.reset();
      unawaited(_handleUtterance(pcm));
      return;
    }
    if (_vad.finish()) {
      unawaited(_handleUtterance(_vad.takeUtterance()));
    } else {
      state.value = ConvState.listening;
    }
  }

  /// Aktuelle Aufnahme verwerfen – auch wenn sie schon erkannt wird oder die Antwort läuft.
  void discardSpeaking() {
    final s = state.value;
    if (s == ConvState.transcribing || s == ConvState.thinking || s == ConvState.speaking) {
      _bargeIn('Verworfen');
    }
    _turn++; // eine laufende Erkennung kommt nicht mehr an
    _vad.reset();
    _silero?.reset();
    _live.clear();
    userText.value = '';
    error.value = null;
    voiceLog('Aufnahme verworfen');
    _startListening();
  }

  void _onFrame(Float32List frame) {
    if (!active || muted.value) return;
    final s = state.value;
    duplex.hear(frame);
    if (s == ConvState.speaking || app.voice.output.speaking.value || duplex.speaking) _speakingUntil = DateTime.now();
    // Während der Agent spricht, höhere Schwelle (Rest-Echo der eigenen Stimme).
    // Mit Echo-Unterdrückung reicht wenig, ohne (Mac-Ersatzweg) braucht es viel
    final aec = app.voice.mic.echoCancelling;
    // Stufe „Wie leicht unterbreche ich Belvin“: leicht / normal / nur deutlich
    final lvl = app.settings.voiceBargeLevel;
    final margin = aec ? 8 : (Platform.isMacOS ? 18 : 12);
    _vad.extraMarginDb = s == ConvState.speaking
        ? margin + (lvl == 'leicht' ? -3 : (lvl == 'deutlich' ? 6 : 0))
        : (duplex.speaking ? margin.toDouble() : (DateTime.now().isBefore(_murmurUntil) ? 6.0 : 0.0));
    final ev = _vad.add(frame);
    voiced.value = _vad.inSpeech;

    if (manualEnd.value) {
      // Absender-Modus: zuhören, bis „Fertig“ getippt wird
      if (ev == VadEvent.speechStart && _autoBargeIn && (s == ConvState.speaking || s == ConvState.thinking)) {
        _bargeIn('Stimme erkannt');
        _startListening();
      }
      if (state.value == ConvState.listening || state.value == ConvState.hearing) {
        _manualBuf.addAll(frame);
        if (_manualBuf.length > _manualMaxSamples) _manualBuf.removeRange(0, _manualBuf.length - _manualMaxSamples);
        if (ev == VadEvent.speechStart || _vad.inSpeech) _manualHeard = true;
        if (_manualHeard && state.value == ConvState.listening) state.value = ConvState.hearing;
      }
      if (ev == VadEvent.speechEnd) _vad.takeUtterance();
      return;
    }

    final busy = s == ConvState.speaking || s == ConvState.thinking;
    if (_consent != null || _yesNo != null) {
      // Frage offen (Internet / Senden): Gesprochenes ist die Antwort darauf
      if (ev == VadEvent.speechEnd) unawaited(_consentFromSpeech(_vad.takeUtterance()));
      return;
    }
    if (_vad.inSpeech && !busy) {
      _live.add(Float32List.fromList(frame));
      if (_live.length > 1500) _live.removeAt(0);
      _maybeMurmur();
    }
    if (ev == VadEvent.speechStart) {
      // Reinreden: erst bei anhaltender Stimme unterbrechen (ein Klacken oder Rest-Echo bricht nicht ab).
      // Mit Namens-Modus unterbrechen nur der Name, „Stopp“ oder ein Tipp.
      if (busy && (_autoBargeIn || s == ConvState.thinking)) {
        _bargeSince = DateTime.now();
        if (_autoBargeIn) app.voice.output.duck(true); // sofort leiser
      }
      if (!busy) {
        _onSpeechResumed();
        _live.clear();
      }
      if (state.value != ConvState.transcribing && !busy) state.value = ConvState.hearing;
    }
    final since = _bargeSince;
    if (since != null && busy && _vad.inSpeech && _vad.voicedMs >= 200 && s == ConvState.thinking && _takeBack()) {
      _bargeSince = null;
    } else if (since != null && busy && _autoBargeIn && _vad.inSpeech && _vad.voicedMs >= _bargeMs) {
      _bargeSince = null;
      if (!_takeBack()) {
        _bargeIn('Stimme erkannt');
        state.value = ConvState.hearing;
      }
    } else if (since != null && !_vad.inSpeech && ev != VadEvent.speechEnd) {
      // nur ein Geräusch: wieder normal laut
      _bargeSince = null;
      app.voice.output.duck(false);
    }
    if (ev == VadEvent.speechEnd) {
      _bargeSince = null;
      final pcm = _vad.takeUtterance();
      final busyNow = state.value == ConvState.speaking || state.value == ConvState.thinking;
      if (busyNow) {
        // Kurzer Einwurf während der Antwort: „Stopp“, „Warte“ oder der Name unterbrechen – das eigene Echo nicht
        unawaited(_checkInterruptByName(pcm));
      } else if (_smartTurn) {
        _onShortEnd(pcm);
      } else {
        _speechEndAt = DateTime.now();
        unawaited(_handleUtterance(pcm));
      }
    }
  }

  /// Agent verstummt und hört zu; bisher Gesprochenes bleibt im Verlauf.
  void _bargeIn([String reason = 'Tipp']) {
    _lastPcm = null;
    if (state.value == ConvState.speaking || state.value == ConvState.thinking) voiceLog('Antwort unterbrochen: $reason');
    _turn++;
    _bargedTurn = _turn;
    waiting.value = false;
    final spoken = _streamer.spokenSoFar;
    app.voice.output.stop();
    final why = _whyText(reason);
    if (app.running) {
      app.stop(why);
    }
    if (_speakingStarted) {
      unawaited(app.markLastAnswerInterrupted(spoken));
      _markInterrupted();
    } else if (turns.value.isNotEmpty && turns.value.last.user && (state.value == ConvState.thinking || state.value == ConvState.speaking)) {
      // Noch keine Antwort da: im Verlauf zeigen, dass und warum abgebrochen wurde
      turns.value = [...turns.value, VoiceTurn(user: false, text: '${isEnglish ? 'Stopped' : 'Abgebrochen'} – $why', interrupted: true)];
      _agentIdx = null;
    }
    _speakingStarted = false;
  }

  /// Wie lange Stimme anhalten muss, bis Reinreden unterbricht (je nach Stufe).
  int get _bargeMs => bargeVoicedMs(app.settings.voiceBargeLevel, echoCancelling: app.voice.mic.echoCancelling);

  /// Grund fürs Unterbrechen in Worten (steht im Chat unter „gestoppt“ und im Gesprächsverlauf).
  String _whyText(String reason) {
    final lvl = app.settings.voiceBargeLevel;
    if (isEnglish) {
      return switch (reason) {
        'Tipp' => 'you tapped interrupt',
        'Stimme erkannt' => 'voice heard while answering (talking over, sensitivity: $lvl)',
        'Verworfen' => 'recording discarded',
        _ => 'interrupted: $reason',
      };
    }
    return switch (reason) {
      'Tipp' => 'du hast auf Unterbrechen getippt',
      'Stimme erkannt' => 'während der Antwort Stimme gehört (Reinreden, Stufe „$lvl“ – änderbar in den Gesprächs-Einstellungen)',
      'Verworfen' => 'Aufnahme verworfen',
      _ => 'unterbrochen: $reason',
    };
  }

  String _sec(int ms) => '${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';

  Future<void> _handleUtterance(Float32List pcm, {String? pre, int preMs = 0}) async {
    // vorherige Runde sauber beenden lassen
    // Nach einem Unterbrechen ist die alte Runde schon ungültig (_turn erhöht) – dann nur kurz warten,
    // bis Sprachmodell und Stimme angehalten haben, statt bis zu 5 s die neue Frage zurückzuhalten
    if (_turnFuture != null) {
      try {
        await _turnFuture!.timeout(Duration(milliseconds: _interruptedTurn ? 1200 : 5000));
      } catch (_) {}
    }
    final myTurn = ++_turn;
    state.value = ConvState.transcribing;
    final audioMs = pcm.length * 1000 ~/ 16000;
    timing.value = 'Aufnahme ${_sec(audioMs)} · erkenne …';
    final sw = Stopwatch()..start();
    String text;
    try {
      // schon während der kurzen Pause erkannt → keine Wartezeit mehr
      text = pre ?? await _transcribe(pcm);
    } catch (e) {
      error.value = 'Spracherkennung: $e';
      voiceLog('Spracherkennung fehlgeschlagen: $e');
      if (myTurn == _turn) _startListening();
      return;
    }
    final sttMs = pre != null ? preMs : sw.elapsedMilliseconds;
    if (pre == null) _sttRatio = sttMs / math.max(1, audioMs);
    timing.value = 'Aufnahme ${_sec(audioMs)} · Erkennung ${_sec(sttMs)}';
    voiceLog('Erkannt (${_sec(audioMs)} Audio in ${_sec(sttMs)}): "$text"');
    _sttSlow = sttMs > 3000;
    if (myTurn != _turn || !active) return;
    // Whisper halluziniert bei Stille gern solche Floskeln
    if (text.isEmpty || RegExp(r'^[\[(].*[\])]$').hasMatch(text) || _isFiller(text)) {
      error.value = text.isEmpty ? 'Nichts verstanden – bitte noch einmal.' : null;
      _startListening();
      return;
    }
    text = fixHeardUrl(collapseRepeats(text))
        // „Regenbogen ? ? ?“ → „Regenbogen?“
        .replaceAllMapped(RegExp(r'\s*([?!.])(?:\s*[?!.])+'), (m) => m.group(1)!)
        .replaceAllMapped(RegExp(r'\s+([?!.,])'), (m) => m.group(1)!);
    // Eigene Stimme über den Lautsprecher mitgehört → nicht darauf antworten (sonst Endlosschleife mit sich selbst).
    // Nur prüfen, wenn du gesprochen hast, während (oder kurz nachdem) Belvin sprach – wer später ähnliche Wörter
    // sagt („Ich meinte das Bundesrechenzentrum in Wien“), ist kein Echo.
    final startedAt = DateTime.now().subtract(Duration(milliseconds: audioMs + sttMs + 300));
    _spokenAt = startedAt;
    final overlap = _speakingUntil.isAfter(startedAt.subtract(const Duration(milliseconds: 1200)));
    final own = overlap ? withoutEcho(text, [...app.voice.output.recentSpoken(const Duration(seconds: 12)), ...duplex.recent(const Duration(seconds: 12))]) : text;
    if (own == null) {
      voiceLog('Eigenes Echo ignoriert: "$text"');
      _startListening();
      return;
    }
    if (own != text) voiceLog('Echo abgeschnitten: "$text" → "$own"');
    text = own;
    if (_wake) {
      final rest = stripWakeName(text, agentName);
      // „Hörst du mich?“ meint immer Belvin – sonst redet man gegen eine Wand
      if (rest == null && !_followOpen && !RegExp(r'hörst du mich|bist du (noch )?da\b|ich höre? dich nicht|can you hear me|are you (still )?there', caseSensitive: false).hasMatch(text)) {
        voiceLog('Ohne „$agentName“ – ignoriert: "$text"');
        // sichtbar machen, warum nichts passiert
        error.value = 'Gehört: „$text“ – sag „$agentName, …“ davor oder tipp auf den Kreis';
        _startListening();
        return;
      }
      if (rest != null && rest.isEmpty) {
        // Nur der Name: zuhören, die Frage kommt gleich
        _followUntil = DateTime.now().add(const Duration(seconds: 12));
        userText.value = '$agentName …';
        _startListening();
        return;
      }
      if (rest != null) text = rest;
    }
    if (duplex.active.value && pendingSkill.value == null) {
      if (isBackchannel(text)) return _startListening(); // „mhm“ hat Haru schon gehört
      if (!isStopCommand(text, agentName) && !talkNeedsBelvin(text, name: agentName)) return _smallTalk(text);
      if (isStopCommand(text, agentName)) duplex.silence();
    }
    await _startTurn(text, myTurn, sttMs, audioMs);
  }

  /// „Stopp“, „Belvin stopp“, „hör auf“ … – reiner Halt-Befehl, keine Frage ans Modell.
  static bool isStopCommand(String text, String name) {
    final rest = stripWakeName(text, name) ?? text;
    return RegExp(
            r'^((ok(ay)?|nein|ja|äh|aeh|hey|moment)[\s,.!]*)?(bitte\s+)?(stopp?( mal)?|halt( stopp?)?|ruhe|still|sei still|sei mal still|hör auf|hoer auf|aufhören|aufhoeren|'
            r'genug|das reicht|reicht|danke,? das reicht|abbrechen|warte( mal| kurz)?|moment( mal)?|unterbrechung|pause|stop it|wait|hold on|shut up)[\s.!,]*(bitte|danke)?[\s.!]*$',
            caseSensitive: false)
        .hasMatch(rest.trim());
  }

  Future<void> _startTurn(String text, int myTurn, int sttMs, int audioMs) async {
    if (isStopCommand(text, agentName)) {
      voiceLog('Halt-Befehl: "$text"');
      app.voice.output.stop();
      if (app.running) app.stop(isEnglish ? 'stop command "$text"' : 'Halt-Befehl „$text“');
      _startListening();
      return;
    }
    // „Starte das Standup zum Thema Preise“: das Gespräch übergibt ans Team
    final wish = standupWish(text);
    final team = wish == null ? null : app.standupTeam(wish.team);
    if (wish != null && team != null) {
      voiceLog('Standup gewünscht: ${team.name}');
      userText.value = text;
      app.standupRequest.value = (team.id, wish.topic);
      return;
    }
    error.value = null;
    needsName.value = false;
    userText.value = text;
    agentText.value = '';
    _addUserTurn(text);
    _turnAt = _spokenAt;
    app.voiceSpokenAt = _spokenAt;
    app.nextAhead();
    state.value = ConvState.thinking;
    _closeChatter();
    duplex.handOver();
    _turnFuture = _respond(text, myTurn, sttMs, audioMs);
    await _turnFuture;
    if (duplex.active.value && myTurn == _turn && active) unawaited(duplex.resume(asked: text, answered: agentText.value));
  }

  /// Namens-Modus: Während der Agent spricht, unterbricht nur der Name („Belvin, stopp“).
  Future<void> _checkInterruptByName(Float32List pcm) async {
    if (_nameCheckBusy || pcm.length < 16000 * 0.3) {
      app.voice.output.duck(false);
      return;
    }
    _nameCheckBusy = true;
    try {
      final sw = Stopwatch()..start();
      final stt = await app.voice.stt(app.sttModelPath!);
      final text = collapseRepeats((await stt.transcribe(pcm, language: _language, threads: app.device.threads)).text.trim());
      final s = state.value;
      // „Stopp“ allein unterbricht auch ohne Namen – außer es ist das eigene Echo
      final stop = (s == ConvState.speaking || s == ConvState.thinking) &&
          isStopCommand(text, agentName) &&
          withoutEcho(text, app.voice.output.recentSpoken(const Duration(seconds: 15))) != null;
      // Kurzer, aber echter Einwurf („Und morgen?“) unterbricht auch ohne Namen; „mhm“ und das eigene Echo nicht
      final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      final cut = !stop && _autoBargeIn && s == ConvState.speaking && !isBackchannel(text) && (words >= 2 || text.endsWith('?')) &&
          withoutEcho(text, app.voice.output.recentSpoken(const Duration(seconds: 15))) != null;
      final rest = stop ? '' : (stripWakeName(text, agentName) ?? (cut ? text : null));
      if (rest == null || (s != ConvState.speaking && s != ConvState.thinking)) {
        if (text.isNotEmpty) voiceLog('Während der Antwort gehört, ohne Namen – weiter: "$text"');
        return;
      }
      _bargeIn(cut ? 'Stimme erkannt' : '„$agentName“ gehört: "$text"');
      if (rest.isEmpty || RegExp(r'^(stopp?|halt|ruhe|still|warte|danke)\W*$', caseSensitive: false).hasMatch(rest)) {
        _followUntil = DateTime.now().add(const Duration(seconds: 12));
        _startListening();
        return;
      }
      await _startTurn(rest, ++_turn, sw.elapsedMilliseconds, pcm.length * 1000 ~/ 16000);
    } catch (e) {
      voiceLog('Namensprüfung fehlgeschlagen: $e');
    } finally {
      _nameCheckBusy = false;
      app.voice.output.duck(false);
    }
  }

  static String _normName(String s) => s
      .toLowerCase()
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int _lev(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce(math.min);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  static String _sound(String s) => s.replaceAll(RegExp('[vwfp]'), 'b').replaceAll('ph', 'b').replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);

  static bool _nameLike(String w, String n) {
    if (w.isEmpty) return false;
    if (w == n || w.startsWith(n)) return true;
    if (n.length >= 4 && w.length >= 3 && _lev(w, n) <= (n.length >= 6 ? 2 : 1)) return true;
    // gleich klingend: „Bellben“ für „Belvin“
    if (n.length >= 5 && w.length >= 5 && w.length <= n.length + 2 && _lev(_sound(w), _sound(n)) <= 1) return true;
    return false;
  }

  /// Text ohne den Namen (und „hey“, „hallo“ davor) – oder null, wenn der Name nicht vorkommt.
  static String? stripWakeName(String text, String name) {
    final n = _normName(name);
    if (n.isEmpty) return text;
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final nameWords = name.trim().split(RegExp(r'\s+')).length;
    for (var i = 0; i < words.length; i++) {
      final end = math.min(words.length, i + nameWords);
      final cand = _normName(words.sublist(i, end).join());
      if (!_nameLike(cand, n)) continue;
      var start = i;
      while (start > 0 && RegExp(r'^(hey|hei|hallo|hi|ok|okay|he|oh|du|liebe[rs]?)$').hasMatch(_normName(words[start - 1]))) {
        start--;
      }
      final rest = [...words.sublist(0, start), ...words.sublist(end)].join(' ');
      return rest.replaceFirst(RegExp(r'^[\s,.!?:;–-]+'), '').trim();
    }
    return null;
  }

  DateTime? _since;

  /// Adressen aus Belvins letzter Antwort – zum Antippen und Kopieren im Gespräch.
  List<(String, String)> get lastLinks {
    final since = _since;
    final e = target?.entries.lastWhere((e) => e.role == 'assistant' && e.fast != 'haru', orElse: () => ChatEntry(role: 'assistant'));
    if (since == null || e == null || e.time.isBefore(since)) return const [];
    return linkPairs(e.text);
  }

  /// Dateien, die der Agent in diesem Gespräch zuletzt erstellt hat (zum Antippen auf der Gesprächsseite).
  List<String> get lastFiles {
    final since = _since;
    final c = _inFeed ? app.feed : app.current;
    if (since == null || c == null) return const [];
    for (final e in c.entries.reversed) {
      if (e.time.isBefore(since)) break;
      if (e.role == 'assistant' && e.files.isNotEmpty) return e.files;
    }
    return const [];
  }

  Future<void> _respond(String text, int myTurn, int sttMs, int audioMs) async {
    await _withdrawing;
    _withdrawing = null;
    // Läuft noch eine andere Antwort (z. B. aus dem Chat)? Erst beenden.
    if (app.running) {
      app.stop(isEnglish ? 'new spoken question' : 'neue Frage im Gespräch');
      // Kleine Modelle am Handy brauchen zum Anhalten etwas länger – sonst ginge die neue Frage verloren
      for (var i = 0; i < 150 && app.running; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      voiceLog('Laufende Chat-Antwort für die Sprachfrage angehalten${app.running ? ' (noch nicht beendet)' : ''}');
    }
    final out = app.voice.output
      ..voiceDir = _voicePath
      ..systemVoice = app.settings.systemVoice
      ..language = _language == 'en' ? 'en' : 'de';
    out.begin();
    _streamer.reset();
    _speakingStarted = false;
    waiting.value = true;
    final sw = Stopwatch()..start();
    final turnStart = DateTime.now().subtract(const Duration(seconds: 1));
    var firstMs = -1;
    var saidWait = false;
    final endAt = _speechEndAt;
    // Dauert die erste Antwort erfahrungsgemäß länger: kurz und natürlich Bescheid geben, statt stumm zu warten
    if (app.settings.voiceBackchannel && _lastFirstMs > 1800) {
      Timer(const Duration(milliseconds: 1100), () {
        if (myTurn != _turn || _speakingStarted || saidWait || !active) return;
        saidWait = true;
        const de = ['Okay, Moment.', 'Gute Frage.', 'Mal sehen.', 'Einen Moment.', 'Okay.'];
        const en = ['Okay, one sec.', 'Good question.', 'Let me see.', 'One moment.', 'Okay.'];
        final list = isEnglish ? en : de;
        out.add(list[(myTurn + DateTime.now().second) % list.length]);
        if (state.value == ConvState.thinking) state.value = ConvState.speaking;
      });
    }
    final sk = pendingSkill.value;
    if (sk != null) {
      pendingSkill.value = null;
      text = '/${sk.command} $text';
    }
    await app.send(text, voice: true, target: _inFeed ? app.feed : null, onToolStart: (tool) {
      // Werkzeuge (Internet) brauchen Zeit: kurz Bescheid geben statt stumm zu warten
      if (myTurn != _turn || _speakingStarted || saidWait) return;
      saidWait = true;
      out.add(switch (tool) {
        'weather' => isEnglish ? 'One moment, checking the weather.' : 'Moment, ich schaue mir das Wetter an.',
        'news' => isEnglish ? 'One moment, getting the news.' : 'Moment, ich hole die Nachrichten.',
        'calculator' => isEnglish ? 'One moment.' : 'Einen Moment.',
        'calendar_list' => isEnglish ? 'One moment, checking your calendar.' : 'Moment, ich schaue in deinen Kalender.',
        'create_document' || 'create_word' || 'create_text' || 'create_excel' || 'create_presentation' || 'edit_file' =>
          isEnglish ? 'One moment, I am creating the file.' : 'Moment, ich erstelle die Datei.',
        _ => isEnglish ? 'One moment, let me check.' : 'Moment, ich schaue nach.',
      });
      if (state.value == ConvState.thinking) state.value = ConvState.speaking;
    }, onAnswer: (raw, done) {
      if (myTurn != _turn) return;
      // Wiederholte Frage und lautes Denken nicht vorlesen
      var full = stripAnswerPreamble(raw, text, done: done);
      if (full == null) return;
      // Nur Gerede über die Frage/Anweisungen, keine Antwort → nachfragen statt vorlesen
      if (done && !_speakingStarted && full.trim().isNotEmpty && onlyPreamble(full, text)) full = isEnglish ? "Sorry, I didn't quite catch that. Could you say it again?" : voiceNotUnderstood;
      if (firstMs < 0 && full.trim().isNotEmpty) {
        waiting.value = false;
        firstMs = sw.elapsedMilliseconds;
        _lastFirstMs = firstMs;
        final total = endAt == null ? null : DateTime.now().difference(endAt).inMilliseconds;
        timing.value = 'Aufnahme ${_sec(audioMs)} · Erkennung ${_sec(sttMs)} · erste Worte nach ${_sec(firstMs)}'
            '${total == null ? '' : ' · Antwort ${_sec(total)} nach deinem Satzende'}';
      }
      agentText.value = full;
      for (final s in _streamer.feed(full, done: done)) {
        out.add(s);
        _speakingStarted = true;
        if (state.value == ConvState.thinking) state.value = ConvState.speaking;
      }
      if (done) out.finish();
    });
    if (myTurn == _turn) waiting.value = false;
    voiceLog('Antwort: erste Worte nach ${firstMs < 0 ? '–' : _sec(firstMs)}, fertig nach ${_sec(sw.elapsedMilliseconds)}');
    // erster hörbarer Ton (die Sprachausgabe startet beim ersten fertigen Satz)
    final snd = out.firstSoundMs;
    if (snd >= 0 && timing.value.isNotEmpty) timing.value = '${timing.value} · ${isEnglish ? 'first sound after' : 'erster Ton nach'} ${_sec(snd)}';
    final tips = <String>[
      if (_sttSlow) 'Spracherkennung langsam → im Systemcheck „Canary“ laden (viel schneller)',
      if (firstMs > 6000) 'Antwort langsam → kleineres Sprachmodell (z. B. Gemma 4 E2B)',
      if (out.slowSynth > 0 && out.voiceDir != null)
        'die Stimme rechnet hier langsamer als Echtzeit → Belvin puffert kurz vor dem Sprechen',
    ];
    if (tips.isNotEmpty) timing.value = '${timing.value}\nTipp: ${tips.join(' · ')}';
    if (myTurn != _turn) return;
    if (agentText.value.trim().isEmpty) {
      // Manche Wege (Schnellweg, Erinnerung, Fehler) schreiben ihre Antwort nur in den Chat –
      // dann die Antwort von dort vorlesen statt „keine Antwort“
      final c = _inFeed ? app.feed : app.current;
      final e = c?.entries.lastWhere((x) => x.role == 'assistant' && !x.time.isBefore(turnStart), orElse: () => ChatEntry(role: 'assistant'));
      final said = (e?.text ?? '').trim().isNotEmpty
          ? cleanSpokenAnswer(e!.text, userInput: text)
          : ((e?.error ?? '').isNotEmpty ? (isEnglish ? 'That did not work: ${e!.error}' : 'Das hat nicht geklappt: ${e!.error}') : '');
      if (said.trim().isNotEmpty) {
        voiceLog('Antwort kam nicht über den Sprachweg – lese sie aus dem Chat vor');
        agentText.value = said;
        out.begin();
        _streamer.reset();
        for (final s in _streamer.feed(said, done: true)) {
          out.add(s);
        }
      } else {
        final why = app.running ? 'Eine andere Antwort läuft noch – frag gleich nochmal.' : null;
        voiceLog('Keine Antwort: running=${app.running}, status=${app.status}, msg=${app.statusMessage}');
        error.value = why ?? app.statusMessage ?? 'Keine Antwort erhalten – ist das Sprachmodell geladen?';
      }
    }
    out.finish();
    // Hängt die Sprachausgabe, trotzdem wieder zuhören
    await out.done.timeout(const Duration(minutes: 3), onTimeout: () => out.stop());
    // Entwurf (E-Mail, WhatsApp) wartet auf Freigabe → per Stimme fragen
    // Gespräch läuft in der Sammlung oder im offenen Chat – dort liegt die Aktion
    final pa = app.pendingActionIn(_inFeed ? app.feed : app.current);
    final a0 = pa?.$1.actions[pa.$2];
    if (pa != null && a0 != null && a0['type'] == 'app' && myTurn == _turn && active) {
      // App öffnen/abspielen hast du gerade selbst gesagt → gleich ausführen, nicht nochmal fragen
      final o = app.voice.output..begin();
      final msg = await app.runAction(pa.$1, pa.$2, approval: 'Im Gespräch gewünscht');
      _agentIdx = null; // Ergebnis der Aktion als eigener Beitrag
      agentText.value = msg;
      o.add(msg.endsWith('.') ? msg : '$msg.');
      o.finish();
      await o.done.timeout(const Duration(seconds: 30), onTimeout: () => o.stop());
    } else if (pa != null && myTurn == _turn && active) {
      // im Gespräch bestätigen – nicht still als Karte im Chat liegen lassen
      final a = pa.$1.actions[pa.$2];
      final isApp = a['type'] == 'app';
      final what = isApp
          ? ((a['query'] ?? '').isNotEmpty
              ? 'Soll ich „${a['query']}“ in ${a['app']} ${a['action'] == 'suchen' ? 'suchen' : 'abspielen'}?'
              : 'Soll ich ${a['app']} öffnen?')
          : 'Soll ich das senden?';
      final yes = await _askYesNo('$what Sag ja oder nein.', isApp ? '${a['app']}?' : 'Senden?');
      if (myTurn == _turn && active) {
        final o = app.voice.output..begin();
        if (yes == true) {
          final msg = await app.runAction(pa.$1, pa.$2, approval: 'Du hast im Gespräch „Ja“ gesagt');
          _agentIdx = null;
          agentText.value = msg;
          o.add(msg.endsWith('.') ? msg : '$msg.');
        } else if (yes == false) {
          o.add(isApp ? 'Okay, mache ich nicht.' : 'Okay, nicht gesendet. Der Entwurf bleibt im Chat.');
        }
        o.finish();
        await o.done.timeout(const Duration(seconds: 30), onTimeout: () => o.stop());
      }
    }
    // Kurz danach geht eine Folgefrage auch ohne Namen
    _followUntil = DateTime.now().add(const Duration(seconds: 20));
    _keepOpen();
    if (_inFeed) app.tagVoice(app.feed, _spokenAt);
    if (myTurn == _turn && active) {
      _speakingStarted = false;
      _startListening();
      final err = out.lastError.value;
      if (err != null) {
        error.value = err;
        out.lastError.value = null;
      }
    }
  }

  /// Whisper wiederholt manchmal denselben Satz – Wiederholungen entfernen.
  static String collapseRepeats(String t) {
    final parts = RegExp(r'[^.!?]+[.!?]*').allMatches(t).map((m) => m.group(0)!.trim()).where((p) => p.isNotEmpty).toList();
    final out = <String>[];
    for (final p in parts) {
      final k = p.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]', unicode: true), '');
      if (out.any((o) => o.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]', unicode: true), '') == k)) continue;
      out.add(p);
    }
    return out.join(' ');
  }

  /// Markdown-Links und nackte Adressen eines Textes: (Beschriftung, Adresse).
  static List<(String, String)> linkPairs(String text) {
    final out = <(String, String)>[];
    for (final m in RegExp(r'\[([^\]]+)\]\((https?://[^)\s]+)\)|(https?://[^\s)\]]+)').allMatches(text)) {
      final url = (m.group(2) ?? m.group(3)!).replaceFirst(RegExp(r'[.,;:!?]+$'), '');
      if (out.any((x) => x.$2 == url)) continue;
      out.add((m.group(1) ?? Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? url, url));
    }
    return out;
  }

  static bool _isFiller(String t) {
    final s = t.toLowerCase().replaceAll(RegExp(r'[^\p{L} ]', unicode: true), '').trim();
    return const {
      'untertitel im auftrag des zdf', 'untertitel im auftrag des zdf 2017', 'untertitel von stephanie geiges',
      'untertitel der amaraorg community', 'vielen dank', 'thanks for watching', 'thank you for watching', 'amen',
      'tschüss', 'bis zum nächsten mal', 'bitte', 'danke', 'danke schön', 'dankeschön', 'hm', 'äh',
    }.contains(s) && t.length < 40;
  }
}
