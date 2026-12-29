// Anruf-Assistent: Belvin führt ein Telefonat (z. B. Termin vereinbaren).
//
// Stufe 1 (ohne Telefon-Anbieter): Das Telefonat läuft auf einem Telefon im Lautsprecher-Modus
// bzw. am Mac über das iPhone (FaceTime). Belvin hört über das Mikrofon zu und spricht über den
// Lautsprecher. Abwechselnd sprechen: Während Belvin spricht, wird nicht zugehört (sonst hört
// es seine eigene Stimme über das Telefon).
//
//  abgehoben → Begrüßung („KI-Assistent im Auftrag von …“) → Anliegen → zuhören → antworten … → Ergebnis

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';

import '../data/models.dart' show Conversation, ChatEntry, newId;
import '../l10n.dart';
import 'app_controller.dart';
import 'device_bridge.dart';
import 'conversation_mode.dart' show ConversationMode;
import 'voice_service.dart' show voiceLog;

enum CallPhase { setup, waiting, live, ended }

enum CallTurn { listening, hearing, transcribing, thinking, speaking }

extension CallTurnLabel on CallTurn {
  String get label => switch (this) {
        CallTurn.listening => tr('Hört zu …'),
        CallTurn.hearing => tr('Gegenüber spricht …'),
        CallTurn.transcribing => tr('Versteht …'),
        CallTurn.thinking => tr('Überlegt …'),
        CallTurn.speaking => tr('Spricht …'),
      };
}

/// Freizeichen/Besetztzeichen: fast die ganze Energie liegt in ein, zwei reinen Tönen zwischen 400 und 480 Hz.
/// (Europa 425 Hz, Österreich 420 Hz, UK 400+450 Hz, USA 440+480 Hz.) Sprache verteilt sich viel breiter.
bool isRingTone(Float32List pcm, {int sampleRate = 16000}) {
  const win = 800; // 50 ms → etwa 20 Hz Auflösung
  if (pcm.length < win * 4) return false;
  var peak = 0.0;
  for (final v in pcm) {
    final a = v.abs();
    if (a > peak) peak = a;
  }
  if (peak < 0.003) return false;
  final floor = peak * peak * 0.01; // Fenster unter −20 dB der Spitze zählen nicht (Pausen)
  var loud = 0, tonal = 0;
  for (var o = 0; o + win <= pcm.length; o += win) {
    var total = 0.0;
    for (var i = 0; i < win; i++) {
      total += pcm[o + i] * pcm[o + i];
    }
    if (total / win < floor) continue;
    loud++;
    var best = 0.0, second = 0.0;
    for (var f = 400; f <= 480; f += 10) {
      final w = 2 * math.pi * f / sampleRate;
      final k = 2 * math.cos(w);
      var s1 = 0.0, s2 = 0.0;
      for (var i = 0; i < win; i++) {
        final s0 = pcm[o + i] + k * s1 - s2;
        s2 = s1;
        s1 = s0;
      }
      final frac = 2 * (s1 * s1 + s2 * s2 - k * s1 * s2) / (win * total);
      if (frac > best) {
        second = best;
        best = frac;
      } else if (frac > second) {
        second = frac;
      }
    }
    // ein reiner Ton trifft auch die Nachbarfrequenz; zwei Töne teilen sich die Energie
    if (best > 0.6 || best + second > 0.75) tonal++;
  }
  return loud >= 4 && tonal >= loud * 0.7;
}

/// Bandansage, Mailbox oder Warteschleife – da hat noch kein Mensch abgehoben.
bool isAnnouncement(String heard) => RegExp(
        r'nicht erreichbar|mailbox|sprachbox|anrufbeantworter|nach dem (signal|ton|piep|pfeif)|bitte warten|haben sie (noch )?(einen moment |etwas )?geduld|'
        r'der nächste freie|nächster freier|warteschleife|gewählte (ruf)?nummer|kein anschluss|alle leitungen|außerhalb (unserer|der) (öffnungs|geschäfts)zeiten|'
        r'drücken sie die|zu ausbildungszwecken|aufgezeichnet|herzlich willkommen|willkommen bei|ihr anruf (ist|wird)|dieser anruf|gleich für sie da|'
        r'im gespräch|geschäftszeiten|öffnungszeiten|wählen sie (bitte )?die|für .{1,40} (drücken|wählen|sagen) sie|sagen sie (bitte )?(ja|nein|eins|zwei)|leider rufen sie|'
        r'momentan (leider )?nicht|zurzeit (leider )?(nicht|alle)|hinterlassen sie|sprechen sie nach|'
        r'welcome to|your call is|office hours|leave (us )?a message|is not available|currently (closed|unavailable)|'
        r'not available|voice ?mail|after the (tone|beep)|please hold|stay on the line|number you have dialed|all (our )?(agents|lines)|press \d',
        caseSensitive: false)
    .hasMatch(heard);

class CallLine {
  CallLine(this.agent, this.text);
  final bool agent;
  String text;
}

class CallSession {
  CallSession(this.app, this.brief);
  final AppController app;
  final CallBrief brief;

  final phase = ValueNotifier<CallPhase>(CallPhase.setup);
  final turn = ValueNotifier<CallTurn>(CallTurn.listening);
  final lines = ValueNotifier<List<CallLine>>([]);
  final error = ValueNotifier<String?>(null);
  CallOutcome? outcome;
  String endReason = '';
  Conversation? savedTo;

  ValueNotifier<double> get level => app.voice.mic.level;

  // Redet das Gegenüber länger als 12 Sekunden am Stück (Ansage, Band), wird das Stück schon mitgeschrieben –
  // geantwortet wird trotzdem erst in der Pause. Sonst stünde bis zu 25 Sekunden lang nichts am Bildschirm.
  static const _partMs = 12000;
  final _vad = VoiceActivityDetector(endSilenceMs: 1100, maxUtteranceMs: _partMs, preRollMs: 500, marginDb: 10);

  // Beim Warten aufs Abheben in kurzen Stücken hören: Ein Band redet ohne Pause – sonst käme 25 Sekunden lang keine Reaktion.
  final _waitVad = VoiceActivityDetector(endSilenceMs: 700, maxUtteranceMs: 6000, preRollMs: 300, marginDb: 10);
  bool _checking = false;

  /// Beim Warten läuft ein Band (Ansage, Mailbox, Warteschleife) – die Warte-Ansicht sagt das deutlich.
  final tape = ValueNotifier<bool>(false);
  final _sentences = WholeSentences();
  final List<ChatMessage> _msgs = [];
  DateTime _deafUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _started;
  int _gen = 0;
  Future<void> _sttLock = Future.value();

  bool get live => phase.value == CallPhase.live;
  bool get waiting => phase.value == CallPhase.waiting;

  /// Was Belvin beim Warten aufs Abheben gerade hört (Freizeichen, Ansage …).
  final waitNote = ValueNotifier<String>('');
  Future<void>? _prepared;
  Timer? _waitTimer;
  bool _micOn = false;

  /// Kalender, Auftrag, Stimme und Mikrofon bereit machen (einmal je Anruf).
  Future<void> _prepare() => _prepared ??= () async {
        app.settings.callName = brief.myName.trim();
        unawaited(app.saveSettingsNow());
        unawaited(app.freeStrongModel());
        final (busy, free) = await _calendar();
        _msgs
          ..clear()
          ..add(ChatMessage('system', callSystemPrompt(brief, DateTime.now(), busy: busy, free: free)));
        final out = app.voice.output
          ..voiceDir = app.talkVoicePath
          ..systemVoice = app.settings.systemVoice
          ..wholeSentences = true
          ..language = _lang;
        unawaited(app.voice.stt(app.sttModelPath!)); // Spracherkennung vorladen
        // Mikrofon VOR der ersten Ausgabe starten: Startet es während der Wiedergabe, hängt am Mac der Player
        // (Ton bricht ab und setzt neu an – klang wie Stottern)
        await app.voice.stopSpeaking();
        await app.voice.mic.start(_onFrame, echoCancel: true);
        _micOn = true;
        await out.warmUp();
      }();

  /// Gewählt: Belvin hört mit und beginnt von selbst, sobald sich jemand meldet.
  /// Freizeichen, Stille und Ansagen (Mailbox, Warteschleife) lösen nichts aus.
  Future<void> waitForAnswer() async {
    if (phase.value != CallPhase.setup) return;
    error.value = null;
    if (app.sttModelPath == null) {
      error.value = tr('Für den Anruf-Assistenten wird eine Spracherkennung gebraucht (Einstellungen → Sprache).');
      return;
    }
    waitNote.value = tr('Belvin hört zu …');
    tape.value = false;
    _waitVad.reset();
    phase.value = CallPhase.waiting;
    voiceLog('Anruf: warte aufs Abheben – ${brief.who}');
    _waitTimer?.cancel();
    _waitTimer = Timer(const Duration(minutes: 3), () {
      if (waiting) unawaited(cancelWait(note: tr('Niemand hat sich gemeldet.')));
    });
    try {
      await _prepare();
    } catch (e) {
      await cancelWait(note: '$e');
    }
  }

  /// Warten abbrechen (zurück zum Formular).
  Future<void> cancelWait({String? note}) async {
    if (!waiting) return;
    _waitTimer?.cancel();
    phase.value = CallPhase.setup;
    error.value = note;
    _prepared = null;
    if (_micOn) await app.voice.mic.stop();
    _micOn = false;
    app.voice.output.wholeSentences = false;
    unawaited(app.voice.releaseStt());
    voiceLog('Anruf: Warten beendet${note == null ? '' : ' – $note'}');
  }

  /// Beim Warten etwas gehört: Hat sich ein Mensch gemeldet?
  /// Die Warte-Ansicht zeigt immer, was gehört wurde – auch wenn Belvin noch nicht beginnt.
  Future<void> _maybeAnswered(Float32List pcm) async {
    if (isRingTone(pcm)) {
      waitNote.value = tr('Es läutet …');
      voiceLog('Anruf: Freizeichen');
      return;
    }
    if (_checking) return; // das vorige Stück wird noch erkannt
    _checking = true;
    String text;
    try {
      text = await _transcribe(pcm);
    } catch (e) {
      voiceLog('Anruf: Spracherkennung beim Warten: $e');
      waitNote.value = '${tr('Spracherkennung nicht möglich')}: $e';
      return;
    } finally {
      _checking = false;
    }
    if (!waiting) return;
    final junk = text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 2 || RegExp(r'^\[.*\]$|^\(.*\)$').hasMatch(text.trim());
    if (junk) {
      // Musik oder Geräusch ohne Worte (Warteschleife)
      if (pcm.length >= 16000 * 4) {
        tape.value = true;
        waitNote.value = tr('Musik oder Geräusche ohne Worte – Belvin wartet auf einen Menschen.');
      }
      return;
    }
    // Ein Band redet ohne Pause: Das Stück wurde nach 6 Sekunden abgeschnitten. Menschen melden sich kürzer.
    final nonstop = pcm.length >= 16000 * 5.6;
    if (isAnnouncement(text) || nonstop) {
      tape.value = true;
      waitNote.value = '${tr('Es läuft ein Band – Belvin wartet auf einen Menschen. Gehört')}: „$text“';
      voiceLog('Anruf: Band/Ansage – $text');
      return;
    }
    voiceLog('Anruf: abgehoben – Gegenüber: $text');
    await start(heard: text);
  }
  String get _lang => isEnglish ? 'en' : 'de';

  /// Nummer wählen (Telefon-App bzw. am Mac FaceTime/iPhone).
  Future<void> dial() async {
    final n = brief.number.trim();
    if (n.isEmpty || !DeviceBridge.supported) return;
    await app.deviceBridge.dial(n);
  }

  /// Kalender der nächsten zwei Wochen (bleibt am Gerät): belegte Zeiten und freie Lücken.
  Future<(List<String>, List<String>)> _calendar() async {
    if (!DeviceBridge.supported) return (const <String>[], const <String>[]);
    try {
      final now = DateTime.now();
      final ev = await app.deviceBridge.calendarList(now, now.add(const Duration(days: 15)));
      final free = freeSlots(ev, now);
      voiceLog('Anruf: Kalender gelesen – ${ev.length} Termine, ${free.length} Tage mit freien Zeiten');
      return ([for (final e in ev.take(40)) formatEvent(e)], free);
    } catch (e) {
      voiceLog('Anruf: Kalender nicht lesbar: $e');
      return (const <String>[], const <String>[]);
    }
  }

  /// Abgehoben: Agent übernimmt. [heard]: womit sich das Gegenüber gemeldet hat (beim automatischen Start).
  Future<void> start({String? heard}) async {
    if (live || phase.value == CallPhase.ended) return;
    error.value = null;
    if (app.sttModelPath == null) {
      error.value = tr('Für den Anruf-Assistenten wird eine Spracherkennung gebraucht (Einstellungen → Sprache).');
      return;
    }
    _waitTimer?.cancel();
    phase.value = CallPhase.live;
    turn.value = CallTurn.speaking; // ab jetzt nicht mehr mithören, bis die Begrüßung gesprochen ist
    _started = DateTime.now();
    await _prepare();
    if (!live) return;
    _vad.reset();
    tape.value = false;
    _parts = 0;
    final out = app.voice.output;
    if (heard != null) _addLine(false, heard);
    // Begrüßung sofort (fester Satz), parallel denkt das Modell schon über das Anliegen nach
    final hello = callGreeting(brief, english: isEnglish);
    _addLine(true, hello);
    _msgs.add(ChatMessage('assistant', hello));
    out.begin();
    out.add(hello);
    turn.value = CallTurn.speaking;
    voiceLog('Anruf gestartet: ${brief.who} · ${brief.goal}');
    final met = heard == null ? '' : (isEnglish ? ' They answered with: "$heard".' : ' Das Gegenüber hat sich gemeldet mit: „$heard“.');
    await _reply(isEnglish
        ? '(The call was answered and you have greeted them.$met Now state your request briefly.)'
        : '(Es wurde abgehoben und du hast schon gegrüßt.$met Bring jetzt in einem Satz dein Anliegen vor, stell eine Frage und warte auf die Antwort.)',
        continueOutput: true);
  }

  void _addLine(bool agent, String text) {
    lines.value = [...lines.value, CallLine(agent, text)];
  }

  void _onFrame(Float32List frame) {
    if (waiting) {
      if (_waitVad.add(frame) == VadEvent.speechEnd) {
        final pcm = _waitVad.takeUtterance();
        if (pcm.length >= 16000 * 0.35) unawaited(_maybeAnswered(pcm));
      }
      return;
    }
    if (!live) return;
    final t = turn.value;
    // Während Belvin spricht nicht zuhören (sonst hört es seine eigene Stimme übers Telefon)
    if (t == CallTurn.speaking || DateTime.now().isBefore(_deafUntil)) return;
    final ev = _vad.add(frame);
    if (ev == VadEvent.speechStart) {
      _speechAt = DateTime.now();
      // Gegenüber redet weiter, während Belvin noch überlegt → nicht dazwischenreden: Antwort verwerfen, weiter zuhören
      if (t == CallTurn.thinking || t == CallTurn.transcribing) _yield();
      turn.value = CallTurn.hearing;
    }
    if (ev == VadEvent.speechEnd) {
      final pcm = _vad.takeUtterance();
      if (pcm.length < 16000 * 0.35) {
        if (turn.value == CallTurn.hearing) turn.value = CallTurn.listening;
        return;
      }
      // am Stück abgeschnitten (kein Sprechende): mitschreiben, weiter zuhören
      if (pcm.length >= 16000 * (_partMs / 1000 - 0.4)) {
        turn.value = CallTurn.listening; // redet es weiter, meldet die Erkennung gleich wieder „spricht“
        unawaited(_heardPart(pcm));
        return;
      }
      unawaited(_heard(pcm));
    }
  }

  int _parts = 0;

  /// Das Gegenüber redet ohne Pause: Stück mitschreiben und anzeigen, aber nicht dazwischenreden.
  Future<void> _heardPart(Float32List pcm) async {
    final at = DateTime.now();
    String text;
    try {
      text = await _transcribe(pcm);
    } catch (e) {
      error.value = '${tr('Spracherkennung')}: $e';
      return;
    }
    if (!live) return;
    final junk = text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 2 || RegExp(r'^\[.*\]$|^\(.*\)$').hasMatch(text.trim());
    _parts++;
    if (junk) {
      tape.value = true;
      waitNote.value = tr('Musik oder Geräusche ohne Worte – Belvin wartet auf einen Menschen.');
      return;
    }
    _addLine(false, text);
    voiceLog('Anruf – Gegenüber (ohne Pause): $text');
    _heardCount++;
    _carry = _carry.isEmpty ? text : '$_carry $text';
    if (isAnnouncement(text) || _parts >= 2) {
      tape.value = true;
      waitNote.value = tr('Es läuft ein Band – Belvin antwortet, sobald es eine Pause macht.');
    }
    // Hört das Reden genau am Schnitt auf, käme kein weiteres Stück: dann jetzt antworten
    final full = _carry;
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    if (!live || _carry != full || _speechAt.isAfter(at) || turn.value == CallTurn.hearing || turn.value == CallTurn.speaking) return;
    _carry = '';
    _lastHeard = full;
    await _reply(full);
  }

  DateTime _speechAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Bisher Gehörtes, das noch nicht beantwortet wurde (Gegenüber hat weitergeredet).
  String _carry = '';

  /// Gegenüber spricht wieder: laufende Antwort abbrechen, das Gehörte für später aufheben.
  void _yield() {
    _gen++;
    if (app.running) app.stop('Anruf: Gegenüber spricht wieder');
    app.voice.output.stop();
    if (_msgs.isNotEmpty && _msgs.last.role == 'user') _carry = _msgs.removeLast().content;
    voiceLog('Anruf: Gegenüber spricht weiter – warte');
  }

  Future<void> _heard(Float32List pcm) async {
    final my = _gen;
    final heardAt = _speechAt;
    turn.value = CallTurn.transcribing;
    String text;
    try {
      text = await _transcribe(pcm);
    } catch (e) {
      error.value = '${tr('Spracherkennung')}: $e';
      _listen();
      return;
    }
    if (!live) return;
    // Rauschen/Füllwörter ohne Inhalt ignorieren
    if (text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 2 || RegExp(r'^\[.*\]$|^\(.*\)$').hasMatch(text.trim())) {
      if (turn.value == CallTurn.transcribing) _listen();
      return;
    }
    _addLine(false, text);
    _parts = 0;
    tape.value = false;
    voiceLog('Anruf – Gegenüber: $text');
    _heardCount++;
    final full = _carry.isEmpty ? text : '$_carry $text';
    _carry = '';
    // Satz klingt unfertig („… und“, „am Dienstag um“) → kurz weiter zuhören, ob noch etwas kommt
    if (!ConversationMode.soundsComplete(full)) {
      _carry = full;
      turn.value = CallTurn.listening;
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      if (!live || _speechAt != heardAt || _carry != full) return; // es kam noch etwas – das übernimmt die nächste Runde
      _carry = '';
    }
    if (my != _gen && _speechAt != heardAt) return;
    _lastHeard = full;
    await _reply(full);
  }

  Future<String> _transcribe(Float32List pcm) {
    final c = Completer<String>();
    _sttLock = _sttLock.then((_) async {
      try {
        final stt = await app.voice.stt(app.sttModelPath!);
        final padded = Float32List(pcm.length + 4000 + 3200)..setRange(4000, 4000 + pcm.length, pcm);
        c.complete((await stt.transcribe(padded, language: _lang, threads: app.device.threads)).text.trim());
      } catch (e) {
        c.completeError(e);
      }
    });
    return c.future;
  }

  int _heardCount = 0;
  String _lastHeard = '';

  /// Hat das Gegenüber zugestimmt (und nicht abgelehnt)?
  static bool confirms(String heard) {
    final t = heard.toLowerCase();
    if (RegExp(r'\b(nein|leider|geht nicht|nicht möglich|ausgebucht|voll|erst wieder|schlecht)\b').hasMatch(t)) return false;
    return RegExp(r'\b(ja|jawohl|jo|passt|gerne?|okay|ok|in ordnung|eingetragen|notiert|gebucht|perfekt|gut|genau|abgemacht|fix|machen wir|bis dann)\b')
        .hasMatch(t);
  }

  /// Antwort erzeugen und satzweise sprechen.
  Future<void> _reply(String heard, {bool continueOutput = false}) async {
    final my = ++_gen;
    turn.value = continueOutput ? CallTurn.speaking : CallTurn.thinking;
    _msgs.add(ChatMessage('user', heard));
    final out = app.voice.output;
    if (!continueOutput) out.begin();
    _sentences.reset();
    final line = CallLine(true, '');
    var shown = false;
    CallReply? last;
    try {
      await app.callTurn(List.of(_msgs), (raw, done) {
        if (my != _gen || !live) return;
        final r = parseCallReply(raw);
        last = r;
        if (r.spoken.isNotEmpty) {
          line.text = r.spoken;
          if (!shown) {
            shown = true;
            lines.value = [...lines.value, line];
          } else {
            lines.value = List.of(lines.value);
          }
        }
        // Am Telefon die ganze (kurze) Antwort in einem Stück sprechen: keine Lücken zwischen den Sätzen,
        // weil die Stimme nicht mehr gleichzeitig mit dem Sprachmodell rechnen muss
        if (done) {
          if (r.spoken.isNotEmpty) {
            out.add(r.spoken);
            turn.value = CallTurn.speaking;
          }
          out.finish();
        }
      });
    } catch (e) {
      error.value = '$e';
    }
    if (my != _gen || !live) return;
    final r = last;
    _msgs.add(ChatMessage('assistant', r?.spoken ?? ''));
    // Ergebnis nur, wenn das Gegenüber wirklich etwas gesagt und zugestimmt hat – sonst hat das Modell es sich ausgedacht
    final o = r?.outcome;
    var hangUp = r?.hangUp == true;
    if (o != null) {
      if (_heardCount == 0) {
        voiceLog('Anruf: Ergebnis ignoriert – Gegenüber hat noch nichts gesagt');
        hangUp = false;
      } else if (o.booked && !confirms(_lastHeard)) {
        voiceLog('Anruf: Termin nur vorgeschlagen, noch nicht bestätigt („$_lastHeard“) – warte auf Bestätigung');
        _proposed = o;
        hangUp = false;
      } else {
        outcome = o;
      }
    } else if (_proposed != null && confirms(_lastHeard) && _heardCount > 0) {
      // Bestätigung kam nach dem Vorschlag
      outcome = _proposed;
    }
    if (hangUp && _heardCount == 0) hangUp = false;
    await out.done;
    if (my != _gen || !live) return;
    if (hangUp) {
      // Nicht einfach auflegen: kurz warten, ob das Gegenüber noch etwas sagt
      _listen();
      final stamp = _speechAt;
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!live || my != _gen) return;
      if (_speechAt == stamp && turn.value == CallTurn.listening) {
        await end(reason: outcome?.booked == true ? tr('Termin vereinbart') : tr('Gespräch beendet'));
      }
      return;
    }
    _listen();
  }

  CallOutcome? _proposed;

  void _listen() {
    if (!live) return;
    _vad.reset();
    // Nachhall des eigenen Satzes übers Telefon abwarten
    _deafUntil = DateTime.now().add(const Duration(milliseconds: 450));
    turn.value = CallTurn.listening;
  }

  /// Nutzer übernimmt selbst: Belvin verstummt sofort.
  Future<void> takeOver() => end(reason: tr('Du hast übernommen'));

  Future<void> end({String reason = ''}) async {
    if (phase.value == CallPhase.ended) return;
    _waitTimer?.cancel();
    _gen++;
    endReason = reason.isEmpty ? tr('Beendet') : reason;
    phase.value = CallPhase.ended;
    app.voice.output
      ..stop()
      ..wholeSentences = false;
    if (app.running) app.stop('Anruf beendet');
    await app.voice.mic.stop();
    unawaited(app.voice.releaseStt());
    voiceLog('Anruf beendet: $endReason · ${outcome ?? 'ohne Ergebnis'}');
    await _save();
  }

  /// Termin in den Kalender (der Kalender fragt noch einmal nach).
  Future<void> addToCalendar() async {
    final o = outcome;
    if (o == null || !o.booked || !DeviceBridge.supported) return;
    final mins = o.minutes > 0 ? o.minutes : brief.durationMinutes;
    final who = brief.who.trim();
    await app.deviceBridge.calendarInsert(CalendarEvent(
      who.isNotEmpty ? '${tr('Termin')} – $who' : (brief.goal.trim().isEmpty ? tr('Termin') : brief.goal.trim()),
      o.begin!,
      o.begin!.add(Duration(minutes: mins)),
      location: o.place,
      notes: [if (o.note.isNotEmpty) o.note, tr('Vereinbart vom Anruf-Assistenten'), if (brief.number.isNotEmpty) brief.number].join('\n'),
    ));
  }

  /// Mitschrift + Ergebnis als eigenen Chat ablegen.
  Future<void> _save() async {
    final now = DateTime.now();
    final c = Conversation(id: newId(), title: '📞 ${brief.who.trim().isEmpty ? tr('Anruf') : brief.who.trim()}');
    final secs = _started == null ? 0 : now.difference(_started!).inSeconds;
    c.entries.add(ChatEntry(
        role: 'user',
        text: '${tr('Anruf-Auftrag')}: ${brief.goal}\n${tr('Wann es passt')}: ${brief.windows}'
            '${brief.number.isEmpty ? '' : '\n${tr('Nummer')}: ${brief.number}'}'));
    final o = outcome;
    final head = o == null
        ? '**${tr('Ergebnis')}:** ${tr('keines gemeldet')} ($endReason)'
        : o.booked
            ? '**${tr('Termin vereinbart')}:** ${_fmt(o.begin!)}${o.place.isEmpty ? '' : ' · ${o.place}'}${o.note.isEmpty ? '' : ' · ${o.note}'}'
            : '**${tr('Kein Termin')}:** ${o.failure.isEmpty ? endReason : o.failure}';
    final b = StringBuffer('$head\n\n_${tr('Dauer')}: ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')} min_\n\n**${tr('Mitschrift')}**\n');
    for (final l in lines.value) {
      b.writeln('- ${l.agent ? 'Belvin' : (brief.who.trim().isEmpty ? tr('Gegenüber') : brief.who.trim())}: ${l.text}');
    }
    c.entries.add(ChatEntry(role: 'assistant', text: b.toString().trim()));
    app.conversations.insert(0, c);
    await app.storage.saveConversation(c);
    savedTo = c;
    app.refreshUi();
  }

  static String _fmt(DateTime d) {
    const wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
    return '${wd[d.weekday - 1]} ${d.day}.${d.month}.${d.year}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  void dispose() {
    if (waiting) unawaited(cancelWait());
    if (live) unawaited(end(reason: tr('Fenster geschlossen')));
  }
}

/// Gibt nur ganze Sätze weiter (kein Start am Komma) – am Telefon klingt das ruhiger.
class WholeSentences {
  int _done = 0;
  void reset() => _done = 0;

  List<String> feed(String text, {bool done = false}) {
    if (text.length <= _done) return const [];
    final rest = text.substring(_done);
    var cut = done ? rest.length : -1;
    if (!done) {
      for (final m in RegExp(r'[.!?](?=\s)').allMatches(rest)) {
        // „z. B.“, „ca.“, Datumsangaben („3. Dezember“) sind kein Satzende
        final before = rest.substring(0, m.start);
        if (RegExp(r'(\b(z|B|ca|bzw|Dr|Nr|Str|usw|etc)|\d)$').hasMatch(before)) continue;
        cut = m.end;
      }
    }
    if (cut <= 0) return const [];
    _done += cut;
    final chunk = rest.substring(0, cut).trim();
    return chunk.isEmpty ? const [] : [chunk];
  }
}
