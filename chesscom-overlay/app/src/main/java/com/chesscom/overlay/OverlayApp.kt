package com.chesscom.overlay

import android.app.Application
import org.opencv.android.OpenCVLoader

class OverlayApp : Application() {

    override fun onCreate() {
        super.onCreate()
        // initLocal() loads the bundled OpenCV native libraries. The fallback
        // covers older AAR packaging where only the raw loader is exposed.
        try {
            if (!OpenCVLoader.initLocal()) {
                System.loadLibrary("opencv_java4")
            }
        } catch (_: Throwable) {
            try {
                System.loadLibrary("opencv_java4")
            } catch (_: Throwable) {
                // The activity shows a clear error when OpenCV is unavailable.
            }
        }
    }
}
