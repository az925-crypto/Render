package com.ollie.modmenu.ui

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** Read-only prototype status display. */
class StatusFooter(context: Context) : LinearLayout(context) {

    private val modeView = TextView(context)
    private val statsView = TextView(context)
    private val boundaryView = TextView(context)

    init {
        orientation = VERTICAL
        setBackgroundColor(0xFF0B141A.toInt())
        val pad = UiDp.px(context, 8f)
        setPadding(pad, UiDp.px(context, 6f), pad, UiDp.px(context, 6f))

        modeView.textSize = 11f
        statsView.textSize = 11f
        boundaryView.textSize = 10f
        boundaryView.setTextColor(0xFFFFAB91.toInt())
        boundaryView.text = "no game process access · interface prototype"
        boundaryView.gravity = Gravity.CENTER

        addView(modeView)
        addView(statsView)
        addView(boundaryView)
    }

    fun update(mode: String, permission: String, stats: String) {
        modeView.text = "mode $mode · permission $permission"
        modeView.setTextColor(Color.WHITE)
        statsView.text = stats
        statsView.setTextColor(0xFF80CBC4.toInt())
    }
}
