package com.chesscom.overlay.overlay

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PointF
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import com.chesscom.overlay.vision.Quad
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.min

/**
 * Full-screen transparent layer. Everything is drawn in screen coordinates
 * and converted to view coordinates at draw/touch time, so window insets do
 * not shift the arrow away from the board.
 */
class OverlayView(context: Context) : View(context) {

    var quad: Quad? = null
        set(value) {
            field = value
            invalidate()
        }

    var whiteOnBottom: Boolean = true
        set(value) {
            field = value
            invalidate()
        }

    /** Side whose turn the current FEN describes; eval is normalised to White. */
    var sideToMove: Char = 'w'
        set(value) {
            field = value
            invalidate()
        }

    var bestMove: String? = null
        set(value) {
            field = value
            invalidate()
        }

    var cp: Int? = null
        set(value) {
            field = value
            invalidate()
        }

    var mate: Int? = null
        set(value) {
            field = value
            invalidate()
        }

    var depth: Int = 0
        set(value) {
            field = value
            invalidate()
        }

    var statusText: String? = null
        set(value) {
            field = value
            invalidate()
        }

    var arrowOpacity: Float = 0.85f
        set(value) {
            field = value.coerceIn(0.15f, 1f)
            invalidate()
        }

    var calibrating: Boolean = false
        private set

    private var calibration: FloatArray? = null
    private var dragging = -1

    private val density = resources.displayMetrics.density
    private val screenLocation = IntArray(2)

    private val arrowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }
    private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = sp(12f)
        typeface = android.graphics.Typeface.MONOSPACE
    }
    private val badgePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(220, 12, 17, 22)
        style = Paint.Style.FILL
    }
    private val handlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        color = Color.argb(230, 12, 17, 22)
    }
    private val handleStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = dp(2f)
        color = Color.rgb(91, 214, 140)
    }

    fun startCalibration(existing: Quad?) {
        calibrating = true
        calibration = existing?.toFloatArray() ?: defaultCalibration()
        dragging = -1
        invalidate()
    }

    fun stopCalibration() {
        calibrating = false
        dragging = -1
        invalidate()
    }

    fun hasCalibration(): Boolean = calibration != null

    /** Screen-pixel corners in TL, TR, BR, BL order. */
    fun calibrationCorners(): FloatArray? = calibration?.copyOf()

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        getLocationOnScreen(screenLocation)
        val ox = screenLocation[0].toFloat()
        val oy = screenLocation[1].toFloat()

        if (calibrating) {
            drawCalibration(canvas, ox, oy)
            return
        }

        val board = quad ?: return
        drawEvalBar(canvas, board, ox, oy)
        drawArrow(canvas, board, ox, oy)
        drawBadge(canvas, board, ox, oy)
    }

    private fun drawArrow(canvas: Canvas, board: Quad, ox: Float, oy: Float) {
        val move = bestMove ?: return
        if (move.length < 4) return
        val from = board.centerOfSquare(move.substring(0, 2), whiteOnBottom) ?: return
        val to = board.centerOfSquare(move.substring(2, 4), whiteOnBottom) ?: return

        val ax = from.x - ox
        val ay = from.y - oy
        val bx = to.x - ox
        val by = to.y - oy
        val square = board.width() / 8f
        val dx = bx - ax
        val dy = by - ay
        val length = hypot(dx, dy)
        if (length < 2f) return

        val ux = dx / length
        val uy = dy / length
        val headLength = square * 0.42f
        val headWidth = square * 0.46f
        val endX = bx - ux * headLength * 0.55f
        val endY = by - uy * headLength * 0.55f

        arrowPaint.color = Color.argb(
            (255 * arrowOpacity).toInt().coerceIn(0, 255), 91, 214, 140
        )
        linePaint.color = arrowPaint.color
        linePaint.strokeWidth = square * 0.16f

        canvas.drawLine(ax, ay, endX, endY, linePaint)

        val leftX = bx - ux * headLength + uy * headWidth / 2f
        val leftY = by - uy * headLength - ux * headWidth / 2f
        val rightX = bx - ux * headLength - uy * headWidth / 2f
        val rightY = by - uy * headLength + ux * headWidth / 2f

        val path = Path()
        path.moveTo(bx, by)
        path.lineTo(leftX, leftY)
        path.lineTo(rightX, rightY)
        path.close()
        canvas.drawPath(path, arrowPaint)

        linePaint.strokeWidth = dp(2f)
        linePaint.color = Color.argb(220, 238, 242, 245)
        canvas.drawCircle(ax, ay, square * 0.16f, linePaint)
    }

    private fun drawEvalBar(canvas: Canvas, board: Quad, ox: Float, oy: Float) {
        val score = evalFraction()
        val left = board.x0 - ox
        val top = board.y0 - oy
        val height = board.height()
        val barWidth = dp(6f)
        val gap = dp(5f)
        val x = if (left > dp(26f)) left - barWidth - gap else left + gap

        val whiteHeight = height * score
        badgePaint.color = Color.argb(200, 12, 17, 22)
        canvas.drawRoundRect(
            RectF(x, top, x + barWidth, top + height),
            barWidth / 2f, barWidth / 2f, badgePaint
        )
        arrowPaint.color = Color.argb(235, 238, 238, 210)
        canvas.drawRect(x, top + height - whiteHeight, x + barWidth, top + height, arrowPaint)
        linePaint.strokeWidth = dp(1f)
        linePaint.color = Color.argb(160, 255, 255, 255)
        canvas.drawLine(x - dp(2f), top + height * (1f - score), x + barWidth + dp(2f), top + height * (1f - score), linePaint)
    }

    private fun drawBadge(canvas: Canvas, board: Quad, ox: Float, oy: Float) {
        val text = buildString {
            val s = statusText
            if (!s.isNullOrBlank()) {
                append(s)
                append("   ")
            }
            append(evalLabel())
            if (depth > 0) {
                append("  d")
                append(depth)
            }
            val move = bestMove
            if (!move.isNullOrBlank()) {
                append("  ")
                append(move)
            }
        }.trim()
        if (text.isEmpty()) return

        val padding = dp(8f)
        val textWidth = textPaint.measureText(text)
        val textHeight = textPaint.textSize
        val width = textWidth + padding * 2
        val left = (board.center().x - ox - width / 2f)
            .coerceIn(dp(4f), width.coerceAtMost(this.width.toFloat()) - dp(4f))
        val top = if (board.y0 - oy > dp(48f)) board.y0 - oy - dp(34f) else board.y1 - oy + dp(8f)

        badgePaint.color = Color.argb(210, 12, 17, 22)
        canvas.drawRoundRect(
            RectF(left, top, left + width, top + textHeight + padding * 1.6f),
            dp(8f), dp(8f), badgePaint
        )
        canvas.drawText(
            text, left + padding,
            top + padding * 0.8f + textHeight * 0.85f, textPaint
        )
    }

    private fun drawCalibration(canvas: Canvas, ox: Float, oy: Float) {
        val corners = calibration ?: return
        val local = FloatArray(8) { corners[it] }
        for (i in 0 until 4) {
            local[i * 2] -= ox
            local[i * 2 + 1] -= oy
        }

        textPaint.color = Color.WHITE
        textPaint.textSize = sp(13f)
        val hint = "Drag corners onto the board, then tap Save corners"
        val hintWidth = textPaint.measureText(hint)
        badgePaint.color = Color.argb(225, 12, 17, 22)
        val hintTop = dp(28f)
        canvas.drawRoundRect(
            RectF(dp(12f), hintTop, dp(12f) + hintWidth + dp(20f), hintTop + dp(34f)),
            dp(10f), dp(10f), badgePaint
        )
        canvas.drawText(hint, dp(22f), hintTop + dp(22f), textPaint)

        val polygon = Path()
        polygon.moveTo(local[0], local[1])
        polygon.lineTo(local[2], local[3])
        polygon.lineTo(local[4], local[5])
        polygon.lineTo(local[6], local[7])
        polygon.close()
        linePaint.strokeWidth = dp(2f)
        linePaint.color = Color.rgb(91, 214, 140)
        canvas.drawPath(polygon, linePaint)

        val radius = dp(20f)
        textPaint.textSize = sp(10f)
        textPaint.color = Color.WHITE
        for (i in 0 until 4) {
            val cx = local[i * 2]
            val cy = local[i * 2 + 1]
            canvas.drawCircle(cx, cy, radius, handlePaint)
            canvas.drawCircle(cx, cy, radius, handleStroke)
            canvas.drawLine(cx - radius * 0.5f, cy, cx + radius * 0.5f, cy, handleStroke)
            canvas.drawLine(cx, cy - radius * 0.5f, cx, cy + radius * 0.5f, handleStroke)
            canvas.drawText("${i + 1}", cx - dp(4f), cy + dp(4f), textPaint)
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!calibrating) return false
        getLocationOnScreen(screenLocation)

        // View-local coordinates are enough for hit testing; the stored quad
        // stays in screen coordinates so the service can calibrate normally.
        val px = event.x + screenLocation[0]
        val py = event.y + screenLocation[1]
        val corners = calibration ?: return false

        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                dragging = nearestCorner(corners, px, py)
                if (dragging >= 0) {
                    parent?.requestDisallowInterceptTouchEvent(true)
                    return true
                }
            }

            MotionEvent.ACTION_MOVE -> {
                if (dragging >= 0) {
                    corners[dragging * 2] = px.coerceIn(0f, resources.displayMetrics.widthPixels.toFloat())
                    corners[dragging * 2 + 1] = py.coerceIn(0f, resources.displayMetrics.heightPixels.toFloat())
                    invalidate()
                    return true
                }
            }

            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (dragging >= 0) {
                    dragging = -1
                    performClick()
                    return true
                }
            }
        }
        return false
    }

    override fun performClick(): Boolean {
        super.performClick()
        return true
    }

    private fun nearestCorner(corners: FloatArray, x: Float, y: Float): Int {
        val radius = dp(48f)
        var best = -1
        var bestDistance = radius
        for (i in 0 until 4) {
            val dx = abs(corners[i * 2] - x)
            val dy = abs(corners[i * 2 + 1] - y)
            val distance = hypot(dx, dy)
            if (distance < bestDistance) {
                bestDistance = distance
                best = i
            }
        }
        return best
    }

    private fun defaultCalibration(): FloatArray {
        val screenWidth = resources.displayMetrics.widthPixels.toFloat()
        val screenHeight = resources.displayMetrics.heightPixels.toFloat()
        val size = min(screenWidth, screenHeight) * 0.7f
        val left = (screenWidth - size) / 2f
        val top = (screenHeight - size) / 2f
        return floatArrayOf(
            left, top,
            left + size, top,
            left + size, top + size,
            left, top + size
        )
    }

    private fun evalFraction(): Float {
        val m = mate
        if (m != null && m != 0) {
            val whiteMate = if (sideToMove == 'w') m > 0 else m < 0
            return if (whiteMate) 0.97f else 0.03f
        }
        val centipawns = cp ?: return 0.5f
        val whiteCentipawns = if (sideToMove == 'w') centipawns else -centipawns
        return (1.0 / (1.0 + Math.exp(-whiteCentipawns / 320.0))).toFloat()
            .coerceIn(0.03f, 0.97f)
    }

    private fun evalLabel(): String {
        val m = mate
        if (m != null && m != 0) return "#$m"
        val centipawns = cp ?: return "—"
        val white = if (sideToMove == 'w') centipawns else -centipawns
        return String.format("%+.2f", white / 100.0)
    }

    private fun dp(value: Float): Float = value * density

    private fun sp(value: Float): Float = value * resources.displayMetrics.scaledDensity
}
