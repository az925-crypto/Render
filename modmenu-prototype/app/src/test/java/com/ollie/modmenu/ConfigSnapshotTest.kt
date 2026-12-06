package com.ollie.modmenu

import com.ollie.modmenu.config.ConfigSnapshot
import com.ollie.modmenu.core.RuntimeStats
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class ConfigSnapshotTest {

    @Test
    fun featureTogglesDefaultOff() {
        val s = ConfigSnapshot.defaults()
        assertFalse(s.espBotEnabled)
        assertFalse(s.espPlayerEnabled)
        assertFalse(s.autoAimEnabled)
    }

    @Test
    fun defaultsMatchPhase2Schema() {
        val s = ConfigSnapshot.defaults()
        assertEquals(1, s.configVersion)
        assertEquals(ConfigSnapshot.MODE_IN_APP, s.overlayMode)
        assertFalse(s.settingsExpanded)
        assertEquals(320, s.inferenceSize)
        assertEquals(0.25f, s.confidenceThreshold)
        assertEquals(0.85f, s.overlayAlpha)
        assertEquals(0xFFFF5A5A.toInt(), s.boxColorBot)
        assertEquals(0xFF5AD1FF.toInt(), s.boxColorPlayer)
        assertTrue(s.showTrackIds)
    }

    @Test
    fun runtimeStatsReset() {
        val stats = RuntimeStats()
        stats.recordImageLoad()
        stats.recordToggleChange()
        stats.reset()
        assertEquals(0, stats.imageLoads)
        assertEquals(0, stats.toggleChanges)
    }
}
