package com.ollie.modmenu

import com.ollie.modmenu.live.BoxTracker
import com.ollie.modmenu.live.FrameBox
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class BoxTrackerTest {

    @Test
    fun trackAppearsOnSecondHitAndKeepsItsId() {
        val tracker = BoxTracker()
        val first = FrameBox(100f, 100f, 200f, 300f, 0.9f)
        assertTrue(tracker.update(listOf(first)).isEmpty())

        val second = FrameBox(110f, 105f, 210f, 305f, 0.9f)
        val shown = tracker.update(listOf(second))
        assertEquals(1, shown.size)
        val id = shown[0].id

        val third = FrameBox(120f, 110f, 220f, 310f, 0.9f)
        assertEquals(id, tracker.update(listOf(third)).single().id)
    }

    @Test
    fun lostTrackIsPrunedAfterTheMissBudget() {
        val tracker = BoxTracker(maxMisses = 2)
        val box = FrameBox(0f, 0f, 100f, 100f, 0.9f)
        tracker.update(listOf(box))
        tracker.update(listOf(box))

        repeat(3) { tracker.update(emptyList()) }
        assertTrue(tracker.update(emptyList()).isEmpty())
    }

    @Test
    fun resetForgetsExistingTracks() {
        val tracker = BoxTracker()
        val box = FrameBox(0f, 0f, 100f, 100f, 0.9f)
        tracker.update(listOf(box))
        assertEquals(1, tracker.update(listOf(box)).size)

        tracker.reset()
        assertTrue(tracker.update(listOf(box)).isEmpty())
    }
}
