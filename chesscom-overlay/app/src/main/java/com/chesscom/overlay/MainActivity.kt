package com.chesscom.overlay

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.SwitchCompat
import androidx.core.content.ContextCompat
import com.chesscom.overlay.access.ChessAccessibilityService
import com.chesscom.overlay.access.ForegroundApp
import com.chesscom.overlay.overlay.OverlayService
import com.chesscom.overlay.util.Prefs
import com.chesscom.overlay.vision.BoardDetector
import com.chesscom.overlay.vision.Fen
import java.io.File
import java.util.concurrent.Executors

class MainActivity : AppCompatActivity() {

    private lateinit var prefs: Prefs
    private val selfTestExecutor = Executors.newSingleThreadExecutor()

    private val projectionLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode != Activity.RESULT_OK || result.data == null) {
            toast("Screen capture permission denied")
            return@registerForActivityResult
        }
        val intent = Intent(this, OverlayService::class.java)
            .putExtra(OverlayService.EXTRA_RESULT_CODE, result.resultCode)
            .putExtra(OverlayService.EXTRA_RESULT_DATA, result.data)
        ContextCompat.startForegroundService(this, intent)
        toast("Overlay starting — open chess.com")
        refreshStatus()
    }

    private val notificationLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) {
        requestProjection()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        prefs = Prefs(this)
        bindSettings()
        bindActions()
    }

    override fun onResume() {
        super.onResume()
        refreshStatus()
    }

    override fun onDestroy() {
        selfTestExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun bindActions() {
        findViewById<Button>(R.id.btn_overlay).setOnClickListener {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
            )
        }
        findViewById<Button>(R.id.btn_accessibility).setOnClickListener {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        }
        findViewById<Button>(R.id.btn_start).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                toast("Grant draw-over-apps first")
                return@setOnClickListener
            }
            if (!engineInstalled()) {
                toast("Stockfish binary missing from the APK")
                return@setOnClickListener
            }
            requestProjectionWithNotification()
        }
        findViewById<Button>(R.id.btn_stop).setOnClickListener {
            stopService(Intent(this, OverlayService::class.java))
            toast("Overlay stopped")
            refreshStatus()
        }
        findViewById<Button>(R.id.btn_side).setOnClickListener {
            prefs.playerWhite = !prefs.playerWhite
            bindSideButton()
        }
        findViewById<Button>(R.id.btn_selftest).setOnClickListener {
            runSelfTest()
        }
    }

    private fun bindSettings() {
        val depthLabel = findViewById<TextView>(R.id.tv_depth)
        val depthBar = findViewById<SeekBar>(R.id.seek_depth)
        depthBar.progress = (prefs.depth - 6).coerceIn(0, 14)
        depthLabel.text = "Search depth: ${prefs.depth}"
        depthBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar?, progress: Int, fromUser: Boolean) {
                val depth = progress + 6
                prefs.depth = depth
                depthLabel.text = "Search depth: $depth"
            }

            override fun onStartTrackingTouch(bar: SeekBar?) = Unit
            override fun onStopTrackingTouch(bar: SeekBar?) = Unit
        })

        val opacityLabel = findViewById<TextView>(R.id.tv_opacity)
        val opacityBar = findViewById<SeekBar>(R.id.seek_opacity)
        opacityBar.progress = prefs.opacity.coerceIn(20, 100)
        opacityLabel.text = "Arrow opacity: ${prefs.opacity}%"
        opacityBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar?, progress: Int, fromUser: Boolean) {
                val value = progress.coerceIn(20, 100)
                prefs.opacity = value
                opacityLabel.text = "Arrow opacity: $value%"
            }

            override fun onStartTrackingTouch(bar: SeekBar?) = Unit
            override fun onStopTrackingTouch(bar: SeekBar?) = Unit
        })

        val auto = findViewById<SwitchCompat>(R.id.switch_auto)
        auto.isChecked = prefs.autoAnalyse
        auto.setOnCheckedChangeListener { _, checked -> prefs.autoAnalyse = checked }

        val onlyChess = findViewById<SwitchCompat>(R.id.switch_chess_only)
        onlyChess.isChecked = prefs.onlyOnChess
        onlyChess.setOnCheckedChangeListener { _, checked -> prefs.onlyOnChess = checked }

        bindSideButton()
    }

    private fun bindSideButton() {
        findViewById<Button>(R.id.btn_side).text =
            if (prefs.playerWhite) "I play White" else "I play Black"
    }

    private fun requestProjectionWithNotification() {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            notificationLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            requestProjection()
        }
    }

    private fun requestProjection() {
        val manager = getSystemService(MediaProjectionManager::class.java)
        projectionLauncher.launch(manager.createScreenCaptureIntent())
    }

    private fun refreshStatus() {
        val overlay = findViewById<TextView>(R.id.tv_overlay_status)
        overlay.text = if (Settings.canDrawOverlays(this)) {
            "Draw-over-apps: granted"
        } else {
            "Draw-over-apps: not granted"
        }

        val capture = findViewById<TextView>(R.id.tv_capture_status)
        capture.text = if (OverlayService.isRunning) {
            "Screen capture + overlay: running"
        } else {
            "Screen capture: not started"
        }

        val access = findViewById<TextView>(R.id.tv_access_status)
        access.text = if (accessibilityEnabled()) {
            "Accessibility watcher: on" + if (ForegroundApp.chessVisible) " (chess.com)" else ""
        } else {
            "Accessibility watcher: off"
        }

        val engine = findViewById<TextView>(R.id.tv_engine_status)
        val binary = File(applicationInfo.nativeLibraryDir, "libstockfish.so")
        engine.text = when {
            Build.VERSION.SDK_INT < 29 ->
                "Stockfish: needs Android 10+ (API 29)"
            engineInstalled() ->
                "Stockfish: bundled (${binary.length() / (1024 * 1024)} MB)"
            else ->
                "Stockfish: not bundled in this build"
        }
    }

    private fun runSelfTest() {
        val output = findViewById<TextView>(R.id.tv_selftest)
        output.text = "reading bundled screenshot…"
        selfTestExecutor.execute {
            val verdict = try {
                val bitmap = assets.open("selftest_board.png").use {
                    BitmapFactory.decodeStream(it)
                } ?: throw IllegalStateException("asset missing")
                val detector = BoardDetector(this)
                val result = detector.detect(bitmap, null, 'w')
                bitmap.recycle()
                if (result == null) {
                    "FAIL — board not detected"
                } else {
                    val expected = Fen.build(startSquares(), 'w')
                    val placementOk = Fen.placement(result.squares) == Fen.placement(startSquares())
                    "detected=${result.whiteOnBottom}\n" +
                        "confidence=${(result.confidence * 100).toInt()}%\n" +
                        "fen=${result.fen}\n" +
                        "expected=$expected\n" +
                        "placement=${if (placementOk) "MATCH" else "DIFFERS"}"
                }
            } catch (e: Exception) {
                "FAIL — ${e.message}"
            }
            runOnUiThread { output.text = verdict }
        }
    }

    private fun startSquares(): CharArray {
        val back = "rnbqkbnr".toCharArray()
        val pawns = "pppppppp".toCharArray()
        val squares = CharArray(64) { '.' }
        for (i in 0 until 8) {
            squares[i] = back[i].lowercaseChar()
            squares[8 + i] = pawns[i].lowercaseChar()
            squares[48 + i] = pawns[i].uppercaseChar()
            squares[56 + i] = back[i].uppercaseChar()
        }
        return squares
    }

    private fun accessibilityEnabled(): Boolean {
        val expected = ComponentName(this, ChessAccessibilityService::class.java)
            .flattenToString()
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        return enabled.split(':').any { it.equals(expected, ignoreCase = true) }
    }

    private fun engineInstalled(): Boolean =
        File(applicationInfo.nativeLibraryDir, "libstockfish.so").isFile

    private fun toast(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }
}
