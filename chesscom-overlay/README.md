# Chess.com Overlay

A companion Android app that reads a chess.com board from the screen, asks a
bundled Stockfish 19 for the best move, and draws the move arrow and an eval
bar above the chess.com app.

The chess.com APK is **not** patched, re-signed or modified. The overlay is a
normal separate app that uses Android's screen-capture and draw-over-apps APIs,
so it works with the stock Play Store build. REA notes for `com.chess` 4.10.28
are in [`docs/rea-notes.md`](docs/rea-notes.md).

> Use this only where assistance is allowed. Most chess.com online games
> prohibit engine assistance; using it there can get the account closed.
> The intended uses are reviewing your own games, bot games, puzzles or
> offline analysis.

## What it does

- Captures the screen with `MediaProjection` (the system consent dialog is
  always shown).
- Finds the board automatically from the five stock chess.com palettes, or
  uses four corners you drag in calibration mode.
- Warps the board to 512×512, splits it into 8×8 cells, and identifies the 12
  piece types from alpha silhouettes plus a light/dark gate.
- Builds a FEN and runs Stockfish over a UCI pipe.
- Draws a green best-move arrow, an eval bar and a small status badge in a
  transparent `TYPE_APPLICATION_OVERLAY` window.
- Has a draggable control panel: Analyse, Calibrate, Save corners, Flip side
  to move, Close.
- Optionally pauses when chess.com is not the foreground package, using a
  minimal accessibility service that reads **only package names**.

## Requirements

| Item | Value |
|---|---|
| Android | 8.0+ to install (minSdk 26) |
| Engine | Android 10+ (API 29), arm64-v8a |
| chess.com | Installed; stock build, no root |
| Permissions | Draw over other apps, screen capture consent, notifications (Android 13+) |
| Build | JDK 17, Android SDK 35 — or just GitHub Actions |

Stockfish 19 ships as an arm64 executable. It is statically linked for API 29,
so on Android 8–9 the app installs but the engine cannot start. The app says so
in the status panel instead of pretending to analyse.

## Install

Download **`app-release.apk`** from
[Releases](https://github.com/az925-crypto/Render/releases/latest) — a direct
APK, no zip to extract. Then:

```bash
adb install -r app-release.apk
# or
bash scripts/install_mod.sh app-release.apk
```

The release is signed with the repository's public key (see
`keystore/README.md`), so newer builds install over older ones. If you
previously installed the debug artifact, uninstall it once:

```bash
adb uninstall com.chesscom.overlay
adb install app-release.apk
```

This is a sideload build, not a Play Store upload.

## Use

1. Open **Chess.com Overlay**.
2. Tap **1. Grant draw-over-apps** and allow it.
3. Optional: **2. Enable foreground watcher**, then enable the service in
   Android accessibility settings. Without it, every frame is analysed.
4. Choose **I play White** / **I play Black** before starting.
5. Tap **3. Start capture + overlay** and accept the system capture dialog.
6. Switch to chess.com and open a game. The board should be found within a
   second or two.
7. If the panel says the board was not found, open the floating panel and tap
   **Calibrate**, drag the four numbered handles onto the board corners
   (top-left, top-right, bottom-right, bottom-left), then **Save corners**.
   Calibration is stored per device. Rotating the screen keeps it, because
   corners are normalised to the captured frame.
8. The arrow shows the engine's best move for the side to move. The panel
   shows the eval and depth. **Analyse** forces a search now; **Flip side to
   move** corrects the turn when joining a game mid-move.
9. **Stop everything** (or Close in the panel) stops capture and removes the
   overlay.

The **Self test** button reads a bundled synthetic screenshot of the starting
position and reports whether all 64 squares match. It does not need a game or
screen capture.

## Build

### GitHub Actions

`.github/workflows/chesscom-overlay-build.yml` runs on pushes that touch
`chesscom-overlay/**` and on manual dispatch. It:

1. sets up JDK 17 and Android SDK 35;
2. downloads Stockfish 19 and verifies both SHA-256 hashes;
3. runs the headless CV asset check;
4. builds `:app:assembleDebug` and `:app:assembleRelease`;
5. verifies the release APK signature with `apksigner`;
6. publishes `app-release.apk` to the `chesscom-overlay-v1.0.0` GitHub
   Release;
7. uploads the debug APK as `chesscom-overlay-debug-apk`.

APKs are never committed.

### Local

```bash
cd chesscom-overlay
bash engine/fetch_stockfish.sh          # ~97 MB, git-ignored
./gradlew :app:assembleRelease          # signed app-release.apk
./gradlew :app:assembleDebug            # app-debug.apk
```

`ANDROID_HOME` must point at an SDK with platform 35 and build-tools 35.0.0.
The release signing key and its (public) passwords are documented in
[`keystore/README.md`](keystore/README.md).

## Architecture

```text
MediaProjection -> ImageReader -> Bitmap
                                   |
                          BoardDetector (OpenCV)
                     palette mask / manual corners
                                   |
                         warpPerspective 512x512
                                   |
                    PieceClassifier (12 silhouettes)
                                   |
                          FEN + Fen.plausible()
                                   |
                      UciEngine (ProcessBuilder, UCI)
                                   |
                   OverlayView (arrow, eval bar, badge)
```

| File | Role |
|---|---|
| `app/.../MainActivity.kt` | permissions, settings, start/stop, self-test |
| `app/.../overlay/OverlayService.kt` | foreground service, capture, detection loop, engine scheduling |
| `app/.../overlay/OverlayView.kt` | arrow, eval bar, badge, calibration handles |
| `app/.../vision/BoardDetector.kt` | palette/contour board search, warp, orientation |
| `app/.../vision/PieceClassifier.kt` | cell mask + silhouette matching |
| `app/.../vision/Fen.kt` | placement/FEN + plausibility gate |
| `app/.../engine/UciEngine.kt` | Stockfish process and UCI parser |
| `app/.../access/*` | accessibility package watcher and its state |
| `cv/` | piece silhouettes, synthetic test board, pipeline notes |
| `engine/` | Stockfish fetch script, pinned hashes, licensing note |
| `frida/` | optional REA hooks for a rooted test device |
| `scripts/` | CV asset check, test-board generator, install script |

## Why no JNI shim

Android 10+ forbids `execve()` from app-writable storage. Native libraries are
extracted into `nativeLibraryDir`, which is executable. Shipping the engine as
`jniLibs/arm64-v8a/libstockfish.so` with `jniLibs.useLegacyPackaging = true`
puts it there, and `ProcessBuilder` + UCI pipes give full engine control. A JNI
wrapper would only reimplement the same pipe handling.

## Privacy

- The app declares **no `INTERNET` permission**. Frames cannot be uploaded.
- Frames are converted on a background thread and recycled; nothing is saved.
- The accessibility service has `canRetrieveWindowContent="false"` and only
  looks at `TYPE_WINDOW_STATE_CHANGED` package names.
- The Stockfish process runs locally.

## Known gaps (FILLs)

| Gap | Impact | Workaround |
|---|---|---|
| Castling and en-passant rights are not inferred (`-` in FEN) | Engine never suggests castling and may mis-score en passant | Use the Frida FEN on a rooted analysis device; castling is rare in the middlegame |
| Side to move is tracked from the player colour and board changes | Joining a game mid-move can be wrong by one ply | Tap **Flip side to move** |
| Only five stock palettes are auto-detected | Custom boards are not found automatically | Calibrate four corners |
| Silhouettes are generic shapes | Unusual piece sets can be misread | Calibrate, or replace files in `cv/pieces/` |
| Auto-detection assumes an axis-aligned board view | A heavily transformed/3D board may fail | Calibrate |
| Engine is arm64 + API 29 | No x86 emulator, no Android 8–9 engine | Use an arm64 device/emulator with API 29+ |
| No on-device UI test in CI | Runtime behaviour needs a real device | In-app self-test + `scripts/check_cv_assets.py` |
| Frida hooks were syntax-checked, not executed here | Hook names may drift in future chess.com releases | Hooks are optional; CV is the supported path |

## Third-party components

- **Stockfish 19** — GPL-3.0. The binary is downloaded at build time, not
  committed. See `engine/README.md`.
- **OpenCV 4.12.0 Android** — Apache-2.0, from Maven Central.
- **AndroidX / Material** — Apache-2.0.

No chess.com or Chessis code, artwork, model or resource is included. The piece
silhouettes are the project's own alpha templates (also used by the sibling
`catur-mod-menu` project in this repository).
