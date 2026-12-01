package com.chesscom.overlay.overlay

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import com.chesscom.overlay.MainActivity
import com.chesscom.overlay.R
import com.chesscom.overlay.access.ForegroundApp
import com.chesscom.overlay.engine.UciEngine
import com.chesscom.overlay.util.Prefs
import com.chesscom.overlay.vision.BoardDetector
import com.chesscom.overlay.vision.Fen
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class OverlayService : Service() {

    private lateinit var windowManager: WindowManager
    private lateinit var prefs: Prefs
    private lateinit var detector: BoardDetector
    private lateinit var engine: UciEngine

    private val main = Handler(Looper.getMainLooper())
    private val detectExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val engineExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private var overlayView: OverlayView? = null
    private var panel: View? = null
    private var panelParams: WindowManager.LayoutParams? = null
    private var overlayParams: WindowManager.LayoutParams? = null

    private var projection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null

    private var screenWidth = 0
    private var screenHeight = 0
    private var screenDensity = 0

    private var lastFrameAt = 0L
    private var detecting = false
    private var thinking = false

    private var sideToMove = 'w'
    private var lastPlacement = ""
    private var lastFen = ""
    private var lastDetection: BoardDetector.Detection? = null
    private var lastAnalysedFen = ""
    private var pendingPlacement = ""
    private var pendingFrames = 0
    private var calibrationMode = false
    private var destroyed = false

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        prefs = Prefs(this)
        detector = BoardDetector(this)
        engine = UciEngine(File(applicationInfo.nativeLibraryDir, ENGINE_NAME))
        sideToMove = if (prefs.playerWhite) 'w' else 'b'
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }

        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
            ?: Activity.RESULT_CANCELED
        @Suppress("DEPRECATION")
        val resultData = intent?.getParcelableExtra<Intent>(EXTRA_RESULT_DATA)

        startForegroundCompat()
        if (resultCode != Activity.RESULT_OK || resultData == null) {
            toast("Screen capture permission is required")
            stopSelf()
            return START_NOT_STICKY
        }
        if (!Settings.canDrawOverlays(this)) {
            toast("Draw-over-apps permission is required")
            stopSelf()
            return START_NOT_STICKY
        }
        if (!detector.isReady()) {
            toast("Piece templates missing from the APK")
            stopSelf()
            return START_NOT_STICKY
        }

        return try {
            addOverlay()
            addPanel()
            startProjection(resultCode, resultData)
            isRunning = true
            START_NOT_STICKY
        } catch (e: Exception) {
            toast("Overlay failed: ${e.message}")
            stopSelf()
            START_NOT_STICKY
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (projection != null) {
            main.post { restartCapture() }
        }
    }

    override fun onDestroy() {
        destroyed = true
        isRunning = false
        releaseCapture(stopProjection = true)
        engine.close()
        detectExecutor.shutdownNow()
        engineExecutor.shutdownNow()
        overlayView?.let { runCatching { windowManager.removeView(it) } }
        panel?.let { runCatching { windowManager.removeView(it) } }
        overlayView = null
        panel = null
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    // ---------------------------------------------------------------- overlay

    private fun addOverlay() {
        val view = OverlayView(this)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 0
            y = 0
        }
        view.arrowOpacity = prefs.opacity / 100f
        windowManager.addView(view, params)
        overlayView = view
        overlayParams = params
    }

    private fun addPanel() {
        val view = LayoutInflater.from(this).inflate(R.layout.panel_overlay, null)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(16)
            y = dp(150)
        }

        val header = view.findViewById<View>(R.id.panel_header)
        header.setOnTouchListener(object : View.OnTouchListener {
            private var startX = 0
            private var startY = 0
            private var downX = 0f
            private var downY = 0f

            override fun onTouch(v: View, event: MotionEvent): Boolean {
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        downX = event.rawX
                        downY = event.rawY
                        startX = params.x
                        startY = params.y
                        return true
                    }

                    MotionEvent.ACTION_MOVE -> {
                        params.x = startX + (event.rawX - downX).toInt()
                        params.y = startY + (event.rawY - downY).toInt()
                        windowManager.updateViewLayout(view, params)
                        return true
                    }
                }
                return false
            }
        })

        view.findViewById<Button>(R.id.btn_panel_analyse).setOnClickListener {
            analyseNow(force = true)
        }
        view.findViewById<Button>(R.id.btn_panel_calibrate).setOnClickListener {
            if (calibrationMode) finishCalibration(save = false) else beginCalibration()
        }
        view.findViewById<Button>(R.id.btn_panel_save).setOnClickListener {
            finishCalibration(save = true)
        }
        view.findViewById<Button>(R.id.btn_panel_flip).setOnClickListener {
            val detection = lastDetection ?: return@setOnClickListener
            sideToMove = if (sideToMove == 'w') 'b' else 'w'
            lastFen = Fen.build(detection.squares, sideToMove)
            overlayView?.sideToMove = sideToMove
            overlayView?.bestMove = null
            if (prefs.autoAnalyse && sideToMove == playerSide()) {
                analyseNow(force = false)
            } else {
                setPanelStatus("side to move: $sideToMove")
            }
        }
        view.findViewById<Button>(R.id.btn_panel_close).setOnClickListener {
            stopSelf()
        }

        windowManager.addView(view, params)
        panel = view
        panelParams = params
        setPanelStatus("waiting for the board…")
        setPanelEval("")
    }

    private fun setPanelStatus(text: String) {
        panel?.findViewById<TextView>(R.id.tv_panel_status)?.text = text
    }

    private fun setPanelEval(text: String) {
        panel?.findViewById<TextView>(R.id.tv_panel_eval)?.text = text
    }

    // --------------------------------------------------------------- capture

    private fun startProjection(resultCode: Int, data: Intent) {
        val manager = getSystemService(MediaProjectionManager::class.java)
        val mediaProjection = manager.getMediaProjection(resultCode, data)
            ?: throw IllegalStateException("MediaProjection token rejected")
        projection = mediaProjection
        mediaProjection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                main.post { stopSelf() }
            }
        }, main)

        startCaptureThread()
        createVirtualDisplay()
    }

    private fun startCaptureThread() {
        if (captureThread != null) return
        val thread = HandlerThread("chesscom-capture")
        thread.start()
        captureThread = thread
        captureHandler = Handler(thread.looper)
    }

    private fun createVirtualDisplay() {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getRealMetrics(metrics)
        screenWidth = metrics.widthPixels
        screenHeight = metrics.heightPixels
        screenDensity = metrics.densityDpi

        val reader = ImageReader.newInstance(
            screenWidth, screenHeight, PixelFormat.RGBA_8888, 2
        )
        imageReader = reader
        reader.setOnImageAvailableListener({ source ->
            onFrame(source)
        }, captureHandler)

        val display = projection?.createVirtualDisplay(
            "chesscom-overlay",
            screenWidth,
            screenHeight,
            screenDensity,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface,
            null,
            captureHandler
        )
        virtualDisplay = display
        if (display == null) {
            setPanelStatus("screen capture failed")
            stopSelf()
        }
    }

    private fun restartCapture() {
        releaseCapture(stopProjection = false)
        startCaptureThread()
        try {
            createVirtualDisplay()
            setPanelStatus("capture restarted after rotation")
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun releaseCapture(stopProjection: Boolean) {
        captureHandler?.removeCallbacksAndMessages(null)
        virtualDisplay?.release()
        virtualDisplay = null
        imageReader?.close()
        imageReader = null
        captureThread?.quitSafely()
        captureThread = null
        captureHandler = null
        if (stopProjection) {
            projection?.stop()
            projection = null
        }
    }

    private fun onFrame(source: ImageReader) {
        val image = try {
            source.acquireLatestImage()
        } catch (_: Exception) {
            null
        } ?: return

        val bitmap = try {
            imageToBitmap(image)
        } catch (_: Exception) {
            null
        } finally {
            image.close()
        }
        if (bitmap == null) return

        val now = SystemClock.uptimeMillis()
        if (detecting || now - lastFrameAt < FRAME_INTERVAL_MS) {
            bitmap.recycle()
            return
        }
        if (bitmap.width != screenWidth || bitmap.height != screenHeight) {
            bitmap.recycle()
            return
        }
        if (!ForegroundApp.shouldAnalyse(prefs.onlyOnChess)) {
            bitmap.recycle()
            return
        }

        lastFrameAt = now
        detecting = true
        val manual = prefs.calibration()
        detectExecutor.execute {
            val detection = try {
                detector.detect(bitmap, manual, sideToMove)
            } catch (_: Throwable) {
                null
            } finally {
                bitmap.recycle()
            }
            main.post {
                detecting = false
                if (!destroyed) onDetection(detection)
            }
        }
    }

    private fun onDetection(detection: BoardDetector.Detection?) {
        if (detection == null) {
            setPanelStatus("board not found — calibrate or open a game")
            return
        }
        if (!Fen.plausible(detection.squares)) {
            setPanelStatus("board read rejected (invalid position)")
            return
        }

        overlayView?.apply {
            quad = detection.quad
            whiteOnBottom = detection.whiteOnBottom
        }

        val placement = Fen.placement(detection.squares)
        if (placement == lastPlacement) {
            pendingPlacement = ""
            pendingFrames = 0
        } else {
            // A capture animation can look like a legal position for one
            // frame. Require the same read twice before changing the turn.
            if (placement == pendingPlacement) {
                pendingFrames++
            } else {
                pendingPlacement = placement
                pendingFrames = 1
            }
            if (pendingFrames < 2) {
                setPanelStatus("confirming board…")
                return
            }
            if (lastPlacement.isNotEmpty()) sideToMove = opposite(sideToMove)
            lastPlacement = placement
            pendingPlacement = ""
            pendingFrames = 0
            overlayView?.bestMove = null
            overlayView?.cp = null
            overlayView?.mate = null
            overlayView?.depth = 0
            setPanelEval("")
        }

        lastDetection = detection
        lastFen = Fen.build(detection.squares, sideToMove)
        overlayView?.sideToMove = sideToMove
        overlayView?.statusText = if (sideToMove == playerSide()) null else "opponent to move"

        val eval = detection.confidence
        setPanelStatus(
            "board ${if (detection.whiteOnBottom) "white" else "black"} bottom · " +
                "read ${(eval * 100).toInt()}% · ${sideToMove.uppercase()} to move"
        )

        if (prefs.autoAnalyse && sideToMove == playerSide() && lastFen != lastAnalysedFen) {
            analyseNow(force = false)
        }
    }

    private fun analyseNow(force: Boolean) {
        if (thinking) return
        if (lastFen.isEmpty()) {
            setPanelStatus("no position yet — let the board settle")
            return
        }
        if (!force && sideToMove != playerSide()) {
            setPanelStatus("opponent to move — tap Flip side to move")
            return
        }
        if (!force && lastFen == lastAnalysedFen) return

        thinking = true
        val fen = lastFen
        val sideAtRequest = sideToMove
        lastAnalysedFen = fen
        val depth = prefs.depth
        val movetime = (depth * 180).coerceIn(700, 6000)
        setPanelStatus("thinking d$depth…")
        overlayView?.statusText = "thinking…"

        engineExecutor.execute {
            val result = try {
                if (!engine.start()) null
                else engine.analyse(fen, depth, movetime)
            } catch (_: Throwable) {
                null
            }
            main.post {
                thinking = false
                overlayView?.statusText = null
                if (destroyed) return@post
                if (result?.bestMove == null) {
                    setPanelStatus("engine returned no move")
                    setPanelEval("")
                    return@post
                }
                val move = result.bestMove
                overlayView?.apply {
                    bestMove = move
                    cp = result.cp
                    mate = result.mate
                    this.depth = result.depth
                    sideToMove = sideAtRequest
                }
                setPanelStatus("best move for ${if (sideAtRequest == 'w') "White" else "Black"}")
                setPanelEval(
                    "${move.substring(0, 4)}  ${formatEval(result.cp, result.mate, sideAtRequest)}" +
                        "  d${result.depth}"
                )
            }
        }
    }

    // ----------------------------------------------------------- calibration

    private fun beginCalibration() {
        val view = overlayView ?: return
        calibrationMode = true
        view.startCalibration(view.quad)
        setOverlayTouchable(true)
        panel?.findViewById<Button>(R.id.btn_panel_save)?.visibility = View.VISIBLE
        panel?.findViewById<Button>(R.id.btn_panel_calibrate)?.text = "Cancel"
        setPanelStatus("drag the four corners onto the board")
    }

    private fun finishCalibration(save: Boolean) {
        val view = overlayView ?: return
        val corners = view.calibrationCorners()
        if (save && corners != null && screenWidth > 0 && screenHeight > 0) {
            val normalised = FloatArray(8) { i ->
                if (i % 2 == 0) corners[i] / screenWidth else corners[i] / screenHeight
            }
            prefs.saveCalibration(normalised)
            lastPlacement = ""
            lastFen = ""
            lastAnalysedFen = ""
            lastDetection = null
            view.quad = com.chesscom.overlay.vision.Quad.fromArray(corners)
            setPanelStatus("calibration saved")
        } else if (!save) {
            setPanelStatus("calibration cancelled")
        }
        view.stopCalibration()
        calibrationMode = false
        setOverlayTouchable(false)
        panel?.findViewById<Button>(R.id.btn_panel_save)?.visibility = View.GONE
        panel?.findViewById<Button>(R.id.btn_panel_calibrate)?.text = "Calibrate"
    }

    private fun setOverlayTouchable(touchable: Boolean) {
        val view = overlayView ?: return
        val params = overlayParams ?: return
        val touchFlag = if (touchable) 0 else WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
        params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or touchFlag
        windowManager.updateViewLayout(view, params)
    }

    // -------------------------------------------------------------- plumbing

    private fun imageToBitmap(image: Image): Bitmap {
        val plane = image.planes[0]
        val buffer = plane.buffer
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride
        val rowPadding = rowStride - pixelStride * image.width
        val wide = Bitmap.createBitmap(
            image.width + rowPadding / pixelStride,
            image.height,
            Bitmap.Config.ARGB_8888
        )
        buffer.rewind()
        wide.copyPixelsFromBuffer(buffer)
        if (rowPadding == 0) return wide
        val cropped = Bitmap.createBitmap(wide, 0, 0, image.width, image.height)
        wide.recycle()
        return cropped
    }

    private fun playerSide(): Char = if (prefs.playerWhite) 'w' else 'b'

    private fun opposite(side: Char): Char = if (side == 'w') 'b' else 'w'

    private fun formatEval(cp: Int?, mate: Int?, side: Char): String {
        val whiteMate = mate?.let { if (side == 'w') it > 0 else it < 0 }
        if (mate != null && mate != 0) {
            val signed = if (whiteMate == true) mate else -mate
            return "#$signed"
        }
        if (cp == null) return "—"
        val white = if (side == 'w') cp else -cp
        return String.format("%+.2f", white / 100.0)
    }

    private fun startForegroundCompat() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher)
            .setContentTitle(getString(R.string.notification_title))
            .setContentText(getString(R.string.notification_text))
            .setContentIntent(open)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.notification_channel),
            NotificationManager.IMPORTANCE_LOW
        )
        manager.createNotificationChannel(channel)
    }

    private fun toast(message: String) {
        main.post { Toast.makeText(applicationContext, message, Toast.LENGTH_LONG).show() }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        @Volatile
        var isRunning = false
            private set

        const val ACTION_STOP = "com.chesscom.overlay.STOP"
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"

        private const val CHANNEL_ID = "chesscom-overlay"
        private const val NOTIFICATION_ID = 67
        private const val ENGINE_NAME = "libstockfish.so"
        private const val FRAME_INTERVAL_MS = 650L
    }
}
