// Das Standup als Gespräch: Ein Agent nach dem anderen berichtet mit seiner Stimme, du redest dazwischen, entscheidest und
// vergibst Aufträge. Was dabei herauskommt, steht danach im Teambereich.

import 'dart:async';
import 'dart:io' show Directory, Platform;
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';

import '../data/agent_face.dart';
import '../l10n.dart';
import 'agent_teams.dart';
import 'app_controller.dart';
import 'conversation_mode.dart' show ConversationMode;
import 'standup.dart';
import 'voice_flow.dart';
import 'voice_service.dart';

enum TalkPhase {
  /// Das Ziel fehlt noch: Die Leitung fragt danach und liest es zur Bestätigung vor
  goal,
  goalCheck,

  /// Der nächste Bericht entsteht noch
  wait,
  speak,
  listen,

  /// Eine Entscheidung ist offen
  decide,
  think,
  noted,

  /// Die Leitung schließt ab
  close,
  done,
}

class StandupTalk extends ChangeNotifier {
  StandupTalk(this.app, this.team, {this.topic = '', this.run, this.sound = true});
  final AppController app;
  final AgentTeam team;
  final String topic;

  /// Der Lauf, der die Berichte liefert; übergeben = ein fertiges Standup mit Stimme durchgehen
  TeamRun? run;

  /// false = nur die Oberfläche (Tests)
  final bool sound;

  TalkPhase phase = TalkPhase.wait;
  int cur = -1;

  /// Gerade gesprochener Text und wie weit er zu hören war
  String text = '';
  int spoken = 0;

  /// Was du zuletzt gesagt hast und was daraus wurde
  String you = '', note = '', error = '';
  TeamGoal? draft;
  final heard = <int>{};
  int notes = 0;
  bool _ended = false, _closed = false;
  Ear? ear;
  final _started = DateTime.now();

  Standup get standup => run?.standup ?? _none;
  final _none = Standup(voice: true);
  List<TeamSeat> get seats => run?.seats ?? [for (final m in team.members) TeamSeat(m.profileId, '')];
  AgentFace? faceOf(String id) => id == 'lead' ? app.agentFaces[team.leadId] : app.agentFaces[id];
  String nameOf(String id) => faceOf(id)?.name ?? (id == 'lead' ? 'Belvin' : '');
  List<String> get names => [for (final s in seats) nameOf(s.profileId)];

  /// Als Skill der Leitung: kein eigener Kopf, die Leitung trägt vor
  bool asSkill(String id) => team.members.where((m) => m.profileId == id).any(team.usesAsSkill);
  AgentFace? get voiceNow => cur < 0 ? faceOf('lead') : (asSkill(seats[cur].profileId) ? faceOf('lead') : faceOf(seats[cur].profileId));
  String get speaker => cur < 0 ? nameOf('lead') : (asSkill(seats[cur].profileId) ? nameOf('lead') : nameOf(seats[cur].profileId));
  StandupReport? get report => cur < 0 ? null : standup.reports[seats[cur].profileId];
  bool get hears => ear != null;

  // ------------------------------------------------------------------- Eingaben

  final _in = <StandupHeard>[];
  Completer<void>? _wake;

  void _push(StandupHeard h) {
    _in.add(h);
    if (phase == TalkPhase.speak || phase == TalkPhase.close) _cut();
    _poke();
  }

  void _poke() {
    final w = _wake;
    if (w != null && !w.isCompleted) w.complete();
  }

  void _cut() {
    _speech++;
    if (sound) app.voice.output.stop();
  }

  /// „Nächster“ / „Weiter“
  void next() => _push((kind: HeardKind.next, who: cur, text: '', option: -1));
  void finish() {
    _ended = true;
    _push((kind: HeardKind.finish, who: cur, text: '', option: -1));
  }

  /// „Unterbrechen“: sofort still, dann hört der Agent dir zu
  void interrupt() => _push((kind: HeardKind.name, who: cur, text: '', option: -1));
  void pick(int i) => _push((kind: HeardKind.pick, who: cur, text: report!.options[i], option: i));
  void confirmGoal(bool yes) => _push((kind: yes ? HeardKind.yes : HeardKind.no, who: -1, text: '', option: -1));

  /// Gesagt oder getippt. Während jemand spricht, zählt nur, was ihn meint: ein Name, „weiter“ oder „Standup beenden“.
  void say(String said, {bool typed = false}) {
    final t = said.trim();
    if (t.isEmpty || phase == TalkPhase.done) return;
    if (phase == TalkPhase.goal) return _push((kind: HeardKind.order, who: -1, text: t, option: -1));
    StandupHeard hear(bool deciding) => standupHeard(t, names, options: deciding ? report?.options ?? const [] : const [], deciding: deciding, strip: ConversationMode.stripWakeName);
    var h = hear(phase == TalkPhase.decide);
    // Mitten in der Entscheidung jemand anderen angesprochen: das ist ein Auftrag, keine Wahl
    if (phase == TalkPhase.decide && h.who >= 0 && h.who != cur) h = hear(false);
    if (h.kind == HeardKind.none) return;
    final talking = phase == TalkPhase.speak || phase == TalkPhase.close;
    if (!typed && talking && h.who < 0 && h.kind != HeardKind.next && h.kind != HeardKind.finish) return;
    if (h.kind == HeardKind.finish) _ended = true;
    you = t;
    _push((kind: h.kind, who: h.who < 0 ? cur : h.who, text: h.text, option: h.option));
  }

  /// Nächste Eingabe; null = in dieser Zeit kam nichts (wer gerade spricht, wird zu Ende gehört).
  Future<StandupHeard?> _next([Duration? wait]) async {
    final until = wait == null ? null : DateTime.now().add(wait);
    while (_in.isEmpty) {
      if (_closed) return (kind: HeardKind.finish, who: -1, text: '', option: -1);
      if (until != null && DateTime.now().isAfter(until) && !(ear?.busy ?? false)) return null;
      _wake = Completer<void>();
      await Future.any([_wake!.future, Future<void>.delayed(Duration(milliseconds: until == null ? 1000 : 120))]);
    }
    return _in.removeAt(0);
  }

  // ------------------------------------------------------------------- Sprechen

  int _speech = 0;

  /// Liefert true, wenn zu Ende gesprochen wurde.
  Future<bool> _say(AgentFace? f, String s) async {
    text = s;
    spoken = 0;
    final me = ++_speech;
    notifyListeners();
    if (!sound) return true;
    final total = splitForSpeech(cleanForSpeech(s)).fold<int>(0, (n, x) => n + x.length);
    var at = 0;
    try {
      await app.sayAs(f, s, onSentence: (x) {
        if (me != _speech) return;
        at += x.length;
        final p = total == 0 ? s.length : (s.length * at / total).round().clamp(0, s.length);
        final space = p >= s.length ? s.length : s.indexOf(' ', p);
        spoken = space < 0 ? s.length : space;
        notifyListeners();
      });
    } catch (e) {
      error = '$e';
    }
    final whole = me == _speech;
    if (whole) spoken = s.length;
    if (!_closed) notifyListeners();
    return whole;
  }

  void _to(TalkPhase p) {
    phase = p;
    if (!_closed) notifyListeners();
  }

  // ------------------------------------------------------------------- Ablauf

  Future<void> start() async {
    if (sound) {
      final e = Ear(app, onText: say, onLevel: () {});
      if (await e.start()) {
        ear = e;
      } else {
        error = e.problem;
      }
    }
    if (_closed) return ear?.stop();
    app.teamBoard.addListener(_board);
    try {
      if (run == null && !team.goal.isSet && hears) await _askGoal();
      if (_ended) return await _leave();
      if (run == null) {
        unawaited(app.runStandup(team, topic: topic, voice: true, onRun: (r) {
          run = r;
          if (!_closed) notifyListeners();
        }).catchError((Object e) {
          error = '$e';
          _poke();
        }));
      } else {
        run!.standup!.voice = true;
      }
      while (!_ended && !_closed) {
        final i = _ready();
        if (i >= 0) {
          heard.add(i);
          cur = i;
          await _member(i);
          continue;
        }
        if (run != null && _settled) break;
        if (error.isNotEmpty && run == null) break;
        cur = -1;
        _to(TalkPhase.wait);
        final h = await _next(const Duration(milliseconds: 700));
        if (h?.kind == HeardKind.finish) break;
      }
      if (!_ended && !_closed) await _close();
    } finally {
      if (phase != TalkPhase.done) await _leave();
    }
  }

  void _board() {
    _poke();
    if (!_closed) notifyListeners();
  }

  bool get _settled => run!.phase == TeamPhase.done || run!.phase == TeamPhase.merge || seats.every((s) => const {'fertig', 'fehler', 'frei'}.contains(s.state));

  /// Wer als Nächstes dran ist: der erste mit fertigem Bericht, der noch nicht gesprochen hat (Reihenfolge im Team)
  int _ready() {
    for (var i = 0; i < seats.length; i++) {
      if (!heard.contains(i) && standup.reports.containsKey(seats[i].profileId) && seats[i].state != 'arbeitet') return i;
    }
    return -1;
  }

  Future<void> _askGoal() async {
    cur = -1;
    for (var n = 0; n < 3 && !_ended && !_closed; n++) {
      _to(TalkPhase.goal);
      await _say(faceOf('lead'), n == 0
          ? (isEnglish ? 'Before we start: what should the team achieve?' : 'Bevor wir anfangen: Was soll das Team erreichen?')
          : (isEnglish ? 'Tell me again: what is the goal?' : 'Sag es mir noch einmal: Was ist das Ziel?'));
      final h = await _next(const Duration(seconds: 30));
      if (h == null || h.kind == HeardKind.finish || h.kind == HeardKind.next) return;
      draft = TeamGoal(what: h.text);
      _to(TalkPhase.goalCheck);
      await _say(faceOf('lead'), isEnglish ? 'I understood: ${h.text}. Should I save that as the goal?' : 'Ich habe verstanden: ${h.text}. Soll ich das als Ziel speichern?');
      final yes = await _next(const Duration(seconds: 30));
      if (yes == null || yes.kind == HeardKind.finish) return;
      if (yes.kind == HeardKind.yes || yes.kind == HeardKind.next) {
        team.goal.what = draft!.what;
        app.saveTeam(team);
        return;
      }
    }
  }

  void _line(String who, String s, {String mark = ''}) => standup.talk.add(StandupLine(who, s, mark: mark));

  void _mark(String s) {
    notes++;
    note = s;
    if (standup.talk.isNotEmpty) standup.talk.last.mark = s;
  }

  Future<void> _member(int i) async {
    final id = seats[i].profileId;
    final rep = standup.reports[id]!;
    you = note = '';
    final said = [rep.say, if (rep.question.isNotEmpty && !rep.say.contains(rep.question)) rep.question, if (rep.need.isNotEmpty && !rep.say.contains(rep.need)) '${isEnglish ? 'I need from you' : 'Von dir brauche ich'}: ${rep.need}.'].join(' ');
    _line(asSkill(id) ? 'lead' : id, said);
    _to(TalkPhase.speak);
    final whole = await _say(voiceNow, said);
    var deciding = rep.question.isNotEmpty && !standup.decided.any((d) => d.$1 == rep.question);
    var wait = Duration(milliseconds: whole ? 1500 : 12000);
    while (!_ended && !_closed) {
      if (_in.isEmpty && deciding && phase != TalkPhase.listen) cur = i;
      if (_in.isEmpty) _to(deciding ? TalkPhase.decide : (note.isNotEmpty ? TalkPhase.noted : TalkPhase.listen));
      final h = await _next(deciding ? null : wait);
      if (h == null || h.kind == HeardKind.next || h.kind == HeardKind.finish) return;
      note = '';
      // Wer angesprochen ist, hört zu und antwortet
      if (h.who >= 0 && h.who < seats.length) cur = h.who;
      final who = seats[cur].profileId;
      switch (h.kind) {
        case HeardKind.name:
          text = '';
          wait = const Duration(seconds: 12);
          _to(TalkPhase.listen);
          continue;
        case HeardKind.yes when !deciding:
          return;
        case HeardKind.no when !deciding:
          continue;
        case HeardKind.pick || HeardKind.yes || HeardKind.no when deciding:
          final a = h.kind == HeardKind.yes ? tr('Ja') : h.kind == HeardKind.no ? tr('Nein') : h.text;
          standup.decided.add((rep.question, a, id));
          _line('du', you.isEmpty ? a : you);
          _mark('${tr('Entschieden')}: $a');
          deciding = false;
          cur = i;
          await _reply(isEnglish ? 'Good, then I know what to do.' : 'Gut, damit kann ich weitermachen.');
        case HeardKind.question:
          _line('du', h.text);
          await _answer(who, h.text);
        default:
          _line('du', you.isEmpty ? h.text : you);
          standup.orders.add(StandupItem(_upper(h.text), who: who));
          _mark('${tr('Auftrag für')} ${nameOf(who).isEmpty ? seats[cur].name : nameOf(who)} ${tr('notiert')}');
          await _reply(isEnglish ? 'I will do that. Noted.' : 'Mach ich. Ist notiert.');
      }
      you = '';
      wait = const Duration(seconds: 3);
    }
  }

  static String _upper(String s) {
    final t = s.replaceFirst(RegExp(r'^(und|aber|also|bitte|dann|and|please)\s+', caseSensitive: false), '').trim();
    return t.isEmpty ? s : '${t[0].toUpperCase()}${t.substring(1)}';
  }

  Future<void> _reply(String s) async {
    _line(asSkill(seats[cur].profileId) ? 'lead' : seats[cur].profileId, s);
    _to(TalkPhase.speak);
    await _say(voiceNow, s);
  }

  Future<void> _answer(String id, String q) async {
    _to(TalkPhase.think);
    String? out;
    var failed = false;
    unawaited(app.askStandup(team, run!, id, q).then<void>((a) => out = a, onError: (Object e) {
      failed = true;
      appLog('Standup', 'Zwischenfrage: $e', error: true);
    }).whenComplete(_poke));
    while (out == null && !failed && !_closed) {
      final h = await _next(const Duration(milliseconds: 300));
      if (h?.kind == HeardKind.next || h?.kind == HeardKind.finish) return;
    }
    if (_closed) return;
    if ((out ?? '').trim().isEmpty) {
      // Lieber mitnehmen als raten
      standup.orders.add(StandupItem(_upper(q), who: id));
      await _reply(isEnglish ? 'I cannot answer that right now. I will look into it.' : 'Das kann ich dir gerade nicht sagen. Ich nehme es mit.');
      _mark('${tr('Auftrag für')} ${nameOf(id)} ${tr('notiert')}');
      return;
    }
    await _reply(out!);
  }

  Future<void> _close() async {
    cur = -1;
    you = note = '';
    _to(TalkPhase.wait);
    while (run != null && run!.phase != TeamPhase.done && !_ended && !_closed) {
      final h = await _next(const Duration(milliseconds: 500));
      if (h?.kind == HeardKind.finish) return;
    }
    if (_ended || _closed || standup.stand.isEmpty) return;
    _line('lead', standup.stand);
    _to(TalkPhase.close);
    await _say(faceOf('lead'), standup.stand);
  }

  Future<void> _leave() async {
    app.teamBoard.removeListener(_board);
    final e = ear;
    ear = null;
    await e?.stop();
    if (sound) app.voice.output.stop();
    standup
      ..ms = DateTime.now().difference(_started).inMilliseconds
      ..voice = true
      ..seen = true;
    if (run != null) app.keepStandup(team, run!);
    _to(TalkPhase.done);
  }

  /// Seite verlassen: still sein, nicht mehr zuhören, das Besprochene behalten.
  void close() {
    if (_closed) return;
    _closed = true;
    _ended = true;
    _cut();
    _poke();
    if (phase != TalkPhase.done) unawaited(_leave());
  }
}

/// Zuhören während des Standups: erkennt ganze Sätze und lässt Belvins eigene Stimme weg.
class Ear {
  Ear(this.app, {required this.onText, required this.onLevel});
  final AppController app;
  final void Function(String text) onText;
  final VoidCallback onLevel;

  final _vad = VoiceActivityDetector(endSilenceMs: 1000, maxUtteranceMs: 20000, preRollMs: 700);
  bool _on = false, _restarting = false;
  int _reading = 0;
  Timer? _watch;
  String problem = '';
  DateTime _spokeUntil = DateTime(2000);

  /// Du sprichst gerade, oder dein Satz wird noch erkannt
  bool get busy => _on && (_vad.inSpeech || _reading > 0);

  String get _lang => app.settings.sttLanguage == 'auto' ? appLang : app.settings.sttLanguage;

  Future<bool> start() async {
    final path = app.sttModelPath;
    if (path == null) {
      problem = tr('Zum Mitreden mit Stimme fehlt die Spracherkennung (Einstellungen, Voice). Bis dahin kannst du tippen.');
      return false;
    }
    try {
      await app.voice.stt(path);
      final s = await app.voice.speechClassifier(Directory('${app.storage.root.path}/vad'));
      _vad
        ..endSilenceMs = app.settings.voicePauseMs.clamp(700, 1600)
        ..classifier = app.settings.voiceSmartVad ? s?.call : null
        ..reset();
      await app.voice.mic.start(_frame, echoCancel: true);
      _on = true;
      _watch = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_check()));
      return true;
    } catch (e) {
      problem = '${tr('Mikrofon')}: $e';
      voiceLog('Standup hört nicht zu: $e');
      return false;
    }
  }

  /// Manche Android-Geräte beenden die Aufnahme, wenn die Sprachausgabe läuft
  Future<void> _check() async {
    if (!_on || _restarting || app.voice.output.speaking.value) return;
    if (DateTime.now().difference(app.voice.mic.lastFrameAt).inMilliseconds < 2000) return;
    _restarting = true;
    try {
      await app.voice.mic.start(_frame, echoCancel: true);
    } catch (e) {
      voiceLog('Mikrofon im Standup: $e');
    } finally {
      _restarting = false;
    }
  }

  void _frame(Float32List frame) {
    if (!_on) return;
    final talking = app.voice.output.speaking.value;
    if (talking) _spokeUntil = DateTime.now();
    final aec = app.voice.mic.echoCancelling;
    _vad.extraMarginDb = talking ? (aec ? 8 : (Platform.isMacOS ? 18 : 12)) : 0;
    final ev = _vad.add(frame);
    // leiser, sobald du wirklich sprichst – ob du jemanden meinst, zeigt erst der ganze Satz
    if (talking && _vad.inSpeech && _vad.voicedMs >= bargeVoicedMs(app.settings.voiceBargeLevel, echoCancelling: aec)) app.voice.output.duck(true);
    if (ev == VadEvent.speechEnd) unawaited(_read(_vad.takeUtterance()));
  }

  Future<void> _read(Float32List pcm) async {
    _reading++;
    try {
      final started = DateTime.now().subtract(Duration(milliseconds: pcm.length ~/ 16 + 300));
      final stt = await app.voice.stt(app.sttModelPath!);
      final padded = Float32List(pcm.length + 7200)..setRange(4000, 4000 + pcm.length, pcm);
      final t = (await stt.transcribe(padded, language: _lang, threads: app.device.threads)).text.trim();
      if (!_on || t.isEmpty || RegExp(r'^[\[(].*[\])]$').hasMatch(t)) return;
      // Den Lautsprecher hört das Mikrofon mit: nur was nicht gerade gesprochen wurde, kommt von dir
      final own = _spokeUntil.isAfter(started.subtract(const Duration(milliseconds: 1200))) ? withoutEcho(t, app.voice.output.recentSpoken(const Duration(seconds: 15))) : t;
      voiceLog('Standup gehört: „$t“${own == null ? ' (eigene Stimme)' : ''}');
      if (own == null || isBackchannel(own) && app.voice.output.speaking.value) return;
      onText(own);
    } catch (e) {
      voiceLog('Spracherkennung im Standup: $e');
    } finally {
      _reading--;
      app.voice.output.duck(false);
    }
  }

  Future<void> stop() async {
    _on = false;
    _watch?.cancel();
    await app.voice.mic.stop();
    unawaited(app.voice.releaseStt());
  }
}
