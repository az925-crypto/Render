package com.ollie.modmenu.live

import kotlin.math.max
import kotlin.math.min

/** Stable on-screen track handed to the overlay. */
data class TrackView(val id: Int, val box: FrameBox)

/**
 * Short-horizon tracker: constant-velocity prediction, greedy IoU association,
 * ID reuse across a small number of missed frames, pruning after a longer gap.
 * Frame-rate independent — velocities are per update, not per second.
 */
class BoxTracker(
    private val maxTracks: Int = 24,
    private val maxMisses: Int = 10,
    private val minHitsToShow: Int = 2
) {

    private class Track(
        val id: Int,
        var box: FrameBox,
        var vx: Float = 0f,
        var vy: Float = 0f,
        var misses: Int = 0,
        var hits: Int = 1
    ) {
        fun predicted(): FrameBox = FrameBox(
            box.left + vx,
            box.top + vy,
            box.right + vx,
            box.bottom + vy,
            box.score
        )
    }

    private val tracks = ArrayList<Track>()
    private var nextId = 1

    @Synchronized
    fun update(detections: List<FrameBox>): List<TrackView> {
        val candidates = ArrayList<Triple<Int, Int, Float>>()
        val predicted = ArrayList<FrameBox>(tracks.size)
        for (track in tracks) predicted.add(track.predicted())

        for (ti in tracks.indices) {
            for (di in detections.indices) {
                val iou = predicted[ti].iou(detections[di])
                if (iou >= ASSOCIATION_IOU) {
                    candidates.add(Triple(ti, di, iou))
                }
            }
        }
        candidates.sortByDescending { it.third }

        val trackUsed = BooleanArray(tracks.size)
        val detectionUsed = BooleanArray(detections.size)
        for ((ti, di, _) in candidates) {
            if (trackUsed[ti] || detectionUsed[di]) continue
            val track = tracks[ti]
            val detection = detections[di]
            val oldCx = (track.box.left + track.box.right) / 2f
            val oldCy = (track.box.top + track.box.bottom) / 2f
            val newCx = (detection.left + detection.right) / 2f
            val newCy = (detection.top + detection.bottom) / 2f
            track.vx = newCx - oldCx
            track.vy = newCy - oldCy
            track.box = detection
            track.misses = 0
            track.hits++
            trackUsed[ti] = true
            detectionUsed[di] = true
        }

        for (ti in tracks.indices) {
            if (trackUsed[ti]) continue
            val track = tracks[ti]
            track.misses++
            track.box = predicted[ti]
            track.vx *= 0.75f
            track.vy *= 0.75f
        }

        for (di in detections.indices) {
            if (detectionUsed[di]) continue
            val detection = detections[di]
            if (detection.score < NEW_TRACK_SCORE) continue
            if (tracks.size >= maxTracks) {
                // Replace the weakest track instead of dropping a good detection.
                val weakest = tracks.indices
                    .filter { tracks[it].misses > 0 }
                    .minByOrNull { tracks[it].hits * 100 - tracks[it].misses } ?: continue
                tracks.removeAt(weakest)
            }
            tracks.add(Track(nextId++, detection))
        }

        tracks.removeAll { it.misses > maxMisses }

        return tracks
            .asSequence()
            .filter { it.hits >= minHitsToShow }
            .sortedBy { it.id }
            .map { TrackView(it.id, it.box) }
            .toList()
    }

    @Synchronized
    fun reset() {
        tracks.clear()
        nextId = 1
    }

    private companion object {
        const val ASSOCIATION_IOU = 0.3f
        const val NEW_TRACK_SCORE = 0.35f
    }
}
