#!/usr/bin/env python3
"""Vergleicht freie TTS-Kandidaten auf Deutsch über CrispASR (eine C++-Binary, GGUF):
Tempo (Echtzeitfaktor ohne Ladezeit) mit 4 und 2 Threads, Größe und Verständlichkeit
(Rückerkennung mit Whisper small)."""
import difflib, glob, json, os, re, subprocess, sys, time
import soundfile as sf

BIN = sys.argv[1]
SHORT = "Hallo."
LONG = ("Morgen wird es in Wien bewölkt, mit Höchstwerten um sieben Grad. "
        "Am Nachmittag kann es leicht regnen, also nimm besser einen Schirm mit. "
        "Die Anthropic-Aktie steht übrigens bei einhundertzwölf Euro.")
# name: (Argumente, Lizenz)
CANDS = {
    "qwen3-tts-0.6b": (["--backend", "qwen3-tts", "-m", "auto", "-l", "de"], "Apache-2.0"),
    "kartoffelbox-turbo": (["--backend", "kartoffelbox-turbo", "-m", "auto", "-l", "de"], "MIT"),
    "supertonic-3": (["--backend", "supertonic", "-m", "auto", "-l", "de", "--voice", "M1"], "OpenRAIL-M"),
    "cosyvoice3-0.5b": (["--backend", "cosyvoice3-tts", "-m", "auto", "-tl", "de", "--voice", "zero_shot"], "Apache-2.0"),
    "pocket-tts (heute)": (["--backend", "pocket-tts", "-m", "auto", "-l", "de"], "CC-BY-4.0"),
}
only = sys.argv[2:]
os.makedirs("tts-out", exist_ok=True)

def run(args, text, out, threads):
    cmd = [BIN, *args, "-t", str(threads), "--no-gpu", "--tts", text, "--tts-output", out]
    t0 = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=1800)
    dt = time.time() - t0
    if p.returncode != 0 or not os.path.exists(out):
        raise RuntimeError(f"rc={p.returncode}\n{(p.stderr or p.stdout)[-1500:]}")
    d = sf.info(out).duration
    return dt, d

def cache_mb():
    tot = 0
    for root in [os.path.expanduser("~/.cache"), "models"]:
        for f in glob.glob(f"{root}/**/*.gguf", recursive=True):
            tot += os.path.getsize(f)
    return tot / 1048576

from faster_whisper import WhisperModel
asr = WhisperModel("small", device="cpu", compute_type="int8")
norm = lambda s: re.sub(r"[^a-zäöüß ]", "", s.lower().replace("-", " ")).split()

rows = []
for name, (args, lic) in CANDS.items():
    if only and not any(o in name for o in only):
        continue
    print(f"\n=== {name}", flush=True)
    before = cache_mb()
    r = {"name": name, "license": lic}
    try:
        slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
        run(args, SHORT, f"tts-out/{slug}-warm.wav", 4)  # Download + Aufwärmen
        r["size_mb"] = round(cache_mb() - before)
        for th in (4, 2):
            ts, _ = run(args, SHORT, f"tts-out/{slug}-short.wav", th)
            tl, dl = run(args, LONG, f"tts-out/{slug}-t{th}.wav", th)
            r[f"rtf{th}"] = round(max(tl - ts, 0.01) / dl, 2)
            r[f"load{th}"] = round(ts, 1)
            r["dur"] = round(dl, 1)
        segs, _ = asr.transcribe(f"tts-out/{slug}-t4.wav", language="de", beam_size=1)
        hyp = " ".join(s.text for s in segs)
        r["asr"] = round(difflib.SequenceMatcher(None, norm(LONG), norm(hyp)).ratio(), 2)
        r["hyp"] = hyp.strip()
    except Exception as e:
        r["error"] = str(e)[-600:]
    print(json.dumps(r, ensure_ascii=False, indent=1), flush=True)
    rows.append(r)

lines = ["| Modell | Lizenz | Größe MB | RTF 4 Threads | RTF 2 Threads | Laden s | Verständlich |", "|---|---|---|---|---|---|---|"]
for r in rows:
    if "error" in r:
        lines.append(f"| {r['name']} | {r['license']} | – | Fehler | | | |")
    else:
        lines.append(f"| {r['name']} | {r['license']} | {r.get('size_mb')} | {r['rtf4']} | {r['rtf2']} | {r['load4']} | {r['asr']} |")
txt = "\n".join(lines)
print("\n" + txt)
with open(os.environ.get("GITHUB_STEP_SUMMARY", "summary.md"), "a") as f:
    f.write("## TTS-Vergleich Deutsch (CPU, RTF < 1 = schneller als Echtzeit)\n\n" + txt + "\n\n")
    for r in rows:
        f.write(f"- **{r['name']}**: {r.get('hyp') or r.get('error', '')[:300]}\n")
json.dump(rows, open("tts-out/results.json", "w"), ensure_ascii=False, indent=1)
