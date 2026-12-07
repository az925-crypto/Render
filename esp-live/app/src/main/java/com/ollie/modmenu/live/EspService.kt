package com.ollie.modmenu.live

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
import android.graphics.Canvas
import android.graphics.PixelFormat
import android.graphics.Rect
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.WindowManager
import com.ollie.modmenu.MainActivity
import com.ollie.modmenu.config.ConfigSnapshot
import com.ollie.modmenu.config.ConfigurationManager

/**
 * Live ESP pipeline: display capture -> YOLO -> tracker -> overlay.
 *
 * Foreground service of type mediaProjection. No game process, memory or input
 * access: the game is observed only through the platform screen capture API.
 */
class EspService : Service() {

    companion object {
        private const val ACTION_START = "com.ollie.modmenu.live.action.START"
        private const val ACTION_STOP = "com.ollie.modmenu.live.action.STOP"
        private const val ACTION_REFRESH = "com.ollie.modmenu.live.action.REFRESH"
        private const val EXTRA_RESULT_CODE = "result_code"
        private const val EXTRA_RESULT_DATA = "result_data"
        private const val CHANNEL_ID = "esp_service"
        private const val NOTIFICATION_ID = 41

        fun start(context: Context, resultCode: Int, data: Intent) {
            val intent = Intent(context, EspService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_RESULT_CODE, resultCode)
                putExtra(EXTRA_RESULT_DATA, data)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun refresh(context: Context) {
            val intent = Intent(context, EspService::class.java).setAction(ACTION_REFRESH)
            runCatching { context.startService(intent) }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, EspService::class.java))
        }
    }

    private lateinit var config: ConfigurationManager
    @Volatile private var snapshot: ConfigSnapshot = ConfigSnapshot.defaults()

    private lateinit var workerThread: HandlerThread
    private lateinit var worker: Handler

    private var projection: MediaProjection? = null
    private var screenSource: ScreenSource? = null
    private var detector: YoloDetector? = null
    private var overlayView: EspOverlayView? = null
    private var overlayAdded = false

    private val tracker = BoxTracker()
    private val frameLock = Any()
    private var captureWidth = 0
    private var captureHeight = 0

    private var tileBitmap: Bitmap? = null
    private var tileCanvas: Canvas? = null
    private var tileIndex = 0

    private var frames = 0
    private var fpsWindowStartNs = System.nanoTime()

    override fun onCreate() {
        super.onCreate()
        config = ConfigurationManager(this)
        config.load()
        snapshot = config.current()
        workerThread = HandlerThread("esp-worker").also { it.start() }
        worker = Handler(workerThread.looper)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                startForegroundCompat()
                startProjection(intent)
            }
            ACTION_REFRESH -> {
                config.load()
                snapshot = config.current()
                if (!snapshot.espBotEnabled && !snapshot.espPlayerEnabled && projection == null) {
                    stopSelf()
                } else {
                    applyLiveConfig()
                }
            }
            ACTION_STOP -> stopSelf()
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startProjection(intent: Intent) {
        if (projection != null) return

        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
        @Suppress("DEPRECATION")
        val data = intent.getParcelableExtra(EXTRA_RESULT_DATA) as? Intent
        if (data == null) {
            EspState.lastError = "missing capture consent"
            stopSelf()
            return
        }

        val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val mediaProjection = try {
            manager.getMediaProjection(resultCode, data)
        } catch (t: Throwable) {
            EspState.lastError = "projection: ${t.message}"
            stopSelf()
            return
        }
        if (mediaProjection == null) {
            EspState.lastError = "projection unavailable"
            stopSelf()
            return
        }

        projection = mediaProjection
        mediaProjection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                stopSelf()
            }
        }, worker)

        ensureOverlay()
        worker.post {
            rebuildCapture()
            ensureDetector()
        }
    }

    private fun ensureOverlay() {
        if (overlayAdded) return
        if (!Settings.canDrawOverlays(this)) {
            EspState.lastError = "overlay permission missing"
            stopSelf()
            return
        }

        val view = EspOverlayView(this)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.START
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            params.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }

        try {
            (getSystemService(Context.WINDOW_SERVICE) as WindowManager).addView(view, params)
            overlayView = view
            overlayAdded = true
            view.applyStyle(snapshot)
        } catch (t: Throwable) {
            EspState.lastError = "overlay: ${t.message}"
            stopSelf()
        }
    }

    /** Runs on the worker thread. Re-creates the capture at the current display geometry. */
    private fun rebuildCapture() {
        val mediaProjection = projection ?: return
        stopSource()

        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        val display = (getSystemService(Context.WINDOW_SERVICE) as WindowManager).defaultDisplay
        @Suppress("DEPRECATION")
        display.getRealMetrics(metrics)
        val width = metrics.widthPixels
        val height = metrics.heightPixels
        if (width <= 0 || height <= 0) return

        captureWidth = width
        captureHeight = height
        tileBitmap = Bitmap.createBitmap(width / 2, height / 2, Bitmap.Config.ARGB_8888)
        tileCanvas = Canvas(tileBitmap!!)

        screenSource = try {
            ScreenSource(this, mediaProjection, width, height, worker) { frame -> onFrame(frame) }
        } catch (t: Throwable) {
            EspState.lastError = "capture: ${t.message}"
            stopSelf()
            return
        }
        EspState.running = true
        EspState.lastError = null
    }

    private fun ensureDetector() {
        val current = snapshot
        val existing = detector
        if (existing == null) {
            detector = try {
                YoloDetector(this, current.inferenceSize)
            } catch (t: Throwable) {
                EspState.lastError = "model: ${t.message}"
                stopSelf()
                null
            }
        } else {
            existing.setInputSize(current.inferenceSize)
        }
    }

    /** Runs on the worker thread, once per captured frame. */
    private fun onFrame(frame: Bitmap) {
        // Serialised against stopSource(): teardown must not recycle the frame
        // or the tile bitmap while an inference pass is still reading them.
        synchronized(frameLock) {
            if (!frame.isRecycled) processFrame(frame)
        }
    }

    private fun processFrame(frame: Bitmap) {
        val active = detector ?: return
        val current = snapshot
        val startNs = System.nanoTime()

        var detections = active.detect(frame, current.confidenceThreshold)

        if (current.autoAimEnabled) {
            // Precision scan: one quadrant per frame, rotating. Doubles the
            // effective pixel density on distant targets at ~1 extra inference.
            val tile = tileBitmap
            val canvas = tileCanvas
            if (tile != null && canvas != null && !tile.isRecycled) {
                val tileWidth = tile.width
                val tileHeight = tile.height
                if (tileWidth > 1 && tileHeight > 1 &&
                    frame.width >= tileWidth && frame.height >= tileHeight
                ) {
                    val index = tileIndex and 3
                    tileIndex++
                    val srcX = (index and 1) * tileWidth
                    val srcY = (index shr 1) * tileHeight
                    if (srcX + tileWidth <= frame.width && srcY + tileHeight <= frame.height) {
                        canvas.drawBitmap(
                            frame,
                            Rect(srcX, srcY, srcX + tileWidth, srcY + tileHeight),
                            Rect(0, 0, tileWidth, tileHeight),
                            null
                        )
                        val tileDetections = active.detect(tile, current.confidenceThreshold).map {
                            FrameBox(
                                it.left + srcX,
                                it.top + srcY,
                                it.right + srcX,
                                it.bottom + srcY,
                                it.score
                            )
                        }
                        detections = DetectionMath.nms(detections + tileDetections, 0.45f, 32)
                    }
                }
            }
        }

        val tracks = tracker.update(detections)
        val latency = ((System.nanoTime() - startNs) / 1_000_000L).toInt()

        frames++
        val now = System.nanoTime()
        if (now - fpsWindowStartNs >= 500_000_000L) {
            val elapsed = (now - fpsWindowStartNs).toFloat()
            EspState.fps = frames * 1_000_000_000f / elapsed
            EspState.latencyMs = latency
            EspState.targets = tracks.size
            frames = 0
            fpsWindowStartNs = now
        }

        val overlay = overlayView
        val width = captureWidth
        val height = captureHeight
        if (overlay != null) {
            overlay.post { overlay.render(tracks, width, height, snapshot) }
        }
    }

    private fun applyLiveConfig() {
        val current = snapshot
        worker.post { detector?.setInputSize(current.inferenceSize) }
        val overlay = overlayView ?: return
        overlay.post { overlay.applyStyle(snapshot) }
    }

    private fun stopSource() {
        synchronized(frameLock) {
            screenSource?.close()
            screenSource = null
            tracker.reset()
            tileBitmap?.let { if (!it.isRecycled) it.recycle() }
            tileBitmap = null
            tileCanvas = null
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (projection == null) return
        worker.postDelayed({
            if (projection != null) rebuildCapture()
        }, 500L)
    }

    override fun onDestroy() {
        EspState.running = false
        EspState.fps = 0f
        EspState.targets = 0
        EspState.latencyMs = 0
        stopSource()
        detector?.close()
        detector = null
        overlayView?.let { view ->
            runCatching {
                (getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(view)
            }
        }
        overlayView = null
        overlayAdded = false
        projection?.stop()
        projection = null
        workerThread.quitSafely()
        @Suppress("DEPRECATION")
        stopForeground(true)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun startForegroundCompat() {
        ensureChannel()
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

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "ESP service",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Screen capture and box overlay"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, EspService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setContentTitle("ESP active")
            .setContentText("Screen scan running — boxes drawn over the game")
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stop)
            .build()
    }
}
