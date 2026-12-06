package com.ollie.modmenu

import com.ollie.modmenu.live.DetectionMath
import com.ollie.modmenu.live.FrameBox
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class DetectionMathTest {

    @Test
    fun squareFrameMapsWithoutPadding() {
        val box = DetectionMath.mapFromLetterbox(512f, 512f, 256f, 256f, 1024, 1024, 1024)
        assertNotNull(box)
        assertEquals(384f, box.left, 0.01f)
        assertEquals(384f, box.top, 0.01f)
        assertEquals(640f, box.right, 0.01f)
        assertEquals(640f, box.bottom, 0.01f)
    }

    @Test
    fun letterboxPaddingIsRemoved() {
        val box = DetectionMath.mapFromLetterbox(512f, 512f, 100f, 100f, 1024, 1024, 512)
        assertNotNull(box)
        assertEquals(462f, box.left, 0.01f)
        assertEquals(206f, box.top, 0.01f)
        assertEquals(562f, box.right, 0.01f)
        assertEquals(306f, box.bottom, 0.01f)
    }

    @Test
    fun iouOfIdenticalBoxesIsOne() {
        val a = FrameBox(0f, 0f, 10f, 10f, 0.9f)
        val b = FrameBox(0f, 0f, 10f, 10f, 0.8f)
        assertEquals(1f, a.iou(b), 0.0001f)
    }

    @Test
    fun nmsKeepsHighestScoreAndDropsOverlap() {
        val a = FrameBox(0f, 0f, 100f, 100f, 0.9f)
        val b = FrameBox(5f, 5f, 105f, 105f, 0.8f)
        val c = FrameBox(300f, 300f, 400f, 400f, 0.7f)
        val kept = DetectionMath.nms(listOf(b, c, a), 0.45f, 32)
        assertEquals(2, kept.size)
        assertEquals(0.9f, kept[0].score)
        assertTrue(kept.any { it.score == 0.7f })
    }
}
