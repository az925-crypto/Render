package com.chessmod;

/** Single log tag so `adb logcat -s ChessMod` shows the whole mod. */
final class L {
    static final String TAG = "ChessMod";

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
