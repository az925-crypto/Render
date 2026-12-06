package com.ollie.modmenu.ui

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import android.view.animation.DecelerateInterpolator
import android.widget.LinearLayout
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** Settings section with a 180ms height animation and persisted expanded state. */
class ExpandableSectionView(context: Context) : LinearLayout(context) {

    var onExpandedChanged: ((Boolean) -> Unit)? = null

    private val header = TextView(context)
    private val content = LinearLayout(context)
    private var expanded = false
    private var animating = false

    init {
        orientation = VERTICAL
        setBackgroundColor(0xFF0E1A22.toInt())

        header.apply {
            text = "Settings  ▾"
            textSize = 15f
            setTextColor(Color.WHITE)
            val pad = UiDp.px(context, 12f)
            setPadding(pad, UiDp.px(context, 10f), pad, UiDp.px(context, 10f))
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, UiDp.px(context, 48f))
            setOnClickListener {
                if (!animating) setExpanded(!expanded, animate = true, notify = true)
            }
        }

        content.orientation = VERTICAL
        content.visibility = View.GONE
        content.layoutParams = LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        )

        addView(header)
        addView(content)
    }

    fun contentContainer(): LinearLayout = content

    fun isExpanded(): Boolean = expanded

    fun setExpanded(value: Boolean, animate: Boolean = true, notify: Boolean = true) {
        if (expanded == value && content.visibility == if (value) View.VISIBLE else View.GONE) return
        expanded = value
        header.text = if (value) "Settings  ▴" else "Settings  ▾"

        if (!animate) {
            content.visibility = if (value) View.VISIBLE else View.GONE
            content.layoutParams.height = ViewGroup.LayoutParams.WRAP_CONTENT
            return
        }

        animating = true
        content.visibility = View.VISIBLE
        val startHeight = maxOf(0, content.height)
        val endHeight = if (value) measureContentHeight() else 0

        val animator = ValueAnimator.ofInt(startHeight, endHeight)
        animator.duration = 180L
        animator.interpolator = DecelerateInterpolator()
        animator.addUpdateListener { animation ->
            val lp = content.layoutParams
            lp.height = animation.animatedValue as Int
            content.layoutParams = lp
        }
        animator.addListener(object : android.animation.AnimatorListenerAdapter() {
            override fun onAnimationEnd(animation: android.animation.Animator) {
                animating = false
                content.layoutParams.height = ViewGroup.LayoutParams.WRAP_CONTENT
                content.visibility = if (expanded) View.VISIBLE else View.GONE
            }
        })
        animator.start()
        if (notify) onExpandedChanged?.invoke(value)
    }

    private fun measureContentHeight(): Int {
        content.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.AT_MOST),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED)
        )
        return maxOf(1, content.measuredHeight)
    }
}
