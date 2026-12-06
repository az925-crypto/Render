package com.ollie.modmenu.live

import android.content.Context
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.os.Handler
import android.util.DisplayMetrics
import android.view.WindowManager
import java.nio.ByteBuffer

/**
 * Mirrors the display into an ImageReader at the given size and hands each
 * frame to [onFrame] on the supplied handler. One reusable bitmap is passed
 * back — callers must not retain it past the callback.
 */
class ScreenSource(
    context: Context,
    projection: MediaProjection,
    private val width: Int,
    private val height: Int,
    handler: Handler,
    private val onFrame: (Bitmap) -> Unit
) : ImageReader.OnImageAvailableListener {

    private val reader: ImageReader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 3)
    private val frameBitmap: Bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    private var tightBuffer: ByteBuffer? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var closed = false

    init {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        val display = (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager).defaultDisplay
        @Suppress("DEPRECATION")
        display.getRealMetrics(metrics)
        val density = if (metrics.densityDpi > 0) metrics.densityDpi else 320

        reader.setOnImageAvailableListener(this, handler)
        virtualDisplay = projection.createVirtualDisplay(
            "esp-capture",
            width,
            height,
            density,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface,
            null,
            handler
        )
    }

    override fun onImageAvailable(reader: ImageReader) {
        if (closed) return
        val image = reader.acquireLatestImage() ?: return
        try {
            val plane = image.planes.firstOrNull() ?: return
            if (plane.pixelStride != 4) return
            val buffer = plane.buffer
            val rowStride = plane.rowStride
            if (rowStride == width * 4) {
                buffer.rewind()
                frameBitmap.copyPixelsFromBuffer(buffer)
            } else {
                copyPaddedRows(buffer, rowStride)
            }
            if (!closed && !frameBitmap.isRecycled) onFrame(frameBitmap)
        } catch (t: Throwable) {
            EspState.lastError = "capture frame: ${t.message}"
        } finally {
            image.close()
        }
    }

    /** Some GPUs pad row stride. Pack rows into a tight buffer before handing to Bitmap. */
    private fun copyPaddedRows(buffer: ByteBuffer, rowStride: Int) {
        val tight = tightBuffer ?: ByteBuffer.allocateDirect(width * height * 4).also { tightBuffer = it }
        tight.clear()
        val rowBytes = width * 4
        val row = ByteArray(rowBytes)
        for (y in 0 until height) {
            val start = y * rowStride
            if (start >= buffer.capacity()) break
            val available = minOf(rowBytes, buffer.capacity() - start)
            buffer.position(start)
            buffer.get(row, 0, available)
            if (available < rowBytes) java.util.Arrays.fill(row, available, rowBytes, 0)
            tight.put(row)
        }
        tight.rewind()
        frameBitmap.copyPixelsFromBuffer(tight)
    }

    @Synchronized
    fun close() {
        if (closed) return
        closed = true
        reader.setOnImageAvailableListener(null, null)
        runCatching { virtualDisplay?.release() }
        virtualDisplay = null
        runCatching { reader.close() }
        if (!frameBitmap.isRecycled) frameBitmap.recycle()
    }
}
