package miharchy.core

import java.awt.Color
import java.awt.image.BufferedImage
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import javax.imageio.IIOImage
import javax.imageio.ImageIO
import javax.imageio.ImageWriteParam
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ThumbnailTest {
    private fun thumbnail(bytes: ByteArray, width: Int): ByteArray? {
        val file = Files.createTempFile("cover", null)
        try {
            Files.write(file, bytes)
            return thumbnail(file, width)
        } finally {
            Files.delete(file)
        }
    }

    private fun image(w: Int, h: Int, format: String): ByteArray {
        val img = BufferedImage(w, h, BufferedImage.TYPE_INT_RGB)
        img.createGraphics().apply { color = Color(200, 40, 40); fillRect(0, 0, w, h / 2); dispose() }
        return ByteArrayOutputStream().also { ImageIO.write(img, format, it) }.toByteArray()
    }

    @Test
    fun widthsComeInSteps() {
        assertEquals(listOf(512, 512, 512, 640, 1024, 1024), listOf(1, 300, 512, 513, 1000, 5000).map(::thumbWidth), "a grid cell gets the grid file")
    }

    @Test
    fun aLargeCoverShrinksToTheStepWidthAndKeepsItsShape() {
        for (format in listOf("png", "jpeg")) {
            val out = ImageIO.read(ByteArrayInputStream(thumbnail(image(2880, 4096, format), 256)!!))
            assertEquals(256 to 364, out.width to out.height, format)
            // The top half stays red and the bottom black: the picture survives the subsampled decode.
            val top = Color(out.getRGB(128, 40)); val bottom = Color(out.getRGB(128, 320))
            assertTrue(top.red > 180 && top.green < 60 && bottom.red < 20, "$format: $top, $bottom")
        }
    }

    @Test
    fun aWebpCoverShrinksToo() {
        // Many sources serve WebP; a null here would send the whole original to the grid.
        val webp = javaClass.getResourceAsStream("/cover.webp")!!.readBytes()
        val out = ImageIO.read(ByteArrayInputStream(thumbnail(webp, 256)!!))
        assertEquals(256 to 384, out.width to out.height)
        val top = Color(out.getRGB(128, 40)); val bottom = Color(out.getRGB(128, 340))
        assertTrue(top.red > 150 && bottom.red < 40, "$top, $bottom")
    }

    @Test
    fun aLargeWebpCoverShrinksWithinCoresHeap() {
        // ImageIO's WebP reader builds the whole frame on the heap, whatever it skips: 3024x4300 ran core out of memory.
        val webp = javaClass.getResourceAsStream("/cover-large.webp")!!.readBytes()
        val out = ImageIO.read(ByteArrayInputStream(thumbnail(webp, THUMB_GRID)!!))
        assertEquals(512 to 728, out.width to out.height)
        val top = Color(out.getRGB(256, 80)); val bottom = Color(out.getRGB(256, 650))
        assertTrue(top.red > 150 && top.green < 90 && bottom.red < 40, "$top, $bottom")
    }

    @Test
    fun aTransparentWebpCoverKeepsItsAlpha() {
        val webp = javaClass.getResourceAsStream("/cover-alpha.webp")!!.readBytes()
        val out = ImageIO.read(ByteArrayInputStream(thumbnail(webp, THUMB_GRID)!!))
        val color = Color(out.getRGB(256, 300), true)
        assertTrue(color.alpha in 110..145 && color.red > 180 && color.blue < 60, "$color ${color.alpha}")
    }

    @Test
    fun aCoverTooTallForTheHeapKeepsItsOriginal() {
        assertNull(thumbnail(image(520, 16000, "png"), THUMB_GRID), "the thumbnail itself would be too big")
        assertNull(thumbnail(javaClass.getResourceAsStream("/cover-tall.webp")!!.readBytes(), THUMB_GRID), "the decoded copy would be too big")
    }

    @Test
    fun aWebpWhoseHeaderLiesAboutItsSizeKeepsItsOriginal() {
        // A 600x800 VP8X canvas around the 3024x4300 frame: libwebp refuses it, and ImageIO would trust the canvas.
        val frame = javaClass.getResourceAsStream("/cover-large.webp")!!.readBytes().drop(12)
        fun le(value: Int, bytes: Int) = List(bytes) { (value ushr (8 * it)).toByte() }
        fun ascii(s: String) = s.toByteArray().toList()
        val body = ascii("WEBPVP8X") + le(10, 4) + le(0, 4) + le(599, 3) + le(799, 3) + frame
        assertNull(thumbnail((ascii("RIFF") + le(body.size, 4) + body).toByteArray(), THUMB_GRID))
    }

    @Test
    fun aPngAndAJpegCoverComeOutAtTheGridWidth() {
        for (format in listOf("png", "jpeg")) {
            val out = ImageIO.read(ByteArrayInputStream(thumbnail(image(1400, 1900, format), THUMB_GRID)!!))
            assertEquals(THUMB_GRID to 695, out.width to out.height, format)
            val top = Color(out.getRGB(256, 80)); val bottom = Color(out.getRGB(256, 600))
            assertTrue(top.red > 180 && top.green < 60 && bottom.red < 20, "$format: $top, $bottom")
        }
    }

    @Test
    fun aTransparentCoverStaysTransparent() {
        val img = BufferedImage(1000, 1500, BufferedImage.TYPE_INT_ARGB)
        val bytes = ByteArrayOutputStream().also { ImageIO.write(img, "png", it) }.toByteArray()
        val out = ImageIO.read(ByteArrayInputStream(thumbnail(bytes, 256)!!))
        assertEquals(0, out.getRGB(128, 128) ushr 24, "a clear pixel stays clear, not black")
    }

    @Test
    fun anImageSizeComesFromItsHeader() {
        assertEquals(listOf(1440 to 2048, 1440 to 2048, 600 to 900), listOf(image(1440, 2048, "png"), image(1440, 2048, "jpeg"), javaClass.getResourceAsStream("/cover.webp")!!.readBytes()).map(::imageSize))
        assertNull(imageSize(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3)))
    }

    @Test
    fun aCoverNoWiderOrUnreadableIsLeftAsItIs() {
        assertNull(thumbnail(image(200, 300, "png"), 256))
        assertNull(thumbnail(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3), 256))
    }

    private fun progressiveJpeg(w: Int, h: Int): ByteArray {
        val img = BufferedImage(w, h, BufferedImage.TYPE_INT_RGB)
        img.createGraphics().apply { color = Color(200, 40, 40); fillRect(0, 0, w, h / 2); dispose() }
        val writer = ImageIO.getImageWritersByFormatName("jpeg").next()
        val out = ByteArrayOutputStream()
        ImageIO.createImageOutputStream(out).use { stream ->
            writer.output = stream
            val param = writer.defaultWriteParam.apply { progressiveMode = ImageWriteParam.MODE_DEFAULT }
            writer.write(null, IIOImage(img, null, null), param)
            writer.dispose()
        }
        return out.toByteArray()
    }

    @Test
    fun aJpegCoverIsDecodedByTurbojpegAndKeepsItsShape() {
        val before = turboJpegDecodes.get()
        val bytes = thumbnail(image(2880, 4096, "jpeg"), 512)!!
        assertEquals(before + 1, turboJpegDecodes.get(), "libturbojpeg decoded the cover")
        assertEquals(listOf<Byte>(0xFF.toByte(), 0xD8.toByte()), bytes.take(2), "the thumbnail is a JPEG")
        val out = ImageIO.read(ByteArrayInputStream(bytes))
        assertEquals(512 to 728, out.width to out.height)
        val top = Color(out.getRGB(256, 80)); val bottom = Color(out.getRGB(256, 650))
        assertTrue(top.red > 180 && top.green < 60 && bottom.red < 20, "$top, $bottom")
    }

    @Test
    fun aJpegHeaderClaimingAHugeImageIsRefusedBeforeAnythingIsAllocated() {
        // SOI, a baseline frame header of 65500 x 65500 (libjpeg-turbo's limit) with 3 components, a scan header, EOI: no table, no data. At the smallest
        // DCT scale it would take 8188 x 8188 x 3 = 201 MB of native memory. The refusal counts only after the header parsed.
        fun u16(n: Int) = listOf(n shr 8, n and 255)
        val bytes = (listOf(0xFF, 0xD8, 0xFF, 0xC0) + u16(17) + listOf(8) + u16(65500) + u16(65500) + listOf(3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0) +
            listOf(0xFF, 0xDA) + u16(12) + listOf(3, 1, 0, 2, 0, 3, 0, 0, 63, 0) + listOf(0xFF, 0xD9)).map { it.toByte() }.toByteArray()
        val decodes = turboJpegDecodes.get(); val refusals = turboJpegRefusals.get()
        assertNull(thumbnail(bytes, 512), "ImageIO cannot read it either")
        assertEquals(refusals + 1, turboJpegRefusals.get(), "turbojpeg read the header and refused the decode")
        assertEquals(decodes, turboJpegDecodes.get())
        // A real cover as large as the fixtures' largest (2880 x 4096) at the widest step still takes the fast path.
        assertEquals(refusals + 1, run { thumbnail(image(2880, 4096, "jpeg"), THUMB_MAX); turboJpegRefusals.get() })
        assertEquals(decodes + 1, turboJpegDecodes.get())
    }

    @Test
    fun aTallNarrowCoverDecodesThroughImageIoWithinTheBudget() {
        // 3000 x 65500 at the widest step: turbojpeg refuses it (83 MB native), and twice the width would decode it whole, 786 MB.
        val skip = imageIoSkip(3000, 65500, THUMB_MAX)
        assertTrue((3000 + skip - 1) / skip * ((65500 + skip - 1) / skip).toLong() * 4 <= 64L shl 20, "skip $skip")
        assertEquals(1, imageIoSkip(2880, 4096, THUMB_MAX), "the fixtures' largest cover still decodes whole")
        assertEquals(5, imageIoSkip(2880, 4096, 256), "a small step still skips down to twice its width")
    }

    @Test
    fun theStartUpLineSaysWhichPathCoversTake() {
        // The runtime here has java.lang.foreign final or preview-enabled; on one where it fails, the line names the failure.
        assertEquals("JPEG covers: libturbojpeg through java.lang.foreign; malloc thresholds pinned", coverDecodePath(null))
        assertTrue(coverDecodePath("boom").endsWith("malloc thresholds not pinned (boom)"))
    }

    @Test
    fun aProgressiveJpegShrinksToo() {
        val before = turboJpegDecodes.get()
        val out = ImageIO.read(ByteArrayInputStream(thumbnail(progressiveJpeg(1500, 2000), 256)!!))
        assertEquals(256 to 341, out.width to out.height)
        assertEquals(before + 1, turboJpegDecodes.get())
    }

    @Test
    fun aJpegNoWiderThanTheWidthIsLeftAsItIs() {
        assertNull(thumbnail(image(256, 400, "jpeg"), 256))
        assertNull(thumbnail(image(200, 300, "jpeg"), 256))
    }

    @Test
    fun aTransparentPngIsStillAPng() {
        val img = BufferedImage(1000, 1500, BufferedImage.TYPE_INT_ARGB)
        val bytes = thumbnail(ByteArrayOutputStream().also { ImageIO.write(img, "png", it) }.toByteArray(), 256)!!
        assertEquals(listOf<Byte>(0x89.toByte(), 0x50, 0x4E, 0x47), bytes.take(4))
    }

    @Test
    fun aCorruptJpegBodyNeverThrows() {
        val whole = image(2000, 2800, "jpeg")
        val garbage = byteArrayOf(0xFF.toByte(), 0xD8.toByte()) + ByteArray(500) { (it * 7).toByte() }
        // Truncated, header only, or garbage after FF D8: a null or a thumbnail, never an exception.
        for (bytes in listOf(whole.copyOf(whole.size / 3), whole.copyOf(40), garbage, byteArrayOf(0xFF.toByte(), 0xD8.toByte()))) {
            thumbnail(bytes, 256)?.let { assertEquals(256, ImageIO.read(ByteArrayInputStream(it)).width) }
        }
        assertNull(thumbnail(garbage, 256))
    }
}
