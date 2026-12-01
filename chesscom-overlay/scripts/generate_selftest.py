#!/usr/bin/env python3
"""Build cv/selftest_board.png: a synthetic chess.com-style screenshot.

The image is generated from this project's own piece silhouettes, not from
chess.com assets. The overlay's self-test reads it and must reconstruct the
starting position.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
PIECES = ROOT / "cv" / "pieces"
OUT = ROOT / "cv" / "selftest_board.png"

W, H = 1080, 1920
BOARD = 1080
TOP = 420
SQUARE = BOARD // 8
LIGHT = (235, 236, 208)
DARK = (119, 149, 86)
INK = (238, 242, 245)
UI = (30, 32, 36)
ACCENT = (91, 214, 140)

PIECE = int(SQUARE * 0.82)  # chess.com keeps a small margin around glyphs

def tinted(sym: str) -> Image.Image:
    src = Image.open(PIECES / f"{sym}.png").convert("RGBA").resize((PIECE, PIECE), Image.LANCZOS)
    alpha = src.getchannel("A")
    color = (250, 250, 250) if sym[0] == "w" else (49, 46, 43)
    flat = Image.new("RGBA", src.size, color + (0,))
    flat.putalpha(alpha)
    return flat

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

img = Image.new("RGB", (W, H), UI)
d = ImageDraw.Draw(img)
d.rectangle((0, 0, W, TOP - 20), fill=(24, 26, 30))
d.rectangle((0, TOP + BOARD + 20, W, H), fill=(24, 26, 30))
d.text((36, 90), "Chess.com", fill=INK)
d.text((36, 150), "Live game  ·  rapid 10+0", fill=(150, 162, 174))

for r in range(8):
    for c in range(8):
        x = c * SQUARE
        y = TOP + r * SQUARE
        d.rectangle((x, y, x + SQUARE, y + SQUARE), fill=LIGHT if (r + c) % 2 == 0 else DARK)
        sym = START[r][c]
        if sym != ".":
            name = ("w" if sym.isupper() else "b") + sym.upper()
            piece = tinted(name)
            offset = (SQUARE - PIECE) // 2
            img.paste(piece, (x + offset, y + offset), piece)

d.rectangle((0, TOP, W, TOP + BOARD), outline=(20, 22, 25), width=4)
d.rounded_rectangle((36, TOP + BOARD + 60, 330, TOP + BOARD + 140), radius=18, fill=(38, 41, 46))
d.rounded_rectangle((380, TOP + BOARD + 60, 700, TOP + BOARD + 140), radius=18, fill=(38, 41, 46))
d.text((60, TOP + BOARD + 88), "You  ·  10:00", fill=INK)
d.text((404, TOP + BOARD + 88), "Opponent  ·  10:00", fill=INK)
d.rounded_rectangle((W - 150, TOP + BOARD + 70, W - 40, TOP + BOARD + 130), radius=16, fill=(38, 41, 46))
d.text((W - 126, TOP + BOARD + 86), "Draw", fill=ACCENT)

img.save(OUT)
print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")
