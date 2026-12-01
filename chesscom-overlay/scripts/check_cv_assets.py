#!/usr/bin/env python3
"""Headless check of the CV assets used by the Android app.

It mirrors PieceClassifier.kt: same cell inset, background sampler, colour
distance gate, luminance gate, IoU scoring and orientation rule. Any change to
those constants must be mirrored here, or this check becomes useless.

Only Pillow is required. Run from the chesscom-overlay directory:
    python3 scripts/check_cv_assets.py
"""
from pathlib import Path
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PIECES = ROOT / "cv" / "pieces"
SCREENSHOT = ROOT / "cv" / "selftest_board.png"

GRID = 32
BOARD = 512
CELL = BOARD // 8
INSET = 0.07
BG_INSET = 0.08
COLOUR_GATE = 45
LUMINANCE_GATE = 138
MIN_OCCUPANCY = 0.055
MIN_SCORE = 0.30
SCORE_FLOOR = 0.12

START = [
    "rnbqkbnr",
    "pppppppp",
    "........",
    "........",
    "........",
    "........",
    "PPPPPPPP",
    "RNBQKBNR",
]
PALETTE = {(235, 236, 208), (119, 149, 86)}


def mask_of(path: Path) -> list[bool]:
    alpha = Image.open(path).convert("RGBA").getchannel("A")
    alpha = alpha.resize((GRID, GRID), Image.LANCZOS)
    return [value > 110 for value in alpha.getdata()]


def load_templates() -> dict[str, list[bool]]:
    templates = {}
    for side in "wb":
        for kind in "KQBNRP":
            templates[side + kind] = mask_of(PIECES / f"{side}{kind}.png")
    return templates


def find_board(image: Image.Image) -> Image.Image:
    pixels = image.load()
    left = top = 10 ** 9
    right = bottom = -1
    for y in range(image.height):
        for x in range(image.width):
            r, g, b = pixels[x, y][:3]
            if (r, g, b) in PALETTE or any(
                abs(r - p[0]) <= 2 and abs(g - p[1]) <= 2 and abs(b - p[2]) <= 2
                for p in PALETTE
            ):
                left = min(left, x)
                top = min(top, y)
                right = max(right, x)
                bottom = max(bottom, y)
    if right < left or bottom < top:
        raise SystemExit("FAIL: no board palette pixels in the screenshot")
    width, height = right - left + 1, bottom - top + 1
    if abs(width - height) > 4 or width < image.width * 0.5:
        raise SystemExit(f"FAIL: board bbox is not the expected square ({width}x{height})")
    return image.crop((left, top, right + 1, bottom + 1)).resize(
        (BOARD, BOARD), Image.LANCZOS
    )


def read_board(board: Image.Image, white_on_bottom: bool, templates):
    squares = [["." for _ in range(8)] for _ in range(8)]
    scores = []
    for row in range(8):
        for col in range(8):
            x = col * CELL
            y = row * CELL
            inset = int(CELL * INSET)
            size = CELL - inset * 2
            cell = board.crop((x + inset, y + inset, x + inset + size, y + inset + size))
            cell = cell.resize((GRID, GRID), Image.LANCZOS)

            edge = max(2, int(CELL * BG_INSET))
            points = [
                (x + edge, y + edge),
                (x + CELL - edge - 1, y + edge),
                (x + edge, y + CELL - edge - 1),
                (x + CELL - edge - 1, y + CELL - edge - 1),
            ]
            red = green = blue = count = 0
            for px, py in points:
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        r, g, b = board.getpixel((px + dx, py + dy))[:3]
                        red += r
                        green += g
                        blue += b
                        count += 1
            bg = (red // count, green // count, blue // count)

            mask = []
            luminance = 0
            occupied = 0
            for r, g, b in cell.getdata():
                if abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2]) > COLOUR_GATE:
                    mask.append(True)
                    luminance += (r + g + b) // 3
                    occupied += 1
                else:
                    mask.append(False)
            if occupied < GRID * GRID * MIN_OCCUPANCY:
                continue
            if occupied / (GRID * GRID) < SCORE_FLOOR:
                continue

            looks_white = luminance / occupied > LUMINANCE_GATE
            best = None
            best_score = 0.0
            for name, template in templates.items():
                intersection = sum(
                    1 for i in range(GRID * GRID) if mask[i] and template[i]
                )
                union = sum(
                    1 for i in range(GRID * GRID) if mask[i] or template[i]
                )
                if union == 0:
                    continue
                score = intersection / union
                if looks_white != (name[0] == "w"):
                    score *= 0.25
                if score > best_score:
                    best_score = score
                    best = name
            if best is None or best_score < MIN_SCORE:
                continue

            rank = row if white_on_bottom else 7 - row
            file = col if white_on_bottom else 7 - col
            squares[rank][file] = best[1] if best[0] == "w" else best[1].lower()
            scores.append(best_score)
    return squares, scores


def errors(squares) -> int:
    return sum(
        1
        for rank in range(8)
        for file in range(8)
        if squares[rank][file] != START[rank][file]
    )


def main() -> int:
    templates = load_templates()
    if len(templates) != 12:
        print(f"FAIL: expected 12 templates, got {len(templates)}")
        return 1
    for i, a in enumerate(templates):
        for b in list(templates)[i + 1:]:
            # Colour is decided by luminance, not by the silhouette, so a white
            # and a black copy of the same piece are expected to be identical.
            if a[0] != b[0]:
                continue
            inter = sum(1 for k in range(GRID * GRID) if templates[a][k] and templates[b][k])
            union = sum(1 for k in range(GRID * GRID) if templates[a][k] or templates[b][k])
            if union and inter / union > 0.90:
                print(f"FAIL: same-colour templates {a} and {b} are too similar")
                return 1

    board = find_board(Image.open(SCREENSHOT).convert("RGB"))
    squares, scores = read_board(board, True, templates)
    home = squares[6] + squares[7]
    white_home = sum(1 for ch in home if ch.isupper())
    black_home = sum(1 for ch in home if ch.islower())
    flipped = black_home > white_home
    if flipped:
        squares, scores = read_board(board, False, templates)

    count = errors(squares)
    mean = sum(scores) / len(scores) if scores else 0.0
    print(f"orientation: {'black' if flipped else 'white'} at the bottom")
    print(f"mean match: {mean:.2f} across {len(scores)} occupied cells")
    print("fen:", "/".join("".join(row) for row in squares))
    if count:
        print(f"FAIL: {count} of 64 squares differ from the start position")
        return 1
    print("PASS: 64/64 squares match the start position")
    return 0


if __name__ == "__main__":
    sys.exit(main())
