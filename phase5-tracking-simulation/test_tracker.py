#!/usr/bin/env python3
"""Bounded unit tests for the Phase 5 tracker core."""

from __future__ import annotations

import unittest

from tracker_core import Detection, Tracker


class TrackerTest(unittest.TestCase):
    def test_short_gap_reuses_identity(self) -> None:
        tracker = Tracker()
        first = tracker.update([Detection("Synthetic Bot", 100, 100)], 0)[0]
        tracker.update([], 1)
        tracker.update([], 2)
        resumed = tracker.update([Detection("Synthetic Bot", 104, 102)], 3)[0]
        self.assertEqual(first.track_id, resumed.track_id)

    def test_long_gap_creates_new_identity(self) -> None:
        tracker = Tracker(max_missed=1, reuse_max_frames=1)
        first = tracker.update([Detection("Synthetic Bot", 100, 100)], 0)[0]
        tracker.update([], 1)
        tracker.update([], 2)
        tracker.update([], 3)
        resumed = tracker.update([Detection("Synthetic Bot", 100, 100)], 4)[0]
        self.assertNotEqual(first.track_id, resumed.track_id)

    def test_nearest_prediction_keeps_two_tracks_separate(self) -> None:
        tracker = Tracker(gate=30.0)
        left = tracker.update(
            [Detection("Synthetic Bot", 100, 100), Detection("Synthetic Player", 400, 100)],
            0,
        )
        left_ids = {track.label: track.track_id for track in left}
        right = tracker.update(
            [Detection("Synthetic Bot", 105, 101), Detection("Synthetic Player", 396, 102)],
            1,
        )
        right_ids = {track.label: track.track_id for track in right}
        self.assertEqual(left_ids, right_ids)

    def test_label_gate_prevents_wrong_class_association(self) -> None:
        tracker = Tracker(gate=200.0)
        tracker.update([Detection("Synthetic Bot", 100, 100)], 0)
        tracks = tracker.update([Detection("Synthetic Player", 105, 100)], 1)
        self.assertEqual(len(tracks), 2)

    def test_unmapped_track_is_pruned(self) -> None:
        tracker = Tracker()
        track_id = tracker.update([Detection("Synthetic Bot", 100, 100)], 0)[0].track_id
        tracker.apply_mapping(set(), 1, 1)
        tracker.apply_mapping(set(), 1, 2)
        self.assertNotIn(track_id, tracker.tracks)


if __name__ == "__main__":
    unittest.main()
