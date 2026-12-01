# Frida REA notes

`chesscom_hooks.js` is for analysis on a device you control. The overlay never
loads it and does not require root.

## Setup

```bash
adb push frida-server-*-android-arm64 /data/local/tmp/frida-server
adb shell su -c "chmod 755 /data/local/tmp/frida-server"
adb shell su -c "/data/local/tmp/frida-server &"
frida -U -f com.chess -l chesscom_hooks.js --no-pause
```

Non-root options: patch the chess.com APK with a Frida gadget only on a test
device, or use a rooted emulator. Do not redistribute a patched APK.

## What it reports

- `rect` — `ChessBoardView` position on screen and its size.
- `squareSize` — value from the view's dependencies, or width / 8 fallback.
- `flip` — `ChessBoardView.getFlipBoard()`.
- `fen` — the app's own position object, read through
  `com.chess.chessboard.variants.e.o()`.

Every message is a plain `{tag, rect, squareSize, flip, fen}` object. The
script writes nothing to the app.

## Calibration cross-check

The `rect` from Frida should match the four corners the overlay calibration
stores. If the CV read drifts, compare both against the same frame; the
difference is the board border/coordinate band included or excluded by the
auto detector.

## If a release renames the class

The script retries for ten seconds and then prints
`ChessBoardView not found; CV fallback required`. The companion app never
depends on the hook; the capture pipeline is the supported path.
