#!/usr/bin/env bash
# Fetches the pinned Stockfish executable used by the Android build.
# The binary is never committed; Actions runs this before assembleDebug.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
URL="https://github.com/official-stockfish/Stockfish/releases/download/sf_19/stockfish-android-arm64-universal.tar.gz"
TAR_SHA256="ebb24051aa4a222b4daaf049b882ecf1163d370c128fe02316602643f4d5e426"
BIN_SHA256="ffd8fc2004d3d19f9fdab95d84c92709aea92e8d3af405eda0b281b23cf1daf8"
DEST="$ROOT/app/src/main/jniLibs/arm64-v8a/libstockfish.so"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$(dirname "$DEST")"
curl -L --fail --retry 3 --retry-delay 5 -o "$TMP/stockfish.tar.gz" "$URL"
echo "$TAR_SHA256  $TMP/stockfish.tar.gz" | sha256sum -c -
tar -xzf "$TMP/stockfish.tar.gz" -C "$TMP"
echo "$BIN_SHA256  $TMP/stockfish/stockfish-android-arm64-universal" | sha256sum -c -
cp "$TMP/stockfish/stockfish-android-arm64-universal" "$DEST"
chmod 755 "$DEST"
ls -lh "$DEST"
