package com.verifner.verifner_flutter

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.InputStream
import java.nio.ByteBuffer
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Photo work the Dart side cannot do well: cut a region of a photo as
 * displayed (EXIF orientation applied), scale it and write a JPEG to the
 * app's internal cache, which no other app can read. Only the region is
 * decoded, at the smallest power-of-two scale that still covers the output,
 * so a 12 MP shot never sits whole in memory. The same code as the React
 * Native SDK's VerifNerImageModule.
 */
class VerifNerImage(private val context: Context) {
    fun outputDir(): File = File(context.cacheDir, "verifner").apply { mkdirs() }

    /** Files from an earlier run are never needed again: a flow does not survive the app's process. */
    fun clear() {
        outputDir().listFiles()?.forEach { it.delete() }
    }

    private fun open(path: String): InputStream =
        if (path.contains("://")) {
            context.contentResolver.openInputStream(Uri.parse(path))
                ?: throw IllegalArgumentException("cannot open the photo")
        } else {
            FileInputStream(path)
        }

    private fun orientationOf(path: String): Int = open(path).use {
        ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    }

    private fun storedSize(path: String): Pair<Int, Int> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        open(path).use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IllegalArgumentException("not an image")
        return Pair(bounds.outWidth, bounds.outHeight)
    }

    /** The photo's size as displayed. */
    fun size(path: String): Map<String, Int> {
        val (w, h) = storedSize(path)
        val swapped = orientationOf(path) in 5..8
        return mapOf("width" to if (swapped) h else w, "height" to if (swapped) w else h)
    }

    /**
     * The region ([x], [y], [w], [h]) of the photo as displayed, scaled to
     * [outW]×[outH], as a JPEG at [quality] (0 to 1) in [outputDir].
     */
    fun crop(
        path: String,
        x: Double,
        y: Double,
        w: Double,
        h: Double,
        outW: Int,
        outH: Int,
        quality: Double,
    ): Map<String, Any> {
        val q = (quality * 100).roundToInt().coerceIn(1, 100)
        val orientation = orientationOf(path)
        val (rawW, rawH) = storedSize(path)

        // The region asked, in the photo as displayed, then in its stored pixels.
        val a = toStored(x, y, rawW, rawH, orientation)
        val b = toStored(x + w, y + h, rawW, rawH, orientation)
        val region = Rect(
            floor(min(a.first, b.first)).toInt().coerceIn(0, rawW - 1),
            floor(min(a.second, b.second)).toInt().coerceIn(0, rawH - 1),
            ceil(max(a.first, b.first)).toInt().coerceIn(1, rawW),
            ceil(max(a.second, b.second)).toInt().coerceIn(1, rawH),
        )
        if (region.width() <= 0 || region.height() <= 0) throw IllegalArgumentException("empty region")

        // Decode at the coarsest power of two that still covers the output.
        val swapped = orientation in 5..8
        val regionShownW = if (swapped) region.height() else region.width()
        val regionShownH = if (swapped) region.width() else region.height()
        val scale = max(outW.toDouble() / regionShownW, outH.toDouble() / regionShownH)
        var sample = 1
        while (scale * sample * 2 <= 1.0) sample *= 2

        val decoded = open(path).use { stream ->
            @Suppress("DEPRECATION")
            val decoder = if (Build.VERSION.SDK_INT >= 31) BitmapRegionDecoder.newInstance(stream)
            else BitmapRegionDecoder.newInstance(stream, false)
            try {
                decoder?.decodeRegion(region, BitmapFactory.Options().apply { inSampleSize = sample })
            } finally {
                decoder?.recycle()
            }
        } ?: throw IllegalArgumentException("cannot decode the photo")

        val upright = orient(decoded, orientation)
        if (upright !== decoded) decoded.recycle()
        val out = if (upright.width == outW && upright.height == outH) upright
        else Bitmap.createScaledBitmap(upright, outW, outH, true)
        if (out !== upright) upright.recycle()

        val file = File.createTempFile("crop", ".jpg", outputDir())
        try {
            file.outputStream().use { out.compress(Bitmap.CompressFormat.JPEG, q, it) }
        } finally {
            out.recycle()
        }
        return mapOf("path" to file.absolutePath, "width" to outW, "height" to outH, "size" to file.length())
    }

    /** A JPEG of an RGBA buffer, kept in memory: the liveness frames, a few kilobytes each. */
    fun encodeJpeg(rgba: ByteArray, width: Int, height: Int, quality: Double): ByteArray {
        if (width <= 0 || height <= 0 || rgba.size < width * height * 4) {
            throw IllegalArgumentException("bad frame")
        }
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            // ARGB_8888 is stored as R, G, B, A bytes: the buffer's own order.
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgba, 0, width * height * 4))
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, (quality * 100).roundToInt().coerceIn(1, 100), out)
            return out.toByteArray()
        } finally {
            bitmap.recycle()
        }
    }

    companion object {
        /**
         * A point of the photo as displayed, in the stored pixels of a
         * [rawW]×[rawH] file with EXIF [orientation] (1 to 8).
         */
        fun toStored(x: Double, y: Double, rawW: Int, rawH: Int, orientation: Int): Pair<Double, Double> =
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> Pair(rawW - x, y)
                ExifInterface.ORIENTATION_ROTATE_180 -> Pair(rawW - x, rawH - y)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> Pair(x, rawH - y)
                ExifInterface.ORIENTATION_TRANSPOSE -> Pair(y, x)
                ExifInterface.ORIENTATION_ROTATE_90 -> Pair(y, rawH - x)
                ExifInterface.ORIENTATION_TRANSVERSE -> Pair(rawW - y, rawH - x)
                ExifInterface.ORIENTATION_ROTATE_270 -> Pair(rawW - y, x)
                else -> Pair(x, y)
            }

        /** The stored pixels turned the way the photo is displayed. */
        fun orient(bitmap: Bitmap, orientation: Int): Bitmap {
            val m = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(90f); m.postScale(1f, -1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
                else -> return bitmap
            }
            return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, m, true)
        }
    }
}
