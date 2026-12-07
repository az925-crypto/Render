package com.ollie.modmenu.live

import java.util.Locale

/** Cross-component runtime telemetry. Written by the service, read by the menu. */
object EspState {
    @Volatile var running: Boolean = false
    @Volatile var fps: Float = 0f
    @Volatile var latencyMs: Int = 0
    @Volatile var targets: Int = 0
    @Volatile var lastError: String? = null

    fun describe(): String {
        if (!running) return lastError?.let { "esp idle · $it" } ?: "esp idle"
        val line = String.format(
            Locale.US,
            "esp %.1f fps · %d targets · %d ms",
            fps,
            targets,
            latencyMs
        )
        val error = lastError
        return if (error.isNullOrBlank()) line else "$line · $error"
    }

    fun reset() {
        running = false
        fps = 0f
        latencyMs = 0
        targets = 0
        lastError = null
    }
}
