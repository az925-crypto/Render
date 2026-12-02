/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Single log tag so `adb logcat -s ZertexMod` shows the whole mod. */
final class L {
    static final String TAG = "ZertexMod";

    static void i(String msg) {
        try {
            android.util.Log.i(TAG, msg);
        } catch (Throwable ignored) {
        }
    }

    static void w(String where, Throwable t) {
        try {
            android.util.Log.w(TAG, where + ": " + t);
        } catch (Throwable ignored) {
        }
    }

    private L() {
    }
}
