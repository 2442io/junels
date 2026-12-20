// Pocket TTS (Kyutai, ~100 M Parameter) über die eigene Engine (ae_tts_*).
// Synchron – gedacht für ein eigenes Isolate (der Sprach-Prozess der App).

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'bindings.dart';

class PocketTts {
  PocketTts._(this._ptr, this.sampleRate, this.voice, this.dir);

  final Pointer<Void> _ptr;
  final int sampleRate;
  final String voice;
  final String dir;
  bool _disposed = false;

  /// Ein Ordner ist ein Pocket-Paket, wenn er model.gguf und mmproj.gguf enthält
  /// (auch eine Ebene tiefer, wie nach dem Entpacken).
  static (String, String, String?)? filesIn(String dir) {
    final d = Directory(dir);
    if (!d.existsSync()) return null;
    for (final sub in [d, ...d.listSync().whereType<Directory>()]) {
      final m = File('${sub.path}/model.gguf');
      final p = File('${sub.path}/mmproj.gguf');
      if (m.existsSync() && p.existsSync()) {
        final v = File('${sub.path}/voice.txt');
        return (m.path, p.path, v.existsSync() ? v.readAsStringSync().trim() : null);
      }
    }
    return null;
  }

  static bool isPocketDir(String dir) => filesIn(dir) != null;

  /// Lädt das Paket. [voice]: eingebaute Stimme (Vorgabe aus voice.txt) oder Pfad einer Sprachprobe.
  static PocketTts load(String dir, {String? voice, int threads = 0, bool useGpu = false}) {
    final files = filesIn(dir);
    if (files == null) throw StateError('Pocket-TTS-Paket unvollständig: $dir');
    final n = NativeEngine.instance;
    if (!n.hasTts) throw StateError('Diese App-Version enthält Pocket TTS noch nicht');
    final m = toNativeUtf8(files.$1);
    final p = toNativeUtf8(files.$2);
    final v = toNativeUtf8(voice ?? files.$3 ?? '');
    final err = nativeAlloc<Uint8>(512);
    try {
      final ptr = n.ttsCreate(m, p, v, threads, useGpu ? 1 : 0, err, 512);
      if (ptr.address == 0) throw StateError(fromNativeUtf8(err));
      return PocketTts._(ptr, n.ttsSampleRate(ptr), fromNativeUtf8(n.ttsVoice(ptr)), dir);
    } finally {
      nativeFree(m);
      nativeFree(p);
      nativeFree(v);
      nativeFree(err);
    }
  }

  /// Eingebaute Stimmen des Pakets.
  List<String> get voices {
    final buf = nativeAlloc<Uint8>(8192);
    try {
      final len = NativeEngine.instance.ttsVoices(_ptr, buf, 8192);
      return fromNativeUtf8(buf, len.clamp(0, 8191)).split('\n').where((s) => s.isNotEmpty).toList();
    } finally {
      nativeFree(buf);
    }
  }

  /// Spricht [text] und gibt den ganzen Ton zurück (mono, [sampleRate]).
  /// [onChunk] bekommt die Teilstücke, sobald sie entstehen (für sofortiges Abspielen).
  Float32List synth(String text, {double temperature = -1, int seed = -1, void Function(Float32List chunk)? onChunk}) {
    if (_disposed) throw StateError('Pocket TTS wurde freigegeben');
    final n = NativeEngine.instance;
    final t = toNativeUtf8(text);
    try {
      if (n.ttsBegin(_ptr, t, temperature, seed) != 0) {
        throw StateError(fromNativeUtf8(n.ttsLastError(_ptr)));
      }
    } finally {
      nativeFree(t);
    }
    final parts = <Float32List>[];
    final pp = nativeAlloc<Pointer<Float>>(sizeOf<Pointer<Float>>());
    final pn = nativeAlloc<Int32>(4);
    try {
      while (true) {
        final r = n.ttsNext(_ptr, 4, pp, pn);
        if (r == aeError) throw StateError(fromNativeUtf8(n.ttsLastError(_ptr)));
        final count = pn.value;
        if (count > 0) {
          final chunk = Float32List.fromList(pp.value.asTypedList(count));
          onChunk?.call(chunk);
          parts.add(chunk);
        }
        if (r == aeDone) break;
      }
    } finally {
      nativeFree(pp);
      nativeFree(pn);
    }
    final all = Float32List(parts.fold<int>(0, (a, b) => a + b.length));
    var at = 0;
    for (final c in parts) {
      all.setAll(at, c);
      at += c.length;
    }
    return all;
  }

  void stop() {
    if (!_disposed) NativeEngine.instance.ttsStop(_ptr);
  }

  /// Adresse der nativen Stimme – damit ein anderes Isolate (die Oberfläche) per [stopAt] sofort abbrechen kann,
  /// während dieses Isolate im Rechnen blockiert ist.
  int get address => _ptr.address;

  /// Bricht die laufende Erzeugung der Stimme an [address] ab (thread-sicher, direkter FFI-Aufruf).
  static void stopAt(int address) {
    if (address == 0) return;
    try {
      NativeEngine.instance.ttsStop(Pointer<Void>.fromAddress(address));
    } catch (_) {}
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    NativeEngine.instance.ttsDestroy(_ptr);
  }
}
