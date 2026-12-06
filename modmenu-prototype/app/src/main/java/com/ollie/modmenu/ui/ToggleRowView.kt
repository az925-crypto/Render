package com.ollie.modmenu.ui

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.Switch
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** One feature row. Toggling only reports a UI state change. */
class ToggleRowView(context: Context) : LinearLayout(context) {

    var onCheckedChanged: ((Boolean) -> Unit)? = null

    private val titleView = TextView(context)
    private val subtitleView = TextView(context)
    private val switchView = Switch(context)
    private var suppress = false

    val isChecked: Boolean get() = switchView.isChecked

    init {
        orientation = HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        setBackgroundColor(0xFF14212A.toInt())
        val pad = UiDp.px(context, 12f)
        setPadding(pad, UiDp.px(context, 6f), pad, UiDp.px(context, 6f))

        val texts = LinearLayout(context).apply {
            orientation = VERTICAL
            layoutParams = LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f)
        }
        titleView.apply {
            textSize = 15f
            setTextColor(Color.WHITE)
            layoutParams = LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        }
        subtitleView.apply {
            textSize = 11f
            setTextColor(0xFF9FB3C8.toInt())
            layoutParams = LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        }
        texts.addView(titleView)
        texts.addView(subtitleView)

        switchView.layoutParams = LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        switchView.setOnCheckedChangeListener { _, checked ->
            if (!suppress) onCheckedChanged?.invoke(checked)
        }

        addView(texts)
        addView(switchView)
    }

    fun configure(title: String, subtitle: String, checked: Boolean) {
        titleView.text = title
        subtitleView.text = subtitle
        setChecked(checked, suppressCallbacks = true)
    }

    fun setChecked(value: Boolean, suppressCallbacks: Boolean = false) {
        suppress = suppressCallbacks
        switchView.isChecked = value
        suppress = false
    }
}
