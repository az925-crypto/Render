package com.chesscom.overlay.access

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

/**
 * Reads nothing from the window content. It only watches the package name of
 * TYPE_WINDOW_STATE_CHANGED events so the overlay can pause while another app
 * is in front. No text, no screen content, no network.
 */
class ChessAccessibilityService : AccessibilityService() {

    override fun onServiceConnected() {
        super.onServiceConnected()
        ForegroundApp.connect()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            ForegroundApp.update(event.packageName?.toString())
        }
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        ForegroundApp.disconnect()
        super.onDestroy()
    }
}
