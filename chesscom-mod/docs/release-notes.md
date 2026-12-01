# Chess.com In-App Engine Patcher v2.5

A single-file patcher for your own chess.com split bundle. It injects a
Stockfish 19 panel **inside** the app, so there is no screen capture and no
draw-over-apps permission. Up to five engine lines are drawn as arrows on the
board. The colour tells you how good a line is compared with the best move:
blue = best, green = as good, grey = playable, red = a mistake.

v2.5 is the **Ink Matrix + Glass** redesign:

- A 6dp vertical WDL rim on the left edge replaces the horizontal eval bar; it
  fills from the bottom up.
- Rows are 30dp with a dimmed PV continuation (`Nf3 d5 c4`), an accent strength
  bar, and a larger 38dp header with an elevated card.
- The drawer is dynamic (`wrap_content`, max 260dp / 50% screen). Arrow count
  and background stay up front; depth, time, threads and hash move under the
  "Lanjutan" fold with a 180ms transition.
- The card can be dragged anywhere on screen and remembers `panel_x`/`panel_y`;
  the bubble is 76% opaque with an ink border.
- Arrow badges sit inside the arrowhead, and line colour now compares the
  absolute score delta (fixes black-to-move MultiPV ordering).

v2.3 features are retained:

- **Streaming.** Stockfish's `info` lines reach the panel every 250 ms while the
  engine is still thinking. Depth and nodes-per-second are shown next to the
  panah count, so a deep search no longer looks like a hang.
- **Instant stop.** A new position or setting stops the running search
  immediately (`stop`) instead of waiting for `bestmove` at depth 24. Pausing
  chess.com stops the engine but keeps the 109 MB net loaded.
- **Position cache.** The last 64 finished searches are kept in memory, keyed by
  FEN + MultiPV + depth + time + threads + hash. Stepping back through a game
  returns the old answer instantly; changing a setting invalidates it.
- **Depth + time together.** "Batas waktu" (Bebas, 1–5 s) is sent as
  `go depth N movetime T`, so depth 24 can be capped without lowering the depth.
  The default stays Bebas: full depth-24 quality, no artificial slowdown.
- **WDL eval.** `UCI_ShowWDL` is enabled; the rim uses Stockfish's win/draw/loss
  model (white view), clamped to 6%..94%, falling back to centipawns when WDL
  is absent.
- Hash default is 64 MB, and the engine polls the board every 300 ms.

`--clone` patches the bundle under a second package id (`com.chess.mod`, label
"Chess Mod") so the mod and the official chess.com app can be installed at the
same time. The original install is left untouched.

## Assets

| Asset | Use |
|---|---|
| `chesscom-mod.sh` | the patcher; pass your `base.apk` + `split_config*.apk` |
| `libstockfish.so` | Stockfish 19 arm64; the patcher downloads it automatically, or use `--stockfish` |

No modded chess.com APK is distributed here. Build it from the official bundle
on your own device:

```bash
sh chesscom-mod.sh --base base.apk --splits .
```

Then uninstall the stock app (different signature) and install the output folder
with `adb install-multiple` or SAI. See the
[README](https://github.com/az925-crypto/Render/blob/feat/chesscom-mod/chesscom-mod/README.md)
for the full steps, requirements and limitations.

> Engine assistance is banned in most online games. Use it only for review,
> bot games, puzzles or offline analysis.
