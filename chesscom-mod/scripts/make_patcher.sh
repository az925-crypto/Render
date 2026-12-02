#!/usr/bin/env bash
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
# Builds the single-file patcher: a POSIX shell header with a base64 tar.gz
# payload (python modules, classes.dex, public signing key) appended.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/dist/chesscom-mod.sh}"
DEX="$ROOT/patcher/classes.dex"
KEYSTORE="$ROOT/keystore"

for file in "$DEX" "$KEYSTORE/chesscom-mod.key.pem" "$KEYSTORE/chesscom-mod.cert.pem" \
            "$KEYSTORE/chesscom-mod.pub.pem" "$ROOT/LICENSE"; do
    [ -f "$file" ] || { echo "make_patcher: missing $file" >&2; exit 1; }
done

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

cp "$ROOT/patcher/build_mod.py" "$ROOT/patcher/apkzip.py" \
   "$ROOT/patcher/apksign.py" "$ROOT/patcher/axml_patch.py" "$DEX" \
   "$ROOT/LICENSE" "$STAGE/"
mkdir -p "$STAGE/keystore"
cp "$KEYSTORE"/chesscom-mod.key.pem "$KEYSTORE"/chesscom-mod.cert.pem \
   "$KEYSTORE"/chesscom-mod.pub.pem "$STAGE/keystore/"

tar -czf "$STAGE/payload.tar.gz" -C "$STAGE" \
    build_mod.py apkzip.py apksign.py axml_patch.py classes.dex keystore LICENSE

mkdir -p "$(dirname "$OUT")"
cat > "$OUT" <<'LAUNCHER'
#!/bin/sh
# chesscom-mod.sh v2.6 - Zertex build. Copyright (c) 2026 Zertex. See LICENSE.
# Injects the Stockfish panel into a chess.com split bundle. Everything lives in
# this file; the payload is appended after the marker. Keep the credits intact.
set -eu

command -v python3 >/dev/null 2>&1 || {
    echo "chesscom-mod: python3 not found (Termux: pkg install python)" >&2
    exit 1
}

SELF=$0
case "$SELF" in
    */*) ;;
    *) SELF=./$SELF ;;
esac

TMP=$(mktemp -d "${TMPDIR:-/tmp}/chesscom-mod.XXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

LINE=$(awk '/^__PAYLOAD_BELOW__$/ { print NR + 1; exit }' "$SELF")
tail -n +"$LINE" "$SELF" | base64 -d | tar -xzf - -C "$TMP"

if [ "$#" -eq 0 ] && [ -f base.apk ]; then
    set -- --base base.apk
fi
exec python3 "$TMP/build_mod.py" "$@"
__PAYLOAD_BELOW__
LAUNCHER

base64 "$STAGE/payload.tar.gz" >> "$OUT"
chmod 755 "$OUT"
echo "wrote $OUT ($(du -h "$OUT" | cut -f1))"
