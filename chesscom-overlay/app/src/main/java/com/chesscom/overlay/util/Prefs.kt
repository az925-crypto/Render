package com.chesscom.overlay.util

import android.content.Context

/**
 * All user-tunable state is stored here so the service and activity never
 * disagree about what is selected.
 */
class Prefs(context: Context) {
    private val sp = context.applicationContext
        .getSharedPreferences("chesscom_overlay", Context.MODE_PRIVATE)

    var depth: Int
        get() = sp.getInt(KEY_DEPTH, 14).coerceIn(6, 22)
        set(value) = sp.edit().putInt(KEY_DEPTH, value.coerceIn(6, 22)).apply()

    var opacity: Int
        get() = sp.getInt(KEY_OPACITY, 85).coerceIn(20, 100)
        set(value) = sp.edit().putInt(KEY_OPACITY, value.coerceIn(20, 100)).apply()

    var playerWhite: Boolean
        get() = sp.getBoolean(KEY_WHITE, true)
        set(value) = sp.edit().putBoolean(KEY_WHITE, value).apply()

    var autoAnalyse: Boolean
        get() = sp.getBoolean(KEY_AUTO, true)
        set(value) = sp.edit().putBoolean(KEY_AUTO, value).apply()

    var onlyOnChess: Boolean
        get() = sp.getBoolean(KEY_ONLY_CHESS, true)
        set(value) = sp.edit().putBoolean(KEY_ONLY_CHESS, value).apply()

    fun calibration(): FloatArray? {
        val raw = sp.getString(KEY_CALIBRATION, null) ?: return null
        val parts = raw.split(',')
        if (parts.size != 8) return null
        return try {
            FloatArray(8) { parts[it].toFloat() }
        } catch (_: NumberFormatException) {
            null
        }
    }

    /** Corners ordered TL, TR, BR, BL, normalised to the captured frame. */
    fun saveCalibration(corners: FloatArray) {
        require(corners.size == 8)
        sp.edit().putString(KEY_CALIBRATION, corners.joinToString(",")).apply()
    }

    fun clearCalibration() {
        sp.edit().remove(KEY_CALIBRATION).apply()
    }

    private companion object {
        const val KEY_DEPTH = "depth"
        const val KEY_OPACITY = "opacity"
        const val KEY_WHITE = "white"
        const val KEY_AUTO = "auto"
        const val KEY_ONLY_CHESS = "only_chess"
        const val KEY_CALIBRATION = "calibration"
    }
}
