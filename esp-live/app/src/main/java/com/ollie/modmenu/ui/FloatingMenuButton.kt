package com.ollie.modmenu.ui

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View
import com.ollie.modmenu.core.UiDp
import kotlin.math.hypot

/**
 * 56dp draggable entry point. Tap toggles the panel; drag starts after 8dp.
 * Position is never persisted and resets on rotation.
 */
class FloatingMenuButton(context: Context) : View(context) {

    var onTap: (() -> Unit)? = null
    var onMoved: (() -> Unit)? = null

    private val circlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF263238.toInt() }
    private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        strokeWidth = 3f
    }
    private val edge = UiDp.px(context, 28f)
    private val dragThreshold = UiDp.px(context, 8f).toFloat()

    private var downX = 0f
    private var downY = 0f
    private var dragging = false
    private var boundsWidth = 0
    private var boundsHeight = 0

    init {
        contentDescription = "Open mod menu prototype"
        isFocusable = true
        isClickable = true
    }

    fun setBounds(width: Int, height: Int) {
        boundsWidth = width
        boundsHeight = height
        clampIntoBounds()
        onMoved?.invoke()
    }

    fun resetPosition() {
        translationX = 0f
        translationY = 0f
        onMoved?.invoke()
    }

    fun centerX(): Float = left + width / 2f + translationX
    fun centerY(): Float = top + height / 2f + translationY

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val cx = width / 2f
        val cy = height / 2f
        canvas.drawCircle(cx, cy, minOf(width, height) / 2f, circlePaint)
        val bar = minOf(width, height) * 0.22f
        canvas.drawLine(cx - bar, cy - bar, cx + bar, cy - bar, linePaint)
        canvas.drawLine(cx - bar, cy, cx + bar, cy, linePaint)
        canvas.drawLine(cx - bar, cy + bar, cx + bar, cy + bar, linePaint)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downX = event.x
                downY = event.y
                dragging = false
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                if (!dragging && hypot(event.x - downX, event.y - downY) > dragThreshold) {
                    dragging = true
                }
                if (dragging) {
                    val cx = centerX() + (event.x - downX)
                    val cy = centerY() + (event.y - downY)
                    translationX = cx - (left + width / 2f)
                    translationY = cy - (top + height / 2f)
                    clampIntoBounds()
                    downX = event.x
                    downY = event.y
                    onMoved?.invoke()
                    invalidate()
                }
                return true
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (!dragging && event.actionMasked == MotionEvent.ACTION_UP) {
                    performClick()
                }
                dragging = false
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    override fun performClick(): Boolean {
        onTap?.invoke()
        return super.performClick()
    }

    private fun clampIntoBounds() {
        if (boundsWidth <= 0 || boundsHeight <= 0) return
        val maxX = (boundsWidth - edge).toFloat()
        val maxY = (boundsHeight - edge).toFloat()
        val cx = centerX().coerceIn(edge.toFloat(), maxOf(edge.toFloat(), maxX))
        val cy = centerY().coerceIn(edge.toFloat(), maxOf(edge.toFloat(), maxY))
        translationX = cx - (left + width / 2f)
        translationY = cy - (top + height / 2f)
    }
}
