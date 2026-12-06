#!/usr/bin/env python3
"""Minimal deterministic tracker core for Phase 5 simulation.

No model, no game access, no input path. Pure state estimation only.
"""

from __future__ import annotations

from dataclasses import dataclass
from math import hypot


@dataclass
class Detection:
    label: str
    x: float
    y: float
    confidence: float = 1.0


@dataclass
class Track:
    track_id: int
    label: str
    x: float
    y: float
    vx: float = 0.0
    vy: float = 0.0
    missed: int = 0
    unmapped: int = 0
    age: int = 0
    retired_at: int = -1

    def predict(self, dt: float) -> tuple[float, float]:
        return self.x + self.vx * dt, self.y + self.vy * dt


@dataclass
class RetiredTrack:
    track_id: int
    label: str
    x: float
    y: float
    retired_at: int


class Tracker:
    """Nearest-prediction tracker with short-gap identity reuse."""

    def __init__(
        self,
        dt: float = 1.0 / 30.0,
        gate: float = 70.0,
        max_missed: int = 6,
        alpha: float = 0.55,
        reuse_radius: float = 110.0,
        reuse_max_frames: int = 30,
    ) -> None:
        self.dt = dt
        self.gate = gate
        self.max_missed = max_missed
        self.alpha = alpha
        self.reuse_radius = reuse_radius
        self.reuse_max_frames = reuse_max_frames
        self.tracks: dict[int, Track] = {}
        self.retired: list[RetiredTrack] = []
        self.next_id = 1

    def update(self, detections: list[Detection], frame: int) -> list[Track]:
        predictions = {tid: track.predict(self.dt) for tid, track in self.tracks.items()}
        remaining = list(detections)

        for tid in sorted(self.tracks):
            track = self.tracks[tid]
            px, py = predictions[tid]
            best_index = -1
            best_distance = self.gate
            for index, detection in enumerate(remaining):
                if detection.label != track.label:
                    continue
                distance = hypot(detection.x - px, detection.y - py)
                if distance < best_distance:
                    best_distance = distance
                    best_index = index
            if best_index < 0:
                track.missed += 1
                if track.missed > self.max_missed:
                    self._retire(tid, frame)
                continue

            detection = remaining.pop(best_index)
            dx = detection.x - track.x
            dy = detection.y - track.y
            track.x += self.alpha * dx
            track.y += self.alpha * dy
            track.vx = (1.0 - self.alpha) * track.vx + self.alpha * dx / max(self.dt, 1e-6)
            track.vy = (1.0 - self.alpha) * track.vy + self.alpha * dy / max(self.dt, 1e-6)
            track.missed = 0
            track.age += 1

        for detection in remaining:
            reused = self._reuse(detection, frame)
            if reused is None:
                track_id = self.next_id
                self.next_id += 1
                track = Track(track_id, detection.label, detection.x, detection.y)
            else:
                track_id = reused.track_id
                track = Track(track_id, reused.label, detection.x, detection.y)
                self.retired.remove(reused)
            self.tracks[track_id] = track

        return list(self.tracks.values())

    def active(self) -> list[Track]:
        return list(self.tracks.values())

    def apply_mapping(self, mapped_ids: set[int], max_unmapped: int, frame: int) -> None:
        """Retire tracks that stay unmatched to ground truth for too long."""
        for track_id in list(self.tracks):
            if track_id in mapped_ids:
                self.tracks[track_id].unmapped = 0
                continue
            self.tracks[track_id].unmapped += 1
            if self.tracks[track_id].unmapped > max_unmapped:
                self._retire(track_id, frame)

    def _retire(self, track_id: int, frame: int) -> None:
        track = self.tracks.pop(track_id)
        self.retired.append(RetiredTrack(track_id, track.label, track.x, track.y, frame))

    def _reuse(self, detection: Detection, frame: int) -> RetiredTrack | None:
        candidates = [
            retired
            for retired in self.retired
            if retired.label == detection.label
            and 0 <= frame - retired.retired_at <= self.reuse_max_frames
            and hypot(detection.x - retired.x, detection.y - retired.y) <= self.reuse_radius
        ]
        if not candidates:
            return None
        return min(
            candidates,
            key=lambda retired: hypot(detection.x - retired.x, detection.y - retired.y),
        )
