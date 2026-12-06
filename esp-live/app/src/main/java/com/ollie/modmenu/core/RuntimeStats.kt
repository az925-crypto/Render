package com.ollie.modmenu.core

import com.ollie.modmenu.live.EspState

/** Runtime counters. Deliberately not persisted. */
class RuntimeStats {
    var imageLoads: Int = 0
        private set
    var toggleChanges: Int = 0
        private set

    private val sessionStartNs = System.nanoTime()

    fun recordImageLoad() {
        imageLoads++
    }

    fun recordToggleChange() {
        toggleChanges++
    }

    fun reset() {
        imageLoads = 0
        toggleChanges = 0
    }

    fun sessionSeconds(): Long = (System.nanoTime() - sessionStartNs) / 1_000_000_000L

    fun summary(): String =
        "images $imageLoads | toggles $toggleChanges | ${sessionSeconds()}s · ${EspState.describe()}"
}
