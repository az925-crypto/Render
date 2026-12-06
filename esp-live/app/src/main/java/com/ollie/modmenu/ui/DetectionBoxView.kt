package com.ollie.modmenu.ui

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import com.ollie.modmenu.core.UiDp

/**
 * Renders a user-selected still image only. No boxes are drawn in Phase 3
 * because no detector exists. Box colours and track-ID flag are stored for
 * later phases but are not exercised here.
 */
class DetectionBoxView(context: Context) : View(context) {

    var onRequestImage: (() -> Unit)? = null
    var boxColorBot: Int = 0xFFFF5A5A.toInt()
    var boxColorPlayer: Int = 0xFF5AD1FF.toInt()
    var showTrackIds: Boolean = false

    private var bitmap: Bitmap? = null
    private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = 0xFF546E7A.toInt()
        strokeWidth = UiDp.px(context, 1f).toFloat()
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFFB0BEC5.toInt()
        textSize = UiDp.px(context, 13f).toFloat()
        textAlign = Paint.Align.CENTER
    }

    init {
        isClickable = true
        contentDescription = "Choose a test image"
    }

    fun setImage(image: Bitmap?) {
        bitmap = image
        contentDescription = if (image == null) "Choose a test image" else "Selected test image"
        invalidate()
    }

    fun currentImage(): Bitmap? = bitmap

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val rect = RectF(0f, 0f, width.toFloat(), height.toFloat())
        canvas.drawRect(rect, borderPaint)

        val image = bitmap
        if (image == null) {
            canvas.drawText(
                "No image selected — choose an image",
                width / 2f,
                height / 2f,
                textPaint
            )
            return
        }

        val scale = minOf(width.toFloat() / image.width, height.toFloat() / image.height)
        val dw = image.width * scale
        val dh = image.height * scale
        val dst = RectF(
            (width - dw) / 2f,
            (height - dh) / 2f,
            (width + dw) / 2f,
            (height + dh) / 2f
        )
        canvas.drawBitmap(image, null, dst, Paint(Paint.ANTI_ALIAS_FLAG))
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_UP && bitmap == null) {
            performClick()
        }
        return bitmap == null || super.onTouchEvent(event)
    }

    override fun performClick(): Boolean {
        onRequestImage?.invoke()
        return super.performClick()
    }
}
