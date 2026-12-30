// Versuch (nur Mac mit Apple-Chip): Haru-4B plaudert, Belvins Sprachmodell erledigt alles mit Inhalt.
//
//  Mikrofon ─┬→ Haru (hört und spricht gleichzeitig) → Tor → Lautsprecher
//            └→ Spracherkennung → Plauderei? → Tor auf  ·  Frage/Auftrag? → Tor zu, Belvin antwortet, danach neues Haru-Gespräch

import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import 'app_controller.dart';
import 'voice_service.dart';

/// Datei des Modells (Q8: läuft auf Apple-Chips doppelt so schnell wie nötig, kleinere Fassungen verhaspeln sich).
const haruEntry = CatalogEntry(
  id: 'haru-4b',
  kind: ModelKind.llm,
  name: 'Haru-4B',
  description: 'Hört und spricht gleichzeitig',
  url: 'https://huggingface.co/sakasegawa/Haru-4B-GGUF/resolve/main/Haru-4B-Q8_0.gguf',
  fileName: 'Haru-4B-Q8_0.gguf',
  sizeBytes: 6623102720,
  minClass: DeviceClass.l,
  desktopOnly: true,
);

class DuplexVoice {
  DuplexVoice(this.app);
  final AppController app;
  static const _device = MethodChannel('junels/device');

  DuplexTalk? _talk;
  StreamSubscription<DuplexFrame>? _sub;
  StreamSubscription<String>? _endSub;
  final gate = DuplexGate();
  Timer? _unload;
  int _late = 0, _ends = 0;

  /// Läuft das Gespräch gerade mit Haru?
  final active = ValueNotifier<bool>(false);

  /// Warum nicht (Anzeige in den Einstellungen)
  final note = ValueNotifier<String?>(null);

  /// Haru ist gerade zu hören
  DateTime _audibleUntil = DateTime(2000);
  bool get speaking => DateTime.now().isBefore(_audibleUntil);

  /// Was Haru hörbar gesagt hat (für Verlauf und Echo-Erkennung)
  void Function(String text)? onText;
  final _said = <(DateTime, String)>[];
  List<String> recent(Duration d) {
    final since = DateTime.now().subtract(d);
    _said.removeWhere((e) => e.$1.isBefore(since));
    return _said.isEmpty ? const [] : [_said.map((e) => e.$2).join()];
  }

  static bool get possible => forShots || (Platform.isMacOS && Abi.current() == Abi.macosArm64);
  static bool forShots = false;

  static String get _library => '${File(Platform.resolvedExecutable).parent.parent.path}/Frameworks/libbelvinspeech.dylib';

  String get modelPath => '${app.storage.voiceDir.path}/haru/${haruEntry.fileName}';
  bool get installed => possible && File(modelPath).existsSync();

  /// Grund, warum es hier nicht geht – oder null
  String? blocker() {
    if (!possible || !File(_library).existsSync()) return tr('Das geht nur am Mac mit Apple-Chip.');
    final os = RegExp(r'Version (\d+)').firstMatch(Platform.operatingSystemVersion);
    if (os != null && int.parse(os.group(1)!) < 14) return tr('Dafür braucht der Mac macOS 14 oder neuer.');
    if (!installed) return tr('Das Modell Haru-4B ist noch nicht geladen.');
    final free = LlamaEngine.availableMemory();
    if (_talk == null && free > 0 && free < 9 * (1 << 30)) return tr('Zu wenig freier Arbeitsspeicher (gebraucht werden etwa 9 GB).');
    return null;
  }

  /// Beim Start des Gesprächs. Geht etwas schief, läuft das Gespräch wie gewohnt weiter.
  Future<void> start() async {
    _unload?.cancel();
    if (active.value || !app.settings.voiceDuplex) return;
    note.value = blocker();
    if (note.value != null) {
      voiceLog('Haru nicht gestartet: ${note.value}');
      return;
    }
    if (!app.voice.mic.echoCancelling) {
      note.value = tr('Ohne Echo-Unterdrückung würde Haru sich selbst hören – das Gespräch läuft wie gewohnt.');
      voiceLog('Haru nicht gestartet: keine Echo-Unterdrückung');
      return;
    }
    _ends = 0;
    try {
      final sw = Stopwatch()..start();
      _talk ??= await DuplexTalk.load(library: _library, model: modelPath, voiceWav: await _reference());
      _sub ??= _talk!.frames.listen(_onFrame);
      _endSub ??= _talk!.ended.listen((why) {
        voiceLog('Haru beendet: $why');
        if (!active.value) return;
        // Zeit um: neu beginnen. Bricht es immer wieder ab, läuft das Gespräch wie gewohnt weiter
        if (++_ends > 5) {
          note.value = why;
          stop();
        } else {
          unawaited(resume());
        }
      });
      await _open('');
      if (!app.conversation.active) return stop();
      active.value = true;
      voiceLog('Haru hört mit (bereit nach ${sw.elapsedMilliseconds} ms)');
    } catch (e) {
      note.value = '$e';
      voiceLog('Haru nicht verfügbar: $e – Gespräch läuft wie gewohnt');
      await _dispose();
    }
  }

  /// Haru soll klingen wie Belvin: eine Hörprobe aus der eingestellten Stimme, selbst erzeugt.
  Future<String?> _reference() async {
    try {
      final text = isEnglish
          ? 'Good to have you here. I like listening, and I enjoy a calm chat. It is quiet outside, the light is on, and the tea is ready. Tell me, how was your day?'
          : 'Schön, dass du da bist. Ich höre gern zu und plaudere gern in Ruhe. Draußen ist es still, drinnen brennt Licht, und der Tee ist fertig. Erzähl doch mal, wie war dein Tag?';
      for (var i = 0; i < 3; i++) {
        final f = await app.voice.output.render(text); // null, wenn gerade eine Antwort dazwischenkam
        if (f != null) return f;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      return null;
    } catch (e) {
      voiceLog('Hörprobe für Haru nicht erzeugt: $e');
      return null;
    }
  }

  Future<void> _open(String situation) async {
    _late = 0;
    await _talk!.open(DuplexCard.belvin(name: app.settings.agentName, english: isEnglish, situation: situation));
    gate.reopen();
  }

  /// Mikrofon (16 kHz) – Haru hört immer mit
  void hear(Float32List frame) {
    final t = _talk;
    if (!active.value || t == null || !t.isOpen) return;
    t.push(frame);
    // Kommt der Mac nicht nach, wird alles verspätet: dann lieber das gewohnte Gespräch
    if (t.lagMs > 1500 && ++_late > 60) {
      note.value = tr('Der Mac kommt mit Haru gerade nicht nach – das Gespräch läuft wie gewohnt.');
      voiceLog('Haru zu langsam (${t.lagMs} ms Rückstand) – aus');
      stop();
    } else if (t.lagMs < 600) {
      _late = 0;
    }
  }

  void _onFrame(DuplexFrame f) => _play(gate.add(f, DateTime.now()));

  void _play(List<DuplexFrame> frames) {
    for (final f in frames) {
      if (f.text.isNotEmpty) {
        _said.add((DateTime.now(), f.text));
        onText?.call(f.text);
      }
      if (!f.audible) continue; // Stille nicht einreihen – sonst käme alles Folgende verspätet
      final from = speaking ? _audibleUntil : DateTime.now();
      _audibleUntil = from.add(Duration(milliseconds: f.audio.length * 1000 ~/ 24000));
      unawaited(_device.invokeMethod<void>('talkPcm', {'pcm': f.audio}).catchError((Object e) => voiceLog('Haru-Ton: $e')));
    }
  }

  /// Du hast aufgehört zu reden: Haru wartet, bis klar ist, wer antwortet.
  void hold() => active.value ? gate.hold(DateTime.now()) : null;

  /// Plauderei: Haru darf reden.
  void release() => active.value ? _play(gate.release()) : null;

  /// Belvin antwortet selbst.
  void handOver() {
    if (!active.value) return;
    gate.close();
    silence();
    _talk?.close(); // rechnet nicht mit, während das Sprachmodell antwortet
  }

  void silence() {
    _audibleUntil = DateTime(2000);
    unawaited(_device.invokeMethod<void>('talkStop').catchError((_) {}));
  }

  bool _resuming = false;

  /// Nach Belvins Antwort: neues Haru-Gespräch, das weiß, worum es gerade ging.
  Future<void> resume({String asked = '', String answered = ''}) async {
    if (!active.value || _resuming || _talk == null) return;
    _resuming = true;
    String cut(String s, int n) => s.replaceAll(RegExp(r'\s+'), ' ').trim().let((x) => x.length > n ? '${x.substring(0, n)} …' : x);
    try {
      await _open(asked.isEmpty
          ? ''
          : answered.isEmpty
              ? (isEnglish ? 'The other person has just said: “${cut(asked, 200)}”.' : 'Dein Gegenüber sagte gerade: „${cut(asked, 200)}“.')
          : isEnglish
              ? 'You are mid-conversation. The other person asked: “${cut(asked, 160)}”. You have just answered: “${cut(answered, 260)}”. Now you listen.'
              : 'Ihr seid mitten im Gespräch. Dein Gegenüber fragte: „${cut(asked, 160)}“. Du hast gerade geantwortet: „${cut(answered, 260)}“. Jetzt hörst du zu.');
    } catch (e) {
      voiceLog('Haru konnte nicht weitermachen: $e');
      note.value = '$e';
      stop();
    } finally {
      _resuming = false;
    }
  }

  void stop() {
    active.value = false;
    _said.clear();
    silence();
    _talk?.close();
    // 5 Minuten geladen lassen – das nächste Gespräch beginnt dann sofort
    _unload?.cancel();
    if (_talk != null) _unload = Timer(const Duration(minutes: 5), _dispose);
  }

  Future<void> _dispose() async {
    _unload?.cancel();
    active.value = false;
    final t = _talk;
    _talk = null;
    await _sub?.cancel();
    await _endSub?.cancel();
    _sub = null;
    _endSub = null;
    try {
      await t?.dispose();
    } catch (_) {}
  }

  Future<void> dispose() => _dispose();
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
