package com.chesscom.overlay.access

/**
 * The accessibility service is the only supported way to learn which package
 * owns the foreground window. The watcher is optional: when it has never
 * connected, the capture pipeline analyses every frame.
 */
object ForegroundApp {
    const val CHESS_PACKAGE = "com.chess"

    @Volatile
    var currentPackage: String? = null
        private set

    @Volatile
    var trackerConnected: Boolean = false
        private set

    @Volatile
    var chessVisible: Boolean = false
        private set

    fun update(packageName: String?) {
        currentPackage = packageName
        chessVisible = packageName == CHESS_PACKAGE
    }

    fun connect() {
        trackerConnected = true
    }

    fun disconnect() {
        trackerConnected = false
        currentPackage = null
        chessVisible = false
    }

    fun shouldAnalyse(onlyOnChess: Boolean): Boolean {
        if (!onlyOnChess) return true
        if (!trackerConnected) return true
        return chessVisible
    }
}
