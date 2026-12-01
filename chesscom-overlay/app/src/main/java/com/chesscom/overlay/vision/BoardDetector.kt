package com.chesscom.overlay.vision

import android.content.Context
import android.graphics.Bitmap
import org.opencv.android.Utils
import org.opencv.core.Core
import org.opencv.core.Mat
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Rect
import org.opencv.core.Scalar
import org.opencv.core.Size
import org.opencv.imgproc.Imgproc
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Finds the board, removes perspective, and hands a square 512x512 board to
 * [PieceClassifier].
 *
 * Two sources of geometry:
 *  1. manual corners from the calibration overlay (normalised 0..1), used
 *     whenever the player has calibrated;
 *  2. automatic palette segmentation, which covers the stock chess.com
 *     themes and falls back to the largest square contour.
 */
class BoardDetector(context: Context) {

    data class Palette(val name: String, val light: Int, val dark: Int)

    data class Detection(
        val squares: CharArray,
        val fen: String,
        val quad: Quad,
        val whiteOnBottom: Boolean,
        val confidence: Float,
        val palette: Palette
    )

    private val classifier = PieceClassifier(context.applicationContext)

    fun isReady(): Boolean = classifier.isReady()

    fun detect(bitmap: Bitmap, manualCorners: FloatArray?, sideToMove: Char): Detection? {
        if (bitmap.width < 160 || bitmap.height < 160) return null

        return try {
            val geometry = manualCorners?.let { calibratedQuad(bitmap, it) }
                ?: autoQuad(bitmap)
                ?: return null

            val warped = warp(bitmap, geometry) ?: return null
            val palette = pickPalette(warped)
            var whiteOnBottom = true
            var read = classifier.read(warped, SQUARE, whiteOnBottom)
            // With White at the bottom, ranks 1-2 are indices 48..63. A board
            // showing Black there is flipped; total piece counts cancel out.
            var whiteHome = 0
            var blackHome = 0
            for (i in 48 until 64) {
                when (read.squares[i]) {
                    in 'A'..'Z' -> whiteHome++
                    in 'a'..'z' -> blackHome++
                }
            }
            if (blackHome > whiteHome) {
                val flipped = classifier.read(warped, SQUARE, false)
                whiteOnBottom = false
                read = flipped
            }
            warped.recycle()

            if (read.squares.all { it == '.' }) return null
            Detection(
                squares = read.squares,
                fen = Fen.build(read.squares, sideToMove),
                quad = geometry,
                whiteOnBottom = whiteOnBottom,
                confidence = read.confidence,
                palette = palette
            )
        } catch (_: Exception) {
            null
        }
    }

    // ------------------------------------------------------------- geometry

    private fun calibratedQuad(bitmap: Bitmap, corners: FloatArray): Quad? {
        if (corners.size != 8) return null
        val w = bitmap.width.toFloat()
        val h = bitmap.height.toFloat()
        val points = FloatArray(8) { i ->
            val norm = corners[i]
            if (i % 2 == 0) norm * w else norm * h
        }
        val quad = Quad.fromArray(points)
        if (quad.width() < bitmap.width * 0.2f) return null
        if (quad.height() < bitmap.height * 0.2f) return null
        return quad
    }

    private fun autoQuad(bitmap: Bitmap): Quad? {
        val scale = min(1f, SEARCH_MAX / max(bitmap.width, bitmap.height).toFloat())
        val sw = (bitmap.width * scale).toInt().coerceAtLeast(64)
        val sh = (bitmap.height * scale).toInt().coerceAtLeast(64)
        val small = Bitmap.createScaledBitmap(bitmap, sw, sh, true)
        val rgba = Mat()
        val bgr = Mat()
        val mask = Mat.zeros(sh, sw, org.opencv.core.CvType.CV_8UC1)
        val perPalette = Mat()
        var work: Mat? = null

        try {
            Utils.bitmapToMat(small, rgba)
            Imgproc.cvtColor(rgba, bgr, Imgproc.COLOR_RGBA2BGR)

            for (palette in PALETTES) {
                maskForPalette(bgr, palette, perPalette)
                Core.bitwise_or(mask, perPalette, mask)
            }
            val kernel = Imgproc.getStructuringElement(Imgproc.MORPH_RECT, Size(5.0, 5.0))
            Imgproc.morphologyEx(mask, mask, Imgproc.MORPH_CLOSE, kernel)
            Imgproc.dilate(mask, mask, kernel)

            val contours = ArrayList<MatOfPoint>()
            val hierarchy = Mat()
            work = mask.clone()
            val workMat = work!!
            Imgproc.findContours(
                workMat, contours, hierarchy,
                Imgproc.RETR_EXTERNAL, Imgproc.CHAIN_APPROX_SIMPLE
            )

            var best: Rect? = null
            var bestArea = 0.0
            for (contour in contours) {
                val rect = Imgproc.boundingRect(contour)
                val area = rect.area()
                if (area < sw * sh * 0.06) continue
                val squareness = 1f - abs(rect.width - rect.height).toFloat() /
                    max(rect.width, rect.height).coerceAtLeast(1)
                if (squareness < 0.86f) continue
                if (rect.width < min(sw, sh) * 0.28) continue
                if (area > bestArea) {
                    bestArea = area
                    best = rect
                }
            }
            contours.forEach { it.release() }
            hierarchy.release()
            kernel.release()
            if (best == null) return null

            val size = ((best.width + best.height) / 2f) / scale
            val cx = (best.x + best.width / 2f) / scale
            val cy = (best.y + best.height / 2f) / scale
            val left = (cx - size / 2f).coerceAtLeast(0f)
            val top = (cy - size / 2f).coerceAtLeast(0f)
            val right = (left + size).coerceAtMost(bitmap.width.toFloat())
            val bottom = (top + size).coerceAtMost(bitmap.height.toFloat())
            if (right - left < bitmap.width * 0.2f) return null
            return Quad.axisAligned(left, top, right, bottom)
        } finally {
            if (small !== bitmap) small.recycle()
            rgba.release()
            bgr.release()
            mask.release()
            perPalette.release()
            work?.release()
        }
    }

    private fun maskForPalette(bgr: Mat, palette: Palette, out: Mat) {
        Core.inRange(bgr, scalar(palette.light, -28), scalar(palette.light, 28), out)
        val dark = Mat()
        Core.inRange(bgr, scalar(palette.dark, -28), scalar(palette.dark, 28), dark)
        Core.bitwise_or(out, dark, out)
        dark.release()
    }

    private fun scalar(argb: Int, delta: Int): Scalar {
        val b = (argb and 0xFF).toDouble()
        val g = ((argb shr 8) and 0xFF).toDouble()
        val r = ((argb shr 16) and 0xFF).toDouble()
        return Scalar(
            (b - delta).coerceIn(0.0, 255.0),
            (g - delta).coerceIn(0.0, 255.0),
            (r - delta).coerceIn(0.0, 255.0)
        )
    }

    private fun pickPalette(board: Bitmap): Palette {
        var best = PALETTES[0]
        var bestDistance = Double.MAX_VALUE
        for (palette in PALETTES) {
            var distance = 0.0
            var samples = 0
            for (row in 0 until 8) {
                for (col in 0 until 8) {
                    val expected = if ((row + col) % 2 == 0) palette.light else palette.dark
                    val x = col * SQUARE + SQUARE / 2
                    val y = row * SQUARE + SQUARE / 2
                    val c = board.getPixel(
                        x.coerceIn(0, board.width - 1),
                        y.coerceIn(0, board.height - 1)
                    )
                    distance += colourDistance(c, expected)
                    samples++
                }
            }
            val mean = distance / samples.coerceAtLeast(1)
            if (mean < bestDistance) {
                bestDistance = mean
                best = palette
            }
        }
        return best
    }

    private fun colourDistance(a: Int, b: Int): Double {
        val dr = ((a shr 16) and 0xFF) - ((b shr 16) and 0xFF)
        val dg = ((a shr 8) and 0xFF) - ((b shr 8) and 0xFF)
        val db = (a and 0xFF) - (b and 0xFF)
        return kotlin.math.sqrt((dr * dr + dg * dg + db * db).toDouble())
    }

    private fun warp(bitmap: Bitmap, quad: Quad): Bitmap? {
        val rgba = Mat()
        val warped = Mat()
        return try {
            Utils.bitmapToMat(bitmap, rgba)
            val srcPoints = MatOfPoint2f(
                Point(quad.x0.toDouble(), quad.y0.toDouble()),
                Point(quad.x1.toDouble(), quad.y1.toDouble()),
                Point(quad.x2.toDouble(), quad.y2.toDouble()),
                Point(quad.x3.toDouble(), quad.y3.toDouble())
            )
            val dstPoints = MatOfPoint2f(
                Point(0.0, 0.0),
                Point((BOARD - 1).toDouble(), 0.0),
                Point((BOARD - 1).toDouble(), (BOARD - 1).toDouble()),
                Point(0.0, (BOARD - 1).toDouble())
            )
            val transform = Imgproc.getPerspectiveTransform(srcPoints, dstPoints)
            Imgproc.warpPerspective(rgba, warped, transform, Size(BOARD.toDouble(), BOARD.toDouble()))
            srcPoints.release()
            dstPoints.release()
            transform.release()

            val out = Bitmap.createBitmap(BOARD, BOARD, Bitmap.Config.ARGB_8888)
            Utils.matToBitmap(warped, out)
            out
        } catch (_: Exception) {
            null
        } finally {
            rgba.release()
            warped.release()
        }
    }

    companion object {
        const val BOARD = 512
        const val SQUARE = BOARD / 8

        val PALETTES = listOf(
            Palette("green-classic", 0xFFEBECD0.toInt(), 0xFF779556.toInt()),
            Palette("green-fallback", 0xFFEEEED2.toInt(), 0xFF769656.toInt()),
            Palette("brown", 0xFFF0D9B5.toInt(), 0xFFB58863.toInt()),
            Palette("blue", 0xFFDEE3E6.toInt(), 0xFF8CA2AD.toInt()),
            Palette("grey", 0xFFD6D6D6.toInt(), 0xFF8B8B8B.toInt())
        )

        private const val SEARCH_MAX = 720f
    }
}
