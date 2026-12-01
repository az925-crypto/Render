# Computer vision assets

Everything here is mounted as the app's `assets/` directory by
`app/build.gradle.kts` (`sourceSets["main"].assets.srcDir("../cv")`).

## Files

- `pieces/wK.png … bP.png` — 12 alpha silhouettes at 128×128. The classifier
  turns each alpha channel into a 32×32 boolean mask. These are original
  project assets, not chess.com or Chessis artwork.
- `selftest_board.png` — a synthetic 1080×1920 chess.com-style screenshot of
  the starting position, with pieces at 82% of a square. The in-app **Self
  test** button and `scripts/check_cv_assets.py` read it and compare the
  reconstructed placement with the known start FEN.
- `../scripts/generate_selftest.py` — regenerates the screenshot from the same
  silhouettes, so the test cannot drift away from the templates.

## Pipeline constants

| Constant | Value | Where |
|---|---|---|
| Warped board | 512 × 512 px | `BoardDetector.BOARD` |
| Cell size after warp | 64 px | `BoardDetector.SQUARE` |
| Classifier grid | 32 × 32 px | `PieceClassifier.GRID` |
| Cell crop inset | 7% per side | `PieceClassifier` |
| Background sampler inset | 8% per side | `PieceClassifier` |
| Background distance gate | > 45 (sum of RGB deltas) | `PieceClassifier` |
| Minimum occupancy | 5.5% of the cell | `PieceClassifier` |
| Minimum silhouette score | 0.30 | `PieceClassifier` |
| Palette search tolerance | ±28 per BGR channel | `BoardDetector.maskForPalette` |

## Palettes

Auto-detection knows the five stock chess.com looks below. Any other theme is
still supported through manual corner calibration, which bypasses palette
segmentation entirely.

| Name | Light | Dark |
|---|---|---|
| green-classic | `#EBECD0` | `#779556` |
| green-fallback | `#EEEED2` | `#769656` |
| brown | `#F0D9B5` | `#B58863` |
| blue | `#DEE3E6` | `#8CA2AD` |
| grey | `#D6D6D6` | `#8B8B8B` |

Board orientation is inferred from pieces on the visual bottom two ranks. If
the player is Black and the board is flipped, those ranks hold Black pieces.
When no pieces are present the overlay keeps White at the bottom.
