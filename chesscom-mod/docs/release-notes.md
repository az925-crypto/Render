# Chess.com In-App Engine Patcher v2.6

A single-file patcher for your own chess.com split bundle. It injects a
Stockfish 19 panel **inside** the app, so there is no screen capture and no
draw-over-apps permission. Up to five engine lines are drawn as arrows on the
board. The colour tells you how good a line is compared with the best move:
blue = best, green = as good, grey = playable, red = a mistake.

v2.6 is the **authorship protection** release. The panel and the patcher now
carry the Zertex identity in several independent places, and a modified dex is
visible instead of silently rebranded.

## Authorship protection

- The panel header, credit card and tagline are driven by a sealed author
  constant. If the name is changed without updating the seal, the panel shows
  `KREDIT DIUBAH` and the engine refuses to search.
- The injected provider is `com.zertex.mod.ModProvider`; the engine entry in
  every APK is `lib/arm64-v8a/libzertex.so`; the license is bundled as
  `assets/zertex-license.txt`. Renaming the library without editing the loader
  breaks the engine.
- The drawer shows the first 12 hex characters of the injected dex
  (`Build ...`) and the APK signing certificate. Official builds use
  certificate SHA-256
  `DE:7A:4F:E0:42:18:21:86:D7:E7:6E:4C:43:D7:8D:B4:3D:72:AB:13:F3:7A:95:49:B2:68:C3:EC:37:54:F4:7E`.
  A re-signed copy is marked `Signature lain`.
- The patcher prints its Zertex banner, supports `--version`, embeds the
  license in the APK and publishes the dex hash. The source files carry the
  copyright header.
- [`LICENSE`](https://github.com/az925-crypto/Render/blob/feat/chesscom-mod/chesscom-mod/LICENSE) forbids rebranding, removing credits, paid
  redistribution and distributing modified builds.

These are deterrence and evidence layers, not unbreakable DRM: a determined
repacker can patch the checks out. If a build does not show Zertex, or its
`Build` hash does not match this release, it is not an official build.

## Panel (v2.5 design, retained)

- A 6dp vertical WDL rim on the left edge replaces the horizontal eval bar; it
  fills from the bottom up.
- Rows are 30dp with a dimmed PV continuation (`Nf3 d5 c4`), an accent strength
  bar, and a larger 38dp header with an elevated card.
- The drawer is dynamic (`wrap_content`, max 260dp / 50% screen). Arrow count
  and background stay up front; depth, time, threads and hash move under the
  "Lanjutan" fold with a 180ms transition.
- The card can be dragged anywhere on screen and remembers `panel_x`/`panel_y`;
  the bubble is 76% opaque with an ink border.
- Arrow badges sit inside the arrowhead, and line colour compares the absolute
  score delta (fixes black-to-move MultiPV ordering).

## Engine (v2.3 features, retained)

- **Streaming.** Stockfish's `info` lines reach the panel every 250 ms while the
  engine is still thinking. Depth and nodes-per-second are shown next to the
  arrow count.
- **Instant stop.** A new position or setting stops the running search
  immediately (`stop`) instead of waiting for `bestmove` at depth 24.
- **Position cache.** The last 64 finished searches are kept in memory, keyed by
  FEN + MultiPV + depth + time + threads + hash.
- **Depth + time together.** `go depth N movetime T`, so depth 24 can be capped
  without lowering the depth. The default stays Bebas: full depth-24 quality.
- **WDL eval.** `UCI_ShowWDL` is enabled; the rim uses Stockfish's win/draw/loss
  model, falling back to centipawns when WDL is absent.
- Hash default is 64 MB, and the engine polls the board every 300 ms.

`--clone` patches the bundle under a second package id (`com.chess.mod`, label
"Chess Mod") so the mod and the official chess.com app can be installed at the
same time. The original install is left untouched.

## Assets

| Asset | Use |
|---|---|
| `chesscom-mod.sh` | the patcher; pass your `base.apk` + `split_config*.apk` |
| `libstockfish.so` | official Stockfish 19 arm64; the patcher downloads it automatically, or use `--stockfish`. It is injected into the APK as `libzertex.so`. |

No modded chess.com APK is distributed here. Build it from the official bundle
on your own device:

```bash
sh chesscom-mod.sh --base base.apk --splits .
```

Then uninstall the stock app (different signature) and install the output folder
with `adb install-multiple` or SAI. See the
[README](https://github.com/az925-crypto/Render/blob/feat/chesscom-mod/chesscom-mod/README.md)
for the full steps, requirements and limitations.

## Verification

The build pipeline appends the SHA-256 of `classes.dex` and
`chesscom-mod.sh` to this release. The drawer's `Build` value is the first 12
hex characters of `classes.dex`; the APK signature line should say `Signature
resmi`. Compare both with the official release before trusting a copy.

> Engine assistance is banned in most online games. Use it only for review,
> bot games, puzzles or offline analysis.
