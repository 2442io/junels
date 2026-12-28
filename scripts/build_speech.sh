#!/usr/bin/env bash
# Baut libspeech (speech.cpp, MIT) nur mit der Modellfamilie Haru – für das Gespräch, bei dem Belvin gleichzeitig hört und spricht.
# Aufruf: scripts/build_speech.sh <Zieldatei>   (Mac: .dylib mit Metal, nur Apple-Chip · Linux: .so für die Prüfung)
set -euo pipefail
DEST="$1"
COMMIT="${SPEECH_COMMIT:-94dd8f5fa0d622f88068a090306c3a88553d2dce}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/third_party/speech.cpp"
if [ ! -f "$SRC/ggml/CMakeLists.txt" ]; then
  echo "Lade speech.cpp ${COMMIT:0:8} …"
  rm -rf "$SRC"; mkdir -p "$SRC"
  (cd "$SRC" && git init -q && git remote add origin https://github.com/nyosegawa/speech.cpp.git \
    && git fetch -q --depth 1 origin "$COMMIT" && git checkout -q FETCH_HEAD && git submodule update -q --init --depth 1 ggml)
  # nur Haru bauen – spart Bauzeit und Größe
  sed -i.bak 's/^    set(SPEECH_FAMILIES ${SPEECH_ALL_FAMILIES})$/    set(SPEECH_FAMILIES haru)/' "$SRC/CMakeLists.txt"
  # eigene ggml-Kopie: gleichnamige Objective-C-Klassen würden mit llama.cpp zusammenstoßen
  grep -rl 'GGMLMetalClass' "$SRC/ggml/src" | while read -r f; do sed -i.bak 's/GGMLMetalClass/GGMLSpeechMetalClass/g' "$f"; done || true
fi
B="$ROOT/build/speech"; mkdir -p "$ROOT/build"
ARGS=(-DCMAKE_BUILD_TYPE=Release)
if [ "$(uname)" = Darwin ]; then
  ARGS+=(-DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF)
fi
cmake -S "$SRC" -B "$B" "${ARGS[@]}" > "$B.cmake.log" 2>&1 || { tail -30 "$B.cmake.log"; exit 1; }
cmake --build "$B" --target speech -j "$(getconf _NPROCESSORS_ONLN)" > "$B.log" 2>&1 || { grep -E "error|Error" "$B.log" | head -20; tail -20 "$B.log"; exit 1; }
LIB="$(find "$B" \( -name 'libspeech*.dylib' -o -name 'libspeech*.so*' \) -type f | head -1)"
mkdir -p "$(dirname "$DEST")"
cp "$LIB" "$DEST"
if [ "$(uname)" = Darwin ]; then
  install_name_tool -id "@rpath/$(basename "$DEST")" "$DEST"
  strip -x "$DEST" || true
  codesign --force -s - "$DEST"
fi
echo "speech.cpp gebaut: $DEST ($(du -h "$DEST" | cut -f1))"
