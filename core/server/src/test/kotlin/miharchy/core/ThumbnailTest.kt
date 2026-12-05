package miharchy.core

import java.awt.Color
import java.awt.image.BufferedImage
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ThumbnailTest {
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
}
