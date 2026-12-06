#!/usr/bin/env python3
"""Generate a small, deterministic synthetic fixture set for CV research.

No game assets, screenshots, or copyrighted material are used.
Every object is drawn from primitive shapes with a known bounding box.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import random
from pathlib import Path

from PIL import Image, ImageDraw

DATASET_VERSION = "v1"
IMAGE_WIDTH = 640
IMAGE_HEIGHT = 360
CLASSES = [
    {
        "id": 1,
        "name": "Synthetic Bot",
        "short": "bot",
        "fill": [30, 170, 230],
        "outline": [8, 70, 120],
    },
    {
        "id": 2,
        "name": "Synthetic Player",
        "short": "player",
        "fill": [230, 80, 70],
        "outline": [120, 25, 25],
    },
]
BACKGROUND = (24, 32, 38)
SPLITS = {"train": 36, "val": 12, "test": 12}
CELLS = [(c, r) for r in range(2) for c in range(3)]


def cell_rect(cell: tuple[int, int]) -> tuple[int, int, int, int]:
    c, r = cell
    cw = IMAGE_WIDTH // 3
    ch = IMAGE_HEIGHT // 2
    return c * cw, r * ch, (c + 1) * cw, (r + 1) * ch


def draw_bot(draw: ImageDraw.ImageDraw, box: list[int], cls: dict) -> None:
    x, y, w, h = box
    draw.rounded_rectangle(
        [x, y, x + w, y + h],
        radius=8,
        fill=tuple(cls["fill"]),
        outline=tuple(cls["outline"]),
        width=3,
    )
    eye_w = max(6, w // 5)
    draw.rectangle(
        [x + w // 2 - eye_w // 2, y + h // 4, x + w // 2 + eye_w // 2, y + h // 4 + 5],
        fill=(245, 250, 255),
    )


def draw_player(draw: ImageDraw.ImageDraw, box: list[int], cls: dict) -> None:
    x, y, w, h = box
    head_r = max(7, w // 3)
    head_cy = y + head_r + 2
    draw.ellipse(
        [x + w // 2 - head_r, head_cy - head_r, x + w // 2 + head_r, head_cy + head_r],
        fill=tuple(cls["fill"]),
        outline=tuple(cls["outline"]),
        width=2,
    )
    body_top = head_cy + head_r
    draw.rounded_rectangle(
        [x, body_top, x + w, y + h],
        radius=6,
        fill=tuple(cls["fill"]),
        outline=tuple(cls["outline"]),
        width=3,
    )


def make_image(objects: list[dict]) -> Image.Image:
    image = Image.new("RGB", (IMAGE_WIDTH, IMAGE_HEIGHT), BACKGROUND)
    draw = ImageDraw.Draw(image)
    for obj in objects:
        cls = next(c for c in CLASSES if c["name"] == obj["label"])
        if cls["short"] == "bot":
            draw_bot(draw, obj["bbox"], cls)
        else:
            draw_player(draw, obj["bbox"], cls)
    return image


def generate(seed: int, out_dir: Path) -> Path:
    rng = random.Random(seed)
    out_dir.mkdir(parents=True, exist_ok=True)
    for split in SPLITS:
        (out_dir / "images" / split).mkdir(parents=True, exist_ok=True)

    entries: list[dict] = []
    counter = {split: 0 for split in SPLITS}
    image_index = 0

    for split, count in SPLITS.items():
        for _ in range(count):
            image_id = f"{split}_{counter[split]:03d}"
            counter[split] += 1
            n_objects = rng.choice([1, 2, 2, 3])
            cells = rng.sample(CELLS, n_objects)
            objects: list[dict] = []
            for cell in cells:
                cx0, cy0, cx1, cy1 = cell_rect(cell)
                cell_w, cell_h = cx1 - cx0, cy1 - cy0
                label = CLASSES[image_index % 2]["name"] if len(cells) == 1 else rng.choice(CLASSES)["name"]
                cls = next(c for c in CLASSES if c["name"] == label)
                ow = rng.randint(44, 68) if cls["short"] == "bot" else rng.randint(40, 62)
                oh = rng.randint(72, 108) if cls["short"] == "bot" else rng.randint(78, 116)
                jx = rng.randint(20, max(21, cell_w - ow - 20))
                jy = rng.randint(14, max(15, cell_h - oh - 14))
                x = cx0 + jx
                y = cy0 + jy
                bbox = [x, y, ow, oh]
                objects.append({"label": label, "bbox": bbox, "color": cls["fill"]})

            image = make_image(objects)
            rel = f"images/{split}/{image_id}.png"
            image.save(out_dir / rel)

            entries.append(
                {
                    "id": image_id,
                    "split": split,
                    "file": rel,
                    "width": IMAGE_WIDTH,
                    "height": IMAGE_HEIGHT,
                    "objects": objects,
                }
            )
            image_index += 1

    manifest = {
        "dataset_version": DATASET_VERSION,
        "seed": seed,
        "image_size": {"width": IMAGE_WIDTH, "height": IMAGE_HEIGHT},
        "splits": SPLITS,
        "classes": CLASSES,
        "background": list(BACKGROUND),
        "images": entries,
    }
    manifest_path = out_dir / "dataset.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    return manifest_path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed", type=int, default=20261206)
    parser.add_argument("--out", type=Path, default=Path("fixtures/v1"))
    args = parser.parse_args()

    manifest_path = generate(args.seed, args.out)
    digest = hashlib.sha256(manifest_path.read_bytes()).hexdigest()
    print(f"dataset={manifest_path}")
    print(f"sha256={digest}")
    print(f"images={sum(SPLITS.values())} splits={SPLITS}")


if __name__ == "__main__":
    main()
