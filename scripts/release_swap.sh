#!/usr/bin/env bash
# Eine Datei im Release (RELEASE_TAG, sonst „aktuell“) ersetzen, ohne dass ihr Download-Link während des Hochladens 404 liefert:
# erst unter einem Zwischennamen hochladen, dann die alte löschen und die neue umbenennen (Lücke: unter einer Sekunde).
# Aufruf: release_swap.sh <Datei> <Name im Release>
set -euo pipefail
FILE="$1"
NAME="$2"
TAG="${RELEASE_TAG:-aktuell}"
REPO="${RELEASE_REPO:-$GITHUB_REPOSITORY}"
TMP="neu-$NAME"
DIR=$(mktemp -d)
cp "$FILE" "$DIR/$TMP"
gh release upload "$TAG" "$DIR/$TMP" --clobber -R "$REPO"
asset() { gh api "repos/$REPO/releases/tags/$TAG" -q ".assets[]|select(.name==\"$1\")|.id"; }
NEW=$(asset "$TMP")
OLD=$(asset "$NAME")
if [ -z "$NEW" ]; then
  echo "Hochladen von $NAME fehlgeschlagen" >&2
  exit 1
fi
if [ -n "$OLD" ]; then gh api -X DELETE "repos/$REPO/releases/assets/$OLD"; fi
gh api -X PATCH "repos/$REPO/releases/assets/$NEW" -f name="$NAME" >/dev/null
echo "Release: $NAME ersetzt"
