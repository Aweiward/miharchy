package miharchy.core

import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import okhttp3.OkHttpClient
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** What the fixture site serves, set by the test. The source and the test share it through the test class path. */
object FixtureSite {
    @Volatile var base = ""
    @Volatile var chapters: List<String> = emptyList()
    @Volatile var pageLists = 0
    // The page URLs' suffix, and the paths the site no longer serves: an expired page URL.
    @Volatile var pageGen = ""
    @Volatile var expired: Set<String> = emptySet()
    @Volatile var pageCount = 2
    // Whether the last search and update could open a window.
    @Volatile var interactive: Boolean? = null
}

/** A source whose client adds a header the fixture site requires, as an extension's interceptor would. */
class FixtureHttp : HttpSource() {
    override val name = "Fixture HTTP"
    override val lang = "en"
    override val supportsLatest = true
    override val baseUrl get() = FixtureSite.base
    override val client: OkHttpClient = network.client.newBuilder()
        .addInterceptor { it.proceed(it.request().newBuilder().header("X-Fixture", "yes").build()) }.build()

    private fun manga(n: Int) = SManga.create().apply { url = "/m/$n"; title = "Manga $n"; thumbnail_url = "$baseUrl/cover$n.png" }
    override suspend fun getPopularManga(page: Int) = MangasPage(listOf(manga(1), manga(2)), page < 2)
    // A source that opens a WebView: the host has no app to show it.
    override suspend fun getLatestUpdates(page: Int): MangasPage { yomi.host.Protocol.send("{}"); error("unreachable") }
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        FixtureSite.interactive = yomi.host.WebViewCallContext.isInteractive()
        return MangasPage(listOf(manga(1)), false)
    }
    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean): SMangaUpdate {
        FixtureSite.interactive = yomi.host.WebViewCallContext.isInteractive()
        val details = SManga.create().apply {
            url = manga.url; title = manga.title; author = "Author"; genre = "Action, Drama"; status = SManga.COMPLETED
            thumbnail_url = manga.thumbnail_url; initialized = true
        }
        return SMangaUpdate(details, FixtureSite.chapters.map { u -> SChapter.create().apply { url = u; name = "Chapter $u"; date_upload = 1_700_000_000_000 } })
    }
    override suspend fun getPageList(chapter: SChapter) = FixtureSite.pageLists++.let { _ -> FixtureSite.pageGen.let { gen -> List(FixtureSite.pageCount) { Page(it, "", "$baseUrl/page$it$gen.png") } } }
    override fun getMangaUrl(manga: SManga) = baseUrl + manga.url
    override fun getChapterUrl(chapter: SChapter) = baseUrl + chapter.url
}

class BrowseTest {
    private val work = Files.createTempDirectory("browse")
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3, 0x49, 0x45, 0x4E, 0x44)   // PNG by its first bytes and its last chunk

    @Test
    fun aSourceBrowsesAndReadsThroughItsOwnClient() = runBlocking {
        val requests = mutableListOf<String>()
        // The site refuses a request without the source's header, so an image core fetched itself would fail.
        Site { ex ->
            synchronized(requests) { requests += ex.requestURI.path }
            when {
                ex.requestHeaders.getFirst("X-Fixture") != "yes" -> null
                ex.requestURI.path == "/cover2.png" -> "<html>error</html>".toByteArray()
                ex.requestURI.path in FixtureSite.expired -> null
                ex.requestURI.path.endsWith(".png") -> png
                else -> null
            }
        }.use { site ->
            FixtureSite.base = site.url
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturehttp").use { repo ->
                val (ks, key) = repo.keystore("browse")
                repo.publish(key, 1, repo.jar(listOf(FixtureHttp::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                    extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    var browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                    val r = browse.routes

                    val source = r.call("source.list")["sources"]!!.jsonArray.last().jsonObject
                    assertEquals("\"Fixture HTTP (EN)\"", source["displayName"].toString())
                    assertEquals("\"NSFW\"", source["contentWarning"].toString())
                    val sid = source["id"]!!.jsonPrimitive.content
                    fun body(vararg pairs: Pair<String, Any>) = buildJsonObject {
                        put("source", sid)
                        for ((k, v) in pairs) when (v) { is Long -> put(k, v); is Int -> put(k, v); else -> put(k, v.toString()) }
                    }

                    val popular = r.call("source.popular", body("page" to 1))
                    assertEquals("true", popular["hasNextPage"].toString())
                    val first = popular["mangas"]!!.jsonArray.map { it.jsonObject }
                    assertEquals(listOf("Manga 1", "Manga 2"), first.map { it["title"]!!.jsonPrimitive.content })
                    // A second listing finds the same rows.
                    assertEquals(first.map { it["id"] }, r.call("source.popular", body("page" to 1))["mangas"]!!.jsonArray.map { it.jsonObject["id"] })
                    val id = first[0]["id"]!!.jsonPrimitive.long
                    assertEquals("\"/api/cover/$id\"", first[0]["thumbnailUrl"].toString())

                    val cover = browse.images.getValue("cover")(listOf(id.toString()))
                    assertEquals("image/png", cover.contentType)
                    assertTrue(cover.bytes.contentEquals(png))
                    // A width asks for a grid-sized cover; one ImageIO cannot read is served whole.
                    assertTrue(browse.images.getValue("cover")(listOf(id.toString(), "200")).bytes.contentEquals(png))
                    try { browse.images.getValue("cover")(listOf(id.toString(), "wide")); kotlin.test.fail("not a width") } catch (e: ApiError) { assertEquals(Kind.notFound, e.kind) }
                    // An error page is not served or cached as a cover.
                    val second = first[1]["id"]!!.jsonPrimitive.long
                    try { browse.images.getValue("cover")(listOf(second.toString())); kotlin.test.fail("not an image") } catch (e: ApiError) { assertEquals(Kind.source, e.kind) }
                    assertEquals(1, Files.list(work.resolve("covers")).use { it.count() })
                    // The pass at start shrinks each cover on disk once; one ImageIO cannot read stays as it is.
                    val covers = work.resolve("covers")
                    val big = java.awt.image.BufferedImage(1000, 1500, java.awt.image.BufferedImage.TYPE_INT_RGB)
                    Files.write(covers.resolve("999-0123456789abcdef"), java.io.ByteArrayOutputStream().also { javax.imageio.ImageIO.write(big, "jpeg", it) }.toByteArray())
                    browse.shrinkCovers()
                    val grid = javax.imageio.ImageIO.read(covers.resolve("999-0123456789abcdef-w$THUMB_GRID").toFile())
                    assertEquals(THUMB_GRID, grid.width)
                    assertEquals(listOf("999-0123456789abcdef", "999-0123456789abcdef-w$THUMB_GRID"), Files.list(covers).use { l -> l.map { it.fileName.toString() }.filter { !it.startsWith("$id-") }.sorted().toList() })
                    assertEquals(1, Files.list(covers).use { l -> l.filter { it.fileName.toString().startsWith("$id-") }.count() }, "the unreadable cover has no grid file")
                    Files.list(covers).use { l -> l.filter { it.fileName.toString().startsWith("999-") }.toList() }.forEach(Files::delete)

                    FixtureSite.chapters = listOf("/c/1", "/c/2", "/c/3")
                    val refreshed = r.call("manga.refresh", buildJsonObject { put("id", id) })
                    val manga = refreshed["manga"]!!.jsonObject
                    assertEquals("\"COMPLETED\"", manga["status"].toString())
                    assertEquals("[\"Action\",\"Drama\"]", manga["genre"].toString())
                    assertEquals("\"${site.url}/m/1\"", manga["realUrl"].toString())
                    val chapters = refreshed["chapters"]!!.jsonArray.map { it.jsonObject }
                    // The source lists the newest first; the newest has the highest sourceOrder, as on Suwayomi.
                    assertEquals(listOf(3, 2, 1), chapters.map { it["sourceOrder"]!!.jsonPrimitive.content.toInt() })
                    assertEquals("\"${site.url}/c/1\"", chapters[0]["realUrl"].toString())
                    // The source gives no numbers, so they come from the names, as in Mihon.
                    assertEquals(listOf(1.0, 2.0, 3.0), chapters.map { it["chapterNumber"]!!.jsonPrimitive.content.toDouble() })

                    // Migrate's matching runs in the background; a plain search or refresh may open the verification window.
                    for ((route, key, value) in listOf(Triple("source.search", "query", JsonPrimitive("m")), Triple("manga.refresh", "id", JsonPrimitive(id)))) {
                        val request = JsonObject(body() + (key to value))
                        r.call(route, JsonObject(request + ("background" to JsonPrimitive(true))))
                        assertEquals(false, FixtureSite.interactive, "$route in the background")
                        r.call(route, request)
                        assertEquals(true, FixtureSite.interactive, "$route")
                    }

                    // A refresh keeps read state, adds new chapters and drops the ones the source no longer lists.
                    val read = chapters.first { it["url"]!!.jsonPrimitive.content == "/c/2" }["id"]!!.jsonPrimitive.long
                    db.run { c -> c.createStatement().use { it.executeUpdate("UPDATE chapter SET user_read = 1, user_last_page_read = 4 WHERE id = $read") } }
                    FixtureSite.chapters = listOf("/c/4", "/c/2", "/c/3")
                    r.call("manga.refresh", buildJsonObject { put("id", id) })
                    val after = r.call("chapter.list", buildJsonObject { putJsonArray("mangaIds") { add(JsonPrimitive(id)) } })["chapters"]!!.jsonArray.map { it.jsonObject }
                    assertEquals(listOf("/c/4", "/c/2", "/c/3"), after.map { it["url"]!!.jsonPrimitive.content })
                    val kept = after.single { it["id"]!!.jsonPrimitive.long == read }
                    assertEquals("true", kept["isRead"].toString())
                    assertEquals("4", kept["lastPageRead"].toString())

                    // The bar mark's poll: unread only, uploaded after since (#386).
                    db.run { c -> c.createStatement().use { it.executeUpdate("UPDATE chapter SET remote_date_upload = CASE WHEN remote_url = '/c/4' THEN 5000 ELSE 1000 END") } }
                    suspend fun urls(extra: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit) = r.call("chapter.list", buildJsonObject {
                        putJsonArray("mangaIds") { add(JsonPrimitive(id)) }; extra()
                    })["chapters"]!!.jsonArray.map { it.jsonObject["url"]!!.jsonPrimitive.content }
                    assertEquals(listOf("/c/4", "/c/3"), urls { put("unread", true) })
                    assertEquals(listOf("/c/4"), urls { put("unread", true); put("since", 2000) })
                    assertEquals(listOf("/c/4", "/c/2", "/c/3"), urls { put("unread", false) })
                    r.expect(Kind.invalid, "chapter.list", buildJsonObject { putJsonArray("mangaIds") { add(JsonPrimitive(id)) }; put("since", "soon") })

                    // An empty chapter list is a source failure and changes nothing.
                    FixtureSite.chapters = emptyList()
                    r.expect(Kind.source, "manga.refresh", buildJsonObject { put("id", id) })
                    assertEquals(3, r.call("manga.get", buildJsonObject { put("id", id) })["manga"]!!.jsonObject["chapters"]!!.jsonArray.size)

                    val pages = r.call("chapter.pages", buildJsonObject { put("id", read) })
                    assertEquals("[\"/api/page/$read/0\",\"/api/page/$read/1\"]", pages["pages"].toString())
                    assertEquals("4", pages["chapter"]!!.jsonObject["lastPageRead"].toString())
                    val asked = FixtureSite.pageLists
                    val again = r.call("chapter.pages", buildJsonObject { put("id", read) })
                    assertEquals(asked, FixtureSite.pageLists, "a chapter opened again reads its page list from the cache, as Mihon's ChapterCache serves it")
                    assertEquals(pages["pages"], again["pages"])
                    val detail = r.call("manga.get", buildJsonObject { put("id", id) })["manga"]!!.jsonObject
                    assertEquals("2", detail["chapters"]!!.jsonArray.single { it.jsonObject["id"]!!.jsonPrimitive.long == read }.jsonObject["pageCount"].toString())
                    assertEquals("[]", detail["categories"].toString())
                    assertEquals("[]", detail["meta"].toString())
                    assertEquals("0", detail["inLibraryAt"].toString())
                    // The cached list's page URL expired: core asks the source for the list once more and loads the page.
                    FixtureSite.pageGen = "-b"
                    FixtureSite.expired = setOf("/page0.png")
                    val lists = FixtureSite.pageLists
                    assertEquals("image/png", browse.images.getValue("page")(listOf(read.toString(), "0")).contentType)
                    assertEquals(lists + 1, FixtureSite.pageLists, "one fresh list")
                    assertTrue("/page0-b.png" in requests)
                    FixtureSite.pageGen = ""
                    FixtureSite.expired = emptySet()
                    // After a restart the page list is gone from memory, and a page image fetches it again.
                    browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                    val image = browse.images.getValue("page")(listOf(read.toString(), "1"))
                    assertEquals("image/png", image.contentType)
                    assertTrue("/page1.png" in requests)

                    // The first /page0.png was the expired one. The rest of the chapter comes into the page cache on its own; a page read again, in this core or
                    // the next, asks the site for nothing.
                    fun asks() = synchronized(requests) { requests.filter { it.startsWith("/page") } }
                    kotlinx.coroutines.withTimeout(5000) { while (asks().count { it == "/page0.png" } < 2) kotlinx.coroutines.delay(10) }
                    val before = asks()
                    suspend fun readBoth(b: Browse) = (0..1).forEach { assertTrue(b.images.getValue("page")(listOf(read.toString(), "$it")).bytes.contentEquals(png)) }
                    readBoth(browse)
                    readBoth(Browse(db, TestHost.host, extensions, work.resolve("covers"), DownloadsFolder(work.resolve("downloads"))))
                    assertEquals(before, asks())

                    r.expect(Kind.webview, "source.latest", body("page" to 1))
                    r.expect(Kind.notFound, "source.popular", buildJsonObject { put("source", "12345") })
                    r.expect(Kind.notFound, "manga.get", buildJsonObject { put("id", 999) })
                    r.expect(Kind.invalid, "source.popular", JsonObject(emptyMap()))
                }
            }
        }
    }

    @Test
    fun contentTypesComeFromTheBytes() {
        assertEquals("image/jpeg", sniff(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0)))
        assertEquals("image/webp", sniff("RIFF\u0000\u0000\u0000\u0000WEBPVP8 ".toByteArray()))
        assertEquals("image/gif", sniff("GIF89a".toByteArray()))
        assertEquals("application/octet-stream", sniff("<html>".toByteArray()))
    }
}
