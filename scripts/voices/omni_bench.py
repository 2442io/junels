#!/usr/bin/env python3
"""Hört Qwen3-Omni deutsche Sprache so gut wie Parakeet?
Echte Sprachaufnahmen (FLEURS de_de) + gesprochene Junels-Fragen (Kokoro).
1) Wörtliche Abschrift: Wortfehlerrate (WER) Parakeet vs. Qwen3-Omni
2) Direkt hören: Qwen3-Omni beantwortet gesprochene Fragen (zum Ansehen)"""
import csv, io, os, re, subprocess, sys, tarfile, time, urllib.request, wave
import numpy as np
import sherpa_onnx

N = int(os.environ.get("N", "20"))
BIN = sys.argv[1]  # Ordner mit llama-mtmd-cli
MODEL, MMPROJ = sys.argv[2], sys.argv[3]
os.makedirs("clips", exist_ok=True)

def dl(url, name):
    if not os.path.exists(name):
        print("Lade", url, flush=True)
        urllib.request.urlretrieve(url, name)
    return name

def save_wav(path, x, sr=16000):
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())

def load_wav(path):
    with wave.open(path) as w:
        sr = w.getframerate(); n = w.getnframes(); ch = w.getnchannels()
        x = np.frombuffer(w.readframes(n), dtype=np.int16).astype(np.float32) / 32768
        if ch > 1: x = x.reshape(-1, ch).mean(1)
    if sr != 16000:
        m = int(len(x) * 16000 / sr)
        x = np.interp(np.linspace(0, len(x) - 1, m), np.arange(len(x)), x).astype(np.float32)
    return x

# ---- echte Sprache: FLEURS Deutsch (Testteil)
base = "https://huggingface.co/datasets/google/fleurs/resolve/main/data/de_de/"
tsv = dl(base + "test.tsv", "fleurs_de_test.tsv")
rows = list(csv.reader(open(tsv, encoding="utf-8"), delimiter="\t"))
want = {r[1]: r[2] for r in rows[:N * 3]}  # Dateiname -> Rohtext
tar = dl(base + "audio/test.tar.gz", "fleurs_de_test.tar.gz")
items = []
with tarfile.open(tar) as t:
    for m in t:
        name = os.path.basename(m.name)
        if name in want and len(items) < N:
            data = t.extractfile(m).read()
            p = f"clips/{name}"
            open(p + ".orig", "wb").write(data)
            x = load_wav(p + ".orig")
            save_wav(p, x)
            items.append((p, want[name]))
print(f"{len(items)} echte Aufnahmen", flush=True)

# ---- Parakeet (wie in Junels)
pk = "sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8"
if not os.path.isdir(pk):
    dl("https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/" + pk + ".tar.bz2", pk + ".tar.bz2")
    with tarfile.open(pk + ".tar.bz2") as t: t.extractall(".")
rec = sherpa_onnx.OfflineRecognizer.from_transducer(encoder=f"{pk}/encoder.int8.onnx", decoder=f"{pk}/decoder.int8.onnx",
    joiner=f"{pk}/joiner.int8.onnx", tokens=f"{pk}/tokens.txt", model_type="nemo_transducer", num_threads=4)

norm = lambda s: re.sub(r"[^a-zäöüß0-9 ]", " ", s.lower().replace("ß", "ss")).split()
def wer(ref, hyp):
    r, h = norm(ref), norm(hyp)
    d = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        prev, d[0] = d[0], i
        for j in range(1, len(h) + 1):
            cur = min(d[j] + 1, d[j - 1] + 1, prev + (r[i - 1] != h[j - 1]))
            prev, d[j] = d[j], cur
    return d[len(h)] / max(1, len(r))

def omni(wav, prompt, n=160):
    t0 = time.time()
    p = subprocess.run([f"{BIN}/llama-mtmd-cli", "-m", MODEL, "--mmproj", MMPROJ, "--audio", wav, "-p", prompt,
                        "-n", str(n), "--temp", "0", "-c", "4096", "-t", "4", "--no-warmup"],
                       capture_output=True, text=True, timeout=900)
    out = p.stdout.strip()
    if p.returncode != 0 and not out:
        out = "FEHLER: " + p.stderr[-400:]
    return out, time.time() - t0

res = {"parakeet": [], "omni": []}
tt = {"parakeet": 0.0, "omni": 0.0}
audio_s = 0.0
for i, (p, ref) in enumerate(items):
    x = load_wav(p); audio_s += len(x) / 16000
    st = rec.create_stream(); st.accept_waveform(16000, x)
    t0 = time.time(); rec.decode_stream(st); tt["parakeet"] += time.time() - t0
    hp = st.result.text
    ho, dt = omni(p, "Transkribiere diese deutsche Sprachaufnahme wörtlich. Gib nur den gesprochenen Text aus, ohne Kommentar.")
    tt["omni"] += dt
    res["parakeet"].append(wer(ref, hp)); res["omni"].append(wer(ref, ho))
    print(f"\n[{i+1}] Soll:     {ref}\n    Parakeet: {hp}   (WER {res['parakeet'][-1]:.2f})\n    Omni:     {ho}   (WER {res['omni'][-1]:.2f}, {dt:.0f} s)", flush=True)

print("\n=== Ergebnis Abschrift (echte Aufnahmen, %d Stück, %.0f s Audio)" % (len(items), audio_s))
for k in res:
    print(f"  {k:9}: mittlere WER {np.mean(res[k]):.3f}  ·  Zeit gesamt {tt[k]:.0f} s")

# ---- Direkt hören: gesprochene Fragen beantworten
kd = "kokoro-de-martin"
dl("https://github.com/2442io/junels/releases/download/stimmen/kokoro-de-martin.tar.bz2", kd + ".tar.bz2")
if not os.path.isdir(kd):
    with tarfile.open(kd + ".tar.bz2") as t: t.extractall(".")
tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
    kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(model=f"{kd}/model.onnx", voices=f"{kd}/voices.bin",
        tokens=f"{kd}/tokens.txt", data_dir=f"{kd}/espeak-ng-data", lang="de"), num_threads=4)))
QUESTIONS = [
    "Ich hab morgen um halb neun einen Zahnarzttermin, erinner mich bitte eine Stunde vorher.",
    "Wie viel sind siebzehn Prozent von zweitausenddreihundertvierzig Euro?",
    "Äh, wie hieß nochmal die Hauptstadt von Australien? Ich glaub Sydney, oder?",
    "Schreib meiner Schwester, dass ich heute später komme, so gegen sieben.",
    "Was ist der Unterschied zwischen einem Virus und einem Bakterium? Kurz bitte.",
]
print("\n=== Direkt hören: gesprochene Fragen")
for q in QUESTIONS:
    a = tts.generate(q, sid=0, speed=1.0)
    x = np.array(a.samples, dtype=np.float32)
    m = int(len(x) * 16000 / a.sample_rate)
    x16 = np.interp(np.linspace(0, len(x) - 1, m), np.arange(len(x)), x).astype(np.float32)
    p = f"clips/q{QUESTIONS.index(q)}.wav"; save_wav(p, x16)
    ans, dt = omni(p, "Du bist Junels, ein hilfreicher Sprachassistent. Antworte kurz auf Deutsch auf das, was der Nutzer gesagt hat. "
                      "Wenn er etwas tun lassen will (Erinnerung, Nachricht), sag in einem Satz, was du tun würdest.", n=120)
    print(f"\n  Gesagt:  {q}\n  Antwort: {ans}  ({dt:.0f} s)", flush=True)
