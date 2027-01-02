package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.awt.Color
import java.awt.image.BufferedImage
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.attribute.FileTime
import javax.imageio.ImageIO
import kotlin.io.path.createDirectories
import kotlin.io.path.exists
import kotlin.io.path.readBytes
import kotlin.io.path.writeBytes
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

/** A custom cover (#437): set from a file, kept through refreshes, reset to the source's; on a local manga, so no network. */
class CoverTest {
    private val work = Files.createTempDirectory("cover")
    private val root = work.resolve("local").createDirectories()
    private val covers = work.resolve("covers")

    private fun image(color: Color, format: String) = ByteArrayOutputStream().also {
        val img = BufferedImage(1000, 1500, BufferedImage.TYPE_INT_RGB)
        img.createGraphics().apply { this.color = color; fillRect(0, 0, 1000, 1500); dispose() }
        ImageIO.write(img, format, it)
    }.toByteArray()

    private fun colorOf(bytes: ByteArray) = Color(ImageIO.read(ByteArrayInputStream(bytes)).getRGB(10, 10))
    private fun Color.isRed() = red > 180 && green < 60 && blue < 60
    private fun Color.isBlue() = blue > 180 && red < 60 && green < 60

    private fun withCore(block: suspend (browse: Browse, library: Map<String, Route>, id: Long) -> Unit) = runBlocking {
        root.resolve("Alpha/Chapter 1").createDirectories().resolve("1.png").writeBytes(image(Color.GRAY, "png"))
        root.resolve("Alpha/cover.jpg").writeBytes(image(Color.RED, "jpeg"))
        Database(work.resolve("core.db")).use { db ->
            val extensions = Extensions(db, TestHost.host, work.resolve("extensions"))
            val browse = Browse(db, TestHost.host, extensions, covers, DownloadsFolder(work.resolve("downloads")), Local { root })
            val library = Library(db, extensions, covers).routes
            val id = browse.routes.call("source.popular", buildJsonObject { put("source", LOCAL_SOURCE); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
            browse.routes.call("manga.refresh", idBody(id))
            library.call("manga.update", buildJsonObject { put("ids", buildJsonArray { add(JsonPrimitive(id)) }); put("inLibrary", true) })
            block(browse, library, id)
        }
    }

    private fun idBody(id: Long, path: String? = null) = buildJsonObject { put("id", id); if (path != null) put("path", path) }
    private fun JsonObject.thumb() = this["manga"]!!.jsonObject["thumbnailUrl"]!!.jsonPrimitive.content

    /** The library grid's view of the manga: { thumbnailUrl, coverFile }. */
    private suspend fun listed(library: Map<String, Route>): Pair<String?, Path?> {
        val m = library.call("library.list")["mangas"]!!.jsonArray.single().jsonObject
        return m["thumbnailUrl"]!!.jsonPrimitive.contentOrNull to (m["coverFile"] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.let(Path::of)
    }

    private suspend fun Browse.coverBytes(id: Long) = images.getValue("cover")(listOf("$id")).bytes

    @Test
    fun aCustomCoverShowsInTheGridAndDetailAndOutlivesARefresh() = withCore { browse, library, id ->
        browse.images.getValue("cover")(listOf("$id", "512"))
        val (sourceUrl, sourceGrid) = listed(library)
        assertEquals("/api/cover/$id", sourceUrl)
        assertTrue(sourceGrid!!.exists() && colorOf(sourceGrid.readBytes()).isRed(), "the source cover's grid file")

        val picked = work.resolve("picked.png").also { it.writeBytes(image(Color.BLUE, "png")) }
        suspend fun flagged() = browse.routes.call("manga.get", idBody(id))["manga"]!!.jsonObject["hasCustomCover"].toString()
        assertEquals("false", flagged())
        val set = browse.routes.call("manga.setCover", idBody(id, picked.toString()))
        assertEquals("true", flagged())
        assertTrue(Regex("""/api/cover/$id\?v=\d+""").matches(set.thumb()), "a new cover URL, so the window fetches again: ${set.thumb()}")
        val (url, grid) = listed(library)
        assertEquals(set.thumb(), url, "the library lists the URL the detail shows")
        assertNotEquals(sourceGrid, grid, "a new grid file path, so the grid's image cache misses")
        assertTrue(grid!!.exists() && colorOf(grid.readBytes()).isBlue(), "the grid file is the custom cover's")
        Files.delete(picked)
        assertContentEquals(image(Color.BLUE, "png"), browse.coverBytes(id), "core keeps its own copy")

        // A second set is a new URL and grid file again, and the old grid file goes.
        val again = work.resolve("again.png").also { it.writeBytes(image(Color.BLUE, "png")) }
        val second = browse.routes.call("manga.setCover", idBody(id, again.toString())).thumb()
        assertNotEquals(set.thumb(), second)
        assertFalse(grid.exists())
        val (_, grid2) = listed(library)

        // A source cover that changes, a manga refresh and a library update (no details) keep the custom cover.
        root.resolve("Alpha/cover.jpg").writeBytes(image(Color.GREEN, "jpeg"))
        Files.setLastModifiedTime(root.resolve("Alpha/cover.jpg"), FileTime.fromMillis(42_000))
        assertEquals(second, browse.routes.call("manga.refresh", idBody(id)).thumb())
        browse.refresh(id, details = false)
        assertEquals(second to grid2, listed(library))
        assertTrue(grid2!!.exists() && colorOf(grid2.readBytes()).isBlue())
        assertTrue(colorOf(browse.coverBytes(id)).isBlue())
        // A cache clear keeps it too.
        Settings(Database(work.resolve("core.db")), covers).routes.call("cache.clear")
        assertTrue(colorOf(browse.coverBytes(id)).isBlue())
    }

    @Test
    fun aResetBringsBackTheSourceCoverAndItsGridFile() = withCore { browse, library, id ->
        val picked = work.resolve("picked.png").also { it.writeBytes(image(Color.BLUE, "png")) }
        browse.routes.call("manga.setCover", idBody(id, picked.toString()))
        val (_, customGrid) = listed(library)

        assertEquals("/api/cover/$id", browse.routes.call("manga.resetCover", idBody(id)).thumb())
        val (url, grid) = listed(library)
        assertEquals("/api/cover/$id", url)
        assertTrue(grid!!.exists() && colorOf(grid.readBytes()).isRed(), "the reset made the source cover's grid file")
        assertFalse(customGrid!!.exists(), "the custom cover's grid file goes")
        assertTrue(colorOf(browse.coverBytes(id)).isRed())
        assertFalse(customCover(covers, id).exists())
        // A reset with no custom cover changes nothing.
        assertEquals("/api/cover/$id", browse.routes.call("manga.resetCover", idBody(id)).thumb())
    }

    @Test
    fun refreshingLibraryCoversFetchesTheSourceCoverAgainAndKeepsCustomCoversAndDownloads() = withCore { browse, library, id ->
        browse.images.getValue("cover")(listOf("$id", "512"))
        val (_, grid) = listed(library)
        assertTrue(colorOf(grid!!.readBytes()).isRed())
        val download = work.resolve("downloads/Local/Alpha/c.cbz").also { it.parent.createDirectories(); it.writeBytes(ByteArray(7)) }

        // The source's cover changes on disk, but its stored URL does not: only a refresh fetches it again.
        root.resolve("Alpha/cover.jpg").writeBytes(image(Color.BLUE, "jpeg"))
        assertTrue(colorOf(browse.coverBytes(id)).isRed(), "the cached cover")
        val reply = browse.routes.call("covers.refresh")
        assertEquals(1L, reply["refreshed"]!!.jsonPrimitive.long)
        assertEquals(0L, reply["failed"]!!.jsonPrimitive.long)
        assertTrue(colorOf(browse.coverBytes(id)).isBlue())
        val (_, fresh) = listed(library)
        assertTrue(fresh!!.exists() && colorOf(fresh.readBytes()).isBlue(), "the grid file is made again")
        assertContentEquals(ByteArray(7), download.readBytes(), "downloads stay")

        // A custom cover stays what the manga shows.
        val picked = work.resolve("picked.png").also { it.writeBytes(image(Color.GREEN, "png")) }
        browse.routes.call("manga.setCover", idBody(id, picked.toString()))
        assertEquals(1L, browse.routes.call("covers.refresh")["refreshed"]!!.jsonPrimitive.long, "a second refresh")
        assertTrue(customCover(covers, id).exists())
        assertContentEquals(image(Color.GREEN, "png"), browse.coverBytes(id))

        // A cover that fails to fetch keeps its old file.
        browse.routes.call("manga.resetCover", idBody(id))
        Files.delete(root.resolve("Alpha/cover.jpg"))
        Files.delete(root.resolve("Alpha/Chapter 1/1.png"))
        assertEquals(1L, browse.routes.call("covers.refresh")["failed"]!!.jsonPrimitive.long)
        assertTrue(colorOf(browse.coverBytes(id)).isBlue())
    }

    @Test
    fun aFileThatIsNoImageIsRefusedAndTheCoverStays() = withCore { browse, library, id ->
        val before = listed(library)
        val text = work.resolve("notes.txt").also { Files.writeString(it, "not an image") }
        for (path in listOf(text.toString(), work.resolve("missing.png").toString(), work.toString(), "relative.png", "")) {
            browse.routes.expect(Kind.invalid, "manga.setCover", idBody(id, path))
        }
        browse.routes.expect(Kind.invalid, "manga.setCover", idBody(id))
        browse.routes.expect(Kind.notFound, "manga.setCover", idBody(999, text.toString()))
        browse.routes.expect(Kind.notFound, "manga.resetCover", idBody(999))
        assertEquals(before, listed(library))
        assertFalse(customCover(covers, id).exists())
        assertTrue(colorOf(browse.coverBytes(id)).isRed())
    }
}
