#!/usr/bin/env bash
# Fertige Dateien ins öffentliche Download-Repo legen (Code bleibt im privaten Repo).
# Aufruf: publish_download.sh <Release> <Datei>=<Name im Release> …
# Braucht DOWNLOAD_REPO_TOKEN (Fine-grained Token, nur 2442io/belvin, Contents: Read and write).
set -euo pipefail
if [ -z "${DOWNLOAD_REPO_TOKEN:-}" ]; then
  echo "::warning::Secret DOWNLOAD_REPO_TOKEN fehlt – nichts ins Download-Repo gelegt"
  exit 0
fi
export GH_TOKEN="$DOWNLOAD_REPO_TOKEN" GH_REPO="${DOWNLOAD_REPO:-2442io/belvin}"
TAG="$1"; shift
HERE="$(cd "$(dirname "$0")" && pwd)"

# README anlegen/aktualisieren (ein Release braucht mindestens einen Commit)
WANT="$(base64 < "$HERE/download-repo/README.md" | tr -d '\n')"
SHA="$(gh api "repos/$GH_REPO/contents/README.md" -q .sha 2>/dev/null || true)"
case "$SHA" in *[!0-9a-f]*) SHA="" ;; esac
if [ "$SHA" != "$(git hash-object "$HERE/download-repo/README.md")" ]; then
  ARGS=(-f message="README" -f content="$WANT")
  [ -n "$SHA" ] && ARGS+=(-f sha="$SHA")
  # Mac- und Android-Build können gleichzeitig laufen: verliert einer das Rennen, ist die README schon da
  gh api -X PUT "repos/$GH_REPO/contents/README.md" "${ARGS[@]}" >/dev/null || echo "README unverändert"
fi

for i in 1 2 3; do
  gh release view "$TAG" >/dev/null 2>&1 && break
  if [ "$TAG" = aktuell ]; then
    gh release create "$TAG" --title "Belvin – aktuelle Version" --notes "Immer die neueste Version für Mac und Android." && break
  else
    gh release create "$TAG" --title "Stimmen" --notes "Stimmen für Belvin: Pocket TTS von Kyutai (CC-BY-4.0)." --prerelease && break
  fi
  sleep 10
done
gh release view "$TAG" >/dev/null

for pair in "$@"; do
  RELEASE_TAG="$TAG" RELEASE_REPO="$GH_REPO" bash "$HERE/release_swap.sh" "${pair%%=*}" "${pair#*=}"
done
