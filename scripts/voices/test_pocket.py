#!/usr/bin/env python3
"""Prüft ein Pocket-TTS-Paket über die eigene Engine (libagent_engine, ae_tts_*):
spricht einen Satz, misst Zeit bis zum ersten Ton und Echtzeitfaktor und lässt Whisper zurückerkennen.

Aufruf: test_pocket.py <libagent_engine.so> <paketordner> <de|en>
"""
import ctypes as C
import difflib
import re
import sys
import time
import wave

import numpy as np

lib_path, d, lang = sys.argv[1], sys.argv[2], sys.argv[3]
LOAD = int(sys.argv[4]) if len(sys.argv) > 4 else 0  # parallele Rechenlast (simuliert das Sprachmodell)
TEXT = {
    "de": "Guten Tag! Morgen wird es in Wien sonnig, mit bis zu achtzehn Grad. Möchtest du noch etwas wissen?",
    "en": "Good morning! Tomorrow will be sunny in Vienna, with up to eighteen degrees. Anything else?",
}[lang]

lib = C.CDLL(lib_path)
lib.ae_tts_create.restype = C.c_void_p
lib.ae_tts_create.argtypes = [C.c_char_p, C.c_char_p, C.c_char_p, C.c_int32, C.c_int32, C.c_char_p, C.c_int32]
lib.ae_tts_begin.argtypes = [C.c_void_p, C.c_char_p, C.c_float, C.c_int32]
lib.ae_tts_next.argtypes = [C.c_void_p, C.c_int32, C.POINTER(C.POINTER(C.c_float)), C.POINTER(C.c_int32)]
lib.ae_tts_sample_rate.argtypes = [C.c_void_p]
lib.ae_tts_voices.argtypes = [C.c_void_p, C.c_char_p, C.c_int32]
lib.ae_tts_voice.argtypes = [C.c_void_p]
lib.ae_tts_voice.restype = C.c_char_p
lib.ae_tts_last_error.argtypes = [C.c_void_p]
lib.ae_tts_last_error.restype = C.c_char_p

voice = open(f"{d}/voice.txt").read().strip()
err = C.create_string_buffer(512)
t0 = time.time()
t = lib.ae_tts_create(f"{d}/model.gguf".encode(), f"{d}/mmproj.gguf".encode(), voice.encode(), 2, 0, err, 512)
assert t, err.value.decode()
print(f"Geladen in {time.time() - t0:.2f} s, Stimme: {lib.ae_tts_voice(t).decode()}")
buf = C.create_string_buffer(4096)
lib.ae_tts_voices(t, buf, 4096)
print("Eingebaute Stimmen:", buf.value.decode().replace("\n", ", "))
rate = lib.ae_tts_sample_rate(t)

def speak(text):
    t0 = time.time()
    assert lib.ae_tts_begin(t, text.encode(), -1.0, 42) == 0, lib.ae_tts_last_error(t)
    pcm, first = [], None
    p = C.POINTER(C.c_float)()
    n = C.c_int32()
    while True:
        r = lib.ae_tts_next(t, 4, C.byref(p), C.byref(n))
        if r == -2:
            raise SystemExit("Fehler: " + lib.ae_tts_last_error(t).decode())
        if n.value > 0:
            if first is None:
                first = time.time() - t0
            pcm.append(np.ctypeslib.as_array(p, shape=(n.value,)).copy())
        if r == -1:
            break
    return np.concatenate(pcm) if pcm else np.zeros(0, np.float32), first, time.time() - t0

speak("Hallo." if lang == "de" else "Hello.")  # aufwärmen
import multiprocessing as mp
def _burn():
    x = 0
    while True:
        x = (x * 1103515245 + 12345) & 0xFFFFFFFF
burners = [mp.Process(target=_burn, daemon=True) for _ in range(LOAD)]
for b in burners:
    b.start()
for threads in [2]:
    samples, first, dt = speak(TEXT)
    dur = len(samples) / rate
    print(f"Audio: {dur:.1f} s bei {rate} Hz, erzeugt in {dt:.2f} s (Echtzeitfaktor {dt / max(dur, 0.01):.2f}), "
          f"erster Ton nach {first * 1000:.0f} ms (Last: {LOAD} Kerne belegt)")
for b in burners:
    b.terminate()
assert dur > 2, "kein/zu kurzes Audio"
with wave.open("probe.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
    w.writeframes((np.clip(samples, -1, 1) * 32767).astype(np.int16).tobytes())

from faster_whisper import WhisperModel
seg, _ = WhisperModel("small", compute_type="int8").transcribe("probe.wav", language=lang)
heard = " ".join(s.text for s in seg).strip()
norm = lambda s: re.sub(r"[^a-zäöüß ]", "", s.lower().replace("18", "achtzehn" if lang == "de" else "eighteen"))
ratio = difflib.SequenceMatcher(None, norm(TEXT), norm(heard)).ratio()
print("Gesprochen:", TEXT)
print("Erkannt:   ", heard)
print(f"Übereinstimmung: {ratio:.2f}")
assert ratio > 0.75, "Aussprache zu schlecht – Stimme nicht veröffentlichen"
