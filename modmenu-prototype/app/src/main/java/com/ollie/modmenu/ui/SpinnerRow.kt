package com.ollie.modmenu.ui

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.view.View
import android.widget.ArrayAdapter
import android.widget.LinearLayout
import android.widget.Spinner
import android.widget.TextView
import com.ollie.modmenu.core.UiDp

/** UI-only selector for inference resolution. No resize or inference is performed. */
class SpinnerRow(context: Context) : LinearLayout(context) {

    var onValueChanged: ((Int) -> Unit)? = null

    private val labelView = TextView(context)
    private val spinner = Spinner(context)
    private var values = intArrayOf(320, 416, 512, 640)
    private var suppress = false

    init {
        orientation = HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        setBackgroundColor(0xFF101D25.toInt())
        val pad = UiDp.px(context, 12f)
        setPadding(pad, UiDp.px(context, 8f), pad, UiDp.px(context, 8f))

        labelView.apply {
            text = "Inference resolution"
            textSize = 14f
            setTextColor(Color.WHITE)
            layoutParams = LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f)
        }
        spinner.layoutParams = LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)

        addView(labelView)
        addView(spinner)
    }

    fun configure(values: IntArray, initial: Int) {
        this.values = values
        val adapter = ArrayAdapter<Int>(
            context,
            android.R.layout.simple_spinner_item,
            values.toList()
        )
        adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        spinner.adapter = adapter
        spinner.onItemSelectedListener = object : android.widget.AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: android.widget.AdapterView<*>?, view: View?, position: Int, id: Long) {
                if (!suppress && position in values.indices) {
                    onValueChanged?.invoke(values[position])
                }
            }

            override fun onNothingSelected(parent: android.widget.AdapterView<*>?) = Unit
        }
        setValue(initial, suppressCallbacks = true)
    }

    fun setValue(value: Int, suppressCallbacks: Boolean = false) {
        val index = values.indexOf(value)
        if (index < 0) return
        suppress = suppressCallbacks
        spinner.setSelection(index, false)
        suppress = false
    }
}
