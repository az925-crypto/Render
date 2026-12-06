package com.ollie.modmenu.live

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import org.tensorflow.lite.DataType
import org.tensorflow.lite.Interpreter
import org.tensorflow.lite.Tensor
import java.io.Closeable
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel
import kotlin.math.roundToInt

/**
 * YOLOv8s 1024 INT8 COCO detector, person class only.
 *
 * Model interface (from the model card):
 *   input  [1,1024,1024,3] INT8 NHWC, letterbox RGB, pad 114, normalize [0,1]
 *   output [1,84,21504] INT8, channels 0-3 = normalized centre xywh,
 *          channels 4-83 = class scores.
 *
 * The interpreter is first opened at [initialInputSize]; if the graph rejects
 * the resize or the output anchor count does not match the resized grid, the
 * original 1024 shape is used instead.
 */
class YoloDetector(
    context: Context,
    initialInputSize: Int = 640,
    numThreads: Int = 4
) : Closeable {

    companion object {
        private const val MODEL_ASSET = "yolov8s_1024_int8.tflite"
        private const val ORIGINAL_INPUT = 1024
        private const val CHANNELS = 84
        private const val PERSON_CHANNEL = 4
        private const val NMS_IOU = 0.45f
        private const val MAX_DETECTIONS = 32
        private const val MIN_INPUT = 320
        private const val MAX_INPUT = 1024
        private const val PAD_COLOR = 0xFF727272.toInt()
    }

    private val modelBytes: MappedByteBuffer
    private val options: Interpreter.Options = Interpreter.Options().setNumThreads(numThreads.coerceIn(1, 8))
    private val bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.DITHER_FLAG)
    private val lut = ByteArray(256)

    private var interpreter: Interpreter? = null
    private var inputSize: Int = 0
    private var inputBuffer: ByteBuffer = ByteBuffer.allocateDirect(1)
    private var outputBuffer: ByteBuffer = ByteBuffer.allocateDirect(1)
    private var pixels: IntArray = IntArray(0)
    private var scaledBitmap: Bitmap? = null

    private var inScale: Float = 1f
    private var inZero: Int = 0
    private var inLow: Int = -128
    private var inHigh: Int = 127
    private var outScale: Float = 1f
    private var outZero: Int = 0
    private var outUnsigned: Boolean = false

    val activeInputSize: Int get() = inputSize

    init {
        modelBytes = context.assets.openFd(MODEL_ASSET).use { afd ->
            FileInputStream(afd.fileDescriptor).channel.map(
                FileChannel.MapMode.READ_ONLY,
                afd.startOffset,
                afd.declaredLength
            )
        }
        if (!openAt(initialInputSize) && !openAt(ORIGINAL_INPUT)) {
            throw IllegalStateException("YOLO model failed to load")
        }
    }

    /**
     * Tries to open the graph at [size]. The current interpreter is only
     * replaced after the candidate validates, so a failed resize leaves the
     * previous model live.
     */
    private fun openAt(size: Int): Boolean {
        val target = size.coerceIn(MIN_INPUT, MAX_INPUT)
        val candidate = try {
            Interpreter(modelBuffer(), options)
        } catch (t: Throwable) {
            return false
        }
        return try {
            if (target != ORIGINAL_INPUT) {
                candidate.resizeInput(0, intArrayOf(1, target, target, 3), false)
            }
            candidate.allocateTensors()
            if (!layoutValid(candidate, target)) {
                false
            } else {
                val inputTensor = candidate.getInputTensor(0)
                val outputTensor = candidate.getOutputTensor(0)
                if (inputTensor.dataType() == DataType.FLOAT32) {
                    false
                } else {
                    interpreter?.close()
                    interpreter = candidate
                    inputSize = target
                    allocateBuffers(inputTensor, outputTensor)
                    true
                }
            }
        } catch (t: Throwable) {
            false
        } finally {
            if (interpreter !== candidate) {
                runCatching { candidate.close() }
            }
        }
    }

    private fun layoutValid(itp: Interpreter, size: Int): Boolean {
        val inShape = itp.getInputTensor(0).shape()
        if (inShape.size != 4 || inShape[0] != 1 || inShape[1] != size ||
            inShape[2] != size || inShape[3] != 3
        ) return false
        val outShape = itp.getOutputTensor(0).shape()
        if (outShape.size != 3 || outShape[0] != 1) return false
        val channelsFirst = outShape[1] == CHANNELS
        val anchors = if (channelsFirst) outShape[2] else outShape[1]
        val channels = if (channelsFirst) outShape[1] else outShape[2]
        return channels == CHANNELS && anchors == anchorsFor(size)
    }

    private fun anchorsFor(size: Int): Int {
        val stride8 = (size / 8).toLong()
        val stride16 = (size / 16).toLong()
        val stride32 = (size / 32).toLong()
        return (stride8 * stride8 + stride16 * stride16 + stride32 * stride32).toInt()
    }

    private fun allocateBuffers(inputTensor: Tensor, outputTensor: Tensor) {
        val inQuant = inputTensor.quantizationParams()
        inScale = inQuant.scale
        inZero = inQuant.zeroPoint
        require(inScale > 0f) { "model input is not quantized" }

        val unsigned = inputTensor.dataType() == DataType.UINT8
        inLow = if (unsigned) 0 else -128
        inHigh = if (unsigned) 255 else 127
        for (value in 0..255) {
            val quantized = (value / 255f / inScale).roundToInt() + inZero
            lut[value] = quantized.coerceIn(inLow, inHigh).toByte()
        }

        val outQuant = outputTensor.quantizationParams()
        outScale = outQuant.scale
        outZero = outQuant.zeroPoint
        outUnsigned = outputTensor.dataType() == DataType.UINT8
        require(outScale > 0f) { "model output is not quantized" }

        inputBuffer = ByteBuffer.allocateDirect(inputSize * inputSize * 3)
        outputBuffer = ByteBuffer.allocateDirect(outputTensor.numBytes())
        pixels = IntArray(inputSize * inputSize)

        scaledBitmap?.recycle()
        scaledBitmap = Bitmap.createBitmap(inputSize, inputSize, Bitmap.Config.ARGB_8888)
    }

    /** Runs one inference pass. Safe to call from the single capture worker thread. */
    @Synchronized
    fun detect(source: Bitmap, confidenceThreshold: Float): List<FrameBox> {
        val itp = interpreter ?: return emptyList()
        val canvasBitmap = scaledBitmap ?: return emptyList()
        if (source.width <= 0 || source.height <= 0) return emptyList()

        val canvas = Canvas(canvasBitmap)
        canvas.drawColor(PAD_COLOR)
        val scale = DetectionMath.letterboxScale(inputSize, source.width, source.height)
        val drawWidth = source.width * scale
        val drawHeight = source.height * scale
        val padLeft = (inputSize - drawWidth) / 2f
        val padTop = (inputSize - drawHeight) / 2f
        canvas.drawBitmap(
            source,
            null,
            RectF(padLeft, padTop, padLeft + drawWidth, padTop + drawHeight),
            bitmapPaint
        )

        canvasBitmap.getPixels(pixels, 0, inputSize, 0, 0, inputSize, inputSize)
        inputBuffer.rewind()
        for (pixel in pixels) {
            inputBuffer.put(lut[(pixel shr 16) and 0xFF])
            inputBuffer.put(lut[(pixel shr 8) and 0xFF])
            inputBuffer.put(lut[pixel and 0xFF])
        }
        inputBuffer.rewind()
        outputBuffer.rewind()

        return try {
            itp.run(inputBuffer, outputBuffer)
            decode(itp, source.width, source.height, confidenceThreshold)
        } catch (t: Throwable) {
            EspState.lastError = "inference: ${t.message}"
            emptyList()
        }
    }

    private fun decode(
        itp: Interpreter,
        frameWidth: Int,
        frameHeight: Int,
        confidenceThreshold: Float
    ): List<FrameBox> {
        val shape = itp.getOutputTensor(0).shape()
        val channelsFirst = shape[1] == CHANNELS
        val anchors = if (channelsFirst) shape[2] else shape[1]
        if (anchors <= 0) return emptyList()

        val results = ArrayList<FrameBox>(16)
        for (anchor in 0 until anchors) {
            val score = quantized(
                if (channelsFirst) PERSON_CHANNEL * anchors + anchor
                else anchor * CHANNELS + PERSON_CHANNEL
            )
            if (score < confidenceThreshold) continue

            val cx = quantized(if (channelsFirst) anchor else anchor * CHANNELS) * inputSize
            val cy = quantized(if (channelsFirst) anchors + anchor else anchor * CHANNELS + 1) * inputSize
            val boxWidth = quantized(if (channelsFirst) 2 * anchors + anchor else anchor * CHANNELS + 2) * inputSize
            val boxHeight = quantized(if (channelsFirst) 3 * anchors + anchor else anchor * CHANNELS + 3) * inputSize

            val mapped = DetectionMath.mapFromLetterbox(
                cx, cy, boxWidth, boxHeight, inputSize, frameWidth, frameHeight
            ) ?: continue
            results.add(mapped.copy(score = score))
        }
        return DetectionMath.nms(results, NMS_IOU, MAX_DETECTIONS)
    }

    private fun quantized(index: Int): Float {
        val raw = outputBuffer.get(index).toInt()
        val value = if (outUnsigned) raw and 0xFF else raw
        return (value - outZero) * outScale
    }

    /** Attempts a graph resize; false means the previous input size stays live. */
    @Synchronized
    fun setInputSize(size: Int): Boolean {
        if (interpreter == null) return false
        if (size == inputSize) return true
        return openAt(size)
    }

    private fun modelBuffer(): ByteBuffer {
        val duplicate = modelBytes.duplicate()
        duplicate.clear()
        return duplicate
    }

    @Synchronized
    override fun close() {
        interpreter?.close()
        interpreter = null
        scaledBitmap?.recycle()
        scaledBitmap = null
    }
}
