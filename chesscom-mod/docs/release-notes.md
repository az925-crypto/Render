# Chess.com In-App Engine Patcher v2.2

A single-file patcher for your own chess.com split bundle. It injects a
Stockfish 19 panel **inside** the app, so there is no screen capture and no
draw-over-apps permission. Up to five engine lines are drawn as arrows on the
board, labelled `#1`..`#5` at the tip. The colour tells you how good a line is
compared with the best move: blue = best, green = as good, grey = playable, red
= a mistake.

The panel is now Graphite Dark: a White/Black switch, a 2dp eval bar, a
tap-to-filter step list, a settings drawer (1–5 arrows, solid/glass background,
credits) and a minimize button that keeps only the header and the best score.

v2.2 adds engine settings to that drawer: depth cap (Auto, 12–24), CPU threads
(1/2/4) and hash size (16/64/128 MB). A new "Sembunyikan panel" action replaces
the card with a small translucent bubble; tapping the bubble restores the panel
and the arrows.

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
