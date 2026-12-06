#!/usr/bin/env python3
"""Bounded baseline detector evaluation on synthetic fixtures.

Deterministic colour/component detector. No model weights, no training, no
network. Compares one square input resolution per process invocation.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import resource
import statistics
import time
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw

IOU_THRESHOLD = 0.50
BACKGROUND = (24, 32, 38)


def letterbox(image: Image.Image, size: int) -> tuple[Image.Image, float, int, int]:
    scale = min(size / image.width, size / image.height)
    new_w = max(1, round(image.width * scale))
    new_h = max(1, round(image.height * scale))
    resized = image.resize((new_w, new_h), Image.Resampling.BILINEAR)
    canvas = Image.new("RGB", (size, size), BACKGROUND)
    ox = (size - new_w) // 2
    oy = (size - new_h) // 2
    canvas.paste(resized, (ox, oy))
    return canvas, scale, ox, oy


def map_back(box: tuple[float, float, float, float], scale: float, ox: int, oy: int) -> list[float]:
    x0, y0, x1, y1 = box
    return [
        (x0 - ox) / scale,
        (y0 - oy) / scale,
        (x1 - ox) / scale,
        (y1 - oy) / scale,
    ]


def color_mask(image: Image.Image, color: list[int], tolerance: int) -> bytearray:
    data = image.getdata()
    mask = bytearray(len(data))
    r, g, b = color
    tol2 = tolerance * tolerance
    for idx, (pr, pg, pb) in enumerate(data):
        dr, dg, db = pr - r, pg - g, pb - b
        if dr * dr + dg * dg + db * db <= tol2:
            mask[idx] = 1
    return mask


def components(mask: bytearray, width: int, height: int, min_area: int) -> Iterable[tuple[int, int, int, int, int]]:
    visited = bytearray(width * height)
    for start in range(width * height):
        if mask[start] == 0 or visited[start]:
            continue
        stack = [start]
        visited[start] = 1
        min_x = width
        max_x = -1
        min_y = height
        max_y = -1
        area = 0
        while stack:
            idx = stack.pop()
            x = idx % width
            y = idx // width
            area += 1
            if x < min_x:
                min_x = x
            if x > max_x:
                max_x = x
            if y < min_y:
                min_y = y
            if y > max_y:
                max_y = y
            if x > 0:
                n = idx - 1
                if mask[n] and not visited[n]:
                    visited[n] = 1
                    stack.append(n)
            if x < width - 1:
                n = idx + 1
                if mask[n] and not visited[n]:
                    visited[n] = 1
                    stack.append(n)
            if y > 0:
                n = idx - width
                if mask[n] and not visited[n]:
                    visited[n] = 1
                    stack.append(n)
            if y < height - 1:
                n = idx + width
                if mask[n] and not visited[n]:
                    visited[n] = 1
                    stack.append(n)
        if area >= min_area:
            yield min_x, min_y, max_x + 1, max_y + 1, area


def merge_components(
    boxes: list[tuple[int, int, int, int, int]], size: int
) -> list[tuple[int, int, int, int, int]]:
    """Merge vertically stacked same-colour parts (e.g. player head + body)."""
    merged: list[list[int]] = []
    for x0, y0, x1, y1, area in sorted(boxes, key=lambda b: (b[1], b[0])):
        placed = False
        for target in merged:
            tx0, ty0, tx1, ty1, tarea = target
            overlap_x = min(x1, tx1) - max(x0, tx0)
            span_x = max(x1, tx1) - min(x0, tx0)
            gap_y = max(0, max(y0, ty0) - min(y1, ty1))
            if overlap_x > 0 and overlap_x / span_x >= 0.40 and gap_y <= max(6, size * 0.025):
                target[0] = min(tx0, x0)
                target[1] = min(ty0, y0)
                target[2] = max(tx1, x1)
                target[3] = max(ty1, y1)
                target[4] = tarea + area
                placed = True
                break
        if not placed:
            merged.append([x0, y0, x1, y1, area])
    return [tuple(item) for item in merged]  # type: ignore[return-value]


def detect(image: Image.Image, size: int, classes: list[dict], tolerance: int) -> list[dict]:
    square, scale, ox, oy = letterbox(image, size)
    min_area = max(30, int(90 * (size / 320.0) ** 2))
    expected_area = 5000.0 * (scale * scale)
    detections: list[dict] = []
    for cls in classes:
        mask = color_mask(square, cls["fill"], tolerance)
        raw_parts = list(components(mask, size, size, min_area))
        for x0, y0, x1, y1, area in merge_components(raw_parts, size):
            box = map_back((x0, y0, x1, y1), scale, ox, oy)
            confidence = min(0.99, max(0.05, 0.55 + 0.40 * (area / expected_area)))
            detections.append(
                {
                    "label": cls["name"],
                    "bbox": [round(v, 2) for v in box],
                    "confidence": round(confidence, 4),
                }
            )
    detections.sort(key=lambda d: d["confidence"], reverse=True)
    return detections


def iou(a: list[float], b: list[float]) -> float:
    ax0, ay0, ax1, ay1 = a
    bx0, by0, bx1, by1 = b
    ix0, iy0 = max(ax0, bx0), max(ay0, by0)
    ix1, iy1 = min(ax1, bx1), min(ay1, by1)
    if ix1 <= ix0 or iy1 <= iy0:
        return 0.0
    inter = (ix1 - ix0) * (iy1 - iy0)
    union = max(0.0, (ax1 - ax0) * (ay1 - ay0)) + max(0.0, (bx1 - bx0) * (by1 - by0)) - inter
    return 0.0 if union <= 0 else inter / union


def xywh_to_xyxy(box: list[int]) -> list[float]:
    x, y, w, h = box
    return [float(x), float(y), float(x + w), float(y + h)]


def ap_for_class(gt: list[list[float]], dets: list[dict], threshold: float) -> dict:
    matched: set[int] = set()
    ranks: list[int] = []
    for det in dets:
        dbox = [float(v) for v in det["bbox"]]
        best_iou, best_idx = 0.0, -1
        for idx, gbox in enumerate(gt):
            if idx in matched:
                continue
            score = iou(dbox, gbox)
            if score > best_iou:
                best_iou, best_idx = score, idx
        if best_iou >= threshold and best_idx >= 0:
            matched.add(best_idx)
            ranks.append(1)
        else:
            ranks.append(0)

    tp = sum(ranks)
    fp = len(ranks) - tp
    fn = len(gt) - tp
    precision = tp / (tp + fp) if (tp + fp) else 0.0
    recall = tp / len(gt) if gt else 0.0

    ap = 0.0
    cumulative = 0
    prev_recall = 0.0
    for rank, is_tp in enumerate(ranks, start=1):
        if not is_tp:
            continue
        cumulative += 1
        prec = cumulative / rank
        rec = cumulative / len(gt) if gt else 0.0
        ap += prec * (rec - prev_recall)
        prev_recall = rec

    return {
        "gt": len(gt),
        "detections": len(dets),
        "tp": tp,
        "fp": fp,
        "fn": fn,
        "precision": round(precision, 4),
        "recall": round(recall, 4),
        "ap": round(ap, 4),
    }


def draw_visualization(
    image: Image.Image,
    gt: list[dict],
    dets: list[dict],
    classes: list[dict],
    path: Path,
) -> None:
    canvas = image.copy()
    draw = ImageDraw.Draw(canvas)
    color_by_name = {c["name"]: tuple(c["fill"]) for c in classes}

    for obj in gt:
        x, y, w, h = obj["bbox"]
        draw.rectangle([x, y, x + w, y + h], outline=(120, 255, 120), width=2)
        draw.text((x + 2, y - 12), "GT " + obj["label"].replace("Synthetic ", ""), fill=(120, 255, 120))

    for det in dets:
        x0, y0, x1, y1 = [float(v) for v in det["bbox"]]
        color = color_by_name.get(det["label"], (255, 255, 255))
        draw.rectangle([x0, y0, x1, y1], outline=color, width=3)
        text = "DET %s %.2f" % (det["label"].replace("Synthetic ", ""), det["confidence"])
        draw.rectangle([x0, max(0, y0 - 16), x0 + 130, max(14, y0)], fill=(10, 14, 18))
        draw.text((x0 + 3, max(1, y0 - 14)), text, fill=color)

    canvas.save(path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dataset", type=Path, default=Path("fixtures/v1/dataset.json"))
    parser.add_argument("--resolution", type=int, choices=[320, 416], default=320)
    parser.add_argument("--out", type=Path, default=Path("out"))
    parser.add_argument("--iou", type=float, default=IOU_THRESHOLD)
    parser.add_argument("--tolerance", type=int, default=45)
    parser.add_argument("--visualize", action="store_true")
    args = parser.parse_args()

    manifest = json.loads(args.dataset.read_text())
    dataset_sha = hashlib.sha256(args.dataset.read_bytes()).hexdigest()
    dataset_root = args.dataset.parent
    classes = manifest["classes"]
    class_names = [c["name"] for c in classes]
    test_images = [entry for entry in manifest["images"] if entry["split"] == "test"]

    out_dir = args.out
    out_dir.mkdir(parents=True, exist_ok=True)
    vis_dir = out_dir / "visualizations" / str(args.resolution)
    if args.visualize:
        vis_dir.mkdir(parents=True, exist_ok=True)

    per_class = {name: {"gt": [], "dets": []} for name in class_names}
    latencies: list[float] = []
    per_image: list[dict] = []

    for entry in test_images:
        image_path = dataset_root / entry["file"]
        image = Image.open(image_path).convert("RGB")
        start = time.perf_counter()
        dets = detect(image, args.resolution, classes, args.tolerance)
        latencies.append((time.perf_counter() - start) * 1000.0)

        for obj in entry["objects"]:
            per_class[obj["label"]]["gt"].append(xywh_to_xyxy(obj["bbox"]))
        for det in dets:
            per_class[det["label"]]["dets"].append(det)

        per_image.append(
            {
                "id": entry["id"],
                "gt_objects": len(entry["objects"]),
                "detections": len(dets),
            }
        )
        if args.visualize:
            draw_visualization(
                image,
                entry["objects"],
                dets,
                classes,
                vis_dir / (entry["id"] + ".png"),
            )

    metrics = {name: ap_for_class(per_class[name]["gt"], per_class[name]["dets"], args.iou) for name in class_names}
    map_score = statistics.mean([m["ap"] for m in metrics.values()]) if metrics else 0.0
    peak_rss_mib = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0

    result = {
        "dataset_version": manifest["dataset_version"],
        "dataset_sha256": dataset_sha,
        "dataset_seed": manifest["seed"],
        "split": "test",
        "test_images": len(test_images),
        "resolution": args.resolution,
        "iou_threshold": args.iou,
        "color_tolerance": args.tolerance,
        "classes": metrics,
        "map": round(map_score, 4),
        "latency_ms_mean": round(statistics.mean(latencies), 3),
        "latency_ms_p95": round(sorted(latencies)[int(0.95 * (len(latencies) - 1))], 3),
        "process_peak_rss_mib": round(peak_rss_mib, 2),
        "model_size": "not applicable — deterministic colour/component detector, no weights",
        "per_image": per_image,
    }

    result_path = out_dir / f"results_{args.resolution}.json"
    result_path.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
