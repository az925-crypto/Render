#!/usr/bin/env python3
"""Generate deterministic synthetic trajectory fixtures for tracking research.

Every target position and visibility window is written to tracks.json.
No image, screenshot, or extracted game asset is used.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

DATASET_VERSION = "v1"
FRAMES = 120
DT = 1.0 / 30.0
WIDTH = 640
HEIGHT = 360
LABEL_BOT = "Synthetic Bot"
LABEL_PLAYER = "Synthetic Player"

SEQUENCES = [
    {
        "id": "seq_00",
        "description": "two targets, one short occlusion",
        "targets": [
            {"id": "b0", "label": LABEL_BOT, "x0": 90, "y0": 150, "vx": 70, "vy": 12, "size": 56, "phase": 0.0, "hidden": []},
            {"id": "p0", "label": LABEL_PLAYER, "x0": 520, "y0": 210, "vx": -64, "vy": -10, "size": 52, "phase": 1.1, "hidden": [(45, 58)]},
        ],
    },
    {
        "id": "seq_01",
        "description": "crossing targets, both briefly hidden",
        "targets": [
            {"id": "b1", "label": LABEL_BOT, "x0": 110, "y0": 120, "vx": 95, "vy": 28, "size": 58, "phase": 0.4, "hidden": [(60, 72)]},
            {"id": "p1", "label": LABEL_PLAYER, "x0": 530, "y0": 230, "vx": -95, "vy": -28, "size": 54, "phase": 2.0, "hidden": [(28, 38)]},
        ],
    },
    {
        "id": "seq_02",
        "description": "three targets, staggered disappearances",
        "targets": [
            {"id": "b2", "label": LABEL_BOT, "x0": 80, "y0": 90, "vx": 42, "vy": 55, "size": 48, "phase": 0.2, "hidden": [(20, 32)]},
            {"id": "p2", "label": LABEL_PLAYER, "x0": 320, "y0": 260, "vx": -38, "vy": -52, "size": 50, "phase": 1.7, "hidden": [(55, 70)]},
            {"id": "b3", "label": LABEL_BOT, "x0": 560, "y0": 130, "vx": -50, "vy": 35, "size": 46, "phase": 2.8, "hidden": [(85, 96)]},
        ],
    },
    {
        "id": "seq_03",
        "description": "slow drift with long occlusion",
        "targets": [
            {"id": "p3", "label": LABEL_PLAYER, "x0": 200, "y0": 180, "vx": 34, "vy": -18, "size": 60, "phase": 0.9, "hidden": [(40, 62)]},
            {"id": "b4", "label": LABEL_BOT, "x0": 460, "y0": 200, "vx": -30, "vy": 22, "size": 52, "phase": 2.4, "hidden": []},
        ],
    },
    {
        "id": "seq_04",
        "description": "fast bouncers with two short occlusions",
        "targets": [
            {"id": "p4", "label": LABEL_PLAYER, "x0": 100, "y0": 280, "vx": 125, "vy": -62, "size": 44, "phase": 0.1, "hidden": [(32, 42), (90, 100)]},
            {"id": "b5", "label": LABEL_BOT, "x0": 540, "y0": 80, "vx": -118, "vy": 58, "size": 46, "phase": 1.9, "hidden": [(55, 64)]},
        ],
    },
    {
        "id": "seq_05",
        "description": "three targets, late crossing",
        "targets": [
            {"id": "b6", "label": LABEL_BOT, "x0": 120, "y0": 90, "vx": 70, "vy": 45, "size": 50, "phase": 0.7, "hidden": [(70, 82)]},
            {"id": "p5", "label": LABEL_PLAYER, "x0": 520, "y0": 270, "vx": -70, "vy": -45, "size": 50, "phase": 2.2, "hidden": [(30, 40)]},
            {"id": "p6", "label": LABEL_PLAYER, "x0": 300, "y0": 60, "vx": 18, "vy": 78, "size": 48, "phase": 3.1, "hidden": []},
        ],
    },
]


def reflect(value: float, low: float, high: float) -> float:
    span = high - low
    wrapped = value % (2.0 * span)
    return low + (wrapped if wrapped <= span else 2.0 * span - wrapped)


def position(target: dict, frame: int) -> tuple[float, float]:
    t = frame * DT
    size = target["size"]
    x = target["x0"] + target["vx"] * t + 12.0 * math.sin(t * 1.3 + target["phase"])
    y = target["y0"] + target["vy"] * t + 10.0 * math.cos(t * 1.1 + target["phase"])
    return reflect(x, size, WIDTH - size), reflect(y, size, HEIGHT - size)


def visible(target: dict, frame: int) -> bool:
    return not any(start <= frame < end for start, end in target["hidden"])


def generate(seed: int, out_dir: Path) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    preview_dir = out_dir / "preview"
    preview_dir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "dataset_version": DATASET_VERSION,
        "seed": seed,
        "image_size": {"width": WIDTH, "height": HEIGHT},
        "frames": FRAMES,
        "dt": DT,
        "classes": [LABEL_BOT, LABEL_PLAYER],
        "sequences": [],
    }

    for sequence in SEQUENCES:
        frames = []
        for frame in range(FRAMES):
            states = []
            for target in sequence["targets"]:
                x, y = position(target, frame)
                states.append(
                    {
                        "id": target["id"],
                        "label": target["label"],
                        "x": round(x, 3),
                        "y": round(y, 3),
                        "size": target["size"],
                        "visible": visible(target, frame),
                    }
                )
            frames.append({"frame": frame, "time": round(frame * DT, 4), "targets": states})
        manifest["sequences"].append(
            {
                "id": sequence["id"],
                "description": sequence["description"],
                "frames": frames,
            }
        )

        for preview_frame in (0, FRAMES // 2, FRAMES - 1):
            canvas = Image.new("RGB", (WIDTH, HEIGHT), (24, 32, 38))
            draw = ImageDraw.Draw(canvas)
            for target in sequence["targets"]:
                x, y = position(target, preview_frame)
                size = target["size"]
                color = (30, 170, 230) if target["label"] == LABEL_BOT else (230, 80, 70)
                if not visible(target, preview_frame):
                    color = (90, 90, 90)
                draw.rectangle([x - size / 2, y - size / 2, x + size / 2, y + size / 2], outline=color, width=3)
                draw.text((x - size / 2, y - size / 2 - 14), target["id"], fill=color)
            canvas.save(preview_dir / f"{sequence['id']}_{preview_frame:03d}.png")

    manifest_path = out_dir / "tracks.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    return manifest_path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed", type=int, default=20261207)
    parser.add_argument("--out", type=Path, default=Path("fixtures/v1"))
    args = parser.parse_args()
    manifest_path = generate(args.seed, args.out)
    digest = hashlib.sha256(manifest_path.read_bytes()).hexdigest()
    print(f"tracks={manifest_path}")
    print(f"sha256={digest}")
    print(f"sequences={len(SEQUENCES)} frames={FRAMES} targets={sum(len(s['targets']) for s in SEQUENCES)}")


if __name__ == "__main__":
    main()
