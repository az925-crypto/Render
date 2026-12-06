package com.ollie.modmenu.config

/**
 * Immutable view of every persisted prototype setting.
 * Mirrors docs/CONFIGURATION_SCHEMA.md exactly.
 */
data class ConfigSnapshot(
    val configVersion: Int,
    val overlayMode: String,
    val settingsExpanded: Boolean,
    val espBotEnabled: Boolean,
    val espPlayerEnabled: Boolean,
    val autoAimEnabled: Boolean,
    val inferenceSize: Int,
    val confidenceThreshold: Float,
    val overlayAlpha: Float,
    val boxColorBot: Int,
    val boxColorPlayer: Int,
    val showTrackIds: Boolean
) {
    companion object {
        const val MODE_IN_APP = "in_app"
        const val MODE_FLOATING = "floating"

        fun defaults(): ConfigSnapshot = ConfigSnapshot(
            configVersion = 1,
            overlayMode = MODE_IN_APP,
            settingsExpanded = false,
            espBotEnabled = false,
            espPlayerEnabled = false,
            autoAimEnabled = false,
            inferenceSize = 640,
            confidenceThreshold = 0.25f,
            overlayAlpha = 0.85f,
            boxColorBot = 0xFFFF5A5A.toInt(),
            boxColorPlayer = 0xFF5AD1FF.toInt(),
            showTrackIds = true
        )
    }
}
