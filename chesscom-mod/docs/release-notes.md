# Chess.com In-App Engine Patcher v1.0.0

A single-file patcher for your own chess.com split bundle. It injects a
Stockfish 19 panel **inside** the app, so there is no screen capture and no
draw-over-apps permission. The three best engine lines are drawn as arrows on
the board, labelled `#1`, `#2`, `#3` at the tip. The colour tells you how good a
line is compared with the best move: blue = best, green = as good, amber =
playable, red = a mistake. Tap a row in the panel to show only that arrow, tap
again for all three. The `↕` button flips the board when playing as black.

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
