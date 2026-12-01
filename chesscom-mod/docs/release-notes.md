# Chess.com In-App Engine Patcher v2.3

A single-file patcher for your own chess.com split bundle. It injects a
Stockfish 19 panel **inside** the app, so there is no screen capture and no
draw-over-apps permission. Up to five engine lines are drawn as arrows on the
board, labelled `#1`..`#5` at the tip. The colour tells you how good a line is
compared with the best move: blue = best, green = as good, grey = playable, red
= a mistake.

The panel is Graphite Dark: a White/Black switch, a 2dp eval bar, a
tap-to-filter step list, a settings drawer and a minimize button that keeps only
the header and the best score.

v2.3 makes the search feel live instead of frozen:

- **Streaming.** Stockfish's `info` lines now reach the panel every 250 ms while
  the engine is still thinking. Depth and nodes-per-second are shown next to the
  panah count, so a deep search no longer looks like a hang.
- **Instant stop.** A new position or setting stops the running search
  immediately (`stop`) instead of waiting for `bestmove` at depth 24. Pausing
  chess.com stops the engine but keeps the 109 MB net loaded.
- **Position cache.** The last 64 finished searches are kept in memory, keyed by
  FEN + MultiPV + depth + time + threads + hash. Stepping back through a game
  returns the old answer instantly; changing a setting invalidates it.
- **Depth + time together.** A new "Batas waktu" row (Bebas, 1–5 s) is sent as
  `go depth N movetime T`, so depth 24 can be capped without lowering the depth.
  The default stays Bebas: full depth-24 quality, no artificial slowdown.
- **WDL eval bar.** `UCI_ShowWDL` is enabled; the bar uses Stockfish's
  win/draw/loss model (white view), clamped to 6%..94%, and falls back to
  centipawns when WDL is absent.
- The hash default is now 64 MB (the old 32 MB was not one of the selectable
  values), and the engine polls the board every 300 ms instead of 600 ms.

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
