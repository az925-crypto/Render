package com.ollie.modmenu.live

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import com.ollie.modmenu.config.ConfigSnapshot
import com.ollie.modmenu.core.UiDp

/**
 * Full-screen, touch-transparent box layer. Track coordinates come from the
 * captured frame and are scaled to the current view size on every draw, so a
 * rotation between capture rebuilds cannot misplace boxes permanently.
 */
class EspOverlayView(context: Context) : View(context) {

    private val boxPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val cornerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val chipPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = UiDp.px(context, 11f).toFloat()
        typeface = android.graphics.Typeface.MONOSPACE
    }

    private var tracks: List<TrackView> = emptyList()
    private var captureWidth = 0
    private var captureHeight = 0
    private var style: ConfigSnapshot = ConfigSnapshot.defaults()

    fun render(list: List<TrackView>, frameWidth: Int, frameHeight: Int, snapshot: ConfigSnapshot) {
        tracks = list
        captureWidth = frameWidth
        captureHeight = frameHeight
        style = snapshot
        invalidate()
    }

    fun applyStyle(snapshot: ConfigSnapshot) {
        style = snapshot
        invalidate()
    }

    fun clear() {
        tracks = emptyList()
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        if (tracks.isEmpty() || captureWidth <= 0 || captureHeight <= 0 || width <= 0 || height <= 0) return
        val scaleX = width.toFloat() / captureWidth
        val scaleY = height.toFloat() / captureHeight

        val playersOn = style.espPlayerEnabled
        val botsOn = style.espBotEnabled
        val baseColor = if (playersOn) style.boxColorPlayer else style.boxColorBot
        val label = when {
            playersOn && botsOn -> "E"
            playersOn -> "P"
            else -> "B"
        }
        val alpha = (style.overlayAlpha * 255f).toInt().coerceIn(0, 255)
        val stroke = UiDp.px(context, 2f).toFloat()
        val red = Color.red(baseColor)
        val green = Color.green(baseColor)
        val blue = Color.blue(baseColor)

        boxPaint.strokeWidth = stroke
        boxPaint.color = Color.argb(alpha, red, green, blue)
        cornerPaint.strokeWidth = stroke * 2f
        cornerPaint.color = Color.argb(alpha, red, green, blue)
        chipPaint.color = Color.argb((alpha * 0.72f).toInt().coerceIn(0, 255), 0, 0, 0)
        textPaint.color = Color.argb(alpha, red, green, blue)

        for (track in tracks) {
            val left = (track.box.left * scaleX).coerceIn(0f, width.toFloat())
            val top = (track.box.top * scaleY).coerceIn(0f, height.toFloat())
            val right = (track.box.right * scaleX).coerceIn(0f, width.toFloat())
            val bottom = (track.box.bottom * scaleY).coerceIn(0f, height.toFloat())
            val boxWidth = right - left
            val boxHeight = bottom - top
            if (boxWidth < 8f || boxHeight < 8f) continue

            canvas.drawRect(left, top, right, bottom, boxPaint)

            val tick = minOf(UiDp.px(context, 12f).toFloat(), boxWidth * 0.3f, boxHeight * 0.3f)
            canvas.drawLine(left, top, left + tick, top, cornerPaint)
            canvas.drawLine(left, top, left, top + tick, cornerPaint)
            canvas.drawLine(right, bottom, right - tick, bottom, cornerPaint)
            canvas.drawLine(right, bottom, right, bottom - tick, cornerPaint)

            val tag = buildString {
                append(label)
                if (style.showTrackIds) append(track.id)
                append(' ')
                append((track.box.score * 100).toInt())
            }
            val textWidth = textPaint.measureText(tag)
            val textHeight = textPaint.textSize
            val chipLeft = left
            val chipTop = (top - textHeight - UiDp.px(context, 5f)).coerceAtLeast(0f)
            val pad = UiDp.px(context, 3f)
            canvas.drawRect(
                chipLeft,
                chipTop,
                chipLeft + textWidth + pad * 2,
                chipTop + textHeight + pad,
                chipPaint
            )
            canvas.drawText(tag, chipLeft + pad, chipTop + textHeight, textPaint)
        }
    }
}
