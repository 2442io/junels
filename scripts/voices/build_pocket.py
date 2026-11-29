#!/usr/bin/env python3
"""Baut ein Pocket-TTS-Stimmenpaket (Kyutai, CC-BY-4.0) für Junels.

Lädt die Gewichte ohne Stimmenklonen (mit eingebauten Stimmen) von Hugging Face,
wandelt sie mit dem Konverter aus llama.cpp in model.gguf + mmproj.gguf um und legt
eine Lizenz-/Herkunftsdatei dazu.

Aufruf: build_pocket.py <ausgabeordner> <sprache, z. B. german> <stimme, z. B. juergen>
"""
import json
import os
import subprocess
import sys
from pathlib import Path

from huggingface_hub import list_repo_files, snapshot_download

out, lang, voice = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
outtype = sys.argv[4] if len(sys.argv) > 4 else "f16"
repo = "kyutai/pocket-tts-without-voice-cloning"
llama = Path(os.environ.get("LLAMA_DIR", "third_party/llama.cpp"))

files = list_repo_files(repo)
print("Dateien im Repo:")
for f in files:
    print("  ", f)
langs = sorted({f.split("/")[1] for f in files if f.startswith("languages/") and f.count("/") >= 2})
print("Sprachen:", langs)
if lang not in langs:
    sys.exit(f"Sprache {lang} fehlt im Repo")

src = Path(snapshot_download(repo, allow_patterns=[f"languages/{lang}/*", f"languages/{lang}/**", "*.json", "*.model", "*.md"]))
d = src / "languages" / lang
print("Quelle:", d, sorted(p.name for p in d.rglob("*"))[:60])

out.mkdir(parents=True, exist_ok=True)
conv = llama / "convert_hf_to_gguf.py"
subprocess.check_call([sys.executable, str(conv), str(d), "--outtype", outtype, "--outfile", str(out / "model.gguf")])
subprocess.check_call([sys.executable, str(conv), str(d), "--mmproj", "--outtype", outtype, "--outfile", str(out / "mmproj.gguf")])

(out / "voice.txt").write_text(voice + "\n")
(out / "LICENSE.txt").write_text(
    "Pocket TTS – Kyutai (https://kyutai.org/pocket-tts)\n"
    f"Gewichte: https://huggingface.co/{repo} ({lang})\n"
    "Lizenz: Creative Commons Attribution 4.0 (CC-BY-4.0)\n"
    "Umgewandelt in GGUF mit llama.cpp (MIT). Nicht verändert außer dem Format.\n"
    "Nutzungsregeln von Kyutai gelten weiter: keine Nachahmung realer Personen ohne Zustimmung.\n")
print(json.dumps({p.name: p.stat().st_size // (1 << 20) for p in out.iterdir()}, indent=1))
