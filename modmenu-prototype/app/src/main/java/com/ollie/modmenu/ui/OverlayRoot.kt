package com.ollie.modmenu.ui

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** Top-level host for the floating button, menu panel and status banner. */
class OverlayRoot(context: Context) : FrameLayout(context) {

    val menuPanel = MenuPanel(context)
    private val button = FloatingMenuButton(context)
    private val banner = TextView(context)

    private var floating = false
    private var panelOpen = false
    private var viewWidth = 0
    private var viewHeight = 0

    val isPanelOpen: Boolean get() = panelOpen

    init {
        setBackgroundColor(Color.TRANSPARENT)

        banner.apply {
            visibility = GONE
            textSize = 12f
            setTextColor(Color.WHITE)
            setBackgroundColor(0xDD8D6E63.toInt())
            val pad = UiDp.px(context, 8f)
            setPadding(pad, pad, pad, pad)
            layoutParams = LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
            setOnClickListener { visibility = GONE }
        }

        button.layoutParams = LayoutParams(
            UiDp.px(context, 56f),
            UiDp.px(context, 56f),
            Gravity.TOP or Gravity.START
        ).apply {
            leftMargin = UiDp.px(context, 16f)
            topMargin = UiDp.px(context, 16f)
        }
        button.onTap = { togglePanel() }
        button.onMoved = { reanchor() }

        menuPanel.layoutParams = LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.START
        )
        menuPanel.visibility = GONE
        menuPanel.onCollapse = { collapsePanel() }

        addView(menuPanel)
        addView(button)
        addView(banner)
    }

    fun setMode(isFloating: Boolean) {
        floating = isFloating
        reanchor()
    }

    fun setBounds(width: Int, height: Int) {
        viewWidth = width
        viewHeight = height
        button.setBounds(width, height)
        reanchor()
    }

    fun resetLayout() {
        button.resetPosition()
        reanchor()
    }

    fun applyAlpha(alpha: Float) {
        button.alpha = alpha
        menuPanel.alpha = alpha
    }

    fun showBanner(message: String) {
        banner.text = message
        banner.visibility = VISIBLE
        banner.bringToFront()
    }

    fun togglePanel() {
        if (panelOpen) collapsePanel() else expandPanel()
    }

    fun expandPanel() {
        panelOpen = true
        menuPanel.visibility = VISIBLE
        menuPanel.bringToFront()
        reanchor()
    }

    fun collapsePanel() {
        panelOpen = false
        menuPanel.visibility = GONE
    }

    fun reanchor() {
        if (viewWidth <= 0 || viewHeight <= 0) return
        val margin = UiDp.px(context, 16f)
        val portrait = resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT
        val panelWidth = if (portrait) {
            minOf(UiDp.px(context, 360f), viewWidth - margin * 2)
        } else {
            UiDp.px(context, 360f)
        }.coerceAtLeast(UiDp.px(context, 200f))

        val maxHeightRatio = if (portrait) 0.70f else 0.85f
        val maxHeight = (viewHeight * maxHeightRatio).toInt()
        val measured = if (menuPanel.measuredHeight > 0) menuPanel.measuredHeight else maxHeight
        val panelHeight = minOf(measured, maxHeight)
        menuPanel.setPanelSize(panelWidth, panelHeight)

        val bx = button.centerX()
        val by = button.centerY()
        var left = bx - panelWidth / 2f
        left = left.coerceIn(
            margin.toFloat(),
            maxOf(margin.toFloat(), (viewWidth - panelWidth - margin).toFloat())
        )

        val gap = UiDp.px(context, 8f)
        var top = by + button.height / 2f + gap
        if (top + panelHeight > viewHeight - margin) {
            top = by - button.height / 2f - panelHeight - gap
        }
        top = top.coerceIn(
            margin.toFloat(),
            maxOf(margin.toFloat(), (viewHeight - panelHeight - margin).toFloat())
        )

        menuPanel.translationX = left
        menuPanel.translationY = top
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (floating && event.actionMasked == MotionEvent.ACTION_OUTSIDE && panelOpen) {
            collapsePanel()
            return true
        }
        return super.onTouchEvent(event)
    }
}
