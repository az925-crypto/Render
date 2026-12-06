package com.ollie.modmenu.ui

import android.app.AlertDialog
import android.content.Context
import android.graphics.Color
import android.view.View
import android.widget.LinearLayout
import com.ollie.modmenu.core.UiDp

/** Modal RGB picker with alpha fixed at 0xFF. Local until Confirm. */
object ColorPickerDialog {

    fun show(context: Context, title: String, initial: Int, onConfirm: (Int) -> Unit) {
        val red = Color.red(initial)
        val green = Color.green(initial)
        val blue = Color.blue(initial)
        var r = red
        var g = green
        var b = blue

        val preview = View(context).apply {
            setBackgroundColor(initial)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                UiDp.px(context, 40f)
            )
        }

        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(
                UiDp.px(context, 16f),
                UiDp.px(context, 8f),
                UiDp.px(context, 16f),
                UiDp.px(context, 8f)
            )
            addView(preview)
        }

        val updatePreview = {
            preview.setBackgroundColor(Color.rgb(r, g, b))
            Unit
        }

        val rows = listOf(
            SliderRowView(context).apply {
                configure("Red", 0f, 255f, 1f, red.toFloat(), 0)
                onPreview = { value -> r = value.toInt(); updatePreview() }
                onCommit = { value -> r = value.toInt(); updatePreview() }
            },
            SliderRowView(context).apply {
                configure("Green", 0f, 255f, 1f, green.toFloat(), 0)
                onPreview = { value -> g = value.toInt(); updatePreview() }
                onCommit = { value -> g = value.toInt(); updatePreview() }
            },
            SliderRowView(context).apply {
                configure("Blue", 0f, 255f, 1f, blue.toFloat(), 0)
                onPreview = { value -> b = value.toInt(); updatePreview() }
                onCommit = { value -> b = value.toInt(); updatePreview() }
            }
        )
        rows.forEach { container.addView(it) }

        AlertDialog.Builder(context)
            .setTitle(title)
            .setView(container)
            .setPositiveButton("Confirm", { _, _ -> onConfirm(Color.rgb(r, g, b)) })
            .setNegativeButton("Cancel", null)
            .show()
    }
}
