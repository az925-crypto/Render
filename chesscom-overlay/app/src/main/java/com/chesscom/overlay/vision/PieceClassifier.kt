package com.chesscom.overlay.vision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import kotlin.math.abs
import kotlin.math.max

/**
 * Occupancy + silhouette matcher for the 12 pieces.
 *
 * The board is warped to a square image first, so every cell is a fixed
 * [squareSize] pixels. Classification works from the alpha silhouettes in
 * cv/pieces, matched against a mask built by comparing each pixel with the
 * square's own background colour. That keeps it independent of board theme.
 */
class PieceClassifier(context: Context) {

    data class Template(val mask: BooleanArray, val white: Boolean, val symbol: Char)

    private val templates: List<Template> = buildList {
        for (side in charArrayOf('w', 'b')) {
            for (kind in charArrayOf('K', 'Q', 'B', 'N', 'R', 'P')) {
                loadMask(context, "$side$kind.png")?.let { mask ->
                    add(Template(mask, side == 'w', if (side == 'w') kind else kind.lowercaseChar()))
                }
            }
        }
    }

    fun isReady(): Boolean = templates.size == 12

    /**
     * @param board warped board bitmap, exactly 8 * squareSize wide/high
     * @return 64 symbols in FEN order (a8..h1) and the mean match confidence
     */
    fun read(board: Bitmap, squareSize: Int, whiteOnBottom: Boolean): Result {
        val symbols = CharArray(64) { '.' }
        if (templates.size != 12 || squareSize < 16) return Result(symbols, 0f)

        var scoreSum = 0f
        var occupied = 0

        for (row in 0 until 8) {
            for (col in 0 until 8) {
                val bg = cornerAverage(board, col * squareSize, row * squareSize, squareSize)
                val cell = classifyCell(board, col * squareSize, row * squareSize, squareSize, bg)
                // Visual top-left is a8 when White is at the bottom, and h1
                // when the board is flipped. FEN index 0 is always a8.
                val rank = if (whiteOnBottom) row else 7 - row
                val file = if (whiteOnBottom) col else 7 - col
                val index = rank * 8 + file
                if (cell.piece != '.') {
                    symbols[index] = cell.piece
                    scoreSum += cell.score
                    occupied++
                }
            }
        }

        // A full board is 32 pieces, but endgames are legitimate. The score is
        // only used as a gate; the FEN plausibility check has the final word.
        val confidence = if (occupied == 0) 0f else scoreSum / occupied
        return Result(symbols, confidence)
    }

    data class Result(val squares: CharArray, val confidence: Float)

    private data class Cell(val piece: Char, val score: Float)

    private fun classifyCell(
        board: Bitmap,
        x0: Int,
        y0: Int,
        size: Int,
        background: Int
    ): Cell {
        // 7% keeps the full glyph on chess.com's ~85%-of-square pieces while
        // still discarding the coordinate band at the cell edge.
        val inset = (size * 0.07f).toInt()
        val cropSize = size - inset * 2
        if (cropSize <= 8) return Cell('.', 0f)

        val crop = Bitmap.createBitmap(board, x0 + inset, y0 + inset, cropSize, cropSize)
        val small = Bitmap.createScaledBitmap(crop, GRID, GRID, true)
        if (small !== crop) crop.recycle()

        val pixels = IntArray(GRID * GRID)
        small.getPixels(pixels, 0, GRID, 0, 0, GRID, GRID)
        small.recycle()

        val br = Color.red(background)
        val bgGreen = Color.green(background)
        val bb = Color.blue(background)
        val mask = BooleanArray(GRID * GRID)
        var masked = 0
        var luminance = 0L

        for (i in pixels.indices) {
            val color = pixels[i]
            val distance = abs(Color.red(color) - br) +
                abs(Color.green(color) - bgGreen) +
                abs(Color.blue(color) - bb)
            if (distance > 45 && Color.alpha(color) > 20) {
                mask[i] = true
                masked++
                luminance += (Color.red(color) + Color.green(color) + Color.blue(color)) / 3
            }
        }

        // Possible-move dots and coordinate glyphs sit below this gate.
        if (masked < GRID * GRID * 0.055f) return Cell('.', 0f)

        val meanLum = luminance.toFloat() / masked
        val looksWhite = meanLum > 138f

        var best: Template? = null
        var bestScore = 0f
        for (template in templates) {
            var intersection = 0
            var union = 0
            for (i in 0 until GRID * GRID) {
                val a = mask[i]
                val b = template.mask[i]
                if (a && b) intersection++
                if (a || b) union++
            }
            if (union == 0) continue
            val iou = intersection.toFloat() / union
            val colourGate = if (looksWhite == template.white) 1f else 0.25f
            // Penalise tiny masks that happen to sit inside a template.
            val coverage = masked.toFloat() / GRID / GRID
            val coverageGate = if (coverage > 0.12f) 1f else 0.6f
            val score = iou * colourGate * coverageGate
            if (score > bestScore) {
                bestScore = score
                best = template
            }
        }

        if (best == null || bestScore < 0.30f) return Cell('.', bestScore)
        return Cell(best.symbol, bestScore)
    }

    /** Average of four 3x3 patches just inside the square corners. */
    private fun cornerAverage(board: Bitmap, x: Int, y: Int, size: Int): Int {
        val inset = max(2, (size * 0.08f).toInt())
        val points = intArrayOf(
            x + inset, y + inset,
            x + size - inset - 1, y + inset,
            x + inset, y + size - inset - 1,
            x + size - inset - 1, y + size - inset - 1
        )
        var r = 0
        var g = 0
        var b = 0
        var n = 0
        for (i in points.indices step 2) {
            val px = points[i].coerceIn(0, board.width - 1)
            val py = points[i + 1].coerceIn(0, board.height - 1)
            for (dy in -1..1) {
                for (dx in -1..1) {
                    val cx = (px + dx).coerceIn(0, board.width - 1)
                    val cy = (py + dy).coerceIn(0, board.height - 1)
                    val c = board.getPixel(cx, cy)
                    r += Color.red(c)
                    g += Color.green(c)
                    b += Color.blue(c)
                    n++
                }
            }
        }
        return Color.rgb(r / n, g / n, b / n)
    }

    private fun loadMask(context: Context, name: String): BooleanArray? {
        return try {
            context.assets.open("pieces/$name").use { input ->
                val bitmap = BitmapFactory.decodeStream(input) ?: return null
                val scaled = Bitmap.createScaledBitmap(bitmap, GRID, GRID, true)
                if (scaled !== bitmap) bitmap.recycle()
                val pixels = IntArray(GRID * GRID)
                scaled.getPixels(pixels, 0, GRID, 0, 0, GRID, GRID)
                scaled.recycle()
                BooleanArray(GRID * GRID) { Color.alpha(pixels[it]) > 110 }
            }
        } catch (_: Exception) {
            null
        }
    }

    private companion object {
        const val GRID = 32
    }
}
