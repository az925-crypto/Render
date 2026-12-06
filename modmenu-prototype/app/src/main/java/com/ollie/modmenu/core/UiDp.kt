package com.ollie.modmenu.core

import android.content.Context

object UiDp {
    fun px(context: Context, value: Float): Int {
        return java.lang.Math.round(value * context.resources.displayMetrics.density)
    }
}
