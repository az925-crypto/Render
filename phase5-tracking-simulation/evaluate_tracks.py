#!/usr/bin/env python3
"""Evaluate the deterministic tracker on synthetic trajectory fixtures."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import random
import resource
import statistics
import time
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw

from tracker_core import Detection, Tracker

CLASS_COLORS = {
    "Synthetic Bot": (30, 170, 230),
    "Synthetic Player": (230, 80, 70),
}


def simulate_detections(
    frame: dict[str, Any],
    rng: random.Random,
    dropout: float,
    false_positive_prob: float,
    jitter: float,
    swap_prob: float,
) -> list[Detection]:
    targets = frame["targets"]
    visible = [target for target in targets if target["visible"]]
    detections: list[Detection] = []

    for target in visible:
        if rng.random() < dropout:
            continue
        label = target["label"]
        x = target["x"] + rng.gauss(0.0, jitter)
        y = target["y"] + rng.gauss(0.0, jitter)
        near = [
            other
            for other in visible
            if other["id"] != target["id"]
            and math.hypot(other["x"] - target["x"], other["y"] - target["y"]) < 55.0
        ]
        if near and rng.random() < swap_prob:
            label = near[0]["label"]
        detections.append(Detection(label, x, y, 0.70 + rng.random() * 0.29))

    if visible and rng.random() < false_positive_prob:
        detections.append(
            Detection(rng.choice(list(CLASS_COLORS)), rng.random() * 640.0, rng.random() * 360.0, 0.55)
        )
    return detections


def map_tracks(
    tracks: list[Any],
    visible_targets: list[dict[str, Any]],
    radius: float,
) -> tuple[dict[int, str], dict[int, float]]:
    used: set[str] = set()
    mapping: dict[int, str] = {}
    errors: dict[int, float] = {}
    for track in sorted(tracks, key=lambda item: item.track_id):
        best_id = ""
        best_error = radius
        for target in visible_targets:
            if target["id"] in used or target["label"] != track.label:
                continue
            error = math.hypot(track.x - target["x"], track.y - target["y"])
            if error < best_error:
                best_error = error
                best_id = target["id"]
        if best_id:
            used.add(best_id)
            mapping[track.track_id] = best_id
            errors[track.track_id] = best_error
    return mapping, errors


def evaluate_sequence(
    sequence: dict[str, Any],
    seed: int,
    args: argparse.Namespace,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    rng = random.Random(seed)
    tracker = Tracker(
        dt=args.dt,
        gate=args.gate,
        max_missed=args.max_missed,
        alpha=args.alpha,
        reuse_radius=args.reuse_radius,
        reuse_max_frames=args.reuse_max_frames,
    )

    previous_mapping: dict[int, str] = {}
    id_switches = 0
    matched_frames = 0
    missed_frames = 0
    false_tracks = 0
    centroid_errors: list[float] = []
    latencies: list[float] = []
    history: list[dict[str, Any]] = []
    target_ids = [target["id"] for target in sequence["frames"][0]["targets"]]
    visible_map: dict[str, list[bool]] = {target_id: [] for target_id in target_ids}
    mapped_visible: dict[str, list[bool]] = {target_id: [] for target_id in target_ids}
    track_paths: dict[int, list[tuple[float, float]]] = {}

    for frame in sequence["frames"]:
        start = time.perf_counter()
        detections = simulate_detections(
            frame, rng, args.dropout, args.false_positive, args.jitter, args.swap
        )
        tracks = tracker.update(detections, frame["frame"])
        visible_targets = [target for target in frame["targets"] if target["visible"]]
        mapping, errors = map_tracks(tracks, visible_targets, args.match_radius)
        latencies.append((time.perf_counter() - start) * 1000.0)

        for target in frame["targets"]:
            visible_map[target["id"]].append(target["visible"])
        for target_id in target_ids:
            mapped_visible[target_id].append(target_id in mapping.values())

        matched_frames += len(mapping)
        missed_frames += len(visible_targets) - len(mapping)
        mapped_track_ids = set(mapping)
        false_tracks += sum(1 for track in tracks if track.track_id not in mapped_track_ids)
        tracker.apply_mapping(mapped_track_ids, args.max_unmapped, frame["frame"])
        centroid_errors.extend(errors.values())

        for track_id, target_id in mapping.items():
            if track_id in previous_mapping and previous_mapping[track_id] != target_id:
                id_switches += 1
            previous_mapping[track_id] = target_id

        for track in tracks:
            track_paths.setdefault(track.track_id, []).append((track.x, track.y))

        history.append(
            {
                "frame": frame["frame"],
                "detections": [
                    {"label": d.label, "x": d.x, "y": d.y, "confidence": d.confidence}
                    for d in detections
                ],
                "tracks": [
                    {
                        "id": t.track_id,
                        "label": t.label,
                        "x": t.x,
                        "y": t.y,
                        "missed": t.missed,
                    }
                    for t in tracks
                ],
                "mapping": {str(k): v for k, v in mapping.items()},
                "visible_targets": visible_targets,
            }
        )

    total_visible = sum(sum(visible_map[target_id]) for target_id in target_ids)
    reacquisition_delays: list[int] = []
    fragmentation = 0
    for target_id in target_ids:
        states = visible_map[target_id]
        mapped_states = mapped_visible[target_id]
        for index in range(1, len(states)):
            if not states[index - 1] and states[index]:
                found = next(
                    (offset for offset in range(0, len(states) - index) if mapped_states[index + offset]),
                    None,
                )
                if found is not None:
                    reacquisition_delays.append(found)
                else:
                    reacquisition_delays.append(-1)
        lost = False
        for index in range(len(states)):
            if not states[index]:
                continue
            if mapped_states[index]:
                if lost:
                    fragmentation += 1
                    lost = False
            else:
                lost = True

    valid_reacquisition = [delay for delay in reacquisition_delays if delay >= 0]
    metrics = {
        "frames": len(sequence["frames"]),
        "targets": len(target_ids),
        "visible_frames": total_visible,
        "matched_frames": matched_frames,
        "stability": round(matched_frames / total_visible, 4) if total_visible else 0.0,
        "missed_detections": missed_frames,
        "false_tracks": false_tracks,
        "id_switches": id_switches,
        "fragmentation": fragmentation,
        "reacquisition_events": len(reacquisition_delays),
        "reacquisition_never": len(reacquisition_delays) - len(valid_reacquisition),
        "reacquisition_mean_frames": round(statistics.mean(valid_reacquisition), 3) if valid_reacquisition else None,
        "reacquisition_max_frames": max(valid_reacquisition) if valid_reacquisition else None,
        "centroid_error_mean_px": round(statistics.mean(centroid_errors), 3) if centroid_errors else None,
        "latency_ms_mean": round(statistics.mean(latencies), 4),
        "latency_ms_p95": round(sorted(latencies)[int(0.95 * (len(latencies) - 1))], 4),
    }
    return metrics, history


def draw_trajectory(sequence: dict[str, Any], history: list[dict[str, Any]], path: Path) -> None:
    canvas = Image.new("RGB", (640, 360), (18, 24, 30))
    draw = ImageDraw.Draw(canvas)
    targets = sequence["frames"][0]["targets"]

    for target in targets:
        points: list[tuple[float, float]] = []
        for frame in sequence["frames"]:
            state = next(item for item in frame["targets"] if item["id"] == target["id"])
            if state["visible"]:
                points.append((state["x"], state["y"]))
        color = CLASS_COLORS.get(target["label"], (120, 255, 120))
        for point in points:
            draw.ellipse([point[0] - 2, point[1] - 2, point[0] + 2, point[1] + 2], fill=color)

    track_points: dict[int, list[tuple[float, float]]] = {}
    for frame in history:
        for track in frame["tracks"]:
            track_points.setdefault(track["id"], []).append((track["x"], track["y"]))
    for points in track_points.values():
        for index in range(1, len(points)):
            draw.line([points[index - 1], points[index]], fill=(255, 205, 80), width=1)

    draw.text((8, 8), f"{sequence['id']}  GT dots / tracked lines", fill=(255, 255, 255))
    canvas.save(path)


def draw_snapshot(
    sequence_id: str,
    frame: dict[str, Any],
    path: Path,
) -> None:
    canvas = Image.new("RGB", (640, 360), (24, 32, 38))
    draw = ImageDraw.Draw(canvas)

    for target in frame["visible_targets"]:
        size = target["size"]
        color = (120, 255, 120)
        draw.rectangle(
            [target["x"] - size / 2, target["y"] - size / 2, target["x"] + size / 2, target["y"] + size / 2],
            outline=color,
            width=2,
        )
        draw.text((target["x"] - size / 2, target["y"] - size / 2 - 14), "GT " + target["id"], fill=color)

    for detection in frame["detections"]:
        draw.ellipse(
            [detection["x"] - 3, detection["y"] - 3, detection["x"] + 3, detection["y"] + 3],
            outline=(255, 255, 255),
            width=1,
        )

    for track in frame["tracks"]:
        color = CLASS_COLORS.get(track["label"], (255, 205, 80))
        size = 28
        draw.rectangle(
            [track["x"] - size / 2, track["y"] - size / 2, track["x"] + size / 2, track["y"] + size / 2],
            outline=color,
            width=3,
        )
        draw.text(
            (track["x"] - size / 2, track["y"] - size / 2 - 14),
            f"#{track['id']} {track['label'].replace('Synthetic ', '')}",
            fill=color,
        )

    draw.text((8, 8), f"{sequence_id} frame {frame['frame']}", fill=(255, 255, 255))
    canvas.save(path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tracks", type=Path, default=Path("fixtures/v1/tracks.json"))
    parser.add_argument("--out", type=Path, default=Path("out"))
    parser.add_argument("--seed", type=int, default=20261207)
    parser.add_argument("--dt", type=float, default=1.0 / 30.0)
    parser.add_argument("--gate", type=float, default=70.0)
    parser.add_argument("--max-missed", type=int, default=6)
    parser.add_argument("--max-unmapped", type=int, default=3)
    parser.add_argument("--alpha", type=float, default=0.55)
    parser.add_argument("--reuse-radius", type=float, default=110.0)
    parser.add_argument("--reuse-max-frames", type=int, default=30)
    parser.add_argument("--dropout", type=float, default=0.04)
    parser.add_argument("--false-positive", type=float, default=0.02)
    parser.add_argument("--jitter", type=float, default=4.0)
    parser.add_argument("--swap", type=float, default=0.25)
    parser.add_argument("--match-radius", type=float, default=40.0)
    args = parser.parse_args()

    manifest = json.loads(args.tracks.read_text())
    tracks_sha = hashlib.sha256(args.tracks.read_bytes()).hexdigest()
    args.out.mkdir(parents=True, exist_ok=True)
    visualization_root = args.out / "visualizations"
    visualization_root.mkdir(parents=True, exist_ok=True)

    sequence_metrics: dict[str, Any] = {}
    histories: dict[str, list[dict[str, Any]]] = {}
    for sequence in manifest["sequences"]:
        metrics, history = evaluate_sequence(sequence, args.seed, args)
        sequence_metrics[sequence["id"]] = metrics
        histories[sequence["id"]] = history

        sequence_dir = visualization_root / sequence["id"]
        sequence_dir.mkdir(parents=True, exist_ok=True)
        draw_trajectory(sequence, history, sequence_dir / "trajectory.png")
        for index in (manifest["frames"] // 2, manifest["frames"] - 1):
            draw_snapshot(sequence["id"], history[index], sequence_dir / f"frame_{index:03d}.png")

    overall = {
        "stability": round(statistics.mean([m["stability"] for m in sequence_metrics.values()]), 4),
        "id_switches": sum(m["id_switches"] for m in sequence_metrics.values()),
        "fragmentation": sum(m["fragmentation"] for m in sequence_metrics.values()),
        "missed_detections": sum(m["missed_detections"] for m in sequence_metrics.values()),
        "false_tracks": sum(m["false_tracks"] for m in sequence_metrics.values()),
        "reacquisition_events": sum(m["reacquisition_events"] for m in sequence_metrics.values()),
        "reacquisition_mean_frames": round(
            statistics.mean(
                [m["reacquisition_mean_frames"] for m in sequence_metrics.values() if m["reacquisition_mean_frames"] is not None]
            ),
            3,
        ),
        "latency_ms_mean": round(statistics.mean([m["latency_ms_mean"] for m in sequence_metrics.values()]), 4),
        "latency_ms_p95": round(statistics.mean([m["latency_ms_p95"] for m in sequence_metrics.values()]), 4),
        "centroid_error_mean_px": round(
            statistics.mean(
                [m["centroid_error_mean_px"] for m in sequence_metrics.values() if m["centroid_error_mean_px"] is not None]
            ),
            3,
        ),
        "process_peak_rss_mib": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0, 2),
    }

    result = {
        "dataset_version": manifest["dataset_version"],
        "tracks_sha256": tracks_sha,
        "seed": args.seed,
        "config": {
            "gate": args.gate,
            "max_missed": args.max_missed,
            "max_unmapped": args.max_unmapped,
            "alpha": args.alpha,
            "reuse_radius": args.reuse_radius,
            "reuse_max_frames": args.reuse_max_frames,
            "dropout": args.dropout,
            "false_positive": args.false_positive,
            "jitter": args.jitter,
            "swap": args.swap,
            "match_radius": args.match_radius,
        },
        "sequences": sequence_metrics,
        "overall": overall,
        "model_size": "not applicable — deterministic tracker, no weights",
    }
    result_path = args.out / "results.json"
    result_path.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
