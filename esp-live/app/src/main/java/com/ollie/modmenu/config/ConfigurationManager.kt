package com.ollie.modmenu.config

import android.content.Context

enum class LoadResult { OK, REPAIRED, RESET_BY_VERSION, FAILED }

/**
 * Only writer of modmenu_prototype_prefs.
 * Invalid values fail closed to schema defaults and are reported via LoadResult.
 */
class ConfigurationManager(context: Context) {

    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private var current: ConfigSnapshot = ConfigSnapshot.defaults()

    var lastLoadResult: LoadResult = LoadResult.OK
        private set

    fun current(): ConfigSnapshot = current

    fun load(): LoadResult {
        var repaired = false
        try {
            val version = readInt(KEY_VERSION, 1).let { result ->
                if (result.second) repaired = true
                result.first
            }
            if (version != 1) {
                resetAll()
                lastLoadResult = LoadResult.RESET_BY_VERSION
                return lastLoadResult
            }

            val mode = readMode().let { result ->
                if (result.second) repaired = true
                result.first
            }
            val settingsExpanded = readBoolean(KEY_SETTINGS_EXPANDED, false).let { r ->
                if (r.second) repaired = true; r.first
            }
            val espBot = readBoolean(KEY_ESP_BOT, false).let { r ->
                if (r.second) repaired = true; r.first
            }
            val espPlayer = readBoolean(KEY_ESP_PLAYER, false).let { r ->
                if (r.second) repaired = true; r.first
            }
            val autoAim = readBoolean(KEY_AUTO_AIM, false).let { r ->
                if (r.second) repaired = true; r.first
            }
            val inference = readChoiceInt(KEY_INFERENCE, 640, intArrayOf(512, 640, 768, 1024), 640).let { r ->
                if (r.second) repaired = true; r.first
            }
            val confidence = readRangedFloat(KEY_CONFIDENCE, 0.25f, 0.05f, 0.90f, 0.05f).let { r ->
                if (r.second) repaired = true; r.first
            }
            val alpha = readRangedFloat(KEY_ALPHA, 0.85f, 0.15f, 1.00f, 0.05f).let { r ->
                if (r.second) repaired = true; r.first
            }
            val botColor = readColor(KEY_BOT_COLOR, 0xFFFF5A5A.toInt()).let { r ->
                if (r.second) repaired = true; r.first
            }
            val playerColor = readColor(KEY_PLAYER_COLOR, 0xFF5AD1FF.toInt()).let { r ->
                if (r.second) repaired = true; r.first
            }
            val trackIds = readBoolean(KEY_TRACK_IDS, true).let { r ->
                if (r.second) repaired = true; r.first
            }

            current = ConfigSnapshot(
                version, mode, settingsExpanded, espBot, espPlayer, autoAim,
                inference, confidence, alpha, botColor, playerColor, trackIds
            )
            if (repaired) writeAll()
            lastLoadResult = if (repaired) LoadResult.REPAIRED else LoadResult.OK
        } catch (e: Exception) {
            current = ConfigSnapshot.defaults()
            runCatching { writeAll() }
            lastLoadResult = LoadResult.FAILED
        }
        return lastLoadResult
    }

    /** Commit one key. Returns false if the value was rejected or the write failed. */
    fun commit(key: String, value: Any): Boolean {
        return try {
            when (key) {
                KEY_MODE -> {
                    val mode = value as? String ?: return false
                    if (mode != ConfigSnapshot.MODE_IN_APP && mode != ConfigSnapshot.MODE_FLOATING) return false
                }
                KEY_SETTINGS_EXPANDED -> if (value !is Boolean) return false
                KEY_ESP_BOT -> if (value !is Boolean) return false
                KEY_ESP_PLAYER -> if (value !is Boolean) return false
                KEY_AUTO_AIM -> if (value !is Boolean) return false
                KEY_INFERENCE -> {
                    val size = value as? Int ?: return false
                    if (size != 512 && size != 640 && size != 768 && size != 1024) return false
                }
                KEY_CONFIDENCE -> if (value !is Float) return false
                KEY_ALPHA -> if (value !is Float) return false
                KEY_BOT_COLOR, KEY_PLAYER_COLOR -> if (value !is Int) return false
                KEY_TRACK_IDS -> if (value !is Boolean) return false
                else -> return false
            }

            updateInMemory(key, value)
            writeKey(key, value)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** All writes use commit(), so there are no pending edits to flush. */
    fun flush() {
        // Intentionally empty. Kept for lifecycle symmetry with the specification.
    }

    fun resetAll(): Boolean {
        current = ConfigSnapshot.defaults()
        return try {
            writeAll()
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun updateInMemory(key: String, value: Any) {
        current = when (key) {
            KEY_MODE -> current.copy(overlayMode = value as String)
            KEY_SETTINGS_EXPANDED -> current.copy(settingsExpanded = value as Boolean)
            KEY_ESP_BOT -> current.copy(espBotEnabled = value as Boolean)
            KEY_ESP_PLAYER -> current.copy(espPlayerEnabled = value as Boolean)
            KEY_AUTO_AIM -> current.copy(autoAimEnabled = value as Boolean)
            KEY_INFERENCE -> current.copy(inferenceSize = value as Int)
            KEY_CONFIDENCE -> current.copy(confidenceThreshold = clampSnap(value as Float, 0.05f, 0.90f, 0.05f))
            KEY_ALPHA -> current.copy(overlayAlpha = clampSnap(value as Float, 0.15f, 1.00f, 0.05f))
            KEY_BOT_COLOR -> current.copy(boxColorBot = value as Int)
            KEY_PLAYER_COLOR -> current.copy(boxColorPlayer = value as Int)
            KEY_TRACK_IDS -> current.copy(showTrackIds = value as Boolean)
            else -> current
        }
    }

    private fun writeKey(key: String, value: Any) {
        val editor = prefs.edit()
        when (key) {
            KEY_MODE -> editor.putString(key, value as String)
            KEY_SETTINGS_EXPANDED -> editor.putBoolean(key, value as Boolean)
            KEY_ESP_BOT -> editor.putBoolean(key, value as Boolean)
            KEY_ESP_PLAYER -> editor.putBoolean(key, value as Boolean)
            KEY_AUTO_AIM -> editor.putBoolean(key, value as Boolean)
            KEY_INFERENCE -> editor.putInt(key, value as Int)
            KEY_CONFIDENCE -> editor.putFloat(key, updateInMemoryFloat(key, value))
            KEY_ALPHA -> editor.putFloat(key, updateInMemoryFloat(key, value))
            KEY_BOT_COLOR -> editor.putInt(key, value as Int)
            KEY_PLAYER_COLOR -> editor.putInt(key, value as Int)
            KEY_TRACK_IDS -> editor.putBoolean(key, value as Boolean)
        }
        editor.commit()
    }

    private fun updateInMemoryFloat(key: String, value: Any): Float {
        return if (key == KEY_CONFIDENCE) clampSnap(value as Float, 0.05f, 0.90f, 0.05f)
        else clampSnap(value as Float, 0.15f, 1.00f, 0.05f)
    }

    private fun writeAll() {
        val s = current
        prefs.edit()
            .putInt(KEY_VERSION, 1)
            .putString(KEY_MODE, s.overlayMode)
            .putBoolean(KEY_SETTINGS_EXPANDED, s.settingsExpanded)
            .putBoolean(KEY_ESP_BOT, s.espBotEnabled)
            .putBoolean(KEY_ESP_PLAYER, s.espPlayerEnabled)
            .putBoolean(KEY_AUTO_AIM, s.autoAimEnabled)
            .putInt(KEY_INFERENCE, s.inferenceSize)
            .putFloat(KEY_CONFIDENCE, s.confidenceThreshold)
            .putFloat(KEY_ALPHA, s.overlayAlpha)
            .putInt(KEY_BOT_COLOR, s.boxColorBot)
            .putInt(KEY_PLAYER_COLOR, s.boxColorPlayer)
            .putBoolean(KEY_TRACK_IDS, s.showTrackIds)
            .commit()
    }

    private fun readBoolean(key: String, default: Boolean): Pair<Boolean, Boolean> {
        return try {
            if (!prefs.contains(key)) Pair(default, false)
            else Pair(prefs.getBoolean(key, default), false)
        } catch (e: Exception) {
            Pair(default, true)
        }
    }

    private fun readInt(key: String, default: Int): Pair<Int, Boolean> {
        return try {
            if (!prefs.contains(key)) Pair(default, false)
            else Pair(prefs.getInt(key, default), false)
        } catch (e: Exception) {
            Pair(default, true)
        }
    }

    private fun readMode(): Pair<String, Boolean> {
        return try {
            if (!prefs.contains(KEY_MODE)) Pair(ConfigSnapshot.MODE_IN_APP, false)
            else {
                val raw = prefs.getString(KEY_MODE, ConfigSnapshot.MODE_IN_APP)
                if (raw == ConfigSnapshot.MODE_IN_APP || raw == ConfigSnapshot.MODE_FLOATING)
                    Pair(raw, false)
                else
                    Pair(ConfigSnapshot.MODE_IN_APP, true)
            }
        } catch (e: Exception) {
            Pair(ConfigSnapshot.MODE_IN_APP, true)
        }
    }

    private fun readChoiceInt(key: String, default: Int, allowed: IntArray, fallback: Int): Pair<Int, Boolean> {
        val raw = readInt(key, default)
        if (raw.second) return Pair(fallback, true)
        return if (allowed.contains(raw.first)) Pair(raw.first, false) else Pair(fallback, true)
    }

    private fun readRangedFloat(key: String, default: Float, min: Float, max: Float, step: Float): Pair<Float, Boolean> {
        return try {
            if (!prefs.contains(key)) return Pair(default, false)
            val raw = prefs.getFloat(key, default)
            if (java.lang.Float.isNaN(raw)) return Pair(default, true)
            if (raw < min || raw > max) return Pair(default, true)
            val snapped = clampSnap(raw, min, max, step)
            Pair(snapped, snapped != raw)
        } catch (e: Exception) {
            Pair(default, true)
        }
    }

    private fun readColor(key: String, default: Int): Pair<Int, Boolean> {
        val raw = readInt(key, default)
        if (raw.second) return Pair(default, true)
        return if ((raw.first ushr 24) == 0xFF) Pair(raw.first, false) else Pair(default, true)
    }

    private fun clampSnap(value: Float, min: Float, max: Float, step: Float): Float {
        val clamped = value.coerceIn(min, max)
        val steps = java.lang.Math.round((clamped - min) / step).toFloat()
        return (min + steps * step).coerceIn(min, max)
    }

    companion object {
        const val PREFS_NAME = "modmenu_prototype_prefs"

        const val KEY_VERSION = "config_version"
        const val KEY_MODE = "overlay_mode"
        const val KEY_SETTINGS_EXPANDED = "settings_expanded"
        const val KEY_ESP_BOT = "esp_bot_enabled"
        const val KEY_ESP_PLAYER = "esp_player_enabled"
        const val KEY_AUTO_AIM = "auto_aim_enabled"
        const val KEY_INFERENCE = "inference_size"
        const val KEY_CONFIDENCE = "confidence_threshold"
        const val KEY_ALPHA = "overlay_alpha"
        const val KEY_BOT_COLOR = "box_color_bot"
        const val KEY_PLAYER_COLOR = "box_color_player"
        const val KEY_TRACK_IDS = "show_track_ids"
    }
}
