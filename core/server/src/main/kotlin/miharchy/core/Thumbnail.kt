package miharchy.core

import java.awt.RenderingHints
import java.awt.image.BufferedImage
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import javax.imageio.IIOImage
import javax.imageio.ImageIO
import javax.imageio.ImageWriteParam

/**
 * A grid cell gets the one grid file, made ahead of time ([Browse.shrinkCovers]); a wider cover, as the manga page shows, comes in
 * 128 px steps up to 1024, so the window's image cache keys stay stable while a window resizes.
 */
const val THUMB_GRID = 512
const val THUMB_STEP = 128
const val THUMB_MAX = 1024

/** The image's width and height from its header, without decoding it; null when ImageIO cannot read it. */
fun imageSize(bytes: ByteArray): Pair<Int, Int>? = try {
    ImageIO.createImageInputStream(ByteArrayInputStream(bytes))?.use { input ->
        val reader = ImageIO.getImageReaders(input).asSequence().firstOrNull() ?: return null
        try {
            reader.setInput(input, true, true)
            reader.getWidth(0) to reader.getHeight(0)
        } finally {
            reader.dispose()
        }
    }
} catch (e: Exception) {
    null
}

fun thumbWidth(asked: Int) = ((maxOf(asked, THUMB_GRID) + THUMB_STEP - 1) / THUMB_STEP * THUMB_STEP).coerceAtMost(THUMB_MAX)

/**
 * The image [width] pixels wide: a JPEG, or a PNG when it has transparency. Null when ImageIO cannot read
 * the bytes or the image is no wider. Decoding skips rows and columns down to twice the width, then scales
 * bilinearly: a 2880x4096 cover takes milliseconds, not a full decode.
 */
fun thumbnail(bytes: ByteArray, width: Int): ByteArray? {
    val source = try {
        ImageIO.createImageInputStream(ByteArrayInputStream(bytes))?.use { input ->
            val reader = ImageIO.getImageReaders(input).asSequence().firstOrNull() ?: return null
            try {
                reader.setInput(input, true, true)
                val full = reader.getWidth(0)
                if (full <= width) return null
                val param = reader.defaultReadParam
                val skip = full / (width * 2)
                if (skip > 1) param.setSourceSubsampling(skip, skip, 0, 0)
                reader.read(0, param)
            } finally {
                reader.dispose()
            }
        }
    } catch (e: Exception) {
        null
    } ?: return null
    val alpha = source.colorModel.hasAlpha()
    val height = maxOf(1, Math.round(source.height.toDouble() * width / source.width).toInt())
    val out = BufferedImage(width, height, if (alpha) BufferedImage.TYPE_INT_ARGB else BufferedImage.TYPE_INT_RGB)
    out.createGraphics().apply {
        setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR)
        setRenderingHint(RenderingHints.KEY_RENDERING, RenderingHints.VALUE_RENDER_QUALITY)
        drawImage(source, 0, 0, width, height, null)
        dispose()
    }
    val writer = ImageIO.getImageWritersByFormatName(if (alpha) "png" else "jpeg").next()
    return ByteArrayOutputStream().use { bytesOut ->
        ImageIO.createImageOutputStream(bytesOut).use { stream ->
            writer.output = stream
            val param = writer.defaultWriteParam
            if (!alpha) param.apply { compressionMode = ImageWriteParam.MODE_EXPLICIT; compressionQuality = 0.85f }
            writer.write(null, IIOImage(out, null, null), param)
            writer.dispose()
        }
        bytesOut.toByteArray()
    }
}
