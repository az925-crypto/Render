package com.ollie.modmenu.ui

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.ollie.modmenu.config.ConfigSnapshot
import com.ollie.modmenu.config.ConfigurationManager
import com.ollie.modmenu.core.RuntimeStats
import com.ollie.modmenu.core.UiDp

/** Collapsible menu body. Owns feature rows, settings, preview and footer. */
class MenuPanel(context: Context) : ScrollView(context) {

    var onCollapse: (() -> Unit)? = null
    var onFeatureToggle: ((String, Boolean) -> Unit)? = null
    var onSettingCommit: ((String, Any) -> Unit)? = null
    var onSettingsExpanded: ((Boolean) -> Unit)? = null
    var onRequestImage: (() -> Unit)? = null
    var onResetStats: (() -> Unit)? = null
    var onRestoreDefaults: (() -> Unit)? = null

    private val content = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        setBackgroundColor(0xFF0A141B.toInt())
    }

    private val espBotRow = ToggleRowView(context)
    private val espPlayerRow = ToggleRowView(context)
    private val autoAimRow = ToggleRowView(context)
    private val settings = ExpandableSectionView(context)
    private val detection = DetectionBoxView(context)
    private val footer = StatusFooter(context)

    private val modeRow = ToggleRowView(context)
    private val trackIdsRow = ToggleRowView(context)
    private val confidenceSlider = SliderRowView(context)
    private val alphaSlider = SliderRowView(context)
    private val inferenceSpinner = SpinnerRow(context)
    private val botSwatch = TextView(context)
    private val playerSwatch = TextView(context)

    private var permissionLabel = "not-required"

    init {
        setBackgroundColor(0xDD0A141B.toInt())
        val pad = UiDp.px(context, 8f)
        setPadding(pad, pad, pad, pad)

        addHeader()
        content.addView(divider())
        content.addView(espBotRow)
        content.addView(divider())
        content.addView(espPlayerRow)
        content.addView(divider())
        content.addView(autoAimRow)
        content.addView(divider())

        buildSettings()
        content.addView(settings)

        detection.layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            UiDp.px(context, 150f)
        )
        content.addView(detection)
        content.addView(footer)

        addView(content)

        wireFeature(espBotRow, ConfigurationManager.KEY_ESP_BOT)
        wireFeature(espPlayerRow, ConfigurationManager.KEY_ESP_PLAYER)
        wireFeature(autoAimRow, ConfigurationManager.KEY_AUTO_AIM)

        espBotRow.configure("ESP Bots", "screen scan · box overlay", false)
        espPlayerRow.configure("ESP Players", "screen scan · box overlay", false)
        autoAimRow.configure("Precision scan", "2× tile sweep · slower, longer range", false)

        detection.onRequestImage = { onRequestImage?.invoke() }
    }

    private fun addHeader() {
        val header = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(0xFF1A2B35.toInt())
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                UiDp.px(context, 48f)
            )
            val pad = UiDp.px(context, 12f)
            setPadding(pad, 0, pad, 0)
        }
        val title = TextView(context).apply {
            text = "MOD MENU\n1.0.516.516 / LIVE ESP"
            textSize = 13f
            setTextColor(Color.WHITE)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val badge = TextView(context).apply {
            text = "LIVE"
            textSize = 10f
            setTextColor(0xFFFFAB91.toInt())
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        }
        val close = TextView(context).apply {
            text = "✕"
            textSize = 20f
            setTextColor(Color.WHITE)
            setPadding(UiDp.px(context, 8f), 0, UiDp.px(context, 8f), 0)
            setOnClickListener { onCollapse?.invoke() }
        }
        header.addView(title)
        header.addView(badge)
        header.addView(close)
        content.addView(header)
    }

    private fun buildSettings() {
        modeRow.configure(
            "Floating overlay mode",
            "optional · requires overlay permission",
            false
        )
        modeRow.onCheckedChanged = { value ->
            onSettingCommit?.invoke(ConfigurationManager.KEY_MODE, if (value) ConfigSnapshot.MODE_FLOATING else ConfigSnapshot.MODE_IN_APP)
        }

        confidenceSlider.configure("Confidence", 0.05f, 0.90f, 0.05f, 0.25f, 2)
        confidenceSlider.onCommit = { value -> onSettingCommit?.invoke(ConfigurationManager.KEY_CONFIDENCE, value) }

        alphaSlider.configure("Transparency", 0.15f, 1.00f, 0.05f, 0.85f, 2)
        alphaSlider.onCommit = { value -> onSettingCommit?.invoke(ConfigurationManager.KEY_ALPHA, value) }

        inferenceSpinner.configure(intArrayOf(512, 640, 768, 1024), 640)
        inferenceSpinner.onValueChanged = { value -> onSettingCommit?.invoke(ConfigurationManager.KEY_INFERENCE, value) }

        botSwatch.apply {
            text = "  Bot box colour"
            textSize = 14f
            setTextColor(Color.WHITE)
            setBackgroundColor(0xFFFF5A5A.toInt())
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                UiDp.px(context, 44f)
            ).apply { topMargin = UiDp.px(context, 4f) }
            setOnClickListener {
                ColorPickerDialog.show(context, "Bot box colour", readSwatch(this)) { color ->
                    this.setBackgroundColor(color)
                    onSettingCommit?.invoke(ConfigurationManager.KEY_BOT_COLOR, color)
                }
            }
        }
        playerSwatch.apply {
            text = "  Player box colour"
            textSize = 14f
            setTextColor(Color.WHITE)
            setBackgroundColor(0xFF5AD1FF.toInt())
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                UiDp.px(context, 44f)
            ).apply { topMargin = UiDp.px(context, 4f) }
            setOnClickListener {
                ColorPickerDialog.show(context, "Player box colour", readSwatch(this)) { color ->
                    this.setBackgroundColor(color)
                    onSettingCommit?.invoke(ConfigurationManager.KEY_PLAYER_COLOR, color)
                }
            }
        }

        trackIdsRow.configure("Show track IDs", "prototype label flag", true)
        trackIdsRow.onCheckedChanged = { value ->
            onSettingCommit?.invoke(ConfigurationManager.KEY_TRACK_IDS, value)
        }

        val resetStats = Button(context).apply {
            text = "Reset UI stats"
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = UiDp.px(context, 4f) }
            setOnClickListener { onResetStats?.invoke() }
        }
        val restore = Button(context).apply {
            text = "Restore defaults"
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
            setOnClickListener { onRestoreDefaults?.invoke() }
        }

        settings.onExpandedChanged = { value -> onSettingsExpanded?.invoke(value) }
        val box = settings.contentContainer()
        box.addView(modeRow)
        box.addView(confidenceSlider)
        box.addView(alphaSlider)
        box.addView(inferenceSpinner)
        box.addView(botSwatch)
        box.addView(playerSwatch)
        box.addView(trackIdsRow)
        box.addView(resetStats)
        box.addView(restore)
    }

    private fun wireFeature(row: ToggleRowView, key: String) {
        row.onCheckedChanged = { value -> onFeatureToggle?.invoke(key, value) }
    }

    private fun readSwatch(view: TextView): Int {
        // Background is a ColorDrawable in this prototype.
        return (view.background as? android.graphics.drawable.ColorDrawable)?.color
            ?: 0xFF000000.toInt()
    }

    private fun divider(): android.view.View = android.view.View(context).apply {
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            UiDp.px(context, 1f)
        )
        setBackgroundColor(0xFF233743.toInt())
    }

    fun setPanelSize(width: Int, height: Int) {
        // Hosted by a FrameLayout (OverlayRoot). Swapping in a plain
        // ViewGroup.LayoutParams makes FrameLayout throw ClassCastException on
        // the next measure pass, which killed the app the moment the panel was
        // opened. Resize the existing params in place instead.
        val params = layoutParams ?: FrameLayout.LayoutParams(width, height)
        params.width = width
        params.height = height
        layoutParams = params
    }

    fun apply(snapshot: ConfigSnapshot, stats: RuntimeStats, mode: String, permission: String) {
        permissionLabel = permission
        espBotRow.setChecked(snapshot.espBotEnabled, suppressCallbacks = true)
        espPlayerRow.setChecked(snapshot.espPlayerEnabled, suppressCallbacks = true)
        autoAimRow.setChecked(snapshot.autoAimEnabled, suppressCallbacks = true)
        settings.setExpanded(snapshot.settingsExpanded, animate = false, notify = false)
        modeRow.setChecked(snapshot.overlayMode == ConfigSnapshot.MODE_FLOATING, suppressCallbacks = true)
        confidenceSlider.setValue(snapshot.confidenceThreshold, suppressCallbacks = true)
        alphaSlider.setValue(snapshot.overlayAlpha, suppressCallbacks = true)
        inferenceSpinner.setValue(snapshot.inferenceSize, suppressCallbacks = true)
        botSwatch.setBackgroundColor(snapshot.boxColorBot)
        playerSwatch.setBackgroundColor(snapshot.boxColorPlayer)
        trackIdsRow.setChecked(snapshot.showTrackIds, suppressCallbacks = true)
        detection.boxColorBot = snapshot.boxColorBot
        detection.boxColorPlayer = snapshot.boxColorPlayer
        detection.showTrackIds = snapshot.showTrackIds
        footer.update(mode, permissionLabel, stats.summary())
    }

    fun refreshStats(stats: RuntimeStats, mode: String) {
        footer.update(mode, permissionLabel, stats.summary())
    }

    fun image(): android.graphics.Bitmap? = detection.currentImage()
    fun setImage(bitmap: android.graphics.Bitmap?) = detection.setImage(bitmap)
}
