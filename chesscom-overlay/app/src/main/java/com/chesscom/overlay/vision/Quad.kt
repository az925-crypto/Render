package com.chesscom.overlay.vision

import android.graphics.PointF

/**
 * Board quad in screen pixels, ordered top-left, top-right, bottom-right,
 * bottom-left. Bilinear interpolation is enough for the nearly rectangular
 * boards chess.com draws, and it keeps this class free of OpenCV types so the
 * overlay can use it on the main thread cheaply.
 */
data class Quad(
    val x0: Float, val y0: Float,
    val x1: Float, val y1: Float,
    val x2: Float, val y2: Float,
    val x3: Float, val y3: Float
) {
    fun toFloatArray(): FloatArray = floatArrayOf(x0, y0, x1, y1, x2, y2, x3, y3)

    fun width(): Float = (distance(x0, y0, x1, y1) + distance(x3, y3, x2, y2)) / 2f

    fun height(): Float = (distance(x0, y0, x3, y3) + distance(x1, y1, x2, y2)) / 2f

    fun center(): PointF = PointF((x0 + x1 + x2 + x3) / 4f, (y0 + y1 + y2 + y3) / 4f)

    fun centerOf(col: Int, row: Int): PointF {
        val u = (col + 0.5f) / 8f
        val v = (row + 0.5f) / 8f
        val topX = x0 + (x1 - x0) * u
        val topY = y0 + (y1 - y0) * u
        val botX = x3 + (x2 - x3) * u
        val botY = y3 + (y2 - y3) * u
        return PointF(topX + (botX - topX) * v, topY + (botY - topY) * v)
    }

    fun centerOfSquare(square: String, whiteOnBottom: Boolean): PointF? {
        if (square.length < 2) return null
        val file = square[0] - 'a'
        val rank = square[1] - '1'
        if (file !in 0..7 || rank !in 0..7) return null
        val col = if (whiteOnBottom) file else 7 - file
        val row = if (whiteOnBottom) 7 - rank else rank
        return centerOf(col, row)
    }

    private fun distance(ax: Float, ay: Float, bx: Float, by: Float): Float {
        val dx = ax - bx
        val dy = ay - by
        return kotlin.math.sqrt(dx * dx + dy * dy)
    }

    companion object {
        fun fromArray(v: FloatArray): Quad {
            require(v.size == 8)
            return Quad(v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        }

        fun axisAligned(left: Float, top: Float, right: Float, bottom: Float): Quad =
            Quad(left, top, right, top, right, bottom, left, bottom)
    }
}
