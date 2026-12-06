package com.ollie.modmenu.live

import kotlin.math.max
import kotlin.math.min

/**
 * Screen-space box produced by the detector. Coordinates are pixels in the
 * captured frame, origin top-left.
 */
data class FrameBox(
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
    val score: Float
) {
    val width: Float get() = max(0f, right - left)
    val height: Float get() = max(0f, bottom - top)
    val area: Float get() = width * height

    fun iou(other: FrameBox): Float {
        val intersectW = max(0f, min(right, other.right) - max(left, other.left))
        val intersectH = max(0f, min(bottom, other.bottom) - max(top, other.top))
        val intersection = intersectW * intersectH
        val union = area + other.area - intersection
        return if (union <= 0f) 0f else intersection / union
    }
}

/** Pure geometry used by the detector, the tiling pass and the tracker. */
object DetectionMath {

    /** Uniform scale applied to the frame before it is padded into the square model input. */
    fun letterboxScale(inputSize: Int, frameWidth: Int, frameHeight: Int): Float {
        if (frameWidth <= 0 || frameHeight <= 0) return 1f
        return min(inputSize.toFloat() / frameWidth, inputSize.toFloat() / frameHeight)
    }

    /**
     * Converts a centre/size box expressed in model-input pixels back to frame
     * pixels, undoing the letterbox padding. Returns null for degenerate boxes.
     */
    fun mapFromLetterbox(
        cxPx: Float,
        cyPx: Float,
        widthPx: Float,
        heightPx: Float,
        inputSize: Int,
        frameWidth: Int,
        frameHeight: Int
    ): FrameBox? {
        if (frameWidth <= 0 || frameHeight <= 0 || inputSize <= 0) return null
        val scale = letterboxScale(inputSize, frameWidth, frameHeight)
        if (scale <= 0f) return null
        val padX = (inputSize - frameWidth * scale) / 2f
        val padY = (inputSize - frameHeight * scale) / 2f
        val left = ((cxPx - widthPx / 2f - padX) / scale).coerceIn(0f, frameWidth.toFloat())
        val top = ((cyPx - heightPx / 2f - padY) / scale).coerceIn(0f, frameHeight.toFloat())
        val right = ((cxPx + widthPx / 2f - padX) / scale).coerceIn(0f, frameWidth.toFloat())
        val bottom = ((cyPx + heightPx / 2f - padY) / scale).coerceIn(0f, frameHeight.toFloat())
        if (right - left < 2f || bottom - top < 2f) return null
        return FrameBox(left, top, right, bottom, 0f)
    }

    /** Greedy classless NMS. Input order is irrelevant; output is score-descending. */
    fun nms(boxes: List<FrameBox>, iouThreshold: Float, maxDetections: Int): List<FrameBox> {
        if (boxes.size <= 1) return boxes.take(maxDetections)
        val sorted = boxes.sortedByDescending { it.score }
        val kept = ArrayList<FrameBox>(min(sorted.size, maxDetections))
        for (candidate in sorted) {
            var suppressed = false
            for (existing in kept) {
                if (candidate.iou(existing) > iouThreshold) {
                    suppressed = true
                    break
                }
            }
            if (!suppressed) {
                kept.add(candidate)
                if (kept.size >= maxDetections) break
            }
        }
        return kept
    }
}
