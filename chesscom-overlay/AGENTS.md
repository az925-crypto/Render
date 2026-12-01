# AGENTS.md — goal and working rules

This file is the project brief for anyone (human or agent) changing
`chesscom-overlay/`. It does not replace the repository-root or global agent
rules; those still apply. If this file conflicts with them, the stricter rule
wins.

## Goal

Ship a **separate companion APK** that overlays a best-move arrow and eval bar
on the stock chess.com Android app (`com.chess`), using screen capture, a
local OpenCV board reader and a bundled Stockfish 19. The chess.com APK must
remain untouched: no patched, re-signed or modified copy is produced or
distributed.

## Non-goals

- No chess.com account automation, move injection, auto-play or networking.
- No reading chess.com's private storage, window text or process memory.
- No Play Store release. The output is a self-signed sideload analysis tool.
- No copying chess.com or Chessis code, artwork, models or resources.

## Hard invariants

1. **Isolation** — everything lives under `chesscom-overlay/`; the only file
   outside it is `.github/workflows/chesscom-overlay-build.yml`. Never edit the
   root `README.md`, `catur-mod-menu/` or the existing workflow.
2. **No APKs in git** — the public delivery is `app-release.apk` on the
   `chesscom-overlay-v1.0.0` GitHub Release; the debug APK remains the
   `chesscom-overlay-debug-apk` Actions artifact. `*.apk`, `app/build/` and
   `app/src/main/jniLibs/arm64-v8a/libstockfish.so` stay ignored. The only
   committed key material is the intentionally public
   `keystore/chesscom-overlay.jks`; never add a private/Play key.
3. **No network permission** — `AndroidManifest.xml` must not gain `INTERNET`.
   The only network access in this project is the CI download of Stockfish.
4. **No JNI shim** — the engine is an executable packaged as a `.so`, run with
   `ProcessBuilder` and UCI. Do not add a fake or stub JNI layer.
5. **One workflow** — extend the existing
   `chesscom-overlay-build.yml`; do not add parallel build workflows.
6. **No new dependency** unless it removes more code than it adds. OpenCV,
   AndroidX and the Kotlin stdlib are the intended set.
7. **minSdk 26 / targetSdk 34** — do not raise them to hide an API check.
   Guard newer APIs with `Build.VERSION.SDK_INT`.

## Architecture map

| Layer | File | Contract |
|---|---|---|
| UI | `app/.../MainActivity.kt`, `res/layout/activity_main.xml` | permissions, prefs, start/stop, self-test |
| Overlay | `overlay/OverlayService.kt` | foreground service, capture loop, engine scheduling |
| Drawing | `overlay/OverlayView.kt` | screen-space quad, arrow, eval bar, calibration |
| Board CV | `vision/BoardDetector.kt` | palette/contour quad, warp to 512, orientation |
| Pieces | `vision/PieceClassifier.kt` | cell mask + IoU against 12 silhouettes |
| FEN | `vision/Fen.kt` | placement, side to move, plausibility gate |
| Engine | `engine/UciEngine.kt` | Stockfish process, `uci`/`isready`/`go`/`bestmove` |
| Assets | `cv/` | silhouettes, synthetic screenshot, pipeline constants |
| REA | `frida/`, `docs/rea-notes.md` | optional, rooted test device only |

## CV contract (must stay in sync)

`scripts/check_cv_assets.py` mirrors `PieceClassifier.kt`. When you change any
of these, change both and run the check:

| Constant | Value |
|---|---|
| warped board | 512×512, cell 64 |
| classifier grid | 32×32 |
| cell inset | 7% of the cell |
| background sampler inset | 8% of the cell |
| colour-distance gate | RGB sum > 45 |
| luminance gate | mean > 138 → white piece |
| minimum occupancy | 5.5% |
| minimum match score | 0.30 |
| orientation | bottom two FEN ranks hold Black → flipped |

FEN indices are **a8 = 0 … h1 = 63**. With White at the bottom, visual
`(row, col)` maps to `row*8 + col`; flipped, it maps to
`(7-row)*8 + (7-col)`. `Quad.centerOfSquare()` uses the inverse. A change to
one side without the other will draw arrows on the wrong squares.

Castling/en-passant fields are deliberately `-`. Do not invent rights from the
visual board; a wrong right is worse than a missing one.

## Build and verify

- **This environment**: do not run Gradle or any heavy local process. GitHub
  Actions compiles and packages the APK.
- **CI**: push a branch and follow
  `.github/workflows/chesscom-overlay-build.yml`. A change is not done until
  the workflow is green, the release APK passes `apksigner verify`, and the
  `app-release.apk` asset is on the GitHub Release.
- **Fast local check** (light, no Android SDK):
  `python3 scripts/check_cv_assets.py`. It must print
  `PASS: 64/64 squares match the start position`.
- **On device**: install `app-release.apk`, run the in-app **Self test**, then
  a bot game. Report the panel text and the detected FEN if something is off.

## Definition of done

1. `:app:assembleDebug` and `:app:assembleRelease` are green in Actions, and
   the release asset is published.
2. `scripts/check_cv_assets.py` passes.
3. README and this file still describe the code (no stale constants).
4. The global review gates have run: security, bug and performance reviewers
   are blocking; maintainability is advisory. `migration-guard` applies only if
   a database schema is added — this app currently has no database.
5. No APK, binary, keystore or secret is committed.

## Style

- Kotlin, 4-space indent, no wildcard imports, explicit types at module
  boundaries.
- Comments explain *why* (Android restriction, chess rule, CV trade-off), not
  *what*.
- Keep the service's capture work off the main thread. The main thread only
  updates views.
- Recycle bitmaps and release OpenCV `Mat`s in `finally`.
- Prefer deleting code over adding a layer. No abstraction without a second
  caller.

## Failure playbook

| Symptom | Likely cause | Check |
|---|---|---|
| `libstockfish.so` missing | fetch script not run | `engine/fetch_stockfish.sh` |
| engine exits immediately | API < 29 or wrong ABI | `adb logcat`, device is arm64 API 29+ |
| board not found | non-stock palette, board scrolled | calibrate four corners |
| wrong side to move | joined mid-move | panel **Flip side to move** |
| wrong arrow square | classifier/FEN mapping drift | `check_cv_assets.py`, `Quad` mapping |
| black screen captured | consent denied or projection stopped | restart capture |
| CI red at aapt2/SDK | SDK 35 or build-tools missing | workflow SDK step |
