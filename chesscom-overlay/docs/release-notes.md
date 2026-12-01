# Chess.com Overlay v1.0.0

Signed, installable companion APK for the **stock** chess.com Android app.
The chess.com APK is not patched or modified.

## Download

Use the `app-release.apk` asset below. It is signed with the repository's
public release key (see `keystore/README.md`).

## Requirements

- Android 10+ (API 29) for the bundled Stockfish 19 engine
- arm64-v8a device
- Draw-over-apps permission and screen-capture consent

## Install

```bash
adb install -r app-release.apk
```

If you previously installed the debug artifact from Actions, uninstall it
first; it was signed with a different key:

```bash
adb uninstall com.chesscom.overlay
adb install app-release.apk
```

## Use

1. Open **Chess.com Overlay**.
2. Grant **draw over other apps**.
3. Optional: enable the foreground watcher in accessibility settings.
4. Pick **I play White** or **I play Black**.
5. Tap **Start capture + overlay** and accept the system dialog.
6. Open a chess.com game. If the board is not found, use **Calibrate** and drag
   the four corners onto the board, then **Save corners**.
7. The arrow shows the engine's move; **Flip side to move** corrects the turn
   when joining mid-move. **Self test** checks the bundled CV pipeline.

## Known limits

- Castling and en-passant rights are not inferred; the FEN uses `-`.
- Side to move is tracked from the board changes and may need one manual flip.
- Auto board detection covers five stock chess.com palettes; other themes need
  calibration.
- The engine requires arm64 + Android 10+.
- Use only where engine assistance is allowed. Most online chess.com games
  prohibit it.
