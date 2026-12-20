#!/usr/bin/env bash
# Voxtral-Messung am eigenen Mac (Karte K-1Z751): baut audio.cpp mit Metal, lädt Voxtral Mini 4B Realtime (Q4_K, ~2,9 GB)
# und Whisper large-v3-turbo (q5, ~0,5 GB), spricht drei deutsche Sätze mit der macOS-Stimme ein (oder nimmt eigene
# WAV-Dateien aus ./eigene) und vergleicht Zeit, Speicher und Wortfehler. Auf den Mac-Runnern von GitHub stürzt Metal
# bei Voxtral ab (virtuelle GPU) – darum muss die echte Messung auf deinem Mac laufen.
#
#   bash scripts/voxtral_bench.sh            # alles in ~/voxtral-bench
#   WORK=/pfad bash scripts/voxtral_bench.sh
#
# Braucht: Xcode-Kommandozeilenwerkzeuge, Homebrew (für cmake, ninja, whisper-cpp). Nichts wird an Junels geändert.

set -euo pipefail
WORK="${WORK:-$HOME/voxtral-bench}"
mkdir -p "$WORK"/{models,samples}
cd "$WORK"

brew list cmake >/dev/null 2>&1 || brew install cmake
brew list ninja >/dev/null 2>&1 || brew install ninja
brew list whisper-cpp >/dev/null 2>&1 || brew install whisper-cpp

if [ ! -d audio.cpp ]; then git clone --depth 1 https://github.com/0xShug0/audio.cpp; fi
BIN=$(find audio.cpp -type f -name audiocpp_cli -perm -u+x | head -1 || true)
if [ -z "$BIN" ]; then
  (cd audio.cpp && bash scripts/build_metal.sh --target audiocpp_cli)
  BIN=$(find audio.cpp -type f -name audiocpp_cli -perm -u+x | head -1)
fi
echo "audio.cpp: $BIN ($(cd audio.cpp && git log -1 --format='%h %cs'))"

[ -f models/voxtral-q4_k.gguf ] || curl -L -o models/voxtral-q4_k.gguf \
  https://huggingface.co/mistral-experimental/AudioCPP-Voxtral-Mini-4B-Realtime-2602-GGUF/resolve/main/voxtral-mini-4b-realtime-2602-q4_k.gguf
[ -f models/whisper-turbo.bin ] || curl -L -o models/whisper-turbo.bin \
  https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin

VOICE=$(say -v '?' | awk '/de_DE/ {print $1; exit}')
while IFS='|' read -r name text; do
  [ -f "samples/$name.wav" ] && continue
  say -v "${VOICE:-Anna}" -o "samples/$name.aiff" "$text"
  afconvert -f WAVE -d LEI16@16000 -c 1 "samples/$name.aiff" "samples/$name.wav"
  echo "$text" > "samples/$name.ref"
done <<'EOF'
kurz|Erinnere mich morgen um halb acht an den Zahnarzttermin und schick Anna eine Nachricht, dass ich später komme.
mittel|Wie wird das Wetter am Wochenende in Wien? Wenn es regnet, such mir bitte ein Museum mit Kinderprogramm und trag den Besuch am Samstag um zehn Uhr in meinen Kalender ein.
lang|Fass mir bitte die wichtigsten Punkte aus dem Bericht zusammen. Der Umsatz im dritten Quartal ist um zwölf Prozent gestiegen, die Kosten für Energie sind gesunken, und das Team in Graz übernimmt ab Jänner die Betreuung der Kunden in der Steiermark. Offen ist noch, ob die neue Software vor Ostern eingeführt wird.
EOF
# eigene Aufnahmen (16 kHz mono WAV + gleichnamige .ref mit dem gesprochenen Text)
[ -d eigene ] && cp eigene/*.wav eigene/*.ref samples/ 2>/dev/null || true

wer() {
  python3 - "$1" "$2" <<'PY'
import re, sys
ref = open(sys.argv[1]).read() if sys.argv[1] else ""
hyp = sys.argv[2]
norm = lambda s: re.sub(r"[^\wäöüß ]", " ", s.lower()).split()
r, h = norm(ref), norm(hyp)
if not r: print("?"); sys.exit()
if not h: print("–"); sys.exit()
d = list(range(len(h) + 1))
for i in range(1, len(r) + 1):
    p, d[0] = d[0], i
    for j in range(1, len(h) + 1):
        p, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, p + (r[i - 1] != h[j - 1]))
print(f"{100 * d[len(h)] / len(r):.0f} %")
PY
}

THREADS=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || echo 8)
printf "\n%-8s %-7s %-30s %9s %9s %8s\n" Probe Länge Laufzeit Zeit RAM Fehler
for wav in samples/*.wav; do
  name=$(basename "$wav" .wav)
  dur=$(afinfo "$wav" | awk '/estimated duration/ {printf "%.1fs", $3}')
  run() { # label, outfile, cmd…
    local label=$1 out=$2; shift 2
    /usr/bin/time -l "$@" > /dev/null 2> "$out.err" || true
    local real rss hyp
    real=$(awk '$2 == "real" {print $1 "s"; exit}' "$out.err")
    rss=$(awk '/maximum resident set size/ {printf "%.1fGB", $1/1073741824; exit}' "$out.err")
    hyp=$(cat "$out" 2>/dev/null | tr '\n' ' ' | sed 's/\[[^]]*\]//g')
    printf "%-8s %-7s %-30s %9s %9s %8s\n" "$name" "$dur" "$label" "${real:-?}" "${rss:-?}" "$(wer "samples/$name.ref" "$hyp")"
    [ -n "$hyp" ] || grep -m1 -iE "error|assert|abort" "$out.err" | cut -c1-120 || true
  }
  run "Whisper turbo q5" "w_$name.txt" sh -c "whisper-cli -m models/whisper-turbo.bin -l de -nt -f '$wav' > w_$name.txt"
  run "Voxtral Q4_K offline" "v_$name.txt" "$BIN" --task asr --family voxtral_realtime --model models/voxtral-q4_k.gguf \
    --backend metal --threads "$THREADS" --audio "$wav" --text-out "v_$name.txt"
  run "Voxtral Q4_K streaming" "s_$name.txt" "$BIN" --task asr --family voxtral_realtime --model models/voxtral-q4_k.gguf \
    --backend metal --threads "$THREADS" --mode streaming --audio "$wav" --text-out "s_$name.txt"
done
echo
echo "Echtzeit-Faktor: Länge ÷ Zeit (> 1 = schneller als gesprochen). Streaming muss klar > 1 sein, sonst hinkt die Mitschrift hinterher."
echo "Ergebnisse und Transkripte liegen in $WORK – bitte die Tabelle in die Karte K-1Z751 kopieren."
