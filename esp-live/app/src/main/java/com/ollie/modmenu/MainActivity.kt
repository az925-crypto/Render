package com.ollie.modmenu

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.PixelFormat
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Display
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import com.ollie.modmenu.config.ConfigSnapshot
import com.ollie.modmenu.config.ConfigurationManager
import com.ollie.modmenu.config.LoadResult
import com.ollie.modmenu.core.RuntimeStats
import com.ollie.modmenu.live.EspService
import com.ollie.modmenu.live.EspState
import com.ollie.modmenu.ui.OverlayRoot

class MainActivity : Activity() {

    companion object {
        private const val REQ_IMAGE = 1001
        private const val REQ_OVERLAY = 1002
        private const val REQ_OVERLAY_ESP = 1003
        private const val REQ_CAPTURE = 1004
        private const val REQ_NOTIFICATIONS = 1005
    }

    private lateinit var config: ConfigurationManager
    private lateinit var root: OverlayRoot
    private lateinit var stats: RuntimeStats

    private var overlayWindowManager: WindowManager? = null
    private var floatingAttached = false
    private var permissionLabel = "not-required"
    private var pendingEspStart = false

    private val statsTicker = object : Runnable {
        override fun run() {
            root.menuPanel.refreshStats(stats, config.current().overlayMode)
            root.postDelayed(this, 1000L)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        config = ConfigurationManager(this)
        val loadResult = config.load()
        stats = RuntimeStats()
        root = OverlayRoot(this)

        wireCallbacks()
        setContentView(root)
        root.post { root.setBounds(root.width, root.height) }

        applyMode(config.current().overlayMode)
        applySnapshot()

        if (config.current().overlayMode == ConfigSnapshot.MODE_IN_APP) {
            // The in-app host has no content of its own. Open the menu so launch
            // shows the controls instead of an empty surface with one button.
            root.post {
                if (!root.isPanelOpen) root.expandPanel()
            }
        }

        when (loadResult) {
            LoadResult.REPAIRED -> root.showBanner("Invalid stored value — defaults restored")
            LoadResult.RESET_BY_VERSION, LoadResult.FAILED -> root.showBanner("Configuration reset to defaults")
            LoadResult.OK -> Unit
        }
    }

    private fun wireCallbacks() {
        root.menuPanel.onFeatureToggle = { key, value ->
            if (!config.commit(key, value)) {
                root.showBanner("Preference write failed")
            } else {
                stats.recordToggleChange()
                applySnapshot()
                val snapshot = config.current()
                val anyEsp = snapshot.espBotEnabled || snapshot.espPlayerEnabled
                if (anyEsp) {
                    if (EspState.running) {
                        EspService.refresh(this)
                    } else {
                        requestEspStart()
                    }
                } else {
                    EspService.stop(this)
                }
            }
        }

        root.menuPanel.onSettingCommit = { key, value ->
            handleSetting(key, value)
        }

        root.menuPanel.onSettingsExpanded = { value ->
            if (!config.commit(ConfigurationManager.KEY_SETTINGS_EXPANDED, value)) {
                root.showBanner("Preference write failed")
            }
        }

        root.menuPanel.onRequestImage = { launchImagePicker() }
        root.menuPanel.onResetStats = {
            stats.reset()
            applySnapshot()
        }
        root.menuPanel.onRestoreDefaults = { confirmRestoreDefaults() }
    }

    private fun handleSetting(key: String, value: Any) {
        if (key == ConfigurationManager.KEY_MODE) {
            val mode = value as String
            if (mode == ConfigSnapshot.MODE_FLOATING && !Settings.canDrawOverlays(this)) {
                config.commit(ConfigurationManager.KEY_MODE, ConfigSnapshot.MODE_IN_APP)
                applySnapshot()
                root.showBanner("Overlay permission required — using in-app mode")
                requestOverlayPermission(REQ_OVERLAY)
                return
            }
            if (config.commit(key, mode)) {
                applyMode(mode)
                applySnapshot()
            }
            return
        }

        if (!config.commit(key, value)) {
            root.showBanner("Preference write failed")
            return
        }
        applySnapshot()
        if (EspState.running) EspService.refresh(this)
    }

    private fun applySnapshot() {
        val snapshot = config.current()
        permissionLabel = when {
            snapshot.overlayMode == ConfigSnapshot.MODE_FLOATING && Settings.canDrawOverlays(this) -> "granted"
            snapshot.overlayMode == ConfigSnapshot.MODE_FLOATING -> "missing"
            else -> "not-required"
        }
        root.applyAlpha(snapshot.overlayAlpha)
        root.menuPanel.apply(snapshot, stats, snapshot.overlayMode, permissionLabel)
        root.reanchor()
    }

    private fun applyMode(mode: String) {
        if (mode == ConfigSnapshot.MODE_FLOATING && Settings.canDrawOverlays(this)) {
            try {
                if (!floatingAttached) {
                    val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                    overlayWindowManager = wm
                    val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    } else {
                        @Suppress("DEPRECATION")
                        WindowManager.LayoutParams.TYPE_PHONE
                    }
                    val lp = WindowManager.LayoutParams(
                        WindowManager.LayoutParams.WRAP_CONTENT,
                        WindowManager.LayoutParams.WRAP_CONTENT,
                        type,
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                            WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
                        PixelFormat.TRANSLUCENT
                    )
                    lp.gravity = Gravity.TOP or Gravity.START
                    lp.x = 0
                    lp.y = 0

                    (root.parent as? ViewGroup)?.removeView(root)
                    wm.addView(root, lp)
                    floatingAttached = true
                    root.setMode(true)
                    root.post {
                        val metrics = android.util.DisplayMetrics()
                        @Suppress("DEPRECATION")
                        val display: Display = wm.defaultDisplay
                        display.getMetrics(metrics)
                        root.setBounds(metrics.widthPixels, metrics.heightPixels)
                    }
                }
                return
            } catch (e: Exception) {
                fallbackToInApp("Overlay attach failed")
                return
            }
        }

        if (floatingAttached) {
            try {
                overlayWindowManager?.removeView(root)
            } catch (e: Exception) {
                // View may already be detached; continue with in-app reattach.
            }
            floatingAttached = false
        }
        if (root.parent == null) setContentView(root)
        root.setMode(false)
        root.post { root.setBounds(root.width, root.height) }
    }

    private fun fallbackToInApp(message: String) {
        config.commit(ConfigurationManager.KEY_MODE, ConfigSnapshot.MODE_IN_APP)
        if (floatingAttached) {
            try {
                overlayWindowManager?.removeView(root)
            } catch (e: Exception) {
                // Ignore; reattach below.
            }
            floatingAttached = false
        }
        if (root.parent == null) setContentView(root)
        root.setMode(false)
        applySnapshot()
        root.showBanner(message)
        root.post { root.setBounds(root.width, root.height) }
    }

    /**
     * Starts the live ESP. Overlay permission is required before capture; the
     * screen-capture consent is requested only after the overlay is granted.
     */
    private fun requestEspStart() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
        }

        if (!Settings.canDrawOverlays(this)) {
            pendingEspStart = true
            requestOverlayPermission(REQ_OVERLAY_ESP)
            return
        }
        launchCaptureConsent()
    }

    private fun launchCaptureConsent() {
        val manager = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        try {
            startActivityForResult(manager.createScreenCaptureIntent(), REQ_CAPTURE)
        } catch (e: Exception) {
            revertEsp("Screen capture unavailable")
        }
    }

    private fun revertEsp(message: String) {
        config.commit(ConfigurationManager.KEY_ESP_BOT, false)
        config.commit(ConfigurationManager.KEY_ESP_PLAYER, false)
        applySnapshot()
        root.showBanner(message)
    }

    private fun requestOverlayPermission(requestCode: Int) {
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:$packageName")
        )
        startActivityForResult(intent, requestCode)
    }

    private fun launchImagePicker() {
        val picker = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
        }
        startActivityForResult(Intent.createChooser(picker, "Choose test image"), REQ_IMAGE)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_CAPTURE) {
            if (resultCode == RESULT_OK && data != null) {
                EspService.start(this, resultCode, data)
                root.showBanner("ESP starting — open the game")
            } else {
                revertEsp("Screen capture not granted")
            }
            return
        }

        if (requestCode == REQ_OVERLAY) {
            if (Settings.canDrawOverlays(this)) {
                config.commit(ConfigurationManager.KEY_MODE, ConfigSnapshot.MODE_FLOATING)
                applyMode(ConfigSnapshot.MODE_FLOATING)
                applySnapshot()
            } else {
                fallbackToInApp("Overlay unavailable — using in-app mode")
            }
            return
        }

        if (requestCode == REQ_OVERLAY_ESP) {
            val granted = Settings.canDrawOverlays(this)
            val shouldStart = pendingEspStart
            pendingEspStart = false
            if (granted && shouldStart) {
                launchCaptureConsent()
            } else if (!granted) {
                revertEsp("Overlay permission required for ESP")
            }
            return
        }

        if (requestCode == REQ_IMAGE && resultCode == RESULT_OK) {
            val uri = data?.data
            val bitmap = if (uri == null) null else decodeImage(uri)
            if (bitmap == null) {
                root.showBanner("Image decode failed")
                return
            }
            root.menuPanel.setImage(bitmap)
            stats.recordImageLoad()
            applySnapshot()
        }
    }

    private fun decodeImage(uri: Uri): Bitmap? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, bounds)
            }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            val maxDimension = 1280
            var sample = 1
            while (maxOf(bounds.outWidth / sample, bounds.outHeight / sample) > maxDimension) {
                sample *= 2
            }
            val options = BitmapFactory.Options().apply { inSampleSize = sample }
            contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, options)
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun confirmRestoreDefaults() {
        AlertDialog.Builder(this)
            .setTitle("Restore defaults")
            .setMessage("Restore all settings to defaults and stop the live ESP?")
            .setPositiveButton("Confirm") { _, _ ->
                EspService.stop(this)
                if (config.resetAll()) {
                    stats.reset()
                    applyMode(ConfigSnapshot.MODE_IN_APP)
                    applySnapshot()
                    root.showBanner("Defaults restored")
                } else {
                    root.showBanner("Preference write failed")
                }
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    override fun onStart() {
        super.onStart()
        applyMode(config.current().overlayMode)
        applySnapshot()
    }

    override fun onResume() {
        super.onResume()
        root.removeCallbacks(statsTicker)
        root.postDelayed(statsTicker, 1000L)

        val mode = config.current().overlayMode
        if (mode == ConfigSnapshot.MODE_FLOATING && !Settings.canDrawOverlays(this)) {
            fallbackToInApp("Overlay permission revoked — using in-app mode")
        }
        val snapshot = config.current()
        if ((snapshot.espBotEnabled || snapshot.espPlayerEnabled) && !EspState.running) {
            root.showBanner("ESP idle — toggle it again to start capture")
        }
    }

    override fun onPause() {
        root.removeCallbacks(statsTicker)
        super.onPause()
    }

    override fun onStop() {
        config.flush()
        super.onStop()
    }

    override fun onDestroy() {
        if (floatingAttached) {
            try {
                overlayWindowManager?.removeView(root)
            } catch (e: Exception) {
                // Ignore; activity is being destroyed.
            }
            floatingAttached = false
        }
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        root.resetLayout()
        if (floatingAttached) {
            val wm = overlayWindowManager ?: return
            root.post {
                val metrics = android.util.DisplayMetrics()
                @Suppress("DEPRECATION")
                val display: Display = wm.defaultDisplay
                display.getMetrics(metrics)
                root.setBounds(metrics.widthPixels, metrics.heightPixels)
            }
        } else {
            root.post { root.setBounds(root.width, root.height) }
        }
    }

    override fun onBackPressed() {
        if (root.isPanelOpen) {
            root.collapsePanel()
        } else {
            super.onBackPressed()
        }
    }
}
