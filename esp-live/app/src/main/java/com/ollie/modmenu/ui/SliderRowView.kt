package com.ollie.modmenu.ui

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.widget.LinearLayout
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** Bounded numeric control: live preview, commit on release, cancel on outside drag. */
class SliderRowView(context: Context) : LinearLayout(context) {

    var onPreview: ((Float) -> Unit)? = null
    var onCommit: ((Float) -> Unit)? = null
    var onCancel: (() -> Unit)? = null

    private val labelView = TextView(context)
    private val valueView = TextView(context)
    private val track = SliderTrack(context)

    private var min = 0f
    private var max = 1f
    private var step = 0.05f
    private var current = 0f
    private var decimals = 2
    private var unit = ""
    private var suppress = false

    init {
        orientation = VERTICAL
        setBackgroundColor(0xFF101D25.toInt())
        val pad = UiDp.px(context, 12f)
        setPadding(pad, UiDp.px(context, 8f), pad, UiDp.px(context, 8f))

        val top = LinearLayout(context).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        }
        labelView.apply {
            textSize = 14f
            setTextColor(Color.WHITE)
            layoutParams = LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f)
        }
        valueView.apply {
            textSize = 13f
            setTextColor(0xFF80DEEA.toInt())
            layoutParams = LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        }
        top.addView(labelView)
        top.addView(valueView)

        track.layoutParams = LayoutParams(
            LayoutParams.MATCH_PARENT,
            UiDp.px(context, 28f)
        )

        addView(top)
        addView(track)
    }

    fun configure(
        label: String,
        minValue: Float,
        maxValue: Float,
        stepValue: Float,
        initial: Float,
        decimalsCount: Int = 2,
        unitText: String = ""
    ) {
        labelView.text = label
        min = minValue
        max = maxValue
        step = stepValue
        decimals = decimalsCount
        unit = unitText
        setValue(initial, suppressCallbacks = true)
    }

    fun setValue(value: Float, suppressCallbacks: Boolean = false) {
        suppress = suppressCallbacks
        current = snap(value)
        refreshText()
        track.invalidate()
        suppress = false
    }

    fun currentValue(): Float = current

    private fun refreshText() {
        val number = java.lang.String.format("%." + decimals + "f", current)
        valueView.text = if (unit.isEmpty()) number else "$number $unit"
    }

    private fun snap(value: Float): Float {
        val clamped = value.coerceIn(min, max)
        val steps = java.lang.Math.round((clamped - min) / step).toFloat()
        return (min + steps * step).coerceIn(min, max)
    }

    private inner class SliderTrack(context: Context) : View(context) {
        private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFF37474F.toInt()
            strokeWidth = UiDp.px(context, 3f).toFloat()
        }
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFF26C6DA.toInt()
            strokeWidth = UiDp.px(context, 5f).toFloat()
        }
        private val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }

        private var dragging = false
        private var cancelled = false
        private var startValue = 0f

        init {
            isFocusable = true
            isClickable = true
            contentDescription = labelView.text.toString()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val y = height / 2f
            val fraction = if (max > min) (current - min) / (max - min) else 0f
            canvas.drawLine(0f, y, width.toFloat(), y, linePaint)
            canvas.drawLine(0f, y, width * fraction, y, fillPaint)
            canvas.drawCircle(width * fraction, y, UiDp.px(context, 9f).toFloat(), thumbPaint)
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    dragging = true
                    cancelled = false
                    startValue = current
                    updateFromX(event.x)
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    if (event.x < 0f || event.x > width) cancelled = true
                    else updateFromX(event.x)
                    return true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (dragging) {
                        if (cancelled) {
                            setValue(startValue, suppressCallbacks = true)
                            if (!suppress) onCancel?.invoke()
                            performClick()
                        } else {
                            if (!suppress) onCommit?.invoke(current)
                            performClick()
                        }
                    }
                    dragging = false
                    return true
                }
            }
            return super.onTouchEvent(event)
        }

        override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
            val next = when (keyCode) {
                KeyEvent.KEYCODE_DPAD_RIGHT -> current + step
                KeyEvent.KEYCODE_DPAD_LEFT -> current - step
                KeyEvent.KEYCODE_DPAD_UP -> current + step
                KeyEvent.KEYCODE_DPAD_DOWN -> current - step
                KeyEvent.KEYCODE_MOVE_HOME -> min
                KeyEvent.KEYCODE_MOVE_END -> max
                else -> return super.onKeyDown(keyCode, event)
            }
            setValue(next, suppressCallbacks = true)
            if (!suppress) onCommit?.invoke(current)
            invalidate()
            return true
        }

        private fun updateFromX(x: Float) {
            if (width <= 0) return
            val fraction = x.coerceIn(0f, width.toFloat()) / width
            setValue(min + fraction * (max - min), suppressCallbacks = true)
            if (!suppress) onPreview?.invoke(current)
            invalidate()
        }
    }
}
